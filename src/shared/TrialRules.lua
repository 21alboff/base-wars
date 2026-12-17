-- ModuleScript "TrialRules" -> ReplicatedStorage.Shared
-- Коридор испытаний (этап В3): все числа и правила без графики и без Roblox.
-- Сервер (Server.Trials) и интерфейс (TrialUI) берут числа отсюда, тесты гоняют правила в обычном Luau (tests/trials.luau).
--
-- Как устроено:
--   * У входа манекен. Герой бьёт его палкой, каждое попадание даёт опыт палки; набрал — сила палки растёт.
--   * Дальше коридор из залов-уровней. В каждом зале существо (копии существ лагерей со своими числами),
--     его надо победить за отведённое время. Не успел или погиб — обратно в зал с манекеном.
--   * Первая победа на уровне открывает облик бойца выбранной расы и даёт Знаки испытаний.
--     Повторная победа даёт немного Знаков и обновляет лучшее время.
--   * Сила палки работает только в Коридоре. В матчах все равны.
-- Данные игрока лежат в профиле (ProfileSchema): trials = { stickLevel, stickXp, reached, best }.

local TrialRules = {}

------------------------------------------------------------------
-- Палка
------------------------------------------------------------------
-- Урон обычного удара палкой: base + perLevel * (уровень − 1). Серия, сильный удар и удар в прыжке
-- считаются по тем же правилам, что у меча (HeroCombat).
-- need: сколько опыта палки нужно с уровня L на L+1: needBase + needPerLevel * (L − 1).
-- Опыт с манекена: за попадание обычным ударом, за третий удар серии и за сильный удар.
TrialRules.Stick = {
	base = 6,
	perLevel = 2,
	maxLevel = 30,
	needBase = 20,
	needPerLevel = 15,
	dummyXp = { light = 1, finisher = 2, heavy = 3 },
	-- Победа на уровне тоже немного качает палку (меньше, чем манекен за то же время)
	winXp = 10,
}

------------------------------------------------------------------
-- Уровни коридора
------------------------------------------------------------------
-- Существа здесь свои копии (Server.Trials.Monsters), лагеря матча их не меняют.
-- pack: { вид, сдвиг по ширине зала, сдвиг вглубь от середины }.
-- rec: рекомендуемая сила палки, time: секунд на победу.
-- skin: облик, который открывает первая победа: класс бойца и вариант; id в профиле "<раса>.<класс>.<вариант>".
-- marks: Знаки испытаний за первую победу; repeatMarks — за повторную.
-- tip: подсказка на табличке у ворот и на экране в начале боя.
TrialRules.Levels = {
	{
		name = "Серый волк", rec = 1, time = 45, marks = 5, repeatMarks = 1,
		pack = { { "Wolf", 0, 6 } },
		skin = { class = "Spear", variant = "wolfhide", name = "Волчья шкура" },
		tip = "Голова волка краснеет перед укусом. Отойди и бей, пока он промахнулся.",
	},
	{
		name = "Пара волков", rec = 2, time = 45, marks = 8, repeatMarks = 1,
		pack = { { "Wolf", -6, 6 }, { "Wolf", 6, 6 } },
		skin = { class = "Archer", variant = "wolfhide", name = "Волчья шкура" },
		tip = "Не стой между волками. Держи обоих с одной стороны.",
	},
	{
		name = "Кабан", rec = 3, time = 45, marks = 12, repeatMarks = 2,
		pack = { { "Boar", 0, 8 } },
		skin = { class = "Cavalry", variant = "tusk", name = "Кабаний клык" },
		tip = "Красная полоса на полу: кабан побежит по ней. Шаг в сторону, и он оглушён. Бей тогда.",
	},
	{
		name = "Вожак и стая", rec = 5, time = 50, marks = 16, repeatMarks = 2,
		pack = { { "WolfLeader", 0, 8 }, { "Wolf", -7, 4 }, { "Wolf", 7, 4 } },
		skin = { class = "Spear", variant = "packleader", name = "Вожак стаи" },
		tip = "Пока вожак жив, стая кусает больнее. Пробейся к вожаку первым.",
	},
	{
		name = "Каменный голем", rec = 7, time = 55, marks = 22, repeatMarks = 3,
		pack = { { "Golem", 0, 8 } },
		skin = { class = "Siege", variant = "stone", name = "Каменный" },
		tip = "Красный круг: голем бьёт о землю. Выйди из круга, потом бей: после удара он получает двойной урон.",
	},
	{
		name = "Мостовой тролль", rec = 9, time = 60, marks = 30, repeatMarks = 4, boss = true,
		pack = { { "Troll", 0, 8 } },
		skin = { class = "Cavalry", variant = "troll", name = "Гроза мостов" },
		tip = "Тролль лечится, если его не бить. Каждый третий удар дубиной по дуге впереди: зайди ему за спину.",
	},
}

