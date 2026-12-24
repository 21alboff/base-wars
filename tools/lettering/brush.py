"""Имена боссов малярной кистью: каждая буква нарисована широкими мазками с щетиной, подтёками и толщиной.

    python3 tools/lettering/brush.py ПАПКА [имя]     рисует атласы букв и подложку, пишет ПАПКА/lettering.json
    python3 tools/lettering/brush.py ПАПКА [имя] --upload   ещё загружает их в Roblox (ключи как у tools/hdcloud)
                                                     и пишет src/shared/BossSigns.lua

Буквы — мазки: ломаные в клетке высотой 1 (y вниз). Кисть плоская, шириной BRUSH, держится поперёк движения.
"""
import hashlib, json, os, sys

import numpy as np
from PIL import Image, ImageFilter
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates, maximum_filter, shift

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BRUSH = 0.235
PX = 300  # пикселей на высоту буквы
PAD = 0.30


def arc(cx, cy, rx, ry, a, b, n=22):
    t = np.radians(np.linspace(a, b, n))
    return [(cx + rx * np.cos(x), cy + ry * np.sin(x)) for x in t]


O = lambda w: [arc(w / 2, 0.5, w / 2 - 0.12, 0.38, -110, 262, 40)]
# буква: (ширина, мазки)
G = {
    "М": (0.98, [[(0.12, 1.0), (0.17, 0.02)], [(0.17, 0.06), (0.49, 0.70)], [(0.49, 0.70), (0.80, 0.04)], [(0.80, 0.0), (0.87, 1.02)]]),
    "О": (0.80, O(0.80)),
    "С": (0.74, [arc(0.42, 0.5, 0.30, 0.38, -48, -312, 34)]),
    "Т": (0.80, [[(0.0, 0.10), (0.82, 0.07)], [(0.41, 0.08), (0.40, 1.04)]]),
    "В": (0.76, [[(0.14, 0.0), (0.13, 1.0)], [(0.12, 0.09)] + arc(0.36, 0.28, 0.24, 0.185, -90, 90, 14) + [(0.16, 0.47)], [(0.14, 0.50)] + arc(0.38, 0.695, 0.27, 0.205, -90, 90, 14) + [(0.10, 0.90)]]),
    "Й": (0.86, [[(0.13, 0.02), (0.13, 1.0)], [(0.14, 0.92), (0.72, 0.10)], [(0.73, 0.02), (0.74, 1.02)], [(0.24, -0.20), (0.43, -0.10), (0.62, -0.21)]]),
    "Р": (0.74, [[(0.14, 0.0), (0.12, 1.04)], [(0.12, 0.09)] + arc(0.37, 0.32, 0.26, 0.225, -90, 90, 16) + [(0.14, 0.55)]]),
    "Л": (0.84, [[(0.02, 0.93), (0.15, 0.86), (0.24, 0.60), (0.30, 0.10)], [(0.24, 0.09), (0.74, 0.08)], [(0.71, 0.04), (0.73, 1.03)]]),
    "Ь": (0.72, [[(0.14, 0.0), (0.13, 0.98)], [(0.14, 0.48)] + arc(0.36, 0.68, 0.25, 0.205, -90, 90, 16) + [(0.10, 0.89)]]),
    "B": None, "T": None, "O": None,
    "R": (0.80, [[(0.14, 0.0), (0.12, 1.02)], [(0.12, 0.09)] + arc(0.38, 0.30, 0.25, 0.205, -90, 90, 16) + [(0.18, 0.51)], [(0.32, 0.52), (0.72, 1.02)]]),
    "I": (0.34, [[(0.17, 0.0), (0.16, 1.02)]]),
    "D": (0.82, [[(0.14, 0.02), (0.13, 0.98)], [(0.08, 0.10)] + arc(0.33, 0.5, 0.35, 0.39, -90, 90, 22) + [(0.08, 0.90)]]),
    "G": (0.84, [arc(0.43, 0.5, 0.31, 0.38, -48, -340, 36), [(0.44, 0.56), (0.82, 0.55)]]),
    "E": (0.68, [[(0.14, 0.0), (0.13, 1.0)], [(0.10, 0.09), (0.68, 0.07)], [(0.14, 0.49), (0.58, 0.47)], [(0.10, 0.91), (0.70, 0.90)]]),
    "L": (0.66, [[(0.14, 0.0), (0.13, 1.0)], [(0.06, 0.90), (0.68, 0.89)]]),
}
G["B"], G["T"], G["O"] = G["В"], G["Т"], G["О"]

