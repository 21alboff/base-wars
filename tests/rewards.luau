-- Награды между матчами без Studio: luau tests/rewards.luau
local Schema = require("../src/shared/ProfileSchema")
local MatchRewards = require("../src/shared/MatchRewards")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local DAY = 86400
local MONDAY = 4 * DAY -- 5 января 1970 — понедельник
local function fresh()
	return Schema.migrate(nil)
end

-- Печати за итог и бонус первого матча дня
do
	local d = fresh()
	local r = MatchRewards.grantMatch(d, "win", "bot", MONDAY, "s:1", "Kingdom")
	check(r and r.seals == 130 and d.currencies.seals == 130, "победа 100 + первый матч дня 30")
	check(#r.lines == 2 and r.lines[1].text == "За победу", "строки итога")
	check(#r.unlocked == 1 and d.unlocks.badges.rookie == true, "нашивка новичка за первый матч")
	local again = MatchRewards.grantMatch(d, "win", "bot", MONDAY, "s:1", "Kingdom")
	check(again == nil and d.currencies.seals == 130 and d.stats.matches == 1, "тот же матч второй раз ничего не даёт")
	local lose = MatchRewards.grantMatch(d, "lose", "pvp", MONDAY + 60, "s:2", "Kingdom")
	check(lose.seals == 80 and d.currencies.seals == 210, "поражение 80, бонус дня уже был")
	local draw = MatchRewards.grantMatch(d, "draw", "pvp", MONDAY + 120, "s:3", "Kingdom")
	check(draw.seals == 90 + 120, "ничья 90 + третий матч недели 120")
	check(d.unlocks.emotes.wave == true, "жест «Приветствие» на третьем матче")
	local left = MatchRewards.grantMatch(d, "left", "pvp", MONDAY + 180, "s:4", "Kingdom")
	check(left.seals == 0 and d.stats.left == 1 and d.stats.matches == 3, "вышел до конца: без печатей и без матча в счётчике")
	check(MatchRewards.grantMatch(d, "win", "pvp", MONDAY + DAY, "s:5", "Kingdom").seals == 130, "новый день: снова бонус")
end

-- Покупка следующей награды за печати
do
	local d = fresh()
	check(MatchRewards.claim(d, "banner_1", "Kingdom") == false, "без печатей не берётся")
	check(MatchRewards.claim(d, nil) == false and MatchRewards.claim(d, {}) == false, "мусор от клиента отклоняется")
	Schema.addCurrency(d, "seals", 1000)
	local ok, why = MatchRewards.claim(d, "sword_matte", "Kingdom")
	check(not ok and type(why) == "string", "нельзя взять не по очереди")
	local ok1, label = MatchRewards.claim(d, "banner_1", "Midnight")
	check(ok1 and d.unlocks.banners.Midnight and d.currencies.seals == 860, "знамя своей расы за 140")
	check(label:find("Дети Полуночи") ~= nil, "в надписи раса знамени: " .. tostring(label))
	check(MatchRewards.claim(d, "banner_1", "Midnight") == false, "одну награду дважды не взять")
	check(MatchRewards.nextPaid(d).id == "sword_matte", "следующая — меч")
	MatchRewards.claim(d, "sword_matte", "Midnight")
	MatchRewards.claim(d, "banner_2", "Midnight")
	check(d.unlocks.banners.Kingdom == true, "второе знамя — первая раса без знамени")
	MatchRewards.claim(d, "parade", "Pirates")
	check(d.unlocks.unitSkins["all.parade"] == true, "парадный облик бойцов всех рас")
	check(MatchRewards.claim(d, "sword_engraved", "Fake") == false and d.currencies.seals == 860 - 180 - 220 - 240 - 260 + 260, "не хватает печатей — ничего не списано")
end

-- 20 матчей по таблице: через раз поражение и победа, раз в день, награду берём, как только хватает
local function season(results)
	local d = fresh()
	for i = 1, 20 do
		local t = MONDAY + (i - 1) * DAY
		Schema.rollRewards(d, t)
		MatchRewards.grantMatch(d, results(i), "bot", t, "m:" .. i, "Kingdom")
		while true do
			local n = MatchRewards.nextPaid(d)
			if not n or not MatchRewards.claim(d, n.id, "Kingdom") then
				break
			end
		end
	end
	return d
end
do
	local d = season(function(i)
		return i % 2 == 0 and "win" or "lose"
	end)
	local s = MatchRewards.summary(d)
	check(s.owned == s.total, ("за 20 матчей собран весь путь: %d из %d"):format(s.owned, s.total))
	for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
		check(d.unlocks.banners[race] == true, "знамя " .. race)
	end
	print(("20 матчей через раз: собрано %d из %d, осталось печатей %d"):format(s.owned, s.total, s.balance))
	local lazy = season(function()
		return "lose"
	end)
	local ls = MatchRewards.summary(lazy)
	check(lazy.unlocks.emotes.bow and lazy.unlocks.frames.guard, "без побед все бесплатные награды")
	print(("20 поражений: собрано %d из %d"):format(ls.owned, ls.total))
end

-- Награды не дают силы: только облики и украшения
for _, item in ipairs(MatchRewards.Track) do
	check(Schema.UnlockKinds[item.kind] == true and item.kind ~= "bundles", "вид награды хранится в профиле: " .. item.id)
	check((item.price ~= nil) ~= (item.atMatch ~= nil), "награда либо бесплатная, либо за печати: " .. item.id)
end

-- Обучение и старые профили
do
	local d = fresh()
	local t1 = MatchRewards.grantMatch(d, "lose", "bot", MONDAY, "t1", "Kingdom", true)
	local t2 = MatchRewards.grantMatch(d, "win", "bot", MONDAY, "t2", "Kingdom", true)
	check(t1.seals == 80 + 120 + 30 and t2.seals == 100, "учебный матч: 120 печатей за обучение только в первый раз")
	local t3 = fresh()
	check(MatchRewards.grantMatch(t3, "left", "bot", MONDAY, "t", "Kingdom", true).seals == 0 and not t3.rewards.tutorialPaid, "ушёл из учебного матча — обучение не засчитано")
	local old = Schema.migrate({ version = 1, currencies = { seals = 50 }, rewards = { day = 0, weekClaimed = {} } })
	check(type(old.rewards.track) == "table" and type(old.rewards.seen) == "table", "старый профиль получает путь наград")
	check(MatchRewards.grantMatch(old, "win", "bot", MONDAY, "x", nil).seals == 130, "старый профиль получает печати")
	-- память о матчах ограничена
	for i = 1, MatchRewards.SEEN_MAX + 20 do
		MatchRewards.grantMatch(old, "lose", "bot", MONDAY, "k" .. i, nil)
	end
	check(#old.rewards.seen == MatchRewards.SEEN_MAX, "помним только последние матчи")
	local s = MatchRewards.summary(old)
	check(s.nextFree == nil and s.next ~= nil, "сводка: бесплатные собраны, следующая за печати")
end

-- У потолка печатей в итоге то, что реально прибавилось (отчёт dot 60)
do
	local d = fresh()
	d.currencies.seals = Schema.Currencies.seals.max - 1
	local r = MatchRewards.grantMatch(d, "win", "bot", MONDAY, "cap", "Kingdom")
	check(r.seals == 1 and #r.lines == 1 and r.lines[1].amount == 1, "у потолка показано +1, а не +130")
	check(d.currencies.seals == Schema.Currencies.seals.max, "баланс на потолке")
end

-- Инвентарь: у каждой платной награды есть своя карточка, и достаётся именно то, что на ней показано
for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
	local d, taken = Schema.defaults(), 0
	d.currencies.seals = 5000
	while MatchRewards.nextPaid(d) do
		local c, item = MatchRewards.nextCard(d, race)
		if not check(c ~= nil and not (d.unlocks[c.kind] or {})[c.id], "карточка следующей награды ещё закрыта") and not c then
			break
		end
		MatchRewards.claim(d, item.id, race)
		check((d.unlocks[c.kind] or {})[c.id] == true, "взято то, что на карточке: " .. c.name)
		taken += 1
	end
	check(taken == 8 and MatchRewards.nextCard(d, race) == nil, "за печати взяты все 8 наград, взято " .. taken)
end

-- Коллекция: что надето
do
	local d = fresh()
	check(MatchRewards.equip(d, "badge", "rookie") == false, "закрытое не надеть")
	MatchRewards.grantMatch(d, "win", "bot", MONDAY, "e1", "Temple")
	check(MatchRewards.equipped(d, "badge") == "rookie", "первая нашивка надевается сама")
	Schema.addCurrency(d, "seals", 5000)
	MatchRewards.claim(d, "banner_1", "Temple")
	check(MatchRewards.equipped(d, "banner") == "Temple", "первое знамя надевается само")
	MatchRewards.claim(d, "sword_matte", "Temple")
	MatchRewards.claim(d, "banner_2", "Temple")
	check(MatchRewards.equipped(d, "banner") == "Temple", "второе знамя не снимает надетое")
	check(MatchRewards.equip(d, "banner", "Kingdom") and MatchRewards.equipped(d, "banner") == "Kingdom", "сменить знамя")
	check(MatchRewards.equip(d, "banner", "Pirates") == false, "чужое знамя не надеть")
	check(MatchRewards.equip(d, "banner", "Deepforge") == false, "знамя расы вне выбора не надеть")
	check(MatchRewards.equip(d, "sword", "") and MatchRewards.equipped(d, "sword") == nil, "снять меч")
	check(MatchRewards.equip(d, "sword", "engraved") == false, "не открытый меч не надеть")
	check(MatchRewards.equip(d, "heroSkin", "x") == false and MatchRewards.equip(d, nil, "x") == false
		and MatchRewards.equip(d, "badge", 5) == false, "мусор от клиента отклоняется")
	MatchRewards.claim(d, "parade", "Temple")
	check(MatchRewards.equipped(d, "parade") == true, "парадный облик включается сам")
	check(MatchRewards.equip(d, "parade", "") and MatchRewards.equipped(d, "parade") == false, "парадный облик выключить")
	MatchRewards.grantMatch(d, "win", "bot", MONDAY, "e2", "Temple")
	check(MatchRewards.equipped(d, "parade") == false, "выключенный парад не включается снова сам")
	local look = MatchRewards.worldLook(d)
	check(look.CosBadge == "rookie" and look.CosBanner == "Kingdom" and look.CosSword == nil and look.CosParade == nil, "что видно в мире")
	local sold = 0
	for key, look in pairs(MatchRewards.SetOnly) do
		sold += 1
		local seen = false
		for _, c in ipairs(MatchRewards.Collection) do
			seen = seen or c.track == key and c.id == look.unlock and c.kind == look.kind and c.name == look.name and c.set ~= nil
		end
		check(seen and MatchRewards.FrameTitles[look.unlock] ~= nil and MatchRewards.byId[key] == nil, "облик из набора есть в инвентаре и не лежит на пути: " .. key)
	end
	check(#MatchRewards.Collection == #MatchRewards.Track + sold, "в коллекции все награды пути и облики из наборов")
	for _, c in ipairs(MatchRewards.Collection) do
		check(MatchRewards.howToGet(d, c) ~= "", "подсказка, как получить: " .. c.name)
	end
	-- испорченное «надетое» (облик пропал из открытых) в мир не попадает
	d.equipped.frame = "golden"
	check(MatchRewards.worldLook(d).CosFrame == nil, "неоткрытая рамка не показывается")
end

-- Зачем вернуться (отчёт dot 222): надпись при входе не меняет профиль и совпадает с тем, что начислят
do
	local d = Schema.migrate(nil)
	local DAY = 86400
	local g = MatchRewards.goals(d, MONDAY)
	check(g.firstToday and g.weekIn == 3 and g.weekBonus == 120, "новичок: первый матч дня и три до награды недели")
	check(d.rewards.day == 0, "профиль не изменён")
	-- шесть матчей недели, по одному в день: обещанное равно начисленному
	for i = 0, 6 do
		local now = MONDAY + i * DAY
		local before = MatchRewards.goals(d, now)
		local want = MatchRewards.SEALS.win + (before.firstToday and MatchRewards.FIRST_OF_DAY or 0) + (before.weekIn == 1 and before.weekBonus or 0)
		local out = MatchRewards.grantMatch(d, "win", "bot", now, "goal" .. i, "Temple")
		check(before.firstToday and out.seals == want, "день " .. i .. ": начислено обещанное, " .. out.seals)
		check(not MatchRewards.goals(d, now).firstToday, "после матча первый матч дня взят")
	end
	local sunday = MONDAY + 6 * DAY
	check(MatchRewards.goals(d, sunday).weekIn == nil, "обе награды недели взяты")
	for _, item in ipairs(MatchRewards.Track) do -- всё собрано: про следующую награду не говорим
		if item.price then
			d.rewards.track[item.id] = true
		end
	end
	check(MatchRewards.goalText(d, sunday) == "+30 печатей за первый матч нового дня.", MatchRewards.goalText(d, sunday))
	g = MatchRewards.goals(d, MONDAY + 7 * DAY)
	check(g.firstToday and g.weekIn == 3, "новая неделя начинается заново")
	d = Schema.migrate(nil)
	local function first(matches, seals)
		d.stats.matches, d.currencies.seals = matches, seals
		return string.match(MatchRewards.goalText(d, MONDAY), "^[^\n]+")
	end
	check(first(0, 0) == "За следующий матч: Нашивка новичка.", "новичку — бесплатная нашивка: " .. first(0, 0))
	check(first(0, 140) == "Можно взять в «Инвентаре»: Знамя своей расы.", "хватает печатей — важнее то, что можно взять сейчас")
	d.unlocks.badges.rookie, d.rewards.track.badge_rookie = true, true
	check(first(1, 100) == "До награды 40 печатей: Знамя своей расы.", "до бесплатной два матча — цель за печати: " .. first(1, 100))
	check(first(2, 100) == "За следующий матч: Жест «Приветствие».", "третий матч — жест: " .. first(2, 100))
	d.stats.matches = 1
	d.currencies.seals = 250
	check(string.find(MatchRewards.goalText(d, MONDAY), "^Можно взять в «Инвентаре»: Знамя своей расы%.\nСегодня"), "первой строкой — что можно взять")
	for _, c in ipairs({ { 130, "10 печатей" }, { 138, "2 печати" }, { 139, "1 печать" }, { 129, "11 печатей" }, { 119, "21 печать" } }) do
		d.currencies.seals = c[1]
		check(string.find(MatchRewards.goalText(d, MONDAY), "До награды " .. c[2] .. ": Знамя своей расы.\n", 1, true) == 1, c[2])
	end
	d.currencies.seals = 250
	check(MatchRewards.canClaim(d), "печатей хватает: метка на «Коллекции»")
	d.currencies.seals = 139
	check(not MatchRewards.canClaim(d), "не хватает: метки нет")
end

if failed > 0 then
	error(failed .. " проверок не прошли")
end
print("награды между матчами в порядке")
