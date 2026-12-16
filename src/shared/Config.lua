-- ModuleScript "Config" -> ReplicatedStorage.Shared (синхронизируется Rojo)
-- Все числа стартовые, их нужно крутить по итогам тестов.
-- Расстояния в стадах Roblox. Персонаж игрока ростом около 5 стадов.

local Config = {}

-- Матч
Config.MaxTurns = 7
Config.PrepTime = 90 -- секунд на размышление и сбор армии
Config.VictoryPause = 3.5 -- секунд после решающего удара: победители празднуют на поле, потом оно пустеет
Config.BattleTime = 120 -- максимум секунд на столкновение + штурм
Config.ArmySlots = 8
-- Графика. Если на слабом компьютере мало кадров, первым делом уменьшайте NatureDensity (например, до 0.6).
Config.Graphics = {
	NatureDensity = 1.0, -- множитель числа деревьев, кустов, камней, травы и цветов
	ShadowMinSize = 3.0, -- детали мира мельче этого размера не отбрасывают тень
	AnimDistance = 240, -- дальше этого расстояния от камеры юниты не анимируются
	MaxFxParts = 180, -- сколько деталей эффектов (обломки, искры, пыль) живёт одновременно
	CameraShake = 1.0, -- сила тряски камеры при обвале башни; 0 выключает
	HDModels = true, -- false: всегда старые модели из деталей, даже если в ServerStorage.HDModels есть HD-модели
	Ambience = { Enabled = true, Flocks = 3, BirdsPerFlock = 5, Leaves = 14 }, -- птицы, листья и вращение мельниц (рисует клиент)
	-- Дальние бойцы: вместо полной модели клиент рисует простую фигурку из двух деталей цвета команды и не считает позу.
	-- Полной моделью рисуются не больше DetailUnits ближайших бойцов в пределах DetailDistance.
	DetailUnits = 48,
	DetailDistance = 200,
	TeamColors = { { 44, 86, 178 }, { 176, 44, 40 } }, -- цвет фигурок дальних бойцов (как Kit.Team)
	-- Режим «Лёгкая графика» для слабых телефонов. Включается сам на телефоне и планшете, игрок
	-- переключает его кнопкой «Графика» у правого края экрана или клавишей L. Значения ниже заменяют обычные.
	Lite = {
		AutoOnTouch = true, -- включать сам на устройствах с сенсорным экраном без клавиатуры
		DetailUnits = 16, -- телефон уверенно держит 16–20 видимых HD-бойцов, дальше простые фигурки
		DetailDistance = 110,
		AnimDistance = 110,
		BoneDistance = 60,
		BoneHalfRateDistance = 30,
		MaxFxParts = 60,
		Shadows = false, -- тени выключаются только у этого игрока
		HideSmallNature = 1.6, -- травинки, цветы и камыш мельче этого (стады) не рисуются
		Leaves = false, -- падающие листья
		Lights = false, -- свет, огонь, дым и частицы построек и природы (у этого игрока)
		PostEffects = false, -- послесвечение, лучи солнца, облака
	},
}

-- Звуки боя, их играет BattleFX. У каждого звука список вариантов: клиент берёт первый, который загрузился.
-- Первым стоит бесплатный ассет из Creator Store (подбор dots/reports/07-sounds-music.md), за ним встроенные
-- файлы клиента Roblox на случай, если ассет недоступен. Пустой список выключает звук.
-- Музыка, шаги, башни, ворота, залп, интерфейс и победа/поражение — в Shared.SoundBank (скрипт Audio).
Config.Sounds = {
	Enabled = true,
	Volume = 0.5,
	Melee = { "rbxassetid://9119072660", "rbxasset://sounds/swordslash.wav", "rbxasset://sounds/swordslash.mp3" },
	Charge = { "rbxassetid://9120918694", "rbxasset://sounds/swordlunge.wav", "rbxasset://sounds/swordlunge.mp3" },
	Bow = { "rbxassetid://9113166206", "rbxasset://sounds/Rubber band sling shot.wav", "rbxasset://sounds/Rubber band sling shot.mp3", "rbxasset://sounds/snap.mp3" },
	Catapult = { "rbxassetid://9126229280", "rbxasset://sounds/Rocket shot.wav", "rbxasset://sounds/swoosh.wav", "rbxasset://sounds/swoosh.mp3" },
	Impact = { "rbxasset://sounds/collide.wav", "rbxasset://sounds/collide.mp3" },
	Collapse = { "rbxassetid://9125869108", "rbxasset://sounds/impact_explosion_03.mp3", "rbxasset://sounds/collide.wav", "rbxasset://sounds/collide.mp3" },
	Gate = { "rbxasset://sounds/impact_explosion_03.mp3", "rbxasset://sounds/collide.wav", "rbxasset://sounds/collide.mp3" },
	Death = { "rbxasset://sounds/splat.wav", "rbxasset://sounds/splat.mp3" },
	Victory = {}, -- победу и поражение играет скрипт Audio (Shared.SoundBank), один раз за матч
}

