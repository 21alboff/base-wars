"""Загружает фоны живых обложек из assets/covers в Roblox и вписывает номера в SetCover.Images (src/client/SetCover.lua).

Запуск: python3 tools/covers/upload_covers.py, потом python3 tools/textures/embed_ids.py
Нужны ROBLOX_API_KEY и ROBLOX_CREATOR_ID (как у tools/hdcloud). Картинка с тем же содержимым второй раз не загружается.
"""
import hashlib
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "textures"))
from upload_textures import upload  # noqa: E402


def main():
    folder, rec = os.path.join(ROOT, "assets", "covers"), os.path.join(HERE, "assets.json")
    lua = os.path.join(ROOT, "src", "client", "SetCover.lua")
    ids = json.load(open(rec)) if os.path.exists(rec) else {}
    for f in sorted(os.listdir(folder)):
        name, path = f[:-4], os.path.join(folder, f)
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") != sha:
            asset, state = upload(path, "cover_" + name)
            ids[name] = {"id": asset, "sha": sha}
            json.dump(ids, open(rec, "w"), indent=1, sort_keys=True)
            print("%-8s %s %s" % (name, asset, state), flush=True)
    text = open(lua, encoding="utf-8").read()
    for name, a in ids.items():
        text, n = re.subn(r'(\n\t%s = )"[^"]*"' % name, r'\g<1>"rbxassetid://%d"' % a["id"], text, count=1)
        if n != 1:
            sys.exit("в SetCover.Images нет строки " + name)
    open(lua, "w", encoding="utf-8").write(text)


if __name__ == "__main__":
    main()
