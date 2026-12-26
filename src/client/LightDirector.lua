-- ModuleScript "LightDirector" -> StarterPlayerScripts.Client
-- Свет у этого игрока: профили Shared.LightProfiles. Другие игроки изменений не видят.
--   LightDirector.use("Kingdom") — вошли на базу расы;  LightDirector.use(nil) — вернулись в лобби или в бой.
-- Профиль встаёт целиком в том же кадре: игрока переносит мгновенно, и плавный переход выглядел бы на новом
-- месте чужим светом, а на слабом устройстве тянулся бы секундами.
-- Сам следит за лёгкой графикой (берёт Lite из профиля) и за картинками неба: пока они не загрузились,
-- берёт NoSky, чтобы свет и дымка не зависели от неба прежнего места.

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LightProfiles = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LightProfiles"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local LightDirector = {}

local RETRIES = { 2, 5, 15, 40 } -- через сколько секунд снова пробовать картинки неба

local current = "Lobby"
local skyState = {} -- [имя неба] = "loading" | "ok" | "failed"
local skyShown = "Sunsetfalse" -- какое небо стоит и загружены ли его картинки
local veiled = false -- вместо дымки стоит туман
local veil = 0 -- номер последней подмены дымки
local air = nil -- наша Atmosphere, пока она снята

-- Roblox пересчитывает цвет дымки и свет от нового неба не сразу, а по частям, около сотни кадров: всё это время
-- даль окрашена прежним небом (замер на базе Лотоса: 17 секунд при 6 кадрах в секунду). Поэтому на это время
-- вместо Atmosphere стоит простой туман Lighting.Fog: он цвета неба не берёт. Свет от неба тоже выключен.
local VEIL_FRAMES = 130
local VEIL_SECONDS = 30 -- дольше не держим ни при какой частоте кадров
-- Туман темнее дымки, поэтому дымка встаёт в его цвете и за это время доходит до своего; вместе с ней прибывает свет неба
local EASE_FRAMES, EASE_SECONDS = 90, 1.5
local shownProfile = nil -- профиль, который стоит сейчас
local dusk = 0 -- насколько стемнело (LightDirector.dusk)

local DARK, DARK_OUT = Color3.fromRGB(20, 24, 44), Color3.fromRGB(14, 18, 36)
local function shade()
	local p, k = shownProfile, dusk
	if not p then
		return
	end
	Lighting.Brightness = p.Brightness * (1 - 0.93 * k)
	Lighting.ExposureCompensation = (p.Exposure or 0) - 0.7 * k
	Lighting.Ambient = LightProfiles.value("Ambient", p.Ambient):Lerp(DARK, k)
	Lighting.OutdoorAmbient = LightProfiles.value("OutdoorAmbient", p.OutdoorAmbient):Lerp(DARK_OUT, k)
	if not veiled then
		Lighting.EnvironmentDiffuseScale = p.SkyLight * (1 - 0.9 * k)
		Lighting.EnvironmentSpecularScale = p.SkyReflect * (1 - 0.9 * k)
	end
end

local function restoreAir()
	if air then
		air.Parent = Lighting
		air = nil
	end
	Lighting.FogEnd = 100000
end

local function hideAir(profile)
	air = LightProfiles.object("BaseWarsAtmosphere")
	if air then
		air.Parent = nil
	end
	local color = LightProfiles.value("AtmosphereColor", profile.AtmosphereColor)
	Lighting.FogColor = color:Lerp(LightProfiles.value("AtmosphereDecay", profile.AtmosphereDecay), 0.5)
	Lighting.FogStart = 60
	Lighting.FogEnd = 420 / math.max(profile.AtmosphereDensity, 0.1)
	Lighting.EnvironmentDiffuseScale = 0
	Lighting.EnvironmentSpecularScale = 0
end

-- Плавно перейти от тумана к дымке. alive() — эта подмена ещё последняя
local function easeAir(alive)
	local from = Lighting.FogColor
	local started, frames, k = os.clock(), 0, 0
	while k < 1 and alive() do
		frames += 1
		k = math.min(1, math.max(frames / EASE_FRAMES, (os.clock() - started) / EASE_SECONDS))
		local p, s = shownProfile, k * k * (3 - 2 * k)
		local o = LightProfiles.object("BaseWarsAtmosphere")
		if o then
			o.Color = from:Lerp(LightProfiles.value("AtmosphereColor", p.AtmosphereColor), s)
			o.Decay = from:Lerp(LightProfiles.value("AtmosphereDecay", p.AtmosphereDecay), s)
		end
		Lighting.EnvironmentDiffuseScale = p.SkyLight * s
		Lighting.EnvironmentSpecularScale = p.SkyReflect * s
		if k < 1 then
			RunService.Heartbeat:Wait()
		end
	end
end

local function show()
	local sky = LightProfiles.get(current).Sky
	local state = skyState[sky]
	-- в лобби небо лежит в самом файле игры: замену ставим, только если оно точно не загрузилось
	local noSky = state == "failed" or (state ~= "ok" and current ~= "Lobby")
	local profile = LightProfiles.get(current, { lite = LiteMode.isOn(), noSky = noSky })
	restoreAir()
	LightProfiles.apply(profile)
	shownProfile = profile
	-- новое небо или его картинки только что пришли: пересчёт начинается заново
	local now = sky .. tostring(state == "ok")
	local fresh = skyShown ~= now
	if fresh then
		skyShown = now
		veil += 1
		veiled = current ~= "Lobby" -- закат в лобби встаёт сразу, его не подменяем
	end
	if veiled then
		hideAir(profile)
	end
	if dusk > 0 then
		shade()
	end
	if fresh and veiled then
		local mine, started = veil, os.clock()
		task.spawn(function()
			local frames = 0
			while mine == veil and frames < VEIL_FRAMES and os.clock() - started < VEIL_SECONDS do
				RunService.Heartbeat:Wait()
				frames += 1
			end
			if mine == veil then
				veiled = false
				show()
				easeAir(function()
					return mine == veil
				end)
			end
		end)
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

-- Ненадолго стемнело поверх профиля: k от 0 (как в профиле) до 1. Выход ходячего города, потом обязательно вернуть 0
function LightDirector.dusk(k)
	k = math.clamp(k, 0, 1)
	if k ~= dusk then
		dusk = k
		shade()
	end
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
