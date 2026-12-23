-- База Лотоса: лунная ночь в горах, снежная буря. Синяя мгла съедает даль, на ней горят тёплые окна пагоды, фонари и факелы.
-- Сама луна с ореолом — картинка из TempleLife, она висит за пагодой (Home.MOON).
return {
	Sky = "Moon",
	ClockTime = 3, -- лунный свет сбоку: лепит снег, скалы и крыши
	Brightness = 2,
	-- Фон один держит картинку, пока движок не зажёг огни, а при низком качестве графики и дальше:
	-- темнее нельзя, у входа не видно героя и гоблина
	Ambient = { 134, 144, 182 },
	OutdoorAmbient = { 148, 158, 200 },
	Exposure = 0.15,
	SunColor = { 176, 196, 255 },
	SkyLight = 0.45,
	SkyReflect = 0.5,
	ShadowSoftness = 0.6,
	AtmosphereDensity = 0.35, -- гуще нельзя: горы за пагодой (450 стадов) растворяются
	AtmosphereOffset = 0,
	AtmosphereHaze = 2.2,
	AtmosphereGlare = 0,
	AtmosphereColor = { 104, 122, 184 },
	AtmosphereDecay = { 58, 68, 128 },
	Contrast = 0.07, -- больше нельзя: контраст срезает тёмное в чёрное
	Saturation = 0.14,
	Tint = { 232, 236, 255 },
	Bloom = 0.65,
	BloomThreshold = 2, -- ниже нельзя: у чаш с огнём засветится снег
	BloomSize = 28, -- широкий ореол огня в метели
	SunRays = 0,
	SunSize = 0,
	MoonSize = 0,
	Clouds = 0,
	-- на телефоне фонари не освещают снег: фон светлее
	Lite = {
		Ambient = { 152, 162, 200 },
		OutdoorAmbient = { 168, 178, 218 },
		AtmosphereDensity = 0.32,
	},
	NoSky = { SkyLight = 0, OutdoorAmbient = { 168, 178, 218 }, AtmosphereDensity = 0.4, AtmosphereHaze = 3 },
}
