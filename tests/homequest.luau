-- Начальный квест своего замка: шаги, доступ прежних игроков, вторая база, дорожка к цели.
-- Запуск: luau tests/homequest.luau
local Quest = require("../src/shared/HomeQuest")
local Schema = require("../src/shared/ProfileSchema")
local Economy = require("../src/shared/Economy")
local Rules = require("../src/shared/HomeBaseRules")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("НЕ ТАК: " .. text)
	end
end

-- новый игрок: замок закрыт, шаги по порядку
local d = Schema.defaults()
check(not Quest.isOpen(d, "Kingdom") and Quest.step(d, "Kingdom") == "talk" and not Quest.autoWorks(d, "Kingdom"), "у новичка замок закрыт")
check(not Quest.sign(d, "Kingdom"), "без разговора договор не подписать")
check(Quest.start(d, "Kingdom") and not Quest.start(d, "Kingdom"), "квест берётся один раз")
check(Quest.isOpen(d, "Kingdom") and Quest.unsigned(d, "Kingdom") and Quest.step(d, "Kingdom") == "sign", "после разговора замок открыт, впереди договор")
check(Quest.sign(d, "Kingdom") and Quest.step(d, "Kingdom") == "sawmill" and not Quest.finish(d, "Kingdom"), "после договора лесопилка")
check(not Quest.work(d, "Kingdom", "sawmill"), "без здания шаг не пройти")
Economy.startProducer(d, "Kingdom", "sawmill", 1000)
check(not Quest.work(d, "Kingdom", "quarry") and Quest.work(d, "Kingdom", "sawmill"), "лесопилка поставлена")
check(Quest.step(d, "Kingdom") == "quarry" and not Quest.finish(d, "Kingdom"), "потом рудник")
Economy.startProducer(d, "Kingdom", "quarry", 1000)
check(Quest.work(d, "Kingdom", "quarry") and not Quest.work(d, "Kingdom", "quarry"), "каменоломня поставлена")
check(Quest.step(d, "Kingdom") == "report" and not Quest.plotsOpen(d, "Kingdom"), "потом сдать работу, места ещё закрыты")
check(Quest.finish(d, "Kingdom") and Quest.plotsOpen(d, "Kingdom") and not Quest.finish(d, "Kingdom"), "квест кончается один раз")
check(Quest.step(d, "Kingdom") == nil and Quest.step(d, "Midnight") == "talk" and Quest.autoWorks(d, "Kingdom") and not Quest.autoWorks(d, "Midnight"), "у второй базы квест свой")
check(Quest.step(Schema.migrate(d), "Kingdom") == nil, "пройденный квест переживает перезаход")

-- награда за квест: ровно на первое здание и один раз
Economy.questReward(d, "Kingdom", 1000)
check(d.base.castles.Kingdom.coins == Economy.plotOffer(d, "Kingdom", { { id = "a" } }, "a").price, "наградных монет хватает на первое здание")
check(not Quest.start(d, "Kingdom") and not Quest.finish(d, "Kingdom"), "второй раз квест не взять и не сдать")
-- купили вторую базу: её квест появляется у гоблина, до него база закрыта
local order = { "Kingdom", "Midnight", "Temple", "Pirates" }
local function pending(data, want)
	return Quest.pending(data, order, function(race) return Economy.ownsBase(data, race) end, want)
end
check(pending(Schema.defaults()) == "Kingdom" and pending(d) == nil, "у новичка квест Королевства, после него ничего")
d.base.owned.Temple, d.base.owned.Pirates = true, true
check(pending(d) == "Temple" and pending(d, "Pirates") == "Pirates" and pending(d, "Midnight") == "Temple", "квест купленной базы у гоблина")
check(not Quest.isOpen(d, "Temple") and Quest.step(d, "Temple") == "talk" and Quest.start(d, "Pirates") and pending(d) == "Pirates", "начатый квест первым")
check(Quest.step(d, "Pirates") == "sign" and Quest.step(d, "Kingdom") == nil and Quest.plotsOpen(d, "Kingdom") and not Quest.plotsOpen(d, "Pirates"), "квесты баз не мешают друг другу")
-- профиль, где квест был один на все базы
local one = Schema.defaults()
one.base.quests, one.base.quest, one.base.open = nil, "done", false
one.base.owned = { Midnight = true, Temple = true }
one.base.race = "Midnight"
one.base.castles = { Kingdom = { coins = 5, sawmill = true, quarry = true } }
one = Schema.migrate(one)
check(Quest.step(one, "Kingdom") == nil and Quest.step(one, "Midnight") == nil and not Quest.isOpen(one, "Temple") and one.base.quest == nil, "перенос общего квеста")
local half = Schema.defaults()
half.base.quests, half.base.quest = nil, "signed"
check(Quest.step(Schema.migrate(half), "Kingdom") == "sawmill", "перенос квеста посередине")

-- сохранённый посреди квеста профиль остаётся на своём шаге и не открывается «как прежний»
local mid = Schema.defaults()
Quest.start(mid, "Kingdom")
mid = Schema.migrate(mid)
check(Quest.step(mid, "Kingdom") == "sign", "перезаход посреди квеста")
local fresh = Schema.migrate(Schema.defaults())
check(not Quest.isOpen(fresh, "Kingdom"), "новичок после перезахода всё ещё без замка")

