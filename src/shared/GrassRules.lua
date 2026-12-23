-- ModuleScript "GrassRules" -> ReplicatedStorage.Shared
-- Правила луговой травы боевой карты: где растёт пучок, какой он и как приминается под ногами.
-- Чистая математика без Instance (проверяет tests/grass.luau), рисует траву клиент — Grass.client.lua.
-- Поле поделено на клетки step × step, в клетке не больше одного пучка. Место, поворот и вид пучка зависят
-- только от номера клетки, поэтому у всех игроков трава одинаковая и по сети не передаётся.

local GrassRules = {}

-- Виды пучков: шаблон в ReplicatedStorage.GrassModels, ширина и высота в стадах.
-- Трава ниже колена героя: метки ударов и опасностей на земле должны читаться.
GrassRules.Kinds = {
	{ name = "Meadow_Grass", width = 4.6, height = 1.9 },
	{ name = "Meadow_Flowers", width = 4.8, height = 2 },
	{ name = "Meadow_Tall", width = 4.9, height = 2.4 },
}

GrassRules.CampClear = 17 -- вокруг центра кэмпа травы нет: там красные полосы, лужи и круги обвала
GrassRules.CampFade = 8 -- дальше она поднимается до полной высоты на стольких стадах
GrassRules.PressRadius = 2.6 -- на столько от идущего ложится трава
GrassRules.Hold = 0.7 -- секунд след лежит, потом поднимается
GrassRules.Rise = 1.1 -- скорость подъёма: через 3 с после следа видно только десятую часть

-- Случайное число 0..1 по клетке и номеру n
local function hash(i, j, n)
	local h = bit32.bxor(bit32.band(i * 374761 + 1048583, 0xFFFFFF), bit32.band(j * 668265 + 2097143, 0xFFFFFF) * 7, n * 1274126)
	h = bit32.band(bit32.bxor(h, bit32.rshift(h, 13)), 0xFFFFF) * 1597
	h = bit32.band(bit32.bxor(h, bit32.rshift(h, 11)), 0xFFFFF) * 2791
	return bit32.band(bit32.bxor(h, bit32.rshift(h, 15)), 0xFFFF) / 0x10000
end
GrassRules.hash = hash

-- Центры кэмпов обеих сторон { x, z, clear }. clear — где травы нет: вся поляна вместе с кругом обвала, если он шире
function GrassRules.camps(Config)
	local list = {}
	for _, c in ipairs(Config.Creeps and Config.Creeps.camps or {}) do
		local level = Config.Creeps.levels and Config.Creeps.levels[c.level]
		local safe = level and level.hazards and level.hazards.safe
		local clear = math.max(GrassRules.CampClear, safe and safe.area + 1 or 0)
		table.insert(list, { x = c.x, z = c.z, clear = clear })
		table.insert(list, { x = -c.x, z = c.z, clear = clear })
	end
	return list
end

-- Пучок клетки (i, j): x, z, поворот, номер вида, множитель высоты. nil — в клетке пусто.
-- Растёт ли там трава на самом деле (не дорога, не скала, не вода), решает клиент лучом по рельефу.
-- pad — запас до арен для широких дальних пучков.
function GrassRules.tuft(i, j, step, camps, pad)
	local x = (i + 0.5 + (hash(i, j, 1) - 0.5) * 0.8) * step
	local z = (j + 0.5 + (hash(i, j, 2) - 0.5) * 0.8) * step
	local thick = math.noise(x / 27 + 7.7, z / 27 - 3.1) -- густые и редкие места луга
	if hash(i, j, 3) > 0.98 + thick * 0.5 then
		return nil
	end
	local tall = 1
	for _, c in ipairs(camps) do
		local d = math.sqrt((x - c.x) ^ 2 + (z - c.z) ^ 2) - (c.clear or GrassRules.CampClear) - (pad or 0)
		if d < 0 then
			return nil
		end
		tall = math.min(tall, 0.45 + 0.55 * d / GrassRules.CampFade)
	end
	local kind = 1
	local q = hash(i, j, 4)
	if math.noise(x / 19 - 31.3, z / 19 + 12.9) > 0.16 and q < 0.4 then
		kind = 2 -- цветы растут полянами
	elseif math.noise(x / 23 + 55.1, z / 23 + 81.7) > 0.24 and q > 0.55 then
		kind = 3
	end
	return x, z, hash(i, j, 5) * math.pi * 2, kind, tall * (0.8 + 0.4 * hash(i, j, 6)) * (1 + 0.3 * thick)
end

-- Высота пучка яруса на расстоянии d от героя: 0..1. from — где кончается ярус поближе (0 — ближе никого нет)
-- и fadeIn — его плавный край: пока он ложится, этот растёт. to и fadeOut — свой дальний край.
function GrassRules.grown(d, from, fadeIn, to, fadeOut)
	local out = math.clamp((to - d) / fadeOut, 0, 1)
	if from <= 0 then
		return out
	end
	return math.min(out, math.clamp((d - (from - fadeIn)) / fadeIn, 0, 1))
end

-- Насколько идущий в (wx, wz) приминает пучок в (x, z): 0..1 и направление, куда ложится трава.
-- vx, vz — скорость идущего: прямо под ногами трава ложится по ходу, сбоку — в сторону от него.
function GrassRules.press(x, z, wx, wz, vx, vz, radius)
	local dx, dz = x - wx, z - wz
	local d = math.sqrt(dx * dx + dz * dz)
	if d >= radius then
		return 0, 0, 0
	end
	local t = math.clamp((radius - d) / (radius * 0.6), 0, 1)
	local gx, gz = 0, 0
	if d > 1e-3 then
		local k = math.min(d / radius * 1.6, 1) / d
		gx, gz = dx * k, dz * k
	end
	local speed = math.sqrt(vx * vx + vz * vz)
	if speed > 0.5 then
		gx, gz = gx + vx / speed * 0.7, gz + vz / speed * 0.7
	end
	local len = math.sqrt(gx * gx + gz * gz)
	if len < 1e-3 then
		gx, gz, len = 1, 0, 1
	end
	return t * t * (3 - 2 * t), gx / len, gz / len
end

-- Шаг примятости. s — { p, gx, gz, hold }; goal — нажим в этом кадре (0, если рядом никого).
-- Ложится трава за десятую секунды, лежит Hold и медленно встаёт. Возвращает true, пока пучок не выпрямился.
function GrassRules.step(s, goal, gx, gz, dt)
	if goal > 0 and goal >= s.p - 0.05 then
		local k = 1 - math.exp(-dt * 16)
		s.p += (goal - s.p) * k
		s.gx += (gx - s.gx) * k
		s.gz += (gz - s.gz) * k
		s.hold = GrassRules.Hold
	elseif s.hold > 0 then
		s.hold -= dt
	else
		s.p *= math.exp(-dt * GrassRules.Rise)
		if s.p < 0.02 then
			s.p = 0
		end
	end
	return s.p > 0
end

-- Форма примятого пучка: доля высоты и наклон в радианах
function GrassRules.shape(p)
	return 1 - 0.76 * p, 0.45 * p
end

-- Какие клетки убрать, когда устройство не тянет всю траву: ровным узором, а не случайно, иначе остаются проплешины.
-- keep — доля оставшихся: 1, 0.8 или 0.6
function GrassRules.kept(i, j, keep)
	return ((i + 2 * j) % 5 * 3 % 5 + 1) / 5 <= keep + 0.01
end

return GrassRules
