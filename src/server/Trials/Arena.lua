-- ModuleScript "Arena" -> ServerScriptService.Server.Trials
-- Гладиаторская арена над подземельем: песок, подъёмник, стена с трибунами, аркада с полотнищами, ворота чудовищ
-- и балкон глашатая над ними. Своя на каждый бой, несколько групп друг другу не мешают.
-- Числа и схема — Shared.ArenaMap. Зрителей сажает и двигает клиент (ArenaCrowd), ворота открывает тоже он (TrialBoss):
-- на сервере они всегда закрыты.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Map = require(Shared:WaitForChild("ArenaMap"))
local Build = require(script.Parent.Build)
local ArenaHD = require(script.Parent.ArenaHD)

local Arena = {}

local C, M = Build.C, Enum.Material
local part, trim, round, ball = Build.part, Build.trim, Build.round, Build.ball
local rgb, v3 = Color3.fromRGB, Vector3.new
local TAN = math.tan(math.pi / Map.SIDES)

-- Человечек из деталей лицом по −Z: глашатай, трубачи, император. cf — точка у ног.
local function figure(parent, name, cf, robe, trimColor)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	trim(model, "Robe", v3(2, 3.2, 1.3), cf * CFrame.new(0, 1.6, 0), robe, M.Fabric)
	local body = trim(model, "Body", v3(1.9, 1.9, 1.1), cf * CFrame.new(0, 3.9, 0), robe, M.Fabric)
	trim(model, "Sash", v3(0.6, 2.6, 1.2), cf * CFrame.new(0, 3.6, -0.06) * CFrame.Angles(0, 0, math.rad(32)), trimColor, M.Fabric)
	ball(model, "Head", 1.35, cf * CFrame.new(0, 5.5, 0), rgb(222, 176, 136), M.SmoothPlastic)
	model.PrimaryPart = body
	return model
end

