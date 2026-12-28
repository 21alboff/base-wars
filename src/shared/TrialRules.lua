-- ModuleScript "TrialRules" -> ReplicatedStorage.Shared
-- Арена гладиаторов (этап В3): все числа и правила без графики и без Roblox.
-- Сервер (Server.Trials) и интерфейс (TrialUI) берут числа отсюда, тесты гоняют правила в обычном Luau (tests/trials.luau).
--
-- Как устроено:
--   * У игрока оружие Арены с уровнем 1–10. Какой уровень нужен залу, написано у зала (weapon): залов больше, чем уровней.
--   * Оружие растёт только от урона по манекену: сколько его нужно до следующего уровня, пишет полоска прокачки.
--     Уровни не продаются и за боссов не даются. В лавке огра есть лучшие манекены: их урон засчитывается ×2, ×4 и так далее.
--   * Вид оружия в руке игрок выбирает в оружейной из открытых (trials.look), на урон он не влияет.
--   * В каждом зале существа, их надо победить до ярости (энрейджа): когда время вышло, босс убивает одним ударом.
--     Если оружию не хватает больше двух уровней до нужного залу, оно бьёт вдвое слабее за каждый лишний: до ярости не успеть.
--   * Первая победа открывает облик бойца выбранной расы и даёт печати, повторная немного печатей, с пределом на день.
--   * Оружие работает только на Арене. В матчах все равны.
-- Данные игрока лежат в профиле (ProfileSchema): trials.

local TrialRules = {}

------------------------------------------------------------------
-- Оружие
------------------------------------------------------------------
-- need — сколько урона нанести манекену этим оружием, чтобы получить следующее (на простом манекене это 3, 8, 15 … 180 минут
-- ударов). shape и color (r, g, b) — простой вид, пока не приехала модель (Shared.ArenaWeapons)
TrialRules.Weapons = {
	{ name = "Дубовая палка", need = 5000, shape = "club", color = { 140, 104, 64 } },
	{ name = "Окованная дубина", need = 17000, shape = "club", color = { 110, 100, 92 } },
	{ name = "Железный тесак", need = 42000, shape = "blade", color = { 160, 165, 172 } },
	{ name = "Волчий клинок", need = 100000, shape = "blade", color = { 190, 205, 225 } },
	{ name = "Каменный молот", need = 200000, shape = "hammer", color = { 128, 122, 110 } },
	{ name = "Гроза троллей", need = 420000, shape = "blade", color = { 90, 170, 90 } },
	{ name = "Кабаний клык", need = 850000, shape = "blade", color = { 235, 225, 195 } },
	{ name = "Коготь вожака", need = 1600000, shape = "blade", color = { 200, 80, 60 } },
	{ name = "Сердце голема", need = 3000000, shape = "hammer", color = { 90, 200, 255 } },
	{ name = "Корона гор", shape = "blade", color = { 255, 205, 90 } },
}
TrialRules.MaxWeapon = #TrialRules.Weapons
TrialRules.BASE_DAMAGE = 10 -- урон обычного удара оружием 1 уровня
TrialRules.DAMAGE_GROWTH = 1.35 -- во столько раз сильнее каждый следующий уровень
-- Решение ilias 27.12.2026: босса на 2 уровня выше умелый игрок побеждает примерно в 3 боях из 10, и со своим боссом надо постараться.
-- Поэтому слабое оружие до двух уровней не штрафуем: трудно от урона босса (ArenaRules.hurt) и от времени. Дальше стена
TrialRules.UNDER_FREE = 2 -- столько недостающих уровней оружие бьёт в полную силу
TrialRules.UNDER_LEVEL = 0.5 -- доля урона за каждый следующий
TrialRules.SIDE_SHARE = 1 / 3 -- один взмах задел нескольких: первый получает всё, остальные эту долю

