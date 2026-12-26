-- ModuleScript "WeaponShapes" -> ReplicatedStorage.Shared
-- Габарит частей оружия героев и его центр относительно кулака (ось оружия +Y), в стадах.
-- По ним WeaponLook.client.lua собирает оружие. Меч пишет tools/hdcloud/weapon_sculpt.py, кинжал и посох tools/hdcloud/tripo_weapons.py.
return {
	["Weapon_Dagger_Core"] = { size = { 0.578, 2.016, 0.268 }, center = { -0.035, 1.841, 0.000 } },
	["Weapon_Dagger_Edge"] = { size = { 0.706, 2.166, 0.179 }, center = { -0.039, 1.898, 0.001 } },
	["Weapon_Dagger_Grip"] = { size = { 0.423, 0.825, 0.372 }, center = { -0.036, 0.034, 0.002 } },
	["Weapon_Dagger_Guard"] = { size = { 0.881, 2.062, 0.454 }, center = { -0.000, 0.124, 0.000 } },
	["Weapon_Longsword_Core"] = { size = { 0.230, 3.970, 0.170 }, center = { 0.000, 2.765, 0.000 } },
	["Weapon_Longsword_Edge"] = { size = { 0.840, 4.570, 0.110 }, center = { 0.000, 3.065, 0.000 } },
	["Weapon_Longsword_Grip"] = { size = { 0.374, 1.745, 0.383 }, center = { -0.000, -0.116, 0.001 } },
	["Weapon_Longsword_Guard"] = { size = { 2.221, 2.596, 0.639 }, center = { -0.000, -0.046, 0.001 } },
	["Weapon_Staff"] = { size = { 2.123, 7.440, 1.360 }, center = { -0.000, 1.650, 0.000 } },
	["Weapon_Staff_Facet"] = { size = { 0.862, 1.880, 0.834 }, center = { -0.000, 4.490, 0.000 } },
	["Weapon_Staff_Gem"] = { size = { 0.862, 1.880, 0.834 }, center = { -0.000, 4.490, 0.000 } },
}
