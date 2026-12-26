-- ModuleScript "PiratesHome" -> ReplicatedStorage.Shared.HomeWorlds
-- Локация своей базы расы Pirates: город на воде внутри огромной скалы (что здесь должно быть — docs/home-worlds.md).
-- Посреди пещеры замок игрока из матча (его ставит общая основа) на дощатом настиле, вокруг кольцо мостов, постройки
-- на сваях. Вход со сталактитами смотрит в -z, туда же садится солнце профиля LightProfiles/Pirates. Мост ведёт через
-- вход к причалу с галеоном, по сторонам от него зелёные берега: слева роща с лесопилкой, справа каменоломня.
-- Настилы на высоте 0, вода на -4. Углы ниже отсчитаны от входа (-z) к востоку (+x), в градусах.

local WATER, SEABED = -4, -20
local RING = 112 -- радиус вершин кольца мостов (двенадцатиугольник)
local RING_MID = RING * math.cos(math.rad(15)) -- до середины его стороны
local CASTLE_DECK = 84 -- от центра до грани шестиугольного настила замка
local CAVE = 182 -- радиус пещеры у воды
local FACE = -192 -- лицевая стена скалы
local MOUTH = { w = 58, top = 72 } -- половина ширины и высота входа

local function polar(angle, r)
	local a = math.rad(angle)
	return math.sin(a) * r, -math.cos(a) * r
end

-- Место у кольца мостов: середина стороны под углом angle, лицом к замку; d — глубина постройки
local function slot(angle, d)
	local x, z = polar(angle, RING_MID + 6 + d / 2)
	return x, z, (180 - angle + 180) % 360 - 180
end

local function plot(id, name, about, price, w, d, angle)
	local x, z, yaw = slot(angle, d)
	return { id = id, name = name, about = about, price = price, x = x, z = z, yaw = yaw, w = w, d = d }
end

-- от дешёвого к дорогому: цену и доход даёт порядок (Economy)
local PLOTS = {
	plot("market", "Рыбный рынок", "Навесы у причала: рыба, специи и вещи, о прошлом которых не спрашивают.", 200, 38, 28, 45),
	plot("tavern", "Харчевня «Весёлый кракен»", "Шумная харчевня, где спорят о картах сокровищ.", 300, 34, 32, -45),
	plot("lookout", "Дом картографа", "Дом с картами всех морей и подзорной трубой на балконе.", 400, 26, 26, -105),
	{ id = "battery", name = "Береговая батарея", about = "Пушки смотрят на вход в гавань.", price = 450, x = 112, z = -258, yaw = 0, w = 38, d = 30 },
	{ id = "lighthouse", name = "Маяк", about = "Огонь, по которому свои корабли находят дорогу домой.", price = 500, x = -100, z = -268, yaw = 180, w = 22, d = 22 },
	plot("shipyard", "Верфь", "Стапель, доски и запах смолы: здесь чинят корабли.", 600, 46, 32, 105),
	plot("treasury", "Сокровищница", "Хранилище добычи под семью замками.", 800, 40, 34, 165),
}

