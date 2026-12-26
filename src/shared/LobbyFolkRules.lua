-- ModuleScript "LobbyFolkRules" -> ReplicatedStorage.Shared
-- Жители лобби: кто где стоит, куда ходит и чем занят. Без Roblox-объектов; координаты — от центра площади,
-- поворот 0 — лицом в -Z. Рисует клиент (LobbyFolk.client.lua), модели раздаёт сервер (Visuals/LobbyFolk).
-- Проверка: luau tests/lobbyfolk.luau
--
-- КАК ЗАМЕНИТЬ МОДЕЛЬ ЖИТЕЛЯ: добавьте её имя из HDAssets первым в список models нужной роли. Высоту берём из height,
-- кости ищем по именам Hips, Spine, Head, Right/LeftArm, Right/LeftForeArm, Right/LeftLeg; каких костей нет, те просто
-- не двигаются. Положение рук с предметом описывает Hold[имя модели]; нет записи — руки свободны.

local Rules = {}

-- Кто выходит на площадь. Порядок важен: Config.Graphics.LobbyLife.Folk — сколько первых ролей показывать.
Rules.Order = { "laundress", "innkeeper", "smith", "waterer", "cat", "ringer", "dog", "miller", "sailor" }
Rules.Cast = {
	laundress = { models = { "Folk_Laundress", "Worker_Market" }, height = 5.45, balcony = 1 },
	sailor = { models = { "Folk_Sailor", "Worker_Lighthouse" }, height = 5.48, balcony = -1 },
	innkeeper = { models = { "Folk_Innkeeper", "Worker_Tavern" }, height = 5.41 },
	smith = { models = { "Folk_Smith", "Worker_Forge" }, height = 5.35 },
	waterer = { models = { "Folk_Waterer", "Worker_Winery" }, height = 5.41, swing = 11 }, -- длинная юбка: шаг короче
	ringer = { models = { "Folk_Ringer", "Worker_Chapel" }, height = 5.48, swing = 11 },
	miller = { models = { "Folk_Miller", "Worker_Mill" }, height = 5.53, swing = 24 },
	cat = { models = { "Folk_Cat", "Pet_Cat" }, height = 2.03 },
	dog = { models = { "Folk_Dog", "Pet_Dog" }, height = 2.69, swing = 26 },
}
-- Габарит модели и его середина в её осях (подошва в нуле): так предмет в руке не сдвигает фигуру вбок.
-- Нет записи — модель вписывается по росту из Cast.
Rules.Shapes = {
	-- новые жители из Tripo; прежние Worker_* и Pet_* остаются запасными
	Folk_Laundress = { size = { 2.82, 5.449, 2.133 }, center = { -0.183, 2.724, -0.007 } },
	Folk_Sailor = { size = { 2.955, 5.481, 1.543 }, center = { -0.123, 2.739, 0.132 } },
	Folk_Innkeeper = { size = { 2.728, 5.396, 1.486 }, center = { 0, 2.712, 0.01 } },
	Folk_Smith = { size = { 3.19, 5.351, 2.118 }, center = { 0.026, 2.674, -0.344 } },
	Folk_Waterer = { size = { 2.137, 5.406, 1.761 }, center = { 0.036, 2.707, 0.003 } },
	Folk_Ringer = { size = { 3.385, 5.48, 1.848 }, center = { 0, 2.74, -0.005 } },
	Folk_Miller = { size = { 3.159, 5.537, 1.667 }, center = { -0.087, 2.762, -0.003 } },
	Folk_Cat = { size = { 1.672, 2.032, 1.5 }, center = { -0.202, 1.014, 0 } },
	Folk_Dog = { size = { 1.119, 2.692, 2.851 }, center = { 0.008, 1.344, -0.037 } },
	Worker_Market = { size = { 2.62, 5.449, 1.693 }, center = { -0.145, 2.731, -0.064 } },
	Worker_Lighthouse = { size = { 2.451, 5.482, 1.487 }, center = { -0.011, 2.745, -0.157 } },
	Worker_Tavern = { size = { 2.393, 5.406, 1.398 }, center = { -0.002, 2.708, -0.101 } },
	Worker_Forge = { size = { 2.48, 5.349, 1.724 }, center = { 0, 2.675, -0.263 } },
	Worker_Winery = { size = { 2.504, 5.405, 1.56 }, center = { 0.086, 2.709, 0.002 } },
	Worker_Chapel = { size = { 2.472, 5.479, 1.675 }, center = { 0.005, 2.746, -0.109 } },
	Worker_Mill = { size = { 2.401, 5.526, 1.438 }, center = { -0.011, 2.767, -0.079 } },
	Pet_Cat = { size = { 1.43, 2.03, 1.56 }, center = { 0.14, 1.005, -0.05 } },
	Pet_Dog = { size = { 1.22, 2.69, 3.24 }, center = { 0, 1.33, -0.25 } },
	-- бельё: начало в точке, где вещь держится на верёвке
	Prop_LaundrySheet = { size = { 3.66, 3.94, 0.36 }, center = { 0.01, -1.75, 0 } },
	Prop_LaundryShirt = { size = { 3.4, 2.92, 0.36 }, center = { 0, -1.24, 0 } },
	Prop_LaundryDress = { size = { 2.7, 3.67, 0.36 }, center = { 0, -1.615, 0 } },
	Prop_LaundryTrousers = { size = { 2.1, 3.32, 0.36 }, center = { 0, -1.44, 0 } },
}
-- Как модель держит свои предметы: градусы X Y Z плеча (Arm) и предплечья (ForeArm)
Rules.Hold = {
	Folk_Innkeeper = { LeftArm = { 12, 0, -8 }, LeftForeArm = { 80, 0, 0 } },
	Folk_Smith = { RightArm = { 12, 0, 8 }, RightForeArm = { 45, 0, 0 } },
	Folk_Ringer = { RightArm = { 25, 0, 10 }, RightForeArm = { 75, 0, 0 } },
	Folk_Miller = { LeftArm = { 60, 0, -20 }, LeftForeArm = { 110, 0, 20 } },
	Folk_Sailor = { LeftArm = { 28, 0, 6 }, LeftForeArm = { 12, 0, 10 } },
	Folk_Waterer = { RightArm = { 0, 0, 0 }, RightForeArm = { 0, 0, 0 } },
	Folk_Laundress = { LeftArm = { 10, 0, -6 }, LeftForeArm = { 70, 0, 20 } },
	Worker_Tavern = { LeftArm = { 12, 0, -8 }, LeftForeArm = { 80, 0, 0 } },
	Worker_Forge = { RightArm = { 12, 0, 8 }, RightForeArm = { 45, 0, 0 } },
	Worker_Chapel = { RightArm = { 25, 0, 10 }, RightForeArm = { 75, 0, 0 } },
	Worker_Mill = { LeftArm = { 60, 0, -20 }, LeftForeArm = { 110, 0, 20 } },
	Worker_Lighthouse = { LeftArm = { 28, 0, 6 }, LeftForeArm = { 12, 0, 10 } },
	Worker_Winery = { RightArm = { 0, 0, 0 }, RightForeArm = { 0, 0, 0 } },
	Worker_Market = { LeftArm = { 0, 0, 0 }, LeftForeArm = { 0, 0, 0 } },
}
-- Глоток чая: добавка к Hold левой руки в верхней точке (плечо, предплечье). У новой модели кружка идёт ко рту, у прежней вверх
Rules.Sip = { Folk_Innkeeper = { { 48, -30, 28 }, { 32, 0, 20 } }, Worker_Tavern = { { 30, 0, 0 }, { 32, 0, 0 } } }
-- Насколько кот поднимает лапу, когда умывается: у новой модели лапа короче и растёт из груди
Rules.Lick = { Folk_Cat = 70, Pet_Cat = 146 }

