-- ModuleScript "Works" -> Visuals.Homes
-- Работы своего замка, общие для всех рас: лесопилка, рудник и стол управляющего с договором.
-- Модели Work_* слеплены в Blender (tools/hdcloud/village.json), пока их нет, видны простые детали.
-- Твёрдые коробки невидимы и остаются под моделью. Раса может поставить своё: Land.work(ctx, id, frame, parent).

local Visuals = script.Parent and script.Parent.Parent
local Kit = require(Visuals:WaitForChild("Kit"))
local LobbyHD = require(Visuals:WaitForChild("LobbyHD"))

local Works = {}

local M = Kit.Mat
local rgb = Color3.fromRGB
local WOOD, DARK = Color3.fromRGB(150, 108, 66), Color3.fromRGB(92, 64, 42)
local ROOF, ROCK = Color3.fromRGB(150, 70, 48), Color3.fromRGB(134, 124, 110)
local GOLD, BLUE = Color3.fromRGB(214, 170, 80), Color3.fromRGB(40, 60, 120)

-- Невидимые твёрдые коробки: { w, h, d, x, y низа, z }
local function solids(parent, frame, list)
	for _, s in ipairs(list) do
		local p = Kit.solid(Kit.newPart(parent, Vector3.new(s[1], s[2], s[3]), frame * CFrame.new(s[4], s[5] + s[2] / 2, s[6]), ROCK))
		p.Name = "Solid"
		p.Transparency = 1
		p.CastShadow = false
	end
end

-- frame — середина площадки 28 на 24, перед в -Z
function Works.sawmill(frame, parent)
	local k = Kit.new(LobbyHD.site(parent, "Work_Sawmill", frame, { 30.8, 15.1, 24.6 }, { exact = true, shadow = true, base = 3 }), frame)
	k.box(22, 1, 15, -0.6, 11.5, 4, ROOF, M.Slate)
	k.box(20, 8, 0.8, -0.6, 4, 9.8, WOOD, M.Planks)
	for _, x in ipairs({ -10, 9 }) do
		k.box(1, 11, 1, x, 5.5, -1.4, DARK, M.Wood)
	end
	k.box(18, 4, 5, -1, 2, -8.4, WOOD, M.Wood)
	-- диск пилы крутит клиент (HomeQuestUI ищет атрибут SawBlade)
	local blade = LobbyHD.site(parent, "Work_Blade", frame * CFrame.new(-0.6, 1, 2.9), { 6.8, 6.8, 0.3 }, { exact = true })
	blade:SetAttribute("SawBlade", true)
	solids(parent, frame, { { 20, 12, 1, -0.6, 0, 9.8 }, { 1, 9, 12, -10.2, 0, 4 }, { 1, 9, 12, 9, 0, 4 }, { 16, 3.4, 3, -0.6, 0, 2.9 },
		{ 17, 4.5, 6, -1.2, 0, -9 }, { 5, 3, 15, 13, 0, 3 } })
end

function Works.quarry(frame, parent)
	local k = Kit.new(LobbyHD.site(parent, "Work_Quarry", frame, { 25.8, 16.6, 27.2 }, { exact = true, shadow = true, base = 3 }), frame)
	k.box(23, 9, 13, 0, 4.5, 4, ROCK, M.Rock)
	k.box(16, 5, 9, 0, 11, 4.5, ROCK, M.Rock)
	k.box(5.4, 6.4, 1, 0, 3.2, -2.8, Color3.fromRGB(26, 20, 18), M.Slate)
	k.box(8, 1, 4, 0, 7, -4.6, DARK, M.Wood)
	solids(parent, frame, { { 22, 13, 12.6, 0, 0, 4.6 }, { 8, 7.6, 1, 0, 0, -2.6 } })
end

