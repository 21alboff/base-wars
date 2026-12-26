-- ModuleScript "TreeTrunks" -> ServerScriptService
-- Стволы деревьев на карте: героя, выстрелы и рывки останавливают, а существа и скелеты идут сквозь них.
-- Существа шагают к цели по прямой и деревья не обходят, поэтому иначе застревали бы. Солдаты и бот-герой
-- двигаются без физики, их стволы не касаются. Рывок кабана ствол останавливает: это считает Shared.Sight.
local PhysicsService = game:GetService("PhysicsService")

local TreeTrunks = {}

local TRUNK, WALKER = "TreeTrunks", "Walkers"

for _, name in ipairs({ TRUNK, WALKER }) do
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end
PhysicsService:CollisionGroupSetCollidable(TRUNK, WALKER, false)

-- Деталь — ствол дерева
function TreeTrunks.trunk(part)
	part.Name = "Trunk"
	part.CollisionGroup = TRUNK
	return part
end

-- Невидимая преграда на месте столба или камня. Одна и та же, простая стоит модель или подробная: иначе на сервере, куда
-- модели опоздали, камень твёрдый, а на соседнем сквозь него проходят (отчёт dot 339)
function TreeTrunks.ghost(part)
	part.Transparency = 1
	part.CastShadow = false
	part.CanCollide, part.CanQuery = true, true
	return TreeTrunks.trunk(part)
end

-- Модель ходит сквозь стволы. Звать, когда все её детали уже на месте
function TreeTrunks.walker(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CollisionGroup = WALKER
		end
	end
end

-- Луч с такими параметрами стволов не замечает (поиск земли под существом)
function TreeTrunks.skip(params)
	params.CollisionGroup = WALKER
end

return TreeTrunks
