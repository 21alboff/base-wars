-- LocalScript "Grass" -> StarterPlayerScripts.Client
-- Луговая трава поля боя: растёт вокруг героя и приминается под ногами героев, бойцов и существ, след потом
-- поднимается. Только картинка у этого игрока: в сети и на сервере травы нет, на бой она не влияет.
-- Где и какой пучок растёт, решает Shared.GrassRules, здесь — детали и нагрузка:
--   • пучки берутся из запаса и переставляются за героем, новые не создаются без конца;
--   • каждый кадр двигаются только примятые и растущие, остальные стоят (кроме ветра рядом с камерой);
--   • почва узнаётся одним лучом на клетку и запоминается: на дороге, скале, песке и в воде травы нет;
--   • дальше Radius растут ярусы крупных редких пучков (Far): они не мнутся и не качаются, зато луг зелёный
--     до горизонта и не «подгружается» кругом. Ярусы плавно сменяют друг друга, пучок вдали растёт с нуля;
--   • если кадров мало, пучков меньше, но каждый шире: луг остаётся сплошным, земля между ними не оголяется (LEVELS). Числа — Config.Graphics.Grass, для телефона — Lite.Grass.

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

-- Сервер меняет запасные шаблоны на кочки из облака (WeaponModels.server.lua) и старые уничтожает. Недолго ждём,
-- не дождались — берём запасные, а приехавшие потом подменят и шаблон, и стоящие пучки (renew).
-- Картинка (Skin) приходит к игроку чуть позже самой кочки, без неё пучок — плоская одноцветная карточка
local function cloudy(t)
	return t ~= nil and t:GetAttribute("Cloud") == true and t:FindFirstChild("Skin") ~= nil
end
local deadline = os.clock() + 25
for _, kind in ipairs(Rules.Kinds) do
	while os.clock() < deadline and not cloudy(templates:FindFirstChild(kind.name)) do
		task.wait(0.5)
	end
end

local kinds = {} -- { template, x, z, height, free = { запас деталей }, cloud = кочка уже из облака }
local function useTemplate(k, kind, t)
	local s = t.Size
	local scale = kind.width / ((s.X + s.Z) / 2)
	k.template, k.x, k.z, k.cloud, k.free = t, s.X * scale, s.Z * scale, cloudy(t), {}
end
for i, kind in ipairs(Rules.Kinds) do
	local t = templates:WaitForChild(kind.name, 30)
	if not t then
		return
	end
	kinds[i] = { height = kind.height }
	useTemplate(kinds[i], kind, t)
end

local folder = Instance.new("Folder")
folder.Name = "Grass"
folder.Parent = workspace

local camps = Rules.camps(Config)
local home = nil -- своя база, на которой стоит герой: { origin, land }; на поле боя nil
local AWAY = CFrame.new(0, -400, 0) -- здесь лежит запас: под землёй, камера сюда не смотрит
local NEAR_LEAST = 20 -- подробный круг не сжимается сильнее: иначе видно, как трава растёт прямо перед героем
local FAR_LEAST = 140 -- и луг не кончается ближе этого
local MIN_WANT = 0.04 -- ниже этого пучка всё равно не видно
local RETRY = 1.5 -- через столько секунд снова ищем землю там, где рельеф ещё не приехал

-- Ярусы: 1 — подробная трава вокруг героя, дальше — крупные пучки. У каждого своя сетка клеток:
-- { step, size, tall, pad, from, fadeIn, to, fadeOut, tufts, ground, offsets, ci, cj, cursor, missed }
-- tufts — [номер клетки] = пучок, ground — CFrame земли или false, если травы там нет,
-- offsets — клетки круга от середины к краю { di, dj, расстояние }
local tiers = {}
local near = nil -- tiers[1]
local live = {} -- пучки, которые сейчас двигаются: растут, прячутся, примяты
local cfg = nil
local radius = 0
-- Сколько травы тянет это устройство. radius — доля подробного круга, near и far — доля пучков в нём и вдали
-- (1, 0.8 или 0.6; оставшиеся настолько же шире), reach — доля дальности последнего яруса
local LEVELS = {
	{ radius = 1, near = 1, far = 1, reach = 1 },
	{ radius = 0.85, near = 0.8, far = 1, reach = 0.85 },
	{ radius = 0.7, near = 0.6, far = 0.8, reach = 0.7 },
}
local level = 1
local placed = false -- на поле есть трава
local retryIn = 0

