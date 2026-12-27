"""Твёрдые формы зданий: по моделям GLB считает невидимые коробки и скаты и пишет src/server/Visuals/Solids.lua.

Меш здания в игре не сталкивается (он тяжёлый, а у домов с комнатой закрыл бы дверь), поэтому раньше сквозь крышу
проваливались: твёрдой была одна грубая коробка. Здесь крыша раскладывается на плоские скаты, а стены, трубы и
навесы на коробки. Комната и проход к двери остаются пустыми.

Запуск:  python3 -I tools/hdcloud/solids.py СПИСОК.json src/server/Visuals/Solids.lua [Имя,Имя]
СПИСОК.json: [{"name", "glb", "yaw", "height" или "box", "keep": [[x0,x1,y0,y1,z0,z1], ...]}], keep — где должно быть пусто,
в стадах от середины подошвы, перед в -Z. Нужен numpy. С третьим словом считает только названные, остальные не трогает.
"""
import json
import math
import re
import struct
import sys

import numpy as np

TYPES = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
STEP = 0.5  # шаг сетки в стадах


def load(path):
    """Треугольники GLB: массив (n, 3, 3) в осях glTF."""
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    blob = data[20 + size + 8:]

    def read(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind, n = np.dtype("<" + TYPES[a["componentType"]]), WIDE[a["type"]]
        at, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0) or kind.itemsize * n
        raw = np.frombuffer(blob, np.uint8, count=step * (a["count"] - 1) + kind.itemsize * n, offset=at)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], kind.itemsize * n), (step, 1))
        out = np.ascontiguousarray(rows).view(kind).reshape(a["count"], n).astype(float)
        if a.get("normalized"):
            out /= np.iinfo(kind).max
        return out

    def local(n):
        if "matrix" in n:
            return np.array(n["matrix"], float).reshape(4, 4).T
        m = np.eye(4)
        x, y, z, w = n.get("rotation", [0, 0, 0, 1])
        m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                              [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                              [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(n.get("scale", [1, 1, 1]))
        m[:3, 3] = n.get("translation", [0, 0, 0])
        return m

    out = []

    def walk(i, m):
        n = doc["nodes"][i]
        m = m @ local(n)
        if "mesh" in n:
            for p in doc["meshes"][n["mesh"]]["primitives"]:
                pos = read(p["attributes"]["POSITION"]) @ m[:3, :3].T + m[:3, 3]
                idx = read(p["indices"]).astype(int).ravel() if "indices" in p else np.arange(len(pos))
                out.append(pos[idx].reshape(-1, 3, 3))
        for c in n.get("children", []):
            walk(c, m)

    for i in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        walk(i, np.eye(4))
    return np.concatenate(out)


def fit(tris, spec):
    """В оси игры: середина подошвы в нуле, перед в -Z, размер в стадах."""
    if spec.get("yaw", 0) == 0:  # перед модели в +Z glTF
        tris = tris * [-1, 1, -1]
        tris = tris[:, ::-1]
    lo, hi = tris.min((0, 1)), tris.max((0, 1))
    size = hi - lo
    k = np.array(spec["box"]) / size if "box" in spec else np.full(3, spec["height"] / size[1])
    return (tris - [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]) * k


def sample(tris):
    """Точки на поверхности через STEP / 2: положение и наклон (ny) каждой."""
    pts, ny = [], []
    n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    area = np.linalg.norm(n, axis=1)
    side = np.max(np.linalg.norm(tris - np.roll(tris, 1, axis=1), axis=2), axis=1)
    cuts = np.maximum(1, np.ceil(side / (STEP / 2)).astype(int))
    for c in np.unique(cuts):
        pick = cuts == c
        i, j = np.meshgrid(np.arange(c + 1), np.arange(c + 1), indexing="ij")
        keep = i + j <= c
        u, v = i[keep] / c, j[keep] / c
        t = tris[pick]
        p = t[:, None, 0] + (t[:, None, 1] - t[:, None, 0]) * u[None, :, None] + (t[:, None, 2] - t[:, None, 0]) * v[None, :, None]
        pts.append(p.reshape(-1, 3))
        ny.append(np.repeat(np.abs(n[pick, 1]) / np.maximum(area[pick], 1e-9), keep.sum()))
    return np.concatenate(pts), np.concatenate(ny)


def grow(mask):
    m = mask.copy()
    for a in range(mask.ndim):
        m |= np.roll(mask, 1, a) | np.roll(mask, -1, a)
    return m


def rects(mask, least, share=0.9, most=60):
    """Жадно закрывает двумерную маску прямоугольниками: [i0, i1), [j0, j1)."""
    left, out = mask.copy(), []
    while len(out) < most and left.any():
        best, S, L = None, np.pad(mask, 1)[:-1, :-1].cumsum(0).cumsum(1), np.pad(left, 1)[:-1, :-1].cumsum(0).cumsum(1)

        def total(s, i0, i1, j0, j1):
            return s[i1, j1] - s[i0, j1] - s[i1, j0] + s[i0, j0]

        seeds = np.argwhere(left)
        for i, j in seeds[:: max(1, len(seeds) // 24)]:
            r = [i, i + 1, j, j + 1]
            moved = True
            while moved:
                moved = False
                for side, d in ((1, 1), (0, -1), (3, 1), (2, -1)):
                    q = list(r)
                    q[side] += d
                    if q[0] < 0 or q[2] < 0 or q[1] > mask.shape[0] or q[3] > mask.shape[1]:
                        continue
                    strip = [q[0], q[1], q[2], q[3]]
                    if side < 2:
                        strip[0], strip[1] = (r[1], q[1]) if side == 1 else (q[0], r[0])
                    else:
                        strip[2], strip[3] = (r[3], q[3]) if side == 3 else (q[2], r[2])
                    if total(S, *strip) >= share * (strip[1] - strip[0]) * (strip[3] - strip[2]):
                        r, moved = q, True
            gain = total(L, *r)
            if best is None or gain > best[0]:
                best = (gain, r)
        gain, r = best
        if gain * STEP * STEP < least:
            break
        out.append(r)
        left[r[0]:r[1], r[2]:r[3]] = False
    return out


def roofs(pts, ny, keep):
    """Скаты и плоские крыши: плиты по верхней поверхности. Каждая: размер, середина, оси."""
    lo = np.floor(pts.min(0) / STEP).astype(int) - 1
    cell = np.floor(pts / STEP).astype(int) - lo
    shape = cell.max(0) + 2
    top = np.full(shape[[0, 2]], -1.0)
    np.maximum.at(top, (cell[:, 0], cell[:, 2]), pts[:, 1])
    x = (np.arange(shape[0]) + lo[0] + 0.5) * STEP
    z = (np.arange(shape[2]) + lo[2] + 0.5) * STEP
    X, Z = np.meshgrid(x, z, indexing="ij")
    free = top > 0.8
    for k in keep:
        free &= ~((X > k[0]) & (X < k[1]) & (Z > k[4]) & (Z < k[5]) & (top > k[2]) & (top < k[3]))
    out, rng = [], np.random.default_rng(7)
    left = free.copy()
    while len(out) < 40:
        cells = np.argwhere(left)
        if len(cells) < 12:
            break
        best = None
        for _ in range(260):
            i, j = cells[rng.integers(len(cells))]
            near = cells[(abs(cells[:, 0] - i) <= 5) & (abs(cells[:, 1] - j) <= 5)]
            if len(near) < 8:
                continue
            a, b = near[rng.integers(len(near), size=2)]
            p = np.array([[x[q[0]], top[q[0], q[1]], z[q[1]]] for q in ((i, j), a, b)])
            n = np.cross(p[1] - p[0], p[2] - p[0])
            if abs(n[1]) < 1.0:
                continue
            n /= n[1]
            if n[0] ** 2 + n[2] ** 2 > 7:  # круче 69° по крыше уже не ходят, это стена
                continue
            fit_y = p[0, 1] - n[0] * (X - p[0, 0]) - n[2] * (Z - p[0, 2])
            tight = 0.22 * math.sqrt(1 + n[0] ** 2 + n[2] ** 2)
            hits = left & (abs(top - fit_y) < tight)
            if best is None or hits.sum() > best[0]:
                best = (hits.sum(), n, p[0])
        if best is None or best[0] * STEP * STEP < 3:
            break
        _, n, p = best
        for _ in range(3):  # уточняем плоскость по всем её точкам
            fit_y = p[1] - n[0] * (X - p[0]) - n[2] * (Z - p[2])
            tight = 0.3 * math.sqrt(1 + n[0] ** 2 + n[2] ** 2)
            hits = left & (abs(top - fit_y) < tight)
            A = np.c_[X[hits], Z[hits], np.ones(hits.sum())]
            c = np.linalg.lstsq(A, top[hits], rcond=None)[0]
            n, p = np.array([-c[0], 1, -c[1]]), np.array([0, c[2], 0])
        slope = math.hypot(n[0], n[2])
        if slope < 0.06:
            n, slope = np.array([0, 1.0, 0]), 0
            p = np.array([0, np.median(top[hits]), 0])
        up = n / np.linalg.norm(n)
        down = np.array([n[0], 0, n[2]]) / slope if slope else np.array([0, 0, 1.0])
        # скат почти вдоль оси здания кладём ровно по ней
        for axis in ([1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1]):
            if np.dot(down, axis) > 0.985:
                down = np.array(axis, float)
        along = np.cross([0, 1, 0], down)
        near = grow(grow(hits)) & (abs(top - fit_y) < 2.2 * tight)  # черепица и щели между рядами
        q = np.argwhere(near)
        flat = np.c_[x[q[:, 0]], z[q[:, 1]]]
        u, v = flat @ along[[0, 2]], flat @ down[[0, 2]]
        iu, iv = np.floor(u / STEP).astype(int), np.floor(v / STEP).astype(int)
        mask = np.zeros((np.ptp(iu) + 3, np.ptp(iv) + 3), bool)
        mask[iu - iu.min() + 1, iv - iv.min() + 1] = True
        if slope and max(abs(down)) < 1:  # повёрнутая сетка оставляет дырки
            mask = ~grow(~grow(mask))
        for r in rects(mask, 1.6, 0.86, 9):
            u0, u1 = (r[0] - 1 + iu.min()) * STEP, (r[1] - 1 + iu.min()) * STEP
            v0, v1 = (r[2] - 1 + iv.min()) * STEP, (r[3] - 1 + iv.min()) * STEP
            if min(u1 - u0, v1 - v0) < 0.9:
                continue
            mid = along * (u0 + u1) / 2 + down * (v0 + v1) / 2
            mid[1] = p[1] - n[0] * (mid[0] - p[0]) - n[2] * (mid[2] - p[2])
            k = math.sqrt(1 + slope * slope)
            t = 0.6
            out.append(("roof", [u1 - u0, t, (v1 - v0) * k], mid - up * t / 2, along, up))
        left &= ~near
    return out, top, (lo, shape)


def walls(pts, top, grid, keep, most=22):
    """Стены, трубы, столбы: коробки по осям здания. Внутренность закрытых домов сплошная."""
    lo, shape = grid
    cell = np.floor(pts / STEP).astype(int) - lo
    solid = np.zeros(shape, bool)
    solid[tuple(cell.T)] = True
    air = np.zeros(shape, bool)
    air[[0, -1]] = air[:, -1:] = True
    air[:, :, [0, -1]] = True
    air &= ~solid
    while True:
        more = grow(air) & ~solid
        if more.sum() == air.sum():
            break
        air = more
    full = ~air
    y = (np.arange(shape[1]) + lo[1] + 0.5) * STEP
    x = (np.arange(shape[0]) + lo[0] + 0.5) * STEP
    z = (np.arange(shape[2]) + lo[2] + 0.5) * STEP
    full &= y[None, :, None] < top[:, None, :] - 0.3  # верх держат скаты
    full[:, y < 0] = False
    X, Y, Z = np.meshgrid(x, y, z, indexing="ij")
    for k in keep:
        e = STEP / 2  # клетка не должна залезть в комнату и краем
        full &= ~((X > k[0] - e) & (X < k[1] + e) & (Y > k[2] - e) & (Y < k[3] + e) & (Z > k[4] - e) & (Z < k[5] + e))
    left, out = full.copy(), []
    rng = np.random.default_rng(3)
    while len(out) < most:
        seeds = np.argwhere(left)
        if len(seeds) < 16:
            break
        S = np.pad(full, 1)[:-1, :-1, :-1].astype(np.int32).cumsum(0).cumsum(1).cumsum(2)
        L = np.pad(left, 1)[:-1, :-1, :-1].astype(np.int32).cumsum(0).cumsum(1).cumsum(2)

        def total(s, a, b):
            return (s[b[0], b[1], b[2]] - s[a[0], b[1], b[2]] - s[b[0], a[1], b[2]] - s[b[0], b[1], a[2]]
                    + s[a[0], a[1], b[2]] + s[a[0], b[1], a[2]] + s[b[0], a[1], a[2]] - s[a[0], a[1], a[2]])

        best = None
        for s in seeds[rng.integers(len(seeds), size=70)]:
            a, b = list(s), [v + 1 for v in s]
            moved = True
            while moved:
                moved = False
                for axis in (1, 0, 2):
                    for d in (1, -1):
                        c, e = list(a), list(b)
                        if d > 0:
                            c[axis], e[axis] = b[axis], b[axis] + 1
                        else:
                            c[axis], e[axis] = a[axis] - 1, a[axis]
                        if c[axis] < 0 or e[axis] > shape[axis]:
                            continue
                        if total(S, c, e) >= 0.88 * np.prod(np.subtract(e, c)):
                            (b if d > 0 else a)[axis] += d
                            moved = True
            gain = total(L, a, b)
            if best is None or gain > best[0]:
                best = (gain, a, b)
        gain, a, b = best
        if gain * STEP ** 3 < 2.5:
            break
        left[a[0]:b[0], a[1]:b[1], a[2]:b[2]] = False
        p0, p1 = (np.array(a) + lo) * STEP, (np.array(b) + lo) * STEP
        if p1[1] < 1.2 or p0[1] > 40:  # цоколь по щиколотку не стена
            continue
        p0[1] = max(p0[1], 0)
        # под скатом коробка не должна торчать сквозь крышу
        over = top[a[0]:b[0], a[2]:b[2]]
        p1[1] = min(p1[1], np.percentile(over, 12) + 0.5)
        if p1[1] - p0[1] < 0.8:
            continue
        # сетка берёт клетку целиком, даже если стена заняла её край: подрезаем бока
        size = p1 - p0
        for i in (0, 2):
            if size[i] > 1.4:
                p0[i] += 0.2
                p1[i] -= 0.2
        out.append(("wall", list(p1 - p0), (p0 + p1) / 2, np.array([1.0, 0, 0]), np.array([0, 1.0, 0])))
    return out


def inside(part, keep):
    """Какая доля детали стоит там, где должно быть пусто."""
    _, size, mid, along, up = part
    axes = np.stack([along, up, np.cross(along, up)], 1)
    g = np.stack(np.meshgrid(*[np.linspace(-0.5, 0.5, 15)] * 3, indexing="ij"), -1).reshape(-1, 3)
    p = (g * size) @ axes.T + mid
    return max([0] + [float(np.mean(np.all([(p[:, i] > k[2 * i]) & (p[:, i] < k[2 * i + 1]) for i in range(3)], 0)
                                    & (p[:, 1] > 0.3))) for k in keep])


def cover(parts, X, Z):
    """Высота твёрдого верха над каждой клеткой, -1 — пусто."""
    out = np.full(X.shape, -1.0)
    for _, size, mid, along, up in parts:
        axes = np.stack([along, up, np.cross(along, up)], 1)
        p, d = np.stack([X - mid[0], np.full(X.shape, 200.0 - mid[1]), Z - mid[2]], -1) @ axes, -axes[1]
        t0, t1 = np.full(X.shape, -1e9), np.full(X.shape, 1e9)
        for i in range(3):
            half = size[i] / 2
            if abs(d[i]) < 1e-9:
                t1 = np.where(abs(p[..., i]) > half, -1e9, t1)
                continue
            a, b = (-half - p[..., i]) / d[i], (half - p[..., i]) / d[i]
            t0, t1 = np.maximum(t0, np.minimum(a, b)), np.minimum(t1, np.maximum(a, b))
        out = np.maximum(out, np.where(t1 > t0, 200 - t0, -1))
    return out


def patches(parts, top, grid, keep):
    """Дырки, что остались между скатами: плоские заплатки на высоте крыши."""
    lo, shape = grid
    x = (np.arange(shape[0]) + lo[0] + 0.5) * STEP
    z = (np.arange(shape[2]) + lo[2] + 0.5) * STEP
    X, Z = np.meshgrid(x, z, indexing="ij")
    out = []
    bands = [(b * 2, b * 2 + 2, 5) for b in range(int(top.max() / 2) + 1)] + [(0, 999, 14)]
    for low, high, most in bands:
        near = (top >= low - 0.5) & (top < high + 0.5)
        # вторым заходом закрываем крутые макушки, где высота меняется быстро
        hole = (top > 2.5) & (cover(parts + out, X, Z) < top - (1.3 if high < 999 else 2.5))
        core = hole & (top >= low) & (top < high)
        if core.sum() < 4:
            continue
        for r in rects(core, 1.0, 0.8, most):
            cells = np.zeros_like(core)
            cells[r[0]:r[1], r[2]:r[3]] = True
            if min(r[1] - r[0], r[3] - r[2]) < 2:
                continue
            y = float(np.percentile(top[cells & near], 50 if high < 999 else 25))
            x0, x1 = (r[0] + lo[0]) * STEP, (r[1] + lo[0]) * STEP
            z0, z1 = (r[2] + lo[2]) * STEP, (r[3] + lo[2]) * STEP
            low = y - 1.6
            for k in keep:
                if x1 > k[0] and x0 < k[1] and z1 > k[4] and z0 < k[5] and y > k[3]:
                    low = max(low, k[3])
            if y - low < 0.3 or any(x1 > k[0] and x0 < k[1] and z1 > k[4] and z0 < k[5] and y <= k[3] for k in keep):
                continue
            mid = np.array([(x0 + x1) / 2, (y + low) / 2, (z0 + z1) / 2])
            out.append(("patch", [x1 - x0, y - low, z1 - z0], mid, np.array([1.0, 0, 0]), np.array([0, 1.0, 0])))
    return out


def num(v):
    s = "%.2f" % (v + 0.0)
    s = s.rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def main():
    specs, target = json.load(open(sys.argv[1])), sys.argv[2]
    only = sys.argv[3].split(",") if len(sys.argv) > 3 else None
    rows = {}
    try:
        for m in re.finditer(r'^\t(\w+) = (\{.*\}),$', open(target, encoding="utf8").read(), re.M):
            rows[m.group(1)] = m.group(2)
    except FileNotFoundError:
        pass
    for spec in specs:
        if only and spec["name"] not in only:
            continue
        tris = fit(load(spec["glb"]), spec)
        pts, ny = sample(tris)
        keep = spec.get("keep", [])
        slabs, top, grid = roofs(pts, ny, keep)
        slabs = [p for p in slabs if inside(p, keep) < 0.01]
        boxes = walls(pts, top, grid, keep, spec.get("most", 22))
        parts = []
        for _, size, mid, along, up in slabs + boxes + patches(slabs + boxes, top, grid, keep):
            yaw = math.degrees(math.atan2(-along[2], along[0]))
            # наклон вокруг своей оси X: верх плиты смотрит вдоль up
            back = np.cross(along, [0, 1, 0])
            tilt = math.degrees(math.atan2(np.dot(up, back), up[1]))
            row = [num(v) for v in list(size) + list(mid)]
            if abs(yaw) > 0.05 or abs(tilt) > 0.05:
                row += [num(yaw), num(tilt)]
            parts.append("{ " + ", ".join(row) + " }")
        rows[spec["name"]] = "{ h = %s, %s }" % (num(tris[:, :, 1].max()), ", ".join(parts))
        print("%-24s скатов %2d, коробок %2d, всего %2d" % (spec["name"], len(slabs), len(boxes), len(parts)), flush=True)
    with open(target, "w", encoding="utf8") as f:
        f.write(HEAD)
        for name in sorted(rows):
            f.write("\t%s = %s,\n" % (name, rows[name]))
        f.write(TAIL)


HEAD = '''-- ModuleScript "Solids" -> Visuals
-- Твёрдые формы зданий: невидимые скаты крыш, стены и трубы по настоящей модели. Таблицу пишет
-- tools/hdcloud/solids.py, руками её не править. Строка: { ширина, высота, глубина, x, y, z середины[, поворот, наклон] }
-- в стадах от середины подошвы, перед в -Z; h — высота модели, для которой это посчитано.

local Kit = require(script.Parent:WaitForChild("Kit"))

local FORMS = {
'''
TAIL = '''}

local Solids = { FORMS = FORMS }

-- Ставит твёрдую форму модели name в parent. frame — середина подошвы модели, перед в -Z, height — её высота в игре.
-- Возвращает, сколько деталей поставлено (0 — формы нет).
function Solids.add(parent, name, frame, height)
	local form = FORMS[name]
	if not form then
		return 0
	end
	local s = height / form.h
	for _, b in ipairs(form) do
		local cf = CFrame.new(b[4] * s, b[5] * s, b[6] * s)
		if b[7] then
			cf = cf * CFrame.Angles(0, math.rad(b[7]), 0) * CFrame.Angles(math.rad(b[8]), 0, 0)
		end
		local p = Kit.solid(Kit.newPart(parent, Vector3.new(b[1], b[2], b[3]) * s, frame * cf, Kit.C.white, Kit.Mat.Smooth))
		p.Name = "Form"
		p.Transparency = 1
		p.CastShadow = false
		p.CanQuery = b[5] - b[2] / 2 < 3 -- крыша не должна ловить лучи, которые ищут землю под навесом
	end
	return #form
end

return Solids
'''

if __name__ == "__main__":
    main()
