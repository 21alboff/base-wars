-- ModuleScript "LightDirector" -> StarterPlayerScripts.Client
-- Свет у этого игрока: профили Shared.LightProfiles. Другие игроки изменений не видят.
--   LightDirector.use("Kingdom") — вошли на базу расы;  LightDirector.use(nil) — вернулись в лобби или в бой.
-- Профиль встаёт целиком в том же кадре: игрока переносит мгновенно, и плавный переход выглядел бы на новом
-- месте чужим светом, а на слабом устройстве тянулся бы секундами.
-- Сам следит за лёгкой графикой (берёт Lite из профиля) и за картинками неба: пока они не загрузились,
-- берёт NoSky, чтобы свет и дымка не зависели от неба прежнего места.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LightProfiles = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LightProfiles"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local LightDirector = {}

local RETRIES = { 2, 5, 15, 40 } -- через сколько секунд снова пробовать картинки неба

local current = "Lobby"
local skyState = {} -- [имя неба] = "loading" | "ok" | "failed"
local skyShown = nil -- какое небо и в каком состоянии сейчас стоит
local pulse = 0

-- Дымка берёт цвет у неба и после смены картинок может держать цвет прежнего. Переключение CelestialBodiesShown
-- заставляет движок пересчитать её (на один кадр пропадает солнце). Второй раз — если картинки пришли чуть позже.
local function refreshSky()
	pulse += 1
	local mine = pulse
	task.spawn(function()
		for try = 1, 2 do
			if try > 1 then
				task.wait(0.3)
			end
			local sky = LightProfiles.object("BaseWarsSky")
			if mine ~= pulse or not sky then
				return
			end
			sky.CelestialBodiesShown = false
			RunService.Heartbeat:Wait()
			sky.CelestialBodiesShown = true
		end
	end)
end

local function show()
	local sky = LightProfiles.get(current).Sky
	local state = skyState[sky]
	-- в лобби небо лежит в самом файле игры: замену ставим, только если оно точно не загрузилось
	local noSky = state == "failed" or (state ~= "ok" and current ~= "Lobby")
	LightProfiles.apply(LightProfiles.get(current, { lite = LiteMode.isOn(), noSky = noSky }))
	local now = sky .. tostring(state)
	if skyShown ~= now then
		skyShown = now
		refreshSky()
	end
end

-- Загрузить картинки неба. Возвращает true или false и строку с тем, что не загрузилось.
-- Просим через ImageLabel, а не строками: для строк PreloadAsync часто сообщает о неудаче, которой не было.
-- Номер в ответе сверяем по цифрам: движок может вернуть адрес в другом виде.
local function tryLoad(name)
	local list, seen = {}, {}
	for _, id in pairs(LightProfiles.SKIES[name]) do
		local image = Instance.new("ImageLabel")
		image.Image = "rbxassetid://" .. id
		table.insert(list, image)
	end
	pcall(function()
		ContentProvider:PreloadAsync(list, function(content, status)
			seen[string.match(tostring(content), "(%d+)%D*$") or ""] = status
		end)
	end)
	local bad = {}
	for _, image in ipairs(list) do
		local id = string.match(image.Image, "%d+")
		local status = seen[id]
		if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
			local ok, final = pcall(ContentProvider.GetAssetFetchStatus, ContentProvider, image.Image)
			if not (ok and final == Enum.AssetFetchStatus.Success) then
				table.insert(bad, id .. " " .. tostring(status))
			end
		end
		image:Destroy()
	end
	return #bad == 0, table.concat(bad, ", ")
end

-- Проверка картинок неба: неудача видна и в консоли разработчика (в игре набрать в чате /console)
local function checkSky(name)
	if skyState[name] then
		return
	end
	skyState[name] = "loading"
	local function set(state)
		skyState[name] = state
		if LightProfiles.get(current).Sky == name then
			show()
		end
	end
	task.spawn(function()
		for try = 0, #RETRIES do
			if try > 0 then
				task.wait(RETRIES[try])
			end
			local ok, why = tryLoad(name)
			if ok then
				set("ok")
				return
			end
			-- одна неудача бывает случайной: замену и предупреждение — после второй подряд
			if try > 0 and skyState[name] ~= "failed" then
				warn("Свет: картинки неба " .. name .. " не загрузились, показываю свет без них (" .. why .. ")")
				set("failed")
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
	show()
end

function LightDirector.current()
	return current
end

function LightDirector.start()
	LiteMode.Changed:Connect(show)
	checkSky(LightProfiles.get(current).Sky)
	-- небо баз качаем заранее, ещё в лобби: к переносу оно уже на устройстве
	for name in pairs(LightProfiles.SKIES) do
		checkSky(name)
	end
end

return LightDirector
