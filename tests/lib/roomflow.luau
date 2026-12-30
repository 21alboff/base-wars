-- Сценарии переходов лобби ↔ комната матча (план dot, отчёт 146). Собирает и запускает tests/roomflow.py.

------------------------------------------------------------------
-- Время: каждый task.wait усыпляет свою корутину, будит их advance
------------------------------------------------------------------
local clock = 1000
local sleepers, order = {}, 0
os = setmetatable({ clock = function() return clock end, time = function() return math.floor(clock) end }, { __index = os })

local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		error(debug.traceback(co, tostring(err)), 0)
	end
end
local function sleep(t, co)
	order += 1
	table.insert(sleepers, { at = clock + math.max(t or 0, 0.03), n = order, co = co })
end
task = {}
function task.wait(t)
	local from = clock
	sleep(t, coroutine.running())
	coroutine.yield()
	return clock - from
end
function task.spawn(f, ...)
	resume(coroutine.create(f), ...)
end
function task.delay(t, f, ...)
	local args = table.pack(...)
	sleep(t, coroutine.create(function()
		f(table.unpack(args, 1, args.n))
	end))
end
function task.defer(f, ...)
	task.delay(0, f, ...)
end
local function advance(seconds)
	local target = clock + seconds
	while true do
		local best
		for i, s in ipairs(sleepers) do
			if s.at <= target and (not best or s.at < sleepers[best].at or (s.at == sleepers[best].at and s.n < sleepers[best].n)) then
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
local function until_(cond, limit)
	local stop = clock + limit
	while not cond() and clock < stop do
		advance(0.5)
	end
	return cond()
end
-- обработчики события идут каждый в своей корутине, как в Roblox
local function fire(sig, ...)
	for _, f in ipairs(table.clone(sig.handlers)) do
		task.spawn(f, ...)
	end
end

------------------------------------------------------------------
-- Службы: переносы, игроки, профили
------------------------------------------------------------------
game.PlaceId = 777
game.JobId = "job"
game.PrivateServerId = ""
game.PrivateServerOwnerId = 0
rawset(game:GetService("RunService"), "IsStudio", function() return false end)

local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = copy(x)
	end
	return out
end
local baseNew = Instance.new
Instance.new = function(class, parent)
	local o = baseNew(class, parent)
	if class == "TeleportOptions" then
		local data
		rawset(o, "SetTeleportData", function(_, d) data = copy(d) end)
		rawset(o, "GetTeleportData", function() return data end)
	end
	return o
end

local Teleport = game:GetService("TeleportService")
local moves = {} -- журнал переносов: { players, data, code, options }
local refuse = 0 -- столько ближайших переносов Roblox отклонит сразу
local failed = { handlers = {} }
function failed:Connect(f)
	table.insert(self.handlers, f)
end
rawset(Teleport, "TeleportInitFailed", failed)
rawset(Teleport, "TeleportAsync", function(_, _place, players, options)
	assert(#players > 0, "перенос без игроков")
	for _, p in ipairs(players) do
		assert(p.Parent == game:GetService("Players"), "переносим вышедшего игрока")
	end
	if refuse > 0 then
		refuse -= 1
		error("Roblox отказал")
	end
	table.insert(moves, { players = table.clone(players), data = options:GetTeleportData(), code = options.ReservedServerAccessCode, options = options })
	return { ReservedServerAccessCode = "code" .. #moves }
end)
local function teleportFails(player, move, result)
	fire(failed, player, result or "Failure", "сбой", 777, move.options)
end

local Players = game:GetService("Players")
local list = {}
rawset(Players, "__players", list)
rawset(Players, "GetPlayerByUserId", function(_, id)
	for _, p in ipairs(list) do
		if p.UserId == id then
			return p
		end
	end
	return nil
end)
local function giveBody(p)
	local body = Instance.new("Model")
	body.Name = p.Name
	local hum = Instance.new("Humanoid")
	hum.MaxHealth, hum.Health, hum.WalkSpeed = 100, 100, 16
	hum.Parent = body
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.CFrame = CFrame.new(workspace:FindFirstChild("LobbySpawn").Position + Vector3.new(0, 4, 0))
	root.Parent = body
	body.PrimaryPart = root
	body.Parent = workspace
	p.Character = body
	fire(p.CharacterAdded, body)
end
-- join = { data = билет, body = false — персонаж ещё грузится }
local function enter(id, join)
	join = join or {}
	local p = Instance.new("Player")
	p.Name, p.DisplayName, p.UserId = "И" .. id, "Игрок" .. id, id
	p.Parent = Players
	rawset(p, "GetJoinData", function()
		return { SourcePlaceId = join.data and 777 or nil, TeleportData = copy(join.data) }
	end)
	local waiting = {}
	local added = p.CharacterAdded
	added.Wait = function()
		table.insert(waiting, coroutine.running())
		return coroutine.yield()
	end
	added:Connect(function(body)
		for _, co in ipairs(waiting) do
			resume(co, body)
		end
		table.clear(waiting)
	end)
	table.insert(list, p)
	fire(Players.PlayerAdded, p)
	if join.body ~= false then
		giveBody(p)
	end
	return p
end
local function leave(p)
	fire(Players.PlayerRemoving, p)
	table.remove(list, table.find(list, p))
	p.Parent = nil
end

local Profiles = require("Profiles")
local save = { ok = true, takes = 0, calls = 0 }
Profiles.saveBeforeMove = function()
	save.calls += 1
	if save.takes > 0 then
		task.wait(save.takes)
	end
	return save.ok
end

------------------------------------------------------------------
-- Помощники проверок
------------------------------------------------------------------
local Modes, Config = require("Modes"), require("Config")
local BotHero = require("BotHero")
local CLASS = Config.HeroClasses.order[2] -- не тот, что ставится сам
local errors = 0
local function check(name, ok)
	if not ok then
		errors += 1
		print("ОШИБКА: " .. name)
	end
end
local remotes
local function say(p, ...) -- игрок шлёт событие лобби
	advance(1) -- не чаще лимита нажатий
	for _, f in ipairs(remotes.Lobby.OnServerEvent.handlers) do
		task.spawn(f, p, ...)
	end
end
local function last(remote, p)
	for i = #__FIRED, 1, -1 do
		local f = __FIRED[i]
		if f.remote == remote and f.player == p then
			return f.data
		end
	end
	return nil
end
local function status(p)
	local d = last("Lobby", p)
	return d and d.status
end
local function noticed(p, text)
	for _, f in ipairs(__FIRED) do
		if f.remote == "State" and f.player == p and type(f.data) == "table" then
			local s = f.data.notice or f.data.message
			if type(s) == "string" and string.find(s, text, 1, true) then
				return true
			end
		end
	end
	return false
end
local function movesOf(p)
	local n = 0
	for _, m in ipairs(moves) do
		if table.find(m.players, p) then
			n += 1
		end
	end
	return n
end
-- buildTime: столько секунд строится карта (без него она готова сразу); сервер при этом не ждём
local function startServer(kind, buildTime)
	if kind == "room" then
		game.PrivateServerId = "ROOM1"
	end
	task.spawn(function()
		if buildTime then
			local Visuals = require("Visuals")
			local build = Visuals.buildWorld
			Visuals.buildWorld = function(...)
				task.wait(buildTime)
				return build(...)
			end
		end
		require("BattleServer")
	end)
	remotes = game:GetService("ReplicatedStorage"):FindFirstChild("BattleRemotes")
	advance(buildTime and 1 or 20) -- мир построен
end
local function ticket(mode, sides, extra)
	local cfg = Modes.makeConfig(mode, { {} }, "easy", { [1] = "Kingdom" }, true, { [1] = CLASS })
	cfg.sides = sides
	cfg.attempt = 1
	for k, v in pairs(extra or {}) do
		cfg[k] = v
	end
	return cfg
end
local function playing()
	return workspace:GetAttribute("BattleTurn") ~= nil
end
-- Доиграть матч до конца: столько длится бой, если никто ничего не делает
local function finishMatch()
	local from = clock
	local done = until_(function() return not playing() end, 9000)
	print("-- матч длился", clock - from, last("State", list[1]) and last("State", list[1]).message)
	return done
end

------------------------------------------------------------------
-- Сценарии
------------------------------------------------------------------
local SCENARIOS = {}

SCENARIOS["2 на 2: приехали в разном порядке"] = function()
	startServer("room")
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	local p = {}
	for _, id in ipairs({ 4, 2, 1 }) do
		p[id] = enter(id, { data = data })
		advance(2)
	end
	check("без четвёртого не начали", not playing())
	p[3] = enter(3, { data = data })
	check("матч начался", until_(playing, 20))
	for id, want in pairs({ [1] = { 1, 1 }, [2] = { 1, 2 }, [3] = { 2, 1 }, [4] = { 2, 2 } }) do
		check("место игрока " .. id, p[id]:GetAttribute("MatchSide") == want[1] and p[id]:GetAttribute("MatchSlot") == want[2])
	end
	for side = 1, 2 do
		for slot = 1, 2 do
			check("лишний бот", not BotHero.has(side, slot))
		end
	end
	advance(80) -- заставка (игроки молчат, сервер ждёт до срока) и выбор класса позади, состояние матча разослано
	local id = last("State", p[1]).matchId
	for i = 2, 4 do
		check("все в одном матче", last("State", p[i]).matchId == id)
	end
end

-- Заставка начала матча (Server.MatchIntro): кто смотрит, кого ждут
local function introOn()
	return workspace:GetAttribute("MatchIntro") ~= nil
end
local function introDone(p) -- досмотрел или нажал «Пропустить»
	fire(remotes.Intro.OnServerEvent, p)
end
local function introProfiles(seen) -- seen[id] = true: полную заставку уже видел
	local data = {}
	Profiles.get = function(p)
		data[p.UserId] = data[p.UserId] or { introSeen = seen[p.UserId] == true }
		return data[p.UserId]
	end
	Profiles.update = function(p, fn)
		return fn(Profiles.get(p))
	end
	return data
end

SCENARIOS["заставка: двое новичков, один пропустил"] = function()
	startServer("room")
	local data = introProfiles({})
	local cfg = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = cfg }), enter(2, { data = cfg })
	check("заставка началась", until_(introOn, 20))
	advance(1)
	check("обоим полная", introOn() and a:GetAttribute("MatchIntro") == "full" and b:GetAttribute("MatchIntro") == "full")
	local cast = workspace:FindFirstChild("MatchIntroCast")
	check("действующие лица на месте", cast ~= nil and cast:FindFirstChild("King") ~= nil and cast:FindFirstChild("Citadel2") ~= nil and cast:FindFirstChild("Focus") ~= nil)
	check("карта подгружается вокруг сцены", a.ReplicationFocus ~= nil and a.ReplicationFocus == cast:FindFirstChild("Focus"))
	check("в истории свои расы", workspace:GetAttribute("MatchIntro") == "Kingdom|Midnight")
	introDone(a)
	advance(3)
	check("пропустившему карта подгружается вокруг героя", a.ReplicationFocus == nil)
	local hum = a.Character:FindFirstChildOfClass("Humanoid")
	local before = hum.Health
	require("Heroes").damageHero(a, 30, {}, a.Character.PrimaryPart.Position + Vector3.new(0, 0, 3), {})
	check("пропустившего не бьют, пока другой смотрит", hum.Health == before)
	check("пропустивший ждёт второго", introOn() and a:GetAttribute("MatchIntro") == nil and b:GetAttribute("MatchIntro") == "full")
	check("выбор класса ещё не открыт", workspace:GetAttribute("ClassPickUntil") == nil)
	check("метка у пропустившего", data[1].introSeen == true and data[2].introSeen == false)
	introDone(b)
	advance(1)
	check("оба готовы: начался выбор класса", not introOn() and workspace:GetAttribute("ClassPickUntil") ~= nil)
	check("метка у обоих", data[2].introSeen == true)
	check("после истории на карте ничего не осталось", workspace:FindFirstChild("MatchIntroCast") == nil)
	check("герои у своих алтарей", a.Character.PrimaryPart.Position.X * b.Character.PrimaryPart.Position.X < 0)
	check("бить пока нельзя", require("Heroes").choosing(a) and require("Heroes").choosing(b))
	advance(15)
	check("выбор позади, бить можно", not require("Heroes").choosing(a))
end

