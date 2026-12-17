-- ModuleScript "Config" -> ReplicatedStorage.Shared (синхронизируется Rojo)
-- Все числа стартовые, их нужно крутить по итогам тестов.
-- Расстояния в стадах Roblox. Персонаж игрока ростом около 5 стадов.

local Config = {}

Config.VictoryPause = 3.5 -- секунд после решающего удара: победители празднуют на поле, потом оно пустеет
-- Графика. Если на слабом компьютере мало кадров, первым делом уменьшайте NatureDensity (например, до 0.6).
Config.Graphics = {
	NatureDensity = 1.0, -- множитель числа деревьев, кустов, камней, травы и цветов
	ShadowMinSize = 3.0, -- детали мира мельче этого размера не отбрасывают тень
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


-- Последний рубеж Цитадели: один залп, когда прочность падает ниже порога
Config.LastStandThreshold = 0.5 -- доля прочности Цитадели
Config.LastStandDamage = 150
Config.LastStandRadius = 50

-- Бой
Config.CounterMult = 1.5 -- бонус урона по классу, против которого юнит силён
-- Разброс урона каждого удара солдата и башни: ±DamageSpread (0.1 = ±10%). Работает, только если у матча есть
-- m.rng: сейчас его задаёт лишь симуляция баланса (tests/lib/botmatch), чтобы одинаковые матчи не были копиями.
Config.DamageSpread = 0.1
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
	sprintAfter = 1.0, -- столько секунд спринта, и удар считается ударом с разбега
	-- Спринт: Shift на компьютере, на телефоне — дотянуть джойстик вверх за край. Запас кончается, потом копится.
	sprint = { speed = 1.35, stamina = 6, regenDelay = 1, regenTime = 4, touchPull = 1.35 },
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
	reachHeight = 8, -- меч не достаёт тех, кто выше или ниже на столько шипов (на стене, под мостом)
}

-- Рост героя в «Главнокомандующем»: уровни 1–10 за опыт с кэмпов, меч меняется на 4, 7 и 10 уровне,
-- класс выбирается перед матчем. Урон навыков считается в «ударах меча»: растёт вместе с мечом.
Config.HeroLevels = {
	xp = { 200, 380, 600, 850, 1150, 1500, 1900, 2350, 2850 }, -- опыта всего для уровней 2..10
	hpPerLevel = 25, -- +HP за уровень (старт Config.Hero.hp)
	damagePerLevel = 4, -- +урон меча за уровень (старт Config.Hero.swordDamage)
	-- Мечи: с какого уровня и что дают
	swords = {
		{ level = 1, name = "Железный меч", color = { 205, 210, 218 } },
		{ level = 4, name = "Стальной меч", color = { 170, 200, 235 }, cleave = { radius = 7, mult = 0.6 }, note = "третий удар серии бьёт всех рядом" },
		{ level = 7, name = "Рунный меч", color = { 120, 220, 255 }, lifesteal = 0.05, note = "лечит на 5% нанесённого урона" },
		{ level = 10, name = "Легендарный меч", color = { 255, 210, 90 }, wave = { length = 12, width = 5, mult = 1 }, note = "сильный удар пускает волну на 12 стадов" },
	},
	soldierMult = 0.5, -- по вражеским солдатам меч и навыки бьют вполсилы
}

