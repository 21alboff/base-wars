-- ModuleScript "LaneDefense" -> ServerScriptService.Server
-- Защита линий в «Главнокомандующем»: пушка у внешних башен и укрепление башни.
-- Числа в Config.LaneDefense. Урон считает BattleSim (Sim.cannonShot, Sim.fortify), здесь модели,
-- кнопки (ProximityPrompt) и кто сидит за пушкой.
--
-- Пушка: стоит за внешней парой башен каждой линии. Герой подходит и жмёт E — садится за пушку,
-- она сама бьёт по самой плотной группе врагов раз в 2,5 с. Ещё раз E — встать. Пала внешняя пара — пушка молчит.
-- Укрепить: удерживать E у своей башни 2 с — башня 12 с получает на 40% меньше урона, потом 45 с перезарядки.
-- Кнопки чужой стороны клиент прячет сам (LaneDefenseUI), сервер всё равно проверяет сторону.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Debris = game:GetService("Debris")

local LaneDefense = {}

local deps = nil -- { Config, Sim, Geo, fx(table), notify(player, text), match() }
local cannons = {} -- { side, lane, model, seat, prompt, towers, gunner, nextShot, barrel }
local fortReady = {} -- [башня] = когда снова можно укрепить (os.clock)
local connected = false

local function LD()
	return deps.Config.LaneDefense
end

local function fwd(side)
	return side == 1 and 1 or -1
end

local function part(parent, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

-- Пушка: лафет, два колеса, ствол смотрит к врагу
local function buildCannon(side, lane, x, z, parent)
	local y = deps.Geo.walkHeight(x, z)
	local f = fwd(side)
	local base = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(x + f, y, z))
	local model = Instance.new("Model")
	model.Name = "Cannon" .. side .. "_" .. lane
	local wood = Color3.fromRGB(105, 72, 45)
	local iron = Color3.fromRGB(55, 55, 60)
	local carriage = part(model, "Carriage", Vector3.new(2.6, 1.2, 4), base * CFrame.new(0, 1.4, 0), wood, Enum.Material.Wood)
	carriage.CanCollide = true
	for _, sx in ipairs({ -1.6, 1.6 }) do
		part(model, "Wheel", Vector3.new(0.5, 2.6, 2.6), base * CFrame.new(sx, 1.3, 0.4), wood, Enum.Material.Wood, Enum.PartType.Cylinder)
	end
	local barrel = part(model, "Barrel", Vector3.new(4.4, 1.2, 1.2),
		base * CFrame.new(0, 2.4, -1) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(12)),
		iron, Enum.Material.Metal, Enum.PartType.Cylinder)
	model.PrimaryPart = carriage
	model:SetAttribute("Side", side)
	model.Parent = parent
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Cannon"
	prompt.ActionText = "Сесть за пушку"
	prompt.ObjectText = "Пушка"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Side", side)
	prompt:SetAttribute("Lane", lane)
	prompt.Parent = carriage
	-- место стрелка: позади лафета
	local seat = base * CFrame.new(0, 3, 3.2)
	return model, prompt, seat, barrel
end

local function outerAlive(c)
	for _, t in ipairs(c.towers) do
		if t.hp > 0 then
			return true
		end
	end
	return false
end

-- За пушкой бот (таблица с bot = true) или настоящий Player. У экземпляра Player нет поля bot:
-- чтение p.bot бросает ошибку и обрывает матч (живой тест в Studio), поэтому только через эту проверку.
local function isBot(p)
	return typeof(p) == "table" and p.bot == true
end

local function release(c)
	local p = c.gunner
	c.gunner = nil
	if c.prompt then
		c.prompt.ActionText = "Сесть за пушку"
	end
	if p and isBot(p) then
		if p.onStand then
			p.onStand()
		end
	elseif p then
		p:SetAttribute("Gunner", nil)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root then
			root.Anchored = false
		end
	end
end

local function cannonOf(player)
	for _, c in ipairs(cannons) do
		if c.gunner == player then
			return c
		end
	end
	return nil
end

