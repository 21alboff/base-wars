-- ModuleScript "Trials" -> ServerScriptService.Server
-- Арена гладиаторов (бывший Арена гладиаторов): вход из лобби, оружие Арены вместо меча, манекен, бои с тринадцатью
-- боссами в одиночку или группой до четырёх, таймер до ярости, награды в профиль.
-- Числа и правила — Shared.TrialRules, группа и платформы — Shared.ArenaRules, размеры построек — Shared.ArenaMap.
--
--   подземелье (Hypogeum) одно на всех: манекен и стойка у каждого бойца, лавка огра, десять арок с платформами;
--   арена (Arena) своя на каждый бой: группы не ждут друг друга.
--
-- Для других скриптов:
--   Trials.enter(player)            — перенести игрока в подземелье (строится при первом входе)
--   Trials.leave(player, toCFrame?) — вернуть: в toCFrame, на свою базу (HomeBase), или в лобби
--   Trials.isInside(player)         — игрок сейчас на Арене (в подземелье или в бою)
-- Пока игрок там, у него атрибут InTrials = true.
--
-- Бой тот же, что в матче (клиент HeroCombat шлёт удары в HeroRemotes.Attack), но удары по манекенам
-- и существам Арены считает этот модуль, а не Heroes: урон берётся от оружия Арены, а не от меча.
-- Код лагерей и героя (Server.Heroes) не меняется.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Rules = require(Shared:WaitForChild("TrialRules"))
local ArenaRules = require(Shared:WaitForChild("ArenaRules"))
local Map = require(Shared:WaitForChild("ArenaMap"))
local TrialBosses = require(Shared:WaitForChild("TrialBosses"))
local Schema = require(Shared:WaitForChild("ProfileSchema"))
local Races = require(Shared:WaitForChild("Races"))
local HandGrip = require(Shared:WaitForChild("HandGrip"))
local ArenaWeapons = require(Shared:WaitForChild("ArenaWeapons"))
local Hypogeum = require(script.Hypogeum)
local Arena = require(script.Arena)
local ArenaHD = require(script.ArenaHD)
local Monsters = require(script.Monsters)
local Gravedigger = require(script.Gravedigger)

local Server = script.Parent
local Heroes = require(Server:WaitForChild("Heroes"))
local OgreFight = require(Server:WaitForChild("OgreFight"))
local Profiles = require(Server:WaitForChild("Profiles")) -- сохранение прогресса (этап В1)

local H = Config.Hero
local Trials = {}

-- Далеко за краем карты, чтобы карта не подгружалась и не отнимала кадры. Арены стоят в ряд над подземельем.
local HUB = Vector3.new(0, 40, 1500)
local ARENA = Vector3.new(0, 110, 1500)
local ARENA_STEP = 1000 -- вокруг каждой арены стоит город

------------------------------------------------------------------
-- Remote-события
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "TrialRemotes"
remotes.Parent = ReplicatedStorage
local StateEvent = Instance.new("RemoteEvent") -- сервер -> клиент: состояние Арены для интерфейса
StateEvent.Name = "State"
StateEvent.Parent = remotes
local RequestEvent = Instance.new("RemoteEvent") -- клиент -> сервер: "leave", "state", "skip" (пропустить выход босса), "look" (вид оружия),
RequestEvent.Name = "Request" -- "pad" (size, friends), "start", "cancel" — платформа, слушаются только старшего
RequestEvent.Parent = remotes

local heroRemotes = ReplicatedStorage:WaitForChild("HeroRemotes")
local AttackEvent = heroRemotes:WaitForChild("Attack")
local HitEvent = heroRemotes:WaitForChild("Hit")

local folder = Instance.new("Folder")
folder.Name = "TrialCorridors"
folder.Parent = workspace

------------------------------------------------------------------
-- Сессии
------------------------------------------------------------------
local sessions = {} -- [Player] = { player, spot, attack, fight, pad, dirtyBoard, dirtyState }
local introSeen = {} -- [Player] = { [зал] = true }: полный выход босса уже показан, дальше короткий
local owners = {} -- [Model] = { fight, monster } или { spot }: по кому на Арене можно бить
local fights = {} -- [бой] = true
local arenas = {} -- [номер места] = арена; busy — в ней идёт бой
local hub = nil -- подземелье, строится при первом входе
local pads = {} -- [зал] = платформа ArenaRules
local spotOwner = {} -- [номер места бойца] = Player

local function buildHub()
	if hub then
		return
	end
	hub = Hypogeum.build(HUB, folder)
	for hall, def in ipairs(Rules.Levels) do
		pads[hall] = ArenaRules.newPad()
		for _, entry in ipairs(def.soon and {} or def.pack) do -- клетка ещё не готового босса пуста
			Monsters.sleeper(entry[1], hub.at * Map.bed(hall, entry[2], entry[3]), hub.sleepers)
		end
	end
	Monsters.seller(hub.seller, hub.model)
	for i, spot in ipairs(hub.spots) do
		owners[spot.dummy] = { spot = i }
	end
	ArenaHD.whenReady(function() -- подробные модели поверх деталей: сразу или когда скачаются
		ArenaHD.hall(hub)
		ArenaHD.share()
		for _, spot in ipairs(hub.spots) do
			spot.level = nil -- оружие на стойке сменить на подробное
			Hypogeum.dressSpot(spot, spot.owner)
		end
	end)
	hub.exitPrompt.Triggered:Connect(function(who)
		Trials.leave(who)
	end)
end

-- Свободная арена; пустые, кроме одной запасной, убираются в freeArena
local function takeArena()
	local i = 1
	while arenas[i] and arenas[i].busy do
		i += 1
	end
	if arenas[i] and not arenas[i].hd and ArenaHD.ready() then -- запасная построена до того, как скачались модели
		arenas[i].model:Destroy()
		arenas[i] = nil
	end
	if not arenas[i] then
		local col = math.floor(i / 2) * (i % 2 == 0 and 1 or -1)
		arenas[i] = Arena.build(ARENA + Vector3.new(col * ARENA_STEP, 0, 0), folder, "Arena_" .. i)
	end
	arenas[i].busy = true
	return arenas[i]
end

local function freeArena(arena)
	arena.busy = false
	local spare = false
	for i in pairs(table.clone(arenas)) do
		if not arenas[i].busy then
			if spare then
				arenas[i].model:Destroy()
				arenas[i] = nil
			end
			spare = true
		end
	end
end

-- Арену держат все, кто ещё стоит на её песке: перенос ждёт подгрузки мира до 5 с, и без пола герой провалится.
-- Отдаём её, когда бой закрыт и отпустил последний.
local function hold(fight)
	fight.holds = (fight.holds or 0) + 1
end
local function release(fight)
	fight.holds -= 1
	if fight.holds == 0 and fight.closed then
		freeArena(fight.arena)
	end
end

