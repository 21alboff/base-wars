-- ModuleScript "SessionStore" -> ServerScriptService.Server.Profiles
-- Загрузка и запись профиля в DataStore с замком сессии.
--
-- Зачем замок: игрок может выйти с одного сервера и сразу зайти на другой. Если второй сервер прочитает
-- профиль раньше, чем первый допишет последние изменения, покупка или награда пропадёт, а то и выдастся дважды.
-- Поэтому сервер, который загрузил профиль, ставит в запись метку своей сессии и обновляет её при каждом
-- автосохранении. Другой сервер ждёт, пока метку снимут, а если она давно не обновлялась (сервер упал),
-- забирает профиль себе. Свежую метку не забирает никогда: если она так и не освободилась за время ожидания,
-- load отвечает "busy", и профиль открывается только для чтения (отчёт dot 60: так терялись награды).
--
-- Модуль не знает о Roblox: хранилище передаётся снаружи (DataStore или память), поэтому
-- его же гоняет tests/profile.luau.

local SessionStore = {}
SessionStore.__index = SessionStore

local DEFAULTS = {
	lockStale = 180, -- метка старше 3 минут считается брошенной (автосохранение обновляет её раз в минуту)
	loadAttempts = 12, -- сколько раз ждать чужую свежую метку (12 × 5 с = минута), потом "busy"
	lockWait = 5, -- сколько секунд ждать между попытками, если профиль занят другой сессией
	errorAttempts = 4, -- сколько раз повторять запрос, если DataStore ответил ошибкой
	errorWait = 2, -- первая пауза после ошибки, дальше удваивается
}

-- opts: store (объект с UpdateAsync), jobId, now() -> секунды, wait(сек), warn(текст), остальное из DEFAULTS
function SessionStore.new(opts)
	local self = setmetatable({}, SessionStore)
	self.store = assert(opts.store, "нужно хранилище")
	self.jobId = opts.jobId or "local"
	self.now = opts.now or os.time
	self.wait = opts.wait or function() end
	self.warn = opts.warn or function() end
	for k, v in pairs(DEFAULTS) do
		self[k] = opts[k] or v
	end
	self.counter = 0
	return self
end

function SessionStore:newSession()
	self.counter += 1
	return self.jobId .. "#" .. self.counter .. "#" .. tostring(self.now())
end

-- Вызов хранилища с повторами при ошибках. Возвращает true или false и текст последней ошибки.
function SessionStore:call(key, transform)
	local pause = self.errorWait
	local lastErr
	for attempt = 1, self.errorAttempts do
		local ok, err = pcall(function()
			return self.store:UpdateAsync(key, transform)
		end)
		if ok then
			return true
		end
		lastErr = tostring(err)
		self.warn(("Профиль %s: ошибка хранилища (попытка %d): %s"):format(key, attempt, lastErr))
		if attempt < self.errorAttempts then
			self.wait(pause)
			pause *= 2
		end
	end
	return false, lastErr
end

-- Загружает профиль и ставит метку сессии.
-- Возвращает: status, data, session
--   status "ok"     — data содержит сохранённые данные (nil у нового игрока), session — метка этой сессии;
--   status "busy"   — профиль держит другой живой сервер (свежая метка), трогать нельзя;
--   status "error"  — хранилище не ответило, профиль трогать нельзя (иначе затрём настоящие данные).
function SessionStore:load(key)
	local session = self:newSession()
	for attempt = 1, self.loadAttempts do
		local result, loaded
		local ok, err = self:call(key, function(record)
			record = type(record) == "table" and record or {}
			local lock = record.lock
			local fresh = lock and lock.session ~= session and (self.now() - (tonumber(lock.t) or 0)) < self.lockStale
			if fresh then
				result = "locked"
				return nil -- ничего не пишем, ждём; свежую метку не забираем
			end
			record.lock = { session = session, job = self.jobId, t = self.now() }
			result = "ok"
			loaded = record.data
			return record
		end)
		if not ok then
			return "error", err
		end
		if result == "ok" then
			return "ok", loaded, session
		end
		if attempt < self.loadAttempts then
			self.wait(self.lockWait)
		end
	end
	self.warn(("Профиль %s занят другим сервером, открываем только для чтения"):format(key))
	return "busy", "профиль занят другим сервером"
end

-- Записывает данные, если профиль всё ещё за этой сессией. release = true снимает метку (игрок вышел).
-- Возвращает status: "ok" | "lost" (профиль забрала другая сессия, писать больше нельзя) | "error"
function SessionStore:save(key, session, data, release)
	local result
	local ok, err = self:call(key, function(record)
		record = type(record) == "table" and record or {}
		local lock = record.lock
		if not lock or lock.session ~= session then
			result = "lost"
			return nil
		end
		record.data = data
		record.savedAt = self.now()
		if release then
			record.lock = nil
		else
			record.lock = { session = session, job = self.jobId, t = self.now() }
		end
		result = "ok"
		return record
	end)
	if not ok then
		return "error", err
	end
	return result
end

-- Хранилище в памяти: для Studio без публикации и для тестов. Ведёт себя как DataStore:
-- функция получает копию записи и может отказаться от записи, вернув nil.
function SessionStore.memoryStore()
	local data = {}
	local store = { data = data, calls = 0, failNext = 0 }
	local function copy(v)
		if type(v) ~= "table" then
			return v
		end
		local t = {}
		for k, x in pairs(v) do
			t[k] = copy(x)
		end
		return t
	end
	function store:UpdateAsync(key, transform)
		self.calls += 1
		if self.failNext > 0 then
			self.failNext -= 1
			error("имитация сбоя хранилища")
		end
		local new = transform(copy(data[key]))
		if new ~= nil then
			data[key] = copy(new)
		end
		return copy(data[key])
	end
	return store
end

return SessionStore
