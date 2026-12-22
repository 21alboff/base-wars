-- Лучший игрок для статуи: счёт побед, выбор первого, подпись. Запуск: luau tests/top.luau
local T = require("../src/shared/TopRules")
local function eq(a, b, what)
	assert(a == b, what .. ": " .. tostring(a) .. " вместо " .. tostring(b))
end
local function data(duel, team, bot)
	return { stats = { byMode = { duel = { wins = duel }, team = { wins = team }, bot = { wins = bot } } } }
end
eq(T.score(data(3, 2, 50)), 5, "победы над ботами не считаются")
eq(T.score(nil), 0, "нет профиля")
eq(T.score({ stats = {} }), 0, "старый профиль")
eq(T.score(data(0 / 0, 1, 0)), 1, "испорченное число")
eq(T.pick({}, nil), nil, "пустая таблица")
eq(T.pick({ { userId = -1, score = 9 }, { userId = 5, score = 2 } }, nil).userId, 5, "тестовые игроки Studio не в счёт")
eq(T.pick({ { userId = 5, score = 4 }, { userId = 7, score = 4 } }, 7).userId, 7, "при равенстве статуя остаётся")
eq(T.pick({ { userId = 5, score = 5 }, { userId = 7, score = 4 } }, 7).userId, 5, "новый лидер")
eq(T.winsText(1), "1 победа над игроками", "1")
eq(T.winsText(3), "3 победы над игроками", "3")
eq(T.winsText(12), "12 побед над игроками", "12")
eq(T.winsText(21), "21 победа над игроками", "21")
print("top: в порядке")
