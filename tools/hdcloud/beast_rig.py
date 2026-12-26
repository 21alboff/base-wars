"""Свой скелет для зверей на четырёх лапах (оборотень Полуночи и т. п.): риггинг Meshy их не берёт, а кредиты тратить не нужно.

    python3 tools/hdcloud/beast_rig.py tools/hdcloud/beasts-rig.json --src ПАПКА_ЮНИТОВ --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/beasts-rig.json --out ПАПКА        # в Roblox и HDAssets.lua

Берёт готовую модель ПАПКА_ЮНИТОВ/<имя>/model.glb (без скелета), ставит кости по точкам из манифеста
и пишет ПАПКА/<имя>/model.glb со скелетом. Кости названы как у пеших (Hips, Spine, Head, RightArm…),
так что их двигает тот же src/shared/UnitSkeleton.lua.

Веса: каждая вершина берёт ближайшую кость (отрезок от head до tail); если вокруг неё одни чужие кости,
берёт кость соседей. Потом плавно делится с соседями по цепочке (родитель, дети, «дед»), но только
в полосе у стыка шириной blend (по умолчанию 0.08 в единицах модели).
Так лапа не цепляет бок, а плечо и локоть гнутся мягко.
Предметы из items (коробка или капсула) целиком отдаются своей кости, как в rig.py.
Проверка без Studio: python3 tests/preview/rigpose.py ПАПКА/<имя>/model.glb <имя> attack out.png
"""
import argparse, json, os, sys

import numpy as np
from pygltflib import GLTF2, Accessor, BufferView, Node, Skin, Scene

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tests", "preview"))
from rigpose import acc  # noqa: E402

FLOAT, USHORT, UBYTE = 5126, 5123, 5121


