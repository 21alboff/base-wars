"""Предметы и гиганты из Tripo: разворот, размер и опора как у прежних моделей.

    python3 tools/hdcloud/tripo_props.py ПАПКА_ГОТОВЫХ --out ПАПКА          # модели и строки в src/shared/CampShapes.lua
    python3 tools/hdcloud/beast_rig.py tools/hdcloud/tripo-rig.json --src ПАПКА/bez-kostey --out ПАПКА   # скелет гигантов
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/tripo.json --out ПАПКА

Вход — модели после /mnt/project-files/tripo/skripty/pravka_partii.py (папка tripo/gotovo), нужен модуль bpy.
Размер мелочи Prop_* в игре задаёт габарит (HDModels.PropBox), здесь только разворот. Предметы лагерей Camp_*
ставятся в точный размер: рост, доля ширины и насколько подошва уходит в землю.
"""
import argparse, math, os, re

import bpy
from mathutils import Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PROPS = {"Prop_Chest": 0, "Prop_Cannon": 0, "Prop_WeaponRack": 0, "Prop_Cart": 180, "Prop_Well": 0}
CAMPS = {"Camp_Altar": (4.6, 1.3, 0.35), "Camp_Cauldron": (5.5, 1, 0.3), "Camp_StoneHand": (7.8, 1, 0.75)}

# Гиганты: файл и разворот, чтобы скакун смотрел ровно вперёд. Кости потом ставит beast_rig.py tripo-rig.json
GIANTS = {"Kingdom_Cavalry_3": ("Kingdom_Giant", -14)}


def convert(src, dst, yaw=0, height=None, wide=1):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    o = next(o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere"))
    m = o.matrix_world.copy()
    o.parent, o.matrix_world = None, Matrix.Identity(4)
    top = max((m @ v.co).z for v in o.data.vertices)  # подошва уже в нуле
    k = height / top if height else 1
    o.data.transform(Matrix.Diagonal((k * wide, k * wide, k, 1)) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ m)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=True, export_image_format="AUTO")
    return [max(v.co[i] for v in o.data.vertices) - min(v.co[i] for v in o.data.vertices) for i in range(3)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    for name, yaw in PROPS.items():
        print(name, convert("%s/%s.glb" % (a.src, name), "%s/%s/model.glb" % (a.out, name), yaw))
    for name, (file, yaw) in GIANTS.items():
        print(name, convert("%s/%s.glb" % (a.src, file), "%s/bez-kostey/%s/model.glb" % (a.out, name), yaw))
    path = os.path.join(ROOT, "src", "shared", "CampShapes.lua")
    text = open(path, encoding="utf8").read()
    for name, (height, wide, sink) in CAMPS.items():
        x, y, z = convert("%s/%s.glb" % (a.src, name), "%s/%s/model.glb" % (a.out, name), 0, height, wide)
        row = '["%s"] = { size = { %.3f, %.3f, %.3f }, center = { 0.000, %.3f, 0.000 } },' % (name, x, z, y, z / 2 - sink)
        text, n = re.subn(r'\["%s"\] = .*' % name, row, text)
        assert n == 1, name
        print(row)
    open(path, "w", encoding="utf8").write(text)


if __name__ == "__main__":
    main()
