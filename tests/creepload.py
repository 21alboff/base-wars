"""Проверка CreepLoad без Studio: пока сетка зверя качается, игрок видит его из деталей.
Запуск: LUAU=путь/к/luau python3 tests/creepload.py (по умолчанию luau из PATH)."""
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STUBS = r'''
local NOW, queue, waits = 0, {}, 0
local function push(t, co, ...) table.insert(queue, { t, co, ... }) end
local function resume(co) local ok, e = coroutine.resume(co) if not ok then error(e, 0) end end
local task = { spawn = function(f, ...) local a = { ... } local co = coroutine.create(function() f(table.unpack(a)) end) resume(co) end,
	delay = function(t, f) push(NOW + t, coroutine.create(f)) end,
	wait = function(t) waits += 1 push(NOW + (t or 0.03), coroutine.running()) coroutine.yield() end }
local function run(till)
	while true do
		table.sort(queue, function(a, b) return a[1] < b[1] end)
		if not queue[1] or queue[1][1] > till then break end
		local q = table.remove(queue, 1)
		NOW = q[1]
		resume(q[2])
	end
	NOW = till
end
local os = { clock = function() return NOW end }
local function signal() local fs = {} return { Connect = function(_, f) table.insert(fs, f) end, fire = function(...) for _, f in ipairs(fs) do f(...) end end } end
local function inst(class, name, props)
	local o = props or {}
	o.LocalTransparencyModifier = 0
	o.ClassName, o.Name, o.kids, o.ChildAdded, o.DescendantAdded, o.changed = class, name, {}, signal(), signal(), signal()
	function o:IsA(c) return c == class or c == "BasePart" and (class == "Part" or class == "MeshPart") end
	function o:GetAttribute(n) return self["@" .. n] end
	function o:SetAttribute(n, v) self["@" .. n] = v self.changed.fire() end
	function o:GetAttributeChangedSignal() return self.changed end
	function o:GetChildren() return table.clone(self.kids) end
	function o:GetDescendants() local l = {} for _, k in ipairs(self.kids) do table.insert(l, k) for _, d in ipairs(k:GetDescendants()) do table.insert(l, d) end end return l end
	function o:FindFirstChild(n) for _, k in ipairs(self.kids) do if k.Name == n then return k end end return nil end
	function o:WaitForChild(n) return self:FindFirstChild(n) or n end
	function o:add(k) table.insert(self.kids, k) k.Parent = self self.ChildAdded.fire(k) self.DescendantAdded.fire(k) return k end
	return o
end
local Enum = { AssetFetchStatus = { Success = 1, Failure = 2, None = 3 } }
local LOADED, SPEED = {}, {}
local tagged = signal()
local services = {
	CollectionService = { GetInstanceAddedSignal = function() return tagged end, GetTagged = function() return {} end },
	ContentProvider = {
		GetAssetFetchStatus = function(_, id) return LOADED[id] and 1 or 3 end,
		PreloadAsync = function(_, list, f)
			for _, p in ipairs(list) do
				local s = SPEED[p.MeshId]
				task.wait(s.time)
				if s.fails > 0 then s.fails -= 1 f(p.MeshId, 2) else LOADED[p.MeshId] = true f(p.MeshId, 1) end
			end
		end },
	ReplicatedStorage = inst("Folder", "RS"),
}
local game = { GetService = function(_, n) return services[n] end }
local workspace = inst("Workspace", "W")
services.ReplicatedStorage:add(inst("Folder", "Shared"))
local require = function() return { TAG = "TrialCreep" } end
'''
CASES = r'''
local function zver(id, late)
	local m = inst("Model", "Волк")
	m.Parent = workspace
	m:add(inst("Part", "HumanoidRootPart", { Transparency = 1 }))
	m:add(inst("Part", "Body", { Transparency = 1 }))
	m:add(inst("Part", "Head", { Transparency = 1 }))
	local hd = inst("Model", "HD")
	local mesh = inst("MeshPart", "Mesh", { MeshId = id, Transparency = 0 })
	if not late then hd:add(mesh) end
	return m, hd, mesh
end
local function seen(m, want, what)
	local got = m:FindFirstChild("Body").Transparency == 0 and m:FindFirstChild("Head").Transparency == 0
	assert(got == want, what)
	assert(m:FindFirstChild("HumanoidRootPart").Transparency == 1, what .. ": корень показывать нельзя")
end
-- медленная сеть
SPEED.a = { time = 5, fails = 0 }
local m, hd = zver("a")
tagged.fire(m)
m:add(hd)
run(0.2) seen(m, false, "мелькнул раньше срока")
run(1) seen(m, true, "сетка качается, а зверь невидим")
run(6) seen(m, false, "сетка приехала, а детали остались")
-- второй такой же приходит готовым
local m2, hd2 = zver("a")
tagged.fire(m2) m2:add(hd2)
run(8) seen(m2, false, "сетка уже есть, детали не нужны")
-- быстрая сеть: ничего не мелькает
SPEED.b = { time = 0.1, fails = 0 }
local m3, hd3 = zver("b")
tagged.fire(m3) m3:add(hd3)
run(8.05) seen(m3, false, "быстрая сеть") run(10) seen(m3, false, "быстрая сеть")
-- дважды не скачалась: детали стоят до удачи
SPEED.c = { time = 1, fails = 2 }
local m4, hd4 = zver("c")
tagged.fire(m4) m4:add(hd4)
run(12) seen(m4, true, "сетка не скачалась") run(17) seen(m4, true, "сетка не скачалась дважды") run(30) seen(m4, false, "удачу не заметили")
-- не скачалась, но потом приехала сама, пока ждём следующей попытки: двойным зверь не стоит
SPEED.f = { time = 1, fails = 99 }
local m7, hd7 = zver("f")
tagged.fire(m7) m7:add(hd7)
run(31.8) seen(m7, true, "сетка не скачалась")
LOADED.f = true
run(32.1) seen(m7, false, "сетка приехала сама, а детали остались")
-- сама модель доехала позже папки; зверь лагеря
SPEED.d = { time = 1, fails = 0 }
local folder = inst("Folder", "Creeps")
workspace:add(folder)
local m5, hd5, mesh5 = zver("d", true)
folder:add(m5) m5:add(hd5)
run(35) seen(m5, true, "сетка ещё не доехала с сервера")
hd5:add(mesh5)
run(38) seen(m5, false, "поздняя сетка приехала")
-- две сетки: первая готова раньше, вместе с деталями она не стоит; поздняя деталь тоже видна
SPEED.g, SPEED.h = { time = 0.1, fails = 0 }, { time = 3, fails = 0 }
local m8, hd8, mesh8 = zver("g")
local other = hd8:add(inst("MeshPart", "Mesh2", { MeshId = "h", Transparency = 0 }))
tagged.fire(m8) m8:add(hd8)
run(39) seen(m8, true, "вторая сетка качается")
assert(mesh8.LocalTransparencyModifier == 1, "первая сетка стоит вместе с деталями")
mesh8.LocalTransparencyModifier = 0 -- показ выхода кончился и открыл всю модель
run(39.3) assert(mesh8.LocalTransparencyModifier == 1, "после показа первая сетка осталась видна вместе с деталями")
local tail = m8:add(inst("Part", "Tail", { Transparency = 1 }))
run(39.5) assert(tail.Transparency == 0, "поздняя деталь осталась прозрачной")
run(42) seen(m8, false, "обе сетки приехали")
assert(tail.Transparency == 1 and mesh8.LocalTransparencyModifier == 0 and other.LocalTransparencyModifier == 0, "после загрузки видны не те")
-- первая сетка уже есть у игрока, вторая ещё не дошла с сервера: модель не готова
SPEED.n = { time = 1, fails = 0 }
local m10, hd10 = zver("a")
hd10["@Meshes"] = 2
tagged.fire(m10) m10:add(hd10)
run(NOW + 1) seen(m10, true, "вторую сетку никто не ждёт")
hd10:add(inst("MeshPart", "Mesh2", { MeshId = "n", Transparency = 0 }))
run(NOW + 2) seen(m10, false, "вторая сетка приехала, а детали остались")
-- число сеток дошло после готовой первой; у другого вторая сетка пришла без всякого числа
SPEED.p, SPEED.q = { time = 1, fails = 0 }, { time = 1, fails = 0 }
for _, case in ipairs({ { "p", true }, { "q", false } }) do
	local mm, hh = zver("a")
	tagged.fire(mm) mm:add(hh)
	run(NOW + 1) seen(mm, false, "первая сетка готова")
	if case[2] then
		hh:SetAttribute("Meshes", 2)
		run(NOW + 0.5) seen(mm, true, "число сеток пришло поздно, а вторую не ждут")
	end
	hh:add(inst("MeshPart", "Mesh2", { MeshId = case[1], Transparency = 0 }))
	run(NOW + 0.6) seen(mm, true, "вторая сетка качается, а детали спрятаны")
	run(NOW + 2) seen(mm, false, "вторая сетка приехала, а детали остались")
end
-- часть не придёт никогда: детали стоят, а проверки через минуту редкие
local m11, hd11 = zver("a")
hd11["@Meshes"] = 2
tagged.fire(m11) m11:add(hd11)
run(NOW + 70) waits = 0
run(NOW + 60) seen(m11, true, "без части тела запасной вид должен стоять")
assert(waits <= 62, "через минуту проверки всё ещё частые: " .. waits)
m11.Parent = nil
-- зверь лопнул, пока сетка качалась: приехавшая сетка его не воскрешает
SPEED.k = { time = 2, fails = 0 }
local m9, hd9, mesh9 = zver("k")
tagged.fire(m9) m9:add(hd9)
run(NOW + 1)
for _, d in ipairs(m9:GetDescendants()) do d.LocalTransparencyModifier = 1 end
run(NOW + 5) assert(mesh9.LocalTransparencyModifier == 1, "лопнувший зверь появился снова")
-- зверь погиб, пока сетка качалась: ожидание не висит вечно
SPEED.e = { time = 1, fails = 99 }
local m6, hd6 = zver("e")
tagged.fire(m6) m6:add(hd6)
run(NOW + 5) m6.Parent = nil
run(NOW + 250) assert(#queue == 0, "после гибели осталось ожидание")
print("загрузка моделей существ: все проверки пройдены")
'''
src = open(os.path.join(ROOT, "src/client/CreepLoad.client.lua"), encoding="utf8").read()
with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
    f.write(STUBS + "\ndo\n" + src + "\nend\n" + CASES)
r = subprocess.run([os.environ.get("LUAU", "luau"), f.name], capture_output=True, text=True)
os.remove(f.name)
print((r.stdout + r.stderr).strip())
sys.exit(r.returncode or "все проверки пройдены" not in r.stdout)