------------------------------------------------------------------
-- Места
------------------------------------------------------------------
-- Балконы на стене города между порталами. Оси балкона: начало на стене у низа кронштейнов, -Z к площади.
Rules.BALCONY = { deg = 42, y = 8.4, scale = 0.88, size = { 11, 10.95, 5.92 }, centerZ = -2.61, floor = 3.4, rope = { half = 5.1, y = 9.15, z = -5.2, sag = 0.28 } }
-- Чайный столик-бочка: за ним двое стоят и беседуют (алкоголя в игре нет: её видят дети)
Rules.TABLE = { x = 13, z = -41, r = 1.8 }
local TX, TZ = Rules.TABLE.x, Rules.TABLE.z
Rules.Stand = {
	innkeeper = { x = TX + 2.9, z = TZ + 0.9, face = { TX, TZ } },
	smith = { x = TX - 3.4, z = TZ - 0.8, face = { TX, TZ } },
	cat = { x = TX - 6.4, z = TZ + 2.6, face = { TX, TZ + 3 } },
}

local function deg(a, r)
	return math.cos(math.rad(a)) * r, math.sin(math.rad(a)) * r
end

-- Маршруты по кругу: { x, z, wait = секунд стоять, face = куда смотреть, act = занятие }
local along = {} -- звонарь ходит вдоль обрыва туда и обратно; место у 134 градусов — учебному порталу
for _, a in ipairs({ 150, 165, 180, 195, 210, 224, 210, 195, 180, 165 }) do
	local x, z = deg(a, 62)
	local fx, fz = deg(a, 90)
	table.insert(along, { x, z, wait = (a == 150 or a == 180 or a == 224) and 9 or nil, face = { fx, fz }, act = a == 180 and "ring" or "look" })
