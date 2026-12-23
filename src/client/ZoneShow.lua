-- ModuleScript "ZoneShow" -> StarterPlayerScripts.Client
-- Опасные зоны на земле (просьба ilias, второй ролик 22.12): у каждой есть появление, удар и рассыпание на листья.
-- Рисует StrikeFx, зовёт CombatFeel: warn — пока существо замахивается, strike — удар пришёл, puddle — лужа
-- тьмы, safe — безопасный круг обвала. Урон, время и границы зон считает сервер: чёткий край и растущую заливку
-- по-прежнему рисует CombatFeel, а здесь только зрелище поверх них.
--
-- info: { kind = "circle" | "sweep" | "charge", center, radius, cf, size, ground = f(точка) -> точка на земле }

local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local rgb = Color3.fromRGB
local Zone = {}

-- Огненная осень: так выглядит всё, что бьёт по герою. У способностей героев свои цвета (SkillShow), не спутать.
local FIRE = { core = rgb(255, 246, 200), main = rgb(255, 104, 28), edge = rgb(255, 180, 60), accent = rgb(255, 224, 120), dark = rgb(92, 14, 8),
	leaf = "leaf", leaves = { rgb(255, 60, 30), rgb(255, 140, 40), rgb(255, 205, 80) } }
local VOID = { core = rgb(240, 215, 255), main = rgb(150, 60, 235), edge = rgb(205, 120, 255), accent = rgb(120, 70, 255), dark = rgb(34, 8, 58),
	leaf = "petal", leaves = { rgb(150, 60, 235), rgb(210, 130, 255), rgb(80, 40, 160) } }
local SAFE = { core = rgb(230, 255, 235), main = rgb(80, 230, 110), edge = rgb(180, 255, 150), accent = rgb(255, 240, 140), dark = rgb(10, 60, 30),
	leaf = "leaf", leaves = { rgb(80, 230, 110), rgb(190, 255, 130), rgb(255, 235, 130) } }
Zone.PAL = { fire = FIRE, void = VOID, safe = SAFE }
local SPIKES = { rgb(222, 34, 20), rgb(255, 92, 24), rgb(190, 20, 24) }

local BIG = 16 -- круг шире — это обвал по всему лагерю, а не удар одного существа
local safes = {} -- безопасные круги обвала: { center, radius, untilT }

local function up(p, y)
	return p + Vector3.new(0, y, 0)
end

local function flatFrame(cf)
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
	return CFrame.lookAt(cf.Position, cf.Position + look)
end

-- Плоскость круга по земле. Метка сервера местами плоская и на склоне тонет, поэтому землю щупаем сами.
local function discFrame(info)
	return Fx.plane(info.center, info.radius, info.ground)
end

------------------------------------------------------------------
-- Замах: видно, куда придёт удар и что он вот-вот придёт
------------------------------------------------------------------
-- alive() -> false, когда метка исчезла (удар или сбитый замах): картинка гаснет сразу
function Zone.warn(info, alive)
	local LONG = 6 -- метка живёт меньше, конец решает alive
	if info.kind == "circle" then
		local pal = info.puddle and VOID or FIRE
		local r = info.radius
		Fx.swirl({ cf = discFrame(info), r = r, color = pal.main, life = LONG, open = 0.45, speed = -150, alpha = r > BIG and 0.35 or 0.6, alive = alive })
		-- листья поднимаются над зоной, пока существо замахивается
		for i = 0, 5 do
			Fx.after(i * 0.4, function()
				if alive() then
					Fx.leaves({ center = up(info.center, 0.5), pal = pal, count = r > BIG and 14 or 6, spread = r * 0.9, speed = 2.5, rise = 5, size = 0.6 })
				end
			end)
		end
		return
	end
	local cf = flatFrame(info.cf)
	local w, l = info.size.X, info.size.Z
	if info.kind == "charge" then
		-- разбег: стрелы света бегут по полосе в сторону удара
		local a, b = cf * Vector3.new(0, 0, l / 2), cf * Vector3.new(0, 0, -l / 2)
		a, b = up(info.ground(a), 0.6), up(info.ground(b), 0.6)
		for i = 0, 5 do
			Fx.after(i * 0.3, function()
				if alive() then
					Fx.blade({ a = a, b = b, width = w * 0.32, color = FIRE.main, core = FIRE.core, life = 0.55, draw = 0.6, tail = 0.35, chase = 0.9, alive = alive })
					Fx.leaves({ center = a:Lerp(b, Fx.rand(0.1, 0.9)), pal = FIRE, count = 3, points = 1, spread = w * 0.4, speed = 3, rise = 4, size = 0.6 })
				end
			end)
		end
	else
		-- размах: по полосе проходит бледный след будущей дуги, справа налево, как пойдёт дубина
		local pivot = cf * CFrame.new(0, 0, l / 2)
		for i = 0, 3 do
			Fx.after(i * 0.45, function()
				if alive() then
					Fx.arc({ cf = pivot, r = l * 0.62, y = 0.6, from = -80, to = 80, width = 1.1, color = FIRE.main, core = FIRE.edge, life = 0.6, draw = 0.6, tail = 0.4, chase = 0.95, alpha = 0.75, alive = alive })
				end
			end)
		end
	end
