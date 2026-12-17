-- ModuleScript "HeroMotion" -> ReplicatedStorage.Shared
-- Движение героя глазами сервера: подтверждение спринта и «падающего удара».
-- Спринт и выносливость считает клиент (HeroCombat.client.lua), а сервер ведёт свой учёт по тому,
-- как герой на самом деле перемещался: сколько секунд подряд он бежал быстрее шага и сколько
-- выносливости на это ушло. Удар с разбега и удар в падении засчитываются, только если сервер это видел.
-- Здесь только правила на числах, без Roblox: их проверяет tests/security.luau.

local HeroMotion = {}

-- Допуски на задержку сети: честный игрок не должен заметить проверки
HeroMotion.Tuning = {
	step = 0.1, -- как часто сервер снимает положение героя
	window = 0.8, -- скорость считаем по пути за столько секунд: позиции от клиента приходят рывками,
	--               и по одному замеру шаг легко принять за бег
	sprintShare = 0.5, -- бег быстрее шага на половину прибавки спринта — уже спринт
	runSlack = 0.6, -- серверу хватает такой доли Config.Hero.sprintAfter
	staminaSlack = 1.25, -- запас выносливости на сервере больше клиентского
	gap = 0.35, -- столько секунд медленнее порога, и разбег обнуляется
	teleport = 4, -- скачок быстрее шага в столько раз — перенос, а не бег
	fallDrop = 0.5, -- герой ниже высшей точки прыжка на столько — падает
	apexFrom = 0.2, -- около высшей точки (столько секунд в воздухе) удар тоже засчитываем:
	apexTo = 0.6, --   сервер видит прыжок с опозданием
}

function HeroMotion.new(Config)
	local H = Config.Hero
	local SP = H.sprint
	local T = HeroMotion.Tuning
	local M = {}

	-- Класс героя только из списка Config.HeroClasses.order: в той же таблице лежат служебные поля
	-- (order, unlock, ranks, keys, maxSkeletons), и ни одно из них не должно стать классом.
	function M.classOf(id)
		if type(id) ~= "string" then
			return nil
		end
		for _, c in ipairs(Config.HeroClasses.order) do
			if c == id then
				return Config.HeroClasses[c]
			end
		end
		return nil
	end

	-- Новый учёт движения (при появлении героя)
	function M.newTrack(staminaMult)
		return {
			trail = {}, -- последние замеры { t, x, z } за окно T.window
			speed = 0,
			runTime = 0,
			stamina = SP.stamina * (staminaMult or 1) * T.staminaSlack,
			lastFast = -math.huge,
			vy = 0,
		}
	end

	-- Очередной замер. s = { now, dt, x, y, z, walk (скорость шага с прибавками), staminaMult, knocked, inAir }
	function M.track(m, s)
		local full = SP.stamina * (s.staminaMult or 1) * T.staminaSlack
		local fast = false
		if m.x and s.dt > 0 then
			local dx, dz = s.x - m.x, s.z - m.z
			local speed = math.sqrt(dx * dx + dz * dz) / s.dt
			m.vy = (s.y - m.y) / s.dt
			if speed > s.walk * T.teleport or s.knocked then
				m.speed = 0 -- перенос к алтарю или отброс: это не бег
				m.runTime = 0
				table.clear(m.trail)
			else
				-- средняя скорость по пути за окно: рывки сети сглаживаются, а шаг не становится бегом
				local first = m.trail[1]
				if first and s.now - first.t >= T.window * 0.75 then
					local wx, wz = s.x - first.x, s.z - first.z
					m.speed = math.sqrt(wx * wx + wz * wz) / (s.now - first.t)
				else
					m.speed = 0 -- окно ещё не набралось: не судим
				end
				fast = m.speed > s.walk * (1 + (SP.speed - 1) * T.sprintShare)
			end
		end
		m.x, m.y, m.z = s.x, s.y, s.z
		table.insert(m.trail, { t = s.now, x = s.x, z = s.z })
		while #m.trail > 1 and s.now - m.trail[1].t > T.window + 1e-6 do
			table.remove(m.trail, 1)
		end
		if fast and m.stamina > 0 then
			if m.runTime == 0 then
				m.runTime = T.window / 2 -- средняя по окну замечает бег с опозданием на полокна
			end
			m.runTime += s.dt
			m.stamina = math.max(0, m.stamina - s.dt)
			m.lastFast = s.now
		else
			if s.now - m.lastFast > T.gap or m.stamina <= 0 then
				m.runTime = 0
			elseif m.runTime > 0 then
				m.runTime += s.dt -- короткий провал между пакетами от клиента: бег не прерывался
			end
			if s.now - m.lastFast >= SP.regenDelay then
				m.stamina = math.min(full, m.stamina + s.dt * full / SP.regenTime)
			end
		end
		if s.inAir then
			m.airSince = m.airSince or s.now
			m.peakY = math.max(m.peakY or s.y, s.y)
		else
			m.airSince = nil
			m.peakY = nil
		end
	end

	-- Сервер видел, что герой бежал спринтом достаточно долго, и выносливость у него была
	function M.sprintConfirmed(m)
		return m ~= nil and m.runTime >= H.sprintAfter * T.runSlack
	end

	-- Герой в воздухе снижается (или у высшей точки прыжка, с допуском на задержку)
	function M.falling(m, y, now)
		if not m or not m.airSince or not m.peakY then
			return false
		end
		local air = now - m.airSince
		local vy = m.vy or 0
		return (m.peakY - y >= T.fallDrop) or vy <= -1 or (air >= T.apexFrom and air <= T.apexTo and vy < 1)
	end

	return M
end

return HeroMotion
