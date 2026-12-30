-- ModuleScript "MatchRewards" -> ReplicatedStorage.Shared
-- Награды между матчами (Ж1): печати за законченный матч, бонусы дня и недели, путь наград
-- (только облики и украшения, сила в бою не продаётся и не выдаётся). Таблица — отчёт dots 43.
-- Модуль без обращений к Roblox: его проверяет tests/rewards.luau.
--
--   MatchRewards.grantMatch(data, result, mode, now, matchKey, race, tutorial) -> итог для карточки или nil (уже выдано)
--   MatchRewards.claim(data, itemId, race)                         -> true | false, причина
--   MatchRewards.summary(data)                                     -> остаток, следующая награда, сколько собрано

-- В Roblox соседи по ReplicatedStorage.Shared; в тестах без Studio (luau tests/...) — файлы рядом
local Schema, Races
if script then
	Schema = require(script.Parent:WaitForChild("ProfileSchema"))
	Races = require(script.Parent:WaitForChild("Races"))
else
	Schema = require("./" .. "ProfileSchema")
	Races = require("./" .. "Races")
end

local MatchRewards = {}

-- Печати за законченный матч: проигравший тоже получает почти столько же, чтобы не было обиды и давления
MatchRewards.SEALS = { win = 100, lose = 80, draw = 90 }
MatchRewards.FIRST_OF_DAY = 30 -- первый законченный матч дня
MatchRewards.WEEK_BONUS = { ["3"] = 120, ["6"] = 120 } -- 3-й и 6-й законченный матч недели
MatchRewards.TUTORIAL = 120 -- первое прохождение обучения
MatchRewards.SEEN_MAX = 200 -- сколько последних матчей помнить, чтобы не выдать награду дважды (~8 КБ в профиле)

-- Путь наград по порядку. Бесплатные (atMatch) открываются сами на N-м законченном матче.
-- Платные (price) берутся за печати строго по очереди: следующая — первая не взятая.
-- kind/id: куда в профиле пишется облик; id = "race" — знамя расы (своей, затем следующей без знамени).
MatchRewards.Track = {
	{ id = "badge_rookie", name = "Нашивка новичка", kind = "badges", unlock = "rookie", atMatch = 1 },
	{ id = "banner_1", name = "Знамя своей расы", kind = "banners", unlock = "race", price = 140 },
	{ id = "emote_wave", name = "Жест «Приветствие»", kind = "emotes", unlock = "wave", atMatch = 3 },
	{ id = "sword_matte", name = "Меч «Матовая сталь»", kind = "swords", unlock = "matte", price = 180 },
	{ id = "frame_guard", name = "Рамка караульного", kind = "frames", unlock = "guard", atMatch = 5 },
	{ id = "banner_2", name = "Знамя второй расы", kind = "banners", unlock = "race", price = 220 },
	{ id = "parade", name = "Парадный облик бойцов", kind = "unitSkins", unlock = "parade", price = 240 },
	{ id = "emote_bow", name = "Жест «Поклон»", kind = "emotes", unlock = "bow", atMatch = 10 },
	{ id = "sword_engraved", name = "Меч «Гравировка»", kind = "swords", unlock = "engraved", price = 260 },
	{ id = "banner_3", name = "Знамя третьей расы", kind = "banners", unlock = "race", price = 220 },
	{ id = "frame_veteran", name = "Рамка ветерана", kind = "frames", unlock = "veteran", price = 260 },
	{ id = "banner_4", name = "Знамя четвёртой расы", kind = "banners", unlock = "race", price = 240 },
}

local byId = {}
for i, item in ipairs(MatchRewards.Track) do
	item.index = i
	byId[item.id] = item
end
MatchRewards.byId = byId

local function rewardsOf(data)
	local r = data.rewards
	if type(r.track) ~= "table" then
		r.track = {}
	end
	if type(r.seen) ~= "table" then
		r.seen = {}
	end
	return r
