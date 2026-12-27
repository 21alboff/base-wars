"""Пробные бои Арены без Studio: доля побед у опытного, среднего и новичка своим оружием, на уровень и на два ниже
(сценарий и цель — arenaodds.luau). Ничего не проверяет, показывает числа для подбора might и work в TrialRules.Levels.
Запуск: LUAU=путь/к/luau python3 tests/arenaodds.py арка [боёв] [might,might…] [work,work…]"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "preview"))
import creeps  # noqa: E402

hall, fights = int(sys.argv[1]), int(sys.argv[2]) if len(sys.argv) > 2 else 100
lists = [[float(x) for x in a.split(",")] for a in sys.argv[3:5]]
table = lambda i: "{ %s }" % ", ".join(map(str, lists[i])) if len(lists) > i else "nil"

ogre = open(os.path.join(HERE, "ogre.luau"), encoding="utf8").read()
scene = os.path.join(HERE, "_arenaodds_%d.luau" % os.getpid())  # кукла героя и заглушки из боя огра, дальше свой сценарий
with open(scene, "w", encoding="utf8") as f:
    f.write(ogre[:ogre.index("-- 1. Герой стоит вплотную")])
    f.write("\nlocal HALL, FIGHTS, MIGHTS, WORKS = %d, %d, %s, %s\n" % (hall, fights, table(0), table(1)))
    f.write(open(os.path.join(HERE, "arenaodds.luau"), encoding="utf8").read())
try:
    path = creeps.bundle("Creep_Ogre", "tests/" + os.path.basename(scene))
finally:
    os.remove(scene)
r = subprocess.run([creeps.LUAU, path], capture_output=True, text=True)
os.remove(path)
print((r.stdout + r.stderr).strip())
sys.exit(r.returncode)
