"""Загружает картинки эффектов (paint.py) в Roblox и пишет их номера в src/client/BlazeTex.lua.

    python3 tools/effects/upload.py ПАПКА_С_PNG

Нужны ROBLOX_API_KEY и ROBLOX_CREATOR_ID. Номера хранит tools/effects/textures.json: картинка с тем же содержимым
второй раз не загружается.
"""
import glob
import hashlib
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "textures"))
from upload_textures import upload  # noqa: E402


def main(src):
    rec = os.path.join(HERE, "textures.json")
    ids = json.load(open(rec)) if os.path.exists(rec) else {}
    todo = []
    for path in sorted(glob.glob(os.path.join(src, "Fx*.png"))):
        name = os.path.basename(path)[:-4]
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") != sha:
            todo.append((name, path, sha))
    print("новых картинок:", len(todo))

    def send(t):
        return t, upload(t[1], t[0])

    with ThreadPoolExecutor(4) as pool:
        for (name, _, sha), (asset, state) in pool.map(send, todo):
            ids[name] = {"id": asset, "sha": sha}
            with open(rec, "w") as f:
                json.dump(ids, f, indent=1, sort_keys=True)
            print(name, asset, state)
    with open(os.path.join(ROOT, "src", "client", "BlazeTex.lua"), "w", encoding="utf8") as f:
        f.write('-- ModuleScript "BlazeTex" -> StarterPlayerScripts.Client\n-- Номера картинок «Могильного пламени» (BlazeFx). Файл пишет tools/effects/upload.py\nreturn {\n')
        for name in sorted(ids):
            f.write('\t%s = "rbxassetid://%d",\n' % (name, ids[name]["id"]))
        f.write("}\n")


if __name__ == "__main__":
    main(sys.argv[1])