end

------------------------------------------------------------------
-- Удар и рассыпание
------------------------------------------------------------------
local function burstLeaves(center, r, count, pal)
	Fx.leaves({ center = up(center, 1), pal = pal or FIRE, count = count, spread = r * 0.6, high = 1.5, speed = 16, rise = -3, size = 0.85 })
end

local function isSafe(at)
	local now = os.clock()
	for i = #safes, 1, -1 do
		local s = safes[i]
		if s.untilT and now > s.untilT then
			table.remove(safes, i)
		else
			local d = at - s.center
			if d.X * d.X + d.Z * d.Z <= (s.radius + 0.8) ^ 2 then
				return true
			end
		end
	end
	return false
end

local strike = {}

-- Кулаки голема в землю: шипы кольцом от его ног к краю зоны. Бросок (маленький круг) — венец из одной точки.
function strike.slam(info)
	local r, c = info.radius, info.center
	if r > BIG then
		-- обвал: шипы по всему лагерю, кроме безопасных кругов
		Fx.crown({ center = c, r = r * 0.95, inner = 1, count = 26, h = 6.5, w = 2, colors = SPIKES, pal = FIRE, life = 1.2, spread = 0.3, ground = info.ground, skip = isSafe })
		burstLeaves(c, r, 40)
		return
	end
	local thrown = r < 6
	Fx.crown({ center = c, r = r * (thrown and 0.75 or 0.88), inner = thrown and 0 or r * 0.45, count = thrown and 8 or 14, h = thrown and 5.5 or 4.6, w = 1.5, colors = SPIKES, pal = FIRE, life = 1, ground = info.ground })
	Fx.swirl({ cf = discFrame(info), r = r * 1.05, color = FIRE.main, life = 0.7, open = 0.12, speed = -260, alpha = 0.9 })
	local plane = discFrame(info)
	Fx.quad({ tex = Fx.TEX.glow, color = FIRE.main, life = 0.45, emission = 1, step = function(k)
		return plane, r * 2.6, 0.9 * (1 - k)
	end })
	burstLeaves(c, r, 20)
	Fx.light(up(c, 3), FIRE.main, r * 3, 0.5)
end

