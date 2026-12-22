"""Лепит птиц лобби кодом, без Meshy и без кредитов: голубь (ходит и клюёт на площади) и чайка (летает над ущельем).

    python3 tools/hdcloud/bird_sculpt.py --out ПАПКА [--sheet out.png] [--size 512]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/birds.json --out ПАПКА     # в Roblox и HDAssets.lua

Птица смотрит в -Z, лапы на y = 0. Каждая — три меша: тело со сложенными крыльями и два расправленных крыла,
которые видно только в полёте (плечо крыла в точке SHOULDER). Габариты пишутся в src/shared/BirdShapes.lua,
двигает птиц src/client/LobbyLife.client.lua.
"""
import argparse, multiprocessing, os

import numpy as np

from creep_sculpt import ROOT, Sculpt, bake, cone, ell, mix, noise, rot, step
from weapon_sculpt import write_glb

SHOULDER = (0.3, 1.32, -0.35)  # правое плечо, левое зеркально; то же число в LobbyLife.client.lua


def sculpt(tris):
    return Sculpt({"Body": (0, 0, 0)}, -1.3, 0.04, tris, top_light=0.2)


def body(gull):
    base, back = ("F4F2EC", "A9B2BC") if gull else ("8E99AC", "A7B0C0")
    head, tail = ("F7F5F0", "F2F0EA") if gull else ("5F6B84", "6B7488")
    beak, leg = ("F0B030", "E8A050") if gull else ("4A4650", "D0605A")
    s = 0.86 if gull else 1.0  # чайка стройнее
    m = sculpt(1100)
    m.add(ell((0, 1.05, 0.05), (0.52 * s, 0.5 * s, 0.95), rot(12, 0, 0)), "Body", base, 0.1)
    m.add(ell((0, 1.12, -0.5), (0.45 * s, 0.48 * s, 0.5)), "Body", base, 0.3)          # грудь
    m.add(cone((0, 1.35, -0.68), (0, 1.86, -0.86), 0.29 * s, 0.2), "Body", head, 0.25)   # шея
    m.add(ell((0, 1.98, -0.94), (0.24, 0.24, 0.29)), "Body", head, 0.1)
    m.add(cone((0, 1.95, -1.15), (0, 1.88, -1.46 - 0.12 * gull), 0.085, 0.025), "Body", beak, 0.03, 0.01)
    if not gull:
        m.add(ell((0, 2.02, -1.2), (0.07, 0.05, 0.07)), "Body", "E6E2DC", 0.02, 0.01)    # восковица
    m.add(ell((0, 0.92, 1.25), (0.3, 0.07, 0.62), rot(12, 0, 0)), "Body", tail, 0.18)
    for x in (-1, 1):
        # сложенное крыло лежит на боку, конец сходится к хвосту
        m.add(ell((x * 0.44 * s, 1.14, 0.22), (0.13, 0.34, 0.86), rot(14, x * -9, 0)), "Body", back, 0.06)
        m.add(ell((x * 0.24, 1.03, 1.12), (0.1, 0.12, 0.5), rot(14, x * -9, 0)), "Body", "4A4E5C", 0.08)
        m.add(ell((x * 0.215, 2.03, -1.02), (0.045, 0.06, 0.06)), "Body", "20181A" if gull else "E07A30", 0.0, 0.006)
        m.add(cone((x * 0.2, 0.62, 0.02), (x * 0.22, 0.06, -0.06), 0.075, 0.05), "Body", leg, 0.05, 0.012)
        for a in (-0.16, 0, 0.16):
            m.add(cone((x * 0.22, 0.05, -0.04), (x * 0.22 + a, 0.04, -0.3), 0.045, 0.03), "Body", leg, 0.03, 0.012)

    def paint(P, N, col, near):
        col = col.copy()
        if not gull:
            # переливы на шее: зелёный сверху, сиреневый ниже
            neck = step(-0.35, -0.6, P[:, 2]) * step(1.12, 1.3, P[:, 1]) * step(1.86, 1.7, P[:, 1])
            g = step(1.4, 1.62, P[:, 1])[:, None]
            sheen = np.array([0.52, 0.32, 0.52]) * (1 - g) + np.array([0.24, 0.5, 0.42]) * g
            col = col + (sheen - col) * (0.75 * neck)[:, None]
            # две тёмные полосы на сложенном крыле
            u = P[:, 2] + (P[:, 1] - 1.1) * 0.7
            bar = ((np.abs(u - 0.42) < 0.075) | (np.abs(u - 0.74) < 0.085)) & (np.abs(P[:, 0]) > 0.3 * s) & (P[:, 1] > 0.86) & (P[:, 1] < 1.42)
            col[bar] = np.array([0.2, 0.21, 0.27])
        return col * (1 + 0.05 * noise(P, (7, 7, 3), 2)[:, None])
    m.paint = paint
    return m


