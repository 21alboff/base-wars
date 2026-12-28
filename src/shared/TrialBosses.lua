-- ModuleScript "TrialBosses" -> ReplicatedStorage.Shared
-- Выход боссов Арены: как существо спит в клетке, как выходит из ворот и сколько длится показ.
-- Одни и те же позы берут сервер (ставит спящих, Server.Trials) и клиент (ведёт босса из ворот, TrialBoss).
-- На бой не влияет: числа существ и залов — в TrialRules.
--
-- Поза — это повороты суставов, одни и те же для модели из деталей и для подробной модели со скелетом.
--   rig = TrialBosses.rig(model)              — разобрать стоящую модель на части
--   moves = TrialBosses.pose(rig, k, act)     — повороты: k = 0 спит, 1 стоит; act — рёв и топот
--   TrialBosses.places(rig, moves)            — места частей в мире
--   TrialBosses.bend(rig.bones, moves)        — кости подробной модели (только на клиенте: сервер их не пересылает)

local TrialBosses = {}
TrialBosses.TAG = "TrialCreep" -- метка живых существ Арены: по ней их находят CreepLife и CreepBars

------------------------------------------------------------------
-- Время показа, секунды от начала (сервер держит бой ровно столько же)
------------------------------------------------------------------
-- full — камера сама ведёт показ, есть кнопка «Пропустить». Так при каждой встрече, пока AlwaysFull (просьба ilias 24.12).
-- short — короткий повтор, если AlwaysFull выключить: камера свободна, всё то же, но быстро, без подъёма и глашатая.
-- lift: платформа поднимает героев на песок; herald: глашатай объявляет бой; rumble: трибуны замерли, гул;
-- gate: ворота распахиваются; walk: босс выходит; name: карточка; bar: полоса здоровья заполняется;
-- act: сценка босса, у каждого своя (BossActs на клиенте); steps: удары ногой; roar: рёв, пыль во все стороны, волна по трибунам. Пара чисел — начало и конец.
TrialBosses.Full = {
	length = 16.6,
	lift = { 0, 2.4 }, herald = { 2.5, 5.0 }, rumble = { 5.0, 6.8 }, gate = { 5.8, 7.0 }, walk = { 6.3, 9.2 },
	act = { 9.2, 13.6 }, name = 13.7, bar = { 14.0, 14.9 }, steps = { 14.25, 14.85 }, roar = { 15.2, 16.4 },
}
TrialBosses.Short = {
	length = 5.6,
	rumble = { 0, 0.8 }, gate = { 0.1, 0.7 }, walk = { 0.2, 2.0 }, name = 1.3,
	bar = { 1.4, 2.1 }, act = { 2.0, 4.2 }, steps = {}, roar = { 4.3, 5.4 },
}
TrialBosses.AlwaysFull = true
-- У каждого босса своя музыка и длина сценки (просьба ilias 24.12), движения и буквы имени попадают в доли.
-- Числа — в долях от выхода из ворот, те же, что в tools/music/boss_themes.py: bpm — ударов в минуту; walk — дошёл;
-- title — крупный план с именем; stop — конец сценки; steps — удары ногой; shout — рёв, последний аккорд; loop — конец показа:
-- с этой доли та же дорожка фоном играет весь бой. music — имя в SoundBank.Music, дорожка идёт с выхода из ворот.
local START = 6.2 -- столько длится показ до выхода босса
TrialBosses.Own = {}
local function score(level, music, bpm, walk, title, stop, steps, shout, loop)
	local beat = 60 / bpm
	local function at(b)
		return START + b * beat
	end
	local roar = math.min(1.2, (loop - shout) * beat / 0.64) -- удар о песок — на 0,36 рёва
	local own = { music = music, beat = beat, length = at(loop), walk = { START, at(walk) }, act = { at(walk), at(stop) }, title = (title - walk) * beat,
		name = at(stop) + 0.1, bar = { at(stop) + 0.1, at(stop) + 1 }, steps = {}, roar = { at(shout) - 0.36 * roar, at(shout) + 0.64 * roar } }
	for i, b in ipairs(steps) do
		own.steps[i] = at(b)
	end
	TrialBosses.Own[level] = own
