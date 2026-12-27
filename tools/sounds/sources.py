"""Список записей, из которых собраны звуки: sources.py index.json > SOURCES.md"""
import json, sys
from recipes import *
for _, _, f in SOUNDS.values():
    f()
files = {str(r["file"]).split(".")[0]: r for r in json.load(open(sys.argv[1]))["files"]}
print("# Записи в звуках боя\n\nВсе с лицензией CC0: оплата и указание авторов не нужны. Папка с файлами задаётся переменной SOUND_REC.\n")
for u in sorted(map(str, USED)):
    if u.startswith("k_"):
        print("- %s: Kenney, Impact Sounds, https://kenney.nl/assets/impact-sounds" % u)
    else:
        r = files[u]; assert r["licence"] == "CC0-1.0", u
        print("- %s: «%s», %s, %s" % (u, r["title"], r["author"], r["page"]))
