-- Проверка своей базы игрока без Studio: luau tests/homebase.luau
local Rules = require("../src/shared/HomeBaseRules")
local Schema = require("../src/shared/ProfileSchema")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local RACES = { Kingdom = true, Midnight = true, Temple = true, Pirates = true }
local function isRace(id)
	return RACES[id] == true
end

-- Места баз: разные у всех, далеко друг от друга, от карты и от Арены (z от +1400)
local seen = {}
for i = 1, 12 do
	local x, z = Rules.slotCenter(i)
	check(not seen[x], "у баз разные места: " .. i)
	seen[x] = true
	check(z <= -1000, "база к северу от карты, подальше от Арены")
	for j = 1, i - 1 do
		local x2 = Rules.slotCenter(j)
		check(math.abs(x - x2) >= 512, "чужая база дальше радиуса подгрузки мира")
	end
	check(math.abs(x) - 252 > 100 or math.abs(x) < 100, "x базы не совпадает с x замков карты (бой не переносит игроков с базы)")
end
check(Rules.slotX(1) == 0 and Rules.slotX(2) == 1200 and Rules.slotX(3) == -1200, "первые места: 0, +1200, -1200")
check(Rules.MAX_RESIDENTS == Schema.MAX_RESIDENTS, "предел жителей как в профиле")

-- Жители: разбор, чистка, значения по умолчанию
check(select(2, Rules.parseResident("Kingdom.Spear")) == "Spear", "разбор жителя")
check(Rules.parseResident("Kingdom.Dragon") == nil and Rules.parseResident("Kingdom") == nil and Rules.parseResident(5) == nil,
	"неизвестный класс и мусор отклоняются")
