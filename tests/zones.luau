--!nocheck
-- Сценарии для tests/zones.py: что рисуется, когда зона появилась, ударила, сбита или исчезла. Время своё: CLOCK.
CLOCK = 0
os = { clock = function() return CLOCK end }
local queue = {}
local function later(t, f, ...)
	table.insert(queue, { CLOCK + t, f, { ... } })
end
local function resume(co, ...)
	local ok, wait = coroutine.resume(co, ...)
	assert(ok, wait)
	if coroutine.status(co) ~= "dead" then
		later(wait or 0, function()
			resume(co)
		end)
	end
end
task = { spawn = function(f, ...) resume(coroutine.create(f), ...) end, defer = function(f, ...) later(0, function(...) resume(coroutine.create(f), ...) end, ...) end, delay = later,
	wait = function(t) return coroutine.yield(t or 0) end }
TweenInfo = { new = function() return {} end }
NumberSequence = { new = function(...) return { ... } end }
ColorSequence = { new = function(...) return { ... } end }
NumberSequenceKeypoint = { new = function(...) return { ... } end }
NumberRange = { new = function(...) return { ... } end }
local I = getmetatable(workspace)
EMITTED = 0
I.Emit = function(_, n)
	EMITTED += n
end
STEPS = {} -- шаги камеры CombatFeel по имени
I.BindToRenderStep = function(_, name, _, f)
	STEPS[name] = f
end
I.GetNetworkPing = function() return 0 end
I.IsClient = function() return false end
I.AddItem = function() end
I.Create = function() return { Play = function() end, Completed = { Connect = function() end } } end
MODULES = {}
local loaded = {}
local function item(name)
	return { __module = name, WaitForChild = function(_, n) return item(n) end }
end
function require(m)
	local name = m.__module
	if name == "LiteMode" then
		loaded.LiteMode = loaded.LiteMode or { isOn = function() return LITE == true end, get = function(_, d) return d end, Changed = { Connect = function() end } }
	elseif name == "OneWindow" then
		loaded.OneWindow = loaded.OneWindow or { any = function() return false end }
	elseif not loaded[name] then
		loaded[name] = MODULES[name]()
	end
	return loaded[name]
end
script = { Parent = item("client") }
local function signal()
	local s = { list = {} }
	function s:Connect(f)
		table.insert(self.list, f)
		return { Disconnect = function() end }
	end
	function s:fire(...)
		for _, f in ipairs(self.list) do
			f(...)
		end
	end
	return s
end
HIT, KNOCK = signal(), signal()
GUI = { MenuIsOpen = false, ReducedMotionEnabled = false }
ME = { Character = nil, GetNetworkPing = function() return 0 end, CharacterAdded = signal(), GetAttribute = function() end,
	WaitForChild = function() return Instance.new("Folder") end }
local realGame = game
game = { GetService = function(_, name)
	if name == "Players" then
		return { LocalPlayer = ME }
	elseif name == "GuiService" then
		return GUI
	elseif name == "ReplicatedStorage" then
		return { FindFirstChild = function(_, n)
			return n == "WeaponModels" and MESHES or nil
		end, WaitForChild = function(_, n)
			if n == "Shared" then
				return item("Shared")
			end
			return { WaitForChild = function(_, e)
				return { OnClientEvent = e == "Hit" and HIT or e == "Knock" and KNOCK or signal() }
			end }
		end }
	end
	return realGame:GetService(name)
end }
workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 30), CameraType = Enum.CameraType.Custom }
local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = workspace
	return f
end
-- сетки камней и клыков, как их раздаёт WeaponModels.server.lua
MESHES = Instance.new("Folder")
for _, name in ipairs({ "Fx_Rock1", "Fx_Rock2", "Fx_Rock3", "Fx_Fang", "Fx_Shard" }) do
	local m, p = Instance.new("Model"), Instance.new("Part")
	m.Name, m.Parent = name, MESHES
	p.Size, p.CFrame, p.Parent = Vector3.new(1, 1, 1), CFrame.new(), m
