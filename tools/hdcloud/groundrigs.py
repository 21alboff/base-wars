"""Опорные точки зверей и всадников для src/shared/Grounding.lua: чем боец может коснуться земли.

    python3 tools/hdcloud/groundrigs.py --rigs ПАПКА_RIGS --elite ПАПКА_ELITE [--tripo ПАПКА_TRIPO]

Для каждой кости берутся крайние точки её вершин в покое. Оружие, доспехи и руки всадника не считаются: клинку
и шипам можно задеть землю, лапам и туше нельзя. Числа в долях роста модели, оси юнита: перед -Z, верх +Y.
Гиганты из Tripo (есть в tripo-rig.json) берутся из ПАПКИ_TRIPO: у них накладок нет, не считаются предметы из манифеста.
Запускать заново после смены моделей *_Cavalry, *_Cavalry_2 и *_Cavalry_3. Пишет src/shared/GroundRigs.lua.
"""
import argparse, json, os, sys

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tests", "preview"))
from rigpose import Rig, euler  # noqa: E402,F401
from beast_rig import scaled, seg_dist  # noqa: E402

RACES = ("Kingdom", "Midnight", "Pirates", "Temple")
RIDER_ARMS = ("RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand")
DIRS = [np.array(d, float) / np.linalg.norm(d) for d in
        [(0, -1, 0), (0, 1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1),
         (0, -1, 1), (0, -1, -1), (1, -1, 0), (-1, -1, 0), (0, 1, 1), (0, 1, -1), (1, 1, 0), (-1, 1, 0)]]
ATLAS_BODY = 1792 / 2048  # ниже этой доли текстуры лежат цвета накладок (elite_kit.py)


def body_mask(rig, race, elite, spec=None):
    """Вершины самого тела: без накладок, оружия и рук всадника."""
    names = [rig.g.nodes[j].name for j in rig.skin.joints]
    dom = rig.J[np.arange(len(rig.J)), rig.W.argmax(1)]
    ok = np.ones(len(rig.P), bool)
    if spec:  # модель из Tripo: оружие, крылья и флаг перечислены в манифесте
        for i in scaled(spec).get("items", []):
            if i["type"] == "capsule":
                ok[seg_dist(rig.P, np.array(i["a"]), np.array(i["b"])) < i["r"]] = False
            else:
                ok[np.all((rig.P >= np.array(i["lo"])) & (rig.P <= np.array(i["hi"])), axis=1)] = False
    elif "Jaw" in names:  # вылепленный гигант: накладки лежат в столбце справа от рисунка тела
        ok &= rig.UV[:, 0] < ATLAS_BODY
    elif elite:
        ok &= rig.UV[:, 1] < ATLAS_BODY
    giant = "RightUpLeg" in names  # сшитый исполин: руки свои, в счёт не идёт только молот
    for k, n in enumerate(names):
        if giant:
            if n == "RightHand":
                ok[dom == k] = False
        elif race != "Midnight":
            if n in RIDER_ARMS:
                ok[dom == k] = False
        elif n == "RightHand":
            ok[dom == k] = False
        elif n == "RightForeArm":  # тесак висит на предплечье: оставляем только то, что не дальше левой лапы
            at = lambda b: rig.rest[rig.skin.joints[names.index(b)]][:3, 3]
            left = np.linalg.norm(rig.P[dom == names.index("LeftForeArm")] - at("LeftForeArm"), axis=1)
            far = np.linalg.norm(rig.P - at(n), axis=1) > np.percentile(left, 60)
            ok[(dom == k) & far] = False
    return ok, dom, names


def table(rig, race, elite, spec=None):
    lo, hi = rig.P.min(0), rig.P.max(0)
    H = hi[1] - lo[1]
    foot = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])
    to = lambda p: (np.asarray(p) - foot) / H * np.array([-1, 1, -1])
    ok, dom, names = body_mask(rig, race, elite, spec)
    num = lambda p: ", ".join(("%.3f" % (v + 0.0)).replace("-0.000", "0.000") for v in p)
    rows, joints = [], list(rig.skin.joints)
    todo, done = list(range(len(joints))), []
    while todo:  # родитель раньше ребёнка
        for k in todo:
            par = rig.parent.get(joints[k])
            if par not in joints or joints.index(par) in done:
                break
        todo.remove(k)
        done.append(k)
        at = to(rig.rest[joints[k]][:3, 3])
        V = np.array([to(p) for p in rig.P[ok & (dom == k)]]).reshape(-1, 3)
        pts = []
        for d in DIRS if len(V) else []:
            p = V[(V @ d).argmax()]
            if all(np.linalg.norm(p - q) > 0.035 for q in pts):
                pts.append(p)
        par = rig.parent.get(joints[k])
        rows.append('\t\t{ "%s", %d, { %s }, { %s } },' % (
            names[k], done.index(joints.index(par)) + 1 if par in joints else 0, num(at),
            ", ".join("{ %s }" % num(p - at) for p in pts)))
    # спина: сюда крепится древко флага. У зверя без всадника — загривок, у всадника — середина спины
    S = np.array([to(p) for p in rig.P[ok & (dom == names.index("Spine"))]])
    S = S[np.abs(S[:, 0] - to(rig.rest[joints[names.index("Spine")]][:3, 3])[0]) < 0.05]
    if "RightUpLeg" in names:
        mid = S[S[:, 1] > np.percentile(S[:, 1], 80)]
        back = mid[mid[:, 2].argmax()]
        back[0] = to(rig.rest[joints[names.index("Spine")]][:3, 3])[0]  # ровно посередине: по бокам баки
    elif race == "Midnight":
        back = S[S[:, 1].argmax()] * [1, 1, 1]
        near = S[(S[:, 2] > back[2] + 0.06)]
        back = near[near[:, 1].argmax()] if len(near) else back
    else:
        mid = S[(S[:, 1] > np.percentile(S[:, 1], 35)) & (S[:, 1] < np.percentile(S[:, 1], 75))]
        back = mid[mid[:, 2].argmax()]
    return rows, num(back)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rigs", required=True)
    ap.add_argument("--elite", required=True)
    ap.add_argument("--tripo")
    a = ap.parse_args()
    here = os.path.dirname(os.path.abspath(__file__))
    tripo = {i["name"]: i for i in json.load(open(os.path.join(here, "tripo-rig.json"), encoding="utf8"))["items"]}
    out = ['-- ModuleScript "GroundRigs" -> ReplicatedStorage.Shared',
           "-- Записал tools/hdcloud/groundrigs.py, руками не править. Кости зверей и всадников и их опорные точки в покое:",
           "-- { имя, номер родителя, место кости, { точки от кости } }; back — где к спине крепится флаг. Доли роста, оси юнита.",
           "return {"]
    for race in RACES:
        for look, folder in ((1, a.rigs), (2, a.elite), (3, a.elite)):
            name = race + "_Cavalry" + ("_%d" % look if look > 1 else "")
            spec = tripo.get(name)
            assert not spec or a.tripo, "нужна папка --tripo: там " + name
            rows, back = table(Rig(os.path.join(a.tripo if spec else folder, name, "model.glb")), race, look > 1, spec)
            out += ["\t%s = {" % name, "\t\tback = { %s }," % back] + rows + ["\t},"]
    path = os.path.join(ROOT, "src", "shared", "GroundRigs.lua")
    open(path, "w", encoding="utf8").write("\n".join(out + ["}", ""]))
    print("записано:", os.path.relpath(path, ROOT))


if __name__ == "__main__":
    main()
