-- Очередь сообщений боя без Studio: luau tests/newsqueue.luau
local News = require("../src/client/NewsQueue")
local n = 0
local function check(name, ok)
	n += 1
	assert(ok, name)
end
local GATE, ARMY, FOE = "Внешние башни врага пали. У него открылся Рог последнего рубежа.", "Армия получила 3 уровень: Копейщик. Прочность: теперь 2.", "Армия врага: 3 уровень. Прочность: теперь 2."
check("важность по словам", News.rankOf(GATE) == 3 and News.rankOf(ARMY) == 2 and News.rankOf(FOE) == 1)

check("важность новостей о линиях", News.rankOf("Верх: ваши ворота открыты! Защищайте Цитадель.") == 3
	and News.rankOf("Верх: ворота врага открыты. Армия идёт к Цитадели.") == 3 and News.rankOf("Верх: ваша башня пала, осталось 3.") == 2)

local q = News.new()
q.push(GATE, nil, 0)
local s, fresh = q.step(0, 5)
check("показано сразу", s.text == GATE and fresh)
q.push(FOE, nil, 0.1)
check("новое не вытесняет важное", q.step(0.2, 5).text == GATE and q.step(2.9, 5).text == GATE)
check("потом показано и оно", q.step(4.6, 5).text == FOE)
check("одно висит весь срок", q.step(9.5, 5).text == FOE and q.step(9.7, 5) == nil)
q.push(GATE, nil, 20)
check("повтор того же текста показан снова", q.step(20, 5).text == GATE)

q = News.new()
q.push(FOE, nil, 0)
q.step(0, 5)
q.push(ARMY, nil, 0.1)
q.push(GATE, nil, 0.2)
check("важное ждёт недолго", q.step(1, 5).text == FOE and q.step(1.6, 5).text == GATE)
check("затем остальное", q.step(6.2, 5).text == ARMY)

q = News.new()
q.push("Армия получила 3 уровень: А.", nil, 0)
q.step(0, 5)
q.push("Армия врага: 2 уровень.", nil, 0.5)
q.push("Армия врага: 3 уровень.", nil, 1)
q.push("Армия получила 5 уровень: Б.", nil, 1)
s, fresh = q.step(1, 5)
check("свежий уровень заменяет показанный", s.text == "Армия получила 5 уровень: Б." and fresh and not select(2, q.step(1.1, 5)))
check("и ждущий", q.step(4.3, 5).text == "Армия врага: 3 уровень." and q.step(9.4, 5) == nil)

q = News.new()
q.push("показано", 3, 0)
q.step(0, 5)
for i = 1, 5 do
	q.push("мелочь " .. i, 1, 0)
end
q.push(GATE, nil, 0)
q.push(GATE, nil, 0)
local seen, last = {}, nil
for i = 0, 300 do
	local at, changed = q.step(i / 10, 5)
	if at and changed then
		table.insert(seen, at.text)
	end
	last = at
end
check("не больше трёх ждут, важное первым, без двойников", table.concat(seen, "|") == GATE .. "|мелочь 4|мелочь 5")
check("очередь кончилась", last == nil)
q.push("старое", 1, 100)
check("залежавшееся не показываем", q.step(113, 5) == nil)
q.push("а", 1, 200)
q.clear()
check("очистка", q.step(200, 5) == nil)

-- успеть прочесть (отчёт dot 469)
local LEFT = "Соперник вышел из матча. За его базу доигрывает бот."
q = News.new()
q.push(LEFT, nil, 0)
q.step(0, 5)
q.push(ARMY, nil, 0.1)
check("длинное держится по длине", q.step(4.1, 5).text == LEFT and q.step(4.3, 5).text == ARMY)
local TOWER = "Верх: ваша башня пала, осталось 3."
q = News.new()
q.push(TOWER, nil, 0)
q.step(0, 5)
q.push(GATE, nil, 0.1)
check("важное не короче трёх секунд", q.step(2.9, 5).text == TOWER and q.step(3.1, 5).text == GATE)
-- шесть событий за 5 секунд: три главных показаны, каждое не меньше трёх секунд
q = News.new()
local events = { { 0, FOE }, { 1, "Верх: ваша башня пала, осталось 3." }, { 2, GATE }, { 3, LEFT }, { 4, "Верх: ваши ворота открыты! Защищайте Цитадель." }, { 5, "Низ: ворота врага открыты. Армия идёт к Цитадели." } }
local at, shownFor = nil, {}
for i = 0, 400 do
	local now = i / 10
	while events[1] and events[1][1] <= now do
		q.push(table.remove(events, 1)[2], nil, now)
	end
	at = q.step(now, 5)
	if at then
		shownFor[at.text] = (shownFor[at.text] or 0) + 0.1
	end
end
for _, text in ipairs({ GATE, "Верх: ваши ворота открыты! Защищайте Цитадель.", "Низ: ворота врага открыты. Армия идёт к Цитадели." }) do
	check("важное не потеряно в толпе: " .. text, (shownFor[text] or 0) >= 2.9)
end
-- ворота, уровни и уход соперника разом: уход не выпадает (отчёт dot 478)
q = News.new()
q.push(LEFT, nil, 0)
for _, text in ipairs({ "Верх: ваша башня пала, осталось 3.", ARMY, "Низ: ваша башня пала, осталось 2.", GATE }) do
	q.push(text, nil, 0)
end
local left = false
for i = 0, 200 do
	at = q.step(i / 10, 5)
	left = left or at ~= nil and at.text == LEFT
end
check("уход соперника не потерян", left)
print("очередь сообщений: " .. n .. " проверок, ошибок 0")