def wing(gull, s):
    """Расправленное крыло: плечо в нуле, размах вдоль X, маховые перья пальцами на конце. s = 1 правое."""
    L = 2.9 if gull else 2.05
    back = "A9B2BC" if gull else "97A2B4"
    m = sculpt(420)
    c = lambda x, y, z: (x * s, y, z)
    m.add(ell(c(L * 0.24, 0.02, 0.12), (L * 0.32, 0.075, 0.46), rot(0, 0, 0)), "Body", back, 0.1)
    m.add(ell(c(L * 0.56, 0.02, 0.12), (L * 0.3, 0.065, 0.38), rot(0, s * -10, 0)), "Body", back, 0.12)
    n = 3 if gull else 5
    for i in range(n):  # маховые
        t = i / (n - 1)
        a = np.radians((-6 if gull else 2) + (26 if gull else 52) * t)
        r = L * (0.44 - 0.12 * t)
        b = np.array([L * 0.6, 0, 0.02 + 0.22 * t])
        mid = b + np.array([np.cos(a), 0, np.sin(a)]) * r * 0.55
        m.add(ell(c(mid[0], 0.0, mid[2]), (r * 0.6, 0.045, 0.12), rot(0, -s * np.degrees(a), 0)), "Body", "3E424E", 0.05)

    def paint(P, N, col, near):
        col = col.copy()
        x = P[:, 0] * s
        if gull:
            col = mix(col, "2E3038", step(L * 0.8, L * 0.86, x))
        else:
            z = P[:, 2] - 0.02 * x
            col = mix(col, "343846", ((np.abs(z - 0.34) < 0.06) & (x < L * 0.62)).astype(np.float32))
        return col * (1 + 0.07 * noise(P, (3, 7, 9), 4)[:, None])
    m.paint = paint
    return m


PARTS = {}
for kind, gull in (("Pigeon", False), ("Gull", True)):
    PARTS["Bird_%s_Body" % kind] = ("body", gull, 0)
    PARTS["Bird_%s_WingR" % kind] = ("wing", gull, 1)
    PARTS["Bird_%s_WingL" % kind] = ("wing", gull, -1)


def bake_one(job):
    name, size = job
    what, gull, s = PARTS[name]
    m = body(gull) if what == "body" else wing(gull, s)
    V, F = m.mesh()
    V2, F2, UV, vm, img = bake(m, V, F, size)
    return V2, F2, m.grad(V2), UV, img


