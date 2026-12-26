-- ModuleScript "WeaponShapes" -> ReplicatedStorage.Shared
-- Габарит частей оружия героев и его центр относительно кулака (ось оружия +Y), в стадах.
-- По ним WeaponLook.client.lua собирает оружие. Файл пишет tools/hdcloud/tripo_weapons.py.
return {
	["Weapon_Dagger_Core"] = { size = { 0.578, 2.016, 0.268 }, center = { -0.035, 1.841, 0.000 } },
	["Weapon_Dagger_Edge"] = { size = { 0.706, 2.166, 0.179 }, center = { -0.039, 1.898, 0.001 } },
	["Weapon_Dagger_Grip"] = { size = { 0.423, 0.825, 0.372 }, center = { -0.036, 0.034, 0.002 } },
	["Weapon_Dagger_Guard"] = { size = { 0.881, 2.062, 0.454 }, center = { -0.000, 0.124, 0.000 } },
	["Weapon_Longsword_Core"] = { size = { 1.110, 3.936, 0.781 }, center = { -0.003, 3.178, 0.004 } },
	["Weapon_Longsword_Edge"] = { size = { 1.359, 4.090, 0.427 }, center = { -0.005, 3.276, 0.047 } },
	["Weapon_Longsword_Grip"] = { size = { 0.433, 0.991, 0.429 }, center = { -0.003, 0.026, 0.030 } },
	["Weapon_Longsword_Guard"] = { size = { 2.333, 3.252, 0.912 }, center = { 0.000, 0.269, -0.000 } },
	["Weapon_Staff"] = { size = { 2.123, 7.440, 1.360 }, center = { -0.000, 1.650, 0.000 } },
	["Weapon_Staff_Facet"] = { size = { 0.862, 1.880, 0.834 }, center = { -0.000, 4.490, 0.000 } },
	["Weapon_Staff_Gem"] = { size = { 0.862, 1.880, 0.834 }, center = { -0.000, 4.490, 0.000 } },
}
