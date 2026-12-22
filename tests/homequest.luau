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
check(not Quest.isOpen(d) and Quest.step(d, "Kingdom") == "talk" and not Quest.autoWorks(d), "у новичка замок закрыт")
check(not Quest.sign(d), "без разговора договор не подписать")
check(Quest.start(d) and not Quest.start(d), "квест берётся один раз")
check(Quest.isOpen(d) and Quest.unsigned(d) and Quest.step(d, "Kingdom") == "sign", "после разговора замок открыт, впереди договор")
check(Quest.sign(d) and Quest.step(d, "Kingdom") == "sawmill" and not Quest.finish(d, "Kingdom"), "после договора лесопилка")
check(not Quest.work(d, "Kingdom", "sawmill"), "без здания шаг не пройти")
Economy.startProducer(d, "Kingdom", "sawmill", 1000)
check(not Quest.work(d, "Kingdom", "quarry") and Quest.work(d, "Kingdom", "sawmill"), "лесопилка поставлена")
check(Quest.step(d, "Kingdom") == "quarry" and not Quest.finish(d, "Kingdom"), "потом рудник")
Economy.startProducer(d, "Kingdom", "quarry", 1000)
check(Quest.work(d, "Kingdom", "quarry") and not Quest.work(d, "Kingdom", "quarry"), "каменоломня поставлена")
check(Quest.step(d, "Midnight") == "sawmill", "замок сменили посреди квеста: в новом зданий ещё нет")
check(Quest.step(d, "Kingdom") == "report" and not Quest.plotsOpen(d), "потом сдать работу, места ещё закрыты")
check(Quest.finish(d, "Kingdom") and Quest.plotsOpen(d) and not Quest.finish(d, "Kingdom"), "квест кончается один раз")
check(Quest.step(d, "Kingdom") == nil and Quest.step(d, "Midnight") == nil and Quest.autoWorks(d), "во второй базе квеста нет")
check(Quest.step(Schema.migrate(d), "Kingdom") == nil, "пройденный квест переживает перезаход")

-- награда за квест: ровно на первое здание и один раз
Economy.questReward(d, "Kingdom", 1000)
check(d.base.castles.Kingdom.coins == Economy.plotOffer(d, "Kingdom", { { id = "a" } }, "a").price, "наградных монет хватает на первое здание")
check(not Quest.start(d) and not Quest.finish(d, "Midnight"), "второй раз квест не взять и не сдать")

-- сохранённый посреди квеста профиль остаётся на своём шаге и не открывается «как прежний»
local mid = Schema.defaults()
Quest.start(mid)
mid = Schema.migrate(mid)
check(mid.base.open == false and Quest.step(mid, "Kingdom") == "sign", "перезаход посреди квеста")
local fresh = Schema.migrate(Schema.defaults())
check(not Quest.isOpen(fresh), "новичок после перезахода всё ещё без замка")

-- прежние игроки: профиль без поля quest
local old = Schema.defaults()
old.base.quest, old.base.open = nil, nil
old = Schema.migrate(old)
check(Quest.isOpen(old) and not Quest.autoWorks(old) and not Quest.plotsOpen(old), "прежний игрок входит, но квест впереди")
Economy.startProducer(old, "Kingdom", "sawmill", 1000)
Economy.startProducer(old, "Kingdom", "quarry", 1000)
old.base.castles.Kingdom.coins = 77
check(Quest.start(old) and Quest.isOpen(old) and Quest.step(old, "Kingdom") == "sign", "прежний игрок проходит квест с договора")
check(Quest.sign(old) and Quest.step(old, "Kingdom") == "sawmill" and Quest.text(old, "Kingdom", "sawmill") == Quest.Steps.sawmill.again, "стоящая лесопилка шаг не пропускает")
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
	check(g.kind == "wait" and g.plot.id == "a" and g.missing == 120 and g.hours == 20 and g.done == 0 and g.all == 2, "копим на первое здание")
	check(goal({}, 100, 20).kind == "collect" and goal({}, 0, 24).kind == "collect" and goal({}, 100, 10).kind == "wait", "когда собирать доход")
	check(goal({}, 120, 48).kind == "build" and goal({ a = true }, 120, 0).plot.id == "b", "монет хватает, потом следующее")
	check(goal({ a = true, b = true }, 0, 0) == nil, "всё построено")
end
local bare = Schema.migrate({ version = 1 })
check(Quest.isOpen(bare), "очень старый профиль без базы тоже открыт")

-- дорожка: от причала к столу, у каждой локации, где он описан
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