end

function MatchRewards.has(data, itemId)
	return rewardsOf(data).track[itemId] == true
end

-- Какая раса получит знамя: своя, если у неё знамени ещё нет, иначе первая по порядку без знамени
local function bannerRace(data, race)
	local set = data.unlocks.banners
	if Races.isValid(race) and not set[race] then
		return race
	end
	for _, id in ipairs(Races.Order) do
		if not set[id] then
			return id
		end
	end
	return nil
end

-- Открывает облик предмета пути. Возвращает, что именно открыто (для надписи), или nil.
local function give(data, item, race)
	local unlockId = item.unlock
	local label = item.name
	if unlockId == "race" then
		unlockId = bannerRace(data, race)
		if unlockId then
			label = "Знамя: " .. Races.get(unlockId).name
		end
	elseif item.kind == "unitSkins" then
		unlockId = "all." .. unlockId -- парадный облик для бойцов всех рас
	end
	if unlockId then
		Schema.unlock(data, item.kind, unlockId)
		MatchRewards.autoEquip(data, item.kind, unlockId)
	end
	rewardsOf(data).track[item.id] = true
	return label
end

------------------------------------------------------------------
-- Коллекция: что открыто и что надето
------------------------------------------------------------------
-- Ячейки «надетого» и какой вид обликов в них идёт. parade — включён ли парадный облик бойцов.
MatchRewards.Slots = {
	badge = "badges", -- нашивка над героем
	frame = "frames", -- рамка нашивки над героем
	sword = "swords", -- облик рукояти меча (клинок по-прежнему показывает силу меча)
	banner = "banners", -- знамя у алтаря в бою и у входа на свою базу
	parade = "unitSkins", -- флажки на спинах бойцов армии
}
local SLOT_OF_KIND = {}
for slot, kind in pairs(MatchRewards.Slots) do
	SLOT_OF_KIND[kind] = slot
end
MatchRewards.PARADE_ID = "all.parade"

MatchRewards.BadgeTitles = { rookie = "Новичок" }
MatchRewards.FrameTitles = { guard = "Караульный", veteran = "Ветеран", conqueror = "Покоритель" }

-- Облики не с пути, а только из платного набора (Economy.Sets, part.key — ключ отсюда): за печати и отдельно не продаются
MatchRewards.SetOnly = {
	frame_conqueror = { name = "Рамка покорителя", kind = "frames", slot = "frame", unlock = "conqueror" },
}

-- Все предметы коллекции по порядку показа. track — какая награда пути их даёт (для подсказки, как получить).
MatchRewards.Collection = {
	{ slot = "badge", id = "rookie", name = "Нашивка новичка", track = "badge_rookie" },
	{ slot = "frame", id = "guard", name = "Рамка караульного", track = "frame_guard" },
	{ slot = "frame", id = "veteran", name = "Рамка ветерана", track = "frame_veteran" },
	{ slot = "frame", id = "conqueror", name = "Рамка покорителя", track = "frame_conqueror", set = "set_all" },
	{ slot = "sword", id = "matte", name = "Меч «Матовая сталь»", track = "sword_matte" },
	{ slot = "sword", id = "engraved", name = "Меч «Гравировка»", track = "sword_engraved" },
	{ slot = "parade", id = "all.parade", name = "Парадный облик бойцов", track = "parade" },
	{ slot = "emote", id = "wave", name = "Жест «Приветствие»", track = "emote_wave", kind = "emotes" },
	{ slot = "emote", id = "bow", name = "Жест «Поклон»", track = "emote_bow", kind = "emotes" },
}
-- короткие имена знамён для плиток коллекции (полное «Орден Нефритового Лотоса» на плитку не влезает)
local BANNER_NAMES = { Kingdom = "Знамя Королевства", Midnight = "Знамя Полуночи", Temple = "Знамя Лотоса", Pirates = "Знамя Братства" }
for _, race in ipairs(Races.Order) do
	table.insert(MatchRewards.Collection, { slot = "banner", id = race, name = BANNER_NAMES[race] or ("Знамя: " .. Races.get(race).name), track = "banner" })