-- Работники и занятия у зданий: точки в осях площадки { x, z, поворот } (docs/home-worlds.md)
local WORK = {
	market = { who = "Рыбачка", look = "Pirate", at = { 5, -4.5, 0, 0.5 }, use = { 0, -13.5, 180 }, kind = "craft", action = "Поймать рыбу",
		title = "Клёв у причала", text = "Подсекайте, когда стрелка на зелёном", hit = "Есть рыбина!", miss = "Сорвалась" },
	tavern = { who = "Кок", look = "Pirate", at = { 9, -16, 0 }, use = { 2, -17.5, 180 }, kind = "repeat", action = "Спеть морскую песню",
		title = "Песня «Весёлого кракена»", text = "Запомните, кто что крикнул, и повторите", items = { "Эй!", "Йо-хо!", "Топ!", "Хлоп!" }, done = "Вся харчевня поёт с вами!" },
	lookout = { who = "Картограф", look = "Pirate", at = { 8, -13, 0 }, use = { 1, -14.5, 180 }, kind = "mix", action = "Сложить карту",
		title = "Обрывки карты", text = "Соедините два обрывка карты", items = { "Пальма", "Череп", "Волна", "Крест" }, results = { "Остров Лысого Боцмана. Там только пальма.", "Бухта Трёх Пальм, вода и кокосы.", "Под пальмой крест. Копать надо глубже!", "Рифы Черепа. Туда лучше не плавать.", "Череп и крест: клад, но его сторожат.", "Крест посреди моря. Клад утонул." } },
	battery = { who = "Канонир", look = "Pirate", at = { 9, 16, 180 }, use = { 0, 16.5, 0 }, kind = "shoot", action = "Выстрелить по бочке",
		title = "Береговая пушка", text = "Бочка плывёт. Бейте с упреждением!" },
	lighthouse = { who = "Смотритель маяка", look = "Pirate", at = { 8, -10, 0 }, use = { 0, -12.5, 180 }, kind = "view", action = "Подняться на маяк",
		title = "Вид с маяка", text = "Вся гавань под ногами, корабли как игрушки.", height = 56 },
	shipyard = { who = "Корабельный мастер", look = "Pirate", at = { 15, -15, 0 }, use = { 7, -17, 0 }, kind = "rest", action = "Полежать в тени верфи",
		title = "Обед на верфи", lines = { "Стучат молотки, пахнет смолой.", "Чайка стащила чей-то бутерброд.", "Корабль подождёт. Отдых важнее." } },
	treasury = { who = "Казначей", look = "Pirate", at = { 11, -15.5, 0 }, use = { 3, -17.5, 180 }, kind = "inspect", action = "Осмотреть трофеи",
		title = "Трофейное оружие", show = { 7, 4.4, -17 } },
}
for _, p in ipairs(PLOTS) do
	p.work = WORK[p.id]
end

-- Лесопилка в роще и каменоломня у скалы: площадки 28 на 24
local SAWMILL = { x = -140, z = -226, yaw = -90 }
local QUARRY = { x = 150, z = -214, yaw = 90 }

