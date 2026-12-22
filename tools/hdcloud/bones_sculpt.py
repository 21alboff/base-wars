"""Лепит кодом скелета и костяную стену Повелителя мёртвых (как weapon_sculpt.py: без Meshy и без кредитов).

    python3 tools/hdcloud/bones_sculpt.py --out ПАПКА [--sheet out.png] [--only Necro_Wall]
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/bones.json --out ПАПКА      # в Roblox и HDAssets.lua

Скелет приходит частями: череп и туловище относительно середины детали HumanoidRootPart (земля на 3 стада ниже), рука и
нога — от своего сустава, чтобы src/client/NecroLook.client.lua мог шагать и бить. Стена — звено шириной 3 стада, земля
в нуле. Перед -Z. Габариты пишутся в src/shared/NecroShapes.lua.
"""
import argparse, multiprocessing, os

import numpy as np

from creep_sculpt import ROOT, Sculpt, bake, cone, ell, noise, rbox, rot, torus
from weapon_sculpt import polyline, write_glb

BONE, DBONE, HOLE, RAG, DRAG, STEEL, RUST = "E9DFC4", "CDBE9A", "231A2C", "5A3A78", "3C2854", "8C93A0", "8A5A3C"


def sculpt(tris, voxel=0.032):
    m = Sculpt({"Body": (0, 0, 0)}, -1.1, voxel, tris, top_light=0.16)

    def paint(P, N, col, near):
        n = noise(P, (5, 3.5, 5), 2)
        return col * (1 + 0.07 * n[:, None])
    m.paint = paint
    return m


def bone(m, a, b, r, col=BONE, knob=1.6):
    """Кость: тонкая середина и две шишки на каждом конце."""
    a, b = np.array(a, float), np.array(b, float)
    d = (b - a) / np.linalg.norm(b - a)
    side = np.cross(d, [0, 0, 1])
    if np.linalg.norm(side) < 0.2:
        side = np.cross(d, [1, 0, 0])
    side = side / np.linalg.norm(side) * r * 0.75
    mid = (a + b) / 2
    m.add(cone(a, mid, r, r * 0.8), "Body", col, 0.03)
    m.add(cone(mid, b, r * 0.8, r), "Body", col, 0.03)
    for p in (a, b):
        for s in (-1, 1):
            q = p + side * s
            m.add(ell(q, (r * knob * 0.85,) * 3), "Body", col, r * 0.9)


def skull(m, c, s, R=None):
    """Череп со светящимися провалами глаз смотрит в -Z; R поворачивает его целиком."""
    R = np.eye(3) if R is None else R
    at = lambda x, y, z: tuple(np.array(c) + R @ (np.array([x, y, z]) * s))
    r = lambda *v: tuple(x * s for x in v)
    m.add(ell(at(0, 0.12, 0.08), r(0.56, 0.52, 0.6), R), "Body", BONE, 0.03)
    m.add(rbox(at(0, -0.22, -0.2), r(0.36, 0.24, 0.3), 0.1 * s, R), "Body", BONE, 0.2 * s)
    for x in (-1, 1):
        m.add(ell(at(0.36 * x, -0.12, -0.24), r(0.2, 0.12, 0.2), R), "Body", BONE, 0.1 * s)  # скулы
        m.add(ell(at(0.23 * x, 0.06, -0.47), r(0.165, 0.175, 0.11), R), "Body", HOLE, 0, 0.012)
    m.add(ell(at(0, -0.16, -0.51), r(0.07, 0.1, 0.05), R), "Body", HOLE, 0, 0.01)
    # челюсть с зубами
    m.add(rbox(at(0, -0.56, -0.2), r(0.31, 0.11, 0.27), 0.08 * s, R), "Body", DBONE, 0.03 * s)
    for i in range(5):
        x = (i - 2) * 0.12
        m.add(rbox(at(x, -0.44, -0.47 + abs(x) * 0.15), r(0.045, 0.08, 0.045), 0.02 * s, R), "Body", "F4EEDB", 0, 0.012)


def head():
    m = sculpt(1900, 0.03)
    skull(m, (0, 1.72, -0.05), 1.05)
    # рваный капюшон сзади
    m.add(ell((0, 1.86, 0.24), (0.68, 0.6, 0.56)), "Body", RAG, 0.02, 0.02)
    m.add(cone((0, 1.6, 0.5), (0, 0.95, 0.55), 0.4, 0.2), "Body", DRAG, 0.12, 0.05)
    return m