end
score(1, "BossWolf", 120, 6, 16, 24, {}, 26, 28) -- вестерн
score(2, "BossGrave", 75, 7.75, 12, 16, {}, 18, 20) -- могильщик: похоронный марш, под него он бредёт из ворот с фонарём
TrialBosses.Own[2].gate = { 6.3, 8.14 } -- сперва закрытые двери крупно; створки встают на удар барабана
score(3, "BossCircus", 120, 22.5, 28, 30, {}, 28, 35) -- труппа: фальшивый марш, взрыв, факир глотает огонь (CircusShow)
TrialBosses.Own[3].gate = { 6.55, 8.15 } -- створки открыты до того, как к ним подошёл барабанщик
TrialBosses.Own[3].circus = true
TrialBosses.Own[3].bar = { TrialBosses.Own[3].length - 0.3, TrialBosses.Own[3].length } -- имя висит вверху кадра: полоса здоровья после него
TrialBosses.Own[3].film = true -- весь показ ставит CircusShow, отдельной сценки на месте нет
-- пара волков (прежняя третья): score(3, "BossPair", 126, 6, 16, 24, {}, 26, 28), танго
-- кабан (прежний третий): score(3, "BossBoar", 168, 8, 20, 32, {}, 36, 40), рок-н-ролл; сценка — BossActs в коммите 236e73f
do -- йети-рыбак: сценка идёт 1:1 с клипом IceFishing, поклёвка — удар барабанов на 13,84 с темы, оттуда доли по 112 в минуту.
	-- Рёва нет (время за концом показа): замечает игрока он молча
	local beat, bite = 60 / 112, 13.84
	local stop = START + bite + 18 * beat -- последние доли держится имя
	TrialBosses.Own[4] = { music = "BossYeti", beat = beat, length = stop, gate = { 6.5, 7.24 }, walk = { START, START + 4.5 }, act = { START + 4.5, stop + 0.3 },
		title = 15.77, name = stop - 1.4, bar = { stop - 1.1, stop - 0.2 }, steps = {}, roar = { stop + 1, stop + 2 } }
end
score(5, "BossGolem", 80, 4, 12, 18, { 19 }, 20, 22) -- тяжёлый металл
score(6, "BossTroll", 160, 12, 20, 36, {}, 38, 44) -- нью-йоркский джаз: выносят на троне, танец, трость в камеру (ThroneShow)
TrialBosses.Own[6].gate = { 5.0, 6.15 } -- носилки длинные: створки открыты до того, как крысы побежали
TrialBosses.Own[6].throne = true
score(7, "BossRobot", 120, 8, 16, 24, {}, 26, 28) -- заводная ярмарка: шарманка, туба и лязг железа
score(8, "BossMaze", 120, 6, 16, 24, {}, 26, 28) -- минотавр: греческий танец
score(9, "BossFallen", 100, 24, 24, 25, {}, 26, 28) -- паладин тьмы: хор и орган; вся сценка идёт на ходу (CLIPS.paladin.path, BossActs, PaladinFx)
TrialBosses.Own[9].gate = { 5.1, 6.3 }
TrialBosses.Own[9].film = true -- отдельной сценки на месте нет
score(10, "BossCity", 90, 11, 17, 22, {}, 24, 28) -- ходячий город: марш шагов, часы на башне, орган
score(11, "BossBoars", 150, 8, 20, 32, {}, 34, 36) -- балканская медь
score(12, "BossCouncil", 132, 6, 18, 27, {}, 30, 33) -- вальс «семьи»
score(13, "BossFunk", 112, 6, 14, 24, { 25 }, 26, 28) -- фанк
score(14, "BossKing", 108, 6, 14, 22, { 23, 24.5 }, 26, 28) -- коронация: клавесин, фанфары и джаз
for _, own in pairs(TrialBosses.Own) do
	for name, v in pairs(TrialBosses.Full) do
		if own[name] == nil then
			own[name] = v
		end
	end
end
TrialBosses.WAKE_STAGGER = 0.15 -- в стае каждый следующий выходит чуть позже
TrialBosses.WALK = 46 -- столько стадов босс проходит от ворот до своего места

