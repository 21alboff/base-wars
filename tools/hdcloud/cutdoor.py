"""Вырезает нарисованную дверь из меша дома: убирает всё, что лежит в проёме двери комнаты
(от плоскости створок до внутренней стороны стены комнаты). Треугольники на границе режутся точно.
Иначе при открытых створках в проёме видна нарисованная дверь модели.
python3 cutdoor.py in.glb out.glb height rect roomHeight door
(height, rect, roomHeight, door — те же числа, что в HOUSES в src/server/Visuals/RaceBuildings.lua; список в houses-cut.json).
После: python3 hdcloud.py upload houses-cut.json --out <папка с model.glb>
"""
import json, struct, sys, math
import numpy as np

WALL = 0.5  # Interior.Wall в HDModels.lua
FRONT_PAD = 0.45  # на сколько резать перед плоскостью створок


def read(path):
    b = open(path, 'rb').read()
    ln = struct.unpack_from('<I', b, 12)[0]
    j = json.loads(b[20:20 + ln])
    off = 20 + ln
    bl = struct.unpack_from('<I', b, off)[0]
    binb = b[off + 8: off + 8 + bl]
    return j, binb


def acc(j, binb, i, dt, n):
    a = j['accessors'][i]
    bv = j['bufferViews'][a['bufferView']]
    o = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    arr = np.frombuffer(binb, dtype=dt, count=a['count'] * n, offset=o)
    return arr.reshape(a['count'], n).copy() if n > 1 else arr.copy()


def region(height, rect, door, P):
    lo, hi = P.min(0), P.max(0)
    s = height / (hi[1] - lo[1])
    gcx, gcz = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
    # в осях дома (Roblox, перед -Z): поворот на 180 вокруг Y
    to_house = lambda p: np.stack([-(p[:, 0] - gcx) * s, (p[:, 1] - lo[1]) * s, -(p[:, 2] - gcz) * s], 1)
    H3 = to_house(P)
    hlo, hhi = H3.min(0), H3.max(0)
    f = rect
    x0, x1 = hlo[0] + (hhi[0] - hlo[0]) * f[0], hlo[0] + (hhi[0] - hlo[0]) * f[1]
    z0, z1 = hlo[2] + (hhi[2] - hlo[2]) * f[2], hlo[2] + (hhi[2] - hlo[2]) * f[3]
    cx, cz, W, D = (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0
    return s, to_house, (cx, cz, W, D)


def planes_for(room, door, Hroom):
    cx, cz, W, D = room
    t = WALL
    du0 = min(max(door[0], -W / 2 + t + 0.3), W / 2 - t - 2)
    du1 = min(max(door[1], du0 + 2), W / 2 - t - 0.3)
    dy1 = min(max(door[2], 6), Hroom - 0.5)
    depth = min(max(door[3] if len(door) > 3 else 0, 0), 6)
    sp = min(max(door[4], 2), dy1) if len(door) > 4 else dy1
    zc = -D / 2 + t / 2 - depth
    # плоскости вида n·p <= d (внутри области)
    pl = []
    pl.append(((-1, 0, 0), -(cx + du0)))  # x >= cx+du0
    pl.append(((1, 0, 0), cx + du1))
    pl.append(((0, 0, -1), -(cz + zc - FRONT_PAD)))  # z >= ...
    pl.append(((0, 0, 1), cz - D / 2 + t + 0.02))  # z <= внутренняя сторона стены
    pl.append(((0, -1, 0), 0.05))  # y >= -0.05
    mid, half = (du0 + du1) / 2, (du1 - du0) / 2
    if sp < dy1 - 1e-3:
        N = 12
        pts = []
        for i in range(N + 1):
            a = math.pi * i / N
            pts.append((cx + mid - half * math.cos(a), sp + (dy1 - sp) * math.sin(a)))
        for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
            # точки под хордой: нормаль наружу (вверх)
            nx, ny = -(yb - ya), (xb - xa)
            L = math.hypot(nx, ny)
            nx, ny = nx / L, ny / L
            pl.append(((nx, ny, 0), nx * xa + ny * ya))
    else:
        pl.append(((0, 1, 0), dy1))
    return pl, (du0, du1, dy1, depth, sp, zc)


def clip(poly, n, d, keep_inside):
    # poly: список (house_pt, attr) ; возвращает часть с n·p<=d (inside) или >d
    out = []
    m = len(poly)
    for i in range(m):
        a, b = poly[i], poly[(i + 1) % m]
        da = np.dot(n, a[0]) - d
        db = np.dot(n, b[0]) - d
        ina = (da <= 0) if keep_inside else (da >= 0)
        inb = (db <= 0) if keep_inside else (db >= 0)
        if ina:
            out.append(a)
        if ina != inb:
            tt = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * tt, a[1] + (b[1] - a[1]) * tt))
    return out