local function onPrompt(prompt, player)
	local m = deps.match()
	if not m or m.phase == "ended" or not prompt:GetAttribute("Side") then
		return
	end
	local side = player:GetAttribute("MatchSide")
	if side ~= prompt:GetAttribute("Side") then
		return
	end
	if player:GetAttribute("Teleporting") then
		return -- героя как раз переносят (к алтарю в начале хода): садиться нельзя
	end
	if prompt.Name == "Cannon" then
		for _, c in ipairs(cannons) do
			if c.prompt == prompt then
				if c.gunner == player then
					release(c)
				elseif c.gunner and isBot(c.gunner) then
					deps.notify(player, "За пушкой уже сидит герой бота")
				elseif c.gunner == nil then
					if not outerAlive(c) then
						deps.notify(player, "Башни этой линии пали: пушка молчит")
						return
					end
					local old = cannonOf(player)
					if old then
						release(old)
					end
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if root and hum and hum.Health > 0 then
						c.gunner = player
						c.nextShot = os.clock() + 0.5
						c.prompt.ActionText = "Встать"
						player:SetAttribute("Gunner", c.lane)
						player.Character:PivotTo(c.seat)
						root.Anchored = true
					end
				end
				return
			end
		end
	elseif prompt.Name == "Fortify" then
		local tower = prompt:GetAttribute("TowerId") and m.towerById and m.towerById[prompt:GetAttribute("TowerId")]
		if not tower or tower.hp <= 0 then
			return
		end
		local now = os.clock()
		if now < (fortReady[tower] or 0) then
			deps.notify(player, string.format("Башню можно укрепить через %d с", math.ceil(fortReady[tower] - now)))
			return
		end
		local F = LD().fortify
		deps.Sim.fortify(m, tower, F.duration)
		fortReady[tower] = now + F.cooldown
		prompt.Enabled = false
		task.delay(F.cooldown, function()
			if prompt.Parent then
				prompt.Enabled = true
			end
		end)
		if tower.model then
			local h = Instance.new("Highlight")
			h.Name = "Fortified"
			h.FillColor = Color3.fromRGB(120, 180, 255)
			h.FillTransparency = 0.7
			h.OutlineColor = Color3.fromRGB(170, 210, 255)
			h.Parent = tower.model
			Debris:AddItem(h, F.duration)
		end
		deps.notify(player, string.format("Башня укреплена на %d с", F.duration))
	end
end

-- Новый матч: пушки за внешними башнями и кнопка «Укрепить» на каждой башне
function LaneDefense.setup(m, parent, d)
	deps = d
	for _, c in ipairs(cannons) do
		release(c)
	end
	cannons = {}
	fortReady = {}
	m.towerById = {}
	if not connected then
		connected = true
		ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
			if deps then
				onPrompt(prompt, player)
			end
		end)
		Players.PlayerRemoving:Connect(function(player)
			local c = cannonOf(player)
			if c then
				release(c)
			end
		end)
	end
	local Map = deps.Config.Map
	for side = 1, 2 do
		local f = fwd(side)
		for lane = 1, 3 do
			local list = m.towers[side][lane]
			local outer = { list[1], list[2] }
			local x = -f * Map.OuterTowerX - f * 9 -- то же место считает стрелка обучения (Shared.Tutorial.place)
			local z = deps.Sim.laneZ(lane, x)
			local model, prompt, seat, barrel = buildCannon(side, lane, x, z, parent)
			table.insert(cannons, { side = side, lane = lane, model = model, prompt = prompt, seat = seat, barrel = barrel,
				towers = outer, nextShot = 0 })
			for i, t in ipairs(list) do
				local id = side * 100 + lane * 10 + i
				m.towerById[id] = t
				if t.part then
					local p = Instance.new("ProximityPrompt")
					p.Name = "Fortify"
					p.ActionText = "Укрепить башню"
					p.ObjectText = "Башня"
					p.HoldDuration = LD().fortify.hold
					p.MaxActivationDistance = 14
					p.RequiresLineOfSight = false
					p:SetAttribute("Side", side)
					p:SetAttribute("TowerId", id)
					p.Parent = t.part
				end
			end
		end
	end
end

