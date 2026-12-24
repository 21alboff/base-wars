-- Проверка серверных правил против поддельных событий клиента: luau tests/security.luau
local Config = require("../src/shared/Config")
local HeroMotion = require("../src/shared/HeroMotion")
local M = HeroMotion.new(Config)
local T = HeroMotion.Tuning
local H = Config.Hero

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Класс: только три настоящих, никаких служебных полей таблицы классов
for _, id in ipairs(Config.HeroClasses.order) do
	check(M.classOf(id) ~= nil, "класс " .. id .. " принимается")
end
for key in pairs(Config.HeroClasses) do
	if not table.find(Config.HeroClasses.order, key) then
		check(M.classOf(key) == nil, "служебное поле " .. tostring(key) .. " не класс")
	end
end
check(M.classOf(nil) == nil and M.classOf(1) == nil and M.classOf({}) == nil and M.classOf("") == nil, "не строка или пусто — не класс")
check(M.classOf("Mage") == nil, "регистр важен")

-- Прогон движения: speed — скорость по земле (studs/s), seconds — сколько, vy — вертикальная
local WALK = 16
local function run(m, state, seconds, speed, opts)
	opts = opts or {}
	local steps = math.floor(seconds / T.step + 0.5)
	for _ = 1, steps do
		state.now += T.step
		state.x += speed * T.step
		state.y += (opts.vy or 0) * T.step
		M.track(m, {
			now = state.now,
			dt = T.step,
			x = state.x,
			y = state.y,
			z = 0,
			walk = WALK,
			inAir = opts.inAir,
			knocked = opts.knocked,
		})
	end
end
local function fresh()
	return M.newTrack(1), { now = 0, x = 0, y = 0 }
end

local sprintSpeed = WALK * H.sprint.speed

-- Честный разбег: клиент через sprintAfter заявляет «с разбега», сервер подтверждает
do
	local m, s = fresh()
	run(m, s, 0.3, 0)
	run(m, s, H.sprintAfter + 0.1, sprintSpeed)
	check(M.sprintConfirmed(m), "честный спринт подтверждается")
end
-- Честный разбег, но позиции от клиента приходят рывками (то ноль, то двойной шаг)
do
	local m, s = fresh()
	for _ = 1, math.ceil((H.sprintAfter + 0.1) / (2 * T.step)) do
		run(m, s, T.step, 0)
		run(m, s, T.step, sprintSpeed * 2)
	end
	check(M.sprintConfirmed(m), "честный спринт с рывками сети подтверждается")
end
-- Шаг рывками сети — всё равно не спринт
do
	local m, s = fresh()
	for _ = 1, 15 do
		run(m, s, T.step, 0)
		run(m, s, T.step, WALK * 2)
	end
	check(not M.sprintConfirmed(m), "шаг рывками — не спринт")
end
-- Обычный шаг — не спринт, даже если клиент утверждает обратное
do
	local m, s = fresh()
	run(m, s, 3, WALK)
	check(not M.sprintConfirmed(m), "шаг — не спринт")
end
-- Стоял на месте и заявил «с разбега»
do
	local m, s = fresh()
	run(m, s, 3, 0)
	check(not M.sprintConfirmed(m), "стоя на месте — не спринт")
end
-- Короткий рывок меньше нужного — не разбег
do
	local m, s = fresh()
	run(m, s, H.sprintAfter * 0.3, sprintSpeed)
	check(not M.sprintConfirmed(m), "короткий рывок — не разбег")
end
-- Бесконечный спринт: выносливость сервера кончается, разбег больше не засчитывается
do
	local m, s = fresh()
	run(m, s, H.sprint.stamina * T.staminaSlack + 1, sprintSpeed)
	check(not M.sprintConfirmed(m), "без выносливости разбег не засчитывается")
	-- отдохнул — снова можно
	run(m, s, H.sprint.regenDelay + H.sprint.regenTime + 0.5, 0)
	run(m, s, H.sprintAfter + 0.1, sprintSpeed)
	check(M.sprintConfirmed(m), "после отдыха спринт снова подтверждается")
end
-- Перенос к алтарю (большой скачок) — не бег
do
	local m, s = fresh()
	run(m, s, 0.2, 0)
	for _ = 1, 3 do
		run(m, s, T.step, 2000)
	end
	check(not M.sprintConfirmed(m), "перенос — не спринт")
end
-- Отброс от удара — не бег
do
	local m, s = fresh()
	run(m, s, 2, sprintSpeed, { knocked = true })
	check(not M.sprintConfirmed(m), "отброс — не спринт")
end

-- Падающий удар
do
	-- Прыжок: вверх 0.25 с, потом вниз
	local m, s = fresh()
	run(m, s, 0.1, 0)
	run(m, s, 0.1, 0, { inAir = true, vy = 30 })
	check(not M.falling(m, s.y, s.now), "на взлёте — не падение")
	run(m, s, 0.1, 0, { inAir = true, vy = 20 })
	run(m, s, 0.1, 0, { inAir = true, vy = 5 })
	run(m, s, 0.2, 0, { inAir = true, vy = -15 })
	check(M.falling(m, s.y, s.now), "после высшей точки — падение")
	run(m, s, 0.2, 0)
	check(not M.falling(m, s.y, s.now), "на земле — не падение")
end
-- Зависание в воздухе дольше прыжка — не падение
do
	local m, s = fresh()
	run(m, s, 2, 0, { inAir = true, vy = 0 })
	check(not M.falling(m, s.y, s.now), "зависание в воздухе — не падение")
end
-- Падение с обрыва
do
	local m, s = fresh()
	run(m, s, 1.5, 0, { inAir = true, vy = -20 })
	check(M.falling(m, s.y, s.now), "долгое падение — падение")
end

-- Голос за уровень армии: только за открытый уровень и до конца срока
do
	local Army = require("../src/shared/Army").new(Config)
	local st = Army.newState()
	Army.deposit(st, 1000, "p")
	check(Army.tryOpenChoice(st, 0), "выбор открыт")
	local lv = st.choice.level
	check(not Army.vote(st, "p", 1, lv + 1, 1), "голос за другой уровень отклонён")
	check(not Army.vote(st, "p", 1, lv, st.choice.deadline + 0.1), "голос после срока отклонён")
	check(not Army.vote(st, "p", 0 / 0, lv, 1), "NaN — не вариант")
	check(Army.vote(st, "p", 2, lv, 1), "честный голос принят")
end

if failed == 0 then
	print("security: всё в порядке")
else
	error("security: ошибок " .. failed)
end
