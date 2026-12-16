-- ModuleScript "Heroes" -> ServerScriptService.Server
-- Герой игрока: меч, здоровье, удары и тычки, кувырок и блок, смерть и возрождение у алтаря.
-- Клиент (HeroCombat.client.lua) рисует взмах сразу и сам находит, по кому попал.
-- Сервер проверяет темп ударов, дистанцию и направление, считает урон и решает, кого куда отбросить.
-- Числа лежат в Config.Hero, правила — в Shared.HeroCombat.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Creeps = require(script.Creeps)

local H = Config.Hero
local Heroes = {}

------------------------------------------------------------------
-- Remote-события
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "HeroRemotes"
remotes.Parent = ReplicatedStorage

local function makeRemote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end

local AttackEvent = makeRemote("Attack") -- клиент -> сервер: kind, цели, { falling, sprint }
local ActionEvent = makeRemote("Action") -- клиент -> сервер: "charge" / "dodge" / "blockOn" / "blockOff"
local HitEvent = makeRemote("Hit") -- сервер -> все: попадание для эффектов
local KnockEvent = makeRemote("Knock") -- сервер -> жертва: { velocity, duration, stun }

------------------------------------------------------------------
-- Состояние героев
------------------------------------------------------------------
local state = {} -- [Player] = { ... }

local function stateOf(player)
	local st = state[player]
	if not st then
		st = {
			lastAttack = -math.huge,
			combo = 0,
			chargeStart = nil,
			blocking = false,
			invulnUntil = 0,
			lastDodge = -math.huge,
			stunUntil = 0,
			knockImmuneUntil = 0,
			hitBy = {}, -- [кто ударил] = время
		}
		state[player] = st
	end
	return st
end

local function aliveHumanoid(character)
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end

local function rootOf(model)
	return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitOr(v, fallback)
	if v.Magnitude < 1e-3 then
		return fallback
	end
	return v.Unit
end

------------------------------------------------------------------
-- Меч: собирается из деталей и крепится к правой руке
------------------------------------------------------------------
local function part(name, size, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	return p
end

local function giveSword(character)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand or character:FindFirstChild("HeroSword") then
		return
	end
	local sword = Instance.new("Model")
	sword.Name = "HeroSword"

	-- Ось меча — +Y: рукоять в нуле, клинок выше
	local grip = part("Grip", Vector3.new(0.3, 1.1, 0.3), Color3.fromRGB(92, 60, 36), Enum.Material.Wood)
	grip.CFrame = CFrame.new()
	grip.Parent = sword
	local guard = part("Guard", Vector3.new(1.3, 0.22, 0.35), Color3.fromRGB(150, 120, 60))
	guard.CFrame = CFrame.new(0, 0.62, 0)
	guard.Parent = sword
	local blade = part("Blade", Vector3.new(0.32, 3.4, 0.1), Color3.fromRGB(205, 210, 218))
	blade.CFrame = CFrame.new(0, 2.43, 0)
	blade.Parent = sword
	local pommel = part("Pommel", Vector3.new(0.4, 0.3, 0.4), Color3.fromRGB(150, 120, 60))
	pommel.CFrame = CFrame.new(0, -0.65, 0)
	pommel.Parent = sword
	for _, p in ipairs({ guard, blade, pommel }) do
		local w = Instance.new("WeldConstraint")
		w.Part0 = grip
		w.Part1 = p
		w.Parent = p
	end
	sword.PrimaryPart = grip

	-- Рукоять в кулаке, клинок смотрит вперёд, пока рука опущена
	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = grip
	weld.C0 = CFrame.new(0, -hand.Size.Y / 2 + 0.1, 0) * CFrame.Angles(math.rad(-90), 0, 0)
	weld.Parent = grip
	sword.Parent = character
end

------------------------------------------------------------------
-- Алтарь возрождения во дворе каждой базы
------------------------------------------------------------------
local altarFolder = Instance.new("Folder")
altarFolder.Name = "HeroAltars"
altarFolder.Parent = workspace

local function facingOf(side)
	return side == 1 and 1 or -1
end

-- Земля под точкой: луч сверху вниз мимо героев и самих алтарей
local function groundY(x, z)
	local params = RaycastParams.new()
	local skip = { altarFolder }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(skip, p.Character)
		end
	end
	params.FilterDescendantsInstances = skip
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -400, 0), params)
	if hit then
		return hit.Position.Y
	end
	return Geo.walkHeight(x, z)
end

local function altarPosition(side)
	local f = facingOf(side)
	local x = -f * (Config.Map.CitadelX - H.altarForward)
	return x, 0
end