function TrialBosses.timing(full, level)
	return full and (TrialBosses.Own[level] or TrialBosses.Full) or TrialBosses.Short
end

-- Подпись под именем на карточке, по номеру арки
TrialBosses.Titles = {
	"Голодный сторож первых ворот",
	"Копает быстро. Мерку уже снял",
	"Последний номер ещё не сыгран",
	"Не шумите, у него клюёт",
	"Спал под камнями сто лет",
	"Щёголь со старого моста",
	"Четыре руки и ни одной доброй",
	"Хозяин лабиринта",
	"Когда-то он клялся свету",
	"Под его куполом живёт целый город",
	"Два тарана вместо одного",
	"Вожаки, которые не делят добычу",
	"Камень проснулся не один",
	"Последний хозяин Арены",
}

-- То же для тех, у кого Roblox не на русском: имя (как кистью в BossSigns) и подпись
TrialBosses.English = {
	{ "Grey Wolf", "Hungry guard of the first gate" },
	{ "Gravedigger", "Digs fast. Already took your measure" },
	{ "Burnt Big Top", "The last act is still to come" },
	{ "Fishing Yeti", "Hush, the fish are biting" },
	{ "Stone Golem", "Slept under the rocks for a century" },
	{ "Steve", "Dandy of the old bridge" },
	{ "Steam Bruiser", "Four arms, none of them kind" },
	{ "Minotaur", "Master of the Labyrinth" },
	{ "Dark Paladin", "Once he swore an oath to the light" },
	{ "Walking City", "A whole town lives under its dome" },
	{ "Two Tuskers", "Two rams instead of one" },
	{ "Wolf Council", "Leaders who never share the kill" },
	{ "Golem and Pack", "The stone did not wake alone" },
	{ "Troll King", "Last master of the Arena" },
}

-- С этими боссами камера в бою выше на столько стадов: голова высокого босса вплотную пряталась под полосой здоровья
-- Без подъёма спина героя закрывает волка целиком: игрок не видел ни замаха, ни укуса
TrialBosses.CameraLift = { 2, 2.5, 3, 2, 2, 2.5, 2.5, 3, 2.5, 3, 2, 2, 2, 3 }

-- Голос: имя звука в SoundBank и высота
TrialBosses.Voice = {
	wolf = { "BossHowl", 1 },
	boar = { "BossGrowl", 1.05 },
	golem = { "BossRoar", 0.7 },
	troll = { "BossRoar", 0.9 },
	ogre = { "BossRoar", 0.8 },
	minotaur = { "BossRoar", 0.6 },
	robot = { "BossRoar", 1.15 },
	gravedigger = { "BossGroan", 0.6 },
	fakir = { "BossGroan", 0.9 },
	juggler = { "OgreGiggle1", 1.6 },
	drummer = { "OgreGiggle2", 1.8 },
	yeti = { "BossRoar", 0.75 },
	city = { "BossRoar", 0.5 },
	paladin = { "BossRoar", 0.7 },
}

-- Телефон боком: таймер и полоса босса поднимаются в верхнюю полоску экрана, где стоят кнопки Roblox. Середина
-- её свободна, а под ней босс виден целиком, и окно оружия слева ни с чем не пересекается.
-- Возвращает { timer, bar, width } — отступы от верха ScreenGui (отрицательные) и ширину полосы; nil — обычный экран.
function TrialBosses.phoneTop(viewport, inset)
	if not viewport or viewport.Y >= 500 then
		return nil
	end
	local top = 2 - inset
	return { timer = top, bar = top + 31, width = math.clamp(viewport.X - 490, 220, 420) }
end

