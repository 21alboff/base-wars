-- Баланс «Главнокомандующего»: сотни матчей бот против бота и отчёт по цифрам.
-- luau --codegen -O2 tests/balance.luau -a 60   (60 — матчей на каждый замер, по умолчанию 40)
-- Что смотрим (цели из плана, этап A8):
--   1. стороны равны: синие и красные выигрывают поровну
--   2. сложности бота различаются: сильный выигрывает у слабого заметно чаще
--   3. хороший фарм даёт 1–2 уровня армии преимущества, но исход не решён уже к 3 ходу
--   4. пушка, укрепление и Рог весят не больше 10–15% исхода, остальное решает армия
--   5. живой игрок против бота: Средний обыгрывает того, кто сдаёт мало, Сложный — и того, кто чистит весь лес
local BotMatch = require("./lib/botmatch")
local Config = BotMatch.Config

local args = { ... }
local N = tonumber(args[1]) or 40
local t0 = os.clock()

local failed = 0
local function check(ok, text)
	print((ok and "  да  " or "  НЕТ ") .. text)
	if not ok then
		failed += 1
	end
end

local function pct(a, b)
	return b > 0 and math.floor(a / b * 100 + 0.5) or 0
end

-- n матчей; flip — половину играть с переменой сторон, чтобы сторона карты не влияла на счёт
-- Возвращает сводку с точки зрения «первого» (A) участника
local function batch(n, diffA, diffB, opts, flip)
	opts = opts or {}
	local s = { n = n, winA = 0, winB = 0, draw = 0, destroyed = 0, endTurn = 0, byT3 = 0, leaderT3 = 0, leaderT3n = 0,
		gap = { 0, 0, 0, 0, 0 }, gapN = { 0, 0, 0, 0, 0 }, forestA = 0, forestB = 0, armyA = 0, armyB = 0,
		blue = 0, red = 0, shots = 0, fort = 0, horns = 0, heroA = 0, heroB = 0, lostLoser = 0, lostWinner = 0, hornWindow = 0 }
	for i = 1, n do
		local swap = flip and i % 2 == 0
		local o = table.clone(opts)
		if o.off and o.off.who then
			o.off = table.clone(o.off)
			o.off.side = (o.off.who == "A") == not swap and 1 or 2
		end
		o.diffs = swap and { diffB, diffA } or { diffA, diffB }
		if opts.startGoldA then
			o.startGold = {}
			o.startGold[swap and 2 or 1] = opts.startGoldA
		end
		o.seed = 1000 + i * 7919
		o.redFirst = opts.mirror and i % 2 == 0 or nil -- кто выходит первым в нечётные волны, тоже чередуем
		local r = BotMatch.play(o)
		local a = swap and 2 or 1
		local b = 3 - a
		if r.winner == a then
			s.winA += 1
		elseif r.winner == b then
			s.winB += 1
		else
			s.draw += 1
		end
		if r.winner == 1 then
			s.blue += 1
		elseif r.winner == 2 then
			s.red += 1
		end
		if r.destroyed then
			s.destroyed += 1
		end
		s.endTurn += r.endTurn
		-- сколько прочности построек потеряли проигравший и победитель (доля от полной)
		local w = r.winner ~= 0 and r.winner or 1
		s.lostLoser += 1 - r.final.hp[3 - w] / r.final.maxHp[3 - w]
		s.lostWinner += 1 - r.final.hp[w] / r.final.maxHp[w]
		-- открывался ли Рог хотя бы одной стороне
		if BotMatch.Sim.hornOpen(r.m, 1) or BotMatch.Sim.hornOpen(r.m, 2) then
			s.hornWindow += 1
		end
		if r.endTurn <= 3 and r.destroyed then
			s.byT3 += 1
		end
		-- кто впереди по прочности построек после 3 хода — и выиграл ли он в итоге
		local t3 = r.turns[3]
		if t3 and r.winner ~= 0 and not (r.endTurn <= 3) then
			local leader = t3.hp[1] > t3.hp[2] and 1 or (t3.hp[2] > t3.hp[1] and 2 or nil)
			if leader then
				s.leaderT3n += 1
				if leader == r.winner then
					s.leaderT3 += 1
				end
			end
		end
		for t = 1, 5 do
			local tt = r.turns[t]
			if tt then
				s.gap[t] += tt.army[a] - tt.army[b]
				s.gapN[t] += 1
			end
		end
		s.forestA += r.income[a].forest
		s.forestB += r.income[b].forest
		s.armyA += r.final.army[a]
		s.armyB += r.final.army[b]
		s.heroA += r.final.heroLevel[a]
		s.heroB += r.final.heroLevel[b]
		s.shots += r.cannonShots[1] + r.cannonShots[2]
		s.fort += r.fortified[1] + r.fortified[2]
		s.horns += r.horns[1] + r.horns[2]
	end
	return s
