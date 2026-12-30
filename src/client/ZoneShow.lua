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
-- Камень с жаром изнутри (третий ролик 22.12): клыки, волны и глыбы существ. Опасное место по-прежнему
-- показывают красный край и заливка CombatFeel.
local SPIKES = { rgb(226, 200, 186), rgb(240, 158, 112), rgb(176, 146, 136) }
local STONES = { rgb(226, 214, 204), rgb(196, 180, 170), rgb(160, 146, 140), rgb(240, 176, 134) }
local DUST = rgb(218, 176, 146)
local SLASH, BLADE = rgb(236, 142, 96), rgb(255, 246, 232)
Zone.STONES, Zone.DUST, Zone.SLASH, Zone.BLADE = STONES, DUST, SLASH, BLADE

local BIG = 16 -- круг шире — это обвал по всему лагерю, а не удар одного существа
-- Почерк босса Арены (BossFx), ставит CreepShow.arena. Меняет только удар: замах и край зоны у всех одни и те же
Zone.look = nil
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
	if info.kind == "circle" and not info.puddle and info.radius < 6 then
		Zone.thrown = { at = os.clock(), center = info.center } -- сюда голем бросит валун (CreepShow)
	end
	local LONG = 6 -- метка живёт меньше, конец решает alive
	if info.kind == "circle" then
		local pal = info.puddle and VOID or FIRE
		local r = info.radius
		local cf, from = discFrame(info), info.center
		Fx.swirl({ at = function()
			return cf + (info.center - from) -- метка может ехать за героем (Стив на Арене)
		end, r = r, color = pal.main, life = LONG, open = 0.45, speed = -150, alpha = r > BIG and 0.35 or 0.6, alive = alive, main = true })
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
					-- земля трескается дорожкой к герою: камешки подпрыгивают один за другим
					for j = 0, Fx.n(5) - 1 do
						local at = info.ground(a:Lerp(b, (j + Fx.rand(0.2, 0.8)) / Fx.n(5)) + cf.RightVector * w * Fx.rand(-0.35, 0.35))
						Fx.chunks({ center = at, floor = at.Y, count = 1, size = 0.6, speed = 1.5, up = 9, colors = STONES, delay = j * 0.06 })
					end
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
					Fx.arc({ cf = pivot, r = l * 0.62, y = 0.6, from = -80, to = 80, width = 1.1, color = FIRE.main, core = FIRE.edge, life = 0.6, draw = 0.6, tail = 0.4, chase = 0.95, alpha = 0.75, alive = alive, main = true })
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

local function colors()
	local l = Zone.look
	if l then
		return l.chips, l.dust, l.slash, l.core, l.chips, l.pal
	end
	return STONES, DUST, SLASH, BLADE, SPIKES, FIRE
end

local strike = {}

-- Кулаки голема в землю: каменные клыки кольцом от его ног к краю зоны и разлёт глыб. Маленький круг — упавший валун.
function strike.slam(info)
	local STONES, DUST, _, _, SPIKES, FIRE = colors()
	local r, c = info.radius, info.center
	if r > BIG then
		-- обвал: шипы по всему лагерю, кроме безопасных кругов
		Fx.crown({ center = c, r = r * 0.95, inner = 1, count = 26, h = 6.5, w = 2, colors = SPIKES, chips = STONES, pal = FIRE, life = 1.2, spread = 0.3, ground = info.ground, skip = isSafe })
		burstLeaves(c, r, 40, FIRE)
		return
	end
	if r < 6 then -- валун голема: ком разбивается о землю
		Fx.boom({ center = c, r = r * 0.95, count = 16, chips = 12, colors = STONES, dust = DUST, ground = info.ground })
		burstLeaves(c, r, 10, FIRE)
	else
		Fx.crown({ center = c, r = r * 0.86, inner = r * 0.45, count = 13, h = 5, w = 1.6, colors = SPIKES, chips = STONES, pal = FIRE, life = 1.05, ground = info.ground })
		Fx.boom({ center = c, r = r * 0.9, count = 18, size = r * 0.17, colors = STONES, dust = DUST, ground = info.ground })
		Fx.swirl({ cf = discFrame(info), r = r * 1.05, color = FIRE.main, life = 0.6, open = 0.12, speed = -260, alpha = 0.55 })
		burstLeaves(c, r, 12, FIRE)
	end
	Fx.light(up(c, 3), FIRE.main, r * 3, 0.5)
end

