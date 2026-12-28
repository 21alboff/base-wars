"""Дорожки к ролику эффектов Повелителя мёртвых (15,6 с) в трёх стилях: necro_styles.py ПАПКА

Моменты ударов общие для всех стилей, отличается только слой стихии.
"""
import os, sys
from recipes import *

DUR = 15.6
SWINGS = (0.64, 1.16, 1.68, 2.54, 3.06, 3.58)
SOULS = (6.95, 7.25, 7.55, 7.85, 8.15)
RIPS = (9.35, 9.65, 10.0, 10.4)
WINDUP, SLAM = 12.2, 12.88


def flame(dur, k=1.0, seed=1):
    """Горение: рёв с провалами и редкий треск углей"""
    return mix((0, 0.9, flutter(band(noise(dur, seed), 140 * k, 1500 * k) * 0.3, 9, 0.5)), (0, 0.35, crackle(dur, 90, seed + 1, 900, 6000, [1, 0.7, 0.4])))


def spirit(dur, k=1.0, seed=1):
    """Могильное пламя: холодный шёпот и хор"""
    return mix((0, 0.8, choir([220 * k, 261.6 * k, 329.6 * k], dur, [1, 1.06, 0.92], seed)), (0, 0.5, flutter(band(noise(dur, seed + 2), 1200 * k, 5200 * k) * 0.25, 5, 0.6)))


def storm(dur, k=1.0, seed=1):
    """Чёрный дым с молниями: гул тока и разряды"""
    return mix((0, 0.6, flutter(tone([55 * k, 110 * k, 165 * k], dur, "saw", 0.01, 12, None, seed, 2200), 23, 0.5)), (0, 0.8, crackle(dur, 420, seed + 1, 1500, 9500, [1, 0.3, 0.8, 0.2])))


BURN = {"ogon": flame, "mogilnoe-plamya": spirit, "dym-i-molnii": storm}


def bolt(style, seed, k=1.0):
    """Короткий удар стихии поверх касания"""
    if style == "ogon":
        return mix((0, 0.9, rec(412558, 0.4, 1.2, 1.2 * k, lo=120, out=0.4), "peak"), (0.05, 0.35, crackle(0.6, 300, seed, 1000, 7000, [1, 0.1])))
    if style == "mogilnoe-plamya":
        return mix((0, 0.8, env(spirit(0.7, 1.2 * k, seed), [(0, 1), (0.7, 0)])), (0, 0.5, ring(660 * k, 0.6, GLASS, 0.18, seed)))
    return mix((0, 1.0, rec(38245, 1.5, 2.2, 1.5 * k, lo=250, out=0.4), "peak"), (0, 0.5, crackle(0.35, 1800, seed, 2000, 9500, [1, 0.2, 0.02])))


def element(style, dur, points, seed, k=1.0):
    return env(BURN[style](dur, k, seed), points)


