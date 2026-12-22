-- ModuleScript "Trials" -> ServerScriptService.Server
-- Коридор испытаний (этап В3, первая часть): вход из лобби, палка вместо меча, манекен силы удара,
-- залы-уровни с таймером и существами, награды в профиль. Числа и правила — Shared.TrialRules.
--
-- Для других скриптов:
--   Trials.enter(player)            — перенести игрока в его коридор (строится при входе)
--   Trials.leave(player, toCFrame?) — вернуть из коридора: в toCFrame, на свою базу (HomeBase), или в лобби
--   Trials.isInside(player)         — игрок сейчас в Коридоре
-- Пока игрок в Коридоре, у него атрибут InTrials = true.
--
-- Бой тот же, что в матче (клиент HeroCombat шлёт удары в HeroRemotes.Attack), но удары по манекену
-- и существам Коридора считает этот модуль, а не Heroes: урон берётся от силы палки, а не от меча.
-- Код лагерей и героя (Server.Heroes) не меняется.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Rules = require(Shared:WaitForChild("TrialRules"))
local Schema = require(Shared:WaitForChild("ProfileSchema"))
local Races = require(Shared:WaitForChild("Races"))
local HandGrip = require(Shared:WaitForChild("HandGrip"))
local Build = require(script.Build)
local Monsters = require(script.Monsters)

local Server = script.Parent
local Heroes = require(Server:WaitForChild("Heroes"))
local Profiles = require(Server:WaitForChild("Profiles")) -- сохранение прогресса (этап В1)

local H = Config.Hero
local Trials = {}

-- Где строятся коридоры: далеко за краем карты, чтобы карта не подгружалась и не отнимала кадры.
-- По полосе на игрока: три в ряд по X, дальше следующий ряд по Z.
local AREA = Vector3.new(0, 40, 1400)
local SLOT_X = 110
local SLOT_Z = 480

------------------------------------------------------------------
-- Remote-события
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "TrialRemotes"
remotes.Parent = ReplicatedStorage
local StateEvent = Instance.new("RemoteEvent") -- сервер -> клиент: состояние Коридора для интерфейса
StateEvent.Name = "State"
StateEvent.Parent = remotes
local RequestEvent = Instance.new("RemoteEvent") -- клиент -> сервер: "leave"
RequestEvent.Name = "Request"
RequestEvent.Parent = remotes

local heroRemotes = ReplicatedStorage:WaitForChild("HeroRemotes")
local AttackEvent = heroRemotes:WaitForChild("Attack")
local ActionEvent = heroRemotes:WaitForChild("Action")
local HitEvent = heroRemotes:WaitForChild("Hit")

local folder = Instance.new("Folder")
folder.Name = "TrialCorridors"
folder.Parent = workspace

------------------------------------------------------------------
-- Сессии
------------------------------------------------------------------
local sessions = {} -- [Player] = сессия
local usedSlots = {} -- [номер] = true
local owners = {} -- [Model] = { session, monster? } — по кому из Коридора можно бить

local function slotOrigin(slot)
	local col = (slot - 1) % 3 - 1 -- -1, 0, 1
	local row = math.floor((slot - 1) / 3)
	return AREA + Vector3.new(col * SLOT_X, 0, row * SLOT_Z)
end

local function freeSlot()
	local i = 1
	while usedSlots[i] do
		i += 1
	end
	usedSlots[i] = true
	return i
end

-- Данные Коридора из профиля. Если профиль не загружен, работаем с временной таблицей до выхода из игры.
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

-- Изменить данные Коридора: fn(trials, data) — мгновенно, без ожиданий
local function updateTrials(player, fn)
	if Profiles and Profiles.get(player) then
		return Profiles.update(player, function(data)
			return fn(data.trials, data)
		end)
	end
	local trials, data = trialsOf(player)
	return fn(trials, data)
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
	local level = trials.stickLevel or 1
	local payload = {
		inside = s ~= nil,
		stickLevel = level,
		stickXp = trials.stickXp or 0,
		stickNeed = Rules.stickNeed(level),
		stickDamage = Rules.stickDamage(level),
		reached = trials.reached or 1,
		marks = 0,
	}
	local _, data = trialsOf(player)
	if data and data.currencies then
		payload.marks = data.currencies.marks or 0
	end
	if s and s.run then
		payload.run = {
			level = s.run.level,
			name = Rules.Levels[s.run.level].name,
			endsAt = s.run.endsAt,
			tip = Rules.Levels[s.run.level].tip,
		}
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

