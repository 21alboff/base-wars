-- ModuleScript "LookHouses" -> StarterPlayer > StarterPlayerScripts
-- Вторые дома Полуночи, Лотоса и Братства (модели из Tripo): где у них твёрдые стены, дым, огонь и чем отделан проход.
-- Рамка: перед дома в -Z, середина стен в нуле, как у HOUSES в LookDraw. Размеры сняты со срезов моделей:
-- home-quest/vtorye-doma/ishodniki/doma-tripo/slice.py.

local M = Enum.Material
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Стены дома с комнатой: x — половина ширины, front и back — где передняя и задняя стена, door — половина проёма
local function shell(b, x, front, back, door, h, t)
	t = t or 1.4
	for _, e in ipairs({ -1, 1 }) do
		b.body(CFrame.new(e * (x + door) / 2, h / 2, front + t / 2), Vector3.new(x - door, h, t))
		b.body(CFrame.new(e * (x - t / 2), h / 2, (front + back) / 2), Vector3.new(t, h, back - front))
	end
	b.body(CFrame.new(0, h / 2, back - t / 2), Vector3.new(2 * x, h, t))
end

local function block(b, x, z, w, h, d)
	b.body(CFrame.new(x, h / 2, z), Vector3.new(w, h, d))
end

local function round(b, x, z, r, h)
	b.body(CFrame.new(x, h / 2, z) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(h, 2 * r, 2 * r)).Shape = Enum.PartType.Cylinder
end

-- Проход в главной башне от ворот до двери зала: фасад стоит дальше от комнаты, чем у маленьких домов.
-- x0, x1 — края ворот, from — у ворот, to — у стены зала, top — верх арки ворот; выше потолка арку закрывает filling
local CEILING = 13
local function gate(b, lamp, x0, x1, from, to, top, color, material, filling, glow)
	local mid, w, z, d = (x0 + x1) / 2, x1 - x0, (from + to) / 2, to - from
	for _, x in ipairs({ x0 - 0.3, x1 + 0.3 }) do
		b.box(x, CEILING / 2, z, 0.6, CEILING, d, color, material)
	end
	b.box(mid, CEILING + 0.25, z, w + 1.2, 0.5, d, color, material)
	b.box(mid, (CEILING + top) / 2 + 0.4, from + 0.5, w + 1.2, top - CEILING + 0.8, 0.4, filling[1], filling[2])
	for i = -1, 1 do -- переплёт
		b.box(mid + i * w / 4, (CEILING + top) / 2 + 0.4, from + 0.22, 0.28, top - CEILING + 0.8, 0.2, color, material)
	end
	b.box(mid, CEILING + 0.1, from + 0.2, w + 0.6, 0.5, 0.3, color, material)
	lamp(b, { mid, CEILING - 2.5, z, glow, 16, 0.8 })
end

-- Своя лестница на крышу главной башни: обычную (Castle, z от 14,6 до 16,6) закрывают карнизы и цоколь этого фасада
-- (Studio, 3737c91a). inner — её ближняя к стене сторона, height — верх; мостик ведёт с неё через парапет крыши
local ROOF = 36 -- пол крыши (Castle.RoofY)
-- x — середина лестницы, side — в какую сторону по крыше спускается настил
local function ladder(b, x, side, inner, height, color)
	b.ladder(x, inner + 1, height, color)
	local from, top = 14.4, height - 0.4
	b.box(x, top - 0.2, (from + inner) / 2, 2.8, 0.4, inner - from, color, M.WoodPlanks)
	b.body(CFrame.new(x, top - 0.2, (from + inner) / 2), Vector3.new(2.8, 0.4, inner - from))
	-- с крыши на мостик ведёт пологий настил вдоль парапета: шагом через парапет герой не перелезал (Studio, a2af9ced)
	local function planks(cf, size)
		local p = b.body(cf, size)
		p.Transparency, p.Color, p.Material = 0, color, M.WoodPlanks
	end
	local half, near, rise = 1.4, 11.2, top - ROOF
	planks(CFrame.new(x, top - 0.2, (near + from) / 2), Vector3.new(2 * half, 0.4, from - near))
	local long, slope = rise * 3, math.atan(1 / 3)
	planks(CFrame.new(x + side * (half + long / 2), ROOF + rise / 2, near + 1) * CFrame.Angles(0, 0, -side * slope) * CFrame.new(0, -0.15, 0),
		Vector3.new(long / math.cos(slope), 0.3, 2))
	for _, e in ipairs({ -1, 1 }) do
		b.box(x + e * (half - 0.2), ROOF + (rise - 0.4) / 2, near + 0.2, 0.3, rise - 0.4, 0.3, color, M.Wood) -- стойки
	end
