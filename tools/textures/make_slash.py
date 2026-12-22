"""Рисованный серп удара (ролик ilias 22.12, набор Geo Petra): тело мазка, белое лезвие, четыре стадии распада, клуб пыли.
Все серые: цвет даёт игра (Beam.Color, ParticleEmitter.Color). Рисует StrikeFx (Fx.slash, Fx.puffs).

У ленты Beam вертикаль картинки идёт вдоль ленты, горизонталь поперёк (так же сделана вода, make_water.py).
Внешний край серпа справа.

Запуск: python3 tools/textures/make_slash.py ПАПКА
Загрузка: python3 tools/textures/make_slash.py ПАПКА upload (номера пишутся в assets.json и печатаются, ставит их StrikeFx.TEX)
"""
import os, sys
import numpy as np
from PIL import Image

L, W = 512, 128  # вдоль и поперёк


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise1(n, cells, rng):
    """Плавный шум на отрезке, cells узлов."""
    k = rng.random(cells + 3)
    x = np.linspace(0, cells, n)
    i = x.astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    return k[i] * (1 - f) + k[i + 1] * f


def noise2(h, w, ch, cw, rng):
    k = rng.random((ch + 2, cw + 2))
    y, x = np.linspace(0, ch, h), np.linspace(0, cw, w)
    i, j = y.astype(int), x.astype(int)
    fy, fx = (y - i)[:, None], (x - j)[None]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    return (k[np.ix_(i, j)] * (1 - fx) + k[np.ix_(i, j + 1)] * fx) * (1 - fy) + (k[np.ix_(i + 1, j)] * (1 - fx) + k[np.ix_(i + 1, j + 1)] * fx) * fy


def layers(stage, S=3):
    """stage 0 — целый серп, 1 — потоньше и рваный, 2 — полосы, 3 — обрывки. Возвращает (тело, непрозрачность), (лезвие, непрозрачность)."""
    rng = np.random.default_rng(12)
    h, w = L * S, W * S
    u = np.linspace(0, 1, h)[:, None]
    v = np.linspace(0, 1, w)[None]  # 0 — внутренний край, 1 — внешний
    # серп: самое толстое место чуть ближе к голове мазка, концы острые
    thick = np.sin(np.pi * u ** 1.12) ** 0.85
    outer = 0.96 - 0.05 * (1 - thick)
    keep = [1, 0.74, 0.5, 0.34][stage]
    ragged = (noise1(h, 22, rng)[:, None] - 0.5) * 0.10 + (noise1(h, 7, rng)[:, None] - 0.5) * 0.12
    inner = outer - 0.88 * thick * keep * (1 + ragged)
    d = (v - inner) / np.maximum(outer - inner, 1e-4)  # 0 внутри, 1 у внешнего края
    px = 1.6 / W / np.maximum(outer - inner, 1e-4)
    a = smooth(0, 1, np.clip(d / px, 0, 1)) * smooth(0, 1, np.clip((1 - d) / px, 0, 1)) * (thick > 0.02)
    # мазки кистью: длинные полосы вдоль серпа
    fine, broad = noise2(h, w, 9, 46, rng), noise2(h, w, 5, 13, rng)
    brush = 0.55 * broad + 0.45 * fine
    tone = 0.34 + 0.66 * smooth(-0.05, 0.75, d + (brush - 0.5) * 0.55)
    tone *= 1 - 0.55 * smooth(0.93, 1.0, d)          # тёмная кромка снаружи
    tone *= 1 - 0.35 * smooth(0.16, 0.0, d)          # и потемнее внутри
    # белое лезвие ближе к внешнему краю, с рваным внутренним краем
    c = d + (brush - 0.5) * 0.34
    lo = [0.62, 0.66, 0.70, 0.72][stage]
    core = smooth(lo, lo + 0.10, c) * smooth(0.985, 0.90, d) * smooth(0.0, 0.12, thick)
    # распад: рвётся на полосы вдоль мазка
    if stage:
        tear = noise2(h, w, 7, 20, rng) * 0.6 + noise2(h, w, 26, 34, rng) * 0.4
        cut = [0, 0.33, 0.48, 0.60][stage]
        hole = smooth(cut - 0.015, cut + 0.015, tear + 0.10 * (d - 0.5))
        a, core = a * hole, core * hole
    return (tone, a), (np.ones_like(core), core * a)


def shrink(x, S=3):
    return x.reshape(x.shape[0] // S, S, x.shape[1] // S, S).mean((1, 3))


def save(tone, a, out, name, S=3):
    ta, a = shrink(tone * a, S), shrink(a, S)
    t = np.where(a > 0.004, ta / np.maximum(a, 0.004), 0.8)
    l = (np.clip(t, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(np.dstack([l, l, l, (np.clip(a, 0, 1) * 255).astype(np.uint8)])).save(os.path.join(out, name + ".png"))
    print(name)


def puff(out, n=128, S=2):
    """Клуб пыли: несколько мягких комков со светом сверху."""
    rng = np.random.default_rng(5)
    m = n * S
    y, x = np.mgrid[0:m, 0:m] / m * 2 - 1
    a, lit = np.zeros((m, m)), np.zeros((m, m))
    for i in range(9):
        ang, r = i * 2.4, 0.40 * np.sqrt(i / 9)
        cx, cy, R = np.cos(ang) * r, np.sin(ang) * r, rng.uniform(0.38, 0.54)
        dx, dy = (x - cx) / R, (y - cy) / R
        d = np.hypot(dx, dy)
        b = smooth(1, 0.1, d)
        shade = np.clip(0.76 - dy * 0.26 - dx * 0.07, 0.4, 1)
        lit = lit * (1 - b) + shade * b
        a = np.maximum(a, b)
    a *= 0.85 + 0.15 * noise2(m, m, 6, 6, rng)
    save(lit, a, out, "FxPuff_color", S)


def make(out):
    os.makedirs(out, exist_ok=True)
    for i in range(4):
        body, core = layers(i)
        save(*body, out, "FxSlash%d_color" % i)
        save(*core, out, "FxEdge%d_color" % i)
    puff(out)


if __name__ == "__main__":
    make(sys.argv[1])
    if len(sys.argv) > 2 and sys.argv[2] == "upload":
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import make_fx
        make_fx.upload_all(sys.argv[1])