SIGNS = {
    # face — краска сверху и снизу, edge — торец, back — подложка
    "troll": {"level": 6, "ru": ["МОСТОВОЙ", "ТРОЛЛЬ"], "en": ["BRIDGE", "TROLL"],
              "face": [(255, 226, 92), (255, 108, 34)], "edge": (62, 18, 74), "rim": (22, 8, 34), "back": (20, 92, 104), "seed": 6},
}


def dense(pts, step=0.004):
    p = np.array(pts, float)
    if len(p) > 2 and len(p) < 8:  # сглаживаем редкие ломаные
        t = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
        u = np.linspace(0, t[-1], 60)
        p = np.c_[np.interp(u, t, p[:, 0]), np.interp(u, t, p[:, 1])]
        p[1:-1] = gaussian_filter1d(p, 6, axis=0, mode="nearest")[1:-1]
    seg = np.hypot(*np.diff(p, axis=0).T)
    t = np.r_[0, np.cumsum(seg)]
    u = np.arange(0, t[-1], step)
    return np.c_[np.interp(u, t, p[:, 0]), np.interp(u, t, p[:, 1])], t[-1]


def noise(rng, shape, sigma):
    a = gaussian_filter(rng.normal(size=shape), sigma, mode="wrap")
    return (a - a.mean()) / a.std()


def stroke(H, A, pts, rng, px, off, dry=0.5, width=BRUSH):
    """Мазок: поднимает высоту H и покрытие A. Края рваные, к концу кисть сохнет и расходится полосами."""
    step = 0.6 / px  # гуще пикселей, иначе по краске идёт рябь
    path, length = dense(pts, step)
    f = 0.004 / step
    wob = gaussian_filter1d(rng.normal(size=(len(path), 2)), 40 * f, axis=0, mode="nearest") * 0.05 * f ** 0.5
    path = path + wob
    d = np.gradient(gaussian_filter1d(path, 6 * f, axis=0, mode="nearest"), axis=0)
    d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]
    nrm = np.c_[-d[:, 1], d[:, 0]]
    n = len(path)
    cols = int(width * px * 2.6)
    u = np.linspace(-1, 1, cols)
    s = np.linspace(0, 1, n)
    long = max(3, int(0.20 / step))
    bristle = noise(rng, (n, cols), (long, 1.0)) * 0.6 + noise(rng, (1, cols), (0, 1.6)) * 0.5
    clump = noise(rng, (n, cols), (long * 1.5, cols / 16))
    press = np.clip(s * length / 0.05, 0, 1) ** 0.5 - dry * 1.9 * np.clip((s - 0.62) / 0.38, 0, 1) ** 1.7  # сколько краски осталось
    load = press[:, None] * 2.4 + bristle * 0.75 + clump * 0.45 + 0.75
    ragged = 0.93 + 0.05 * noise(rng, (n, 2), (14 * f, 0)) + 0.03 * noise(rng, (n, 2), (3 * f, 0))
    edge = np.where(u[None] < 0, ragged[:, :1], ragged[:, 1:])
    inside = np.clip((edge - np.abs(u)[None]) * cols / 2 / 1.5, 0, 1)
    # щетина на концах мазка неровная
    tip = 0.022 * noise(rng, (2, cols), (0, 2.5))
    along = s[:, None] * length
    inside *= np.clip((along - 0.012 - tip[0]) / 0.008, 0, 1) * np.clip((length - 0.015 - along - tip[1]) / 0.008, 0, 1)
    cover = inside * np.clip(load * 2.2, 0, 1)
    ridge = 0.35 + 0.75 * np.exp(-((np.abs(u) - 0.86) / 0.09) ** 2)[None]  # краска выдавлена к краям
    h = cover * (ridge + 0.17 * bristle + 0.10 * clump)
    half = width / 2
    P = path[:, None] + nrm[:, None] * (u[None, :, None] * half)
    ix = np.rint((P[..., 0] + off[0]) * px).astype(int).ravel()
    iy = np.rint((P[..., 1] + off[1]) * px).astype(int).ravel()
    ok = (ix >= 0) & (iy >= 0) & (ix < H.shape[1]) & (iy < H.shape[0])
    order = np.argsort(np.repeat(np.arange(n), cols)[ok], kind="stable")
    ix, iy, c, hh = ix[ok][order], iy[ok][order], cover.ravel()[ok][order], h.ravel()[ok][order]
    a, b = np.zeros_like(A), np.zeros_like(H)
    a[iy, ix], b[iy, ix] = c, hh
    # дырки между отсчётами на внешней стороне дуги
    hole = (a == 0) & (maximum_filter(a, 3) > 0)
    a[hole], b[hole] = gaussian_filter(a, 0.8)[hole] * 1.3, gaussian_filter(b, 0.8)[hole] * 1.3
    a = np.clip(a, 0, 1)
    H[:] = H * (1 - a) + (b + H * 0.35) * a  # новый слой ложится поверх старого
    A[:] = np.maximum(A, a)
    return path, nrm


