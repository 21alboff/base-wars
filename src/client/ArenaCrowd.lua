-- ModuleScript "ArenaCrowd" -> StarterPlayerScripts.Client
-- Зрители на трибунах арены. Живут только у этого игрока: сервер о них не знает, и сеть они не грузят.
--   ArenaCrowd.fill(cf)     — рассадить вокруг арены (cf — её середина на песке); на слабом устройстве их меньше
--   ArenaCrowd.refresh()    — пересадить, если сменилась графика или приехали модели
--   ArenaCrowd.mood(name)   — "idle" ждут, "hush" замерли, "cheer" вскакивают, "boo" недовольны
--   ArenaCrowd.wave()       — волна по трибунам от ворот (рёв босса)
--   ArenaCrowd.step(dt)     — кадр; ArenaCrowd.clear() — убрать
-- Подробные фигуры лежат в ReplicatedStorage.ArenaModels (кладёт Server.Trials.ArenaHD): у каждого зрителя две позы,
-- спокойная и с поднятыми руками, лишняя ждёт под песком. Моделей нет — зрители из двух деталей.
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

local DOWN = Vector3.new(0, -120, 0) -- сюда убирается поза, которой сейчас не видно
local folder, parts, home, seat = nil, {}, {}, {}
local figures = false
local around, share = nil, nil -- середина арены и доля зрителей, с которыми рассажены
local mood, waveAt, clock, acc, still = "idle", nil, 0, 0, false

function ArenaCrowd.clear()
	if folder then
		folder:Destroy()
	end
	folder, parts, home, seat, waveAt = nil, {}, {}, {}, nil
end

local function hasFigures()
	local models = ReplicatedStorage:FindFirstChild("ArenaModels")
	return models ~= nil and #models:GetChildren() >= 16
end

function ArenaCrowd.fill(cf)
	ArenaCrowd.clear()
	around, share = cf, LiteMode.get("CrowdShare", 0.42)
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
	local models = ReplicatedStorage:FindFirstChild("ArenaModels")
	figures = hasFigures()
	local function person(world)
		local tall, i = rng:NextNumber(0.94, 1.08), rng:NextInteger(1, 8)
		local turned = world * CFrame.Angles(0, rng:NextNumber(-0.35, 0.35), 0)
		for k, name in ipairs({ "Arena_Crowd_" .. i, "Arena_Crowd_" .. i .. "_Up" }) do
			local p = models:FindFirstChild(name):Clone()
			local at = turned * (p.CFrame - p.CFrame.Position * (1 - tall))
			p.Size *= tall
			p.CFrame = k == 1 and at or at + DOWN
			p.Parent = folder
			table.insert(parts, p)
			table.insert(home, at)
		end
	end
	for _, at in ipairs(Map.seats(share)) do
		local world = cf * at
		local flat = cf:PointToObjectSpace(world.Position)
		table.insert(seat, { phase = rng:NextNumber(0, 6.28), will = rng:NextNumber(), side = math.abs(math.atan2(flat.X, flat.Z)) / math.pi })
		if figures then
			person(world)
			continue
		end
		local tall = rng:NextNumber(0.9, 1.15)
		add(Vector3.new(1.6, 2.3 * tall, 1.2), world * CFrame.new(0, 1.15 * tall, 0), CLOTH[rng:NextInteger(1, #CLOTH)])
		add(Vector3.one * 1.15, world * CFrame.new(0, 2.8 * tall, 0), SKIN[rng:NextInteger(1, #SKIN)], Enum.PartType.Ball)
	end
	folder.Parent = workspace
	mood, still = "idle", false
end

function ArenaCrowd.refresh()
	if folder and (share ~= LiteMode.get("CrowdShare", 0.42) or figures ~= hasFigures()) then
		local was = mood
		ArenaCrowd.fill(around)
		mood = was
	end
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
		local wild = figures and s.will < m[3] and (mood == "cheer" or mood == "boo" and s.will < 0.3)
		local up = s.will < m[3] and m[1] * math.abs(math.sin(clock * m[2] + s.phase)) or 0
		if waveAt then -- волна идёт от ворот (side = 0) к ложе императора (1) за секунду с небольшим
			local t = clock - waveAt - s.side * 1.1
			if t > 0 and t < 0.6 then
				up, wild = math.max(up, 1.8 * math.sin(t / 0.6 * math.pi)), figures
			end
		end
		local lift = Vector3.new(0, up, 0)
		places[i * 2 - 1] = home[i * 2 - 1] + (wild and DOWN or lift)
		places[i * 2] = home[i * 2] + (figures and not wild and DOWN or lift)
	end
	if waveAt and clock - waveAt > 1.8 then
		waveAt = nil
	end
	workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	still = mood == "hush" and not waveAt -- замерли: двигать некого, пока настроение не сменится
end

return ArenaCrowd
