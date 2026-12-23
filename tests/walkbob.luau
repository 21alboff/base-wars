-- Покачивание камеры при ходьбе без Studio: luau tests/walkbob.luau
local Config = require("../src/shared/Config")
local WalkBob = require("../src/shared/WalkBob")
local R = WalkBob.new(Config.Graphics.WalkBob)

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Прогон: размах вбок, вверх, наклон и самый большой скачок за кадр
local function go(s, seconds, fps, input)
	local r = { side = 0, up = 0, down = 0, roll = 0, jump = 0 }
	local lastX, lastY = s.x or 0, s.y or 0
	for _ = 1, math.floor(seconds * fps + 0.5) do
		local x, y, roll = R.step(s, 1 / fps, input)
		r.idle = x == nil
		x, y, roll = x or 0, y or 0, roll or 0
		r.side, r.up, r.down = math.max(r.side, math.abs(x)), math.max(r.up, y), math.min(r.down, y)
		r.roll = math.max(r.roll, math.abs(roll))
		r.jump = math.max(r.jump, math.abs(x - lastX) + math.abs(y - lastY))
		lastX, lastY = x, y
	end
	s.x, s.y = lastX, lastY
	return r
end

local still = { moving = false, zoom = 12 }
local walk = { moving = true, zoom = 12 }
local run = { moving = true, run = true, zoom = 12 }

for _, fps in ipairs({ 30, 60, 144 }) do
	local s = R.state()
	check(go(s, 1, fps, still).idle, "стоя камера не двигается, " .. fps)
	local first = go(s, 0.1, fps, walk)
	local w = go(s, 4, fps, walk)
	local toRun = go(s, 1, fps, run)
	local f = go(s, 4, fps, run)
	check(first.up < w.up * 0.35, "начинается плавно, " .. fps)
	check(w.up > 0.1 and w.up < 0.2 and w.roll < 0.2, "ходьба: небольшое, " .. fps)
	check(f.up > w.up * 1.5 and f.side > w.side * 1.5 and f.up < 0.35 and f.roll < 0.5, "бег заметнее ходьбы, но в меру, " .. fps)
	check(w.down >= 0 and f.down >= 0, "вниз камера не уходит, " .. fps)
	check(toRun.jump <= f.jump * 1.1, "переход к бегу без скачка, " .. fps)
	local out = go(s, 1.5, fps, still)
	check(out.idle, "после остановки затихает, " .. fps)
	check(out.jump <= f.jump * 2, "затихает без рывка, " .. fps)

	go(s, 2, fps, run)
	go(s, 0.3, fps, { moving = true, run = true, quiet = true, zoom = 12 })
	check(go(s, 0.2, fps, { moving = true, run = true, quiet = true, zoom = 12 }).up < 0.01, "под тряской и окном камера от шагов стоит, " .. fps)
end

-- вблизи и от первого лица сдвиг меньше, издалека не растёт без конца
local near, far = R.state(), R.state()
check(go(near, 3, 60, { moving = true, zoom = 0.5 }).up < 0.06, "от первого лица почти не видно")
check(go(far, 3, 60, { moving = true, run = true, zoom = 400 }).up < 0.5, "издалека размах ограничен")

-- на 8 кадрах в секунду вместо дрожи камера стоит
local slow = R.state()
go(slow, 3, 8, run)
check(go(slow, 2, 8, run).up < 0.01, "на редких кадрах камера не дрожит")

local off = WalkBob.new({ Enabled = false, Walk = Config.Graphics.WalkBob.Walk, Run = Config.Graphics.WalkBob.Run })
check(off.step(off.state(), 1 / 60, run) == nil, "выключатель в Config")

if failed > 0 then
	error(failed .. " проверок не прошло")
end
print("walkbob: всё верно")