local function key(i, j)
	return i * 4096 + j
end

local function release(id, t)
	t.tier.tufts[id] = nil
	live[t] = nil
	local k = kinds[t.kind]
	if t.template ~= k.template or t.cloud ~= k.cloud then
		t.part:Destroy() -- пучок по старому шаблону в запас не нужен
		return
	end
	t.part.CFrame = AWAY
	table.insert(k.free, t.part)
end

local function clear()
	for _, tier in ipairs(tiers) do
		for id, t in pairs(tier.tufts) do
			release(id, t)
		end
		tier.ci = nil
	end
	placed = false
end

local function forget()
	clear()
	for _, tier in ipairs(tiers) do
		table.clear(tier.ground)
	end
end

local function nearRadius(l)
	return math.max(cfg.Radius * l.radius, math.min(cfg.Radius, NEAR_LEAST))
end

-- Границы ярусов для нынешнего уровня: дальний ярус начинается там, где сходит на нет предыдущий
local function bounds()
	local l = LEVELS[level]
	radius = nearRadius(l)
	local from, fade = 0, 1
	for i, tier in ipairs(tiers) do
		tier.from, tier.fadeIn = from, fade
		tier.keep = tier.far and l.far or l.near
		tier.wide = 1 / math.sqrt(tier.keep)
		if i == 1 then
			tier.to = radius
		elseif i == #tiers then
			tier.to = math.max(tier.full * l.reach, math.min(tier.full, FAR_LEAST))
		end
		from, fade = tier.to, tier.fadeOut
		tier.ci = nil
	end
end

