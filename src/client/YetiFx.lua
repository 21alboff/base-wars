-- ModuleScript "YetiFx" -> StarterPlayerScripts.Client
-- Йети-рыбак у игрока: лёд и снегопад на арене, верёвка от удочки до крюка, лунка, ржавый шлем, тень подо льдом, рыбина, брызги и звуки.
-- Только картинка: зоны и урон считает Server.Trials.Yeti, формулы общие (Shared.YetiRules), время — его атрибуты
-- WindupAt, WindupLen, StrikeAt, SlapAt, BiteSpot. Зовёт BossStyles.yeti: after — когда кости уже стоят, в бою и на выходе, leave.
--
-- Выход — клип IceFishing 1:1 со временем показа. Секунды ниже — от выхода из ворот: рыбалка начинается на FISHING.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local R = require(Shared:WaitForChild("YetiRules"))
local Bank = require(Shared:WaitForChild("SoundBank"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local Crowd = require(script.Parent:WaitForChild("ArenaCrowd"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local YetiFx = {}
local rgb, V = Color3.fromRGB, Vector3.new
local SNOW, SHARD, SPLASH = rgb(236, 243, 252), { rgb(206, 232, 246), rgb(170, 208, 230), rgb(236, 246, 252) }, { rgb(140, 190, 214), rgb(178, 214, 230), rgb(104, 156, 186) }
local ICE, WATER, ROPE = rgb(118, 158, 182), rgb(8, 34, 52), rgb(92, 58, 30)
local FAR = 140 -- дальше этого от камеры ничего не рисуем
local HOME = 11 -- место босса от середины арены (ArenaMap.BOSS и pack)
local FLOOR, GATE = 48, 47 -- радиус песка и порог ворот

-- Точки модели в покое, от пола под боссом: перед −Z, правый бок +X
local ROD_TIP, HOOK, PALM, MOUTH = V(4.741, -2.185, -6.742), V(4.7, 6, -8), V(-4.75, 2.6, -0.5), V(0, 9.5, -2.5)
local HOLE, HOLE_R = V(0.5, 0, -4.5), 1.25
local FISHING = 4.5

local function ease(a, b, t)
	local k = math.clamp((t - a) / (b - a), 0, 1)
	return k * k * (3 - 2 * k)
end

local function feel(power, time)
	local f = workspace:FindFirstChild("CombatFeel")
	local e = f and f:FindFirstChild("Rumble")
	if e then
		e:Fire(power, time)
	end
end

local function part(shape, size, color, material, parent)
	local p = Instance.new("Part")
	p.Shape, p.Size, p.Color, p.Material = shape, size, color, material
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = parent
	return p
end
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- цилиндр плашмя
local function lay(p, at, r, thick)
	p.Size = V(thick, math.max(0.05, r * 2), math.max(0.05, r * 2))
	p.CFrame = CFrame.new(at) * UPRIGHT
end

-- Готовая модель из WeaponModels: { деталь, место от начала }. nil — ещё не скачалась. flat — силуэт: сплющена по своей оси Z
local function clone(name, k, parent, flat)
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild(name)
	local list = {}
	for _, p in ipairs(source and source:GetDescendants() or {}) do
		if p:IsA("BasePart") then
			local c = p:Clone()
			c.Anchored = true
			c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = false, false, false, false
			local rel, size = p.CFrame, p.Size * k
			rel = CFrame.new(rel.Position * k) * rel.Rotation
			if flat then
				local n = rel:VectorToObjectSpace(Vector3.zAxis)
				local x, y, z = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
				size = x > y and x > z and V(0.05, size.Y, size.Z) or y > z and V(size.X, 0.05, size.Z) or V(size.X, size.Y, 0.05)
				rel = CFrame.new(rel.X, rel.Y, 0) * rel.Rotation
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("SurfaceAppearance") then
						d:Destroy()
					end
				end
				if c:IsA("MeshPart") then
					c.TextureID = ""
				end
				c.Color, c.Material = WATER, Enum.Material.SmoothPlastic
			end
			c.Size = size
			c.CFrame = CFrame.new(0, -500, 0)
			c.Parent = parent
			table.insert(list, { c, rel })
		end
	end
	return #list > 0 and list or nil
end
local function put(list, cf)
	for _, e in ipairs(list or {}) do
		e[1].CFrame = cf and cf * e[2] or CFrame.new(0, -500, 0)
	end
end

------------------------------------------------------------------
-- Лёд и снегопад на всей арене: держатся, пока о них напоминают каждый кадр, потом тают
------------------------------------------------------------------
local ices = {} -- [рамка арены строкой] = { folder, disc, patches, r, last, melt }
local KEEP, MELT = 1.5, 1.2

local function freeze(at)
	local folder = Instance.new("Folder")
	folder.Name = "YetiIce"
	folder.Parent = workspace
	local ice = { folder = folder, at = at, r = 0, patches = {} }
	ice.disc = part(Enum.PartType.Cylinder, V(0.1, 0.1, 0.1), ICE, Enum.Material.Ice, folder)
	ice.disc.Reflectance = 0.12
	for i = 1, Fx.n(26) do -- снежные наносы: гуще к стене
		local a, r = i * 2.39996, FLOOR * math.sqrt((i - 0.3) / Fx.n(26)) * 0.97
		local p = part(Enum.PartType.Cylinder, V(0.1, 0.1, 0.1), SNOW, Enum.Material.Snow, folder)
		table.insert(ice.patches, { p, V(math.cos(a) * r, 0, math.sin(a) * r), 1.6 + 3.4 * (i * 0.618 % 1) * (0.5 + r / FLOOR) })
	end
	local cloud = part(Enum.PartType.Block, V(86, 1, 86), SNOW, Enum.Material.SmoothPlastic, folder)
	cloud.Transparency, cloud.CFrame = 1, at * CFrame.new(0, 27, 0)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture, pe.Color = Fx.TEX.glow, ColorSequence.new(SNOW)
	pe.EmissionDirection, pe.SpreadAngle = Enum.NormalId.Bottom, Vector2.new(14, 14)
	pe.Size, pe.Transparency = NumberSequence.new(0.42), NumberSequence.new(0.1)
	pe.Lifetime, pe.Speed, pe.Rate = NumberRange.new(4, 5), NumberRange.new(5, 7), Fx.n(90)
	pe.LightInfluence = 0.5
	pe.Parent = cloud
	ice.snow = pe
	return ice
end

-- Ледяной круг радиуса r прижат к воротам изнутри: растёт от них через всю арену
local function spread(ice, r, gone)
	ice.r = r
	local mid = ice.at * V(0, 0, GATE + 1 - r)
	lay(ice.disc, V(mid.X, ice.at.Y + 0.05, mid.Z), r, 0.1)
	ice.disc.Transparency = gone
	for _, s in ipairs(ice.patches) do
		local p = ice.at * s[2]
		local inside = r - (V(p.X, 0, p.Z) - V(mid.X, 0, mid.Z)).Magnitude
		lay(s[1], V(p.X, ice.at.Y + 0.07, p.Z), s[3] * ease(0, 7, inside), 0.12)
		s[1].Transparency = inside > 0 and gone or 1
	end
end

local function touch(home, r)
	local at = home * CFrame.new(0, 0, -HOME)
	local all = workspace:FindFirstChild("TrialCorridors")
	for _, c in ipairs(all and all:GetChildren() or {}) do -- в бою босс ходит: середину берём у самой арены
		local own = c:GetAttribute("At")
		if typeof(own) == "CFrame" and (own.Position - home.Position).Magnitude < 70 then
			at = own
		end
	end
	local key = string.format("%d:%d", at.X, at.Z)
	local ice = ices[key]
	if not ice then
		ice = freeze(CFrame.new(at.X, home.Y, at.Z) * at.Rotation)
		ices[key] = ice
	end
	ice.last, ice.snow.Enabled = os.clock(), true
	return ice, r and spread(ice, r, 0)
end

RunService.Heartbeat:Connect(function()
	for key, ice in pairs(ices) do
		local idle = os.clock() - ice.last - KEEP
		if idle > MELT then
			ice.folder:Destroy()
			ices[key] = nil
		elseif idle > 0 then
			ice.snow.Enabled = false
			spread(ice, ice.r, idle / MELT)
		end
	end
end)

------------------------------------------------------------------
-- Брызги, осколки, снег
------------------------------------------------------------------
local function shards(p, count, speed, up, size)
	Fx.chunks({ center = p + V(0, 0.2, 0), floor = p.Y, count = count, size = size or 0.4, speed = speed, up = up, colors = SHARD, material = Enum.Material.Ice })
end
local function snow(p, count, size, speed)
	Fx.puffs({ at = p + V(0, 0.5, 0), color = SNOW, count = count, size = size, speed = speed or 5, alpha = 0.7 })
end
local function splash(p, count, up, speed, size)
	Fx.chunks({ center = p + V(0, 0.2, 0), floor = p.Y, count = count, size = size or 0.45, speed = speed or 4, up = up, colors = SPLASH, material = Enum.Material.Glass })
	Fx.puffs({ at = p + V(0, 0.8, 0), color = SPLASH[2], count = math.ceil(count / 4), size = 1.4 + up * 0.09, speed = up * 0.4, alpha = 0.55 })
end
local function sound(name, p, pitch, volume)
	Bank.at(name, p, { near = 35, life = 4, fade = 0.3, pitch = pitch, volume = volume, important = true })
end

------------------------------------------------------------------
-- Выход
------------------------------------------------------------------
local show = nil -- звук выхода, пока он идёт
local function f(t) -- секунда рыбалки → секунда выхода
	return FISHING + t
end

-- { секунда, что случилось(рамка босса на льду) }. Звук всего выхода записан одним файлом (YetiShow)
local EVENTS = {
	{ 0.64, function()
		feel(0.4, 0.3)
	end },
	{ f(0.62), function(at)
		snow(at * V(5.6, 0, -1.2), 4, 1.8)
	end },
	{ f(1.62), function(at)
		shards(at * HOLE, 8, 4, 8)
		feel(0.25, 0.2)
	end },
	{ f(4.08), function(at)
		splash(at * HOLE, 9, 9)
	end },
	{ f(4.72), function(at)
		shards(at * V(-5.6, 0, -1.7), 8, 3.5, 7)
		snow(at * V(-5.6, 0, -1.7), 4, 1.8)
		feel(0.25, 0.2)
	end },
	{ f(5.32), function(at) -- сел
		for i = 0, 7 do
			snow(at * (CFrame.Angles(0, i * math.pi / 4, 0) * V(0, 0, -3)), 2, 3, 8)
		end
		shards(at.Position, 10, 9, 6)
		feel(0.6, 0.35)
	end },
	{ f(6.68), function(at)
		splash(at * HOLE, 7, 8, 2)
	end },
	{ f(9.4), function(at) -- клюёт
		splash(at * HOLE, 9, 9, 3)
		feel(0.3, 0.2)
	end },
	{ f(9.9), function(at)
		splash(at * HOLE, 7, 8, 3)
	end },
	{ f(10.4), function(at)
		splash(at * HOLE, 22, 19, 4, 0.6)
		feel(0.4, 0.3)
	end },
	{ f(12.98), function(at) -- шлем упал за спиной
		snow(at * V(-3.4, 0, 13.5), 5, 2)
		shards(at * V(-3.4, 0, 13.5), 5, 4, 5)
	end },
	{ f(14.95), function(at)
		Crowd.mood("cheer")
		Bank.at("CrowdCheer", at.Position, { near = 90, far = 400, life = 4, fade = 1, important = true })
	end },
}

-- Шлем: висит на крюке, лежит в ладони, летит через плечо и катится по льду. c — секунда рыбалки
local function helmet(at, places, c)
	if c < 10.38 then
		return nil
	elseif c < 11.86 then
		local hook = at * places.Hook
		return CFrame.new(hook * HOOK - hook.UpVector * 2.9) * at.Rotation * CFrame.Angles(-0.28, 0.5 + 0.35 * math.sin(c * 6), 0)
	elseif c < 12.2 then
		return CFrame.new(at * places.HandL * PALM) * at.Rotation * CFrame.Angles(0, 0, c * 3)
	end
	local a, b, time = V(-3.6, 11, 0.4), V(-3.4, 1.3, 13.5), 12.98 - 12.2
	local q = c - 12.2
	if q < time then
		local v = (b - a) / time + V(0, 15 * time, 0)
		return at * CFrame.new(a + v * q - V(0, 15 * q * q, 0)) * CFrame.Angles(9 * q, 0, -3 * q)
	end
	q -= time
	local roll = 1 - math.exp(-q * 2.4)
	local hop = q < 0.34 and math.max(0, 5 * q - 15 * q * q) or math.max(0, 2.2 * (q - 0.34) - 15 * (q - 0.34) ^ 2)
	return at * CFrame.new(b + V(0, hop, 3 * roll)) * CFrame.Angles(9 * time + 3.4 * roll, 0, -2.3)
end

local function stage(st, kit, at, places)
	local walking = (st.a or 1) < 1
	local t = walking and (st.a or 0) * FISHING or st.shown == "IceFishing" and FISHING + st.shownAt or 99
	local home = at * CFrame.new(0, 0, -(st.away or 0)) -- место, к которому он идёт
	if t <= 0 then
		if not st.asked then -- звук выхода должен начаться вовремя
			st.asked = true
			local list = {} -- объектами Sound, а не строками: строку PreloadAsync просит как картинку и пишет «Asset type does not match» (Studio, 28.12.2026)
			for i, name in ipairs({ "YetiShow", "YetiBite", "YetiBreak" }) do
				list[i] = Instance.new("Sound")
				list[i].SoundId = Bank.assetId(Bank.Sfx[name])
			end
			task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, list)
		end
		return
	end
	if not st.began then
		st.began = true
		if t < 1 then
			show = Bank.at("YetiShow", home.Position, { near = 150, far = 500, life = 21, steady = true, important = "top" })
		end
	end
	if show and not st.synced and show.IsLoaded then -- файл доехал позже: догоняет показ
		st.synced = true
		if t > 0.15 then
			show.TimePosition = t
		end
	end
	local ice = touch(home, 0.3 + (FLOOR - 0.3) * ease(0.5, 4, t) ^ 0.8)
	local before = st.stageAt or 0
	st.stageAt = t
	for _, e in ipairs(EVENTS) do
		if before < e[1] and t >= e[1] and t - e[1] < 0.5 then
			e[2](home)
		end
	end
	local c = t - FISHING
	local now = os.clock()
	if t > 0.62 and t < 3.4 and now >= (st.gustAt or 0) then -- метель из ворот
		st.gustAt = now + 0.05
		local k = Fx.rand(0, 1)
		Fx.emit(ice.at * CFrame.new(Fx.rand(-7, 7), Fx.rand(0.5, 14), GATE - 14 * k) * CFrame.Angles(math.rad(-90), 0, 0), {
			Texture = Fx.TEX.puff, LightEmission = 0.1, LightInfluence = 0.6, Color = ColorSequence.new(SNOW), Size = NumberSequence.new(3, 8),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.55), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.8, 1.4), Speed = NumberRange.new(16, 26), SpreadAngle = Vector2.new(12, 12), Drag = 1.2, Rotation = NumberRange.new(0, 360),
		}, 2)
	end
	if c > 1.8 and c < 3.95 and now >= (st.drillAt or 0) then -- сверлит: ледяная крошка
		st.drillAt = now + 0.07
		shards(home * HOLE, 3, 3.5, 7, 0.3)
	end
	local hole = c > 0 and t < 90 and HOLE_R * ease(1.8, 2.6, c) or 0
	if hole > 0 then
		lay(kit.rim, home * HOLE + V(0, 0.09, 0), hole + 0.75, 0.12)
		lay(kit.hole, home * HOLE + V(0, 0.12, 0), hole, 0.12)
	end
	local cf = t < 90 and helmet(at, places, c) or nil
	if cf and not kit.helmet then
		kit.helmet = clone("Yeti_Helmet", 1.15, kit.folder)
	end
	if cf or t < 90 then
		put(kit.helmet, cf)
	end
end

-- Показ кончился: звук выхода не тянется в бой. Лёд остаётся, его подхватывает бой
function YetiFx.leave()
	if show and show.Parent then
		show:Destroy()
	end
	show = nil
end

------------------------------------------------------------------
-- Рыбина и её тень
------------------------------------------------------------------
local BITE_TIME, POOL_R = 1.05, 3.6

local function shadow(kit, at, model, srv, windup, len, spot)
	if not kit.shade then
		kit.shade = clone("Yeti_Fish", 0.85, kit.folder, true)
	end
	local swim = len - R.LOCK.bite
	local from = V(at.X, spot.Y, at.Z) + at.LookVector * 5
	local k = ease(0.1, swim, srv - windup)
	local way = V(spot.X - from.X, 0, spot.Z - from.Z)
	local dir = way.Magnitude > 1 and way.Unit or at.LookVector
	local side = dir:Cross(Vector3.yAxis)
	local wave = math.sin((srv - windup) * 9)
	local p = from + way * k + side * wave * 1.1 * (1 - k)
	local nose = (dir + side * 0.22 * wave).Unit -- нос рыбины — её ось +Y, плоская сторона — Z
	put(kit.shade, CFrame.fromMatrix(V(p.X, spot.Y - 0.01, p.Z), nose:Cross(Vector3.yAxis), nose, Vector3.yAxis))
end

local function leapFish(kit, srv)
	local b = kit.bite
	local q = b and (srv - b.at) / BITE_TIME
	if not b or q > 1.9 then
		if b then
			kit.bite = nil
			put(kit.fish, nil)
			kit.pool.CFrame, kit.poolRim.CFrame = CFrame.new(0, -500, 0), CFrame.new(0, -500, 0)
		end
		return
	end
	local open = POOL_R * ease(-0.03, 0.08, q) * (1 - ease(1.05, 1.85, q))
	lay(kit.poolRim, b.p + V(0, -0.03, 0), open > 0.1 and open + 0.8 or 0, 0.12)
	lay(kit.pool, b.p, open, 0.12)
	if q >= 1 then
		put(kit.fish, nil)
		if not b.fell then
			b.fell = true
			splash(b.p, 14, 13, 7)
		end
		return
	end
	local high = -8 + 15.5 * math.sin(math.min(1, q * 1.02) * math.pi) ^ 0.75
	put(kit.fish, CFrame.lookAt(b.p, b.p + b.dir) * CFrame.new(0, high, -2 * q) * CFrame.Angles(-math.pi * ease(0.34, 0.86, q) * 1.02, 0, 0) * CFrame.Angles(0, 0.5 + 1.2 * q, 0) * CFrame.new(0, -6.5, 0))
end

------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------
local function build(parent)
	local folder = Instance.new("Model")
	folder.Name = "YetiThings"
	local round, block = Enum.PartType.Cylinder, Enum.PartType.Block
	local kit = { folder = folder }
	kit.rope = part(block, V(0.16, 0.16, 1), ROPE, Enum.Material.Fabric, folder)
	kit.rim, kit.hole = part(round, V(0.1, 0.1, 0.1), SNOW, Enum.Material.Snow, folder), part(round, V(0.1, 0.1, 0.1), WATER, Enum.Material.SmoothPlastic, folder)
	kit.poolRim, kit.pool = part(round, V(0.1, 0.1, 0.1), SNOW, Enum.Material.Snow, folder), part(round, V(0.1, 0.1, 0.1), WATER, Enum.Material.SmoothPlastic, folder)
	kit.hole.Reflectance, kit.pool.Reflectance = 0.1, 0.1
	folder.Parent = parent
	return kit
end

local function rope(kit, at, places)
	local a, b = at * places.Rod * ROD_TIP, at * places.Hook * HOOK
	local long = (b - a).Magnitude
	kit.rope.Size = V(0.16, 0.16, math.max(0.05, long))
	kit.rope.CFrame = long > 0.1 and CFrame.lookAt((a + b) / 2, b) or CFrame.new(a)
end

function YetiFx.after(st, srv)
	local model = st.model
	if model and (model:GetAttribute("Waking") or not st.root) or next(st.actor.now) == nil then
		return -- на выходе вместо него показывают копию; в самый первый кадр позы ещё нет
	end
	local at = st.ground
	if model then
		local pos = st.root.Position
		at = CFrame.new(pos.X, model:GetAttribute("FloorY") or pos.Y - st.height, pos.Z) * CFrame.Angles(0, st.yaw or 0, 0)
	end
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - at.Position).Magnitude > FAR then
		return
	end
	if not st.kit or not st.kit.folder.Parent then
		st.kit = build(model or st.holder)
	end
	local kit, places = st.kit, Clips.places(st.actor)
	rope(kit, at, places)
	local now = os.clock()
	if now >= (st.breathAt or now + 1) then -- пар изо рта
		Fx.puffs({ at = at * places.Head * MOUTH, color = SNOW, count = 2, size = 1.1, speed = 1.5, alpha = 0.4, life = 1.1, rise = 1 })
	end
	st.breathAt = (not st.breathAt or now >= st.breathAt) and now + 2.3 or st.breathAt
	if not model then
		return stage(st, kit, at, places)
	end

	local ice = touch(at)
	if ice.r < FLOOR then -- показ пропустили: лёд схватывается быстро
		spread(ice, math.min(FLOOR, ice.r + math.max(1, ice.r * 0.12)), 0)
	end
	local function attr(key)
		local v = model:GetAttribute(key)
		return type(v) == "number" and v or nil
	end
	local move, windup, len, spot = model:GetAttribute("Move"), attr("WindupAt"), attr("WindupLen") or 1, model:GetAttribute("BiteSpot")
	st.did = st.did or {}
	local function first(key, v) -- один раз на каждое новое время; опоздавшее пропускаем
		if v and v ~= st.did[key] and srv >= v then
			st.did[key] = v
			return srv - v < 0.5
		end
		return false
	end
	if first("WindupAt", windup) then
		sound(move == "hook" and "BossGrind" or "BossSnort", at.Position, move == "hook" and 1.5 or 0.75, 0.8)
	end
	if windup and move == "bite" and typeof(spot) == "Vector3" then
		shadow(kit, at, model, srv, windup, len, spot)
	else
		put(kit.shade, nil)
	end
	-- звуки записаны с разбегом: рыбина начинает за 0,18 с до удара, бур — за секунду
	if windup and move == "bite" and typeof(spot) == "Vector3" and first("BiteSound", windup + len - 0.18) then
		sound("YetiBite", spot)
	elseif windup and move == "break" and first("BreakSound", windup + len - 0.95) then
		sound("YetiBreak", at.Position)
	end
	if first("StrikeAt", attr("StrikeAt")) then
		if move == "hook" then
			local p = at * places.Hook * HOOK
			shards(V(p.X, at.Y, p.Z), 8, 6, 7)
			sound("BossCrack", p, 1.3)
			feel(0.25, 0.2)
		elseif move == "slap" then
			Fx.arc({ cf = at, y = 3.4, r = 6, r1 = 8.5, from = -R.SLAP_HALF, to = R.SLAP_HALF, width = 2.2, color = SHARD[2], core = SNOW, life = 0.3 })
			snow(at * V(0, 3, -7), 6, 2.4, 9)
			sound("BossStep", at.Position, 1.5)
			feel(0.35, 0.2)
		elseif move == "bite" and typeof(spot) == "Vector3" then
			local dir = V(spot.X - at.X, 0, spot.Z - at.Z)
			kit.fish = kit.fish or clone("Yeti_Fish", 1.15, kit.folder)
			kit.bite = { at = srv, p = spot, dir = dir.Magnitude > 1 and dir.Unit or at.LookVector }
			splash(spot, 26, 21, 8, 0.8)
			shards(spot, 14, 11, 11, 1)
			feel(0.7, 0.35)
		elseif move == "break" then
			local drill = at * V(R.DRILL_X, 0, R.DRILL_Z)
			shards(drill, 16, 10, 13, 0.8)
			snow(drill, 8, 3.4, 11)
			feel(1, 0.6)
			local marks = {}
			for _, holder in ipairs(model.Parent and model.Parent:GetChildren() or {}) do
				for _, p in ipairs(holder.Name == "BossMarks" and holder:GetChildren() or {}) do
					if p.Name == "IceWater" then
						table.insert(marks, p.Position)
					end
				end
			end
			for i, p in ipairs(marks) do -- трещины бегут от бура к стенам
				Fx.after((p - drill).Magnitude * 0.018, function()
					if i % 2 == 0 then
						splash(p, 5, 9)
					else
						shards(p, 4, 5, 8, 0.6)
					end
				end)
			end
		end
	end
	if first("SlapAt", attr("SlapAt")) then
		Fx.arc({ cf = at, y = 3.4, r = 6, r1 = 8.5, from = R.SLAP_HALF, to = -R.SLAP_HALF, width = 2.2, color = SHARD[2], core = SNOW, life = 0.3 })
		sound("BossStep", at.Position, 1.7)
		feel(0.3, 0.2)
	end
	leapFish(kit, srv)
	if first("DieAt", attr("DieAt")) then
		sound("BossGroan", at.Position, 0.6)
	end
end

return YetiFx