-- Жилые дома, все разные: модель, x, z, поворот
local HOUSES = {}
local HOMES = {} -- их двери: { door = { x, z }, node, house = номер дома }
for _, h in ipairs({ { "Forge", 75, 26 }, { "ShackA", 135, 22 }, { "Round", -165, 24 }, { "Wreck", -135, 28 }, { "Stilt", -75, 28 } }) do
	local x, z, yaw = slot(h[2], h[3])
	table.insert(HOUSES, { h[1], x, z, yaw, h[3] })
	local dx, dz = polar(h[2], RING_MID + 4)
	table.insert(HOMES, { door = { dx, dz }, node = 12 + (h[2] % 360) / 15, house = #HOUSES })
end
table.insert(HOUSES, { "ShackB", -166, -262, -140, 24 })

-- Узлы 1..10 — двор замка, их добавляет основа. 11 — передние ворота, 12..35 — кольцо мостов через 15 градусов от входа
local NODES, EDGES = { { 0, -76 } }, { { 1, 11 }, { 11, 12 } }
for i = 0, 23 do
	local x, z = polar(i * 15, i % 2 == 0 and RING or RING_MID)
	table.insert(NODES, { x, z })
	table.insert(EDGES, { 12 + i, 12 + (i + 1) % 24 })
end
local SHORE_EDGES = {}
for i, n in ipairs({
	{ 0, -130, 12 }, -- 36 площадь на настиле
	{ 0, -168, 36 }, -- 37 под сводом входа
	{ 0, -208, 37 }, -- 38 перекрёсток мостов
	{ 0, -276, 38 }, -- 39 причал
	{ 70, -208, 38 }, -- 40 восточный берег
	{ 126, -214, 40 }, -- 41 каменоломня
	{ 110, -238, 40 }, -- 42 батарея
	{ -70, -208, 38 }, -- 43 западный берег
	{ -116, -226, 43 }, -- 44 лесопилка
	{ -98, -250, 43 }, -- 45 маяк
	{ -138, -250, 45 }, -- 46 хижина лесоруба
}) do
	NODES[25 + i] = { n[1], n[2] }
	table.insert(EDGES, { n[3], 35 + i })
	if i > 5 then
		table.insert(SHORE_EDGES, { NODES[n[3] - 10], NODES[25 + i] })
	end
end
table.insert(HOMES, { door = { -151, -248 }, node = 46 })
table.insert(SHORE_EDGES, { NODES[36], { -151, -248 } })

-- Настилы на сваях: { x, z, поворот, ширина, глубина, вид }. Собирает их PiratesLand
local DECKS = {
	{ 0, -130, 0, 104, 32, "square" },
	{ 0, -214, 0, 12, 136, "pier" },
	{ 0, -290, 0, 36, 24, "head" },
	{ 0, -98, 0, 12, 32, "pier" },
	{ 34, -208, 90, 12, 56, "pier" },
	{ -34, -208, 90, 12, 56, "pier" },
}
for i = 0, 11 do
	local a = 15 + i * 30
	local x, z = polar(a, RING_MID)
	table.insert(DECKS, { x, z, 90 - a, 10, 59, "ring" })
end
for _, a in ipairs({ 60, 120, 180, -120, -60 }) do
	local x, z = polar(a, (CASTLE_DECK + RING) / 2)
	table.insert(DECKS, { x, z, 180 - a, 12, RING - CASTLE_DECK, "pier" })
end
local function platform(x, z, yaw, w, d)
	if x * x + z * z < 160 * 160 then
		table.insert(DECKS, { x, z, yaw, w + 7, d + 7, "platform" })
	end
end
for _, p in ipairs(PLOTS) do
	platform(p.x, p.z, p.yaw, p.w, p.d)
end
for _, h in ipairs(HOUSES) do
	platform(h[2], h[3], h[4], 30, h[5])
end
for _, d in ipairs(DECKS) do
	d.cos, d.sin = math.cos(math.rad(d[3])), math.sin(math.rad(d[3]))
end

local function onDeck(x, z)
	if math.abs(z) < CASTLE_DECK and math.abs(x) * 0.8660254 + math.abs(z) * 0.5 < CASTLE_DECK then
		return true
	end
	for _, d in ipairs(DECKS) do
		local dx, dz = x - d[1], z - d[2]
		if math.abs(dx * d.cos - dz * d.sin) <= d[4] / 2 + 0.1 and math.abs(dx * d.sin + dz * d.cos) <= d[5] / 2 + 0.1 then
			return true
		end
	end
	return false
end

local function smooth(v)
	v = math.clamp(v, 0, 1)
	return v * v * (3 - 2 * v)
end

------------------------------------------------------------------
-- Рельеф
------------------------------------------------------------------
local CAPES = { { -128, -215, 78 }, { 128, -215, 78 } } -- берега по сторонам от причала: середина и радиус

-- Расстояние до кромки берега, меньше нуля — вода
local function shore(x, z)
	local best = -math.huge
	for _, c in ipairs(CAPES) do
		best = math.max(best, c[3] - math.sqrt((x - c[1]) ^ 2 + (z - c[2]) ^ 2))
	end
	return best + math.noise(x * 0.035, z * 0.035, 3.7) * 9
end

local function pathDistance(x, z)
	local best = math.huge
	for _, p in ipairs(SHORE_EDGES) do
		local a, b = p[1], p[2]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local t = math.clamp(((x - a[1]) * dx + (z - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
		best = math.min(best, (x - a[1] - dx * t) ^ 2 + (z - a[2] - dz * t) ^ 2)
	end
	return math.sqrt(best)
end

-- Ровные места на берегу. { x, z, половина ширины по x, половина по z }
local FLAT = { { SAWMILL.x, SAWMILL.z, 12, 14 }, { QUARRY.x, QUARRY.z, 12, 14 }, { 112, -258, 19, 15 }, { -100, -268, 11, 11 }, { -166, -262, 14, 14 } }
local function flatDistance(x, z)
	local best = math.huge
	for _, f in ipairs(FLAT) do
		best = math.min(best, math.max(math.abs(x - f[1]) - f[3], math.abs(z - f[2]) - f[4], 0))
	end
	return best
end

-- Дно и берега
local function ground(x, z)
	local e = shore(x, z)
	if e <= 0 then
		return math.max(SEABED, WATER + e * 0.62)
	end
	local h = WATER * (1 - smooth(e / 8))
	local mound = smooth((flatDistance(x, z) - 2) / 10) * smooth((pathDistance(x, z) - 6) / 9) * smooth((e - 6) / 14)
	return h + mound * (3 + 6 * math.noise(x * 0.045, z * 0.045, 9.2))
end

-- Верх скалы: отвесные стены с расщелинами, лесистая макушка с пиком. Далеко внизу там, где скалы нет
local function crest(x, z)
	local r = math.sqrt(x * x + z * z)
	local cleft = math.abs(math.noise(x * 0.021, z * 0.021, 4.4)) -- у расщелин 0
	local d = math.min(228 + 26 * math.noise(x * 0.012, z * 0.012, 1.3) - 16 * (1 - math.min(cleft * 5, 1)) - r,
		z - FACE + math.noise(x * 0.04, 0.5, 8.1) * 9 + math.max(math.abs(x) - 110, 0) * 0.12)
	if d <= 0 then
		return -30 + d * 4
	end
	local t = math.clamp(d / 38, 0, 1)
	local top = 116 + 18 * (1 - math.min(r / 200, 1)) + 14 * math.noise(x * 0.016, z * 0.016, 5.5) + 9 * math.noise(x * 0.05, z * 0.05, 2.2)
	-- пик слева за входом и отрог справа: силуэт с моря не похож на стол
	top += 44 * math.exp(-((x + 92) ^ 2 + (z + 20) ^ 2) / 3600) + 24 * math.exp(-((x - 120) ^ 2 + (z + 70) ^ 2) / 1900)
	return -30 + (top + 30) * (1 - (1 - t) ^ 2.6)
end

-- Сталактиты: { x, z, длина, радиус у свода }. Мелкие и острые ставит моделями PiratesLand
local SPIKES = {}
do
	local seed = 7
	local function rnd(a, b)
		seed = (seed * 16807) % 2147483647
		return a + (b - a) * seed / 2147483647
	end
	-- бахрома над входом: у краёв длиннее, посередине не мешает мачтам и взгляду
	for i = -5, 5 do
		local x = i * 9.4 + rnd(-2, 2)
		table.insert(SPIKES, { x, FACE + rnd(12, 34), rnd(12, 18) + math.abs(i) * 2.2, rnd(6.5, 9) })
	end
	for _ = 1, 46 do
		local x, z = polar(rnd(0, 360), rnd(40, 160))
		local r = math.sqrt(x * x + z * z)
		-- над кольцом мостов пролетает камера облёта: там короче
		table.insert(SPIKES, { x, z, r < 122 and rnd(8, 16) or rnd(12, 24), rnd(7, 12) })
	end
end

local HOLE = { x = 40, z = 52, r = 25 } -- пролом в своде: через него падает свет
-- Низ свода. Под землёй там, где пещеры нет
local function vault(x, z)
	local r = math.sqrt(x * x + z * z)
	local n = math.noise(x * 0.03, z * 0.03, 6.6)
	local q = r / (CAVE + n * 14)
	local c = q < 1 and -22 + (134 + n * 10) * (1 - q ^ 2.8) ^ 0.5 or -22 - (q - 1) * CAVE * 4
	if z < -110 then
		local w = MOUTH.w + 7 * math.noise(z * 0.05, x > 0 and 4 or 9, 1.1)
		local k = math.abs(x) / w
		c = math.max(c, k < 1 and -22 + (MOUTH.top + 22 + 8 * n) * (1 - k ^ 2.6) ^ 0.5 or -22 - (k - 1) * w * 4)
	end
	if c > 0 then
		local drop = 0
		for _, s in ipairs(SPIKES) do
			local dx, dz = x - s[1], z - s[2]
			local d = dx * dx + dz * dz
			if d < s[4] * s[4] then
				drop = math.max(drop, s[3] * 0.7 * (1 - math.sqrt(d) / s[4]) ^ 1.2)
			end
		end
		c -= drop
	end
	local hx, hz = x - HOLE.x, z - HOLE.z
	local open = HOLE.r + 7 * math.noise(x * 0.06, z * 0.06, 3.3) - math.sqrt(hx * hx + hz * hz)
	return open > -4 and math.max(c, 95 + open * 9) or c
end

-- Столбик клеток считается один раз: клетки одного (x, z) спрашивают подряд
local col = {}
local function slope(f, x, z, h)
	local dx, dz = (f(x + 2, z) - h) / 2, (f(x, z + 2) - h) / 2
	return math.min(math.sqrt(1 + dx * dx + dz * dz), 7)
end
local function column(x, z)
	if col.x == x and col.z == z then
		return col
	end
	col.x, col.z = x, z
	col.top, col.roof, col.bed = crest(x, z), vault(x, z), ground(x, z)
	col.topK, col.roofK, col.bedK = slope(crest, x, z, col.top), slope(vault, x, z, col.roof), slope(ground, x, z, col.bed)
	col.path = shore(x, z) > -6 and pathDistance(x, z) or math.huge
	return col
end

local function skin(c, x, y, z, rock)
	if rock then
		if c.top - y < 7 and c.topK < 1.9 then
			return "LeafyGrass" -- джунгли на макушке
		end
		if y < WATER + 5 then
			return "Basalt" -- мокрая кромка у воды
		end
		return math.noise(x * 0.012, y * 0.11, z * 0.012) > 0.2 and "Limestone" or "Rock" -- пласты; Slate нельзя: сланец в Roblox зелёный
	end
	if c.bed < WATER + 3.2 then
		return "Sand"
	end
	if c.path < 5 then
		return "Ground"
	end
	return (c.bed > 1.2 or c.path > 8) and "LeafyGrass" or "Grass"
end

-- Клетка рельефа (y — её середина): скала с пещерой, берег, вода.
-- LIFT: Roblox рисует рельеф на полклетки выше записанного, поэтому берег пишется ниже (HomeBaseRules.LIFT), вода без поправки
local LIFT = 2.1
local function cell(x, y, z)
	local c = column(x, z)
	local wall = math.min((c.top - y) / c.topK, (y - c.roof) / c.roofK)
	if wall > -4 and wall < 14 then -- уступы и выбоины; у самой воды спокойнее
		local rough = 5 * math.noise(x * 0.055, y * 0.075, z * 0.055) + 2 * math.noise(x * 0.14, y * 0.2, z * 0.14)
		wall += rough * math.min(1 + wall / 4, 1) -- снаружи слабее, чтобы камни не висели в воздухе
	end
	if z < -150 and y > 48 and math.abs(x) < 60 then -- неровный карниз, на котором стоит череп над входом
		local over = math.max(math.abs(x) - 26, 0)
		local crag = 5 * math.noise(x * 0.09, y * 0.06, z * 0.09) + 3 * math.noise(x * 0.2, y * 0.12, 7.7)
		wall = math.max(wall, 11 + crag - math.sqrt(over * over + ((y - 73) * 0.8) ^ 2 + (z + 175) ^ 2))
	end
	local bed = (c.bed - LIFT - y) / c.bedK
	local rock = wall > bed
	local fill = math.clamp((rock and wall or bed) / 4 + 0.5, 0, 1)
	if y < WATER and fill < (rock and 0.6 or 0.475) then -- берег кончается там, где он по расчёту ниже воды
		return "Water", math.min((WATER - y) / 4 + 0.5, 1)
	elseif fill < 0.05 then
		return "Air", 0
	end
	return skin(c, x, y, z, rock), fill
end

local function height(x, z)
	return onDeck(x, z) and 0 or ground(x, z)
end

-- лампы: у вершин кольца снаружи, вдоль моста и на берегу
local LAMPS = {}
for i = 1, 11 do
	local x, z = polar(i * 30, RING + 3.4)
	table.insert(LAMPS, { x, z, 180 - i * 30 })
end
for i, z in ipairs({ -152, -176, -200, -224, -248, -270 }) do
	local side = i % 2 == 0 and 1 or -1
	table.insert(LAMPS, { side * 5.4, z, side * 90 })
end
for _, l in ipairs({ { -50, -118, -135 }, { 50, -118, 135 }, { -50, -144, -45 }, { 50, -144, 45 }, { 84, -202, 0 }, { -84, -204, 0 }, { 120, -228, 90 }, { -90, -246, 90 } }) do
	table.insert(LAMPS, l)
end

return {
	castle = true, -- посреди пещеры замок расы из матча
	radius = 340,
	reach = 320,
	bottom = -24,
	top = 184,
	water = WATER,
	sea = { side = 600, front = 1400, back = 400, bed = SEABED - 2.1 }, -- море вокруг: дальше соседняя база (шаг 1200)
	fall = -18,
	rock = "Rock",
	ground = ground,
	height = height,
	cell = cell,
	arrive = { x = 0, z = -291, yaw = 180, y = 0 },
	steward = { x = -11, z = -283, y = 0 },
	route = { { 0, -270 }, { 0, -130 }, { 0, -76 } },
	tour = { r = 104, h = 66 }, -- внутри пещеры: между замком и постройками, под сталактитами
	spawn = { x = 0, z = -134, yaw = 180 },
	exit = { x = -34, z = -130, yaw = 180 },
	trials = { x = 34, z = -130, yaw = 180 },
	sign = { x = 0, y = 78, z = 0 },
	banner = { x = 14, z = -124, yaw = 0 },
	border = { { -200, -170 }, { -212, -225 }, { -190, -275 }, { -130, -305 }, { -50, -318 }, { 50, -318 }, { 130, -305 }, { 190, -275 }, { 212, -225 }, { 200, -170 },
		{ 190, 60 }, { 120, 165 }, { 0, 200 }, { -120, 165 }, { -190, 60 } },
	borderTop = 180, -- скала над пещерой у края поднимается до 126
	nodes = NODES,
	edges = EDGES,
	homes = HOMES,
	guards = {
		{ x = -5, z = -150, yaw = 0, class = "Spear", rank = 2 },
		{ x = 5, z = -150, yaw = 0, class = "Spear", rank = 2 },
		{ x = -14, z = -299, yaw = 0, class = "Archer", rank = 1 },
	},
	plots = PLOTS,
	sawmill = SAWMILL,
	quarry = QUARRY,
	-- ниже поля только этой локации: их читают PiratesLand и PiratesLife
	shore = shore,
	capes = CAPES,
	pathDistance = pathDistance,
	flatDistance = flatDistance,
	vault = vault,
	crest = crest,
	polar = polar,
	decks = DECKS,
	castleDeck = CASTLE_DECK,
	cave = CAVE,
	face = FACE,
	mouth = MOUTH,
	hole = HOLE,
	waterfall = { x = 0, z = 163, top = 43 }, -- рисует PiratesLife, позади замка
	pier = { x = 0, z = -290 }, -- площадка на конце причала
	ship = { x = 32, z = -272, yaw = 0 }, -- носом в море
	houses = HOUSES,
	village = #HOUSES,
	lamps = LAMPS,
	fires = { { -36, -141 }, { 36, -141 }, { -88, -222 } },
}
