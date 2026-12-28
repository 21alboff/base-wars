-- ModuleScript "BossViewRules" -> ReplicatedStorage.Shared
-- Высокий босс вблизи закрывал полэкрана, а плащ паладина — самого героя (Studio, a2af9ced). В бою с такими камера стоит
-- дальше, а босс между камерой и героем становится полупрозрачным. Правила без Roblox-сервисов, проверяет
-- tests/bossview.luau; камеру и модели двигает BossView.

local Rules = {}

-- Облик: r — радиус тела вместе с плащом и оружием у пояса, top — рост от песка, back — ближе этого камера в бою не стоит
Rules.Bodies = {
	yeti = { r = 5, top = 14, back = 18 },
	robot = { r = 5, top = 11, back = 16 },
	minotaur = { r = 5, top = 16, back = 18 },
	paladin = { r = 5, top = 18, back = 20 },
	city = { r = 6, top = 17, back = 20 },
}

Rules.FADE = 0.72 -- до такой прозрачности: метки на полу и герой видны сквозь тело, но где босс, понятно
Rules.FADE_SPEED = 5 -- в секунду
Rules.KEEP = 0.45 -- столько после того, как открыл героя, босс ещё прозрачен: иначе мигал бы на каждом шаге
Rules.MARGIN = 1 -- и на столько стадов его тело тогда толще
Rules.ZOOM_SPEED = 14 -- стадов в секунду

-- Закрывает ли тело героя. eye — камера, hero — грудь героя, foot — точка под боссом на песке; wide — запас к радиусу
function Rules.blocks(eye, hero, foot, body, wide)
	local dx, dz = hero.X - eye.X, hero.Z - eye.Z
	local bx, bz = foot.X - eye.X, foot.Z - eye.Z
	local r, len = body.r + (wide or 0), dx * dx + dz * dz
	if bx * bx + bz * bz < r * r and eye.Y - foot.Y < body.top then
		return true -- камера внутри босса
	end
	local k = len > 1e-6 and (bx * dx + bz * dz) / len or 0
	if k <= 0 or k >= 1 then
		return false -- босс за спиной камеры или дальше героя
	end
	local ox, oz = bx - dx * k, bz - dz * k
	local y = eye.Y + (hero.Y - eye.Y) * k - foot.Y
	return ox * ox + oz * oz < r * r and y < body.top
end

-- Прозрачность в следующем кадре. st = { fade, freeAt }
function Rules.fade(st, blocked, now, dt)
	if blocked then
		st.freeAt = now + Rules.KEEP
	end
	local goal = now < (st.freeAt or 0) and Rules.FADE or 0
	local step = Rules.FADE_SPEED * dt
	st.fade = math.clamp(goal, (st.fade or 0) - step, (st.fade or 0) + step)
	return st.fade
end

-- Расстояние камеры. z = { was, at }: was — как стояла до боя, at — где держим сейчас; at = nil — камеру не трогаем.
-- back — сколько нужно (nil — боя нет), now — где камера сейчас. Возвращает нижний и верхний предел или nil
function Rules.zoom(z, back, now, dt)
	if back then
		if not z.at then
			if now >= back then
				return nil -- и так далеко
			end
			z.was, z.at = z.was or now, now
		end
		z.at = math.min(back, z.at + Rules.ZOOM_SPEED * dt)
		z.back = back
		return z.at, nil
	elseif z.at then
		if now > z.back + 1 then -- за бой игрок сам отодвинул её дальше: так и оставляем
			z.at, z.was = nil, nil
			return nil
		end
		z.at = math.max(z.was, z.at - Rules.ZOOM_SPEED * dt)
		local at = z.at
		if at <= z.was then
			z.at, z.was = nil, nil
		end
		return nil, at
	end
	return nil
end

return Rules
