-- ModuleScript "LaneDefense" -> ServerScriptService.Server
-- Защита линий в «Главнокомандующем»: пушка у внешних башен и укрепление башни.
-- Числа в Config.LaneDefense. Урон считает BattleSim (Sim.cannonShot, Sim.fortify), здесь модели,
-- кнопки (ProximityPrompt) и кто сидит за пушкой.
--
-- Пушка: часть башни — стоит на балконе со стороны врага у каждой из двух внешних башен линии (так попросил ilias).
-- Герой подходит к двери башни и жмёт E — поднимается к пушке, она сама бьёт по самой плотной группе врагов
-- раз в 2,5 с. Ещё раз E (или «Встать», прыжок) — спускается к двери. Пала башня — её пушка падает вместе с ней.
-- Укрепить: удерживать E у своей башни 2 с — башня 12 с получает на 40% меньше урона, потом 45 с перезарядки.
-- Кнопки чужой стороны клиент прячет сам (LaneDefenseUI), сервер всё равно проверяет сторону.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Debris = game:GetService("Debris")
local Ground = require(script.Parent:WaitForChild("Ground")) -- настоящая высота земли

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

-- Балкон со стороны врага ниже крыши: пушку и героя за ней видно со всех сторон.
-- На арене башни — одна HD-сетка с конической крышей (живой тест в Studio: пушка на площадке оказывалась внутри шатра),
-- поэтому меряем саму модель лучами: где стена на высоте балкона и не нависает ли крыша над ним.
local function towerQuery(t, from, dir)
	if not t.model then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { t.model }
	-- HD-оболочка башни делается с CanQuery = false (HDModels.cloneClean): на время луча включаем и сразу возвращаем
	local off = {}
	for _, d in ipairs(t.model:GetDescendants()) do
		if d:IsA("BasePart") and not d.CanQuery then
			d.CanQuery = true
			table.insert(off, d)
		end
	end
	local hit = workspace:Raycast(from, dir, params)
	for _, d in ipairs(off) do
		d.CanQuery = false
	end
	return hit
end

local function balconyPlace(t, f, ground)
	-- высота башни по её модели (нет модели — как у старой башни из деталей)
	local height = 26
	if t.model then
		local ok, cf, size = pcall(function()
			return t.model:GetBoundingBox()
		end)
		if ok and cf and size then
			height = math.max(12, cf.Position.Y + size.Y / 2 - ground)
		end
	end
	local y = ground + math.clamp(height * 0.42, 9, 15)
	-- стена на этой высоте: луч снаружи со стороны врага к центру башни
	local wall = 5
	local hit = towerQuery(t, Vector3.new(t.x + f * 16, y + 1, t.z), Vector3.new(-f * 16, 0, 0))
	if hit then
		wall = math.clamp(math.abs(hit.Position.X - t.x), 2, 8)
	end
	local bx = t.x + f * (wall + 3) -- середина балкона: 3 шипа от стены
	-- крыша или карниз над балконом: опускаем балкон, чтобы над головой стрелка было 7 шипов
	local roof = towerQuery(t, Vector3.new(bx, ground + height + 5, t.z), Vector3.new(0, -(height + 5), 0))
	if roof and roof.Position.Y > y + 0.5 and roof.Position.Y < y + 7 then
		y = math.max(ground + 7, roof.Position.Y - 7)
	end
	return bx, y, wall
end