SCENARIOS["время на первую способность идёт с её окна"] = function()
	startServer("room")
	introProfiles({ [1] = true, [2] = true })
	local cfg = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = cfg }), enter(2, { data = cfg })
	check("матч начался", until_(playing, 20))
	advance(1)
	introDone(a)
	introDone(b)
	local HC = Config.HeroClasses
	check("идёт выбор класса", until_(function() return workspace:GetAttribute("ClassPickUntil") ~= nil end, 5))
	local started = clock
	advance(6)
	local other = a:GetAttribute("HeroClass") == "rogue" and "mage" or "rogue"
	fire(game:GetService("ReplicatedStorage"):FindFirstChild("ChooseClass", true).OnServerEvent, a, other)
	advance(0.5)
	check("класс выбран, способность ещё нет", a:GetAttribute("ClassOpen") == nil and a:GetAttribute("Skill_Q") == nil)
	check("выбор запомнится в профиле, а невыбранный нет", a:GetAttribute("ClassPicked") == other and b:GetAttribute("ClassPicked") == nil)
	check("бой начался в свой срок", until_(function() return workspace:GetAttribute("ClassPickUntil") == nil end, 20) and clock - started <= HC.pickTime + 1)
	advance(1)
	check("за игрока ещё не выбрали", a:GetAttribute("Skill_Q") == nil)
	advance(started + 6 + HC.skillTime - 1 - clock)
	check("срок идёт с открытия окна", a:GetAttribute("Skill_Q") == nil)
	advance(3)
	check("срок вышел: первый вариант", a:GetAttribute("Skill_Q") == "A")
	advance(10)
	check("кто ничего не нажал, тоже со способностью", b:GetAttribute("Skill_Q") ~= nil)
end

SCENARIOS["заставка: видевший не ждёт новичка"] = function()
	startServer("room")
	local data = introProfiles({ [1] = true })
	local cfg = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = cfg }), enter(2, { data = cfg })
	check("матч начался", until_(playing, 20))
	advance(1)
	check("окно способности ждёт конца заставки", a:GetAttribute("ArenaWait") == true and b:GetAttribute("ArenaWait") == true)
	check("обоим короткая", a:GetAttribute("MatchIntro") == "short" and b:GetAttribute("MatchIntro") == "short")
	introDone(a)
	introDone(b)
	advance(1)
	check("дальше выбор класса", not introOn())
	check("заставка кончилась, окна открыты", a:GetAttribute("ArenaWait") == nil and b:GetAttribute("ArenaWait") == nil)
	check("новичок увидит полную в другой раз", data[2].introSeen == false)
end

SCENARIOS["заставка: соперник вышел посреди неё"] = function()
	startServer("room")
	introProfiles({})
	local cfg = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = cfg }), enter(2, { data = cfg })
	check("заставка началась", until_(introOn, 20))
	advance(2)
	introDone(a)
	leave(b)
	advance(1)
	check("оставшийся не ждёт", not introOn() and until_(playing, 5))
	check("за вышедшего встал бот", BotHero.has(2, 1))
end

SCENARIOS["заставка: вышел единственный игрок"] = function()
	startServer("room")
	introProfiles({})
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }) })
	check("заставка началась", until_(introOn, 20))
	advance(2)
	check("смотрит полную", a:GetAttribute("MatchIntro") == "full")
	leave(a)
	advance(5)
	check("матч свёрнут, меток нет", not playing() and not introOn())
end

SCENARIOS["заставка: экран игрока молчит"] = function()
	startServer("room")
	local data = introProfiles({})
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }) })
	check("заставка началась", until_(introOn, 20))
	advance(70)
	check("полная ещё идёт", introOn())
	advance(12)
	check("действующие лица убраны", workspace:FindFirstChild("MatchIntroCast") == nil)
	check("дольше срока не ждём", not introOn() and a:GetAttribute("MatchIntro") == nil and playing())
	check("оборванный по сроку показ просмотром не считается", data[1].introSeen == false)
	local arena = workspace:FindFirstChild("Arena")
	for _, m in ipairs(arena:GetChildren()) do
		check("актёр остался на поле", m:GetAttribute("IntroCast") == nil)
	end
end

