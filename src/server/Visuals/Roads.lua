-- ModuleScript "Roads" -> Visuals
-- Всё, что стоит вдоль дорог: каменные мосты, изгороди, фонари, указатели, знамёна сбора войск,
-- частокол у внешних башен и походный костёр.

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local Castle = require(script.Parent.Castle)
local C, Mat = Kit.C, Kit.Mat

local Roads = {}

-- Каменный мост вдоль оси X. Рамка k стоит в середине моста на уровне воды, настил на высоте deckY.
-- k — рамка для того, по чему ходят бойцы (настил и съезды, папка Roads: по ней сервер ищет высоту ног),
-- kd — та же рамка для всего остального (перила, фонари, опоры: папка RoadsDecor, ноги на неё не встают).
-- walkAt(xLocal) — высота поверхности съезда в точке xLocal вдоль моста; reach(e) — до какого
-- расстояния от края настила тянуть съезд с этой стороны (ось моста вдоль X, рамка без поворота)
local function bridge(k, kd, length, width, deckY, rng, walkAt, reach)
	local half = length / 2
	Kit.solid(k.box(length, 1.4, width, 0, deckY - 0.7, 0, C.stone, Mat.Stone))
	Kit.noShadow(k.box(length, 0.12, width - 2.4, 0, deckY + 0.04, 0, C.stoneDark, Mat.Pavement))
	-- съезды на берега: плита по тому же профилю высоты, по которому сервер ставит ноги бойцов
	-- (Geo.walkHeight, а где река шире расчётной — прямая до настоящего сухого берега),
	-- поэтому бойцы не висят над плитой и не тонут в ней; конец уходит в землю
	local STEP = 1
	for _, e in ipairs({ -1, 1 }) do
		local L = reach(e)
		local n = math.ceil(L / STEP)
		for i = 0, n do
			local a, b = i * STEP, (i + 1) * STEP
			local ya = walkAt(e * (half + a))
			local yb = (i == n) and ya - 1.5 or walkAt(e * (half + b)) -- последний кусок ныряет в землю
			local dy = yb - ya
			local len = math.sqrt(STEP * STEP + dy * dy) + 0.3
			local rz = e * math.deg(math.atan2(dy, STEP))
			local mx, my = e * (half + (a + b) / 2), (ya + yb) / 2
			Kit.solid(k.box(len, 1.4, width, mx, my - 0.7, 0, C.stone, Mat.Stone, 0, 0, rz))
			Kit.noShadow(k.box(len, 0.12, width - 2.4, mx, my + 0.04, 0, C.stoneDark, Mat.Pavement, 0, 0, rz))
			for _, sd in ipairs({ -1, 1 }) do
				Kit.noShadow(kd.box(len, 0.5, 0.9, mx, my + 0.2, sd * (width / 2 - 0.5), C.stoneLight, Mat.Stone, 0, 0, rz))
			end
		end
		-- длинный съезд над водой держит своя опора
		if L > 8 then
			local px = e * (half + L * 0.45)
			local top = walkAt(px) - 1.2
			Kit.solid(kd.box(3, top + 8, width + 0.8, px, (top - 8) / 2, 0, C.stoneDark, Mat.Stone))
		end
	end
	k = kd -- дальше только то, по чему не ходят
	-- опоры и «арки» между ними
	for _, x in ipairs({ -half * 0.45, half * 0.45 }) do
		Kit.solid(k.box(4, 12, width + 1.6, x, deckY - 6.6, 0, C.stoneDark, Mat.Stone))
		k.box(5.2, 1.2, width + 2.4, x, deckY - 1.6, 0, C.stoneLight, Mat.Stone)
		k.box(2.4, 6, 2.4, x, deckY - 4.5, -(width / 2 + 1.4), C.stoneDark, Mat.Stone, 0, 45, 0) -- ледорез
		k.box(2.4, 6, 2.4, x, deckY - 4.5, width / 2 + 1.4, C.stoneDark, Mat.Stone, 0, 45, 0)
	end
	for _, x in ipairs({ -half * 0.78, 0, half * 0.78 }) do
		k.box(half * 0.3, 1.0, width - 0.4, x, deckY - 1.7, 0, C.stoneDark, Mat.Stone)
	end
	-- парапеты со столбиками
	for _, e in ipairs({ -1, 1 }) do
		local z = e * (width / 2 - 0.5)
		Kit.solid(k.box(length, 1.8, 0.9, 0, deckY + 0.9, z, C.stoneLight, Mat.Stone))
		Kit.noShadow(k.box(length, 0.3, 1.3, 0, deckY + 1.95, z, C.stoneDark, Mat.Stone))
		local n = 7
		for i = 0, n do
			local x = -half + i * length / n
			k.box(1.3, 2.8, 1.3, x, deckY + 1.4, z, C.stone, Mat.Stone)
			Kit.noShadow(k.box(1.6, 0.3, 1.6, x, deckY + 2.95, z, C.stoneDark, Mat.Stone))
		end
		-- фонари по концам
		for _, ex in ipairs({ -1, 1 }) do
			local x = ex * half
			k.tube(0.3, 3.2, x, deckY + 4.6, z, C.iron, Mat.Metal)
			k.box(0.9, 1.1, 0.9, x, deckY + 6.6, z, C.iron, Mat.Metal)
			Castle.flame(k, x, deckY + 6.6, z, 0.55)
		end
		-- мох у воды
		for _ = 1, 4 do
			Kit.noShadow(k.box(rng:NextNumber(1.5, 3), 0.8, 0.2, rng:NextNumber(-half, half), deckY - 1.0, e * (width / 2 + 0.02), C.moss, Mat.Grass))
		end
	end
