"""Рисует кадры движений способностей (src/shared/SkillPoses.lua) на фигуре из блоков R15, без Studio.

    LUAU=путь/luau python3 tests/preview/skillposes.py out.png
"""
import os, subprocess, sys, tempfile

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
COL = {"mage": (120, 140, 255), "rogue": (120, 220, 120), "necro": (190, 110, 200), "down": (230, 190, 90)}
CUBE = np.array([[x, y, z] for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)])
FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
W, H, S = 230, 250, 24


def view():
    a, b = np.radians(215), np.radians(14)  # герой смотрит в -Z: вид спереди сбоку
    Ry = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    return np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]]) @ Ry


def cell(title, parts):
    im = Image.new("RGB", (W, H), (150, 178, 118))
    d = ImageDraw.Draw(im)
    V, polys = view(), []
    at = lambda P: (W / 2 + P[0] * S, H * 0.8 - P[1] * S)
    g = [V @ np.array(p) for p in ((-4, 0, -4), (4, 0, -4), (4, 0, 4), (-4, 0, 4))]
    d.polygon([at(p) for p in g], fill=(120, 150, 95))
    base = COL[title.split()[0]]
    for n, v in parts:
        pos, R, size = v[:3], np.array(v[3:12]).reshape(3, 3).T, v[12:]
        P = (CUBE * size) @ R.T + pos
        c = {"Head": (240, 205, 160), "W": (225, 230, 240), "G": (200, 160, 70), "O": (210, 225, 255)}.get(n, base)
        if n[0] == "L" and n != "LowerTorso":
            c = tuple(int(x * .75) for x in c)
        X = P @ V.T
        for f in FACES:
            q = X[list(f)]
            nrm = np.cross(q[1] - q[0], q[2] - q[0])
            if (q.mean(0) - X.mean(0)) @ nrm < 0:
                nrm = -nrm
            if nrm[2] <= 0:
                continue
            nrm /= np.linalg.norm(nrm)
            k = 0.55 + 0.45 * max(0, nrm @ np.array([-.4, .75, .5]))
            polys.append((q[:, 2].mean(), [at(p) for p in q], tuple(int(x * k) for x in c)))
    for _, q, c in sorted(polys, key=lambda p: p[0]):
        d.polygon(q, fill=c, outline=(40, 40, 50))
    d.text((6, 5), title, fill=(20, 20, 20))
    return im


def main():
    read = lambda *p: open(os.path.join(HERE, *p), encoding="utf8").read()
    with tempfile.NamedTemporaryFile("w", suffix=".luau", encoding="utf8") as f:
        f.write(read("shim.luau") + "\nlocal P = (function()\n" + read("..", "..", "src", "shared", "SkillPoses.lua") + "\nend)()\n" + read("skillposes.luau"))
        f.flush()
        out = subprocess.run([os.environ.get("LUAU", "luau"), f.name], capture_output=True, text=True)
    if out.returncode:
        sys.exit(out.stdout[-2000:] + out.stderr)
    frames = []
    for line in out.stdout.splitlines():
        if line.startswith("FRAME "):
            frames.append((line[6:], []))
        elif frames:
            w = line.split()
            frames[-1][1].append((w[0], np.array(w[1:], float)))
    cols = 10
    page = Image.new("RGB", (W * cols, H * ((len(frames) + cols - 1) // cols)))
    for i, f in enumerate(frames):
        page.paste(cell(*f), (i % cols * W, i // cols * H))
    page.save(sys.argv[1])
    print("кадров:", len(frames))


if __name__ == "__main__":
    main()
