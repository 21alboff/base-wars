-- ModuleScript "Camps" -> Visuals
-- Обстановка лесных лагерей (просьба ilias): кабанам стог сена с воткнутыми вилами и корыто, троллю круг рунных
-- камней с алтарём, волкам логово и кости, големам кристаллы и каменная рука. На бой не влияет: предметы стоят
-- кольцом вокруг места схватки. Крупные — укрытие, как стволы деревьев: сквозь них не пройти и не выстрелить.
-- Модели лепит tools/hdcloud/camp_blender.py, их размеры — Shared/CampShapes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shapes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CampShapes"))
local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local ViewBlock = require(script.Parent.ViewBlock)
local C, Mat = Kit.C, Kit.Mat

local Camps = {}

local ARENA = 9 -- на столько стадов от центра лагеря природа не растёт: там дерутся
local MAX_SLOPE = 0.8 -- круче предмет не ставим
local LINTEL_Y = 7.4 -- на этой высоте лежит перекладина двух рунных камней

-- r — радиус в плане; lean — насколько предмет наклоняется вместе со склоном (0 — стоит прямо);
-- solid — непроходимые коробки { ширина, высота, глубина, x, z } по видимой модели; smoke — высота дыма; old — вид из деталей,
-- если модель не загрузилась: размером с преграду, чтобы герой не упирался в пустоту (отчёт dot 339)
local ITEMS = {
	Haystack = { r = 3.4, lean = 0.5, solid = { { 4.6, 5, 4.6, 0, 0 } }, old = { 4.6, 4.6, 4.6, C.hay, Mat.Fabric } },
	HayPile = { r = 2.3, lean = 1, old = { 3.4, 1, 3, C.hay, Mat.Fabric } },
	Trough = { r = 2.4, lean = 1, solid = { { 4.4, 1.6, 1.6, 0, 0 } }, old = { 4.4, 1.4, 1.6, C.wood, Mat.Wood } },
	Den = { r = 5, lean = 0.6, solid = { { 8.4, 5, 3.6, 0, 1 } }, old = { 8.4, 4.4, 4, C.stone, Mat.Rock } },
	Bones = { r = 3, lean = 1 },
	Crystals = { r = 2.5, lean = 0.7, solid = { { 4.2, 4.6, 2.8, 0, 0 } }, light = { 86, 216, 240, 2.5, 12, 0.7 }, old = { 4, 4.4, 2.6, C.stone, Mat.Rock } },
	StoneHand = { r = 2.9, lean = 0.3, solid = { { 4.4, 7, 3, 0, 0 } }, old = { 4.2, 6.8, 2.8, C.stone, Mat.Rock } },
	Menhir = { r = 1.9, lean = 0.15, solid = { { 2.8, 7.2, 2, 0, 0 } }, old = { 2.7, 7.2, 1.9, C.stone, Mat.Rock } },
	Trilith = { r = 4.6, lean = 0, maxSlope = 0.4 }, -- два рунных камня с перекладиной: нужна ровная земля
	Altar = { r = 3.2, lean = 0.5, solid = { { 4.8, 3.9, 4.4, 0, 0 } }, orb = true, old = { 4.8, 3.7, 4.4, C.stone, Mat.Rock } },
	Cauldron = { r = 2.8, lean = 0.4, solid = { { 5.2, 1.8, 5.2, 0, 0 }, { 4.4, 5, 4.4, 0, 0 } }, light = { 255, 150, 70, 1.6, 16, 1.0 }, smoke = 4.4, old = { 4.4, 4.6, 4.4, C.iron, Mat.Metal } },
}

-- Что стоит в лагере: { предмет, угол, расстояние от центра, масштаб }. Угол 0 — к своему замку, 180 — к реке,
-- у второй стороны всё зеркально. Со стороны замка и реки оставлены проходы. Если место занято дорогой, рекой или
-- крутым склоном, предмет сдвигается по кольцу.
local LAYOUT = {
	wolves = { { "Den", 90, 13 }, { "Bones", 40, 11 }, { "Bones", -75, 11.5, 0.8 } },
	boars = { { "Haystack", 95, 12 }, { "HayPile", 55, 11 }, { "Haystack", -95, 12.5, 0.85 }, { "Trough", -45, 10.5 }, { "HayPile", -140, 12, 0.85 } },
	golem = { { "StoneHand", 90, 12.5 }, { "Crystals", 45, 12 }, { "Crystals", -80, 12, 1.2 }, { "Crystals", 140, 13, 0.75 } },
	golemBoars = { { "Haystack", 90, 13 }, { "Trough", 45, 12.5 }, { "StoneHand", -90, 13 }, { "Crystals", -45, 12.5 }, { "HayPile", 135, 13 } },
	troll = {
		{ "Altar", 90, 11.5 }, { "Trilith", 45, 14 }, { "Trilith", 135, 14 }, { "Trilith", -90, 14 },
		{ "Menhir", 18, 14 }, { "Menhir", 162, 14, 0.9 }, { "Menhir", -30, 14, 0.85 }, { "Menhir", -150, 14 },
	},
	trollDen = { { "Den", 90, 14, 1.15 }, { "Cauldron", 40, 12.5 }, { "Bones", 140, 12.5 }, { "Menhir", -60, 13.5 }, { "Menhir", -120, 13.5, 0.9 } },
	shrine = {
		{ "Altar", 90, 13 }, { "Menhir", 45, 14.5 }, { "Menhir", 135, 14.5 }, { "Menhir", -45, 14.5, 0.9 }, { "Menhir", -135, 14.5, 0.9 },
		{ "StoneHand", -90, 14 }, { "Crystals", 15, 14 }, { "Crystals", 165, 14 },
	},
}

