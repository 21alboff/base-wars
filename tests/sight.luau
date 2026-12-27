-- Прямая видимость (src/shared/Sight.lua) без Studio. Запуск: LUAU=путь/к/luau python3 tests/sight.py
-- Маленький мир из коробок по осям с настоящим пересечением луча. Проверяет замечание ilias 22.12:
-- «выстрелы посохом пролетают сквозь стены».
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		return v * (1 / v.Magnitude)
	end
	return nil
end
local function vec(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, V)
end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, n) return vec(a.X * n, a.Y * n, a.Z * n) end

local boxes, attrs = {}, {}
local function has(list, x)
	return table.find(list, x) ~= nil
end
local workspaceStub = { Terrain = { terrainRoot = true } }
function workspaceStub:GetAttribute(k) return attrs[k] end
function workspaceStub:Raycast(a, dir, params)
	local best, bestT = nil, math.huge
	for _, b in ipairs(boxes) do
		local skipped = has(params.FilterDescendantsInstances, b)
			or b:IsA("Terrain") and has(params.FilterDescendantsInstances, workspaceStub.Terrain)
		if not skipped then
			local t0, t1 = 0, 1
			for _, k in ipairs({ "X", "Y", "Z" }) do
				local lo, hi = b.lo[k], b.hi[k]
				if dir[k] == 0 then
					if a[k] < lo or a[k] > hi then t0, t1 = 1, 0 end
				else
					local n, f = (lo - a[k]) / dir[k], (hi - a[k]) / dir[k]
					if n > f then n, f = f, n end
					t0, t1 = math.max(t0, n), math.min(t1, f)
				end
			end
			if t0 < t1 and t0 > 0 and t0 < bestT then
				best, bestT = b, t0
			end
		end
	end
	local at = best and a + dir * bestT
	-- верхняя грань коробки смотрит вверх, остальные вбок
	return best and { Instance = best, Position = at, Normal = vec(0, math.abs(at.Y - best.hi.Y) < 1e-6 and 1 or 0, 0) } or nil
end

local function box(lo, hi, opts)
	opts = opts or {}
	local b = { lo = lo, hi = hi, CanCollide = opts.collide ~= false, model = opts.model }
	function b:IsA(c) return c == "Terrain" and opts.terrain == true end
	function b:FindFirstAncestorOfClass() return b.model end
	table.insert(boxes, b)
	return b
end

-- движок для модуля
local Vector3 = { new = vec }
local RaycastParams = { new = function() return {} end }
local Enum = { RaycastFilterType = { Exclude = 1 }, PartType = { Cylinder = "Cylinder" } }
local workspace = workspaceStub
local game = { GetService = function()
	return { GetPlayers = function() return {} end, IsClient = function() return false end }
end }
local Sight = (function()
	--@@SIGHT@@ сюда tests/sight.py вставляет src/shared/Sight.lua
end)()

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local me, foe = vec(0, 3, 0), vec(20, 3, 0)
local function world(...)
	table.clear(boxes)
	table.clear(attrs)
	box(vec(-100, -10, -100), vec(100, 0, 100), { terrain = true })
end