-- Прокачка: весь урон по манекену идёт в счёт, лучший манекен умножает его. За боссов оружие не растёт.
TrialRules.DummyMults = { 1, 2, 4, 6, 8, 10 } -- ступени манекена (trials.dummy — номер ступени)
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
-- might: во сколько раз удары существ зала сильнее их damage. might и work подобраны пробными боями (ArenaRules.blow).
-- weapon: оружие какого уровня нужно (TrialRules.hallWeapon).
-- soon: босса ещё делают, арка занимает своё место, но закрыта и в очереди пропускается. Босс готов — убрать пометку.
-- skin: облик, который открывает первая победа: класс бойца и вариант; id в профиле "<раса>.<класс>.<вариант>".
-- seals: печати за первую победу; repeatSeals — за повторную.
-- spread: на сколько секунд разведены удары стаи по одному герою; без него каждый бьёт сам по себе.
-- tip: подсказка на экране в начале боя. fell и slow — совет после поражения: герой погиб или вышло время.
TrialRules.Levels = {
	{
		name = "Серый волк", weapon = 1, time = 45, work = 0.65, seals = 10, repeatSeals = 2,
		pack = { { "Wolf", 0, 6 } },
		skin = { class = "Spear", variant = "wolfhide", name = "Волчья шкура" },
		tip = "Не бегайте кругами: волк догонит. Уходите в сторону при замахе, затем сразу бейте.",
		fell = "Волк замахнулся? Отойдите вбок, затем бейте.",
		slow = "Бейте волка, пока он стоит после укуса.",
	},
	{
		name = "Могильщик", weapon = 2, time = 55, might = 1.35, work = 1.2, seals = 15, repeatSeals = 3, boss = true,
		pack = { { "Gravedigger", 0, 8 } },
		skin = { class = "Cavalry", variant = "graveyard", name = "Ночной дозор" },
		tip = "Красная метка идёт за вами. Вспыхнула: сразу шаг вбок или прочь из круга. После удара бейте.",
		fell = "Метка вспыхнула? Сразу шаг вбок или прочь из круга.",
		slow = "Бейте могильщика, пока он поднимает лопату с песка.",
	},
	{
		-- решение ilias 28.12.2026: труппа вместо пары волков
		name = "Горелый шатёр", weapon = 3, time = 70, might = 1.05, work = 1.3, seals = 20, repeatSeals = 4, boss = true,
		pack = { { "Fakir", 0, 9 }, { "Juggler", -7, 12 }, { "Drummer", 7, 11 } },
		skin = { class = "Archer", variant = "circus", name = "Бродячий артист" },
		tip = "Барабан ускоряет всю труппу: бейте барабанщика первым. Бомбу можно отбить ударом, обруч перепрыгнуть.",
		fell = "Метка вспыхнула? Сразу уходите из неё. Обруч перепрыгивайте.",
		slow = "Сначала барабанщик. Отбитая в артиста бомба оглушает его.",
	},
	-- Прежний босс арки III (до 25.12.2026, решение ilias: могильщик вместо кабана). Вернуть его: поставить эту запись третьей,
	-- волкам вернуть weapon = 2, time = 50, work = 1.15, seals = 15, repeatSeals = 3 и место после волка
	-- { name = "Кабан", weapon = 3, time = 55, work = 1.2, seals = 20, repeatSeals = 4, pack = { { "Boar", 0, 8 } },
	--   skin = { class = "Cavalry", variant = "tusk", name = "Кабаний клык" },
	--   tip = "Красная полоса на полу: кабан побежит по ней. Шаг в сторону, и он оглушён. Бейте тогда.",
	--   fell = "Отойдите вбок за край красной полосы.", slow = "Бейте кабана сразу после его промаха." },
	{
		-- решение ilias 28.12.2026: йети вместо вожака со стаей
		name = "Йети-рыбак", weapon = 4, time = 65, might = 0.85, work = 1.1, seals = 25, repeatSeals = 5, boss = true,
		pack = { { "Yeti", 0, 8 } },
		skin = { class = "Spear", variant = "frost", name = "Ледяной рыбак" },
		tip = "От крюка шаг вбок, от тени подо льдом прочь из круга. Рыбой бьёт дважды. Трещины перепрыгивайте: вода замедляет.",
		fell = "Оплеух две, не возвращайтесь сразу. Трещины перепрыгивайте: вода вяжет.",
		slow = "Бейте йети, пока он сматывает леску и поднимает рыбу.",
	},
	{
		name = "Каменный голем", weapon = 5, time = 70, might = 1.2, work = 1.65, seals = 35, repeatSeals = 6,
		pack = { { "Golem", 0, 8 } },
		skin = { class = "Siege", variant = "stone", name = "Каменный" },
		tip = "Красный круг: голем бьёт о землю. Выйдите из круга, потом бейте: после удара он получает двойной урон.",
		fell = "Выйдите за край красного круга.",
		slow = "Бейте голема сразу после удара о землю.",
	},
	{
		name = "Стив", weapon = 6, time = 80, might = 0.8, work = 0.84, seals = 45, repeatSeals = 7, boss = true,
		pack = { { "Troll", 0, 8 } },
		skin = { class = "Cavalry", variant = "troll", name = "Гроза мостов" },
		tip = "Стив вспыхнул: сразу отбегайте. Поймал — жмите часто, чтобы вырваться. Бросил трость — самое время бить.",
		fell = "Выходите из красного круга, в захвате жмите часто.",
		slow = "Бейте Стива без долгих пауз.",
	},
	{
		name = "Паровой громила", weapon = 6, time = 85, might = 1.5, work = 1.2, seals = 50, repeatSeals = 8, boss = true,
		pack = { { "Robot", 0, 8 } },
		skin = { class = "Siege", variant = "copper", name = "Медный котёл" },
		tip = "Глаза сузились: сейчас ударит. От пилы и пара уходите за спину, волну молота перепрыгивайте. Перегрелся: бейте!",
		fell = "Волну от молота перепрыгните, от пилы и пара уходите за спину.",
		slow = "После трёх ударов робот перегревается: бейте его тогда.",
	},
	{
		name = "Минотавр", weapon = 7, time = 90, might = 0.97, work = 1.03, seals = 55, repeatSeals = 9, boss = true,
		pack = { { "Minotaur", 0, 8 } },
		skin = { class = "Archer", variant = "labyrinth", name = "Страж лабиринта" },
		tip = "Уйдите с красной полосы: рог застрянет в стене, тогда бейте. От взмаха за спину, трещины обходите.",
		fell = "От тарана шаг вбок, от взмаха за спину, между трещинами безопасно.",
		slow = "Бейте минотавра, пока рог застрял в стене.",
	},
	{
		-- решение ilias 27.12.2026: павший рыцарь света между минотавром и городом. Босса делает тред «Сделать босса «Паладин тьмы»»
		name = "Паладин тьмы", weapon = 7, time = 95, might = 0.85, work = 1, seals = 58, repeatSeals = 10, boss = true,
		pack = { { "Paladin", 0, 8 } },
		skin = { class = "Spear", variant = "fallen", name = "Павший рыцарь" },
		tip = "Стемнело: бегите в круг света. Паладин молится: бейте без остановки. Не сбили молитву: отбегайте от него.",
		fell = "От взмахов назад, от молота вбок, в затмение бегите в круг света.",
		slow = "Бейте, пока молот летит и пока паладин молится.",
	},
	{
		name = "Ходячий город", weapon = 7, time = 120, might = 1.2, work = 1.05, seals = 60, repeatSeals = 11, boss = true,
		pack = { { "City", 0, 8 } },
		skin = { class = "Cavalry", variant = "city", name = "Дозор города" },
		tip = "Город взлетел: бить его бесполезно, уходите из красных кругов, туда падают ракеты. Бейте, когда он опустится.",
		fell = "Пока город в воздухе, выходите из каждого красного круга.",
		slow = "Бейте город сразу, как он опустится.",
	},
	{
		name = "Два секача", weapon = 7, time = 85, might = 1.85, work = 1.26, seals = 65, repeatSeals = 12,
		pack = { { "Boar", -7, 8 }, { "Boar", 7, 8 } },
		skin = { class = "Archer", variant = "tusk", name = "Кабаний клык" },
		tip = "Кабаны бегут вместе или друг за другом. Уйдите с обеих красных полос и бейте того, кто оглушён.",
		fell = "Отойдите в сторону от обеих красных полос.",
		slow = "Бейте кабана, который только что промахнулся.",
	},
	{
		name = "Совет вожаков", weapon = 8, spread = 0.5, time = 90, might = 1.5, work = 1.42, seals = 72, repeatSeals = 13,
		pack = { { "WolfLeader", -5, 8 }, { "WolfLeader", 5, 8 }, { "Wolf", -9, 4 }, { "Wolf", 9, 4 } },
		skin = { class = "Cavalry", variant = "packleader", name = "Вожак стаи" },
		tip = "Держите всю стаю с одной стороны и сначала уберите вожаков.",
		fell = "Держите всю стаю перед собой.",
		slow = "Сначала победите обоих крупных вожаков.",
	},
	{
		name = "Голем и его стая", weapon = 9, spread = 0.5, time = 95, might = 1.1, work = 1.56, seals = 85, repeatSeals = 14,
		pack = { { "Golem", 0, 10 }, { "Wolf", -8, 4 }, { "Wolf", 8, 4 } },
		skin = { class = "Spear", variant = "stone", name = "Каменный" },
		tip = "Сначала волки, потом голем. После удара о землю он открыт.",
		fell = "При красном круге отойдите подальше от голема.",
		slow = "Бейте голема сразу после удара о землю.",
	},
	{
		name = "Король троллей", weapon = 10, time = 100, might = 0.85, work = 0.8, seals = 100, repeatSeals = 15, boss = true,
		pack = { { "TrollKing", 0, 8 }, { "Boar", 0, 14 } },
		skin = { class = "Siege", variant = "troll", name = "Гроза мостов" },
		tip = "Увидели полосу, бегите вбок сразу. При широком замахе уходите королю за спину.",
		fell = "Увидели полосу, бегите вбок. При широком замахе уходите королю за спину.",
		slow = "Бейте короля без долгих пауз.",
	},
}