-- Игрок сам вышел из боя. Куда его переносят (лобби, свой замок, матч), здесь не важно: ждём, пока герой уйдёт с арены.
-- Не ушёл за LEAVE_WAIT секунд (перенос отменён) — ставим его в лобби сами и дальше не ждём.
local LEAVE_WAIT = 20
local function holdLeaver(player, s, fight)
	local at = fight.arena.at.Position
	local function onSand()
		local character = player.Character
		local root = character and character.Parent and character:FindFirstChild("HumanoidRootPart")
		local d = root and root.Position - at
		return d and not s.quit and player.Parent and math.abs(d.X) < 400 and math.abs(d.Z) < 400 and d.Y > -30 -- ниже уже подземелье
	end
	if not onSand() then
		return
	end
	hold(fight)
	local till = os.clock() + LEAVE_WAIT
	local function look()
		if onSand() and os.clock() < till then
			task.delay(0.25, look)
		else
			local lobby = onSand() and workspace:FindFirstChild("LobbySpawn")
			if lobby then
				local goal = lobby.CFrame + Vector3.new(0, 4, 0)
				pcall(Heroes.teleport, player, goal) -- заодно отменяет прежний незаконченный перенос
				if onSand() then
					player.Character:PivotTo(goal)
				end
			end
			release(fight)
		end
	end
	task.delay(0.25, look)
end

-- Дружба спрашивается у Roblox: ответ идёт с задержкой, до первого считаем «не друзья». «Нет» помним недолго
-- (подружиться можно прямо в игре), «да» дольше. Пока идёт новый вопрос, верен прежний ответ.
local FRIEND_YES, FRIEND_NO, FRIEND_RETRY = 600, 45, 5
-- IsFriendsWith сам запоминает ответ (документация Roblox), поэтому повторное «нет» сверяем со списком друзей.
-- Список старшего один на всех, кто к нему просится.
local LIST_FRESH = 30
local lists = {} -- [UserId] = { ids, till, busy }
local function inFriendList(who, other)
	local userId = who.UserId
	local list = lists[userId]
	while list and list.busy do
		task.wait(0.2)
	end
	if not list or os.clock() >= list.till then
		if not who.Parent then
			return false -- вышел, пока Roblox отвечал: его записи уже удалены, новых не заводим
		end
		for id, old in pairs(lists) do
			if not old.busy and os.clock() >= old.till then
				lists[id] = nil
			end
		end
		list = { ids = {}, till = 0, busy = true }
		lists[userId] = list
		local ok, err = pcall(function()
			local pages = Players:GetFriendsAsync(userId)
			while true do
				for _, item in ipairs(pages:GetCurrentPage()) do
					list.ids[item.Id] = true
				end
				if pages.IsFinished then
					break
				end
				pages:AdvanceToNextPageAsync()
			end
			list.till = os.clock() + LIST_FRESH
		end)
		list.busy = false
		if not who.Parent and lists[userId] == list then
			lists[userId] = nil
		end
		if not ok then
			error(err, 0)
		end
	end
	return list.ids[other] == true
end
local friends = {} -- [UserId меньшего .. ":" .. большего] = { yes, till, a, b }
local function isFriend(a, b)
	local low, high = math.min(a.UserId, b.UserId), math.max(a.UserId, b.UserId)
	local key = low .. ":" .. high
	local f = friends[key]
	if not f then
		f = { yes = false, till = 0, a = low, b = high }
		friends[key] = f
	end
	if os.clock() >= f.till then
		f.till = math.huge -- вопрос уже идёт
		task.spawn(function()
			local ok, yes = pcall(a.IsFriendsWith, a, b.UserId)
			if ok and not yes and f.asked then
				ok, yes = pcall(inFriendList, a, b.UserId)
			end
			f.asked = true
			if ok then
				f.yes = yes == true
			end
			f.till = os.clock() + (not ok and FRIEND_RETRY or f.yes and FRIEND_YES or FRIEND_NO)
		end)
	end
	return f.yes
end
local function forgetFriends(userId)
	lists[userId] = nil
	for key, f in pairs(friends) do
		if f.a == userId or f.b == userId then
			friends[key] = nil
		end
	end
end

-- Данные Арены из профиля. Если профиль не загружен, работаем с временной таблицей до выхода из игры.
local localData = {} -- [Player] = профиль по умолчанию
local function trialsOf(player)
	local data = Profiles and Profiles.get(player)
	if data then
		return data.trials, data
	end
	local d = localData[player]
	if not d then
		d = Schema.defaults()
		localData[player] = d
	end
	return d.trials, d
end

-- Изменить данные Арены: fn(trials, data) — мгновенно, без ожиданий
local function updateTrials(player, fn)
	if Profiles and Profiles.get(player) then
		return Profiles.update(player, function(data)
			return fn(data.trials, data)
		end)
	end
	local trials, data = trialsOf(player)
	return fn(trials, data)
end

-- Профиль уже побывал на сервере с новой версией игры: здесь на Арене не бьются, пока игрок не перезайдёт
local function outdated(player)
	local _, data = trialsOf(player)
	return Schema.isNewer(data)
end
local function canEnter(player, level)
	return not outdated(player) and Rules.canStart(trialsOf(player), level)
end

local function raceOf(player)
	local race = player:GetAttribute("Race")
	if not Races.isValid(race) then
		local data = Profiles and Profiles.get(player)
		race = data and data.lastRace
	end
	if not Races.isValid(race) then
		race = Races.Default
	end
	return race
end

local function aliveRoot(player)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 then
		return root, hum, character
	end
	return nil
end

