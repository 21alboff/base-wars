-- ModuleScript "HealthJuice" -> StarterPlayerScripts.Client
-- Живая полоска здоровья (ролик ilias 23.12): плавный спад, белый кусок потерянного, вспышка, дрожь и толчок
-- при ударе, цвет по остатку, при лечении плавное наполнение с искрами на краю. Счёт — Shared/DamageJuice.lua.
-- Одна кисть на все полоски: свою (SkillsUI), существ (CreepBars), босса Арены (TrialBoss), армии (ArmyBars).
-- Каждый кадр считаются только полоски, которые сейчас движутся.
--
-- HealthJuice.new({ fill =, trail =, frame = что дрожит, shake = пиксели, punch = false — без толчка размером,
--   sparks = где рисовать искры лечения, width = f(доля) -> UDim2, onShow = f(видимая доля) })
-- :set(доля) — новое здоровье, :snap(доля) — сразу, без движения.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local J = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DamageJuice"))

local Juice = {}
Juice.__index = Juice

local WHITE = Color3.new(1, 1, 1)
Juice.CHUNK = Color3.fromRGB(255, 250, 240) -- в ролике красный и оранжевый кусок сливаются с полоской, белый виден
local SPARKS = 6
local SPARK_LIFE = 0.45
local SPARK_COLORS = { Color3.fromRGB(255, 232, 130), WHITE, Color3.fromRGB(170, 255, 170) }

local rng = Random.new()
local active = {} -- [полоска] = true

local function scaleWidth(s)
	return UDim2.fromScale(s, 1)
end

local function newSpark(parent)
	local f = Instance.new("Frame")
	f.Name = "Spark"
	f:SetAttribute("ThemeRole", "deco") -- тема интерфейса его не перекрашивает
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BorderSizePixel = 0
	f.Rotation = 45
	f.ZIndex = 2 -- под числами
	f.Visible = false
	f.Parent = parent
	return { f = f, t = math.huge }
end

function Juice.new(o)
	local self = setmetatable({ o = o, bar = J.bar(1), width = o.width or scaleWidth, sparks = {}, nextSpark = 0, sparkWait = 0 }, Juice)
	o.trail.BackgroundColor3 = Juice.CHUNK
	if o.frame and o.punch ~= false then
		self.scale = Instance.new("UIScale")
		self.scale.Name = "Punch"
		self.scale.Parent = o.frame
	end
	self:draw()
	return self
end

-- Тёмная подложка под белыми числами: на светло-зелёной, жёлтой и белой части полоски их иначе не прочесть на солнце.
-- Возвращает f(надпись) — подогнать ширину под текст.
function Juice.plate(frame, z)
	local f = Instance.new("Frame")
	f.Name = "Plate"
	f:SetAttribute("ThemeRole", "deco")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
	f.BackgroundTransparency = 0.35
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = frame
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 5)
	c.Parent = f
	return function(text)
		f.Size = UDim2.new(0, (utf8.len(text) or #text) * 8.4 + 10, 1, -4)
	end
end

function Juice:draw()
	local o, b = self.o, self.bar
	local flash, grow, sx, sy = J.punch(b)
	if GuiService.ReducedMotionEnabled == true then
		flash, grow, sx, sy = flash * 0.4, 0, 0, 0 -- «Уменьшение движения» в настройках Roblox
	end
	local r, g, bl = J.color(b.fill)
	o.fill.Size = self.width(b.fill)
	o.fill.Visible = b.fill > 0
	o.fill.BackgroundColor3 = Color3.fromRGB(math.floor(r + 0.5), math.floor(g + 0.5), math.floor(bl + 0.5)):Lerp(WHITE, flash * 0.8)
	o.trail.Size = self.width(b.chunk)
	o.trail.Visible = b.chunk > b.fill
	if self.scale then
		self.scale.Scale = 1 + grow
	end
	if o.frame then
		-- раскладка может переставить полоску посреди дрожи: тогда отсчитываем от нового места
		if o.frame.Position ~= self.put then
			self.home = o.frame.Position
		end
		local s = o.shake or 3
		local x, y = sx * s, sy * s
		if x ~= 0 or y ~= 0 then
			self.put = self.home + UDim2.fromOffset(x, y)
			o.frame.Position = self.put
		elseif self.put then
			o.frame.Position = self.home
			self.put = nil
		end
	end
	if o.onShow then
		o.onShow(b.fill)
	end
end

function Juice:spark(dt)
	local o, b = self.o, self.bar
	self.sparkWait -= dt
	if b.healing and b.goal - b.fill > J.SPARK_GAP and self.sparkWait <= 0 then
		self.sparkWait = 0.05
		self.nextSpark = self.nextSpark % SPARKS + 1
		local s = self.sparks[self.nextSpark]
		if not s then
			s = newSpark(o.sparks)
			self.sparks[self.nextSpark] = s
		end
		s.t = 0
		s.x, s.y = b.fill, rng:NextNumber(0.1, 0.9)
		s.vx, s.vy = rng:NextNumber(4, 34), rng:NextNumber(-46, 12)
		s.size = rng:NextNumber(5, 9)
		s.f.BackgroundColor3 = SPARK_COLORS[rng:NextInteger(1, #SPARK_COLORS)]
		s.f.Visible = true
	end
	local alive = false
	for _, s in pairs(self.sparks) do
		if s.t < SPARK_LIFE then
			s.t += dt
			local k = math.min(1, s.t / SPARK_LIFE)
			local size = s.size * (1 - k * k)
			s.f.Size = UDim2.fromOffset(size, size)
			s.f.Position = UDim2.new(s.x, s.vx * s.t, s.y, s.vy * s.t)
			s.f.Rotation = 45 + 160 * k
			s.f.BackgroundTransparency = k * k
			if k >= 1 then
				s.f.Visible = false
			else
				alive = true
			end
		end
	end
	return alive
end

function Juice:step(dt)
	local busy = J.step(self.bar, dt)
	if self.o.sparks and self:spark(dt) then
		busy = true
	end
	self:draw()
	return busy
end

function Juice:set(ratio)
	if ratio ~= self.bar.goal then
		J.set(self.bar, ratio)
		active[self] = true
	end
end

function Juice:snap(ratio)
	J.snap(self.bar, ratio)
	for _, s in pairs(self.sparks) do
		s.t, s.f.Visible = math.huge, false
	end
	active[self] = nil
	self:draw()
end

function Juice:destroy()
	active[self] = nil
end

RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 0.25)
	for bar in pairs(active) do
		if not bar:step(dt) then
			active[bar] = nil
		end
	end
end)

return Juice
