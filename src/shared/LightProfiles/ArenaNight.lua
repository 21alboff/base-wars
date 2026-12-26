-- Арена могильщика (просьба ilias 25.12): ночь, холодный свет фонаря. Темно, но не кромешно: героя, скелетов, замах и края
-- красных зон видно и без фонаря, их держит ровный синий фон. Стоит с гула перед выходом босса и весь бой с ним.
return {
	Sky = "Moon",
	ClockTime = 2, -- луна высоко: мягкие тени, силуэты лепит она
	Brightness = 0.9,
	Exposure = 0,
	Ambient = { 66, 78, 112 },
	OutdoorAmbient = { 74, 88, 126 },
	SunColor = { 150, 176, 255 },
	SkyLight = 0.12,
	SkyReflect = 0.2,
	AtmosphereDensity = 0.34, -- трибуны тонут в дымке
	AtmosphereOffset = 0,
	AtmosphereHaze = 1.6,
	AtmosphereGlare = 0,
	AtmosphereColor = { 44, 56, 86 },
	AtmosphereDecay = { 18, 24, 42 },
	Contrast = 0.05, -- больше нельзя: срезает тёмное в чёрное
	Saturation = 0,
	Tint = { 226, 236, 255 },
	Bloom = 0.8,
	BloomThreshold = 1.4,
	SunRays = 0,
	SunSize = 0,
	Clouds = 0,
	-- на телефоне экран бледнее и свет фонаря беднее: фон светлее
	Lite = { Brightness = 1.2, Ambient = { 98, 112, 150 }, OutdoorAmbient = { 108, 122, 162 } },
	NoSky = { SkyLight = 0, SkyReflect = 0 },
}