Config.LaneSlots = 4 -- не больше стольких юнитов на одну линию: всю армию в одни ворота не бросить
Config.CarryMax = 3 -- сколько непотраченного золота переносится

-- Камбэк
Config.LostClashBonus = 3 -- тому, кто проиграл больше линий за ход
Config.LostBuildingBonus = 2
Config.LastStandThreshold = 0.5 -- доля прочности Цитадели
Config.LastStandDamage = 150
Config.LastStandRadius = 50

-- Бой
Config.CounterMult = 1.5 -- бонус урона по классу, против которого юнит силён
Config.SiegeVulnerability = 1.3 -- осадные получают больше урона от юнитов
Config.MilitiaAggro = 40 -- ополченцы стоят во дворе, пока враг не подойдёт ближе
Config.RankScale = 0.1 -- насколько юнит крупнее с каждым рангом
Config.SeparationSpeed = 5 -- с какой скоростью (шипов в секунду) свои юниты расходятся, если встали друг в друга
-- Тактика юнитов в бою (меняет исход боёв, проверено tests/matchup.luau)
Config.Tactics = {
	Enabled = true,
	SpearHold = 16, -- копейщики стоят стеной и ждут чужой ближний бой, пока тот не подойдёт ближе
	KiteDist = 4.5, -- стрелок или осадная машина пятится, если враг ближнего боя подошёл на столько
	KiteSpeed = 0.6, -- доля скорости при отходе
	KiteBudget = 8, -- сколько шипов за бой юнит может отступить (дальше спина упрётся в своих)
	SiegeBehind = 8, -- осадная машина не обгоняет свою пехоту на линии: держится на столько позади
}

function Config.Budget(turn)
	return 6 + 2 * (turn - 1)
end

Config.ClassOrder = { "Spear", "Cavalry", "Archer", "Siege" }

Config.Classes = {
	Spear = {
		name = "Копейщики", short = "Коп",
		hp = 110, dmg = 10, range = 4, speed = 14, cooldown = 1.0,
		strongVs = "Cavalry", buildingMult = 1,
		size = { 2.6, 5, 2.6 }, color = { 90, 140, 255 },
	},
	Cavalry = {
		name = "Всадники", short = "Всад",
		hp = 100, dmg = 12, range = 4, speed = 24, cooldown = 1.0,
		strongVs = "Archer", buildingMult = 1,
		size = { 3, 6.5, 6 }, color = { 255, 190, 60 },
	},
	Archer = {
		name = "Стрелки", short = "Стрел",
		hp = 65, dmg = 9, range = 30, speed = 14, cooldown = 1.0,
		strongVs = "Spear", buildingMult = 0.7,
		size = { 2.4, 5, 2.4 }, color = { 90, 220, 110 },
	},
	Siege = {
		name = "Осадные", short = "Осад",
		hp = 90, dmg = 7, range = 26, speed = 10, cooldown = 1.5,
		strongVs = nil, buildingMult = 3,
		size = { 5, 5, 7 }, color = { 170, 110, 70 },
	},
}