end
for _, c in ipairs(MatchRewards.Collection) do
	c.kind = c.kind or MatchRewards.Slots[c.slot]
end

local function equippedOf(data)
	if type(data.equipped) ~= "table" then
		data.equipped = {}
	end
	return data.equipped
end

-- Что надето в ячейке: id облика, true для парада, или nil
function MatchRewards.equipped(data, slot)
	local e = equippedOf(data)
	if slot == "parade" then
		return e.parade == true
	end
	local v = e[slot]
	return type(v) == "string" and v or nil
end

-- Надеть облик (id) или снять (id = ""). Только открытое и только в свою ячейку. Возвращает true, если принято.
function MatchRewards.equip(data, slot, id)
	local kind = type(slot) == "string" and MatchRewards.Slots[slot]
	if not kind or type(id) ~= "string" or #id > 64 then
		return false
	end
	local e = equippedOf(data)
	if id == "" then
		if slot == "parade" then
			e.parade = false
		else
			e[slot] = nil
		end
		return true
	end
	if slot == "parade" then
		if id ~= MatchRewards.PARADE_ID or not Schema.isUnlocked(data, kind, id) then
			return false
		end
		e.parade = true
		return true
	end
	if slot == "banner" and not Races.isValid(id) then
		return false
	end
	if not Schema.isUnlocked(data, kind, id) then
		return false
	end
	e[slot] = id
	return true
end

-- Только что открытое надевается само, если ячейка пуста (знамя — только первое)
function MatchRewards.autoEquip(data, kind, id)
	local slot = SLOT_OF_KIND[kind]
	if not slot then
		return
	end
	local e = equippedOf(data)
	if slot == "parade" then
		if id == MatchRewards.PARADE_ID and e.parade == nil then
			e.parade = true
		end
	elseif e[slot] == nil then
		e[slot] = id
	end
end

-- Что показывать в мире: атрибуты игрока для серверных и клиентских скриптов (nil — ничего)
function MatchRewards.worldLook(data)
	local function owned(slot)
		local id = MatchRewards.equipped(data, slot)
		if id == true then
			return Schema.isUnlocked(data, "unitSkins", MatchRewards.PARADE_ID) or nil
		end
		if id and Schema.isUnlocked(data, MatchRewards.Slots[slot], id) then
			return id
		end
		return nil
	end
	return {
		CosBadge = owned("badge"),
		CosFrame = owned("frame"),
		CosSword = owned("sword"),
		CosBanner = owned("banner"),
		CosParade = owned("parade"),
	}
end

-- Цена закрытого предмета в печатях; nil — он даётся за матчи или уже по очереди пути (знамёна)
function MatchRewards.priceOf(c)
	local item = byId[c.track]
	return item and item.price or nil
end

-- Как получить предмет коллекции, который ещё закрыт: короткая подсказка
function MatchRewards.howToGet(data, c)
	if c.track == "banner" then
		return "За печати"
	end
	if c.set then
		return "В наборе"
	end
	local item = byId[c.track]
	if not item then
		return ""
	end
	if item.atMatch then
		return ("На %d-м матче"):format(item.atMatch)
	end
	return ("%d печатей"):format(item.price)
end

-- Следующая награда за печати (первая не взятая платная) или nil, если путь пройден
function MatchRewards.nextPaid(data)
	for _, item in ipairs(MatchRewards.Track) do
		if item.price and not MatchRewards.has(data, item.id) then
			return item
		end
	end
	return nil
end