end
CREEPS, HAZARDS, TRIALS = folder("Creeps"), folder("CampHazards"), folder("TrialCorridors")
--@@CLIENT@@
local Fx = require({ __module = "StrikeFx" })
local Geo = require({ __module = "MapGeo" }).new(require({ __module = "Config" }))
local V = Vector3.new

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local function step(seconds)
	local untilT = CLOCK + seconds
	while CLOCK < untilT do
		CLOCK += 0.05
		local due = queue
		queue = {}
		for _, q in ipairs(due) do
			if q[1] <= CLOCK then
				q[2](unpack(q[3]))
			else
				table.insert(queue, q)
			end
		end
		Fx.step(CLOCK)
	end
end

-- Клыки (или глыбы крупнее крошки) сейчас на земле
local function spikes(rocks)
	local out = {}
	for _, p in ipairs(workspace:FindFirstChild("StrikeFx"):GetChildren()) do
		if p.Name == "Fx_Fang" or rocks and string.sub(p.Name, 1, 7) == "Fx_Rock" and p.Size.Y > 0.75 then
			table.insert(out, p.Position)
		end
	end
	return out
end

local DISC = CFrame.Angles(0, 0, math.rad(90))
local function part(parent, name, size, cf, shape, color, radius)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color or Color3.fromRGB(230, 50, 40)
	p.Transparency = 0.45
	if shape then
		p.Shape = shape
		p:SetAttribute("Radius", radius or size.Y / 2)
	end
	p.Parent = parent
	rawget(p, "__props").AncestryChanged = signal()
	return p
end
local function show(parent, p)
	if parent == TRIALS then
		TRIALS.DescendantAdded:__fire(p)
	else
		(p.Parent or parent).ChildAdded:__fire(p)
	end
end
local function remove(p)
	local s = p.AncestryChanged
	p:Destroy()
	s:fire()
end
local function circle(x, z, r, color, parent, name)
	return part(parent or CREEPS, name or "Telegraph", V(0.2, r * 2, r * 2), CFrame.new(x, Geo.walkHeight(x, z) + 0.15, z) * DISC, Enum.PartType.Cylinder, color, r)
end
local function clean(what)
	step(9)
	local beams, parts, live = Fx.count()
	check(beams == 0 and parts == 0 and live == 0, what .. ": не убрали за собой (" .. beams .. ", " .. parts .. ", " .. live .. ")")
end
local function slam(p)
	HIT:fire({ label = "slam", position = p, amount = 0 })
end