Config.Ranks = {
	{ name = "Рекрут", roman = "I", unlockTurn = 1, cost = 1, mult = 1 },
	{ name = "Ветеран", roman = "II", unlockTurn = 3, cost = 2, mult = 2.2 },
	{ name = "Элита", roman = "III", unlockTurn = 5, cost = 4, mult = 5 },
	{ name = "Легенда", roman = "IV", unlockTurn = 6, cost = 7, mult = 10, maxPerArmy = 1 },
}

-- На каждой линии две преграды. Сначала пара внешних башен у моста, по обе стороны дороги.
-- Затем пара привратных башен, встроенных в стену замка по бокам ворот линии.
-- Когда пали все четыре, ворота этой линии открываются и путь к казарме и Цитадели свободен.
Config.Buildings = {
	Tower = { name = "Башня", hp = 330, dmg = 25, range = 36, cooldown = 1.2, layer = 1, size = { 10, 26, 10 } },
	GateTower = { name = "Башня ворот", hp = 330, dmg = 25, range = 36, cooldown = 1.2, layer = 1, size = { 10, 26, 10 } },
	Barracks = { name = "Казарма", hp = 500, layer = 2, militia = 2, size = { 24, 20, 24 } }, -- большая, с комнатой внутри
	Citadel = { name = "Цитадель", hp = 1500, dmg = 30, range = 40, cooldown = 1.5, layer = 3, size = { 28, 48, 28 } },
}

-- Линии: 1 верх, 2 центр, 3 низ
Config.LaneNames = { "Верх", "Центр", "Низ" }
Config.LaneShort = { "В", "Ц", "Н" }

-- География карты. Синяя база слева (X < 0), красная справа.
Config.Map = {
	HalfX = 324, -- половина длины игрового поля
	HalfZ = 170, -- половина ширины игрового поля
	LaneOffset = { -130, 0, 130 }, -- Z каждой линии в середине карты
	FlatHalf = 80, -- до этого |X| линии идут прямо
	LaneTurnX = 80, -- отсюда боковые линии идут к своим воротам по диагонали, всё круче к замку
	RoadWidth = 11,

	-- Внешние башни линии стоят парой недалеко от моста, по обе стороны дороги
	OuterTowerX = 86,
	InnerTowerX = 86,
	PlateauX = 150, -- отсюда и до замка земля ровная
	-- Привратные башни: на столько вынесены из стены наружу и на столько отстоят от середины ворот
	GateTowerOut = 5,
	GateTowerSide = 11.5,
	TowerSide = 12, -- башни стоят сбоку от дороги на таком расстоянии

	-- Замок в форме соты: правильный шестиугольник, плоская грань смотрит на врага.
	-- Ворота стоят посередине трёх передних граней, по одним на линию.
	CastleX = 252, -- центр замка, здесь же стоит Цитадель
	CastleApothem = 66, -- от центра до середины грани
	WallX = 186, -- передняя грань (CastleX - CastleApothem)
	WallHeight = 16,
	GateWidth = 12,
	CitadelX = 252,
	BarracksX = 296, -- в тылу двора, за Цитаделью (позади неё лестница с крыши, x около 268)
	BarracksZ = 0,
	MilitiaX = 206,
	-- Площадки под будущие здания во дворе: { вдоль ширины замка, вглубь от Цитадели (минус = к воротам) }
	BuildPlots = { { -52, 8 }, { 52, 8 }, { -31, 44 }, { 31, 44 } }, -- задние на 2 дальше от казармы: перед дверью дома нужен проход
	BuildPlotSize = { 22, 20 },

	SpawnFrontX = 66, -- ближний бой строится здесь
	SpawnBackX = 76, -- стрелки и осадные чуть позади
	Sight = 50, -- с этой дистанции юнит идёт прямо на цель, а не по дороге
	Aggro = 28, -- враг с чужой линии ближе этого тоже становится целью

	-- Рельеф
	BaseHeight = 10, -- плато, на котором стоят замки
	HillHeight = 30, -- высота холмов между линиями
	BorderHeight = 62, -- горы по краю карты
	WaterLevel = -1.6,
	RiverHalf = 11, -- половина ширины русла
	RiverDepth = 7,
	TerrainMargin = 56, -- насколько рельеф выходит за игровое поле
}