SCENARIOS["перенос сорвался у одного"] = function()
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "mode", "duel")
	say(b, "mode", "duel")
	advance(1)
	check("оба уехали одним переносом", #moves == 1 and #moves[1].players == 2)
	leave(a) -- доехал
	teleportFails(b, moves[1])
	advance(1)
	check("повтор только ему, по коду комнаты", #moves == 2 and #moves[2].players == 1 and moves[2].players[1] == b and moves[2].code == "code1")
	teleportFails(b, moves[1]) -- поздний отказ первой попытки
	advance(1)
	check("поздний отказ не отменяет повтор", status(b) == "moving" and #moves == 2)
	teleportFails(b, moves[2])
	advance(1)
	check("второго повтора нет, игрок свободен", #moves == 2 and status(b) == "idle")
	say(b, "mode", "duel")
	check("может искать снова", status(b) == "queued")
end

SCENARIOS["перенос долгий"] = function()
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "mode", "duel")
	say(b, "mode", "duel")
	advance(45)
	check("через 45 с игрок ещё в переносе", status(a) == "moving")
	say(a, "mode", "bot")
	check("второй билет не выдан", #moves == 1)
	advance(20)
	check("через минуту свободен", status(a) == "idle")
	say(a, "mode", "bot")
	advance(1)
	check("новый перенос", #moves == 2)
	teleportFails(a, moves[2], "Enum.TeleportResult.IsTeleporting")
	advance(1)
	check("прежний перенос ещё идёт: третьего не начинаем", #moves == 2 and status(a) == "moving")
end

SCENARIOS["вернулся, вышел и зашёл заново"] = function()
	startServer("lobby")
	local data = { backFromMatch = true, room = "M1", parties = { { 1, 2 } } }
	local a = enter(1, { data = data })
	advance(5)
	leave(a)
	a = enter(1) -- обычный вход
	advance(5)
	local b = enter(2, { data = data })
	advance(5)
	check("старая группа не собралась сама", last("Lobby", a).party == nil and last("Lobby", b).party == nil)
end

SCENARIOS["ждали арену вдвоём, один ушёл"] = function()
	startServer("lobby")
	local z = enter(9)
	advance(2)
	say(z, "bot", "tutorial")
	advance(3)
	check("арена занята", status(z) == "playing")
	refuse = 100 -- Roblox не открывает комнаты: пара ждёт арену здесь
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "mode", "duel")
	say(b, "mode", "duel")
	advance(30)
	check("оба ждут", status(a) == "queued" and status(b) == "queued")
	refuse = 0
	advance(20)
	check("вместе они ждут арену, не комнату", movesOf(a) == 0)
	say(b, "cancel")
	local c = enter(3)
	advance(2)
	say(c, "mode", "duel")
	advance(2)
	check("новый соперник нашёлся", movesOf(a) == 1 and movesOf(c) == 1)
end

SCENARIOS["2 против ботов: разная сложность"] = function()
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "mode", "teambot", "hard")
	say(b, "mode", "teambot", "easy")
	advance(1)
	check("играют на той, что легче", #moves == 1 and moves[1].data.difficulty == "easy")
	check("выбравшему другую сказали", noticed(a, "Напарник выбрал") and not noticed(b, "Напарник выбрал"))
end

SCENARIOS["искал соперника, сыграл с ботом"] = function()
	startServer("lobby")
	local a = enter(1)
	advance(2)
	say(a, "mode", "duel")
	check("ждёт", status(a) == "queued")
	say(a, "mode", "bot", "easy")
	advance(1)
	check("уехал на бой с ботом", #moves == 1 and moves[1].data.mode == "bot" and moves[1].data.difficulty == "easy")
	local b = enter(2)
	advance(2)
	say(b, "mode", "duel")
	advance(2)
	check("старая заявка снята", status(b) == "queued")
end

SCENARIOS["нажал «Найти бой» и сразу вышел из круга"] = function()
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	for _, args in ipairs({ { "mode", "duel" }, { "cancel" } }) do -- одно за другим, без паузы
		for _, f in ipairs(remotes.Lobby.OnServerEvent.handlers) do
			task.spawn(f, a, table.unpack(args))
		end
	end
	advance(1)
	check("заявка снята", status(a) == "idle")
	say(b, "mode", "duel")
	advance(3)
	check("в матч не унесло", #moves == 0)
end

SCENARIOS["вышел, снова начал и снова вышел за миг"] = function()
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	local function send(...)
		for _, f in ipairs(remotes.Lobby.OnServerEvent.handlers) do
			task.spawn(f, a, ...)
		end
	end
	send("mode", "duel")
	advance(0.2)
	send("cancel")
	advance(0.15)
	send("mode", "duel")
	check("вторая заявка принята", status(a) == "queued")
	advance(0.05)
	send("cancel") -- через 0,2 с после первой отмены
	check("вторая отмена снимает заявку сразу", status(a) == "idle")
	local before = #__FIRED
	for _ = 1, 10 do
		send("cancel")
	end
	check("пустые отмены подряд остаются без ответа", #__FIRED == before)
	say(b, "mode", "duel")
	advance(3)
	check("в матч не унесло", #moves == 0)
end

SCENARIOS["в группе есть новичок"] = function()
	local wins = { 50, 0, 3 }
	Profiles.get = function(p)
		return { stats = { byMode = { bot = { wins = wins[p.UserId] }, tutorial = { wins = 9 } } } }
	end
	startServer("lobby")
	local a, b, c = enter(1), enter(2), enter(3)
	advance(2)
	say(a, "invite", c)
	say(c, "accept", a)
	check("двое опытных", last("Lobby", a).party.green == false)
	say(a, "invite", b)
	say(b, "accept", a)
	check("новичок в группе: лидер знает", last("Lobby", a).party.green == true)
	Profiles.get = function() end -- профиль не загрузился: судим по уроку
	a:SetAttribute("TutorialDone", true)
	b:SetAttribute("TutorialDone", true)
	c:SetAttribute("TutorialDone", true)
	say(a, "hello")
	check("без профиля урок пройден у всех", last("Lobby", a).party.green == false)
	b:SetAttribute("TutorialDone", false)
	check("без профиля урок не пройден: лидер узнал сам", last("Lobby", a).party.green == true)
end

SCENARIOS["профиль друга догрузился в группе"] = function()
	local wins, changed, loaded, ready = { 50, 50 }, nil, nil, true
	Profiles.onLoaded = function(fn)
		loaded = fn
	end
	Profiles.get = function(p)
		return ready and { stats = { byMode = { bot = { wins = wins[p.UserId] } } } } or nil
	end
	Profiles.onChanged = function(fn)
		local before = changed
		changed = function(...)
			if before then
				before(...)
			end
			fn(...)
		end
	end
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "invite", b)
	say(b, "accept", a)
	say(a, "partyMode", "teambot", "normal")
	say(b, "ready", true)
	advance(3)
	local before = #__FIRED
	changed(b, Profiles.get(b)) -- профиль сменился, совет прежний
	check("совет тот же: лишней сводки нет", #__FIRED == before)
	wins[2] = 0
	changed(b, Profiles.get(b))
	check("лидер сразу узнал про новичка", last("Lobby", a).party.green == true)
	check("сводка одна на каждого", #__FIRED == before + 2)
	check("«Готов» остался", last("Lobby", a).party.allReady and last("Lobby", b).party.allReady)
	changed(b, Profiles.get(b))
	check("второй раз не шлём", #__FIRED == before + 2)
	-- профиля ещё нет, урок у обоих пройден; первая загрузка показывает новичка
	ready = false
	a:SetAttribute("TutorialDone", true)
	b:SetAttribute("TutorialDone", true)
	check("без профиля группа опытная", last("Lobby", a).party.green == false)
	ready = true
	loaded(b, Profiles.get(b))
	check("профиль загрузился: лидер узнал", last("Lobby", a).party.green == true)
end

SCENARIOS["лидер запускает не то, на что согласились"] = function()
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "invite", b)
	say(b, "accept", a)
	local function agree()
		say(a, "partyMode", "teambot", "easy")
		say(b, "ready", true)
		check("друг согласен на Лёгкого", last("Lobby", a).party.allReady)
	end
	for _, ask in ipairs({ { "mode", "teambot", "hard" }, { "mode", "bot", "hard" }, { "bot", "hard" }, { "mode", "duel" }, { "pvp" } }) do
		agree()
		say(a, table.unpack(ask))
		advance(1)
		local name = table.concat(ask, " ")
		check("без нового согласия не начали: " .. name, #moves == 0 and status(a) == "idle")
		check("друга спрашивают снова: " .. name, not last("Lobby", b).party.allReady)
	end
	agree()
	say(a, "mode", "bot", "easy") -- то же самое другим путём: согласие в силе
	advance(1)
	check("на своё согласие начали", #moves == 1 and moves[1].data.mode == "teambot" and moves[1].data.difficulty == "easy")
end

SCENARIOS["двое искали пару, сыграли против ботов"] = function()
	startServer("lobby")
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "invite", b)
	say(b, "accept", a)
	say(a, "partyMode", "team")
	say(b, "ready", true)
	say(a, "start")
	check("группа ищет", status(a) == "queued" and status(b) == "queued")
	say(a, "partyMode", "teambot", "easy")
	check("поиск снят, напарника спрашиваем снова", status(a) == "idle" and not last("Lobby", a).party.allReady)
	say(b, "ready", true)
	say(a, "start", "easy")
	advance(1)
	check("поехали вдвоём против ботов", #moves == 1 and #moves[1].players == 2 and moves[1].data.mode == "teambot")
end

SCENARIOS["в комнате нажал «В лобби» до начала"] = function()
	startServer("room")
	local data = ticket("duel", { { 1 }, { 2 } })
	local a = enter(1, { data = data })
	say(a, "toLobby")
	advance(1)
	check("уезжает", movesOf(a) == 1)
	local b = enter(2, { data = data })
	advance(10)
	check("бой с уезжающим не начался", not playing())
	leave(a)
	advance(Modes.ARRIVE_TIMEOUT + 10)
	check("второму сказали и вернули", noticed(b, "Соперник не дошёл") and movesOf(b) == 1)
end

SCENARIOS["вышел, пока записывались профили"] = function()
	startServer("lobby")
	save.takes = 3
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "mode", "duel")
	say(b, "mode", "duel")
	advance(1)
	check("идёт перенос", status(a) == "moving")
	leave(b)
	advance(60)
	check("оставшийся снова в очереди", status(a) == "queued" and #moves == 0)
	local c = enter(3)
	advance(2)
	say(c, "mode", "duel")
	advance(10)
	check("собрался с новым ровно один раз", #moves == 1 and movesOf(a) == 1 and movesOf(c) == 1)
end

SCENARIOS["профиль не записан: играем на месте"] = function()
	startServer("lobby")
	save.ok = false
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "mode", "duel")
	say(b, "mode", "duel")
	check("матч на арене лобби", until_(playing, 30))
	check("переносов не было, записывали дважды", #moves == 0 and save.calls == 2)
	check("оба в матче", a:GetAttribute("MatchSide") ~= nil and b:GetAttribute("MatchSide") ~= nil)
end

SCENARIOS["Roblox не открывает комнату"] = function()
	startServer("lobby")
	refuse = 100
	local a, b = enter(1), enter(2)
	advance(2)
	say(a, "mode", "duel")
	say(b, "mode", "duel")
	check("после отказов матч на арене лобби", until_(playing, 60))
	check("игроки не числятся в переносе", status(a) == "playing" and status(b) == "playing")
end

SCENARIOS["полный матч и возврат без записи"] = function()
	startServer("room")
	local data = ticket("bot", { { 1 }, {} })
	local a = enter(1, { data = data })
	check("матч с ботом начался", until_(playing, 20))
	check("класс и раса из билета", a:GetAttribute("HeroClass") == CLASS and a:GetAttribute("Race") == "Kingdom")
	check("класс из билета важнее сохранённого", a:GetAttribute("ClassBrought") == true and a:GetAttribute("ClassPicked") == nil)
	check("матч доигран", finishMatch())
	check("итог записан один раз", #Profiles.matches == 1)
	save.ok = false
	advance(Modes.BACK_TO_LOBBY_AFTER + 10)
	check("ждём запись, не переносим", #moves == 0)
	advance(40)
	check("после шести неудач всё же перенесли", #moves == 1 and moves[1].data.backFromMatch == true)
	check("класс едет обратно", moves[1].data.classes["1"] == CLASS and moves[1].data.room == "ROOM1")
	-- 12. Roblox принял перенос, а игрок остался
	advance(35)
	check("об этом сказали", noticed(a, "Не получилось вернуться"))
	save.ok = true
	say(a, "toLobby")
	advance(1)
	check("кнопка «В лобби» снова работает", #moves == 2)
end

SCENARIOS["ещё раз: способность прошлого матча не переносится"] = function()
	startServer("room")
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }, { difficulty = "hard" }) })
	check("бой начался", until_(playing, 20))
	check("игра выбрала за игрока", until_(function() return a:GetAttribute("Skill_Q") ~= nil end, 60))
	check("бой доигран", finishMatch())
	advance(1)
	for _, f in ipairs(remotes.Lobby.OnServerEvent.handlers) do
		task.spawn(f, a, "again")
	end
	check("второй бой: способность снова на выбор", until_(function() return playing() and workspace:GetAttribute("ClassPickUntil") ~= nil end, 60)
		and a:GetAttribute("Skill_Q") == nil)
end

SCENARIOS["нажал Q до матча: способность всё равно на выбор"] = function()
	startServer("room")
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }, { difficulty = "hard" }) })
	a:SetAttribute("Skill_Q", "A") -- так закрепляет вариант Skills.use, если нажать Q до матча
	check("идёт выбор", until_(function() return playing() and workspace:GetAttribute("ClassPickUntil") ~= nil end, 60))
	check("в матче способность на выбор", a:GetAttribute("Skill_Q") == nil)
	require("Skills").pick(a, "Q", "B")
	advance(60)
	check("выбор живёт весь матч", playing() and a:GetAttribute("Skill_Q") == "B")
	check("бой доигран", finishMatch())
	check("после матча способность снята", a:GetAttribute("Skill_Q") == nil)
end

-- Вне матча умений нет, а щит, облик и копии кончаются вместе с матчем (отчёт dot 380)
SCENARIOS["способности только в матче"] = function()
	startServer("lobby")
	local a = enter(1)
	advance(5)
	local Skills = require("Skills")
	local function send(...)
		for _, f in ipairs(remotes.Parent:FindFirstChild("HeroRemotes").Skill.OnServerEvent.handlers) do
			task.spawn(f, a, ...)
		end
		advance(0.3)
	end
	local at = Vector3.new(0, 0, -5)
	local function ready()
		a:SetAttribute("HeroClass", "mage")
		a:SetAttribute("HeroLevel", 10)
	end
	ready()
	send("pick", "Q", "B")
	send("use", "Q", at)
	check("в лобби способность не выбрать и не применить", a:GetAttribute("Skill_Q") == nil and a:GetAttribute("CD_Q") == nil)
	a:SetAttribute("InTrials", true)
	send("use", "Q", at)
	check("на Арене тоже", a:GetAttribute("Skill_Q") == nil and Skills.absorb(a, 30) == 30)
	a:SetAttribute("InTrials", nil)
	for _, ult in ipairs({ { "A", "ClonesUntil" }, { "B", "FormUntil" } }) do
		a:SetAttribute("MatchSide", 1)
		ready()
		send("pick", "Q", "B")
		send("use", "Q", at)
		check("в матче щит держит удар", Skills.absorb(a, 1) < 1)
		local broken = a:GetAttribute("ShieldBroken") or 0
		send("pick", "R", ult[1])
		send("use", "R", at)
		check("ультимейт работает: " .. ult[2], a:GetAttribute(ult[2]) ~= nil)
		a:SetAttribute("MatchSide", nil)
		advance(0.3)
		check("матч кончился: щита, " .. ult[2] .. " и способностей нет", Skills.absorb(a, 30) == 30 and a:GetAttribute(ult[2]) == nil
			and a:GetAttribute("Skill_Q") == nil and a:GetAttribute("Skill_R") == nil)
		check("оболочка щита погасла вместе с ним", (a:GetAttribute("ShieldBroken") or 0) > broken)
	end
end

-- «Ещё раз» после матча с ботом
local function botMatchDone(difficulty)
	startServer("room")
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }, { difficulty = difficulty or "hard" }) })
	check("бой начался", until_(playing, 20))
	check("бой доигран", finishMatch())
	advance(1)
	return a
end
local function lobbyRoom(p)
	return last("Lobby", p).room
end

SCENARIOS["ещё раз: двойное нажатие и старый отсчёт"] = function()
	local cards, starts = 0, 0
	Profiles.sendReward = function(p, out)
		cards += 1
		check("карточка с номером своего боя", out.matchId ~= nil and out.matchId == p:GetAttribute("MatchId"))
	end
	local Intro = require("MatchIntro")
	local play = Intro.play
	Intro.play = function(...)
		starts += 1
		return play(...)
	end
	local a = botMatchDone()
	local first = last("State", a).matchId
	check("предложено", lobbyRoom(a).canAgain and a:GetAttribute("Rematch") ~= nil)
	local guest = enter(7) -- чужой зашёл между боями
	advance(1)
	check("чужому кнопку не показываем", not lobbyRoom(guest).canAgain and lobbyRoom(a).canAgain)
	leave(guest)
	local hum = a.Character:FindFirstChildOfClass("Humanoid")
	hum.Health = 40 -- ранен
	advance(Modes.BACK_TO_LOBBY_AFTER - 4) -- жмёт под самый конец отсчёта
	for _ = 1, 2 do
		for _, f in ipairs(remotes.Lobby.OnServerEvent.handlers) do
			task.spawn(f, a, "again")
		end
		advance(0.1)
	end
	say(a, "again")
	check("новый бой идёт", until_(playing, 20))
	check("здоровье полное", hum.Health == hum.MaxHealth)
	check("предложение снято", not lobbyRoom(a).canAgain and lobbyRoom(a).backIn == nil and a:GetAttribute("Rematch") == nil)
	advance(Modes.BACK_TO_LOBBY_AFTER + 40)
	check("старый отсчёт никого не увёз", #moves == 0 and playing())
	check("класс и замок те же", a:GetAttribute("HeroClass") == CLASS and a:GetAttribute("Race") == "Kingdom")
	check("герой на своей стороне", a:GetAttribute("MatchSide") == 1)
	check("карточка прошлого боя не повторилась", cards == 1)
	check("второй бой доигран", finishMatch())
	check("номер боя новый", last("State", a).matchId ~= first)
	check("начато ровно два боя", starts == 2)
	check("итог у каждого свой", #Profiles.matches == 2)
	advance(1)
	check("можно и в третий раз", lobbyRoom(a).canAgain and cards == 2)
	advance(Modes.BACK_TO_LOBBY_AFTER + 5)
	check("не нажал: в лобби", #moves == 1 and moves[1].data.backFromMatch == true)
end

SCENARIOS["ещё раз: Средний не по силам"] = function()
	local profile = require("ProfileSchema").defaults()
	local stats = profile.stats
	stats.normalLosses, stats.byMode.bot.wins, profile.introSeen = 1, 5, true
	Profiles.get = function()
		return profile
	end
	local a = botMatchDone("normal")
	check("одно поражение: снова Средний", a:GetAttribute("RematchBot") == "normal" and lobbyRoom(a).againBot == "normal")
	say(a, "again")
	check("второй бой идёт", until_(playing, 20))
	stats.normalLosses = 2 -- проиграл и его
	check("второй бой доигран", finishMatch())
	advance(1)
	check("два подряд: предложен Лёгкий", a:GetAttribute("RematchBot") == "easy" and lobbyRoom(a).againBot == "easy")
	say(a, "again")
	check("третий бой идёт", until_(playing, 20))
	stats.normalLosses = 0 -- победил Лёгкого
	check("третий бой доигран", finishMatch())
	check("третий бой был с Лёгким", Profiles.matches[3].info.difficulty == "easy" and Profiles.matches[2].info.difficulty == "normal")
	advance(1)
	check("после победы сами не поднимаем", a:GetAttribute("RematchBot") == "easy")
	advance(Modes.BACK_TO_LOBBY_AFTER + 5)
	check("предложение кончилось", a:GetAttribute("RematchBot") == nil and #moves == 1)
end

SCENARIOS["ещё раз: прогресс догрузился при кнопке"] = function()
	local profile, busy = require("ProfileSchema").defaults(), true
	local stats = profile.stats
	stats.normalLosses, stats.byMode.bot.wins, profile.introSeen = 2, 5, true
	Profiles.get = function()
		return profile
	end
	Profiles.isBusy = function()
		return busy
	end
	local a = botMatchDone("normal")
	local untilT = a:GetAttribute("Rematch")
	check("прогресса нет: пока Средний", a:GetAttribute("RematchBot") == "normal" and untilT ~= nil)
	busy = false
	advance(2)
	check("догрузился: на кнопке Лёгкий", a:GetAttribute("RematchBot") == "easy" and lobbyRoom(a).againBot == "easy")
	check("отсчёт прежний", a:GetAttribute("Rematch") == untilT)
	say(a, "again")
	check("новый бой идёт", until_(playing, 20))
	check("новый бой доигран", finishMatch())
	check("бой был с Лёгким", Profiles.matches[2].info.difficulty == "easy")
end

SCENARIOS["ещё раз: нажал и сразу вышел"] = function()
	local a = botMatchDone()
	say(a, "again")
	leave(a)
	advance(60)
	check("без игрока бой не идёт", not playing())
	check("никого не переносили", #moves == 0)
end

SCENARIOS["ещё раз: сначала нажал «В лобби»"] = function()
	local a = botMatchDone()
	save.takes = 5
	say(a, "toLobby")
	say(a, "again")
	advance(1)
	check("предложение снято", not lobbyRoom(a).canAgain and a:GetAttribute("Rematch") == nil)
	advance(40)
	check("нового боя нет", not playing())
	check("увезли", movesOf(a) >= 1)
end

SCENARIOS["ещё раз: вышел из второго боя"] = function()
	local a = botMatchDone()
	say(a, "again")
	check("новый бой идёт", until_(playing, 20))
	advance(60)
	say(a, "leave", last("State", a).matchId)
	advance(5)
	check("после выхода не предлагаем", not lobbyRoom(a).canAgain)
	check("увезли в лобби", movesOf(a) == 1)
end

-- Отчёты dot 463, 464: соперник сбежал, а новичку доставался Средний бот
SCENARIOS["соперники вышли: против новичка Лёгкий"] = function()
	startServer("room")
	local wins = { [1] = 0, [2] = 50, [3] = 50, [4] = 50 }
	Profiles.get = function(p)
		return { introSeen = true, stats = { byMode = { duel = { wins = wins[p.UserId] } } } }
	end
	Profiles.update = function(p, fn)
		return fn(Profiles.get(p))
	end
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	local p = {}
	for id = 1, 4 do
		p[id] = enter(id, { data = data })
	end
	check("бой идёт", until_(function() return playing() and not workspace:GetAttribute("ClassPickUntil") end, 90))
	advance(5)
	local function level(side, slot)
		local brain = BotHero.has(side, slot) and BotHero.brain(side, slot)
		return brain and brain.difficulty
	end
	require("Heroes").addXp(p[3], 400)
	leave(p[3])
	advance(1)
	check("напарнику оставшегося достаётся обычный бот", level(2, 1) == Config.Bot.default)
	local xp = BotHero.brain(2, 1).xp
	leave(p[4])
	advance(1)
	check("за опустевшую базу оба бота Лёгкие", level(2, 1) == "easy" and level(2, 2) == "easy")
	check("опыт прежнего бота на месте", BotHero.brain(2, 1).xp >= xp and xp >= 400)
	leave(p[2])
	advance(1)
	check("напарник новичка остаётся обычным", level(1, 2) == Config.Bot.default)
end

-- Отчёт dot 494: выбор уровня, открытый вышедшим, Лёгкий забирал сразу, хотя должен ждать отставшего новичка
SCENARIOS["соперник вышел при открытом выборе: Лёгкий ждёт"] = function()
	startServer("room")
	local wins = { 0, 50 }
	Profiles.get = function(p)
		return { introSeen = true, stats = { byMode = { duel = { wins = wins[p.UserId] } } } }
	end
	Profiles.update = function(p, fn)
		return fn(Profiles.get(p))
	end
	local data = ticket("duel", { { 1 }, { 2 } })
	enter(1, { data = data })
	local b = enter(2, { data = data })
	check("бой идёт", until_(function() return playing() and not workspace:GetAttribute("ClassPickUntil") end, 90))
	local start, st, mine = BotHero.start, nil, nil
	BotHero.start = function(m, ...)
		st, mine = m.armies[2], m.armies[1]
		st.treasury, st.totalIncome = 60, 60
		st.choice = { level = 2, deadline = os.clock() + 100, votes = {} }
		return start(m, ...)
	end
	leave(b)
	advance(2)
	BotHero.start = start
	check("за вышедшего Лёгкий", BotHero.has(2, 1) and BotHero.brain(2, 1).difficulty == "easy")
	check("открытый выбор закончился", until_(function() return st.choice == nil end, 60)) -- казну считают с начала боя
	check("уровень не взят, золото в казне", st.level == 1 and st.treasury >= 60)
	mine.totalIncome = 500
	check("новичок догнал по золоту: бот берёт уровень", until_(function() return st.level == 2 end, 5))
end

SCENARIOS["соперник вышел: против опытного Средний"] = function()
	startServer("room")
	Profiles.get = function()
		return { introSeen = true, stats = { byMode = { duel = { wins = 50 } } } }
	end
	Profiles.update = function(p, fn)
		return fn(Profiles.get(p))
	end
	local data = ticket("duel", { { 1 }, { 2 } })
	enter(1, { data = data })
	local b = enter(2, { data = data })
	check("бой идёт", until_(function() return playing() and not workspace:GetAttribute("ClassPickUntil") end, 90))
	leave(b)
	advance(1)
	check("сложность обычная", BotHero.has(2, 1) and BotHero.brain(2, 1).difficulty == Config.Bot.default)
end

-- Отчёты dot 366, 375: вышедший уносил предметы и уровень в лобби и на Арену, а его скелеты воевали без него
SCENARIOS["вышел из матча с вещами"] = function()
	startServer("room")
	local cfg = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = cfg }), enter(2, { data = cfg })
	check("бой идёт", until_(function() return playing() and a:GetAttribute("MatchSide") and not workspace:GetAttribute("ClassPickUntil") end, 90))
	advance(15)
	local HeroesMod, SkillsMod = require("Heroes"), require("Skills")
	local side, slot = a:GetAttribute("MatchSide"), a:GetAttribute("MatchSlot")
	local power = a:GetAttribute("AttackSpeed")
	HeroesMod.addXp(a, 400)
	local level, xp = a:GetAttribute("HeroLevel"), a:GetAttribute("XP")
	check("герой вырос", level > 1)
	for _, it in ipairs(Config.Goblin.items) do
		if not it.stack then
			a:SetAttribute("Item_" .. it.id, true)
		end
	end
	a:SetAttribute("Potions", 2)
	a:SetAttribute("Shards", 5)
	a:SetAttribute("Pocket", 7)
	b:SetAttribute("Potions", 1)
	local gone
	local dismiss = SkillsMod.dismiss
	SkillsMod.dismiss = function(p)
		gone = p
		dismiss(p)
	end
	say(a, "leave", a:GetAttribute("MatchId"))
	check("вышел, но ещё на сервере", a:GetAttribute("MatchSide") == nil and a.Parent ~= nil)
	local left = {}
	for _, it in ipairs(Config.Goblin.items) do
		if a:GetAttribute("Item_" .. it.id) then
			table.insert(left, it.id)
		end
	end
	check("предметов нет: " .. table.concat(left, ", "), #left == 0)
	check("зелий, осколков и золота нет", (a:GetAttribute("Potions") or 0) == 0 and (a:GetAttribute("Shards") or 0) == 0 and (a:GetAttribute("Pocket") or 0) == 0)
	check("уровень первый, удары обычные", a:GetAttribute("HeroLevel") == 1 and a:GetAttribute("AttackSpeed") == power)
	check("скелеты убраны", gone == a)
	check("бот продолжает его героем", BotHero.has(side, slot) and BotHero.brain(side, slot).xp >= xp)
	check("у оставшегося вещи на месте", b:GetAttribute("Potions") == 1)
end

-- Отчёт dot 390: бой упал с ошибкой, а герой ушёл с уровнем и предметами
SCENARIOS["бой упал: вещи матча не остаются"] = function()
	startServer("room")
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }, { difficulty = "hard" }) })
	check("бой идёт", until_(function() return playing() and not workspace:GetAttribute("ClassPickUntil") end, 90))
	advance(15)
	require("Heroes").addXp(a, 400)
	local item = Config.Goblin.items[1]
	a:SetAttribute("Item_" .. item.id, true)
	a:SetAttribute("Potions", 2)
	a:SetAttribute("Pocket", 7)
	check("герой вырос", a:GetAttribute("HeroLevel") > 1)
	require("LaneDefense").tick = function()
		error("сбой")
	end
	check("матч прерван", until_(function() return a:GetAttribute("MatchSide") == nil end, 60))
	check("вещей нет", a:GetAttribute("Item_" .. item.id) == nil and (a:GetAttribute("Potions") or 0) == 0 and (a:GetAttribute("Pocket") or 0) == 0)
	check("уровень первый", a:GetAttribute("HeroLevel") == 1)
end

SCENARIOS["ещё раз: после учебного не предлагаем"] = function()
	local a = botMatchDone("tutorial")
	check("после учебного кнопки нет", not lobbyRoom(a).canAgain and a:GetAttribute("Rematch") == nil)
	say(a, "again")
	advance(5)
	check("и по запросу бой не начать", not playing())
end

SCENARIOS["четвёртый опоздал"] = function()
	startServer("room")
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	for _, id in ipairs({ 1, 2, 3 }) do
		enter(id, { data = data })
	end
	advance(Modes.ARRIVE_TIMEOUT - 5)
	check("ждём до срока", not playing())
	check("начали без него", until_(playing, 15))
	check("на его месте бот", BotHero.has(2, 2))
	local d = enter(4, { data = data })
	advance(3)
	check("занял своё место", d:GetAttribute("MatchSide") == 2 and d:GetAttribute("MatchSlot") == 2)
	check("бот ушёл", not BotHero.has(2, 2))
	check("стоит на поле", math.abs(d.Character.PrimaryPart.Position.X) < 400)
end

-- Отчёт dot 353: окно без срока висело посреди боя
SCENARIOS["опоздал: способность со своим сроком"] = function()
	startServer("room")
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	for _, id in ipairs({ 1, 3 }) do
		enter(id, { data = data })
	end
	check("идёт выбор", until_(function() return workspace:GetAttribute("ClassPickUntil") ~= nil end, 90))
	advance(2)
	local c = enter(2, { data = data })
	advance(1)
	check("вошёл посреди выбора: класс на выбор", c:GetAttribute("MatchSide") == 1 and c:GetAttribute("ClassOpen") == true)
	check("бой начался в срок", until_(function() return workspace:GetAttribute("ClassPickUntil") == nil end, Config.HeroClasses.pickTime + 1))
	advance(1)
	check("срок пошёл", c:GetAttribute("ClassOpen") == nil and c:GetAttribute("SkillPickUntil") ~= nil and c:GetAttribute("Skill_Q") == nil)
	advance(Config.HeroClasses.skillTime + 1)
	check("не нажал: первый вариант", c:GetAttribute("Skill_Q") == "A")
	local d = enter(4, { data = data })
	advance(6)
	check("вошёл в бой: класс закрыт, срок идёт", d:GetAttribute("MatchSide") == 2 and d:GetAttribute("ClassOpen") == nil
		and d:GetAttribute("SkillPickUntil") ~= nil and d:GetAttribute("Skill_Q") == nil)
	advance(Config.HeroClasses.skillTime + 1)
	check("и ему выбрали сами", d:GetAttribute("Skill_Q") == "A")
end

SCENARIOS["вошёл, пока строится карта"] = function()
	local build = Modes.ARRIVE_TIMEOUT + 30
	startServer("room", build)
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	local a
	for _, id in ipairs({ 1, 2, 3 }) do
		a = enter(id, { data = data })
	end
	advance(Modes.ARRIVE_TIMEOUT + 5)
	check("матч ждёт карту", not playing() and a:GetAttribute("MatchSide") ~= nil)
	check("игроку сказали, чего ждём", a:GetAttribute("ArenaWait") == true)
	local d = enter(4, { data = data })
	advance(5)
	check("место за ним", d:GetAttribute("MatchSide") == 2 and d:GetAttribute("MatchSlot") == 2)
	check("на недостроенную карту не перенесли", math.abs(d.Character.PrimaryPart.Position.X) > 400)
	check("и ему сказали, чего ждём", d:GetAttribute("ArenaWait") == true)
	local used = 0
	local realUse = require("Skills").use
	require("Skills").use = function() used += 1 end
	fire(game:GetService("ReplicatedStorage"):FindFirstChild("Skill", true).OnServerEvent, a, "use", "Q")
	require("Skills").use = realUse
	check("Q до боя не срабатывает и вариант не закрепляет", used == 0 and a:GetAttribute("Skill_Q") == nil)
	check("карта готова, бой начался", until_(playing, 120))
	advance(3)
	check("после заставки плашка снята и окна открыты", until_(function()
		return a:GetAttribute("ArenaWait") == nil and d:GetAttribute("ArenaWait") == nil
	end, 60))
	check("стоит на поле вместе со всеми", math.abs(d.Character.PrimaryPart.Position.X) < 400)
	check("бота на его месте нет", not BotHero.has(2, 2))
end

SCENARIOS["все вышли, пока строится карта"] = function()
	startServer("lobby", 60)
	local a = enter(1)
	say(a, "bot", "tutorial")
	check("матч ждёт карту", until_(function() return a:GetAttribute("MatchSide") ~= nil end, 10) and not playing())
	leave(a)
	advance(2)
	local c = enter(3)
	say(c, "bot", "tutorial")
	advance(3)
	check("следующий сразу встал в матч", c:GetAttribute("MatchSide") ~= nil and not playing())
	leave(c)
	advance(90)
	check("брошенный матч не начался", not playing())
end

SCENARIOS["вышел кнопкой, пока строится карта"] = function()
	startServer("room", 90)
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }) })
	check("матч ждёт карту", until_(function() return a:GetAttribute("MatchSide") ~= nil end, 30) and not playing())
	say(a, "leave", a:GetAttribute("MatchId"))
	advance(2)
	check("вышел и едет в лобби", a:GetAttribute("MatchSide") == nil and a:GetAttribute("ArenaWait") == nil and movesOf(a) == 1)
	advance(120)
	check("бой без него не начался", not playing())
end

SCENARIOS["все вышли, пока строятся замки"] = function()
	local Visuals = require("Visuals")
	local real, building, gates = Visuals.setRaces, false, 0
	startServer("room")
	Visuals.setRaces = function(...)
		building = true
		task.wait(10)
		return real(...)
	end
	local realGates = Visuals.buildGates
	Visuals.buildGates = function(...)
		gates += building and 1 or 0
		return realGates(...)
	end
	introProfiles({ [1] = true, [2] = true })
	local data = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = data }), enter(2, { data = data })
	check("замки строятся", until_(function() return building end, 60))
	check("видно, чего ждём", a:GetAttribute("ArenaWait") == true)
	leave(a)
	leave(b)
	advance(1)
	local c = enter(1, { data = data })
	advance(1)
	check("в брошенный матч не поставили", c:GetAttribute("MatchSide") == nil and noticed(c, "Матч уже закончился"))
	advance(20)
	check("бой не начался, ворота зря не строили", not playing() and gates == 0)