-- Числа существ Коридора. Это копии существ лагерей (Config.Creeps), но со своими числами:
-- переделка лагерей их не меняет. behavior: melee — укус/удар с замахом, charge — разбег по полосе,
-- slam — удар о землю по кругу, после него существо открыто. sweep — каждый sweepEvery-й удар по дуге.
TrialRules.Monsters = {
	Wolf = { name = "Волк", look = "wolf", hp = 130, damage = 9, cooldown = 1.8, windup = 0.55, range = 5, speed = 17,
		weight = 0, scale = 1, behavior = "melee", knock = "weak" },
	WolfLeader = { name = "Вожак", look = "wolf", leader = true, hp = 280, damage = 11, cooldown = 1.8, windup = 0.55,
		range = 5.5, speed = 17, weight = 0.2, scale = 1.3, behavior = "melee", knock = "medium", howlMult = 1.4 },
	Boar = { name = "Кабан", look = "boar", hp = 320, damage = 22, cooldown = 3.2, windup = 1.0, range = 18, speed = 13,
		weight = 0.3, scale = 1.1, behavior = "charge", dashSpeed = 55, dashTime = 0.5, stun = 2.0, knock = "strong",
		stunnedMult = 1.5 },
	Golem = { name = "Каменный голем", look = "golem", hp = 950, damage = 34, cooldown = 4.0, windup = 1.1, range = 8,
		speed = 9, weight = 0.9, scale = 1, behavior = "slam", radius = 10, exposed = 2.2, exposedMult = 2,
		knock = "medium" },
	Troll = { name = "Мостовой тролль", look = "troll", hp = 1500, damage = 16, cooldown = 2.2, windup = 0.7, range = 7,
		speed = 13, weight = 0.7, scale = 1, behavior = "melee", knock = "medium", regen = 0.03, regenDelay = 3,
		sweepEvery = 3, sweepDamage = 30, sweepRadius = 13, sweepWindup = 1.1, sweepArc = 150 },
}

------------------------------------------------------------------
-- Правила
------------------------------------------------------------------
local S = TrialRules.Stick

-- Урон обычного удара палкой на уровне палки
function TrialRules.stickDamage(level)
	level = math.clamp(math.floor(level or 1), 1, S.maxLevel)
	return S.base + S.perLevel * (level - 1)
end

-- Опыта до следующего уровня палки (nil на последнем уровне)
function TrialRules.stickNeed(level)
	if level >= S.maxLevel then
		return nil
	end
	return S.needBase + S.needPerLevel * (level - 1)
end

-- Добавить опыт палки в таблицу trials профиля. Возвращает, на сколько уровней выросла палка.
function TrialRules.addStickXp(trials, xp)
	if type(xp) ~= "number" or not (xp > 0) or xp == math.huge then
		return 0
	end
	trials.stickLevel = math.clamp(math.floor(trials.stickLevel or 1), 1, S.maxLevel)
	trials.stickXp = math.max(0, trials.stickXp or 0) + math.floor(xp)
	local ups = 0
	while true do
		local need = TrialRules.stickNeed(trials.stickLevel)
		if not need then
			trials.stickXp = 0
			break
		end
		if trials.stickXp < need then
			break
		end
		trials.stickXp -= need
		trials.stickLevel += 1
		ups += 1
	end
	return ups
end

-- Опыт палки за попадание по манекену
function TrialRules.dummyXp(kind, comboIndex)
	if kind == "heavy" then
		return S.dummyXp.heavy
	end
	if comboIndex == 3 then
		return S.dummyXp.finisher
	end
	return S.dummyXp.light
end

-- Можно ли начать уровень: открыт ли он (reached — самый дальний открытый)
function TrialRules.canStart(trials, level)
	return TrialRules.Levels[level] ~= nil and level >= 1 and level <= (trials.reached or 1)
end

-- Насколько уровень труден для этой палки: "ok" | "hard" (на 1–2 ниже рекомендуемой) | "veryHard"
function TrialRules.difficulty(stickLevel, level)
	local def = TrialRules.Levels[level]
	if not def then
		return "ok"
	end
	local gap = def.rec - (stickLevel or 1)
	if gap <= 0 then
		return "ok"
	elseif gap <= 2 then
		return "hard"
	end
	return "veryHard"
end

-- id облика бойца, который открывает уровень, для расы
function TrialRules.skinId(level, raceId)
	local def = TrialRules.Levels[level]
	if not def or not def.skin then
		return nil
	end
	return string.format("%s.%s.%s", raceId, def.skin.class, def.skin.variant)
end

-- Победа на уровне. trials — таблица профиля, seconds — за сколько секунд, unlocks — set открытых обликов бойцов
-- (unlocks.unitSkins профиля), raceId — раса игрока. Меняет таблицы и возвращает, что выдать:
-- { first = победа на этом уровне впервые, marks, skin = id облика или nil (если уже был), record = новый рекорд,
--   opened = номер открывшегося уровня или nil, stickUps }
function TrialRules.recordWin(trials, level, seconds, unlocks, raceId)
	local def = TrialRules.Levels[level]
	if not def then
		return nil
	end
	trials.best = trials.best or {}
	local key = tostring(level)
	local prev = trials.best[key]
	local first = prev == nil
	local result = { first = first, marks = first and def.marks or def.repeatMarks }
	seconds = math.max(0, math.floor(seconds * 10 + 0.5) / 10)
	if prev == nil or seconds < prev then
		trials.best[key] = seconds
		result.record = not first
	end
	local reached = trials.reached or 1
	if level >= reached and TrialRules.Levels[level + 1] then
		trials.reached = level + 1
		result.opened = level + 1
	end
	local skin = TrialRules.skinId(level, raceId)
	if skin and unlocks and not unlocks[skin] then
		unlocks[skin] = true
		result.skin = skin
		result.skinName = def.skin.name
	end
	result.stickUps = TrialRules.addStickXp(trials, S.winXp)
	return result
end

return TrialRules