def write_shapes(shapes):
    with open(os.path.join(ROOT, "src", "shared", "BirdShapes.lua"), "w", encoding="utf8") as f:
        f.write('-- ModuleScript "BirdShapes" -> ReplicatedStorage.Shared\n'
                "-- Габарит частей птиц и его центр: у тела — от точки между лап, у крыльев — от плеча (перед птицы -Z).\n"
                "-- По ним LobbyLife.client.lua собирает птиц. Файл пишет tools/hdcloud/bird_sculpt.py.\n"
                "return {\n")
        for n in sorted(shapes):
            size, mid = shapes[n]
            f.write('\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (n, *size, *mid))
        f.write("}\n")


def sheet(meshes, out):
    """Лист: каждая птица стоя сбоку и спереди и в полёте сверху."""
    from PIL import Image
    S = 420
    page = np.zeros((S * 2, S * 3, 3), np.float32)
    for row, kind in enumerate(("Pigeon", "Gull")):
        for col, (yaw, pitch, fly) in enumerate(((65, 8, False), (20, 12, False), (25, 55, True))):
            T, C, NN = [], [], []
            for part in ("Body", "WingR", "WingL")[:3 if fly else 1]:
                V, F, N, UV, img = meshes["Bird_%s_%s" % (kind, part)]
                off = np.array(SHOULDER) * ((1, 1, 1) if part == "WingR" else (-1, 1, 1)) if part != "Body" else 0
                px = np.clip((UV * (img.shape[0] - 1)).astype(int), 0, img.shape[0] - 1)
                T.append((V + off)[F]); NN.append(N[F]); C.append((img[px[:, 1], px[:, 0]] / 255.0)[F])
            T, C, NN = map(np.concatenate, (T, C, NN))
            R = rot(pitch, 0, 0) @ rot(0, 180 + yaw, 0)
            X, M = (T - [0, 1.1, 0]) @ R.T, NN @ R.T
            s = S / (6.6 if fly else 3.2)
            x, y, z = S / 2 + X[..., 0] * s, S / 2 - X[..., 1] * s, X[..., 2]
            img, zb = np.full((S, S, 3), (0.6, 0.55, 0.46), np.float32), np.full((S, S), -1e9)
            for i in range(len(X)):
                x0, x1 = max(int(x[i].min()), 0), min(int(x[i].max()) + 1, S - 1)
                y0, y1 = max(int(y[i].min()), 0), min(int(y[i].max()) + 1, S - 1)
                det = (x[i, 1] - x[i, 0]) * (y[i, 2] - y[i, 0]) - (x[i, 2] - x[i, 0]) * (y[i, 1] - y[i, 0])
                if x1 < x0 or y1 < y0 or abs(det) < 1e-9:
                    continue
                XX, YY = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
                w1 = ((XX - x[i, 0]) * (y[i, 2] - y[i, 0]) - (x[i, 2] - x[i, 0]) * (YY - y[i, 0])) / det
                w2 = ((x[i, 1] - x[i, 0]) * (YY - y[i, 0]) - (XX - x[i, 0]) * (y[i, 1] - y[i, 0])) / det
                B = np.stack([1 - w1 - w2, w1, w2], -1)
                d = B @ z[i]
                ok = (B.min(-1) >= -1e-3) & (d > zb[y0:y1 + 1, x0:x1 + 1])
                n = B[ok] @ M[i]
                lit = np.clip(n @ np.array([-0.4, 0.6, 0.69]), 0, 1)[:, None]
                img[y0:y1 + 1, x0:x1 + 1][ok] = (B[ok] @ C[i]) * (0.6 + 0.55 * lit)
                zb[y0:y1 + 1, x0:x1 + 1][ok] = d[ok]
            page[row * S:(row + 1) * S, col * S:(col + 1) * S] = img
    Image.fromarray((np.clip(page, 0, 1) * 255).astype(np.uint8)).save(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--sheet")
    ap.add_argument("--size", type=int, default=512)
    a = ap.parse_args()
    with multiprocessing.Pool() as pool:
        meshes = dict(zip(PARTS, pool.map(bake_one, [(n, a.size) for n in PARTS], 1)))
    shapes = {}
    for name, (V, F, N, UV, img) in meshes.items():
        d = os.path.join(a.out, name)
        os.makedirs(d, exist_ok=True)
        write_glb(os.path.join(d, "model.glb"), V, F, N, UV, img)
        lo, hi = V.min(0), V.max(0)
        shapes[name] = (hi - lo, (hi + lo) / 2)
        print("%-20s %5d треуг., %.2f × %.2f × %.2f" % (name, len(F), *(hi - lo)), flush=True)
    write_shapes(shapes)
    if a.sheet:
        sheet(meshes, a.sheet)


if __name__ == "__main__":
    main()
