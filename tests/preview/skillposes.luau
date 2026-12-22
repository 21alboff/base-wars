--!nocheck
-- Печатает рамки частей тела R15 для кадров способностей (см. skillposes.py). Суставы — как в SkillAction.
-- skillposes.py ставит перед этим файлом shim.luau и модуль SkillPoses (в локальную P).
local R = math.rad
local function rot(r, k)
	return CFrame.Angles(0, R(r[2]), 0) * CFrame.Angles(R(r[1]), 0, 0) * CFrame.Angles(0, 0, R(r[3]))
end
-- сустав: родитель, точка на родителе, точка на детали; размер детали
local BODY = {
	{ "LowerTorso", "HRP", "root", { 0, -1, 0 }, { 0, -0.2, 0 }, { 2, 0.4, 1 } },
	{ "UpperTorso", "LowerTorso", "waist", { 0, 0.2, 0 }, { 0, -0.8, 0 }, { 2, 1.6, 1 } },
	{ "Head", "UpperTorso", "neck", { 0, 0.8, 0 }, { 0, -0.6, 0 }, { 1.2, 1.2, 1.2 } },
	{ "RUA", "UpperTorso", "rs", { 1, 0.55, 0 }, { -0.5, 0.4, 0 }, { 1, 1.17, 1 } },
	{ "RLA", "RUA", "re", { 0, -0.33, 0 }, { 0, 0.26, 0 }, { 1, 1.05, 1 } },
	{ "RH", "RLA", "rw", { 0, -0.5, 0 }, { 0, 0.13, 0 }, { 1, 0.3, 1 } },
	{ "LUA", "UpperTorso", "ls", { -1, 0.55, 0 }, { 0.5, 0.4, 0 }, { 1, 1.17, 1 } },
	{ "LLA", "LUA", "le", { 0, -0.33, 0 }, { 0, 0.26, 0 }, { 1, 1.05, 1 } },
	{ "LH", "LLA", "lw", { 0, -0.5, 0 }, { 0, 0.13, 0 }, { 1, 0.3, 1 } },
	{ "RUL", "LowerTorso", "rh", { 0.5, -0.2, 0 }, { 0, 0.42, 0 }, { 1, 1.22, 1 } },
	{ "RLL", "RUL", "rk", { 0, -0.4, 0 }, { 0, 0.38, 0 }, { 1, 1.19, 1 } },
	{ "RF", "RLL", "ra", { 0, -0.55, 0 }, { 0, 0.1, 0 }, { 1, 0.3, 1 } },
	{ "LUL", "LowerTorso", "lh", { -0.5, -0.2, 0 }, { 0, 0.42, 0 }, { 1, 1.22, 1 } },
	{ "LLL", "LUL", "lk", { 0, -0.4, 0 }, { 0, 0.38, 0 }, { 1, 1.19, 1 } },
	{ "LF", "LLL", "la", { 0, -0.55, 0 }, { 0, 0.1, 0 }, { 1, 0.3, 1 } },
}
local function put(name, cf, size)
	local r, u, b, p = cf.RightVector, cf.UpVector, cf.LookVector, cf.Position
	print(string.format("%s %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.4f %.3f %.3f %.3f", name, p.X, p.Y, p.Z,
		r.X, r.Y, r.Z, u.X, u.Y, u.Z, -b.X, -b.Y, -b.Z, size[1], size[2], size[3]))
end
local function frame(title, pose, blade, class)
	print("FRAME " .. title)
	local at = { HRP = CFrame.new(0, 3.05, 0) }
	for _, j in ipairs(BODY) do
		local r = pose[j[3]]
		local t = r and (CFrame.new(r[4] or 0, r[5] or 0, r[6] or 0) * rot(r)) or CFrame.new()
		if j[3] == "rw" and blade then
			t = P.wrist(CFrame, pose, blade, class == "mage")
		end
		at[j[1]] = at[j[2]] * CFrame.new(j[4][1], j[4][2], j[4][3]) * t * CFrame.new(-j[5][1], -j[5][2], -j[5][3])
		put(j[1], at[j[1]], j[6])
	end
	local fist = at.RH * CFrame.new(0, -0.05, 0)
	if class == "mage" then
		put("W", fist * CFrame.new(0, 1.7, 0), { 0.3, 7.5, 0.3 })
		put("O", fist * CFrame.new(0, 4.4, 0), { 1, 1, 1 })
	elseif class then
		local w = fist * CFrame.Angles(R(-90), 0, 0)
		put("G", w * CFrame.new(0, 0.65, 0), { class == "rogue" and 1 or 2.1, 0.3, 0.4 })
		put("W", class == "rogue" and w * CFrame.new(0, 1.2, 0) or w * CFrame.new(0, 2.3, 0), { 0.5, class == "rogue" and 3.4 or 6.2, 0.15 })
	end
end
for _, class in ipairs({ "mage", "rogue", "necro" }) do
	for _, slot in ipairs({ "Q", "W" }) do
		for _, v in ipairs({ "A", "B", "C" }) do
			local s = P.get(class, slot, v)
			if s then
				for i = 1, 5 do
					local t = ({ 0.03, 0.3, 0.55, 0.8, 1.15 })[i] * s.keys[#s.keys - 1][1]
					local pose, blade = P.sample(s, t)
					frame(string.format("%s %s%s %.2f", class, slot, v, t), pose, blade, class)
				end
			end
		end
	end
end
for name, pose in pairs(P.down) do
	frame("down " .. name, pose, nil, nil)
end
