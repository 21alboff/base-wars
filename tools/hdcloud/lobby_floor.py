"""Брусчатка площади лобби одной плоской моделью: python3 tools/hdcloud/lobby_floor.py ПАПКА/Lobby_Floor/model.glb

Картинка Paving (tools/textures) повторяется по полу через UV, ставит её LobbyHD (скин PavingSkin). Так камни видны
на любом устройстве: у MeshPart своя картинка, лёгкая графика её не выключает. В каждом кольце рисунок повёрнут,
стыки колец закрывает бордюр Lobby_Kerb (радиусы 31, 41 и 64)."""
import json, math, struct, sys

TILE = 12  # стадов на один повтор картинки
RINGS = [(0, 31, 0), (31, 41, 37), (41, 64, 71)]  # внутренний и внешний радиус, поворот рисунка
N = 48


def build():
    pos, uv, idx = [], [], []
    for r0, r1, turn in RINGS:
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        base = len(pos)
        for r in (r0, r1):
            for i in range(N):
                a = 2 * math.pi * i / N
                x, z = r * math.cos(a), r * math.sin(a)
                pos.append((x, 0.1, z))
                uv.append(((x * c - z * s) / TILE, (x * s + z * c) / TILE))
        for i in range(N):
            j = (i + 1) % N
            a, b, d, e = base + i, base + j, base + N + i, base + N + j
            idx += [a, e, d] + ([a, b, e] if r0 else [])  # лицом вверх
    return pos, uv, idx


def write(path):
    pos, uv, idx = build()
    parts = [b"".join(struct.pack("<3f", *p) for p in pos), struct.pack("<3f", 0, 1, 0) * len(pos),
             b"".join(struct.pack("<2f", *t) for t in uv), struct.pack("<%dH" % len(idx), *idx)]
    views, off = [], 0
    for i, p in enumerate(parts):
        views.append({"buffer": 0, "byteOffset": off, "byteLength": len(p), "target": 34963 if i == 3 else 34962})
        off += len(p)
    f = {"componentType": 5126, "count": len(pos)}
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "Lobby_Floor"}],
           "meshes": [{"name": "Lobby_Floor", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
           "materials": [{"name": "Floor"}], "buffers": [{"byteLength": off}], "bufferViews": views,
           "accessors": [dict(f, bufferView=0, type="VEC3", min=[min(p[k] for p in pos) for k in range(3)], max=[max(p[k] for p in pos) for k in range(3)]),
                         dict(f, bufferView=1, type="VEC3"), dict(f, bufferView=2, type="VEC2"),
                         {"bufferView": 3, "componentType": 5123, "count": len(idx), "type": "SCALAR"}]}
    j, b = json.dumps(doc).encode(), b"".join(parts)
    j += b" " * (-len(j) % 4)
    b += b"\0" * (-len(b) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(b), b"BIN\0") + b)
    print("треугольников", len(idx) // 3)


if __name__ == "__main__":
    write(sys.argv[1])
