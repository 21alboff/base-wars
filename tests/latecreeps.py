"""Проверка CreepLife без Studio: детали существа приезжают на клиент поздно и по одной (сценарий — latecreeps.luau).
Запуск: LUAU=путь/к/luau python3 tests/latecreeps.py (по умолчанию luau из PATH)."""
import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "preview"))
import creeps  # noqa: E402

bad = len(creeps.ORDER) < 5  # волк, вожак, кабан, голем, тролль; огр — ниже
for look in creeps.ORDER + ["Creep_Ogre"]:
    path = creeps.bundle(look, "tests/latecreeps.luau")
    r = subprocess.run([creeps.LUAU, path], capture_output=True, text=True)
    os.remove(path)
    print((r.stdout + r.stderr).strip())
    bad = bad or r.returncode != 0 or "поздние детали оживают" not in r.stdout
sys.exit(1 if bad else 0)