-- Места предметов: список { kind = "campItem", what, x, z, r, yaw, scale, camp } и поляны самих лагерей
-- { kind = "campArena", x, z, r }. taken — уже занятые места карты (Landmarks.sites).
function Camps.sites(Geo, Config, taken)
	local Map = Config.Map
	local list = {}

	-- Насколько место плохое (меньше — лучше) или nil, если сюда нельзя
	local function cost(x, z, r, maxSlope)
		local laneD = Geo.laneDist(x, z)
		if laneD < r + Map.RoadWidth / 2 + 3 or math.abs(x - Geo.riverX(z)) < Map.RiverHalf + r + 2 or Geo.inCastle(x, z, r + 6) then
			return nil
		end
		if laneD < 30 and math.abs(math.abs(x) - Map.OuterTowerX) < 12 + r then
			return nil
		end
		if math.abs(x) > Map.HalfX - r or math.abs(z) > Map.HalfZ - r then
			return nil
		end
		for _, s in ipairs(taken or {}) do
			if (x - s.x) ^ 2 + (z - s.z) ^ 2 < (r + s.r * 0.8) ^ 2 then
				return nil
			end
		end
		for _, s in ipairs(list) do
			if s.kind == "campItem" and (x - s.x) ^ 2 + (z - s.z) ^ 2 < (r + s.r + 0.5) ^ 2 then
				return nil
			end
		end
		local h, sx, sz = Geo.groundTilt(x, z, math.max(r, 2))
		local slope = math.sqrt(sx * sx + sz * sz)
		if slope > maxSlope or h < Map.WaterLevel + 1.5 then
			return nil
		end
		return slope
	end

	for side = 1, 2 do
		local f = side == 1 and -1 or 1 -- в какую сторону по X свой замок
		for _, camp in ipairs(Config.Creeps.camps) do
			local cx, cz = f * camp.x, camp.z
			for _, e in ipairs(LAYOUT[camp.kind] or {}) do
				local scale = e[4] or 1
				local r = ITEMS[e[1]].r * scale
				local best, bestCost
				for turn = -72, 72, 8 do
					for out = 0, 4, 2 do
						local a = math.rad(e[2] + turn)
						local x, z = cx + f * math.cos(a) * (e[3] + out), cz + math.sin(a) * (e[3] + out)
						local c = cost(x, z, r, ITEMS[e[1]].maxSlope or MAX_SLOPE)
						c = c and c + math.abs(turn) * 0.008 + out * 0.03
						if c and (not bestCost or c < bestCost) then
							best, bestCost = { x = x, z = z }, c
						end
					end
				end
				if best then
					best.kind, best.what, best.scale, best.r = "campItem", e[1], scale, r
					best.yaw = math.deg(math.atan2(best.x - cx, best.z - cz)) -- лицом (-Z) к центру лагеря
					best.camp, best.side = camp.kind, side
					table.insert(list, best)
				end
			end
		end
	end
	for side = 1, 2 do
		for _, camp in ipairs(Config.Creeps.camps) do
			table.insert(list, { kind = "campArena", x = (side == 1 and -1 or 1) * camp.x, z = camp.z, r = ARENA })
		end
	end
	return list
end

-- Рамка предмета: стоит на земле, при lean > 0 наклонён вместе со склоном, низ утоплен, чтобы на склоне не было щели
local function frameAt(Geo, x, z, yaw, r, lean)
	local h, sx, sz = Geo.groundTilt(x, z, math.max(r, 2))
	local slope = math.sqrt(sx * sx + sz * sz)
	local up = Vector3.new(-sx * lean, 1, -sz * lean).Unit
	local a = math.rad(yaw)
	local back = Vector3.new(math.sin(a), 0, math.cos(a))
	local right = up:Cross(back).Unit
	h += Kit.rise(Kit.new(nil, CFrame.new(x, h, z), 1, nil), 0, 0) -- настоящий рельеф выше расчётного: логово тонуло (отчёт dot 325)
	return CFrame.fromMatrix(Vector3.new(x, h - math.min(slope * (1 - lean) * r * 0.7, 1.6), z), right, up, right:Cross(up))
