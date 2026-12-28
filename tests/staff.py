"""Проверка выстрела посоха у клиента без Studio: настоящие HeroCombat, SkillShow, HitPunch и StrikeFx под заглушкой Roblox.
Сценарии в tests/staff.luau: свой выстрел, ответ сервера на него и чужой выстрел из StaffBolt.
Что шлёт сервер, проверяет tests/preview/render.py lobby.
Запуск: LUAU=путь/к/luau python3 tests/staff.py (по умолчанию luau из PATH)."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
read = lambda p: (root / p).read_text(encoding="utf-8")
module = lambda name, path: 'MODULES["%s"] = (function()\n%s\nend)\n' % (name, read(path))
# часы, очередь отложенных вызовов и сервисы те же, что в проверке зон
head = read("tests/zones.luau").split("--@@CLIENT@@")[0]
setup, scenes = read("tests/staff.luau").split("--@@CLIENT@@")
shared = ["Config", "SoundBank", "Sight", "HeroCombat", "HomeBaseRules", "DamageJuice", "BossViewRules"]
client = ["StrikeFx", "FxShapes", "BlazeTex", "BlazeFx", "SkillShow", "HitPunch", "UiFit", "StaffTip", "NoteText", "HintTip"]
paths = {n: "src/shared/%s.lua" % n for n in shared} | {n: "src/client/%s.lua" % n for n in client}
paths["FxShapes"] = "src/shared/FxShapes.lua"
code = (read("tests/preview/shim.luau") + head + "".join(module(n, p) for n, p in paths.items()) + setup
        + ";(function()\n" + read("src/client/HeroCombat.client.lua") + "\nSHOOT = shootStaff\nend)()\n" + scenes)
with tempfile.TemporaryDirectory() as d:
    f = Path(d) / "staff.luau"
    f.write_text(code, encoding="utf-8")
    sys.exit(1 if subprocess.run([os.environ.get("LUAU", "luau"), str(f)], env={**os.environ}).returncode else 0)  # luau, убитый сигналом, даёт отрицательный код: это тоже провал
