-- ModuleScript "Lords" -> Visuals
-- Повелитель расы: игрок на крыше Цитадели получает облик главы своей расы.
--   Королевство — король: корона, мантия с горностаем, скипетр
--   Полночь     — безумный доктор: очки-гогглы, халат, ранец с катушкой Теслы
--   Орден       — настоятель: шляпа-доули, чётки, нимб из нефритовых колец
--   Пираты      — капитан: треуголка с пером, камзол с эполетами, попугай
-- Детали привариваются к персонажу и ничего в нём не меняют: Lords.clear снимает всё одним вызовом.
-- Перед персонажа смотрит в -Z. Размеры рассчитаны на обычного персонажа Roblox (голова около 1.2, торс 2 на 2 на 1).

local Kit = require(script.Parent.Kit)
local RaceStyles = require(script.Parent.RaceStyles)
local C, Mat = Kit.C, Kit.Mat

local Lords = {}

Lords.MODEL_NAME = "RaceLord"

Lords.Titles = {
	Kingdom = "Король",
	Midnight = "Безумный доктор",
	Temple = "Настоятель",
	Pirates = "Капитан",
}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function light(part, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = part
end

-- Искры, которые медленно поднимаются вокруг повелителя
local function sparks(part, color, rate)
	local ok = pcall(function()
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(color)
		e.LightEmission = 0.8
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(1.2, 2.2)
		e.Rate = rate or 10
		e.Speed = NumberRange.new(1, 2.5)
		e.SpreadAngle = Vector2.new(25, 25)
		e.Acceleration = Vector3.new(0, 1.5, 0)
		e.Parent = part
	end)
	return ok
end

-- Общая аура: светящееся кольцо у ног, свет и искры
local function aura(feet, torso, color)
	local ring = Kit.noShadow(feet.tube(5.2, 0.12, 0, 0.08, 0, color, Mat.Neon))
	ring.Transparency = 0.35
	local inner = Kit.noShadow(feet.tube(3.6, 0.14, 0, 0.1, 0, color:Lerp(Color3.new(1, 1, 1), 0.4), Mat.Neon))
	inner.Transparency = 0.6
	for i = 0, 5 do
		local s = feet.sub(0, 0, 0, 0, i * 60, 0)
		Kit.noShadow(s.box(0.3, 0.14, 0.9, 0, 0.12, -2.6, color, Mat.Neon))
	end
	local core = Kit.noShadow(torso.ball(0.3, 0, 0, 0, color, Mat.Neon))
	core.Transparency = 1
	light(core, color, 18, 1.6)
	sparks(core, color, 12)
end

-- Плащ за спиной: несколько полос, расходящихся книзу
local function cloak(torso, color, trim, length)
	for i = 0, 4 do
		local t = i / 4
		Kit.noShadow(torso.box(2.2 + t * 1.0, length / 5 + 0.04, 0.16, 0, 0.8 - t * length, 0.62 + t * 0.55, color, Mat.Fabric, -12, 0, 0))
	end
	Kit.noShadow(torso.box(3.3, 0.3, 0.2, 0, 0.8 - length - 0.1, 1.2, trim, Mat.Fabric, -12, 0, 0))
end

local builders = {}

function builders.Kingdom(head, torso, hand, side)
	local team = Kit.Team[side]
	-- корона: обруч, зубцы с самоцветами
	Kit.noShadow(head.tube(1.5, 0.35, 0, 0.72, 0, C.gold, Mat.Metal))
	for i = 0, 7 do
		local s = head.sub(0, 0, 0, 0, i * 45, 0)
		Kit.noShadow(s.box(0.24, 0.55, 0.12, 0, 1.1, -0.68, C.gold, Mat.Metal))
		Kit.noShadow(s.ball(0.2, 0, 1.42, -0.68, (i % 2 == 0) and rgb(220, 40, 50) or rgb(60, 120, 230), Mat.Neon))
	end
	Kit.noShadow(head.tube(1.3, 0.3, 0, 0.95, 0, rgb(150, 30, 40), Mat.Fabric))
	-- мантия с горностаевым воротником
	cloak(torso, team, rgb(240, 236, 226), 4.2)
	Kit.noShadow(torso.box(2.5, 0.5, 1.5, 0, 0.95, 0.05, rgb(240, 236, 226), Mat.Fabric))
	for i = -2, 2 do
		Kit.noShadow(torso.box(0.14, 0.2, 0.06, i * 0.45, 0.95, -0.72, C.dark, Mat.Fabric))
	end
	-- золотая цепь с гербом
	Kit.noShadow(torso.box(1.3, 0.14, 0.08, 0, 0.35, -0.55, C.gold, Mat.Metal))
	Kit.noShadow(torso.box(0.5, 0.5, 0.1, 0, 0.0, -0.56, C.gold, Mat.Metal, 0, 0, 45))
	-- скипетр
	if hand then
		Kit.noShadow(hand.tube(0.16, 3.4, 0, 0.6, -0.4, C.gold, Mat.Metal))
		local orb = Kit.noShadow(hand.ball(0.5, 0, 2.5, -0.4, Kit.TeamLight[side], Mat.Neon))
		light(orb, Kit.TeamLight[side], 10, 1)
		Kit.noShadow(hand.tube(0.4, 0.14, 0, 2.2, -0.4, C.gold, Mat.Metal))
	end
	return rgb(255, 214, 110)
end

function builders.Midnight(head, torso, hand, side)
	-- гогглы на лбу, всклокоченные седые волосы
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(head.tube(0.5, 0.25, e * 0.3, 0.12, -0.62, C.steel, Mat.Metal, 90, 0, 0))
		Kit.noShadow(head.tube(0.36, 0.27, e * 0.3, 0.12, -0.63, C.glow, Mat.Neon, 90, 0, 0))
	end
	Kit.noShadow(head.box(1.3, 0.16, 1.3, 0, 0.12, 0, C.woodDark, Mat.Fabric))
	for i = 0, 6 do
		local s = head.sub(0, 0.6, 0, 0, i * 51, 0)
		Kit.noShadow(s.box(0.3, 0.9, 0.3, 0, 0.35, 0.4, rgb(226, 226, 232), Mat.Fabric, -35, 0, 0))
	end
	-- белый халат с высоким воротником, в пятнах
	cloak(torso, rgb(232, 232, 224), rgb(190, 190, 180), 3.6)
	Kit.noShadow(torso.box(2.3, 0.7, 0.2, 0, 1.05, 0.5, rgb(232, 232, 224), Mat.Fabric, 10, 0, 0))
	Kit.noShadow(torso.box(0.5, 0.4, 0.06, -0.5, -0.2, -0.54, C.glow, Mat.Neon))
	-- ранец с катушкой Теслы и двумя колбами
	Kit.noShadow(torso.box(1.5, 1.6, 0.6, 0, 0.1, 1.5, C.iron, Mat.Metal))
	Kit.noShadow(torso.tube(0.3, 2.2, 0, 1.9, 1.5, C.steel, Mat.Metal))
	for i = 0, 3 do
		Kit.noShadow(torso.tube(0.9 - i * 0.12, 0.12, 0, 1.2 + i * 0.4, 1.5, C.steel, Mat.Metal))
	end
	local orb = Kit.noShadow(torso.ball(0.6, 0, 3.2, 1.5, C.glow, Mat.Neon))
	light(orb, C.glow, 12, 1.4)
	for _, e in ipairs({ -1, 1 }) do
		local flask = Kit.noShadow(torso.tube(0.4, 1.1, e * 0.95, 0.1, 1.5, C.glow, Mat.Neon))
		flask.Transparency = 0.2
	end
	-- шприц-жезл
	if hand then
		Kit.noShadow(hand.tube(0.3, 1.6, 0, 0.3, -0.4, C.glow, Mat.Neon)).Transparency = 0.25
		Kit.noShadow(hand.tube(0.08, 1.0, 0, 1.6, -0.4, C.cloth, Mat.Metal))
		Kit.noShadow(hand.tube(0.5, 0.12, 0, -0.5, -0.4, C.steel, Mat.Metal))
	end
	return C.glow
end

function builders.Temple(head, torso, hand, side)
	local team = Kit.Team[side]
	-- широкая шляпа-доули из бронзовых колец
	for i = 0, 3 do
		Kit.noShadow(head.tube(2.9 - i * 0.7, 0.16, 0, 0.66 + i * 0.16, 0, (i % 2 == 0) and C.brass or C.steelDark, Mat.Metal))
	end
	Kit.noShadow(head.ball(0.3, 0, 1.4, 0, C.gold, Mat.Metal))
	-- нимб: два нефритовых кольца за головой
	for i, d in ipairs({ 2.6, 1.9 }) do
		local ring = Kit.noShadow(head.tube(d, 0.08, 0, 0.5, 0.75 + i * 0.05, C.glow, Mat.Neon, 90, 0, 0))
		ring.Transparency = 0.25 + i * 0.15
	end
	-- оранжевая ряса через плечо, пояс цвета команды
	Kit.noShadow(torso.box(2.3, 0.5, 1.2, 0.1, 0.5, 0, C.cloth, Mat.Fabric, 0, 0, 28))
	cloak(torso, C.cloth, C.gold, 3.4)
	Kit.noShadow(torso.box(2.1, 0.3, 1.1, 0, -0.8, 0, team, Mat.Fabric))
	-- нефритовое ядро на груди и чётки
	local core = Kit.noShadow(torso.ball(0.5, 0, 0.2, -0.5, C.glow, Mat.Neon))
	light(core, C.glow, 10, 1.2)
	for i = 0, 8 do
		local a = math.rad(200 + i * 17.5)
		Kit.noShadow(torso.ball(0.2, math.cos(a) * 0.75, 0.55 + math.sin(a) * 0.75, -0.55, C.woodDark, Mat.Wood))
	end
	-- посох с кольцами
	if hand then
		Kit.noShadow(hand.tube(0.18, 5.4, 0, 0.9, -0.4, C.wood, Mat.Wood))
		Kit.noShadow(hand.tube(1.0, 0.1, 0, 3.6, -0.4, C.gold, Mat.Metal, 90, 0, 0))
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(hand.tube(0.4, 0.08, e * 0.5, 3.2, -0.4, C.gold, Mat.Metal, 90, 0, 0))
		end
	end
	return C.glow
end

function builders.Pirates(head, torso, hand, side)
	local team = Kit.Team[side]
	-- треуголка с золотым кантом и пером, повязка на глаз
	Kit.noShadow(head.box(2.2, 0.16, 1.9, 0, 0.62, 0, C.dark, Mat.Fabric))
	Kit.noShadow(head.box(1.2, 0.6, 1.1, 0, 0.95, 0, C.dark, Mat.Fabric))
	Kit.noShadow(head.box(2.0, 0.6, 0.14, 0, 0.9, -0.7, C.dark, Mat.Fabric, 20, 0, 0))
	Kit.noShadow(head.box(2.0, 0.1, 0.16, 0, 1.2, -0.8, C.gold, Mat.Metal, 20, 0, 0))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(head.box(0.14, 0.6, 1.7, e * 0.95, 0.9, 0.1, C.dark, Mat.Fabric, 0, 0, e * 20))
	end
	Kit.noShadow(head.ball(0.3, 0, 0.95, -0.82, C.white, Mat.Smooth))
	Kit.noShadow(head.box(0.2, 1.5, 0.5, 0.75, 1.6, 0.3, team, Mat.Fabric, -25, 0, -15))
	Kit.noShadow(head.box(0.42, 0.34, 0.06, -0.28, 0.12, -0.62, C.dark, Mat.Fabric))
	Kit.noShadow(head.box(1.3, 0.08, 0.06, 0, 0.28, -0.62, C.dark, Mat.Fabric, 0, 0, -12))
	-- камзол: длинные полы, золотые эполеты и пуговицы, перевязь
	cloak(torso, team, C.gold, 3.2)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(torso.box(0.9, 0.22, 1.2, e * 1.25, 1.08, 0, C.gold, Mat.Metal))
		for j = -1, 1 do
			Kit.noShadow(torso.box(0.1, 0.4, 0.1, e * 1.55, 0.8, j * 0.4, C.gold, Mat.Metal))
		end
		for j = 0, 2 do
			Kit.noShadow(torso.ball(0.16, e * 0.35, 0.6 - j * 0.5, -0.54, C.gold, Mat.Metal))
		end
	end
	Kit.noShadow(torso.box(2.6, 0.3, 0.08, 0, 0.1, -0.54, C.wood, Mat.Leather, 0, 0, 38))
	-- попугай на плече
	local p = torso.sub(1.25, 1.2, 0, 0, 0, 0)
	Kit.noShadow(p.ball(0.5, 0, 0.45, 0, rgb(220, 50, 40), Mat.Smooth))
	Kit.noShadow(p.ball(0.36, 0, 0.85, -0.08, rgb(220, 50, 40), Mat.Smooth))
	Kit.noShadow(p.box(0.12, 0.14, 0.22, 0, 0.82, -0.3, rgb(250, 200, 60), Mat.Smooth))
	Kit.noShadow(p.box(0.14, 0.7, 0.3, 0, 0.2, 0.35, rgb(40, 110, 220), Mat.Fabric, 35, 0, 0))
	Kit.noShadow(p.box(0.5, 0.36, 0.12, 0, 0.5, 0.2, rgb(60, 170, 80), Mat.Fabric))
	-- сабля
	if hand then
		Kit.noShadow(hand.box(0.14, 3.0, 0.4, 0, 1.2, -0.4, C.steel, Mat.Metal, -8, 0, 0))
		Kit.noShadow(hand.box(0.24, 0.16, 0.9, 0, -0.3, -0.4, C.gold, Mat.Metal))
	end
	return rgb(255, 204, 90)
end

function Lords.clear(character)
	local old = character and character:FindFirstChild(Lords.MODEL_NAME)
	if old then
		old:Destroy()
	end
end

-- Одевает персонажа повелителем расы race. side — сторона игрока (цвет команды на плаще).
function Lords.apply(character, race, side)
	if not character then
		return
	end
	Lords.clear(character)
	local build = builders[race]
	local head = character:FindFirstChild("Head")
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local root = character:FindFirstChild("HumanoidRootPart") or torso
	if not (build and head and torso and root) then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local model = Instance.new("Model")
	model.Name = Lords.MODEL_NAME
	model:SetAttribute("Race", race)
	model.Parent = character

	local feetY = -(root.Size.Y / 2 + 2)
	local humanoid = character:FindFirstChild("Humanoid")
	if humanoid and humanoid.HipHeight and humanoid.HipHeight > 0 then
		feetY = -(root.Size.Y / 2 + humanoid.HipHeight)
	end

	Kit.withStyle(RaceStyles.List[race], function()
		local color = build(
			Kit.new(model, head.CFrame, 1, head),
			Kit.new(model, torso.CFrame, 1, torso),
			hand and Kit.new(model, hand.CFrame, 1, hand) or nil,
			side
		)
		aura(Kit.new(model, root.CFrame * CFrame.new(0, feetY, 0), 1, root), Kit.new(model, torso.CFrame, 1, torso), color)
	end)

	-- титул над головой
	pcall(function()
		local gui = Instance.new("BillboardGui")
		gui.Name = "LordTitle"
		gui.Size = UDim2.fromOffset(220, 30)
		gui.StudsOffset = Vector3.new(0, 3.4, 0)
		gui.MaxDistance = 90
		gui.Adornee = head
		gui.Parent = model
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = Lords.Titles[race] or ""
		label.Font = Enum.Font.GothamBold
		label.TextSize = 18
		label.TextColor3 = Kit.TeamLight[side]
		label.TextStrokeTransparency = 0.3
		label.Parent = gui
	end)
	return model
end

-- Простой манекен для рендеров и проверки без Studio: те же имена частей, что у персонажа R15
function Lords.dummy(parent, cf, skin)
	local model = Instance.new("Model")
	model.Name = "Dummy"
	model.Parent = parent
	local function part(name, sx, sy, sz, x, y, z, color)
		local p = Kit.newPart(model, Vector3.new(sx, sy, sz), cf * CFrame.new(x, y, z), color, Enum.Material.SmoothPlastic)
		p.Name = name
		return p
	end
	skin = skin or rgb(230, 190, 150)
	part("HumanoidRootPart", 2, 2, 1, 0, 3, 0, rgb(90, 90, 100)).Transparency = 1
	part("UpperTorso", 2, 2, 1, 0, 3, 0, rgb(90, 96, 110))
	part("Head", 1.2, 1.2, 1.2, 0, 4.6, 0, skin)
	part("LeftArm", 1, 2, 1, -1.5, 3, 0, skin)
	part("RightArm", 1, 2, 1, 1.5, 3, 0, skin)
	part("RightHand", 1, 0.3, 1, 1.5, 1.85, 0, skin)
	part("LeftLeg", 1, 2, 1, -0.5, 1, 0, rgb(60, 64, 76))
	part("RightLeg", 1, 2, 1, 0.5, 1, 0, rgb(60, 64, 76))
	return model
end

return Lords
