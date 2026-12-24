-- Заглушка сервера Roblox для tests/profiles_server.py: службы, события и время, которое двигает сам тест.
local clock = 1000000
local sleepers = {}

local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		error(debug.traceback(co, tostring(err)), 0)
	end
end
local task = {}
function task.wait(t)
	table.insert(sleepers, { at = clock + math.max(t or 0, 0.01), co = coroutine.running() })
	return coroutine.yield()
end
function task.spawn(fn, ...)
	resume(coroutine.create(fn), ...)
end
function task.delay(t, fn, ...)
	local args = table.pack(...)
	task.spawn(function()
		task.wait(t)
		fn(table.unpack(args, 1, args.n))
	end)
end
-- Промотать время вперёд, по порядку будя ждущих
local function advance(seconds)
	local target = clock + seconds
	while true do
		local best
		for i, s in ipairs(sleepers) do
			if s.at <= target and (not best or s.at < sleepers[best].at) then
				best = i
			end
		end
		if not best then
			break
		end
		local s = table.remove(sleepers, best)
		clock = math.max(clock, s.at)
		resume(s.co)
	end
	clock = target
end
local os = { time = function() return math.floor(clock) end, clock = function() return clock end, date = os.date }

local function signal()
	local s = { fns = {} }
	function s:Connect(fn)
		table.insert(self.fns, fn)
	end
	function s:Fire(...)
		for _, fn in ipairs(self.fns) do
			task.spawn(fn, ...)
		end
	end
	return s
end
local sent = {} -- всё, что ушло клиентам: { событие, игрок, данные }
local Instance = {}
function Instance.new(class)
	local o = { ClassName = class, OnServerEvent = signal(), Event = signal() }
	function o:FindFirstChild()
		return nil
	end
	function o:FireClient(player, data)
		table.insert(sent, { self.Name, player, data })
	end
	function o:Fire(...)
		self.Event:Fire(...)
	end
	return setmetatable(o, { __index = function(t, k)
		if k == "Печати" or k == "Победы" then -- числа таблицы игроков
			local v = {}
			rawset(t, k, v)
			return v
		end
		return nil
	end })
end
local function named(name)
	return { __module = name, WaitForChild = function(_, child) return named(child) end }
end

local Players = { PlayerAdded = signal(), PlayerRemoving = signal(), list = {} }
function Players:GetPlayers()
	return self.list
end
function Players:GetPlayerByUserId(id)
	for _, p in ipairs(self.list) do
		if p.UserId == id then
			return p
		end
	end
	return nil
end
local Marketplace = {}
local Enum = { CreatorType = { User = "user", Group = "group" }, ProductPurchaseDecision = { PurchaseGranted = "granted", NotProcessedYet = "notYet" } }
local storeFails = 2 -- столько первых GetDataStore ответят ошибкой: сервер запускается без хранилища
local memory -- хранилище в памяти, подставляется из SessionStore
local services = {
	Players = Players,
	MarketplaceService = Marketplace,
	ReplicatedStorage = named("ReplicatedStorage"),
	RunService = { IsStudio = function() return false end },
	DataStoreService = { GetDataStore = function()
		if storeFails > 0 then
			storeFails -= 1
			error("сбой GetDataStore")
		end
		return memory
	end },
	HttpService = { JSONEncode = function() return "{}" end, GenerateGUID = function() return "guid" end },
}
local closeFns = {}
local game = { PlaceId = 1, CreatorId = 62, CreatorType = "user", JobId = "job", GetService = function(_, n) return services[n] end,
	BindToClose = function(_, fn) table.insert(closeFns, fn) end }
local script = named("Profiles")
local warnings = {}
local function warn(...)
	table.insert(warnings, table.concat({ ... }, " "))
end

local function newPlayer(id)
	local p = { UserId = id, Name = "p" .. id, Parent = Players, attrs = {} }
	function p:GetAttribute(k) return self.attrs[k] end
	local changed = {}
	function p:SetAttribute(k, v)
		local old = self.attrs[k]
		self.attrs[k] = v
		if old ~= v and changed[k] then
			changed[k]:Fire()
		end
	end
	function p:GetAttributeChangedSignal(k)
		changed[k] = changed[k] or signal()
		return changed[k]
	end
	function p:FindFirstChild() return nil end
	function p:Kick() self.kicked = true end
	return p
end