-- Пушка на балконе башни t: каменный балкон с перилами, лафет, два колеса, ствол к врагу.
-- Кнопка — у двери башни (со стороны своей базы).
local function buildCannon(t, side, lane, slot, parent)
	local f = fwd(side)
	local ground = deps.Geo.heightAt and deps.Geo.heightAt(t.x, t.z) or deps.Geo.walkHeight(t.x, t.z)
	local bx, y, wall = balconyPlace(t, f, ground)
	local pz = t.z
	local base = CFrame.lookAt(Vector3.new(bx, y, pz), Vector3.new(bx + f, y, pz))
	local model = Instance.new("Model")
	model.Name = "Cannon" .. side .. "_" .. lane .. "_" .. slot
	local wood = Color3.fromRGB(105, 72, 45)
	local iron = Color3.fromRGB(55, 55, 60)
	local stone = Color3.fromRGB(128, 124, 118)
	-- балкон: плита от стены наружу, подкосы под ней и перила спереди и по бокам
	-- в координатах base: стена на z = 3, передний край на z = -3.4
	local depth = 6.4
	local slab = part(model, "Balcony", Vector3.new(6, 0.8, depth), base * CFrame.new(0, -0.4, -0.2), stone, Enum.Material.Slate)
	slab.CanCollide = true
	for _, sx in ipairs({ -2.2, 2.2 }) do
		part(model, "Brace", Vector3.new(0.6, 0.6, 4.2), base * CFrame.new(sx, -2.1, 1.4) * CFrame.Angles(math.rad(40), 0, 0),
			stone, Enum.Material.Slate)
		part(model, "Rail", Vector3.new(0.4, 1.1, depth), base * CFrame.new(sx * 1.3, 0.55, -0.2), wood, Enum.Material.Wood)
	end
	part(model, "RailFront", Vector3.new(6, 1.1, 0.4), base * CFrame.new(0, 0.55, -3.2), wood, Enum.Material.Wood)
	local gun = base * CFrame.new(0, 0, -1) -- лафет ближе к перилам, стрелку остаётся место у стены
	local carriage = part(model, "Carriage", Vector3.new(2.2, 1, 3.2), gun * CFrame.new(0, 1.2, 0), wood, Enum.Material.Wood)
	for _, sx in ipairs({ -1.35, 1.35 }) do
		part(model, "Wheel", Vector3.new(0.45, 2.2, 2.2), gun * CFrame.new(sx, 1.1, 0.3), wood, Enum.Material.Wood, Enum.PartType.Cylinder)
	end
	local barrel = part(model, "Barrel", Vector3.new(4, 1.1, 1.1),
		gun * CFrame.new(0, 2.1, -1.2) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(-8)),
		iron, Enum.Material.Metal, Enum.PartType.Cylinder)
	model.PrimaryPart = carriage
	model:SetAttribute("Side", side)
	model.Parent = t.model or parent -- часть башни: пала башня — пушка падает с ней
	-- кнопка у двери: невидимая метка на земле за башней
	local door = CFrame.lookAt(Vector3.new(t.x - f * 7, ground + 3, t.z), Vector3.new(t.x, ground + 3, t.z))
	local anchor = part(model, "Door", Vector3.new(1, 1, 1), door, wood)
	anchor.Transparency = 1
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Cannon"
	prompt.ActionText = "Подняться к пушке"
	prompt.ObjectText = "Пушка башни"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Side", side)
	prompt:SetAttribute("Lane", lane)
	prompt.Parent = anchor
	-- место стрелка: позади лафета, спиной к стене башни; выход — у двери
	local seat = base * CFrame.new(0, 3, 1.7)
	return model, prompt, seat, barrel, door
end

-- Жива ли башня, на которой стоит пушка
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

-- Пока герой за пушкой, меч прячем: иначе клинок проходит сквозь ствол (живой тест в Studio)
local function hideSword(player, hidden)
	local sword = player.Character and player.Character:FindFirstChild("HeroSword")
	if not sword then
		return
	end
	for _, d in ipairs(sword:GetDescendants()) do
		if d:IsA("BasePart") then
			if hidden then
				if d:GetAttribute("ShownTransparency") == nil then
					d:SetAttribute("ShownTransparency", d.Transparency)
				end
				d.Transparency = 1
			elseif d:GetAttribute("ShownTransparency") ~= nil then
				d.Transparency = d:GetAttribute("ShownTransparency")
				d:SetAttribute("ShownTransparency", nil)
			end
		end
	end
end

local function release(c)
	local p = c.gunner
	c.gunner = nil
	if c.prompt then
		c.prompt:SetAttribute("GunnerId", nil) -- сначала номер: иначе клиент стрелка вернёт «Спуститься» (отчёт dot 238)
		c.prompt.ActionText = "Сесть за пушку"
	end
	if p and isBot(p) then
		if p.onStand then
			p.onStand()
		end
	elseif p then
		p:SetAttribute("Gunner", nil)
		hideSword(p, false)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root then
			root.Anchored = false
			-- спускаем с башни к двери (если героя переносят к алтарю, перенос сразу поставит его туда)
			if c.door and (root.Position - (c.sitPos or c.seat.Position)).Magnitude <= 8 then
				p.Character:PivotTo(c.door)
			end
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

