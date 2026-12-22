-- База Детей Полуночи: пещера. Холодный полумрак, небо почти не светит, картинку держат свечи, кристаллы и призрак.
-- Свет в пещере дают свои PointLight; здесь только фон, чтобы тёмные углы читались.
return {
	Sky = "Storm",
	ClockTime = 0,
	Brightness = 0.6,
	Ambient = { 58, 68, 104 },
	OutdoorAmbient = { 62, 74, 112 },
	SunColor = { 150, 176, 255 },
	SkyLight = 0.15,
	SkyReflect = 0.3,
	ShadowSoftness = 0.5,
	AtmosphereDensity = 0.42,
	AtmosphereOffset = 0,
	AtmosphereHaze = 2.4,
	AtmosphereGlare = 0,
	AtmosphereColor = { 72, 92, 142 },
	AtmosphereDecay = { 34, 40, 74 },
	Contrast = 0.2,
	Saturation = 0.08,
	Tint = { 222, 232, 255 },
	Bloom = 0.9,
	BloomThreshold = 1.4, -- в темноте ничего не выгорает, поэтому светиться может больше
	BloomSize = 24,
	SunRays = 0,
	SunSize = 0,
	Clouds = 0,
	-- на телефоне факелы и кристаллы не освещают стены: фон заметно светлее
	Lite = {
		Brightness = 1,
		Ambient = { 104, 116, 156 },
		OutdoorAmbient = { 112, 126, 168 },
		Contrast = 0.14,
	},
	NoSky = { SkyLight = 0, SkyReflect = 0 },
}
