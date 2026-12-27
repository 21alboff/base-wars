-- ModuleScript "HomeQuest" -> ReplicatedStorage.Shared
-- Начальный квест своего замка: гоблин-управляющий у кассы в лобби -> пристань -> договор в башне -> ключи ->
-- лесопилка и рудник -> сдать работу управляющему на пристани. Здесь только правила, без обращений к Roblox: их читают сервер (Server.HomeBase.Quest),
-- клиент (HomeQuestUI) и tests/homequest.luau. У каждой базы квест свой, состояние лежит в профиле: base.quests[раса].

local HomeQuest = {}

-- Шаги по порядку: что написать игроку. target — куда ведут стрелка и пунктир
HomeQuest.Steps = {
	talk = { n = 1, title = "Свой замок", text = "Поговорите с гоблином-управляющим у кассы", target = "goblin" },
	sign = { n = 2, title = "Договор", text = "Подпишите договор в главной башне", target = "desk", mark = "Договор" },
	sawmill = { n = 3, title = "Лесопилка", text = "Ключи у вас. Поставьте лесопилку", again = "Лесопилка уже стоит, соберите с неё монеты", target = "sawmill", mark = "Лесопилка" },
	quarry = { n = 4, title = "Каменоломня", text = "Теперь поставьте каменоломню", again = "Каменоломня уже стоит, соберите с неё монеты", target = "quarry", mark = "Каменоломня" },
	report = { n = 5, title = "Всё готово", text = "Сдайте работу управляющему на пристани", target = "report", mark = "Управляющий" },
}
HomeQuest.COUNT = 5
HomeQuest.WORKS = { "sawmill", "quarry" }

-- Состояние квеста базы race: "" (ещё у гоблина) | "free" | "sail" | "signed" | "sawmill" | "quarry" | "done"
function HomeQuest.state(data, race)
	return data.base.quests[race] or ""
end

-- Квест не взят. "free" — базой владели до появления квестов: войти можно, квест начнётся сам на пристани
local function fresh(data, race)
	local q = HomeQuest.state(data, race)
	return q == "" or q == "free"
end

-- Можно ли входить на базу race: купленная открывается, когда взят её квест у гоблина на площади
function HomeQuest.isOpen(data, race)
	return HomeQuest.state(data, race) ~= ""
end

-- База, чей квест предлагает гоблин в лобби: начатый, потом новой базы, потом прежних. want — на какую игрок хотел войти.
-- order — порядок рас, owns(race) — открыта ли база. nil, если все квесты сданы.
function HomeQuest.pending(data, order, owns, want)
	local best, bestRank = nil, nil
	for _, race in ipairs(order) do
		local q = HomeQuest.state(data, race)
		if q ~= "done" and owns(race) then
			local rank = race == want and 0 or q == "" and 2 or q == "free" and 3 or 1
			if not bestRank or rank < bestRank then
				best, bestRank = race, rank
			end
		end
	end
	return best
end

-- Текущий шаг на базе расы race или nil, если её квест сдан
function HomeQuest.step(data, race)
	local q = HomeQuest.state(data, race)
	if q == "done" then
		return nil
	elseif q == "sail" then
		return "sign"
	elseif q ~= "signed" and not table.find(HomeQuest.WORKS, q) then
		return "talk"
	end
	-- Шаг пройден, когда здание поставлено по заданию (HomeQuest.work): у прежних игроков лесопилка могла стоять и до
	-- договора, шаг всё равно остаётся.
	local passed = table.find(HomeQuest.WORKS, q) or 0
	local c = data.base.castles[race]
	for i, id in ipairs(HomeQuest.WORKS) do
		if i > passed or not (c and c[id]) then
			return id
		end
	end
	return "report"
end

-- Что написать на шаге. У здания, которое уже стоит, шаг другой: собрать с него монеты
function HomeQuest.text(data, race, step)
	local s, c = HomeQuest.Steps[step], data.base.castles[race]
	return s.again and c and c[step] and s.again or s.text
end

-- Здание id поставлено или с него собрали монеты: шаг пройден. true, если это был текущий шаг
function HomeQuest.work(data, race, id)
	local at, passed = table.find(HomeQuest.WORKS, id), table.find(HomeQuest.WORKS, HomeQuest.state(data, race)) or 0
	local c = data.base.castles[race]
	if (HomeQuest.state(data, race) ~= "signed" and passed == 0) or at ~= passed + 1 or not (c and c[id]) then
		return false
	end
	data.base.quests[race] = id
	return true
end

