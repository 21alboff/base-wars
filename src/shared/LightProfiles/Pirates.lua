-- База Пиратов: город в пещере на закате. Солнце стоит низко над морем прямо напротив входа (-z): светит в пещеру до самого
-- замка и кладёт длинные тени по мосту. Дальше от входа всё держат факелы, поэтому Ambient тёплый и негустой.
return {
	ClockTime = 13.8, -- вместе с широтой: 12 градусов над морем, чуть левее причала
	Latitude = -53.5,
	Brightness = 2.6,
	Ambient = { 88, 74, 84 },
	OutdoorAmbient = { 140, 124, 142 },
	SunColor = { 255, 176, 104 },
	ShadowSoftness = 0.3,
	AtmosphereDensity = 0.3,
	AtmosphereHaze = 2,
	AtmosphereGlare = 0.6,
	AtmosphereColor = { 236, 186, 152 },
	AtmosphereDecay = { 196, 108, 84 },
	Contrast = 0.18,
	Saturation = 0.24,
	Tint = { 255, 240, 222 },
	Bloom = 0.9,
	SunRays = 0.2,
	SunSize = 20,
	-- на телефоне факелы не светят на стены: фон заметно светлее
	Lite = { Ambient = { 150, 132, 134 }, OutdoorAmbient = { 164, 148, 158 }, Contrast = 0.14 },
}