------------------------------------------------------------------
-- Состояние для интерфейса и табличек
------------------------------------------------------------------
local function sendState(player, extra)
	local s = sessions[player]
	local trials = trialsOf(player)
	local _, data = trialsOf(player)
	local now = os.time()
	local payload = {
		inside = s ~= nil,
		outdated = outdated(player) or nil,
		weapon = trials.weapon,
		weaponName = Rules.weaponName(trials.weapon),
		damage = Rules.weaponDamage(trials.weapon, trials.power2),
		progress = Rules.progress(trials),
		weaponXp = math.floor(trials.weaponWork), -- урона засчитано до следующего уровня
		weaponNeed = Rules.weaponNeed(trials.weapon), -- сколько нужно всего; nil — уровень последний
		look = trials.look, -- выбранный вид: номер оружия, 0 — вид своего уровня
		maxed = Rules.weaponNeed(trials.weapon) == nil,
		dummyMult = Rules.dummyMult(trials),
		stoneLeft = math.max(0, trials.stoneUntil - now),
		elixirs = trials.elixirs,
		reached = Rules.reached(trials),
		noSpot = s ~= nil and s.spot == nil or nil, -- все места бойцов заняты
		seals = data.currencies.seals or 0,
		power2 = trials.power2 == true,
	}
	payload.best = {}
	for hall in ipairs(Rules.Levels) do
		payload.best[hall] = trials.best and tonumber(trials.best[tostring(hall)]) or false
	end
	local fight = s and s.fight
	if fight then
		payload.arena = fight.arena.name
	end
	if fight and not fight.over then
		local names = {}
		for _, p in ipairs(fight.members) do
			table.insert(names, { id = p.UserId, name = p.DisplayName or p.Name, alive = fight.inside[p] == true })
		end
		payload.run = {
			level = fight.level,
			name = Rules.Levels[fight.level].name,
			endsAt = fight.endsAt,
			tip = Rules.Levels[fight.level].tip,
			elixir = fight.elixir,
			enraged = fight.enragedAt ~= nil,
			limit = fight.limit,
			intro = fight.intro, -- пока идёт выход босса: { full, startAt }
			count = #fight.monsters,
			arena = fight.arena.name,
			group = names,
			slot = table.find(fight.members, player),
			damage = math.floor(fight.power + 0.5),
			weakest = fight.weakest, -- по чьей силе бьёт вся группа; nil — силы равны или бой одиночный
			skips = fight.skipped,
		}
	end
	local pad = s and s.pad and pads[s.pad]
	if pad then
		local list = {}
		local shift = workspace:GetServerTimeNow() - os.clock() -- клиент считает по серверному времени
		for _, p in ipairs(pad.members) do
			local t = trialsOf(p)
			table.insert(list, { id = p.UserId, name = p.DisplayName or p.Name, weapon = t.weapon, damage = math.floor(ArenaRules.power(t, s.pad) + 0.5) })
		end
		payload.pad = { hall = s.pad, members = list, size = pad.size, friends = pad.friends, startAt = pad.startAt and pad.startAt + shift or nil,
			autoAt = pad.autoAt and pad.autoAt + shift or nil, refused = s.refused }
	end
	if extra then
		for k, v in pairs(extra) do
			payload[k] = v
		end
	end
	StateEvent:FireClient(player, payload)
end

local function formatTime(sec)
	return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60))
end

-- Табличка и стойка на месте бойца
local function refreshSpot(player)
	local s = sessions[player]
	if not s or not s.spot then
		return
	end
	local trials = trialsOf(player)
	local maxed = Rules.weaponNeed(trials.weapon) == nil
	Hypogeum.dressSpot(hub.spots[s.spot], {
		id = player.UserId,
		mult = Rules.dummyMult(trials),
		name = player.DisplayName or player.Name,
		race = raceOf(player),
		weapon = trials.weapon,
		line = string.format("%s · урон %d%s", Rules.weaponName(trials.weapon), Rules.weaponDamage(trials.weapon, trials.power2),
			maxed and "" or string.format(" · %d%%", math.floor(Rules.progress(trials) * 100))),
	})
end

