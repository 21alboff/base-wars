"""Скелет для HD-бойцов: риггинг в Meshy и правка весов, чтобы оружие не гнулось.

    python3 tools/hdcloud/rig.py rig  tools/hdcloud/units-rig.json --src ПАПКА_ЮНИТОВ --out ПАПКА   # 5 кредитов за модель
    python3 tools/hdcloud/rig.py fix  tools/hdcloud/units-rig.json --out ПАПКА                       # бесплатно, локально
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/units-rig.json --out ПАПКА                 # в Roblox и HDAssets.lua

ПАПКА_ЮНИТОВ — где лежат результаты `hdcloud.py generate units.json` (нужен result.json с номером задачи Meshy).
rig кладёт в ПАПКА/<имя>/rigged.glb скелет от Meshy, fix пишет рядом model.glb, который и загружается.

Что делает fix (Meshy вешает модель на кости «как получится», а у нас оружие и щит слиты с телом в один меш):
1. Предметы из списка items (капсула или коробка в метрах модели) целиком отдаются кости кисти. Длинные рёбра,
   идущие от предмета, тянут за собой и другой конец (древко целиком, даже если капсула задела только середину).
2. Вершины, у которых есть хоть немного веса кисти, но они дальше 30 см от неё (концы древка, края щита), — тоже к кисти.
3. Одежда у пояса и бёдер, которую тянуло предплечье, отдаётся только телу: иначе при взмахе её растягивает в простыню.
   Ниже подмышек каждая вершина принадлежит либо руке, либо телу, а треугольники между ними убираются:
   опущенная кисть касается куртки, и без этого при натяжении лука за ней тянулась плёнка.
4. Треугольники стыка оружия с телом (древко стоит на ступне) убираются: при взмахе они рвались бы в простыню.
5. Анимация из файла Meshy убирается: движения считает игра (src/shared/UnitSkeleton.lua).
Проверка без Studio: python3 tests/preview/rigpose.py ПАПКА/<имя>/model.glb <имя> attack out.png
"""
import argparse, json, os, sys, time, urllib.request

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tests", "preview"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hdcloud import env, http  # noqa: E402

MESHY_RIG = "https://api.meshy.ai/openapi/v1/rigging"


def rig(manifest, src, out):
    auth = {"Authorization": "Bearer " + env("MESHY_API_KEY"), "Content-Type": "application/json"}
    for it in manifest["items"]:
        d = os.path.join(out, it["name"])
        os.makedirs(d, exist_ok=True)
        if os.path.exists(os.path.join(d, "rigged.glb")):
            print("%-16s уже есть" % it["name"])
            continue
        task = json.load(open(os.path.join(src, it["name"], "result.json")))["id"]
        body = json.dumps({"input_task_id": task, "height_meters": it.get("height", 1.7)}).encode()
        code, raw, _ = http("POST", MESHY_RIG, auth, body)
        if code >= 300:
            print("%-16s ОШИБКА %d: %s" % (it["name"], code, raw[:200]))
            continue
        rid = json.loads(raw)["result"]
        for _ in range(60):
            time.sleep(8)
            code, raw, _ = http("GET", MESHY_RIG + "/" + rid, auth)
            res = json.loads(raw)
            if res.get("status") in ("SUCCEEDED", "FAILED", "CANCELED"):
                break
        if res.get("status") != "SUCCEEDED":
            print("%-16s риггинг не удался: %s" % (it["name"], res.get("task_error")))
            continue
        urllib.request.urlretrieve(res["result"]["rigged_character_glb_url"], os.path.join(d, "rigged.glb"))
        print("%-16s скелет готов (%s кредитов)" % (it["name"], res.get("consumed_credits")))


def select(V, I, prims):
    """Вершины каждого предмета; длинные рёбра от предмета тянут другой конец за собой."""
    E = np.r_[I[:, [0, 1]], I[:, [1, 2]], I[:, [2, 0]]]
    ln = np.linalg.norm(V[E[:, 0]] - V[E[:, 1]], axis=1)
    E = E[ln > 0.22 * V[:, 1].max()]
    out = []
    for p in prims:
        if p["type"] == "capsule":
            a, b = np.array(p["a"]), np.array(p["b"])
            ab = b - a
            t = np.clip(((V - a) @ ab) / (ab @ ab), 0, 1)
            sel = np.linalg.norm(V - (a + t[:, None] * ab), axis=1) < p["r"]
        else:
            sel = np.all((V >= np.array(p["lo"])) & (V <= np.array(p["hi"])), axis=1)
        for _ in range(3):
            hit = sel[E[:, 0]] | sel[E[:, 1]]
            new = sel.copy()
            new[E[hit].ravel()] = True
            if (new == sel).all():
                break
            sel = new
        out.append(sel)
    return out


