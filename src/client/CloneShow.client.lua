-- LocalScript "CloneShow" -> StarterPlayerScripts.Client
-- «Призыв копий», ультимейт мага (просьба ilias 27.12): по бокам героя бегут три полупрозрачные копии и повторяют
-- всё, что он делает. На сервере тел нет: он хранит срок в атрибуте ClonesUntil и бьёт из тех же мест (HeroClones),
-- а тела рисует каждый игрок у себя. Копия — слепок тела героя без суставов: каждый кадр её детали встают так,
-- как мгновение назад стояли детали хозяина. Поэтому бег, прыжок, удары и способности повторяются сами.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HeroClones = require(Shared:WaitForChild("HeroClones"))
local Sight = require(Shared:WaitForChild("Sight"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Show = require(script.Parent:WaitForChild("SkillShow"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local CLONES = Config.HeroClasses.mage.R.A
local GHOST = 0.45 -- насколько копия прозрачнее героя
local LAG = 0.07 -- каждая следующая копия повторяет движение на столько секунд позже
local FOLLOW = 13 -- как быстро копия догоняет своё место: чем больше, тем плотнее бежит рядом
local SPOT_EVERY = 0.1 -- стены и пол под копиями проверяем десять раз в секунду
local FADE = 0.35
local DISTANCE = 260 -- дальше от камеры копий не рисуем
local BACK = 245 -- ближе этого рисуем снова: запас, чтобы на самой границе они не мигали

local folder = Instance.new("Folder")
folder.Name = "SkillClones"
folder.Parent = workspace

local shows = {} -- [игрок] = { character, root, parts, history, bodies, untilT }

local function partsOf(character)
	local list = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

-- Слепок тела героя. Возвращает модель и её детали в том же порядке, что parts у хозяина.
local KEEP = { BasePart = true, Humanoid = true, Clothing = true, ShirtGraphic = true, BodyColors = true, CharacterMesh = true, DataModelMesh = true,
	Decal = true, SurfaceAppearance = true, Model = true, Accoutrement = true, WrapTarget = true, FaceControls = true }
local function kept(d)
	if d:FindFirstChildWhichIsA("WrapLayer") then
		return false -- слоёная одежда садится на тело только у живого героя, у копии она висела в воздухе рядом (Studio, ef8e1d6)
	end
	for name in pairs(KEEP) do
		if d:IsA(name) then
			return true
		end
	end
	return false
end
local function copyBody(owner, character, parts, color)
	local archivable = character.Archivable
	character.Archivable = true
	for i, p in ipairs(parts) do
		p:SetAttribute("CloneIndex", i) -- по номеру найдём у слепка ту же деталь
	end
	local body = character:Clone()
	character.Archivable = archivable
	for _, p in ipairs(parts) do
		p:SetAttribute("CloneIndex", nil)
	end
	if not body then
		return nil
	end
	local own = {}
	for _, d in ipairs(body:GetDescendants()) do
		for _, tag in ipairs(CollectionService:GetTags(d)) do
			CollectionService:RemoveTag(d, tag)
		end
		if not kept(d) then
			d:Destroy() -- суставы, скрипты, звуки, искры и таблички над головой копии не нужны
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			d.LocalTransparencyModifier = 0
			local i = d:GetAttribute("CloneIndex")
			if i then
				own[i] = { part = d, seen = d.Transparency }
			end
		elseif d:IsA("Humanoid") then
			d.RequiresNeck = false
			d.BreakJointsOnDeath = false
			d.EvaluateStateMachine = false -- иначе Humanoid сам включает столкновения головы и торса
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	for _, tag in ipairs(CollectionService:GetTags(body)) do
		CollectionService:RemoveTag(body, tag)
	end
	for name in pairs(body:GetAttributes()) do
		body:SetAttribute(name, nil)
	end
	body.Name = "MageClone"
	body:SetAttribute("CloneOf", owner.UserId)
	local weapon = body:FindFirstChild("HeroSword")
	if weapon then
		weapon:SetAttribute("Ghost", GHOST) -- WeaponLook оденет посох копии полупрозрачным
	end
	if not LiteMode.isOn() then
		local glow = Instance.new("Highlight")
		glow.FillColor = color
		glow.FillTransparency = 0.72
		glow.OutlineColor = color:Lerp(Color3.new(1, 1, 1), 0.5)
		glow.OutlineTransparency = 0.35
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = body
	end
	body.Parent = folder
	return body, own
end

-- quiet — хозяин ушёл далеко: копии убираем без вспышки, срок ещё идёт
local function stop(player, quiet)
	local s = shows[player]
	if not s then
		return
	end
	shows[player] = nil
	local cam = workspace.CurrentCamera
	for _, b in ipairs(s.bodies) do
		if not quiet and b.cf and cam and (cam.CFrame.Position - b.cf.Position).Magnitude < DISTANCE then
			Show.play("mage.R.A.end", { center = Fx.ground(b.cf.Position) })
		end
		b.model:Destroy()
	end
end

local function begin(player)
	stop(player)
	local untilT = player:GetAttribute("ClonesUntil")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	-- у вошедшего посреди ультимейта тело чужого героя приезжает по частям: без головы ещё рано
	if type(untilT) ~= "number" or untilT <= workspace:GetServerTimeNow() or not root or not hum or hum.Health <= 0 or not character:FindFirstChild("Head") then
		return
	end
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - root.Position).Magnitude > BACK then
		return -- далеко: пробуем снова раз в полсекунды (внизу)
	end
	local c = Config.HeroClasses.mage.color
	local s = { character = character, root = root, hum = hum, parts = partsOf(character), history = {}, bodies = {}, untilT = untilT, start = os.clock(), spotAt = 0 }
	for i, place in ipairs(CLONES.places) do
		local model, own = copyBody(player, character, s.parts, Color3.fromRGB(c[1], c[2], c[3]))
		if model then
			table.insert(s.bodies, { model = model, own = own, place = place, lag = LAG * i, offset = Vector3.zero, goal = Vector3.zero, shade = nil })
		end
	end
	shows[player] = s
end

-- Куда копии встать сейчас: сбоку от героя, не за стеной, ногами на полу под собой
local function findSpots(player, s)
	local at = s.root.Position
	local ignore, side = { s.character }, player:GetAttribute("MatchSide")
	local floor = Sight.floorY(at, ignore)
	for _, b in ipairs(s.bodies) do
		local spot = HeroClones.spot(Sight, at, s.root.CFrame.LookVector, b.place, ignore, side)
		local under = floor and Sight.floorY(spot, ignore)
		local rise = under and math.abs(under - floor) < 5 and under - floor or 0
		b.goal = Vector3.new(spot.X - at.X, rise, spot.Z - at.Z)
		for _, o in pairs(b.own) do
			if o.part.CanCollide then
				o.part.CanCollide = false
			end
		end
	end
end

-- Как стояли детали героя в момент t
local function poseAt(history, t)
	local pick = history[1]
	for _, h in ipairs(history) do
		if h.t > t then
			break
		end
		pick = h
	end
	return pick
end

local movePart, moveCf = {}, {}
RunService:BindToRenderStep("CloneShow", Enum.RenderPriority.Last.Value - 1, function(dt) -- до WeaponLook: посох едет за рукой копии
	if next(shows) == nil then
		return
	end
	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	local cam = workspace.CurrentCamera
	table.clear(movePart)
	table.clear(moveCf)
	for player, s in pairs(shows) do
		if serverNow >= s.untilT or not s.root.Parent or s.hum.Health <= 0 or player.Character ~= s.character then
			stop(player)
			continue
		end
		if cam and (cam.CFrame.Position - s.root.Position).Magnitude > DISTANCE then
			stop(player, true)
			continue
		end
		local frame = s.root.CFrame
		local pose = { t = now, rel = {} }
		for i, p in ipairs(s.parts) do
			pose.rel[i] = p.Parent and frame:ToObjectSpace(p.CFrame) or false
		end
		table.insert(s.history, pose)
		while #s.history > 2 and s.history[2].t < now - LAG * (#s.bodies + 1) do
			table.remove(s.history, 1)
		end
		if now >= s.spotAt then
			s.spotAt = now + SPOT_EVERY
			findSpots(player, s)
		end
		local seen = math.clamp((now - s.start) / FADE, 0, 1) * math.clamp((s.untilT - serverNow) / FADE, 0, 1)
		for _, b in ipairs(s.bodies) do
			-- копия выходит из самого героя и дальше держится своего места, чуть отставая на поворотах
			b.offset = b.offset:Lerp(b.goal, 1 - math.exp(-FOLLOW * dt))
			b.cf = frame.Rotation + frame.Position + b.offset
			local old = poseAt(s.history, now - b.lag)
			for i, o in pairs(b.own) do
				local rel = old.rel[i]
				if rel then
					table.insert(movePart, o.part)
					table.insert(moveCf, b.cf * rel)
				end
			end
			if b.shade ~= seen then
				b.shade = seen
				for _, o in pairs(b.own) do
					o.part.Transparency = 1 - (1 - o.seen) * (1 - GHOST) * seen
				end
			end
		end
	end
	if #movePart > 0 then
		workspace:BulkMoveTo(movePart, moveCf, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

local function watch(player)
	player:GetAttributeChangedSignal("ClonesUntil"):Connect(function()
		begin(player)
	end)
	begin(player)
end
for _, p in ipairs(Players:GetPlayers()) do
	watch(p)
end
Players.PlayerAdded:Connect(watch)
-- тело героя могло прийти позже срока: игрок только вошёл или герой был далеко
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, p in ipairs(Players:GetPlayers()) do
			if not shows[p] and p:GetAttribute("ClonesUntil") then
				begin(p)
			end
		end
	end
end)
Players.PlayerRemoving:Connect(stop)