world()
check(Sight.shotAt(me, foe, {}, 1) ~= nil, "в чистом поле заряд долетает")
check(Sight.shotEnd(me, foe, {}, 1).X == 20, "промах летит на всю дальность")
world() box(vec(9, 0, -5), vec(11, 12, 5))
check(Sight.shotAt(me, foe, {}, 1) == nil, "высокая стена закрывает цель")
check(math.abs(Sight.shotEnd(me, foe, {}, 1).X - 9) < 0.01, "промах гаснет у стены")
world() box(vec(9, 0, -5), vec(11, 5.2, 5))
check(Sight.shotAt(me, foe, {}, 1) == nil, "стена выше головы цели закрывает, хотя навершие видит поверх неё")
world() box(vec(9, 0, -5), vec(11, 1, 5), { terrain = true })
check(Sight.shotAt(me, foe, {}, 1) ~= nil, "кочка не мешает")
world() box(vec(6, 0, -9), vec(14, 7, 9), { terrain = true })
check(Sight.shotAt(me, foe, {}, 1) == nil, "сквозь холм не стреляет")
check(math.abs(Sight.shotEnd(me, foe, {}, 1).X - 6) < 0.01, "и гаснет о склон")
world()
for i = 1, 30 do box(vec(2 + i * 0.2, 0, -1), vec(2.1 + i * 0.2, 9, 1), { collide = false }) end
box(vec(12, 0, -5), vec(13, 12, 5))
check(Sight.shotAt(me, foe, {}, 1) == nil, "трава и флаги перед стеной не открывают путь")
world() box(vec(18.8, 0, -5), vec(19, 12, 5))
check(Sight.shotAt(me, foe, {}, 1) == nil, "тонкая стена вплотную к цели закрывает её")
world()
for i = 1, 60 do box(vec(2 + i * 0.1, 0, -1), vec(2.05 + i * 0.1, 9, 1), { collide = false }) end
check(Sight.shotAt(me, foe, {}, 1) == nil, "попытки кончились — путь закрыт")
world()
check(Sight.muzzle(me, vec(3, 6, 0), {}, 1).X == 3, "навершие на своём месте")
world() box(vec(1, 0, -5), vec(2, 12, 5))
check(Sight.muzzle(me, vec(3, 6, 0), {}, 1).X == 0, "навершие за стеной: заряд вылетает от героя")

-- Ствол дерева: закрывает героя и цель, но не прячет существо, которое зашло внутрь ствола (server/TreeTrunks)
local function trunk(x)
	world()
	local b = box(vec(x - 1, 0, -1), vec(x + 1, 11, 1))
	b.CollisionGroup, b.Position, b.Size, b.Shape = "TreeTrunks", vec(x, 5, 0), vec(11, 2, 2), Enum.PartType.Cylinder
end
-- Фонарь: коробка 0,7×9,5×0,7
local function lamp(x)
	world()
	local b = box(vec(x - 0.35, 0, -0.35), vec(x + 0.35, 9.5, 0.35))
	b.CollisionGroup, b.Position, b.Size, b.Shape = "TreeTrunks", vec(x, 4.75, 0), vec(0.7, 9.5, 0.7), "Block"
	b.CFrame = { PointToObjectSpace = function(_, p) return p - b.Position end }
end
trunk(10)
check(Sight.shotAt(me, foe, {}, 1) == nil and not Sight.clear(me, foe, {}, 1), "за деревом можно укрыться")
check(math.abs(Sight.shotEnd(me, foe, {}, 1).X - 9) < 0.01, "заряд гаснет о ствол")
check(Sight.reach(me, vec(18, 3, 0), {}, 1).X < 9, "рывок останавливается перед деревом")
trunk(20)
check(Sight.shotAt(me, foe, {}, 1) ~= nil and Sight.clear(me, foe, {}, 1), "существо внутри ствола достать можно")
check(not Sight.clear(me, foe, {}, nil, true), "кабан в рывке врезается в ствол")
trunk(17)
check(Sight.shotAt(me, foe, {}, 1) == nil, "вплотную за стволом цель закрыта")
lamp(17)
check(Sight.shotAt(me, foe, {}, 1) == nil, "за фонарём в 3 стадах цель закрыта: его высота не толщина")
lamp(20)
check(Sight.shotAt(me, foe, {}, 1) ~= nil, "существо внутри фонаря достать можно")

-- Свои ворота
local gate = { Name = "Gate", a = { Side = 1, ClosedCFrame = { Position = vec(10, 5, 0) } } }
function gate:GetAttribute(k) return self.a[k] end
function gate:FindFirstChildOfClass() return nil end
function gate:FindFirstAncestorOfClass() return nil end
local function gateWorld()
	world()
	box(vec(9.5, 0, -8), vec(10.5, 11, 8), { model = gate })
