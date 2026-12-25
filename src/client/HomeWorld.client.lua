-- LocalScript "HomeWorld" -> StarterPlayerScripts.Client
-- Свет, живность и погода своей базы: включаются только у игрока, который стоит на базе, и только пока он там.
-- Сервер ставит игроку атрибуты HomeRace и HomeOrigin (Server.HomeBase). Свет — LightDirector (профиль с именем расы),
-- живность и погода — HomeLife.<Раса>Life. Как это устроено: docs/home-worlds.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HomeWorlds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HomeWorlds"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local LightDirector = require(script.Parent:WaitForChild("LightDirector"))
local HomeLife = require(script.Parent:WaitForChild("HomeLife"))
local player = Players.LocalPlayer

local function light(name)
	local ok, err = pcall(LightDirector.use, name)
	if not ok then
		warn("Свет базы: " .. tostring(err))
	end
end

local stopLife = nil
local shown = nil -- что включено: раса, место и лёгкая графика
local lit = nil -- база, свет которой стоит: { name, origin, radius }

local function stop()
	shown = nil
	if stopLife then
		local ok, err = pcall(stopLife)
		if not ok then
			warn("Живность базы: " .. tostring(err))
		end
		stopLife = nil
	end
end

local function on(race, origin, key)
	local land = HomeWorlds.get(race)
	-- свет первым: живность и погода собираются дольше, а кадр после переноса должен быть уже правильным
	local name = not land.classic and race or nil
	light(name)
	lit = { name = name, origin = origin, radius = land.radius }
	stop()
	shown = key
	if land.classic then
		return
	end
	local start = HomeLife[race]
	if start then
		local ok, result = pcall(start, { origin = origin, land = land, lite = LiteMode.isOn() })
		if ok then
			stopLife = result
		else
			warn("Живность базы: " .. tostring(result))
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
local function thinAll()
	for _, d in ipairs(bases:GetDescendants()) do
		thin(d)
	end
end
LiteMode.Changed:Connect(thinAll)
if LiteMode.isOn() then
	thinAll() -- на телефоне лёгкая графика включена сразу, а часть деталей могла прийти раньше этого скрипта
end

-- Проверяем место героя, а не только атрибут: пока идёт перенос (до 5 секунд), игрок ещё стоит на старом месте.
-- Поэтому свет базы включается в кадре прибытия, а свет лобби — в кадре, когда герой базу покинул.
local function near(root, origin, radius)
	local d = root.Position - origin.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude < radius + 40
end

local function check()
	local race, origin = player:GetAttribute("HomeRace"), player:GetAttribute("HomeOrigin")
	local home = type(race) == "string" and typeof(origin) == "CFrame"
	if not home and shown then
		stop()
	end
	local root = player.Character and player.Character.PrimaryPart
	if not root then
		return
	end
	if home and near(root, origin, HomeWorlds.get(race).radius) then
		local key = race .. tostring(origin.Position) .. tostring(LiteMode.isOn())
		if shown ~= key then
			on(race, origin, key)
		end
	elseif lit and not near(root, lit.origin, lit.radius) then
		-- гасим только свой свет: из замка можно попасть сразу на Арену, и её свет к этому кадру уже стоит
		if lit.name and LightDirector.current() == lit.name then
			light(nil)
		end
		lit = nil
		stop()
	end
end

while true do
	check()
	RunService.PreRender:Wait() -- до отрисовки: чужой свет не попадает ни в один кадр
end
