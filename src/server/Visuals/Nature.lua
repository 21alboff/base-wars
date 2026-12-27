-- ModuleScript "Nature" -> Visuals
-- Живая природа: оливы, сосны, кипарисы, сухостой, маквис, валуны, цветы, камыш, кувшинки, брёвна, пни, грибы.
-- Луговую траву рисует клиент (src/client/Grass.client.lua).
-- Всё расставляется по карте с постоянным зерном, поэтому мир каждый раз один и тот же.

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local GrassRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GrassRules")) -- центры кэмпов
local CanopyRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("CanopyRules")) -- кроны не закрывают бой
local TreeTrunks = require(script.Parent.Parent.TreeTrunks)
local C, Mat = Kit.C, Kit.Mat

local Nature = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local OAK_LEAVES = { rgb(62, 98, 44), rgb(74, 112, 48), rgb(54, 88, 42), rgb(88, 122, 52), rgb(70, 104, 40) }
local PINE_LEAVES = { rgb(36, 68, 46), rgb(42, 78, 50), rgb(32, 60, 44) }
local BIRCH_LEAVES = { rgb(124, 150, 62), rgb(142, 160, 66), rgb(110, 140, 58) }
local BUSH_LEAVES = { rgb(58, 92, 46), rgb(70, 104, 50), rgb(84, 112, 56) }
local ROCKS = { rgb(120, 120, 118), rgb(104, 104, 106), rgb(134, 130, 124), rgb(92, 94, 98) }
local PETALS = { rgb(240, 238, 230), rgb(236, 204, 70), rgb(150, 106, 190), rgb(206, 72, 66), rgb(232, 150, 180) }