end

-- Секция изгороди вдоль оси X
local function fence(k, rng)
	if HDModels.prop(k, "Fence", rng) then
		return
	end
	local lean = rng:NextNumber(-5, 5)
	Kit.noShadow(k.box(0.45, 3.2, 0.45, -3, 1.4, 0, C.woodDark, Mat.Wood, lean, 0, rng:NextNumber(-4, 4)))
	Kit.noShadow(k.box(0.45, 3.2, 0.45, 3, 1.4, 0, C.woodDark, Mat.Wood, -lean, 0, rng:NextNumber(-4, 4)))
	Kit.noShadow(k.box(6.6, 0.3, 0.22, 0, 2.3, 0, C.wood, Mat.Wood, 0, 0, rng:NextNumber(-3, 3)))
	Kit.noShadow(k.box(6.6, 0.3, 0.22, 0, 1.2, 0, C.wood, Mat.Wood, 0, 0, rng:NextNumber(-3, 3)))
end

-- Фонарный столб: тёсаный брус на каменном основании, кованый кронштейн с завитком,
-- фонарь на цепи висит над дорогой (в сторону -Z)
local function lampPost(k)
	if HDModels.prop(k, "LampPost", nil) then
		-- у HD-фонаря свой огонёк в текстуре, свет даёт невидимый шар на месте фонаря
		local core = Kit.noShadow(k.ball(0.3, 0, 7, 0, C.glow, Mat.Neon))
		core.Transparency = 1
		core.CanCollide = false
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 130)
		light.Range = 24
		light.Brightness = 1.2
		light.Parent = core
		return
	end
	-- основание
	k.box(1.7, 0.5, 1.7, 0, 0.25, 0, C.stoneDark, Mat.Stone)
	k.box(1.3, 0.5, 1.3, 0, 0.75, 0, C.stone, Mat.Stone)
	Kit.noShadow(k.ball(1.0, 0.9, 0.15, 0.7, C.stoneDark, Mat.Slate))
	-- столб с железными обручами и навершием
	Kit.solid(k.box(0.55, 8.6, 0.55, 0, 5.2, 0, C.woodDark, Mat.Wood))
	Kit.noShadow(k.box(0.66, 0.22, 0.66, 0, 1.3, 0, C.iron, Mat.Metal))
	Kit.noShadow(k.box(0.66, 0.22, 0.66, 0, 8.3, 0, C.iron, Mat.Metal))
	Kit.noShadow(k.box(0.8, 0.2, 0.8, 0, 9.55, 0, C.woodDark, Mat.Wood))
	Kit.noShadow(k.box(0.5, 0.3, 0.5, 0, 9.8, 0, C.woodDark, Mat.Wood, 0, 45, 0))
	-- кронштейн: перекладина, подкос и завиток на конце
	k.box(0.22, 0.22, 2.9, 0, 8.7, -1.5, C.iron, Mat.Metal)
	Kit.noShadow(k.box(0.16, 0.16, 2.3, 0, 7.95, -1.0, C.iron, Mat.Metal, -42, 0, 0))
	Kit.noShadow(k.box(0.16, 0.5, 0.16, 0, 8.9, -2.9, C.iron, Mat.Metal))
	Kit.noShadow(k.box(0.16, 0.16, 0.4, 0, 9.1, -2.75, C.iron, Mat.Metal))
	-- цепь из трёх звеньев
	for i = 0, 2 do
		Kit.noShadow(k.box(0.1, 0.26, 0.2, 0, 8.45 - i * 0.24, -2.5, C.iron, Mat.Metal, 0, (i % 2) * 90, 0))
	end
	-- фонарь: крышка в два яруса, рама из четырёх стоек, стёкла, поддон
	local ly = 7.0
	Kit.noShadow(k.tube(0.16, 0.14, 0, ly + 0.92, -2.5, C.iron, Mat.Metal, 90, 0, 0)) -- кольцо
	Kit.noShadow(k.box(0.5, 0.22, 0.5, 0, ly + 0.74, -2.5, C.iron, Mat.Metal))
	Kit.noShadow(k.box(0.95, 0.2, 0.95, 0, ly + 0.55, -2.5, C.iron, Mat.Metal))
	k.box(1.3, 0.14, 1.3, 0, ly + 0.4, -2.5, C.iron, Mat.Metal)
	for _, ex in ipairs({ -1, 1 }) do
		for _, ez in ipairs({ -1, 1 }) do
			Kit.noShadow(k.box(0.1, 1.1, 0.1, ex * 0.45, ly - 0.2, -2.5 + ez * 0.45, C.iron, Mat.Metal))
		end
	end
	local glass = Kit.noShadow(k.box(0.86, 1.05, 0.86, 0, ly - 0.2, -2.5, C.glow, Mat.Glass))
	glass.Transparency = 0.45
	Kit.noShadow(k.box(1.1, 0.12, 1.1, 0, ly - 0.8, -2.5, C.iron, Mat.Metal))
	Kit.noShadow(k.box(0.3, 0.2, 0.3, 0, ly - 0.95, -2.5, C.iron, Mat.Metal))
	-- свеча и огонёк
	Kit.noShadow(k.tube(0.22, 0.45, 0, ly - 0.5, -2.5, C.white, Mat.Smooth))
	local core = Kit.noShadow(k.ball(0.36, 0, ly - 0.1, -2.5, C.fire, Mat.Neon))
	Kit.noShadow(k.ball(0.2, 0, ly + 0.12, -2.5, C.glow, Mat.Neon))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 130)
	light.Range = 24
	light.Brightness = 1.2
	light.Parent = core
