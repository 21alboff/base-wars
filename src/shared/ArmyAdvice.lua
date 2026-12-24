-- ModuleScript "ArmyAdvice" -> ReplicatedStorage.Shared
-- Прокачка армии: три шкалы (урон по врагам, урон по зданиям, прочность) у нас и у врага и что даст каждое из трёх
-- решений. Чистая логика без Instance (проверяет tests/armyadvice.luau), рисует её Client/ArmyChoice.
-- Готового совета нет: игрок видит очки врага и решает, чем ответить.

local ArmyAdvice = {}

ArmyAdvice.ORDER = { "damage", "building", "armor" }
-- name — подпись шкалы, does — что она даёт
ArmyAdvice.SCALES = {
	damage = { name = "Урон по врагам", does = "Сильнее бьём бойцов" },
	building = { name = "Урон по зданиям", does = "Быстрее ломаем башни" },
	armor = { name = "Прочность", does = "Гасит урон бойцов врага" },
}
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
		return "При споре берём левую", "При споре берём карточку левее: вклад в казну равный"
	end
	local me = mine > mate
	return me and "Спор решаете вы" or "Спор решит напарник",
		string.format("При споре %s: вы сдали %s золота, напарник %s", me and "решаете вы" or "решит напарник", ArmyAdvice.gold(mine), ArmyAdvice.gold(mate))
end

-- Совет отстающей стороне в начале хода (отчёт dot 234): сколько золота до уровня армии и какой кэмп его даёт.
-- o: level и enemyLevel — уровни армий, hp и enemyHp — доли прочности построек, treasury, nextPrice,
-- pocket — золото в кармане игрока, heroLevel — его уровень, camps = { { name, gold, rec } } — живые кэмпы своей стороны. Не отстаёт — nil.
ArmyAdvice.BEHIND_HP = 0.15
function ArmyAdvice.behind(o)
	if not o.nextPrice or (o.level >= o.enemyLevel and o.enemyHp - o.hp < ArmyAdvice.BEHIND_HP) then
		return nil
	end
	local pocket = o.pocket or 0
	local need = math.ceil(o.nextPrice - o.treasury - pocket)
	if need <= 0 then
		return pocket > 0 and string.format("Враг впереди. Золота в кармане хватит на %d уровень армии: сдайте его в казну.", o.level + 1) or nil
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
	local text = string.format(pocket > 0 and "Враг впереди. С вашим карманом до %d уровня армии не хватает %d золота" or "Враг впереди. До %d уровня армии %d золота", o.level + 1, need)
	return best and string.format("%s, кэмп «%s» даёт %d.", text, best.name, best.gold) or (text .. ".")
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

	-- Окно выбора уровня level. mine и enemy — армии сторон сейчас (M.stateOf), enemyTowers — доля прочности
	-- башен врага по линиям. Возвращает:
	--   scales — три шкалы по порядку: { key, name, mine, theirs };
	--   options — три карточки: { name, icon, scale, scaleName, text, from, to, facts, alarm, option }; facts — чему она
	--     противостоит у врага, alarm — врагу здесь пока нечем ответить или он давит именно этим, option — само решение из Config (для CardStage);
	--   focus — строка о том, что враг развивает сильнее всего
	function M.view(level, mine, enemy, enemyTowers)
		local my, their = Army.scales(mine), Army.scales(enemy or Army.newState(1))
		local scales, options = {}, {}
		for i, key in ipairs(ArmyAdvice.ORDER) do
			scales[i] = { key = key, name = ArmyAdvice.SCALES[key].name, mine = my[key], theirs = their[key] }
		end
		local towers = 0
		for lane = 1, 3 do
			towers += (enemyTowers and enemyTowers[lane] or 1) / 3
		end
		for i, o in ipairs(A.levels[level] and A.levels[level].options or {}) do
			local scale, facts, alarm = ArmyAdvice.SCALES[o.scale], nil, false
			if o.scale == "damage" then
				facts, alarm = string.format("Прочность врага: %d", their.armor), their.armor > my.damage
			elseif o.scale == "armor" then
				facts, alarm = string.format("Урон врага: %d", their.damage), their.damage > my.armor
			else
				facts = string.format("Башни врага: %d%%", math.floor(towers * 100 + 0.5))
			end
			local text = scale.does
			if o.add then
				text = string.format("+1 %s%s на линию", UNITS[o.add.class], o.add.rank > 1 and " " .. Config.Ranks[o.add.rank].roman or "")
			end
			options[i] = { name = o.name, icon = o.icon, scale = o.scale, scaleName = scale.name, text = text,
				from = my[o.scale], to = my[o.scale] + 1, facts = facts, alarm = alarm, option = o }
		end
		local top, tie = nil, false
		for _, key in ipairs(ArmyAdvice.ORDER) do
			if not top or their[key] > their[top] then
				top, tie = key, false
			elseif their[key] == their[top] then
				tie = true
			end
		end
		local focus = their[top] == 0 and "Враг ещё ничего не усилил"
			or tie and "Враг развивает армию ровно"
			or string.format("Враг сильнее всего развил %s: %d", ({ damage = "урон по врагам", building = "урон по зданиям", armor = "прочность" })[top], their[top])
		return { scales = scales, options = options, focus = focus }
	end

	return M
end

return ArmyAdvice