-- Ворота, таблички и доска в коридоре игрока по его прогрессу
local function refreshCorridor(player)
	local s = sessions[player]
	if not s then
		return
	end
	local trials = trialsOf(player)
	local stick = trials.stickLevel or 1
	local need = Rules.stickNeed(stick)
	s.build.boardText.Text = string.format("Сила палки: %d\nУрон удара: %d\n%s\n\nБей манекен, чтобы палка росла",
		stick, Rules.stickDamage(stick), need and string.format("Опыт: %d / %d", trials.stickXp or 0, need) or "Палка на пределе")
	for i, def in ipairs(Rules.Levels) do
		local gate = s.build.gates[i]
		local plate = s.build.plates[i]
		local open = i <= (trials.reached or 1) and not s.run
		local target = open and gate.open or gate.closed
		if gate.door.CFrame ~= target then
			gate.door.CFrame = target
		end
		gate.door.CanCollide = not open
		local best = trials.best and trials.best[tostring(i)]
		local lines = string.format("%d. %s\nСила палки от %d · %d с", i, def.name, def.rec, def.time)
		if best then
			lines ..= "\nЛучшее: " .. formatTime(best)
		end
		local unlocked = i <= (trials.reached or 1)
		if not unlocked then
			lines ..= "\nЗакрыто: пройди уровень " .. (i - 1)
		end
		plate.info.Text = lines
		local diff = Rules.difficulty(stick, i)
		plate.info.TextColor3 = not unlocked and Color3.fromRGB(150, 150, 150)
			or diff == "ok" and Color3.fromRGB(170, 240, 150)
			or diff == "hard" and Color3.fromRGB(255, 220, 110)
			or Color3.fromRGB(255, 120, 100)
		plate.prompt.Enabled = unlocked and not s.run
	end
end

------------------------------------------------------------------
-- Палка вместо меча
------------------------------------------------------------------
local function stickPart(name, size, cf, color)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Wood
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	return p
end

-- Прячет меч героя и кладёт в руку палку. Повторный вызов безопасен (рука могла смениться).
local function applyStick(character)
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
	if not stick then
		stick = Instance.new("Model")
		stick.Name = "TrialStick"
		-- Ось палки — +Y, рукоять в нуле, как у меча
		local grip = stickPart("Grip", Vector3.new(0.35, 1.2, 0.35), CFrame.new(), Color3.fromRGB(80, 56, 36))
		grip.Parent = stick
		local shaft = stickPart("Shaft", Vector3.new(0.4, 3.6, 0.4), CFrame.new(0, 2.4, 0), Color3.fromRGB(140, 104, 64))
		shaft.Parent = stick
		local knot = stickPart("Knot", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, 4.1, 0), Color3.fromRGB(110, 80, 50))
		knot.Parent = stick
		for _, p in ipairs({ shaft, knot }) do
			local w = Instance.new("WeldConstraint")
			w.Part0 = grip
			w.Part1 = p
			w.Parent = p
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
-- Эффект попадания у одного игрока (Коридор видит только он). byPlayer = true: удар самого игрока,
-- у него тогда стоп-кадр, как в матче.
local function broadcast(player, target, position, amount, label, note, byPlayer)
	HitEvent:FireClient(player, {
		attacker = byPlayer and player or nil,
		target = target,
		position = position,
		amount = amount,
		label = label,
		note = note,
	})
end

local function clearRun(s)
	local run = s.run
	if not run then
		return
	end
	for _, m in ipairs(run.monsters) do
		owners[m.model] = nil
		Monsters.destroy(m)
	end
	s.run = nil
end