def tracks(style):
    """(время, громкость, звук, баланс полос)"""
    low, mid = (56, 17, 11, 11, 5), (46, 18, 14, 15, 7)
    c = []
    for i, t in enumerate(SWINGS):
        j = i % 3
        c.append((t + 0.07 - (0.145 + 0.035 * (j == 2)), SWING + 1.5, SOUNDS["NecroSwing%d" % (j + 1)][2](), None))
        c.append((t + 0.08, LIGHT + 1 if j < 2 else HEAVY, mix((0, 1, SOUNDS["NecroHit%d" % (j + 1)][2](), "peak"), (0.0, 0.5, bolt(style, 500 + i, 1 + 0.05 * j), "peak")), mid if j < 2 else low))
        if j == 2: # клинок бьёт в землю, борозда остывает
            hiss = env(rec(50620, 0, 1.9, 0.9, out=0.9), [(0, 1), (0.5, 0.5), (2.0, 0)])
            c.append((t + 0.09, -17, room(mix((0, 1.0, thump(105, 34, 0.6, 0.06, 0.18)), (0, 0.6, rec("k_impactMining_00%d" % (i % 5), k=0.6)), (0.05, 0.7, hiss),
                (0.03, 0.5, element(style, 1.9, [(0, 1), (0.6, 0.5), (1.9, 0)], 510 + i))), 1.0, 0.2), mid))
    # Хватка мёртвых: кулак, трещина бежит, руки рвутся наружу, держат, уходят
    c.append((4.86, HEAVY, room(mix((0, 1.3, thump(120, 34, 0.7, 0.06, 0.2)), (0.005, 0.8, rec(344150, 0.2, 1.0, 0.7, out=0.4), "peak"), (0, 0.5, rec("k_impactMining_001", k=0.5)), (0, 0.5, bolt(style, 520, 0.8), "peak")), 1.2, 0.24), low))
    hands = [(0.03 * i, 0.7, rec("k_impactMining_00%d" % i, k=0.7 + 0.08 * i)) for i in range(5)]
    c.append((4.96, CAST + 1, room(mix(*hands, (0, 0.9, rattle(0.4, 10, 521, 0.75)), (0, 0.6, env(band(noise(1.0, 522), 250, 4000) * 0.3, [(0, 1), (0.2, 0.5), (1.0, 0)])), (0.1, 0.9, thump(130, 42, 0.4, 0.05, 0.14))), 1.2, 0.24), mid))
    c.append((5.0, -27, mix((0, 0.7, element(style, 5.0, [(0, 0), (0.4, 1), (4.4, 0.7), (5.0, 0)], 523)), (0, 0.4, env(rattle(4.6, 22, 524, 0.8), [(0, 1), (5, 0.7)]))), None))
    c.append((10.0, -21, room(mix((0, 0.8, rattle(0.6, 9, 525, 0.7)), (0, 0.6, env(band(noise(0.9, 526), 150, 1500) * 0.3, [(0, 1), (0.9, 0)]))), 0.8, 0.2), None))
    # Души
    c.append((6.32, CAST - 1, room(mix((0, 1.0, whoosh(0.7, [300, 1500, 900], 0.25, 0.9, 531)), (0, 0.6, env(choir([220, 261.6, 329.6, 440], 1.0, [0.7, 1.15, 1], 532), [(0, 0), (0.15, 1), (1.0, 0)])), (0, 0.6, thump(140, 50, 0.35, 0.04, 0.12)), (0, 0.4, bolt(style, 533), "peak")), 1.3, 0.28), mid))
    for i, t in enumerate(SOULS):
        k = 1 + 0.06 * i
        c.append((t - 0.22, -23, whoosh(0.3, [600 * k, 1500 * k, 2800 * k], 0.75, 0.6, 534 + i), None))
        c.append((t, LIGHT, room(mix((0, 1.0, thump(150 * k, 48, 0.3, 0.035, 0.1)), (0.004, 0.5, rec(BONES[i], k=0.9, lo=500), "peak"), (0, 0.65, bolt(style, 540 + i, k), "peak"), (0, 0.3, env(choir([220 * k, 329.6 * k], 0.5, [1.2, 0.8], 545 + i), [(0, 1), (0.5, 0)]))), 0.9, 0.24), mid))
    c.append((8.35, -24, room(env(choir([220, 261.6, 329.6], 0.8, [1, 1.3], 551), [(0, 0), (0.2, 1), (0.8, 0)]), 1.2, 0.35), None))
    # Ультимейт
    c.append((8.8, -20, mix((0, 0.8, env(tone([36.7, 55, 73.4, 77.8], 3.6, "saw", 0.01, 3, [0.9, 1, 1.12], 561, 700), [(0, 0), (1.0, 1), (3.0, 0.9), (3.6, 0)])), (0, 0.7, env(rec(394959, 1.0, 5.5, 1.1, hi=900, out=1.2), [(0, 0), (0.8, 1), (4, 0.6)]))), (50, 24, 18, 6, 2)))
    for i, t in enumerate(RIPS):
        c.append((t, HEAVY + 0.4 * i, room(mix((0, 1.2, thump(105 - 6 * i, 31, 0.7, 0.06, 0.2)), (0, 0.7, rec("k_impactMining_00%d" % (i + 1), k=0.45)), (0.01, 0.6, bolt(style, 562 + i, 0.75), "peak"), (0, 0.5, env(band(noise(0.8, 566 + i), 200, 3500) * 0.3, [(0, 1), (0.15, 0.4), (0.8, 0)])), (0.03, 0.4, rattle(0.3, 5, 570 + i, 0.7))), 1.2, 0.22), low))
    c.append((9.2, -16, mix((0, 0.9, rattle(2.7, 40, 575, 0.7, up=True)), (0, 0.6, env(choir([v * 0.5 for v in SOUL] + SOUL, 2.9, [0.6, 0.85, 1.1], 576), [(0, 0), (2.4, 1), (2.9, 0)])), (0.3, 0.5, element(style, 2.6, [(0, 0), (1.8, 1), (2.6, 0)], 577, 0.8))), (44, 20, 20, 12, 4)))
    c.append((WINDUP - 0.35, -14.5, room(roar(1.0, 1.1, 581), 1.2, 0.25), (45, 25, 16, 11, 3)))
    c.append((WINDUP + 0.18, -16, whoosh(0.5, [140, 420, 1500], 0.95, 0.9, 582, 1.5), None))
    c.append((SLAM, BIG + 2, room(mix((0, 1.4, thump(120, 26, 1.4, 0.08, 0.42)), (0.012, 0.9, rec(210613, 0.82, 3.4, 0.92, out=1.5), "peak"), (0, 0.7, rec("k_impactMining_000", k=0.4)), (0.01, 0.7, bolt(style, 583, 0.7), "peak"), (0.02, 0.5, rattle(0.4, 9, 584, 0.7, 1.5)), (0.05, 0.4, crackle(1.4, 300, 585, 500, 4500, [1, 0.5, 0.02]))), 1.9, 0.27), low))
    for i in range(4): # столбы бегут от удара
        c.append((12.98 + i * 0.107, HEAVY + 0.5, room(mix((0, 1.0, thump(130 - 8 * i, 40, 0.5, 0.05, 0.15)), (0, 1.0, bolt(style, 590 + i, 0.85 + 0.08 * i), "peak"), (0, 0.5, whoosh(0.4, [250, 1700, 700], 0.2, 0.9, 594 + i))), 1.2, 0.24), mid))
    c.append((13.05, -17, element(style, 1.5, [(0, 0), (0.2, 1), (0.9, 0.6), (1.5, 0)], 598, 0.85), None))
    r = np.random.default_rng(7)
    rocks = [(float(r.uniform(0, 1.0)), float(r.uniform(0.3, 1)), rec("k_impactMining_00%d" % r.integers(5), k=float(r.uniform(0.6, 1.1)))) for _ in range(11)]
    c.append((13.5, -20, room(mix(*rocks), 0.9, 0.22), None))
    return c