def torso():
    m = sculpt(3000)
    for i in range(7):  # позвоночник
        y = 1.0 - i * 0.27
        m.add(ell((0, y, 0.12), (0.15, 0.115, 0.15)), "Body", DBONE if i % 2 else BONE, 0.04)
    for i, (y, w) in enumerate(((0.8, 0.52), (0.52, 0.58), (0.24, 0.52), (-0.02, 0.4))):  # рёбра
        for s in (-1, 1):
            pts = [(0.06 * s, y + 0.06, 0.16), (w * 0.8 * s, y + 0.05, 0.12), (w * s, y - 0.04, -0.12), (w * 0.62 * s, y - 0.12, -0.36), (0.09 * s, y - 0.1, -0.42)]
            polyline(m, pts, [0.075] * 5, BONE, 0.03)
    m.add(rbox((0, 0.4, -0.43), (0.1, 0.42, 0.06), 0.04), "Body", DBONE, 0.03)  # грудина
    for s in (-1, 1):
        bone(m, (0.1 * s, 0.98, -0.26), (0.68 * s, 1.0, 0), 0.075)
        m.add(ell((0.68 * s, 0.95, 0), (0.2, 0.17, 0.2)), "Body", BONE, 0.08)
        m.add(ell((0.27 * s, -0.82, 0.05), (0.27, 0.2, 0.2)), "Body", BONE, 0.1)  # таз
    # наплечник и пояс с лоскутом
    m.add(ell((-0.72, 1.08, 0), (0.36, 0.22, 0.36)), "Body", STEEL, 0.02, 0.012)
    m.add(cone((-0.82, 1.2, 0), (-1.02, 1.62, 0), 0.11, 0.015), "Body", STEEL, 0.04, 0.012)
    m.add(torus((0, -0.62, 0.04), 0.42, 0.3, 0.09, 1.2), "Body", RAG, 0.03, 0.015)
    m.add(rbox((0.03, -1.1, -0.26), (0.2, 0.45, 0.045), 0.03, rot(6, 0, 3)), "Body", RAG, 0.06, 0.02)
    m.add(rbox((-0.02, -1.05, 0.34), (0.26, 0.42, 0.045), 0.03, rot(-8, 0, -4)), "Body", DRAG, 0.06, 0.02)
    return m


def hand(m, y):
    m.add(ell((0, y, 0), (0.13, 0.14, 0.12)), "Body", BONE, 0.04)
    for i in range(3):
        x = (i - 1) * 0.09
        polyline(m, [(x, y - 0.06, -0.02), (x * 1.3, y - 0.24, -0.06), (x * 1.2, y - 0.36, -0.16)], [0.05, 0.042, 0.025], BONE, 0.02)


def arm(sword=False):
    m = sculpt(1500 if sword else 900)
    bone(m, (0, -0.05, 0), (0, -0.72, 0), 0.085)
    bone(m, (-0.045, -0.82, 0), (-0.045, -1.42, -0.02), 0.055)
    bone(m, (0.06, -0.82, 0), (0.05, -1.42, -0.02), 0.045)
    hand(m, -1.55)
    if sword:  # ржавый зазубренный меч вперёд, как у прежнего скелета
        m.add(cone((0, -1.68, 0.36), (0, -1.68, -0.34), 0.065, 0.065), "Body", DRAG, 0.01, 0.01)
        m.add(rbox((0, -1.68, -0.4), (0.09, 0.3, 0.06), 0.03), "Body", RUST, 0.01, 0.01)
        m.add(rbox((0, -1.68, -1.35), (0.045, 0.15, 0.95), 0.02), "Body", STEEL, 0.01, 0.01)
        m.add(rbox((0, -1.62, -2.3), (0.04, 0.1, 0.2), 0.02, rot(28, 0, 0)), "Body", STEEL, 0.05, 0.01)
        for z in (-0.85, -1.5):
            m.add(ell((0, -1.52, z), (0.05, 0.07, 0.09)), "Body", RUST, 0.01, 0.03)
    return m


