-- ModuleScript "Config" -> ReplicatedStorage.Shared (синхронизируется Rojo)
-- Все числа стартовые, их нужно крутить по итогам тестов.

local Config = {}

-- Матч
Config.MaxTurns = 7
Config.PrepTime = 30 -- секунд на подготовку армии
Config.BattleTime = 75 -- максимум секунд на столкновение + штурм
Config.ArmySlots = 8
Config.CarryMax = 3 -- сколько непотраченного золота переносится

-- Камбэк
Config.LostClashBonus = 3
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
		size = Vector3.new(2, 3, 2), color = Color3.fromRGB(90, 140, 255),
	},
	Cavalry = {
		name = "Всадники", short = "Всад",
		hp = 100, dmg = 12, range = 3, speed = 14, cooldown = 1.0,
		strongVs = "Archer", buildingMult = 1,
		size = Vector3.new(2.5, 3.5, 4), color = Color3.fromRGB(255, 190, 60),
	},
	Archer = {
		name = "Стрелки", short = "Стрел",
		hp = 65, dmg = 9, range = 18, speed = 8, cooldown = 1.0,
		strongVs = "Spear", buildingMult = 0.7,
		size = Vector3.new(1.6, 3, 1.6), color = Color3.fromRGB(90, 220, 110),
	},
	Siege = {
		name = "Осадные", short = "Осад",
		hp = 90, dmg = 7, range = 14, speed = 6, cooldown = 1.5,
		strongVs = nil, buildingMult = 3,
		size = Vector3.new(3.5, 2.5, 3.5), color = Color3.fromRGB(170, 110, 70),
	},
}

Config.Ranks = {
	{ name = "Рекрут", roman = "I", unlockTurn = 1, cost = 1, mult = 1 },
	{ name = "Ветеран", roman = "II", unlockTurn = 3, cost = 2, mult = 2.2 },
	{ name = "Элита", roman = "III", unlockTurn = 5, cost = 4, mult = 5 },
	{ name = "Легенда", roman = "IV", unlockTurn = 6, cost = 7, mult = 10, maxPerArmy = 1 },
}

Config.Buildings = {
	Tower = { name = "Башня", hp = 600, dmg = 25, range = 20, cooldown = 1.2, layer = 1 },
	Wall = { name = "Стена", hp = 900, layer = 2 },
	Barracks = { name = "Казарма", hp = 500, layer = 2, militia = 2 },
	Citadel = { name = "Цитадель", hp = 1500, dmg = 30, range = 18, cooldown = 1.5, layer = 3 },
}

Config.RowNames = { "Передний", "Средний", "Задний" }

return Config
