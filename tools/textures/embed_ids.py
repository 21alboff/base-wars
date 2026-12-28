"""Кладёт в файл игры все картинки, номера которых написаны только в скриптах.

Зачем: картинки аккаунта закрытые, игра видит их только с разрешением. При публикации Studio выдаёт его тем
картинкам, что стоят в свойствах объектов места, а номера внутри скриптов не замечает: в Studio картинка есть,
в опубликованной игре пусто. Поэтому каждый такой номер ставим ещё и в свойство объекта SurfaceAppearance
в ServerStorage.ImagePermits. Папка остаётся на сервере, телефон её не получает.
Свои звуки (HeroSounds, SoundBank) закрыты так же: их номера ставим в свойство объекта Sound.

Запуск:  python3 tools/textures/embed_ids.py          записать assets/ImagePermits.model.json
         python3 tools/textures/embed_ids.py --check  только проверить, что в файле есть все номера
"""
import json, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ImagePermits.model.json")
SKIP = {"HDAssets.lua"}  # модели: их грузит сервер
SOUNDS = {"HeroSounds.lua", "SoundBank.lua"}  # звуки: длинный номер у своих и новых, старые из библиотеки Roblox короче
ID = re.compile(r"(?<!\d)\d{13,16}(?!\d)")  # у наших картинок 14–15 цифр, у библиотечных звуков 10


def script_ids():
    found = {}
    for folder, _, files in sorted(os.walk(os.path.join(ROOT, "src"))):
        for name in sorted(files):
            if name.endswith(".lua") and name not in SKIP:
                with open(os.path.join(folder, name), encoding="utf-8") as f:
                    for number in ID.findall(f.read()):
                        found.setdefault(number, name)
    return found


def main():
    ids = script_ids()
    model = {
        "className": "Folder",
        "children": [
            {
                "name": "%s_%s" % (ids[n].split(".")[0], n),
                "className": "Sound" if ids[n] in SOUNDS else "SurfaceAppearance",
                "properties": {"SoundId" if ids[n] in SOUNDS else "ColorMap": "rbxassetid://" + n},
            }
            for n in sorted(ids)
        ],
    }
    if "--check" in sys.argv:
        with open(OUT, encoding="utf-8") as f:
            have = set(ID.findall(f.read()))
        with open(os.path.join(ROOT, "default.project.json"), encoding="utf-8") as f:
            linked = json.load(f)["tree"]["ServerStorage"].get("ImagePermits", {}).get("$path")
        missing = {n: f for n, f in ids.items() if n not in have}
        for n, f in missing.items():
            print("нет в ImagePermits: %s (%s)" % (n, f))
        if linked != "assets/ImagePermits.model.json":
            sys.exit("ImagePermits не подключён в default.project.json")
        if missing:
            sys.exit("запустите python3 tools/textures/embed_ids.py")
        print("ок: %d картинок и своих звуков из скриптов лежат в файле игры" % len(ids))
        return
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(model, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print("записано картинок и звуков:", len(ids))


if __name__ == "__main__":
    main()
