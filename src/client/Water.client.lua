-- LocalScript "Water" -> StarterPlayerScripts.Client
-- Вода в стиле ролика ilias: без симуляции, только картинки, которые скользят по поверхности.
--   • глубина выбирает цвет: у берега видно гальку, посередине бирюза и синие пятна;
--   • сетка солнечных бликов и белые струи бегут по течению с разной скоростью;
--   • пена прячет стык воды с берегом, у водопадов — бурная пена и брызги.
-- Картинки лежат на лентах Beam чуть выше настоящей воды рельефа: она остаётся (в ней плавают), ленты — только вид.
-- Рисует клиент, на сервере и в сети лент нет. Числа — Config.Graphics.Water, для телефона — Lite.Water.
-- Где течёт вода — Shared.WaterRules, картинки — tools/textures/make_water.py.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Rules = require(Shared:WaitForChild("WaterRules"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Map = Config.Map

local TEX = {
	Depth = "rbxassetid://132590653150300",
	Net = "rbxassetid://82320247550437",
	Streaks = "rbxassetid://125096438025137",
	Shore = "rbxassetid://137118915299915",
	Fall = "rbxassetid://113514143788555",
	Foam = "rbxassetid://81503290300798",
}

local function settings()
	return LiteMode.get("Water") or { Enabled = false }
end

------------------------------------------------------------------
-- Ленты
------------------------------------------------------------------
-- Все картинки двигает один счётчик: у соседних лент сдвиг одинаковый, поэтому на стыках рисунок не рвётся
-- (своя прокрутка у каждой ленты начиналась бы в разное время).
local strips = {} -- { beam, speed, extra, at (деталь), where (место от детали), far }
local dressed = setmetatable({}, { __mode = "k" }) -- [деталь лобби] = деталь с лентами: уже одета водой

-- Концы ленты: X — вдоль течения, Y — поперёк (по Y у ленты идёт ширина)
local function pin(rig, pos, along, across)
	local a = Instance.new("Attachment")
	a.CFrame = CFrame.fromMatrix(pos, along, across)
	a.Parent = rig
	return a
end

-- opt: tex, w0, w1, c0, c1 (изгиб), speed (картинок в секунду), segments, alpha (прозрачность), zoff, extra (только в полной графике)
local function strip(rig, a, b, opt)
	local beam = Instance.new("Beam")
	beam.Name = opt.name or "Water"
	beam:SetAttribute("KeepInLite", true) -- лёгкая графика гасит ленты огня и заклинаний, а вода нужна и там
	beam.Attachment0, beam.Attachment1 = a, b
	beam.Width0, beam.Width1 = opt.w0, opt.w1 or opt.w0
	beam.CurveSize0, beam.CurveSize1 = opt.c0 or 0, opt.c1 or 0
	beam.FaceCamera = false
	beam.Segments = opt.segments or 10
	beam.Texture = opt.tex
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureLength = opt.tiles or 1 -- картинка ложится на ленту целое число раз
	beam.TextureSpeed = 0
	beam.LightInfluence = 1
	beam.LightEmission = opt.glow or 0
	beam.ZOffset = opt.zoff or 0
	beam.Transparency = typeof(opt.alpha) == "NumberSequence" and opt.alpha or NumberSequence.new(opt.alpha or 0)
	beam.Parent = rig
	table.insert(strips, { beam = beam, speed = opt.speed or 0, extra = opt.extra, at = rig, where = (a.Position + b.Position) / 2, far = opt.far or 1 })
	return beam
end

local shownLite = nil
local clock, wait = 0, 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	wait -= dt
	local camera = workspace.CurrentCamera
	if #strips == 0 or not camera then
		return
	end
	if wait <= 0 or shownLite ~= LiteMode.isOn() then
		wait = 0.5
		shownLite = LiteMode.isOn()
		local cfg, eye = settings(), camera.CFrame.Position
		for i = #strips, 1, -1 do
			local s = strips[i]
			if not s.at:IsDescendantOf(workspace) then
				-- деталь лобби выгрузилась вместе с частью мира: вернётся — оденем заново
				s.beam:Destroy()
				table.remove(strips, i)
				for part, rig in pairs(dressed) do
					if rig == s.at then
						dressed[part] = nil
						if rig ~= part then
							rig:Destroy()
						end
					end
				end
			else
				local d = (s.at.CFrame:PointToWorldSpace(s.where) - eye).Magnitude
				s.beam.Enabled = cfg.Enabled and d < cfg.View * s.far and not (s.extra and not cfg.Extra)
			end
		end
	end
	for _, s in ipairs(strips) do
		if s.speed ~= 0 and s.beam.Enabled then
			s.beam:SetTextureOffset((-clock * s.speed) % 1) -- сдвиг растёт против хода картинки
		end
	end
end)

local function newRig(name, cf)
	local rig = Instance.new("Part")
	rig.Name = name
	rig.Anchored, rig.CanCollide, rig.CanQuery, rig.CanTouch, rig.CastShadow = true, false, false, false, false
	rig.Transparency = 1
	rig.Size = Vector3.new(1, 1, 1)
	rig.CFrame = cf
	return rig
end

-- Настоящая поверхность воды рельефа может стоять чуть выше или ниже расчётной: меряем лучом, как только рельеф
-- приехал к игроку, и ставим по ней все ленты этой реки.
local waterRay = RaycastParams.new()
waterRay.FilterType = Enum.RaycastFilterType.Include
waterRay.FilterDescendantsInstances = { workspace.Terrain }
waterRay.IgnoreWater = false
local function settle(rig, list)
	task.spawn(function()
		while rig.Parent do
			local camera = workspace.CurrentCamera
			local eye = camera and camera.CFrame.Position
			for i = 2, #list - 1 do
				local p = rig.CFrame:PointToWorldSpace(Vector3.new(list[i].x, 0, list[i].z))
				if eye and (p - eye).Magnitude < 400 then
					local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -10, 0), waterRay)
					if hit and hit.Material == Enum.Material.Water then
						rig.CFrame += Vector3.new(0, hit.Position.Y - p.Y, 0)
						return
					end
				end
			end
			task.wait(2)
		end
	end)