-- Сервер сам проверяет, что живой герой стоит у кнопки: подделанный клиент может нажать
-- ProximityPrompt издалека (отчёт тестера 28). Допуск +4 стада на задержку сети.
local function nearPrompt(prompt, player)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then
		return false
	end
	local holder = prompt.Parent
	local pos = holder and (holder:IsA("Attachment") and holder.WorldPosition or holder:IsA("BasePart") and holder.Position)
	return pos ~= nil and (root.Position - pos).Magnitude <= prompt.MaxActivationDistance + 4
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
					release(c) -- встать можно всегда
				elseif not nearPrompt(prompt, player) then
					return
				elseif c.gunner and isBot(c.gunner) then
					deps.notify(player, "За пушкой уже сидит герой бота")
				elseif c.gunner then
					deps.notify(player, "За пушкой уже сидит напарник")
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
						c.prompt.ActionText = "Занято"
						c.prompt:SetAttribute("GunnerId", player.UserId) -- самому стрелку клиент пишет «Спуститься» (LaneDefenseUI)
						player:SetAttribute("Gunner", c.lane)
						player.Character:PivotTo(c.seat)
						root.Anchored = true
						hideSword(player, true)
						c.sitPos = root.Position -- где герой сидит (для проверки «унесло от пушки» и спуска)
					end
				end
				return
			end
		end
	elseif prompt.Name == "Fortify" then
		if not nearPrompt(prompt, player) then
			return
		end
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
		player:SetAttribute("Fortified", (player:GetAttribute("Fortified") or 0) + 1) -- личный ответ для урока (TutorialUI)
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
		for lane = 1, 3 do
			local list = m.towers[side][lane]
			-- по пушке на каждой башне внешней пары
			for slot = 1, 2 do
				local t = list[slot]
				if t then
					local model, prompt, seat, barrel, door = buildCannon(t, side, lane, slot, parent)
					table.insert(cannons, { side = side, lane = lane, slot = slot, model = model, prompt = prompt, seat = seat,
						barrel = barrel, door = door, towers = { t }, nextShot = 0 })
				end
			end
			for i, t in ipairs(list) do
				local id = side * 100 + lane * 10 + i
				m.towerById[id] = t
				if t.part then
					local p = Instance.new("ProximityPrompt")
					p.Name = "Fortify"
					p.ActionText = "Укрепить башню"
					p.ObjectText = "Башня"
					p.HoldDuration = LD().fortify.hold
					p.MaxActivationDistance = LD().fortify.reach
					p.RequiresLineOfSight = false
					p:SetAttribute("Side", side)
					p:SetAttribute("TowerId", id)
					local at = Instance.new("Attachment")
					at.Name = "FortifyAt"
					at.Position = Vector3.new(0, LD().fortify.height - t.size[2] / 2, 0)
					at.Parent = t.part
					p.Parent = at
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
					or (root.Position - (c.sitPos or c.seat.Position)).Magnitude > 6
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
					-- место из симуляции: деталь бойца на сервере стоит там, где он появился (отчёт dot 242)
					local to = Vector3.new(target.x, Ground.y(target.x, target.z), target.z)
					deps.fx({ k = "shot", from = c.barrel.Position, to = to + Vector3.new(0, 2, 0), heavy = true, src = "cannon" }) -- src: звук знает источник
					deps.fx({ k = "stand", pos = to, radius = C.radius, src = "cannon" }) -- круг урона пушки, не залп Цитадели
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
		hideSword(player, false)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			root.Anchored = false
		end
	end
end

------------------------------------------------------------------
-- Бот-соперник (Server/BotHero): садится за пушку и укрепляет башни без кнопок
------------------------------------------------------------------
-- Пушка линии для бота: та, где он уже сидит, иначе свободная на живой башне, иначе любая на живой башне
local function cannonAt(side, lane, gunner)
	local free, any = nil, nil
	for _, c in ipairs(cannons) do
		if c.side == side and c.lane == lane then
			if gunner and c.gunner == gunner then
				return c
			end
			if outerAlive(c) then
				any = any or c
				if not c.gunner then
					free = free or c
				end
			end
		end
	end
	return free or any
end

-- Место стрелка у пушки линии (CFrame) или nil
function LaneDefense.seat(side, lane, gunner)
	local c = cannonAt(side, lane, gunner)
	return c and c.seat or nil
end

-- gunner = { bot = true, alive = function() -> bool, onStand = function() }
function LaneDefense.botSit(side, lane, gunner)
	LaneDefense.botStand(side, gunner)
	local c = cannonAt(side, lane, gunner)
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
