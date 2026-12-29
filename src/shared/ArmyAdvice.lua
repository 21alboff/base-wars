-- ModuleScript "ArmyAdvice" -> ReplicatedStorage.Shared
-- Прокачка армии: три шкалы (урон по врагам, урон по зданиям, прочность) у нас и у врага и что даст каждое из трёх
-- решений. Чистая логика без Instance (проверяет tests/armyadvice.luau), рисует её Client/ArmyChoice.
-- Готового совета нет: игрок видит очки врага и решает, чем ответить.

local ArmyAdvice = {}

ArmyAdvice.ORDER = { "damage", "building", "armor" }
-- name — подпись шкалы, does — что она даёт
ArmyAdvice.SCALES = {
	damage = { name = "Урон по врагам", icon = "sword", short = "по врагам", does = "Сильнее бьём бойцов" },
	building = { name = "Урон по зданиям", icon = "tower", short = "по зданиям", does = "Быстрее ломаем башни" },
	armor = { name = "Прочность", icon = "sk_shield", short = "прочность", does = "Гасит усиленный урон" },
}
-- Бойцы, о первом выходе которых говорит новость: самые заметные впереди. Ключ — класс и облик (Army.look)
local ARRIVALS = {
	{ "Cavalry3", "гиганты" }, { "Cavalry1", "конница" }, { "Cavalry2", "тяжёлая конница" }, { "Siege1", "осадные орудия" },
	{ "Spear2", "тяжёлая пехота" }, { "Archer2", "тяжёлые стрелки" },
}

