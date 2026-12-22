"""Рисует, как боссы Коридора спят, встают и ревут, на подробных моделях (tools/hdcloud/creep_sculpt.py), без Studio.

    python3 tests/preview/bosses.py ПАПКА_МОДЕЛЕЙ out.png [--only Creep_Golem,...]

Позы берутся из настоящего src/shared/TrialBosses.lua. Для каждой печатает, насколько модель ушла в пол.
"""
import argparse, os, subprocess, sys, tempfile

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from creeps import draw, skin  # noqa: E402
from rigpose import ROOT, LUAU, Rig  # noqa: E402

# модель: облик и высота центра туловища над полом (Server/Trials/Monsters)
LOOKS = {"Creep_Wolf": ("wolf", 2.2), "Creep_WolfLeader": ("wolf", 2.2), "Creep_Boar": ("boar", 2.05),
         "Creep_Golem": ("golem", 5.4), "Creep_Troll": ("troll", 5.0)}


def frames(look, height):
    src = [open(os.path.join(ROOT, "tests/preview/shim.luau"), encoding="utf8").read(),
           "local LOOK, HEIGHT = %r, %s" % (look, height),
           "local __B = (function()\n%s\nend)()\nlocal function require() return __B end" % open(os.path.join(ROOT, "src/shared/TrialBosses.lua"), encoding="utf8").read(),
           open(os.path.join(ROOT, "tests/preview/bosses.luau"), encoding="utf8").read()]
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
        f.write("\n".join(src))
    res = subprocess.run([LUAU, f.name], capture_output=True, text=True)
    os.remove(f.name)
    if res.returncode:
        sys.exit(res.stdout + res.stderr)
    for line in res.stdout.splitlines():
        if "|" not in line:
            continue
        label, rest = line.split("|", 1)
        mats = {}
        for part in rest.split(";"):
            b, *nums = part.split()
            v = np.array(nums, float)
            M = np.eye(4)
            M[:3, 3], M[:3, :3] = v[:3], v[3:].reshape(3, 3)
            mats[b] = M
        yield label, mats


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--only", default="")
    ap.add_argument("--size", type=int, default=300)
    a = ap.parse_args()
    rows, bad = [], []
    for name in [n for n in LOOKS if not a.only or n in a.only.split(",")]:
        rig = Rig(os.path.join(a.src, name, "model.glb"))
        look, height = LOOKS[name]
        sc = a.size * 0.55 / max(np.ptp(rig.P[:, 1]), np.ptp(rig.P[:, 2]))
        row = []
        for label, mats in frames(look, height):
            V = skin(rig, mats)
            low = V[:, 1].min()
            print("%-17s %-9s нижняя точка %+.2f, верхняя %.2f" % (name, label, low, V[:, 1].max()))
            if low < -0.55 or low > 0.5:
                bad.append("%s %s %+.2f" % (name, label, low))
            im = draw(rig, V, -38, 12, a.size, sc, 0)
            ImageDraw.Draw(im).text((6, 4), name + " " + label, fill=(20, 20, 20))
            row.append(im)
        rows.append(row)
    sheet = Image.new("RGB", (a.size * max(map(len, rows)), a.size * len(rows)))
    for y, row in enumerate(rows):
        for x, im in enumerate(row):
            sheet.paste(im, (x * a.size, y * a.size))
    sheet.save(a.out)
    if bad:
        sys.exit("не на полу: " + "; ".join(bad))
