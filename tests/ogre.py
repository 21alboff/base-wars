"""Бой огра-щёголя без Studio: настоящие Heroes/Creeps, OgreFight, CreepLife и OgrePose на заглушке Roblox (сценарий — ogre.luau).
Проверяет приёмы, захват, бросок трости и баланс. Запуск: LUAU=путь/к/luau python3 tests/ogre.py"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "preview"))
import creeps  # noqa: E402

path = creeps.bundle("Creep_Ogre", "tests/ogre.luau")
r = subprocess.run([creeps.LUAU, path], capture_output=True, text=True)
os.remove(path)
print((r.stdout + r.stderr).strip())
sys.exit(0 if r.returncode == 0 and "огр: всё сошлось" in r.stdout else 1)