def main():
    src, dst, height = sys.argv[1], sys.argv[2], float(sys.argv[3])
    rect = [float(v) for v in sys.argv[4].split(',')]
    rh = float(sys.argv[5])
    door = [float(v) for v in sys.argv[6].split(',')]
    j, binb = read(src)
    pr = j['meshes'][0]['primitives'][0]
    P = acc(j, binb, pr['attributes']['POSITION'], np.float32, 3).astype(float)
    NRM = acc(j, binb, pr['attributes']['NORMAL'], np.float32, 3).astype(float)
    UV = acc(j, binb, pr['attributes']['TEXCOORD_0'], np.float32, 2).astype(float)
    IDX = acc(j, binb, pr['indices'], np.uint32, 1).astype(int).reshape(-1, 3)
    s, to_house, room = region(height, rect, door, P)
    Hh = (P[:, 1].max() - P[:, 1].min()) * s
    Hroom = min(max(Hh * rh, 8), 14)
    planes, info = planes_for(room, door, Hroom)
    HP = to_house(P)
    planes = [(np.array(n, float), d) for n, d in planes]
    newP, newN, newUV, tris = [P[i] for i in range(len(P))], list(NRM), list(UV), []
    attrs = np.hstack([P, NRM, UV])
    removed = 0
    for tri in IDX:
        pts = HP[tri]
        # быстрый отказ: вершины целиком вне одной плоскости
        outside_all = any(all(np.dot(n, p) - d > 0 for p in pts) for n, d in planes)
        if outside_all:
            tris.append(tuple(tri))
            continue
        poly = [(HP[i], attrs[i]) for i in tri]
        rest = poly
        keep = []
        for n, d in planes:
            outp = clip(rest, n, d, False)
            if len(outp) >= 3:
                keep.append(outp)
            rest = clip(rest, n, d, True)
            if len(rest) < 3:
                break
        removed += 1
        for pg in keep:
            ids = []
            for hp, at in pg:
                newP.append(at[0:3]); newN.append(at[3:6]); newUV.append(at[6:8])
                ids.append(len(newP) - 1)
            for k in range(1, len(ids) - 1):
                tris.append((ids[0], ids[k], ids[k + 1]))
    P2 = np.array(newP, np.float32)
    N2 = np.array(newN, float)
    N2 = (N2 / np.maximum(np.linalg.norm(N2, axis=1, keepdims=True), 1e-9)).astype(np.float32)
    UV2 = np.array(newUV, np.float32)
    I2 = np.array(tris, np.uint32).reshape(-1)
    # картинка
    img_bv = j['bufferViews'][j['images'][0]['bufferView']]
    img = binb[img_bv.get('byteOffset', 0): img_bv.get('byteOffset', 0) + img_bv['byteLength']]
    blobs = [I2.tobytes(), P2.tobytes(), UV2.tobytes(), N2.tobytes(), img]
    bvs, buf, off = [], b'', 0
    targets = [34963, 34962, 34962, 34962, None]
    for bl, tg in zip(blobs, targets):
        pad = (-len(buf)) % 4
        buf += b'\0' * pad
        bv = {'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(bl)}
        if tg:
            bv['target'] = tg
        bvs.append(bv)
        buf += bl
    buf += b'\0' * ((-len(buf)) % 4)
    j['bufferViews'] = bvs
    j['buffers'] = [{'byteLength': len(buf)}]
    j['images'][0]['bufferView'] = 4
    j['accessors'] = [
        {'bufferView': 1, 'componentType': 5126, 'count': len(P2), 'type': 'VEC3', 'max': P2.max(0).tolist(), 'min': P2.min(0).tolist()},
        {'bufferView': 2, 'componentType': 5126, 'count': len(UV2), 'type': 'VEC2'},
        {'bufferView': 3, 'componentType': 5126, 'count': len(N2), 'type': 'VEC3'},
        {'bufferView': 0, 'componentType': 5125, 'count': len(I2), 'type': 'SCALAR'},
    ]
    j['meshes'][0]['primitives'][0]['attributes'] = {'POSITION': 0, 'TEXCOORD_0': 1, 'NORMAL': 2}
    j['meshes'][0]['primitives'][0]['indices'] = 3
    js = json.dumps(j, separators=(',', ':')).encode()
    js += b' ' * ((-len(js)) % 4)
    total = 12 + 8 + len(js) + 8 + len(buf)
    out = struct.pack('<III', 0x46546C67, 2, total) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(buf), 0x004E4942) + buf
    open(dst, 'wb').write(out)
    print('%s: треугольников %d -> %d, задето %d; проём x %.2f..%.2f верх %.2f арка с %.2f, створки z %.2f, scale %.2f' % (
        dst, len(IDX), len(I2) // 3, removed, info[0], info[1], info[2], info[4], info[5], s))


main()
