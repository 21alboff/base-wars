-- ModuleScript "TrialRules" -> ReplicatedStorage.Shared
-- Коридор испытаний (этап В3): все числа и правила без графики и без Roblox.
-- Сервер (Server.Trials) и интерфейс (TrialUI) берут числа отсюда, тесты гоняют правила в обычном Luau (tests/trials.luau).
--
-- Как устроено:
--   * У игрока оружие Коридора с уровнем 1–10. Уровень оружия = номер зала, который им можно пройти.
--   * Оружие растёт от ударов по манекену или покупается в лавке гоблина (Shared.Economy). Прокачка снижает цену уровня.
--   * В каждом зале существа, их надо победить до ярости (энрейджа): когда время вышло, босс убивает одним ударом.
--     Оружие ниже уровня зала бьёт вдвое слабее за каждый недостающий уровень, поэтому до ярости не успеть.
--   * Первая победа открывает облик бойца выбранной расы и даёт печати, повторная немного печатей, с пределом на день.
--   * Оружие работает только в Коридоре. В матчах все равны.
-- Данные игрока лежат в профиле (ProfileSchema): trials.

local TrialRules = {}

------------------------------------------------------------------
-- Оружие
------------------------------------------------------------------
-- minutes — сколько минут бить простой манекен до этого уровня; shape и color (r, g, b) — вид в руке
TrialRules.Weapons = {
	{ name = "Дубовая палка", minutes = 0, shape = "club", color = { 140, 104, 64 } },
	{ name = "Окованная дубина", minutes = 3, shape = "club", color = { 110, 100, 92 } },
	{ name = "Железный тесак", minutes = 8, shape = "blade", color = { 160, 165, 172 } },
	{ name = "Волчий клинок", minutes = 15, shape = "blade", color = { 190, 205, 225 } },
	{ name = "Каменный молот", minutes = 25, shape = "hammer", color = { 128, 122, 110 } },
	{ name = "Гроза троллей", minutes = 40, shape = "blade", color = { 90, 170, 90 } },
	{ name = "Кабаний клык", minutes = 60, shape = "blade", color = { 235, 225, 195 } },
	{ name = "Коготь вожака", minutes = 90, shape = "blade", color = { 200, 80, 60 } },
	{ name = "Сердце голема", minutes = 130, shape = "hammer", color = { 90, 200, 255 } },
	{ name = "Корона гор", minutes = 180, shape = "blade", color = { 255, 205, 90 } },
}
TrialRules.MaxWeapon = #TrialRules.Weapons
TrialRules.BASE_DAMAGE = 10 -- урон обычного удара оружием 1 уровня
TrialRules.DAMAGE_GROWTH = 1.35 -- во столько раз сильнее каждый следующий уровень
TrialRules.UNDER_LEVEL = 0.5 -- доля урона за каждый уровень, которого оружию не хватает до зала
TrialRules.SIDE_SHARE = 1 / 3 -- один взмах задел нескольких: первый получает всё, остальные эту долю

-- Опыт за попадание по манекену. Непрерывные удары дают около XP_PER_MINUTE в минуту.
TrialRules.dummyHit = { light = 1, finisher = 2, heavy = 3 }
TrialRules.XP_PER_MINUTE = 180
TrialRules.WIN_XP = 60 -- победа в зале тоже немного качает оружие
TrialRules.DummyMults = { 1, 2, 4, 6, 8, 10 } -- ступени манекена (trials.dummy — номер ступени)
-- Полной силой манекен качает столько минут ударов в день, потом слабее: чтобы не стояли с зажатой кнопкой
TrialRules.FULL_MINUTES = 10
TrialRules.TIRED_SHARE = 0.25
TrialRules.STONE_SECONDS = 15 * 60 -- точильный камень: прокачка ×2 на это время
TrialRules.ELIXIR_SECONDS = 15 -- эликсир: на столько позже ярость босса

-- Печати за повторные победы: не больше столько в день
TrialRules.REPEAT_CAP = 60
-- Ярость: столько секунд босс краснеет, потом герой погибает, где бы ни стоял
TrialRules.ENRAGE_DELAY = 1.5

