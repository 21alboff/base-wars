-- ModuleScript "HomeQuest" -> ReplicatedStorage.Shared
-- Начальный квест своего замка: гоблин-управляющий у кассы в лобби -> пристань -> договор в башне -> ключи ->
-- лесопилка и рудник. Здесь только правила, без обращений к Roblox: их читают сервер (Server.HomeBase.Quest),
-- клиент (HomeQuestUI) и tests/homequest.luau. Состояние лежит в профиле: base.quest и base.open.

local HomeQuest = {}

-- Шаги по порядку: что написать игроку. target — куда ведут стрелка и дорожка
HomeQuest.Steps = {
	talk = { n = 1, title = "Свой замок", text = "Поговорите с гоблином-управляющим у кассы", target = "goblin" },
	sign = { n = 2, title = "Договор", text = "Подпишите договор в главной башне", target = "desk" },
	sawmill = { n = 3, title = "Лесопилка", text = "Ключи у вас. Поставьте лесопилку", target = "sawmill" },
	quarry = { n = 4, title = "Рудник", text = "Теперь поставьте рудник", target = "quarry" },
}
HomeQuest.COUNT = 4
HomeQuest.WORKS = { "sawmill", "quarry" }

-- Можно ли входить в свой замок
function HomeQuest.isOpen(data)
	return data.base.open == true or data.base.quest ~= ""
end

-- Текущий шаг в замке расы race или nil, если квест пройден
function HomeQuest.step(data, race)
	local q = data.base.quest
	if q == "done" then
		return nil
	elseif q == "sail" then
		return "sign"
	elseif q ~= "signed" then
		return "talk"
	end
	local c = data.base.castles[race]
	for _, id in ipairs(HomeQuest.WORKS) do
		if not (c and c[id]) then
			return id
		end
	end
	return nil
end

-- Договор ещё не подписан: строить рано
function HomeQuest.unsigned(data)
	return data.base.quest == "sail"
end

-- Лесопилка и рудник заводятся сами при входе: квест пройден (это вторая база) или игрок был до квеста
function HomeQuest.autoWorks(data)
	return data.base.quest == "done" or (data.base.quest == "" and data.base.open == true)
end

function HomeQuest.start(data)
	if data.base.quest ~= "" then
		return false
	end
	data.base.quest = "sail"
	return true
end

function HomeQuest.sign(data)
	if data.base.quest ~= "sail" then
		return false
	end
	data.base.quest = "signed"
	return true
end

-- Оба здания стоят: квест пройден. Возвращает true один раз.
function HomeQuest.finish(data, race)
	if data.base.quest ~= "signed" or HomeQuest.step(data, race) then
		return false
	end
	data.base.quest = "done"
	return true
end

------------------------------------------------------------------
-- Дорожка к цели по узлам локации
------------------------------------------------------------------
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

-- Точки вдоль ломаной через каждые step стадов, не больше max: { x, z, dx, dz } (dx, dz — направление)
function HomeQuest.marks(path, step, max)
	local out, rest = {}, step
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