-- Герой игрока: живой бой мечом (удары, тычок с отбрасыванием, кувырок, блок).
-- Числа стартовые, крутить по ощущению в Studio. Расстояния в стадах, время в секундах.
Config.Hero = {
	hp = 120, -- здоровье на 1 уровне
	swordDamage = 12, -- урон обычного удара на 1 уровне
	reach = 7, -- насколько далеко достаёт меч
	width = 6, -- ширина полосы удара
	light = {
		time = 0.45, -- один удар серии
		hitDelay = 0.12, -- от нажатия до попадания
		comboWindow = 0.9, -- столько можно ждать между ударами, чтобы серия продолжилась
		mults = { 1, 1, 1.5 }, -- урон 1, 2 и 3 удара серии
		knocks = { "weak", "weak", "medium" }, -- сила тычка 1, 2 и 3 удара
	},
	heavy = { charge = 0.6, time = 0.9, mult = 2.2, knock = "strong", chargeSpeed = 0.5 },
	fallBonus = 0.5, -- удар в падении после прыжка: +50% урона
	sprintAfter = 1.0, -- столько секунд бега, и удар считается ударом с разбега
	sprintKnockBonus = 0.5, -- удар с разбега толкает на 50% сильнее
	dodge = { time = 0.35, speed = 45, cooldown = 1.5, invuln = 0.25 },
	block = { reduce = 0.6, knockReduce = 0.7, speedMult = 0.4, frontCos = 0.34, breakStun = 0.5 },
	-- Тычок: { скорость вбок, скорость вверх } в стадах в секунду, действует duration секунд
	knock = { weak = { 10, 4 }, medium = { 18, 8 }, strong = { 32, 14 }, duration = 0.18, immunity = 0.6 },
	hitImmunity = 0.4, -- после попадания цель столько не получает урон от того же бойца
	hitStop = { light = 0.06, heavy = 0.12 },
	pvpDamage = false, -- «Главнокомандующий»: чужого героя можно только толкнуть, урона нет
	respawnBase = 8, -- возрождение у алтаря на 1 ходу
	respawnPerTurn = 6, -- и на столько дольше с каждым ходом
	lobbyRespawn = 5, -- вне матча
	altarForward = 30, -- алтарь во дворе: на столько впереди центра Цитадели, к воротам
	latencySlack = 0.75, -- сервер принимает удар чуть раньше срока: пинг
	reachSlack = 5, -- и чуть дальше досягаемости
}

