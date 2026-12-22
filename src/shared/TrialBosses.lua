-- ModuleScript "TrialBosses" -> ReplicatedStorage.Shared
-- Выход боссов Коридора: как существо спит в своём зале, как поднимается по частям и сколько длится показ.
-- Одни и те же позы берут сервер (ставит спящих, Server.Trials) и клиент (показывает пробуждение, TrialBoss).
-- На бой не влияет: числа существ и залов — в TrialRules.
--
-- Поза считается от точки на полу под существом: вперёд — −Z, вверх — +Y.
--   rig = TrialBosses.rig(model)              — разобрать стоящую модель на части
--   TrialBosses.pose(rig, k, act)             — места частей: k = 0 спит, 1 стоит; act — рёв и топот

local TrialBosses = {}

------------------------------------------------------------------
-- Время показа, секунды от начала (сервер держит бой ровно столько же)
------------------------------------------------------------------
-- full — первая встреча с залом: камера сама ведёт показ, есть кнопка «Пропустить».
-- short — повтор: камера и герой свободны, всё то же, но быстро.
-- gate: решётка падает; rumble: гул и пыль; wake: босс поднимается; name: карточка; bar: полоса здоровья заполняется;
-- steps: удары ногой; roar: рёв. Пара чисел — начало и конец.
TrialBosses.Full = {
	length = 7.6,
	gate = { 0.3, 0.6 }, rumble = { 1.0, 3.0 }, wake = { 2.8, 4.7 }, name = 4.8, bar = { 5.1, 6.0 },
	steps = { 5.35, 5.95 }, roar = { 6.3, 7.4 },
}
TrialBosses.Short = {
	length = 2.4,
	gate = { 0, 0.25 }, rumble = { 0, 0.6 }, wake = { 0.1, 1.1 }, name = 0.5, bar = { 0.7, 1.4 },
	steps = {}, roar = { 1.3, 2.3 },
}
TrialBosses.WAKE_STAGGER = 0.15 -- в стае каждый следующий поднимается чуть позже

function TrialBosses.timing(full)
	return full and TrialBosses.Full or TrialBosses.Short
end

-- Подпись под именем на карточке, по номеру зала
TrialBosses.Titles = {
	"Голодный сторож первых ворот",
	"Охотятся только вдвоём",
	"Живой таран",
	"За ним идёт вся стая",
	"Спал под камнями сто лет",
	"Хозяин старого моста",
	"Два тарана вместо одного",
	"Вожаки, которые не делят добычу",
	"Камень проснулся не один",
	"Последний страж Коридора",
}

-- Голос: имя звука в SoundBank и высота
TrialBosses.Voice = {
	wolf = { "BossHowl", 1 },
	boar = { "BossGrowl", 1.05 },
	golem = { "BossRoar", 0.7 },
	troll = { "BossRoar", 0.9 },
}

function TrialBosses.isGiant(look)
	return look == "golem" or look == "troll"
end

------------------------------------------------------------------
-- Позы
------------------------------------------------------------------
-- Кто за кем следует: деталь держится за голову, туловище и т. д.
local FOLLOW = {
	EyeL = "Head", EyeR = "Head", Nose = "Head", Snout = "Head", TuskL = "Head", TuskR = "Head",
	EarL = "Head", EarR = "Head", Crown = "Head",
	Moss = "HumanoidRootPart", Core = "HumanoidRootPart", Crack = "HumanoidRootPart",
	Mane = "HumanoidRootPart", Tail = "HumanoidRootPart",
}
-- Когда поднимается каждая часть (доли пробуждения): снизу вверх, от ног к голове
local WINDOWS = {
	golem = { Leg = { 0, 0.35 }, HumanoidRootPart = { 0.2, 0.6 }, Arm = { 0.45, 0.8 }, Head = { 0.65, 0.95 } },
	troll = { Leg = { 0, 0.55 }, HumanoidRootPart = { 0, 0.7 }, Arm = { 0.15, 0.75 }, Club = { 0.35, 0.8 }, Head = { 0.45, 0.95 } },
	beast = { Leg = { 0, 0.5 }, HumanoidRootPart = { 0.1, 0.65 }, Head = { 0.35, 0.95 } },
}
TrialBosses.EYES_AT = 0.9 -- глаза голема загораются в этот момент пробуждения