-- Боссы, чьи движения сняты клипами (BossClips на клиенте), а не считаются позами: тело здесь всегда стоит прямо, кости
-- сгибает клиент. model — подробная модель (HDAssets, CreepShapes); runs — из ворот вылетает бегом, как зверь;
-- night — на арене ночь от первой секунды показа до конца боя (атрибут игрока ArenaDark);
-- creep — стоит в темноте за воротами, from стадов до места, wait секунд ждёт, пока они откроются, и медленно идёт шагом pace.
-- Доходит только до порога: на последнем кадре выхода план меняется на крупный, и он сразу на своём месте. level — чьё время показа;
-- near — за столько секунд до конца план меняется раньше: он уже подходит к месту и доходит до него тем же шагом
local CLIPS = {
	minotaur = { model = "Boss_Minotaur", runs = true },
	robot = { model = "Boss_Robot" },
	gravedigger = { model = "Boss_Gravedigger", night = true, creep = { level = 2, pace = 4.8, from = 56, wait = 2.2 } },
	yeti = { model = "Boss_Yeti", creep = { level = 4, pace = 4.35, from = 46.5, wait = 0, near = 1.5 } },
	city = { model = "Boss_City" },
	-- труппа: выход ведёт CircusShow, до выдоха факира темно, бой при обычном свете
	fakir = { model = "Boss_Fakir" },
	juggler = { model = "Boss_Juggler" },
	drummer = { model = "Boss_Drummer" },
	-- path — где он на какой доле темы: { доля, сколько стадов осталось }, между ними идёт ровно; level — чьё время показа
	paladin = { model = "Boss_Paladin", path = { level = 9, { 0, 46 }, { 8, 15.33 }, { 20, 15.33 }, { 24, 0 } } },
}
function TrialBosses.night(look)
	return CLIPS[look] ~= nil and CLIPS[look].night == true
end
function TrialBosses.byClips(look)
	return CLIPS[look] ~= nil
end

-- Доля пути зверя за долю времени a: бег, торможение, шаг, остановка. Кадр: { время, скорость }
local RUSH = { { 0, 1 }, { 0.5, 1 }, { 0.72, 0.3 }, { 0.92, 0.26 }, { 1, 0 } }
local function rushed(a)
	local sum = 0
	for i = 2, #RUSH do
		local p, q = RUSH[i - 1], RUSH[i]
		local t = math.clamp(a, p[1], q[1]) - p[1]
		sum += t * p[2] + (q[2] - p[2]) * t * t / (q[1] - p[1]) / 2
	end
	return sum
end
function TrialBosses.rush(a)
	return rushed(a) / rushed(1)
end

-- Сколько стадов осталось тому, кто бредёт (creep), на секунде t выхода длиной time: ждёт, трогается, идёт ровно, встаёт
local EASE_IN, EASE_OUT = 0.5, 0.6
local function crept(creep, t, time)
	if t >= time then
		return 0
	end
	if creep.near and time - t <= creep.near then
		return creep.pace * (time - t)
	end
	local long = time - creep.wait
	t = math.max(0, t - creep.wait)
	local done = math.min(t, EASE_IN) ^ 2 + math.max(0, math.min(t, long - EASE_OUT) - EASE_IN)
	if t > long - EASE_OUT then
		done += (EASE_OUT ^ 2 - (long - t) ^ 2) / (2 * EASE_OUT)
	end
	return creep.from - creep.pace * done
end

-- Выход из ворот, доля пути a от 0 до 1: сколько стадов осталось до места, фаза и размах шага
function TrialBosses.walk(rig, a)
	local clips = CLIPS[rig.look]
	if clips and clips.creep then -- шаги и пыль даёт клип
		local own = TrialBosses.Own[clips.creep.level]
		return crept(clips.creep, a * (own.walk[2] - own.walk[1]), own.walk[2] - own.walk[1]), 0, 0, 0
	end
	if clips and clips.path then
		local own = TrialBosses.Own[clips.path.level]
		local b, away = a * (own.walk[2] - own.walk[1]) / own.beat, 0
		for i = 2, #clips.path do
			local p, q = clips.path[i - 1], clips.path[i]
			if b >= p[1] and b < q[1] then
				away = p[2] + (q[2] - p[2]) * (b - p[1]) / (q[1] - p[1])
			end
		end
		return away, 0, 0, 0
	end
	local done = TrialBosses.WALK * (a < 0.8 and a * 1.111 or 0.8889 + 0.1111 * (1 - (1 - (a - 0.8) / 0.2) ^ 2))
	if not TrialBosses.isGiant(rig.look) or clips and clips.runs then -- зверь вылетает из темноты бегом, сбавляет до шага и встаёт
		done = TrialBosses.WALK * TrialBosses.rush(a)
	end
	local step = (rig.height * 0.9 + 1) * (TrialBosses.isGiant(rig.look) and 1 or 1.7) -- длина шага от роста
	return TrialBosses.WALK - done, done / step * math.pi, math.clamp((1 - a) / 0.15, 0, 1), math.floor(done / step + 0.5)