local function buildAltar(side)
	local old = altarFolder:FindFirstChild("Altar" .. side)
	if old then
		old:Destroy()
	end
	local x, z = altarPosition(side)
	local y = groundY(x, z)
	local model = Instance.new("Model")
	model.Name = "Altar" .. side
	local stone = Color3.fromRGB(120, 118, 112)
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Anchored = true
	base.Size = Vector3.new(6, 1, 6)
	base.CFrame = CFrame.new(x, y + 0.5, z)
	base.Material = Enum.Material.Slate
	base.Color = stone
	base.Parent = model
	local pillar = Instance.new("Part")
	pillar.Name = "Pillar"
	pillar.Anchored = true
	pillar.Size = Vector3.new(2.2, 3, 2.2)
	pillar.CFrame = CFrame.new(x, y + 2.5, z)
	pillar.Material = Enum.Material.Slate
	pillar.Color = stone
	pillar.Parent = model
	local crystal = Instance.new("Part")
	crystal.Name = "Crystal"
	crystal.Anchored = true
	crystal.CanCollide = false
	crystal.Size = Vector3.new(1.2, 2, 1.2)
	crystal.CFrame = CFrame.new(x, y + 5.2, z) * CFrame.Angles(0, math.rad(45), 0)
	crystal.Material = Enum.Material.Neon
	crystal.Color = side == 1 and Color3.fromRGB(90, 150, 255) or Color3.fromRGB(255, 90, 80)
	crystal.Parent = model
	local light = Instance.new("PointLight")
	light.Color = crystal.Color
	light.Range = 14
	light.Brightness = 1.5
	light.Parent = crystal
	model.PrimaryPart = base
	model.Parent = altarFolder
	return model
end

-- Где появляется герой этой стороны: рядом с алтарём, лицом к воротам
local function altarSpawn(side)
	local x, z = altarPosition(side)
	local f = facingOf(side)
	local px, pz = x + f * 5, z
	local p = Vector3.new(px, groundY(px, pz) + 3.5, pz)
	return CFrame.lookAt(p, p + Vector3.new(f, 0, 0))
end

------------------------------------------------------------------
-- Урон по герою (от существ и от других героев)
------------------------------------------------------------------
local function broadcastHit(attacker, target, position, amount, label)
	HitEvent:FireAllClients({
		attacker = attacker,
		target = target,
		position = position,
		amount = amount,
		label = label, -- "light" / "heavy" / "crit" / "push" / "block" / "dodge"
	})
end

-- source: кто бьёт (Player или модель существа), fromPos: откуда пришёл удар
-- opts: { kind = "light"|"heavy", knock = "weak"|"medium"|"strong", sprint = bool, attackerPlayer = Player? }
function Heroes.damageHero(victim, amount, source, fromPos, opts)
	opts = opts or {}
	local character = victim.Character
	local hum = aliveHumanoid(character)
	local root = character and rootOf(character)
	if not hum or not root then
		return "none"
	end
	local st = stateOf(victim)
	local now = os.clock()
	if st.invulnUntil > now then
		broadcastHit(opts.attackerPlayer, character, root.Position, 0, "dodge")
		return "dodged"
	end
	if not Combat.canHitAgain(st.hitBy[source], now) then
		return "immune"
	end
	st.hitBy[source] = now

	local look = root.CFrame.LookVector
	local toAttacker = fromPos - root.Position
	local frontal = Combat.inFront(look.X, look.Z, toAttacker.X, toAttacker.Z)
	local damage, held, stun = Combat.applyBlock(amount, opts.kind or "light", st.blocking, frontal)
	if stun > 0 then
		st.blocking = false
		st.stunUntil = now + stun
	end
	if damage > 0 then
		hum:TakeDamage(damage)
	end

	local label = held and "block" or (amount > 0 and (opts.label or opts.kind or "light") or "push")
	broadcastHit(opts.attackerPlayer, character, root.Position, damage, label)

	if now >= st.knockImmuneUntil then
		local side, up = Combat.knockSpeed(opts.knock or "weak", opts.sprint, 0, held)
		local dir = unitOr(flat(root.Position - fromPos), flat(-look).Magnitude > 0 and flat(-look).Unit or Vector3.xAxis)
		KnockEvent:FireClient(victim, {
			velocity = dir * side + Vector3.new(0, up, 0),
			duration = H.knock.duration,
			stun = stun,
		})
		if opts.knock == "strong" then
			st.knockImmuneUntil = now + H.knock.immunity
		end
	end
	return held and "blocked" or "hit"
end

------------------------------------------------------------------
-- Удары героя
------------------------------------------------------------------
local function sameTeam(a, b)
	local sa, sb = a:GetAttribute("MatchSide"), b:GetAttribute("MatchSide")
	return sa ~= nil and sa == sb
end

