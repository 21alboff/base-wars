"""Рисует значки мини-карты (башни, лагеря, герои, фронт) одной картинкой 256×256: 4×4 клетки по 64.

Запуск: python3 tools/minimap/make_marks.py ПАПКА   → MinimapMarks.png
Клетка (столбец, ряд) каждого значка записана в MARK в src/client/BattleMap.client.lua.
Нижний ряд — ровная белая полоса во всю ширину: из неё тянутся линии (цвет даёт ImageColor3, края сглажены).
"""
import os, sys
from PIL import Image, ImageDraw

CELL, SS = 64, 8
US, THEM = (74, 155, 255), (255, 90, 72)
INK, WHITE, GOLD, BROWN = (17, 19, 31), (255, 255, 255), (255, 197, 61), (58, 36, 8)
MINE = (255, 225, 74)


def cell():
    im = Image.new("RGBA", (CELL * SS, CELL * SS), INK + (0,))
    d = ImageDraw.Draw(im)
    p = lambda pts: [((x + 32) * SS, (y + 32) * SS) for x, y in pts]
    return im, d, p


def ring(d, r, c):
    d.ellipse([(32 - r) * SS, (32 - r) * SS, (32 + r) * SS, (32 + r) * SS], fill=c + (255,))


def poly(d, p, pts, fill, edge, w):
    """Многоугольник с обводкой толщиной w и круглыми углами"""
    q = p(pts)
    d.line(q + q[:2], fill=edge + (255,), width=int(2 * w * SS), joint="curve")
    for x, y in q:
        d.ellipse([x - w * SS, y - w * SS, x + w * SS, y + w * SS], fill=edge + (255,))
    d.polygon(q, fill=fill + (255,))


def tower_us():
    im, d, p = cell()
    for r, c, k in ((24, INK, 8), (21, WHITE, 7), (15, US, 3)):
        d.rounded_rectangle([(32 - r) * SS, (32 - r) * SS, (32 + r) * SS, (32 + r) * SS], k * SS, fill=c + (255,))
    return im


def tower_them():
    im, d, p = cell()
    dia = lambda r: [(0, -r), (r, 0), (0, r), (-r, 0)]
    poly(d, p, dia(21), INK, INK, 7)
    poly(d, p, dia(20), THEM, WHITE, 5)
    return im


def cross(im_d_p, c, w, r):
    _, d, p = im_d_p
    for a in ([(-r, -r), (r, r)], [(r, -r), (-r, r)]):
        q = p(a)
        d.line(q, fill=c + (255,), width=int(w * SS))
        for x, y in q:
            d.ellipse([x - w * SS / 2, y - w * SS / 2, x + w * SS / 2, y + w * SS / 2], fill=c + (255,))


def tower_down(turned):
    """Разрушенная башня: пустой квадрат (у врага он стоит ромбом), внутри лёгкая тень"""
    im, d, p = cell()
    for r, c, a, k in ((21, INK, 255, 6), (18, WHITE, 255, 5), (13, INK, 255, 2), (11, INK, 120, 1)):
        d.rounded_rectangle([(32 - r) * SS, (32 - r) * SS, (32 + r) * SS, (32 + r) * SS], k * SS, fill=c + (a,))
    return im.rotate(45, resample=Image.BICUBIC) if turned else im


def front(sign, c):
    im, d, p = cell()
    tri = [(sign * 15, 0), (-sign * 14, -19), (-sign * 14, 19)]
    poly(d, p, tri, INK, INK, 8)
    poly(d, p, tri, c, WHITE, 5)
    return im


def camp(fill, edge, w):
    im, d, p = cell()
    ring(d, 24, edge)
    ring(d, 24 - w, fill)
    return im


def me():
    """Вы: стрелка вверх, поворот даёт Rotation"""
    im, d, p = cell()
    a = [(0, -20), (15, 17), (0, 9), (-15, 17)]
    poly(d, p, a, INK, INK, 9)
    poly(d, p, a, MINE, WHITE, 3)
    return im


def hero(c, enemy):
    t = cell()
    ring(t[1], 28, INK)
    ring(t[1], 25, WHITE)
    ring(t[1], 20, c)
    if enemy:
        cross(t, WHITE, 6, 8)
    else:
        ring(t[1], 7, WHITE)
    return t[0]


def bar():
    im = Image.new("RGBA", (4 * CELL * SS, CELL * SS), WHITE + (0,))
    ImageDraw.Draw(im).rectangle([0, 16 * SS, 4 * CELL * SS, 48 * SS - 1], fill=WHITE + (255,))
    return im


def main(folder):
    sheet = Image.new("RGBA", (4 * CELL, 4 * CELL), WHITE + (0,))
    rows = [
        [tower_us(), tower_them(), tower_down(False), me()],
        [front(1, US), front(-1, THEM), hero(US, False), hero(THEM, True)],
        [camp(GOLD, BROWN, 6), camp((42, 46, 60), (170, 170, 187), 5), camp((150, 126, 92), (222, 208, 184), 5), tower_down(True)],
        [bar()],
    ]
    for y, row in enumerate(rows):
        for x, im in enumerate(row):
            sheet.paste(im.resize((im.width // SS, CELL), Image.BOX), (x * CELL, y * CELL))
    sheet.save(os.path.join(folder, "MinimapMarks.png"))


if __name__ == "__main__":
    main(sys.argv[1])