end

function TrialBosses.isGiant(look)
	return look == "golem" or look == "troll" or look == "ogre" or CLIPS[look] ~= nil
end

------------------------------------------------------------------
-- Суставы
------------------------------------------------------------------
-- Оси сустава — оси туловища (Body): перед −Z, правый бок +X, верх +Y, начало — центр туловища, размеры при scale 1.
-- Точки те же, что у существ лагерей (Heroes/Creeps) и у костей подробных моделей (tools/hdcloud/creep_sculpt.py):
-- по ним сервер ставит Motor6D, а CreepLife двигает существо в бою.
local function legs(x, y, z)
	return { LegFL = { "Body", -x, y, -z }, LegFR = { "Body", x, y, -z }, LegBL = { "Body", -x, y, z }, LegBR = { "Body", x, y, z } }
end
local JOINTS = {
	wolf = legs(0.55, -0.45, 1.2),
	boar = legs(0.7, -0.45, 1.2),
	golem = { Head = { "Body", 0, 2.2, -0.3 }, ArmL = { "Body", -3.3, 1.7, 0 }, ArmR = { "Body", 3.3, 1.7, 0 },
		LegL = { "Body", -1.25, -2, 0 }, LegR = { "Body", 1.25, -2, 0 } },
	troll = { Head = { "Body", 0, 2, -0.5 }, ArmL = { "Body", -2.6, 1.5, 0 }, ArmR = { "Body", 2.6, 1.5, 0 },
		LegL = { "Body", -1, -1.8, 0 }, LegR = { "Body", 1, -1.8, 0 } },
}
-- огр: точки костей из tools/hdcloud/ogre_rig.py; трость держится за правую руку
JOINTS.ogre = { Head = { "Body", 0, 2.3, -1.1 }, ArmL = { "Body", -2.8, 2.4, 0.6 }, ArmR = { "Body", 2.8, 2.4, 0.6 },
	LegL = { "Body", -1.75, -2.9, 0.5 }, LegR = { "Body", 1.75, -2.9, 0.5 } }
-- звери: те же точки, что в BeastPose и BEASTS (tools/hdcloud/creep_sculpt.py), WOLF (wolf_rig.py) и BOAR (boar_rig.py)
JOINTS.wolf.Head = { "Body", 0, 0.56, -1.65 }
JOINTS.boar.Head = { "Body", 0, 0.08, -1.80 }
JOINTS.wolf.Tail = { "Body", 0, -0.48, 1.50 }
JOINTS.wolf.EarL = { "Head", -0.52, 0.94, -1.91 }
JOINTS.wolf.EarR = { "Head", 0.52, 0.94, -1.91 }
for look, at in pairs({ wolf = { F = { 0.59, -0.41, -0.88 }, B = { 0.40, -0.48, 0.78 } }, boar = { F = { 0.60, -0.21, -1.07 }, B = { 0.51, -0.32, 0.89 } } }) do
	for fb, p in pairs(at) do
		JOINTS[look]["Leg" .. fb .. "L"] = { "Body", -p[1], p[2], p[3] }
		JOINTS[look]["Leg" .. fb .. "R"] = { "Body", p[1], p[2], p[3] }
	end
end

-- Детали без своего сустава держатся за эти; остальные — за туловище
TrialBosses.ATTACH = {
	EyeL = "Head", EyeR = "Head", Nose = "Head", Snout = "Head", TuskL = "Head", TuskR = "Head", Crown = "Head",
	LidL = "Head", LidR = "Head",
	Club = "ArmR", Cane = "ArmR",
}

-- { [сустав] = { к чему крепится, точка в осях туловища } }
function TrialBosses.joints(look, scale)
	local out = {}
	for name, j in pairs(JOINTS[look] or {}) do
		out[name] = { parent = j[1], pivot = Vector3.new(j[2], j[3], j[4]) * scale }
	end
	return out
end