-- Существа из кэмпов. У каждого вида своя механика: её надо понять, иначе он бьёт больно.
-- behavior: melee — укус или удар с замахом; charge — разбег по прямой (видна линия), после него оглушён;
-- slam — удар о землю по кругу (виден красный круг), после него открыт и получает больше урона.
Config.Creeps = {
	Wolf = { name = "Волк", hp = 100, damage = 2, cooldown = 2.0, windup = 0.5, range = 5, speed = 18, weight = 0, scale = 1, behavior = "melee", knock = "weak" },
	WolfLeader = { name = "Вожак", hp = 150, damage = 2, cooldown = 2.0, windup = 0.5, range = 5.5, speed = 18, weight = 0.2, scale = 1.3, behavior = "melee", knock = "weak", leader = true },
	Boar = { name = "Кабан", hp = 175, damage = 6, cooldown = 3.5, windup = 1.0, range = 16, speed = 14, weight = 0.3, scale = 1,
		behavior = "charge", dashSpeed = 55, dashTime = 0.45, stun = 1.6, knock = "strong" },
	Golem = { name = "Каменный голем", hp = 700, damage = 14, cooldown = 4.5, windup = 1.0, range = 7, speed = 9, weight = 0.9, scale = 1,
		behavior = "slam", radius = 9, exposed = 2.0, exposedMult = 2, knock = "medium" },
	Troll = { name = "Мостовой тролль", hp = 1200, damage = 12, cooldown = 2.4, windup = 0.7, range = 7, speed = 13, weight = 0.7, scale = 1,
		behavior = "melee", knock = "medium", regen = 0.04, regenDelay = 3 },
	howlMult = 1.3, -- пока вожак жив, стая бьёт сильнее
	aggro = 22, -- герой ближе этого к центру кэмпа будит кэмп
	leash = 45, -- дальше этого от центра кэмп бросает погоню, возвращается и лечится
	respawn = 30, -- вне матча кэмп появляется снова через столько секунд после зачистки
	-- Награда по уровню кэмпа: опыт делится поровну между теми, кто бил моба (за каждого моба своя доля),
	-- золото — по доле урона за весь кэмп, куски реликвии — поровну между всеми, кто бил кэмп.
	-- respawnTurns: в матче зачищенный кэмп возвращается в начале хода через столько ходов.
	levels = {
		[1] = { xp = 50, gold = 8, shards = 1, respawnTurns = 1, color = { 110, 220, 110 } },
		[2] = { xp = 100, gold = 16, shards = 2, respawnTurns = 1, color = { 240, 210, 80 } },
		[3] = { xp = 180, gold = 26, shards = 3, respawnTurns = 2, color = { 240, 110, 80 } },
	},
	-- Кэмпы одной стороны: { вид, уровень, |X| от центра карты, Z }. У другой стороны зеркально.
	camps = {
		{ kind = "wolves", level = 1, x = 150, z = -65 }, -- у своей стены, между верхней и центральной линией
		{ kind = "boars", level = 1, x = 140, z = 60 }, -- у своей стены, между центральной и нижней
		{ kind = "boars", level = 1, x = 120, z = -35 }, -- перед стеной у центральной линии
		{ kind = "golem", level = 2, x = 55, z = 65 }, -- лес между линиями ближе к середине
		{ kind = "golem", level = 2, x = 55, z = -65 },
		{ kind = "troll", level = 3, x = 28, z = 95 }, -- у моста нижней линии: сюда приходит бой
	},
	-- Кто живёт в кэмпе каждого вида: { вид существа, сдвиг X, сдвиг Z }
	packs = {
		wolves = { { "WolfLeader", 0, 0 }, { "Wolf", -4, 3 }, { "Wolf", 4, 3 } },
		boars = { { "Boar", -3, 0 }, { "Boar", 3, 1 } },
		golem = { { "Golem", 0, 0 } },
		troll = { { "Troll", 0, 0 } },
	},
}

-- Лавка гоблина у алтаря: куски реликвии с кэмпов меняются на снаряжение героя. Золото здесь не тратится.
-- Куски реликвии герой носит в сумке; если погиб, сумка падает на месте смерти и лежит dropLifetime секунд.
Config.Goblin = {
	offset = -14, -- гоблин стоит с другой стороны от алтаря, чем казна
	radius = 12, -- столько от гоблина можно покупать
	items = {
		{ id = "potion", name = "Зелье лечения", price = 1, note = "+50% здоровья, носить до 2, клавиша H", stack = 2 },
		{ id = "whetstone", name = "Точильный камень", price = 4, note = "+15% урона меча" },
		{ id = "boots", name = "Сапоги следопыта", price = 4, note = "+20% скорости бега" },
		{ id = "leather", name = "Кожаная броня", price = 5, note = "−15% входящего урона" },
		{ id = "runic", name = "Рунная броня", price = 12, note = "−30% входящего урона, вместо кожаной", replaces = "leather" },
	},
	potionHeal = 0.5,
	whetstone = 0.15,
	boots = 0.2,
	leather = 0.15,
	runic = 0.3,
}