AttackEvent.OnServerEvent:Connect(function(player, kind, targets, flags)
	if kind ~= "light" and kind ~= "heavy" then
		return
	end
	if typeof(targets) ~= "table" or #targets > 8 then
		return
	end
	flags = typeof(flags) == "table" and flags or {}
	local character = player.Character
	local hum = aliveHumanoid(character)
	local root = character and rootOf(character)
	if not hum or not root then
		return
	end
	local st = stateOf(player)
	local now = os.clock()
	if st.stunUntil > now then
		return
	end

	-- Темп: обычный удар не чаще длины взмаха, сильный только после зарядки
	local combo
	if kind == "light" then
		if now - st.lastAttack < H.light.time * H.latencySlack then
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
	st.blocking = false

	local falling = flags.falling == true and hum.FloorMaterial == Enum.Material.Air
	local horizontalSpeed = flat(root.AssemblyLinearVelocity).Magnitude
	local sprint = flags.sprint == true and horizontalSpeed > hum.WalkSpeed * 0.6
	local damage, crit = Combat.damage(H.swordDamage, kind, combo, falling)
	local knock = Combat.knockKind(kind, combo)
	local look = flat(root.CFrame.LookVector)
	look = unitOr(look, Vector3.xAxis)

	local seen = {}
	for _, target in ipairs(targets) do
		if typeof(target) == "Instance" and target:IsA("Model") and target ~= character
			and not seen[target] and target:IsDescendantOf(workspace) then
			seen[target] = true
			local troot = rootOf(target)
			if troot then
				local offset = flat(troot.Position - root.Position)
				local inReach = offset.Magnitude <= H.reach + H.reachSlack
				local ahead = offset.Magnitude < 2 or look:Dot(offset.Unit) > -0.2
				if inReach and ahead then
					local dir = unitOr(offset, look)
					if Creeps.isCreep(target) then
						local dealt = Creeps.damage(target, damage, player, dir, knock, sprint)
						if dealt then
							broadcastHit(player, target, troot.Position, damage, crit and "crit" or kind)
						end
					else
						local victim = Players:GetPlayerFromCharacter(target)
						if victim and not sameTeam(player, victim) then
							Heroes.damageHero(victim, H.pvpDamage and damage or 0, player, root.Position, {
								kind = kind,
								knock = knock,
								sprint = sprint,
								attackerPlayer = player,
								label = crit and "crit" or kind,
							})
						end
					end
				end
			end
		end
	end
end)

ActionEvent.OnServerEvent:Connect(function(player, action)
	local st = stateOf(player)
	local now = os.clock()
	if action == "charge" then
		st.chargeStart = now
		st.blocking = false
	elseif action == "dodge" then
		if now - st.lastDodge >= H.dodge.cooldown * H.latencySlack and st.stunUntil <= now then
			st.lastDodge = now
			st.invulnUntil = now + H.dodge.invuln
			st.blocking = false
			st.chargeStart = nil
		end
	elseif action == "blockOn" then
		if st.stunUntil <= now then
			st.blocking = true
			st.chargeStart = nil
		end
	elseif action == "blockOff" then
		st.blocking = false
	end
end)

------------------------------------------------------------------
-- Появление, смерть и возрождение
------------------------------------------------------------------
Players.RespawnTime = 60 -- запасной вариант; обычно возрождает этот модуль сам, раньше
local pendingRespawn = {} -- [Player] = true, пока герой мёртв и ждёт возрождения

local function currentTurn()
	return workspace:GetAttribute("BattleTurn")
end

local function respawn(player)
	if pendingRespawn[player] and player.Parent then
		pendingRespawn[player] = nil
		player:LoadCharacter()
	end
end

local function onCharacter(player, character)
	local hum = character:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	hum.MaxHealth = H.hp
	hum.Health = H.hp
	giveSword(character)
	state[player] = nil -- новая жизнь, чистое состояние

	local side = player:GetAttribute("MatchSide")
	if side and currentTurn() then
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if root then
			task.defer(function()
				if character.Parent then
					character:PivotTo(altarSpawn(side))
				end
			end)
		end
	end

	hum.Died:Connect(function()
		pendingRespawn[player] = true
		local delay = Combat.respawnDelay(player:GetAttribute("MatchSide") and currentTurn() or nil)
		task.delay(delay, respawn, player)
	end)
end

local function onPlayer(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end
Players.PlayerRemoving:Connect(function(player)
	state[player] = nil
	pendingRespawn[player] = nil
end)

-- Новый ход: алтари на месте (замки могли перестроиться), а кто мёртв, возрождается сразу,
-- если ход наступил раньше конца отсчёта
workspace:GetAttributeChangedSignal("BattleTurn"):Connect(function()
	if not currentTurn() then
		return
	end
	buildAltar(1)
	buildAltar(2)
	Creeps.spawnTrainingCamps()
	for player in pairs(pendingRespawn) do
		if player:GetAttribute("MatchSide") then
			task.spawn(respawn, player)
		end
	end
end)

Creeps.init({
	damageHero = Heroes.damageHero,
	broadcastHit = broadcastHit,
})

return Heroes