-- Шаг матча: пушки с героем стреляют
function LaneDefense.tick(m)
	local C = LD().cannon
	local now = os.clock()
	for _, c in ipairs(cannons) do
		local p = c.gunner
		if p then
			local gone
			if isBot(p) then
				gone = not p.alive()
			else
				local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				gone = not root or not hum or hum.Health <= 0 or not p.Parent or p:GetAttribute("MatchSide") ~= c.side
					-- героя унесло от пушки (перенос к алтарю в начале хода): встаёт, иначе так и стоит на якоре
					or (root.Position - c.seat.Position).Magnitude > 6
			end
			if gone or not outerAlive(c) or m.phase == "ended" then
				release(c)
			elseif now >= c.nextShot then
				local x, z = c.seat.Position.X, c.seat.Position.Z
				local target = deps.Sim.cannonTarget(m, c.side, x, z, C.range, C.radius)
				if target then
					c.nextShot = now + C.every
					local damage = C.base + C.perTurn * ((m.turn or 1) - 1)
					local hit = deps.Sim.cannonShot(m, c.side, target.x, target.z, C.radius, damage)
					local to = target.part and target.part.Position
						or Vector3.new(target.x, deps.Geo.walkHeight(target.x, target.z), target.z)
					deps.fx({ k = "shot", from = c.barrel.Position, to = to, heavy = true })
					deps.fx({ k = "stand", pos = to, radius = C.radius })
					if hit > 0 and not isBot(p) then
						p:SetAttribute("CannonHits", (p:GetAttribute("CannonHits") or 0) + hit)
					end
				end
			end
		end
	end
end

-- Игрок встаёт из-за пушки сам (кнопка «Встать», прыжок) или его переносят: якорь снимается всегда,
-- даже если пушка уже убрана — так герой никогда не остаётся неподвижным.
function LaneDefense.leave(player)
	local c = cannonOf(player)
	if c then
		release(c)
	end
	if player:GetAttribute("Gunner") ~= nil then
		player:SetAttribute("Gunner", nil)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			root.Anchored = false
		end
	end
end

------------------------------------------------------------------
-- Бот-соперник (Server/BotHero): садится за пушку и укрепляет башни без кнопок
------------------------------------------------------------------
local function cannonAt(side, lane)
	for _, c in ipairs(cannons) do
		if c.side == side and c.lane == lane then
			return c
		end
	end
	return nil
end

-- Место стрелка у пушки линии (CFrame) или nil
function LaneDefense.seat(side, lane)
	local c = cannonAt(side, lane)
	return c and c.seat or nil
end

-- gunner = { bot = true, alive = function() -> bool, onStand = function() }
function LaneDefense.botSit(side, lane, gunner)
	LaneDefense.botStand(side, gunner)
	local c = cannonAt(side, lane)
	if not c or c.gunner or not outerAlive(c) then
		return false
	end
	c.gunner = gunner
	c.nextShot = os.clock() + 0.5
	if c.prompt then
		c.prompt.ActionText = "Занято"
	end
	return true
end

function LaneDefense.botStand(side, gunner)
	for _, c in ipairs(cannons) do
		if c.side == side and c.gunner and c.gunner == gunner then
			local onStand = gunner.onStand
			gunner.onStand = nil -- бот сам встал: не зовём его обратно
			release(c)
			gunner.onStand = onStand
		end
	end
end

-- Внешняя пара башен линии: самая побитая живая башня
local function weakestOuter(m, side, lane)
	local best = nil
	for i, t in ipairs((m.towers and m.towers[side] and m.towers[side][lane]) or {}) do
		if i <= 2 and t.hp > 0 and (not best or t.hp / t.maxHp < best.hp / best.maxHp) then
			best = t
		end
	end
	return best
end

function LaneDefense.fortifyReady(m, side, lane)
	local t = weakestOuter(m, side, lane)
	return t ~= nil and os.clock() >= (fortReady[t] or 0)
end

function LaneDefense.botFortify(m, side, lane)
	local t = weakestOuter(m, side, lane)
	local now = os.clock()
	if not t or now < (fortReady[t] or 0) then
		return false
	end
	local F = LD().fortify
	deps.Sim.fortify(m, t, F.duration)
	fortReady[t] = now + F.cooldown
	if t.model then
		local h = Instance.new("Highlight")
		h.Name = "Fortified"
		h.FillColor = Color3.fromRGB(255, 140, 120)
		h.FillTransparency = 0.7
		h.OutlineColor = Color3.fromRGB(255, 190, 170)
		h.Parent = t.model
		Debris:AddItem(h, F.duration)
	end
	return true
end

-- Конец матча: все встают из-за пушек
function LaneDefense.clear()
	for _, c in ipairs(cannons) do
		release(c)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		LaneDefense.leave(p)
	end
	cannons = {}
	fortReady = {}
end

return LaneDefense