if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for style in BURN:
        y = np.zeros(n(DUR + 8))
        for at, level, x, want in tracks(style):
            x = master(x, level, 1.4, want)
            y[n(at):n(at) + len(x)] += x
        y = fade(y[:n(DUR)], 0.001, 0.35)
        top = maximum_filter1d(np.abs(y), n(0.006))
        y = np.clip(y * uniform_filter1d(np.minimum(1, 0.93 / np.maximum(top, 1e-9)), n(0.006)), -0.97, 0.97)
        sf.write(os.path.join(sys.argv[1], "nekro-%s.wav" % style), y.astype(np.float32), SR, subtype="PCM_16")
        e = np.abs(y)
        marks = [t + 0.08 for t in SWINGS] + [4.86] + list(SOULS) + list(RIPS) + [SLAM]
        late = []
        for t in marks: # самый резкий подъём рядом с нужным моментом
            q = np.sqrt(uniform_filter1d(y[n(t - 0.06):n(t + 0.08)] ** 2, n(0.004)))
            late.append(round(1000 * (int(np.argmax(np.diff(q[::44]))) / 1000 - 0.06)))
        print(style, "пик %.2f" % e.max(), "секунды, дБ:", " ".join("%.0f" % (20 * np.log10(y[n(s):n(s + 1)].std() + 1e-6)) for s in range(15)), "сдвиг, мс:", late)