end

SCENARIOS["соперник не приехал"] = function()
	startServer("room")
	local a = enter(1, { data = ticket("duel", { { 1 }, { 2 } }) })
	advance(Modes.ARRIVE_TIMEOUT + 10)
	check("матча не было", not playing() and #Profiles.matches == 0)
	check("сказали и вернули один раз", noticed(a, "Соперник не дошёл") and #moves == 1)
end

SCENARIOS["персонаж появился после конца матча"] = function()
	startServer("room")
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	for _, id in ipairs({ 1, 2, 3 }) do
		enter(id, { data = data })
	end
	check("начали без него", until_(playing, 60))
	local d = enter(4, { data = data, body = false })
	advance(5)
	check("без персонажа в матч не встал", d:GetAttribute("MatchSide") == nil)
	check("матч доигран", finishMatch())
	giveBody(d)
	advance(Modes.BACK_TO_LOBBY_AFTER + 10)
	check("вернулся один раз со всеми", movesOf(d) == 1 and d:GetAttribute("MatchSide") == nil)
end

SCENARIOS["первый ушёл, напарник доехал позже срока"] = function()
	startServer("room")
	local data = ticket("teambot", { { 1, 2 }, {} })
	local a = enter(1, { data = data })
	advance(5)
	leave(a)
	advance(Modes.ARRIVE_TIMEOUT + 10) -- комната пуста, но сервер ещё не закрылся
	local b = enter(2, { data = data })
	check("матч всё равно начался", until_(playing, 20))
	check("он в матче", b:GetAttribute("MatchSide") == 1)
end

SCENARIOS["вышел сразу после падения Цитадели"] = function()
	startServer("room")
	local data = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = data }), enter(2, { data = data })
	local LaneDefense = require("LaneDefense")
	local tick, fall, match = LaneDefense.tick, false, nil
	LaneDefense.tick = function(m, ...)
		match = m
		if fall and not m.winner then
			m.winner = 1
		end
		return tick(m, ...)
	end
	check("бой идёт", until_(function() return match ~= nil end, 60))
	fall = true
	while not match.winner do
		advance(0.03)
	end
	check("общий итог ещё не записан", not match.resultRecorded)
	leave(a)
	advance(30)
	local results = {}
	for _, r in ipairs(Profiles.matches) do
		check("итог один на игрока", results[r[1]] == nil)
		results[r[1]] = r[2]
	end
	check("вышедший победитель получил победу: " .. tostring(results[a]), results[a] == "win")
	check("соперник получил поражение: " .. tostring(results[b]), results[b] == "lose")
