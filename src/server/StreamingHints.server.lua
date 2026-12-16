-- Script "StreamingHints" -> ServerScriptService.Server
-- Подгрузка мира по частям (Workspace.StreamingEnabled в default.project.json). Телефон держит только ближнюю
-- часть карты, а при нехватке памяти выгружает дальнюю: так игра не вылетает на слабых устройствах.
-- Этот скрипт говорит движку, какие модели нельзя дробить или выгружать:
--   Gate (створки ворот)          — всегда у игрока: клиент сам поднимает их перед своим игроком (GateDoors)
--   модели с атрибутом Interior   — приходят целиком: стены, пол, дверь и мебель комнаты вместе (Interiors)
--   Spinner (мельницы)            — приходят целиком: клиент крутит лопасти вокруг оси Hub (Ambience)
--   модели с атрибутом UnitId     — бойцов ставит BattleServer (Persistent), здесь не трогаем
-- Замки рас вдали показываются упрощённой оболочкой (LevelOfDetail = StreamingMesh), когда их детали выгружены.

local CollectionService = game:GetService("CollectionService")

local function set(model, prop, value)
	pcall(function()
		model[prop] = value
	end)
end

local function hint(d)
	if not d:IsA("Model") then
		return
	end
	if d.Name == "Gate" then
		set(d, "ModelStreamingMode", Enum.ModelStreamingMode.Persistent)
	elseif d.Name == "Spinner" or d:GetAttribute("Interior") or CollectionService:HasTag(d, "HDInterior") then
		set(d, "ModelStreamingMode", Enum.ModelStreamingMode.Atomic)
	end
	if d.Parent and d.Parent.Name == "World" and string.match(d.Name, "^Castle%d$") then
		set(d, "LevelOfDetail", Enum.ModelLevelOfDetail.StreamingMesh)
	end
end

-- Атрибуты и метки ставятся сразу после создания модели, поэтому смотрим на неё в конце кадра
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Model") then
		task.defer(hint, d)
	end
end)
for _, d in ipairs(workspace:GetDescendants()) do
	hint(d)
end