-- Конец боя: win — победа, иначе причина ("time" / "dead" / "left")
local function endRun(player, win, reason)
	local s = sessions[player]
	if not s or not s.run then
		return
	end
	local run = s.run
	local level = run.level
	local seconds = os.clock() - run.startedClock
	clearRun(s)
	if win then
		local raceId = raceOf(player)
		local result = updateTrials(player, function(trials, data)
			local unlocks = data and data.unlocks and data.unlocks.unitSkins
			local r = Rules.recordWin(trials, level, seconds, unlocks, raceId)
			if r and data and data.currencies then
				Schema.addCurrency(data, "marks", r.marks)
			end
			return r
		end)
		local def = Rules.Levels[level]
		local lines = { string.format("Победа! %s за %s", def.name, formatTime(seconds)) }
		if result then
			if result.record then
				table.insert(lines, "Новый рекорд")
			end
			table.insert(lines, string.format("+%d Знаков испытаний", result.marks))
			if result.skin then
				local race = Races.List[raceId]
				local unitName = race and race.units and race.units[def.skin.class] or def.skin.class
				table.insert(lines, string.format("Открыт облик: %s «%s»", unitName, result.skinName))
			end
			if result.opened then
				table.insert(lines, string.format("Открыт уровень %d: %s", result.opened, Rules.Levels[result.opened].name))
			end
			if result.stickUps and result.stickUps > 0 then
				table.insert(lines, "Палка стала сильнее")
			end
		end
		refreshCorridor(player)
		sendState(player, { result = { win = true, text = table.concat(lines, "\n") } })
	else
		local text = reason == "time" and "Время вышло. Покачай палку на манекене и попробуй снова"
			or reason == "dead" and "Герой пал. Возвращайся к манекену и попробуй снова"
			or "Бой прерван"
		refreshCorridor(player)
		sendState(player, { result = { win = false, text = text } })
		if reason == "time" then
			-- В зал силы, к манекену
			task.delay(1.5, function()
				local cur = sessions[player]
				if cur == s and not cur.run and aliveRoot(player) then
					Heroes.teleport(player, s.build.hallSpawn)
				end
			end)
		end
	end
end

local function startRun(player, level)
	local s = sessions[player]
	if not s or s.run then
		return
	end
	local trials = trialsOf(player)
	if not Rules.canStart(trials, level) then
		return
	end
	local root = aliveRoot(player)
	if not root then
		return
	end
	local def = Rules.Levels[level]
	local room = s.build.rooms[level]
	local run = {
		level = level,
		startedClock = os.clock(),
		endsClock = os.clock() + def.time,
		endsAt = workspace:GetServerTimeNow() + def.time,
		monsters = {},
	}
	s.run = run
	refreshCorridor(player) -- ворота закрываются
	Heroes.teleport(player, s.build.starts[level])
	for idx, entry in ipairs(def.pack) do
		local pos = room.center + Vector3.new(entry[2], 0, entry[3])
		local flank = (idx - 1) * math.rad(70) * (idx % 2 == 0 and 1 or -1)
		local m = Monsters.spawn(entry[1], pos, s.build.floorY, s.build.model, run.monsters, flank)
		m.home = pos
		owners[m.model] = { session = s, monster = m }
		table.insert(run.monsters, m)
	end
	-- Время считается с того момента, как существа появились
	run.startedClock = os.clock()
	run.endsClock = run.startedClock + def.time
	run.endsAt = workspace:GetServerTimeNow() + def.time
	sendState(player, { started = level })
end

------------------------------------------------------------------
-- Вход и выход
------------------------------------------------------------------
function Trials.isInside(player)
	return sessions[player] ~= nil
end

