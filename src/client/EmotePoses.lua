-- ModuleScript "EmotePoses" -> StarterPlayerScripts.Client
-- Жесты героя: длительность и поза по времени t (секунды от начала), { сустав = CFrame поворота }.
-- Одни и те же движения показывает герой в мире (EmoteFX) и его копия на карточке инвентаря (ItemStage).

return {
	wave = {
		duration = 2.2,
		pose = function(t, dur)
			local up = math.clamp(t / 0.3, 0, 1) * math.clamp((dur - t) / 0.3, 0, 1)
			local sway = math.sin(t * 9) * math.rad(22) * up
			return {
				shoulder = CFrame.Angles(math.rad(165) * up, 0, 0) * CFrame.Angles(0, 0, sway),
			}
		end,
	},
	bow = {
		duration = 2.0,
		pose = function(t, dur)
			local down = math.clamp(t / 0.45, 0, 1) * math.clamp((dur - t) / 0.45, 0, 1)
			return {
				waist = CFrame.Angles(math.rad(-38) * down, 0, 0),
				shoulder = CFrame.Angles(math.rad(35) * down, math.rad(30) * down, 0), -- рука к груди
			}
		end,
	},
}
