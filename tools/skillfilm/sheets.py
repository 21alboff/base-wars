"""Склеивает кадры показов (tests/preview/skillfilm.py) в листы 1024×1024, загружает их в Roblox и пишет src/shared/SkillFilms.lua.

    python3 tools/skillfilm/sheets.py КАДРЫ ЛИСТЫ            # только склеить
    python3 tools/skillfilm/sheets.py КАДРЫ ЛИСТЫ --upload   # ещё загрузить новое (ROBLOX_API_KEY, ROBLOX_CREATOR_ID)

Номера хранит tools/skillfilm/films.json: лист с тем же содержимым второй раз не загружается. После загрузки нужен
python3 tools/textures/embed_ids.py.
"""
import glob, hashlib, json, os, re, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "textures"))
W, H, COLS, ROWS, FPS, MELT = 341, 204, 3, 5, 12, 4


def sheets(frames, out):
    made = {}
    for d in sorted(glob.glob(os.path.join(frames, "*.*/"))):
        name = os.path.basename(d.rstrip("/"))
        files = sorted(glob.glob(d + "*.jpg"))
        assert files and int(os.path.basename(files[-1])[:3]) == len(files) - 1, name + ": кадры не подряд"
        pics = [Image.open(f).convert("RGB").resize((W, H), Image.LANCZOS) for f in files]
        for i in range(MELT):  # конец круга перетекает в начало
            pics[-MELT + i] = Image.blend(pics[-MELT + i], pics[0], (i + 1) / (MELT + 1))
        paths = []
        for k in range(0, len(pics), COLS * ROWS):
            sheet = Image.new("RGB", (1024, 1024))
            for i, p in enumerate(pics[k:k + COLS * ROWS]):
                sheet.paste(p, (i % COLS * W, i // COLS * H))
            path = os.path.join(out, "%s_%d.png" % (name, k // (COLS * ROWS) + 1))
            sheet.save(path)
            paths.append(path)
        made[name] = (len(pics), paths)
    return made


def main():
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    made = sheets(sys.argv[1], out)
    print("показов:", len(made), "листов:", sum(len(p) for _, p in made.values()))
    rec = os.path.join(HERE, "films.json")
    ids = json.load(open(rec)) if os.path.exists(rec) else {}
    todo = []
    for _, paths in made.values():
        for p in paths:
            sha = hashlib.sha256(open(p, "rb").read()).hexdigest()[:16]
            if ids.get(os.path.basename(p)[:-4], {}).get("sha") != sha:
                todo.append((os.path.basename(p)[:-4], p, sha))
    print("новых листов:", len(todo))
    if "--upload" not in sys.argv:
        return
    from upload_textures import upload

    def send(t):
        asset, state = upload(t[1], "SkillFilm " + t[0])
        return t, asset, state

    with ThreadPoolExecutor(4) as pool:
        for (name, _, sha), asset, state in pool.map(send, todo):
            ids[name] = {"id": asset, "sha": sha}
            with open(rec, "w") as f:
                json.dump(ids, f, indent=1, sort_keys=True)
            print(name, asset, state)
    lua = os.path.join(ROOT, "src", "shared", "SkillFilms.lua")
    lines = dict(re.findall(r'^\t\t\["([^"]+)"\] = (\{.*\}),$', open(lua, encoding="utf8").read(), re.M))  # переснятые заменим, остальные останутся
    for name, (n, paths) in made.items():
        lines[name] = "{ n = %d, ids = { %s } }" % (n, ", ".join("%d" % ids[os.path.basename(p)[:-4]]["id"] for p in paths))
    with open(lua, "w", encoding="utf8") as f:
        f.write('-- ModuleScript "SkillFilms" -> ReplicatedStorage.Shared\n-- Показы способностей для окна прокачки: листы кадров, играет их src/client/SkillFilm.lua.\n'
                "-- Файл пишет tools/skillfilm/sheets.py, руками не править. n — кадров в показе, ids — листы по порядку.\n"
                "return {\n\tfps = %d, w = %d, h = %d, cols = %d, rows = %d,\n\tfilms = {\n" % (FPS, W, H, COLS, ROWS))
        for name, line in sorted(lines.items()):
            f.write('\t\t["%s"] = %s,\n' % (name, line))
        f.write("\t},\n}\n")


if __name__ == "__main__":
    main()
