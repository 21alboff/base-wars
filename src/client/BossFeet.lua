-- ModuleScript "BossFeet" -> StarterPlayerScripts.Client
-- Опорная ступня босса стоит на песке, пока тело едет и поворачивает. Клип знает только прямой ход, поэтому на повороте
-- ступни в нём скользят. Годится, когда ступни — кости прямо на корне скелета, без колен (робот).
-- Включается в BossStyles: feet = { [кость ступни] = с какой доли клипа walk она стоит }, стоит полцикла.

local Feet = {}

local MOST = 1.5 -- дальше этого от места в клипе ступня не отстаёт: лучше скользнёт, чем оторвётся от ноги
local MOST_TURN = 0.6
local STANCE = 0.5
local AHEAD = 0.5 -- на повороте ставит ступню с запасом в другую сторону: столько от прошлого отставания

local function wrapped(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function yawOf(cf)
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Правит позу перед показом. state — память ступней (своя таблица у каждого босса), rest — Clips.rest(облик),
-- at — где стоит босс и куда повёрнут, phase — доля клипа ходьбы 0..1 или nil, если он не идёт
function Feet.plant(state, feet, rest, pose, at, phase)
	if not phase then
		table.clear(state)
		return
	end
	local yaw = yawOf(at)
	for bone, from in pairs(feet) do
		local turn = pose[bone]
		if turn then
			local f = state[bone]
			if not f then
				f = { off = Vector3.zero, turn = 0, u = -1 }
				state[bone] = f
			end
			local r = rest[bone]
			local place = at * CFrame.new(r[2], 0, r[4])
			local u = (phase - from) % 1
			local off, by
			if u < STANCE then
				if not f.spot or u < f.u then -- только что встала
					f.spot = flat(place * (flat(turn.Position) + f.off))
					f.yaw = yaw + f.turn
				end
				off = flat(place:PointToObjectSpace(f.spot + Vector3.new(0, place.Position.Y, 0)) - turn.Position)
				by = math.clamp(wrapped(f.yaw - yaw), -MOST_TURN, MOST_TURN)
				if off.Magnitude > MOST then
					off = off.Unit * MOST
					f.spot = flat(place * (flat(turn.Position) + off))
				end
				f.endOff, f.endTurn = off, by
			else
				f.spot = nil
				local k = (u - STANCE) / (1 - STANCE)
				k = k * k * (3 - 2 * k)
				local o, a = f.endOff or Vector3.zero, f.endTurn or 0
				off, by = o:Lerp(o * -AHEAD, k), a * (1 - k * (1 + AHEAD))
			end
			f.off, f.turn, f.u = off, by, u
			pose[bone] = CFrame.new(turn.Position + off) * CFrame.Angles(0, by, 0) * turn.Rotation
		end
	end
end

return Feet
