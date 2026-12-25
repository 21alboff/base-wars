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
check("потом показано и оно", q.step(3.1, 5).text == FOE)
check("одно висит весь срок", q.step(8, 5).text == FOE and q.step(8.2, 5) == nil)
q.push(GATE, nil, 20)
check("повтор того же текста показан снова", q.step(20, 5).text == GATE)

q = News.new()
q.push(FOE, nil, 0)
q.step(0, 5)
q.push(ARMY, nil, 0.1)
q.push(GATE, nil, 0.2)
check("важное ждёт недолго", q.step(1, 5).text == FOE and q.step(1.6, 5).text == GATE)
check("затем остальное", q.step(4.7, 5).text == ARMY)

q = News.new()
q.push("Армия получила 3 уровень: А.", nil, 0)
q.step(0, 5)
q.push("Армия врага: 2 уровень.", nil, 0.5)
q.push("Армия врага: 3 уровень.", nil, 1)
q.push("Армия получила 5 уровень: Б.", nil, 1)
s, fresh = q.step(1, 5)
check("свежий уровень заменяет показанный", s.text == "Армия получила 5 уровень: Б." and fresh and not select(2, q.step(1.1, 5)))
check("и ждущий", q.step(4.1, 5).text == "Армия врага: 3 уровень." and q.step(9.2, 5) == nil)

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
print("очередь сообщений: " .. n .. " проверок, ошибок 0")
