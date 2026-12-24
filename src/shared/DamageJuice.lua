-- ModuleScript "DamageJuice" -> ReplicatedStorage.Shared
-- Счёт для сочного урона (ролик ilias 23.12 «Why damage feels so satisfying»). Только числа, без картинки:
--   полоска здоровья — плавный спад, белый кусок потерянного, вспышка и толчок, цвет по остатку, плавное лечение;
--   цифра урона — выскочила, улетела дугой в свободную сторону, растаяла; размер по урону, криты дрожат.
-- Рисуют HealthJuice.lua (полоски) и DamageNumbers.lua (цифры). Проверка без Studio: luau tests/damagejuice.luau

local J = {}

------------------------------------------------------------------
-- Полоска
------------------------------------------------------------------
J.DRAIN = 13 -- скорость спада: за 0,2 с проходит больше 90% пути
J.FILL = 5 -- лечение наполняет медленнее, его видно
J.CHUNK_WAIT = 0.32 -- столько белый кусок стоит на месте
J.CHUNK_TIME = 0.35 -- за столько стекает
J.HIT_TIME = 0.28 -- вспышка, дрожь и толчок
J.SMALL = 0.004 -- меньшая потеря полоску не трясёт (яд, лужа)
J.SPARK_GAP = 0.012 -- искры на краю, пока до цели лечения дальше этого
local SETTLED = 0.0015

function J.bar(ratio)
	return { goal = ratio, fill = ratio, chunk = ratio, from = ratio, wait = 0, run = nil, hit = 0, power = 0, healing = false }
end

function J.snap(b, ratio)
	b.goal, b.fill, b.chunk, b.from = ratio, ratio, ratio, ratio
	b.wait, b.run, b.hit, b.power, b.healing = 0, nil, 0, 0, false
end

-- Новое здоровье. Удары подряд копятся в один белый кусок: ожидание начинается заново.
function J.set(b, ratio)
	local lost = b.goal - ratio
	b.goal = ratio
	if lost > 0 then
		b.healing = false
		b.chunk = math.max(b.chunk, b.fill)
		b.wait, b.run = J.CHUNK_WAIT, nil
		if lost >= J.SMALL then
			b.hit = J.HIT_TIME
			b.power = math.clamp(0.45 + lost * 3, 0.45, 1.3)
		end
	elseif lost < 0 then
		b.healing = true
	end
end

local function toward(x, goal, rate, dt)
	x += (goal - x) * (1 - math.exp(-rate * dt))
	return math.abs(goal - x) < SETTLED and goal or x
end

-- Шаг времени. Возвращает true, пока есть что двигать: спокойная полоска ничего не стоит.
function J.step(b, dt)
	b.fill = toward(b.fill, b.goal, b.fill > b.goal and J.DRAIN or J.FILL, dt)
	if b.fill == b.goal then
		b.healing = false
	end
	if b.chunk > b.fill then
		if b.wait > 0 then
			b.wait -= dt
			if b.wait <= 0 then
				b.run, b.from = 0, b.chunk
			end
		elseif b.run then
			b.run += dt
			local k = math.min(1, b.run / J.CHUNK_TIME)
			b.chunk = math.max(b.fill, b.from + (b.goal - b.from) * k * k) -- сначала медленно, потом срывается
			if k >= 1 then
				b.chunk, b.run = b.fill, nil
			end
		else
			b.chunk = b.fill
		end
	else
		b.chunk, b.run, b.wait = b.fill, nil, 0
	end
	b.hit = math.max(0, b.hit - dt)
	return b.fill ~= b.goal or b.chunk ~= b.fill or b.hit > 0
end

-- Удар в этот миг: доля белой вспышки, прибавка к размеру, сдвиг дрожи −1…1 по двум осям
function J.punch(b)
	if b.hit <= 0 then
		return 0, 0, 0, 0
	end
	local left = b.hit / J.HIT_TIME
	local t = J.HIT_TIME - b.hit
	return left * left * math.min(1, b.power), 0.09 * b.power * left, math.sin(t * 75) * left * b.power, math.cos(t * 61) * 0.6 * left * b.power
end