def seg_dist(V, a, b):
    ab = b - a
    t = np.clip(((V - a) @ ab) / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(V - (a + t[:, None] * ab), axis=1)


def relabel(V, T, near, rounds=4):
    """Вершина, вокруг которой одни чужие кости (бедро задней лапы, задетое отрезком кисти), берёт кость соседей."""
    _, weld = np.unique(np.round(V, 5), axis=0, return_inverse=True)
    weld = weld.ravel()
    E = np.r_[T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]
    E = np.r_[E, E[:, ::-1]]
    k = near.max() + 1
    for _ in range(rounds):
        lab = near[E[:, 1]]
        H = np.zeros((weld.max() + 1, k))
        np.add.at(H, (weld[E[:, 0]], lab), 1)
        Hv = H[weld]
        own = Hv[np.arange(len(V)), near]
        best = Hv.argmax(1)
        flip = (own == 0) | (own * 3 < Hv[np.arange(len(V)), best])
        if not flip.any():
            break
        near = np.where(flip, best, near)
    return near


def weights(V, T, bones, items, blend=0.08):
    names = list(bones)
    D = np.stack([seg_dist(V, np.array(b["head"]), np.array(b["tail"])) for b in bones.values()], 1)
    # radius у кости: дальше неё вершина эту кость не берёт (плащ, висящий рядом с рукой, остаётся телу)
    Dn = D.copy()
    for i, b in enumerate(bones.values()):
        if b.get("radius"):
            Dn[D[:, i] > b["radius"], i] = np.inf
    near = relabel(V, T, Dn.argmin(1))
    # делится с родителем, детьми и «дедом»: плечо мягко переходит и в грудь, и в поясницу
    adj = np.eye(len(names), dtype=bool)
    for i, n in enumerate(names):
        p = bones[n]["parent"]
        if p:
            j = names.index(p)
            adj[i, j] = adj[j, i] = True
            gp = bones[p]["parent"]
            if gp:
                k = names.index(gp)
                adj[i, k] = adj[k, i] = True
    # братья (передняя лапа и шея зверя от одной груди) тоже срастаются мягко
    for i, n in enumerate(names):
        for j, m in enumerate(names):
            if bones[n]["parent"] and bones[n]["parent"] == bones[m]["parent"]:
                adj[i, j] = True
    # своя кость весит 1, соседняя — только в полосе шириной blend у стыка, где они почти одинаково близки
    own = D[np.arange(len(V)), near][:, None]
    W = np.where(adj[near], np.clip(1 - (D - own) / blend, 0, 1), 0.0)
    W[np.arange(len(V)), near] = 1
    W /= W.sum(1, keepdims=True)
    for p in items:
        if p["type"] == "capsule":
            sel = seg_dist(V, np.array(p["a"]), np.array(p["b"])) < p["r"]
        else:
            sel = np.all((V >= np.array(p["lo"])) & (V <= np.array(p["hi"])), axis=1)
        W[sel] = 0
        W[sel, names.index(p["bone"])] = 1
    # четыре самые весомые кости на вершину
    J = np.argsort(-W, 1)[:, :4]
    Wt = np.take_along_axis(W, J, 1)
    Wt[Wt < 0.01] = 0
    Wt /= Wt.sum(1, keepdims=True)
    return names, J, Wt, adj


def scaled(spec):
    """Точки манифеста с полем height заданы в долях роста: умножаем на рост модели (модели из Tripo)."""
    k = spec.get("height")
    if not k:
        return spec
    up = lambda v: (np.array(v) * k).tolist()
    bones = {n: dict(b, head=up(b["head"]), tail=up(b["tail"]), **({"radius": b["radius"] * k} if b.get("radius") else {}))
             for n, b in spec["bones"].items()}
    items = [{f: up(v) if f in ("a", "b", "r", "lo", "hi") else v for f, v in i.items()} for i in spec.get("items", [])]
    return dict(spec, bones=bones, items=items, blend=spec.get("blend", 0.04) * k)


def build(src, dst, spec):
    spec = scaled(spec)
    g = GLTF2().load(src)
    prim = g.meshes[0].primitives[0]
    V = acc(g, prim.attributes.POSITION)
    T = acc(g, prim.indices).reshape(-1, 3)
    bones = spec["bones"]
    names, J, W, adj = weights(V, T, bones, spec.get("items", []), spec.get("blend", 0.08))
    # треугольники-перемычки между далёкими костями (локоть всадника лежит на бедре, лапа касается морды):
    # меш слит в одно целое, и при взмахе они растягивались бы в плёнку
    dom = J[:, 0]
    a, b, c = dom[T[:, 0]], dom[T[:, 1]], dom[T[:, 2]]
    glue = ~(adj[a, b] & adj[b, c] & adj[a, c])
    T = T[~glue]

    blob = bytearray(g.binary_blob())

    def add(arr, ctype, typ, target=None):
        data = arr.tobytes()
        while len(blob) % 4:
            blob.append(0)
        off = len(blob)
        blob.extend(data)
        g.bufferViews.append(BufferView(buffer=0, byteOffset=off, byteLength=len(data), target=target))
        a = Accessor(bufferView=len(g.bufferViews) - 1, componentType=ctype, count=len(arr), type=typ)
        if typ == "MAT4":
            a.count = len(arr)
        g.accessors.append(a)
        return len(g.accessors) - 1

    prim.indices = add(T.astype(np.uint32).ravel(), 5125, "SCALAR", 34963)
    prim.attributes.JOINTS_0 = add(J.astype(np.uint8 if len(names) < 256 else np.uint16), UBYTE, "VEC4", 34962)
    prim.attributes.WEIGHTS_0 = add(W.astype(np.float32), FLOAT, "VEC4", 34962)

    # узлы костей: только сдвиг от родителя, поворот покоя единичный
    first = len(g.nodes)
    idx = {n: first + i for i, n in enumerate(names)}
    for n in names:
        b = bones[n]
        head = np.array(b["head"])
        ph = np.array(bones[b["parent"]]["head"]) if b["parent"] else np.zeros(3)
        kids = [idx[c] for c in names if bones[c]["parent"] == n]
        g.nodes.append(Node(name=n, translation=(head - ph).tolist(), children=kids or None))
    ibm = np.zeros((len(names), 4, 4), np.float32)
    for i, n in enumerate(names):
        m = np.eye(4)
        m[:3, 3] = -np.array(bones[n]["head"])
        ibm[i] = m.T  # glTF хранит матрицы по столбцам
    ibm_acc = add(ibm.reshape(-1, 16), FLOAT, "MAT4")
    g.accessors[ibm_acc].count = len(names)
    roots = [idx[n] for n in names if not bones[n]["parent"]]
    g.skins = [Skin(joints=[idx[n] for n in names], inverseBindMatrices=ibm_acc, skeleton=roots[0])]
    mesh_node = next(i for i, n in enumerate(g.nodes) if n.mesh is not None)
    g.nodes[mesh_node].skin = 0
    g.nodes.append(Node(name="Armature", children=roots + [mesh_node]))
    g.scenes = [Scene(nodes=[len(g.nodes) - 1])]
    g.scene = 0
    g.animations = []
    g.buffers[0].byteLength = len(blob)
    g.set_binary_blob(bytes(blob))
    g.save_binary(dst)
    return names, W, int(glue.sum())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("manifest")
    ap.add_argument("--src", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"))
    ap.add_argument("--out", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "out-rig"))
    a = ap.parse_args()
    manifest = json.load(open(a.manifest, encoding="utf8"))
    for it in manifest["items"]:
        d = os.path.join(a.out, it["name"])
        os.makedirs(d, exist_ok=True)
        names, W, glue = build(os.path.join(a.src, it["name"], "model.glb"), os.path.join(d, "model.glb"), it)
        print("%-16s model.glb: %d костей, убрано треугольников-перемычек %d" % (it["name"], len(names), glue))


if __name__ == "__main__":
    main()
