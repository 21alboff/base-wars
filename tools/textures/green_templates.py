"""Шаблоны растений Green_* для файла места: assets/green/<имя>.model.json и строки в default.project.json.

    python3 tools/textures/green_templates.py

Номера сеток — в green_meshes.json: у загруженного ассета-модели номер самой сетки (MeshId) виден только в Studio,
после InsertService:LoadAsset. Шаблон лежит в месте, потому что RenderFidelity скриптом не меняется: у загруженной
во время игры модели он Automatic, и вдали Roblox упрощает листву до крупных лоскутов.
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def main():
    meshes = json.load(open(os.path.join(HERE, "green_meshes.json")))
    atlas = json.load(open(os.path.join(HERE, "assets.json")))["Foliage_color"]["id"]
    out = os.path.join(ROOT, "assets", "green")
    os.makedirs(out, exist_ok=True)
    project = os.path.join(ROOT, "default.project.json")
    tree = json.load(open(project))
    models = tree["tree"]["ServerStorage"]["HDModels"]
    for name, (mesh, size) in sorted(meshes.items()):
        json.dump({"className": "MeshPart", "properties": {
            "MeshId": "rbxassetid://%d" % mesh, "Size": size, "InitialSize": size,
            "RenderFidelity": "Precise", "CollisionFidelity": "Box", "Material": "SmoothPlastic",
            "Color": [0.59, 0.63, 0.43],  # у чёрной детали листья получают тёмную кайму
            "Anchored": True, "CanCollide": False, "CanQuery": False, "CanTouch": False, "CastShadow": False,
        }, "children": [{"name": "Skin", "className": "SurfaceAppearance", "properties": {
            "AlphaMode": "Transparency", "ColorMap": "rbxassetid://%d" % atlas}}]},
            open(os.path.join(out, name + ".model.json"), "w"), indent=2)
        models[name] = {"$path": "assets/green/%s.model.json" % name}
    with open(project, "w") as f:
        json.dump(tree, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("шаблонов:", len(meshes))


if __name__ == "__main__":
    main()
