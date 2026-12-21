-- ModuleScript "CreepShapes" -> ReplicatedStorage.Shared
-- Габарит моделей существ лагерей и центр габарита относительно детали Body, в стадах при scale = 1.
-- По ним Heroes/Creeps.lua ставит модель ровно на суставы. Файл пишет tools/hdcloud/creep_sculpt.py.
return {
	["Creep_Boar"] = { size = { 2.479, 3.883, 5.861 }, center = { -0.001, -0.150, -0.469 } },
	["Creep_Golem"] = { size = { 10.047, 9.657, 4.727 }, center = { 0.006, -0.551, 0.189 } },
	["Creep_Troll"] = { size = { 8.746, 9.878, 7.044 }, center = { 0.178, -0.093, -1.815 } },
	["Creep_Wolf"] = { size = { 2.372, 3.909, 6.584 }, center = { -0.002, -0.252, 0.007 } },
	["Creep_WolfLeader"] = { size = { 2.825, 3.913, 6.579 }, center = { 0.001, -0.252, 0.004 } },
}