-- Классы героя. Сила, Ловкость и Интеллект дают небольшой постоянный бонус.
-- У героя кроме меча всего две активные способности и одна пассивная, чтобы на телефоне хватало двух кнопок:
-- Q — первая (с 1 уровня, выбор из двух), W — вторая (с 3 уровня, выбор из трёх), E — пассивная (с 5 уровня, выбор из трёх).
-- Вариант выбирается один раз до конца матча. Сила способностей растёт с уровнем героя (ранги) и мечом.
-- Клавиши на компьютере: первая — Q, вторая — F (E занята кнопкой «взаимодействовать»). Урон: hits — сколько ударов меча.
Config.HeroClasses = {
	order = { "mage", "rogue", "necro" },
	unlock = { Q = 1, W = 3, E = 5 },
	ranks = { Q = { 1, 4, 7, 10 }, W = { 3, 6, 8, 10 }, E = { 5 } }, -- уровни, на которых растёт ранг
	keys = { Q = "Q", W = "F" },
	maxSkeletons = 6, -- призванных скелетов у одного героя (карточка «Орда» поднимает до 9)
	mage = {
		name = "Тайная магия", stat = "Интеллект", color = { 120, 140, 255 },
		bonus = "способности сильнее на 20%", skillMult = 1.2,
		Q = {
			A = { name = "Скачок", note = "телепорт на 18 стадов вперёд: уйти от удара голема или разбега", cooldown = { 12, 11, 10, 9 }, distance = 18 },
			B = { name = "Магический щит", note = "4 с поглощает урон, сила — несколько ударов меча", cooldown = { 16, 15, 14, 13 }, shieldHits = { 2, 3, 4, 5 }, duration = 4 },
		},
		W = {
			A = { name = "Искажение реальности", note = "урон и замедление всей стаи в круге", cooldown = { 10, 10, 10, 10 }, range = 35, radius = 10, hits = { 1.5, 2, 2.5, 3 }, slow = 0.3, slowTime = 2 },
			B = { name = "Астральная стрела", note = "пробивает всех на линии", cooldown = { 9, 9, 9, 9 }, length = 50, width = 4, hits = { 2, 2.5, 3, 3.5 } },
			C = { name = "Мистическое затмение", note = "3 шара 6 с бьют мобов рядом, долгая перезарядка", cooldown = { 30, 27, 24, 21 }, duration = 6, orbs = 3, radius = 25, every = 1, recharge = 3, hits = { 1.5, 1.5, 2, 2 } },
		},
		E = {
			A = { name = "Отток", note = "попадание способностью сокращает перезарядку другой на 1 с", refund = 1 },
			B = { name = "Резонанс", note = "каждая третья способность сильнее на 25%", every = 3, mult = 1.25 },
			C = { name = "Чародейский клинок", note = "каждый третий удар меча бьёт магией вокруг цели", every = 3, radius = 6, hits = 0.5 },
		},
	},
	rogue = {
		name = "Лиходей", stat = "Ловкость", color = { 120, 220, 120 },
		bonus = "бегает на 10% быстрее, серия ударов на 15% быстрее", speedMult = 1.1, attackSpeed = 0.85,
		Q = {
			A = { name = "Рывок клинка", note = "рывок с уроном по пути, при убийстве перезаряжается", cooldown = { 8, 7, 6, 5 }, distance = 20, width = 5, hits = { 1.5, 2, 2.5, 3 } },
			B = { name = "Дымовая шашка", note = "в дыму мобы промахиваются в 40% ударов", cooldown = { 14, 13, 12, 11 }, radius = 8, duration = 4, miss = 0.4 },
		},
		W = {
			A = { name = "Отравленный клинок", note = "3 следующих удара травят: урон 3 с", cooldown = { 10, 10, 10, 10 }, charges = 3, poisonHits = { 0.4, 0.5, 0.6, 0.7 }, poisonTime = 3 },
			B = { name = "Подсечка", note = "удар конусом: оглушение и сильный тычок", cooldown = { 9, 9, 9, 9 }, range = 8, hits = { 1.5, 1.5, 2, 2 }, stun = { 0.8, 1, 1.2, 1.4 } },
			C = { name = "Чёрная метка", note = "сильнейший моб рядом: +25% урона по нему, удары лечат", cooldown = { 30, 27, 24, 21 }, duration = 8, radius = 30, mult = 1.25, heal = 0.3 },
		},
		E = {
			A = { name = "Удар в спину", note = "+40% урона, если бить моба со спины", mult = 1.4 },
			B = { name = "Удача разбойника", note = "15% шанс удара ×1,8", chance = 0.15, mult = 1.8 },
			C = { name = "Лёгкие ноги", note = "спринта хватает на 50% дольше", stamina = 0.5 },
		},
	},
	necro = {
		name = "Повелитель мёртвых", stat = "Сила", color = { 190, 110, 200 },
		bonus = "+20% здоровья, тычки по нему слабее на 30%", hpMult = 1.2, knockMult = 0.7,
		Q = {
			A = { name = "Костяная стена", note = "стена на 4 с: держит разбег и погоню", cooldown = { 12, 11, 10, 9 }, length = 12, duration = 4 },
			B = { name = "Хватка мёртвых", note = "мобы рядом стоят на месте", cooldown = { 12, 12, 11, 10 }, radius = 8, root = { 1.2, 1.4, 1.6, 1.8 } },
		},
		W = {
			A = { name = "Поднять скелетов", note = "скелеты отвлекают и бьют мобов 15 с", cooldown = { 16, 15, 14, 13 }, count = { 2, 2, 3, 3 }, duration = 15, hp = 60, hits = 0.5 },
			B = { name = "Похищение жизни", note = "3 с тянет жизнь из моба и лечит вас", cooldown = { 12, 12, 12, 12 }, range = 15, duration = 3, hitsPerSec = { 0.6, 0.8, 1, 1.2 } },
			C = { name = "Армия павших", note = "мобы, убитые рядом за 10 с, встают скелетами на 20 с", cooldown = { 40, 36, 32, 28 }, window = 10, radius = 30, max = 6, duration = 20 },
		},
		E = {
			A = { name = "Аура тлена", note = "мобы рядом получают на 15% больше урона", radius = 10, mult = 1.15 },
			B = { name = "Неупокоенный", note = "раз в 120 с смертельный удар оставляет живым", cooldown = 120, invuln = 3 },
			C = { name = "Тяжёлая поступь", note = "тычки по герою слабее ещё на 30%", knockMult = 0.7 },
		},
	},
}

