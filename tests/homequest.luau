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
Economy.startProducer(d, "Kingdom", "sawmill", 1000)
check(Quest.step(d, "Kingdom") == "quarry" and not Quest.finish(d, "Kingdom"), "потом рудник")
Economy.startProducer(d, "Kingdom", "quarry", 1000)
check(Quest.finish(d, "Kingdom") and not Quest.finish(d, "Kingdom"), "квест кончается один раз")
check(Quest.step(d, "Kingdom") == nil and Quest.step(d, "Midnight") == nil and Quest.autoWorks(d), "во второй базе квеста нет")
check(Quest.step(Schema.migrate(d), "Kingdom") == nil, "пройденный квест переживает перезаход")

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
check(Quest.isOpen(old) and Quest.autoWorks(old) and not Quest.unsigned(old), "прежний игрок входит как раньше")
check(Quest.start(old) and Quest.isOpen(old) and Quest.step(old, "Kingdom") == "sign", "прежний игрок может пройти квест")
local bare = Schema.migrate({ version = 1 })
check(Quest.isOpen(bare), "очень старый профиль без базы тоже открыт")

-- дорожка: от причала к столу, у каждой локации, где он описан
for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
	local land = require("../src/shared/HomeWorlds/" .. race .. "Home")
	if type(land) == "table" and land.castle and land.arrive then
		Rules.withCastle(land)
		local from = { land.arrive.x, land.arrive.z }
		for _, goal in ipairs({ { 0, -2 }, { land.sawmill.x, land.sawmill.z }, { land.quarry.x, land.quarry.z } }) do
			local path = Quest.path(land, from, goal)
			check(path[1] == from and path[#path] == goal and #path > 2, race .. ": путь от начала до цели")
			local len = 0
			for i = 2, #path do
				len += math.sqrt((path[i][1] - path[i - 1][1]) ^ 2 + (path[i][2] - path[i - 1][2]) ^ 2)
			end
			local straight = math.sqrt((goal[1] - from[1]) ^ 2 + (goal[2] - from[2]) ^ 2)
			check(len < 2.2 * straight, string.format("%s: крюк %.0f вместо %.0f", race, len, straight))
			from = goal
		end
		check(#Quest.marks(Quest.path(land, { land.arrive.x, land.arrive.z }, { 0, -2 }), 9, 9) == 9, race .. ": стрелки на земле")
	end
end

assert(failed == 0, failed .. " проверок не прошло")
print("homequest: все проверки прошли")
