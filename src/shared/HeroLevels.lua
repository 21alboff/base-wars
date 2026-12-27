-- ModuleScript "HeroLevels" -> ReplicatedStorage.Shared
-- Уровень героя, меч и навыки класса по уровню. Чистые функции, их проверяет tests/herolevels.luau.

local HeroLevels = {}

function HeroLevels.new(Config)
	local L = Config.HeroLevels
	local HC = Config.HeroClasses
	local M = {}

	-- Уровень по опыту, 1..10
	function M.levelFor(xp)
		local lv = 1
		for i, need in ipairs(L.xp) do
			if xp >= need then
				lv = i + 1
			end
		end
		return lv
	end

	-- Сколько опыта нужно до следующего уровня: { сейчас, порог } или nil на потолке
	function M.progress(xp)
		local lv = M.levelFor(xp)
		local need = L.xp[lv]
		if not need then
			return nil
		end
		local from = L.xp[lv - 1] or 0
		return xp - from, need - from
	end

	-- Опыт за кэмп уровня level на ходу turn (Config.Creeps.earlyTurns). Вне матча хода нет — обычный.
	-- Один расчёт для игрока (Heroes/Creeps) и бота (BotBrain)
	function M.campXp(level, turn)
		local lv = Config.Creeps.levels[level]
		return turn and turn <= Config.Creeps.earlyTurns and lv.earlyXp or lv.xp
	end

	function M.maxHp(level, class)
		local hp = Config.Hero.hp + L.hpPerLevel * (level - 1)
		local c = class and HC[class]
		if c and c.hpMult then
			hp *= c.hpMult
		end
		return math.floor(hp + 0.5)
	end

	function M.swordDamage(level)
		return Config.Hero.swordDamage + L.damagePerLevel * (level - 1)
	end

	-- Меч по уровню: запись из Config.HeroLevels.swords и её номер
	function M.sword(level)
		local best, idx = L.swords[1], 1
		for i, s in ipairs(L.swords) do
			if level >= s.level then
				best, idx = s, i
			end
		end
		return best, idx
	end

	-- Имя оружия на экране: у мага посох, у Лиходея кинжал (отчёт dot 370)
	function M.weaponName(level, class)
		return M.sword(level).kind .. " " .. (HC[class] and HC[class].weaponWord or "меч")
	end

	-- Чем класс платит за способности: "mana", "souls" или nil (Лиходей: только перезарядка)
	function M.resource(class)
		return HC[class] and HC[class].resource
	end

	-- Полный запас на уровне героя; bonus — прибавка карточек (HeroUpgrades.totals)
	function M.maxResource(class, level, bonus)
		local kind = M.resource(class)
		if kind == "mana" then
			local mana = Config.Hero.mana
			return math.floor((mana.base + mana.perLevel * (level - 1)) * (mana.classMult[class] or 1) + 0.5) + (bonus and bonus.mana or 0)
		elseif kind == "souls" then
			return Config.Hero.souls.max + (bonus and bonus.souls or 0)
		end
		return 0
	end

	-- Цена способности slot ("Q" или "W")
	function M.skillCost(class, slot)
		local kind = M.resource(class)
		return kind and Config.Hero[kind].cost[slot] or 0
	end

	-- «30 маны», «1 душа», «2 души», «5 душ»; у Лиходея nil
	function M.costText(class, slot)
		local kind, n = M.resource(class), M.skillCost(class, slot)
		if not kind or n == 0 then
			return nil
		elseif kind == "mana" then
			return n .. " маны"
		end
		local tail, tens = n % 10, n % 100
		local many = tail == 0 or tail > 4 or (tens > 10 and tens < 15)
		return n .. (many and " душ" or tail == 1 and " душа" or " души")
	end

	-- Ранг навыка slot ("Q","W","E","R") на уровне героя: 0 — ещё закрыт
	function M.rank(slot, level)
		local r = 0
		for _, at in ipairs(HC.ranks[slot]) do
			if level >= at then
				r += 1
			end
		end
		return r
	end

	-- Настройки навыка класса: вариант A/B. У R варианта нет (всегда A).
	function M.skill(class, slot, variant)
		local c = HC[class]
		if not c or not c[slot] then
			return nil
		end
		return c[slot][variant or "A"] or c[slot].A
	end

	-- Значение, которое зависит от ранга: таблица по рангам или одно число
	function M.byRank(value, rank)
		if type(value) == "table" then
			return value[math.clamp(rank, 1, #value)]
		end
		return value
	end

	return M
end

return HeroLevels
