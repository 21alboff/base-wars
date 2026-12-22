-- ModuleScript "WeaponShapes" -> ReplicatedStorage.Shared
-- Габарит частей оружия героев и его центр относительно кулака (ось оружия +Y), в стадах.
-- По ним WeaponLook.client.lua собирает оружие. Файл пишет tools/hdcloud/weapon_sculpt.py.
return {
	["Weapon_Dagger_Core"] = { size = { 0.290, 1.940, 0.156 }, center = { 0.055, 1.630, 0.000 } },
	["Weapon_Dagger_Edge"] = { size = { 0.559, 2.290, 0.100 }, center = { 0.036, 1.805, 0.000 } },
	["Weapon_Dagger_Grip"] = { size = { 0.366, 1.306, 0.372 }, center = { 0.000, -0.025, -0.001 } },
	["Weapon_Dagger_Guard"] = { size = { 1.027, 2.006, 0.360 }, center = { 0.011, -0.016, -0.000 } },
	["Weapon_Longsword_Core"] = { size = { 0.230, 3.970, 0.170 }, center = { 0.000, 2.765, 0.000 } },
	["Weapon_Longsword_Edge"] = { size = { 0.840, 4.570, 0.110 }, center = { 0.000, 3.065, 0.000 } },
	["Weapon_Longsword_Grip"] = { size = { 0.374, 1.745, 0.383 }, center = { -0.000, -0.116, 0.001 } },
	["Weapon_Longsword_Guard"] = { size = { 2.221, 2.596, 0.639 }, center = { -0.000, -0.046, 0.001 } },
	["Weapon_Staff"] = { size = { 1.306, 7.545, 1.311 }, center = { -0.003, 1.702, -0.003 } },
}