-- Подробная модель существа (HDAssets, CreepShapes)
function TrialBosses.model(spec)
	if CLIPS[spec.look] then
		return CLIPS[spec.look].model
	end
	return ({ boar = "Creep_Boar", golem = "Creep_Golem", troll = "Creep_Troll", ogre = "Creep_Ogre" })[spec.look]
		or spec.leader and "Creep_WolfLeader" or "Creep_Wolf"
end

------------------------------------------------------------------
-- Позы
------------------------------------------------------------------
-- Как спит. Углы в градусах: первый — вперёд-вверх, второй — в сторону.
--   body — наклон туловища и завал набок; leg — ноги (у зверя передние и задние) и насколько разведены;
--   armL, armR — руки: вперёд, вокруг себя, в стороны; head — голова вниз, вбок, набок;
--   under — толщина лежащей ноги: столько от бедра до пола
local SLEEP = {
	golem = { body = { -34, 4 }, leg = { 86, 16 }, armL = { 62, 14, 10 }, armR = { 50, -8, 14 }, head = { -30, 12, 8 }, under = 1.5 },
	troll = { body = { -12, 3 }, leg = { 84, 20 }, armL = { 42, 0, 6 }, armR = { 8, -20, 16 }, head = { -38, 10, 12 }, under = 1.25 },
	wolf = { body = { 0, 3 }, leg = { 82, 12 }, back = -78, head = { -20, 24, 6 }, under = 0.42 },
	boar = { body = { 0, 3 }, leg = { 80, 14 }, back = -76, head = { -10, 18, 5 }, under = 0.5 },
}
-- Когда поднимается каждая часть (доли пробуждения): сначала ноги с туловищем, потом руки, последней голова
local WINDOWS = {
	golem = { body = { 0, 0.6 }, arm = { 0.35, 0.82 }, head = { 0.6, 0.95 } },
	troll = { body = { 0, 0.7 }, arm = { 0.15, 0.8 }, head = { 0.45, 0.95 } },
	wolf = { body = { 0, 0.65 }, arm = { 0, 1 }, head = { 0.35, 0.95 } },
}
WINDOWS.boar = WINDOWS.wolf
SLEEP.ogre, WINDOWS.ogre = SLEEP.troll, WINDOWS.troll
TrialBosses.EYES_AT = 0.9 -- глаза голема загораются в этот момент пробуждения

local rad, sin, cos = math.rad, math.sin, math.cos
local function turn(x, y, z)
	return CFrame.Angles(rad(x), rad(y), rad(z))
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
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

