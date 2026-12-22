-- ModuleScript "TopRules" -> ReplicatedStorage.Shared
-- Кто лучший игрок игры (статуя на площади лобби). Считаются победы над живыми игроками: «1 на 1» и «2 на 2».
-- Победы над ботами не в счёт: иначе первым был бы тот, кто дольше всех бьёт лёгкого бота.
-- Другой показатель (рейтинг, все победы) — поменять score() и имя STORE, чтобы старые числа не мешались.
-- Без обращений к Roblox: проверяет tests/top.luau.

local TopRules = {}

TopRules.STORE = "TopPvpWins_v1" -- OrderedDataStore: ключ — UserId, число — победы
TopRules.REFRESH = 120 -- раз во сколько секунд лобби перечитывает таблицу
TopRules.WRITE_GAP = 7 -- не чаще одной записи игрока за столько секунд (предел Roblox — 6)

function TopRules.score(data)
	local byMode = type(data) == "table" and type(data.stats) == "table" and data.stats.byMode
	if type(byMode) ~= "table" then
		return 0
	end
	local n = 0
	for _, mode in ipairs({ "duel", "team" }) do
		local line = byMode[mode]
		local wins = type(line) == "table" and tonumber(line.wins) or 0
		if wins == wins and wins > 0 then
			n += math.floor(wins)
		end
	end
	return n
end

-- list = { { userId, score }, ... }, current — userId на постаменте. При равенстве статуя не меняется.
function TopRules.pick(list, current)
	local best = nil
	for _, e in ipairs(list) do
		if type(e.userId) == "number" and e.userId > 0 and (e.score or 0) > 0 then
			if not best or e.score > best.score or (e.score == best.score and e.userId == current) then
				best = e
			end
		end
	end
	return best
end

-- «1 победа», «3 победы», «12 побед»
function TopRules.winsText(n)
	local d, dd = n % 10, n % 100
	local word = "побед"
	if d == 1 and dd ~= 11 then
		word = "победа"
	elseif d >= 2 and d <= 4 and (dd < 12 or dd > 14) then
		word = "победы"
	end
	return string.format("%d %s над игроками", n, word)
end

return TopRules
