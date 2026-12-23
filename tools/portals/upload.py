"""Загружает картинки порталов в Roblox и пишет их номера в src/shared/PortalArt.lua.

Запуск: python3 tools/portals/upload.py ПАПКА_PNG
Нужны ROBLOX_API_KEY и ROBLOX_CREATOR_ID. Номера хранит tools/textures/assets.json: та же картинка дважды не загружается.
"""
import hashlib, json, os, sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "textures"))
from upload_textures import upload  # noqa: E402

REC = os.path.join(HERE, "..", "textures", "assets.json")
SCENES, KINDS = ("duel", "team", "bot", "teambot", "trials", "home", "tutorial"), ("far", "mid", "near", "lite")


def main(folder):
    ids = json.load(open(REC))
    todo = []
    for f in sorted(os.listdir(folder)):
        if f.startswith("Portal") and f.endswith(".png"):
            sha = hashlib.sha256(open(os.path.join(folder, f), "rb").read()).hexdigest()[:16]
            if ids.get(f[:-4], {}).get("sha") != sha:
                todo.append((f[:-4], sha))
    with ThreadPoolExecutor(3) as pool:
        for (name, sha), (asset, state) in zip(todo, pool.map(lambda t: upload(os.path.join(folder, t[0] + ".png"), t[0]), todo)):
            ids[name] = {"id": asset, "sha": sha}
            json.dump(ids, open(REC, "w"), indent=1, sort_keys=True)
            print("%-24s %s %s" % (name, asset, state))
    out = ["-- ModuleScript \"PortalArt\" -> ReplicatedStorage.Shared",
           "-- Номера картинок порталов лобби. Пишет tools/portals/upload.py, руками не править.", "", "return {", "\tScenes = {"]
    for s in SCENES:
        out.append("\t\t%s = { %s }," % (s, ", ".join("%s = %d" % (k, ids["Portal_%s_%s" % (s, k)]["id"]) for k in KINDS)))
    out.append("\t},")
    out += ["\t%s = %d," % (k, ids["Portal%s_color" % k]["id"]) for k in ("Rim", "Ring", "Mote", "Shade")]
    open(os.path.join(HERE, "..", "..", "src", "shared", "PortalArt.lua"), "w").write("\n".join(out + ["}", ""]))


if __name__ == "__main__":
    main(sys.argv[1])
