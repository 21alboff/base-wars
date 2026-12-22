-- ModuleScript "CampShapes" -> ReplicatedStorage.Shared
-- Габариты предметов лесных лагерей и их центры относительно точки на земле, в стадах. Пишет tools/hdcloud/camp_sculpt.py,
-- по ним Visuals/Camps.lua и Visuals/Landmarks.lua ставят модели в точный размер.
return {
	["Camp_Altar"] = { size = { 6.027, 4.006, 4.195 }, center = { -0.000, 1.643, 0.000 } },
	["Camp_Bones"] = { size = { 6.668, 2.114, 3.868 }, center = { -0.106, 0.637, -0.463 } },
	["Camp_Cauldron"] = { size = { 5.355, 5.445, 5.341 }, center = { -0.031, 2.421, 0.074 } },
	["Camp_Crystals"] = { size = { 5.181, 5.264, 3.671 }, center = { 0.003, 2.041, 0.005 } },
	["Camp_Den"] = { size = { 10.752, 6.690, 6.744 }, center = { 0.002, 2.306, -0.017 } },
	["Camp_HayPile"] = { size = { 5.053, 6.239, 4.767 }, center = { -0.025, 2.220, 0.027 } },
	["Camp_Haystack"] = { size = { 7.494, 7.437, 7.787 }, center = { 0.398, 2.699, -0.549 } },
	["Camp_Lintel"] = { size = { 7.815, 1.788, 2.288 }, center = { -0.143, 0.799, 0.099 } },
	["Camp_Menhir"] = { size = { 4.312, 8.651, 3.061 }, center = { 0.046, 3.304, 0.007 } },
	["Camp_Menhir_2"] = { size = { 4.312, 8.408, 3.063 }, center = { 0.046, 3.183, 0.007 } },
	["Camp_StoneHand"] = { size = { 5.723, 7.275, 3.727 }, center = { 0.368, 2.938, 0.168 } },
	["Camp_Trough"] = { size = { 4.702, 2.113, 2.265 }, center = { 0.002, 0.729, -0.002 } },
}