------------------------------------------------------------------
-- Уровни коридора
------------------------------------------------------------------
-- Существа здесь свои копии (Server.Trials.Monsters), лагеря матча их не меняют.
-- pack: { вид, сдвиг по ширине зала, сдвиг вглубь от середины }.
-- time: секунд до ярости. work: поправка здоровья зала на приёмы (открытый голем, оглушённый кабан, удар по стае).
-- Здоровье существ считается из времени и урона оружия нужного уровня: hallHp.
-- skin: облик, который открывает первая победа: класс бойца и вариант; id в профиле "<раса>.<класс>.<вариант>".
-- seals: печати за первую победу; repeatSeals — за повторную.
-- tip: подсказка на табличке у ворот и на экране в начале боя.
TrialRules.Levels = {
	{
		name = "Серый волк", time = 45, work = 0.65, seals = 10, repeatSeals = 2,
		pack = { { "Wolf", 0, 6 } },
		skin = { class = "Spear", variant = "wolfhide", name = "Волчья шкура" },
		tip = "Голова волка краснеет перед укусом. Отойди и бей, пока он промахнулся.",
	},
	{
		name = "Пара волков", time = 50, work = 1.15, seals = 15, repeatSeals = 3,
		pack = { { "Wolf", -6, 6 }, { "Wolf", 6, 6 } },
		skin = { class = "Archer", variant = "wolfhide", name = "Волчья шкура" },
		tip = "Не стой между волками. Держи обоих с одной стороны.",
	},
	{
		name = "Кабан", time = 55, work = 1.2, seals = 20, repeatSeals = 4,
		pack = { { "Boar", 0, 8 } },
		skin = { class = "Cavalry", variant = "tusk", name = "Кабаний клык" },
		tip = "Красная полоса на полу: кабан побежит по ней. Шаг в сторону, и он оглушён. Бей тогда.",
	},
	{
		name = "Вожак и стая", time = 60, work = 1.25, seals = 25, repeatSeals = 5,
		pack = { { "WolfLeader", 0, 8 }, { "Wolf", -7, 4 }, { "Wolf", 7, 4 } },
		skin = { class = "Spear", variant = "packleader", name = "Вожак стаи" },
		tip = "Пока вожак жив, стая кусает больнее. Пробейся к вожаку первым.",
	},
	{
		name = "Каменный голем", time = 70, work = 1.5, seals = 35, repeatSeals = 6,
		pack = { { "Golem", 0, 8 } },
		skin = { class = "Siege", variant = "stone", name = "Каменный" },
		tip = "Красный круг: голем бьёт о землю. Выйди из круга, потом бей: после удара он получает двойной урон.",
	},
	{
		name = "Мостовой тролль", time = 80, work = 1.0, seals = 45, repeatSeals = 7, boss = true,
		pack = { { "Troll", 0, 8 } },
		skin = { class = "Cavalry", variant = "troll", name = "Гроза мостов" },
		tip = "Тролль лечится, если его не бить. Каждый третий удар дубиной по дуге впереди: зайди ему за спину.",
	},
	{
		name = "Два секача", time = 85, work = 1.4, seals = 55, repeatSeals = 8,
		pack = { { "Boar", -7, 8 }, { "Boar", 7, 8 } },
		skin = { class = "Archer", variant = "tusk", name = "Кабаний клык" },
		tip = "Два разбега подряд. Уйди с обеих красных полос и бей того, кто оглушён.",
	},
	{
		name = "Совет вожаков", time = 90, work = 1.32, seals = 65, repeatSeals = 9,
		pack = { { "WolfLeader", -5, 8 }, { "WolfLeader", 5, 8 }, { "Wolf", -9, 4 }, { "Wolf", 9, 4 } },
		skin = { class = "Cavalry", variant = "packleader", name = "Вожак стаи" },
		tip = "Держи всю стаю с одной стороны и сначала убери вожаков.",
	},
	{
		name = "Голем и его стая", time = 95, work = 1.5, seals = 80, repeatSeals = 10,
		pack = { { "Golem", 0, 10 }, { "Wolf", -8, 4 }, { "Wolf", 8, 4 } },
		skin = { class = "Spear", variant = "stone", name = "Каменный" },
		tip = "Сначала волки, потом голем. После удара о землю он открыт.",
	},
	{
		name = "Король троллей", time = 100, work = 1.08, seals = 100, repeatSeals = 12, boss = true,
		pack = { { "TrollKing", 0, 8 }, { "Boar", 0, 14 } },
		skin = { class = "Siege", variant = "troll", name = "Гроза мостов" },
		tip = "Не давай королю лечиться. Уводи кабана в сторону и заходи королю за спину.",
	},
}