-- прежние игроки: профиль без поля quest
local old = Schema.defaults()
old.base.quests, old.base.owned = nil, { Temple = true }
old = Schema.migrate(old)
check(Quest.isOpen(old, "Temple") and not Quest.isOpen(old, "Pirates") and Quest.isOpen(Schema.migrate(old), "Temple"), "базы прежнего игрока открыты, новые нет")
check(Quest.isOpen(old, "Kingdom") and not Quest.autoWorks(old, "Kingdom") and not Quest.plotsOpen(old, "Kingdom"), "прежний игрок входит, но квест впереди")
Economy.startProducer(old, "Kingdom", "sawmill", 1000)
Economy.startProducer(old, "Kingdom", "quarry", 1000)
old.base.castles.Kingdom.coins = 77
check(Quest.start(old, "Kingdom") and Quest.isOpen(old, "Kingdom") and Quest.step(old, "Kingdom") == "sign", "прежний игрок проходит квест с договора")
check(Quest.sign(old, "Kingdom") and Quest.step(old, "Kingdom") == "sawmill" and Quest.text(old, "Kingdom", "sawmill") == Quest.Steps.sawmill.again, "стоящая лесопилка шаг не пропускает")
check(Quest.work(old, "Kingdom", "sawmill") and Quest.step(old, "Kingdom") == "quarry" and Quest.work(old, "Kingdom", "quarry"), "и каменоломня тоже")
check(Quest.finish(old, "Kingdom") and old.base.castles.Kingdom.coins == 77, "накопленное осталось")

-- цель после квеста
do
	local plots = { { id = "a" }, { id = "b" } }
	local price = function(id) return id == "a" and 120 or 220 end
	local function goal(built, coins, stored)
		return Quest.goal(plots, built, { coins = coins, stored = stored, cap = 48, rate = 6 }, price)
	end
	local g = goal({}, 0, 0)
	check(g.kind == "wait" and g.plot.id == "a" and g.missing == 120 and g.hours == 8 and g.fill == 48 and g.left == 72 and g.done == 0 and g.all == 2, "копим на первое здание")
	check(goal({}, 100, 20).kind == "collect" and goal({}, 0, 24).kind == "collect" and goal({}, 100, 10).kind == "wait", "когда собирать доход")
	g = goal({}, 80, 10)
	check(g.kind == "wait" and g.hours == 5 and g.fill == nil, "хватит одного склада: обещан точный срок")
	g = goal({}, 72, 0)
	check(g.hours == 8 and g.fill == nil, "ровно полный склад")
	check(goal({}, 120, 48).kind == "build" and goal({ a = true }, 120, 0).plot.id == "b", "монет хватает, потом следующее")
	check(goal({ a = true, b = true }, 0, 0) == nil and goal({ a = true, b = true }, 0, 47) == nil, "всё построено")
	g = goal({ a = true, b = true }, 5, 48)
	check(g.kind == "collect" and g.full and g.plot == nil and g.stored == 48, "всё построено, склад полон")
	check(goal({}, 0, 48).full and not goal({}, 0, 24).full, "полный склад")
end
local bare = Schema.migrate({ version = 1 })
check(Quest.isOpen(bare, "Kingdom"), "очень старый профиль без базы тоже открыт")

-- пунктир: штрихов хватает на всю длину, они идут к цели и не чаще, чем надо
for _, length in ipairs({ 10, 199, 201, 700 }) do
	local step, first = Quest.dashes(length, 3.3)
	check(first > 0 and first <= step and first + (Quest.DASHES - 1) * step >= length - step, "пунктир на " .. length)
	check(select(2, Quest.dashes(length, 3.35)) < first or first < 0.4, "пунктир бежит к цели")
end

-- пеший путь: от причала к столу, у каждой локации, где он описан
for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
	local land = require("../src/shared/HomeWorlds/" .. race .. "Home")
	if type(land) == "table" and land.castle and land.arrive then
		Rules.withCastle(land)
		local from = { land.arrive.x, land.arrive.z }
		for _, goal in ipairs({ { 0, -2 }, { land.sawmill.x, land.sawmill.z }, { land.quarry.x, land.quarry.z }, { Quest.steward(land).x, Quest.steward(land).z } }) do
			local path = Quest.path(land, from, goal)
			for _, m in ipairs(Quest.marks(path, 4, 200)) do
				local y = Quest.floor(land, m[1], m[2])
				check(not land.water or y > land.water, string.format("%s: дорожка под водой в %.0f, %.0f", race, m[1], m[2]))
			end
			check(math.abs(Quest.length(Quest.path(land, from, goal)) - Quest.length(path)) < 1e-6, "длина дорожки")
			check(path[1] == from and path[#path] == goal and #path > 2, race .. ": путь от начала до цели")
			local len = 0
			for i = 2, #path do
				len += math.sqrt((path[i][1] - path[i - 1][1]) ^ 2 + (path[i][2] - path[i - 1][2]) ^ 2)
			end
			local straight = math.sqrt((goal[1] - from[1]) ^ 2 + (goal[2] - from[2]) ^ 2)
			check(len < 2.2 * straight, string.format("%s: крюк %.0f вместо %.0f", race, len, straight))
			from = goal
		end
		local r, h = Quest.tour(land)
		for a = 0, 350, 10 do
			local x, z = r * math.sin(math.rad(a)), r * math.cos(math.rad(a))
			check(math.max(h, (land.height(x, z) or 0) + 16) < h + 60, race .. ": облёт упирается в гору")
		end
		check(#Quest.marks(Quest.path(land, { land.arrive.x, land.arrive.z }, { 0, -2 }), 9, 9) == 9, race .. ": стрелки на земле")
	end
end

assert(failed == 0, failed .. " проверок не прошло")
print("homequest: все проверки прошли")
