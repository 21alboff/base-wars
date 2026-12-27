-- ModuleScript "NewsQueue" -> StarterPlayerScripts.Client
-- Очередь сообщений боя (отчёт dot 248): строка на экране одна, и раньше новое сообщение сразу вытесняло прежнее.
-- Теперь каждое видно хотя бы несколько секунд, важное идёт вперёд. Только правила, без экрана: рисует DraftUI.
-- Проверка: luau tests/newsqueue.luau

local M = {}

M.MAX = 3 -- столько сообщений ждут; лишним становится самое неважное и старое
M.HOLD = 3 -- столько секунд видно сообщение, если за ним ждут другие
M.HURRY = 1.5 -- а если ждёт более важное
M.STALE = 12 -- дольше не ждут: новость уже не новость

-- Важность: 3 — прорыв и Цитадель, 2 — рог, башни, решения по армии и новые бойцы, 1 — остальное.
-- Сервер может прислать свою (news[i].rank), это запасной разбор по словам.
local WORDS = {
	{ 3, { "Цитадел", "Открылся", "открылся", "Ворота", "ворота откры", "прорв" } },
	{ 2, { "протрубил", "башн", "Башн", "Армия получила", "в бою", "Голоса разошлись", "вышел из матча", "Сохранение" } },
}
function M.rankOf(text)
	for _, group in ipairs(WORDS) do
		for _, word in ipairs(group[2]) do
			if string.find(text, word, 1, true) then
				return group[1]
			end
		end
	end
	return 1
end

-- Новости об одном и том же: свежая заменяет прежнюю («Армия получила 5 уровень» вместо 3 уровня)
local TOPICS = { "Армия получила ", "Армия врага: " }
local function topicOf(text)
	for _, topic in ipairs(TOPICS) do
		if string.sub(text, 1, #topic) == topic then
			return topic
		end
	end
	return nil
end

function M.new()
	local Q = { shown = nil }
	local waiting, order = {}, 0

	function Q.push(text, rank, now)
		if text == "" then
			return
		end
		for _, w in ipairs(waiting) do
			if w.text == text then
				return -- такое уже ждёт
			end
		end
		local topic = topicOf(text)
		if topic then
			for i = #waiting, 1, -1 do
				if topicOf(waiting[i].text) == topic then
					table.remove(waiting, i)
				end
			end
			if Q.shown and topicOf(Q.shown.text) == topic then
				Q.shown = nil -- на экране устаревшее: место освобождаем, свежее встанет по важности
			end
		end
		order += 1
		table.insert(waiting, { text = text, rank = rank or M.rankOf(text), from = now, order = order })
		table.sort(waiting, function(a, b)
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return a.order < b.order
		end)
		if #waiting > M.MAX then
			-- из самых неважных уходит самое старое
			local low = waiting[#waiting].rank
			for i, w in ipairs(waiting) do
				if w.rank == low then
					table.remove(waiting, i)
					break
				end
			end
		end
	end

	-- Что показывать сейчас; hold — сколько секунд видно сообщение, когда за ним никого нет.
	-- Второе значение true, когда сообщение только что сменилось.
	function Q.step(now, hold)
		for i = #waiting, 1, -1 do
			if now - waiting[i].from > M.STALE then
				table.remove(waiting, i)
			end
		end
		local s, first = Q.shown, waiting[1]
		if s then
			local stay = not first and hold or first.rank > s.rank and M.HURRY or M.HOLD
			if now - s.at < stay then
				return s, false
			end
			Q.shown = nil
		end
		if first then
			table.remove(waiting, 1)
			first.at = now
			Q.shown = first
		end
		return Q.shown, Q.shown ~= nil
	end

	function Q.clear()
		waiting, Q.shown = {}, nil
	end

	return Q
end

return M