end

SCENARIOS["«Выйти из матча» после падения Цитадели"] = function()
	startServer("room")
	local data = ticket("duel", { { 1 }, { 2 } })
	local a, b = enter(1, { data = data }), enter(2, { data = data })
	local LaneDefense = require("LaneDefense")
	local tick, fall, match = LaneDefense.tick, false, nil
	LaneDefense.tick = function(m, ...)
		match = m
		if fall and not m.winner then
			m.winner = 1
		end
		return tick(m, ...)
	end
	local cards = {}
	Profiles.sendReward = function(p, out)
		cards[p] = (cards[p] or 0) + 1
		check("карточка с верным итогом", out.result == (p == a and "win" or "lose"))
	end
	check("бой идёт", until_(function() return match ~= nil end, 60))
	advance(2)
	fall = true
	until_(function() return match.resultRecorded end, 10) -- идёт празднование
	check("ещё празднуют", match.phase ~= "ended")
	for _, f in ipairs(remotes.Lobby.OnServerEvent.handlers) do
		task.spawn(f, a, "leave", match.id)
	end
	local seen = last("State", a)
	check("вышедший видит победу", seen.message == "Победа!")
	check("и слышит: в сообщении итог и номер матча", seen.result == "win" and seen.matchId == match.id)
	check("и карточку наград", cards[a] == 1)
	check("бота на решённый матч не зовут", not BotHero.has(1, 1) and not string.find(match.messages[2], "бот", 1, true))
	check("в лобби не увезли раньше, чем он прочитал", movesOf(a) == 0)
	advance(10)
	check("потом увезли один раз", movesOf(a) == 1)
	advance(20)
	check("карточка у каждого одна", cards[a] == 1 and cards[b] == 1)
end

-- Мир вокруг алтаря грузится 5 с: за это время началась волна или герой погиб
local function slowWorld(p)
	rawset(p, "RequestStreamAroundAsync", function()
		task.wait(5)
	end)
end

SCENARIOS["мир грузился через начало волны"] = function()
	startServer("room")
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	for _, id in ipairs({ 1, 2, 3 }) do
		enter(id, { data = data })
	end
	check("начали без четвёртого", until_(playing, 60))
	check("дошли до передышки", until_(function() return workspace:GetAttribute("GatesLocked") end, 900))
	advance(Config.Army.pause - 3) -- до волны 3 с, а мир грузится 5
	local d = enter(4, { data = data, body = false })
	slowWorld(d)
	giveBody(d)
	check("встал в матч", d:GetAttribute("MatchSide") == 2)
	check("началась волна", until_(function() return not workspace:GetAttribute("GatesLocked") end, 10))
	advance(15)
	check("не остался в лобби", math.abs(d.Character.PrimaryPart.Position.X) < 400)
end

SCENARIOS["погиб, пока грузился мир"] = function()
	startServer("room")
	local data = ticket("team", { { 1, 2 }, { 3, 4 } })
	for _, id in ipairs({ 1, 2, 3 }) do
		enter(id, { data = data })
	end
	check("начали без четвёртого", until_(playing, 60))
	advance(30)
	local d = enter(4, { data = data, body = false })
	slowWorld(d)
	rawset(d, "LoadCharacter", function()
		giveBody(d)
	end)
	giveBody(d)
	advance(1)
	local old = d.Character
	local hum = old:FindFirstChildOfClass("Humanoid")
	hum.Health = 0
	fire(hum.Died)
	check("возродился", until_(function() return d.Character ~= old end, 90))
	advance(15)
	check("новый герой на поле", math.abs(d.Character.PrimaryPart.Position.X) < 400)
	check("прежний перенос его не тронул", math.abs(old.PrimaryPart.Position.X) > 400)
end

