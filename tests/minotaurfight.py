"""Бой минотавра без Studio: настоящие Server.Trials.Minotaur и MinotaurRules, герои-заглушки.
Запуск: LUAU=путь/к/luau python3 tests/minotaurfight.py"""
import os, re, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
read = lambda p: open(os.path.join(ROOT, p), encoding="utf8").read()
fix = lambda s: re.sub(r'\b(\w+):WaitForChild\("(\w+)"\)', r'"\2"', s)
src = [read("tests/preview/shim.luau"), "__NOW = 100", 'rawset(workspace, "GetServerTimeNow", function() return __NOW end)', "local __M, __C = {}, {}",
       "local function require(n) if __C[n] == nil then __C[n] = __M[n]() end return __C[n] end", "local script = {}"]
for n, p in {"Config": "src/shared/Config.lua", "HeroCombat": "src/shared/HeroCombat.lua", "MinotaurRules": "src/shared/MinotaurRules.lua", "Minotaur": "src/server/Trials/Minotaur.lua"}.items():
    s = read(p)
    if n == "Minotaur":
        s = s.replace('local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")', "")
    src.append("__M.%s = function()\n%s\nend" % (n, fix(s)))
src.append(read("tests/minotaurfight.luau"))
with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
    f.write("\n".join(src))
r = subprocess.run([os.environ.get("LUAU", "luau"), f.name], capture_output=True, text=True)
os.remove(f.name)
print((r.stdout + r.stderr).strip())
sys.exit(r.returncode or "всё верно" not in r.stdout)
