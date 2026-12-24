-- ModuleScript "CreepShapes" -> ReplicatedStorage.Shared
-- Габарит моделей существ лагерей и центр габарита относительно детали Body, в стадах при scale = 1.
-- По ним Heroes/Creeps.lua ставит модель ровно на суставы. Файл пишет tools/hdcloud/creep_sculpt.py.
return {
	["Creep_Boar"] = { size = { 2.482, 3.884, 5.881 }, center = { -0.001, -0.151, -0.463 } },
	["Creep_Golem"] = { size = { 10.362, 9.655, 5.053 }, center = { -0.005, -0.552, 0.242 } },
	["Creep_Troll"] = { size = { 8.522, 9.923, 7.163 }, center = { 0.005, -0.067, -1.771 } },
	["Creep_Wolf"] = { size = { 2.148, 3.861, 6.504 }, center = { -0.002, -0.273, 0.161 } },
	["Creep_WolfLeader"] = { size = { 2.443, 3.857, 6.504 }, center = { -0.005, -0.275, 0.161 } },
}
