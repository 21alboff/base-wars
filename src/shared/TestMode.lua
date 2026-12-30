-- ModuleScript "TestMode" -> ReplicatedStorage.Shared
-- Тестовый режим владельца игры (просьба ilias, 22.12): валюты не кончаются, дневные пределы не мешают.
-- Работает на отдельной копии профиля (Server.Profiles.setTest), настоящий прогресс при этом не меняется и
-- копия нигде не сохраняется. Кому режим доступен, решает Server.TestModeServer.
-- Без обращений к Roblox: tests/economy.luau.

local Economy, Schema, TrialRules, Races
if script then
	Economy = require(script.Parent:WaitForChild("Economy"))
	Schema = require(script.Parent:WaitForChild("ProfileSchema"))
	TrialRules = require(script.Parent:WaitForChild("TrialRules"))
	Races = require(script.Parent:WaitForChild("Races"))
else
	Economy = require("./" .. "Economy")
	Schema = require("./" .. "ProfileSchema")
	TrialRules = require("./" .. "TrialRules")
	Races = require("./" .. "Races")
end

local TestMode = {}

TestMode.SEALS = 100000
TestMode.COINS = 100000 -- в казне каждого замка
TestMode.BOOSTS = 3 -- камни и эликсиры: меньше предела запаса, чтобы их покупку тоже можно было проверить

-- Пополнить всё, что тратится, и снять дневные пределы. Зовётся после каждого изменения копии.
function TestMode.refill(data, now)
	data.currencies.seals = math.max(data.currencies.seals, TestMode.SEALS)
	for _, race in ipairs(Races.Order) do
		local c = Economy.openCastle(data, race, now)
		c.coins = math.max(c.coins, TestMode.COINS)
	end
	data.base.exchange.seals = 0
	local t = data.trials
	t.stones = math.max(t.stones, TestMode.BOOSTS)
	t.elixirs = math.max(t.elixirs, TestMode.BOOSTS)
	t.dayXp, t.daySeals = 0, 0 -- манекен не устаёт, печати за повторы без предела
	t.reached = #TrialRules.Levels -- все залы открыты
end

-- Копия для проверки. fresh = true: прогресс с нуля (и квест замка с начала). Иначе такой же, как настоящий, но оружие Арены
-- наивысшего уровня: владелец проходит всех боссов подряд (просьба ilias, 27.12). Слабым героем их проверяют «с нуля».
function TestMode.copy(real, fresh, now)
	local data = Schema.deepCopy(real)
	if fresh then
		data = Schema.defaults()
		-- то, что к проверке базы и прокачки не относится, остаётся как у игрока
		for _, key in ipairs({ "settings", "tutorial", "meta", "lastRace", "lastClass" }) do
			data[key] = Schema.deepCopy(real[key])
		end
	else
		data.trials.weapon, data.trials.weaponWork = TrialRules.MaxWeapon, 0
	end
	TestMode.refill(data, now)
	return data
end

return TestMode
