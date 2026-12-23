"""Лепит детали для эффектов ударов: гранёные камни, изогнутый клык и осколок кристалла (ролик ilias 22.12).

    python3 tools/hdcloud/fx_sculpt.py --out ПАПКА                                # модели и src/shared/FxShapes.lua
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/fx.json --out ПАПКА     # в Roblox и HDAssets.lua

Без текстуры: цвет задаёт игра (StrikeFx). Грани плоские, поэтому у каждого треугольника свои вершины и нормаль.
Размер — около 1 стада. Камень стоит вокруг нуля; клык и осколок растут из нуля вверх, клык загибается вперёд (-Z).
"""
import argparse, os
import numpy as np
from scipy.spatial import ConvexHull
from weapon_sculpt import ROOT, write_glb


def rock(seed, n, stretch):
    """Обколотый камень: выпуклая оболочка точек, у которой срезаны углы."""
    rng = np.random.default_rng(seed)
    P = rng.normal(size=(n, 3))
    P /= np.linalg.norm(P, axis=1, keepdims=True)
    for _ in range(40):  # точки расходятся друг от друга: грани близки по размеру
        d = P[:, None] - P[None]
        r = np.linalg.norm(d, axis=2) + np.eye(n)
        P += 0.04 * (d / r[..., None] ** 3).sum(1)
        P /= np.linalg.norm(P, axis=1, keepdims=True)
    P *= rng.uniform(0.86, 1.08, (n, 1)) * np.array(stretch)
    V, F = P, ConvexHull(P).simplices
    V = V / np.ptp(V, axis=0).max()
    return V, outward(V, F)


def outward(V, F):
    T = V[F]
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    back = (n * T.mean(1)).sum(1) < 0
    F = F.copy()
    F[back] = F[back][:, ::-1]
    return F


def tube(rings):
    """Кольца точек снизу вверх, последнее — остриё."""
    k = len(rings[0])
    V = np.concatenate(rings[:-1] + [rings[-1][:1]])
    F = []
    for i in range(len(rings) - 2):
        for j in range(k):
            a, b, c, d = i * k + j, i * k + (j + 1) % k, (i + 1) * k + j, (i + 1) * k + (j + 1) % k
            F += [(a, c, b), (b, c, d)]
    tip, i = len(V) - 1, len(rings) - 2
    F += [(i * k + j, tip, i * k + (j + 1) % k) for j in range(k)]
    return V, np.array(F)


def fang(seed=3, sides=9, steps=11):
    """Клык: толстый у земли, загнут вперёд, вдоль него рёбра."""
    rng = np.random.default_rng(seed)
    rim = 1 + rng.uniform(-0.14, 0.14, sides)
    rings = []
    for i in range(steps + 1):
        t = i / steps
        bend = 1.25 * t ** 1.5  # угол наклона оси
        y = np.trapezoid(np.cos(1.25 * np.linspace(0, t, 40) ** 1.5), np.linspace(0, t, 40))
        z = -np.trapezoid(np.sin(1.25 * np.linspace(0, t, 40) ** 1.5), np.linspace(0, t, 40))
        r = 0.17 * (1 - t) ** 0.72 * (1 + rng.uniform(-0.04, 0.04))
        a = np.arange(sides) / sides * 2 * np.pi
        up = np.array([0, np.sin(bend), np.cos(bend)])
        side = np.array([1.0, 0, 0])
        rings.append(np.array([0, y, z]) + (np.cos(a) * r * rim)[:, None] * side + (np.sin(a) * r * rim * 1.15)[:, None] * up)
    V, F = tube(rings)
    return V / V[:, 1].max(), F


def shard(seed=8, sides=6):
    """Осколок кристалла: шестигранник с острым скошенным верхом."""
    rng = np.random.default_rng(seed)
    a = np.arange(sides) / sides * 2 * np.pi
    rim = 1 + rng.uniform(-0.12, 0.12, sides)
    ring = lambda y, r: np.c_[np.cos(a) * r * rim, np.full(sides, y), np.sin(a) * r * rim]
    shoulder = ring(0.66, 0.17)
    shoulder[:, 1] += rng.uniform(-0.09, 0.09, sides)
    V, F = tube([ring(0, 0.11), ring(0.3, 0.165), shoulder, np.repeat([[0.03, 1.0, -0.02]], sides, 0)])
    return V, F


def flat(V, F):
    T = V[F]
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    return T.reshape(-1, 3), np.arange(len(F) * 3).reshape(-1, 3), np.repeat(n, 3, 0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    meshes = {"Fx_Rock1": rock(4, 18, (1, 0.86, 0.94)), "Fx_Rock2": rock(9, 14, (1, 0.72, 0.8)), "Fx_Rock3": rock(21, 22, (0.86, 1, 0.8)),
              "Fx_Fang": fang(), "Fx_Shard": shard()}
    lines = []
    for name in sorted(meshes):
        V, F, N = flat(*meshes[name])
        if name.startswith(("Fx_Fang", "Fx_Shard")):  # обход граней по кольцам: проверяем, что смотрят наружу
            mid = V.reshape(-1, 3, 3).mean(1)
            if (N[::3, 0] * mid[:, 0]).sum() < 0:
                F, N = F[:, ::-1], -N
        os.makedirs(os.path.join(a.out, name), exist_ok=True)
        write_glb(os.path.join(a.out, name, "model.glb"), V, F, N)
        lo, hi = V.min(0), V.max(0)
        lines.append('\t["%s"] = { size = { %.3f, %.3f, %.3f }, center = { %.3f, %.3f, %.3f } },\n' % (name, *(hi - lo), *((hi + lo) / 2)))
        print("%-10s %3d треуг., %.2f × %.2f × %.2f" % (name, len(F), *(hi - lo)))
    with open(os.path.join(ROOT, "src", "shared", "FxShapes.lua"), "w", encoding="utf8") as f:
        f.write('-- ModuleScript "FxShapes" -> ReplicatedStorage.Shared\n'
                "-- Габарит деталей для эффектов ударов и его центр: у камня — от середины, у клыка и осколка — от земли.\n"
                "-- По ним StrikeFx ставит камни. Файл пишет tools/hdcloud/fx_sculpt.py.\nreturn {\n" + "".join(lines) + "}\n")


if __name__ == "__main__":
    main()