-- Настройки режима графики: другой шаг — другие клетки, поэтому всё расставляется заново
local function setup()
	clear()
	for _, k in ipairs(kinds) do -- в лёгкой графике пучков втрое меньше: старый запас не держим
		for _, part in ipairs(k.free) do
			part:Destroy()
		end
		k.free = {}
	end
	tiers = {}
	cfg = LiteMode.get("Grass") or { Enabled = false }
	if not cfg.Enabled then
		return
	end
	local list = { { To = cfg.Radius, Step = cfg.Step, Size = 1, Tall = 1, Fade = cfg.Fade } }
	for _, f in ipairs(cfg.Far or {}) do
		table.insert(list, f)
	end
	local inner = 0 -- ближе этого ярус не нужен даже при самом низком качестве
	for n, f in ipairs(list) do
		local tier = { step = f.Step, size = f.Size, tall = f.Tall, to = f.To, full = f.To, fadeOut = f.Fade, far = n > 1,
			pad = (f.Size - 1) * 2.4, tufts = {}, ground = {}, offsets = {}, cursor = 1 }
		local reach = math.ceil(f.To / f.Step)
		for i = -reach, reach do
			for j = -reach, reach do
				local d = math.sqrt(i * i + j * j) * f.Step
				if d <= f.To and d >= inner then
					table.insert(tier.offsets, { i, j, d })
				end
			end
		end
		table.sort(tier.offsets, function(a, b)
			return a[3] < b[3]
		end)
		tiers[n] = tier
		inner = (n == 1 and nearRadius(LEVELS[#LEVELS]) or f.To) - f.Fade
	end
	near = tiers[1]
	level = 1
	bounds()
end
setup()
LiteMode.Changed:Connect(setup)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = false
local rayWorld, rayHomes = nil, nil

-- Луч вниз: точка и наклон травы. false — травы тут не бывает, nil — рельеф ещё не приехал
local function castAt(x, z)
	local y = home and home.origin.Y + home.land.height(x - home.origin.X, z - home.origin.Z) or Geo.heightAt(x, z)
	local hit = workspace:Raycast(Vector3.new(x, y + 10, z), Vector3.new(0, -22, 0), rayParams)
	if not hit then
		return nil
	end
	if hit.Instance ~= workspace.Terrain or not (hit.Material == Enum.Material.Grass or hit.Material == Enum.Material.LeafyGrass) or hit.Normal.Y < 0.72 then
		return false
	end
	return hit.Position, hit.Normal
end

-- Замок строится и доезжает к игроку по частям, а к новому матчу меняется вместе с расой. Когда детали перестали
-- меняться, землю под ним узнаём заново (recheck): иначе трава стояла бы внутри зданий и на мостовой
local SETTLE = 1
local settleIn = nil -- через сколько секунд перепроверять
local function touched()
	settleIn = SETTLE
end
local function watchCastle(child)
	if string.match(child.Name, "^Castle%d$") then
		touched()
		child.DescendantAdded:Connect(touched)
	end
end
local function watchCastles(world)
	world.ChildAdded:Connect(watchCastle)
	world.ChildRemoved:Connect(function(child)
		if string.match(child.Name, "^Castle%d$") then
			touched()
		end
	end)
	for _, child in ipairs(world:GetChildren()) do
		watchCastle(child)
	end
end

-- Земля под пучком: CFrame, верх которого смотрит по склону, или false / nil, как у castAt; второе — сколько лучей ушло.
-- Широкий дальний пучок проверяется и по краям: иначе он заходил бы на дорогу и висел над изгибом склона.
local function groundAt(x, z, half)
	local world, homes = workspace:FindFirstChild("World"), workspace:FindFirstChild("HomeBases")
	if world ~= rayWorld or homes ~= rayHomes or not rayWorld then
		if world and world ~= rayWorld then
			watchCastles(world)
		end
		rayWorld, rayHomes = world, homes
		local list = { workspace.Terrain }
		table.insert(list, world)
		table.insert(list, homes)
		rayParams.FilterDescendantsInstances = list
	end
	local at, up = castAt(x, z)
	if not at then
		return at, 1
	end
	if half then
		local side = {}
		for n, d in ipairs({ { half, 0 }, { -half, 0 }, { 0, half }, { 0, -half } }) do
			local p = castAt(x + d[1], z + d[2])
			if not p then
				return p, 1 + n
			end
			side[n] = p
		end
		up = (side[3] - side[4]):Cross(side[1] - side[2]).Unit
		at = Vector3.new(x, math.min(at.Y, (side[1].Y + side[2].Y + side[3].Y + side[4].Y) / 4), z)
	end
	return CFrame.fromMatrix(at, up:Cross(Vector3.zAxis).Unit, up), half and 5 or 1
end

-- Поле (или остров базы), за которым земли нет и искать её незачем
local function inLand(x, z)
	if home then
		return (x - home.origin.X) ^ 2 + (z - home.origin.Z) ^ 2 < home.land.radius ^ 2
	end
	return math.abs(x) < Map.HalfX + Map.TerrainMargin and math.abs(z) < Map.HalfZ + Map.TerrainMargin
end

local function widthOf(t, height)
	local k, w = kinds[t.kind], t.tier.size * t.tier.wide
	return Vector3.new(k.x * w, height, k.z * w)
end

local function newPart(kind)
	local part = kinds[kind].template:Clone()
	part.Name = Rules.Kinds[kind].name
	part.CFrame = AWAY
	part.Parent = folder
	return part
end

-- Кочки из облака приехали после начала игры: новый шаблон, а стоящие пучки меняются на него понемногу за кадр
local RENEW = 40
local lookIn = 0
local stale = {} -- { ярус, номер клетки, пучок } по старому шаблону
local function renew(dt)
	lookIn -= dt
	if lookIn <= 0 then
		lookIn = 1
		for n, kind in ipairs(Rules.Kinds) do
			local k = kinds[n]
			local t = not k.cloud and templates:FindFirstChild(kind.name)
			if t and cloudy(t) then
				for _, part in ipairs(k.free) do
					part:Destroy()
				end
				useTemplate(k, kind, t)
				for i = #tiers, 1, -1 do -- список разбирается с конца: сначала трава вокруг героя
					for id, tuft in pairs(tiers[i].tufts) do
						if tuft.kind == n then
							table.insert(stale, { tiers[i], id, tuft })
						end
					end
				end
			end
		end
	end
	for _ = 1, math.min(RENEW, #stale) do
		local tier, id, t = table.unpack(table.remove(stale))
		if tier.tufts[id] == t then
			local old, k = t.part, kinds[t.kind]
			local part = newPart(t.kind)
			part.Size, part.CFrame = widthOf(t, old.Size.Y), old.CFrame
			t.part, t.template, t.cloud = part, k.template, k.cloud
			old:Destroy()
		end
	end
end

-- Ставит пучок в клетку, возвращает число лучей
local function place(tier, id, i, j, want)
	local x, z, yaw, kind, tall = Rules.tuft(i, j, tier.step, camps, tier.pad)
	if not x or not inLand(x, z) then
		tier.ground[id] = false
		return 0
	end
	if not Rules.kept(i, j, tier.keep) then
		return 0 -- устройство не тянет: пучков меньше, зато соседние шире
	end
	local base, rays = tier.ground[id], 0
	if base == nil then
		base, rays = groundAt(x, z, tier.far and tier.size * 1.7 or nil)
		tier.ground[id] = base
		tier.missed = tier.missed or base == nil
	end
	if base then
		local k = kinds[kind]
		local part = table.remove(k.free) or newPart(kind)
		local t = {
			tier = tier, part = part, template = k.template, cloud = k.cloud, kind = kind, i = i, j = j, base = base, x = base.X, y = base.Y, z = base.Z,
			turn = CFrame.Angles(0, yaw, 0), height = k.height * tall * tier.tall, seed = x * 0.13 + z * 0.09,
			sink = tier.far and 0.35 or 0.22, grown = 0, want = want, squash = 1,
			p = 0, gx = 0, gz = 0, hold = 0, goal = 0, hx = 0, hz = 0,
		}
		part.Size = widthOf(t, t.height)
		tier.tufts[id] = t
		live[t] = id
	end
	return rays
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
	local cf = t.base * CFrame.new(0, -(1 - t.grown) * tall - t.sink, 0) -- низ карточек в земле и на склоне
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
					local t = near.tufts[id]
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
			forget()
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
			return nil -- лобби, Арена
		end
	elseif home then
		forget()
		home = nil
	end
	return at -- круг стоит вокруг героя, а не по взгляду: иначе трава перерастала бы на каждый поворот камеры
end

local function wantAt(tier, i, j)
	local d = math.sqrt((i - tier.ci) ^ 2 + (j - tier.cj) ^ 2) * tier.step
	local want = Rules.grown(d, tier.from, tier.fadeIn, tier.to, tier.fadeOut)
	return want > MIN_WANT and want or 0
end

-- При редких кадрах герой за кадр пробегает несколько стадов, и трава вставала бы на столько же ближе к нему.
-- Поэтому круг сдвинут вперёд на путь до следующего кадра. При обычных кадрах сдвига нет.
local LEAD = 12 -- не дальше: позади героя тоже должна быть трава
local before, lag = nil, 0
local function ahead(center, dt)
	local path = before and (center - before) * Vector3.new(1, 0, 1) or Vector3.zero
	before = center
	lag = math.max(dt, lag * math.exp(-dt * 0.5)) -- кадры неровные: пару секунд помним самый долгий
	if lag < 0.05 or path.Magnitude < 0.1 or path.Magnitude > 60 * dt then
		return center -- кадров хватает, герой стоит или его перенесло
	end
	local lead = path / dt * lag
	return center + lead.Unit * math.min(lead.Magnitude, LEAD)
end

local doubts = {} -- { ярус, номер клетки, пучок }: пучки у замка, землю под которыми надо узнать заново
local function recheck(dt)
	if settleIn then
		settleIn -= dt
		if settleIn <= 0 then
			settleIn = nil
			doubts = {}
			for _, tier in ipairs(home and {} or tiers) do
				for id in pairs(tier.ground) do
					local i = math.floor((id + 2048) / 4096) -- обратно к key
					local x, z = (i + 0.5) * tier.step, (id - i * 4096 + 0.5) * tier.step
					if Geo.inCastle(x, z, tier.step * 2) then
						if tier.tufts[id] then
							table.insert(doubts, { tier, id, tier.tufts[id] })
						else
							tier.ground[id] = nil
						end
					end
				end
				tier.cursor = 1
			end
		end
	end
	local rays = 0
	while #doubts > 0 and rays < cfg.Rays do
		local tier, id, t = table.unpack(table.remove(doubts))
		if tier.tufts[id] == t then
			local base, spent = groundAt(t.x, t.z, tier.far and tier.size * 1.7 or nil)
			rays += spent
			if base then
				tier.ground[id], t.base, t.y = base, base, base.Y
				live[t] = id
			elseif base == false then
				tier.ground[id] = false
				release(id, t)
			end
		end
	end
end

local function arrange(center, dt)
	local rays, most = 0, cfg.Rays * math.clamp(dt * 60, 1, 3) -- при редких кадрах поле заполняется не дольше
	placed = true
	for _, tier in ipairs(tiers) do
		local tufts, ground = tier.tufts, tier.ground
		local i, j = math.floor(center.X / tier.step), math.floor(center.Z / tier.step)
		if i ~= tier.ci or j ~= tier.cj then
			tier.ci, tier.cj, tier.cursor, tier.missed = i, j, 1, false
			for id, t in pairs(tufts) do
				local want = wantAt(tier, t.i, t.j)
				if want ~= t.want then
					t.want = want
					live[t] = id
				end
			end
		end
		while tier.cursor <= #tier.offsets and rays < most do
			local o = tier.offsets[tier.cursor]
			if o[3] > tier.to then
				break
			end
			local ti, tj = i + o[1], j + o[2]
			local id = key(ti, tj)
			if not tufts[id] and ground[id] ~= false then
				local want = wantAt(tier, ti, tj)
				if want > 0 then
					rays += place(tier, id, ti, tj, want)
				end
			end
			tier.cursor += 1
		end
	end
end

------------------------------------------------------------------
-- Нагрузка: меньше 24 кадров в секунду — уровень травы ниже, больше 45 — осторожно возвращаем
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
	local was = level
	if fps <= 45 then
		calm = 0 -- спокойные окна считаются только подряд, иначе при скачках 60/30 трава моргает
	end
	if fps < 24 then
		level = math.min(level + 1, #LEVELS)
	elseif fps > 45 and level > 1 and raises < 3 then
		calm += 1
		if calm >= 4 then
			level, calm, raises = level - 1, 0, raises + 1
		end
	end
	if level ~= was then
		bounds()
		for _, tier in ipairs(tiers) do
			for id, t in pairs(tier.tufts) do
				if not Rules.kept(t.i, t.j, tier.keep) then
					release(id, t)
				else
					t.part.Size = widthOf(t, t.part.Size.Y)
				end
			end
		end
	end
end

local windTurn = 0
RunService.Heartbeat:Connect(function(dt)
	if not cfg.Enabled then
		return
	end
	local center = heroAt()
	if not center then
		if placed then
			forget() -- пока игрока нет, на поле могут построить замок другой расы
		end
		return
	end
	if dt <= 0 then
		return
	end
	tune(dt)
	retryIn -= dt
	if retryIn <= 0 then
		retryIn = RETRY
		for _, tier in ipairs(tiers) do
			if tier.missed then
				tier.cursor, tier.missed = 1, false
			end
		end
	end
	renew(dt)
	recheck(dt)
	arrange(ahead(center, dt), dt)
	walkerTimer -= dt
	if walkerTimer <= 0 then
		walkerTimer = 0.3
		gather(center)
	end
	trample(dt)

	table.clear(moveParts)
	table.clear(moveFrames)
	local now = os.clock()
	local wind = level == 1 and cfg.Wind or 0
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
		for i = near.ci - reach, near.ci + reach do
			if i % 3 == windTurn then
				for j = near.cj - reach, near.cj + reach do
					local t = near.tufts[key(i, j)]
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