end
Rules.Routes = {
	waterer = { speed = 2.7, -- от чаши фонтана к оливе и обратно
		{ 1, 26, wait = 6, face = { 0, 0 }, act = "fill" },
		{ 6, 40 },
		{ 1, 53.6, wait = 6, face = { -2, 60 }, act = "pour" },
		{ -3, 40 },
	},
	miller = { speed = 3.6, -- несёт мешок гоблину в кассу, по дороге останавливается у бочки и у фонтана
		{ 51, -5, wait = 8, face = { 63, -3 }, act = "talk" },
		{ 40, -8 },
		{ 25, -30 },
		{ 18.6, -35, wait = 9, face = { TX, TZ }, act = "talk" },
		{ 3, -33 },
		{ -9.5, -25.5 },
		{ -18.6, -18, wait = 7, face = { 0, 0 }, act = "look" },
		{ -9.5, -25.5 },
		{ 3, -33 },
		{ 11, -34.5 }, -- в обход фонаря
		{ 25, -30 },
		{ 40, -8 },
	},
	ringer = along,
}
along.speed = 2.7

-- длины и времена отрезков считаем один раз
for _, route in pairs(Rules.Routes) do
	local t = 0
	for i, a in ipairs(route) do
		local b = route[i % #route + 1]
		a.t0 = t
		t += a.wait or 0
		a.go = t
		t += math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) / route.speed
	end
	route.time = t
end

