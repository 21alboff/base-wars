-- Подземелье Арены: тёплый полумрак. Потолок глухой, картинку держат факелы (PointLight) и ровный фон Ambient.
-- Небо то же, что в лобби (Sunset): его не видно, а смена неба на секунды подменяла бы дымку туманом.
return {
	Brightness = 1,
	Exposure = 0, -- выше нельзя: светлый камень у факелов выгорает в жёлтое пятно
	Ambient = { 128, 114, 100 }, -- темнее нельзя: пока факелы не догрузились, не видно ни арок, ни манекенов
	OutdoorAmbient = { 128, 114, 100 },
	SkyLight = 0.1,
	SkyReflect = 0.15,
	AtmosphereDensity = 0.18,
	AtmosphereHaze = 0.6,
	AtmosphereGlare = 0,
	AtmosphereColor = { 120, 88, 60 },
	AtmosphereDecay = { 70, 48, 32 },
	Contrast = 0.08,
	Saturation = 0,
	Tint = { 255, 248, 238 },
	Bloom = 0.4,
	BloomThreshold = 2,
	SunRays = 0,
	Lite = { Ambient = { 156, 138, 120 }, OutdoorAmbient = { 156, 138, 120 } }, -- на телефоне горит только часть факелов
}