-- Усиления на уровнях: на 2, 4, 6–10 уровне герой берёт одну из трёх случайных карточек своего класса.
-- Каждая карточка берётся один раз за матч. needs — карточка выпадает, только если выбрана такая способность.
Config.HeroUpgrades = {
	levels = { 2, 4, 6, 7, 8, 9, 10 },
	choices = 3,
	cards = {
		{ id = "powerQ", name = "Мощь", note = "первая способность сильнее на 25%", slot = "Q", power = 0.25 },
		{ id = "powerW", name = "Мощь", note = "вторая способность сильнее на 25%", slot = "W", power = 0.25 },
		{ id = "cdQ", name = "Быстрая перезарядка", note = "первая способность готова на 15% быстрее", slot = "Q", cd = 0.15 },
		{ id = "cdW", name = "Быстрая перезарядка", note = "вторая способность готова на 15% быстрее", slot = "W", cd = 0.15 },
		{ id = "chargeQ", name = "Второй заряд", note = "первую способность можно применить дважды подряд", slot = "Q", charges = 2 },
		{ id = "hp", name = "Закалка", note = "+40 здоровья", hp = 40 },
		{ id = "sharp", name = "Острота", note = "+10% урона меча", sword = 0.1 },
		{ id = "stamina", name = "Выносливость", note = "спринта хватает на 30% дольше", stamina = 0.3 },
		{ id = "mageOrb", class = "mage", needs = { W = "C" }, name = "Четвёртый шар", note = "в затмении 4 шара", orbs = 4 },
		{ id = "mageWide", class = "mage", needs = { W = "C" }, name = "Широкое затмение", note = "шары достают на 35 стадов", radius = 35 },
		{ id = "mageFocus", class = "mage", needs = { W = "A" }, name = "Тяжёлое искажение", note = "замедление в круге вдвое дольше", slowTime = 2 },
		{ id = "rogueMark", class = "rogue", needs = { W = "C" }, name = "Долгая метка", note = "метка держится 12 с", markTime = 12 },
		{ id = "rogueHunt", class = "rogue", needs = { W = "C" }, name = "Охота", note = "пока метка жива, бег быстрее на 25%", markSpeed = 0.25 },
		{ id = "roguePoison", class = "rogue", needs = { W = "A" }, name = "Крепкий яд", note = "отравленных ударов 5 вместо 3", poisonCharges = 5 },
		{ id = "necroHorde", class = "necro", needs = { skeletons = true }, name = "Орда", note = "до 9 скелетов вместо 6", maxSkeletons = 9 },
		{ id = "necroBoom", class = "necro", needs = { skeletons = true }, name = "Взрывные кости", note = "скелет при гибели взрывается: удар меча по мобам рядом", boom = 1 },
		{ id = "necroWall", class = "necro", needs = { Q = "A" }, name = "Длинная стена", note = "костяная стена вдвое длиннее", wallMult = 2 },
	},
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
	-- Кэмпы выстроены лестницей сложности 1–6: чем выше уровень, тем больше механик у существ и тем больше награда.
	-- Героем 1 уровня реально взять 1–2 уровень, но не все шесть. rec — рекомендуемый уровень героя:
	-- метка над кэмпом жёлтая, если герой ниже на 1, и красная, если ниже на 2 и больше.
	-- hpMult, dmgMult — множители здоровья и урона существ этого уровня поверх их базовых чисел.
	-- Награда: опыт делится поровну между теми, кто бил моба (за каждого моба своя доля),
	-- золото — по доле урона за весь кэмп, куски реликвии — поровну между всеми, кто бил кэмп.
	-- respawnTurns: в матче зачищенный кэмп возвращается в начале хода через столько ходов.
	levels = {
		[1] = { name = "Волчья стая", rec = 1, hpMult = 1, dmgMult = 1, xp = 50, gold = 6, shards = 1, respawnTurns = 1, color = { 110, 220, 110 } },
		[2] = { name = "Кабаны", rec = 2, hpMult = 1.2, dmgMult = 1.1, xp = 70, gold = 8, shards = 1, respawnTurns = 1, color = { 170, 230, 90 } },
		[3] = { name = "Каменный голем", rec = 3, hpMult = 1, dmgMult = 1, xp = 100, gold = 11, shards = 2, respawnTurns = 1, color = { 240, 210, 80 } },
		[4] = { name = "Голем и кабаны", rec = 5, hpMult = 1.2, dmgMult = 1.2, xp = 140, gold = 15, shards = 2, respawnTurns = 1, color = { 245, 160, 70 } },
		[5] = { name = "Мостовой тролль", rec = 7, hpMult = 1.4, dmgMult = 1.3, xp = 190, gold = 20, shards = 3, respawnTurns = 2, color = { 240, 110, 80 } },
		[6] = { name = "Логово тролля", rec = 8, hpMult = 1.7, dmgMult = 1.5, xp = 250, gold = 26, shards = 4, respawnTurns = 2, color = { 220, 70, 200 } },
	},
	-- Кэмпы одной стороны: { вид, уровень, |X| от центра карты, Z }. У другой стороны зеркально.
	-- Лёгкие у своей стены, трудные ближе к середине карты.
	camps = {
		{ kind = "wolves", level = 1, x = 150, z = -65 }, -- у своей стены, между верхней и центральной линией
		{ kind = "boars", level = 2, x = 140, z = 60 }, -- у своей стены, между центральной и нижней
		{ kind = "golem", level = 3, x = 120, z = -35 }, -- перед стеной у центральной линии
		{ kind = "golemBoars", level = 4, x = 55, z = 65 }, -- лес между линиями ближе к середине
		{ kind = "troll", level = 5, x = 55, z = -65 },
		{ kind = "trollDen", level = 6, x = 28, z = 95 }, -- у моста нижней линии: сюда приходит бой
	},
	-- Кто живёт в кэмпе каждого вида: { вид существа, сдвиг X, сдвиг Z }
	packs = {
		wolves = { { "WolfLeader", 0, 0 }, { "Wolf", -4, 3 }, { "Wolf", 4, 3 } },
		boars = { { "Boar", -3, 0 }, { "Boar", 3, 1 } },
		golem = { { "Golem", 0, 0 } },
		golemBoars = { { "Golem", 0, 0 }, { "Boar", -6, 4 }, { "Boar", 6, 4 } }, -- удар о землю и разбеги вместе
		troll = { { "Troll", 0, 0 } },
		trollDen = { { "Troll", 0, 0 }, { "WolfLeader", -6, 4 }, { "Wolf", 6, 4 } }, -- лечение тролля, вой вожака, стая
	},
}

