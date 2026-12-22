-- LocalScript "Grass" -> StarterPlayerScripts.Client
-- Луговая трава поля боя: растёт вокруг героя и приминается под ногами героев, бойцов и существ, след потом
-- поднимается. Только картинка у этого игрока: в сети и на сервере травы нет, на бой она не влияет.
-- Где и какой пучок растёт, решает Shared.GrassRules, здесь — детали и нагрузка:
--   • пучки берутся из запаса и переставляются за героем, новые не создаются без конца;
--   • каждый кадр двигаются только примятые и растущие, остальные стоят (кроме ветра рядом с камерой);
--   • почва узнаётся одним лучом на клетку и запоминается: на дороге, скале, песке и в воде травы нет;
--   • если кадров мало, радиус уменьшается сам. Числа — Config.Graphics.Grass, для телефона — Lite.Grass.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Rules = require(Shared:WaitForChild("GrassRules"))
local HomeWorlds = require(Shared:WaitForChild("HomeWorlds"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Map = Config.Map

local player = Players.LocalPlayer
local templates = ReplicatedStorage:WaitForChild("GrassModels", 30)
if not templates then
	return -- старый файл места без шаблонов: играем без травы
end

-- сервер меняет запасные шаблоны на кочки из облака (WeaponModels.server.lua); не дождались — берём запасные
local deadline = os.clock() + 25
for _, kind in ipairs(Rules.Kinds) do
	while os.clock() < deadline do
		local t = templates:FindFirstChild(kind.name)
		if t and t:GetAttribute("Cloud") then
			break
		end
		task.wait(0.5)
	end
end

local kinds = {}
for i, kind in ipairs(Rules.Kinds) do
	local t = templates:WaitForChild(kind.name, 30)
	if not t then
		return
	end
	local s = t.Size
	local k = kind.width / ((s.X + s.Z) / 2)
	kinds[i] = { template = t, x = s.X * k, z = s.Z * k, height = kind.height, free = {} }
end

local folder = Instance.new("Folder")
folder.Name = "Grass"
folder.Parent = workspace

local camps = Rules.camps(Config)
local home = nil -- своя база, на которой стоит герой: { origin, land }; на поле боя nil
local AWAY = CFrame.new(0, -400, 0) -- здесь лежит запас: под землёй, камера сюда не смотрит
local RIM = 7 -- у края радиуса пучки ниже, поэтому граница травы не видна
local RAYS = 60 -- лучей за кадр

local tufts = {} -- [номер клетки] = пучок на поле
local live = {} -- пучки, которые сейчас двигаются: растут, прячутся, примяты
local ground = {} -- [номер клетки] = CFrame земли или false, если травы там нет
local cfg = nil
local offsets = {} -- клетки круга от середины к краю: { di, dj, расстояние }
local radius = 0
local quality = 1 -- доля радиуса, которую тянет это устройство
local centerI, centerJ = nil, nil
local cursor = 1

local function key(i, j)
	return i * 4096 + j
end

local function release(id, t)
	tufts[id] = nil
	live[t] = nil
	t.part.CFrame = AWAY
	table.insert(kinds[t.kind].free, t.part)
end

local function clear()
	for id, t in pairs(tufts) do
		release(id, t)
	end
	centerI = nil
end

-- Настройки режима графики: другой шаг — другие клетки, поэтому всё расставляется заново
local function setup()
	clear()
	table.clear(ground)
	cfg = LiteMode.get("Grass") or { Enabled = false }
	table.clear(offsets)
	if not cfg.Enabled then
		return
	end
	local n = math.ceil(cfg.Radius / cfg.Step)
	for i = -n, n do
		for j = -n, n do
			local d = math.sqrt(i * i + j * j) * cfg.Step
			if d <= cfg.Radius then
				table.insert(offsets, { i, j, d })
			end
		end
	end
	table.sort(offsets, function(a, b)
		return a[3] < b[3]
	end)
	quality = 1
	radius = cfg.Radius
end
setup()
LiteMode.Changed:Connect(setup)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = false
local rayWorld = nil

-- Земля под точкой: CFrame, верх которого смотрит по склону. false — травы тут не бывает, nil — рельеф ещё не приехал
local function groundAt(x, z)
	local world = workspace:FindFirstChild("World")
	if world ~= rayWorld or not rayWorld then
		rayWorld = world
		rayParams.FilterDescendantsInstances = { workspace.Terrain, world, workspace:FindFirstChild("HomeBases") }
	end
	local y = home and home.origin.Y + home.land.height(x - home.origin.X, z - home.origin.Z) or Geo.heightAt(x, z)
	local hit = workspace:Raycast(Vector3.new(x, y + 10, z), Vector3.new(0, -22, 0), rayParams)
	if not hit then
		return nil
	end
	local up = hit.Normal
	if hit.Instance ~= workspace.Terrain or not (hit.Material == Enum.Material.Grass or hit.Material == Enum.Material.LeafyGrass) or up.Y < 0.72 then
		return false
	end
	local side = up:Cross(Vector3.zAxis).Unit
	return CFrame.fromMatrix(hit.Position, side, up)
end

local function place(id, i, j)
	local x, z, yaw, kind, tall = Rules.tuft(i, j, cfg.Step, camps)
	if not x then
		ground[id] = false
		return false
	end
	local base = ground[id]
	local cast = base == nil
	if cast then
		base = groundAt(x, z)
		ground[id] = base
	end
	if base then
		local k = kinds[kind]
		local part = table.remove(k.free)
		if not part then
			part = k.template:Clone()
			part.Name = Rules.Kinds[kind].name
			part.CFrame = AWAY
			part.Parent = folder
		end
		local t = {
			part = part, kind = kind, i = i, j = j, base = base, x = base.X, y = base.Y, z = base.Z,
			turn = CFrame.Angles(0, yaw, 0), height = k.height * tall, seed = x * 0.13 + z * 0.09,
			grown = 0, want = 1, squash = 1,
			p = 0, gx = 0, gz = 0, hold = 0, goal = 0, hx = 0, hz = 0,
		}
		part.Size = Vector3.new(k.x, t.height, k.z)
		tufts[id] = t
		live[t] = id
	end
	return cast
end

local moveParts, moveFrames = {}, {}
local function pose(t, sway)
	local h, lean = Rules.shape(t.p)
	-- сжать пучок дороже, чем наклонить: размер меняем, только когда разница видна
	if math.abs(h - t.squash) > 0.04 or (h == 1 and t.squash ~= 1) then
		t.squash = h
		local size = t.part.Size
		t.part.Size = Vector3.new(size.X, t.height * h, size.Z)
	end
	local tall = t.height * t.squash
	local cf = t.base * CFrame.new(0, -(1 - t.grown) * tall - 0.22, 0) -- низ карточек в земле и на склоне
	if t.p > 0 and math.abs(t.gx) + math.abs(t.gz) > 1e-3 then
		cf *= CFrame.fromAxisAngle(Vector3.new(t.gz, 0, -t.gx).Unit, lean)
	end
	if sway ~= 0 then
		cf *= CFrame.Angles(sway, 0, sway * 0.6)
	end
	table.insert(moveParts, t.part)
	table.insert(moveFrames, cf * t.turn * CFrame.new(0, tall / 2, 0))
end

------------------------------------------------------------------
-- Кто мнёт траву: герои, бойцы, скелеты и существа рядом
------------------------------------------------------------------
local walkers = {} -- { { part, x, y, z } } ближайшие
local walkerTimer = 0

local function rootOf(model)
	return model:IsA("Model") and (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) or nil
end

local function gather(center)
	local found, known = {}, {}
	for _, w in ipairs(walkers) do
		known[w.part] = w
	end
	local function add(model)
		local part = rootOf(model)
		if part and part:IsA("BasePart") then
			local d = part.Position - center
			local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
			if flat < radius + 4 then
				local w = known[part] or { part = part, x = part.Position.X, z = part.Position.Z }
				w.d = model == player.Character and -1 or flat
				-- кабан, голем и конь приминают шире человека
				w.r = Rules.PressRadius + math.clamp((math.max(part.Size.X, part.Size.Z) - 2) * 0.4, 0, 1.6)
				table.insert(found, w)
			end
		end
	end
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then
			add(m) -- игроки и герой бота
		end
	end
	for _, name in ipairs({ "Arena", "Creeps", "SkillFx" }) do
		local f = workspace:FindFirstChild(name)
		for _, m in ipairs(f and f:GetChildren() or {}) do
			add(m)
		end
	end
	table.sort(found, function(a, b)
		return a.d < b.d
	end)
	for i = #found, cfg.Walkers + 1, -1 do
		found[i] = nil
	end
	walkers = found
end

local function trample(dt)
	local step = cfg.Step
	for _, w in ipairs(walkers) do
		if w.part.Parent then
			local p = w.part.Position
			local vx, vz = (p.X - w.x) / dt, (p.Z - w.z) / dt
			w.x, w.z = p.X, p.Z
			local reach = math.ceil(w.r / step) + 1
			local ci, cj = math.floor(p.X / step), math.floor(p.Z / step)
			for i = ci - reach, ci + reach do
				for j = cj - reach, cj + reach do
					local id = key(i, j)
					local t = tufts[id]
					if t and p.Y - t.y < 7 and p.Y - t.y > -2 then -- в прыжке и на мосту траву не мнут
						local goal, gx, gz = Rules.press(t.x, t.z, p.X, p.Z, vx, vz, w.r)
						if goal > t.goal then
							t.goal, t.hx, t.hz = goal, gx, gz
							live[t] = id
						end
					end
				end
			end
		end
	end
end

------------------------------------------------------------------
-- Расстановка вокруг героя
------------------------------------------------------------------
-- База, на которой стоит герой: её луга зеленеют так же, как поле боя (docs/home-worlds.md)
local function homeAt(p)
	local race, origin = player:GetAttribute("HomeRace"), player:GetAttribute("HomeOrigin")
	local land = type(race) == "string" and typeof(origin) == "CFrame" and HomeWorlds.get(race)
	if land and not land.classic and Vector3.new(p.X - origin.X, 0, p.Z - origin.Z).Magnitude < land.radius then
		if not home or home.land ~= land or home.origin ~= origin then
			clear()
			table.clear(ground)
			home = { origin = origin, land = land }
		end
		return true
	end
	return false
end

local function heroAt()
	local cam = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local at = root and root.Position or cam and cam.Focus.Position
	if not at then
		return nil
	end
	if math.abs(at.X) > Map.HalfX + 30 or math.abs(at.Z) > Map.HalfZ + 30 then
		if not homeAt(at) then
			return nil -- лобби, Коридор
		end
	elseif home then
		clear()
		table.clear(ground)
		home = nil
	end
	-- трава нужнее там, куда смотрит камера
	local look = cam and cam.CFrame.LookVector or Vector3.zero
	return Vector3.new(at.X + look.X * radius * 0.35, at.Y, at.Z + look.Z * radius * 0.35)
end

local function wantAt(t)
	local d = math.sqrt((t.i - centerI) ^ 2 + (t.j - centerJ) ^ 2) * cfg.Step
	return d > radius and 0 or math.clamp((radius - d) / RIM + 0.25, 0, 1)
end

local function arrange(center)
	local i, j = math.floor(center.X / cfg.Step), math.floor(center.Z / cfg.Step)
	if i ~= centerI or j ~= centerJ then
		centerI, centerJ, cursor = i, j, 1
		for id, t in pairs(tufts) do
			local want = wantAt(t)
			if want ~= t.want then
				t.want = want
				live[t] = id
			end
		end
	end
	local rays = 0
	while cursor <= #offsets and rays < RAYS do
		local o = offsets[cursor]
		if o[3] > radius then
			break
		end
		local ti, tj = i + o[1], j + o[2]
		local id = key(ti, tj)
		if not tufts[id] and ground[id] ~= false then
			if place(id, ti, tj) then
				rays += 1
			end
			local t = tufts[id]
			if t then
				t.want = wantAt(t)
			end
		end
		cursor += 1
	end
end

------------------------------------------------------------------
-- Нагрузка: меньше 24 кадров в секунду — радиус меньше, больше 45 — осторожно возвращаем
------------------------------------------------------------------
local slowTime, frames, calm = 0, 0, 0
local raises = 0
local function tune(dt)
	slowTime += dt
	frames += 1
	if slowTime < 3 then
		return
	end
	local fps = frames / slowTime
	slowTime, frames = 0, 0
	local was = quality
	if fps < 24 then
		quality = math.max(quality * 0.75, 0.35)
		calm = 0
	elseif fps > 45 and quality < 1 and raises < 3 then
		calm += 1
		if calm >= 4 then
			quality, calm, raises = math.min(quality / 0.75, 1), 0, raises + 1
		end
	end
	if quality ~= was then
		radius = cfg.Radius * quality
		centerI = nil
	end
end

local windTurn = 0
RunService.Heartbeat:Connect(function(dt)
	if not cfg.Enabled then
		return
	end
	local center = heroAt()
	if not center then
		if centerI then
			clear()
		end
		return
	end
	if dt <= 0 then
		return
	end
	tune(dt)
	arrange(center)
	walkerTimer -= dt
	if walkerTimer <= 0 then
		walkerTimer = 0.3
		gather(center)
	end
	trample(dt)

	table.clear(moveParts)
	table.clear(moveFrames)
	local now = os.clock()
	local wind = quality == 1 and cfg.Wind or 0
	for t, id in pairs(live) do
		local change = t.want - t.grown
		t.grown = math.abs(change) < 0.02 and t.want or t.grown + change * (1 - math.exp(-dt * 7))
		local pressed = Rules.step(t, t.goal, t.hx, t.hz, dt)
		t.goal = 0
		if t.grown <= 0.02 and t.want == 0 then
			release(id, t)
		else
			pose(t, 0)
			if not pressed and t.grown == t.want then
				live[t] = nil
			end
		end
	end
	-- ветер: волны бегут по лугу, за кадр двигается каждый третий пучок
	if wind > 0 then
		windTurn = (windTurn + 1) % 3
		local reach = math.ceil(wind / cfg.Step)
		for i = centerI - reach, centerI + reach do
			if i % 3 == windTurn then
				for j = centerJ - reach, centerJ + reach do
					local t = tufts[key(i, j)]
					if t and not live[t] then
						pose(t, 0.05 * math.sin(now * 1.6 - t.seed * 2) + 0.03 * math.sin(now * 3.1 + t.seed * 5))
					end
				end
			end
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
