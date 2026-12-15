"""Замеры облачного дома для HDModels.house: где у меша стены и нарисованная дверь, в стадах.

    python3 tools/hdcloud/measure.py ПУТЬ/model.glb ВЫСОТА ВЫСОТА_КОМНАТЫ ДВЕРЬ_X0 ДВЕРЬ_X1 ДВЕРЬ_ВЕРХ

ВЫСОТА — высота всей модели в игре (в стадах), ДВЕРЬ_* — где нарисована дверь на фасаде (x от середины модели,
вид спереди, в стадах при этой высоте). Печатает строку для таблицы HOUSES в Visuals/RaceBuildings.lua.
Фасад у Meshy смотрит в +Z glTF. Лучи пускаются снаружи к центру на высотах комнаты; стены берутся по нижнему
перцентилю попаданий (навесы, бочки и окна не раздувают комнату). Нужен numpy.
"""
import json, struct, sys
import numpy as np

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def load(path, height):
    b = open(path, "rb").read()
    off, chunks = 12, []
    while off < len(b):
        ln, _ = struct.unpack_from("<II", b, off)
        chunks.append(b[off + 8:off + 8 + ln])
        off += 8 + ln
    j, binary = json.loads(chunks[0]), chunks[1]

    def acc(i):
        a = j["accessors"][i]
        bv = j["bufferViews"][a["bufferView"]]
        n = NC[a["type"]]
        arr = np.frombuffer(binary, dtype=CT[a["componentType"]], count=a["count"] * n,
                            offset=bv.get("byteOffset", 0) + a.get("byteOffset", 0))
        return arr.reshape(a["count"], n) if n > 1 else arr

    P, I, base = [], [], 0
    for m in j["meshes"]:
        for pr in m["primitives"]:
            p = acc(pr["attributes"]["POSITION"]).astype(float)
            P.append(p)
            I.append(acc(pr["indices"]).astype(int).reshape(-1, 3) + base)
            base += len(p)
    P, I = np.vstack(P), np.vstack(I)
    lo, hi = P.min(0), P.max(0)
    c = (lo + hi) / 2
    return (P - [c[0], lo[1], c[2]]) * (height / (hi[1] - lo[1])), I


def hit(Q, I, o, dv):
    v0 = Q[I[:, 0]]
    e1, e2 = Q[I[:, 1]] - v0, Q[I[:, 2]] - v0
    p = np.cross(dv, e2)
    det = (e1 * p).sum(1)
    ok = np.abs(det) > 1e-9
    inv = np.where(ok, 1 / np.where(ok, det, 1), 0)
    tv = o - v0
    u = (tv * p).sum(1) * inv
    q = np.cross(tv, e1)
    v = (q * dv).sum(1) * inv
    t = (e2 * q).sum(1) * inv
    m = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
    return t[m].min() if m.any() else None


def wall(Q, I, axis, sign, span, ys, pct):
    other, res = (2 if axis == 0 else 0), []
    for y in ys:
        for l in span:
            o = np.zeros(3)
            o[1], o[other], o[axis] = y, l, sign * 100
            dv = np.zeros(3)
            dv[axis] = -sign
            t = hit(Q, I, o, dv)
            res.append(100 - t if t is not None else 0.0)
    return np.percentile(res, pct)


def main():
    path, H, rh, d0, d1, top = sys.argv[1], *map(float, sys.argv[2:7])
    Q, I = load(path, H)
    lo, hi = Q.min(0), Q.max(0)
    ys = np.linspace(0.8, rh + 0.4, 7)
    xs, zs = np.linspace(lo[0] * 0.4, hi[0] * 0.4, 9), np.linspace(lo[2] * 0.4, hi[2] * 0.4, 9)
    for _ in range(2):
        px, nx = wall(Q, I, 0, 1, zs, ys, 12), wall(Q, I, 0, -1, zs, ys, 12)
        pz, nz = wall(Q, I, 2, 1, xs, ys, 12), wall(Q, I, 2, -1, xs, ys, 12)
        xs, zs = np.linspace(-nx * 0.85, px * 0.85, 11), np.linspace(-nz * 0.85, pz * 0.85, 11)
    m = 0.35
    gx0, gx1, gz0, gz1 = -nx + m, px - m, -nz + m, pz - m
    W, D = hi[0] - lo[0], hi[2] - lo[2]
    # в игре модель развёрнута фасадом в -Z: x и z меняют знак
    ox0, ox1, oz0, oz1 = -gx1, -gx0, -gz1, -gz0
    f = lambda v, L: (v + L / 2) / L
    rcx, rcz = (ox0 + ox1) / 2, (oz0 + oz1) / 2
    hits = []
    for x in np.linspace(d0 + 0.5, d1 - 0.5, 5):
        for y in (1.5, 3.5, 5.5):
            t = hit(Q, I, np.array([x, y, 100.0]), np.array([0, 0, -1.0]))
            if t is not None:
                hits.append(100 - t)
    depth = max(0.0, float(np.median(hits)) - gz1) + 0.55
    print("комната %.1f x %.1f, габарит модели %.1f x %.1f" % (gx1 - gx0, gz1 - gz0, W, D))
    print('{ height = %g, shift = { %.2f, %.2f }, room = { rect = "%.3f,%.3f,%.3f,%.3f", roomHeight = %.3f, door = "%.1f,%.1f,%.1f,%.2f" } }'
          % (H, -rcx, -rcz, f(ox0, W), f(ox1, W), f(oz0, D), f(oz1, D), rh / H, -d1 - rcx, -d0 - rcx, top, depth))


if __name__ == "__main__":
    main()