-- Лавка гоблина у алтаря: куски реликвии с кэмпов меняются на зелья и предметы своего класса. Золото здесь не тратится.
-- Куски реликвии герой носит в сумке; если погиб, сумка падает на месте смерти и лежит dropLifetime секунд.
-- Три линейки предметов: магические (Тайная магия), на ловкость (Лиходей), на силу (Повелитель мёртвых).
-- В каждой по два предмета на раннюю (3–4 куска), среднюю (7–8) и позднюю (13–14) игру: ранние дают в основном
-- прибавку к характеристикам, поздние сильный пассивный эффект. Герой носит до maxItems предметов, зелья не считаются.
-- Прибавки: hp — здоровье, sword — урон (меча, а значит и способностей), speed — бег, attackSpeed — множитель
-- времени удара серии, cd — короче перезарядка, stamina — запас спринта, armor — меньше входящего урона,
-- powerW — вторая способность сильнее.
-- Пассивные эффекты (бьют только существ, не чужого героя). Эффекты одного вида не складываются: берётся сильнейший.
--   bolt — раз в every с разряд в ближайшего врага в radius на hits ударов меча
--   pulse — раз в every с все враги в radius получают hits ударов меча, heal — доля урона идёт в лечение
--   firstHit — первый удар по каждому новому врагу ×mult
--   skeleton — раз в every с рядом встаёт скелет на duration с; skeletonTime — скелеты живут дольше
--   castHaste — после способности бег быстрее на mult на time с
--   sprintHit — первый удар после спринта ×mult; heavyKnock — сильный удар толкает дальше; killResetQ — убийство
--   моба сбрасывает перезарядку первой способности
Config.Goblin = {
	offset = -14, -- гоблин стоит с другой стороны от алтаря, чем казна
	radius = 12, -- столько от гоблина можно покупать
	potionHeal = 0.5,
	maxItems = 4,
	items = {
		{ id = "potion", name = "Зелье лечения", price = 1, note = "+50% здоровья, носить до 2, клавиша H", stack = 2 },
		-- Камбэк: виден, только когда база слабее соперника на четверть (Config.LaneDefense.horn), один на матч
		{ id = "horn", name = "Рог последнего рубежа", price = 10, horn = true,
			note = "отстающему 2 хода подряд: 4 защитника у ворот выбранной линии, её башни 2 волны бьют на 50% сильнее" },
		-- Магические (Тайная магия)
		{ id = "sparkRing", class = "mage", phase = "ранняя", name = "Кольцо искры", price = 3, note = "+8% урона; раз в 5 с искра бьёт ближайшего врага на 0,5 удара",
			sword = 0.08, bolt = { every = 5, radius = 16, hits = 0.5 } },
		{ id = "apprentice", class = "mage", phase = "ранняя", name = "Амулет ученика", price = 4, note = "+40 здоровья; после способности бег быстрее на 10% на 2 с",
			hp = 40, castHaste = { mult = 0.1, time = 2 } },
		{ id = "starMantle", class = "mage", phase = "средняя", name = "Мантия звездочёта", price = 7, note = "+50 здоровья; способности перезаряжаются на 15% быстрее", hp = 50, cd = 0.15 },
		{ id = "stormStaff", class = "mage", phase = "средняя", name = "Посох молний", price = 8, note = "+12% урона; раз в 5 с молния бьёт ближайшего врага на 1 удар (заменяет искру)",
			sword = 0.12, bolt = { every = 5, radius = 16, hits = 1 } },
		{ id = "stormEye", class = "mage", phase = "поздняя", name = "Око бури", price = 13, note = "+10% урона; раз в 5 с все враги в 8 стадах получают 0,5 удара",
			sword = 0.1, pulse = { every = 5, radius = 8, hits = 0.5 } },
		{ id = "eclipseCrown", class = "mage", phase = "поздняя", name = "Корона затмения", price = 14, note = "+60 здоровья; вторая способность бьёт на 25% сильнее", hp = 60, powerW = 0.25 },
		-- На ловкость (Лиходей)
		{ id = "shadowDagger", class = "rogue", phase = "ранняя", name = "Кинжал теней", price = 3, note = "+8% урона; первый удар по новому врагу двойной",
			sword = 0.08, firstHit = { mult = 2 } },
		{ id = "lightBoots", class = "rogue", phase = "ранняя", name = "Лёгкие сапоги", price = 4, note = "+10% скорости; спринта хватает на 20% дольше", speed = 0.1, stamina = 0.2 },
		{ id = "windCloak", class = "rogue", phase = "средняя", name = "Плащ ветра", price = 7, note = "+15% скорости; после спринта первый удар на 50% сильнее", speed = 0.15, sprintHit = { mult = 1.5 } },
		{ id = "twinBlades", class = "rogue", phase = "средняя", name = "Клинки-близнецы", price = 8, note = "+12% урона; серия ударов на 15% быстрее", sword = 0.12, attackSpeed = 0.85 },
		{ id = "poisonBelt", class = "rogue", phase = "поздняя", name = "Ядовитый пояс", price = 13, note = "+40 здоровья; раз в 5 с враги в 6 стадах получают 0,5 удара ядом",
			hp = 40, pulse = { every = 5, radius = 6, hits = 0.5, poison = true } },
		{ id = "hunterMask", class = "rogue", phase = "поздняя", name = "Маска охотника", price = 14, note = "+10% урона; убийство моба сбрасывает перезарядку первой способности",
			sword = 0.1, killResetQ = true },
		-- На силу (Повелитель мёртвых)
		{ id = "boneAmulet", class = "necro", phase = "ранняя", name = "Костяной амулет", price = 3, note = "+60 здоровья", hp = 60 },
		{ id = "heavyBracer", class = "necro", phase = "ранняя", name = "Тяжёлый наруч", price = 4, note = "+6% урона; сильный удар отбрасывает на 30% дальше", sword = 0.06, heavyKnock = 1.3 },
		{ id = "skullLantern", class = "necro", phase = "средняя", name = "Череп-фонарь", price = 7, note = "+40 здоровья; раз в 10 с рядом встаёт скелет на 8 с",
			hp = 40, skeleton = { every = 10, duration = 8 } },
		{ id = "ribArmor", class = "necro", phase = "средняя", name = "Панцирь из рёбер", price = 8, note = "+80 здоровья; входящий урон −10%", hp = 80, armor = 0.1 },
		{ id = "decayShroud", class = "necro", phase = "поздняя", name = "Саван тлена", price = 13, note = "+60 здоровья; раз в 5 с враги в 8 стадах получают 0,5 удара, герой лечится на половину",
			hp = 60, pulse = { every = 5, radius = 8, hits = 0.5, heal = 0.5 } },
		{ id = "boneCrown", class = "necro", phase = "поздняя", name = "Корона костяного короля", price = 14, note = "+100 здоровья; скелеты живут вдвое дольше", hp = 100, skeletonTime = 2 },
	},
}

