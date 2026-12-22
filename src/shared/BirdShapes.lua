-- ModuleScript "BirdShapes" -> ReplicatedStorage.Shared
-- Габарит частей птиц и его центр: у тела — от точки между лап, у крыльев — от плеча (перед птицы -Z).
-- По ним LobbyLife.client.lua собирает птиц. Файл пишет tools/hdcloud/bird_sculpt.py.
return {
	["Bird_Gull_Body"] = { size = { 1.136, 2.230, 3.465 }, center = { 0.001, 1.107, 0.129 } },
	["Bird_Gull_WingL"] = { size = { 3.401, 0.182, 0.956 }, center = { -1.473, 0.020, 0.146 } },
	["Bird_Gull_WingR"] = { size = { 3.397, 0.182, 0.956 }, center = { 1.475, 0.020, 0.143 } },
	["Bird_Pigeon_Body"] = { size = { 1.258, 2.233, 3.344 }, center = { -0.002, 1.108, 0.190 } },
	["Bird_Pigeon_WingL"] = { size = { 2.416, 0.182, 1.183 }, center = { -1.053, 0.021, 0.256 } },
	["Bird_Pigeon_WingR"] = { size = { 2.415, 0.184, 1.186 }, center = { 1.046, 0.020, 0.259 } },
}
