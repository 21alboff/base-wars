-- ModuleScript "HitPunch" -> StarterPlayerScripts.Client
-- Сочное попадание по приёмам из ролика ilias «How to make hits punchy» (22.12):
--   1. цель на миг становится белой;
--   2. искры-осколки летят по направлению удара, а не во все стороны;
--   3. тело цели замирает, отлетает с наклоном и возвращается;
--   4. погибший лопается, как шарик, на кубики своего цвета.
-- Звук, замирание бьющего и дрожь камеры включает тот, чей это удар (HeroCombat).
-- Только картинка: урон, настоящий тычок и гибель считает сервер. Сдвиг тела спрашивают у Punch.bend те, кто
-- двигает модели: CreepLife — существ, BattleFX — бойцов.
-- Эффекты живут от 0,2 с: на 6–9 кадрах в секунду более короткие не видны.

local BossBodies = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("BossViewRules")).Bodies
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local Punch = {}

local WHITE_TIME = 0.2
local FREEZE = 0.09 -- столько цель стоит на месте, прежде чем отлететь
local FLY = 0.36 -- отлёт и возврат
local rgb = Color3.fromRGB
Punch.STEEL = { rgb(255, 232, 130), rgb(255, 150, 50) } -- жёлтый и оранжевый, как в ролике

local folder = Instance.new("Folder")
folder.Name = "HitPunch"
folder.Parent = workspace

------------------------------------------------------------------
-- 1. Белая вспышка. Highlight дорогой, поэтому их немного, а бою армий достаётся только часть.
------------------------------------------------------------------
local GuiService = game:GetService("GuiService")
local WHITE_GAP = 0.36 -- одна цель белеет не чаще трёх раз в секунду, сколько бы героев её ни били: частое мигание утомляет глаза
local whiteAt = setmetatable({}, { __mode = "k" }) -- [модель] = когда началась последняя белая вспышка
local glows = {} -- { hl, untilT, model }
local function limits()
	if LiteMode.isOn() then
		return 3, 1
	end
	return 7, 3
end

function Punch.white(model, army, color)
	if not model or not model.Parent then
		return false
	end
	local now = os.clock()
	if not color and now - (whiteAt[model] or -math.huge) < WHITE_GAP then
		return false
	end
	local all, forArmy = limits()
	local free, busy = nil, 0
	for _, g in ipairs(glows) do
		if g.untilT > now then
			busy += 1
			if g.model == model then
				free = g
				break
			end
		else
			free = free or g
		end
	end
	local again = free and free.untilT > now
	if not again and busy >= (army and forArmy or all) then
		return false
	end
	if not free then
		local hl = Instance.new("Highlight")
		hl.OutlineTransparency = 1
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Enabled = false
		hl.Parent = folder
		free = { hl = hl }
		table.insert(glows, free)
	end
	if not color then
		whiteAt[model] = now
	end
	free.model, free.untilT = model, now + WHITE_TIME
	-- гигант и высокий босс занимают пол-экрана: белеют слегка, чтобы вспышка не слепила и не прятала их целиком
	local look = model:GetAttribute("Look")
	local soft = GuiService.ReducedMotionEnabled == true or not color and (look == 3 or BossBodies[look] ~= nil)
	free.hl.FillTransparency = soft and 0.65 or 0.05
	free.hl.FillColor = color or Color3.new(1, 1, 1)
	free.hl.Adornee = model
	free.hl.Enabled = true
	task.delay(WHITE_TIME + 0.01, function()
		if os.clock() >= free.untilT then
			free.hl.Enabled = false
			free.hl.Adornee = nil
		end
	end)
	return true
end

