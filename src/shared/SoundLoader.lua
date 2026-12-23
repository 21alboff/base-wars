-- ModuleScript "SoundLoader" -> ReplicatedStorage.Shared
-- Общая очередь загрузки коротких звуков для Audio и BattleFX.
-- Раньше все звуки запрашивались разом при входе, вместе с моделями и картинками, и кто не успел за 8–10 секунд,
-- молчал до конца игры. Теперь одновременно грузятся несколько штук, а опоздавшие пробуются снова.
--   SoundLoader.add(имя, { основной, запасные... }, готово, важность)
--   важность: 2 — предупреждение об опасности, 1 — звуки боя, 0 или nil — остальное; важные грузятся раньше.
--   Одинаковые списки грузятся один раз, ответ получают все, кто просил.
--   готово(id) — какой вариант играть; готово(nil) — пока играть нечего (попытки ещё будут).
--   Может прийти сначала запасной, а потом основной: играть надо последний присланный.

local SoundLoader = {}

SoundLoader.Parallel = 6 -- сколько звуков грузится сразу
SoundLoader.StartDelay = 0.5 -- секунд от первого add до начала загрузки
SoundLoader.Timeout = 20 -- секунд ждать один звук
SoundLoader.RefusedAfter = 5 -- если Roblox уже ответил отказом, дольше этого место в очереди не держим
SoundLoader.FallbackTimeout = 3 -- встроенные файлы лежат на диске, им хватает этого
SoundLoader.Pauses = { 10, 30, 60, 120, 240 } -- паузы перед повторными попытками

-- Всё, что зависит от Roblox, собрано здесь: тест подставляет своё
local env = {}
SoundLoader.env = env
function env.clock()
	return os.clock()
end
function env.wait(t)
	task.wait(t)
end
function env.spawn(fn)
	task.spawn(fn)
end
function env.delay(t, fn)
	task.delay(t, fn)
end
function env.warn(text)
	warn(text)
end
function env.open(id)
	local s = Instance.new("Sound")
	s.Name = "Probe"
	s.SoundId = id
	s.Volume = 0
	s.Parent = game:GetService("SoundService")
	return s
end
function env.ready(s)
	return s.IsLoaded and s.TimeLength > 0
end
function env.close(s)
	s:Destroy()
end
-- "Failure" — Roblox отказал (нет доступа или номера), "Loading" — просто не успел
function env.status(id)
	local ok, status = pcall(function()
		return game:GetService("ContentProvider"):GetAssetFetchStatus(id)
	end)
	return ok and status.Name or "?"
end

-- Ждёт, пока загрузится любой из ids; при нескольких готовых берёт тот, что раньше в списке
local function probe(ids, timeout)
	local sounds = {}
	for i, id in ipairs(ids) do
		sounds[i] = env.open(id)
	end
	local start = env.clock()
	local found = nil
	while true do
		for i, s in ipairs(sounds) do
			if env.ready(s) then
				found = ids[i]
				break
			end
		end
		local waited = env.clock() - start
		if found or waited >= timeout then
			break
		end
		if waited >= SoundLoader.RefusedAfter and #ids == 1 and env.status(ids[1]) == "Failure" then
			break
		end
		env.wait(0.25)
	end
	for _, s in ipairs(sounds) do
		env.close(s)
	end
	return found
end

local queue = {}
local running = 0
local late = {} -- кто не загрузился с прошлого предупреждения

local function report()
	if #late > 0 then
		env.warn("[Звук] не загрузились, попробую ещё: " .. table.concat(late, ", "))
		table.clear(late)
	end
end

local pump
-- В очередь по важности; равные — в порядке добавления
local function enqueue(job)
	local at = #queue + 1
	while at > 1 and queue[at - 1].rank < job.rank do
		at -= 1
	end
	table.insert(queue, at, job)
end

local function answer(job, id)
	job.answered, job.id = true, id
	for _, done in ipairs(job.listeners) do
		done(id)
	end
end

local function work(job)
	local main = job.list[1]
	local builtin = string.find(main, "^rbxasset://") ~= nil
	if builtin then
		-- одни встроенные файлы: берём первый, который есть в этом клиенте; повторять незачем
		answer(job, probe(job.list, SoundLoader.FallbackTimeout))
		return
	end
	if probe({ main }, SoundLoader.Timeout) then
		answer(job, main)
		return
	end
	job.try += 1
	table.insert(late, string.format("%s (%s, %s)", table.concat(job.names, "/"), main, env.status(main)))
	if job.try == 1 then
		local rest = table.move(job.list, 2, #job.list, 1, {})
		answer(job, #rest > 0 and probe(rest, SoundLoader.FallbackTimeout) or nil)
	end
	local pause = SoundLoader.Pauses[job.try]
	if pause then
		env.delay(pause, function()
			enqueue(job)
			pump()
		end)
	end
end

function pump()
	while running < SoundLoader.Parallel and #queue > 0 do
		local job = table.remove(queue, 1)
		running += 1
		env.spawn(function()
			local ok, err = pcall(work, job)
			running -= 1
			if not ok then
				env.warn("[Звук] " .. table.concat(job.names, "/") .. ": " .. tostring(err))
			end
			if running == 0 and #queue == 0 then
				report()
			end
			pump()
		end)
	end
end

local jobs = {} -- [список номеров] = задание
local started = false
function SoundLoader.add(name, list, done, rank)
	if #list == 0 then
		return
	end
	rank = rank or 0
	local key = table.concat(list, " ")
	local job = jobs[key]
	if job then
		table.insert(job.names, name)
		table.insert(job.listeners, done)
		if job.answered then
			done(job.id)
		end
		if rank > job.rank then
			job.rank = rank
			local at = table.find(queue, job)
			if at then
				table.remove(queue, at)
				enqueue(job)
			end
		end
		return
	end
	job = { names = { name }, list = list, listeners = { done }, try = 0, rank = rank }
	jobs[key] = job
	enqueue(job)
	-- Начинаем чуть позже, когда свои звуки добавят все скрипты: иначе первые места займут случайные
	if started then
		pump()
	elseif started == false then
		started = nil
		env.delay(SoundLoader.StartDelay, function()
			started = true
			pump()
		end)
	end
end

return SoundLoader
