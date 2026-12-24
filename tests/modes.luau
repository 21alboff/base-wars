-- Режимы лобби и подбор групп без Studio: luau tests/modes.luau
local Modes = require("../src/shared/Modes")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local levels = { easy = {}, normal = {}, hard = {}, tutorial = {} }
local function isRace(r)
	return r == "kingdom" or r == "pirates"
end
local function q(name, mode, difficulty)
	return { player = name, mode = mode, difficulty = difficulty }
end

-- 1. Четыре режима в нужном порядке; 1 против бота и 1 на 1 уже доступны
do
	check(#Modes.list == 4, "режимов четыре")
	local ids = {}
	for _, m in ipairs(Modes.list) do
		table.insert(ids, m.id)
	end
	check(table.concat(ids, ",") == "bot,duel,team,teambot", "порядок режимов: " .. table.concat(ids, ","))
	check(Modes.isPlayable("bot") and Modes.isPlayable("duel") and Modes.isPlayable("team") and Modes.isPlayable("teambot"), "все четыре режима доступны")
	check(not Modes.isPlayable("nope") and not Modes.isPlayable(nil), "неизвестный режим недоступен")
end

-- 2. Подбор: один на бота стартует сразу, на 1 на 1 нужны двое
do
	local mode, idx = Modes.pickGroup({ q("a", "bot", "hard") })
	check(mode == "bot" and idx and #idx == 1 and idx[1] == 1, "один игрок против бота стартует сразу")
	mode = Modes.pickGroup({ q("a", "duel") })
	check(mode == nil, "один на 1 на 1 ждёт соперника")
	mode, idx = Modes.pickGroup({ q("a", "duel"), q("b", "bot"), q("c", "duel") })
	check(mode == "duel" and idx[1] == 1 and idx[2] == 3, "пара 1 на 1 раньше бота, если первый встал раньше")
	mode, idx = Modes.pickGroup({ q("b", "bot"), q("a", "duel"), q("c", "duel") })
	check(mode == "bot" and idx[1] == 1, "бот раньше пары, если заявка на бота первая")
	mode = Modes.pickGroup({ q("x", "nope"), q("y", "tutorial") })
	check(mode == nil, "чужие режимы не подбираются")
end

-- 3. 2 на 2 ждёт четверых, 2 против ботов — двоих; неготовый режим не стартует
do
	check(Modes.pickGroup({ q("a", "team"), q("b", "team"), q("c", "team") }) == nil, "2 на 2 ждёт четвёртого")
	local mode, idx = Modes.pickGroup({ q("a", "team"), q("x", "duel"), q("b", "team"), q("c", "team"), q("d", "team") })
	check(mode == "team" and #idx == 4 and idx[2] == 3, "2 на 2 собирается из четверых")
	mode, idx = Modes.pickGroup({ q("a", "teambot", "hard"), q("b", "teambot") })
	check(mode == "teambot" and #idx == 2, "2 против ботов собирается из двоих")
	check(Modes.pickGroup({ q("a", "teambot") }) == nil, "2 против ботов ждёт напарника")
	local order = { "easy", "normal", "hard" }
	check(Modes.easiest({ "hard", "easy" }, order) == "easy" and Modes.easiest({ "tutorial" }, order) == "tutorial"
		and Modes.easiest({}, order) == nil, "общая сложность — та, что легче")
	Modes.byId.team.ready = false
	mode = Modes.pickGroup({ q("a", "team"), q("b", "team"), q("c", "team"), q("d", "team") })
	check(mode == nil, "неготовый режим не стартует")
	Modes.byId.team.ready = true
end

-- 4. Стороны: 1 на 1 по разные стороны, против ботов все люди на синей
do
	local s = Modes.split("duel", { 1, 2 })
	check(#s[1] == 1 and #s[2] == 1 and s[1][1] == 1 and s[2][1] == 2, "1 на 1: по одному на сторону")
	s = Modes.split("team", { 1, 2, 3, 4 })
	check(#s[1] == 2 and #s[2] == 2, "2 на 2: по двое")
	s = Modes.split("teambot", { 1, 2 })
	check(#s[1] == 2 and #s[2] == 0, "2 против ботов: оба на синей")
	s = Modes.split("bot", { 7 })
	check(#s[1] == 1 and #s[2] == 0, "1 против бота: на синей")
end

-- 5. Описание матча туда и обратно
do
	local cfg = Modes.makeConfig("duel", { 11, 22 }, nil, { [11] = "kingdom", [22] = "pirates" })
	local clean, why = Modes.checkConfig(cfg, levels, isRace)
	check(clean ~= nil, "описание 1 на 1 принимается: " .. tostring(why))
	check(clean and Modes.sideOf(clean, 11) == 1 and Modes.sideOf(clean, 22) == 2, "стороны из описания")
	check(clean and Modes.sideOf(clean, 33) == nil, "чужого в матче нет")
	check(clean and clean.races[11] == "kingdom" and clean.races[22] == "pirates", "расы приезжают с игроками")
	check(clean and Modes.allArrived(clean, { [11] = true, [22] = true }), "все на месте")
	check(clean and not Modes.allArrived(clean, { [11] = true }), "ждём второго")

	-- классы героев едут вместе с расами; чужие и неизвестные отбрасываются
	local function isClass(c)
		return c == "mage" or c == "rogue" or c == "necro"
	end
	cfg = Modes.makeConfig("duel", { 11, 22 }, nil, {}, false, { [11] = "rogue", [22] = "order", [33] = "necro" })
	clean = Modes.checkConfig(cfg, levels, isRace, isClass)
	check(clean and clean.classes[11] == "rogue", "класс приезжает с игроком")
	check(clean and clean.classes[22] == nil and clean.classes[33] == nil, "неизвестный класс и чужой игрок отбрасываются")
	clean = Modes.checkConfig({ v = 1, mode = "duel", sides = { { 11 }, { 22 } }, races = {} }, levels, isRace, isClass)
	check(clean and next(clean.classes) == nil, "описание без классов принимается")
	local four = Modes.makeConfig("team", { { 1, 2, 3, 4 } }, nil, {}, true)
	check(Modes.slotOf(four, 1) == 1 and Modes.slotOf(four, 2) == 2 and Modes.slotOf(four, 3) == 1 and Modes.slotOf(four, 9) == nil, "места на стороне из описания")

	cfg = Modes.makeConfig("bot", { 5 }, "hard")
	clean = Modes.checkConfig(cfg, levels, isRace)
	check(clean and clean.difficulty == "hard", "сложность бота доезжает")
	cfg = Modes.makeConfig("bot", { 5 }, "tutorial")
	clean = Modes.checkConfig(cfg, levels, isRace)
	check(clean and clean.difficulty == "tutorial", "учебный бой доезжает до комнаты")
	cfg = Modes.makeConfig("bot", { 5 }, "god")
	clean = Modes.checkConfig(cfg, levels, isRace)
	check(clean and clean.difficulty == nil, "неизвестная сложность отбрасывается")
end

-- 6. Плохие описания отклоняются
do
	check(Modes.checkConfig(nil, levels) == nil, "пустое описание")
	check(Modes.checkConfig({ v = 99, mode = "duel", sides = { { 1 }, { 2 } } }, levels) == nil, "чужая версия")
	check(Modes.checkConfig({ v = 1, mode = "boss", sides = { { 1 }, {} } }, levels) == nil, "неизвестный режим")
	check(Modes.checkConfig({ v = 1, mode = "duel", sides = { { 1, 2 }, {} } }, levels) == nil, "двое на стороне в 1 на 1")
	check(Modes.checkConfig({ v = 1, mode = "duel", sides = { { 1 }, { 1 } } }, levels) == nil, "один игрок дважды")
	check(Modes.checkConfig({ v = 1, mode = "bot", sides = { { 1 }, { 2 } } }, levels) == nil, "человек за ботов")
	check(Modes.checkConfig({ v = 1, mode = "duel", sides = { { "1" }, {} } }, levels) == nil, "номер игрока строкой")
	check(Modes.checkConfig({ v = 1, mode = "duel", sides = { {}, {} } }, levels) == nil, "никого нет")
	check(Modes.checkConfig({ v = 1, mode = "team", sides = { { 1, 2 }, { 3 } } }, levels) == nil, "неполная сборка 2 на 2 не принимается")
	local clean = Modes.checkConfig({ v = 1, mode = "duel", sides = { { 1 }, { 2 } }, races = { ["1"] = "dragons" } }, levels, isRace)
	check(clean and clean.races[1] == nil, "неизвестная раса отбрасывается")
end

if failed == 0 then
	print("modes: все проверки прошли")
else
	print("modes: ошибок " .. failed)
	error("проверки не прошли")
end
