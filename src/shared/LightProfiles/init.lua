-- ModuleScript "LightProfiles" -> ReplicatedStorage.Shared
-- Профили света: Lobby (площадь лобби и поле боя) по одному на базу каждой расы и три у Арены. Памятка — docs/lighting.md.
-- Модуль профиля возвращает только то, чем отличается от Lobby. Поле Lite — отличия в лёгкой графике (телефон),
-- поле NoSky — отличия, если картинки неба не загрузились.
-- Lobby ставит сервер (TerrainGen.applyLighting), остальные — LightDirector у одного игрока.

local LightProfiles = {}

local PROFILES = {
	Lobby = require(script:WaitForChild("Lobby")),
	Kingdom = require(script:WaitForChild("Kingdom")),
	Midnight = require(script:WaitForChild("Midnight")),
	Temple = require(script:WaitForChild("Temple")),
	Pirates = require(script:WaitForChild("Pirates")),
	Hypogeum = require(script:WaitForChild("Hypogeum")), -- подземелье Арены
	Arena = require(script:WaitForChild("Arena")),
	ArenaNight = require(script:WaitForChild("ArenaNight")), -- бой с могильщиком
}

-- Картинки неба (tools/sky/make_sky.py): стороны, верх, низ. Sunset прописан ещё и в default.project.json,
-- чтобы небо было в самом файле игры, а не появлялось из скрипта.
LightProfiles.SKIES = {
	Sunset = { side = 97587786334418, up = 82986685108174, down = 83461833870539 },
	Storm = { side = 80608299340125, up = 137916394793199, down = 112528742852755 },
	Moon = { side = 83713187457492, up = 80185444227807, down = 84682020988228 },
}

-- Куда ложится каждое поле профиля: { объект, свойство }. Объекты с этими именами лежат в Lighting,
-- облака — в Terrain. Чего здесь нет, того профиль не меняет: тени и включение эффектов ведёт LiteMode.
LightProfiles.FIELDS = {
	ClockTime = { "Lighting", "ClockTime" },
	Latitude = { "Lighting", "GeographicLatitude" }, -- с какой стороны солнце: 38 — сбоку (-x), -53 — прямо спереди (-z)
	Brightness = { "Lighting", "Brightness" },
	Exposure = { "Lighting", "ExposureCompensation" },
	Ambient = { "Lighting", "Ambient", true },
	OutdoorAmbient = { "Lighting", "OutdoorAmbient", true },
	SunColor = { "Lighting", "ColorShift_Top", true },
	SkyLight = { "Lighting", "EnvironmentDiffuseScale" },
	SkyReflect = { "Lighting", "EnvironmentSpecularScale" },
	ShadowSoftness = { "Lighting", "ShadowSoftness" },
	AtmosphereDensity = { "BaseWarsAtmosphere", "Density" },
	AtmosphereOffset = { "BaseWarsAtmosphere", "Offset" },
	AtmosphereHaze = { "BaseWarsAtmosphere", "Haze" },
	AtmosphereGlare = { "BaseWarsAtmosphere", "Glare" },
	AtmosphereColor = { "BaseWarsAtmosphere", "Color", true },
	AtmosphereDecay = { "BaseWarsAtmosphere", "Decay", true },
	Contrast = { "BaseWarsColor", "Contrast" },
	Saturation = { "BaseWarsColor", "Saturation" },
	Tint = { "BaseWarsColor", "TintColor", true },
	Bloom = { "BaseWarsBloom", "Intensity" },
	BloomSize = { "BaseWarsBloom", "Size" },
	BloomThreshold = { "BaseWarsBloom", "Threshold" },
	SunRays = { "BaseWarsSunRays", "Intensity" },
	SunSize = { "BaseWarsSky", "SunAngularSize" },
	MoonSize = { "BaseWarsSky", "MoonAngularSize" },
	Stars = { "BaseWarsSky", "StarCount" },
	Clouds = { "BaseWarsClouds", "Cover" },
	CloudsDensity = { "BaseWarsClouds", "Density" },
	CloudsColor = { "BaseWarsClouds", "Color", true },
}
LightProfiles.CLASSES = {
	BaseWarsSky = "Sky",
	BaseWarsAtmosphere = "Atmosphere",
	BaseWarsColor = "ColorCorrectionEffect",
	BaseWarsBloom = "BloomEffect",
	BaseWarsSunRays = "SunRaysEffect",
	BaseWarsClouds = "Clouds",
}

local function merge(into, from)
	for key, value in pairs(from or {}) do
		if key ~= "Lite" and key ~= "NoSky" then
			into[key] = value
		end
	end
end

-- Полный набор значений профиля. opts.lite — лёгкая графика, opts.noSky — картинки неба не загрузились
function LightProfiles.get(name, opts)
	opts = opts or {}
	local base = PROFILES.Lobby
	local own = PROFILES[name or "Lobby"] or base
	local out = {}
	merge(out, base)
	merge(out, own)
	if opts.lite then
		merge(out, own.Lite)
	end
	if opts.noSky then
		merge(out, own.NoSky or base.NoSky)
	end
	return out
end

-- Объект света по имени из FIELDS; create — создать, если его ещё нет
function LightProfiles.object(name, create)
	local Lighting = game:GetService("Lighting")
	if name == "Lighting" then
		return Lighting
	end
	local parent = name == "BaseWarsClouds" and workspace.Terrain or Lighting
	local o = parent:FindFirstChild(name)
	if not o and create then
		o = Instance.new(LightProfiles.CLASSES[name])
		o.Name = name
		o.Parent = parent
	end
	return o
end

-- Значение поля в том виде, в каком его ждёт Roblox
function LightProfiles.value(field, v)
	return LightProfiles.FIELDS[field][3] and Color3.fromRGB(v[1], v[2], v[3]) or v
end

function LightProfiles.setSky(name)
	local ids = LightProfiles.SKIES[name]
	local sky = ids and LightProfiles.object("BaseWarsSky", true)
	if not sky then
		return
	end
	local side = "rbxassetid://" .. ids.side
	for _, face in ipairs({ "SkyboxFt", "SkyboxBk", "SkyboxLf", "SkyboxRt" }) do
		sky[face] = side
	end
	sky.SkyboxUp = "rbxassetid://" .. ids.up
	sky.SkyboxDn = "rbxassetid://" .. ids.down
end

-- Поставить профиль сразу, без перехода
function LightProfiles.apply(profile, create)
	pcall(LightProfiles.setSky, profile.Sky)
	for field, where in pairs(LightProfiles.FIELDS) do
		-- одно незнакомое движку свойство не должно оставить игру без остального света
		pcall(function()
			local o = LightProfiles.object(where[1], create)
			if o and profile[field] ~= nil then
				o[where[2]] = LightProfiles.value(field, profile[field])
			end
		end)
	end
end

return LightProfiles
