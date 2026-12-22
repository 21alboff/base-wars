-- База Детей Полуночи: пещера. Холодный полумрак, небо почти не светит, картинку держат фонари, кристаллы и призрак.
-- Свет в пещере дают свои PointLight; здесь фон и косой лунный свет: свод тени не бросает, поэтому луна лепит рельеф
-- стен, врат и крепости.
return {
	Sky = "Storm",
	ClockTime = 3, -- луна сбоку: видны грани породы, тени ложатся по площади
	Brightness = 1.2,
	Exposure = 0.15,
	Ambient = { 76, 86, 126 }, -- темнее нельзя: у входа не видно героя и дорожки
	OutdoorAmbient = { 80, 92, 134 },
	SunColor = { 150, 176, 255 },
	SkyLight = 0.15,
	SkyReflect = 0.3,
	ShadowSoftness = 0.5,
	AtmosphereDensity = 0.36, -- врата видны с уступа за 380 стадов, гуще они тонут в дымке
	AtmosphereOffset = 0,
	AtmosphereHaze = 1.8,
	AtmosphereGlare = 0,
	AtmosphereColor = { 72, 92, 142 },
	AtmosphereDecay = { 34, 40, 74 },
	Contrast = 0.2,
	Saturation = 0.08,
	Tint = { 222, 232, 255 },
	Bloom = 0.75,
	BloomThreshold = 1.4, -- в темноте ничего не выгорает, поэтому светиться может больше
	BloomSize = 24,
	SunRays = 0,
	SunSize = 0,
	Clouds = 0,
	-- на телефоне горят только фонари на пути от входа, остальное держит фон: он заметно светлее
	Lite = {
		Brightness = 2,
		Exposure = 0.45,
		Ambient = { 150, 162, 206 },
		OutdoorAmbient = { 156, 168, 212 },
		Contrast = 0.14,
	},
	NoSky = { SkyLight = 0, SkyReflect = 0 },
}
