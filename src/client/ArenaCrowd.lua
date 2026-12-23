-- ModuleScript "ArenaCrowd" -> StarterPlayerScripts.Client
-- Зрители на трибунах арены. Живут только у этого игрока: сервер о них не знает, и сеть они не грузят.
--   ArenaCrowd.fill(cf)     — рассадить вокруг арены (cf — её середина на песке); на слабом устройстве их меньше
--   ArenaCrowd.mood(name)   — "idle" ждут, "hush" замерли, "cheer" вскакивают, "boo" недовольны
--   ArenaCrowd.wave()       — волна по трибунам от ворот (рёв босса)
--   ArenaCrowd.step(dt)     — кадр; ArenaCrowd.clear() — убрать
-- Места — Shared.ArenaMap.seats. Звуки трибун ставит TrialBoss.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Map = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArenaMap"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local ArenaCrowd = {}

local rgb = Color3.fromRGB
local CLOTH = { rgb(222, 208, 178), rgb(200, 180, 142), rgb(168, 128, 88), rgb(150, 54, 44), rgb(104, 84, 66), rgb(188, 150, 74), rgb(92, 108, 132), rgb(210, 196, 170) }
local SKIN = { rgb(226, 182, 142), rgb(196, 146, 106), rgb(154, 108, 76), rgb(236, 198, 164) }
-- высота прыжка, частота, доля тех, кто прыгает
local MOODS = { idle = { 0.14, 1.6, 0.35 }, hush = { 0, 1, 0 }, cheer = { 1.1, 7, 0.95 }, boo = { 0.35, 4, 0.7 } }

local folder, parts, home, seat = nil, {}, {}, {}
local mood, waveAt, clock, acc, still = "idle", nil, 0, 0, false

function ArenaCrowd.clear()
	if folder then
		folder:Destroy()
	end
	folder, parts, home, seat, waveAt = nil, {}, {}, {}, nil
end

function ArenaCrowd.fill(cf)
	ArenaCrowd.clear()
	folder = Instance.new("Folder")
	folder.Name = "ArenaCrowd"
	local rng = Random.new(7)
	local function add(size, at, color, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.SmoothPlastic
		p.Size, p.CFrame, p.Color = size, at, color
		if shape then
			p.Shape = shape
		end
		p.Parent = folder
		table.insert(parts, p)
		table.insert(home, at)
	end
	for _, at in ipairs(Map.seats(LiteMode.get("CrowdShare", 0.42))) do
		local world = cf * at
		local tall = rng:NextNumber(0.9, 1.15)
		add(Vector3.new(1.6, 2.3 * tall, 1.2), world * CFrame.new(0, 1.15 * tall, 0), CLOTH[rng:NextInteger(1, #CLOTH)])
		add(Vector3.one * 1.15, world * CFrame.new(0, 2.8 * tall, 0), SKIN[rng:NextInteger(1, #SKIN)], Enum.PartType.Ball)
		local flat = cf:PointToObjectSpace(world.Position)
		table.insert(seat, { phase = rng:NextNumber(0, 6.28), will = rng:NextNumber(), side = math.abs(math.atan2(flat.X, flat.Z)) / math.pi })
	end
	folder.Parent = workspace
	mood, still = "idle", false
end

function ArenaCrowd.count()
	return #seat
end

function ArenaCrowd.mood(name)
	if MOODS[name] and mood ~= name then
		mood, still = name, false
	end
end

function ArenaCrowd.wave()
	waveAt, still = clock, false
end

function ArenaCrowd.step(dt)
	if not folder then
		return
	end
	clock += dt
	acc += dt
	if acc < (LiteMode.isOn() and 1 / 10 or 1 / 20) or still then
		return
	end
	acc = 0
	local m = MOODS[mood]
	local places = table.create(#parts)
	for i, s in ipairs(seat) do
		local up = s.will < m[3] and m[1] * math.abs(math.sin(clock * m[2] + s.phase)) or 0
		if waveAt then -- волна идёт от ворот (side = 0) к ложе императора (1) за секунду с небольшим
			local t = clock - waveAt - s.side * 1.1
			if t > 0 and t < 0.6 then
				up = math.max(up, 1.8 * math.sin(t / 0.6 * math.pi))
			end
		end
		local lift = Vector3.new(0, up, 0)
		places[i * 2 - 1], places[i * 2] = home[i * 2 - 1] + lift, home[i * 2] + lift
	end
	if waveAt and clock - waveAt > 1.8 then
		waveAt = nil
	end
	workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	still = mood == "hush" and not waveAt -- замерли: двигать некого, пока настроение не сменится
end

return ArenaCrowd
