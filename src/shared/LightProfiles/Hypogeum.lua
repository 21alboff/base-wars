-- Подземелье Арены: тёплый полумрак. Потолок глухой, картинку держат факелы (PointLight) и ровный фон Ambient.
-- Небо то же, что в лобби (Sunset): его не видно, а смена неба на секунды подменяла бы дымку туманом.
return {
	Brightness = 1,
	Exposure = 0.35,
	Ambient = { 150, 122, 96 }, -- темнее нельзя: пока факелы не догрузились, не видно ни арок, ни манекенов
	OutdoorAmbient = { 150, 122, 96 },
	SkyLight = 0.1,
	SkyReflect = 0.15,
	AtmosphereDensity = 0.18,
	AtmosphereHaze = 0.6,
	AtmosphereGlare = 0,
	AtmosphereColor = { 120, 88, 60 },
	AtmosphereDecay = { 70, 48, 32 },
	Contrast = 0.08,
	Saturation = 0.06,
	Tint = { 255, 240, 220 },
	Bloom = 0.7,
	BloomThreshold = 1.5,
	SunRays = 0,
	Lite = { Ambient = { 172, 144, 116 }, OutdoorAmbient = { 172, 144, 116 } }, -- на телефоне горит только часть факелов
}
