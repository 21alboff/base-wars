"""Загружает слайды первого входа (Slide_*.png из scenes.py) в Roblox и пишет их номера в src/shared/Intro.lua.

Запуск: python3 tools/tutorial/upload.py ПАПКА_PNG, потом python3 tools/textures/embed_ids.py
Нужны ROBLOX_API_KEY и ROBLOX_CREATOR_ID. Номера хранит tools/textures/assets.json: та же картинка дважды не загружается.
"""
import hashlib, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "textures"))
from upload_textures import upload  # noqa: E402

REC = os.path.join(HERE, "..", "textures", "assets.json")
LUA = os.path.join(HERE, "..", "..", "src", "shared", "Intro.lua")


def main(folder):
    ids = json.load(open(REC))
    text = open(LUA, encoding="utf-8").read()
    for slide in ("match", "base", "trials"):
        name = "Slide_" + slide
        path = os.path.join(folder, name + ".png")
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") != sha:
            asset, state = upload(path, name)
            ids[name] = {"id": asset, "sha": sha}
            json.dump(ids, open(REC, "w"), indent=1, sort_keys=True)
            print(name, asset, state)
        text, n = re.subn(r'(id = "%s".*?image = )"[^"]*"' % slide, r'\g<1>"rbxassetid://%d"' % ids[name]["id"], text)
        if n != 1:
            sys.exit("в Intro.Slides нет строки " + slide)
    open(LUA, "w", encoding="utf-8").write(text)


if __name__ == "__main__":
    main(sys.argv[1])
