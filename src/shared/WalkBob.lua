-- ModuleScript "WalkBob" -> ReplicatedStorage.Shared
-- Покачивание камеры в такт шагам (просьба ilias): при ходьбе небольшое, при беге (спринт) заметнее.
-- Здесь только счёт, без Studio проверяет tests/walkbob.luau; к камере прикладывает CombatFeel.
-- Камера сдвигается вверх-вбок и чуть наклоняет горизонт, но не поворачивается: точка, куда смотрит игрок,
-- остаётся в центре экрана. Вниз камера не уходит, чтобы не нырять в землю. Числа — Config.Graphics.WalkBob.

local WalkBob = {}

function WalkBob.new(cfg)
	cfg = cfg or {}
	local M = {}
	local enabled = cfg.Enabled ~= false and cfg.Walk ~= nil and cfg.Run ~= nil

	function M.state()
		-- weight — сила 0..1, run — доля бега 0..1, phase — пройденные шаги, frame — средняя длина кадра
		return { weight = 0, run = 0, phase = 0, frame = 1 / 60 }
	end

	local function toward(x, goal, dt, time)
		return goal + (x - goal) * math.exp(-dt / time)
	end

	-- На редких кадрах шаг не успевает нарисоваться и покачивание превращается в дрожь: от 24 кадров
	-- в секунду до 15 оно сходит на нет
	local function smoothness(frame)
		return math.clamp((1 / 15 - frame) / (1 / 15 - 1 / 24), 0, 1)
	end

	-- input: moving — идёт по земле, run — бежит, quiet — камера занята другим (тряска, окно), zoom — стадов
	-- от камеры до героя. Возвращает сдвиг вбок, вверх (стады) и наклон (градусы) или nil, если камера стоит.
	function M.step(s, dt, input)
		s.frame = toward(s.frame, math.min(dt, 0.25), dt, 0.5)
		local goal = enabled and input.moving and not input.quiet and smoothness(s.frame) or 0
		if s.weight < 0.005 then
			if goal <= 0 then
				s.weight = 0
				return nil
			end
			s.phase = 0 -- первый шаг начинается из покоя, без скачка
			s.run = input.run and 1 or 0
		end
		s.weight = toward(s.weight, goal, dt, input.quiet and (cfg.QuietTime or 0.08) or goal > s.weight and (cfg.InTime or 0.3) or (cfg.OutTime or 0.18))
		s.run = toward(s.run, input.run and 1 or 0, dt, 0.25)

		local walk, run = cfg.Walk, cfg.Run
		local function mix(name)
			return walk[name] + (run[name] - walk[name]) * s.run
		end
		s.phase = (s.phase + mix("Steps") * dt) % 2 -- два шага: левый и правый
		-- на экране размах одинаков издалека и вблизи; от первого лица он совсем мал
		local far = math.clamp((input.zoom or 12) / 12, 0.35, 1.6)
		local side = math.sin(math.pi * s.phase)
		local up = (1 - math.cos(2 * math.pi * s.phase)) / 2
		return side * mix("Side") * far * s.weight, up * mix("Up") * far * s.weight, side * mix("Roll") * s.weight
	end

	return M
end

return WalkBob