def leg():
    m = sculpt(1000)
    bone(m, (0, -0.05, 0), (0, -0.95, -0.02), 0.105)
    m.add(ell((0, -1.03, -0.1), (0.13, 0.13, 0.09)), "Body", DBONE, 0.05)
    bone(m, (0, -1.1, 0), (0, -1.86, 0.03), 0.09)
    m.add(ell((0, -2.0, -0.12), (0.17, 0.1, 0.32)), "Body", BONE, 0.08)
    for x in (-0.1, 0, 0.1):
        m.add(cone((x, -2.0, -0.3), (x * 1.3, -2.04, -0.52), 0.06, 0.035), "Body", BONE, 0.02)
    return m


def wall():
    """Звено стены: частокол рёбер и берцовых костей, черепа посередине, острые верхушки."""
    m = sculpt(4600, 0.05)
    g = np.random.default_rng(5)
    for i in range(4):  # столбы
        x = -1.2 + 0.8 * i
        top = 5.6 + (0.6 if i % 2 else 0) + g.uniform(-0.2, 0.2)
        z = 0.12 * (-1) ** i
        bone(m, (x, 0.1, z), (x + g.uniform(-0.1, 0.1), 2.7, z), 0.24)
        bone(m, (x, 2.8, z), (x + g.uniform(-0.15, 0.15), 4.7, z * 0.5), 0.2)
        m.add(cone((x, 4.7, 0), (x + g.uniform(-0.2, 0.2), top + 0.6, -0.15), 0.2, 0.02), "Body", BONE, 0.08)
    for y0, y1, z in ((0.7, 2.0, -0.42), (2.2, 1.1, 0.42), (3.0, 4.2, -0.38), (4.3, 3.2, 0.38)):  # перекладины крест-накрест
        bone(m, (-1.45, y0, z), (1.45, y1, z), 0.16, DBONE)
    for s in (-1, 1):  # рёбра, загнутые на врага и к себе
        for x in (-0.8, 0, 0.8):
            polyline(m, [(x, 0.2, 0.3 * s), (x, 0.9, 0.75 * s), (x + 0.05, 1.7, 0.95 * s), (x + 0.1, 2.4, 0.8 * s)], [0.17, 0.15, 0.1, 0.02], BONE, 0.06)
    skull(m, (-0.55, 2.55, -0.52), 0.95, rot(0, 12, 8))
    skull(m, (0.75, 3.7, -0.45), 0.85, rot(0, -10, -10))
    skull(m, (0.45, 2.6, 0.52), 0.95, rot(0, 172, 6))
    skull(m, (-0.7, 3.75, 0.45), 0.85, rot(0, 190, -8))
    for x in (-1.1, -0.35, 0.4, 1.15):  # комья земли у подошвы
        m.add(ell((x, 0.05, g.uniform(-0.15, 0.15)), (0.55, 0.32, 0.6)), "Body", "5B4A3E", 0.12, 0.05)
    return m


SCULPTED = {"Necro_Skull": head, "Necro_Torso": torso, "Necro_Arm": arm, "Necro_ArmSword": lambda: arm(True), "Necro_Leg": leg, "Necro_Wall": wall}


def make(name):
    m = SCULPTED[name]()
    V, F = m.mesh()
    V, F, UV, _, img = bake(m, V, F, 512)
    return V, F, m.grad(V), UV, img


def write_shapes(shapes):
    path = os.path.join(ROOT, "src", "shared", "NecroShapes.lua")
    old = {}
    if os.path.exists(path):
        old = {l.split('"')[1]: l for l in open(path, encoding="utf8") if l.startswith("\t[")}
    for n, (size, mid) in shapes.items():
        old[n] = '\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (n, *size, *mid)
    with open(path, "w", encoding="utf8") as f:
        f.write('-- ModuleScript "NecroShapes" -> ReplicatedStorage.Shared\n'
                "-- Габариты частей скелета и звена костяной стены и их центры, в стадах. Пишет tools/hdcloud/bones_sculpt.py,\n"
                "-- раздаёт модели WeaponModels.server.lua, надевает NecroLook.client.lua.\n"
                "return {\n" + "".join(old[k] for k in sorted(old)) + "}\n")


