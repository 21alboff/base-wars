"""Превью мини-карты и полосы силы (src/client/BattleMap.client.lua) без Studio.

Склеивает заглушку 2D-интерфейса, сам скрипт и сценарий боя, гоняет в luau, рисует PNG.
Остальной интерфейс матча (панель армии, плашка хода, умения, кнопки боя) нарисован серыми
плашками по координатам из их скриптов, чтобы видеть, что ничего не перекрыто.

Запуск:  python3 tests/preview/battlemap.py <phone|tablet|desktop> <выход.png> [--big] [--side 2] [--bg картинка.jpg] [--seconds 172]
Нужны luau (в PATH или LUAU=...) и Pillow.
"""
import json, os, re, subprocess, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LUAU = os.environ.get("LUAU", "luau")
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
SS = int(os.environ.get("SS", "2"))  # рисуем вдвое крупнее и уменьшаем: ровные края

SCREENS = {"phone": (640, 360, True), "tablet": (1024, 768, True), "desktop": (1280, 720, False)}


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


def bundle(mode, side, big, seconds):
    w, h, touch = SCREENS[mode]
    head = "local SCREEN_W, SCREEN_H, TOUCH, SIDE, BIG, TOTAL_SECONDS = %d, %d, %s, %d, %s, %d\n" % (
        w, h, "true" if touch else "false", side, "true" if big else "false", seconds)
    uifit = read("src/client/UiFit.lua")
    client = read("src/client/BattleMap.client.lua")
    return "\n".join([
        head,
        read("tests/preview/battlemap_shim.luau"),
        "UiFitReal = (function()\n" + uifit + "\nend)()",
        "ThemeReal = (function()\n" + read("src/client/Theme.lua") + "\nend)()",
        "CoreCornerReal = (function()\n" + read("src/client/CoreCorner.lua") + "\nend)()",
        "do\n" + client + "\nend",
        read("tests/preview/battlemap_driver.luau"),
    ])


def run(mode, side, big, seconds):
    path = os.path.join(ROOT, "tests", "preview", "_battlemap_bundle_%d.luau" % os.getpid())
    with open(path, "w", encoding="utf-8") as f:
        f.write(bundle(mode, side, big, seconds))
    try:
        res = subprocess.run([LUAU, path], capture_output=True, text=True, cwd=ROOT)
    finally:
        os.remove(path)
    if res.returncode != 0:
        sys.stderr.write(res.stdout[-3000:] + res.stderr[-3000:])
        raise SystemExit("luau упал")
    items = []
    for line in res.stdout.splitlines():
        if line.startswith("I\t"):
            p = line.split("\t")
            items.append(dict(img=p[6], x=float(p[1]), y=float(p[2]), w=float(p[3]), h=float(p[4]), rot=float(p[5]),
                              rect=[float(v) for v in p[7:11]], tint=rgb(p[11]), a=1 - float(p[12])))
            continue
        if not line.startswith("G\t"):
            continue
        p = line.split("\t")
        items.append(dict(
            x=float(p[1]), y=float(p[2]), w=float(p[3]), h=float(p[4]), rot=float(p[5]),
            bg=p[6], bgt=float(p[7]), corner=int(float(p[8])), stroke=p[9], strokeT=float(p[10]),
            tc=p[11], ts=int(float(p[12])), xa=p[13], ya=p[14], scaled=p[15] == "1",
            text=p[16].replace("\\n", "\n") if len(p) > 16 else ""))
    return items


