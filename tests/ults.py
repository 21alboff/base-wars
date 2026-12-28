"""Ультимейты «Танец теней» и «Костяной исполин» без Studio: настоящий Heroes/Skills под заглушкой Roblox.
Существ, стены и урон подставляет tests/ults.luau.
Запуск: LUAU=путь/к/luau python3 tests/ults.py (по умолчанию luau из PATH)."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
read = lambda p: (root / p).read_text(encoding="utf-8")
module = lambda name, path: 'MODULES["%s"] = (function()\n%s\nend)\n' % (name, read(path))
setup, scenes = read("tests/ults.luau").split("--@@SCENES@@")
shared = ["Config", "HeroLevels", "HeroUpgrades", "HeroClones"]
code = (read("tests/preview/shim.luau") + setup + "".join(module(n, "src/shared/%s.lua" % n) for n in shared)
        + module("Skills", "src/server/Heroes/Skills.lua") + scenes)
with tempfile.TemporaryDirectory() as d:
    f = Path(d) / "ults.luau"
    f.write_text(code, encoding="utf-8")
    sys.exit(1 if subprocess.run([os.environ.get("LUAU", "luau"), str(f)], env={**os.environ}).returncode else 0)