local clean = Rules.cleanResidents({ "Kingdom.Spear", "Kingdom.Spear", "Atlantis.Spear", "x", 7, "Pirates.Siege" }, isRace)
check(#clean == 3 and clean[3] == "Pirates.Siege", "чистка: повторы можно, чужие расы и мусор нет")
local many = {}
for i = 1, 40 do
	many[i] = "Temple.Archer"
end
check(#Rules.cleanResidents(many, isRace) == Rules.MAX_RESIDENTS, "не больше предела жителей")
check(#Rules.cleanResidents("мусор", isRace) == 0, "не таблица — пусто")

local profile = Schema.defaults()
local list = Rules.residentsOf(profile.base, "Midnight", isRace)
check(#list == #Rules.DEFAULT_CLASSES and list[1].race == "Midnight", "новый игрок: жители по умолчанию расы замка")
profile.base.residents = { "Pirates.Cavalry" }
list = Rules.residentsOf(profile.base, "Midnight", isRace)
check(#list == 1 and list[1].race == "Pirates" and list[1].class == "Cavalry", "выбранные жители из профиля")

check(Rules.baseRace(profile.base, "Temple", isRace, "Kingdom") == "Temple", "раса замка: последняя выбранная в бою")
profile.base.race = "Pirates"
check(Rules.baseRace(profile.base, "Temple", isRace, "Kingdom") == "Pirates", "раса замка: выбранная для базы")
check(Rules.baseRace({ race = "Atlantis" }, nil, isRace, "Kingdom") == "Kingdom", "раса по умолчанию")

-- Места тренировки: каждому классу свои, все разные, у каждого есть цель
local all = {}
for _, c in ipairs({ "Spear", "Spear", "Spear", "Cavalry", "Cavalry", "Cavalry", "Archer", "Archer", "Archer", "Archer", "Siege", "Siege" }) do
	table.insert(all, { class = c })
end
local stations = Rules.stations(all)
local used = {}
for i = 1, #all do
	local s = stations[i]
	check(s ~= nil, "место есть у жителя " .. i)
	if s then
		local key = s.x .. ":" .. s.z
		check(not used[key], "места не совпадают: " .. key)
		used[key] = true
		check(math.abs(s.x) < 60 and math.abs(s.z) < 62, "место внутри стен")
		-- не внутри Цитадели (28 × 28) и казармы (24 × 24 в z 32..56)
		check(not (math.abs(s.x) < 16 and math.abs(s.z) < 16), "место не в Цитадели")
		check(not (math.abs(s.x) < 14 and s.z > 30 and s.z < 58), "место не в казарме")
	end
end
local extra = Rules.stations({ { class = "Spear" }, { class = "Spear" }, { class = "Spear" }, { class = "Spear" }, { class = "Spear" },
	{ class = "Spear" }, { class = "Spear" } })
check(extra[7] == nil, "седьмому пехотинцу чучела нет: он гуляет")

-- Дорожки: из любого узла в любой, по рёбрам; маршрут начинается и кончается в заданных точках
for a = 1, #Rules.Nodes do
	for b = 1, #Rules.Nodes do
		local path = Rules.nodePath(a, b)
		check(path[1] == a and path[#path] == b, "путь " .. a .. " → " .. b)
		for i = 2, #path do
			local ok = false
			for _, e in ipairs(Rules.Edges) do
				if (e[1] == path[i - 1] and e[2] == path[i]) or (e[2] == path[i - 1] and e[1] == path[i]) then
					ok = true
				end
			end
			check(ok, "путь идёт по рёбрам: " .. a .. " → " .. b)
		end
	end
end
-- рёбра не проходят сквозь Цитадель и казарму
local function crosses(x1, z1, x2, z2, cx, cz, hx, hz)
	for k = 0, 40 do
		local t = k / 40
		local x, z = x1 + (x2 - x1) * t, z1 + (z2 - z1) * t
		if math.abs(x - cx) < hx and math.abs(z - cz) < hz then
			return true
		end
	end
	return false
end
for _, e in ipairs(Rules.Edges) do
	local a, b = Rules.Nodes[e[1]], Rules.Nodes[e[2]]
	check(not crosses(a[1], a[2], b[1], b[2], 0, 0, 16, 16), "ребро не через Цитадель")
	check(not crosses(a[1], a[2], b[1], b[2], 0, 44, 14, 13), "ребро не через казарму")
end
local r = Rules.route(-24, -49, -38, 8)
check(r[1][1] == -24 and r[#r][1] == -38 and #r >= 3, "маршрут от чучела к дому")
for _, h in ipairs(Rules.Homes) do
	check(Rules.Nodes[h.node] ~= nil, "у двери есть узел")
end

-- Интерфейс лобби на базе и на Арене прячется, а в матче не прячется никогда
check(Rules.hideLobbyUi(true, nil, nil) == true, "на базе интерфейс лобби спрятан")
check(Rules.hideLobbyUi(nil, true, nil) == true, "на Арене интерфейс лобби спрятан")
check(Rules.hideLobbyUi(nil, nil, nil) == false, "в лобби интерфейс виден")
check(Rules.hideLobbyUi(true, nil, 1) == false and Rules.hideLobbyUi(nil, true, 2) == false and Rules.hideLobbyUi(true, true, 1) == false,
	"в матче интерфейс боя виден, даже если метка базы или Арены осталась")
check(not Rules.showCombatButton("HeroAttack", nil, nil) and not Rules.showCombatButton("HeroDeposit", nil, nil), "в лобби и на базе кнопок боя нет")
check(Rules.showCombatButton("HeroAttack", true, nil) and not Rules.showCombatButton("HeroDeposit", true, nil), "на Арене только «Удар»")
check(not Rules.showCombatButton("HeroAttack", nil, nil) and Rules.showCombatButton("HeroAttack", nil, 1), "«Удар» виден только в бою")
check(Rules.showCombatButton("HeroAttack", nil, 1) and Rules.showCombatButton("HeroPotion", nil, 2) and Rules.showCombatButton("HeroDeposit", nil, 1, true), "в матче все кнопки боя")
check(not Rules.showCombatButton("HeroDeposit", nil, 1, false), "«В казну» видна только у казны с золотом")
check(table.find(Rules.LobbyGuis, "BattleUI") ~= nil, "окно боя в списке: без правила матча оно бы пряталось")

-- Гости: настройка хозяина, дружба и приглашение
check(Rules.visitDecision("all", false, false) == "go", "все: заходит любой")
check(Rules.visitDecision("friends", true, false) == "go", "друзья: друг заходит сразу")
check(Rules.visitDecision("friends", false, false) == "ask", "друзья: чужой стучит")
check(Rules.visitDecision("nobody", true, false) == "ask", "никто: даже друг стучит")
check(Rules.visitDecision("nobody", false, true) == "go", "приглашённый заходит при любой настройке")
local inv = {}
Rules.addInvite(inv, "guest", "owner", 100)
check(Rules.hasInvite(inv, "guest", "owner", 120), "приглашение живо")
check(not Rules.hasInvite(inv, "guest", "other", 120), "приглашение только от этого хозяина")
check(not Rules.hasInvite(inv, "guest", "owner", 100 + Rules.INVITE_TTL + 1), "приглашение истекает")
Rules.pruneInvites(inv, 100 + Rules.INVITE_TTL + 1)
check(next(inv) == nil, "истёкшие приглашения убираются")

-- Окна «зовёт» и «хочет зайти»: не чаще раза в POPUP_GAP от одного и не больше POPUP_MAX одному игроку
local log = {}
check(Rules.takePopup(log, "guest", "a", 100), "первое окно показываем")
check(not Rules.takePopup(log, "guest", "a", 100 + Rules.POPUP_GAP - 1), "повтор от того же игрока рано")
for i = 2, Rules.POPUP_MAX do
	check(Rules.takePopup(log, "guest", "sender" .. i, 101), "окно от другого игрока " .. i)
end
check(not Rules.takePopup(log, "guest", "extra", 102), "больше POPUP_MAX окон сразу не бывает")
check(Rules.takePopup(log, "other", "a", 102), "предел у каждого получателя свой")
check(Rules.takePopup(log, "guest", "a", 100 + Rules.POPUP_GAP), "после паузы снова можно")

-- Вход в замок: кого и почему не пускаем
local function entry(over)
	local s = { world = true, body = true }
	for k, v in pairs(over) do
		s[k] = v
	end
	return Rules.entryBlock(s)
end
check(entry({}) == nil, "из лобби пускаем")
check(entry({ match = true }) == "match", "из матча не пускаем")
check(entry({ trials = true }) == "trials", "с Арены не пускаем")
check(entry({ room = true }) == "room", "в комнате матча базы нет")
check(entry({ world = false }) == "world", "пока мир строится, ждём")
check(entry({ body = false }) == "body", "без персонажа не переносим")

-- Присланный список жителей читаем не дальше MAX_RESIDENT_ROWS строк
local junk = {}
for i = 1, Rules.MAX_RESIDENT_ROWS do
	junk[i] = "мусор"
end
table.insert(junk, Rules.residentId("Kingdom", "Spear"))
check(#Rules.cleanResidents(junk, isRace) == 0, "хвост длинного списка не читается")

if failed == 0 then
	print("homebase: все проверки прошли")
else
	error("homebase: ошибок " .. failed)
end
