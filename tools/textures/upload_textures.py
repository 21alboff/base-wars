"""Загружает текстуры из make_textures.py в Roblox и пишет материалы для Rojo.

Запуск: python3 tools/textures/upload_textures.py ПАПКА_С_PNG
Нужны ROBLOX_API_KEY и ROBLOX_CREATOR_ID (как у tools/hdcloud). Номера картинок хранятся в assets.json рядом:
картинка с тем же содержимым второй раз не загружается. Материалы пишутся в assets/materials/*.model.json,
Rojo кладёт их в MaterialService (default.project.json), ставит их на детали Visuals/LobbySurface.lua.
"""
import hashlib, json, os, sys, time, uuid

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "hdcloud"))
from hdcloud import ROBLOX, env, http  # noqa: E402

# имя материала: (текстура, базовый материал Roblox, стадов на повтор)
MATERIALS = {
    "LobbyPaving": ("Paving", "Pavement", 16),
    "LobbyAshlar": ("Ashlar", "Limestone", 18),
    "LobbyRubble": ("Rubble", "Cobblestone", 14),
    "LobbyPlaster": ("Plaster", "Plaster", 18),
    "LobbyRoof": ("Shingles", "ClayRoofTiles", 12),
    "LobbySlateRoof": ("Shingles", "Slate", 14),
    "LobbyAshlarTurn": ("AshlarTurn", "Limestone", 18),
    "LobbyRoofTurn": ("ShinglesTurn", "ClayRoofTiles", 12),
    "LobbySlateRoofTurn": ("ShinglesTurn", "Slate", 14),
    "LobbyPlanks": ("Planks", "WoodPlanks", 7),
}

SKINS = {"HousesSkin": "Houses", "CastleSkin": "Castle", "CitySkin": "City"}


def upload(path, name):
    key = env("ROBLOX_API_KEY")
    kind = "groupId" if env("ROBLOX_CREATOR_TYPE", False) == "group" else "userId"
    req = {"assetType": "Image", "displayName": name, "description": "Base Wars texture",
           "creationContext": {"creator": {kind: env("ROBLOX_CREATOR_ID")}}}
    b = "----tex" + uuid.uuid4().hex
    body = b"".join([
        ("--%s\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n" % b).encode(), json.dumps(req).encode(), b"\r\n",
        ("--%s\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"%s.png\"\r\nContent-Type: image/png\r\n\r\n" % (b, name)).encode(),
        open(path, "rb").read(), ("\r\n--%s--\r\n" % b).encode()])
    code, raw, _ = http("POST", ROBLOX + "/assets", {"x-api-key": key, "Content-Type": "multipart/form-data; boundary=" + b}, body, 300)
    if code >= 300:
        sys.exit("%s: ошибка загрузки %d %s" % (name, code, raw[:300].decode("utf8", "replace")))
    op = json.loads(raw)
    opid = op.get("operationId") or op["path"].split("/")[-1]
    for _ in range(40):
        if op.get("done"):
            res = op.get("response")
            if not res:
                sys.exit("%s: Roblox отклонил картинку: %s" % (name, op.get("error")))
            return int(res["assetId"]), (res.get("moderationResult") or {}).get("moderationState")
        time.sleep(3)
        code, raw, _ = http("GET", "%s/operations/%s" % (ROBLOX, opid), {"x-api-key": key})
        if code < 300:
            op = json.loads(raw)
    sys.exit("%s: загрузка не закончилась, операция %s" % (name, opid))


def main(folder):
    rec = os.path.join(HERE, "assets.json")
    ids = json.load(open(rec)) if os.path.exists(rec) else {}
    for f in sorted(os.listdir(folder)):
        if not f.endswith(".png"):
            continue
        name, path = f[:-4], os.path.join(folder, f)
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") == sha:
            continue
        asset, state = upload(path, name)
        ids[name] = {"id": asset, "sha": sha}
        json.dump(ids, open(rec, "w"), indent=1, sort_keys=True)
        print("%-16s %s %s" % (name, asset, state))
    out = os.path.join(ROOT, "assets", "materials")
    os.makedirs(out, exist_ok=True)
    for name, (tex, base, studs) in MATERIALS.items():
        url = lambda kind: "rbxassetid://%d" % ids["%s_%s" % (tex, kind)]["id"]
        json.dump({"className": "MaterialVariant", "properties": {
            "BaseMaterial": base, "StudsPerTile": studs, "MaterialPattern": "Regular",
            "ColorMap": url("color"), "NormalMap": url("normal"), "RoughnessMap": url("rough"),
        }}, open(os.path.join(out, name + ".model.json"), "w"), indent=2)
    # листва мешей Green_* (make_foliage.py): шаблон, который игра копирует в модели
    json.dump({"className": "SurfaceAppearance", "properties": {
        "AlphaMode": "Transparency", "ColorMap": "rbxassetid://%d" % ids["Foliage_color"]["id"],
    }}, open(os.path.join(out, "GreenSkin.model.json"), "w"), indent=2)
    # общие картинки построек лобби (меши из Blender без своих картинок, надевает Visuals/LobbyHD.skin)
    for name, tex in SKINS.items():
        if tex + "_color" in ids:
            maps = {k: "rbxassetid://%d" % ids[tex + e]["id"] for k, e in (("ColorMap", "_color"), ("NormalMap", "_normal")) if tex + e in ids}
            json.dump({"className": "SurfaceAppearance", "properties": maps}, open(os.path.join(out, name + ".model.json"), "w"), indent=2)
    print("материалы записаны:", len(MATERIALS) + 1)


if __name__ == "__main__":
    main(sys.argv[1])