------------------------------------------------------------------
-- 2. Искры по ходу удара
------------------------------------------------------------------
local EMITTERS = 8
local emitters, nextEmitter = {}, 0
local function spray(pos, dir, colors, count, power)
	nextEmitter = nextEmitter % EMITTERS + 1
	local e = emitters[nextEmitter]
	if not e then
		local a = Instance.new("Attachment")
		a.Name = "HitPunch"
		a.Parent = workspace.Terrain
		local pe = Instance.new("ParticleEmitter")
		pe.Rate = 0
		pe.LightInfluence = 0
		pe.LightEmission = 1
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.EmissionDirection = Enum.NormalId.Front
		pe.Lifetime = NumberRange.new(0.35, 0.6)
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
		pe.Drag = 3
		pe.Acceleration = Vector3.new(0, -16, 0)
		pe.Parent = a
		e = { a, pe }
		emitters[nextEmitter] = e
	end
	e[1].WorldCFrame = CFrame.lookAt(pos, pos + (dir or Vector3.yAxis) + Vector3.new(0.001, 0, 0))
	e[2].SpreadAngle = dir and Vector2.new(24, 24) or Vector2.new(180, 180)
	e[2].Speed = NumberRange.new(14 * power, 34 * power)
	e[2].Color = ColorSequence.new(colors[1], colors[2])
	e[2]:Emit(Fx.n(count))
end

-- Крупные ромбы: их видно и на слабом компьютере
local function shards(pos, dir, colors, count, power)
	for i = 1, Fx.n(count) do
		local v = dir * Fx.rand(16, 30) * power + Vector3.new(Fx.rand(-6, 6), Fx.rand(0, 9), Fx.rand(-6, 6)) * power
		local s = Fx.rand(0.3, 0.55) * (0.7 + power * 0.3)
		Fx.solid({ color = colors[i % 2 + 1], life = Fx.rand(0.4, 0.6), step = function(k, t)
			local at = pos + v * (t - t * t * 0.7) - Vector3.new(0, 15 * t * t, 0)
			return CFrame.lookAt(at, at + v) * CFrame.Angles(0, 0, 0.785), Vector3.new(s, s, s * 2.6) * math.max(0.05, 1 - k * k), 0
		end })
	end
end

------------------------------------------------------------------
-- 3. Отлёт тела
------------------------------------------------------------------
local jolts = setmetatable({}, { __mode = "k" }) -- [модель] = { t, dir, power }

-- Доля отлёта в момент age после удара: сначала тело чуть качнулось и замерло, потом рывок и возврат
function Punch.curve(age)
	if age < 0 or age >= FREEZE + FLY then
		return 0, 0
	end
	if age < FREEZE then
		return 0.3, 0
	end
	local x = (age - FREEZE) / FLY
	local push = x < 0.25 and 0.3 + 0.7 * math.sin(x / 0.25 * math.pi / 2) or (1 + math.cos((x - 0.25) / 0.75 * math.pi)) / 2
	return push, math.sin(x * math.pi)
end

-- Для зверя: сдвиг по земле в осях cf, ось и угол наклона. Лапы едут вместе с телом (CreepLife): когда тело улетало
-- от стоящих лап, волка корёжило от каждого удара. nil — тело спокойно
function Punch.shove(model, cf, now)
	local j = jolts[model]
	if not j or now - j.t >= FREEZE + FLY then
		return nil
	end
	local push = Punch.curve(now - j.t)
	return cf:VectorToObjectSpace(j.dir * push * j.power), cf:VectorToObjectSpace(Vector3.yAxis:Cross(j.dir)), push * 0.14 * math.min(j.power, 1.4)
end

-- Сдвиг модели в осях её корня cf; h — высота корня над ступнями, наклон идёт вокруг ступней. nil — тело спокойно.
function Punch.bend(model, cf, h, now)
	local j = jolts[model]
	if not j then
		return nil
	end
	local age = now - j.t
	if age >= FREEZE + FLY then
		jolts[model] = nil
		return nil
	end
	local push, hop = Punch.curve(age)
	local shift = cf:VectorToObjectSpace(j.dir * push * 1.5 * j.power + Vector3.new(0, hop * 0.5 * j.power, 0))
	local axis = cf:VectorToObjectSpace(Vector3.yAxis:Cross(j.dir))
	return CFrame.new(shift) * CFrame.new(0, -h, 0) * CFrame.fromAxisAngle(axis, push * 0.42 * math.min(j.power, 1.4)) * CFrame.new(0, h, 0)