-- Пустая площадка: колышки с верёвкой и сложенный материал
function Works.empty(frame, parent)
	local k = Kit.new(parent, frame)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			k.box(0.6, 2.6, 0.6, sx * 13, 1.3, sz * 11, DARK, M.Wood)
		end
		Kit.noShadow(k.box(0.15, 0.15, 22, sx * 13, 2.2, 0, GOLD, M.Fabric))
	end
	Kit.noShadow(k.box(26, 0.15, 0.15, 0, 2.2, 11, GOLD, M.Fabric))
	for i = 0, 2 do
		k.box(9, 0.6, 1.6, -5, 0.4 + (i // 2) * 0.6, 4 + (i % 2) * 1.8, WOOD, M.Planks)
	end
	k.box(3, 3, 3, 6, 1.5, 5, WOOD, M.Planks)
end

-- Стол: frame — середина на полу, игрок подходит со стороны -Z
function Works.desk(frame, parent)
	local k = Kit.new(LobbyHD.site(parent, "Work_Desk", frame, { 5.6, 4.6, 2.95 }, { exact = true }), frame)
	k.box(5.6, 0.4, 2.8, 0, 2.7, 0, WOOD, M.Wood)
	for _, x in ipairs({ -2.3, 2.3 }) do
		k.box(0.5, 2.6, 2.2, x, 1.3, 0, DARK, M.Wood)
	end
	k.box(1.8, 1.6, 0.1, 0, 1.9, -1.45, BLUE, M.Fabric)
	k.box(2.2, 0.06, 1.4, 0, 2.95, -0.2, Color3.fromRGB(236, 222, 184), M.Fabric)
	solids(parent, frame, { { 5.6, 3, 2.8, 0, 0, 0 } })
end

------------------------------------------------------------------
-- Табличка на свободном месте: доска на двух столбах, на ней название, цена и доход. Лицом в -Z рамки
------------------------------------------------------------------
function Works.board(frame, parent, name, price, rate)
	local k = Kit.new(parent, frame)
	for _, s in ipairs({ -1, 1 }) do
		k.box(0.5, 6.6, 0.5, s * 3, 3.3, 0.35, DARK, M.Wood)
	end
	k.box(7.4, 0.4, 0.9, 0, 6.7, 0.2, DARK, M.Wood)
	local face = k.box(6.8, 4, 0.35, 0, 4.4, 0, WOOD, M.Wood)
	face.Name = "Board"
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Price"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(340, 200)
	gui.LightInfluence = 0.3
	gui.MaxDistance = 160
	local function line(text, y, h, color)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position, label.Size = UDim2.fromOffset(12, y), UDim2.fromOffset(316, h)
		label.Font = Enum.Font.GothamBlack
		label.TextScaled, label.TextWrapped = true, true
		label.TextColor3 = color
		label.TextStrokeColor3, label.TextStrokeTransparency = rgb(50, 28, 12), 0
		label.Text = text
		label.Parent = gui
	end
	line(name, 8, 74, rgb(255, 244, 222))
	line(price .. " монет", 84, 64, rgb(255, 212, 92))
	line("+" .. rate .. " в час", 152, 40, rgb(178, 236, 150))
	gui.Parent = face
	return face
end

------------------------------------------------------------------
-- Работник здания: стоит на месте, кнопка занятия перед ним. Само занятие идёт только у игрока (HomePlay)
------------------------------------------------------------------
local CLOTH = { Market = rgb(170, 76, 60), Forge = rgb(92, 66, 48), Tavern = rgb(66, 104, 70), Stable = rgb(150, 118, 70), Winery = rgb(108, 52, 92),
	Midnight = rgb(74, 48, 104), Lotus = rgb(46, 128, 104), Pirate = rgb(150, 44, 40), Chapel = rgb(60, 70, 104), Mill = rgb(222, 214, 196), Lighthouse = rgb(44, 84, 120) }

local function person(k, cloth)
	local skin, hair, linen = rgb(214, 164, 122), rgb(70, 46, 32), rgb(232, 222, 200)
	for _, s in ipairs({ -1, 1 }) do
		k.box(0.7, 1.7, 0.8, s * 0.42, 0.95, 0, DARK, M.Fabric)
		k.box(0.75, 0.4, 1.1, s * 0.42, 0.2, -0.12, hair, M.Fabric)
		k.box(0.55, 1.7, 0.6, s * 1.15, 2.75, 0, linen, M.Fabric, 0, 0, s * 8)
		k.box(0.5, 0.45, 0.5, s * 1.27, 1.75, 0, skin)
	end
	k.box(1.7, 1.9, 1, 0, 2.7, 0, linen, M.Fabric)
	k.box(1.76, 1.5, 1.06, 0, 2.2, -0.02, cloth, M.Fabric)
	k.box(1.4, 1.1, 0.12, 0, 1.3, -0.52, cloth, M.Fabric)
	k.box(1.1, 1.15, 1.05, 0, 4.25, 0, skin)
	k.box(1.2, 0.45, 1.15, 0, 4.85, 0.05, hair, M.Fabric)
	k.box(0.24, 0.3, 0.25, 0, 4.2, -0.6, skin)
	k.box(1.5, 0.2, 1.5, 0, 5.08, 0, cloth, M.Fabric)
end

function Works.staff(plot, frame, parent)
	local w = plot.work
	local at = frame * CFrame.new(w.at[1], w.at[4] or 0, w.at[2]) * CFrame.Angles(0, math.rad(w.at[3]), 0)
	local site = LobbyHD.site(parent, "Worker_" .. w.look, at, { 9, 5.5, 9 }, { shadow = true })
	person(Kit.new(site, at), CLOTH[w.look] or BLUE)
	if w.look == "Lighthouse" then -- фонарь в левой руке
		local lantern = Kit.noShadow(Kit.newPart(parent, Vector3.new(0.2, 0.2, 0.2), at * CFrame.new(-1.3, 1.7, -0.5), GOLD))
		lantern.Transparency = 1
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = rgb(255, 206, 130), 10, 1.2
		light.Parent = lantern
	end
	local handle = Kit.newPart(parent, Vector3.new(1, 1, 1), frame * CFrame.new(w.use[1], 3, w.use[2]), ROCK)
	handle.Name = "PlayHandle"
	handle.Transparency = 1
	handle.CastShadow = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HomePlay"
	prompt:SetAttribute("Plot", plot.id)
	prompt.ActionText = w.action
	prompt.ObjectText = w.who
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle
end

return Works