end

local function signpost(k, names)
	if HDModels.prop(k, "Signpost", nil) then
		return
	end
	Kit.solid(k.tube(0.5, 7, 0, 3.5, 0, C.woodDark, Mat.Wood))
	for i, _ in ipairs(names) do
		local y = 6.4 - (i - 1) * 1.1
		local yaw = (i - 2) * 28
		local s = k.sub(0, y, 0, 0, yaw, 0)
		s.box(3.4, 0.8, 0.2, 1.5, 0, 0, C.woodLight, Mat.Planks)
		Kit.noShadow(s.box(0.7, 0.7, 0.2, 3.3, 0, 0, C.woodLight, Mat.Planks, 0, 0, 45))
		Kit.noShadow(s.box(1.8, 0.14, 0.22, 1.4, 0, 0, C.dark, Mat.Smooth))
	end
	Kit.noShadow(k.ball(0.9, 0.5, 0.2, 0.3, C.stoneDark, Mat.Slate))
end

-- Высокое знамя сбора войск
local function rallyBanner(k, side)
	Kit.solid(k.tube(0.5, 14, 0, 7, 0, C.woodDark, Mat.Wood))
	k.box(0.3, 0.3, 3.6, 0, 13.4, -1.5, C.woodDark, Mat.Wood)
	k.box(0.12, 8, 3.0, 0, 9.3, -1.7, Kit.Team[side], Mat.Fabric)
	Kit.noShadow(k.box(0.14, 1.5, 1.5, 0, 10.2, -1.7, Kit.TeamLight[side], Mat.Fabric, 45, 0, 0))
	Kit.noShadow(k.box(0.14, 0.4, 3.0, 0, 5.5, -1.7, C.gold, Mat.Fabric))
	Kit.noShadow(k.ball(0.7, 0, 14.3, 0, C.gold, Mat.Metal))
	k.box(1.8, 0.8, 1.8, 0, 0.3, 0, C.stoneDark, Mat.Stone)
