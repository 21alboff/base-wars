-- Площадь лобби и поле боя: тёплый закат, время 16.8 выбрал ilias. Здесь заданы все поля, базы рас меняют часть.
-- Солнце садится за синим замком (−X), поэтому рассеянный свет поднят: в тени холмов и стен бой должен читаться.
-- День обратно: ClockTime 15.3, Exposure 0.1.
return {
	Sky = "Sunset",
	ClockTime = 16.8,
	Latitude = 38, -- солнце сбоку, см. FIELDS
	Brightness = 1.9, -- сила солнца; при 3 белые стены и статуя, освещённые низким солнцем в упор, выгорали
	Exposure = 0,
	Ambient = { 88, 82, 88 }, -- в помещениях
	OutdoorAmbient = { 158, 150, 154 }, -- под небом, в том числе в тени
	SunColor = { 255, 226, 184 },
	SkyLight = 1, -- сколько света даёт само небо
	SkyReflect = 1,
	ShadowSoftness = 0.25,
	AtmosphereDensity = 0.35, -- дымка вдали
	AtmosphereOffset = 0.2,
	AtmosphereHaze = 1.8,
	AtmosphereGlare = 0.3,
	AtmosphereColor = { 226, 204, 184 },
	AtmosphereDecay = { 196, 132, 96 },
	Contrast = 0.15,
	Saturation = 0.2,
	Tint = { 255, 246, 234 }, -- тёплый оттенок всей картинки
	Bloom = 0.6,
	BloomThreshold = 2, -- светятся только Neon и солнце, а не белые стены и ткань на солнце
	BloomSize = 16, -- ширина ореола
	SunRays = 0.12,
	SunSize = 16,
	MoonSize = 11, -- луна Roblox: у Лотоса своя, там 0
	Stars = 0,
	Clouds = 0.55,
	CloudsDensity = 0.6,
	CloudsColor = { 255, 232, 214 },
	-- без своих картинок остаётся голубое небо Roblox, и оно красит всё в холодный цвет: свет от неба
	-- выключаем, а само небо закрываем тёплой дымкой
	NoSky = {
		SkyLight = 0,
		OutdoorAmbient = { 176, 150, 138 },
		AtmosphereDensity = 0.42,
		AtmosphereHaze = 3.4,
		AtmosphereColor = { 246, 196, 150 },
		Tint = { 255, 236, 214 },
	},
}