-- Следующая цель после квеста: первое непостроенное здание, оно же самое дешёвое. full — склад полон, доход больше не
-- копится. Когда построено всё, цели нет (nil), пока склад не полон: тогда "collect" без plot и price.
-- castle — ответ Economy.castle, priceOf(id) — цена. kind: "build" — монет хватает, "collect" — пора собрать доход,
-- "wait" — копим; hours — через сколько часов хватит вместе с тем, что лежит в зданиях. Склад не бесконечный: если
-- и полного склада мало, то fill — сколько монет он отдаст, hours — когда наполнится, left — сколько ещё не хватит потом
function HomeQuest.goal(plots, built, castle, priceOf)
	local plot, done = nil, 0
	for _, p in ipairs(plots) do
		if built[p.id] then
			done += 1
		else
			plot = plot or p
		end
	end
	local full = castle.cap > 0 and castle.stored >= castle.cap
	if not plot then
		return full and { kind = "collect", full = true, coins = castle.coins, stored = castle.stored, done = done, all = #plots } or nil
	end
	local price = priceOf(plot.id)
	local g = { plot = plot, price = price, full = full, coins = castle.coins, stored = castle.stored, rate = castle.rate, done = done, all = #plots,
		missing = math.max(0, price - castle.coins), hours = 0 }
	if g.missing == 0 then
		g.kind = "build"
	elseif castle.stored > 0 and (castle.stored >= g.missing or castle.stored >= castle.cap / 2) then
		g.kind = "collect"
	else
		g.kind = "wait"
		local want = g.missing
		if castle.cap > 0 and castle.cap < g.missing then
			want = castle.cap
			g.fill, g.left = castle.cap, g.missing - castle.cap
		end
		g.hours = castle.rate > 0 and math.ceil((want - castle.stored) / castle.rate) or 0
	end
	return g
end

-- Договор ещё не подписан: лесопилку и рудник ставить рано
function HomeQuest.unsigned(data, race)
	return HomeQuest.state(data, race) == "sail"
end

-- Квест сдан: если лесопилки или рудника почему-то нет, они заводятся сами при входе
function HomeQuest.autoWorks(data, race)
	return HomeQuest.state(data, race) == "done"
end

function HomeQuest.start(data, race)
	if not fresh(data, race) then
		return false
	end
	data.base.quests[race] = "sail"
	return true
end

function HomeQuest.sign(data, race)
	if not HomeQuest.unsigned(data, race) then
		return false
	end
	data.base.quests[race] = "signed"
	return true
end

-- Места под здания открываются, когда квест сдан. Прежние игроки проходят его тоже: он начинается сам на пристани
-- (Server.HomeBase.Quest.prepare), купленные раньше здания и монеты остаются.
function HomeQuest.plotsOpen(data, race)
	return HomeQuest.state(data, race) == "done"
end

-- Работу сдают управляющему, когда оба здания стоят. Возвращает true один раз на каждой базе.
function HomeQuest.finish(data, race)
	if HomeQuest.step(data, race) ~= "report" then
		return false
	end
	data.base.quests[race] = "done"
	return true
end

------------------------------------------------------------------
-- Пунктир от героя к цели (рисует клиент). Штрихи считаются от цели и бегут к ней, поэтому не ползут за героем.
-- Возвращает шаг и расстояние от цели до ближайшего штриха. Далеко шаг удваивается: DASHES штрихов хватает на всю длину.
HomeQuest.DASHES = 40
function HomeQuest.dashes(length, time)
	local step = 6.5
	while length > step * HomeQuest.DASHES do
		step *= 2
	end
	return step, step - time * 7 % step
end

-- Блеск полоски от 0 до 1: мягкая волна бежит от героя к цели, раз в две секунды. ahead — сколько от героя до полоски
function HomeQuest.shine(ahead, time)
	return 0.5 + 0.5 * math.sin(math.pi * time - ahead * 0.09)
end

-- Пеший путь к цели по узлам локации: по нему проверки смотрят, что до цели можно дойти (homequest, home@Раса-quest)
------------------------------------------------------------------
-- Высота, по которой ходят: настил причала или моста (land.floor), иначе земля
function HomeQuest.floor(land, x, z)
	return land.floor and land.floor(x, z) or land.height(x, z)
end

-- Где стоит управляющий у себя на острове: { x, z, yaw, y? }
function HomeQuest.steward(land)
	-- Впереди и сбоку от точки прихода, лицом к ней. Не рядом и не позади: гоблин ростом 9,5 стада, а камера стоит
	-- в 12 стадах за спиной игрока, и он закрывал бы полэкрана (tests/homeworlds.luau проверяет место)
	local a = land.arrive or land.spawn
	local t = math.rad(a.yaw or 0)
	local s = land.steward or { x = a.x + 10 * math.cos(t) - 8 * math.sin(t), z = a.z - 10 * math.sin(t) - 8 * math.cos(t), y = a.y }
	return { x = s.x, z = s.z, y = s.y, yaw = s.yaw or math.deg(math.atan2(s.x - a.x, s.z - a.z)) }
end

-- Облёт острова после квеста: радиус, высота и секунды. Раса может задать своё полем tour = { r, h }
HomeQuest.TOUR_SECONDS = 16
function HomeQuest.tour(land)
	if land.tour then
		return land.tour.r, land.tour.h
	end
	local far = 100
	for _, p in ipairs(land.plots) do
		far = math.max(far, math.sqrt(p.x * p.x + p.z * p.z))
	end
	return far + 45, 0.6 * far
end

-- land — описание локации (nodes, edges, route), from и to — { x, z }. Возвращает список точек от from до to.
-- Узлы те же, по которым ходят жители, плюс путь первого прихода land.route: он кончается у передних ворот.
function HomeQuest.path(land, from, to)
	local points, links = {}, {}
	local function link(a, b)
		local d = math.sqrt((points[a][1] - points[b][1]) ^ 2 + (points[a][2] - points[b][2]) ^ 2)
		links[a][b], links[b][a] = d, d
	end
	for i, n in ipairs(land.nodes) do
		points[i], links[i] = n, {}
	end
	for _, e in ipairs(land.edges) do
		link(e[1], e[2])
	end
	local function nearest(p, last)
		local best, bestD
		for i = 1, last or #points do
			local d = (points[i][1] - p[1]) ^ 2 + (points[i][2] - p[2]) ^ 2
			if not bestD or d < bestD then
				best, bestD = i, d
			end
		end
		return best
	end
	local own = #points
	if own == 0 then
		return { from, to }
	end
	-- боковые ворота замка: дворовые узлы 2 и 3, снаружи ближайший узел локации (они с 11)
	if land.castle and own > 10 then
		for _, side in ipairs({ { 2, -57 }, { 3, 57 } }) do
			local gate = { side[2], -33 }
			local best, bestD
			for i = 11, own do
				local d = (points[i][1] - gate[1]) ^ 2 + (points[i][2] - gate[2]) ^ 2
				if not bestD or d < bestD then
					best, bestD = i, d
				end
			end
			local k = #points + 1
			points[k], links[k] = gate, {}
			link(side[1], k)
			link(k, best)
		end
	end
	local gates = #points
	for i, p in ipairs(land.route or {}) do
		local k = #points + 1
		points[k], links[k] = p, {}
		if i > 1 then
			link(k - 1, k)
		end
		-- путь прихода проходит через узел жителей: сюда можно свернуть и с их дорожек
		local n = nearest(p, own)
		if (points[n][1] - p[1]) ^ 2 + (points[n][2] - p[2]) ^ 2 < 36 then
			link(k, n)
		end
	end
	if #points > gates then
		link(#points, nearest(points[#points], own))
	end
	-- Дейкстра: узлов несколько десятков
	local start, goal = nearest(from), nearest(to)
	local dist, back, done = { [start] = 0 }, {}, {}
	while true do
		local at
		for i, d in pairs(dist) do
			if not done[i] and (not at or d < dist[at]) then
				at = i
			end
		end
		if not at or at == goal then
			break
		end
		done[at] = true
		for i, d in pairs(links[at]) do
			if not dist[i] or dist[at] + d < dist[i] then
				dist[i], back[i] = dist[at] + d, at
			end
		end
	end
	if not dist[goal] then
		return { from, to }
	end
	local out = { to }
	local at = goal
	while at do
		table.insert(out, 1, points[at])
		at = back[at]
	end
	-- не возвращаемся к ближнему узлу, если следующий уже ближе по ходу
	local function toward(a, b, c)
		return (b[1] - a[1]) * (c[1] - b[1]) + (b[2] - a[2]) * (c[2] - b[2])
	end
	if #out > 2 and toward(from, out[1], out[2]) < 0 then
		table.remove(out, 1)
	end
	if #out > 2 and toward(out[#out - 2], out[#out - 1], to) < 0 then
		table.remove(out, #out - 1)
	end
	table.insert(out, 1, from)
	return out
end

function HomeQuest.length(path)
	local sum = 0
	for i = 1, #path - 1 do
		sum += math.sqrt((path[i + 1][1] - path[i][1]) ^ 2 + (path[i + 1][2] - path[i][2]) ^ 2)
	end
	return sum
end

-- Точки вдоль ломаной через каждые step стадов, не больше max: { x, z, dx, dz } (dx, dz — направление).
-- first — расстояние до первой точки, без него step
function HomeQuest.marks(path, step, max, first)
	local out, rest = {}, first or step
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local len = math.sqrt(dx * dx + dz * dz)
		while len > 0 and rest <= len do
			table.insert(out, { a[1] + dx * rest / len, a[2] + dz * rest / len, dx / len, dz / len })
			if #out >= max then
				return out
			end
			rest += step
		end
		rest -= len
	end
	return out
end

return HomeQuest
