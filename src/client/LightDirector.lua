-- ModuleScript "LightDirector" -> StarterPlayerScripts.Client
-- Свет у этого игрока: профили Shared.LightProfiles с плавным переходом. Другие игроки изменений не видят.
--   LightDirector.use("Kingdom") — вошли на базу расы;  LightDirector.use(nil) — вернулись в лобби или в бой.
-- Сам следит за лёгкой графикой (берёт Lite из профиля) и за картинками неба: если они не загрузились,
-- берёт NoSky, чтобы закат остался тёплым и под обычным небом Roblox.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local LightProfiles = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LightProfiles"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local LightDirector = {}

local FADE = 1.2
local RETRIES = { 5, 15, 40 } -- через сколько секунд снова пробовать картинки неба

local current = "Lobby"
local skyState = {} -- [имя неба] = "loading" | "ok" | "failed"
local tweens = {}

local function show(fade)
	local base = LightProfiles.get(current)
	local p = LightProfiles.get(current, { lite = LiteMode.isOn(), noSky = skyState[base.Sky] == "failed" })
	for _, t in ipairs(tweens) do
		t:Cancel()
	end
	table.clear(tweens)
	if fade <= 0 then
		LightProfiles.apply(p)
		return
	end
	pcall(LightProfiles.setSky, p.Sky)
	local goals = {}
	for field, where in pairs(LightProfiles.FIELDS) do
		local o = p[field] ~= nil and LightProfiles.object(where[1])
		if o then
			if field == "Stars" or field == "ClockTime" or field == "Latitude" then
				-- время ставим сразу: иначе солнце на глазах пробегает по небу
				pcall(function()
					o[where[2]] = p[field]
				end)
			else
				goals[o] = goals[o] or {}
				goals[o][where[2]] = LightProfiles.value(field, p[field])
			end
		end
	end
	for o, goal in pairs(goals) do
		local ok, t = pcall(TweenService.Create, TweenService, o, TweenInfo.new(fade, Enum.EasingStyle.Sine), goal)
		if ok then
			table.insert(tweens, t)
			t:Play()
		end
	end
end

local function tryLoad(name)
	local ids = LightProfiles.SKIES[name]
	local want, good = {}, 0
	for _, id in pairs(ids) do
		table.insert(want, "rbxassetid://" .. id)
	end
	local seen = {}
	pcall(function()
		ContentProvider:PreloadAsync(want, function(id, status)
			seen[id] = status
		end)
	end)
	for _, id in ipairs(want) do
		if seen[id] == Enum.AssetFetchStatus.Success then
			good += 1
		end
	end
	return good == #want
end

-- Проверка картинок неба: неудача видна и в консоли разработчика (в игре набрать в чате /console)
local function checkSky(name)
	if skyState[name] then
		return
	end
	skyState[name] = "loading"
	task.spawn(function()
		for try = 0, #RETRIES do
			if try > 0 then
				task.wait(RETRIES[try])
			end
			if tryLoad(name) then
				local late = skyState[name] == "failed"
				skyState[name] = "ok"
				if late then
					show(FADE)
				end
				return
			end
			if skyState[name] ~= "failed" then
				skyState[name] = "failed"
				warn("Свет: картинки неба " .. name .. " не загрузились, показываю закат без них")
				show(FADE)
			end
		end
	end)
end

function LightDirector.use(name)
	name = name or "Lobby"
	if name == current then
		return
	end
	current = name
	show(FADE)
	checkSky(LightProfiles.get(name).Sky)
end

function LightDirector.current()
	return current
end

function LightDirector.start()
	LiteMode.Changed:Connect(function()
		show(0)
	end)
	checkSky(LightProfiles.get(current).Sky)
end

return LightDirector