------------------------------------------------------------------
-- Оружие Арены вместо меча
------------------------------------------------------------------
-- Прячет меч героя и кладёт в руку оружие Арены, вид look выбран в оружейной. Повторный вызов безопасен
-- (рука могла смениться, оружие — вырасти).
local STICK_SCALE = 0.9
local function applyStick(character, trials)
	if not character then
		return
	end
	local level = Rules.weaponLook(trials)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then
		return
	end
	local sword = character:FindFirstChild("HeroSword")
	if sword then
		for _, p in ipairs(sword:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Transparency = 1
			end
		end
	end
	local stick = character:FindFirstChild("TrialStick")
	if stick and (stick:GetAttribute("Level") ~= level or stick:GetAttribute("Fine") ~= ArenaWeapons.ready(level)) then
		stick:Destroy()
		stick = nil
	end
	if not stick then
		stick = Instance.new("Model")
		stick.Name = "TrialStick"
		stick:SetAttribute("Level", level)
		stick:SetAttribute("Fine", ArenaWeapons.ready(level)) -- приедет подробная модель — оружие соберётся заново
		-- Ось оружия — +Y, кулак в нуле, как у меча. Сама ручка не видна: на ней держатся сварки
		local grip = Instance.new("Part")
		grip.Name = "Grip"
		grip.Size = Vector3.new(0.2, 1, 0.2)
		grip.CFrame = CFrame.new()
		grip.Transparency = 1
		grip.Massless = true
		grip.CanCollide, grip.CanQuery, grip.CanTouch, grip.CastShadow = false, false, false, false
		grip.Parent = stick
		ArenaWeapons.place(stick, level, CFrame.new(0, -ArenaWeapons.GRIP * STICK_SCALE, 0), STICK_SCALE)
		for _, p in ipairs(stick:GetChildren()) do
			if p ~= grip then
				local w = Instance.new("WeldConstraint")
				w.Part0 = grip
				w.Part1 = p
				w.Parent = p
				p.Anchored = false
			end
		end
		stick.PrimaryPart = grip
		stick.Parent = character
	end
	local grip = stick.PrimaryPart
	local weld = grip:FindFirstChild("HandWeld")
	if not weld or weld.Part0 ~= hand then
		if weld then
			weld:Destroy()
		end
		weld = Instance.new("Weld")
		weld.Name = "HandWeld"
		weld.Part0 = hand
		weld.Part1 = grip
		weld.C0 = CFrame.new(HandGrip.point(hand)) * CFrame.Angles(math.rad(-90), 0, 0)
		weld.Parent = grip
	end
end

local function removeStick(character)
	if not character then
		return
	end
	local stick = character:FindFirstChild("TrialStick")
	if stick then
		stick:Destroy()
	end
	local sword = character:FindFirstChild("HeroSword")
	if sword then
		for _, p in ipairs(sword:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Transparency = 0
			end
		end
	end
end

------------------------------------------------------------------
-- Бой уровня
------------------------------------------------------------------
-- Все, кто видит удар: группа в бою или те, кто стоит в подземелье
local function watchers(fight)
	local list = {}
	for p, s in pairs(sessions) do
		if s.fight == fight then
			table.insert(list, p)
		end
	end
	return list
end

-- Снятое здоровье босса идёт в долю бойца: по ней решается награда
local function credit(fight, player, dealt)
	fight.dealt[player] = (fight.dealt[player] or 0) + dealt
	fight.total += dealt
end

-- Эффект попадания. by — кто ударил: у него стоп-кадр, как в матче.
local function broadcast(list, target, position, amount, label, note, by)
	for _, p in ipairs(list) do
		HitEvent:FireClient(p, {
			attacker = by,
			target = target,
			position = position,
			amount = amount,
			label = label,
			note = note,
		})
	end
end

local function sendFight(fight, extra)
	for _, p in ipairs(watchers(fight)) do
		sendState(p, extra)
	end
end

-- Перенос по подземелью. Камеру поворачивает клиент (TrialBoss): сама она смотрит куда смотрела.
local function toHub(player, s, cf)
	Heroes.teleport(player, cf, function()
		return sessions[player] == s and not s.fight
	end)
	if sessions[player] == s and not s.fight then
		sendState(player, { face = cf.LookVector })
	end
end

local function spotStand(s)
	return s.spot and hub.spots[s.spot].stand or hub.spawn
end

-- столько секунд победители стоят под крики трибун, а после проигрыша видно, кто победил
local CHEER, FALLEN = 5, 1.5

-- Группа уходит с арены: живые возвращаются к своей арке, арена освобождается
local function closeFight(fight)
	if not fights[fight] then
		return
	end
	fights[fight] = nil
	for _, m in ipairs(fight.monsters) do
		owners[m.model] = nil
		Monsters.destroy(m)
	end
	local back = hub.at * Map.before(fight.level)
	fight.closed = true
	hold(fight) -- пока раздаём переносы, арена наша
	for i, p in ipairs(watchers(fight)) do
		local s = sessions[p]
		s.fight = nil
		if aliveRoot(p) then
			hold(fight)
			task.spawn(function()
				local ok, err = pcall(toHub, p, s, back * CFrame.new((i - 2) * 3, 3.5, 0)) -- состояние придёт после переноса
				release(fight)
				if not ok then
					warn("Арена: возврат в подземелье не удался: " .. tostring(err))
				end
			end)
		else
			sendState(p)
		end
	end
	release(fight)
end

local function giveReward(player, fight, seconds)
	local level = fight.level
	local def = Rules.Levels[level]
	local lines = { string.format("Победа! %s за %s", def.name, formatTime(seconds)) }
	if not ArenaRules.earned(fight.dealt[player] or 0, fight.total, fight.size) then
		table.insert(lines, "Награды нет: вы почти не били босса. Нужна хотя бы четверть своей доли урона")
		return lines
	end
	if outdated(player) then -- настоящий профиль догрузился посреди боя
		table.insert(lines, "Вышло обновление игры, эта победа не записана. Зайдите в игру заново")
		return lines
	end
	local raceId = raceOf(player)
	local result = updateTrials(player, function(trials, data)
		local unlocks = data and data.unlocks and data.unlocks.unitSkins
		local r = Rules.recordWin(trials, level, seconds, unlocks, raceId, os.time())
		if r and data and data.currencies then
			Schema.addCurrency(data, "seals", r.seals)
		end
		return r
	end)
	if result then
		if result.record then
			table.insert(lines, "Новый рекорд")
		end
		table.insert(lines, result.capped and "Печати за повторы на сегодня собраны" or string.format("Печати: +%d", result.seals))
		if result.skin then
			local race = Races.List[raceId]
			local unitName = race and race.units and race.units[def.skin.class] or def.skin.class
			table.insert(lines, string.format("Открыт облик: %s «%s»", unitName, result.skinName))
		end
		if result.opened then
			table.insert(lines, string.format("Открыта арка %s: %s", Map.roman(result.opened), Rules.Levels[result.opened].name))
		end
	end
	return lines
end

-- Конец боя для всей группы: win — победа, иначе причина ("rage" / "dead" / "left")
local function endFight(fight, win, reason)
	if fight.over then
		return
	end
	fight.over = true
	fight.introUntil = nil
	for p in pairs(fight.inside) do
		Gravedigger.release(p)
	end
	if win then
		local seconds = os.clock() - fight.startedClock
		for _, p in ipairs(fight.members) do -- павший, который успел побить босса, тоже победитель
			local s = sessions[p]
			if s and fight.fought[p] == s then -- вышел и вошёл снова: сессия уже другая, старый бой её не касается
				local lines = giveReward(p, fight, seconds)
				refreshSpot(p)
				-- погибший мог уже начать другой бой: итог прежнего не прячет его подсказку и не будит новых зрителей
				local late = s.fight ~= nil and s.fight ~= fight or nil
				if late then
					table.insert(lines, 1, "Прежняя группа победила")
				end
				sendState(p, { result = { win = true, late = late, text = table.concat(lines, "\n") } })
			end
		end
	else
		for _, p in ipairs(watchers(fight)) do
			local weapon, wanted = trialsOf(p).weapon, Rules.hallWeapon(fight.level)
			local text = "Бой прерван"
			if reason == "rage" and weapon >= wanted and fight.weakest and fight.weakest ~= (p.DisplayName or p.Name) then
				text = string.format("Босс впал в ярость. Вся группа бьёт с силой самого слабого, это %s. Его оружию сначала нужен манекен", fight.weakest)
			elseif reason == "rage" then
				text = weapon < wanted and string.format("Босс впал в ярость. Для арки %s лучше оружие уровня %d, у вас %d. Бейте манекен: урон по нему растит оружие", Map.roman(fight.level), wanted, weapon)
					or "Время вышло, босс впал в ярость. " .. Rules.Levels[fight.level].slow
			elseif reason == "dead" then
				-- приём спасает чаще, чем оружие (отчёт dot 268): называем его сразу
				text = (#fight.members > 1 and "Группа пала. " or "Герой пал. ") .. Rules.Levels[fight.level].fell
				local over = ArenaRules.hurtText(weapon, fight.level)
				text ..= over and "\n" .. over .. ". Оружие растит манекен" or ""
			end
			sendState(p, { result = { win = false, text = text } })
		end
	end
	task.delay(win and CHEER or FALLEN, closeFight, fight)
end

-- Все существа повержены
local function won(fight)
	if fight.intro or #fight.monsters == 0 then
		return false
	end
	for _, m in ipairs(fight.monsters) do
		if Monsters.alive(m) then
			return false
		end
	end
	return true
end

-- Игрок выбыл: погиб, вышел или ушёл в матч. Остальные бьются дальше.
-- Показ пропускают все, кто ещё в бою. Считаем и после нажатия, и когда кто-то выбыл: ждать его голоса незачем
local beginFight
local function countSkips(fight)
	local all, n = true, 0
	for p in pairs(fight.inside) do
		all = all and fight.skips[p] == true
		n += fight.skips[p] and 1 or 0
	end
	fight.skipped = n
	if all then
		beginFight(fight)
	else
		sendFight(fight)
	end
end

local function dropFighter(player, reason)
	local s = sessions[player]
	local fight = s and s.fight
	if not fight or fight.over or not fight.inside[player] then
		return
	end
	-- босс уже убит, но шаг боя ещё не наступил: сначала победа, потом уход (отчёт dot 183)
	if won(fight) then
		return endFight(fight, true)
	end
	fight.inside[player] = nil
	OgreFight.letGo(player) -- Стив не держит выбывшего, даже когда товарищ бьётся дальше
	Gravedigger.release(player)
	if reason ~= "dead" then
		fight.fought[player] = nil -- ушёл сам: победа группы ему не засчитывается
	end
	if next(fight.inside) == nil then
		return endFight(fight, false, reason)
	end
	if reason == "dead" then
		sendState(player, { result = { win = false, text = #fight.monsters > 0 and "Герой пал. " .. Rules.Levels[fight.level].fell .. " Группа ещё бьётся, награда зависит от вашего урона" or "Герой пал до начала боя. Группа бьётся без вас" } })
	end
	if fight.introUntil then
		countSkips(fight)
	else
		sendFight(fight)
	end
end

-- Время вышло: босс краснеет, через ENRAGE_DELAY секунд группа погибает, где бы ни стояла.
-- Гибель задаёт сервер напрямую: блок, щит и уворот от ярости не спасают.
local function startRage(fight, now)
	fight.enragedAt = now
	for _, m in ipairs(fight.monsters) do
		Monsters.enrage(m)
	end
	sendFight(fight)
end

local function finishRage(fight)
	local list = watchers(fight)
	local alive = {}
	for p in pairs(fight.inside) do
		local root, hum, character = aliveRoot(p)
		if root then
			table.insert(alive, { root = root, hum = hum, character = character })
		end
	end
	endFight(fight, false, "rage")
	for _, a in ipairs(alive) do
		broadcast(list, a.character, a.root.Position, math.ceil(a.hum.Health), "heavy", "Ярость!")
		a.hum.Health = 0
	end
end

-- Герой действительно стоит на арене, а не остался внизу
local function arrived(player, fight)
	local root = aliveRoot(player)
	if not root then
		return false
	end
	local rel = fight.arena.at:PointToObjectSpace(root.Position)
	return Vector3.new(rel.X, 0, rel.Z).Magnitude <= Map.FLOOR + 5 and rel.Y > -3 and rel.Y < 40 -- под полом — ещё не на арене
end

-- Перенос на арену. Положением своего героя владеет клиент: пока он не узнал о переносе, он шлёт прежнее место и
-- возвращает героя вниз. Поэтому после переноса герой HOLD секунд стоит на якоре у сервера, и клиенту спорить не с чем.
local HOLD = 0.6
local function carry(player, fight, cf)
	local s = sessions[player]
	local function valid()
		return sessions[player] == s and s ~= nil and s.fight == fight and not fight.over and fight.inside[player] == true
	end
	for _ = 1, 3 do
		if not valid() then
			return
		end
		Heroes.teleport(player, cf, valid)
		local root = valid() and aliveRoot(player)
		if not root then
			return
		end
		root.Anchored = true
		root.CFrame = cf
		task.wait(HOLD)
		root.Anchored = false
		if arrived(player, fight) then
			return
		end
	end
end

-- Сила группы и здоровье босса по тем, кто в бою
local function compose(fight, group)
	local list, strongest = {}, 0
	for i, p in ipairs(group) do
		list[i] = trialsOf(p)
		strongest = math.max(strongest, ArenaRules.power(list[i], fight.level))
	end
	local power, weak = ArenaRules.groupPower(list, fight.level)
	fight.size, fight.power, fight.scale = #group, power, ArenaRules.bossScale(#group)
	fight.weakest = strongest > power * 1.01 and (group[weak].DisplayName or group[weak].Name) or nil
end

-- Перенос не сработал: игрок остался внизу, бой идёт без него
local function strand(player, fight)
	fight.inside[player], fight.fought[player] = nil, nil
	table.remove(fight.members, table.find(fight.members, player))
	local s = sessions[player]
	if s and s.fight == fight then
		s.fight = nil
		sendState(player, { result = { win = false, text = "Подъём на арену не удался. Встаньте на платформу ещё раз" } })
	end
end

-- Платформа поехала: group — игроки, уровень каждому из них открыт (платформа других не берёт)
local function startFight(level, group)
	local members, list, full = {}, {}, false
	for _, p in ipairs(group) do
		local s = sessions[p]
		if s and not s.fight and canEnter(p, level) and aliveRoot(p) then
			table.insert(members, p)
			table.insert(list, (trialsOf(p)))
		end
	end
	if #members == 0 then
		return
	end
	local def = Rules.Levels[level]
	local fight = {
		level = level, members = members, inside = {}, fought = {}, dealt = {}, total = 0, skips = {}, skipped = 0,
		monsters = {}, arena = takeArena(),
		startedClock = os.clock(),
	}
	fights[fight] = true
	compose(fight, members)
	fight.elixir = 0
	for i, p in ipairs(members) do
		local s = sessions[p]
		s.fight, s.pad, s.refused = fight, nil, nil
		fight.inside[p], fight.fought[p] = true, s
		local seen = introSeen[p] or {}
		introSeen[p] = seen
		-- камера ведёт показ всегда, а без AlwaysFull — если хоть кто-то в группе видит этого босса впервые
		full = full or TrialBosses.AlwaysFull or (list[i].best[tostring(level)] == nil and not seen[level])
		fight.elixir = math.max(fight.elixir, Rules.elixirBonus(list[i], level)) -- выпивается в beginFight: выход до боя его не тратит (отчёт dot 160)
	end
	fight.intro = { full = full }
	fight.limit = def.time + fight.elixir

	-- перенос ждёт подгрузки мира до 5 с у каждого: ведём всех сразу и начинаем, когда готов последний
	local waiting, count = #members, #members
	for i, p in ipairs(members) do
		local s = sessions[p]
		s.place = fight.arena.at * Map.start(i, count)
		task.spawn(function()
			carry(p, fight, s.place)
			waiting -= 1
		end)
	end
	local deadline = os.clock() + 9
	-- функция переноса возвращается и тогда, когда никого не перенесла: верим только месту героя.
	-- Все вернулись, а кого-то на арене нет — ещё секунда на случай запоздавшего положения.
	local function missing()
		for p in pairs(fight.inside) do
			if not arrived(p, fight) then
				return true
			end
		end
		return false
	end
	while not fight.over and os.clock() < deadline and (waiting > 0 or missing()) do
		if waiting == 0 then
			deadline = math.min(deadline, os.clock() + 1)
			waiting = -1
		end
		task.wait(0.1)
	end
	if fight.over then
		return -- пока ждали перенос, все вышли или погибли
	end
	for _, p in ipairs(table.clone(members)) do
		if fight.inside[p] and not arrived(p, fight) then
			strand(p, fight)
		end
	end
	if next(fight.inside) == nil then
		return endFight(fight, false, "left")
	end
	-- кто-то вышел или не доехал, пока ждали: сила и здоровье босса по тем, кто остался
	local here = {}
	for _, p in ipairs(members) do
		if fight.inside[p] then
			table.insert(here, p)
			introSeen[p][level] = true
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				hum.Health = hum.MaxHealth -- каждый бой с полным здоровьем: раны прошлого не переходят (отчёт dot 434)
			end
		else
			fight.fought[p] = nil -- погиб до появления босса: в бою не был, награды за него нет
		end
	end
	if #here < count then
		compose(fight, here)
	end

	local hp = Rules.packHp(level)
	for idx, entry in ipairs(def.pack) do
		local pos = (fight.arena.at * CFrame.new(Map.BOSS + Vector3.new(entry[2], 0, entry[3]))).Position
		local flank = (idx - 1) * math.rad(70) * (idx % 2 == 0 and 1 or -1)
		local m = Monsters.spawn(entry[1], pos, fight.arena.floorY, fight.arena.model, fight.monsters, flank, hp[idx] * fight.scale.hp, idx)
		m.home = pos
		m.spread = def.spread
		m.center, m.leash = fight.arena.at.Position, Map.LEASH
		if fight.size > 1 then
			Monsters.scale(m, fight.scale)
		end
		m.model:SetAttribute("OwnBar", #def.pack > 1 or nil) -- у одиночного босса хватает полосы вверху экрана
		owners[m.model] = { fight = fight, monster = m }
		table.insert(fight.monsters, m)
	end
	-- Сначала выход босса, таймер боя пойдёт после него (beginFight)
	local length = TrialBosses.timing(full, level).length
	fight.startedClock = os.clock()
	fight.introUntil = fight.startedClock + length
	fight.intro.startAt = workspace:GetServerTimeNow()
	fight.endsAt = fight.intro.startAt + length + fight.limit
	sendFight(fight, { started = level })
end

-- Показ закончился или его пропустили: существа вступают в бой, пошло время до ярости
function beginFight(fight)
	fight.introUntil = nil
	fight.intro = nil
	fight.elixir = 0
	for _, p in ipairs(fight.members) do -- один эликсир на группу: первого, у кого он есть
		if fight.inside[p] and fight.elixir == 0 then
			fight.elixir = updateTrials(p, function(t)
				return Rules.useElixir(t, fight.level)
			end) or 0
		end
	end
	fight.limit = Rules.Levels[fight.level].time + fight.elixir
	for _, m in ipairs(fight.monsters) do
		Monsters.wake(m)
	end
	fight.startedClock = os.clock()
	fight.endsClock = fight.startedClock + fight.limit
	fight.endsAt = workspace:GetServerTimeNow() + fight.limit
	sendFight(fight)
end

-- «Пропустить» засчитывается, когда нажали все, кто ещё в бою
local function skipIntro(player)
	local s = sessions[player]
	local fight = s and s.fight
	if not fight or not fight.introUntil or not fight.inside[player] then
		return
	end
	fight.skips[player] = true
	countSkips(fight)
end

------------------------------------------------------------------
-- Платформы
------------------------------------------------------------------
-- На какой платформе стоит игрок
local function padUnder(root)
	local rel = hub.at:PointToObjectSpace(root.Position)
	if rel.Y < -2 or rel.Y > Map.CEILING then
		return nil
	end
	for hall = 1, Map.CELLS do
		local p = Map.pad(hall):PointToObjectSpace(rel)
		if math.max(math.abs(p.X), math.abs(p.Z)) <= Map.PAD_REACH then
			return hall
		end
	end
	return nil
end

local function stepPads(now)
	local present, dirty = {}, {}
	for player, s in pairs(sessions) do
		local root = not s.fight and aliveRoot(player)
		local hall = root and padUnder(root) or nil
		if hall ~= s.pad then
			local left = s.pad and pads[s.pad]
			if root and left and left.startAt and table.find(left.members, player) then
				s.missed = s.pad -- сошёл во время отсчёта: без объяснения кажется, что бой не запустился
			end
			s.pad, s.refused = hall, nil
			s.arrived = now
			dirty[player] = true
		end
		if hall then
			if canEnter(player, hall) then
				present[hall] = present[hall] or {}
				table.insert(present[hall], player)
			elseif not s.refused then
				s.refused = outdated(player) and "outdated" or Rules.Levels[hall].soon and "soon" or "locked"
				dirty[player] = true
			end
		end
	end
	local groups = {}
	for hall, pad in ipairs(pads) do
		local list = present[hall] or {}
		if #list > 0 or #pad.members > 0 then
			table.sort(list, function(a, b)
				local x, y = sessions[a].arrived, sessions[b].arrived
				return x < y or x == y and a.UserId < b.UserId
			end)
			local changed, refused = ArenaRules.sync(pad, list, isFriend, now)
			for _, p in ipairs(list) do
				local s = sessions[p]
				if changed or s.refused ~= refused[p] then
					s.refused = refused[p]
					dirty[p] = true
				end
			end
			local group = ArenaRules.depart(pad, now)
			if group then
				table.insert(groups, { hall, group })
			end
		end
	end
	for _, g in ipairs(groups) do
		task.spawn(startFight, g[1], g[2])
	end
	for player in pairs(dirty) do
		local s = sessions[player]
		if s and not s.fight then
			sendState(player, s.missed and { missed = s.missed } or nil)
			s.missed = nil
		end
	end
end

-- Команда старшего на платформе; остальным видно сразу
local function padRequest(player, fn)
	local s = sessions[player]
	local pad = s and not s.fight and s.pad and pads[s.pad]
	if not pad or pad.members[1] ~= player then
		return
	end
	if fn(pad, os.clock()) then
		for p, other in pairs(sessions) do
			if other.pad == s.pad and not other.fight then
				sendState(p)
			end
		end
	end
end

------------------------------------------------------------------
-- Вход и выход
------------------------------------------------------------------
function Trials.isInside(player)
	return sessions[player] ~= nil
end

local function onDummyHit(player, s, index, kind, combo, damage)
	local old = outdated(player) -- старый сервер: ни камня не тратим, ни оружие не растим, пока игрок не перезайдёт
	local hit = not old and updateTrials(player, function(trials)
		return Rules.hitDummy(trials, damage, os.time())
	end) or nil
	-- Манекен качается от удара вокруг основания
	local spot = hub.spots[index]
	local dummy, ground, pivot0 = spot.dummy, spot.ground, spot.pivot
	local token = {}
	spot.token = token
	task.spawn(function()
		local tilt = combo == 3 and 12 or 7
		for _, a in ipairs({ tilt, -tilt * 0.5, tilt * 0.2, 0 }) do
			if not dummy.Parent or spot.token ~= token then
				return
			end
			dummy:PivotTo(ground * CFrame.Angles(math.rad(a), 0, 0) * ground:Inverse() * pivot0)
			task.wait(0.05)
		end
	end)
	local pos = ground.Position + Vector3.new(0, 5, 0)
	broadcast({ player }, dummy, pos, hit and hit.counted or damage, "light", nil, player)
	if old and os.clock() - (s.oldNote or -math.huge) > 5 then
		s.oldNote = os.clock()
		broadcast({ player }, dummy, pos + Vector3.new(0, 3, 0), 0, nil, "Вышло обновление: зайдите в игру заново")
	end
	if hit and hit.stone then
		broadcast({ player }, dummy, pos + Vector3.new(0, 3, 0), 0, nil, "Точильный камень: прокачка ×2")
	end
	if hit and hit.ups > 0 then
		local weapon = trialsOf(player).weapon
		applyStick(player.Character, trialsOf(player))
		broadcast({ player }, dummy, pos + Vector3.new(0, 2, 0), 0, nil, "Новое оружие: " .. Rules.weaponName(weapon) .. "!")
	end
	s.dirtyBoard = true
	s.dirtyState = true
end

function Trials.enter(player)
	if sessions[player] or player:GetAttribute("MatchSide") or workspace:GetAttribute("MatchRoom") then
		return false
	end
	if not aliveRoot(player) then
		return false
	end
	buildHub()
	local s = { player = player, attack = { lastAttack = -math.huge, combo = 0 } }
	for i in ipairs(hub.spots) do
		if not spotOwner[i] then
			spotOwner[i], s.spot = player, i
			break
		end
	end
	sessions[player] = s
	player:SetAttribute("InTrials", true)
	refreshSpot(player)
	applyStick(player.Character, trialsOf(player))
	-- у портала, лицом к первой арке: оттуда видно всё. Вошедшие вместе не встают друг в друга
	local n = (s.spot or 1) - 1
	task.spawn(toHub, player, s, hub.spawn * CFrame.new((n % 4 - 1.5) * 3, 0, (n // 4) * 3))
	sendState(player, { entered = true })
	return true
end

-- Сколько списков друзей в памяти: для проверок
function Trials.friendLists()
	local n = 0
	for _ in pairs(lists) do
		n += 1
	end
	return n
end

-- Сколько арен занято: для проверок
function Trials.busyArenas()
	local n = 0
	for _, a in pairs(arenas) do
		n += a.busy and 1 or 0
	end
	return n
end

-- toCFrame: куда вернуть; без него — на свою базу, если игрок пришёл оттуда, иначе в лобби
function Trials.leave(player, toCFrame, silent)
	local s = sessions[player]
	if not s then
		return
	end
	if s.fight then
		holdLeaver(player, s, s.fight)
	end
	dropFighter(player, "left")
	sessions[player] = nil
	if s.spot then
		spotOwner[s.spot] = nil
		Hypogeum.dressSpot(hub.spots[s.spot], nil)
		for other, o in pairs(sessions) do -- кому места не хватило, получает освободившееся
			if not o.spot then
				spotOwner[s.spot], o.spot = other, s.spot
				refreshSpot(other)
				sendState(other)
				break
			end
		end
	end
	player:SetAttribute("InTrials", nil)
	removeStick(player.Character)
	if player.Parent then
		sendState(player, { left = true })
	end
	if silent or not player.Parent then
		return
	end
	if toCFrame then
		task.spawn(Heroes.teleport, player, toCFrame)
		return
	end
	-- Пришёл из замка, своего или чужого, — туда и возвращаем (модуль ветки «Своя база», если он есть)
	if player:GetAttribute("HomeBaseReturn") then
		local mod = Server and Server:FindFirstChild("HomeBase")
		if mod then
			local ok, HomeBase = pcall(require, mod)
			if ok and type(HomeBase) == "table" and type(HomeBase.back) == "function" then
				local entered = select(2, pcall(HomeBase.back, player))
				if entered ~= false then
					return
				end
			end
		end
	end
	local spawn = workspace:FindFirstChild("LobbySpawn")
	if spawn then
		task.spawn(Heroes.teleport, player, spawn.CFrame + Vector3.new(0, 4, 0))
	end
end

------------------------------------------------------------------
-- Удары по манекену и существам Арены
------------------------------------------------------------------
-- Тот же удар, что ловит Server.Heroes: он сам пропускает цели Арены (это не существа лагерей,
-- не солдаты и не герои), а мы пропускаем всё, кроме своих целей.
AttackEvent.OnServerEvent:Connect(function(player, kind, targets, flags)
	local s = sessions[player]
	if not s or kind ~= "light" then
		return
	end
	if typeof(targets) ~= "table" or #targets > 8 then
		return
	end
	flags = typeof(flags) == "table" and flags or {}
	local root, hum = aliveRoot(player)
	if not root then
		return
	end
	local st = s.attack
	local now = os.clock()
	if player:GetAttribute("Held") then
		return -- в лапах огра оружие не поднять
	end
	if now - st.lastAttack < H.light.time * (player:GetAttribute("AttackSpeed") or 1) * H.latencySlack then
		return
	end
	local combo = Combat.nextCombo(st.combo, now - st.lastAttack)
	st.combo = combo
	st.lastAttack = now

	local falling = flags.falling == true and hum.FloorMaterial == Enum.Material.Air and Heroes.fallingNow(player)
	local horizontal = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
	local sprint = flags.sprint == true and horizontal > hum.WalkSpeed * 0.6
	local trials = trialsOf(player)
	local base = Rules.weaponDamage(trials.weapon, trials.power2)
	if s.fight then
		base = s.fight.power -- вся группа бьёт с силой самого слабого
	end
	local damage, crit = Combat.damage(base, kind, combo, falling)
	local struck = 0 -- скольких существ уже задел этот взмах
	local knock = Combat.knockKind(kind, combo)
	local lookX, lookZ = Combat.facing(flags.look, root.CFrame.LookVector.X, root.CFrame.LookVector.Z)
	local look = Vector3.new(lookX, 0, lookZ)

	local ago = player:GetNetworkPing() + 0.1 -- удар шёл до сервера, а картинка до игрока; 0,1 — сглаживание чужого движения
	local seen = {}
	for _, target in ipairs(targets) do
		local own = typeof(target) == "Instance" and owners[target]
		if own and own.fight == s.fight and not seen[target] then
			seen[target] = true
			local troot = target.PrimaryPart
			if troot then
				local at = own.monster and Monsters.hitPoint(own.monster, root.Position, now, ago) or troot.Position
				local offset = Vector3.new(at.X - root.Position.X, 0, at.Z - root.Position.Z)
				local inReach = offset.Magnitude <= H.reach + H.reachSlack
				local ahead = offset.Magnitude < 2 or look:Dot(offset.Unit) > -0.2
				local level = math.abs(troot.Position.Y - root.Position.Y) <= (H.reachHeight or 8) + 2
				if inReach and ahead and level then
					if own.monster then
						local dir = offset.Magnitude > 1e-3 and offset.Unit or look
						local power = struck == 0 and damage or damage * Rules.SIDE_SHARE
						local dealt, shown = Monsters.damage(own.monster, power, dir, knock, sprint, player)
						if dealt > 0 then
							struck += 1
							credit(s.fight, player, dealt)
							local label = crit and "crit" or kind
							if shown and shown > math.ceil(power) then
								label = "crit" -- открытый голем или оглушённый кабан: удар сильнее обычного
							end
							broadcast(watchers(s.fight), target, troot.Position, shown or dealt, label, nil, player)
						end
					elseif own.decoy and struck == 0 then -- мишень считает удары, а не урон
						local left = own.decoy(player)
						if left then
							struck = 1
							broadcast(watchers(s.fight), target, troot.Position, 1, "light", nil, player)
							if left == 0 then
								broadcast(watchers(s.fight), target, troot.Position, 0, nil, target:GetAttribute("Down") or "Сбит!")
							end
						end
					elseif own.spot and struck == 0 then -- за взмах засчитывается один манекен
						struck = 1
						onDummyHit(player, s, own.spot, kind, combo, damage)
					end
				end
			end
		end
	end
end)

RequestEvent.OnServerEvent:Connect(function(player, action, size, friendsOnly)
	if action == "leave" then
		Trials.leave(player)
	elseif action == "state" then
		sendState(player)
	elseif action == "skip" then
		skipIntro(player)
	elseif action == "look" then -- вид оружия из оружейной; size — номер, проверяет Rules.setLook
		local s = sessions[player]
		if s and updateTrials(player, function(trials)
			return Rules.setLook(trials, size)
		end) then
			applyStick(player.Character, trialsOf(player))
			sendState(player)
		end
	elseif action == "pad" then
		padRequest(player, function(pad, now)
			return ArenaRules.set(pad, player, size, friendsOnly, isFriend, now)
		end)
	elseif action == "start" then
		padRequest(player, function(pad, now)
			return ArenaRules.start(pad, player, now)
		end)
	elseif action == "cancel" then
		padRequest(player, function(pad, now)
			return ArenaRules.cancel(pad, player, now)
		end)
	end
end)

------------------------------------------------------------------
-- Персонаж: оружие после возрождения, гибель в бою
------------------------------------------------------------------
local function onCharacter(player, character)
	local hum = character:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	local s = sessions[player]
	if s then
		-- Возродился после гибели в бою: снова к своему манекену, с оружием. Группа, если жива, бьётся дальше
		dropFighter(player, "dead") -- героя сменили без гибели: прежний тоже выбыл
		s.fight = nil
		task.defer(function()
			if sessions[player] == s and character.Parent then
				character:WaitForChild("HeroSword", 3)
				applyStick(character, trialsOf(player))
				toHub(player, s, spotStand(s))
			end
		end)
	end
	character.ChildAdded:Connect(function(child)
		if sessions[player] and (child.Name == "RightHand" or child.Name == "Right Arm" or child.Name == "HeroSword") then
			task.delay(0.1, function()
				if sessions[player] and character.Parent then
					applyStick(character, trialsOf(player))
				end
			end)
		end
	end)
	hum.Died:Connect(function()
		dropFighter(player, "dead")
	end)
end

local function onPlayer(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	-- Начался матч с этим игроком: Арена его отпускает, переносит игрока сервер боя
	player:GetAttributeChangedSignal("MatchSide"):Connect(function()
		if player:GetAttribute("MatchSide") and sessions[player] then
			Trials.leave(player, nil, true)
		end
	end)
	if Profiles then
		task.spawn(function()
			Profiles.waitFor(player, 30)
			if player.Parent then
				sendState(player)
			end
		end)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end
Players.PlayerRemoving:Connect(function(player)
	if sessions[player] then
		sessions[player].quit = true -- вышел из игры: арену за ним не держим
	end
	Trials.leave(player, nil, true)
	localData[player] = nil
	forgetFriends(player.UserId)
	introSeen[player] = nil
end)

------------------------------------------------------------------
-- Ход боя: таймер, мысли существ, победа. Раз в 0.1 с.
------------------------------------------------------------------
local api = {
	damageHero = function(victim, amount, source, fromPos, opts)
		local fight = sessions[victim] and sessions[victim].fight
		local hum = fight and victim.Character and victim.Character:FindFirstChildOfClass("Humanoid")
		if hum then -- босс выше героя уровнем бьёт больнее
			amount = math.floor(ArenaRules.blow(amount, trialsOf(victim).weapon, fight.level, hum.MaxHealth) + 0.5)
		end
		return Heroes.damageHero(victim, amount, source, fromPos, opts)
	end,
}

local acc = 0
local boardAcc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	boardAcc += dt
	if acc < 0.1 then
		return
	end
	acc = 0
	local now = os.clock()
	for fight in pairs(table.clone(fights)) do
		-- герой оказался вне арены (клиент вернул его на прежнее место): переносим ещё раз, бой его не бросает
		if not fight.over and #fight.monsters > 0 and now >= (fight.checkAt or 0) then
			fight.checkAt = now + 1
			for p in pairs(fight.inside) do
				local s = sessions[p]
				if s and s.place and not s.carrying and aliveRoot(p) and not arrived(p, fight) then
					s.carrying = true
					task.spawn(function()
						carry(p, fight, s.place)
						s.carrying = nil
					end)
				end
			end
		end
		if fight.introUntil and now >= fight.introUntil then
			beginFight(fight)
		end
		-- пока перенос не закончен, существ ещё нет; пока идёт показ, они стоят; после победы их уже нет
		if not fight.intro and not fight.over then
			local heroes = {}
			for _, p in ipairs(fight.members) do
				local root = fight.inside[p] and aliveRoot(p)
				if root then
					table.insert(heroes, { player = p, root = root })
				end
			end
			local list = watchers(fight)
			api.broadcast = function(model, position, label)
				broadcast(list, model, position, 0, label)
			end
			api.summon = function(boss, kind, position, hp) -- слуга босса: бьётся, пока жив сам босс
				local m = Monsters.spawn(kind, position, boss.floorY, boss.folder, boss.pack, 0, hp)
				m.home, m.center, m.leash = position, boss.center, boss.leash
				if fight.size > 1 then
					Monsters.scale(m, fight.scale)
				end
				owners[m.model] = { fight = fight, monster = m }
				table.insert(fight.monsters, m)
				return m
			end
			api.credit = function(player, dealt) -- урон не взмахом: отбитая бомба труппы
				if fight.fought[player] then
					credit(fight, player, dealt)
				else -- отбил и вышел: доли у него нет, но здоровье босса снято
					fight.total += dealt
				end
			end
			api.own = function(model, m, onHit) -- onHit(игрок): мишень, по которой можно бить кроме босса (наводчики города)
				owners[model] = { fight = fight, decoy = onHit }
				model.Destroying:Connect(function()
					owners[model] = nil
				end)
			end
			local alive = 0
			for _, m in ipairs(fight.monsters) do
				if Monsters.alive(m) then
					alive += 1
					Monsters.think(m, now, heroes, api)
				end
			end
			if fight.over then
				continue -- последний герой погиб от этого удара
			elseif alive == 0 then
				endFight(fight, true)
			elseif fight.enragedAt then
				if now >= fight.enragedAt + Rules.ENRAGE_DELAY then
					finishRage(fight)
				end
			elseif now >= fight.endsClock then
				startRage(fight, now)
			end
		end
	end
	if hub then
		stepPads(now)
	end
	-- Табличка и полоска прокачки обновляются не чаще раза в полсекунды, чтобы частые удары не спамили сеть
	if boardAcc >= 0.5 then
		boardAcc = 0
		ArenaHD.rearm() -- подробное оружие приехало: на стойках и прилавке оно сменяет простое
		for player, s in pairs(sessions) do
			local t = trialsOf(player)
			local look = Rules.weaponLook(t)
			local owned = string.format("%d %d %d %s %s", t.weapon, look, t.dummy, tostring(t.power2), tostring(ArenaWeapons.ready(look)))
			if s.owned and s.owned ~= owned then -- вырастил, сменил вид, купил манекен или приехала модель
				applyStick(player.Character, t)
				s.dirtyBoard, s.dirtyState = true, true
			end
			s.owned = owned
			if s.dirtyBoard then
				s.dirtyBoard = false
				refreshSpot(player)
			end
			if s.dirtyState then
				s.dirtyState = false
				sendState(player)
			end
		end
	end
end)

return Trials