-- Режим «Главнокомандующий»: армия выходит волнами, её состав задаёт уровень армии.
-- Золото с кэмпов герой несёт в кармане и сдаёт в казну, казна поднимает уровень армии.
Config.Army = {
	turns = nil, -- предела ходов нет: матч идёт, пока не падёт Цитадель (решение ilias). Число вернёт предел.
	turnCap = 30, -- только страховка от зависшего матча: после стольких ходов решает прочность построек
	-- Урон армии по постройкам растёт с уровнем армии (индекс — уровень): поздние уровни ломают базу очень быстро.
	-- Умножается на buildingMult класса. Вернуть как было: все единицы.
	siegeByLevel = { 1, 1, 1.2, 1.5, 2, 2.8, 4, 7, 12 },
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
	-- Потолок дохода с леса (правка из внешнего ревью, A8): за ход в казну идёт полностью до cap золота с кэмпов,
	-- всё сверх — с множителем over. Хороший фарм всё ещё даёт 1–2 уровня армии, но не убегает.
	-- Вернуть как было: cap = nil.
	forest = { cap = 45, over = 0.5 },
	-- Цель на линии (правка из внешнего ревью, A8): когда армия сносит вражескую башню, герой стороны
	-- получает столько опыта. Вернуть как было: towerXp = 0.
	towerXp = 100,
	waveIncome = 15, -- казна получает за каждую свою волну
	towerIncome = 40, -- и за каждую снесённую вражескую башню
	botFarmPerWave = 20, -- запасной доход бота «с леса» за волну, если его герой не встал (и для tests/army.luau)
	deposit = { near = 40, far = 10, radius = 16 }, -- золота в секунду у казны и на своей половине карты
	deathDrop = 0.5, -- при смерти эта доля золота из кармана падает на землю
	dropLifetime = 60, -- столько секунд выпавшее золото лежит на земле
	pickupRadius = 5,
	maxAlivePerLane = 16, -- больше стольких своих бойцов на линии не держим: новые не выходят, пока старые живы
	banner = { radius = 16, mult = 1.1 },
	treasuryOffset = 14, -- казна стоит сбоку от алтаря
	buildingHpMult = 2, -- постройки в этом режиме вдвое прочнее: волны идут непрерывно, и без этого Цитадель падала к 3–4 ходу
}

