-- ModuleScript "LevelUpRules" -> ReplicatedStorage.Shared
-- Показ опыта и нового уровня по ролику ilias 22.12: полоска наполняется плавно, замирает полной и светится,
-- потом взрыв и показ прибавки. Настоящий уровень сервер даёт сразу, здесь только то, что видит игрок.
-- Чистые функции, их проверяет tests/levelup.luau.

local LevelUpRules = {}

LevelUpRules.CHARGE = 0.45 -- сколько секунд полная полоска светится до взрыва
LevelUpRules.DRAIN = 0.35 -- за сколько полоска после взрыва стекает к опыту нового уровня
LevelUpRules.SHOW = 1.35 -- сколько после взрыва надпись с прибавкой держит окно выбора усиления закрытым
LevelUpRules.NEWS = 0.75 -- и на сколько дольше, если открылась способность или новый меч
LevelUpRules.LATE = 1.6 -- шарики не долетели за это время: опыт в полоске появляется без них
LevelUpRules.FILL = 1.8 -- полосок в секунду: скорость, с которой цвет догоняет белый край

function LevelUpRules.new(Config, HeroLevels)
	local Levels = HeroLevels.new(Config)
	local HL, HC = Config.HeroLevels, Config.HeroClasses
	local M = {}

	-- Состояние показа: arrived — опыт, который уже долетел до полоски, shown — до чего дошёл цвет
	function M.start(xp)
		return { arrived = xp, shown = xp, level = Levels.levelFor(xp), phase = "idle", t = 0 }
	end

	local function bounds(level)
		return HL.xp[level - 1] or 0, HL.xp[level]
	end

	-- Шаг времени. Возвращает "charge" (полоска полна) или "burst", старый уровень, новый уровень
	function M.step(s, dt)
		if s.phase == "charge" then
			s.t += dt
			if s.t < LevelUpRules.CHARGE then
				return nil
			end
			local old = s.level
			s.level = Levels.levelFor(s.arrived) -- сразу два уровня — один праздник
			s.phase, s.t = "drain", 0
			return "burst", old, s.level
		elseif s.phase == "drain" then
			s.t += dt
			if s.t >= LevelUpRules.DRAIN then
				s.phase, s.t = "idle", 0
				s.shown = bounds(s.level)
			end
			return nil
		end
		local from, to = bounds(s.level)
		if not to then
			s.shown = s.arrived
			return nil
		end
		if s.shown < s.arrived then
			s.shown = math.min(s.arrived, to, s.shown + (to - from) * LevelUpRules.FILL * dt)
		end
		if s.shown >= to then
			s.shown = to
			s.phase, s.t = "charge", 0
			return "charge"
		end
		return nil
	end

	-- Что рисовать: заливка 0..1, белый край 0..1, свечение 0..1, опыт и порог числом (nil на 10 уровне)
	function M.bar(s)
		local from, to = bounds(s.level)
		if s.phase == "charge" then
			return 1, 1, math.min(1, s.t / LevelUpRules.CHARGE), to - from, to - from
		end
		local need = to and to - from
		if s.phase == "drain" then
			local k = math.min(1, s.t / LevelUpRules.DRAIN)
			return need and 1 - k or 1, k < 0.4 and 1 or 0, 1 - k, need and 0, need
		end
		if not need then
			return 1, 1, 0
		end
		local cur = math.floor(s.shown - from + 0.5)
		return (s.shown - from) / need, math.clamp((s.arrived - from) / need, 0, 1), 0, cur, need
	end

	function M.idle(s)
		return s.phase == "idle" and s.shown == s.arrived
	end

	-- Сколько шариков вылетает за опыт
	function M.orbs(xp, lite)
		local count = math.clamp(math.floor(xp / 14 + 0.5), 4, 12)
		return lite and math.ceil(count / 2) or count
	end

	-- Что открылось за эти уровни: способность, новое оружие (или nil)
	function M.news(old, new, class)
		local list = {}
		for _, o in ipairs({ { "W", "вторая способность" }, { "E", "пассивная способность" } }) do
			local at = HC.ranks[o[1]][1]
			if old < at and new >= at then
				table.insert(list, o[2])
			end
		end
		local before, after = Levels.sword(old), Levels.sword(new)
		if before ~= after then
			table.insert(list, Levels.weaponName(new, class))
		end
		return #list > 0 and table.concat(list, ", ") or nil
	end

	-- Сколько надпись на экране: с новинкой дольше, её надо успеть прочесть
	function M.hold(old, new)
		return LevelUpRules.SHOW + (M.news(old, new) and LevelUpRules.NEWS or 0)
	end

	-- Награда за уровень: прибавка удара и здоровья (те же числа, что считает сервер) и что открылось
	function M.reward(old, new, class, swordMult)
		local c = HC[class]
		local mult = (swordMult or 1) * (c and c.weapon and c.weapon.mult or 1)
		return {
			damage = math.floor((Levels.swordDamage(new) - Levels.swordDamage(old)) * mult + 0.5),
			hp = Levels.maxHp(new, class) - Levels.maxHp(old, class),
			news = M.news(old, new, class),
		}
	end

	return M
end

return LevelUpRules