local function buildGate(root, at)
	local w, h = Map.GATE_W, Map.GATE_H
	local z = Map.GATE.Z
	local tower = 11
	for _, s in ipairs({ -1, 1 }) do
		local x = s * (w / 2 + tower / 2)
		part(root, "GateTower", v3(tower, 36, 10), at * CFrame.new(x, 18, z + 5), C.stone, M.Sandstone)
		trim(root, "GateCap", v3(tower + 1.4, 1.6, 11.4), at * CFrame.new(x, 36.4, z + 5), C.light, M.Limestone)
		trim(root, "GateFoot", v3(tower + 0.8, 3, 0.8), at * CFrame.new(x, 1.5, z - 0.3), C.dark, M.Limestone)
		trim(root, "Banner", v3(6, 17, 0.3), at * CFrame.new(x, 22, z - 0.3), C.red, M.Fabric)
		trim(root, "BannerRim", v3(6, 0.9, 0.4), at * CFrame.new(x, 13.8, z - 0.3), C.gold, M.Fabric)
		round(root, "BannerSun", 3.4, 0.2, at * CFrame.new(x, 24, z - 0.5) * CFrame.Angles(math.rad(90), 0, 0), C.gold, M.Metal)
		-- жаровни у ворот
		round(root, "Brazier", 2.6, 1, at * CFrame.new(s * (w / 2 + 3), 4.6, z - 3), C.iron, M.Metal)
		round(root, "BrazierLeg", 0.6, 4.4, at * CFrame.new(s * (w / 2 + 3), 2.2, z - 3), C.iron, M.Metal)
		Build.light(ball(root, "Torch", 1.9, at * CFrame.new(s * (w / 2 + 3), 5.8, z - 3), C.fire, M.Neon), C.fire, 18, 1.6)

		-- створка: крутится вокруг петли у края проёма
		local leaf = Instance.new("Model")
		leaf.Name = "GateLeaf"
		leaf:SetAttribute("Side", s)
		leaf:SetAttribute("Hinge", at * CFrame.new(s * w / 2, 0, z + 1.2))
		leaf.Parent = root
		local lx = s * w / 4
		part(leaf, "Wood", v3(w / 2 - 0.1, h, 1), at * CFrame.new(lx, h / 2, z + 1.2), C.wood, M.WoodPlanks)
		for _, y in ipairs({ 2.6, 8.2, 13.8 }) do
			trim(leaf, "Band", v3(w / 2 - 0.3, 1.1, 1.3), at * CFrame.new(lx, y, z + 1.2), C.iron, M.Metal)
			ball(leaf, "Stud", 0.9, at * CFrame.new(s * w / 2 - s * 1.6, y, z + 0.6), C.bronze, M.Metal)
			ball(leaf, "Stud", 0.9, at * CFrame.new(s * 1.8, y, z + 0.6), C.bronze, M.Metal)
		end
		round(leaf, "Ring", 2, 0.3, at * CFrame.new(s * 2.6, 10.8, z + 0.6) * CFrame.Angles(math.rad(90), 0, 0), C.gold, M.Metal)
	end
	-- перемычка с аркой, над ней балкон глашатая
	local floor = Map.HERALD.Y
	part(root, "GateTop", v3(w, floor - h, 6), at * CFrame.new(0, (floor + h) / 2, z + 3), C.stone, M.Sandstone)
	for i = -3, 3 do -- клин замкового камня по верху проёма
		trim(root, "Voussoir", v3(2.5, i == 0 and 4 or 3, 1.4), at * CFrame.new(i * 2.55, h + 1.4, z - 0.4) * CFrame.Angles(0, 0, math.rad(i * 5)), C.light, M.Limestone)
	end
	part(root, "Balcony", v3(w + 2, 1, 8), at * CFrame.new(0, floor - 0.5, z - 0.6), C.light, M.Limestone)
	trim(root, "Parapet", v3(w + 2, 0.6, 0.8), at * CFrame.new(0, floor + 2.6, z - 4), C.light, M.Limestone)
	for i = -4, 4 do
		trim(root, "Baluster", v3(0.7, 2.4, 0.6), at * CFrame.new(i * 2.3, floor + 1.2, z - 4), C.light, M.Limestone)
	end
	part(root, "BalconyBack", v3(w, 12, 2), at * CFrame.new(0, floor + 6, z + 5), C.dark, M.Sandstone)
	trim(root, "BalconyCloth", v3(9, 10, 0.3), at * CFrame.new(0, floor + 6, z + 3.8), rgb(92, 40, 110), M.Fabric)
	-- тёмный ход, откуда выходят чудовища
	local deep = Map.TUNNEL
	local from, back = Map.SAND, z + 5 + deep -- пол хода начинается ровно там, где кончился песок: внахлёст они мерцали
	part(root, "Tunnel", v3(w + 4, 2, back - from), at * CFrame.new(0, -1, (from + back) / 2), C.black, M.Sand)
	for _, s in ipairs({ -1, 1 }) do
		part(root, "Tunnel", v3(2, h, deep), at * CFrame.new(s * (w / 2 + 1), h / 2, z + 8 + deep / 2), C.black, M.Cobblestone)
	end
	part(root, "Tunnel", v3(w + 4, 2, deep), at * CFrame.new(0, h + 1, z + 5 + deep / 2), C.black, M.Cobblestone)
	part(root, "Tunnel", v3(w + 4, h, 2), at * CFrame.new(0, h / 2, z + 6 + deep), C.black, M.Cobblestone)

	-- глашатай со свитком и два трубача
	local cf = at * CFrame.new(Map.HERALD) * CFrame.new(0, 1.2, 0.4)
	part(root, "HeraldStep", v3(4, 1.2, 3), cf * CFrame.new(0, -0.6, 0), C.light, M.Limestone)
	local herald = figure(root, "Herald", cf, C.cream, rgb(120, 44, 140))
	trim(herald, "ArmL", v3(0.6, 2.2, 0.6), cf * CFrame.new(-1.3, 4, -0.7) * CFrame.Angles(math.rad(70), 0, 0), C.cream, M.Fabric)
	trim(herald, "ArmR", v3(0.6, 2.2, 0.6), cf * CFrame.new(1.3, 3.8, 0), C.cream, M.Fabric)
	trim(herald, "Scroll", v3(1.5, 1.9, 0.12), cf * CFrame.new(-0.9, 4.3, -2), rgb(244, 230, 196), M.SmoothPlastic)
	round(herald, "Laurel", 1.45, 0.3, cf * CFrame.new(0, 5.95, 0), rgb(120, 150, 60), M.Grass)
	for _, s in ipairs({ -1, 1 }) do
		local place = cf * CFrame.new(s * 6, -1.2, 0)
		local horn = figure(root, "Trumpeter", place, C.red, C.gold)
		round(horn, "Horn", 0.35, 4.4, place * CFrame.new(0, 5.5, -2.6) * CFrame.Angles(math.rad(78), 0, 0), C.gold, M.Metal)
		round(horn, "HornBell", 1.3, 0.6, place * CFrame.new(0, 6, -4.8) * CFrame.Angles(math.rad(78), 0, 0), C.gold, M.Metal)
	end
end