local function onDummyHit(player, s, kind, combo, damage)
	local xp = Rules.dummyXp(kind, combo)
	local ups = updateTrials(player, function(trials)
		return Rules.addStickXp(trials, xp)
	end) or 0
	-- Манекен качается от удара
	-- Манекен качается от удара вокруг основания
	local dummy = s.build.dummy
	local ground = s.build.dummyCf
	local pivot0 = s.build.dummyPivot
	local token = {}
	s.dummyToken = token
	task.spawn(function()
		local tilt = kind == "heavy" and 14 or 7
		for _, a in ipairs({ tilt, -tilt * 0.5, tilt * 0.2, 0 }) do
			if not dummy.Parent or s.dummyToken ~= token then
				return
			end
			dummy:PivotTo(ground * CFrame.Angles(math.rad(a), 0, 0) * ground:Inverse() * pivot0)
			task.wait(0.05)
		end
	end)
	local pos = s.build.dummyCf.Position + Vector3.new(0, 5, 0)
	broadcast(player, dummy, pos, damage, kind == "heavy" and "heavy" or "light", nil, true)
	if ups > 0 then
		broadcast(player, dummy, pos + Vector3.new(0, 2, 0), 0, nil, "Сила палки: " .. trialsOf(player).stickLevel .. "!")
	end
	s.dirtyBoard = true
	s.dirtyState = true
end

function Trials.enter(player)
	if sessions[player] or player:GetAttribute("MatchSide") or workspace:GetAttribute("MatchRoom") then
		return false
	end
	local root = aliveRoot(player)
	if not root then
		return false
	end
	local slot = freeSlot()
	local origin = slotOrigin(slot)
	local s = {
		player = player,
		slot = slot,
		build = Build.corridor(origin, folder),
		attack = { lastAttack = -math.huge, combo = 0, chargeStart = nil },
	}
	s.build.model.Name = "TrialCorridor_" .. player.UserId
	sessions[player] = s
	owners[s.build.dummy] = { session = s }
	player:SetAttribute("InTrials", true)

	s.build.exitPrompt.Triggered:Connect(function(who)
		if who == player then
			Trials.leave(player)
		end
	end)
	for i, plate in ipairs(s.build.plates) do
		plate.prompt.Triggered:Connect(function(who)
			if who == player then
				startRun(player, i)
			end
		end)
	end

	refreshCorridor(player)
	applyStick(player.Character)
	task.spawn(Heroes.teleport, player, s.build.hallSpawn)
	sendState(player, { entered = true })
	return true
end

-- toCFrame: куда вернуть; без него — на свою базу, если игрок пришёл оттуда, иначе в лобби
function Trials.leave(player, toCFrame, silent)
	local s = sessions[player]
	if not s then
		return
	end
	clearRun(s)
	sessions[player] = nil
	owners[s.build.dummy] = nil
	usedSlots[s.slot] = nil
	s.build.model:Destroy()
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
	-- Пришёл из своей базы — туда и возвращаем (модуль ветки «Своя база», если он есть)
	if player:GetAttribute("HomeBaseReturn") then
		local mod = Server and Server:FindFirstChild("HomeBase")
		if mod then
			local ok, HomeBase = pcall(require, mod)
			if ok and type(HomeBase) == "table" and type(HomeBase.enter) == "function" then
				local entered = select(2, pcall(HomeBase.enter, player))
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
-- Удары по манекену и существам Коридора
------------------------------------------------------------------
-- Тот же удар, что ловит Server.Heroes: он сам пропускает цели Коридора (это не существа лагерей,
-- не солдаты и не герои), а мы пропускаем всё, кроме своих целей.
AttackEvent.OnServerEvent:Connect(function(player, kind, targets, flags)
	local s = sessions[player]
	if not s or (kind ~= "light" and kind ~= "heavy") then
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
	local combo
	if kind == "light" then
		if now - st.lastAttack < H.light.time * (player:GetAttribute("AttackSpeed") or 1) * H.latencySlack then
			return
		end
		combo = Combat.nextCombo(st.combo, now - st.lastAttack)
		st.combo = combo
	else
		if not st.chargeStart or now - st.chargeStart < H.heavy.charge * H.latencySlack then
			st.chargeStart = nil
			return
		end
		st.chargeStart = nil
		combo = 0
		st.combo = 0
	end
	st.lastAttack = now

	local falling = flags.falling == true and hum.FloorMaterial == Enum.Material.Air
	local horizontal = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
	local sprint = flags.sprint == true and horizontal > hum.WalkSpeed * 0.6
	local stickLevel = trialsOf(player).stickLevel or 1
	local damage, crit = Combat.damage(Rules.stickDamage(stickLevel), kind, combo, falling)
	local knock = Combat.knockKind(kind, combo)
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	look = look.Magnitude > 1e-3 and look.Unit or Vector3.xAxis

	local seen = {}
	for _, target in ipairs(targets) do
		local own = typeof(target) == "Instance" and owners[target]
		if own and own.session == s and not seen[target] then
			seen[target] = true
			local troot = target.PrimaryPart
			if troot then
				local offset = Vector3.new(troot.Position.X - root.Position.X, 0, troot.Position.Z - root.Position.Z)
				local inReach = offset.Magnitude <= H.reach + H.reachSlack
				local ahead = offset.Magnitude < 2 or look:Dot(offset.Unit) > -0.2
				local level = math.abs(troot.Position.Y - root.Position.Y) <= (H.reachHeight or 8) + 2
				if inReach and ahead and level then
					if own.monster then
						local dir = offset.Magnitude > 1e-3 and offset.Unit or look
						local dealt, shown = Monsters.damage(own.monster, damage, dir, knock, sprint)
						if dealt > 0 then
							local label = crit and "crit" or kind
							if shown and shown > damage then
								label = "crit" -- открытый голем или оглушённый кабан: удар сильнее обычного
							end
							broadcast(player, target, troot.Position, shown or dealt, label, nil, true)
						end
					elseif target == s.build.dummy then
						onDummyHit(player, s, kind, combo, damage)
					end
				end
			end
		end
	end
end)