def drip(H, A, x, y, length, r, px):
    yy, xx = np.mgrid[0:H.shape[0], 0:H.shape[1]] / px
    t = np.clip((yy - y) / length, 0, 1)
    rad = r * (0.62 + 0.5 * t ** 3)
    dist = np.hypot(xx - x - 0.004 * np.sin(yy * 30), yy - (y + t * length))
    c = np.clip((rad - dist) * px / 1.2, 0, 1)
    h = np.sqrt(np.clip(1 - (dist / rad) ** 2, 0, 1)) * 0.9
    H[:] = np.maximum(H, h * c)
    A[:] = np.maximum(A, c)


def lit(H, face, px, y0, y1):
    """Краска с бликом: цвет сверху вниз, свет слева сверху."""
    h = gaussian_filter(H, 0.7)
    gy, gx = np.gradient(h)
    k = 5.5
    nz = 1 / np.sqrt(1 + (gx * k) ** 2 + (gy * k) ** 2)
    n = np.stack([-gx * k * nz, -gy * k * nz, nz], -1)
    L = np.array([-0.5, -0.62, 0.60]); L /= np.linalg.norm(L)
    dif = np.clip(n @ L, 0, 1)
    half = L + [0, 0, 1]; half /= np.linalg.norm(half)
    spec = np.clip(n @ half, 0, 1) ** 38
    yy = np.linspace(0, 1, H.shape[0])[:, None]
    t = np.clip((yy - y0) / (y1 - y0), 0, 1)[..., None]
    base = np.array(face[0]) * (1 - t) + np.array(face[1]) * t
    return np.clip(base * (0.50 + 0.72 * dif)[..., None] + 255 * 0.42 * spec[..., None], 0, 255)


