-- ModuleScript "ArmyAdvice" -> ReplicatedStorage.Shared
-- Подсказки к прокачке армии: как идёт бой на линиях, где главная проблема и что изменит каждое решение.
-- Чистая логика без Instance (проверяет tests/armyadvice.luau), рисует её Client/ArmyChoice.
--
-- Совета, какое решение лучше, нарочно нет: игрок видит последствия каждого и решает сам. Сила считается той же
-- формулой, что полоса «мы против них» и мини-карта (ArmyPower): здоровье бойцов волны и их урон в секунду.

local ArmyAdvice = {}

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

	-- Волна армии в числах: power — сила как на мини-карте, hp — здоровье, dmg — урон по бойцам в секунду
	-- (near — вблизи, far — издали), siege — урон по башням в секунду
	function M.measure(st, waveIndex)
		local mult, siegeMult = Army.multiplier(st), Army.siegeMult(st)
		local r = { hp = 0, dmg = 0, near = 0, far = 0, siege = 0 }
		for _, u in ipairs(Army.wave(st, waveIndex or 1)) do
			local cls = Config.Classes[u.class]
			local k = Config.Ranks[u.rank].mult * mult
			local dps = cls.dmg * k * u.dmg / cls.cooldown
			r.hp += cls.hp * k * u.hp
			r.dmg += dps
			local reach = cls.range > 6 and "far" or "near"
			r[reach] += dps
			r.siege += dps * cls.buildingMult * u.building * siegeMult
		end
		r.power = ArmyPower.of(r.hp, r.dmg)
		return r
	end

	-- Башни стороны целиком: доля прочности сейчас и после починки. fractions — доля по линиям,
	-- alive[линия][1..4] — какие башни целы (сводка Intel): павшие починка не поднимает.
	local function towers(fractions, alive, repair)
		local now, after = 0, 0
		for lane = 1, 3 do
			local f = fractions and fractions[lane] or 1
			local n = 0
			for i = 1, 4 do
				if f > 0 and (not alive or alive[lane][i]) then
					n += 1
				end
			end
			now += f / 3
			after += math.max(f, math.min(n / 4, f + (repair or 0) * n / 4)) / 3
		end
		return math.floor(now * 100 + 0.5), math.floor(after * 100 + 0.5)
	end

	-- Три карточки уровня level: что изменит каждое решение. mine и enemy — армии сторон сейчас (M.stateOf).
	-- Карточка: name, style, icon, text, term — надолго ли; power = { сейчас, станет } — наша доля силы против волны
	-- врага в процентах; hp, near, far, siege — прибавка к своей волне в процентах; towers = { сейчас, станет }
	function M.options(level, mine, enemy, myTowers, myAlive)
		local lv = A.levels[level]
		if not lv then
			return {}
		end
		local now, foe = M.measure(mine), M.measure(enemy or Army.newState(1))
		local list = {}
		for i, o in ipairs(lv.options) do
			local st = Army.newState(1)
			st.level, st.picks, st.since = level, table.clone(mine.picks), { [level] = 0 }
			st.picks[level] = i
			local new = M.measure(st)
			local function gain(key)
				return math.floor((new[key] / now[key] - 1) * 100 + 0.5)
			end
			local t0, t1 = towers(myTowers, myAlive, o.repair)
			list[i] = {
				name = o.name, style = o.style, icon = o.icon, text = o.text,
				term = o.rush and string.format("Подмога на %d волны", o.rush.waves) or o.repair and "Починка сразу, один раз" or "Навсегда",
				power = { (ArmyPower.percent(now.power, foe.power)), (ArmyPower.percent(new.power, foe.power)) },
				hp = gain("hp"), near = gain("near"), far = gain("far"), siege = gain("siege"),
				towers = { t0, t1 },
			}
		end
		return list
	end

	-- Картина боя по линиям. lanes[линия] = { сила стороны 1, сила стороны 2 } (сводка Intel),
	-- myTowers и enemyTowers — доля прочности башен линии (0 — пали все).
	-- Возвращает линии { mine, theirs, share, leader, percent } и problem = { lane, kind, text }:
	--   hold — враг давит; open — наши ворота открыты; stuck — мы сильнее, но стоят башни; even — ровно; calm — бойцов нет
	function M.battle(side, lanes, myTowers, enemyTowers)
		local out, enemy = {}, 3 - side
		local worst, worstScore, push, pushScore, any = nil, 0, nil, 0, false
		for lane = 1, 3 do
			local pair = lanes and lanes[lane] or { 0, 0 }
			local mine, theirs = pair[side] or 0, pair[enemy] or 0
			local share, leader = ArmyPower.share(mine, theirs), ArmyPower.leader(mine, theirs)
			out[lane] = { mine = mine, theirs = theirs, share = share, leader = leader, percent = (ArmyPower.percent(mine, theirs)) }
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
