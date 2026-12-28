"""Бой паладина тьмы без Studio: настоящие Server.Trials.Paladin и PaladinRules, герои-заглушки.
Запуск: LUAU=путь/к/luau python3 tests/paladin.py"""
import os, re, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
read = lambda p: open(os.path.join(ROOT, p), encoding="utf8").read()
fix = lambda s: re.sub(r'\b(\w+):WaitForChild\("(\w+)"\)', r'"\2"', s)
src = [read("tests/preview/shim.luau"), "__NOW = 100", 'rawset(workspace, "GetServerTimeNow", function() return __NOW end)', "local __M, __C = {}, {}",
       "local function require(n) if __C[n] == nil then __C[n] = __M[n]() end return __C[n] end", "local script = {}"]
for n, p in {"PaladinRules": "src/shared/PaladinRules.lua", "Paladin": "src/server/Trials/Paladin.lua"}.items():
    src.append("__M.%s = function()\n%s\nend" % (n, fix(read(p).replace('local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")', ""))))
clip = read("src/client/BossClipData/paladin.lua")
src.append("local LEN = { %s }" % ", ".join("%s = %s" % (a, b) for a, b in re.findall(r"\t\t(\w+) = \{ len = ([\d.]+)", clip)))
src.append(read("tests/paladin.luau"))
with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
    f.write("\n".join(src))
r = subprocess.run([os.environ.get("LUAU", "luau"), f.name], capture_output=True, text=True)
os.remove(f.name)
print((r.stdout + r.stderr).strip())
sys.exit(r.returncode or "всё верно" not in r.stdout)