def check(items, W, H, big):
    """Карта на месте: поле целиком на экране, на нём стоят метки (отчёт dot 239: выключенная карта проходила молча)."""
    ids = json.load(open(os.path.join(ROOT, "tools", "textures", "assets.json")))
    pics = {name: [i for i in items if i.get("img", "").endswith("/%s" % ids[name]["id"]) and i["a"] > 0]
            for name in ("MinimapField", "MinimapMarks")}
    fields = pics["MinimapField"]
    if len(fields) < (2 if big else 1):
        raise SystemExit("проверка не удалась: на экране нет " + ("большой карты" if fields else "мини-карты"))
    for f in fields:
        if f["w"] < 100 or f["x"] < 0 or f["y"] < 0 or f["x"] + f["w"] > W or f["y"] + f["h"] > H:
            raise SystemExit("проверка не удалась: карта мала или вылезла за экран")
    if len(pics["MinimapMarks"]) < 50:
        raise SystemExit("проверка не удалась: на карте только %d меток" % len(pics["MinimapMarks"]))


def rgb(s, default=(255, 255, 255)):
    if s == "-" or not s:
        return default
    return tuple(int(v) for v in s.split(","))


_fonts = {}


def font(size):
    size = max(6, int(size * SS))
    if size not in _fonts:
        _fonts[size] = ImageFont.truetype(FONT, size)
    return _fonts[size]


def rich(text, base):
    """Разбор <font color="#RRGGBB">…</font>: список (кусок, цвет)."""
    out = []
    pos = 0
    for m in re.finditer(r'<font color="#([0-9A-Fa-f]{6})">(.*?)</font>', text):
        if m.start() > pos:
            out.append((text[pos:m.start()], base))
        c = m.group(1)
        out.append((m.group(2), (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16))))
        pos = m.end()
    if pos < len(text):
        out.append((text[pos:], base))
    return out


def layout_lines(runs, f, maxw):
    """Перенос по словам: список строк, строка — список (слово, цвет)."""
    lines, cur, curw = [], [], 0
    space = f.getlength(" ")
    for chunk, color in runs:
        parts = chunk.split("\n")
        for pi, part in enumerate(parts):
            if pi > 0:
                lines.append(cur)
                cur, curw = [], 0
            for word in part.split(" "):
                if word == "":
                    continue
                ww = f.getlength(word)
                if cur and maxw and curw + space + ww > maxw:
                    lines.append(cur)
                    cur, curw = [], 0
                cur.append((word, color))
                curw += (space if len(cur) > 1 else 0) + ww
    lines.append(cur)
    return lines


def draw_text(img, it):
    if not it["text"]:
        return
    base = rgb(it["tc"])
    runs = rich(it["text"], base)
    x, y, w, h = it["x"] * SS, it["y"] * SS, it["w"] * SS, it["h"] * SS
    size = it["ts"]
    while True:
        f = font(size)
        lines = layout_lines(runs, f, 0 if it.get("nowrap") else w)
        lh = f.getbbox("Ay")[3] + 2 * SS
        if not it["scaled"] or len(lines) * lh <= h or size <= 8:
            break
        size -= 1
    d = ImageDraw.Draw(img)
    total = len(lines) * lh
    if it["ya"].endswith("Top"):
        cy = y
    else:
        cy = y + (h - total) / 2
    space = f.getlength(" ")
    for line in lines:
        lw = sum(f.getlength(wd) for wd, _ in line) + space * max(0, len(line) - 1)
        if it["xa"].endswith("Left"):
            cx = x
        elif it["xa"].endswith("Right"):
            cx = x + w - lw
        else:
            cx = x + (w - lw) / 2
        for wd, color in line:
            d.text((cx + 1, cy + 1), wd, font=f, fill=(0, 0, 0, 150))
            d.text((cx, cy), wd, font=f, fill=color + (255,))
            cx += f.getlength(wd) + space
        cy += lh