end

local function line(title, s)
	local gaps = {}
	for t = 1, 5 do
		if s.gapN[t] > 0 then
			table.insert(gaps, string.format("%+.1f", s.gap[t] / s.gapN[t]))
		end
	end
	print(string.format("%s: побед %d%% / %d%%, ничьих %d%%; синие %d, красные %d; конец в среднем на %.1f ходу, снос Цитадели %d%%",
		title, pct(s.winA, s.n), pct(s.winB, s.n), pct(s.draw, s.n), s.blue, s.red, s.endTurn / s.n, pct(s.destroyed, s.n)))
	print(string.format("    разница уровней армии по ходам (A−B): %s; армия в конце %.1f / %.1f; герой %.1f / %.1f; золото с леса %d / %d",
		table.concat(gaps, " "), s.armyA / s.n, s.armyB / s.n, s.heroA / s.n, s.heroB / s.n, s.forestA // s.n, s.forestB // s.n))
	print(string.format("    потеря прочности построек: проигравший %d%%, победитель %d%%; Рог открылся в %d%% матчей",
		pct(s.lostLoser, s.n), pct(s.lostWinner, s.n), pct(s.hornWindow, s.n)))
	print(string.format("    после 3 хода лидер по постройкам выиграл в %d%% (%d матчей), решено сносом до 4 хода: %d%%; выстрелов пушки %d, укреплений %d, Рогов %d за матч",
		pct(s.leaderT3, s.leaderT3n), s.leaderT3n, pct(s.byT3, s.n), s.shots // s.n, s.fort // s.n, s.horns // s.n))
end

print(string.format("Баланс: по %d матчей на замер", N))

-- 1. Стороны
print("\n1. Честность сторон (Средний против Среднего, без перемены сторон; кто выходит первым, чередуется)")
local FAIR_N = N * 2 -- сторон касается только этот замер, поэтому матчей вдвое больше
local fair = batch(FAIR_N, "normal", "normal", { mirror = true }, false)
line("  синие против красных", fair)
-- Разница побед равных сторон сама гуляет примерно на корень из числа матчей. Прежний допуск (8 из 40) срабатывал
-- зря примерно в каждом седьмом замере; 2,6 корня — около одного раза из ста. На 2400 матчах вышло 1202:1198.
check(math.abs(fair.blue - fair.red) <= 2.6 * math.sqrt(FAIR_N), string.format("стороны равны: синие %d, красные %d", fair.blue, fair.red))

-- 2. Сложности
print("\n2. Сложности бота (стороны меняются каждый матч)")
local hn = batch(N, "hard", "normal", nil, true)
line("  Сложный против Среднего", hn)
local ne = batch(N, "normal", "easy", nil, true)
line("  Средний против Лёгкого", ne)
local he = batch(N, "hard", "easy", nil, true)
line("  Сложный против Лёгкого", he)
check(pct(hn.winA, N) >= 60, "Сложный выигрывает у Среднего чаще 60%")
check(pct(ne.winA, N) >= 60, "Средний выигрывает у Лёгкого чаще 60%")
check(pct(he.winA, N) >= 75, "Сложный выигрывает у Лёгкого чаще 75%")

-- 3. Фарм
print("\n3. Фарм: хороший фармер против среднего и против пустого леса")
-- Ход теперь короче (волна раз в 40 с, передышка 15 с), и разрыв в фарме виден к 5 ходу, а не к 3
-- если все матчи кончились раньше 5 хода, берём последний ход, до которого они дожили
local gapTurn = 5
while gapTurn > 1 and hn.gapN[gapTurn] == 0 do
	gapTurn -= 1
end
local gapT5 = hn.gapN[gapTurn] > 0 and hn.gap[gapTurn] / hn.gapN[gapTurn] or 0
-- Надбавки к сданному золоту: Средний ×1,2, Сложный ×1,85 (Config.Bot.levels): разрыв между ними до 4 уровней
check(gapT5 >= 0.5 and gapT5 <= 4, string.format("хороший фарм даёт 1–4 уровня армии к %d ходу (%.1f)", gapTurn, gapT5))
local noForest = batch(N, "normal", "normal", { off = { forest = true, who = "B" } }, true)
line("  Средний против Среднего без леса", noForest)
check(pct(noForest.byT3, N) <= 10, "даже без леса матч не кончается сносом Цитадели к 3 ходу")
check(pct(hn.byT3, N) <= 10, "Сложный не сносит Среднего к 3 ходу")
-- Это не проверка, а замер: как помогать отстающему, решает автор игры (см. PR 52). Сейчас лидер после 3 хода
-- в матчах ботов выигрывает почти всегда.
print(string.format("  ЗАМЕР лидер по постройкам после 3 хода выигрывает в %d%% матчей (цель плана — меньше 90%%, ждёт решения, как помогать отстающему)",
	pct(hn.leaderT3, hn.leaderT3n)))

-- 3б. Снежный ком: два равных Средних, у одного маленькая фора на старте (половина цены 2 уровня армии).
-- Замер, не проверка: сколько матчей решает такая мелочь. Цель плана — меньше 90%.
local fora = batch(N, "normal", "normal", { startGoldA = 15 }, true)
line("  Средний с форой 15 золота против Среднего", fora)
print(string.format("  ЗАМЕР фора в 15 золота выигрывает %d%% матчей (цель плана — меньше 90%%)", pct(fora.winA, N)))

-- 4. Защита линий
print("\n4. Вес пушки, укрепления и Рога (Сложный против Сложного, у одного защита выключена)")
local hh = batch(N, "hard", "hard", nil, true)
line("  Сложный против Сложного", hh)
-- сложные боты отвечают на шкалы друг друга: если один видит решение другого раньше, его сторона выигрывает всегда
check(math.min(hh.blue, hh.red) >= N * 0.2, string.format("сложные боты равны по сторонам: синие %d, красные %d", hh.blue, hh.red))
local noDef = batch(N, "hard", "hard", { off = { cannon = true, fortify = true, horn = true, who = "B" } }, true)
line("  Сложный против Сложного без защиты линий", noDef)
local shift = pct(noDef.winA, N) - pct(hh.winA, N)
check(shift <= 25, string.format("защита линий сдвигает исход не больше чем на 25 пунктов (%+d)", shift))

-- 5. Живой игрок против бота. Игрока изображает сторона без бота, которая сдаёт в казну ровно столько
-- золота каждую волну (свой лес целиком даёт около 30 за волну). Замечание ilias 17.12: «боты очень слабые».
print("\n5. Игрок против бота (игрок сдаёт N золота каждую волну)")
local function vsPlayer(diff, perWave)
	local wins, turns = 0, 0
	local n = math.max(6, math.floor(N / 2))
	for i = 1, n do
		local r = BotMatch.play({ diffs = { "normal", diff }, farmPerWave = { perWave }, seed = 900 + i })
		if r.winner == 1 then
			wins += 1
		end
		turns += r.endTurn
	end
	local mins = (135 + (turns / n - 1) * 175) / 60
	print(string.format("  %s, игрок сдаёт %d за волну: игрок выиграл %d%%, конец около %.1f хода (~%.0f мин)",
		Config.Bot.levels[diff].name, perWave, pct(wins, n), turns / n, mins))
	return pct(wins, n)
end
local e6, e12 = vsPlayer("easy", 6), vsPlayer("easy", 12)
local n15, n30 = vsPlayer("normal", 15), vsPlayer("normal", 30)
local h30, h45 = vsPlayer("hard", 30), vsPlayer("hard", 45)
check(e6 <= 30, "Лёгкий обыгрывает того, кто почти не сдаёт золото (6 за волну)")
check(e12 >= 60, "медленный новичок (12 за волну) чаще обыгрывает Лёгкого")
check(n15 <= 30, "Средний обыгрывает игрока, который сдаёт 15 за волну")
check(n30 >= 70, "игрок, который чистит свой лес (30 за волну), обыгрывает Среднего")
check(h30 <= 40, "Сложный обыгрывает и того, кто сдаёт 30 за волну")
check(h45 >= 60, "Сложный проходим для сильного игрока (45 за волну)")

-- 6. Одинаковые армии без обычного разброса урона, как на сервере: худший случай для тупика на середине линии
print("\n6. Одинаковые армии не застревают (берсерк)")
do
	local botPick, longest, fell = BotMatch.Army.botPick, 0, true
	for _, c in ipairs({ { 1, 1, 20 }, { 1, 1, 30 }, { 1, 3, 20 }, { 3, 3, 20 } }) do
		BotMatch.Army.botPick = function(st)
			return st.choice.level % 2 == 0 and c[1] or c[2]
		end
		local r = BotMatch.play({ seed = c[1] * 31 + c[2] * 7 + c[3], farmPerWave = { c[3], c[3] }, noSpread = true })
		longest, fell = math.max(longest, r.endTurn), fell and r.destroyed
	end
	BotMatch.Army.botPick = botPick
	check(fell and longest <= 14, "матч одинаковых армий кончается падением Цитадели не позже 14 хода (" .. longest .. ")")
end

print(string.format("\nвремя: %.0f с", os.clock() - t0))
if failed == 0 then
	print("balance: все цели выполнены")
else
	print("balance: не выполнено целей: " .. failed)
end