-- Поза: { Body = место туловища от точки на полу под существом, [сустав] = поворот в суставе (как Motor6D.Transform) }.
-- rig: look, scale, height (высота центра туловища у стоящего). k: 0 спит, 1 стоит.
-- act: roar (доля рёва 0..1), step (сторона −1 или 1) и lift (0..1, высота ноги),
-- walk — фаза шага в радианах (π на шаг) и stride — размах шага 0..1.
-- Высота туловища считается от ног: ступни не проваливаются и не висят, как бы оно ни вставало.
function TrialBosses.pose(rig, k, act)
	if CLIPS[rig.look] then
		return { Body = CFrame.new(0, rig.height, 0) }
	end
	act = act or {}
	local look, s, sleep, windows = rig.look, rig.scale, SLEEP[rig.look], WINDOWS[rig.look]
	local giant = TrialBosses.isGiant(look)
	local function left(window) -- сколько осталось от сна
		return 1 - smooth((k - window[1]) / (window[2] - window[1]))
	end
	local b, a, h = left(windows.body), left(windows.arm), left(windows.head)
	local roar = act.roar and act.roar > 0 and act.roar < 1 and act.roar or nil
	local lean = roar and TrialBosses.roarLean(roar) or 0
	local open = roar and smooth(roar / 0.35) * (1 - smooth((roar - 0.75) / 0.25)) or 0 -- руки в стороны
	local pitch = sleep.body[1] * b + (giant and lean or 0)
	local hip = JOINTS[look][giant and "LegL" or "LegFL"][3] * s
	local len = rig.height + hip -- от бедра до подошвы
	local out = {}

	local leg, back = sleep.leg[1] * b, (sleep.back or 0) * b
	local function reach(angle)
		return len * cos(rad(angle)) + sleep.under * s * math.abs(sin(rad(angle)))
	end
	local y = math.max(reach(leg), giant and 0 or reach(back)) - hip * cos(rad(pitch))
	-- вставая, великан подаётся вперёд, на ступни
	local z = giant and len * sin(rad(leg)) * 0.55 - hip * sin(rad(pitch)) or 0
	local body = CFrame.new(0, y, z) * turn(pitch, 0, sleep.body[2] * b)

	if giant then
		for side, name in pairs({ [-1] = "L", [1] = "R" }) do
			local arm = sleep["arm" .. name]
			out["Arm" .. name] = turn(0, arm[2] * a, 0) * turn(arm[1] * a + 22 * open, 0, side * (arm[3] * a + 48 * open))
			out["Leg" .. name] = turn(-pitch, 0, 0) * turn(0, -side * sleep.leg[2] * b, 0) * turn(leg, 0, 0)
		end
		if act.lift and act.lift > 0 then -- топот: нога вверх, тело переваливается
			local name = act.step < 0 and "LegL" or "LegR"
			out[name] = CFrame.new(0, act.lift, -act.lift * 0.4) * out[name]
			body = CFrame.new(0, act.lift * 0.15, 0) * turn(0, 0, act.step * act.lift * 3) * body
		end
	else
		-- зверь при рёве встаёт на задние лапы и задирает морду
		local rear = math.max(0, lean) * 1.6
		if rear > 0 then
			local hinge = CFrame.new(0, 0, 1.2 * s)
			body = hinge * turn(rear, 0, 0) * hinge:Inverse() * body
		end
		for side, name in pairs({ [-1] = "L", [1] = "R" }) do
			out["LegF" .. name] = turn(0, -side * sleep.leg[2] * b, 0) * turn(leg + rear * 1.2, 0, 0)
			out["LegB" .. name] = turn(0, side * sleep.leg[2] * b, 0) * turn(back - rear, 0, 0)
		end
		if look == "wolf" then
			out.Tail = turn(-38 * b + rear, 30 * b, 0)
			out.EarL = turn(-25 * h, 0, 0)
			out.EarR = turn(-25 * h, 0, 0)
		end
	end
	local stride = act.walk and act.stride or 0
	if stride > 0 then -- походка: ноги навстречу друг другу, у великана ещё руки и перевалка
		local swing = sin(act.walk) * stride
		if giant then
			out.LegL, out.LegR = turn(26 * swing, 0, 0) * out.LegL, turn(-26 * swing, 0, 0) * out.LegR
			out.ArmL, out.ArmR = turn(-18 * swing, 0, 0) * out.ArmL, turn(18 * swing, 0, 0) * out.ArmR
			body = CFrame.new(0, 0.25 * s * math.abs(cos(act.walk)) * stride, 0) * turn(-4 * stride, 5 * swing, 3 * swing) * body
		else
			out.LegFL, out.LegBR = turn(34 * swing, 0, 0) * out.LegFL, turn(34 * swing, 0, 0) * out.LegBR
			out.LegFR, out.LegBL = turn(-34 * swing, 0, 0) * out.LegFR, turn(-34 * swing, 0, 0) * out.LegBL
			body = CFrame.new(0, 0.12 * s * math.abs(cos(act.walk)) * stride, 0) * body
		end
	end
	local head = sleep.head
	out.Head = turn(head[1] * h + (giant and lean * 0.7 or math.max(0, lean) * 2), head[2] * h, head[3] * h)
	out.Body = body
	return out
end

------------------------------------------------------------------
-- Поза на модели
------------------------------------------------------------------
-- Поворот костей подробной модели в покое, в осях туловища frame. nil — кости ещё не доехали с сервера.
-- names — какие кости нужны ({ [имя] = что угодно }), без него — кости суставов.
-- some — отдать и неполный набор: одна кость не приехала, а показывать босса уже пора
function TrialBosses.bones(hd, look, frame, names, some)
	names = names or JOINTS[look] or {}
	local list, n, need = {}, 0, 0
	for _ in pairs(names) do
		need += 1
	end
	for _, d in ipairs(hd:GetDescendants()) do
		if d:IsA("Bone") and names[d.Name] then
			local cf, host = d.CFrame, d.Parent
			while host:IsA("Bone") do
				cf = host.CFrame * cf
				host = host.Parent
			end
			local r = (frame:Inverse() * host.CFrame * cf).Rotation
			list[d.Name] = { d, r, r:Inverse() }
			n += 1
		end
	end
	return (some or n >= need) and list or nil
