-- ModuleScript "NecroShapes" -> ReplicatedStorage.Shared
-- Габариты частей скелета и звена костяной стены и их центры, в стадах. Пишет tools/hdcloud/bones_sculpt.py,
-- раздаёт модели WeaponModels.server.lua, надевает NecroLook.client.lua.
return {
	["Necro_Arm"] = { size = { 0.360, 2.003, 0.307 }, center = { 0.000, -0.924, -0.027 } },
	["Necro_ArmSword"] = { size = { 0.360, 2.057, 2.936 }, center = { 0.000, -0.952, -1.042 } },
	["Necro_Leg"] = { size = { 0.448, 2.204, 0.748 }, center = { 0.000, -0.997, -0.180 } },
	["Necro_Skull"] = { size = { 1.361, 1.710, 1.560 }, center = { -0.001, 1.604, 0.120 } },
	["Necro_Torso"] = { size = { 1.966, 3.170, 0.940 }, center = { -0.098, 0.027, -0.028 } },
	["Necro_Wall"] = { size = { 3.523, 7.059, 2.220 }, center = { 0.040, 3.230, 0.001 } },
}
