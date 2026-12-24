-- ModuleScript "DamageNumbers" -> StarterPlayerScripts.Client
-- Цифры урона и лечения (ролик ilias 23.12): выскочила, улетела дугой в свободную сторону, повисела и растаяла.
-- Чем сильнее удар против обычного, тем крупнее цифра; цвет — по виду урона; крит крупный, оранжевый и дрожит.
-- Счёт (дуга, размер, где свободно) — Shared/DamageJuice.lua. Надписи («блок», «толчок», золото) рисует HeroCombat.
-- Толпа не тормозит игру: цифры берутся из запаса, их не больше Config.Graphics.DamageNumbers.Max, чужих — не
-- больше Others, мелкие и полупрозрачные. Своя цифра вытесняет чужую, чужая свою — никогда.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local J = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DamageJuice"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local rgb = Color3.fromRGB
local N = {}
N.COLORS = {
	normal = rgb(255, 255, 255),
	crit = rgb(255, 150, 36),
	exposed = rgb(255, 190, 40), -- раскрытый голем
	stone = rgb(176, 180, 186), -- каменная кожа: урон режется
	-- способность: близко к цвету класса. У Лиходея не зелёный: зелёным показано лечение
	mage = rgb(150, 172, 255),
	rogue = rgb(96, 232, 232),
	necro = rgb(216, 142, 255),
	skill = rgb(150, 190, 255), -- класс неизвестен
	hurt = rgb(255, 84, 72), -- по своему герою
	heal = rgb(96, 240, 118),
}
local INK = rgb(24, 16, 22)
local DEFAULT = { Max = 16, Others = 5, OthersDistance = 90 }

local pool, living = {}, {}
local sides = setmetatable({}, { __mode = "k" }) -- [цель] = с какой стороны следующая
local typical = J.typical()

local function build()
	local at = Instance.new("Attachment")
	at.Name = "DamageNumber"
	at.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "DamageNumber"
	gui:SetAttribute("NoTheme", true)
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ClipsDescendants = false
	gui.MaxDistance = 160
	gui.Size = UDim2.fromOffset(320, 240)
	gui.Enabled = false
	gui.Adornee = at
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.TextWrapped = false
	label.Parent = gui
	local line = Instance.new("UIStroke")
	line.Color = INK
	line.LineJoinMode = Enum.LineJoinMode.Round
	line.Parent = label
	local scale = Instance.new("UIScale")
	scale.Parent = label
	gui.Parent = playerGui
	return { at = at, gui = gui, label = label, line = line, scale = scale }
end

local function release(i)
	local n = table.remove(living, i)
	n.gui.Enabled = false
	table.insert(pool, n)
end

local function draw(n)
	local calm = GuiService.ReducedMotionEnabled == true and 0 or 1
	local out, up, scale, fade, shake, drift = J.number(n.t, n.life, n.crit)
	n.label.Position = UDim2.new(0.5, n.dx * out + shake * calm * 4, 0.5, n.dy * up - drift * n.box[4])
	n.label.Rotation = shake * calm * 7
	n.scale.Scale = scale
	local see = 1 - (1 - n.faint) * (1 - fade)
	n.label.TextTransparency = see
	n.line.Transparency = see
end

-- o: position, text, amount, color, own (мой удар, удар по мне, моё лечение), crit, target, size — свой размер вместо «по урону»
function N.show(o)
	local camera = workspace.CurrentCamera
	local set = LiteMode.get("DamageNumbers", DEFAULT)
	local away = camera and (camera.CFrame.Position - o.position).Magnitude or 0
	if not o.own then
		local others = 0
		for _, n in ipairs(living) do
			if not n.own then
				others += 1
			end
		end
		if others >= set.Others or away > set.OthersDistance then
			return
		end
	end
	if #living >= set.Max then
		local i = J.evict(living, o.own)
		if not i then
			return
		end
		release(i)
	end

	local size = o.size or J.size(o.amount or 0, J.usual(typical))
	size *= (o.crit and J.CRIT or 1) * (o.own and 1 or 0.8) * math.clamp(48 / math.max(away, 1), 0.62, 1)
	local px = math.floor(J.TEXT * size * (UiFit.compact() and 0.85 or 1) + 0.5)
	local n = table.remove(pool) or build()
	n.own, n.crit, n.t = o.own == true, o.crit == true, 0
	n.life = n.crit and J.CRIT_LIFE or J.LIFE
	n.faint = o.own and 0 or 0.3
	n.at.WorldPosition = o.position
	n.label.Text = o.text
	n.label.TextColor3 = o.color
	n.label.TextSize = px
	-- круглый мультяшный шрифт, как в ролике; кириллицы в нём нет, поэтому только цифрам
	n.label.Font = string.find(o.text, "^[%d%+%-!]+$") and Enum.Font.LuckiestGuy or Enum.Font.GothamBlack
	n.line.Thickness = math.clamp(px / 11, 1.5, 4)
	local w, h = math.ceil((utf8.len(o.text) or #o.text) * px * 0.6) + 6, px + 4
	n.label.Size = UDim2.fromOffset(w, h)

	local side = 1
	if o.target then
		side = sides[o.target] or 1
		sides[o.target] = -side
	end
	local p = camera and camera:WorldToViewportPoint(o.position) or Vector3.zero
	local seen = camera and p.Z > 0 -- цель за спиной камеры к краю экрана не прижимаем
	local busy = {}
	for i, other in ipairs(living) do
		busy[i] = other.box
	end
	-- полоски над существами цифры не закрывают
	for _, bar in ipairs(camera and playerGui:GetChildren() or {}) do
		if bar.Name == "CreepBar" and bar.Enabled and bar.Adornee then
			local b = camera:WorldToViewportPoint(bar.Adornee.Position + bar.StudsOffsetWorldSpace)
			local bw, bh = bar.Size.X.Offset, bar.Size.Y.Offset
			table.insert(busy, { b.X, b.Y - bar.SizeOffset.Y * bh, bw, bh })
		end
	end
	n.dx, n.dy = J.place(p.X, p.Y, w, h, busy, side, seen and camera.ViewportSize.X, seen and camera.ViewportSize.Y)
	n.box = { p.X + n.dx, p.Y + n.dy, w, h }
	draw(n)
	n.gui.Enabled = true
	table.insert(living, n)
end

-- Графику переключили посреди боя: лишнее убираем сразу, сначала чужие и старые
LiteMode.Changed:Connect(function()
	local set = LiteMode.get("DamageNumbers", DEFAULT)
	while #living > set.Max do
		release(J.evict(living, true))
	end
end)

-- Обычный удар своего героя: с ним сравниваются остальные
function N.learn(amount)
	J.learn(typical, amount)
end

RunService.RenderStepped:Connect(function(dt)
	for i = #living, 1, -1 do
		local n = living[i]
		n.t += math.min(dt, 0.25)
		if n.t >= n.life then
			release(i)
		else
			draw(n)
		end
	end
end)

return N