-- Проверки dot (отчёт 228): защита в Heroes есть, без неё сценарии падают
SCENARIOS["два переноса закончились наоборот"] = function()
	startServer("lobby")
	local a = enter(1)
	advance(5)
	local loads = { 5, 1 } -- первый перенос грузит мир дольше второго
	rawset(a, "RequestStreamAroundAsync", function()
		task.wait(table.remove(loads, 1) or 0)
	end)
	local Heroes = require("Heroes")
	local first, second = CFrame.new(100, 50, 0), CFrame.new(-100, 50, 0)
	task.spawn(Heroes.teleport, a, first)
	advance(0.5)
	task.spawn(Heroes.teleport, a, second)
	advance(2)
	local root = a.Character.PrimaryPart
	check("герой во второй точке", (root.Position - second.Position).Magnitude < 1)
	advance(5)
	check("первый перенос его не вернул", #loads == 0 and (root.Position - second.Position).Magnitude < 1)
	check("отметка переноса снята", a:GetAttribute("Teleporting") == nil)
end

SCENARIOS["старый отсчёт возрождения"] = function()
	startServer("room")
	local data = ticket("duel", { { 1 }, { 2 } })
	local a = enter(1, { data = data })
	enter(2, { data = data })
	check("матч начался", until_(playing, 60))
	check("первый ход", workspace:GetAttribute("BattleTurn") == 1)
	local loaded = 0
	rawset(a, "LoadCharacter", function()
		loaded += 1
		giveBody(a)
	end)
	local function die()
		local hum = a.Character:FindFirstChildOfClass("Humanoid")
		hum.Health = 0
		fire(hum.Died)
	end
	local rules = require("HeroCombat").new(Config)
	die()
	advance(2)
	check("ещё ждёт", loaded == 0)
	workspace:SetAttribute("BattleTurn", 2)
	advance(0.5)
	check("новый ход возродил", loaded == 1)
	die()
	advance(rules.respawnDelay(1)) -- отсчёт первой смерти за это время кончился
	check("старый отсчёт не возродил", loaded == 1)
	advance(rules.respawnDelay(2) - rules.respawnDelay(1) - 0.5)
	check("раньше срока не возродился", loaded == 1)
	advance(1)
	check("возродился по своему отсчёту", loaded == 2)
end

SCENARIOS["Чародейский клинок считает взмахи"] = function()
	startServer("lobby")
	local a = enter(1)
	advance(5)
	local Heroes, Creeps = require("Heroes"), require("Creeps")
	a:SetAttribute("HeroClass", "mage")
	a:SetAttribute("Skill_E", "C")
	local pack = nil
	for _, m in ipairs(Creeps.inRadius(Vector3.zero, 1e4)) do
		local near = Creeps.inRadius(Creeps.get(m).root.Position, 8)
		if #near >= 2 then
			pack = near
			break
		end
	end
	check("стая нашлась", pack ~= nil)
	local at = Creeps.get(pack[1]).root.Position
	local root = a.Character.PrimaryPart
	local function swing() -- посох задевает двоих, третий удар до трёх
		root.CFrame = CFrame.lookAt(at + Vector3.new(0, 0, 14), at)
		for _, f in ipairs(remotes.Parent:FindFirstChild("HeroRemotes").Attack.OnServerEvent.handlers) do
			task.spawn(f, a, "light", pack, {})
		end
		advance(0.5)
	end
	local function hits(label)
		local n = 0
		for _, f in ipairs(__FIRED) do
			if f.remote == "Hit" and f.data.attacker == a and f.data.label == label then
				n += 1
			end
		end
		return n
	end
	swing()
	swing()
	-- стая попадается разная: урон по каменной коже голема подписан "stone"
	check("посох ранил двоих за взмах", hits("light") + hits("stone") >= 3)
	check("за два взмаха вспышки нет", hits("skill") == 0)
	swing()
	check("вспышка на третьем взмахе", hits("skill") > 0)
end

-- С крыши Цитадели способности не бьют по двору (отчёт dot 352), на склоне бьют
SCENARIOS["способности не достают с крыши"] = function()
	startServer("lobby")
	local a = enter(1)
	a:SetAttribute("MatchSide", 1) -- способности принимают только в матче
	advance(5)
	local Creeps, Skills = require("Creeps"), require("Skills")
	local wolf = nil
	for _, m in ipairs(Creeps.inRadius(Vector3.zero, 1e4)) do
		if not Creeps.get(m).spec.stoneSkin then
			wolf = m
			break
		end
	end
	local c = Creeps.get(wolf)
	local use = remotes.Parent:FindFirstChild("HeroRemotes").Skill.OnServerEvent
	a:SetAttribute("HeroLevel", 10)
	-- сколько попаданий получил моб от способности героя, стоящего выше на up. Считаем по цифрам урона,
	-- а не по здоровью: существо, бросившее погоню, тут же лечится
	local function hurt(class, slot, variant, up, ahead)
		a:SetAttribute("HeroClass", class)
		a:SetAttribute("Skill_" .. slot, variant)
		a:SetAttribute("Mana", nil)
		a:SetAttribute("CD_" .. slot, nil)
		local hum = a.Character:FindFirstChildOfClass("Humanoid")
		hum.MaxHealth, hum.Health = 1e6, 1e6 -- стая кусается, а проверяем не её
		c.hum.MaxHealth, c.hum.Health = 1e6, 1e6
		local at = c.root.Position
		a.Character.PrimaryPart.CFrame = CFrame.lookAt(at + Vector3.new(0, up, ahead or 6), at + Vector3.new(0, up, 0))
		local from = #__FIRED + 1
		for _, f in ipairs(use.handlers) do
			task.spawn(f, a, "use", slot, at)
		end
		for _ = 1, 10 do -- шары и нить бьют по шагам сервера
			advance(0.1)
			fire(game:GetService("RunService").Heartbeat, 0.1)
		end
		local hits = 0
		for i = from, #__FIRED do
			local f = __FIRED[i]
			if f.remote == "Hit" and f.data.target == wolf and f.data.attacker == a and (f.data.amount or 0) > 0 then
				hits += 1
			end
		end
		check(class .. " " .. slot .. " " .. variant .. " применилась", a:GetAttribute("CD_" .. slot) ~= nil or class == "necro" and up > 25) -- нити без цели нет
		advance(60) -- перезарядка, мана, конец длительных умений
		return hits
	end
	for _, s in ipairs({ { "mage", "W", "A" }, { "mage", "W", "B" }, { "mage", "W", "C" }, { "rogue", "W", "B" }, { "necro", "W", "B" } }) do
		local name = table.concat(s, " ")
		check(name .. " бьёт со склона", hurt(s[1], s[2], s[3], 12) > 0)
		check(name .. " не бьёт с крыши", hurt(s[1], s[2], s[3], 35) == 0)
	end
	-- лучей на стенде нет: пол задаём сами, а край крыши закрывает всё, что намного ниже
	local Sight = require("Sight")
	local drop = 0
	Sight.floorY = function()
		return c.root.Position.Y - 3 + drop
	end
	Sight.clear = function(from, to)
		return from.Y - to.Y < 20
	end
	check("рывок вниз бьёт у приземления", hurt("rogue", "Q", "A", 35, 15) > 0)
	check("рывок вниз не бьёт под стартом", hurt("rogue", "Q", "A", 35, 1) == 0)
	check("рывок по ровному бьёт и у старта", hurt("rogue", "Q", "A", 0, 1) > 0)
	drop = 35
	Sight.clear = function() -- у самого края двор видно, но герой остался на крыше
		return true
	end
	check("рывок по крыше не бьёт двор", hurt("rogue", "Q", "A", 35) == 0)
	drop = 0
	Sight.clear = function() -- стена закрывает и от старта, и от приземления
		return false
	end
	check("рывок не бьёт сквозь стену", hurt("rogue", "Q", "A", 0) == 0)
end

SCENARIOS["скелеты погибшего хозяина не бьют сквозь ворота"] = function()
	startServer("lobby")
	local a = enter(1)
	a:SetAttribute("MatchSide", 1) -- способности принимают только в матче
	advance(5)
	local Creeps, Sight = require("Creeps"), require("Sight")
	local wolf = nil
	for _, m in ipairs(Creeps.inRadius(Vector3.zero, 1e4)) do
		if not Creeps.get(m).spec.stoneSkin then
			wolf = m
			break
		end
	end
	local c = Creeps.get(wolf)
	c.hum.MaxHealth, c.hum.Health = 1e6, 1e6
	local at = c.root.Position
	-- свои ворота у самого волка: открыты, пока хозяин рядом, как в Sight.gateOpenFor
	Sight.clear = function(from, _, _, _, _, hero)
		return ((hero or from) - at).Magnitude <= 18
	end
	a:SetAttribute("HeroLevel", 10)
	a:SetAttribute("HeroClass", "necro")
	a:SetAttribute("Skill_W", "A")
	local hum = a.Character:FindFirstChildOfClass("Humanoid")
	hum.MaxHealth, hum.Health = 1e6, 1e6
	a.Character.PrimaryPart.CFrame = CFrame.lookAt(at + Vector3.new(0, 0, 3), at)
	for _, f in ipairs(remotes.Parent:FindFirstChild("HeroRemotes").Skill.OnServerEvent.handlers) do
		task.spawn(f, a, "use", "W", at)
	end
	check("скелеты встали", a:GetAttribute("CD_W") ~= nil)
	local Damage, hits = Creeps.damage, 0
	Creeps.damage = function(model, amount, player, dir, knock, sprint, opts)
		if model == wolf and opts and opts.taunt then
			hits += 1
		end
		return Damage(model, amount, player, dir, knock, sprint, opts)
	end
	local function strikes()
		hits = 0
		for _ = 1, 30 do
			c.root.CFrame = CFrame.new(at) -- волк не уходит от ворот
			advance(0.1)
			fire(game:GetService("RunService").Heartbeat, 0.1)
		end
		return hits
	end
	check("хозяин у ворот: скелеты бьют", strikes() > 0)
	hum.Health = 0
	check("хозяин погиб: сквозь ворота не бьют", strikes() == 0)
end

SCENARIOS["вещи гоблина: плащ ветра и кинжал теней"] = function()
	startServer("lobby")
	local a = enter(1)
	advance(5)
	local Creeps, Heroes = require("Creeps"), require("Heroes")
	local wolf = nil
	for _, m in ipairs(Creeps.inRadius(Vector3.zero, 1e4)) do
		if not Creeps.get(m).spec.stoneSkin then
			wolf = m
			break
		end
	end
	local c = Creeps.get(wolf)
	local home = c.root.CFrame
	a:SetAttribute("HeroClass", "rogue")
	local hum, root = a.Character:FindFirstChildOfClass("Humanoid"), a.Character.PrimaryPart
	hum.MaxHealth, hum.Health = 1e6, 1e6
	local lastAmount = nil
	local Damage = Creeps.damage
	Creeps.damage = function(model, amount, ...)
		if model == wolf then
			lastAmount = amount
		end
		c.hum.MaxHealth, c.hum.Health = 1e6, 1e6
		return Damage(model, amount, ...)
	end
	local attack = remotes.Parent:FindFirstChild("HeroRemotes").Attack.OnServerEvent
	local function hit(target, sprint)
		lastAmount = nil
		c.root.CFrame = CFrame.new(root.Position + Vector3.new(0, 0, -4)) -- волк появляется только под удар
		for _, f in ipairs(attack.handlers) do
			task.spawn(f, a, "light", { target }, { sprint = sprint, look = { 0, -1 } })
		end
		c.root.CFrame = home
		return lastAmount
	end
	-- бег по прямой быстрее шага: сервер должен сам увидеть разбег
	local function move(seconds, speed)
		for _ = 1, math.floor(seconds * 10 + 0.5) do
			root.CFrame += Vector3.new(speed * 0.1, 0, 0)
			c.root.CFrame = home
			advance(0.1)
			fire(game:GetService("RunService").Heartbeat, 0.1)
		end
	end
	root.CFrame = CFrame.new(home.Position + Vector3.new(3000, 0, 0)) -- вдали от стаи: её укус оглушает героя
	local fast = hum.WalkSpeed * (a:GetAttribute("SpeedMult") or 1) * Config.Hero.sprint.speed
	move(3, 0)
	local plain = hit(wolf, false)
	check("обычный удар прошёл", plain ~= nil)
	a:SetAttribute("Item_windCloak", true)
	for i = 1, 2 do
		move(8, 0)
		move(2, fast)
		check("разбег засчитан " .. i, Heroes.sprintConfirmed(a))
		local got = hit(wolf, true)
		check("плащ усиливает разбег " .. i, got ~= nil and math.abs(got / plain - 1.5) < 0.01)
	end
	a:SetAttribute("Item_windCloak", nil)
	move(8, 0)
	-- солдат: первый удар кинжалом теней двойной, второй обычный
	a:SetAttribute("Item_shadowDagger", true)
	local soldier = Instance.new("Model")
	soldier:SetAttribute("Soldier", true)
	soldier:SetAttribute("Side", 2)
	soldier.Parent = workspace
	local taken = {}
	Heroes.setSoldiers({
		near = function() return {} end,
		get = function(m) return m == soldier and { root = { Position = root.Position + Vector3.new(0, 0, -4) } } or nil end,
		damage = function(_, amount)
			table.insert(taken, amount)
			return amount
		end,
	})
	a:SetAttribute("MatchSide", 1)
	hit(soldier, false)
	move(3, 0)
	hit(soldier, false)
	check("оба удара по солдату прошли", #taken == 2)
	check("первый удар по солдату двойной", #taken == 2 and math.abs(taken[1] / taken[2] - 2) < 0.01)
end

SCENARIOS["чем платит каждый класс"] = function()
	startServer("lobby")
	local a = enter(1)
	advance(5)
	local Skills, Levels = require("Skills"), require("HeroLevels").new(Config)
	local function tick(seconds)
		for _ = 1, seconds * 10 do
			advance(0.1)
			fire(game:GetService("RunService").Heartbeat, 0.1)
		end
	end
	local function use(slot)
		a:SetAttribute("CD_" .. slot, nil)
		Skills.use(a, slot, a.Character.PrimaryPart.Position + Vector3.new(0, 0, -5))
		return a:GetAttribute("CD_" .. slot) ~= nil
	end
	local function become(class)
		a:SetAttribute("HeroClass", class)
		Skills.reset(a)
		a:SetAttribute("HeroLevel", 10)
		tick(1)
	end
	a.Character:FindFirstChildOfClass("Humanoid").MaxHealth = 1e6
	a.Character:FindFirstChildOfClass("Humanoid").Health = 1e6
	local here = a.Character.PrimaryPart.Position
	become("necro")
	check("в начале три души из десяти", Skills.mana(a) == 3 and a:GetAttribute("MaxMana") == 10)
	check("стена стоит одну душу", use("Q") and Skills.mana(a) == 2)
	check("скелеты стоят две души", use("W") and Skills.mana(a) == 0)
	tick(50)
	check("сами копятся только три души", Skills.mana(a) == 3)
	Skills.soulFrom(here + Vector3.new(20, 0, 0), nil)
	check("душа зверя рядом", Skills.mana(a) == 4)
	Skills.soulFrom(here + Vector3.new(40, 0, 0), nil)
	check("далёкая душа не считается", Skills.mana(a) == 4)
	a:SetAttribute("MatchSide", 1)
	Skills.soulFrom(here, 1)
	check("свой солдат души не даёт", Skills.mana(a) == 4)
	Skills.soulFrom(here, 2)
	check("вражеский солдат даёт душу", Skills.mana(a) == 5)
	for _ = 1, 20 do
		Skills.soulFrom(here, 2)
	end
	check("больше десяти душ не бывает", Skills.mana(a) == 10)
	a:SetAttribute("MatchSide", nil)
	become("rogue")
	check("у Лиходея запаса нет", a:GetAttribute("MaxMana") == 0 and Levels.skillCost("rogue", "Q") == 0)
	a:SetAttribute("Skill_Q", "B") -- рывку на стенде нет пола
	check("Лиходей применяет способности без маны", use("Q") and use("W"))
	Skills.soulFrom(here, nil)
	check("Лиходею души не идут", (a:GetAttribute("Mana") or 0) == 0)
	become("mage")
	check("у мага мана прежняя", a:GetAttribute("MaxMana") == 247)
end

-- Ультимейт мага «Призыв копий»: три копии бьют цель героя и повторяют способности, каждая с 35% его урона
SCENARIOS["призыв копий"] = function()
	startServer("lobby")
	local a = enter(1)
	a:SetAttribute("MatchSide", 1) -- способности принимают только в матче
	advance(5)
	local Creeps, Skills = require("Creeps"), require("Skills")
	local R = Config.HeroClasses.mage.R.A
	local wolf = nil
	for _, m in ipairs(Creeps.inRadius(Vector3.zero, 1e4)) do
		if not Creeps.get(m).spec.stoneSkin then
			wolf = m
			break
		end
	end
	local c = Creeps.get(wolf)
	local events = remotes.Parent:FindFirstChild("HeroRemotes")
	local function send(remote, ...)
		for _, f in ipairs(remote.OnServerEvent.handlers) do
			task.spawn(f, a, ...)
		end
	end
	local function wait_(seconds)
		for _ = 1, seconds * 10 do
			advance(0.1)
			fire(game:GetService("RunService").Heartbeat, 0.1)
		end
	end
	a:SetAttribute("HeroClass", "mage")
	Skills.reset(a)
	-- урон одного действия: сила каждого попадания по волку по порядку
	local function blows(act)
		local hum = a.Character:FindFirstChildOfClass("Humanoid")
		hum.MaxHealth, hum.Health = 1e6, 1e6
		c.hum.MaxHealth, c.hum.Health = 1e6, 1e6
		a:SetAttribute("Mana", nil)
		local at = c.root.Position
		a.Character.PrimaryPart.CFrame = CFrame.lookAt(at + Vector3.new(0, 0, 8), at)
		local from = #__FIRED + 1
		act(at)
		wait_(0.6)
		local list = {}
		for i = from, #__FIRED do
			local f = __FIRED[i]
			if f.remote == "Hit" and f.data.target == wolf and f.data.attacker == a and (f.data.amount or 0) > 0 then
				table.insert(list, f.data.amount)
			end
		end
		return list
	end
	local function strike()
		return blows(function()
			send(events.Attack, "light", { wolf }, { look = { x = 0, z = -1 } })
		end)
	end
	local function skill(slot)
		return blows(function(at)
			send(events.Skill, "use", slot, at)
		end)
	end
	local function quarter(list, what)
		local ok = #list == 4
		for i = 2, #list do
			ok = ok and math.abs(list[i] - list[1] * R.share) <= 1
		end
		check(what .. ": удар героя и три по 35% (" .. table.concat(list, ", ") .. ")", ok)
	end
	a:SetAttribute("HeroLevel", 5)
	send(events.Skill, "pick", "R", "A")
	check("до 6 уровня ультимейта нет", a:GetAttribute("Skill_R") == nil)
	a:SetAttribute("HeroLevel", 6)
	wait_(0.5)
	send(events.Skill, "use", "R", c.root.Position)
	check("без выбора ультимейт не берётся сам", a:GetAttribute("Skill_R") == nil and a:GetAttribute("ClonesUntil") == nil)
	wait_(0.5)
	send(events.Skill, "pick", "R", "C")
	check("чужого варианта нет", a:GetAttribute("Skill_R") == nil)
	wait_(0.5)
	send(events.Skill, "pick", "R", "A")
	send(events.Skill, "pick", "Q", "A")
	a:SetAttribute("Skill_Q", "A")
	a:SetAttribute("Skill_W", "A")
	check("на 6 уровне ультимейт выбран", a:GetAttribute("Skill_R") == "A")
	check("без копий удар один", #strike() == 1)
	wait_(5)
	local mana = Skills.mana(a)
	send(events.Skill, "use", "R", c.root.Position)
	local untilT = a:GetAttribute("ClonesUntil")
	check("копии вышли, мана цела", untilT ~= nil and a:GetAttribute("CD_R") ~= nil and Skills.mana(a) >= mana)
	quarter(strike(), "удар посоха")
	check("героя унесло вверх: копии оттуда не достают", #blows(function(at)
		send(events.Attack, "light", { wolf }, { look = { x = 0, z = -1 } })
		a.Character.PrimaryPart.CFrame += Vector3.new(0, 40, 0)
	end) == 1)
	wait_(1)
	quarter(skill("W"), "Искажение реальности")
	a:SetAttribute("Skill_W", "B")
	wait_(10)
	quarter(skill("W"), "Астральная стрела")
	wait_(10)
	check("через 20 с копий нет", a:GetAttribute("ClonesUntil") == nil and #strike() == 1)
	send(events.Skill, "use", "R", c.root.Position)
	check("второй раз только через 90 с", a:GetAttribute("ClonesUntil") == nil)
	wait_(75)
	send(events.Skill, "use", "R", c.root.Position)
	check("перезарядка прошла", a:GetAttribute("ClonesUntil") ~= nil)
	wait_(0.5)
	check("маг перенёсся после удара: копии издалека не бьют", #blows(function()
		send(events.Attack, "light", { wolf }, { look = { x = 0, z = -1 } })
		a.Character.PrimaryPart.CFrame += Vector3.new(0, 0, 150)
	end) == 1)
	a.Character:FindFirstChildOfClass("Humanoid").Health = 0
	wait_(0.3)
	check("герой погиб, копии ушли", a:GetAttribute("ClonesUntil") == nil)
	a:SetAttribute("HeroClass", "rogue")
	Skills.reset(a)
	Skills.pick(a, "R", "B")
	check("второго ультимейта у Лиходея нет", a:GetAttribute("Skill_R") == nil)
	wait_(0.3)
	check("единственный ультимейт достаётся сам", a:GetAttribute("Skill_R") == "A")
end

-- Ультимейт мага «Арумагус»: облик со своими способностями и взрывом в конце
SCENARIOS["арумагус"] = function()
	startServer("lobby")
	local a = enter(1)
	a:SetAttribute("MatchSide", 1) -- способности принимают только в матче
	advance(5)
	local Creeps, Skills, Heroes = require("Creeps"), require("Skills"), require("Heroes")
	local R = Config.HeroClasses.mage.R.B
	local wolf = nil
	for _, m in ipairs(Creeps.inRadius(Vector3.zero, 1e4)) do
		if not Creeps.get(m).spec.stoneSkin then
			wolf = m
			break
		end
	end
	local c = Creeps.get(wolf)
	local events = remotes.Parent:FindFirstChild("HeroRemotes")
	local function send(remote, ...)
		for _, f in ipairs(remote.OnServerEvent.handlers) do
			task.spawn(f, a, ...)
		end
	end
	local function wait_(seconds)
		for _ = 1, math.floor(seconds * 10 + 0.5) do
			advance(0.1)
			fire(game:GetService("RunService").Heartbeat, 0.1)
		end
	end
	local function hum()
		return a.Character:FindFirstChildOfClass("Humanoid")
	end
	local function rest(seconds) -- долго ждём рядом с волком и не погибаем
		hum().MaxHealth, hum().Health = 1e7, 1e7
		wait_(seconds)
	end
	-- герой встаёт в 8 стадах от волка и что-то делает; ответ — сколько здоровья потерял волк
	local function loss(act, seconds)
		c.hum.MaxHealth, c.hum.Health = 1e6, 1e6
		local at = c.root.Position
		a.Character.PrimaryPart.CFrame = CFrame.lookAt(at + Vector3.new(0, 0, 8), at)
		act(at)
		wait_(seconds or 0.2)
		return 1e6 - c.hum.Health
	end
	local function strike()
		send(events.Attack, "light", { wolf }, { look = { x = 0, z = -1 } })
	end
	local function use(slot)
		return function(at)
			send(events.Skill, "use", slot, at)
		end
	end
	a:SetAttribute("HeroClass", "mage")
	Skills.reset(a)
	a:SetAttribute("HeroLevel", 6)
	a:SetAttribute("Skill_Q", "A")
	a:SetAttribute("Skill_W", "A")
	send(events.Skill, "pick", "R", "B")
	check("облик выбран", a:GetAttribute("Skill_R") == "B")
	hum().MaxHealth, hum().Health = 1000, 1000
	local staff = loss(strike)
	wait_(5)
	local mana = Skills.mana(a)
	use("R")(c.root.Position)
	check("маг в облике", a:GetAttribute("FormUntil") ~= nil and Skills.inForm(a) and a:GetAttribute("HasteMult") == R.speed)
	use("R")(c.root.Position)
	wait_(0.6)
	check("двойное нажатие облик не взрывает", Skills.inForm(a) and a:GetAttribute("FormUntil") ~= nil)
	local beam = loss(strike)
	check("луч сильнее посоха (" .. math.floor(beam) .. " против " .. math.floor(staff) .. ")", beam > staff * 1.3 and a:GetAttribute("BeamUntil") ~= nil)
	check("луч копит энергию", a:GetAttribute("FormEnergy") > 0)
	wait_(0.3)
	local nova = loss(use("Q"))
	check("волна бьёт и перезаряжается сама по себе", nova > beam and a:GetAttribute("CD_FormQ") ~= nil and (a:GetAttribute("CD_Q") or 0) == 0)
	check("вторая волна только после перезарядки", loss(use("Q")) == 0)
	hum().Health = 400
	local drained = loss(use("W"), 3.2)
	check("выкачивание бьёт и лечит", drained > 0 and hum().Health > 400)
	check("нити оборвались", loss(function() end, 1) == 0)
	a:SetAttribute("Held", 0)
	a:SetAttribute("Potions", 1)
	hum().Health = 100
	Heroes.drinkPotion(a)
	check("схваченный зелье не пьёт", a:GetAttribute("Potions") == 1 and hum().Health <= 101)
	a:SetAttribute("Held", nil)
	Heroes.drinkPotion(a)
	check("вырвался: зелье действует", a:GetAttribute("Potions") == 0 and hum().Health > 101)
	check("мана в облике не тратится", Skills.mana(a) >= mana)
	hum().Health = 1000
	Heroes.damageHero(a, 100, "проверка", c.root.Position, { knock = "strong", stun = 2 })
	local health = hum().Health
	check("урон вдвое меньше (" .. health .. ")", math.abs(health - (1000 - 100 * (1 - R.reduce))) < 1)
	check("оглушить нельзя", loss(strike) > 0)
	wait_(5)
	-- солдаты по разные стороны от мага: волна толкает каждого, и от себя
	local pushed, hero = {}, a.Character.PrimaryPart.Position
	local function soldierAt(name, x)
		return { Name = name, root = { Position = hero + Vector3.new(x, 0, 0), CFrame = CFrame.new(hero + Vector3.new(x, 0, 0)) }, hum = { Health = 100, MaxHealth = 100 } }
	end
	local men = { soldierAt("слева", -6), soldierAt("справа", 6), soldierAt("далеко справа", 10) }
	local troops = Heroes.soldierProvider and Heroes.soldierProvider()
	a:SetAttribute("MatchSide", 1)
	Heroes.setSoldiers({
		near = function()
			return men
		end,
		get = function(model)
			return table.find(men, model) and model or nil
		end,
		damage = function(model, amount, _, dir, push)
			if push == "each" then
				pushed[model.Name] = dir.X
			end
			return amount
		end,
	})
	use("Q")(hero)
	check("волна толкает каждого солдата от мага", (pushed["слева"] or 0) < 0 and (pushed["справа"] or 0) > 0 and (pushed["далеко справа"] or 0) > 0)
	Heroes.setSoldiers(troops)
	wait_(0.3)
	local boom = loss(use("R"), 0.9)
	check("Коллапс взрывается и кончает облик", boom > nova * 0.9 and not Skills.inForm(a) and a:GetAttribute("FormUntil") == nil and a:GetAttribute("HasteUntil") == nil)
	check("после облика снова посох", math.abs(loss(strike) - staff) < 2)
	rest(88)
	check("перезарядка 90 с идёт с превращения", Skills.inForm(a) == false)
	use("R")(c.root.Position)
	check("через 90 с облик снова готов", Skills.inForm(a))
	check("за пушкой Выкачивание обрывается", loss(function(at)
		use("W")(at)
		a:SetAttribute("Gunner", 1)
	end, 3) == 0 and a:GetAttribute("DrainUntil") == nil)
	a:SetAttribute("Gunner", nil)
	wait_(R.form.W.cooldown - 2.9)
	local started = false
	check("перенос обрывает Выкачивание сразу", loss(function(at)
		use("W")(at)
		started = a:GetAttribute("DrainUntil") ~= nil
		Heroes.teleport(a, a.Character.PrimaryPart.CFrame)
	end, 2) == 0 and started and a:GetAttribute("DrainUntil") == nil)
	rest(3.4)
	local boomed = loss(function() end)
	for _ = 1, 28 do -- волк после взрыва может сразу вылечиться до полного: берём наибольшую потерю
		wait_(0.1)
		boomed = math.max(boomed, 1e6 - c.hum.Health)
	end
	check("взрыв в конце сам", boomed > 0 and not Skills.inForm(a))
	rest(80)
	use("R")(c.root.Position)
	hum().Health = 0
	wait_(0.3)
	check("погиб: облик погас без взрыва", not Skills.inForm(a) and a:GetAttribute("FormUntil") == nil)
end

-- Ультимейты мага глазами другого игрока: он вошёл посреди срока, а тело чужого героя приехало ещё позже
SCENARIOS["ультимейты мага видят другие"] = function()
	startServer("lobby")
	local a = enter(1)
	advance(1)
	local Run = game:GetService("RunService")
	local frames, played, copies = {}, {}, 0
	rawset(Run, "BindToRenderStep", function(_, name, _, f)
		frames[name] = f
	end)
	rawset(Enum, "RenderPriority", { Last = { Value = 2000 } })
	__CACHE.SkillShow = { play = function(tag, c)
		played[tag] = (played[tag] or 0) + 1
		played.last = c
	end }
	rawset(game:GetService("CollectionService"), "GetTags", function()
		return {}
	end)
	rawset(workspace, "BulkMoveTo", function() end)
	__CACHE.LiteMode = { isOn = function()
		return true
	end }
	__CACHE.StrikeFx = { ground = function(p)
		return p
	end }
	local function live(seconds)
		for _ = 1, seconds * 10 do
			advance(0.1)
			for _, f in pairs(frames) do
				f(0.1)
			end
		end
	end
	local body = a.Character
	if not body:FindFirstChild("Head") then
		local head = Instance.new("Part")
		head.Name, head.Parent = "Head", body
	end
	local jacket = Instance.new("MeshPart") -- слоёная одежда: у копии её быть не должно
	jacket.Name, jacket.Parent = "Jacket", body
	Instance.new("WrapLayer").Parent = jacket
	local clone = body.Clone
	rawset(body, "Clone", function(self)
		copies += 1
		return clone(self)
	end)
	workspace.CurrentCamera = Instance.new("Camera")
	workspace.CurrentCamera.CFrame = CFrame.new(body.PrimaryPart.Position + Vector3.new(0, 5, 10))
	a:SetAttribute("FormUntil", workspace:GetServerTimeNow() + 8)
	a:SetAttribute("ClonesUntil", workspace:GetServerTimeNow() + 8)
	a.Character = nil
	require("FormShow")
	require("CloneShow")
	live(1)
	check("тела ещё нет: рисовать нечего", played["mage.R.B"] == nil and copies == 0)
	a.Character = body
	live(1.5)
	check("тело приехало: облик виден, тело спрятано, копии вышли", played["mage.R.B"] == 1 and played.last.late == true and body:GetAttribute("FormHidden") == true and copies == 3)
	local clean = 0
	for _, m in ipairs(workspace:FindFirstChild("SkillClones"):GetChildren()) do
		clean += m:FindFirstChild("Head") and not m:FindFirstChild("Jacket") and 1 or 0
	end
	check("слоёной одежды на копиях нет, тело на месте", clean == 3)
	local shown, cam = workspace:FindFirstChild("SkillClones"), workspace.CurrentCamera
	local near = cam.CFrame
	cam.CFrame = near + Vector3.new(0, 0, 300)
	live(1)
	check("маг далеко: копии не застыли, а исчезли", #shown:GetChildren() == 0)
	cam.CFrame = near
	live(1)
	check("маг снова рядом: копии вернулись", #shown:GetChildren() == 3)
	a:SetAttribute("BeamUntil", workspace:GetServerTimeNow() + 0.6)
	live(0.3)
	check("чужой луч виден", played["mage.R.B.beam"] == 1)
	a:SetAttribute("FormUntil", nil)
	a:SetAttribute("ClonesUntil", nil)
	live(0.5)
	check("срок вышел: тело вернулось", body:GetAttribute("FormHidden") == nil and body.PrimaryPart.LocalTransparencyModifier == 0)
	do -- краска тела ультимейта: в кадре побывала крошечная копия и ушла, а без героя этого класса её нет
		local box, props = Instance.new("Folder"), Instance.new("Folder")
		box.Parent = workspace
		props.Name, props.Parent = "BossProps", game:GetService("ReplicatedStorage")
		local proto, mesh = Instance.new("Model"), Instance.new("MeshPart")
		proto.Name, proto.Parent, mesh.Parent = "Ult_BoneGiant", props, proto
		local was = a:GetAttribute("HeroClass")
		a:SetAttribute("HeroClass", "rogue")
		require("UltBody").keepWarm("Ult_BoneGiant", "necro", box)
		live(3)
		check("краска исполина: без Повелителя мёртвых не грузим", #box:GetChildren() == 0)
		a:SetAttribute("HeroClass", "necro")
		local side = a:GetAttribute("MatchSide")
		a:SetAttribute("MatchSide", nil)
		live(2.5)
		check("краска исполина: в лобби не грузим", #box:GetChildren() == 0)
		a:SetAttribute("MatchSide", 1)
		proto:SetAttribute("Pieces", 2)
		live(2.5)
		check("исполин приехал не весь: ждём", #box:GetChildren() == 0 and not require("UltBody").ready("Ult_BoneGiant"))
		Instance.new("MeshPart").Parent = proto
		live(2.5)
		check("краска исполина: копия в кадре", #box:GetChildren() == 1)
		live(3)
		check("краска исполина: копия ушла", #box:GetChildren() == 0)
		a:SetAttribute("MatchSide", side)
		a:SetAttribute("HeroClass", was)
		props:Destroy()
	end
	-- «Танец теней» и «Костяной исполин»: сервер ставит детали и атрибуты, тела рисует UltShow
	__CACHE.SkillShow.PAL = { rogue = { main = Color3.new(), dark = Color3.new() } }
	require("UltShow")
	local shades, fx = workspace:FindFirstChild("UltBodies"), workspace:FindFirstChild("SkillFx")
	local D = Config.HeroClasses.rogue.R.A
	copies = 0
	a:SetAttribute("DanceUntil", workspace:GetServerTimeNow() + D.wait + D.beat * D.strikes)
	check("танец: тени готовы, на слабом телефоне две", copies == 2 and #shades:GetChildren() == 2)
	live(0.6)
	check("танец: героя не видно", body:GetAttribute("FormHidden") == true and body.PrimaryPart.LocalTransparencyModifier == 1)
	local hit = Instance.new("Part")
	hit.Size, hit.CFrame = Vector3.new(0.5, 0.5, 4), CFrame.new(body.PrimaryPart.Position)
	hit:SetAttribute("Fx", "rogue.R.A.hit")
	hit:SetAttribute("FxOwner", a.UserId)
	hit.Parent = fx
	fx.ChildAdded:__fire(hit)
	live(0.2)
	local seen = 0
	for _, m in ipairs(shades:GetChildren()) do
		seen += m:FindFirstChild("Head").Transparency < 0.5 and 1 or 0
	end
	check("танец: у жертвы видна одна тень", seen == 1)
	live(3)
	check("танец кончился: тени ушли, герой виден", #shades:GetChildren() == 0 and body:GetAttribute("FormHidden") == nil and body.PrimaryPart.LocalTransparencyModifier == 0)
	local giant = Instance.new("Part")
	giant.Name, giant.CFrame = "BoneGiant", CFrame.new(body.PrimaryPart.Position)
	local function act(name)
		giant:SetAttribute("Act", name)
		giant:SetAttribute("ActAt", workspace:GetServerTimeNow())
	end
	act("Rise")
	giant.Parent = fx
	fx.ChildAdded:__fire(giant)
	live(2.9)
	check("исполин: камни пять раз и один рёв", played["necro.R.A.crack"] == 5 and played["necro.R.A.roar"] == 1)
	act("Walk")
	live(2)
	check("исполин: четыре шага за две секунды", played["necro.R.A.crack"] == 9)
	act("Slam")
	live(1.7)
	act("Sweep")
	live(1.6)
	check("исполин: по одному удару и взмаху", played["necro.R.A.slam"] == 1 and played["necro.R.A.sweep"] == 1)
	act("Sink")
	live(2)
	check("исполин ушёл в землю один раз", played["necro.R.A.end"] == 1)
	giant:Destroy()
	live(0.3)
end

SCENARIOS["двое новичков: второй не ждёт чужой учебный бой"] = function()
	startServer("lobby")
	local a, b, c = enter(1), enter(2), enter(3)
	advance(5)
	say(a, "bot", "tutorial")
	advance(3)
	check("первый играет на арене лобби", status(a) == "playing" and movesOf(a) == 0)
	say(b, "bot", "tutorial")
	advance(3)
	check("второй уехал в свою комнату", movesOf(b) == 1)
	local data = moves[#moves].data
	check("комната на одного", #moves[#moves].players == 1)
	local clean = Modes.checkConfig(data, Config.Bot.levels, function() return true end)
	check("в комнате учебный бот", clean ~= nil and clean.mode == "bot" and clean.difficulty == "tutorial")
	-- Roblox не открыл комнату: третий ждёт арену, не теряя учебного бота
	refuse = 9
	say(c, "bot", "tutorial")
	advance(60)
	check("третий в очереди на арену", status(c) == "queued" and movesOf(c) == 0)
	local info = last("Lobby", c)
	check("заявка осталась учебной", info.mode == "tutorial")
end

SCENARIOS["учебный бой в комнате"] = function()
	startServer("room")
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }, { difficulty = "tutorial" }) })
	check("матч начался", until_(playing, 60))
	until_(function() return last("State", a) ~= nil end, 60)
	local s = last("State", a)
	check("игрок знает, что бой учебный", s ~= nil and s.lesson == true and s.vsBot == true)
end

-- Стройка карты упала (dot 330): игрок узнаёт об этом, а не ждёт вечно
SCENARIOS["мир не построился: лобби"] = function()
	local Visuals = require("Visuals")
	Visuals.buildWorldNow = function()
		error("сбой")
	end
	startServer("lobby")
	local waited = nil
	task.spawn(function()
		waited = Visuals.waitWorld()
	end)
	check("ожидание мира кончилось отказом", waited == false)
	local a = enter(1)
	advance(5)
	say(a, "bot", "tutorial")
	check("учебный бой ушёл в свою комнату", until_(function() return movesOf(a) == 1 end, 30))
end

SCENARIOS["мир не построился: комната"] = function()
	require("Visuals").buildWorldNow = function()
		error("сбой")
	end
	startServer("room")
	local a = enter(1, { data = ticket("bot", { { 1 }, {} }) })
	check("игроку сказали перезайти", until_(function() return noticed(a, "Не удалось построить мир") end, 60))
	check("это ошибка, а не итог: причина стоит в строке панели", last("State", a).trouble == true)
	check("и вернули в лобби", until_(function() return movesOf(a) == 1 end, 60))
end

SCENARIOS["чужой билет"] = function()
	startServer("room")
	local a = enter(1, { data = { v = 999, mode = "duel", sides = { { 1 }, { 2 } } } })
	advance(60)
	check("матча нет, игрока вернули", not playing() and movesOf(a) == 1)
end

SCENARIOS["группа вернулась не вся"] = function()
	startServer("lobby")
	local function back(room, ids)
		return { backFromMatch = true, room = room, parties = { ids }, classes = { ["1"] = CLASS } }
	end
	local ids = { 1, 2, 3, 4 }
	local p = {}
	for i = 1, 3 do
		p[i] = enter(i, { data = back("M1", ids) })
		advance(1)
	end
	check("класс вернулся", p[1]:GetAttribute("HeroClass") == CLASS)
	advance(20)
	check("ждут четвёртого", last("Lobby", p[1]).party == nil)
	advance(30)
	local party = last("Lobby", p[1]).party
	check("собрались втроём", party ~= nil and #party.members == 3)
	p[4] = enter(4, { data = back("M1", ids) })
	advance(60)
	party = last("Lobby", p[1]).party
	check("группа не собралась второй раз", party ~= nil and #party.members == 3 and last("Lobby", p[4]).party == nil)
end

SCENARIOS["одинаковый состав из разных комнат"] = function()
	startServer("lobby")
	local function back(room)
		return { backFromMatch = true, room = room, parties = { { 1, 2 } } }
	end
	local a, b = enter(1, { data = back("M1") }), enter(2, { data = back("M2") })
	advance(5)
	check("разные матчи не смешались", last("Lobby", a).party == nil and last("Lobby", b).party == nil)
	leave(a)
	a = enter(1, { data = back("M2") })
	advance(5)
	check("один матч — группа собралась", last("Lobby", a).party ~= nil and #last("Lobby", a).party.members == 2)
end

local scenario = SCENARIOS[SCENARIO]
assert(scenario, "нет сценария " .. SCENARIO)
scenario()
assert(errors == 0, "ошибок: " .. errors)
print("СЦЕНАРИЙ ПРОШЁЛ")
