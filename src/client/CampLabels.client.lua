-- LocalScript "CampLabels" -> StarterPlayerScripts.Client
-- Надпись над лагерем (номер, название, уровень героя) видна только рядом с ним и только у одного, ближайшего
-- лагеря: раньше надписи всех лагерей были видны через полкарты и ложились друг на друга (снимок ilias с телефона).
-- Сквозь стены она не проходит: сервер ставит метку без AlwaysOnTop (Creeps, buildMarker).
-- Enabled не трогаем: им сервер прячет метку зачищенного лагеря. Скрываем через MaxDistance.

local Players = game:GetService("Players")

local NEAR = 60 -- от героя до лагеря, без высоты
local KEEP = 1.15 -- показанной надписи запас, чтобы на границе она не мигала
local SHOWN, HIDDEN = 150, 1 -- MaxDistance от камеры; 0 означал бы «без предела»
local STEP = 0.2

local player = Players.LocalPlayer
local current -- метка, чья надпись показана

local function step()
	local folder = workspace:FindFirstChild("Creeps")
	if not folder then
		return
	end
	local character = player.Character
	local hero = character and character:FindFirstChild("HumanoidRootPart")
	local best, bestDist
	local guis = {}
	for _, m in ipairs(folder:GetChildren()) do
		local gui = m.Name == "CampMarker" and m:FindFirstChildOfClass("BillboardGui")
		if gui then
			guis[m] = gui
			if hero and gui.Enabled then
				local d = m.Position - hero.Position
				local dist = Vector3.new(d.X, 0, d.Z).Magnitude
				if m == current then
					dist /= KEEP
				end
				if dist <= NEAR and (not best or dist < bestDist) then
					best, bestDist = m, dist
				end
			end
		end
	end
	current = best
	for m, gui in pairs(guis) do
		local want = m == best and SHOWN or HIDDEN
		if gui.MaxDistance ~= want then
			gui.MaxDistance = want
		end
	end
end

while true do
	step()
	task.wait(STEP)
end