step(0.1)
-- 1. Удар голема: в замахе вихрь, в ударе шипы внутри круга и ни одного за ним
local t = circle(0, 0, 9)
show(CREEPS, t)
step(0.5)
check(Fx.count() > 0, "в замахе ничего не видно")
check(#spikes() == 0, "шипы выросли до удара")
local at = t.Position
remove(t)
slam(at)
step(0.3)
local list = spikes()
check(#list >= 12, "удар голема без шипов: " .. #list)
for _, p in ipairs(list) do
	check((V(p.X, 0, p.Z) - V(at.X, 0, at.Z)).Magnitude <= 9 + 2, "шип за краем зоны")
end
clean("удар голема")

-- 1а. Светлая полоска по краю: у меток удара есть, у лужи и безопасного круга нет (отчёт dot 489)
do
	local function rims()
		local n = 0
		for _, h in ipairs(workspace:FindFirstChild("CombatFeel"):GetChildren()) do
			for _, p in ipairs(h:GetChildren()) do
				n += p.Name == "DangerRim" and 1 or 0
			end
		end
		return n
	end
	local cf = CFrame.lookAt(V(0, Geo.walkHeight(0, 0) + 0.15, 0), V(10, Geo.walkHeight(0, 0) + 0.15, 0))
	local violet = Color3.fromRGB(120, 40, 200)
	for _, c in ipairs({
		{ "круг удара", true, CREEPS, function() return circle(0, 0, 9) end },
		{ "полоса разбега", true, CREEPS, function() return part(CREEPS, "Telegraph", V(6, 0.2, 28), cf) end },
		{ "метка лужи", false, CREEPS, function() return circle(0, 0, 4.5, violet) end },
		{ "лужа", false, HAZARDS, function() return circle(0, 0, 4.5, violet, HAZARDS, "Hazard") end },
		{ "безопасный круг", false, HAZARDS, function() return circle(0, 0, 3.5, Color3.fromRGB(80, 230, 110), HAZARDS, "Hazard") end },
	}) do
		local m = c[4]()
		show(c[3], m)
		step(0.2)
		check((rims() >= 8) == c[2] and (c[2] or rims() == 0), c[1] .. ": светлых полосок " .. rims())
		remove(m)
		step(0.1)
		check(rims() == 0, c[1] .. ": полоски остались")
		clean(c[1])
	end
end

-- 2. Замах сбит: метка исчезла, удара нет
t = circle(0, 0, 9)
show(CREEPS, t)
step(0.5)
remove(t)
step(0.4)
check(#spikes() == 0, "сбитый замах дал шипы")
clean("сбитый замах")

-- 3. Весть об ударе пришла раньше, чем исчезла метка
t = circle(0, 0, 4.5)
show(CREEPS, t)
step(0.5)
slam(t.Position)
step(0.05)
remove(t)
step(0.3)
check(#spikes(true) > 0, "ранняя весть об ударе: шипов нет")
clean("ранняя весть")
t = circle(0, 0, 9) -- метка пролежала после удара ещё 0,15 с и второго удара не дала
show(CREEPS, t)
step(0.5)
slam(t.Position)
step(0.15)
check(#spikes() > 0, "метка исчезла позже удара на 0,15 с: шипов нет")
local grown = #spikes()
remove(t)
step(0.1)
check(#spikes() <= grown, "поздно исчезнувшая метка дала второй удар")
clean("поздняя метка")

-- 4. Разбег: шипы только если кабан побежал (сервер положил полосу DashLane)
local lane = CFrame.lookAt(V(0, Geo.walkHeight(0, 0) + 0.15, 0), V(10, Geo.walkHeight(0, 0) + 0.15, 0))
for _, runs in ipairs({ true, false }) do
	t = part(CREEPS, "Telegraph", V(6, 0.2, 28), lane)
	show(CREEPS, t)
	step(0.5)
	local dash = runs and part(CREEPS, "DashLane", V(6, 0.2, 28), lane)
	remove(t)
	if dash then
		show(CREEPS, dash)
	end
	step(0.5)
	check((#spikes(true) > 0) == runs, "разбег " .. tostring(runs) .. ": глыб " .. #spikes(true))
	if dash then
		remove(dash)
	end
	clean("разбег")
end

-- 5. Обвал: в безопасных кругах шипов нет
local green = Color3.fromRGB(80, 230, 110)
local safe = { circle(8, 0, 3.5, green, HAZARDS, "Hazard"), circle(-9, 6, 3.5, green, HAZARDS, "Hazard") }
t = circle(0, 0, 20)
show(CREEPS, t)
for _, s in ipairs(safe) do
	show(HAZARDS, s)
end
step(2)
local spots = { safe[1].Position, safe[2].Position }
slam(t.Position)
remove(t)
for _, s in ipairs(safe) do
	remove(s)
end
step(0.7)
list = spikes()
check(#list >= 14, "обвал без шипов: " .. #list)
for _, p in ipairs(list) do
	for _, s in ipairs(spots) do
		check((V(p.X, 0, p.Z) - V(s.X, 0, s.Z)).Magnitude > 3, "шип в безопасном круге")
	end
end
clean("обвал")
-- прошлые безопасные круги забыты: следующий удар на этом месте с шипами
t = circle(8, 0, 4)
show(CREEPS, t)
step(0.4)
at = t.Position
remove(t)
slam(at)
step(0.3)
check(#spikes(true) > 0, "старый безопасный круг глушит шипы")
clean("удар на месте безопасного круга")

-- 6. Лужа тьмы лежит, пока её не убрал сервер
local pool = circle(0, 0, 4.5, Color3.fromRGB(120, 40, 200), HAZARDS, "Hazard")
show(HAZARDS, pool)
step(5)
check(Fx.count() > 0, "лужа погасла раньше времени")
remove(pool)
step(0.1)
check(Fx.count() == 0, "лужа убрана, а вихрь остался")
clean("лужа")

-- 6а. Круг появился далеко от камеры: рисуем его, когда игрок подошёл; убранный до того не рисуем
workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 600), CameraType = Enum.CameraType.Custom }
local far, gone = circle(0, 0, 3.5, green, HAZARDS, "Hazard"), circle(20, 0, 3.5, green, HAZARDS, "Hazard")
show(HAZARDS, far)
show(HAZARDS, gone)
step(3)
check(far.LocalTransparencyModifier ~= 1, "далёкий круг нарисован раньше времени")
remove(gone)
workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 30), CameraType = Enum.CameraType.Custom }
step(1)
check(far.LocalTransparencyModifier == 1, "игрок подошёл, а у круга нет подробной заливки")
local drawn = 0
for _, h in ipairs(workspace:FindFirstChild("CombatFeel"):GetChildren()) do
	drawn += h.Name == "Hazard" and 1 or 0
end
check(drawn == 1, "кругов нарисовано " .. drawn .. " вместо 1")
remove(far)
clean("далёкий круг")

-- 7. Арена: метка внутри арены, под картой рельефа нет
t = part(TRIALS, "Telegraph", V(0.2, 20, 20), CFrame.new(0, 40.15, 1400) * DISC, Enum.PartType.Cylinder)
workspace.CurrentCamera = { CFrame = CFrame.new(0, 60, 1430), CameraType = Enum.CameraType.Custom }
show(TRIALS, t)
step(0.5)
check(Fx.count() > 0, "на Арене замах не виден")
at = t.Position
remove(t)
slam(at)
step(0.3)
check(#spikes(true) > 0, "на Арене удар без шипов")
for _, p in ipairs(spikes(true)) do
	check(p.Y > 39, "на Арене шип ушёл под пол")
end
clean("Арена")
workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 30), CameraType = Enum.CameraType.Custom }

-- 7а. Круг едет за героем: обводка и светлый край едут с ним, удар рисуется на новом месте (отчёт dot 498)
workspace.CurrentCamera = { CFrame = CFrame.new(0, 60, 1430), CameraType = Enum.CameraType.Custom }
t = part(TRIALS, "Telegraph", V(0.2, 16, 16), CFrame.new(0, 40.15, 1400) * DISC, Enum.PartType.Cylinder)
show(TRIALS, t)
step(0.3)
for _ = 1, 6 do
	t.CFrame += V(2, 0, 1.5)
	step(0.1)
end
do
	local n, off = 0, 0
	for _, h in ipairs(workspace:FindFirstChild("CombatFeel"):GetChildren()) do
		for _, p in ipairs(h.Name == "Danger" and h:GetChildren() or {}) do
			if p.Transparency < 1 then
				n += 1
				local d = p.Position - t.Position
				off = math.max(off, math.abs(math.sqrt(d.X * d.X + d.Z * d.Z) - 8))
			end
		end
	end
	check(n >= 28 and off < 0.5, string.format("край отстал от круга на %.2f, частей %d", off, n))
end
at = t.Position
remove(t)
slam(at)
step(0.3)
list = spikes(true)
check(#list > 0, "у сдвинутого круга нет удара")
for _, p in ipairs(list) do
	check((V(p.X, 0, p.Z) - V(at.X, 0, at.Z)).Magnitude <= 8 + 2, "удар нарисован не там, где круг")
end
clean("едущий круг")
workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 30), CameraType = Enum.CameraType.Custom }

-- 8. Размах и рёв
t = part(CREEPS, "Telegraph", V(20, 0.2, 11.5), lane)
show(CREEPS, t)
step(0.6)
local feet = lane * V(0, 0, 11.5 / 2 - 1.5) -- удар приходит к ногам тролля, у заднего края метки
remove(t)
slam(feet)
step(0.1)
check(Fx.count() >= 4, "размах без дуги")
check(#spikes() == 0, "размах с шипами")
clean("размах")
-- рядом только что отменили круг голема: удар тролля всё равно рисует размах, а не круг
local other = circle(feet.X + 2, feet.Z, 9)
show(CREEPS, other)
t = part(CREEPS, "Telegraph", V(20, 0.2, 11.5), lane)
show(CREEPS, t)
step(0.6)
remove(other)
remove(t)
slam(feet)
step(0.3)
check(#spikes() == 0, "размах забрал чужую отменённую метку: шипов " .. #spikes())
clean("размах рядом с отменённым кругом")
-- отменённый круг был ровно на том же месте: выигрывает новая метка
other = circle(feet.X, feet.Z, 9)
show(CREEPS, other)
step(0.3)
remove(other)
t = part(CREEPS, "Telegraph", V(20, 0.2, 11.5), lane)
show(CREEPS, t)
step(0.2)
remove(t)
slam(feet)
step(0.3)
check(#spikes() == 0, "старая метка на том же месте забрала удар: шипов " .. #spikes())
clean("две метки в одной точке")
t = circle(0, 0, 14)
show(CREEPS, t)
step(0.6)
at = t.Position
remove(t)
HIT:fire({ label = "roar", position = at, amount = 0 })
step(0.3)
check(Fx.count() >= 6, "рёв без серпов")
clean("рёв")

-- 8а. Перегрузка (отчёт dot 384): лучей не хватило — эффект появляется, когда они освободились, а главный
-- сигнал виден сразу. Кольцо рисуется целиком или никак, предел не превышен
do
	local LIMIT = 280
	local WHITE = Color3.new(1, 1, 1)
	local function ring(o)
		o.center, o.r1, o.width, o.color, o.core, o.thin = V(0, 0, 0), 5, 0.5, WHITE, false, true
		return Fx.ring(o) -- 8 лучей
	end
	for _ = 1, 80 do
		ring({ life = 0.4 })
	end
	step(0.1)
	local full = Fx.count()
	check(full <= LIMIT and full > LIMIT * 0.8 and full % 8 == 0, "под нагрузкой лучей " .. full)
	ring({ life = 3, hold = true })
	Fx.slash({ a = V(0, 1, 0), b = V(5, 1, 0), width = 1, color = WHITE, life = 3 })
	step(0.1)
	check(Fx.count() == full, "обычный эффект занял запас главных сигналов")
	Fx.swirl({ cf = CFrame.new(), r = 5, color = WHITE, life = 3, main = true })
	ring({ life = 3, hold = true, main = true })
	step(0.1)
	check(Fx.count() == full + 9, "главный сигнал не виден под нагрузкой: лучей " .. Fx.count() .. " вместо " .. full + 9)
	step(0.5)
	check(Fx.count() == 9 + 8 + 2, "лучи освободились, а эффект не появился: " .. Fx.count() .. " вместо 19")
	clean("перегрузка")
	-- короткий мазок прождал почти всю жизнь: не вспыхивает под конец
	for _ = 1, 80 do
		ring({ life = 0.5 })
	end
	step(0.1)
	ring({ life = 0.6 })
	step(0.42)
	check(Fx.count() == 0, "мазок начался, когда уже гаснул: " .. Fx.count())
	clean("опоздавший мазок")
end

-- 9. Обвал на настоящих местах лагерей: видимая земля выше расчётной и в буграх (снимок сборки 2479c2e).
-- Безопасный круг залит зелёным над землёй, не шире настоящего, а красное в нём вырезано, детали сервера у игрока спрятаны
do
	local function visible(x, z)
		return Geo.walkHeight(x, z) + 1.5 + 0.35 * math.sin(x * 0.9) + 0.35 * math.cos(z * 0.8)
	end
	local flat = workspace.Raycast
	rawset(workspace, "Raycast", function(_, from)
		return { Position = V(from.X, visible(from.X, from.Z), from.Z) }
	end)
	-- верх деталей папки над точкой: самая высокая из накрывающих её
	local function top(holderName, x, z, mark)
		local best
		for _, holder in ipairs(workspace:FindFirstChild("CombatFeel"):GetChildren()) do
			for _, p in ipairs(holder.Name == holderName and holder:GetChildren() or {}) do
				if p.Size.Y < 0.3 and p.Transparency < 1 and (p.Name == "SafeMark") == (mark == true) then -- плитка заливки, не край
					local n = p.CFrame.UpVector
					local c = p.Position + n * (p.Size.Y / 2)
					local y = c.Y - ((x - c.X) * n.X + (z - c.Z) * n.Z) / n.Y
					local l = p.CFrame:PointToObjectSpace(V(x, y, z))
					if math.abs(l.X) <= p.Size.X / 2 and math.abs(l.Z) <= p.Size.Z / 2 then
						best = math.max(best or -math.huge, y)
					end
				end
			end
		end
		return best
	end
	local Config = require({ __module = "Config" })
	-- на сколько стадов углы плиток выходят за круг; заодно считаем плитки
	local function overhang(holderName, x, z, radius)
		local far, n = 0, 0
		for _, holder in ipairs(workspace:FindFirstChild("CombatFeel"):GetChildren()) do
			for _, p in ipairs(holder.Name == holderName and holder:GetChildren() or {}) do
				if p.Size.Y < 0.3 and p.Transparency < 1 then
					n += 1
					for _, s in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
						local c = p.CFrame * V(s[1] * p.Size.X / 2, 0, s[2] * p.Size.Z / 2)
						far = math.max(far, math.sqrt((c.X - x) ^ 2 + (c.Z - z) ^ 2) - radius)
					end
				end
			end
		end
		return far, n
	end
	local circles, worst, mostRed, edgeGaps, edgeOver = 0, math.huge, 0, 0, 0
	local markLow = math.huge
	local redFar, redIn, mostTiles = 0, 0, { 0, 0 }
	for _, camp in ipairs(Config.Creeps.camps) do
		local S = (Config.Creeps.levels[camp.level].hazards or {}).safe
		for _, side in ipairs(S and { -1, 1 } or {}) do
			local cx, cz = side * camp.x, camp.z
			for turn = 0, 3 do
				LITE = turn == 3 -- последний раз в лёгкой графике
				workspace.CurrentCamera = { CFrame = CFrame.new(cx, Geo.walkHeight(cx, cz) + 20, cz + 30), CameraType = Enum.CameraType.Custom }
				local red = circle(cx, cz, S.area)
				red:SetAttribute("Warn", "WarnCollapse")
				local early = part(HAZARDS, "HazardTile", V(5, 0.15, 5), CFrame.new(cx, 0, cz))
				show(CREEPS, red)
				show(HAZARDS, early)
				local all = { red, early }
				local spots = Geo.safeSpots(cx, cz, S.area, S.safeRadius, S.count, turn * 2)
				for _, sp in ipairs(spots) do
					local g = circle(sp.x, sp.z, S.safeRadius, green, HAZARDS, "Hazard")
					show(HAZARDS, g)
					table.insert(all, g)
				end
				step(0.2)
				local late = part(HAZARDS, "HazardTile", V(5, 0.15, 5), CFrame.new(cx + 5, 0, cz))
				show(HAZARDS, late)
				table.insert(all, late)
				step(0.1)
				for _, p in ipairs(all) do
					check(p.LocalTransparencyModifier == 1, p.Name .. " сервера видна вместе с нашей заливкой")
				end
				local far, n = overhang("Danger", cx, cz, S.area)
				redFar = math.max(redFar, far)
				mostTiles[LITE and 2 or 1] = math.max(mostTiles[LITE and 2 or 1], n)
				for _, sp in ipairs(spots) do
					circles += 1
					-- белая галочка лежит внутри круга и поверх зелёного
					local seen = 0
					for i = 0, 150 do
						local r, a = S.safeRadius * 1.1 * math.sqrt(i / 150), i * 2.4
						local x, z = sp.x + math.cos(a) * r, sp.z + math.sin(a) * r
						local m, g = top("Hazard", x, z, true), top("Hazard", x, z)
						if m then
							seen += 1
							check(r < S.safeRadius * 0.8, "знак выходит к краю круга")
							markLow = math.min(markLow, m - (g or m))
						end
					end
					check(seen >= 8, "на безопасном круге нет знака: " .. seen)
					for i = 0, 71 do -- у самого края безопасного круга красного нет даже под зелёным
						local a = i / 72 * math.pi * 2
						redIn += top("Danger", sp.x + math.cos(a) * (S.safeRadius - 0.2), sp.z + math.sin(a) * (S.safeRadius - 0.2)) and 1 or 0
					end
					local holes, reds = 0, 0
					for i = 0, 200 do
						local r, a = S.safeRadius * 1.4 * math.sqrt(i / 200), i * 2.4
						local x, z = sp.x + math.cos(a) * r, sp.z + math.sin(a) * r
						local g, d = top("Hazard", x, z), top("Danger", x, z)
						if r < S.safeRadius * 0.95 then
							holes += g and 0 or 1
							reds += d and (not g or d > g) and 1 or 0
							worst = math.min(worst, g and g - visible(x, z) or worst)
						elseif r > S.safeRadius + 0.3 then -- половина толщины края
							check(not g, "зелёное обещает лишнее за краем круга")
						end
						-- снаружи круга красное остаётся
						local out = math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2) > S.area * 0.95
						check(r < S.safeRadius + 1.1 or d or out, "рядом с безопасным кругом пропало красное")
					end
					check(holes <= 7, "в безопасном круге дыры без зелёного: " .. holes)
					check(reds <= 7, "в безопасном круге красное поверх зелёного: " .. reds)
					mostRed = math.max(mostRed, reds)
				end
				-- край красного ровный: доходит до границы и не торчит за неё углами
				for i = 0, 119 do
					local a = i / 120 * math.pi * 2
					local dx, dz = math.cos(a), math.sin(a)
					edgeGaps += top("Danger", cx + dx * (S.area - 0.6), cz + dz * (S.area - 0.6)) and 0 or 1
					for _, over in ipairs({ 1, 1.5, 3 }) do
						if top("Danger", cx + dx * (S.area + over), cz + dz * (S.area + over)) then
							check(over < 1.5, "красное торчит за границу на " .. over)
							edgeOver += 1
						end
					end
				end
				-- лужа тьмы: тоже без углов за краем
				local pool = circle(cx, cz, 4.5, Color3.fromRGB(120, 40, 200), HAZARDS, "Hazard")
				for _, p in ipairs(all) do
					remove(p)
				end
				all = { pool }
				show(HAZARDS, pool)
				step(0.1)
				for i = 0, 59 do
					local a = i / 60 * math.pi * 2
					check(not top("Hazard", cx + math.cos(a) * 5.3, cz + math.sin(a) * 5.3), "лужа торчит за край")
				end
				for _, p in ipairs(all) do
					remove(p)
				end
				step(1)
			end
		end
	end
	check(circles >= 8, "безопасных кругов проверено мало: " .. circles)
	check(worst > 0, string.format("зелёный круг под землёй: %.2f", worst))
	LITE = false
	check(edgeOver == 0, "красное торчит за границу на стад в точках: " .. edgeOver .. " из 1920")
	check(redFar <= 0.3, string.format("красное торчит за границу на %.2f стада", redFar)) -- столько прячет линия края
	check(markLow > 0, string.format("белый знак ушёл под зелёное на %.2f", -markLow))
	check(redIn == 0, "красное заходит в безопасный круг в точках: " .. redIn .. " из " .. circles * 72)
	check(edgeGaps <= 10, "дыр у края красного " .. edgeGaps)
	print(string.format("обвал: красное за краем до %.2f, дыр у края %d, плиток до %d (в лёгкой графике %d)", redFar, edgeGaps, mostTiles[1], mostTiles[2]))
	print(string.format("обвал: кругов %d, зелёный над землёй не меньше чем на %.2f, красного сверху точек до %d из 115", circles, worst, mostRed))
	-- съезд моста выше расчётного на полтора стада (Roads ставит его по измеренному берегу): метка лежит на настиле.
	-- Луч видит настил, только если папка Roads есть в его списке
	local Map = Config.Map
	local bx, bz = Geo.riverX(Map.LaneOffset[2]) + Map.RiverHalf + 8, Map.LaneOffset[2]
	local deck = Geo.walkHeight(bx, bz) + 1.5
	local ROADS = Instance.new("Folder")
	ROADS.Name = "Roads"
	rawset(workspace, "Raycast", function(_, from, _, params)
		local y = table.find(params.FilterDescendantsInstances, ROADS) and deck or deck - 3
		return { Position = V(from.X, y, from.Z) }
	end)
	workspace.CurrentCamera = { CFrame = CFrame.new(bx, deck + 20, bz + 30), CameraType = Enum.CameraType.Custom }
	for pass = 1, 2 do
		if pass == 2 then -- дороги пришли к игроку позже: прежние высоты забыты
			ROADS.Parent = folder("World")
		end
		local m = circle(bx, bz, 4)
		show(CREEPS, m)
		step(0.2)
		local y = top("Danger", bx, bz)
		check(y ~= nil, "на мосту нет метки")
		check(pass == 1 or y and y > deck and y < deck + 1, "метка ушла под настил моста")
		remove(m)
		step(1)
	end
	workspace:FindFirstChild("World"):Destroy()
	rawset(workspace, "Raycast", flat)
	step(9)
	workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 30), CameraType = Enum.CameraType.Custom }
end

------------------------------------------------------------------
-- Камера CombatFeel: толчок, тряска, падение и шаги; «Уменьшение движения» и замена камеры
------------------------------------------------------------------
do
	local hum = { Health = 100, MoveDirection = V(0, 0, 0), FloorMaterial = Enum.Material.Grass, CameraOffset = V(0, 0, 0) }
	local root = { AssemblyLinearVelocity = V(0, 0, 0), Position = V(0, 3, 0), CFrame = CFrame.new(0, 3, 0) }
	ME.Character = {
		FindFirstChildOfClass = function() return hum end,
		FindFirstChild = function(_, n) return n == "HumanoidRootPart" and root or nil end,
	}
	ME.FindFirstChild = function() end
	local HOME = CFrame.new(0, 20, 30)
	local function camera()
		return { CFrame = HOME, Focus = CFrame.new(0, 20, 18), FieldOfView = 70, CameraType = Enum.CameraType.Custom, CameraSubject = hum }
	end
	-- насколько камера ушла со своего места: сдвиг, поворот и обзор вместе
	local function away(cam)
		local c = cam.CFrame
		return (c.Position - HOME.Position).Magnitude + (c.LookVector - HOME.LookVector).Magnitude
			+ (c.RightVector - HOME.RightVector).Magnitude + math.abs(cam.FieldOfView - 70)
	end
	local cam = camera()
	workspace.CurrentCamera = cam
	local function frames(count)
		local most = 0
		for _ = 1, count do
			CLOCK += 1 / 60
			STEPS.CombatFeelUndo(1 / 60)
			check(away(cam) < 1e-6, "сдвиг камеры снят не весь")
			STEPS.CombatFeelApply(1 / 60)
			most = math.max(most, away(cam))
		end
		return most
	end
	local feel = workspace:FindFirstChild("CombatFeel")
	local moves = {
		{ "толчок", function() feel:FindFirstChild("Kick").Event:__fire(4, 2, 5) end },
		{ "тряска", function() feel:FindFirstChild("Rumble").Event:__fire(0.3, 1) end },
		{ "падение", function() KNOCK:fire({ velocity = V(40, 0, 0), stun = 1 }) end },
		{ "шаги", function() hum.MoveDirection, root.AssemblyLinearVelocity = V(0, 0, -1), V(0, 0, -16) end },
	}
	for _, m in ipairs(moves) do
		local name, start = m[1], m[2]
		start()
		check(frames(20) > 0.01, name .. ": камера не двинулась")
		GUI.ReducedMotionEnabled = true
		check(frames(20) < 1e-6, name .. ": доигрывает после включения «Уменьшения движения»")
		start()
		check(frames(20) < 1e-6, name .. ": двигает камеру при «Уменьшении движения»")
		GUI.ReducedMotionEnabled = false
		hum.MoveDirection, root.AssemblyLinearVelocity = V(0, 0, 0), V(0, 0, 0)
		check(frames(20) < 1e-6, name .. ": вернулось после выключения «Уменьшения движения»")
	end
	-- Roblox заменил камеру между кадрами: новую не трогаем, старая встаёт на место
	moves[1][2]()
	frames(5)
	local old = cam
	cam = camera()
	workspace.CurrentCamera = cam
	STEPS.CombatFeelUndo(1 / 60)
	check(away(cam) == 0, "сдвиг старой камеры вычтен из новой")
	check(away(old) < 1e-6, "старая камера осталась сдвинутой")
end

print(failed == 0 and "зоны: все проверки прошли" or "ошибок: " .. failed)
if failed > 0 then
	error("зоны")
end
