-- ModuleScript "ArmyAdvice" -> ReplicatedStorage.Shared
-- Подсказки к прокачке армии: как идёт бой на линиях, где главная проблема и что даст каждый боец.
-- Чистая логика без Instance (проверяет tests/armyadvice.luau), рисует её Client/ArmyChoice.
--
-- «Советуем» — не догадка, а замер: Config.Army.trials, его считает tests/armyvalue.luau. Прибавку силы по
-- формуле ArmyPower карточка нарочно не показывает: формула не знает дальности и скорости и спорит с замером
-- (знаменосец по ней сильнее лучницы, а в боях слабее).

local ArmyAdvice = {}

-- Зачем нужен боец: одна строка на карточке
ArmyAdvice.ROLE = {
	Spear = "Стоит впереди и держит удар, пока стреляют лучницы",
	Archer = "Бьёт издалека из-за спин копейщиков",
	Cavalry = "Быстрее всех, но добегает до врага первым и дерётся один",
	Siege = "Ломает башни издалека, в бою с солдатами слабое",
	banner = "Копейщик со знаменем: свои рядом бьют на 10% сильнее",
	veterans = "Рекруты, которые уже выходят в волне, станут рангом II",
	legend = "Самый сильный боец, но один на волну: линии по очереди",
}
-- кого бьёт боец с бонусом, дательный падеж
local AGAINST = { Spear = "копейщикам", Archer = "лучницам", Cavalry = "всадникам", Siege = "осадным орудиям" }

-- Выбранные варианты одной строкой: «2121» — уровни 2, 3, 4, 5. Таблица с номерами от 2 по сети
-- доходит не всегда (первого номера в ней нет), строка доходит как есть.
function ArmyAdvice.packPicks(picks, level)
	local out = {}
	for lv = 2, level do
		table.insert(out, tostring(picks[lv] or 1))
	end
	return table.concat(out)
end

-- ArmyPower — модуль силы армий, Army — Army.new(Config)
function ArmyAdvice.new(Config, ArmyPower, Army)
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

	-- Сколько бойцов каждого класса выходит за одну волну на все линии
	function M.count(st)
		local count = {}
		for _, u in ipairs(Army.wave(st, 1)) do
			count[u.class] = (count[u.class] or 0) + 1
		end
		return count
	end

	-- Карточки уровня level: { name, class, veterans, role, amount, versus, wins, best }
	-- wins — в скольких пробных боях этот вариант лучше другого (Config.Army.trials), best — советуем его;
	-- enemy — армия врага (M.stateOf) или nil
	function M.options(level, enemy)
		local lv = A.levels[level]
		if not lv then
			return {}
		end
		local foe = enemy and M.count(enemy) or nil
		local trials = A.trials and A.trials[level]
		local list = {}
		for i, o in ipairs(lv.options) do
			local add = o.add
			local card = {
				name = o.name,
				class = add and add.class or nil,
				veterans = o.veterans == true,
				wins = trials and trials[i] or nil,
				best = trials ~= nil and trials[i] > trials[3 - i],
			}
			if o.veterans then
				card.role = ArmyAdvice.ROLE.veterans
				card.amount = "Вся волна"
			elseif add.rotate then
				card.role = ArmyAdvice.ROLE.legend
				card.amount = "+1 на волну"
			else
				card.role = add.banner and ArmyAdvice.ROLE.banner or ArmyAdvice.ROLE[add.class]
				card.amount = "+1 на каждую линию"
			end
			local target = add and Config.Classes[add.class].strongVs
			if target then
				local n = foe and foe[target] or 0
				card.versus = string.format("Урон ×%s по %s", (string.gsub(tostring(Config.CounterMult), "%.", ",")), AGAINST[target])
					.. (foe and (n > 0 and string.format(", у врага их %d", n) or ", у врага их нет") or "")
			elseif add and add.class == "Siege" then
				card.versus = string.format("Урон ×%d по башням и воротам", Config.Classes.Siege.buildingMult)
			end
			list[i] = card
		end
		return list
	end

	-- Картина боя по линиям. lanes[линия] = { сила стороны 1, сила стороны 2 } (сводка Intel),
	-- myTowers и enemyTowers — доля прочности башен линии (0 — пали все).
	-- Возвращает линии { mine, theirs, share, leader } и problem = { lane, kind, text }:
	--   hold — враг давит; open — наши ворота открыты; stuck — мы сильнее, но стоят башни; even — ровно; calm — бойцов нет
	function M.battle(side, lanes, myTowers, enemyTowers)
		local out, enemy = {}, 3 - side
		local worst, worstScore, push, pushScore, any = nil, 0, nil, 0, false
		for lane = 1, 3 do
			local pair = lanes and lanes[lane] or { 0, 0 }
			local mine, theirs = pair[side] or 0, pair[enemy] or 0
			local share, leader = ArmyPower.share(mine, theirs), ArmyPower.leader(mine, theirs)
			out[lane] = { mine = mine, theirs = theirs, share = share, leader = leader }
			any = any or mine + theirs > 0
			local my, their = myTowers and myTowers[lane] or 1, enemyTowers and enemyTowers[lane] or 1
			if leader < 0 then
				local score = (1 - share) + (1 - my) -- чем сильнее перевес врага и слабее наши башни, тем важнее линия
				if score > worstScore then
					worst, worstScore = lane, score
				end
			elseif leader > 0 and their > 0 then
				local score = share + (1 - their)
				if score > pushScore then
					push, pushScore = lane, score
				end
			end
		end
		local WHERE = { "на верхней линии", "в центре", "на нижней линии" }
		local problem
		if worst then
			local my = myTowers and myTowers[worst] or 1
			if my <= 0 then
				problem = { kind = "open", lane = worst, text = "Враг давит " .. WHERE[Config.lanePlace(worst, side)] .. ", и башен там уже нет" }
			else
				problem = { kind = "hold", lane = worst,
					text = string.format("Враг давит %s, ваши башни там: %d%%", WHERE[Config.lanePlace(worst, side)], math.floor(my * 100 + 0.5)) }
			end
		elseif push then
			problem = { kind = "stuck", lane = push, text = string.format("Вы давите %s, мешают башни врага: %d%%", WHERE[Config.lanePlace(push, side)],
				math.floor((enemyTowers and enemyTowers[push] or 1) * 100 + 0.5)) }
		elseif any then
			problem = { kind = "even", text = "Силы на линиях равны: новый уровень даст перевес" }
		else
			problem = { kind = "calm", text = "На линиях пока нет бойцов" }
		end
		return out, problem
	end

	return M
end

return ArmyAdvice