ActionEvent.OnServerEvent:Connect(function(player, action)
	local s = sessions[player]
	if s and action == "charge" then
		s.attack.chargeStart = os.clock()
	end
end)

RequestEvent.OnServerEvent:Connect(function(player, action)
	if action == "leave" then
		Trials.leave(player)
	elseif action == "state" then
		sendState(player)
	end
end)

------------------------------------------------------------------
-- Персонаж: палка после возрождения, гибель в бою
------------------------------------------------------------------
local function onCharacter(player, character)
	local hum = character:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	local s = sessions[player]
	if s then
		-- Возродился (после гибели в бою) — снова в зал силы, с палкой
		task.defer(function()
			if sessions[player] == s and character.Parent then
				character:WaitForChild("HeroSword", 3)
				applyStick(character)
				Heroes.teleport(player, s.build.hallSpawn)
			end
		end)
	end
	character.ChildAdded:Connect(function(child)
		if sessions[player] and (child.Name == "RightHand" or child.Name == "Right Arm" or child.Name == "HeroSword") then
			task.delay(0.1, function()
				if sessions[player] and character.Parent then
					applyStick(character)
				end
			end)
		end
	end)
	hum.Died:Connect(function()
		local cur = sessions[player]
		if cur and cur.run then
			endRun(player, false, "dead")
		end
	end)
end

local function onPlayer(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	-- Начался матч с этим игроком: Коридор закрывается, переносит игрока сервер боя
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
	Trials.leave(player, nil, true)
	localData[player] = nil
end)

------------------------------------------------------------------
-- Ход боя: таймер, мысли существ, победа. Раз в 0.1 с.
------------------------------------------------------------------
local api = {
	damageHero = function(victim, amount, source, fromPos, opts)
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
	for player, s in pairs(sessions) do
		local run = s.run
		if run then
			local root = aliveRoot(player)
			local hero = root and { player = player, root = root } or nil
			api.broadcast = function(model, position, label)
				broadcast(player, model, position, 0, label)
			end
			local alive = 0
			for _, m in ipairs(run.monsters) do
				if Monsters.alive(m) then
					alive += 1
					Monsters.think(m, now, hero, api)
				end
			end
			if alive == 0 then
				endRun(player, true)
			elseif now >= run.endsClock then
				endRun(player, false, "time")
			end
		end
		-- Доска и полоска силы обновляются не чаще раза в полсекунды, чтобы частые удары не спамили сеть
		if boardAcc >= 0.5 and sessions[player] == s then
			if s.dirtyBoard then
				s.dirtyBoard = false
				refreshCorridor(player)
			end
			if s.dirtyState then
				s.dirtyState = false
				sendState(player)
			end
		end
	end
	if boardAcc >= 0.5 then
		boardAcc = 0
	end
end)

return Trials