-- Числа существ Коридора. hp здесь это доля в здоровье зала, а не само здоровье (TrialRules.packHp).
-- Это копии существ лагерей (Config.Creeps), но со своими числами:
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
	TrollKing = { name = "Король троллей", look = "troll", hp = 2000, damage = 20, cooldown = 2.1, windup = 0.7, range = 7,
		speed = 14, weight = 0.8, scale = 1, behavior = "melee", knock = "medium", regen = 0.015, regenDelay = 3,
		sweepEvery = 3, sweepDamage = 36, sweepRadius = 13, sweepWindup = 1.1, sweepArc = 150 },
}

------------------------------------------------------------------
-- Правила
------------------------------------------------------------------
local MaxWeapon = TrialRules.MaxWeapon

local function weaponLevel(level)
	return math.clamp(math.floor(level or 1), 1, MaxWeapon)
end

function TrialRules.weaponName(level)
	return TrialRules.Weapons[weaponLevel(level)].name
end

-- Урон обычного удара оружием. power2 — куплена сила ×2.
function TrialRules.weaponDamage(level, power2)
	local d = math.floor(TrialRules.BASE_DAMAGE * TrialRules.DAMAGE_GROWTH ^ (weaponLevel(level) - 1) + 0.5)
	return power2 and d * 2 or d
end

-- Доля урона в зале hall оружием уровня level: ниже уровня зала бьёт слабее
function TrialRules.levelShare(level, hall)
	return TrialRules.UNDER_LEVEL ^ math.max(0, hall - weaponLevel(level))
end

-- Здоровье всех существ зала вместе. Рассчитано так, чтобы с оружием уровня зала хватило попадать 40% времени
-- (work = 1). Серия из трёх ударов: 3,5 удара за 1,35 с.
local SERIES_DPS = 3.5 / 1.35
TrialRules.UPTIME = 0.4
function TrialRules.hallHp(hall)
	local def = TrialRules.Levels[hall]
	return math.floor(SERIES_DPS * TrialRules.weaponDamage(hall) * TrialRules.UPTIME * def.time * def.work + 0.5)
end

-- Здоровье каждого существа зала, по порядку pack
function TrialRules.packHp(hall)
	local def = TrialRules.Levels[hall]
	local sum = 0
	for _, e in ipairs(def.pack) do
		sum += TrialRules.Monsters[e[1]].hp
	end
	local total, out = TrialRules.hallHp(hall), {}
	for i, e in ipairs(def.pack) do
		out[i] = math.max(1, math.floor(total * TrialRules.Monsters[e[1]].hp / sum + 0.5))
	end
	return out
end

-- Опыта до следующего уровня оружия (nil на последнем уровне)
function TrialRules.weaponNeed(level)
	local nextWeapon = TrialRules.Weapons[level + 1]
	return nextWeapon and nextWeapon.minutes * TrialRules.XP_PER_MINUTE or nil
end

-- Доля пути до следующего уровня, 0..1
function TrialRules.progress(trials)
	local need = TrialRules.weaponNeed(trials.weapon)
	return need and math.clamp(trials.weaponXp / need, 0, 1) or 0
end