end

-- Частокол: заострённые брёвна, наклонённые в сторону врага (-Z рамки)
local function stakes(k, rng)
	for i = -2, 2 do
		local h = rng:NextNumber(4.5, 6)
		k.tube(0.6, h, i * 1.5, h * 0.4, 0, C.bark, Mat.Wood, -38 + rng:NextNumber(-6, 6), 0, 0)
	end
	k.tube(0.5, 8, 0, 1.0, 1.1, C.barkDark, Mat.Wood, 0, 0, 90)
end

function Roads.build(parent, Geo, Config)
	local Map = Config.Map
	local rng = Random.new(77)
	local folder = Instance.new("Folder")
	folder.Name = "Roads"
	folder.Parent = parent
	-- всё у дорог, по чему не ходят (фонари, указатели, изгороди, перила): сервер ищет высоту ног
	-- лучом только по папке Roads, и верх перил или столба не должен поднимать бойца
	local decor = Instance.new("Folder")
	decor.Name = "RoadsDecor"
	decor.Parent = parent

	local function frame(x, z, yaw)
		return Kit.new(decor, CFrame.new(x, Geo.heightAt(x, z), z) * CFrame.Angles(0, math.rad(yaw), 0), 1, nil)
	end

	local side = Map.RoadWidth / 2
	for lane = 1, 3 do
		local z0 = Map.LaneOffset[lane]
		local rx = Geo.riverX(z0)

		-- Мост
		local bk = Kit.new(folder, CFrame.new(rx, 0, z0), 1, nil)
		local bkd = Kit.new(decor, CFrame.new(rx, 0, z0), 1, nil)
		local bridgeHalf = Map.RiverHalf + 9
		-- где начинается сухой берег: идём от края настила наружу, пока под дорогой не будет земли выше воды
		-- (по настоящему рельефу, луч сквозь воду; без него по расчёту высоты)
		local dry = Map.WaterLevel + 0.3
		local params
		pcall(function()
			params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { workspace.Terrain }
			params.IgnoreWater = true
		end)
		local banks = {}
		for _, e in ipairs({ -1, 1 }) do
			banks[e] = { 7, Geo.heightAt(rx + e * (bridgeHalf + 7), z0) }
			for d = 2, 24 do
				local x = rx + e * (bridgeHalf + d)
				local h = Geo.heightAt(x, z0)
				local y = h
				local ok, hit = pcall(function()
					return workspace:Raycast(Vector3.new(x, math.max(h, dry) + 10, z0), Vector3.new(0, -40, 0), params)
				end)
				if ok and hit then
					y = hit.Position.Y
				end
				if y >= dry then
					banks[e] = { d, math.min(y, h + 1) }
					break
				end
			end
		end
		local deckY = Geo.bridgeY()
		local smoothEnd = Map.RiverHalf + 16 - bridgeHalf -- Geo.walkHeight сводит настил к земле за столько стадов
		local function walkAt(xl)
			local e = xl < 0 and -1 or 1
			local h = Geo.walkHeight(rx + xl, z0)
			local d, bankY = banks[e][1], banks[e][2]
			local run = d + 1.5
			local t = (math.abs(xl) - bridgeHalf) / run
			if t <= 1 then
				h = math.max(h, deckY + (bankY - 0.4 - deckY) * math.max(t, 0))
			end
			return h
		end
		bridge(bk, bkd, 2 * bridgeHalf, Map.RoadWidth + 3, deckY, rng, walkAt, function(e)
			return math.max(smoothEnd, banks[e][1] + 1.5)
		end)

		-- Изгороди на прямых участках
		for _, e in ipairs({ -1, 1 }) do
			local x = -Map.FlatHalf + 4
			while x < Map.FlatHalf - 4 do
				local nearRiver = math.abs(x - rx) < Map.RiverHalf + 20
				local nearSpawn = math.abs(math.abs(x) - Map.SpawnFrontX) < 14
				if not nearRiver and not nearSpawn and rng:NextNumber() < 0.5 then
					fence(frame(x, z0 + e * (side + 2.6), 0), rng)
				end
				x += 6.6
			end
		end

		-- Фонари через равные промежутки, по очереди с разных сторон
		local i = 0
		local lampEnd = Map.WallX - 14
		for x = -lampEnd, lampEnd, 34.4 do
			i += 1
			if math.abs(x - rx) > Map.RiverHalf + 14 then
				local e = (i % 2 == 0) and 1 or -1
				local z = Geo.laneZ(lane, x) + e * (side + 1.8)
				lampPost(frame(x, z, e == 1 and 0 or 180))
			end
		end

		-- Знамёна сбора, частокол и указатели для каждой стороны
		for s = 1, 2 do
			local f = (s == 1) and 1 or -1 -- направление на врага
			local xr = -f * (Map.SpawnFrontX - 7)
			for _, e in ipairs({ -1, 1 }) do
				rallyBanner(frame(xr, z0 + e * (side + 2.2), e == 1 and 0 or 180), s)
			end
			local xs = -f * (Map.OuterTowerX - 13)
			for _, e in ipairs({ -1, 1 }) do
				local z = Geo.laneZ(lane, xs) + e * (side + 5)
				stakes(frame(xs, z, f == 1 and -90 or 90), rng)
			end
			local xp = -f * (Map.FlatHalf + 2)
			signpost(frame(xp, Geo.laneZ(lane, xp) - (side + 2.4), f == 1 and 0 or 180), { "a", "b", "c" })
		end
	end

	-- Походный костёр у точки появления и брошенная телега на центральной дороге
	Castle.campfire(frame(-52, 14, 30))
	local wreck = frame(40, -12, 70)
	wreck.box(4.6, 0.4, 7.5, 0, 1.3, 0, C.wood, Mat.Planks, 0, 0, 14)
	wreck.box(0.3, 1.4, 7.5, 2.2, 2.3, 0, C.woodDark, Mat.Planks, 0, 0, 14)
	wreck.tube(3.4, 0.4, -2.6, 1.6, 1.2, C.woodDark, Mat.Wood, 0, 0, 90)
	wreck.tube(3.4, 0.4, 4.4, 0.4, 2.6, C.woodDark, Mat.Wood, 0, 0, 12)
	Castle.barrel(wreck, 3.6, 0, -2.4)
	Castle.crate(wreck, -3.4, 0, -3, 2, 30)
end

return Roads