end

local function ghost(part) -- невидимая преграда
	part.Transparency = 1
	part.CastShadow = false
	return Kit.solid(part)
end

-- Ставит модель Camp_<name>; если её нет — простую глыбу из деталей
local function put(folder, name, what, frame, scale)
	local item = ITEMS[what]
	local k = Kit.new(folder, frame, scale, nil)
	local shape = Shapes["Camp_" .. name]
	local m = shape and HDModels.fitExact("Camp_" .. name, frame, shape, scale)
	if m then
		m.Name = "Camp_" .. name
		m.Parent = folder
		ViewBlock.mark(m, frame)
	elseif item.old then
		local o = item.old
		k.box(o[1], o[2], o[3], 0, o[2] / 2 - 0.2, 0, o[4], o[5])
	end
	for _, s in ipairs(item.solid or {}) do
		ghost(k.box(s[1], s[2], s[3], s[4], s[2] / 2 - 0.4, s[5], C.stone, Mat.Smooth))
	end
	return k
end

local function lamp(part, r, g, b, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(r, g, b)
	light.Range = range
	light.Brightness = brightness
	light.Parent = part
end

local function trilith(folder, Geo, s)
	-- оба камня стоят на высоте того, что ниже: тогда их верхушки вровень и перекладина лежит на обоих
	local base = frameAt(Geo, s.x, s.z, s.yaw, 2, 0)
	local gap = 2.75 * s.scale
	local y = math.huge
	for _, e in ipairs({ -1, 1 }) do
		local p = (base * CFrame.new(e * gap, 0, 0)).Position
		local h = Geo.heightAt(p.X, p.Z)
		y = math.min(y, h + Kit.rise(Kit.new(nil, CFrame.new(p.X, h, p.Z), 1, nil), 0, 0))
	end
	base = CFrame.new(0, y + 0.3 - base.Position.Y, 0) * base
	for _, e in ipairs({ -1, 1 }) do
		put(folder, "Menhir", "Menhir", base * CFrame.new(e * gap, 0, 0), s.scale)
	end
	local lintel = Shapes.Camp_Lintel
	local m = lintel and HDModels.fitExact("Camp_Lintel", base * CFrame.new(0, LINTEL_Y * s.scale, 0), lintel, s.scale)
	if m then
		m.Name = "Camp_Lintel"
		m.Parent = folder
		ViewBlock.box(m, base * CFrame.new(0, (LINTEL_Y + 0.8) * s.scale, 0), Vector3.new(7.6, 1.7, 2.2) * s.scale)
	else
		Kit.new(folder, base, s.scale, nil).box(7.6, 1.5, 2, 0, LINTEL_Y + 0.8, 0, C.stone, Mat.Rock)
	end
end

function Camps.build(parent, Geo, sites)
	local folder = Instance.new("Folder")
	folder.Name = "Camps"
	folder.Parent = parent
	local menhirs = 0
	for _, s in ipairs(sites) do
		if s.what == "Trilith" then
			trilith(folder, Geo, s)
		elseif s.kind == "campItem" then
			local item = ITEMS[s.what]
			local name = s.what
			if name == "Menhir" then
				menhirs += 1
				name = menhirs % 2 == 1 and "Menhir_2" or "Menhir"
			end
			local k = put(folder, name, s.what, frameAt(Geo, s.x, s.z, s.yaw, s.r, item.lean), s.scale)
			if item.orb then -- шар магии парит над плитой алтаря
				local orb = Kit.noShadow(k.ball(1.1, 0, 4.15, 0, Color3.fromRGB(150, 230, 245), Mat.Neon))
				orb.Transparency = 0.15
				lamp(orb, 150, 225, 245, 22, 1.1)
			end
			if item.light then
				local l = item.light
				local at = Kit.noShadow(k.box(0.2, 0.2, 0.2, 0, l[4], 0, C.stone, Mat.Smooth))
				at.Transparency = 1
				lamp(at, l[1], l[2], l[3], l[5], l[6])
				if item.smoke then
					local smoke = Instance.new("Smoke")
					smoke.Color = Color3.fromRGB(190, 225, 150)
					smoke.Opacity = 0.12
					smoke.RiseVelocity = 3
					smoke.Size = 0.8
					local top = Kit.noShadow(k.box(0.2, 0.2, 0.2, 0, item.smoke, 0, C.stone, Mat.Smooth))
					top.Transparency = 1
					smoke.Parent = top
				end
			end
		end
	end
	return folder
end

return Camps
