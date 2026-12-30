-- Удар не достаёт дальше красного (отчёт dot 499). Собирает и запускает tests/bossmarks.py
local Monsters = require("TrialRules").Monsters
local P, R, C, K = require("PaladinRules"), require("RobotRules"), require("CityRules"), require("CircusRules")

-- Точка песка под меткой: брусок, круг или клин (прямой угол внизу сзади)
local SLACK = 0.15 -- дуга из прямых кусков чуть внутри круга
local function covered(holder, at)
	for _, p in ipairs(holder:GetChildren()) do
		local v, s = p.CFrame:PointToObjectSpace(at), p.Size
		if p.ClassName == "WedgePart" then
			if math.abs(v.Y) <= s.Y / 2 + SLACK and math.abs(v.Z) <= s.Z / 2 + SLACK and v.Y / s.Y <= v.Z / s.Z + SLACK / math.min(s.Y, s.Z) then
				return true
			end
		elseif p.Shape == Enum.PartType.Cylinder then
			if v.Y * v.Y + v.Z * v.Z <= (s.Y / 2 + SLACK) ^ 2 then
				return true
			end
		elseif math.abs(v.X) <= s.X / 2 + SLACK and math.abs(v.Z) <= s.Z / 2 + SLACK then
			return true
		end
	end
	return false
end

-- { модуль, вид, приём, расстояние до героя, inside(точка в осях удара, m), готова ли метка }
local CASES = {
	{ "Paladin", "Paladin", "throw", 26, function(p, m)
		return p.Z < -2 and P.onThrow(p.X, p.Z, P.THROW, P.FAR_TO, m.reach)
	end, function(m)
		return (__NOW - m.act.at) * m.act.rate > P.THROW_LOCK + 0.15
	end },
	{ "Robot", "Robot", "saw", 8, function(p)
		return R.inSaw(p.X, p.Z)
	end },
	{ "Robot", "Robot", "steam", 8, function(p)
		return R.inJet(p.X, p.Z, 0, R.JET_TIME)
	end },
	{ "Robot", "Robot", "hammer", 8, function(p)
		return (p.X - R.HIT_X) ^ 2 + (p.Z - R.HIT_Z) ^ 2 <= (R.HIT_R + R.TOUCH) ^ 2
	end },
	{ "City", "City", "beam", 14, function(p)
		return C.inBeam(p.X, p.Z, 0, C.BEAM_TIME)
	end },
	{ "Fakir", "Fakir", "stream", 12, function(p)
		return K.inStream(p.X, p.Z)
	end },
}

local bad = 0
for _, case in ipairs(CASES) do
	local file, kind, move, dist, inside, ready = table.unpack(case, 1, 6)
	local Boss = file == "Fakir" and require("Circus").Fakir or require(file)
	local spec = Monsters[kind]
	local folder = Instance.new("Folder")
	local root = Instance.new("Part")
	root.CFrame = CFrame.new(0, 6, 10)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Parent = folder
	local hum = { Health = 1000, MaxHealth = 1000, WalkSpeed = 0, MoveTo = function() end }
	local m = { spec = spec, kind = kind, root = root, hum = hum, folder = folder, model = folder, floorY = 0, center = Vector3.zero, leash = 45, stunUntil = 0, attacks = 0, nextAttack = __NOW + 1 }
	m.pack = { m }
	local hero = { player = { GetNetworkPing = function() return 0 end }, root = { Position = Vector3.new(0, 3, 10 - dist), AssemblyLinearVelocity = Vector3.zero } }
	local tools = setmetatable({
		caught = function() return false end, hit = function() return false end,
		ahead = function(_, h) return h.root.Position end,
		windup = function(mm, now, _, time) mm.windupUntil = now + time end,
		stopWindup = function(mm) mm.windupUntil = nil end,
		stun = function(mm, now, time) mm.stunUntil = now + time end,
		clear = function(mm)
			if mm.telegraph then
				mm.telegraph:Destroy()
				mm.telegraph = nil
			end
		end,
	}, { __index = function() return function() end end })
	local seen = false
	for _ = 1, 3000 do
		__NOW += 0.1
		Boss.think(m, __NOW, { hero }, hero, { broadcast = function() end, own = function() end }, tools)
		local now = m.act and m.act.move or m.move
		if m.telegraph and now == move and (ready == nil or ready(m)) then
			seen = true
			break
		end
	end
	if not seen then
		error("не дождались приёма " .. move, 0)
	end
	local all, out, far = 0, 0, 0
	for x = -55, 55, 0.5 do
		for z = -55, 55, 0.5 do
			local at = m.strikeAt * Vector3.new(x, 0, z)
			if Vector3.new(at.X, 0, at.Z).Magnitude < 48 and inside(Vector3.new(x, 0, z), m) then -- герой не стоит в стене
				all += 1
				if not covered(m.telegraph, at) then
					out += 1
					far = math.max(far, math.sqrt(x * x + z * z))
				end
			end
		end
	end
	print(string.format("%s, %s: точек удара %d, мимо красного %d%s", kind, move, all, out, out > 0 and string.format(", дальняя в %.1f", far) or ""))
	bad += (out > 0 or all < 50) and 1 or 0
end
print(bad == 0 and "метки боссов: всё верно" or "ОШИБКА: удар достаёт дальше красного")
