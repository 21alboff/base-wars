-- ModuleScript "BotSkills" -> ReplicatedStorage.Shared
-- Способности героя-бота (решение ilias: у классов разные способности, и боты ими тоже пользуются).
-- Бот выбирает варианты Q, W и пассивную E своего класса, когда они открываются, как игрок
-- (Config.HeroClasses.unlock), и применяет активные по их перезарядке, пока рубит кэмп.
-- Скорость зачистки кэмпа считает BotBrain: здесь только выбор и очередь применений для вида.
-- Чистые функции, проверяет tests/botskills.luau.

local BotSkills = {}

function BotSkills.new(Config, HeroLevels)
	local HC = Config.HeroClasses
	local Levels = HeroLevels.new(Config)
	local M = {}

	local VARIANTS = { "A", "B", "C" }

	-- Дополнить выбор: picked = { Q = "A", ... } — уже выбранные варианты. rand(n) -> 1..n
	function M.pick(class, level, picked, rand)
		rand = rand or math.random
		local cls = HC[class]
		if not cls then
			return picked
		end
		for _, slot in ipairs({ "Q", "W", "E" }) do
			if not picked[slot] and Levels.rank(slot, level) > 0 then
				local options = {}
				for _, v in ipairs(VARIANTS) do
					if cls[slot][v] then
						table.insert(options, v)
					end
				end
				picked[slot] = options[rand(#options)]
			end
		end
		return picked
	end

	-- Какую способность применить сейчас: готовая активная (Q или W), у которой прошла перезарядка.
	-- ready = { Q = время, W = время } — с какого момента готова. Возвращает слот, настройки и перезарядку.
	function M.next(class, level, picked, ready, now)
		for _, slot in ipairs({ "W", "Q" }) do -- вторая сильнее: сначала она
			local v = picked[slot]
			local rank = Levels.rank(slot, level)
			if v and rank > 0 and now >= (ready[slot] or 0) then
				local sk = Levels.skill(class, slot, v)
				local cd = Levels.byRank(sk.cooldown, rank)
				return slot, sk, cd
			end
		end
		return nil
	end

	return M
end

return BotSkills
