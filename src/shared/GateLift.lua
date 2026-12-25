-- ModuleScript "GateLift" -> ReplicatedStorage.Shared
-- Движение створки ворот. Она из трёх секций внахлёст: нижняя (корень модели) при подъёме заезжает за Middle и Upper,
-- поэтому над стеной ничего не торчит, хотя проём высокий. Места каждой секции — её атрибуты ClosedCFrame и
-- OpenCFrame (у нижней они на самой модели), ставит их Visuals.buildGates.
local TweenService = game:GetService("TweenService")

local GateLift = {}

local function sections(model)
	local list = { { part = model.PrimaryPart, at = model } }
	for _, name in ipairs({ "Middle", "Upper" }) do
		local part = model:FindFirstChild(name)
		if part then
			table.insert(list, { part = part, at = part })
		end
	end
	return list
end

-- Сразу поставить створку открытой или закрытой
function GateLift.set(model, open)
	for _, s in ipairs(sections(model)) do
		local cf = s.at:GetAttribute(open and "OpenCFrame" or "ClosedCFrame")
		if s.part and cf then
			s.part.CFrame = cf
		end
	end
end

-- Довести до места секции, которые стоят не там: часть створки могла подгрузиться уже после движения
function GateLift.keep(model, open)
	for _, s in ipairs(sections(model)) do
		local cf = s.at:GetAttribute(open and "OpenCFrame" or "ClosedCFrame")
		if s.part and cf and (s.part.Position - cf.Position).Magnitude > 0.05 then
			s.part.CFrame = cf
		end
	end
end

-- Плавно открыть или закрыть. Возвращает список движений: их можно остановить через GateLift.stop.
function GateLift.play(model, open, info)
	local tweens = {}
	for _, s in ipairs(sections(model)) do
		local cf = s.at:GetAttribute(open and "OpenCFrame" or "ClosedCFrame")
		if s.part and cf then
			local t = TweenService:Create(s.part, info, { CFrame = cf })
			table.insert(tweens, t)
			t:Play()
		end
	end
	return tweens
end

function GateLift.stop(tweens)
	for _, t in ipairs(tweens or {}) do
		t:Cancel()
	end
end

return GateLift