-- Размах дубиной: рисованный серп по всей полосе справа налево, с него срываются пыль, камни и листья
function strike.sweep(info)
	local STONES, DUST, SLASH, BLADE, SPIKES, FIRE = colors()
	local cf = flatFrame(info.cf)
	local l = info.size.Z
	local pivot = cf * CFrame.new(0, 0, l / 2)
	Fx.slash({ cf = pivot, r = l * 0.7, r1 = l * 0.84, y = 2.4, from = -84, to = 84, tilt = 7, width = l * 0.4, color = SLASH, core = BLADE, dust = DUST, colors = STONES, chip = 0.6, life = 0.62, grow = 0.16, spots = 10 })
	Fx.slash({ cf = pivot, r = l * 0.5, r1 = l * 0.6, y = 1.7, from = -78, to = 84, tilt = 7, width = l * 0.18, color = FIRE.dark, core = SPIKES[2], colors = false, life = 0.6, grow = 0.18, delay = 0.03 })
	for i = -2, 2 do
		local a = math.rad(i * 34)
		Fx.after((i + 2) * 0.045, function()
			Fx.leaves({ center = pivot * Vector3.new(-math.sin(a) * l * 0.75, 1.8, -math.cos(a) * l * 0.75), pal = FIRE, count = 5, points = 1, speed = 11, spread = 1 })
		end)
	end
	Fx.light(cf * Vector3.new(0, 3, 0), FIRE.main, 26, 0.45)
end

-- Разбег: каменная гряда идёт по полосе вслед за бегущим зверем. time — сколько он бежит
function strike.charge(info, time)
	local STONES, DUST = colors()
	local cf = flatFrame(info.cf)
	local l = info.size.Z
	Fx.wave({ cf = cf * CFrame.new(0, 0, l / 2 - 1), length = l - 1.5, width = info.size.X * 1.1, h = 3.7, count = 30, time = time or 0.4, delay = 0.07, colors = STONES, dust = DUST, ground = info.ground })
end

-- Рёв: вокруг тролля раскручиваются серпы ветра, по кругу разлетаются пыль, камни и листья
function strike.roar(info)
	local STONES, DUST, SLASH, BLADE, SPIKES, FIRE = colors()
	local r, c = info.radius, info.center
	Fx.swirl({ cf = discFrame(info), r = r, color = FIRE.main, life = 1.1, open = 0.25, speed = -300, alpha = 0.5 })
	-- рёв раскручивает вокруг тролля серпы ветра с пылью: каждый следующий выше и шире
	for i = 0, Fx.n(7) - 1 do
		local a = i * 137
		Fx.slash({ cf = CFrame.new(c), r = r * (0.26 + 0.035 * i), r1 = r * (0.42 + 0.05 * i), y = 0.8 + i * 1.25, from = a, to = a + 160, tilt = Fx.rand(-7, 7), width = 1.7 + 0.12 * i, color = i % 2 == 0 and SLASH or SPIKES[1], core = BLADE,
			dust = DUST, colors = i % 2 == 0 and STONES or false, chip = 0.5, life = 0.55, grow = 0.16, delay = i * 0.09, spots = 5 })
	end
	burstLeaves(c, r * 0.5, 16, FIRE)
	for i = 1, Fx.n(10) do -- рёв сдувает пыль и камешки кольцом
		local a = i / Fx.n(10) * 6.283
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = info.ground(c + dir * r * 0.4)
		Fx.puffs({ at = up(at, 0.7), color = DUST, count = 4, size = 3.4, speed = 10, alpha = 0.8 })
		Fx.chunks({ center = at, floor = at.Y, count = 2, size = 0.7, speed = r, up = 8, dir = dir, colors = STONES })
	end
end

function Zone.strike(name, info, time)
	strike[name](info, time)
	if Zone.look and Zone.look.zone then
		Zone.look.zone(name, info)
	end
end

------------------------------------------------------------------
-- То, что лежит на земле
------------------------------------------------------------------
-- Лужа тьмы: низкий вихрь, героя в нём видно. calm — сколько секунд она ещё не жжёт, life — сколько лежит самое большее
function Zone.puddle(info, alive, calm, life)
	local r, c = info.radius, info.center
	Fx.swirl({ cf = discFrame(info), r = r, color = VOID.edge, life = life, speed = -110, alpha = 0.8, alive = alive, main = true })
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
	Fx.swirl({ cf = discFrame(info), r = info.radius, color = SAFE.edge, life = life, speed = 70, alpha = 0.7, alive = alive, main = true })
	Fx.aegis({ center = info.center, r = info.radius, pal = SAFE, life = life, alive = alive })
	return function() -- круг убран: шипы обвала вырастут в этот же миг, поэтому место помним ещё чуть-чуть
		s.untilT = os.clock() + 0.6
		burstLeaves(info.center, info.radius, 10, SAFE)
	end
end

return Zone
