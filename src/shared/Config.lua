-- ModuleScript "Config" -> ReplicatedStorage.Shared (синхронизируется Rojo)
-- Все числа стартовые, их нужно крутить по итогам тестов.

local Config = {}

-- Матч
Config.MaxTurns = 7
Config.PrepTime = 45 -- секунд на подготовку армии
Config.BattleTime = 75 -- максимум секунд на столкновение + штурм
Config.ArmySlots = 8
Config.CarryMax = 3 -- сколько непотраченного золота переносится

-- Камбэк
Config.LostClashBonus = 3 -- тому, кто проиграл больше линий за ход
Config.LostBuildingBonus = 2
Config.LastStandThreshold = 0.5 -- доля прочности Цитадели
Config.LastStandDamage = 150
Config.LastStandRadius = 30

-- Бой
Config.CounterMult = 1.5 -- бонус урона по классу, против которого юнит силён
Config.SiegeVulnerability = 1.3 -- осадные получают больше урона от юнитов
Config.MilitiaAggro = 22 -- ополченцы стоят у базы, пока враг не подойдёт ближе

function Config.Budget(turn)
	return 6 + 2 * (turn - 1)
end

Config.ClassOrder = { "Spear", "Cavalry", "Archer", "Siege" }

Config.Classes = {
	Spear = {
		name = "Копейщики", short = "Коп",
		hp = 110, dmg = 10, range = 3, speed = 8, cooldown = 1.0,
		strongVs = "Cavalry", buildingMult = 1,
		size = { 2, 3, 2 }, color = { 90, 140, 255 },
	},
	Cavalry = {
		name = "Всадники", short = "Всад",
		hp = 100, dmg = 12, range = 3, speed = 14, cooldown = 1.0,
		strongVs = "Archer", buildingMult = 1,
		size = { 2.5, 3.5, 4 }, color = { 255, 190, 60 },
	},
	Archer = {
		name = "Стрелки", short = "Стрел",
		hp = 65, dmg = 9, range = 18, speed = 8, cooldown = 1.0,
		strongVs = "Spear", buildingMult = 0.7,
		size = { 1.6, 3, 1.6 }, color = { 90, 220, 110 },
	},
	Siege = {
		name = "Осадные", short = "Осад",
		hp = 90, dmg = 7, range = 14, speed = 6, cooldown = 1.5,
		strongVs = nil, buildingMult = 3,
		size = { 3.5, 2.5, 3.5 }, color = { 170, 110, 70 },
	},
}

Config.Ranks = {
	{ name = "Рекрут", roman = "I", unlockTurn = 1, cost = 1, mult = 1 },
	{ name = "Ветеран", roman = "II", unlockTurn = 3, cost = 2, mult = 2.2 },
	{ name = "Элита", roman = "III", unlockTurn = 5, cost = 4, mult = 5 },
	{ name = "Легенда", roman = "IV", unlockTurn = 6, cost = 7, mult = 10, maxPerArmy = 1 },
}

-- Башня стоит на каждой линии. Пока башня линии жива, юниты этой линии бьют её.
-- После неё идут стена и казарма, затем Цитадель.
Config.Buildings = {
	Tower = { name = "Башня", hp = 600, dmg = 25, range = 20, cooldown = 1.2, layer = 1, size = { 5, 12, 5 } },
	Wall = { name = "Стена", hp = 900, layer = 2, size = { 3, 7, 26 } },
	Barracks = { name = "Казарма", hp = 500, layer = 2, militia = 2, size = { 8, 7, 8 } },
	Citadel = { name = "Цитадель", hp = 1500, dmg = 30, range = 18, cooldown = 1.5, layer = 3, size = { 11, 16, 11 } },
}

-- Линии: 1 верх, 2 центр, 3 низ
Config.LaneNames = { "Верх", "Центр", "Низ" }
Config.LaneShort = { "В", "Ц", "Н" }

-- География карты. База игрока слева (X < 0), база врага справа.
Config.Map = {
	GroundSize = { 200, 120 }, -- длина и ширина площадки
	LaneOffset = { -40, 0, 40 }, -- Z каждой линии в середине карты
	FlatHalf = 40, -- до этого |X| линии идут прямо
	LaneEndX = 64, -- здесь линии сходятся к базе
	LaneEndScale = 0.3, -- насколько боковые линии прижаты к центру у базы
	TowerX = 52,
	WallX = 64,
	BarracksX = 72,
	BarracksZ = 20,
	CitadelX = 80,
	MilitiaX = 58,
	SpawnFrontX = 32, -- ближний бой выходит отсюда
	SpawnBackX = 38, -- стрелки и осадные чуть позади
	CommandX = 93, -- командная площадка игрока позади Цитадели
	CommandHeight = 20, -- высота площадки над землёй
	Sight = 26, -- с этой дистанции юнит идёт прямо на цель, а не по дороге
	Aggro = 16, -- враг с чужой линии ближе этого тоже становится целью
}

return Config