end

------------------------------------------------------------------
-- Река: глубина, блики, струи и кромка
------------------------------------------------------------------
local UP = Vector3.yAxis
-- лента по линии key списка точек от точки i до точки j; картинка плывёт от i к j
local function ribbon(rig, list, key, i, j, y, opt)
	local a, b = list[i], list[j]
	local hop = math.max(1, (j - i) // 2)
	local sa, sb = Rules.slope(list, i, key, hop), Rules.slope(list, j, key, hop)
	local ta, tb = Vector3.new(sa, 0, 1).Unit, Vector3.new(sb, 0, 1).Unit
	local third = (b.z - a.z) / 3
	opt.c0, opt.c1 = third * math.sqrt(1 + sa * sa), third * math.sqrt(1 + sb * sb)
	return strip(rig, pin(rig, Vector3.new(a[key], y, a.z), ta, UP:Cross(ta)), pin(rig, Vector3.new(b[key], y, b.z), tb, UP:Cross(tb)), opt)
end

-- scale — во сколько раз река лобби крупнее реки поля боя
local function river(rig, list, scale)
	local slow = 1 / scale
	for i = 1, #list - 2, 2 do
		local w0, w1 = list[i].width + 5 * scale, list[i + 2].width + 5 * scale -- края лент уходят под берег
		local function wide(y, opt)
			opt.w0, opt.w1, opt.segments, opt.far = w0, w1, 14, scale > 1 and 2 or 1
			ribbon(rig, list, "x", i, i + 2, y * scale, opt)
		end
		wide(0.05, { name = "Depth", tex = TEX.Depth })
		wide(0.09, { name = "Net", tex = TEX.Net, speed = 0.035 * slow, alpha = 0.35, glow = 0.25, extra = true })
		wide(0.13, { name = "Streaks", tex = TEX.Streaks, speed = 0.17 * slow, alpha = 0.1, glow = 0.15 })
	end
	for i = 1, #list - 1 do
		for _, key in ipairs({ "left", "right" }) do
			if list[i][key .. "Bank"] and list[i + 1][key .. "Bank"] then
				ribbon(rig, list, key, i, i + 1, 0.17 * scale, { name = "Shore", tex = TEX.Shore, w0 = 5 * scale, speed = 0.05 * slow, alpha = 0.05, glow = 0.15, far = scale > 1 and 2 or 1 })
			end
		end
	end
end

-- Водяная пыль; в лёгкой графике частицы гаснут сами (LiteMode)
local function mist(parent, size, rate)
	local e = Instance.new("ParticleEmitter")
	e.Rate = rate
	e.Lifetime = NumberRange.new(1.2, 2)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(55, 55)
	e.Acceleration = Vector3.new(0, -2, 0)
	e.Size = NumberSequence.new(size * 0.4, size)
	e.Transparency = NumberSequence.new(0.7, 1)
	e.Color = ColorSequence.new(Color3.fromRGB(236, 250, 250))
	e.Parent = parent
end

local function battleRiver()
	local rig = newRig("RiverWater", CFrame.new(0, Map.WaterLevel, 0))
	local list = Rules.river(Geo, Map, 18)
	river(rig, list, 1)
	rig.Parent = workspace
	settle(rig, list)

	-- каскад с гор у истока
	local top = newRig("RiverCascade", CFrame.new())
	local path = Rules.cascade(Geo, Map, 26)
	local points, tangents = {}, {}
	for i, p in ipairs(path) do
		points[i] = Vector3.new(p.x, p.y, p.z)
	end
	for i = 1, #points do
		tangents[i] = (points[math.min(i + 1, #points)] - points[math.max(i - 1, 1)]).Unit
	end
	for layer = 0, 1 do
		for i = 1, #points - 1 do
			local function at(q)
				local side = UP:Cross(tangents[q]).Unit
				return pin(top, points[q] + Vector3.new(0, layer * 0.4, 0), tangents[q], side)
			end
			local third = (points[i + 1] - points[i]).Magnitude / 3
			local fade = i == 1 and NumberSequence.new(1, layer * 0.45) or layer * 0.45
			strip(top, at(i), at(i + 1), { name = "Cascade", tex = layer == 0 and TEX.Fall or TEX.Streaks, w0 = 20 - i * 1.5, w1 = 18.5 - i * 1.5, c0 = third, c1 = third,
				speed = layer == 0 and 0.55 or 0.8, alpha = fade, segments = 12, glow = 0.1, extra = layer == 1 })
		end
	end
	local foot = points[#points]
	local a = pin(top, foot + Vector3.new(0, 0.3, -1), Vector3.zAxis, Vector3.xAxis)
	local b = pin(top, foot + Vector3.new(0, 0.3, 18), Vector3.zAxis, Vector3.xAxis)
	strip(top, a, b, { name = "Foam", tex = TEX.Foam, w0 = 21, w1 = 25, speed = 0.22, alpha = NumberSequence.new(0, 1), glow = 0.15 })
	local spray = newRig("Spray", CFrame.new(foot + Vector3.new(0, 1, 1)))
	spray.Size = Vector3.new(14, 1, 4)
	mist(spray, 5, 9)
	spray.Parent = top
	-- валуны у верха: вода выходит из-под камней, а не из воздуха
	for i, r in ipairs({ { -7, 9, 20 }, { 0.5, 11, 75 }, { 8, 8, 140 } }) do
		local rock = newRig("Rock" .. i, CFrame.new(points[1] + Vector3.new(r[1], 0.5, -1)) * CFrame.Angles(0.3 * i, math.rad(r[3]), 0.2))
		rock.Size = Vector3.new(r[2], r[2] * 0.8, r[2] * 0.9)
		rock.Transparency = 0
		rock.Material = Enum.Material.Rock
		rock.Color = Color3.fromRGB(112, 108, 100)
		rock.Parent = top
	end
	top.Parent = workspace
end

------------------------------------------------------------------
-- Лобби: река под обрывом, водопады замка, фонтан
------------------------------------------------------------------
-- Чаша фонтана — стоячий цилиндр: его верх смотрит по +X, ширина чаши — Size.Y
local function fountain(water)
	water.Color = Color3.fromRGB(38, 132, 146)
	water.Reflectance = 0.12
	local radius = water.Size.Y / 2
	local rig = newRig("FountainRig", CFrame.new(water.Position + Vector3.new(0, water.Size.X / 2, 0)))
	-- сетка бликов: две полосы поперёк чаши плывут навстречу; углы полос прячет борт
	for layer = 0, 1 do
		local dir = layer == 0 and Vector3.xAxis or Vector3.zAxis
		local half = radius * 0.7
		strip(rig, pin(rig, dir * -half + Vector3.new(0, 0.04 + layer * 0.03, 0), dir, UP:Cross(dir)), pin(rig, dir * half + Vector3.new(0, 0.04 + layer * 0.03, 0), dir, UP:Cross(dir)),
			{ name = "Net", tex = TEX.Net, w0 = half * 2, speed = 0.03 + layer * 0.015, alpha = 0.2 + layer * 0.3, glow = 0.3, extra = layer == 1 })
	end
	-- пена вдоль борта: круг из восьми дуг
	local r = radius - 0.9
	local bend = 4 / 3 * math.tan(math.pi / 16) * r
	for i = 0, 7 do
		local function at(k)
			local t = k * math.pi / 4
			local along = Vector3.new(-math.sin(t), 0, math.cos(t))
			return pin(rig, Vector3.new(math.cos(t) * r, 0.1, math.sin(t) * r), along, UP:Cross(along))
		end
		strip(rig, at(i), at(i + 1), { name = "Rim", tex = TEX.Shore, w0 = 3, c0 = bend, c1 = bend, speed = 0.04, alpha = 0.15, glow = 0.15 })
	end
	rig.Parent = water
	return rig
end

-- Полотно водопада: лента спереди и сзади плоской детали, сверху вниз
local function waterfall(sheet)
	local half, w = sheet.Size.Y / 2, sheet.Size.X
	for layer, z in ipairs({ -1, 1, -1 }) do
		local off = z * (sheet.Size.Z / 2 + (layer == 3 and 0.7 or 0.3))
		local down, side = -Vector3.yAxis, Vector3.xAxis
		strip(sheet, pin(sheet, Vector3.new(0, half, off), down, side), pin(sheet, Vector3.new(0, -half, off), down, side),
			{ name = "Fall", tex = layer == 3 and TEX.Streaks or TEX.Fall, w0 = w * 1.05, w1 = w * 1.35, tiles = 3, speed = layer == 3 and 0.75 or 0.5,
				alpha = layer == 3 and 0.2 or 0, glow = 0.1, extra = layer > 1, far = 2 })
	end
end

-- Бурная пена у подножия: расходится от скалы (−Z детали) и тает
local function waterfallFoot(part)
	local out, side = -Vector3.zAxis, Vector3.xAxis
	strip(part, pin(part, Vector3.new(0, 0.6, 6), out, side), pin(part, Vector3.new(0, 0.6, -14), out, side),
		{ name = "Foam", tex = TEX.Foam, w0 = 15, w1 = 26, speed = 0.2, alpha = NumberSequence.new(0, 1), glow = 0.15, far = 2 })
end

local lobbyRig = nil
local function lobbyRiver(lobby)
	local center, line = lobby:GetAttribute("WaterCenter"), lobby:GetAttribute("WaterLine")
	if not center or not line or lobbyRig then
		return -- нет середины — это комната матча: города и реки вокруг площади там нет
	end
	local rig = newRig("LobbyRiver", CFrame.new(center))
	local list = Rules.decode(line)
	river(rig, list, 2.4)
	rig.Parent = workspace
	lobbyRig = rig
	settle(rig, list)
end

local function check(d)
	if dressed[d] or not d:IsA("BasePart") then
		return
	end
	if d.Name == "FountainWater" then
		dressed[d] = fountain(d)
	elseif d.Name == "WaterfallSheet" then
		dressed[d] = d
		waterfall(d)
	elseif d.Name == "WaterfallFoot" then
		dressed[d] = d
		waterfallFoot(d)
	end
end
-- площадь может прийти позже скрипта и прийти снова после боя
local function watch(lobby)
	lobby.DescendantAdded:Connect(check)
	for _, d in ipairs(lobby:GetDescendants()) do
		check(d)
	end
	lobbyRiver(lobby)
end
workspace.ChildAdded:Connect(function(child)
	if child.Name == "LobbyCastle" then
		watch(child)
	end
end)
if workspace:FindFirstChild("LobbyCastle") then
	watch(workspace.LobbyCastle)
end

battleRiver()