-- origin — середина арены на уровне песка
function Arena.build(origin, parent, name)
	local at = CFrame.new(origin)
	local root = Instance.new("Model")
	root.Name = name
	root.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- клиент получает арену целиком: камере нужны и ворота, и глашатай
	root:SetAttribute("At", at) -- от неё клиент считает камеру, ворота и места зрителей
	local R, wallH = Map.FLOOR, Map.WALL
	local function side(s, r)
		return at * Map.polar(Map.sideAngle(s), r)
	end

	-- песок: четыре плиты вокруг люка подъёмника, сам люк отдельно
	local half, edge = 7, Map.SAND
	local l = Map.LIFT
	local function slab(x0, x1, z0, z1)
		part(root, "Floor", v3(x1 - x0, 2, z1 - z0), at * CFrame.new((x0 + x1) / 2, -1, (z0 + z1) / 2), C.sand, M.Sand)
	end
	slab(-edge, edge, l.Z + half, edge)
	slab(-edge, edge, -edge, l.Z - half)
	slab(-edge, l.X - half, l.Z - half, l.Z + half)
	slab(l.X + half, edge, l.Z - half, l.Z + half)
	-- под трибунами и до городской стены песок чуть ниже: когда клиент прячет ближнюю стену (ArenaWallView), там была пустота
	local far, low = Map.CITY, -1.1
	for _, q in ipairs({ { 0, (far + edge) / 2, far * 2, far - edge }, { 0, -(far + edge) / 2, far * 2, far - edge },
		{ (far + edge) / 2, 0, far - edge, edge * 2 }, { -(far + edge) / 2, 0, far - edge, edge * 2 } }) do
		trim(root, "Floor", v3(q[3], 2, q[4]), at * CFrame.new(q[1], low, q[2]), C.sand, M.Sand)
	end
	part(root, "Lift", v3(half * 2, 1, half * 2), at * CFrame.new(l.X, -0.5, l.Z), C.wood, M.WoodPlanks)
	for _, s in ipairs({ -1, 1 }) do
		trim(root, "LiftRim", v3(half * 2 + 1.6, 0.16, 0.8), at * CFrame.new(l.X, 0.08, l.Z + s * (half + 0.4)), C.iron, M.Metal)
		trim(root, "LiftRim", v3(0.8, 0.16, half * 2), at * CFrame.new(l.X + s * (half + 0.4), 0.08, l.Z), C.iron, M.Metal)
	end
	-- шахта под люком: её видно, пока герои поднимаются
	local d = Map.LIFT_DEPTH + 6
	for _, s in ipairs({ -1, 1 }) do
		part(root, "Shaft", v3(1, d, half * 2 + 2), at * CFrame.new(l.X + s * (half + 0.5), -d / 2 - 1, l.Z), C.dark, M.Cobblestone)
		part(root, "Shaft", v3(half * 2, d, 1), at * CFrame.new(l.X, -d / 2 - 1, l.Z + s * (half + 0.5)), C.dark, M.Cobblestone)
		Build.torch(root, at * CFrame.new(l.X + s * half, -6, l.Z) * CFrame.Angles(0, s * math.pi / 2, 0), s == 1)
	end
	part(root, "Shaft", v3(half * 2, 1, half * 2), at * CFrame.new(l.X, -d - 1, l.Z), C.black, M.Cobblestone)

	-- стена, трибуны, аркада
	local top = Map.TIERS
	local rLast, yLast = Map.tier(top)
	local back = rLast + Map.TIER_DEPTH -- за последним рядом
	for s = 0, Map.SIDES - 1 do
		local gate = Map.isGateSide(s)
		local lift = s % 2 * 0.04 -- соседние грани не спорят, кто выше
		if not gate then
			local w = 2 * (R + 2) * TAN + 0.1
			part(root, "Wall", v3(w, wallH, 2), side(s, R + 1) * CFrame.new(0, wallH / 2, 0), C.light, M.Limestone)
			trim(root, "WallBand", v3(w, 1.6, 0.3), side(s, R) * CFrame.new(0, wallH - 2.2, 0.1), C.red, M.Fabric)
			trim(root, "WallCap", v3(w + 0.4, 0.8, 3), side(s, R + 1) * CFrame.new(0, wallH + 0.4, 0), C.stone, M.Limestone)
			if s % 3 == 0 then
				trim(root, "WallShield", v3(3.4, 4.6, 0.5), side(s, R) * CFrame.new(0, 4.6, 0.1), C.red, M.Metal)
				ball(root, "WallShieldBoss", 1.6, side(s, R) * CFrame.new(0, 4.6, 0.3), C.gold, M.Metal)
			elseif s % 3 == 1 then
				Build.torch(root, side(s, R) * CFrame.new(0, 6, 0) * CFrame.Angles(0, math.pi, 0))
			end
			for k = 1, top do
				local r, y = Map.tier(k)
				local h = Map.TIER_RISE + 2
				if s == 0 and (k == 3 or k == 4) then
					continue -- здесь ложа императора
				end
				part(root, "Tier", v3(2 * (r + Map.TIER_DEPTH) * TAN, h, Map.TIER_DEPTH + 0.4), side(s, r + Map.TIER_DEPTH / 2) * CFrame.new(0, y - h / 2 + lift, 0),
					k % 2 == 0 and C.stone or C.light, M.Limestone)
			end
			-- через стену на трибуны не запрыгнуть даже с толчком
			Build.block(root, "WallBlock", v3(w, 50, 2), side(s, R + 1) * CFrame.new(0, wallH + 25, 0))
		end
		-- аркада: тёмная стена, перед ней столбы и карниз
		local w = 2 * (back + 3) * TAN + 0.4
		local arc = 13
		part(root, "ArcadeBack", v3(w, arc + (gate and yLast or 4), 1), side(s, back + 3) * CFrame.new(0, yLast + arc - (arc + (gate and yLast or 4)) / 2, 0), C.dark, M.Sandstone)
		part(root, "ArcadeTop", v3(w, 3, 4.4), side(s, back + 1.2) * CFrame.new(0, yLast + arc + 1.5, 0), C.light, M.Limestone)
		trim(root, "ArcadePillar", v3(2.2, arc, 2.2), at * Map.polar(Map.sideAngle(s) + 180 / Map.SIDES, back + 0.4) * CFrame.new(0, yLast + arc / 2, 0), C.light, M.Limestone)
		if s % 2 == 0 and not gate then
			trim(root, "Banner", v3(4.6, 9, 0.2), side(s, back + 0.2) * CFrame.new(0, yLast + arc - 4.4, 0), s % 4 == 0 and C.red or rgb(92, 40, 110), M.Fabric)
			trim(root, "BannerRim", v3(4.6, 0.7, 0.3), side(s, back + 0.2) * CFrame.new(0, yLast + arc - 8.8, 0), C.gold, M.Fabric)
		end
		if s % 2 == 1 and not gate then -- полотняный навес от солнца
			trim(root, "Velarium", v3(w * 0.96, 0.3, 17), side(s, back - 6) * CFrame.new(0, yLast + arc + 1.6, 0) * CFrame.Angles(math.rad(-10), 0, 0), s % 4 == 1 and C.cream or C.red, M.Fabric)
		end
	end
	-- ложа императора напротив ворот
	local box = at * Map.polar(0, Map.IMPERIAL) * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, Map.IMPERIAL_Y, 0)
	part(root, "ImperialFloor", v3(18, 4, 10), box * CFrame.new(0, -2, 4), C.light, M.Limestone)
	trim(root, "ImperialCloth", v3(18.2, 2.4, 0.3), box * CFrame.new(0, -2, -1.2), rgb(92, 40, 110), M.Fabric)
	trim(root, "ImperialRoof", v3(18.6, 0.8, 10.6), box * CFrame.new(0, 11.4, 3.9), rgb(92, 40, 110), M.Fabric)
	for _, s in ipairs({ -1, 1 }) do
		round(root, "ImperialPole", 1.2, 11, box * CFrame.new(s * 8.1, 5.5, -0.4), C.light, M.Limestone)
		round(root, "ImperialPole", 1.2, 11, box * CFrame.new(s * 8.1, 5.5, 8), C.light, M.Limestone)
	end
	trim(root, "Throne", v3(3.4, 6, 1), box * CFrame.new(0, 3, 7), C.gold, M.Metal)
	local emperor = figure(root, "Emperor", box * CFrame.new(0, 0.05, 1.4), rgb(112, 44, 132), C.gold)
	round(emperor, "Laurel", 1.45, 0.3, box * CFrame.new(0, 6, 1.4), C.gold, M.Metal)

	buildGate(root, at)
	Build.block(root, "Lid", v3(R * 2 + 8, 1, R * 2 + 8), at * CFrame.new(0, 62, 0))
	local hd = ArenaHD.ready()
	if hd then
		ArenaHD.arena(root, at)
	end
	root.Parent = parent
	return { model = root, at = at, floorY = origin.Y, name = name, hd = hd }
end

return Arena
