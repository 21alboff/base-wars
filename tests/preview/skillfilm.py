"""Снимает показы способностей для окна прокачки: настоящие эффекты игры, модели героев, волков и скелетов, лес и солнце.

    LUAU=путь/luau THREE=папка/node_modules/three python3 tests/preview/skillfilm.py МОДЕЛИ ГЕРОИ ПАПКА [показы через запятую|all] [--size 682x408] [--fps 12] [--dry]

МОДЕЛИ — папка hdcloud (creeps, bones, weapons, fx, map), ГЕРОИ — папка с mage.glb, rogue.glb, necro.glb (tools/skillfilm/heroes.py).
Кадры кладёт в ПАПКА/показ/номер.jpg, 12 в секунду. Листы для игры из них собирает tools/skillfilm/sheets.py.
"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import attackfilm, render  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    a, size, dry, fps = [], "682x408", False, 12
    args = iter(sys.argv[1:])
    for x in args:
        if x == "--size":
            size = next(args)
        elif x == "--fps":
            fps = int(next(args))
        elif x == "--dry":
            dry = True
        else:
            a.append(x)
    models, heroes, out = a[:3]
    only = a[3] if len(a) > 3 else "all"
    w, h = map(int, size.split("x"))
    os.makedirs(out, exist_ok=True)
    code = attackfilm.script("Creep_Wolf", "skillfilm.luau")
    demos = open(os.path.join(attackfilm.ROOT, "tools/skillfilm/SkillDemos.lua"), encoding="utf8").read()
    if os.environ.get("SCENE"):  # своя сцена, которой нет в игре
        demos = demos.replace("\nreturn SkillDemos", "\n" + open(os.environ["SCENE"], encoding="utf8").read() + "\nreturn SkillDemos")
    cut = code.index('local LOOK = "')
    code = code[:cut] + '__MODULES["SkillDemos"] = function()\n%s\nend\nlocal ONLY, ASPECT, FILM_FPS = "%s", %f, %d\n' % (demos, only, w / h, fps) + code[cut:]
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
        f.write(code)
    r = subprocess.run([attackfilm.LUAU, f.name], capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stdout[-300:] + r.stderr[-2500:] + f.name)
    os.remove(f.name)
    dump = os.path.join(out, "film-%d.txt" % os.getpid())
    open(dump, "w").write(r.stdout)
    print("\n".join(line for line in r.stdout.splitlines() if line.startswith("CLIP")))
    if dry:
        return
    tex = os.path.join(out, "tex")
    if not os.path.exists(tex):
        for tool in ("make_slash.py", "make_fx.py"):
            subprocess.run([sys.executable, os.path.join(attackfilm.ROOT, "tools/textures", tool), tex], check=True, stdout=subprocess.DEVNULL)
    # скелеты, костяную стену и подписи расставляет SkillDemo.lua
    stage = dump + ".json"
    dirs = ":".join(os.path.join(models, d) for d in ("creeps", "bones", "weapons"))
    subprocess.run(["node", os.path.join(HERE, "skilldemos.mjs"), out, only, str(fps), size], check=True, stdout=subprocess.DEVNULL, env=dict(os.environ, MODELS=dirs, DUMP=stage))
    subprocess.run(["node", os.path.join(HERE, "skillfilm.mjs"), dump, models, heroes, tex, out, size], check=True)
    if not os.environ.get("KEEP"):
        os.remove(dump)
        os.remove(stage)


if __name__ == "__main__":
    main()
