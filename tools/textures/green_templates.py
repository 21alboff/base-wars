"""Шаблоны растений Green_* для файла места: assets/green/<имя>.model.json и строки в default.project.json.
Meadow_* — те же сетки с картинкой луга (make_meadow.py): трава боевой карты. Её рисует клиент, поэтому шаблоны лежат
в ReplicatedStorage.GrassModels, а растения лобби — в ServerStorage.HDModels.

    python3 tools/textures/green_templates.py

Номера сеток — в green_meshes.json: у загруженного ассета-модели номер самой сетки (MeshId) виден только в Studio,
после InsertService:LoadAsset. Шаблон лежит в месте, потому что RenderFidelity скриптом не меняется: у загруженной
во время игры модели он Automatic, и вдали Roblox упрощает листву до крупных лоскутов.
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


LOBBY = [0.59, 0.63, 0.43]  # у чёрной детали листья получают тёмную кайму
MEADOW = {"Meadow_Grass": "Green_Grass", "Meadow_Flowers": "Green_Flowers", "Meadow_Tall": "Green_Lavender"}


def template(out, name, mesh, size, image, color):
    json.dump({"className": "MeshPart", "properties": {
        "MeshId": "rbxassetid://%d" % mesh, "Size": size, "InitialSize": size,
        "RenderFidelity": "Precise", "CollisionFidelity": "Box", "Material": "SmoothPlastic",
        "Color": color,
        "Anchored": True, "CanCollide": False, "CanQuery": False, "CanTouch": False, "CastShadow": False,
    }, "children": [{"name": "Skin", "className": "SurfaceAppearance", "properties": {
        "AlphaMode": "Transparency", "ColorMap": "rbxassetid://%d" % image}}]},
        open(os.path.join(out, name + ".model.json"), "w"), indent=2)
    return {"$path": "assets/green/%s.model.json" % name}


def main():
    meshes = json.load(open(os.path.join(HERE, "green_meshes.json")))
    images = json.load(open(os.path.join(HERE, "assets.json")))
    out = os.path.join(ROOT, "assets", "green")
    os.makedirs(out, exist_ok=True)
    project = os.path.join(ROOT, "default.project.json")
    tree = json.load(open(project))
    models = tree["tree"]["ServerStorage"]["HDModels"]
    for name, (mesh, size) in sorted(meshes.items()):
        models[name] = template(out, name, mesh, size, images["Foliage_color"]["id"], LOBBY)
    grass = tree["tree"]["ReplicatedStorage"].setdefault("GrassModels", {"$className": "Folder"})
    for name, base in MEADOW.items():
        grass[name] = template(out, name, *meshes[base], images["Meadow_color"]["id"], [0.36, 0.47, 0.2])
    with open(project, "w") as f:
        json.dump(tree, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("шаблонов:", len(meshes) + len(MEADOW))


if __name__ == "__main__":
    main()