end
gateWorld()
check(Sight.shotAt(me, foe, {}, 1) ~= nil, "свои ворота рядом подняты")
check(Sight.shotAt(me, foe, {}, 2) == nil, "чужие ворота закрыты")
attrs.GatesLocked = true
check(Sight.shotAt(me, foe, {}, 1) == nil, "в передышку и свои ворота закрыты")
gateWorld()
check(Sight.shotAt(vec(-20, 3, 0), foe, {}, 1) == nil, "издалека свои ворота опущены")
local boom = vec(7, 3, 0)
check(Sight.clear(boom, foe, {}, 1, nil, me), "взрыв у ворот, герой рядом: створка поднята")
check(not Sight.clear(boom, foe, {}, 1, nil, vec(-20, 3, 0)), "взрыв у ворот, герой далеко: створка закрыта")
gateWorld()
for x = 6, 14 do
	local p = Sight.landing(vec(-8, 3, 0), vec(x, 3, 0), {})
	check(p ~= nil and (p.X <= 8.5 or p.X >= 11.5), "рывок не кончается в створке своих ворот (" .. x .. ")")
end
check(Sight.landing(vec(-8, 3, 0), vec(14, 3, 0), {}).X == 14, "за открытые свои ворота рывок пролетает")
gate.a.Broken = true
check(Sight.shotAt(vec(-20, 3, 0), foe, {}, 2) ~= nil, "поднятые боем ворота открыты всем")

-- Рывок и пол: Скачок у Цитадели забрасывал героя на крышу (проверка в Studio 22.12)
local function land(from, to)
	local at = Sight.reach(from, to, {}, 1)
	return at, Sight.floorY(at)
end
local function near(a, b) return a ~= nil and math.abs(a - b) < 0.01 end
world() box(vec(8, 44, -15), vec(40, 46, 15))
local at, y = land(me, vec(18, 3, 0))
check(near(at.X, 18) and near(y, 0), "под крышей Цитадели рывок остаётся на полу")
at, y = land(vec(10, 49, 0), vec(28, 49, 0))
check(near(y, 46), "на самой крыше рывок остаётся на крыше")
world() box(vec(8, 7, -15), vec(40, 8, 15))
at, y = land(me, vec(18, 3, 0))
check(near(y, 0), "под низким мостом рывок остаётся под ним")
at, y = land(vec(12, 11, 0), vec(30, 11, 0))
check(near(y, 8), "по мосту рывок идёт по мосту")
world() box(vec(8, 5.5, -15), vec(40, 6, 15))
at, y = land(me, vec(18, 3, 0))
check(near(y, 0), "под потолком сразу над головой рывок остаётся на полу")
world() box(vec(8, 0, -15), vec(40, 5, 15), { terrain = true })
at, y = land(me, vec(18, 3, 0))
check(near(at.X, 18) and near(y, 5), "на пригорок рывок поднимается, а не проваливается в него")
world() box(vec(16, 3, -5), vec(20, 5, 5), { collide = false })
at, y = land(me, vec(18, 3, 0))
check(near(y, 0), "куст не пол")
for _, x in ipairs({ 17, 18.5, 20 }) do
	world() box(vec(x, 0, -9), vec(x + 1, 12, 9))
	at = land(me, vec(18, 3, 0))
	check(near(at.X, x - 2.5), "рывок к самой стене не ставит героя в стену (" .. x .. ")")
end
-- Низкий мост над рекой: настил −0,2…1,2, дно −2 (повтор из Studio)
local function river()
	table.clear(boxes)
	box(vec(-100, -10, -100), vec(100, -2, 100), { terrain = true })
	box(vec(6, -0.2, -9), vec(60, 1.2, 9))
end
local function inside(p)
	for _, b in ipairs(boxes) do
		if p.X + 1 > b.lo.X and p.X - 1 < b.hi.X and p.Z + 1 > b.lo.Z and p.Z - 1 < b.hi.Z
			and p.Y + 1.9 > b.lo.Y and p.Y - 2.9 < b.hi.Y then return true end
	end
	return false
