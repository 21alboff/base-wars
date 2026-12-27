-- Показ опыта и нового уровня без Studio: luau tests/levelup.luau
local Config = require("../src/shared/Config")
local HeroLevels = require("../src/shared/HeroLevels")
local LevelUpRules = require("../src/shared/LevelUpRules")
local Levels = HeroLevels.new(Config)
local R = LevelUpRules.new(Config, HeroLevels)
local XP = Config.HeroLevels.xp

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Прогон до покоя: список событий и время
local function run(s, dt)
	local events, t = {}, 0
	while not R.idle(s) and t < 20 do
		local what, old, new = R.step(s, dt)
		t += dt
		if what then
			table.insert(events, { what, old, new, t })
		end
		local fill, lead = R.bar(s)
		check(fill >= 0 and fill <= 1 and lead >= 0 and lead <= 1, "полоска в границах")
	end
	return events, t
end

for _, dt in ipairs({ 1 / 60, 1 / 7 }) do -- компьютер и слабый телефон
	-- опыт без нового уровня: полоска растёт, праздника нет
	local s = R.start(0)
	s.arrived = 50
	local ev = run(s, dt)
	local fill, _, _, cur, need = R.bar(s)
	check(#ev == 0 and cur == 50 and need == XP[1] and math.abs(fill - 50 / XP[1]) < 1e-6, "50 опыта: четверть полоски, без праздника")
	-- ровно порог
	s = R.start(XP[1] - 10)
	s.arrived = XP[1]
	ev = run(s, dt)
	check(#ev == 2 and ev[1][1] == "charge" and ev[2][1] == "burst" and ev[2][2] == 1 and ev[2][3] == 2, "порог: нарастание, потом взрыв 1 → 2")
	check(ev[2][4] - ev[1][4] >= LevelUpRules.CHARGE - 1e-6, "полная полоска держится перед взрывом")
	fill = R.bar(s)
	check(fill == 0 and s.level == 2, "после взрыва полоска пуста")
	-- два уровня сразу — один праздник
	s = R.start(0)
	s.arrived = XP[2] + 5
	ev = run(s, dt)
	check(#ev == 2 and ev[2][2] == 1 and ev[2][3] == 3, "два уровня сразу — один взрыв 1 → 3")
	check(select(4, R.bar(s)) == 5, "остаток опыта на месте")
	-- последний уровень
	s = R.start(XP[#XP] - 1)
	s.arrived = XP[#XP] + 100
	local _, t = run(s, dt)
	check(s.level == 10 and t < 5 and R.bar(s) == 1, "10 уровень: полоска полна и показ кончился")
end

-- Прибавка на экране совпадает с тем, что считает сервер
for _, class in ipairs(Config.HeroClasses.order) do
	for lv = 1, 9 do
		local r = R.reward(lv, lv + 1, class, 1)
		check(r.hp == Levels.maxHp(lv + 1, class) - Levels.maxHp(lv, class) and r.hp > 0, "прибавка здоровья " .. class .. lv)
		check(r.damage > 0, "прибавка урона " .. class .. lv)
	end
end
check(R.reward(2, 3, "mage").news == "вторая способность", "3 уровень открывает способность")
check(R.reward(3, 4, "mage").news == "Стальной посох", "4 уровень — новый посох")
check(R.reward(6, 7, "rogue").news == "Рунный кинжал" and R.reward(9, 10, "necro").news == "Легендарный меч", "у каждого класса своё оружие")
for _, class in ipairs(Config.HeroClasses.order) do
	check(Config.HeroClasses[class].weaponWord ~= nil, "оружие класса названо: " .. class)
end
check(string.find(R.news(1, 4), "вторая способность") and string.find(R.news(1, 4), Levels.weaponName(4)), "1 → 4 сразу: названы и способность, и меч")
check(R.hold(2, 3) - 0.45 - 0.25 >= 1.2, "новинку видно не меньше 1,2 секунды")
check(R.reward(1, 2, "mage").news == nil, "на 2 уровне нового нет")
check(R.orbs(1) >= 1 and R.orbs(280) <= 12 and R.orbs(280, true) < R.orbs(280), "шариков немного, на телефоне меньше")

if failed > 0 then
	error(failed .. " проверок не прошло")
end
print("показ нового уровня: всё хорошо")