-- Где идущий житель в момент time: x, z, поворот, идёт ли, занятие, секунд с начала остановки
function Rules.walk(who, time)
	local route = Rules.Routes[who]
	local t = time % route.time
	for i = #route, 1, -1 do
		local a = route[i]
		if t >= a.t0 then
			if t < a.go then
				return a[1], a[2], math.atan2(a[1] - a.face[1], a[2] - a.face[2]), false, a.act, t - a.t0
			end
			local b = route[i % #route + 1]
			local dx, dz = b[1] - a[1], b[2] - a[2]
			local k = (t - a.go) * route.speed / math.sqrt(dx * dx + dz * dz)
			return a[1] + dx * k, a[2] + dz * k, math.atan2(-dx, -dz), true, nil, 0
		end
	end
	return route[1][1], route[1][2], 0, false, nil, 0
end

function Rules.stand(who)
	local s = Rules.Stand[who]
	return s.x, s.z, math.atan2(s.x - s.face[1], s.z - s.face[2])
end

------------------------------------------------------------------
-- Стирка на балконе: развесила вещи по одной, отдыхает у перил, потом снимает. x — вдоль верёвки в студах мира
------------------------------------------------------------------
Rules.LAUNDRY_SCALE = 0.7
Rules.Laundry = { { "Prop_LaundrySheet", -2.95 }, { "Prop_LaundryShirt", -0.35 }, { "Prop_LaundryDress", 1.9 } }
Rules.REST_X = 3.6 -- свободное место у перил, где её видно целиком
Rules.STEP_Z = -2.95 -- где она стоит: у самых перил
local HANG, TAKE, REST, EMPTY = 7, 4.5, 34, 4 -- секунд на вещь, на снятие, на отдых и с пустой верёвкой
local MOVE = 1.6 -- переход к следующему месту
Rules.LAUNDRY_TIME = 3 * HANG + REST + 3 * TAKE + EMPTY

local function ease(k)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Возвращает: x хозяйки, идёт ли (-1, 0, 1), занятие ("hang", "take", "rest"), насколько поднята рука 0..1,
-- и таблицу: насколько висит каждая вещь (0 — в корзине, 1 — на верёвке)
function Rules.laundry(time)
	local t = time % Rules.LAUNDRY_TIME
	local n = #Rules.Laundry
	local shown = {}
	local function step(i, from, len, take)
		local to = Rules.Laundry[i][2] + 0.1
		local x = from + (to - from) * ease(t / MOVE)
		local moving = t < MOVE and (to > from and 1 or -1) or 0
		local k = ease((t - MOVE) / 1.3)
		local down = ease((t - len + 0.7) / 0.7)
		shown[i] = take and 1 - ease((t - MOVE - 1) / 1.2) or k
		return x, moving, take and "take" or "hang", k * (1 - down), shown
	end
	if t < n * HANG then
		local i = math.floor(t / HANG) + 1
		for j = 1, n do
			shown[j] = j < i and 1 or 0
		end
		t -= (i - 1) * HANG
		return step(i, i == 1 and Rules.REST_X or Rules.Laundry[i - 1][2] + 0.1, HANG, false)
	end
	t -= n * HANG
	local last = Rules.Laundry[n][2] + 0.1
	if t < REST then
		for j = 1, n do
			shown[j] = 1
		end
		return last + (Rules.REST_X - last) * ease(t / MOVE), t < MOVE and 1 or 0, "rest", 0, shown
	end
	t -= REST
	if t < n * TAKE then
		local i = n - math.floor(t / TAKE) -- снимает с ближнего края
		for j = 1, n do
			shown[j] = j <= i and 1 or 0
		end
		t -= (n - i) * TAKE
		return step(i, i == n and Rules.REST_X or Rules.Laundry[i + 1][2] + 0.1, TAKE, true)
	end
	t -= n * TAKE
	for j = 1, n do
		shown[j] = 0
	end
	local first = Rules.Laundry[1][2] + 0.1
	return first + (Rules.REST_X - first) * ease(t / EMPTY), t < EMPTY and 1 or 0, "rest", 0, shown
end

-- Высота верёвки над началом осей балкона в точке x (в студах мира)
function Rules.ropeY(x)
	local b = Rules.BALCONY
	local u = math.clamp(x / (b.scale * 2 * b.rope.half) + 0.5, 0, 1)
	return (b.rope.y - b.rope.sag * math.sin(math.pi * u)) * b.scale
end

return Rules