local function pick(list, rng)
	return list[rng:NextInteger(1, #list)]
end

-- Природа Греции, как в лобби: меши Green_* лежат в файле места (сетки и картинку делает tools/textures/make_foliage.py).
-- names — варианты вблизи, farName — упрощённый вдали, h — высота. Тень дают только ближние растения.
-- Возвращает false, если шаблона нет: тогда растёт прежняя HD-модель или дерево из деталей.
local function green(k, names, farName, h, rng, far)
	local folder = game:GetService("ServerStorage"):FindFirstChild("HDModels")
	local name = far and farName or names[rng:NextInteger(1, #names)]
	local template = folder and folder:FindFirstChild("Green_" .. name)
	if not template or not template:IsA("BasePart") then
		return false
	end
	local p = template:Clone()
	local s = h * (k.scale or 1) / template.Size.Y
	p.Size = template.Size * s
	-- корни чуть в земле: на склоне край ствола не висит
	p.CFrame = k.origin * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0) * CFrame.new(0, p.Size.Y / 2 - 0.03 * h, 0)
	p.CastShadow = not far
	if p.Size.Y > 3 then
		p:AddTag(CanopyRules.TAG) -- клиент делает крону прозрачной, когда она закрывает героя (Canopy.client.lua)
	end
	p.Parent = k.parent
	return true
end

-- Невидимый ствол внутри HD-дерева: сами модели без столкновений, и сквозь них проходили и стреляли.
-- d, len — толщина и высота ствола; низ уходит в землю на глубину d: на склоне под ним нет щели
local function hardTrunk(k, d, len)
	TreeTrunks.ghost(k.tube(d, len + d, 0, (len - d) / 2, 0, C.bark, Mat.Wood))
end

-- Часть кроны дерева из деталей: прозрачна перед камерой, как и подробная
local function leafy(part)
	part:AddTag(CanopyRules.TAG)
	return part
end

-- Дуб (в файле места с шаблонами — олива): толстый ствол с корнями, ветви и пышная крона из многих шаров
function Nature.oak(k, rng, far)
	if green(k, { "Olive", "Olive_2" }, "OliveFar", 14, rng, far) or HDModels.prop(k, "Oak", rng) then
		hardTrunk(k, 3.2, 8)
		return
	end
	hardTrunk(k, 3.2, 8)
	k.tube(2.3, 7.5, 0, 3.6, 0, C.bark, Mat.Wood)
	k.tube(1.7, 5, 0.3, 9.4, 0.2, C.bark, Mat.Wood, 4, 0, -5)
	for i = 0, 3 do
		local a = i * 90 + rng:NextNumber(-20, 20)
		local r = k.sub(0, 0, 0, 0, a, 0)
		r.box(0.7, 1.2, 2.2, 0, 0.4, -1.5, C.barkDark, Mat.Wood, 24, 0, 0)
	end
	local crownY = 13
	for i = 0, 2 do
		local a = i * 120 + rng:NextNumber(-25, 25)
		local b = k.sub(0, 8.6, 0, 0, a, 0)
		b.tube(0.8, 5.4, 0, 1.7, -2.0, C.bark, Mat.Wood, -50, 0, 0)
		leafy(b.ball(rng:NextNumber(5.5, 7), 0, 4.2, -4.4, pick(OAK_LEAVES, rng), Mat.Leaf))
		Kit.noShadow(leafy(b.ball(rng:NextNumber(3.5, 4.5), rng:NextNumber(-1.5, 1.5), 3.0, -6.4, pick(OAK_LEAVES, rng), Mat.Leaf)))
	end
	leafy(k.ball(8.5, 0, crownY, 0, pick(OAK_LEAVES, rng), Mat.Leaf))
	leafy(k.ball(6.5, 1.8, crownY + 3.2, -1.0, pick(OAK_LEAVES, rng), Mat.Leaf))
	leafy(k.ball(6, -2.2, crownY + 2.0, 1.6, pick(OAK_LEAVES, rng), Mat.Leaf))
	leafy(k.ball(5, 0.4, crownY + 5.4, 0.6, pick(OAK_LEAVES, rng), Mat.Leaf))
end

-- Ель (сосна-зонтик): прямой ствол и ярусы лап, сужающиеся кверху
function Nature.pine(k, rng, far)
	if green(k, { "Pine", "Pine_2" }, "PineFar", 21, rng, far) or HDModels.prop(k, "Pine", rng) then
		hardTrunk(k, 1.5, 11)
		return
	end
	hardTrunk(k, 1.5, 11)
	k.tube(1.5, 9, 0, 4.5, 0, C.barkDark, Mat.Wood)
	local leaf = pick(PINE_LEAVES, rng)
	local y, d = 5.5, 10.5
	for i = 1, 8 do
		local tier = leafy(k.tube(d, 2.3, rng:NextNumber(-0.15, 0.15), y, rng:NextNumber(-0.15, 0.15), Kit.vary(leaf, rng, 0.08), Mat.Leaf))
		if i > 3 then
			Kit.noShadow(tier)
		end
		leafy(k.tube(d * 0.72, 1.4, 0, y + 1.5, 0, Kit.vary(leaf, rng, 0.08), Mat.Leaf))
		y += 2.5
		d *= 0.8
	end
	leafy(k.tube(0.9, 2.2, 0, y + 0.2, 0, leaf, Mat.Leaf))
end

-- Берёза (кипарис): тонкий белый ствол с тёмными отметинами и лёгкая крона
function Nature.birch(k, rng, far)
	if green(k, { "Cypress" }, "CypressFar", 20, rng, far) or HDModels.prop(k, "Birch", rng) then
		hardTrunk(k, 2, 13)
		return
	end
	hardTrunk(k, 2, 13)
	k.tube(0.95, 13, 0, 6.5, 0, C.birch, Mat.Wood)
	for _ = 1, 5 do
		Kit.noShadow(k.tube(1.0, rng:NextNumber(0.15, 0.4), 0, rng:NextNumber(1, 11), 0, C.dark, Mat.Wood))
	end
	k.tube(0.4, 4, 0.6, 11.5, -0.8, C.birch, Mat.Wood, -35, 40, 0)
	k.tube(0.4, 3.6, -0.7, 10.4, 0.6, C.birch, Mat.Wood, 38, 20, 0)
	for _ = 1, 6 do
		local d = rng:NextNumber(3.4, 5)
		leafy(k.ball(d, rng:NextNumber(-2.2, 2.2), rng:NextNumber(11, 16), rng:NextNumber(-2.2, 2.2), pick(BIRCH_LEAVES, rng), Mat.Leaf))
	end
end

-- Сухое дерево: голый ствол и корявые ветки
function Nature.deadTree(k, rng)
	if HDModels.prop(k, "DeadTree", rng) then
		hardTrunk(k, 1.6, 8)
		return
	end
	local grey = rgb(96, 86, 76)
	hardTrunk(k, 1.6, 8)
	k.tube(1.6, 8, 0, 4, 0, grey, Mat.Wood)
	k.tube(1.0, 4, 0.5, 9.5, 0, grey, Mat.Wood, 0, 0, -14)
	for i = 0, 3 do
		local b = k.sub(0, rng:NextNumber(5, 9), 0, 0, i * 90 + rng:NextNumber(-30, 30), 0)
		b.tube(0.45, 4.2, 0, 1.4, -1.6, grey, Mat.Wood, -52, 0, 0)
		Kit.noShadow(b.tube(0.25, 2.2, 0.4, 3.2, -3.4, grey, Mat.Wood, -20, 0, -30))
	end
end

function Nature.bush(k, rng, far)
	if green(k, { "Maquis", "Maquis_2", "Oleander" }, "MaquisFar", 3.4, rng, far) or HDModels.prop(k, "Bush", rng) then
		return
	end
	local leaf = pick(BUSH_LEAVES, rng)
	k.ball(rng:NextNumber(2.6, 3.6), 0, 1.2, 0, leaf, Mat.Leaf)
	k.ball(rng:NextNumber(2, 2.8), 1.4, 0.9, 0.5, Kit.vary(leaf, rng, 0.1), Mat.Leaf)
	k.ball(rng:NextNumber(1.8, 2.6), -1.2, 0.8, -0.6, Kit.vary(leaf, rng, 0.1), Mat.Leaf)
	if rng:NextNumber() < 0.35 then
		local berry = rng:NextNumber() < 0.5 and rgb(176, 40, 44) or rgb(70, 60, 140)
		for _ = 1, 5 do
			Kit.noShadow(k.ball(0.28, rng:NextNumber(-1.2, 1.2), rng:NextNumber(1.3, 2.3), rng:NextNumber(-1.2, 1.2), berry, Mat.Smooth))
		end
	end
end

-- Группа валунов, наполовину ушедших в землю; на некоторых мох. Не твёрдые, как и подробные: форма у тех другая
function Nature.rocks(k, rng, big)
	if HDModels.prop(k, "Rocks", rng, big and { 12, 6, 12 } or nil) then
		return
	end
	local n = rng:NextInteger(2, 4)
	for i = 1, n do
		local s = (big and rng:NextNumber(3.5, 7.5) or rng:NextNumber(1.4, 3.6)) * (i == 1 and 1 or 0.6)
		local x, z = rng:NextNumber(-s, s) * 0.7, rng:NextNumber(-s, s) * 0.7
		local color = pick(ROCKS, rng)
		local material = rng:NextNumber() < 0.5 and Mat.Slate or Mat.Rock
		if rng:NextNumber() < 0.35 then
			k.ball(s, x, s * 0.15, z, color, material)
		else
			k.box(s, s * rng:NextNumber(0.6, 0.9), s * rng:NextNumber(0.7, 1.1), x, s * 0.2, z, color, material,
				rng:NextNumber(-18, 18), rng:NextNumber(0, 180), rng:NextNumber(-18, 18))
		end
		if rng:NextNumber() < 0.3 and s > 2 then
			Kit.noShadow(k.box(s * 0.7, 0.25, s * 0.6, x, s * 0.58, z, C.moss, Mat.Grass, rng:NextNumber(-8, 8), rng:NextNumber(0, 180), 0))
		end
	end
end

function Nature.flowers(k, rng)
	if green(k, { "Lavender", "Flowers" }, nil, 1.9, rng) or HDModels.prop(k, "Flowers", rng) then
		return
	end
	local petal = pick(PETALS, rng)
	for _ = 1, rng:NextInteger(3, 5) do
		local x, z, h = rng:NextNumber(-1.4, 1.4), rng:NextNumber(-1.4, 1.4), rng:NextNumber(0.8, 1.5)
		Kit.noShadow(k.box(0.08, h, 0.08, x, h / 2, z, rgb(80, 120, 52), Mat.Grass))
		Kit.noShadow(k.ball(0.5, x, h + 0.1, z, petal, Mat.Smooth))
	end
end

function Nature.reeds(k, rng)
	if HDModels.prop(k, "Reeds", rng) then
		return
	end
	for _ = 1, rng:NextInteger(5, 9) do
		local x, z, h = rng:NextNumber(-1.2, 1.2), rng:NextNumber(-1.2, 1.2), rng:NextNumber(3, 5.2)
		local lean = rng:NextNumber(-8, 8)
		Kit.noShadow(k.tube(0.14, h, x, h / 2, z, rgb(126, 138, 70), Mat.Grass, lean, 0, lean))
		if rng:NextNumber() < 0.6 then
			Kit.noShadow(k.tube(0.34, 0.8, x, h - 0.2, z, rgb(88, 58, 36), Mat.Fabric, lean, 0, lean))
		end
	end
end

function Nature.lilyPad(k, rng)
	Kit.noShadow(k.tube(rng:NextNumber(1.4, 2.2), 0.1, 0, 0.05, 0, rgb(60, 110, 60), Mat.Leaf))
	if rng:NextNumber() < 0.4 then
		Kit.noShadow(k.ball(0.5, 0.2, 0.3, 0.1, rgb(240, 190, 210), Mat.Smooth))
	end
end

function Nature.log(k, rng)
	if HDModels.prop(k, "Log", rng) then
		return
	end
	local len = rng:NextNumber(6, 10)
	k.tube(1.5, len, 0, 0.6, 0, C.bark, Mat.Wood, 90, 0, 0)
	Kit.noShadow(k.tube(1.3, 0.1, 0, 0.6, -len / 2 - 0.03, C.woodLight, Mat.Wood, 90, 0, 0))
	Kit.noShadow(k.tube(1.3, 0.1, 0, 0.6, len / 2 + 0.03, C.woodLight, Mat.Wood, 90, 0, 0))
	Kit.noShadow(k.box(1.0, 0.2, len * 0.5, 0, 1.32, 0, C.moss, Mat.Grass))
	k.tube(0.4, 1.6, 0.6, 1.4, len * 0.2, C.bark, Mat.Wood, 0, 0, -40)
end

function Nature.stump(k, rng)
	if HDModels.prop(k, "Stump", rng) then
		return
	end
	k.tube(2.0, 1.4, 0, 0.7, 0, C.bark, Mat.Wood)
	Kit.noShadow(k.tube(1.75, 0.1, 0, 1.43, 0, C.woodLight, Mat.Wood))
	for i = 0, 2 do
		local r = k.sub(0, 0, 0, 0, i * 120 + rng:NextNumber(-20, 20), 0)
		r.box(0.6, 0.8, 1.6, 0, 0.3, -1.2, C.barkDark, Mat.Wood, 20, 0, 0)
	end
end

function Nature.mushrooms(k, rng)
	if HDModels.prop(k, "Mushrooms", rng) then
		return
	end
	local cap = rng:NextNumber() < 0.5 and rgb(176, 48, 40) or rgb(150, 110, 70)
	for _ = 1, rng:NextInteger(2, 4) do
		local x, z, s = rng:NextNumber(-0.8, 0.8), rng:NextNumber(-0.8, 0.8), rng:NextNumber(0.6, 1.1)
		Kit.noShadow(k.tube(0.22 * s, 0.6 * s, x, 0.3 * s, z, C.white, Mat.Smooth))
		Kit.noShadow(k.ball(0.7 * s, x, 0.62 * s, z, cap, Mat.Smooth))
	end
end

------------------------------------------------------------------
-- Расстановка по карте
------------------------------------------------------------------
-- clearings — список полян { x, z, r }: там стоят мельницы, лагеря и прочие места, природа их не занимает
function Nature.scatter(parent, Geo, Config, clearings)
	local Map = Config.Map
	local rng = Random.new(2024) -- только места, размеры и породы
	-- Вид растения — на своём генераторе. Сколько чисел он потратит, зависит от того, загрузился ли шаблон модели,
	-- а места остальных деревьев от этого меняться не должны: лес одинаков на всех серверах
	local function look()
		return Random.new(rng:NextInteger(1, 1000000000))
	end
	local folder = Instance.new("Folder")
	folder.Name = "Nature"
	folder.Parent = parent

	local hx, hz = Map.HalfX + 34, Map.HalfZ + 34
	-- Карта росла, а числа ниже подобраны для поля 400 на 240: держим ту же густоту, но не больше чем в 1,6 раза деталей
	local dens = math.clamp((hx * hz) / (234 * 154), 1, 1.6) * (Config.Graphics and Config.Graphics.NatureDensity or 1)

	local function slopeAt(x, z)
		local h = Geo.heightAt(x, z)
		return math.max(math.abs(Geo.heightAt(x + 3, z) - h), math.abs(Geo.heightAt(x, z + 3) - h)) / 3, h
	end

	local function nearTower(x, z)
		local ax = math.abs(x)
		local laneD = Geo.laneDist(x, z)
		return laneD < 30 and (math.abs(ax - Map.OuterTowerX) < 16 or math.abs(ax - Map.InnerTowerX) < 16)
	end

	-- Общие запреты: дорога, река, замок, башни
	local function free(x, z, roadGap, riverGap, castleGap)
		local laneD, lane = Geo.laneDist(x, z)
		if laneD < roadGap and math.abs(x) < Geo.laneEndX(lane) + 4 then
			return false
		end
		if math.abs(x - Geo.riverX(z)) < Map.RiverHalf + riverGap then
			return false
		end
		if Geo.inCastle(x, z, castleGap) then
			return false
		end
		for _, c in ipairs(clearings or {}) do
			local dx, dz = x - c.x, z - c.z
			if dx * dx + dz * dz < (c.r + 3) * (c.r + 3) then
				return false
			end
		end
		return not nearTower(x, z)
	end

	-- Растение или камень на месте фонаря, знамени или указателя строим и сразу убираем, как и дерево, чья крона его
	-- накрыла бы: каждое тратит случайные числа, и так остальной лес остаётся прежним
	local signs = Geo.roadSigns()
	local lamps = Geo.lamps()
	table.move(lamps, 1, #lamps, #signs + 1, signs)
	local removed = Instance.new("Folder")
	local function overSign(x, z, radius)
		for _, s in ipairs(signs) do
			local r = s.low and math.min(radius, 2) or radius -- камень и святилище могут стоять под кроной, но не в стволе
			if (s.x - x) ^ 2 + (s.z - z) ^ 2 < (r + 1.5) ^ 2 then
				return true
			end
		end
		return false
	end

	-- foot — радиус основания: растение садится по нижнему краю склона, чтобы корни не висели над землёй
	local function place(x, z, yaw, scale, tilt, foot)
		local h = Geo.heightAt(x, z)
		if foot then
			local low = h
			for i = 0, 7 do
				local a = i * math.pi / 4
				low = math.min(low, Geo.heightAt(x + math.cos(a) * foot * scale, z + math.sin(a) * foot * scale))
			end
			h = math.max(low, h - 2.2)
		end
		local cf = CFrame.new(x, h, z) * CFrame.Angles(0, math.rad(yaw), 0)
		if tilt then
			cf = cf * CFrame.Angles(math.rad(rng:NextNumber(-tilt, tilt)), 0, math.rad(rng:NextNumber(-tilt, tilt)))
		end
		return Kit.new(overSign(x, z, (foot or 0.5) * scale) and removed or folder, cf, scale, nil), h
	end

	-- Подробные растения там, где ходит герой и идёт бой; на горах и в глубине леса — упрощённые
	local camps = GrassRules.camps(Config)
	local function isFar(x, z, h)
		if math.abs(x) > Map.HalfX or math.abs(z) > Map.HalfZ or h > 30 then
			return true
		end
		if Geo.laneDist(x, z) < 28 then
			return false
		end
		for _, c in ipairs(camps) do
			if (x - c.x) ^ 2 + (z - c.z) ^ 2 < 32 ^ 2 then
				return false
			end
		end
		return true
	end

	-- Деревья: гуще там, где шум «леса» высокий. Между стволами не меньше TRUNK_GAP: ближе они срастаются
	local TRUNK_GAP = 7
	local taken = {} -- [клетка] = { места стволов }
	local function cellOf(x, z)
		return math.floor(x / TRUNK_GAP), math.floor(z / TRUNK_GAP)
	end
	local function crowded(x, z)
		local cx, cz = cellOf(x, z)
		for i = cx - 1, cx + 1 do
			for j = cz - 1, cz + 1 do
				for _, t in ipairs(taken[i .. ":" .. j] or {}) do
					if (t.x - x) ^ 2 + (t.z - z) ^ 2 < TRUNK_GAP * TRUNK_GAP then
						return true
					end
				end
			end
		end
		return false
	end
	local function take(x, z)
		local cx, cz = cellOf(x, z)
		local key = cx .. ":" .. cz
		taken[key] = taken[key] or {}
		table.insert(taken[key], { x = x, z = z })
	end
	local function canGrow(x, z)
		if not free(x, z, 14, 6, 13) then
			return false
		end
		local slope, h = slopeAt(x, z)
		return slope < 1.3 and h < 50 and h > 0.5 and not crowded(x, z)
	end

	local FAIR = 30 -- ближе к обзору арены деревья одинаковы у обеих сторон: за стволом прячутся от выстрелов
	local trees = 0
	for _ = 1, 5000 * dens do
		if trees >= 340 * dens then
			break
		end
		local x, z = rng:NextNumber(-hx, hx), rng:NextNumber(-hz, hz)
		if canGrow(x, z) then
			local h = Geo.heightAt(x, z)
			local forest = math.noise(x / 52 + 100.5, z / 52 + 100.5) * 0.5 + 0.5
			local chance = math.clamp(0.08 + 1.5 * (forest - 0.38), 0.03, 1)
			local room = CanopyRules.room(x, z, camps)
			-- у самой арены места хватает только кипарису, и то не везде: сплошная стена тоже закрыла бы бой
			local tight = room < CanopyRules.Radius.oak * 1.5
			if tight and (room < CanopyRules.Radius.birch * 1.5 or rng:NextNumber() < 0.6) then
				chance = 0
			end
			local spots = { x }
			if room < FAIR then
				-- пара растёт, только если место есть у обеих сторон; она попадается с двух сторон, поэтому шанс вдвое меньше
				spots[2] = -x
				chance = canGrow(-x, z) and chance / 2 or 0
			end
			if rng:NextNumber() < chance then
				trees += #spots
				local yaw, scale, roll = rng:NextNumber(0, 360), rng:NextNumber(0.9, 1.5), rng:NextNumber()
				local riverD = math.abs(x - Geo.riverX(z))
				local kind
				if tight then
					kind = "birch"
				elseif h > 24 then
					kind = roll < 0.78 and "pine" or roll < 0.93 and "oak" or "deadTree"
				elseif riverD < Map.RiverHalf + 30 then
					kind = roll < 0.5 and "birch" or roll < 0.85 and "oak" or "pine"
				else
					kind = roll < 0.5 and "oak" or roll < 0.74 and "pine" or roll < 0.95 and "birch" or "deadTree"
				end
				local blocked = false
				for _, sx in ipairs(spots) do
					blocked = blocked or overSign(sx, z, (CanopyRules.Radius[kind] or 4) * scale)
				end
				for i, sx in ipairs(spots) do
					take(sx, z)
					local k = place(sx, z, i == 1 and yaw or -yaw, scale, 3, 1.5)
					if blocked then
						k = Kit.new(removed, k.origin, k.scale, nil)
					end
					Nature[kind](k, look(), isFar(sx, z, Geo.heightAt(sx, z)))
				end
				if rng:NextNumber() < 0.14 then
					local mk = place(x + rng:NextNumber(-3, 3), z + rng:NextNumber(-3, 3), 0, 1)
					Nature.mushrooms(mk, look())
				end
			end
		end
	end

	local function sprinkle(count, tries, accept, build)
		local done = 0
		for _ = 1, tries * dens do
			if done >= count * dens then
				break
			end
			local x, z = rng:NextNumber(-hx, hx), rng:NextNumber(-hz, hz)
			if accept(x, z) then
				done += 1
				build(x, z)
			end
		end
	end

	sprinkle(260, 3000, function(x, z)
		local _, h = slopeAt(x, z)
		return free(x, z, 9, 3, 6) and h > 0.3 and h < 46 and CanopyRules.room(x, z, camps) > CanopyRules.Radius.bush * 1.4
	end, function(x, z)
		Nature.bush(place(x, z, rng:NextNumber(0, 360), rng:NextNumber(0.8, 1.4), nil, 1.2), look(), isFar(x, z, Geo.heightAt(x, z)))
	end)

	-- Валуны любят склоны и берега
	sprinkle(190, 6000, function(x, z)
		if not free(x, z, 8.5, -3, 4) then
			return false
		end
		local slope = slopeAt(x, z)
		local riverD = math.abs(x - Geo.riverX(z))
		return slope > 0.55 or riverD < Map.RiverHalf + 10 or rng:NextNumber() < 0.12
	end, function(x, z)
		local slope = slopeAt(x, z)
		Nature.rocks(place(x, z, rng:NextNumber(0, 360), 1), look(), slope > 0.8 and rng:NextNumber() < 0.6)
	end)

	-- Цветы только на игровом поле: там их видно
	local px, pz = Map.HalfX + 6, Map.HalfZ + 6
	local function inField(x, z)
		return math.abs(x) < px and math.abs(z) < pz
	end
	sprinkle(150, 4000, function(x, z)
		local slope, h = slopeAt(x, z)
		local forest = math.noise(x / 52 + 100.5, z / 52 + 100.5) * 0.5 + 0.5
		return inField(x, z) and free(x, z, 6.5, 4, 3) and slope < 0.6 and h > 0.5 and h < 30 and forest < 0.5
	end, function(x, z)
		Nature.flowers(place(x, z, 0, 1, nil, 0.8), look())
	end)

	sprinkle(26, 2000, function(x, z)
		local slope = slopeAt(x, z)
		return inField(x, z) and free(x, z, 10, 5, 8) and slope < 0.5
	end, function(x, z)
		local k = place(x, z, rng:NextNumber(0, 360), rng:NextNumber(0.9, 1.2))
		if rng:NextNumber() < 0.45 then
			Nature.log(k, look())
		else
			Nature.stump(k, look())
		end
	end)

	-- Берега реки: камыш у кромки воды, кувшинки и камни в воде
	local bridgeGap = Map.RoadWidth / 2 + 6
	local function nearBridge(z)
		for lane = 1, 3 do
			if math.abs(z - Map.LaneOffset[lane]) < bridgeGap then
				return true
			end
		end
		return false
	end
	for _ = 1, 120 do
		local z = rng:NextNumber(-hz, hz)
		if not nearBridge(z) then
			local side = rng:NextNumber() < 0.5 and -1 or 1
			local x = Geo.riverX(z) + side * (Map.RiverHalf - rng:NextNumber(-1.5, 3))
			local h = Geo.heightAt(x, z)
			if h < Map.WaterLevel + 1.5 and h > Map.WaterLevel - 2.5 then
				local k = Kit.new(folder, CFrame.new(x, h, z) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 360)), 0), rng:NextNumber(0.9, 1.3), nil)
				Nature.reeds(k, look())
			end
		end
	end
	for _ = 1, 46 do
		local z = rng:NextNumber(-hz, hz)
		if not nearBridge(z) then
			local x = Geo.riverX(z) + rng:NextNumber(-Map.RiverHalf + 3, Map.RiverHalf - 3)
			local k = Kit.new(folder, CFrame.new(x, Map.WaterLevel, z) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 360)), 0), 1, nil)
			if rng:NextNumber() < 0.6 then
				Nature.lilyPad(k, look())
			else
				local s = rng:NextNumber(1.6, 3.4)
				k.ball(s, 0, -s * 0.2, 0, pick(ROCKS, rng), Mat.Slate)
			end
		end
	end
	removed:Destroy()
end

return Nature