-- Защита линий и камбэк в «Главнокомандующем». У героя три способа помочь проседающей линии,
-- каждый весит не больше 10–15% исхода боя на линии: остальное решает армия.
Config.LaneDefense = {
	-- Пушка у внешней башни каждой линии: герой садится (E), пушка сама бьёт по самой плотной группе врагов.
	-- Урон base + perTurn × (ход − 1) по кругу radius, раз в every секунд. Пала башня — пушка не работает.
	cannon = { base = 30, perTurn = 10, radius = 6, every = 2.5, range = 45 },
	-- Укрепить башню: удерживать E у своей башни hold секунд — башня получает на reduce меньше урона duration секунд
	fortify = { hold = 2, reduce = 0.4, duration = 12, cooldown = 45 },
	-- Меч и способности по вражеским солдатам бьют вполсилы (Config.HeroLevels.soldierMult),
	-- сильный удар отталкивает солдат в радиусе push.radius на push.dist стадов
	push = { radius = 5, dist = 4 },
	-- С fromTurn хода смерть героя роняет знамя: его армия duration секунд бьёт слабее (mult)
	banner = { fromTurn = 4, duration = 10, mult = 0.85 },
	-- Рог последнего рубежа у гоблина: с fromTurn хода, только той стороне, которая отстаёт по прочности построек
	-- behindTurns ходов подряд (в конце каждого хода её доля прочности меньше вражеской больше чем на behindBy, в долях полной: 0.02 = 2 п.п.).
	-- Правка из внешнего ревью (A8): раньше Рог давали только при базе слабее на 25%, и в равных матчах он не
	-- открывался ни разу. Вернуть старое правило: behindTurns = 0, weaker = 0.75.
	-- Один на матч. У ворот выбранной линии встают guards ополченцев ранга guardRank,
	-- а башни этой линии следующие waves волн бьют на towerMult сильнее.
	horn = { fromTurn = 3, behindTurns = 2, behindBy = 0.02, weaker = nil, guards = 4, guardRank = 2, guardRadius = 30, waves = 2, towerMult = 1.5 },
}

