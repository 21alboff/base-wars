"""Проверка прямой видимости: подставляет src/shared/Sight.lua в tests/sight.luau и запускает luau.
Запуск: LUAU=путь/к/luau python3 tests/sight.py (по умолчанию luau из PATH)."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
test = (root / "tests/sight.luau").read_text(encoding="utf-8").splitlines()
sight = (root / "src/shared/Sight.lua").read_text(encoding="utf-8")
code = "\n".join(sight if "--@@SIGHT@@" in line else line for line in test)
with tempfile.TemporaryDirectory() as d:
    f = Path(d) / "sight.luau"
    f.write_text(code, encoding="utf-8")
    sys.exit(subprocess.run([os.environ.get("LUAU", "luau"), str(f)]).returncode)