def letter(ch, look, rng, px=PX):
    w, strokes = G[ch]
    W, Hh = int((w + PAD * 2) * px), int((1 + PAD * 2 + 0.12) * px)
    off = (PAD, PAD + 0.06)
    H, A = np.zeros((Hh, W)), np.zeros((Hh, W))
    ends = []
    for i, st in enumerate(strokes):
        path, _ = stroke(H, A, st, rng, px, off, dry=rng.uniform(0.25, 0.75), width=BRUSH * (0.8 if ch == "Й" and i == 3 else rng.uniform(0.94, 1.08)))
        ends.append(path[-1] if path[-1][1] > path[0][1] else path[0])
    for e in ends:
        if e[1] > 0.6 and rng.random() < 0.55:
            drip(H, A, e[0] + off[0] + rng.uniform(-0.05, 0.05), e[1] + off[1] - 0.10, rng.uniform(0.13, 0.27), rng.uniform(0.013, 0.021), px)
    rgb = lit(H, look["face"], px, off[1] / (Hh / px), (off[1] + 1) / (Hh / px))
    out, alpha = np.zeros((Hh, W, 3)), np.zeros((Hh, W))

    def over(c, a):
        nonlocal out, alpha
        na = a + alpha * (1 - a)
        out = (np.asarray(c) * a[..., None] + out * (alpha * (1 - a))[..., None]) / np.maximum(na, 1e-6)[..., None]
        alpha = na
    solid = np.clip(gaussian_filter(A, 1.2) * 1.8, 0, 1)
    rim = np.clip(gaussian_filter(maximum_filter(solid, int(px * 0.045)), 1.2) * 1.15, 0, 1)
    deep = int(px * 0.095)  # толщина букв: торец уходит вправо вниз
    for i in range(deep + 1, 0, -1):
        over(look["rim"], shift(rim, (i * 0.95, i * 0.62), order=1))
    over(look["rim"], rim)
    for i in range(deep, 0, -1):
        k = 1.35 - 0.75 * i / deep
        over(np.clip(np.array(look["edge"]) * k, 0, 255), shift(solid, (i * 0.95, i * 0.62), order=1))
    over(rgb, A)
    rgba = np.dstack([out, alpha * 255]).clip(0, 255).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    box = im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
    # место базовой точки буквы (левый верх клетки) внутри вырезанного куска
    return im.crop(box), (off[0] * px - box[0], off[1] * px - box[1]), w


def swash(look, rng, w=1024, h=512):
    """Подложка: три широких мазка разбавленной краской."""
    H, A = np.zeros((h, w)), np.zeros((h, w))
    px = h
    for y0, y1, x0, x1 in ((0.27, 0.20, 0.10, 1.90), (0.80, 0.74, 1.86, 0.22), (0.52, 0.48, 0.05, 1.95)):
        stroke(H, A, [(x0, y0), (1.0, (y0 + y1) / 2 - 0.02), (x1, y1)], rng, px, (0, 0), dry=0.95, width=0.36)
    rgb = lit(H, [look["back"], [c * 0.62 for c in look["back"]]], px, 0, 1)
    return Image.fromarray(np.dstack([rgb, np.clip(A, 0, 1) * 235]).clip(0, 255).astype(np.uint8), "RGBA")


def pack(items, width):
    """Полками, от высоких к низким."""
    order = sorted(range(len(items)), key=lambda i: -items[i].height)
    x = y = row = 0
    at = [None] * len(items)
    for i in order:
        im = items[i]
        if x + im.width > width:
            x, y, row = 0, y + row + 3, 0
        at[i] = (x, y)
        x += im.width + 3
        row = max(row, im.height)
    return at, y + row


def make(name, out):
    look = SIGNS[name]
    rec = {}
    for lang in ("ru", "en"):
        rng = np.random.default_rng(look["seed"] + (100 if lang == "en" else 0))
        cut = [(row, letter(ch, look, rng)) for row, word in enumerate(look[lang]) for ch in word]
        imgs = [c[1][0] for c in cut]
        k = 1.0
        while True:  # в картинку 1024×1024 (больше Roblox не хранит)
            sized = [im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS) for im in imgs]
            at, high = pack(sized, 1024)
            if high <= 1024:
                break
            k *= 0.97
        sheet = Image.new("RGBA", (1024, 1024), (*look["rim"], 0))
        letters, pen, prev = [], 0.0, None
        for (row, (im, base, w)), s, (x, y) in zip(cut, sized, at):
            sheet.paste(s, (x, y))
            if row != prev:
                pen, prev = 0.0, row
            letters.append({"row": row + 1, "rect": [x, y, s.width, s.height], "at": [round(pen - base[0] / PX, 4), round(-base[1] / PX, 4)],
                            "size": [round(im.width / PX, 4), round(im.height / PX, 4)]})
            pen += w + 0.055
        widths = [round(sum(G[c][0] + 0.055 for c in word) - 0.055, 4) for word in look[lang]]
        path = os.path.join(out, "%s_%s.png" % (name, lang))
        sheet.save(path)
        rec[lang] = {"file": path, "letters": letters, "widths": widths}
        print(path, "масштаб %.2f" % k)
    path = os.path.join(out, name + "_back.png")
    swash(look, np.random.default_rng(look["seed"] + 7)).save(path)
    rec["back"] = {"file": path}
    return rec


