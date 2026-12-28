-- ModuleScript "ItemStage" -> StarterPlayerScripts.Client
-- Предмет инвентаря объёмной моделью: ViewportFrame, модель медленно поворачивается то одним, то другим боком.
-- Модели кладёт сервер в ReplicatedStorage.CollectionModels (CollectionModels.server.lua). Боец стоит в позе покоя,
-- жест показывает копия персонажа самого игрока. Пока модель не доехала (или её нет), на её месте рисованная иконка.
--
--   local stage = ItemStage.new(parent, key, icon, { Size = …, Position = … })
--   stage.step(os.clock())   каждый кадр, пока окно открыто
--   stage.dim(true)          предмет ещё не получен
--   stage.destroy()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local CardStage = require(script.Parent:WaitForChild("CardStage"))
local EmotePoses = require(script.Parent:WaitForChild("EmotePoses"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Puppet = require(script.Parent:WaitForChild("Puppet"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local ItemStage = {}

local FOV = 26
local SOLDIER = Config.Classes.Spear.size[2]
-- Что попадает в кадр: ширина и высота видимой части в стадах, y — её середина от подошвы модели.
-- swing — на сколько градусов поворачивается, tilt — наклон взгляда сверху
local SHOTS = {
	Reward_Badge = { w = 2.4, h = 3.2, y = 1.57 },
	Reward_FrameGuard = { w = 3.7, h = 1.8, y = 0.87 },
	Reward_FrameVeteran = { w = 3.7, h = 2.3, y = 1.1 },
	Reward_FrameConqueror = { w = 5.5, h = 3.1, y = 1.55 },
	Reward_Stone = { w = 4.4, h = 2, y = 0.55, tilt = 18 },
	Reward_Elixir = { w = 2.5, h = 3.3, y = 1.58, tilt = 8 },
	Reward_Seals_1 = { w = 3.3, h = 1.9, y = 0.8, tilt = 12 },
	Reward_Seals_2 = { w = 3.9, h = 3.2, y = 1.45, tilt = 10 },
	Reward_Seals_3 = { w = 4.4, h = 3.6, y = 1.6, tilt = 12 },
	Reward_Power = { w = 2.8, h = 2.7, y = 1.3 },
	Banner = { w = 5, h = 8.4, y = 9.6, swing = 20 }, -- полотнище и навершие, без нижней половины древка
	Sword = { w = 6.2, h = 5.2, y = 0 },
	Parade = { w = 4, h = SOLDIER * 1.1, y = SOLDIER * 0.9, tilt = 4 }, -- по пояс: виден флажок,
	Dummy = { w = 4.6, h = 8.6, y = 4.3, tilt = 6 },
	wave = { w = 5, h = 6.2, y = 0.4 },
	bow = { w = 5, h = 6.2, y = 0, turn = 40 },
}
local function shotOf(key)
	return SHOTS[key] or SHOTS[string.match(key, "^Reward_(Banner)_") or string.match(key, "^(Sword)_")] or SHOTS.Reward_Badge
end

-- Какой моделью показать предмет из MatchRewards.Collection
local BY_TRACK = { badge_rookie = "Reward_Badge", frame_guard = "Reward_FrameGuard", frame_veteran = "Reward_FrameVeteran", frame_conqueror = "Reward_FrameConqueror", parade = "Parade" }
function ItemStage.keyOf(c)
	return c.slot == "banner" and "Reward_Banner_" .. c.id or c.slot == "sword" and "Sword_" .. c.id or c.slot == "emote" and c.id or BY_TRACK[c.track]
end

local ARM = { RightUpperArm = true, RightLowerArm = true, RightHand = true, ["Right Arm"] = true }
local BELOW_WAIST = { HumanoidRootPart = true, LowerTorso = true, LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
	RightUpperLeg = true, RightLowerLeg = true, RightFoot = true, ["Left Leg"] = true, ["Right Leg"] = true }
local NOT_LOOK = { "LuaSourceContainer", "JointInstance", "WeldConstraint", "Constraint", "BillboardGui", "Sound", "ParticleEmitter", "Light", "Highlight" }

-- Копия персонажа игрока: детали без суставов и скриптов, каждая помнит место относительно корня. Позу ставит pose(rotations)
local function double()
	local character = Players.LocalPlayer.Character
	if not character or not character:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	local was = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = was
	if not copy then
		return nil
	end
	for _, child in ipairs(copy:GetChildren()) do
		if child:IsA("Model") or child:IsA("Tool") then
			child:Destroy() -- оружие в руке жесту мешает
		end
	end
	local root = copy.HumanoidRootPart
	local function pivot(partName, attachment, spare)
		local p = copy:FindFirstChild(partName) or copy:FindFirstChild("Torso") or root
		local at = p:FindFirstChild(attachment)
		return root.CFrame:ToObjectSpace(p.CFrame * CFrame.new(at and at:IsA("Attachment") and at.Position or spare))
	end
	local shoulder = pivot("UpperTorso", "RightShoulderRigAttachment", Vector3.new(1, 0.5, 0))
	local waist = pivot("LowerTorso", "WaistRigAttachment", Vector3.new(0, -1, 0))
	local parts = {}
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, { part = d, rest = root.CFrame:ToObjectSpace(d.CFrame), arm = ARM[d.Name] == true, upper = not BELOW_WAIST[d.Name] })
			d.Anchored = true
			d.LocalTransparencyModifier = 0 -- от первого лица своё тело прозрачно
		else
			for _, class in ipairs(NOT_LOOK) do
				if d:IsA(class) then
					d:Destroy()
					break
				end
			end
		end
	end
	return copy, function(rotations)
		local bend = rotations.waist and waist * rotations.waist * waist:Inverse() or CFrame.identity
		local swing = rotations.shoulder and shoulder * rotations.shoulder * shoulder:Inverse() or CFrame.identity
		for _, p in ipairs(parts) do
			p.part.CFrame = (p.upper and bend or CFrame.identity) * (p.arm and swing or CFrame.identity) * p.rest
		end
	end
end

-- source() — если модели нет в CollectionModels: возвращает новую копию (подошва в нуле, перед в -Z, атрибут Box) или nil,
-- пока она не доехала
function ItemStage.new(parent, key, icon, props, source)
	local shot = shotOf(key)
	local emote = EmotePoses[key]
	local view = Instance.new("ViewportFrame")
	view.Name = "Stage"
	view.BackgroundTransparency = 1
	view.BorderSizePixel = 0
	view.Ambient = Color3.fromRGB(150, 155, 168)
	view.LightColor = Color3.fromRGB(255, 246, 230)
	for k, v in pairs(props) do
		view[k] = v
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = view
	view.CurrentCamera = camera
	local world = Instance.new("WorldModel") -- в ней работают суставы и кости бойца
	world.Parent = view
	local spare = Theme.picture(view, "StageIcon", icon, 56, UDim2.fromScale(0.5, 0.5), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = (props.ZIndex or 1) + 1 })
	view.Parent = parent

	local stage = { view = view, ready = false }
	local pose = nil -- поза в секунду time: у бойца и у жеста
	local still = false -- лёгкая графика: кадр уже поставлен, дальше не двигаем
	local failed = false
	local born = nil

	-- Копию снимаем, только когда шаблон доехал целиком (сервер пишет число его частей в Pieces)
	local function template()
		local folder = ReplicatedStorage:FindFirstChild("CollectionModels")
		local t = folder and folder:FindFirstChild(key)
		local pieces = t and t:GetAttribute("Pieces")
		return pieces and #t:GetDescendants() >= pieces and t or nil
	end

	local function build()
		local model
		if emote then
			local place
			model, place = double()
			if not model then
				return
			end
			pose = function(time)
				local t = time % (emote.duration + 0.9)
				place(t < emote.duration and emote.pose(t, emote.duration) or {})
			end
		else
			if source then
				model = source()
			else
				local t = template()
				model = t and t:Clone()
			end
			if not model then
				return
			end
			local box = model:GetAttribute("Box")
			if box then
				shot = { w = math.max(box.X, box.Z), h = box.Y * 1.1, y = box.Y / 2, tilt = 12, turn = source and -24 or nil, swing = source and 22 or nil } -- постройка: виден и двор перед ней
			end
			if key == "Parade" then
				local st, args = { model = model, root = model.PrimaryPart }, {}
				local kind = model:GetAttribute("Kind")
				Puppet.collect(st)
				pose = function(time)
					Puppet.pose(st, CardStage.args({ cls = "Spear", x = 0, move = 0 }, kind, 0, nil, time, args))
				end
			end
		end
		model.Parent = world
		spare.Visible = false
		stage.ready = true
	end

	function stage.step(now)
		if not stage.ready then
			if failed then
				return
			end
			local ok, err = pcall(build) -- картинка не важнее окна: не вышло — остаётся иконка
			if not ok then
				failed = true
				warn("Предмет инвентаря " .. key .. ": " .. tostring(err))
			end
			if not stage.ready then
				return
			end
		end
		local lite = LiteMode.isOn()
		if lite and still then
			return
		end
		still = lite
		born = born or now
		local time = lite and (emote and emote.duration / 2 or 0.6) or now - born
		if pose then
			pose(time)
		end
		local size = view.AbsoluteSize
		local aspect = size.Y > 0 and size.X / size.Y or 1.5
		local reach = math.max(shot.h / 2, shot.w / 2 / aspect) / math.tan(math.rad(FOV / 2)) * 1.12
		local yaw = math.rad((shot.turn or 0) + (lite and 22 or math.sin(time * 0.9) * (shot.swing or 32)))
		-- перед модели — это -Z: камера ходит по дуге перед ней, свет идёт от камеры сверху слева
		local turn = CFrame.new(0, shot.y, 0) * CFrame.Angles(0, math.pi + yaw, 0) * CFrame.Angles(math.rad(-(shot.tilt or 3)), 0, 0)
		camera.CFrame = turn * CFrame.new(0, 0, reach)
		view.LightDirection = turn:VectorToWorldSpace(Vector3.new(0.55, -0.8, -1))
	end

	function stage.dim(on)
		view.ImageColor3 = on and Color3.fromRGB(150, 156, 170) or Color3.new(1, 1, 1)
		view.ImageTransparency = on and 0.15 or 0
		spare.ImageTransparency = on and 0.55 or 0
	end

	function stage.destroy()
		view:Destroy()
	end

	return stage
end

return ItemStage
