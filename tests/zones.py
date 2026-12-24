"""Проверка опасных зон без Studio: настоящие CombatFeel, ZoneShow и StrikeFx под заглушкой Roblox.
Метки, луж и удары подставляет tests/zones.luau так, как их присылает сервер.
Запуск: LUAU=путь/к/luau python3 tests/zones.py (по умолчанию luau из PATH)."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
read = lambda p: (root / p).read_text(encoding="utf-8")
module = lambda name, path: 'MODULES["%s"] = (function()\n%s\nend)\n' % (name, read(path))
head, scenes = read("tests/zones.luau").split("--@@CLIENT@@")
code = (read("tests/preview/shim.luau") + head
        + module("Config", "src/shared/Config.lua") + module("MapGeo", "src/shared/MapGeo.lua")
        + module("WalkBob", "src/shared/WalkBob.lua")
        + module("FxShapes", "src/shared/FxShapes.lua") + module("StrikeFx", "src/client/StrikeFx.lua") + module("ZoneShow", "src/client/ZoneShow.lua")
        + ";(function()\n" + read("src/client/CombatFeel.client.lua") + "\nend)()\n" + scenes)
with tempfile.TemporaryDirectory() as d:
    f = Path(d) / "zones.luau"
    f.write_text(code, encoding="utf-8")
    sys.exit(1 if subprocess.run([os.environ.get("LUAU", "luau"), str(f)], env={**os.environ}).returncode else 0)  # luau, убитый сигналом, даёт отрицательный код: это тоже провал
