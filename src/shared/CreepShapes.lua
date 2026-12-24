-- ModuleScript "CreepShapes" -> ReplicatedStorage.Shared
-- Габарит моделей существ лагерей и центр габарита относительно детали Body, в стадах при scale = 1.
-- По ним Heroes/Creeps.lua ставит модель ровно на суставы. Файл пишет tools/hdcloud/creep_sculpt.py.
return {
	["Creep_Boar"] = { size = { 2.340, 3.779, 5.781 }, center = { 0.003, -0.153, -0.510 } },
	["Creep_Golem"] = { size = { 10.362, 9.655, 5.053 }, center = { -0.005, -0.552, 0.242 } },
	["Creep_Troll"] = { size = { 8.522, 9.923, 7.163 }, center = { 0.005, -0.067, -1.771 } },
	["Creep_Wolf"] = { size = { 1.640, 4.138, 6.735 }, center = { -0.003, -0.132, -0.046 } },
	["Creep_WolfLeader"] = { size = { 1.858, 4.139, 6.735 }, center = { 0.001, -0.132, -0.046 } },
}