-- Цвет по остатку: зелёный, салатовый, жёлтый, оранжевый, красный. { доля, r, g, b }
J.COLORS = {
	{ 0.25, 236, 52, 66 },
	{ 0.36, 255, 140, 52 },
	{ 0.45, 250, 204, 58 },
	{ 0.58, 166, 222, 74 },
	{ 0.7, 72, 214, 98 },
}
function J.color(ratio)
	local list = J.COLORS
	if ratio <= list[1][1] then
		return list[1][2], list[1][3], list[1][4]
	end
	for i = 2, #list do
		local a, b = list[i - 1], list[i]
		if ratio <= b[1] then
			local k = (ratio - a[1]) / (b[1] - a[1])
			return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k
		end
	end
	local last = list[#list]
	return last[2], last[3], last[4]
end

------------------------------------------------------------------
-- Цифры
------------------------------------------------------------------
J.LIFE, J.CRIT_LIFE = 0.95, 1.2
J.POP = 0.14 -- выскакивает
J.TEXT = 27 -- высота обычной цифры в пикселях, на телефоне ×0,85
J.CRIT = 1.35

-- Обычный удар героя: середина последних ударов. С ней сравниваем, велик ли этот:
-- с уровнем и новым оружием урон растёт, а обычный удар остаётся обычного размера.
function J.typical()
	return { list = {}, next = 1 }
end
function J.learn(t, amount)
	if amount > 0 then
		t.list[t.next] = amount
		t.next = t.next % 9 + 1
	end
end
function J.usual(t)
	if #t.list == 0 then
		return nil
	end
	local s = table.clone(t.list)
	table.sort(s)
	return s[#s // 2 + 1]
end
function J.size(amount, usual)
	if not usual or usual <= 0 or amount <= 0 then
		return 1
	end
	return math.clamp((amount / usual) ^ 0.55, 0.72, 1.7)
end

-- Куда лететь: сторона (в ширинах цифры) и лишний подъём (в высотах). Сначала бока под полоской здоровья цели,
-- потом бока шире и ряд над полоской.
local LANES = { { 1, 0 }, { -1, 0 }, { 1.1, -1 }, { -1.1, -1 }, { 2.9, 0 }, { -2.9, 0 }, { 3, 1 }, { -3, 1 }, { 0.1, 2 }, { 1.9, 2 }, { -1.9, 2 }, { 0.1, -2 }, { 0.1, 3 } }
J.LANES = LANES
J.ROW = 1.3 -- ряды с запасом: старая цифра успела подняться выше новой (J.DRIFT)
J.DRIFT = 0.25

-- x, y — точка над целью на экране, w, h — размер цифры, busy — занятые места { x, y, w, h } (середины): цифры и полоски,
-- side — 1 или −1: с какой стороны начать, чтобы удары чередовались. Возвращает сдвиг в пикселях.
-- sw, sh — размер экрана: у края цифра прижимается внутрь, вместе с запасом на крупный выскок и медленный подъём.
J.EDGE = 6
local function inside(at, half, far)
	return far < half * 2 and far / 2 or math.clamp(at, half, far - half)
end
function J.place(x, y, w, h, busy, side, sw, sh)
	local best, least = nil, math.huge
	local function try(dx, dy)
		if sw and sh then
			dx = inside(x + dx, w * 0.6 + J.EDGE, sw) - x
			dy = inside(y + dy, h * 0.75 + J.EDGE, sh) - y
		end
		local over = 0
		for _, o in ipairs(busy) do
			local ox = (w + o[3]) / 2 - math.abs(x + dx - o[1])
			local oy = (h + o[4]) / 2 + h * J.DRIFT - math.abs(y + dy - o[2])
			if ox > 0 and oy > 0 then
				over += ox * oy
			end
		end
		if over < least then
			best, least = { dx, dy }, over
		end
		return over <= 0
	end
	for _, lane in ipairs(LANES) do
		if try(lane[1] * side * (w * 0.5 + 16), -(lane[2] + 0.9) * h * J.ROW) then
			return best[1], best[2], true
		end
	end
	-- цель в углу или за краем: дорожки сжались в одно место, ставим столбиком от края внутрь
	if sw and sh then
		local down = y < sh / 2 and 1 or -1
		for row = 1, 6 do
			if try(0, math.clamp(y, 0, sh) - y + down * row * h * J.ROW) then
				return best[1], best[2], true
			end
		end
	end
	return best[1], best[2], false
end

-- Цифра в момент t: доля пути вбок и вверх, размер, прозрачность, дрожь −1…1, медленный подъём (в высотах цифры)
function J.number(t, life, crit)
	local k = math.clamp(t / life, 0, 1)
	local out = 1 - (1 - math.min(1, k / 0.45)) ^ 3 -- быстро отлетела, дальше почти висит
	local up = out + 0.16 * math.sin(math.min(1, k / 0.45) * math.pi) -- горка дуги
	local scale
	if t < J.POP then
		scale = 0.35 + 1.0 * (t / J.POP) -- проскакивает за свой размер
	else
		scale = 1 + 0.35 * math.exp(-(t - J.POP) * 14)
	end
	local fade = math.clamp((k - 0.62) / 0.38, 0, 1)
	local shake = 0
	if crit then
		shake = math.sin(t * 70) * math.max(0, 1 - t / (life * 0.6))
	end
	return out, up, scale, fade * fade, shake, J.DRIFT * math.max(0, k - 0.45) / 0.55
end

-- Кого убрать, когда запас полон: сначала чужую старую, потом свою старую.
-- list — живые { own, crit, t }, own — чья новая. nil — новую не показываем (чужая не вытесняет своих).
function J.evict(list, own)
	local best, score = nil, -math.huge
	for i, n in ipairs(list) do
		if own or not n.own then
			local s = n.t + (n.own and 0 or 100) - (n.crit and 0.5 or 0)
			if s > score then
				best, score = i, s
			end
		end
	end
	return best
end

return J
