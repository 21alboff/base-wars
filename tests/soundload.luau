-- Очередь загрузки звуков без Studio: luau tests/soundload.luau
-- Время здесь своё: корутины просыпаются по часам теста.
local Loader = require("../src/shared/SoundLoader")
local env = Loader.env

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local now, sleepers, open, maxOpen, warns = 0, {}, 0, 0, {}
local loadsAt = {} -- [id] = сколько секунд от открытия до готовности; nil — не загрузится
local opened = {}
env.clock = function()
	return now
end
env.wait = function(t)
	table.insert(sleepers, { at = now + t, co = coroutine.running() })
	coroutine.yield()
end
env.spawn = function(fn)
	local co = coroutine.create(fn)
	assert(coroutine.resume(co))
end
env.delay = function(t, fn)
	table.insert(sleepers, { at = now + t, co = coroutine.create(fn) })
end
env.warn = function(text)
	table.insert(warns, text)
end
local refused = {}
env.status = function(id)
	return refused[id] and "Failure" or "Loading"
end
env.open = function(id)
	open += 1
	maxOpen = math.max(maxOpen, open)
	table.insert(opened, id)
	return { id = id, t0 = now }
end
env.ready = function(s)
	local need = loadsAt[s.id]
	return need ~= nil and now - s.t0 >= need
end
env.close = function()
	open -= 1
end
local function run(untilTime)
	while true do
		table.sort(sleepers, function(a, b)
			return a.at < b.at
		end)
		local first = sleepers[1]
		if not first or first.at > untilTime then
			break
		end
		table.remove(sleepers, 1)
		now = first.at
		local ok, err = coroutine.resume(first.co)
		assert(ok, err)
	end
	now = untilTime
end

-- 70 звуков по 2 секунды: раньше при общей загрузке часть не успевала, теперь доходят все и не больше Parallel сразу
local got = {}
for i = 1, 70 do
	loadsAt["rbxassetid://" .. i] = 2
	Loader.add("s" .. i, { "rbxassetid://" .. i }, function(id)
		got[i] = id
	end)
end
local warnAt, battleAt = nil, nil
loadsAt["rbxassetid://800"], loadsAt["rbxassetid://801"] = 2, 2
Loader.add("battle", { "rbxassetid://801" }, function()
	battleAt = now
end, 1)
Loader.add("warning", { "rbxassetid://800" }, function()
	warnAt = now
end, 2)
local twins = 0
for _ = 1, 3 do
	Loader.add("twin", { "rbxassetid://70" }, function(id)
		twins += id and 1 or 0
	end)
end
run(60)
local n = 0
for i = 1, 70 do
	n += got[i] and 1 or 0
end
check(n == 70, "загрузились не все: " .. n)
check(maxOpen <= Loader.Parallel, "сразу открыто " .. maxOpen)
check(opened[1] == "rbxassetid://800" and opened[2] == "rbxassetid://801", "важные звуки не пошли первыми")
check(warnAt and warnAt < 4 and battleAt and battleAt < 4, "важные звуки загрузились поздно")
check(twins == 3 and #opened == 72, "одинаковые номера грузятся не один раз: " .. #opened)
Loader.add("twin", { "rbxassetid://70" }, function(id)
	twins += id and 1 or 0
end)
check(twins == 4 and #opened == 72, "готовый номер не отдан сразу")
check(#warns == 0, "лишнее предупреждение")

-- не успел в первый раз: играет запасной, потом приходит основной
local history = {}
loadsAt["rbxasset://b"] = 0
Loader.add("slow", { "rbxassetid://900", "rbxasset://a", "rbxasset://b" }, function(id)
	table.insert(history, id or "nil")
end)
run(now + 25)
check(#history == 1 and history[1] == "rbxasset://b", "нет запасного звука")
check(#warns == 1 and string.find(warns[1], "slow", 1, true) ~= nil, "нет одного предупреждения")
loadsAt["rbxassetid://900"] = 1
run(now + 60)
check(history[2] == "rbxassetid://900" and #history == 2, "основной не пришёл после повтора")

-- недоступный навсегда: молчит, попытки кончаются, очередь не встаёт
local dead, calls = "?", 0
Loader.add("dead", { "rbxassetid://901" }, function(id)
	dead, calls = id, calls + 1
end)
run(now + 2000)
check(dead == nil and calls == 1, "недоступный звук")
check(#sleepers == 0 and open == 0, "после последней попытки что-то осталось")

-- Roblox отказал: место в очереди освобождается раньше
refused["rbxassetid://902"] = true
local refusedAt = nil
local t0 = now
Loader.add("refused", { "rbxassetid://902" }, function()
	refusedAt = now - t0
end)
run(now + 2000)
check(refusedAt ~= nil and refusedAt < 6, "отказ держит очередь")
check(string.find(warns[#warns], "Failure", 1, true) ~= nil, "в предупреждении нет причины")

-- только встроенные файлы: первый, который есть; если нет ни одного, повторов нет
local builtin, none = nil, "?"
Loader.add("Impact", { "rbxasset://нет", "rbxasset://b" }, function(id)
	builtin = id
end)
Loader.add("none", { "rbxasset://нет" }, function(id)
	none = id
end)
Loader.add("empty", {}, function() end)
run(now + 10)
check(builtin == "rbxasset://b" and none == nil and #sleepers == 0, "встроенные файлы")

if failed > 0 then
	error("не прошло проверок: " .. failed)
end
print("Загрузка звуков: всё в порядке")
