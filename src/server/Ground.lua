-- ModuleScript "Ground" -> ServerScriptService.Server
-- Высота земли под точкой карты боя. Рельеф Roblox сглаживает воксели по сетке 4×4 стада и выходит примерно на 2 стада
-- выше расчётной высоты (MapGeo.walkHeight): бойцы и герой-бот стояли в земле по пояс. Поэтому спрашиваем сам рельеф и
-- настил дорог и мостов (луч сверху вниз), а расчётная высота остаётся нижней границей. Ответы кешируются по клеткам
-- в полстада: рельеф во время боя не меняется.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Geo = require(Shared:WaitForChild("MapGeo")).new(require(Shared:WaitForChild("Config")))

local Ground = {}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.IgnoreWater = true
local cache = {}
local built, ready = false, false

-- Мир построен (зовёт BattleServer): до этого рельефа и мостов ещё нет, и ответы в кеш не идут
function Ground.worldBuilt()
	built = true
end

-- Замки могли перестроить между матчами: высоты меряются заново
function Ground.forget()
	table.clear(cache)
end

function Ground.y(x, z)
	local base = Geo.walkHeight(x, z)
	if not ready then
		local world = built and workspace:FindFirstChild("World")
		local roads = world and world:FindFirstChild("Roads")
		if not roads then
			return base
		end
		params.FilterDescendantsInstances = { workspace.Terrain, roads }
		ready = true
	end
	local key = math.floor(x * 2) * 100000 + math.floor(z * 2)
	local y = cache[key]
	if y == nil then
		local hit = workspace:Raycast(Vector3.new(x, base + 30, z), Vector3.new(0, -60, 0), params)
		y = hit and math.max(base, math.min(hit.Position.Y, base + 8)) or base
		cache[key] = y
	end
	return y
end

return Ground
