"""Проверка CreepLife без Studio: детали существа приезжают на клиент поздно и по одной (сценарий — latecreeps.luau).
Запуск: LUAU=путь/к/luau python3 tests/latecreeps.py (по умолчанию luau из PATH)."""
import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "preview"))
import creeps  # noqa: E402

bad = 0
for look in creeps.ORDER:
    path = creeps.bundle(look, "tests/latecreeps.luau")
    r = subprocess.run([creeps.LUAU, path], capture_output=True, text=True)
    os.remove(path)
    print((r.stdout + r.stderr).strip())
    bad = bad or r.returncode
sys.exit(1 if bad else 0)
