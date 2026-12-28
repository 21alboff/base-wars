-- ModuleScript "CreepShapes" -> ReplicatedStorage.Shared
-- Габарит моделей существ лагерей и центр габарита относительно детали Body, в стадах при scale = 1.
-- По ним Heroes/Creeps.lua ставит модель ровно на суставы. Файл пишет tools/hdcloud/creep_sculpt.py.
return {
	["Creep_Boar"] = { size = { 2.034, 3.778, 5.270 }, center = { 0.000, -0.161, -0.533 } },
	["Creep_ForestGolem"] = { size = { 10.400, 10.100, 4.461 }, center = { 0.104, -0.350, 0.468 } },
	["Creep_Golem"] = { size = { 10.362, 9.655, 5.053 }, center = { -0.005, -0.552, 0.242 } },
	["Creep_Ogre"] = { size = { 14.387, 9.729, 7.770 }, center = { 0.000, -0.135, -0.134 } },
	["Creep_OgreCane"] = { size = { 2.283, 6.200, 1.029 }, center = { 0.000, 0.000, -0.095 } },
	["Creep_OgreSit"] = { size = { 11.298, 10.181, 8.724 }, center = { 0.003, 1.989, -1.915 } },
	["Creep_Troll"] = { size = { 8.522, 9.923, 7.163 }, center = { 0.005, -0.067, -1.771 } },
	["Creep_Wolf"] = { size = { 1.901, 3.819, 7.107 }, center = { -0.032, -0.290, 0.262 } },
	["Creep_WolfLeader"] = { size = { 1.901, 3.819, 7.107 }, center = { -0.032, -0.290, 0.262 } },
	["Boss_Minotaur"] = { size = { 13.441, 16.000, 11.898 }, center = { 0.000, 0.000, -1.491 } },
	["Boss_Robot"] = { size = { 16.837, 10.965, 7.377 }, center = { 0.168, -0.118, 0.000 } },
	["Boss_Gravedigger"] = { size = { 4.341, 10.000, 8.200 }, center = { 0.228, -0.500, -0.500 } },
	["Boss_City"] = { size = { 23.486, 17.074, 7.594 }, center = { 0.041, -0.455, 0.007 } },
	["Ult_BoneGiant"] = { size = { 11.547, 12.000, 3.860 }, center = { 0.001, 6.000, 0.000 } },
	["Ult_Arumagus"] = { size = { 9.449, 13.148, 4.057 }, center = { -0.003, 6.576, 0.261 } },
	["Boss_Fakir"] = { size = { 5.312, 9.990, 2.605 }, center = { 0.002, -0.004, -0.319 } },
	["Boss_Juggler"] = { size = { 4.622, 5.689, 2.386 }, center = { 0.001, -0.155, 0.000 } },
	["Boss_Drummer"] = { size = { 3.326, 7.127, 3.340 }, center = { 0.001, -0.437, 0.862 } },
	["Boss_Paladin"] = { size = { 9.204, 18.582, 12.757 }, center = { 0.623, 1.291, -1.844 } },
	["Boss_Yeti"] = { size = { 11.541, 14.289, 12.684 }, center = { -0.002, -0.744, -2.156 } },
}