def draw_box(img, it):
    x, y, w, h = it["x"] * SS, it["y"] * SS, it["w"] * SS, it["h"] * SS
    if w <= 0 or h <= 0:
        return
    alpha = int(255 * (1 - it["bgt"]))
    has_stroke = it["stroke"] != "-"
    if alpha <= 0 and not has_stroke:
        return
    r = min(it["corner"] * SS, w / 2, h / 2)
    pad = int(it["strokeT"] * SS) + 2
    layer = Image.new("RGBA", (int(w) + 2 * pad, int(h) + 2 * pad), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    box = [pad, pad, pad + w - 1, pad + h - 1]
    fill = rgb(it["bg"]) + (alpha,) if alpha > 0 else None
    d.rounded_rectangle(box, radius=r, fill=fill,
                        outline=(rgb(it["stroke"]) + (220,)) if has_stroke else None,
                        width=max(1, int(it["strokeT"] * SS)) if has_stroke else 0)
    if abs(it["rot"]) > 0.01:
        layer = layer.rotate(-it["rot"], resample=Image.BICUBIC, expand=True)
    cx, cy = x + w / 2, y + h / 2
    img.alpha_composite(layer, (int(cx - layer.width / 2), int(cy - layer.height / 2)))


_pics = {}


def picture(ref):
    """Файл картинки по номеру: наши из tools/minimap, остальные из папки BATTLEMAP_ICONS (номер.png), если есть"""
    if ref not in _pics:
        num, im = ref.split("//")[-1], None
        ids = json.load(open(os.path.join(ROOT, "tools", "textures", "assets.json")))
        for name in ("MinimapField", "MinimapMarks"):
            if str(ids[name]["id"]) == num:
                im = Image.open(os.path.join(ROOT, "tools", "minimap", name + ".png")).convert("RGBA")
        extra = os.path.join(os.environ.get("BATTLEMAP_ICONS", ""), num + ".png")
        if im is None and os.path.exists(extra):
            im = Image.open(extra).convert("RGBA")
        _pics[ref] = im
    return _pics[ref]


def draw_image(img, it):
    src = picture(it["img"]) if it["img"] else None
    w, h = round(it["w"] * SS), round(it["h"] * SS)
    if src is None or w < 1 or h < 1:
        return
    x, y, rw, rh = it["rect"]
    if rw > 0:
        src = src.crop((int(x), int(y), int(x + rw), int(y + rh)))
    im = src.resize((w, h), Image.LANCZOS)
    r, g, b, a = im.split()
    t = it["tint"]
    im = Image.merge("RGBA", (r.point(lambda v: v * t[0] // 255), g.point(lambda v: v * t[1] // 255),
                              b.point(lambda v: v * t[2] // 255), a.point(lambda v: int(v * it["a"]))))
    if abs(it["rot"]) > 0.01:
        im = im.rotate(-it["rot"], resample=Image.BICUBIC, expand=True)
    cx, cy = (it["x"] + it["w"] / 2) * SS, (it["y"] + it["h"] / 2) * SS
    img.alpha_composite(im, (max(0, int(cx - im.width / 2)), max(0, int(cy - im.height / 2))))


def placeholders(mode, W, H):
    """Остальной интерфейс матча по координатам из его скриптов (верхняя полоса Roblox 36 пикселей)."""
    top = 36
    out = []
    if mode == "phone":
        out += [
            ((8, top + 8, 240, 77), "Армия и казна"),
            ((8, top + 90, 150, 32), "Графика"),
            ((256, top + 4, W - 264, 28), "Ход 2 · волна 3 · 0:24"),
            ((180, top + 128, 32, 32), "баф"),
            ((W - 12 - 210, top + (H - top) - 176 - 67, 210, 67), "Умения Q W E"),
            ((W - 160, H - 222, 56, 56), "Зелье"),
            ((W - 96, H - 222, 56, 56), "Казна"),
            ((W - 170, H - 150, 80, 80), "Удар"),
            ((W - 80, H - 100, 70, 70), "Прыжок"),
        ]
        circles = [((30, H - 140, 120, 120), "джойстик")]
    elif mode == "tablet":
        out += [
            ((W / 2 - 310, top + 8, 620, 104), "Ход, башни, сообщения"),
            ((10, H - 144, 300, 134), "Армия и казна"),
            ((252, top + 120, 32, 32), "баф"),
            ((W - 314, top + (H - top) * 0.4 - 15, 170, 30), ""),
            ((W - 12 - 300, H - 280, 300, 96), "Умения Q W E"),
            ((W - 160, H - 222, 56, 56), "Зелье"),
            ((W - 96, H - 222, 56, 56), "Казна"),
            ((W - 170, H - 150, 80, 80), "Удар"),
        ]
        circles = [((40, H - 330, 140, 140), "джойстик")]
    else:
        out += [
            ((W / 2 - 310, top + 8, 620, 104), "Ход, башни, сообщения"),
            ((10, H - 144, 300, 134), "Армия и казна"),
            ((W / 2 - 150, H - 128, 300, 22), "Уровень героя"),
            ((W / 2 - 150, H - 102, 300, 96), "Умения Q W E"),
            ((W - 178, top + (H - top) * 0.4 - 15, 170, 30), "Графика"),
        ]
        circles = []
    return out, circles


def main():
    args = sys.argv[1:]
    mode, out = args[0], args[1]
    big = "--big" in args
    side = int(args[args.index("--side") + 1]) if "--side" in args else 1
    bg = args[args.index("--bg") + 1] if "--bg" in args else None
    seconds = int(args[args.index("--seconds") + 1]) if "--seconds" in args else 172
    W, H, _ = SCREENS[mode]
    items = run(mode, side, big, seconds)
    check(items, W, H, big)
    if bg:
        back = Image.open(bg).convert("RGB")
        scale = max(W * SS / back.width, H * SS / back.height)
        back = back.resize((int(back.width * scale) + 1, int(back.height * scale) + 1), Image.LANCZOS)
        # фон размыт и притушен: на снимке свой старый интерфейс, он не должен путать
        back = back.crop((0, 0, W * SS, H * SS)).filter(ImageFilter.GaussianBlur(5 * SS)).convert("RGBA")
        back.alpha_composite(Image.new("RGBA", back.size, (0, 0, 0, 60)))
    else:
        back = Image.new("RGBA", (W * SS, H * SS), (70, 96, 70, 255))
    img = back
    d = ImageDraw.Draw(img)
    # верхняя полоса Roblox
    d.rectangle([0, 0, W * SS, 36 * SS], fill=(0, 0, 0, 90))
    boxes, circles = placeholders(mode, W, H)
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(over)
    for (x, y, w, h), label in boxes:
        od.rounded_rectangle([x * SS, y * SS, (x + w) * SS, (y + h) * SS], radius=8 * SS, fill=(40, 40, 48, 150),
                             outline=(200, 200, 210, 160), width=SS)
        if label:
            f = font(11)
            lw = f.getlength(label)
            od.text(((x + w / 2) * SS - lw / 2, (y + h / 2 - 7) * SS), label, font=f, fill=(225, 225, 230, 220))
    for (x, y, w, h), label in circles:
        od.ellipse([x * SS, y * SS, (x + w) * SS, (y + h) * SS], outline=(230, 230, 230, 170), width=2 * SS, fill=(30, 30, 30, 60))
        f = font(11)
        od.text(((x + w / 2) * SS - f.getlength(label) / 2, (y + h / 2 - 7) * SS), label, font=f, fill=(235, 235, 235, 210))
    img.alpha_composite(over)
    if big:
        dim = Image.new("RGBA", img.size, (0, 0, 0, 70))
        img.alpha_composite(dim)
    for it in items:
        if "img" in it:
            draw_image(img, it)
            continue
        draw_box(img, it)
        draw_text(img, it)
    img = img.convert("RGB").resize((W * 2, H * 2) if SS > 2 else img.size, Image.LANCZOS)
    img.save(out)
    print("сохранено", out, "элементов:", len(items))


if __name__ == "__main__":
    main()
