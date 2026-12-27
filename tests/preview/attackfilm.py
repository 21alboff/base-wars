"""Ролик новых атак героев и существ без Studio: настоящий код эффектов и движений, модели существ, освещение приблизительное.

    LUAU=путь/luau THREE=папка/node_modules/three python3 tests/preview/attackfilm.py МОДЕЛИ_СУЩЕСТВ МОДЕЛИ_FX ПАПКА [фильтр] [--every 3]

Кадры каждой сцены кладёт в ПАПКА/имя_сцены. LITE=1 — лёгкая графика.
"""
import json, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import creeps, render  # noqa: E402
from rigpose import ROOT, LUAU  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))


def script(look, scenes=None):
    path = creeps.bundle(look)
    src = open(path, encoding="utf8").read()
    os.remove(path)
    cut = src.index('local LOOK = "')
    head = src[:cut]
    head = head.replace("\n__NOW = 100\n", """
__NOW = 100
NumberSequence = { new = function(a, b) return b and { { 0, a }, { 1, b } } or a end }
NumberSequenceKeypoint = { new = function(t, v) return { t, v } end }
NumberRange = { new = function(a, b) return { a, b or a } end }
ColorSequence = { new = function(a, b) return b and { a, b } or a end }
""")
    if os.environ.get("SIDE"):  # бой с камерой сбоку
        head += "\nSIDE = true\n"
    if os.environ.get("LITE"):
        head = head.replace("isOn = function() return false end", "isOn = function() return true end")
    for name, p in (("BlazeTex", "src/client/BlazeTex.lua"), ("BlazeFx", "src/client/BlazeFx.lua"), ("SkillShow", "src/client/SkillShow.lua"), ("SkillPoses", "src/shared/SkillPoses.lua"), ("TrialBosses", "src/shared/TrialBosses.lua"), ("TrialRules", "src/shared/TrialRules.lua"), ("MinotaurRules", "src/shared/MinotaurRules.lua"), ("Minotaur", "src/server/Trials/Minotaur.lua"), ("Monsters", "src/server/Trials/Monsters.lua")):
        code = render.REQ.sub(lambda m: '__req("%s")' % creeps.re.findall(r'"([A-Za-z_]\w*)"', m[1])[-1], open(os.path.join(ROOT, p), encoding="utf8").read())
        head += '__MODULES["%s"] = function()\nlocal script = { Parent = { Parent = {} } }\n%s\nend\n' % (name, code)
    poses = open(os.path.join(HERE, "skillposes.luau"), encoding="utf8").read()
    body = poses[poses.index("local R = math.rad"):poses.index('for _, class in ipairs({ "mage"')]
    body = body.replace("local function frame(title, pose, blade, class)", "local function bodyFrame(title, pose, blade, class, shift)\n\tshift = shift or Vector3.new(0, 0, 0)")
    body = body.replace("CFrame.new(0, 3.05, 0)", "(HERO_AT or CFrame.new(0, 3.05, 0) + shift)")
    film = open(os.path.join(HERE, "attackfilm.luau"), encoding="utf8").read()
    if scenes:  # другой сценарий на той же заглушке и той же печати кадра (bossacts.luau)
        film = film[:film.index("-- Сцены. Герой в нуле")] + "\n" + open(os.path.join(HERE, scenes), encoding="utf8").read()
    film = render.REQ.sub(lambda m: '__req("%s")' % creeps.re.findall(r'"([A-Za-z_]\w*)"', m[1])[-1], film)
    return head + 'local LOOK = "%s"\nlocal P = __req("SkillPoses")\n%s\n%s' % (look, body, film)


def main():
    a = [x for x in sys.argv[1:] if not x.startswith("--")]
    every = sys.argv[sys.argv.index("--every") + 1] if "--every" in sys.argv else "1"
    if "--every" in sys.argv:
        a.remove(every)
    beasts, fx, out = a[:3]
    only = a[3] if len(a) > 3 else ""
    os.makedirs(out, exist_ok=True)
    for look in ("Creep_Wolf", "Creep_WolfLeader", "Creep_Boar", "Creep_ForestGolem", "Creep_Troll"):
        f = tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8")
        f.write(script(look))
        f.close()
        r = subprocess.run([LUAU, f.name], capture_output=True, text=True)
        if r.returncode:
            sys.exit(look + ": " + r.stdout[-300:] + r.stderr[-2500:] + f.name)
        os.remove(f.name)
        dump = os.path.join(out, look + ".txt")
        open(dump, "w").write(r.stdout)
        names = [l[5:].split("|")[0] for l in r.stdout.splitlines() if l.startswith("CLIP ")]
        print(look, names, [l for l in r.stdout.splitlines() if l.startswith("PEAK")])
        print("\n".join(l for l in r.stdout.splitlines() if l.startswith("SLIP")))
        if "--dry" in sys.argv or not any(only in n for n in names):
            continue
        tex = os.path.join(out, "tex")
        if not os.path.exists(tex):
            subprocess.run([sys.executable, os.path.join(ROOT, "tools/textures/make_slash.py"), tex], check=True, stdout=subprocess.DEVNULL)
            subprocess.run([sys.executable, os.path.join(ROOT, "tools/textures/make_fx.py"), tex], check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["node", os.path.join(HERE, "attackfilm.mjs"), dump, os.path.join(beasts, look, "model.glb"), fx, tex, out, only, every], check=True)


if __name__ == "__main__":
    main()