end

return function(HOUSES, smoke, lamp)
	-- Дети Полуночи
	function HOUSES.Midnight_Citadel(b, clear)
		clear()
		gate(b, lamp, -4.8, 4.8, -14.6, -7.6, 23.3, rgb(74, 62, 112), M.Brick, { rgb(104, 214, 120), M.SmoothPlastic }, { 150, 230, 160 })
		-- сзади стена не дальше видимой: на полтора стада перед ней стоит обычная лестница на крышу
		shell(b, 16.6, -17, 15.3, 4.7, 34, 2)
		for _, e in ipairs({ -1, 1 }) do
			block(b, e * 9.2, 15.7, 14.6, 4, 1.8) -- цоколь по бокам от лестницы
		end
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				block(b, x * 18.6, z * 18.6, 3.2, 20, 3.2) -- подпорки стен
				block(b, x * 19.5, z * 3.8, 2.8, 20, 2.8)
				b.body(CFrame.new(x * 14.6, 41, z * 14.6), Vector3.new(4, 14, 4)) -- башенки над площадкой крыши
			end
		end
	end
	function HOUSES.Midnight_Barracks(b, clear)
		clear()
		smoke(b, 5, 28, 0.5)
		shell(b, 14, -11.6, 12.3, 3.1, 11, 1.8)
		block(b, -15.8, -2, 4, 4, 6)
		block(b, 15.4, -3.6, 4, 4, 7)
		lamp(b, { 0, 7.6, -13.4, { 255, 176, 80 }, 14, 0.9 })
	end
	function HOUSES.Midnight_Lab(b, clear)
		clear()
		shell(b, 9.7, -8.8, 8.8, 2.6, 15)
		lamp(b, { 0, 9, -11, { 130, 255, 140 }, 14, 0.7 })
	end
	function HOUSES.Midnight_GeneratorTower(b, clear)
		clear()
		round(b, 0, 1.6, 7.6, 20)
		block(b, 0, -6.2, 5.6, 1.6, 2.4) -- ступени
	end
	function HOUSES.Midnight_WolfDen(b, clear)
		clear()
		for _, e in ipairs({ -1, 1 }) do
			block(b, e * 6.4, 0, 6.2, 14, 13.4) -- бока ствола, между ними вход в логово
			block(b, e * 10, -6.4, 2.4, 2.4, 3) -- корни
			lamp(b, { e * 5, 7.2, -9, { 255, 190, 90 }, 10, 0.8 })
		end
		block(b, 0, 2.6, 7, 14, 9)
	end
	function HOUSES.Midnight_Crypt(b, clear)
		clear()
		block(b, 0, 5.8, 11.4, 10, 10.6)
	end

	-- Орден Нефритового Лотоса
	function HOUSES.Temple_Citadel(b, clear)
		clear(true)
		ladder(b, 0, -1, 18.3, 38, rgb(92, 40, 30))
		gate(b, lamp, -5.8, 5.8, -13.9, -9.2, 15.5, rgb(118, 34, 28), M.WoodPlanks, { rgb(226, 166, 80), M.Wood }, { 255, 196, 120 })
		shell(b, 16.6, -16.4, 16.6, 4.6, 34, 2)
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				b.body(CFrame.new(x * 14, 38, z * 14), Vector3.new(4, 8, 4)) -- беседки по углам крыши
			end
		end
	end
	function HOUSES.Temple_Barracks(b, clear)
		clear()
		shell(b, 13.6, -9.6, 12, 3.2, 12)
		for _, e in ipairs({ -1, 1 }) do
			block(b, e * 6.9, -12, 2.6, 6, 5) -- каменные львы
		end
		block(b, -13.6, -10, 3.4, 9, 2.4) -- бамбук
		lamp(b, { 0, 9.5, -12, { 255, 200, 110 }, 14, 0.8 })
	end
	function HOUSES.Temple_TeaHouse(b, clear)
		clear()
		shell(b, 9, -9, 9, 2.6, 14)
		for _, e in ipairs({ -1, 1 }) do
			lamp(b, { e * 6, 12.4, -11.4, { 255, 150, 180 }, 11, 0.7 }) -- розовые фонарики
		end
	end
	-- Мастерская открыта: за воротами дощатая ниша, в ней горн обычного дома
	function HOUSES.Temple_RobotWorkshop(b, clear)
		clear()
		local WALL, FLOOR = rgb(92, 66, 44), rgb(70, 50, 36)
		for _, x in ipairs({ -5.2, 5.5 }) do
			b.box(x, 3.9, -3.6, 0.3, 7.8, 7, WALL, M.WoodPlanks)
		end
		b.box(0.15, 3.9, -0.1, 11, 7.8, 0.3, WALL, M.WoodPlanks)
		b.box(0.15, 7.7, -3.6, 11, 0.3, 7, WALL, M.WoodPlanks)
		b.box(0.15, 0.08, -3.6, 11, 0.16, 7, FLOOR, M.WoodPlanks)
		block(b, -7.7, 0, 5, 15, 14.8)
		block(b, 7.6, 0, 4.4, 15, 14.8)
		block(b, 0, 3.6, 11, 15, 7.6)
		b.body(CFrame.new(0.15, 9.6, -3.6), Vector3.new(11, 3.6, 7.6))
		smoke(b, -8, 20.8, 2)
	end
	function HOUSES.Temple_StupaBell(b, clear)
		clear()
		round(b, 0, 1.1, 7.2, 3)
		for _, p in ipairs({ { -3.2, -4 }, { 3.2, -4 }, { -6.3, 1.2 }, { 6.3, 1.2 }, { -3.1, 6.6 }, { 3.1, 6.6 } }) do
			block(b, p[1], p[2], 1.3, 14, 1.3)
		end
		block(b, 0, 1, 7.6, 11, 1.6) -- гонг
	end
	function HOUSES.Temple_Pagoda(b, clear)
		clear()
		block(b, -1.4, 5.5, 11.4, 9, 11.4)
		block(b, 6.4, 5.4, 4.6, 4, 7) -- бамбуковая лестница
	end

	-- Вольное Братство
	function HOUSES.Pirates_Citadel(b, clear)
		-- посередине ракушки над карнизом выше парапета, поэтому лестница сбоку, где они ниже. Зубец крыши на пути убираем
		clear(true, function(at)
			return at.Y > 37.4 and at.Y < 40 and at.Z > 13 and at.Z < 15 and math.abs(at.X + 3) < 1
		end)
		ladder(b, -3.8, 1, 17.8, 38, rgb(96, 68, 44))
		gate(b, lamp, -4.6, 5.2, -15.1, -9.1, 17.6, rgb(168, 150, 128), M.Limestone, { rgb(110, 200, 208), M.SmoothPlastic }, { 150, 230, 240 })
		shell(b, 17.6, -17.2, 17.8, 4.7, 34, 2.6)
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				block(b, x * 17, z * 17, 5, 34, 5) -- коралловые столбы
				b.body(CFrame.new(x * 16.2, 41, z * 16.2), Vector3.new(4.4, 14, 4.4))
			end
		end
	end
	function HOUSES.Pirates_Barracks(b, clear)
		clear()
		shell(b, 13.8, -10.2, 10.5, 3.1, 12)
		lamp(b, { 0, 9.4, -12.4, { 255, 190, 100 }, 14, 0.8 })
	end
	function HOUSES.Pirates_Tavern(b, clear)
		clear()
		smoke(b, -11.6, 25, 4.6)
		shell(b, 9, -8.2, 8.3, 2.6, 18)
		lamp(b, { 0, 9.6, -11, { 255, 190, 110 }, 12, 0.8 })
	end
	function HOUSES.Pirates_Treasury(b, clear)
		clear()
		shell(b, 9.4, -8, 8.2, 2.5, 12)
		lamp(b, { 0, 9.4, -10.4, { 255, 190, 90 }, 12, 0.8 })
	end
	function HOUSES.Pirates_Shipyard(b, clear)
		clear()
		block(b, -8.2, 0.8, 2, 12, 16.4) -- рёбра кита
		block(b, 9.3, 0.8, 2, 12, 16.4)
		block(b, 0.8, 0.8, 5.4, 9, 12.4) -- корабль на стапеле
	end
	function HOUSES.Pirates_Lighthouse(b, clear)
		clear()
		round(b, 0.4, 1.8, 6.6, 24)
		block(b, 7, -3.2, 2.2, 2.6, 4) -- бочки
		block(b, 8.4, 3.2, 4.4, 3, 2.4) -- начало лестницы
		block(b, 4.4, 8.4, 2.4, 5, 2.4)
	end
end