def view(meshes, parts, yaw, s, foot, W, H, back=(128, 158, 104), pitch=10):
    """Кадр: parts — (имя, поворот, место), s — точек на стад, foot — высота земли у нижнего края."""
    from PIL import Image
    a, b = np.radians(yaw), np.radians(pitch)
    R = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]]) @ np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    img, zb = np.full((H, W, 3), back, np.float32) / 255, np.full((H, W), -1e9)
    L = np.array([-0.4, 0.62, 0.67])
    for n, Q, at in parts:
        V, F, N, UV, tex = meshes[n]
        X, M = (V @ Q.T + at - [0, foot, 0]) @ R.T, N @ Q.T @ R.T
        x, y = W / 2 + X[:, 0] * s, H * 0.92 - X[:, 1] * s
        for t in F:
            p, q = x[t], y[t]
            det = (p[1] - p[0]) * (q[2] - q[0]) - (p[2] - p[0]) * (q[1] - q[0])
            x0, x1, y0, y1 = max(int(p.min()), 0), min(int(p.max()) + 1, W - 1), max(int(q.min()), 0), min(int(q.max()) + 1, H - 1)
            if x1 < x0 or y1 < y0 or abs(det) < 1e-9:
                continue
            XX, YY = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
            w1 = ((XX - p[0]) * (q[2] - q[0]) - (p[2] - p[0]) * (YY - q[0])) / det
            w2 = ((p[1] - p[0]) * (YY - q[0]) - (XX - p[0]) * (q[1] - q[0])) / det
            B = np.stack([1 - w1 - w2, w1, w2], -1)
            z = B @ X[t, 2]
            ok = (B.min(-1) >= -1e-3) & (z > zb[y0:y1 + 1, x0:x1 + 1])
            if ok.any():
                uv = (B[ok] @ UV[t] * (tex.shape[0] - 1)).astype(int)
                d = np.clip(B[ok] @ M[t] @ L, 0, 1)[:, None]
                img[y0:y1 + 1, x0:x1 + 1][ok] = tex[uv[:, 1], uv[:, 0]] / 255 * (0.6 + 0.5 * d)
                zb[y0:y1 + 1, x0:x1 + 1][ok] = z[ok]
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))


def sheet(meshes, out):
    """Лист: скелет в стойке спереди и сбоку, два звена стены."""
    from PIL import Image
    W, H = 620, 760
    jobs = []
    limb = lambda n, at, rx: (n, rot(rx, 0, 0), np.array(at, float))
    skel = [("Necro_Skull", np.eye(3), np.zeros(3)), ("Necro_Torso", np.eye(3), np.zeros(3)), limb("Necro_Arm", (-0.78, 0.92, 0), 25),
            limb("Necro_ArmSword", (0.78, 0.92, 0), 35), limb("Necro_Leg", (-0.27, -0.86, 0), 22), limb("Necro_Leg", (0.27, -0.86, 0), -18)]
    if all(n in meshes for n, _, _ in skel):
        jobs += [(skel, 205, 115, -3.1), (skel, 130, 115, -3.1)]
    if "Necro_Wall" in meshes:
        seg = [("Necro_Wall", np.eye(3), np.array([-1.5, 0, 0])), ("Necro_Wall", rot(0, 180, 0), np.array([1.5, 0, 0]))]
        jobs += [(seg, 200, 92, -0.2)]
    page = Image.new("RGB", (W * len(jobs), H))
    for k, (parts, yaw, s, foot) in enumerate(jobs):
        page.paste(view(meshes, parts, yaw, s, foot, W, H), (k * W, 0))
    page.save(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--sheet")
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    names = [n for n in SCULPTED if not a.only or n in a.only.split(",")]
    with multiprocessing.Pool() as pool:
        meshes = dict(zip(names, pool.map(make, names, 1)))
    shapes = {}
    for name, (V, F, N, UV, img) in meshes.items():
        d = os.path.join(a.out, name)
        os.makedirs(d, exist_ok=True)
        write_glb(os.path.join(d, "model.glb"), V, F, N, UV, img)
        lo, hi = V.min(0), V.max(0)
        shapes[name] = (hi - lo, (hi + lo) / 2)
        print("%-16s %5d треуг., %.2f × %.2f × %.2f, y от %.2f до %.2f" % (name, len(F), *(hi - lo), lo[1], hi[1]), flush=True)
    write_shapes(shapes)
    if a.sheet:
        sheet(meshes, a.sheet)


if __name__ == "__main__":
    main()
