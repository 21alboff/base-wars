-- Позы выхода боссов Коридора (Shared.TrialBosses) для подробных моделей. Запускает tests/preview/bosses.py.
-- Печатает кадры: «подпись|кость px py pz r00..r22;...» — движение каждой кости от покоя в осях от точки на полу.
local Bosses = require("TrialBosses")
local FRAMES = {
	{ "sleep", 0 }, { "0.2", 0.2 }, { "0.4", 0.4 }, { "0.6", 0.6 }, { "0.8", 0.8 }, { "stand", 1 },
	{ "roar in", 1, { roar = 0.3 } }, { "roar out", 1, { roar = 0.45 } }, { "step", 1, { step = 1, lift = 1 } },
}
local rig = { look = LOOK, scale = 1, height = HEIGHT }
local joints = Bosses.joints(LOOK, 1)
for _, f in ipairs(FRAMES) do
	local moves = Bosses.pose(rig, f[2], f[3])
	local at = { Body = moves.Body }
	local function frame(name)
		if not at[name] then
			local pivot = CFrame.new(joints[name].pivot)
			at[name] = frame(joints[name].parent) * pivot * moves[name] * pivot:Inverse()
		end
		return at[name]
	end
	local out = {}
	for name in pairs(moves) do
		local cf = frame(name)
		local p, r = cf.Position, cf.r
		table.insert(out, string.format("%s %.4f %.4f %.4f " .. string.rep("%.5f ", 9), name, p.X, p.Y, p.Z,
			r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]))
	end
	if f[2] == 1 and not f[3] then
		assert((moves.Body.Position - Vector3.new(0, HEIGHT, 0)).Magnitude < 1e-3, "стоящий босс не на своём месте")
	end
	print(f[1] .. "|" .. table.concat(out, ";"))
end