-- Числа существ Арены. hp здесь это доля в здоровье зала, а не само здоровье (TrialRules.packHp).
-- Это копии существ лагерей (Config.Creeps), но со своими числами:
-- переделка лагерей их не меняет. behavior: melee — укус/удар с замахом, charge — разбег по полосе,
-- slam — удар о землю по кругу, после него существо открыто. sweep — каждый sweepEvery-й удар по дуге.
TrialRules.Monsters = {
	Wolf = { name = "Волк", look = "wolf", hp = 130, damage = 9, cooldown = 1.8, windup = 0.55, range = 5, speed = 17,
		weight = 0, scale = 1.2, behavior = "melee", knock = "weak" },
	WolfLeader = { name = "Вожак", look = "wolf", leader = true, hp = 280, damage = 11, cooldown = 1.8, windup = 0.55,
		range = 5.5, speed = 17, weight = 0.2, scale = 1.45, behavior = "melee", knock = "medium", howlMult = 1.4 },
	Boar = { name = "Кабан", look = "boar", hp = 320, damage = 22, cooldown = 3.2, windup = 1.0, range = 18, speed = 13,
		weight = 0.3, scale = 1.35, behavior = "charge", dashSpeed = 55, dashTime = 0.5, stun = 2.0, knock = "strong",
		stunnedMult = 1.5 },
	Golem = { name = "Каменный голем", look = "golem", hp = 950, damage = 34, cooldown = 4.0, windup = 1.1, range = 8,
		speed = 9, weight = 0.9, scale = 1, behavior = "slam", radius = 10, exposed = 2.2, exposedMult = 2,
		knock = "medium" },
	-- огр-щёголь (решение ilias 25.12.2026): приёмы и их урон в долях damage — Shared/OgreRules
	Troll = { name = "Стив", look = "ogre", hp = 1500, damage = 16, cooldown = 2.2, windup = 1, range = 7,
		speed = 13, weight = 0.7, scale = 1, behavior = "melee", knock = "medium", regen = 0.03, regenDelay = 3 },
	-- могильщик, робот и минотавр дерутся по-своему: Server.Trials.Gravedigger (зоны в GravediggerRules), Server.Trials.Robot (числа зон в RobotRules) и Server.Trials.Minotaur (MinotaurRules)
	Gravedigger = { name = "Могильщик", look = "gravedigger", hp = 330, damage = 15, cooldown = 1.1, speed = 9.5, weight = 0.8,
		scale = 1, behavior = "gravedigger", knock = "medium", slapMult = 1.3, throwMult = 0.6, pitMult = 0.5,
		windups = { slap = 1.1, throw = 1.35, pit = 1.4 } },
	Bones = { name = "Скелет", look = "bones", hp = 20, damage = 6, cooldown = 1.6, windup = 1.15, range = 4.5, speed = 12,
		weight = 0, scale = 1, behavior = "bones", knock = "weak" },
	-- Server.Trials.Yeti, зоны в YetiRules
	Yeti = { name = "Йети-рыбак", look = "yeti", hp = 700, damage = 16, cooldown = 0.9, speed = 10, weight = 0.85,
		scale = 1, behavior = "yeti", knock = "medium", hookMult = 0.9, slapMult = 0.75, biteMult = 1.4, waterMult = 0.4,
		windups = { hook = 1.7, slap = 1.4, bite = 2.33, ["break"] = 1.6 } },
	Robot = { name = "Паровой громила", look = "robot", hp = 1700, damage = 26, cooldown = 1.5, speed = 9, weight = 0.9,
		scale = 1, behavior = "robot", knock = "medium", stunnedMult = 1.4, slamMult = 1.2, waveMult = 0.7, jetMult = 0.85, splashMult = 0.7, poolMult = 0.2,
		windups = { saw = 1.5, steam = 1.65, hammer = 1.3, ladle = 1.13 } },
	Minotaur = { name = "Минотавр", look = "minotaur", hp = 1800, damage = 28, cooldown = 1.6, speed = 12, weight = 0.9, scale = 1,
		behavior = "minotaur", knock = "strong", dashSpeed = 46, chargeMult = 1.25, slamMult = 1.1,
		windups = { charge = 1.5, sweep = 1.5, slam = 1.33 } },
	-- труппа: Server.Trials.Circus, числа зон в CircusRules
	Fakir = { name = "Факир", look = "fakir", hp = 300, damage = 18, cooldown = 1.5, speed = 9, weight = 0.8, scale = 1,
		behavior = "fakir", knock = "medium", ringMult = 1.15, stunnedMult = 1.4, windups = { stream = 1.62, ring = 1.72 } },
	Juggler = { name = "Жонглёр", look = "juggler", hp = 140, damage = 17, cooldown = 2.6, speed = 13, weight = 0.4, scale = 1,
		behavior = "juggler", knock = "medium", stunnedMult = 1.4, windups = { bomb = 1.06 } },
	Drummer = { name = "Барабанщик", look = "drummer", hp = 130, damage = 14, cooldown = 1, speed = 11, weight = 0.4, scale = 1,
		behavior = "drummer", knock = "medium", stunnedMult = 1.4, windups = { hoop = 1.2 } },
	-- Server.Trials.Paladin, числа зон и времена приёмов в PaladinRules
	Paladin = { name = "Паладин тьмы", look = "paladin", hp = 1850, damage = 28, cooldown = 1.1, speed = 10, weight = 0.9, scale = 1,
		behavior = "paladin", knock = "medium", stunnedMult = 1.5, slamMult = 1.2, throwMult = 0.9, eclipseMult = 1.25, rayMult = 0.6, burstMult = 1.1 },
	-- Server.Trials.City, числа зон в CityRules
	City = { name = "Ходячий город", look = "city", hp = 1900, damage = 28, cooldown = 1.4, speed = 8, weight = 0.95, scale = 1,
		behavior = "city", knock = "medium", stunnedMult = 1.5, punchMult = 1.2, waveMult = 0.7, beamMult = 0.9, rocketMult = 0.75, landMult = 1.2,
		windups = { punch = 1.35, stomp = 1.4, beam = 1.65 } },
	TrollKing = { name = "Король троллей", look = "troll", hp = 2000, damage = 20, cooldown = 2.1, windup = 0.9, range = 7, -- при 0,7 с от удара не уйти: 34 поражения из 39 (отчёт dot 319)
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

-- Где герой окажется через t секунд, если побежит так же. bx, bz — босс, hx, hz — герой, vx, vz — его скорость.
-- Считаем вокруг босса: кто кружит, того упреждение по прямой не догоняло
function TrialRules.ahead(bx, bz, hx, hz, vx, vz, t)
	local dx, dz = hx - bx, hz - bz
	local r = math.sqrt(dx * dx + dz * dz)
	if r < 1 then
		return hx + vx * t, hz + vz * t
	end
	dx, dz = dx / r, dz / r
	local away, side = vx * dx + vz * dz, vz * dx - vx * dz
	local a = math.clamp(side * t / math.max(r, 4), -2.2, 2.2)
	local far = math.max(1, r + away * t)
	local c, s = math.cos(a), math.sin(a)
	return bx + (dx * c - dz * s) * far, bz + (dz * c + dx * s) * far
end

-- На сколько секунд сервер видит героя позади того, что у игрока на экране: пинг и сглаживание чужого движения (замер в Studio
-- 28.12: игрок уже вышел из метки, а сервер засчитывал удар)
function TrialRules.lag(ping)
	return math.clamp((ping or 0) + 0.15, 0.15, 0.35)
end

-- Оружие какого уровня нужно залу
function TrialRules.hallWeapon(hall)
	return TrialRules.Levels[hall].weapon
end

-- Доля урона в зале hall оружием уровня level: ниже нужного бьёт слабее
function TrialRules.levelShare(level, hall)
	local gap = math.max(0, TrialRules.hallWeapon(hall) - weaponLevel(level))
	return TrialRules.UNDER_LEVEL ^ math.max(0, gap - TrialRules.UNDER_FREE)
end

-- Здоровье всех существ зала вместе. Рассчитано так, чтобы с нужным залу оружием хватило попадать 40% времени
-- (work = 1). Серия из трёх ударов: 3,5 удара за 1,35 с.
local SERIES_DPS = 3.5 / 1.35
TrialRules.UPTIME = 0.4
function TrialRules.hallHp(hall)
	local def = TrialRules.Levels[hall]
	return math.floor(SERIES_DPS * TrialRules.weaponDamage(def.weapon) * TrialRules.UPTIME * def.time * def.work + 0.5)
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

-- Сколько урона нанести манекену до следующего уровня оружия (nil на последнем уровне)
function TrialRules.weaponNeed(level)
	return TrialRules.Weapons[weaponLevel(level)].need
end

-- Каким оружие выглядит в руке: выбранный в оружейной вид или, если игрок не выбирал, вид своего уровня
function TrialRules.weaponLook(trials)
	local look = trials.look
	return look and look >= 1 and look <= trials.weapon and look or trials.weapon
end

-- Выбрать вид: номер открытого оружия; 0 — всегда самое новое. Возвращает true, если вид теперь такой.
function TrialRules.setLook(trials, look)
	if type(look) ~= "number" or look % 1 ~= 0 or look < 0 or look > trials.weapon then
		return false
	end
	trials.look = look
	return true
end

-- Доля пути до следующего уровня, 0..1
function TrialRules.progress(trials)
	local need = TrialRules.weaponNeed(trials.weapon)
	return need and math.clamp(trials.weaponWork / need, 0, 1) or 0
end

function TrialRules.dummyMult(trials)
	return TrialRules.DummyMults[math.clamp(trials.dummy, 1, #TrialRules.DummyMults)]
end

-- Засчитать урон в прокачку оружия. Возвращает, на сколько уровней оно выросло.
function TrialRules.addXp(trials, xp)
	if type(xp) ~= "number" or not (xp > 0) or xp == math.huge then
		return 0
	end
	trials.weaponWork += xp
	local ups = 0
	while true do
		local need = TrialRules.weaponNeed(trials.weapon)
		if not need then
			trials.weaponWork = 0
			break
		end
		if trials.weaponWork < need then
			break
		end
		trials.weaponWork -= need
		trials.weapon += 1
		ups += 1
	end
	return ups
end

-- Счётчик дня: печати за повторы. Только вперёд, как в ProfileSchema.rollRewards.
local function rollDay(trials, now)
	local day = math.floor(now / 86400)
	if day > trials.day then
		trials.day = day
		trials.daySeals = 0
	end
end

-- Удар по манекену: damage — его урон, now — os.time(). Точильный камень из запаса начинает действовать с первого удара.
-- Возвращает { ups, stone = только что включился камень, counted = сколько урона засчитано }.
function TrialRules.hitDummy(trials, damage, now)
	local out = { ups = 0, counted = damage }
	if not TrialRules.weaponNeed(trials.weapon) then
		return out -- дальше качать нечего, камень не тратим
	end
	if trials.stoneUntil <= now and trials.stones > 0 then
		trials.stones -= 1
		trials.stoneUntil = now + TrialRules.STONE_SECONDS
		out.stone = true
	end
	out.counted = damage * TrialRules.dummyMult(trials) * (trials.stoneUntil > now and 2 or 1)
	out.ups = TrialRules.addXp(trials, out.counted)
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

-- Какой зал открывается после этого: ещё не готовые пропускаются. nil — дальше залов нет
function TrialRules.nextHall(level)
	repeat
		level += 1
	until not TrialRules.Levels[level] or not TrialRules.Levels[level].soon
	return TrialRules.Levels[level] and level or nil
end

-- После победы в каком зале открывается этот
function TrialRules.prevHall(level)
	repeat
		level -= 1
	until not TrialRules.Levels[level] or not TrialRules.Levels[level].soon
	return math.max(level, 1)
end

-- Самая дальняя открытая арка. Если на её месте босса ещё делают, открыта следующая: повреждённый профиль мог остановиться
-- на закрытой арке, и дальше его никто не пускал (отчёт dot 408)
function TrialRules.reached(trials)
	local reached = trials.reached or 1
	local def = TrialRules.Levels[reached]
	return def and def.soon and TrialRules.nextHall(reached) or reached
end

-- Можно ли начать уровень: открыт ли он
function TrialRules.canStart(trials, level)
	return TrialRules.Levels[level] ~= nil and not TrialRules.Levels[level].soon and level >= 1 and level <= TrialRules.reached(trials)
end

-- Насколько зал труден для этого оружия: "ok" | "hard" (на уровень ниже) | "veryHard"
function TrialRules.difficulty(trials, hall)
	local gap = TrialRules.hallWeapon(hall) - trials.weapon
	if gap <= 0 then
		return "ok"
	end
	return gap == 1 and "hard" or "veryHard"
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
--   (если уже был), record = новый рекорд, opened = номер открывшегося зала или nil }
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
	local reached = TrialRules.reached(trials)
	local next = TrialRules.nextHall(level)
	if level >= reached and next then
		trials.reached = next
		result.opened = next
	end
	local skin = TrialRules.skinId(level, raceId)
	if skin and unlocks and not unlocks[skin] then
		unlocks[skin] = true
		result.skin = skin
		result.skinName = def.skin.name
	end
	return result
end

return TrialRules