end

------------------------------------------------------------------
-- Попадание целиком. o: dir (куда бьют, nil — неизвестно), power (1 обычный, 1.5 третий удар, 2 сильный),
-- colors, army — удар бойца или башни (эффект скромнее), stiff — доля отлёта у тяжёлых (голем, тролль)
------------------------------------------------------------------
function Punch.hit(model, pos, o)
	local power = o.power or 1
	local stiff = o.stiff or (model and model:GetAttribute("Look") == 3 and 0.3) or 1 -- гиганта удар почти не сдвигает
	local dir = o.dir and Vector3.new(o.dir.X, 0, o.dir.Z)
	dir = dir and dir.Magnitude > 0.05 and dir.Unit or nil
	local colors = o.colors or Punch.STEEL
	Punch.white(model, o.army)
	if model and dir then
		jolts[model] = { t = os.clock(), dir = dir, power = power * stiff }
	end
	local from = dir and pos + dir * 0.8 or pos
	if o.army then
		spray(from, dir, colors, 3 + power * 2, 0.8)
	else
		spray(from, dir, colors, 6 + power * 5, 0.8 + power * 0.25)
		if dir then
			shards(from, dir, colors, 3 + power * 2, 0.8 + power * 0.25)
		end
	end
end

-- Заряд посоха ещё летит, а сервер уже засчитал удар: гибель показываем, когда заряд долетит
local due = setmetatable({}, { __mode = "k" }) -- [модель] = os.clock прилёта
function Punch.expect(model, at)
	if model then
		due[model] = math.max(due[model] or 0, at)
	end
end
function Punch.arrived(model, now)
	return now >= (due[model] or 0)
end
function Punch.timeLeft(model, now)
	return math.max(0, (due[model] or 0) - now)
end

-- Удар героя запоминаем: бойца, которого добил герой, BattleFX лопает, остальные падают как раньше
local heroHit = setmetatable({}, { __mode = "k" })
function Punch.markHero(model)
	if model then
		heroHit[model] = os.clock()
	end
end
function Punch.byHero(model)
	return os.clock() - (heroHit[model] or -math.huge) < 0.7
end

------------------------------------------------------------------
-- 4. Хлопок: модель исчезает, вместо неё разлетаются кубики её цвета
------------------------------------------------------------------
function Punch.hide(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
		elseif d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then
			d.Enabled = false
		end
	end
end

function Punch.pop(model, pos, size, colors)
	Punch.hide(model)
	local r = math.clamp(size, 1, 6)
	local dir = jolts[model] and jolts[model].dir * 5 or Vector3.zero -- кубики сносит туда же, куда бил удар
	jolts[model] = nil
	Fx.ball({ center = pos, r = r * 0.6, r1 = r * 1.25, color = Color3.new(1, 1, 1), life = 0.22, alpha = 0.75 })
	for i = 1, Fx.n(10 + r * 2) do
		local a, lift = Fx.rand(0, 6.28), Fx.rand(-0.3, 1)
		local out = Vector3.new(math.cos(a), lift, math.sin(a))
		local v = out * Fx.rand(8, 17) * (0.7 + r * 0.15) + dir + Vector3.new(0, 7, 0)
		local s, spin = Fx.rand(0.35, 0.8) * (0.7 + r * 0.15), Fx.rand(4, 11)
		Fx.solid({ color = colors[i % #colors + 1], material = Enum.Material.SmoothPlastic, life = Fx.rand(0.6, 0.95), step = function(k, t)
			return CFrame.new(pos + out * r * 0.4 + v * t - Vector3.new(0, 24 * t * t, 0)) * CFrame.Angles(a + t * spin, t * spin, a),
				Vector3.one * s * math.max(0.05, k > 0.6 and (1 - k) / 0.4 or 1), 0
		end })
	end
	spray(pos, nil, Punch.STEEL, 12, 1)
end

return Punch