local function turn(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Где лежит часть спящего. sx — сторона (−1 левая, 1 правая), sz — перед (−1) или зад (1), rel — место у стоящего
local function sleeping(look, name, sx, sz, rel, s)
	if look == "golem" then -- груда камня
		if name == "HumanoidRootPart" then
			return CFrame.new(0, 1.65, 0.6) * turn(-82, 0, 5)
		elseif name == "Head" then
			return CFrame.new(-0.7, 0.95, -3.4) * turn(8, 28, 14)
		elseif name == "Arm" then
			return sx < 0 and CFrame.new(-3.7, 0.85, -1) * turn(90, 25, 0) or CFrame.new(3.7, 0.85, 0.2) * turn(90, -40, 0)
		elseif name == "Leg" then
			return sx < 0 and CFrame.new(-2.2, 0.95, 4.2) * turn(90, -35, 0) or CFrame.new(2.4, 0.95, 4) * turn(0, 20, 90)
		end
	elseif look == "troll" then -- спит сидя, уронив голову
		if name == "HumanoidRootPart" then
			return CFrame.new(0, 2.3, 0.4) * turn(-16, 0, 0)
		elseif name == "Head" then
			return CFrame.new(0.2, 4.35, -1.5) * turn(-42, 0, 8)
		elseif name == "Arm" then
			return CFrame.new(sx * 2.7, 1.9, -1.1) * turn(48, 0, 0)
		elseif name == "Leg" then
			return CFrame.new(sx * 1.2, 0.75, -2.4) * turn(90, sx * -12, 0)
		elseif name == "Club" then
			return CFrame.new(4.4, 0.6, -1.2) * turn(90, 20, 0)
		end
	else -- волк и кабан лежат на брюхе
		if name == "HumanoidRootPart" then
			return CFrame.new(0, (look == "boar" and 1 or 0.85) * s, 0) * turn(0, 0, 5)
		elseif name == "Head" then
			return CFrame.new(0.35 * s, (look == "boar" and 0.8 or 0.65) * s, -2.3 * s) * turn(-6, -28, 8)
		elseif name == "Leg" then
			return CFrame.new(rel.X * 1.7, 0.25 * s, rel.Z + sz * 0.1 * s) * turn(90, sx * 14, 0)
		end
	end
	return rel
end

-- Разбирает стоящую модель (Monsters ставит ей атрибуты Look, RootHeight и Scale). Порядок частей важен:
-- туловище и голова идут первыми, за ними те, кто на них держится.
function TrialBosses.rig(model)
	local root = model.PrimaryPart
	local look = model:GetAttribute("Look")
	if not root or not look then
		return nil
	end
	local rig = {
		look = look,
		scale = model:GetAttribute("Scale") or 1,
		ground = root.CFrame * CFrame.new(0, -(model:GetAttribute("RootHeight") or 3), 0),
		parts = {},
		stand = {}, -- [часть] = место у стоящего
		top = 0,
	}
	local toGround = rig.ground:Inverse()
	local late = {}
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			local rel = toGround * p.CFrame
			rig.stand[p] = rel
			rig.top = math.max(rig.top, rel.Y + p.Size.Y / 2)
			table.insert(FOLLOW[p.Name] and late or rig.parts, p)
		end
	end
	for _, p in ipairs(late) do
		table.insert(rig.parts, p)
	end
	return rig
end

-- Наклон при рёве, доля t от 0 до 1: сначала назад (вдох), потом резко вперёд. Градусы, плюс — назад.
function TrialBosses.roarLean(t)
	if t <= 0 or t >= 1 then
		return 0
	elseif t < 0.3 then
		return 14 * smooth(t / 0.3)
	elseif t < 0.42 then
		return 14 - 32 * smooth((t - 0.3) / 0.12)
	end
	return -18 * (1 - smooth((t - 0.42) / 0.58))
end

-- Места частей от точки на полу: таблица CFrame в том же порядке, что rig.parts.
-- act: roar (доля рёва 0..1), step (сторона −1 или 1) и lift (0..1, высота ноги)
function TrialBosses.pose(rig, k, act)
	act = act or {}
	local look = rig.look
	local giant = TrialBosses.isGiant(look)
	local windows = WINDOWS[look] or WINDOWS.beast
	local out, now = {}, {}
	local lean = act.roar and TrialBosses.roarLean(act.roar) or 0
	-- великан качается в поясе, зверь поднимается на задние лапы
	local rootStand = rig.stand[rig.parts[1]]
	for _, p in ipairs(rig.parts) do
		if p.Name == "HumanoidRootPart" then
			rootStand = rig.stand[p]
		end
	end
	local hinge = giant and CFrame.new(0, rootStand.Y - 2, 0) or CFrame.new(0, 0, 1.2 * rig.scale)
	local bend = hinge * turn(giant and lean or math.max(0, lean), 0, 0) * hinge:Inverse()
	for i, p in ipairs(rig.parts) do
		local rel = rig.stand[p]
		local cf
		local host = FOLLOW[p.Name]
		if host and now[host] then
			cf = now[host].cf * (now[host].stand:Inverse() * rel)
		else
			local w = windows[p.Name] or { 0, 1 }
			local a = smooth((k - w[1]) / (w[2] - w[1]))
			if a >= 1 then
				cf = rel
			else
				local from = sleeping(look, p.Name, rel.X < 0 and -1 or 1, rel.Z < 0 and -1 or 1, rel, rig.scale)
				cf = a <= 0 and from or from:Lerp(rel, a)
				if look == "golem" then
					cf = cf + Vector3.new(0, 1.4 * math.sin(math.pi * a), 0) -- камни взлетают на своё место
				end
			end
			if k >= 1 then
				if p.Name == "Leg" and giant then
					if act.lift and (rel.X < 0 and -1 or 1) == act.step then
						cf = CFrame.new(0, act.lift, -act.lift * 0.4) * cf
					end
				else
					if act.lift and giant then
						cf = CFrame.new(0, act.lift * 0.15, 0) * turn(0, 0, act.step * act.lift * 3) * cf
					end
					cf = bend * cf
					if p.Name == "Head" and not giant and act.roar then -- волк воет, кабан задирает рыло
						cf = cf * turn(math.max(0, lean) * 2.2, 0, 0)
					end
				end
			end
			if p.Name == "HumanoidRootPart" or p.Name == "Head" then
				now[p.Name] = { cf = cf, stand = rel }
			end
		end
		out[i] = cf
	end
	return out
end

return TrialBosses