-- На какой карточке инвентаря лежит следующая платная награда: { slot, id, … } из Collection и сама награда.
-- race — раса игрока, как её берёт сервер в claim: от неё зависит, чьё знамя достанется
function MatchRewards.nextCard(data, race)
	local item = MatchRewards.nextPaid(data)
	if not item then
		return nil
	end
	local banner = item.kind == "banners" and bannerRace(data, race)
	for _, c in ipairs(MatchRewards.Collection) do
		if banner and c.slot == "banner" and c.id == banner or c.track == item.id then
			return c, item
		end
	end
	return nil
end

-- Ближайшая бесплатная награда, которая ещё впереди
function MatchRewards.nextFree(data)
	for _, item in ipairs(MatchRewards.Track) do
		if item.atMatch and not MatchRewards.has(data, item.id) then
			return item
		end
	end
	return nil
end

-- Короткая сводка для карточки и коллекции
function MatchRewards.summary(data)
	local owned = 0
	for _, item in ipairs(MatchRewards.Track) do
		if MatchRewards.has(data, item.id) then
			owned += 1
		end
	end
	local paid = MatchRewards.nextPaid(data)
	local free = MatchRewards.nextFree(data)
	return {
		balance = data.currencies.seals or 0,
		matches = data.stats.matches,
		owned = owned,
		total = #MatchRewards.Track,
		next = paid and { id = paid.id, name = paid.name, price = paid.price } or nil,
		nextFree = free and { name = free.name, inMatches = math.max(0, free.atMatch - data.stats.matches) } or nil,
	}
end

-- Зачем играть сегодня и вернуться завтра (отчёт dot 222). Профиль не меняет.
--   { firstToday = true — первый матч дня ещё впереди; weekIn = сколько матчей до награды недели или nil; weekBonus }
-- Счётчики прошлого дня или недели считаются пустыми, как после Schema.rollRewards (она тоже идёт только вперёд).
function MatchRewards.goals(data, now)
	local r = data.rewards
	local newWeek = Schema.weekNumber(now) > r.week
	local played = newWeek and 0 or r.weekMatches
	local weekIn, weekBonus = nil, nil
	for key, bonus in pairs(MatchRewards.WEEK_BONUS) do
		local left = tonumber(key) - played
		if left > 0 and (not weekIn or left < weekIn) then
			weekIn, weekBonus = left, bonus
		end
	end
	return {
		firstToday = Schema.dayNumber(now) > r.day or not r.firstMatchToday,
		weekIn = weekIn,
		weekBonus = weekBonus,
	}
end

local function plural(n, one, few, many)
	local d, h = n % 10, n % 100
	return d == 1 and h ~= 11 and one or d >= 2 and d <= 4 and (h < 12 or h > 14) and few or many
end

MatchRewards.plural = plural

-- То же словами, для надписи при входе. Первой строкой — ближайшая награда за печати (отчёт dot 348). Дни и недели считаются по UTC, поэтому «завтра» не пишем: у игрока оно могло уже наступить (отчёт dot 497).
function MatchRewards.goalText(data, now)
	local g = MatchRewards.goals(data, now)
	local text = ""
	local item, free = MatchRewards.nextPaid(data), MatchRewards.nextFree(data)
	if free and free.atMatch - data.stats.matches <= 1 and not MatchRewards.canClaim(data) then
		text = ("За следующий матч: %s.\n"):format(free.name) -- бесплатная ближе, чем накопить печати (отчёт dot 358)
	elseif item then
		local lack = item.price - (data.currencies.seals or 0)
		text = lack <= 0 and ("Можно взять в «Инвентаре»: %s.\n"):format(item.name)
			or ("До награды %d %s: %s.\n"):format(lack, plural(lack, "печать", "печати", "печатей"), item.name)
	end
	text ..= g.firstToday and ("Сегодня: +%d печатей за первый матч."):format(MatchRewards.FIRST_OF_DAY)
		or ("+%d печатей за первый матч нового дня."):format(MatchRewards.FIRST_OF_DAY)
	if g.weekIn then
		text ..= ("\nНаграда недели, +%d печатей: через %d %s."):format(g.weekBonus, g.weekIn, plural(g.weekIn, "матч", "матча", "матчей"))
	end
	return text
