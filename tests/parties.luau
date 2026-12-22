-- Группы друзей в лобби и подбор матчей с группами без Studio: luau tests/parties.luau
local Parties = require("../src/shared/Parties")
local Modes = require("../src/shared/Modes")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- 0. Группа до четырёх: вчетвером «2 на 2» между собой, стороны меняет лидер
do
	local s = Parties.new()
	for _, who in ipairs({ "b", "c", "d" }) do
		check(Parties.invite(s, "a", who, 0) == true, "Аня зовёт " .. who)
		check(Parties.accept(s, who, "a", 1) ~= nil, who .. " принял")
	end
	local party = Parties.partyOf(s, "a")
	check(#party.members == 4, "в группе четверо")
	check(Parties.invite(s, "a", "e", 2) == false, "пятого не позвать")
	local sides = Parties.sides(party, 2)
	check(sides[1][1] == "a" and sides[1][2] == "b" and sides[2][1] == "c" and sides[2][2] == "d", "стороны по порядку: Аня с Борей")
	Parties.setReady(s, "b", true)
	check(Parties.rotate(s, "a"), "лидер меняет стороны")
	sides = Parties.sides(party, 2)
	check(sides[1][1] == "a" and sides[1][2] == "c", "теперь Аня с Вовой")
	check(not Parties.allReady(party), "после смены сторон снова «Готов»")
	check(not Parties.rotate(s, "b"), "не лидер стороны не меняет")
	local split = Modes.splitGroups("team", { party.members })
	check(#split[1] == 2 and #split[2] == 2 and split[1][1] == "a" and split[1][2] == "c", "вчетвером: 2 на 2 по сторонам группы")
	local three = Modes.splitGroups("team", { { "x" }, { "a", "b", "c" } })
	check(three[1][1] == "a" and three[1][2] == "b" and three[2][1] == "c" and three[2][2] == "x", "втроём: двое синих, третий с новичком")
	local mode, idx = Modes.pickGroup({ { player = "a", members = party.members, mode = "team" } })
	check(mode == "team" and #idx == 1, "группа из четырёх сразу собирает «2 на 2»")
	check(Modes.pickGroup({ { player = "a", members = party.members, mode = "duel" } }) == nil, "четверо в «1 на 1» не помещаются")
	local cfg = Modes.makeConfig("team", { { 1, 2, 3, 4 } }, nil, {}, true)
	cfg.parties = { { 1, 2, 3, 4 } }
	local clean = Modes.checkConfig(cfg, {}, nil)
	check(clean ~= nil and #clean.parties == 1 and #clean.parties[1] == 4, "группа из четырёх проходит в комнату матча")
end

-- 1. Приглашение, принять, состав, лидер
do
	local s = Parties.new()
	check(Parties.invite(s, "a", "a", 0) == false, "себя не позвать")
	check(Parties.invite(s, "a", "b", 0) == true, "Аня зовёт Борю")
	check(#Parties.invitesFor(s, "b", 1) == 1, "у Бори одно приглашение")
	local party = Parties.accept(s, "b", "a", 5)
	check(party ~= nil and party.leader == "a" and #party.members == 2, "Боря принял, лидер Аня")
	check(Parties.partyOf(s, "a") == Parties.partyOf(s, "b"), "одна группа на двоих")
	check(Parties.isLeader(s, "a") and not Parties.isLeader(s, "b"), "лидер Аня")
	check(not Parties.allReady(party), "Боря ещё не готов")
	check(Parties.setReady(s, "b", true) and Parties.allReady(party), "Боря готов — можно начинать")
	check(not Parties.setReady(s, "a", false), "лидеру «готов» не нужен")
	check(Parties.invite(s, "b", "c", 6) == false, "звать может только лидер")
	check(Parties.setMode(s, "a", "team") and party.mode == "team", "лидер выбрал режим")
	check(not Parties.setMode(s, "b", "duel") and party.mode == "team", "не лидер режим не меняет")
	Parties.setReady(s, "b", true)
	Parties.setMode(s, "a", "team")
	check(Parties.allReady(party), "тот же режим — «Готов» остаётся")
	Parties.setMode(s, "a", "teambot", "hard")
	check(not Parties.allReady(party), "сменили режим — «Готов» сброшен")
	Parties.setReady(s, "b", true)
	Parties.resetReady(party)
	check(not Parties.allReady(party), "после матча «готов» сброшен")
end

-- 2. Просроченное и отклонённое приглашение
do
	local s = Parties.new()
	Parties.invite(s, "a", "b", 0)
	check(Parties.accept(s, "b", "a", Parties.INVITE_TTL + 1) == nil, "просроченное приглашение не действует")
	check(Parties.partyOf(s, "a") == nil, "группа не возникла")
	Parties.invite(s, "a", "b", 100)
	Parties.decline(s, "b", "a")
	check(Parties.accept(s, "b", "a", 101) == nil, "отклонённое не принять")
	check(#Parties.invitesFor(s, "b", 101) == 0, "приглашений не осталось")
end

-- 3. Выход: группа из одного распадается; принять другое приглашение — уйти из прежней группы
do
	local s = Parties.new()
	Parties.invite(s, "a", "b", 0)
	Parties.accept(s, "b", "a", 0)
	Parties.leave(s, "a")
	check(Parties.partyOf(s, "a") == nil and Parties.partyOf(s, "b") == nil, "лидер ушёл — группы нет")

	Parties.invite(s, "a", "b", 0)
	Parties.accept(s, "b", "a", 0)
	Parties.invite(s, "c", "b", 0)
	local p2 = Parties.accept(s, "b", "c", 0)
	check(p2 and p2.leader == "c" and Parties.partyOf(s, "a") == nil, "Боря ушёл к Вике, группа Ани распалась")
	Parties.remove(s, "c")
	check(Parties.partyOf(s, "b") == nil, "Вика вышла из игры — Боря без группы")
	Parties.invite(s, "d", "e", 0)
	Parties.remove(s, "d")
	check(#Parties.invitesFor(s, "e", 1) == 0, "приглашение вышедшего пропало")
end

-- 4. Собрать группу заново после комнаты матча
do
	local s = Parties.new()
	local party = Parties.form(s, { "a", "b" })
	check(party and party.leader == "a" and Parties.partyOf(s, "b") == party, "группа собрана заново")
	check(Parties.form(s, { "a", "c" }) == nil, "занятого в другую группу не собрать")
	check(Parties.form(s, { "z" }) == nil, "группа из одного не собирается")
end

-- 5. Подбор матча с группами
do
	local function e(mode, members)
		return { player = members[1], mode = mode, members = members }
	end
	local mode, idx = Modes.pickGroup({ e("duel", { "a", "b" }) })
	check(mode == "duel" and #idx == 1, "друзья в 1 на 1 играют друг против друга сразу")
	local sides = Modes.splitGroups("duel", { { 1, 2 } })
	check(#sides[1] == 1 and #sides[2] == 1, "друзья в 1 на 1 по разные стороны")

	mode, idx = Modes.pickGroup({ e("teambot", { "a", "b" }) })
	check(mode == "teambot" and #idx == 1, "друзья против ботов начинают сразу")
	sides = Modes.splitGroups("teambot", { { 1, 2 } })
	check(#sides[1] == 2 and #sides[2] == 0, "друзья против ботов на одной стороне")

	check(Modes.pickGroup({ e("team", { "a", "b" }), { player = "c", mode = "team" } }) == nil, "2 на 2: трое — ждём четвёртого")
	mode, idx = Modes.pickGroup({ e("team", { "a", "b" }), { player = "c", mode = "team" }, { player = "d", mode = "team" } })
	check(mode == "team" and #idx == 3, "2 на 2: друзья и двое одиночек")
	sides = Modes.splitGroups("team", { { 1, 2 }, { 3 }, { 4 } })
	check(#sides[1] == 2 and sides[1][1] == 1 and sides[1][2] == 2 and #sides[2] == 2, "друзья в 2 на 2 в одной команде")
	sides = Modes.splitGroups("team", { { 3 }, { 1, 2 }, { 4 } })
	check(table.find(sides[1], 1) and table.find(sides[1], 2), "друзья вместе, даже если одиночка встал раньше")
	mode, idx = Modes.pickGroup({ e("team", { "a", "b" }), e("team", { "c", "d" }) })
	check(mode == "team" and #idx == 2, "2 на 2: группа против группы")
	sides = Modes.splitGroups("team", { { 1, 2 }, { 3, 4 } })
	check(sides[1][1] == 1 and sides[2][1] == 3, "группа против группы по сторонам")

	-- одиночка в 1 на 1 с группой не сводится (троих не бывает), ждёт другого одиночку
	mode = Modes.pickGroup({ { player = "x", mode = "duel" }, e("duel", { "a", "b" }) })
	check(mode == "duel", "группа 1 на 1 не ждёт одиночку")
	local cfg = Modes.makeConfig("team", { { 11, 22 }, { 33 }, { 44 } }, nil, nil, true)
	local clean = Modes.checkConfig(cfg, {})
	check(clean and Modes.sideOf(clean, 11) == Modes.sideOf(clean, 22), "в описании матча друзья на одной стороне")
end

-- Возврат из матча: группа собирается только из записей одной и той же комнаты
do
	local here = { [1] = "a", [2] = "b", [3] = "c" }
	local function find(id)
		return here[id]
	end
	local ids = { 1, 2, 3 }
	local pending = { [1] = { key = "M1:1,2,3", at = 0 }, [2] = { key = "M1:1,2,3", at = 0 } }
	check(Parties.gather(pending, ids, "M1:1,2,3", 10, find) == nil, "третий ещё не вернулся: ждём")
	local two = Parties.gather(pending, ids, "M1:1,2,3", 45, find, true)
	check(two and #two == 2, "третий не вернулся: собираем двоих")
	pending[3] = { key = "M2:1,2,3", at = 10 }
	check(Parties.gather(pending, ids, "M1:1,2,3", 20, find) == nil, "запись другого матча того же состава не подходит")
	check(#Parties.gather(pending, ids, "M2:1,2,3", 20, find, true) == 1, "в новом матче пока один вернувшийся")
	pending[1], pending[2] = { key = "M2:1,2,3", at = 20 }, { key = "M2:1,2,3", at = 20 }
	check(#(Parties.gather(pending, ids, "M2:1,2,3", 30, find) or {}) == 3, "все трое из второго матча")
	check(Parties.gather(pending, ids, "M2:1,2,3", 131, find) == nil, "запись старше двух минут не действует")
end

if failed == 0 then
	print("parties: все проверки прошли")
else
	print("parties: ошибок " .. failed)
	error("проверки не прошли")
end