end
for _, y0 in ipairs({ -2, -1.5, -1, 0, 1 }) do
	river()
	local start = vec(0, y0, 0)
	local p = Sight.landing(start, Sight.reach(start, vec(18, y0, 0), {}, 1), {})
	check(p ~= nil and not inside(p) and p.Y < 5 and p.Y > -3, "рывок из реки к мосту не ставит героя в настил (" .. y0 .. ")")
	start = vec(30, y0, 8.5)
	river()
	p = Sight.landing(start, Sight.reach(start, vec(48, y0, 8.5), {}, 1), {})
	check(p == nil or not inside(p), "под самим мостом рывок отказывает или герой встаёт сверху (" .. y0 .. ")")
end
river()
check(Sight.landing(vec(30, -2, 0), vec(40, -2, 0), {}, 1) == nil, "под серединой моста места нет: рывок отказывает")
local start = vec(-20, 1, 0)
check(near(Sight.landing(start, vec(-2, 1, 0), {}, 1).X, -2), "в свободном месте рывок не укорачивается")
world() box(vec(17, 0, 0.8), vec(19, 12, 2))
check(Sight.landing(me, vec(18, 3, 0), {}, 1).X < 17, "сбоку колонна: герой встаёт перед ней")
-- Поперёк моста: перила высотой 1,8, толщиной 0,9
for x = 14, 20 do
	world() box(vec(16, 0, -30), vec(16.9, 1.8, 30))
	local p = Sight.landing(me, vec(x, 3, 0), {})
	check(p ~= nil and (p.Y > 4 or p.X <= 14.8 or p.X >= 18.1), "рывок поперёк моста не ставит героя в перила (" .. x .. ")")
end
-- Столбик у угла героя: четыре луча из центра его не видели, решётка видит
world() box(vec(14.6, 0, 0.6), vec(15.9, 1.8, 1.9))
check(not Sight.fits(vec(14, 3, 0), 0, {}), "низкий столбик у угла героя мешает")
check(Sight.fits(vec(12, 3, 0), 0, {}), "низкий столбик в стороне не мешает")
-- Лестница: ступени по стаду высотой и глубиной
world()
for i = 0, 30 do box(vec(4 + i, 0, -9), vec(5 + i, i + 1, 9)) end
check(Sight.fits(vec(12.5, 12, 0), 9, {}), "на лестнице место есть")
-- Склон 45° ступенями по стаду: колени не дают ложного отказа
world()
for i = 0, 30 do box(vec(4 + i, 0, -9), vec(5 + i, i + 1, 9), { terrain = true }) end
at = vec(12, 12, 0)
check(near(Sight.landing(vec(6, 6, 0), at, {}).X, 12), "на склоне 45° рывок не укорачивается")
-- Обрыв в пустоту: рывок кончается на краю
table.clear(boxes)
box(vec(-30, -1, -30), vec(10, 0, 30))
check(Sight.landing(me, vec(18, 3, 0), {}).X <= 10, "над пустотой рывок не приземляется")
table.clear(boxes)
check(Sight.floorY(me) == nil, "пола нет")
-- Рывок с крыши (проверка в Studio 27.12): край крыши закрывает стоящих внизу от старта, но не от приземления
table.clear(boxes)
box(vec(-60, -1, -60), vec(60, 0, 60))
box(vec(-40, 0, -30), vec(0, 35, 30))
local roof = vec(-8, 38, 0)
local yard = Sight.landing(roof, Sight.reach(roof, vec(14, 38, 0), {}, 1), {})
check(near(yard.X, 14) and near(yard.Y, 3), "рывок с крыши приземляется во дворе")
for _, x in ipairs({ 3, 9, 14 }) do
	check(not Sight.clear(roof, vec(x, 3, 0), {}, 1), "с крыши стоящего у стены не видно (" .. x .. ")")
	check(Sight.clear(yard, vec(x, 3, 0), {}, 1), "от приземления его видно (" .. x .. ")")
end

if failed > 0 then
	error(failed .. " ошибок")
end
print("видимость: всё в порядке")