-- Режим «Главнокомандующий»: армия выходит волнами, её состав задаёт уровень армии.
-- Золото с кэмпов герой несёт в кармане и сдаёт в казну, казна поднимает уровень армии.
Config.Army = {
	turns = 5, -- ходов в матче
	wavesFirst = 3, -- волн в первом ходу
	wavesPerTurn = 4, -- волн в остальных ходах
	waveEvery = 60, -- секунд между волнами
	pause = 20, -- передышка между ходами: волн нет, герои возрождаются
	choiceTime = 15, -- секунд на выбор нового бойца; не выбрал — берётся первый вариант
	start = { { class = "Spear", rank = 1 }, { class = "Spear", rank = 1 }, { class = "Archer", rank = 1 } }, -- волна 1 уровня на каждую линию
	perLevel = 0.06, -- каждый уровень: +6% HP и урона всей армии
	-- Цена перехода на уровень (индекс — новый уровень) и два варианта на выбор.
	-- add — боец, который добавляется в волну на каждую линию.
	-- banner — знаменосец: свои рядом бьют сильнее. rotate — один такой боец на волну, линии по очереди.
	-- veterans — все рекруты в волне становятся рангом II. bonus — добавка к силе всей армии.
	levels = {
		[2] = { price = 30, options = {
			{ name = "Осадное орудие", add = { class = "Siege", rank = 1 } },
			{ name = "Ещё одна лучница", add = { class = "Archer", rank = 1 } },
		} },
		[3] = { price = 50, options = {
			{ name = "Копейщик", add = { class = "Spear", rank = 1 } },
			{ name = "Всадник", add = { class = "Cavalry", rank = 1 } },
		} },
		[4] = { price = 80, options = {
			{ name = "Лучница", add = { class = "Archer", rank = 1 } },
			{ name = "Знаменосец", note = "+10% урона своим рядом", add = { class = "Spear", rank = 1, banner = true } },
		} },
		[5] = { price = 110, options = {
			{ name = "Всадник", add = { class = "Cavalry", rank = 1 } },
			{ name = "Осадное орудие", add = { class = "Siege", rank = 1 } },
		} },
		[6] = { price = 150, options = {
			{ name = "Всадник ранга II", add = { class = "Cavalry", rank = 2 } },
			{ name = "Лучница ранга II", add = { class = "Archer", rank = 2 } },
		} },
		[7] = { price = 190, options = {
			{ name = "Копейщик ранга II", add = { class = "Spear", rank = 2 } },
			{ name = "Осадное ранга II", add = { class = "Siege", rank = 2 } },
		} },
		[8] = { price = 240, options = {
			{ name = "Легенда расы", note = "ранг IV, одна на волну, линии по очереди", add = { class = "Cavalry", rank = 4, rotate = true } },
			{ name = "Ветераны", note = "все рекруты в волне становятся рангом II", veterans = true },
		} },
		[9] = { price = 300, options = {
			{ name = "Копейщик ранга II и +10% армии", add = { class = "Spear", rank = 2 }, bonus = 0.10 },
			{ name = "Лучница ранга II и +10% армии", add = { class = "Archer", rank = 2 }, bonus = 0.10 },
		} },
	},
	waveIncome = 15, -- казна получает за каждую свою волну
	towerIncome = 40, -- и за каждую снесённую вражескую башню
	botFarmPerWave = 20, -- бот без героя: столько золота «с леса» за волну, как у среднего игрока
	deposit = { near = 40, far = 10, radius = 16 }, -- золота в секунду у казны и на своей половине карты
	deathDrop = 0.5, -- при смерти эта доля золота из кармана падает на землю
	dropLifetime = 60, -- столько секунд выпавшее золото лежит на земле
	pickupRadius = 5,
	maxAlivePerLane = 16, -- больше стольких своих бойцов на линии не держим: новые не выходят, пока старые живы
	banner = { radius = 16, mult = 1.1 },
	treasuryOffset = 14, -- казна стоит сбоку от алтаря
	buildingHpMult = 2, -- постройки в этом режиме вдвое прочнее: волны идут непрерывно, и без этого Цитадель падала к 3–4 ходу
}

do
	-- Производные размеры соты, чтобы их не считать в нескольких местах
	local Map = Config.Map
	local a = Map.CastleApothem
	Map.CastleRadius = a / math.cos(math.rad(30)) -- от центра до угла, она же длина грани
	Map.GateX = { Map.CastleX - a * 0.5, Map.CastleX - a, Map.CastleX - a * 0.5 } -- ворота каждой линии
	Map.GateZ = { -a * math.sin(math.rad(60)), 0, a * math.sin(math.rad(60)) }
end

return Config