end

function TrialBosses.bend(bones, moves)
	for name, b in pairs(bones) do
		b[1].Transform = b[3] * moves[name] * b[2]
	end
end

-- Разбирает стоящую модель (Monsters ставит ей атрибуты Look, Scale, RootHeight и Top) на части.
-- Невидимый каркас под подробной моделью в список не попадает. nil — модель ещё не целая.
-- still: кости не нужны (сервер).
function TrialBosses.rig(model, still)
	local root, look = model:FindFirstChild("HumanoidRootPart"), model:GetAttribute("Look")
	if not root or not look then
		return nil
	end
	local height = model:GetAttribute("RootHeight") or 3
	local rig = {
		look = look,
		scale = model:GetAttribute("Scale") or 1,
		height = height,
		ground = root.CFrame * CFrame.new(0, -height, 0),
		top = height + (model:GetAttribute("Top") or 3),
		parts = {},
		rel = {}, -- [номер части] = место в осях туловища у стоящего
		joint = {}, -- [номер части] = за какой сустав держится
	}
	rig.joints = TrialBosses.joints(look, rig.scale)
	local toBody = root.CFrame:Inverse()
	local hd = model:FindFirstChild("HD")
	if hd and not still then
		rig.bones = TrialBosses.bones(hd, look, root.CFrame)
		if not rig.bones then
			return nil
		end
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p ~= root and p.Transparency < 1 then
			table.insert(rig.parts, p)
			table.insert(rig.rel, toBody * p.CFrame)
			table.insert(rig.joint, (p.Parent == model or p.Name == "Cane") and (rig.joints[p.Name] and p.Name or TrialBosses.ATTACH[p.Name]) or "Body")
		end
	end
	return rig
end

-- Закрытые веки спящего: у подробных моделей глаза нарисованы на текстуре открытыми. Есть только у спящих фигур и
-- у копии в показе, на EYES_AT пропадают. body — место туловища стоящего; name — имя модели (TrialBosses.model).
local rgb = Color3.fromRGB
local LIDS = { -- глаз: в сторону, вверх, вперёд; размер века; цвет
	Creep_Wolf = { 0.37, 0.77, -2.48, 0.40, rgb(74, 92, 122) },
	Creep_WolfLeader = { 0.37, 0.77, -2.48, 0.40, rgb(66, 58, 68) },
	Creep_Boar = { 0.33, 0.13, -2.36, 0.34, rgb(120, 70, 48) },
	Creep_Troll = { 0.46, 3.05, -1.66, 0.66, rgb(78, 140, 38) },
}
function TrialBosses.lids(model, name, body, scale)
	local d = LIDS[name]
	for _, side in ipairs(d and { -1, 1 } or {}) do
		local p = Instance.new("Part")
		p.Name = side < 0 and "LidL" or "LidR"
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * d[4] * scale
		p.CFrame = body * CFrame.new(side * d[1] * scale, d[2] * scale, d[3] * scale)
		p.Color, p.Material = d[5], Enum.Material.Fabric
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Parent = model
	end
end

-- Места частей в мире для позы, в порядке rig.parts. Кости подробной модели двигает TrialBosses.bend.
function TrialBosses.places(rig, moves)
	local body = rig.ground * moves.Body
	local at = { Body = body }
	local function frame(name)
		if not at[name] then
			local j = rig.joints[name]
			local pivot = CFrame.new(j.pivot)
			at[name] = frame(j.parent) * pivot * moves[name] * pivot:Inverse()
		end
		return at[name]
	end
	local list = table.create(#rig.parts)
	for i, rel in ipairs(rig.rel) do
		list[i] = frame(rig.joint[i]) * rel
	end
	return list
end

return TrialBosses