function TrialRules.dummyMult(trials)
	return TrialRules.DummyMults[math.clamp(trials.dummy, 1, #TrialRules.DummyMults)]
end

-- Добавить опыт оружия. Возвращает, на сколько уровней оно выросло.
function TrialRules.addXp(trials, xp)
	if type(xp) ~= "number" or not (xp > 0) or xp == math.huge then
		return 0
	end
	trials.weaponXp += xp
	local ups = 0
	while true do
		local need = TrialRules.weaponNeed(trials.weapon)
		if not need then
			trials.weaponXp = 0
			break
		end
		if trials.weaponXp < need then
			break
		end
		trials.weaponXp -= need
		trials.weapon += 1
		ups += 1
	end
	return ups
end

-- Счётчики дня: усталость манекена и печати за повторы. Только вперёд, как в ProfileSchema.rollRewards.
local function rollDay(trials, now)
	local day = math.floor(now / 86400)
	if day > trials.day then
		trials.day = day
		trials.dayXp = 0
		trials.daySeals = 0
	end
end

function TrialRules.isTired(trials, now)
	rollDay(trials, now)
	return trials.dayXp >= TrialRules.FULL_MINUTES * TrialRules.XP_PER_MINUTE
end

-- Попадание по манекену: kind и номер удара серии, now — os.time(). Точильный камень из запаса
-- начинает действовать с первого удара. Возвращает { ups, stone = только что включился камень }.
function TrialRules.hitDummy(trials, kind, comboIndex, now)
	local raw = kind == "heavy" and TrialRules.dummyHit.heavy
		or comboIndex == 3 and TrialRules.dummyHit.finisher or TrialRules.dummyHit.light
	local out = {}
	if not TrialRules.weaponNeed(trials.weapon) then
		out.ups = 0
		return out -- дальше качать нечего, камень не тратим
	end
	if trials.stoneUntil <= now and trials.stones > 0 then
		trials.stones -= 1
		trials.stoneUntil = now + TrialRules.STONE_SECONDS
		out.stone = true
	end
	local xp = raw * TrialRules.dummyMult(trials)
	if TrialRules.isTired(trials, now) then
		xp *= TrialRules.TIRED_SHARE
	end
	if trials.stoneUntil > now then
		xp *= 2
	end
	trials.dayXp += raw
	out.ups = TrialRules.addXp(trials, xp)
	return out
end

-- Эликсир из запаса выпивается только в новом зале, где победы ещё не было. Сколько секунд он добавит сейчас.
function TrialRules.elixirBonus(trials, hall)
	return trials.elixirs > 0 and trials.best[tostring(hall)] == nil and TrialRules.ELIXIR_SECONDS or 0
end

-- Выпить эликсир, если он здесь нужен. Возвращает, сколько секунд добавить.
function TrialRules.useElixir(trials, hall)
	local bonus = TrialRules.elixirBonus(trials, hall)
	if bonus > 0 then
		trials.elixirs -= 1
	end
	return bonus
end

-- Можно ли начать уровень: открыт ли он (reached — самый дальний открытый)
function TrialRules.canStart(trials, level)
	return TrialRules.Levels[level] ~= nil and level >= 1 and level <= (trials.reached or 1)
end

-- Насколько зал труден для этого оружия: "ok" | "hard" (на уровень ниже, но с силой ×2) | "veryHard"
function TrialRules.difficulty(trials, hall)
	local gap = hall - trials.weapon
	if gap <= 0 then
		return "ok"
	end
	return gap == 1 and trials.power2 and "hard" or "veryHard"
end

-- id облика бойца, который открывает уровень, для расы
function TrialRules.skinId(level, raceId)
	local def = TrialRules.Levels[level]
	if not def or not def.skin then
		return nil
	end
	return string.format("%s.%s.%s", raceId, def.skin.class, def.skin.variant)
end

-- Победа в зале. trials — таблица профиля, seconds — за сколько секунд, unlocks — set открытых обликов бойцов
-- (unlocks.unitSkins профиля), raceId — раса игрока, now — os.time(). Меняет таблицы и возвращает, что выдать:
-- { first = победа здесь впервые, seals, capped = дневной предел повторов исчерпан, skin = id облика или nil
--   (если уже был), record = новый рекорд, opened = номер открывшегося зала или nil, ups }
function TrialRules.recordWin(trials, level, seconds, unlocks, raceId, now)
	local def = TrialRules.Levels[level]
	if not def then
		return nil
	end
	local key = tostring(level)
	local prev = trials.best[key]
	local first = prev == nil
	local result = { first = first, seals = def.seals }
	if not first then
		rollDay(trials, now)
		result.seals = math.clamp(TrialRules.REPEAT_CAP - trials.daySeals, 0, def.repeatSeals)
		result.capped = result.seals == 0
		trials.daySeals += result.seals
	end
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
	result.ups = TrialRules.addXp(trials, TrialRules.WIN_XP)
	return result
end

return TrialRules