-- Бот-соперник «Главнокомандующего». Логика в Shared/BotBrain (её гоняет tests/bot.luau), в мире бота
-- водит Server/BotHero: виден его герой, он бегает по своему лесу, зачищает кэмпы, носит золото в казну,
-- садится за пушку и укрепляет башни. Награда за кэмп та же, что у игрока (Config.Creeps.levels).
-- dps — урон героя бота по кэмпу в секунду на 1 уровне и прибавка за уровень (меч, способности, уклонение от механик).
-- Сложность:
--   skill   — множитель урона по кэмпу (чем ниже, тем дольше бот возится с кэмпом)
--   think   — секунд между решениями; idle — шанс постоять без дела 3–6 с после задачи
--   reach   — бот идёт в кэмп с рекомендуемым уровнем до «свой уровень + reach»
--   carry   — с каким золотом в кармане идти к казне (hard ещё и сразу, как хватает на новый уровень армии)
--   cannonAt — столько врагов у внешних башен линии, и бот бежит за пушку (nil — не садится)
--   fortify — укрепляет башню, если её пара проседает ниже fortifyBelow; horn — покупает Рог, когда можно
--   picks   — как выбирает уровни армии: random — наугад, plan — по готовому плану, counter — против состава врага
Config.Bot = {
	default = "normal",
	order = { "easy", "normal", "hard" },
	walkSpeed = 16,
	dps = { base = 18, perLevel = 5 },
	risk = 0.5, -- кэмп выше уровня героя на 1 бот бьёт на 50% дольше: уворачивается и лечится
	depositRate = 40, -- золота в секунду у казны (как Config.Army.deposit.near)
	cannonRadius = 45, -- враги в стольких стадах от пушки считаются давлением на линию
	cannonStay = 30, -- дольше не сидит за пушкой, если лес ждёт
	calmLeave = 4, -- столько секунд без врагов рядом, и бот встаёт из-за пушки
	levels = {
		easy = { name = "Лёгкий", skill = 0.6, think = 3, idle = 0.25, reach = 1, carry = 25,
			cannonAt = nil, fortify = false, horn = false, picks = "random", items = false },
		normal = { name = "Средний", skill = 0.85, think = 1.5, idle = 0.08, reach = 1, carry = 40,
			cannonAt = 6, fortify = false, fortifyBelow = 0.5, horn = true, picks = "plan", items = true },
		hard = { name = "Сложный", skill = 1.0, think = 0.5, idle = 0, reach = 2, carry = 60, carryLevel = true,
			cannonAt = 4, fortify = true, fortifyBelow = 0.7, horn = true, picks = "counter", items = true },
		-- Учебный матч (кнопка «Учебный матч»): бот почти не мешает, пока новичок учится.
		-- armyFromTurn — до этого хода бот не берёт уровни армии, казна просто копится;
		-- incomeMult — доля дохода казны бота за волну и за снесённую башню. В Config.Bot.order его нет: в лобби кнопки нет.
		tutorial = { name = "Учебный", skill = 0.4, think = 4, idle = 0.4, reach = 0, carry = 40,
			cannonAt = nil, fortify = false, horn = false, picks = "random", items = false,
			armyFromTurn = 3, incomeMult = 0.6 },
	},
	-- План уровней армии для «Среднего»: номер варианта на каждом уровне
	plan = { [2] = 2, [3] = 1, [4] = 2, [5] = 1, [6] = 1, [7] = 1, [8] = 1, [9] = 1 },
	-- Порядок покупки предметов по классу героя бота
	builds = {
		mage = { "sparkRing", "apprentice", "stormStaff", "starMantle", "stormEye", "eclipseCrown" },
		rogue = { "shadowDagger", "lightBoots", "twinBlades", "windCloak", "hunterMask", "poisonBelt" },
		necro = { "boneAmulet", "heavyBracer", "ribArmor", "skullLantern", "decayShroud", "boneCrown" },
	},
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
