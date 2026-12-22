-- База Лотоса: Гималаи, снежная буря, сумерки. Холодная белёсая мгла съедает даль, на ней хорошо видны тёплые факелы.
return {
	Sky = "Storm",
	ClockTime = 17.4,
	Brightness = 1.1,
	Ambient = { 84, 92, 112 },
	OutdoorAmbient = { 122, 134, 160 },
	SunColor = { 214, 226, 255 },
	SkyLight = 0.6,
	SkyReflect = 0.5,
	ShadowSoftness = 0.8, -- солнце за тучами: тени размытые
	AtmosphereDensity = 0.37, -- гуще нельзя: горы за храмом (450 стадов) растворяются
	AtmosphereOffset = 0,
	AtmosphereHaze = 2.8,
	AtmosphereGlare = 0,
	AtmosphereColor = { 176, 190, 214 },
	AtmosphereDecay = { 112, 126, 156 },
	Contrast = 0.14,
	Saturation = 0.1,
	Tint = { 236, 242, 255 },
	Bloom = 0.9,
	BloomThreshold = 1.7, -- ниже нельзя: засветится снег
	BloomSize = 28, -- широкий ореол огня в метели
	SunRays = 0,
	SunSize = 0,
	Clouds = 0,
	Lite = {
		Brightness = 1.4,
		OutdoorAmbient = { 150, 162, 186 },
		AtmosphereDensity = 0.34,
	},
	NoSky = { SkyLight = 0, OutdoorAmbient = { 138, 150, 176 } },
}
