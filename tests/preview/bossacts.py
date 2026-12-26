"""Ролик сценок боссов перед боем без Studio: настоящие BossActs, BeastPose, GiantPose, времена и камера показа.

    LUAU=путь/luau THREE=папка/node_modules/three python3 tests/preview/bossacts.py МОДЕЛИ_СУЩЕСТВ МОДЕЛИ_FX ПАПКА [номера 1,6] [--every 3] [--dry] [--act]

--en — имя по-английски; буквы берутся из SIGNS=папка (tools/lettering/brush.py).
--act — только сама сценка, без выхода из ворот и рёва. Кадры кладёт в ПАПКА/boss.НОМЕР.
"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import attackfilm  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))


def porter():
    """Скелет крысолюда таблицей Luau: { вправо, вверх, вперёд со знаком игры, старшая }."""
    sys.path.insert(0, os.path.join(attackfilm.ROOT, "tools/hdcloud"))
    import ast
    src = open(os.path.join(attackfilm.ROOT, "tools/hdcloud/porter_rig.py"), encoding="utf8").read()
    tree = ast.parse(src)  # сам файл требует bpy, нужны только таблицы и bones()
    keep = [n for n in tree.body if isinstance(n, ast.Assign) or isinstance(n, ast.FunctionDef) and n.name == "bones"]
    space = {}
    exec(compile(ast.Module(keep, []), "porter_rig", "exec"), space)
    return "{ %s }" % ", ".join('%s = { %g, %g, %g%s }' % (n, -h[0], h[2], h[1], ', "%s"' % up if up else "") for n, (h, _, up) in space["bones"]().items())


def main():
    a = [x for x in sys.argv[1:] if not x.startswith("--")]
    every = sys.argv[sys.argv.index("--every") + 1] if "--every" in sys.argv else "1"
    if "--every" in sys.argv:
        a.remove(every)
    beasts, fx, out = a[:3]
    levels = a[3] if len(a) > 3 else "1,2,3,4,5,6,7,8,9,10"
    os.makedirs(out, exist_ok=True)
    code = attackfilm.script("Creep_Wolf", "bossacts.luau").replace("__ONLY__", "{ %s }" % levels).replace("__LANG__", '"%s"' % ("en" if "--en" in sys.argv else "ru")).replace("__ACT__", str("--act" in sys.argv).lower())
    code = code.replace("__PORTER__", porter())
    f = tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8")
    f.write(code)
    f.close()
    r = subprocess.run([attackfilm.LUAU, f.name], capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stdout[-300:] + r.stderr[-2500:] + f.name)
    os.remove(f.name)
    dump = os.path.join(out, "acts-%s.txt" % levels.replace(",", "-"))
    open(dump, "w").write(r.stdout)
    print("\n".join(l for l in r.stdout.splitlines() if l.startswith(("CLIP", "PEAK", "CHECK"))))
    if "--dry" in sys.argv:
        return
    tex = os.path.join(out, "tex")
    if not os.path.exists(tex):
        for tool in ("make_slash.py", "make_fx.py"):
            subprocess.run([sys.executable, os.path.join(attackfilm.ROOT, "tools/textures", tool), tex], check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["node", os.path.join(HERE, "attackfilm.mjs"), dump, os.path.join(beasts, "Creep_Wolf", "model.glb"), fx, tex, out, "boss.", every], check=True)


if __name__ == "__main__":
    main()
