-- ModuleScript "LobbySurface" -> Visuals
-- Свои рисованные материалы площади лобби (tools/textures): брусчатка, тёсаный камень, бут со мхом,
-- облезлая штукатурка, черепица, доски. Сами материалы лежат в MaterialService (assets/materials), здесь они только
-- назначаются деталям. Остальная игра остаётся на встроенных материалах: общая замена не включается.
-- MeshPart не трогаем: у HD-моделей своя текстура. Нет материала в MaterialService — деталь выглядит как раньше.

local LobbySurface = {}

-- встроенный материал -> { свой материал, наименьшая вторая по величине сторона детали }.
-- На тонких карнизах и балясинах крупная кладка выглядит нарезкой, там остаётся встроенный камень.
local SKIN = {
	Pavement = { "LobbyPaving", 0 },
	Cobblestone = { "LobbyRubble", 2.5 },
	Limestone = { "LobbyAshlar", 5 },
	Plaster = { "LobbyPlaster", 0 },
	ClayRoofTiles = { "LobbyRoof", 0 },
	Slate = { "LobbySlateRoof", 0 },
	WoodPlanks = { "LobbyPlanks", 0 },
}

-- На стоячем цилиндре (ствол башни, шатёр) картинка лежит на боку, поэтому для него есть повёрнутый набор
local TURN = { LobbyAshlar = true, LobbyRoof = true, LobbySlateRoof = true }

local function middle(v)
	return v.X + v.Y + v.Z - math.max(v.X, v.Y, v.Z) - math.min(v.X, v.Y, v.Z)
end

-- Имя своего материала для детали или nil
function LobbySurface.pick(part)
	local skin = SKIN[part.Material.Name]
	if skin and not part:IsA("MeshPart") and middle(part.Size) >= skin[2] then
		local upright = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder and math.abs(part.CFrame.RightVector.Y) > 0.9
		return upright and TURN[skin[1]] and skin[1] .. "Turn" or skin[1]
	end
	return nil
end

function LobbySurface.apply(model)
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local name = LobbySurface.pick(d)
			if name then
				d.MaterialVariant = name
				n += 1
			end
		end
	end
	return n
end

return LobbySurface
