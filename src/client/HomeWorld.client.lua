-- LocalScript "HomeWorld" -> StarterPlayerScripts.Client
-- Свет, живность и погода своей базы: включаются только у игрока, который стоит на базе, и только пока он там.
-- Сервер ставит игроку атрибуты HomeRace и HomeOrigin (Server.HomeBase). Свет — LightDirector (профиль с именем расы),
-- живность и погода — HomeLife.<Раса>Life. Как это устроено: docs/home-worlds.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HomeWorlds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HomeWorlds"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local HomeLife = require(script.Parent:WaitForChild("HomeLife"))
local player = Players.LocalPlayer

local function light(name)
	local mod = script.Parent:FindFirstChild("LightDirector")
	if mod then
		local ok, err = pcall(function()
			require(mod).use(name)
		end)
		if not ok then
			warn("Свет базы: " .. tostring(err))
		end
	end
end

local stopLife = nil
local shown = nil -- что включено: раса, место и лёгкая графика

local function off(keepLight)
	if stopLife then
		local ok, err = pcall(stopLife)
		if not ok then
			warn("Живность базы: " .. tostring(err))
		end
		stopLife = nil
	end
	if shown and not keepLight then
		light(nil)
	end
	shown = nil
end

local function on(race, origin, key)
	off(true)
	shown = key
	local land = HomeWorlds.get(race)
	if land.classic then
		light(nil)
		return
	end
	light(race)
	local start = HomeLife[race]
	if start then
		local ok, stop = pcall(start, { origin = origin, land = land, lite = LiteMode.isOn() })
		if ok then
			stopLife = stop
		else
			warn("Живность базы: " .. tostring(stop))
		end
	end
end

------------------------------------------------------------------
-- Мелочь вдали (папки FarDetail) в лёгкой графике не рисуется, как в лобби
------------------------------------------------------------------
local function thin(d)
	if (d:IsA("BasePart") or d:IsA("Decal")) and d:FindFirstAncestor("FarDetail") then
		d.LocalTransparencyModifier = LiteMode.isOn() and 1 or 0
	end
end
local bases = workspace:WaitForChild("HomeBases")
bases.DescendantAdded:Connect(function(d)
	if LiteMode.isOn() then
		thin(d)
	end
end)
LiteMode.Changed:Connect(function()
	for _, d in ipairs(bases:GetDescendants()) do
		thin(d)
	end
end)

-- Проверяем место героя, а не только атрибут: пока идёт перенос, игрок ещё смотрит на лобби
local function check()
	local race, origin = player:GetAttribute("HomeRace"), player:GetAttribute("HomeOrigin")
	if type(race) ~= "string" or typeof(origin) ~= "CFrame" then
		if shown then
			off()
		end
		return
	end
	local root = player.Character and player.Character.PrimaryPart
	if not root then
		return
	end
	local d = root.Position - origin.Position
	local inside = Vector3.new(d.X, 0, d.Z).Magnitude < HomeWorlds.get(race).radius + 40
	local key = race .. tostring(origin.Position) .. tostring(LiteMode.isOn())
	if inside and shown ~= key then
		on(race, origin, key)
	elseif not inside and shown then
		off()
	end
end

while true do
	check()
	task.wait(0.2)
end