-- Размах дубиной: огненный тесак по всей полосе справа налево, за ним тёмный край и листья
function strike.sweep(info)
	local cf = flatFrame(info.cf)
	local l = info.size.Z
	local pivot = cf * CFrame.new(0, 0, l / 2)
	Fx.arc({ cf = pivot, r = l * 0.68, r1 = l * 0.8, y = 2.2, from = -88, to = 88, tilt = 7, width = l * 0.42, color = SPIKES[1], core = false, life = 0.6, draw = 0.35, tail = 0.45 })
	Fx.arc({ cf = pivot, r = l * 0.78, r1 = l * 0.92, y = 2.2, from = -92, to = 92, tilt = 7, width = l * 0.2, color = FIRE.main, core = FIRE.core, life = 0.6, draw = 0.35, tail = 0.45 })
	Fx.arc({ cf = pivot, r = l * 0.5, r1 = l * 0.62, y = 2, from = -70, to = 95, tilt = 7, width = 0.9, color = FIRE.dark, dark = true, life = 0.7, delay = 0.04, draw = 0.35 })
	for i = -2, 2 do
		local a = math.rad(i * 34)
		Fx.after((i + 2) * 0.045, function()
			Fx.leaves({ center = pivot * Vector3.new(-math.sin(a) * l * 0.75, 1.8, -math.cos(a) * l * 0.75), pal = FIRE, count = 5, points = 1, speed = 11, spread = 1 })
		end)
	end
	Fx.light(cf * Vector3.new(0, 3, 0), FIRE.main, 26, 0.45)
end

-- Разбег: шипы вырастают по полосе вслед за бегущим зверем. time — сколько он бежит
function strike.charge(info, time)
	local cf = flatFrame(info.cf)
	local l = info.size.Z
	local a, b = cf * Vector3.new(0, 0, l / 2 - 2), cf * Vector3.new(0, 0, -l / 2 + 1)
	Fx.thorns({ a = a, b = b, time = time or 0.4, delay = 0.08, width = info.size.X * 0.42, gap = 1.6, h = 3.4, colors = SPIKES, pal = FIRE, life = 0.75, ground = info.ground })
end

-- Рёв: от тролля раскручивается смерч, по кругу разлетаются листья
function strike.roar(info)
	local r, c = info.radius, info.center
	Fx.swirl({ cf = discFrame(info), r = r, color = FIRE.main, life = 1.1, open = 0.25, speed = -300, alpha = 0.9 })
	Fx.vortex({ center = c, r = r * 0.7, r0 = r * 0.26, h = 10, life = 1.1, pal = FIRE, colors = FIRE.leaves, bands = 9, width = 2, alpha = 0.8 })
	burstLeaves(c, r * 0.5, 26)
end

function Zone.strike(name, info, time)
	strike[name](info, time)
end

------------------------------------------------------------------
-- То, что лежит на земле
------------------------------------------------------------------
-- Лужа тьмы: низкий вихрь, героя в нём видно. calm — сколько секунд она ещё не жжёт, life — сколько лежит самое большее
function Zone.puddle(info, alive, calm, life)
	local r, c = info.radius, info.center
	Fx.swirl({ cf = discFrame(info), r = r, color = VOID.edge, life = life, speed = -110, alpha = 0.8, alive = alive })
	Fx.vortex({ center = c, r = r * 0.95, r0 = r * 0.6, h = 2.6, life = life, delay = calm, pal = VOID, bands = 4, width = 0.7, alpha = 0.6, alive = alive })
end

function Zone.puddleEnd(info)
	burstLeaves(info.center, info.radius, 14, VOID)
end

-- Безопасный круг: зелёный купол, под которым шипы не растут
function Zone.safe(info, alive, life)
	local s = { center = info.center, radius = info.radius }
	for i = #safes, 1, -1 do -- круги сорванного обвала шипов не дождались: забываем их здесь
		if safes[i].untilT and os.clock() > safes[i].untilT then
			table.remove(safes, i)
		end
	end
	table.insert(safes, s)
	Fx.swirl({ cf = discFrame(info), r = info.radius, color = SAFE.edge, life = life, speed = 70, alpha = 0.7, alive = alive })
	Fx.aegis({ center = info.center, r = info.radius, pal = SAFE, life = life, alive = alive })
	return function() -- круг убран: шипы обвала вырастут в этот же миг, поэтому место помним ещё чуть-чуть
		s.untilT = os.clock() + 0.6
		burstLeaves(info.center, info.radius, 10, SAFE)
	end
end

return Zone