-- Кто из новых бойцов стороны side впервые вышел с волной: «гиганты и осадные орудия» или nil. units — бойцы на поле, seen —
-- кто уже выходил, пополняется здесь. Смотрим на поле, а не на уровень армии: волна выходит до 40 секунд позже уровня,
-- а на занятой линии новому бойцу может не хватить места (отчёт dot 374).
function ArmyAdvice.arrived(units, side, seen)
	local now, names = {}, {}
	for _, u in ipairs(units) do
		if u.side == side and u.wave then
			now[u.class .. (u.look or 1)] = true
		end
	end
	for _, a in ipairs(ARRIVALS) do
		if now[a[1]] and not seen[a[1]] then
			seen[a[1]] = true
			table.insert(names, a[2])
		end
	end
	local last = table.remove(names)
	return last and (#names > 0 and table.concat(names, ", ") .. " и " or "") .. last or nil
end

local UNITS = { Archer = "лучница", Spear = "копейщик", Cavalry = "всадник", Siege = "орудие" }

-- Выбранные варианты одной строкой: «2121» — уровни 2, 3, 4, 5. Таблица с номерами от 2 по сети
-- доходит не всегда (первого номера в ней нет), строка доходит как есть.
function ArmyAdvice.packPicks(picks, level)
	local out = {}
	for lv = 2, level do
		table.insert(out, tostring(picks[lv] or 1))
	end
	return table.concat(out)
end

-- Золото вклада для надписи: целое без дробной части, доля — с одним знаком
function ArmyAdvice.gold(n)
	return (string.gsub(string.format("%g", math.floor((n or 0) * 10 + 0.5) / 10), "%.", ","))
end

-- 2 на 2: чьё решение возьмут, если голоса разойдутся (правило — Army.winningOption). mine и mate — сколько золота
-- сдали игрок и напарник с прошлого решения. Возвращает короткую строку и строку с числами.
function ArmyAdvice.contest(mine, mate)
	if mine == mate then
		return "Спор: та, что левее", "При споре берём ту, что левее: с прошлого уровня вы сдали поровну"
	end
	local me = mine > mate
	local short = me and "Спор решаете вы" or "Спор решит напарник"
	return short, string.format("%s: с прошлого уровня вы сдали %s, напарник %s", short, ArmyAdvice.gold(mine), ArmyAdvice.gold(mate))
end

-- Совет отстающей стороне в начале хода (отчёт dot 234): сколько золота до уровня армии и какой кэмп его даёт.
-- o: level и enemyLevel — уровни армий, hp и enemyHp — доли прочности построек, treasury, nextPrice,
-- pocket — золото в кармане игрока, matePocket — в карманах напарников (отчёт dot 288), heroLevel — его уровень, camps = { { name, gold, rec } } — живые кэмпы своей стороны. Не отстаёт — nil.
ArmyAdvice.BEHIND_HP = 0.15
function ArmyAdvice.behind(o)
	if not o.nextPrice or (o.level >= o.enemyLevel and o.enemyHp - o.hp < ArmyAdvice.BEHIND_HP) then
		return nil
	end
	local pocket, mate = o.pocket or 0, o.matePocket or 0
	local left = o.nextPrice - o.treasury -- не хватает в казне
	local need = math.ceil(left - pocket - mate)
	if left <= 0 then
		return nil
	elseif pocket >= left then
		return string.format("Враг впереди. Золота в кармане хватит на %d уровень армии: несите его на базу.", o.level + 1)
	elseif need <= 0 then
		return string.format(pocket > 0 and "Враг впереди. Вдвоём золота уже хватит на %d уровень армии: несите его на базу."
			or "Враг впереди. У напарника уже есть золото на %d уровень армии.", o.level + 1)
	end
	-- самый скромный кэмп по силам, которого хватит; не хватает ни одного — самый щедрый
	local best
	for _, c in ipairs(o.camps) do
		if c.rec <= o.heroLevel + 1 then
			local enough, bestEnough = c.gold >= need, best and best.gold >= need
			if not best or (enough and (not bestEnough or c.gold < best.gold)) or (not enough and not bestEnough and c.gold > best.gold) then
				best = c
			end
		end
	end
	local text = string.format(mate > 0 and "Враг впереди. До %d уровня армии вам вдвоём ещё %d золота"
		or pocket > 0 and "Враг впереди. До %d уровня армии ещё %d золота сверх кармана" or "Враг впереди. До %d уровня армии %d золота", o.level + 1, need)
	return best and string.format("%s, лагерь «%s»: +%d.", text, best.name, best.gold) or (text .. ".")
end

-- Army — Army.new(Config)
function ArmyAdvice.new(Config, Army)
	local A = Config.Army
	local M = {}

	-- Армия по уровню и строке выборов
	function M.stateOf(level, packed)
		local st = Army.newState(1)
		st.level = level
		for i = 1, #(packed or "") do
			st.picks[i + 1] = tonumber(string.sub(packed, i, i))
		end
		return st
	end

	-- Три шкалы по порядку: { key, name, icon, short, mine, theirs }; short — подпись под числом на экране боя (ArmyScore)
	function M.scales(mine, enemy)
		local my, their = Army.scales(mine), Army.scales(enemy or Army.newState(1))
		local scales = {}
		for i, key in ipairs(ArmyAdvice.ORDER) do
			local s = ArmyAdvice.SCALES[key]
			scales[i] = { key = key, name = s.name, icon = s.icon, short = s.short, mine = my[key], theirs = their[key] }
		end
		return scales
	end

	-- Окно выбора уровня level. mine и enemy — армии сторон сейчас (M.stateOf), enemyTowers — доля прочности
	-- башен врага по линиям. Возвращает:
	--   scales — три шкалы (M.scales);
	--   options — три карточки: { name, icon, scale, scaleName, text, from, to, facts, option }; facts — чему она
	--     противостоит у врага, option — само решение из Config (для CardStage). Лучшую карточку окно не выделяет:
	--     подсказка превращала бы решение в автовыбор (ilias);
	--   focus — строка о том, что враг развивает сильнее всего
	function M.view(level, mine, enemy, enemyTowers)
		local my, their = Army.scales(mine), Army.scales(enemy or Army.newState(1))
		local scales, options = M.scales(mine, enemy), {}
		local towers = 0
		for lane = 1, 3 do
			towers += (enemyTowers and enemyTowers[lane] or 1) / 3
		end
		for i, o in ipairs(A.levels[level] and A.levels[level].options or {}) do
			local scale, facts = ArmyAdvice.SCALES[o.scale], nil
			if o.scale == "damage" then
				facts = string.format("Прочность врага: %d", their.armor)
			elseif o.scale == "armor" then
				facts = string.format("Урон врага: %d", their.damage)
			else
				facts = string.format("Башни врага: %d%%", math.floor(towers * 100 + 0.5))
			end
			local text = scale.does
			if o.add then
				text = string.format("+1 %s%s на линию", UNITS[o.add.class], o.add.rank > 1 and " " .. Config.Ranks[o.add.rank].roman or "")
			end
			options[i] = { name = o.name, icon = o.icon, scale = o.scale, scaleName = scale.name, text = text,
				from = my[o.scale], to = my[o.scale] + 1, facts = facts, option = o }
		end
		-- что враг развил сильнее всего: одна шкала, две поровну или все три
		local most, names = math.max(their.damage, their.building, their.armor), {}
		for _, key in ipairs(ArmyAdvice.ORDER) do
			if their[key] == most then
				table.insert(names, ({ damage = "урон по врагам", building = "урон по зданиям", armor = "прочность" })[key])
			end
		end
		local focus = most == 0 and "Враг ещё ничего не усилил"
			or #names == 3 and "Враг развивает армию ровно"
			or #names == 2 and string.format("Враг развил %s и %s: по %d", names[1], names[2], most)
			or string.format("Враг сильнее всего развил %s: %d", names[1], most)
		return { scales = scales, options = options, focus = focus }
	end

	return M
end

return ArmyAdvice
