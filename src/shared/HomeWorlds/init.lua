-- ModuleScript "HomeWorlds" -> ReplicatedStorage.Shared
-- Описания локаций своей базы: у каждой расы свой модуль <Раса>Home (только числа и таблицы, без обращений к Roblox).
-- Что в нём должно быть — docs/home-worlds.md, проверяет tests/homeworlds.luau.
-- Пока у расы своей локации нет, её модуль возвращает false и база строится по-старому: замок из боя на плато.
--
-- Все точки — в рамке локации: x вправо, -z вперёд, высота от уровня локации. Поворот yaw в градусах, перед в -z:
-- 0 — смотрит в -z, 90 — в -x, 180 — в +z.

local Rules = require(script.Parent:WaitForChild("HomeBaseRules"))

local HomeWorlds = {}

local LANDS = {
	Kingdom = require(script:WaitForChild("KingdomHome")),
	Midnight = require(script:WaitForChild("MidnightHome")),
	Temple = require(script:WaitForChild("TempleHome")),
	Pirates = require(script:WaitForChild("PiratesHome")),
}

HomeWorlds.LEVEL = 12 -- высота мира, на которой лежит уровень локации: граница вокселя, ровная земля ложится точно

local function flat()
	return 0
end

-- Старая база: замок из боя
HomeWorlds.Classic = {
	classic = true,
	level = 10, -- как Config.Map.BaseHeight
	radius = Rules.LEAVE_DISTANCE,
	spawn = { x = 0, z = -44, yaw = 180 },
	exit = { x = 0, z = -58, yaw = 0 },
	trials = { x = -50, z = -29, yaw = -120 },
	sign = { x = 0, y = 62, z = 0 },
	height = flat,
	dummies = Rules.Dummies,
	targets = Rules.Targets,
	siege = Rules.SiegeSpots,
	nodes = Rules.Nodes,
	edges = Rules.Edges,
	homes = Rules.Homes,
	guards = {},
	plots = {},
}

-- Описание локации расы. Всегда что-то возвращает.
function HomeWorlds.get(race)
	local land = LANDS[race]
	if land then
		land.level = land.level or HomeWorlds.LEVEL
		land.height = land.height or flat
		Rules.withCastle(land)
		return land
	end
	return HomeWorlds.Classic
end

-- Место под здание по его id или nil
function HomeWorlds.plot(land, id)
	for _, p in ipairs(land.plots) do
		if p.id == id then
			return p
		end
	end
	return nil
end

return HomeWorlds
