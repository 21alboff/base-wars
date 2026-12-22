-- ModuleScript "CreepShapes" -> ReplicatedStorage.Shared
-- Габарит моделей существ лагерей и центр габарита относительно детали Body, в стадах при scale = 1.
-- По ним Heroes/Creeps.lua ставит модель ровно на суставы. Файл пишет tools/hdcloud/creep_sculpt.py.
return {
	["Creep_Boar"] = { size = { 2.482, 3.884, 5.881 }, center = { -0.001, -0.151, -0.463 } },
	["Creep_Golem"] = { size = { 10.417, 9.655, 5.051 }, center = { -0.003, -0.552, 0.243 } },
	["Creep_Troll"] = { size = { 8.773, 9.923, 7.135 }, center = { 0.130, -0.067, -1.757 } },
	["Creep_Wolf"] = { size = { 2.372, 3.907, 6.590 }, center = { -0.003, -0.250, 0.001 } },
	["Creep_WolfLeader"] = { size = { 2.837, 3.906, 6.590 }, center = { 0.001, -0.250, 0.001 } },
}
