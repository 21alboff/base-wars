"""Загружает иконки и гербы из assets/icons в Roblox и вписывает номера в Theme.Icons (src/client/Theme.lua).

Запуск: python3 tools/icons/upload_icons.py
Нужны ROBLOX_API_KEY и ROBLOX_CREATOR_ID (как у tools/hdcloud). Номера хранятся в assets.json рядом:
картинка с тем же содержимым второй раз не загружается.
"""
import hashlib, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "textures"))
from upload_textures import upload  # noqa: E402


def main():
    folder = os.path.join(ROOT, "assets", "icons")
    rec = os.path.join(HERE, "assets.json")
    ids = json.load(open(rec)) if os.path.exists(rec) else {}
    for f in sorted(os.listdir(folder)):
        if not f.endswith(".png"):
            continue
        name, path = f[:-4], os.path.join(folder, f)
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
        if ids.get(name, {}).get("sha") == sha:
            continue
        asset, state = upload(path, "ui_" + name)
        ids[name] = {"id": asset, "sha": sha}
        json.dump(ids, open(rec, "w"), indent=1, sort_keys=True)
        print("%-18s %s %s" % (name, asset, state), flush=True)

    theme = os.path.join(ROOT, "src", "client", "Theme.lua")
    text = open(theme, encoding="utf-8").read()
    head, rest = text.split("Theme.Icons = {", 1)
    table, tail = rest.split("\n}", 1)
    for name, a in ids.items():
        table, n = re.subn(r'(\n\t%s = )"[^"]*"' % name, r'\g<1>"rbxassetid://%d"' % a["id"], table)
        if n != 1:
            sys.exit("в Theme.Icons нет строки " + name)
    open(theme, "w", encoding="utf-8").write(head + "Theme.Icons = {" + table + "\n}" + tail)
    print("номера вписаны:", len(ids))


if __name__ == "__main__":
    main()