def preview(rec, lang, out):
    """Обе строки вместе, как их поставит игра."""
    s = 170
    im = Image.new("RGBA", (int(s * 8.6), int(s * 3.4)), (150, 120, 90, 255))
    back = Image.open(rec["back"]["file"]).resize((int(s * 8.3), int(s * 3.2)))
    im.alpha_composite(back, (int(s * 0.1), int(s * 0.1)))
    sheet = Image.open(rec[lang]["file"])
    for l in rec[lang]["letters"]:
        k = 0.98 if l["row"] == 1 else 1.18
        wd = rec[lang]["widths"][l["row"] - 1] * k
        x = 4.3 - wd / 2 + l["at"][0] * k
        y = (0.42 if l["row"] == 1 else 1.68) + l["at"][1] * k
        x0, y0, w, h = l["rect"]
        g = sheet.crop((x0, y0, x0 + w, y0 + h)).resize((int(l["size"][0] * k * s), int(l["size"][1] * k * s)), Image.LANCZOS)
        im.alpha_composite(g, (max(0, int(x * s)), max(0, int(y * s))))
    im.convert("RGB").save(out)


def upload_all(rec):
    """Загружает картинки (одинаковые второй раз не грузит, номера в assets.json) и пишет src/shared/BossSigns.lua."""
    sys.path.insert(0, os.path.join(ROOT, "tools", "textures"))
    from upload_textures import upload
    book = os.path.join(HERE, "assets.json")
    ids = json.load(open(book)) if os.path.exists(book) else {}

    def put(path):
        name = os.path.basename(path)[:-4]
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") != sha:
            asset, state = upload(path, "sign_" + name)
            ids[name] = {"id": asset, "sha": sha}
            json.dump(ids, open(book, "w"), indent=1, sort_keys=True)
            print(name, asset, state, flush=True)
        return ids[name]["id"]

    num = lambda v: "{ " + ", ".join("%g" % x for x in v) + " }"
    lines = ['-- ModuleScript "BossSigns" -> ReplicatedStorage.Shared',
             "-- Имена боссов малярной кистью. Файл пишет tools/lettering/brush.py --upload, руками не править.",
             "-- Буква: строка, вырез в картинке { x, y, ширина, высота }, место и размер в высотах буквы. widths — ширина строк.",
             "return {"]
    for name, r in sorted(rec.items(), key=lambda kv: SIGNS[kv[0]]["level"]):
        lines.append("\t[%d] = { -- %s" % (SIGNS[name]["level"], " ".join(SIGNS[name]["ru"])))
        lines.append('\t\tback = "rbxassetid://%d",' % put(r["back"]["file"]))
        for lang in ("ru", "en"):
            lines.append('\t\t%s = {\n\t\t\timage = "rbxassetid://%d", widths = %s, letters = {' % (lang, put(r[lang]["file"]), num(r[lang]["widths"])))
            for l in r[lang]["letters"]:
                lines.append("\t\t\t\t{ row = %d, rect = %s, at = %s, size = %s }," % (l["row"], num(l["rect"]), num(l["at"]), num(l["size"])))
            lines.append("\t\t\t},\n\t\t},")
        lines.append("\t},")
    open(os.path.join(ROOT, "src", "shared", "BossSigns.lua"), "w", encoding="utf-8").write("\n".join(lines + ["}", ""]))


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    names = [a for a in sys.argv[2:] if not a.startswith("--")] or list(SIGNS)
    rec = {n: make(n, out) for n in names}
    for n in names:
        for lang in ("ru", "en"):
            preview(rec[n], lang, os.path.join(out, "%s_%s_preview.png" % (n, lang)))
    if "--upload" in sys.argv:
        upload_all(rec)