def fix_one(path_in, path_out, items):
    from rigpose import Rig

    r = Rig(path_in)
    g = r.g
    names = [g.nodes[j].name for j in r.skin.joints]
    V = r.P  # меш Meshy лежит в метрах, в позе покоя
    heads = {g.nodes[j].name: r.rest[j][:3, 3] for j in r.skin.joints}
    J, W, T = r.J.copy(), r.W.copy(), r.I.copy()

    arm = np.array([any(n.endswith(a) for a in ("Hand", "ForeArm", "Arm")) for n in names])
    body = np.array([n in ("Hips", "Spine02", "Spine01") or n.endswith("UpLeg") or n.endswith("Leg") for n in names])
    # 3. одежда у пояса без влияния руки
    aw = (W * arm[J]).sum(1)
    bw = (W * body[J]).sum(1)
    cloth = (aw > 0) & (aw < 0.6) & (bw > 0.25) & (V[:, 1] < heads["Spine01"][1])
    Wc = W[cloth]
    Wc[arm[J[cloth]]] = 0
    W[cloth] = Wc / Wc.sum(1, keepdims=True)
    # 3б. ниже подмышек рука и тело не делят вершины: опущенная кисть касается куртки, и при замахе
    # общие вершины тянулись за кистью плёнкой. Каждая вершина отдаётся тому, чей вес больше.
    armpit = min(heads["LeftArm"][1], heads["RightArm"][1]) - 0.1
    torso = body | np.array([n == "Spine" for n in names])
    low = V[:, 1] < armpit
    aw = (W * arm[J]).sum(1)
    tw = (W * torso[J]).sum(1)
    mixed = low & (aw > 0) & (tw > 0)
    Wm = W[mixed]
    Jm = J[mixed]
    keep_arm = (aw[mixed] >= tw[mixed])[:, None]
    Wm[np.where(keep_arm, torso[Jm], arm[Jm])] = 0
    W[mixed] = Wm / np.maximum(Wm.sum(1, keepdims=True), 1e-9)
    # 1. предметы — к кисти
    for p, sel in zip(items, select(V, T, items)):
        J[sel] = [names.index(p["bone"]), 0, 0, 0]
        W[sel] = [1, 0, 0, 0]
    drop = np.zeros(len(T), bool)
    for bone in {p["bone"] for p in items}:
        bi = names.index(bone)
        far = np.linalg.norm(V - heads[bone], axis=1) > 0.3
        # 2. дальние вершины с весом кисти
        part = ((J == bi) & (W > 0.02)).any(1)
        J[part & far] = [bi, 0, 0, 0]
        W[part & far] = [1, 0, 0, 0]
        # 4. стык с телом
        sel = (J[:, 0] == bi) & (W[:, 0] == 1)
        dom = np.array([names[J[v, np.argmax(W[v])]] for v in range(len(V))])
        limb = np.array([any(n.endswith(a) for a in ("Arm", "ForeArm", "Hand", "Shoulder")) for n in dom])
        drop |= sel[T].any(1) & (~sel & ~limb & far)[T].any(1)

    # 4б. треугольники-перемычки между рукой и телом ниже подмышек
    side = (W * arm[J]).sum(1) >= 0.5
    tri_low = low[T].all(1)
    drop |= tri_low & side[T].any(1) & ~side[T].all(1)

    blob = bytearray(g.binary_blob())
    prim = g.meshes[0].primitives[0]

    def put(acc_index, arr, dtype):
        a = g.accessors[acc_index]
        bv = g.bufferViews[a.bufferView]
        data = arr.astype(dtype).tobytes()
        off = (bv.byteOffset or 0) + (a.byteOffset or 0)
        blob[off:off + len(data)] = data
        return a

    jt = {5121: np.uint8, 5123: np.uint16}[g.accessors[prim.attributes.JOINTS_0].componentType]
    put(prim.attributes.JOINTS_0, J, jt)
    put(prim.attributes.WEIGHTS_0, W, np.float32)
    it = {5123: np.uint16, 5125: np.uint32}[g.accessors[prim.indices].componentType]
    put(prim.indices, T[~drop], it).count = int((~drop).sum() * 3)
    g.animations = []
    g.set_binary_blob(bytes(blob))
    g.save_binary(path_out)
    return int(cloth.sum()), int(drop.sum())


def fix(manifest, out):
    for it in manifest["items"]:
        d = os.path.join(out, it["name"])
        src = os.path.join(d, "rigged.glb")
        if not os.path.exists(src):
            print("%-16s нет rigged.glb, сначала rig" % it["name"])
            continue
        cloth, drop = fix_one(src, os.path.join(d, "model.glb"), it.get("items", []))
        print("%-16s model.glb: одежда без руки %d, убрано треугольников стыка %d" % (it["name"], cloth, drop))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["rig", "fix"])
    ap.add_argument("manifest")
    ap.add_argument("--src", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"))
    ap.add_argument("--out", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "out-rig"))
    a = ap.parse_args()
    manifest = json.load(open(a.manifest, encoding="utf8"))
    if a.cmd == "rig":
        rig(manifest, a.src, a.out)
    else:
        fix(manifest, a.out)


if __name__ == "__main__":
    main()