end

-- Печатей уже хватает на следующую награду пути?
function MatchRewards.canClaim(data)
	local item = MatchRewards.nextPaid(data)
	return item ~= nil and (data.currencies.seals or 0) >= item.price
end

-- Этот матч уже записан (награда выдана)?
function MatchRewards.isSeen(data, matchKey)
	local seen = data.rewards and data.rewards.seen
	if type(seen) ~= "table" or type(matchKey) ~= "string" or matchKey == "" then
		return false
	end
	return table.find(seen, matchKey) ~= nil
end

-- Итог законченного матча: записывает статистику, начисляет печати и бесплатные награды пути.
-- matchKey — уникальный ключ матча (сервер и номер матча): одна и та же запись дважды ничего не даёт.
-- result "left" (вышел до конца) идёт только в счётчик выходов и ничего не приносит.
-- Возвращает итог для карточки или nil, если этот матч уже записан.
-- tutorial = true: это учебный матч против бота; первое его завершение даёт ещё TUTORIAL печатей.
function MatchRewards.grantMatch(data, result, mode, now, matchKey, race, tutorial)
	local r = rewardsOf(data)
	if type(matchKey) == "string" and matchKey ~= "" then
		for _, k in ipairs(r.seen) do
			if k == matchKey then
				return nil
			end
		end
		table.insert(r.seen, matchKey)
		while #r.seen > MatchRewards.SEEN_MAX do
			table.remove(r.seen, 1)
		end
	end
	local counted = Schema.recordMatch(data, result, mode, now)
	local out = { result = result, lines = {}, seals = 0, unlocked = {} }
	if result == "left" then
		out.summary = MatchRewards.summary(data)
		return out
	end
	-- в строку итога идёт то, что реально прибавилось (у потолка печатей это меньше начисленного)
	local function add(text, amount)
		if amount and amount > 0 then
			local before = data.currencies.seals or 0
			local after = Schema.addCurrency(data, "seals", amount) or before
			local got = after - before
			if got > 0 then
				out.seals += got
				table.insert(out.lines, { text = text, amount = got })
			end
		end
	end
	local words = { win = "За победу", lose = "За матч", draw = "За ничью" }
	add(words[result] or "За матч", MatchRewards.SEALS[result] or MatchRewards.SEALS.lose)
	if tutorial and not r.tutorialPaid then
		r.tutorialPaid = true
		add("Учебный матч", MatchRewards.TUTORIAL) -- и тому, кто закрыл подсказки, но доиграл бой
	end
	if counted.firstOfDay then
		add("Первый матч дня", MatchRewards.FIRST_OF_DAY)
	end
	local key = tostring(counted.weekMatches)
	local bonus = MatchRewards.WEEK_BONUS[key]
	if bonus and not r.weekClaimed[key] then
		r.weekClaimed[key] = true
		add(key .. "-й матч недели", bonus)
	end
	for _, item in ipairs(MatchRewards.Track) do
		if item.atMatch and data.stats.matches >= item.atMatch and not MatchRewards.has(data, item.id) then
			table.insert(out.unlocked, give(data, item, race))
		end
	end
	out.summary = MatchRewards.summary(data)
	return out
end

-- Взять следующую награду за печати. Брать можно только следующую по очереди.
-- Возвращает true, надпись открытого; или false, причина для игрока.
function MatchRewards.claim(data, itemId, race)
	local item = MatchRewards.nextPaid(data)
	if not item then
		return false, "Все награды пути уже собраны."
	end
	if item.id ~= itemId then
		return false, "Эту награду пока взять нельзя."
	end
	if not Schema.spendCurrency(data, "seals", item.price) then
		return false, "Не хватает печатей."
	end
	return true, give(data, item, race)
end

return MatchRewards
