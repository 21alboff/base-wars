-- LocalScript "HeroCombat" -> StarterPlayerScripts.Client
-- Управление героем и ощущение боя: взмахи меча, серия ударов, сильный удар, спринт с выносливостью,
-- отбрасывание от тычка, стоп-кадр, вспышки и цифры урона. Две способности класса — в SkillsUI.
-- Взмах рисуется сразу у игрока, по кому попал, тоже находит клиент. Сервер (Server.Heroes) проверяет и считает урон.
--
-- Компьютер: ЛКМ удар, удерживать ЛКМ — серия ударов, удерживать R — сильный удар, Shift (удерживать) — спринт, Пробел — прыжок.
-- Геймпад: R2 удар, удерживать R2 — серия, удерживать L2 — сильный удар.
-- Телефон: кнопка «Удар», подержать «Сильный» — сильный удар. Спринт: зажать джойстик и увести палец дальше от точки
-- нажатия, за край джойстика, в любую сторону; вернул палец ближе — снова шаг.
-- Автоатака на телефоне: зажать «Удар» — герой сам бьёт, тот же палец ведёт камеру, как обычный свайп.
-- Стик чуть сдвинут — герой идёт медленно, у края бежит (это делает сам Roblox).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SoundBank = require(Shared:WaitForChild("SoundBank"))
local Sight = require(Shared:WaitForChild("Sight"))
local H = Config.Hero

local remotes = ReplicatedStorage:WaitForChild("HeroRemotes")
local AttackEvent = remotes:WaitForChild("Attack")
local ActionEvent = remotes:WaitForChild("Action")
local HitEvent = remotes:WaitForChild("Hit")
local KnockEvent = remotes:WaitForChild("Knock")
local StaffEvent = remotes:WaitForChild("StaffBolt")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

------------------------------------------------------------------
-- Персонаж и плечо с мечом
------------------------------------------------------------------
local character, humanoid, root = nil, nil, nil
local baseWalkSpeed = 16

local function bindCharacter(c)
	character = c
	humanoid = c:WaitForChild("Humanoid")
	root = c:WaitForChild("HumanoidRootPart")
	baseWalkSpeed = humanoid.WalkSpeed
end

player.CharacterAdded:Connect(bindCharacter)
if player.Character then
	task.spawn(bindCharacter, player.Character)
end

local function alive()
	return humanoid ~= nil and root ~= nil and humanoid.Health > 0 and character.Parent ~= nil
end

------------------------------------------------------------------
-- Взмахи: поворот плеча. forward — насколько рука поднята вперёд (0 — опущена, 90 — вперёд, 180 — вверх),
-- yaw — поворот по горизонтали (плюс — влево, минус — вправо).
--
-- Плечо бывает двух видов. У старых аватаров это Motor6D: поворачиваем его C0.
-- У новых аватаров Roblox через полсекунды после появления пересобирает тело и ставит суставы
-- AnimationConstraint: у них C0 нет (только чтение), поэтому пишем поворот в Transform каждый кадр,
-- поверх анимации ходьбы. Сам поворот твиним в CFrameValue, а к плечу его прикладывает PreSimulation.
-- Плечо ищется заново, если старое удалено вместе с рукой.
------------------------------------------------------------------
local shoulder, shoulderC0 = nil, nil
local poseValue = Instance.new("CFrameValue") -- текущий поворот плеча относительно покоя
poseValue.Name = "ShoulderPose"
poseValue.Parent = script -- SkillAction по нему держит посох навершием вперёд, а не за спину
local posing = false -- поворот не нулевой: пока он есть, плечо держим мы, а не анимация
local poseTween = nil

local function findShoulder()
	if shoulder and character and shoulder:IsDescendantOf(character) then
		return shoulder
	end
	shoulder, shoulderC0 = nil, nil
	if not character then
		return nil
	end
	local upper = character:FindFirstChild("RightUpperArm")
	local s = upper and upper:FindFirstChild("RightShoulder")
	if not s then
		local torso = character:FindFirstChild("Torso")
		s = torso and torso:FindFirstChild("Right Shoulder")
	end
	if s then
		shoulder = s
		if s:IsA("Motor6D") then
			shoulderC0 = s.C0
		end
	end
	return shoulder
end

-- roll — поворот руки вокруг её оси: +90 разворачивает клинок из «вверх» в «влево поперёк груди»
local function poseCFrame(forward, yaw, roll)
	return CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(forward), 0, 0) * CFrame.Angles(0, math.rad(roll or 0), 0)
end

local function applyPose()
	local s = findShoulder()
	if not s then
		return
	end
	local rot = poseValue.Value
	if character:GetAttribute("SkillPose") then
		-- идёт движение способности (SkillAction): плечо ведёт оно
		if s:IsA("Motor6D") then
			s.C0 = shoulderC0
		end
		return
	end
	if s:IsA("Motor6D") then
		s.C0 = CFrame.new(shoulderC0.Position) * rot * (shoulderC0 - shoulderC0.Position)
	elseif posing then
		-- AnimationConstraint: поворот поверх того, что поставила анимация
		s.Transform = rot
	end
end

local function tweenPose(target, duration, style)
	if poseTween then
		poseTween:Cancel()
	end
	posing = true
	poseTween = TweenService:Create(poseValue, TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Value = target,
	})
	poseTween:Play()
	return poseTween
end

local function pose(forward, yaw, duration, style, roll)
	tweenPose(poseCFrame(forward, yaw, roll), duration, style)
end

local function restPose(duration)
	local t = tweenPose(CFrame.new(), duration or 0.2)
	t.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			posing = false
			applyPose() -- Motor6D возвращается в покой
		end
	end)
end

-- PreSimulation идёт после того, как Animator записал позу ходьбы: наш поворот ложится поверх неё.
-- В RenderStepped запись в Transform затиралась анимацией и рука не поднималась.
RunService.PreSimulation:Connect(function()
	if posing then
		applyPose()
	end
end)

player.CharacterAdded:Connect(function()
	if poseTween then
		poseTween:Cancel()
	end
	poseValue.Value = CFrame.new()
	posing = false
	shoulder, shoulderC0 = nil, nil
end)

-- Удар всем телом рисует SkillAction: серия из трёх разных ударов, зарядка и сильный удар (Shared.SkillPoses).
-- Вернёт false у старого тела R6: там остаётся прежний взмах одной рукой.
local function bodyStrike(what)
	local f = workspace:FindFirstChild("SkillAction")
	local e = f and f:FindFirstChild("Strike")
	if not e or not character or not character:FindFirstChild("UpperTorso") then
		return false
	end
	e:Fire(what)
	return true
end

-- Замах и удар для каждого удара серии: { замах forward, yaw }, { конец удара forward, yaw }
local SWINGS = {
	{ { 130, -45 }, { 45, 45 } }, -- справа налево
	{ { 130, 45 }, { 45, -45 } }, -- слева направо
	{ { 170, 0 }, { 20, 0 } }, -- сверху, тяжелее
}

------------------------------------------------------------------
-- Скорость: спринт, зарядка, оглушение и стоп-кадр замедляют героя
------------------------------------------------------------------
local depositing = false -- держит кнопку «В казну»
-- меч опущен, только пока сервер правда принимает золото (атрибут Depositing): вдали от своей казны
-- «В казну» ничего не делает и атаку не сбивает
-- «Казна принимает здесь»: сервер ставит Depositing = "near" у сундука; "away" — только подсказка,
-- вдали от сундука удар не сбивается
local function acceptingHere()
	return player:GetAttribute("Depositing") == "near"
end
local function depositingNow()
	return depositing and acceptingHere()
end
-- Поколение ввода: растёт при каждом сбросе жестов (смерть, меню, фокус, пушка). Удар, начатый до
-- сброса, свою половину (попадание) после него не посылает.
local inputGen = 0
local charging = false
local chargeStart = 0
local stunUntil = 0
local hitStopUntil = 0
local runTime = 0 -- сколько секунд подряд идёт спринт: для удара с разбега
local SP = H.sprint
local stamina = SP.stamina
local lastSprintAt = -math.huge
local sprintLocked = false -- выдохся: спринт вернётся, когда полоска наберётся на четверть
local wantSprintKey = false
local wantSprintTouch = false
local sprinting = false

local function maxStamina()
	return SP.stamina * (player:GetAttribute("StaminaMult") or 1)
end

-- Полоска выносливости под героем: видна, пока не полная
local staminaGui = Instance.new("ScreenGui")
staminaGui.Name = "Stamina"
staminaGui.ResetOnSpawn = false
staminaGui.Parent = player:WaitForChild("PlayerGui")
local staminaBack = Instance.new("Frame")
staminaBack.Size = UDim2.fromOffset(120, 8)
staminaBack.Position = UDim2.new(0.5, -60, 0.62, 0)
staminaBack.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
staminaBack.BackgroundTransparency = 0.3
staminaBack.BorderSizePixel = 0
staminaBack.Visible = false
staminaBack.Parent = staminaGui
local staminaFill = Instance.new("Frame")
staminaFill.Size = UDim2.fromScale(1, 1)
staminaFill.BackgroundColor3 = Color3.fromRGB(255, 210, 90)
staminaFill.BorderSizePixel = 0
staminaFill.Parent = staminaBack

-- Телефон: палец, который двигает джойстик (касание в левой нижней части экрана). Точка, где палец
-- коснулся, — центр джойстика Roblox; увёл палец дальше края в любую сторону — бег (правило в Shared.HeroCombat).
local Rules = require(Shared:WaitForChild("HeroCombat")).new(Config)
local stickTouch, stickStart = nil, nil

-- Касание кнопки интерфейса (умение, «Встать», окно) — не джойстик
local function onButton(p)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if not gui then
		return false
	end
	for _, o in ipairs(gui:GetGuiObjectsAtPosition(p.X, p.Y)) do
		if o:IsA("GuiButton") and o.Visible then
			return true
		end
	end
	return false
end

UserInputService.TouchStarted:Connect(function(input)
	local view = camera.ViewportSize
	local p = input.Position
	if not stickTouch and p.X < view.X * 0.45 and p.Y > view.Y * 0.35 and not onButton(p) then
		stickTouch, stickStart = input, Vector2.new(p.X, p.Y)
	end
end)
UserInputService.TouchMoved:Connect(function(input)
	if input ~= stickTouch then
		return
	end
	local view = camera.ViewportSize
	local d = Vector2.new(input.Position.X, input.Position.Y) - stickStart
	wantSprintTouch = Rules.touchSprint(d, Rules.stickRadius(view.X, view.Y), wantSprintTouch)
end)
UserInputService.TouchEnded:Connect(function(input)
	if input == stickTouch then
		stickTouch, stickStart = nil, nil
		wantSprintTouch = false
	end
end)

RunService.RenderStepped:Connect(function(dt)
	if not alive() then
		return
	end
	local now = os.clock()
	local mult = 1
	if charging then
		mult = math.min(mult, H.heavy.chargeSpeed)
	end
	if now < stunUntil or now < hitStopUntil then
		mult = 0
	end
	-- Спринт: пока зажат Shift (или палец на джойстике уведён за его край) и есть выносливость
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local full = maxStamina()
	if stamina <= 0 then
		sprintLocked = true
	elseif sprintLocked and stamina >= full * 0.25 then
		sprintLocked = false
	end
	sprinting = (wantSprintKey or wantSprintTouch) and moving and not sprintLocked and mult > 0 and not charging
	if sprinting then
		stamina = math.max(0, stamina - dt)
		lastSprintAt = now
		runTime += dt
	else
		runTime = 0
		if now - lastSprintAt >= SP.regenDelay then
			stamina = math.min(full, stamina + dt * full / SP.regenTime)
		end
	end
	staminaBack.Visible = stamina < full - 0.01
	staminaFill.Size = UDim2.fromScale(stamina / full, 1)
	staminaFill.BackgroundColor3 = sprintLocked and Color3.fromRGB(200, 90, 70) or Color3.fromRGB(255, 210, 90)

	-- Предметы и класс: сервер пишет множитель скорости в атрибут игрока; «Охота» и амулет ученика ускоряют на время
	local haste = 1
	if workspace:GetServerTimeNow() < (player:GetAttribute("HasteUntil") or 0) then
		haste = player:GetAttribute("HasteMult") or 1
	end
	humanoid.WalkSpeed = baseWalkSpeed * mult * (player:GetAttribute("SpeedMult") or 1) * haste * (sprinting and SP.speed or 1)
end)

------------------------------------------------------------------
-- Кого задел удар
------------------------------------------------------------------
-- Оружие класса: у мага посох бьёт зарядом издалека (reach больше, полоса уже), у остальных меч.
-- Сервер сам оставит ближнюю цель и проверит дальность; здесь только кого видно впереди.
-- В Коридоре испытаний в руке оружие Коридора, а не посох: бьёт вблизи и без заряда.
local function weapon()
	if player:GetAttribute("InTrials") then
		return nil
	end
	local HC = Config.HeroClasses
	local c = player:GetAttribute("HeroClass")
	local cls = HC[c] and c ~= "order" and HC[c] or HC[HC.order[1]]
	local w = cls and cls.weapon
	return w and w.ranged and w or nil
end

local function reachNow()
	local w = weapon()
	return w and (w.reach + (player:GetAttribute("ReachBonus") or 0)) or H.reach, w and w.width or H.width
end

local function findTargets()
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { character }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local reach, width = reachNow()
	local boxCf = root.CFrame * CFrame.new(0, 0, -reach / 2)
	local parts = workspace:GetPartBoundsInBox(boxCf, Vector3.new(width, 9, reach + 1), params)
	local found, list = {}, {}
	local mySide = player:GetAttribute("MatchSide")
	for _, p in ipairs(parts) do
		-- вражеский солдат на линии: у его модели атрибуты Soldier и Side
		local soldier = p:FindFirstAncestorOfClass("Model")
		while soldier and not soldier:GetAttribute("Soldier") do
			soldier = soldier:FindFirstAncestorOfClass("Model")
		end
		if soldier and mySide and soldier:GetAttribute("Side") ~= mySide and not found[soldier] then
			found[soldier] = true
			table.insert(list, soldier)
		end
		local model = p:FindFirstAncestorOfClass("Model")
		while model and not model:FindFirstChildOfClass("Humanoid") do
			model = model:FindFirstAncestorOfClass("Model")
		end
		if model and model ~= character and not found[model] then
			local hum = model:FindFirstChildOfClass("Humanoid")
			-- свои не в счёт: иначе союзник рядом «съедал» единственный заряд посоха (отчёт dot 65)
			local other = Players:GetPlayerFromCharacter(model)
			local friend = mySide ~= nil and (model:GetAttribute("Side") == mySide
				or (other ~= nil and other:GetAttribute("MatchSide") == mySide)
				or model:GetAttribute("Summon") == true) -- скелеты Повелителя бьют только зверей, мишенью не бывают
			if hum and hum.Health > 0 and not friend then
				found[model] = true
				table.insert(list, model)
			end
		end
	end
	-- сервер принимает не больше 8 целей: оставляем ближайших, а не отбрасываем весь удар
	if #list > 8 then
		local dist = {}
		for _, m in ipairs(list) do
			local r = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
			dist[m] = r and (r.Position - root.Position).Magnitude or math.huge
		end
		table.sort(list, function(a, b)
			return dist[a] < dist[b]
		end)
		for i = #list, 9, -1 do
			list[i] = nil
		end
	end
	return list
end

-- Мягкое наведение: удар доворачивает героя к ближайшей цели в конусе 150° (по 75° в стороны),
-- а если там никого — к ближайшему врагу вплотную с любой стороны (волки обходят героя; на телефоне джойстиком
-- целиться трудно, живой тест в Studio). Свои солдаты и свои герои не в счёт.
local AIM_HALF = math.cos(math.rad(75))
-- Телефон, зажат «Удар» (автоатака): герой смотрит туда же, куда камера, и бьёт туда (HeroAttackCamera ниже).
-- Тогда доворот к цели только впереди, без разворота к врагу за спиной.
local facingCamera = false
local function softAim()
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { character }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z).Unit
	local reach = reachNow()
	local best, bestDist = nil, reach + 4
	local near, nearDist = nil, H.reach + 1 -- вплотную со спины доворачиваемся только на дистанцию меча
	local seen = {}
	local mySide = player:GetAttribute("MatchSide")
	for _, p in ipairs(workspace:GetPartBoundsInRadius(root.Position, reach + 4, params)) do
		local model = p:FindFirstAncestorOfClass("Model")
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		local friend = model and mySide ~= nil and model:GetAttribute("Side") == mySide
		local other = model and Players:GetPlayerFromCharacter(model)
		if other and mySide ~= nil and other:GetAttribute("MatchSide") == mySide then
			friend = true
		end
		if hum and hum.Health > 0 and not seen[model] and not friend then
			seen[model] = true
			local troot = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
			if troot then
				local offset = troot.Position - root.Position
				offset = Vector3.new(offset.X, 0, offset.Z)
				local d = offset.Magnitude
				if d > 0.5 and d < bestDist and flatLook:Dot(offset.Unit) > AIM_HALF then
					best, bestDist = offset, d
				end
				if d > 0.5 and d < nearDist then
					near, nearDist = offset, d
				end
			end
		end
	end
	if not facingCamera then
		best = best or near
	end
	if best then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + best)
	end
end

local Show = require(script.Parent:WaitForChild("SkillShow"))

------------------------------------------------------------------
-- Попадание (приёмы из ролика ilias): белая вспышка, искры по ходу удара, отлёт цели — HitPunch; у своего удара ещё
-- звук, короткое замирание, отдача назад и дрожь камеры. Свой удар рисуем сразу, в момент касания: ответ сервера
-- приходит на пинг позже, и удар казался ватным. Сервер потом присылает цифру урона.
------------------------------------------------------------------
local Punch = require(script.Parent:WaitForChild("HitPunch"))
local drawn = setmetatable({}, { __mode = "k" }) -- [цель] = до какого времени ждём ответа сервера на уже нарисованный удар
local swingSign = 1
local lastFeel = -math.huge

local function playSound(position, power)
	power = power or 1
	local ids = Config.Sounds and Config.Sounds.Enabled and Config.Sounds.Melee
	local slot = ids and ids[1] and SoundBank.claim(0.8) -- общий микшер (Shared.SoundBank)
	if not slot then
		return
	end
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = ids[1]
	sound.Volume = (Config.Sounds.Volume or 0.5) * (0.85 + 0.15 * power)
	sound.PlaybackSpeed = 1.08 - 0.12 * power + math.random() * 0.16 -- сильный удар звучит ниже и громче
	sound.Parent = holder
	SoundBank.bind(slot, sound)
	sound:Play()
	Debris:AddItem(holder, 2)
end

local function feel(folderName, name, ...)
	local f = workspace:FindFirstChild(folderName)
	local e = f and f:FindFirstChild(name)
	if e then
		e:Fire(...)
	end
end

-- Что чувствует бьющий: один раз за удар, даже если задело нескольких
local function ownImpact(power, ranged)
	local now = os.clock()
	if now - lastFeel < 0.15 then
		return
	end
	lastFeel = now
	swingSign = -swingSign
	local strong = power >= 2
	hitStopUntil = now + (strong and H.hitStop.heavy or H.hitStop.light)
	feel("CombatFeel", "Rumble", 0.1 + 0.15 * power, 0.12 + 0.05 * power)
	if ranged then
		return -- отдача посоха уже была при выстреле
	end
	feel("CombatFeel", "Kick", (strong and 3.5 or 1.6 * power) * swingSign, strong and -1.4 or -0.5, strong and -4 or -1.5)
	task.delay(0.05, feel, "SkillAction", "Freeze", 0.05 + 0.05 * power, 0.2 + 0.35 * power) -- серп успевает раскрыться
end

-- from — откуда бьют (nil — неизвестно), attacker — игрок, чей это удар
local function impact(target, position, from, power, attacker, ranged)
	if not SoundBank.staffHit({ attacker = ranged and attacker or nil, position = position }) then -- у посоха свой звук (Audio)
		playSound(position, power)
	end
	if target and target.Parent then
		local mage = ranged and Show.PAL.mage
		Punch.hit(target, position, {
			dir = from and position - from,
			power = power,
			colors = mage and { mage.core, mage.accent } or nil,
			stiff = target:GetAttribute("Soldier") and 1 or target:FindFirstChild("ArmR") and 0.3 or 0.7, -- зверя ещё толкает сервер
		})
	end
	if attacker == player then
		ownImpact(power, ranged)
	end
end

-- Существа Коридора испытаний: их не ведёт CreepLife, поэтому погибшего лопаем здесь
local function popTrialMonster(target)
	local hum = target and target:GetAttribute("TrialMonster") and target:FindFirstChildOfClass("Humanoid")
	local troot = hum and (target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart)
	if not troot then
		return
	end
	local body = target:FindFirstChild("Body") or target:FindFirstChild("Torso") or troot
	local head = target:FindFirstChild("Head") or body
	local colors = { body.Color, head.Color, body.Color:Lerp(Color3.new(1, 1, 1), 0.25) } -- погибшего сервер красит в серый
	task.delay(0.12, function()
		if target.Parent and hum.Health <= 0 then
			Punch.pop(target, troot.Position, body.Size.Magnitude / 2, colors)
		end
	end)
end

-- Свой удар мечом: по кому он точно пройдёт на сервере (те же дальность, сектор, высота и стены)
local function drawOwnHits(targets, power)
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local reach = reachNow()
	for _, t in ipairs(targets) do
		local troot = t:FindFirstChild("HumanoidRootPart") or t.PrimaryPart
		if troot and not Players:GetPlayerFromCharacter(t) then
			local offset = Vector3.new(troot.Position.X - root.Position.X, 0, troot.Position.Z - root.Position.Z)
			if offset.Magnitude <= reach + 2 and (offset.Magnitude < 2 or look:Dot(offset.Unit) > -0.2)
				and math.abs(troot.Position.Y - root.Position.Y) <= (H.reachHeight or 8)
				and Sight.clear(root.Position, troot.Position, { character, t }, player:GetAttribute("MatchSide")) then
				drawn[t] = os.clock() + 0.6
				Punch.markHero(t)
				impact(t, troot.Position, root.Position, power, player, false)
			end
		end
	end
end

------------------------------------------------------------------
-- Посох мага: светящийся заряд летит от навершия к цели (или на всю дальность, если промах),
-- чтобы дальний бой было видно (замечание ilias: «у мага должна быть дальняя атака»).
-- Свой выстрел рисуем сразу при нажатии, чужие приходят с сервера (StaffBolt).
------------------------------------------------------------------
local staffLandsAt = 0 -- когда свой последний заряд долетит
local STAFF_SPEED = 120 -- стадов в секунду: 26 стадов за ~0,2 с, полёт видно, но урон не «опаздывает»
local staffFolder = Instance.new("Folder")
staffFolder.Name = "StaffShots"
staffFolder.Parent = workspace

local function staffColor()
	local c = Config.HeroClasses.mage.color
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- power — номер удара серии (третий ярче) или "heavy": только для вида
local function staffShot(from, to, heavy, power)
	Show.staffShot(from, to, power or (heavy and "heavy" or 1))
	local d = to - from
	if d.Magnitude < 0.5 then
		return
	end
	local color = staffColor()
	local size = heavy and 1.5 or 0.9
	local bolt = Instance.new("Part")
	bolt.Name = "StaffBolt"
	bolt.Shape = Enum.PartType.Ball
	bolt.Size = Vector3.new(size, size, size)
	bolt.Material = Enum.Material.Neon
	bolt.Color = color
	bolt.Anchored = true
	bolt.CanCollide = false
	bolt.CanQuery = false
	bolt.CanTouch = false
	bolt.CastShadow = false
	bolt.CFrame = CFrame.lookAt(from, to)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.35, 0)
	a0.Parent = bolt
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -size * 0.35, 0)
	a1.Parent = bolt
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Lifetime = 0.18
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = bolt
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = heavy and 12 or 8
	light.Brightness = 2
	light.Parent = bolt
	bolt.Parent = staffFolder
	local flight = d.Magnitude / STAFF_SPEED
	local tw = TweenService:Create(bolt, TweenInfo.new(flight, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + d) })
	tw:Play()
	tw.Completed:Connect(function()
		-- вспышка на месте попадания
		trail.Enabled = false
		TweenService:Create(bolt, TweenInfo.new(0.15), { Size = Vector3.new(size * 2.6, size * 2.6, size * 2.6), Transparency = 1 }):Play()
		Debris:AddItem(bolt, 0.3)
	end)
	Debris:AddItem(bolt, flight + 1)
end

-- Откуда вылетает заряд: из навершия посоха, если он в руке
local function staffTip()
	local staff = character and character:FindFirstChild("HeroSword")
	local orb = staff and staff:FindFirstChild("Orb")
	if orb then
		return orb.Position
	end
	return root.Position + Vector3.new(0, 1.5, 0) + root.CFrame.LookVector * 2
end

-- Свой выстрел: в ближнюю цель впереди, а без цели — по прямой на всю дальность посоха
local function shootStaff(targets, heavy, power)
	local reach = reachNow()
	local from = Sight.muzzle(root.Position, staffTip(), { character }, player:GetAttribute("MatchSide"))
	local look = root.CFrame.LookVector
	local best, bestD, victim = nil, math.huge, nil
	for _, t in ipairs(targets) do
		local troot = t:FindFirstChild("HumanoidRootPart") or t.PrimaryPart
		if troot then
			-- как на сервере: дальность по горизонтали, сектор ±60° перед магом (отчёт dot 99)
			local offset = Vector3.new(troot.Position.X - root.Position.X, 0, troot.Position.Z - root.Position.Z)
			local d = offset.Magnitude
			local flatAhead = Vector3.new(look.X, 0, look.Z).Unit
			local ahead = d < 2 or flatAhead:Dot(offset.Unit) > 0.5
			-- как на сервере: не по тем, кто сильно выше или ниже, и не сквозь стену (отчёт dot 78)
			local level = math.abs(troot.Position.Y - root.Position.Y) <= (H.reachHeight or 8)
			-- стена — тем же лучом, что на сервере (Shared.Sight.shotAt: по прямой от навершия к цели)
			-- порядок целей как у сервера (Heroes.nearestFirst): ближайшая по прямой в 3D (отчёт dot 105)
			local d3 = (troot.Position - root.Position).Magnitude
			if d3 < bestD and d <= reach + 2 and level and ahead then
				local hitAt = Sight.shotAt(root.Position, troot.Position, { character, t }, player:GetAttribute("MatchSide"))
				if hitAt then
					best, bestD, victim = hitAt, d3, t
				end
			end
		end
	end
	local flatLook = Vector3.new(look.X, 0, look.Z).Unit
	-- промах: заряд гаснет о стену там же, где его остановит сервер (отчёт dot 95)
	local to = best or Sight.shotEnd(root.Position, root.Position + flatLook * reach, { character }, player:GetAttribute("MatchSide"))
	staffShot(from, to, heavy, power)
	local flight = (to - from).Magnitude / STAFF_SPEED
	staffLandsAt = os.clock() + flight
	if victim and not Players:GetPlayerFromCharacter(victim) then
		-- вспышка, искры и отлёт — когда заряд долетел
		drawn[victim] = staffLandsAt + 0.6
		Punch.expect(victim, staffLandsAt)
		Punch.markHero(victim)
		local origin = root.Position
		task.delay(flight, impact, victim, to, origin, heavy and 2 or power == 3 and 1.5 or 1, player, true)
	end
end

StaffEvent.OnClientEvent:Connect(function(attacker, from, to, heavy)
	if attacker == player or typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then
		return
	end
	local c = attacker and attacker.Character
	local staff = c and c:FindFirstChild("HeroSword")
	local orb = staff and staff:FindFirstChild("Orb")
	-- от героя игрока — из навершия его посоха; от бота (attacker = nil) сервер уже прислал точку навершия
	staffShot(orb and orb.Position or (attacker and from + Vector3.new(0, 1.5, 0) or from), to, heavy == true)
end)

------------------------------------------------------------------
-- Удары
------------------------------------------------------------------
local combo = 0
local lastAttack = -math.huge
local busyUntil = 0

local function isFalling()
	return humanoid.FloorMaterial == Enum.Material.Air and root.AssemblyLinearVelocity.Y < -1
end

-- Фаза выбора класса в начале матча: бить нельзя, пока все выбирают (сервер тоже не примет)
local function choosing()
	return workspace:GetAttribute("ClassPickUntil") ~= nil and player:GetAttribute("MatchSide") ~= nil
end

local attackQueued = false
local function lightAttack()
	local now = os.clock()
	if alive() and now < busyUntil and now >= stunUntil and not depositingNow() and not charging then
		-- нажали во время взмаха: запоминаем один удар, он выйдет сразу после текущего (клики не пропадают)
		if not attackQueued then
			attackQueued = true
			task.delay(busyUntil - now + 0.02, function()
				if attackQueued then
					attackQueued = false
					lightAttack()
				end
			end)
		end
		return
	end
	if charging or not alive() or now < busyUntil or now < stunUntil or depositingNow() or choosing() then
		return -- charging: на компьютере сильный удар на другой клавише, щелчок не сбивает его зарядку
	end
	attackQueued = false
	if now - lastAttack <= H.light.comboWindow then
		combo = combo % #H.light.mults + 1
	else
		combo = 1
	end
	lastAttack = now
	local lightTime = H.light.time * (player:GetAttribute("AttackSpeed") or 1) -- Ловкость бьёт серию быстрее
	busyUntil = now + lightTime
	local swing = SWINGS[combo]
	local staff = weapon() ~= nil
	softAim()
	local index = combo
	local body = bodyStrike(index)
	if body then
		-- тело ведёт SkillAction
	elseif staff then
		pose(70, 0, H.light.hitDelay * 0.8) -- маг не машет, а наводит посох вперёд
	else
		pose(swing[1][1], swing[1][2], H.light.hitDelay * 0.8)
	end
	local falling = isFalling()
	local sprint = runTime >= H.sprintAfter
	local gen = inputGen
	task.delay(H.light.hitDelay, function()
		if not alive() or gen ~= inputGen then
			return -- после сброса жестов (меню, фокус, смерть) замах не бьёт
		end
		local targets = findTargets()
		if staff then
			if not body then
				pose(95, 0, 0.08, Enum.EasingStyle.Quart) -- толчок посохом: заряд вылетает
			end
			shootStaff(targets, false, index)
		else
			if not body then
				pose(swing[2][1], swing[2][2], 0.1, Enum.EasingStyle.Quart)
			end
			drawOwnHits(targets, index == 3 and 1.5 or 1)
		end
		AttackEvent:FireServer("light", targets, { falling = falling or isFalling(), sprint = sprint })
		task.delay(math.max(0.05, lightTime - H.light.hitDelay), function()
			if not body and os.clock() >= busyUntil and not charging then
				restPose(0.15)
			end
		end)
	end)
end

local function startCharge()
	if not alive() or depositingNow() or os.clock() < stunUntil or choosing() then
		return
	end
	charging = true
	chargeStart = os.clock()
	ActionEvent:FireServer("charge")
	if not bodyStrike("charge") then
		pose(175, 0, H.heavy.charge, Enum.EasingStyle.Sine)
	end
end

local function releaseCharge()
	if not charging then
		return
	end
	charging = false
	local now = os.clock()
	if not alive() or now - chargeStart < H.heavy.charge then
		bodyStrike("stop")
		restPose(0.15)
		return
	end
	busyUntil = now + H.heavy.time
	lastAttack = now
	combo = 0
	softAim()
	local targets = findTargets()
	local body = bodyStrike("heavy")
	if weapon() then
		if not body then
			pose(95, 0, 0.12, Enum.EasingStyle.Quart) -- сильный заряд: посох вперёд, большой шар
		end
		shootStaff(targets, true, "heavy")
	else
		if not body then
			pose(10, 0, 0.12, Enum.EasingStyle.Quart)
		end
		drawOwnHits(targets, 2)
	end
	AttackEvent:FireServer("heavy", targets, { falling = isFalling(), sprint = runTime >= H.sprintAfter })
	task.delay(H.heavy.time, function()
		if not body and not charging then
			restPose(0.2)
		end
	end)
end

-- Мышь и курок R2: нажал — один удар, держит дольше Rules.AttackHold — герой сам бьёт серию, пока не отпустят
-- (просьба ilias). Сильный удар — удерживать R на клавиатуре или L2 на геймпаде.
local attackHeldAt = nil
local function attackPressed()
	attackHeldAt = os.clock()
	lightAttack()
end

local function attackReleased()
	attackHeldAt = nil
end

-- Зарядка сильного начинается не раньше чем через H.heavy.gap после прошлого удара. Нажали раньше — запомним
-- нажатие, и она начнётся сама, как только можно (шаг ниже, рядом с автоатакой).
local wantHeavy = false
local function heavyPressed()
	wantHeavy = true
end

local function heavyReleased()
	wantHeavy = false
	releaseCharge()
end

-- Удержание прервано не пальцем (окно потеряло фокус, Roblox отменил касание): заряд гасится без удара
local function attackCancelled()
	if charging then
		charging = false
		bodyStrike("stop")
		restPose(0.15)
	end
end

------------------------------------------------------------------
-- Телефон: кнопка «Удар» вместо правого джойстика (как задумал ilias). Короткий тап — обычный удар.
-- Зажал «Удар» — автоатака: кнопка на это время прячется, герой сам бьёт серию (третий удар серии сильнее),
-- а тот же палец ведёт камеру, как обычный свайп (у правого края экрана она доворачивается сама). Отпустил —
-- серия остановилась. Пока палец жеста прижат, он больше ничего не нажимает (умения, «Зелье»).
-- Правила (когда удержание, скорость поворота) — в Shared.HeroCombat: AttackHold, attackSwipe, attackEdge.
------------------------------------------------------------------
local UiFitGesture = require(script.Parent:WaitForChild("UiFit"))
local attackTouch = nil -- { input, t, x, y }: текущее нажатие «Удара» пальцем, пока не стало автоатакой
local autoTouch = nil -- касание «Удара», которое держит автоатаку
local camTouch = nil
-- Палец на «Ударе», который ведёт камеру: { input, mover, pos, last, moving, azimuth, height }.
-- pos — где палец сейчас, last — где был в прошлом кадре, azimuth и height — куда должна смотреть камера

local function attackButton()
	local ok, b = pcall(ContextActionService.GetButton, ContextActionService, "HeroAttack")
	return ok and b or nil
end

-- На телефоне камера Roblox по умолчанию «следящая» (Follow): без обычных свайпов она сама возвращает взгляд
-- за спину герою и отменяет поворот пальцем с «Удара». В игре она обычная (Classic): так задано в настройках
-- места (default.project.json), здесь — на случай, если место собрали без них.
pcall(function()
	player.DevTouchCameraMode = Enum.DevTouchCameraMovementMode.Classic
end)

-- Кнопка «Удар» на время серии пропадает с экрана, но остаётся на месте: палец начал касание на ней, и если
-- спрятать её целиком (Visible = false), Roblox может перестать сообщать, куда он движется.
local hiddenParts = nil
local function showAttackButton(show)
	local b = attackButton()
	if not show and b and not hiddenParts then
		hiddenParts = { { b, "BackgroundTransparency", b.BackgroundTransparency }, { b, "ImageTransparency", b.ImageTransparency } }
		b.BackgroundTransparency, b.ImageTransparency = 1, 1
		for _, d in ipairs(b:GetDescendants()) do
			local prop = d:IsA("GuiObject") and "Visible" or d:IsA("UIStroke") and "Enabled" or nil
			if prop then
				table.insert(hiddenParts, { d, prop, d[prop] })
				d[prop] = false
			end
		end
	elseif show and hiddenParts then
		for _, h in ipairs(hiddenParts) do
			h[1][h[2]] = h[3]
		end
		hiddenParts = nil
	end
end

local function stopAuto()
	camTouch = nil
	if autoTouch then
		UiFitGesture.endGesture(autoTouch)
	end
	autoTouch = nil
	if facingCamera then
		facingCamera = false
		if humanoid then
			humanoid.AutoRotate = true -- снова поворачивается по ходу, как обычно
		end
	end
	showAttackButton(true)
end

local function startAuto(info)
	autoTouch = info.input
	attackTouch = nil
	if camTouch then
		camTouch.moving = true -- это уже не тап: камера идёт за пальцем с первого пикселя
	end
	UiFitGesture.startGesture(info.input)
	showAttackButton(false) -- кнопка не мешает смотреть, куда ведёшь палец
end

-- «Удар» нажат пальцем: сразу обычный удар; не отпустил за Rules.AttackHold — автоатака
local function attackTouchBegan(input)
	-- у «Удара» один владелец: второй палец, попавший на кнопку, пока первый держит её или ведёт серию,
	-- ничего не перехватывает
	if autoTouch or attackTouch then
		return
	end
	local p = input.Position
	local info = { input = input, t = os.clock(), x = p.X, y = p.Y }
	attackTouch = info
	local at = Vector2.new(p.X, p.Y)
	camTouch = { input = input, pos = at, last = at, moving = false }
	lightAttack()
	task.delay(Rules.AttackHold, function()
		if attackTouch == info then
			startAuto(info)
		end
	end)
end

local function attackTouchEnded(input, cancelled)
	if input == autoTouch then
		stopAuto()
		return
	end
	if attackTouch and attackTouch.input == input then
		attackTouch = nil
		camTouch = nil
	end
	if cancelled then
		attackCancelled()
	end
end

-- Где палец сейчас, узнаём из событий движения, как и сама камера Roblox: они приходят и когда палец
-- давно ушёл с кнопки
UserInputService.TouchMoved:Connect(function(input)
	if not camTouch or input == stickTouch then
		return
	end
	local p = Vector2.new(input.Position.X, input.Position.Y)
	-- кнопку «Удар» ведёт скрипт Roblox: если он передал касание другим объектом, узнаём палец по месту.
	-- Узнаём один раз: дальше камеру ведёт только он, другой палец рядом с кнопкой её не перехватит.
	if input == camTouch.input or (not camTouch.mover and (p - camTouch.pos).Magnitude < 60) then
		camTouch.mover = input
	end
	if input == camTouch.mover then
		camTouch.pos = p
	end
end)

-- Палец мог уйти с кнопки (а кнопка на время серии спрятана): конец касания ловим и здесь
UserInputService.TouchEnded:Connect(function(input)
	if input == autoTouch then
		stopAuto()
	elseif attackTouch and attackTouch.input == input then
		attackTouch = nil
		camTouch = nil
	end
end)

RunService.Heartbeat:Connect(function()
	-- следующий удар только после конца взмаха: иначе он встал бы в очередь и вышел уже после того, как отпустили
	local now = os.clock()
	if wantHeavy and not charging and now >= lastAttack + H.heavy.gap then
		startCharge()
		wantHeavy = not charging
	end
	local held = attackHeldAt and now - attackHeldAt >= Rules.AttackHold
	if (autoTouch or held) and not charging and now >= busyUntil then
		lightAttack()
	end
end)

-- Поворот камеры пальцем с «Удара». Куда смотреть, помним сами (azimuth, height) и ставим дважды: перед камерой
-- Roblox, чтобы место камеры и стены на пути она посчитала уже для нового взгляда, и после неё, чтобы ничто
-- (следящая камера, другой скрипт) не вернуло взгляд назад.
local function lookAngles(look)
	return math.atan2(look.X, look.Z), math.asin(math.clamp(look.Y, -1, 1))
end

local function applyLook()
	local cam = workspace.CurrentCamera
	if cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local a, h = camTouch.azimuth, camTouch.height
	local look = Vector3.new(math.cos(h) * math.sin(a), math.sin(h), math.cos(h) * math.cos(a))
	if look:Dot(cam.CFrame.LookVector) > 0.9999999 then
		return -- уже смотрит туда
	end
	local focus = cam.Focus.Position
	local pos = focus - look * (cam.CFrame.Position - focus).Magnitude
	cam.CFrame = CFrame.lookAt(pos, pos + look)
end

RunService:BindToRenderStep("HeroAttackCamera", Enum.RenderPriority.Camera.Value - 1, function(dt)
	if not camTouch then
		return
	end
	local p = camTouch.pos
	local delta = p - camTouch.last
	if not camTouch.moving then
		-- палец чуть дрогнул на коротком тапе — камера стоит
		if delta.Magnitude < Rules.AttackSwipe.start then
			return
		end
		camTouch.moving = true
		delta = Vector2.zero -- без рывка: поворот начинается с этой точки
	end
	camTouch.last = p
	if not camTouch.azimuth then
		camTouch.azimuth, camTouch.height = lookAngles(workspace.CurrentCamera.CFrame.LookVector)
	end
	local yaw, pitch = Rules.attackSwipe(delta) -- градусы за этот кадр
	-- край берём у ScreenGui: он, как и касания, без выреза экрана
	yaw += Rules.attackEdge(staminaGui.AbsolutePosition.X + staminaGui.AbsoluteSize.X - p.X) * dt
	camTouch.azimuth -= math.rad(yaw)
	-- высота взгляда до ±80°, как у камеры Roblox
	camTouch.height = math.clamp(camTouch.height + math.rad(pitch), math.rad(-80), math.rad(80))
	applyLook()
end)
RunService:BindToRenderStep("HeroAttackCameraKeep", Enum.RenderPriority.Camera.Value + 1, function()
	if camTouch and camTouch.azimuth then
		applyLook()
	end
end)

-- пока идёт автоатака, герой не поворачивается по ходу, а смотрит туда же, куда камера, и идёт боком,
-- если джойстик ведёт в сторону
RunService:BindToRenderStep("HeroAttackAim", Enum.RenderPriority.Camera.Value + 1, function()
	if autoTouch and alive() then
		facingCamera = true
		humanoid.AutoRotate = false
	end
end)

-- после поворота камеры: герой лицом по горизонтальному направлению камеры (туда идут удары)
RunService:BindToRenderStep("HeroAttackFacing", Enum.RenderPriority.Camera.Value + 2, function()
	if not autoTouch or not facingCamera or not alive() then
		return
	end
	local look = workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.05 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	end
end)

------------------------------------------------------------------
-- Толчок своего героя (тычок врага)
------------------------------------------------------------------
local pushing = nil -- последний толчок: { lv }
-- Героя перенесли (Скачок, рывок, алтарь): прежний толчок на новом месте не продолжается (отчёт dot 130)
local function stopPush()
	local p = pushing
	pushing = nil
	-- привод на теле прошлой жизни новому герою скорость не сбивает
	if p and root and p.lv.Parent == root then
		p.lv:Destroy()
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

local function pushSelf(velocity, duration)
	if not alive() then
		return
	end
	-- новый толчок заменяет прежний: иначе отмена снимала бы только последний (отчёт dot 142)
	if pushing then
		pushing.lv:Destroy()
	end
	local att = Instance.new("Attachment")
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e6
	lv.VectorVelocity = velocity
	lv.Parent = root
	if velocity.Y > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	pushing = { lv = lv }
	Debris:AddItem(lv, duration)
	Debris:AddItem(att, duration)
end

-- «В казну»: пока кнопка зажата, золото из кармана уходит в армию. Сервер принимает его только
-- у сундука казны на своей базе (правило ilias), в другом месте подсказка зовёт к казне.
local function setDeposit(on)
	if on and not alive() then
		return
	end
	if depositing == on then
		return
	end
	depositing = on
	ActionEvent:FireServer(on and "depositOn" or "depositOff")
end
-- сервер начал принимать золото: зарядка сильного удара гаснет (меч опущен)
player:GetAttributeChangedSignal("Depositing"):Connect(function()
	if acceptingHere() then
		if charging then
			bodyStrike("stop")
		end
		charging = false
		wantHeavy = false
	end
end)
-- Полный сброс жестов: автоатака, нажатие «Удара», палец джойстика (бег), «В казну», бег с клавиатуры.
-- Зовётся при смерти, новой жизни, потере фокуса, открытом меню Roblox и посадке за пушку.
local function resetGestures()
	inputGen += 1
	attackQueued = false -- удар, запомненный на конец взмаха, после сброса не уходит
	stopAuto()
	attackHeldAt, wantHeavy = nil, false
	attackTouch = nil
	stickTouch, stickStart, wantSprintTouch = nil, nil, false
	wantSprintKey = false
	attackCancelled()
	setDeposit(false)
end
player.CharacterAdded:Connect(function(c)
	depositing = false -- новая жизнь: кнопка «В казну» отпущена
	stamina = maxStamina()
	sprintLocked = false
	resetGestures()
	local hum = c:WaitForChild("Humanoid", 10)
	if hum then
		hum.Died:Connect(resetGestures)
	end
end)
if player.Character and player.Character:FindFirstChildOfClass("Humanoid") then
	player.Character:FindFirstChildOfClass("Humanoid").Died:Connect(resetGestures)
end
player:GetAttributeChangedSignal("Gunner"):Connect(resetGestures) -- сел за пушку или встал
pcall(function()
	game:GetService("GuiService").MenuOpened:Connect(resetGestures) -- открыл меню Roblox
end)

------------------------------------------------------------------
-- Ввод: клавиатура и мышь
------------------------------------------------------------------
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		attackPressed()
	elseif input.KeyCode == Enum.KeyCode.R then
		heavyPressed()
	elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		wantSprintKey = true
	elseif input.KeyCode == Enum.KeyCode.G then
		setDeposit(true)
	elseif input.KeyCode == Enum.KeyCode.H then
		ActionEvent:FireServer("potion")
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		attackReleased()
	elseif input.KeyCode == Enum.KeyCode.R then
		heavyReleased()
	elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		wantSprintKey = false
	elseif input.KeyCode == Enum.KeyCode.G then
		setDeposit(false)
	end
end)

------------------------------------------------------------------
-- Ввод: кнопки на телефоне и геймпад
------------------------------------------------------------------
local function touchAction(handler)
	return function(_, inputState, input)
		-- палец автоатаки, заехавший на кнопку, ничего не нажимает
		if input and UiFitGesture.isGestureInput(input) then
			return Enum.ContextActionResult.Sink
		end
		if inputState == Enum.UserInputState.Begin then
			handler(true)
		elseif inputState == Enum.UserInputState.End then
			handler(false)
		elseif inputState == Enum.UserInputState.Cancel then
			handler(false, true)
		end
		return Enum.ContextActionResult.Sink
	end
end

ContextActionService:BindAction("HeroAttack", function(_, inputState, input)
	local finger = input and input.UserInputType == Enum.UserInputType.Touch
	local cancelled = inputState == Enum.UserInputState.Cancel
	if inputState == Enum.UserInputState.Begin then
		if finger then
			attackTouchBegan(input) -- пальцем по кнопке: тап — удар, удержание — автоатака
		else
			attackPressed()
		end
	elseif inputState == Enum.UserInputState.End or cancelled then
		if finger then
			attackTouchEnded(input, cancelled)
		else
			attackReleased()
		end
	end
	return Enum.ContextActionResult.Sink
end, true, Enum.KeyCode.ButtonR2)
-- Сильный удар: кнопка «Сильный» на телефоне и левый курок геймпада, удерживать
ContextActionService:BindAction("HeroHeavy", function(_, inputState, input)
	if input and UiFitGesture.isGestureInput(input) then
		return Enum.ContextActionResult.Sink -- палец автоатаки заехал на кнопку
	end
	if inputState == Enum.UserInputState.Begin then
		heavyPressed()
	elseif inputState == Enum.UserInputState.End then
		heavyReleased()
	elseif inputState == Enum.UserInputState.Cancel then
		wantHeavy = false
		attackCancelled()
	end
	return Enum.ContextActionResult.Sink
end, H.heavy.touchButton, Enum.KeyCode.ButtonL2)
-- Геймпад: спринт на левом стике (нажатие)
ContextActionService:BindAction("HeroSprint", touchAction(function(down)
	wantSprintKey = down
end), false, Enum.KeyCode.ButtonL3)

ContextActionService:BindAction("HeroDeposit", touchAction(setDeposit), true, Enum.KeyCode.ButtonY)

-- Без сенсора кнопок нет, и Roblox на каждую подпись и место пишет в Output «could not find the function»
local function setTouchTitle(name, title)
	if UserInputService.TouchEnabled then
		ContextActionService:SetTitle(name, title)
	end
end
setTouchTitle("HeroAttack", "Удар")
if H.heavy.touchButton then
	setTouchTitle("HeroHeavy", "Сильный")
end
-- Место и размер кнопок под палец (UiFit.touchLayout): «Удар» слева от прыжка Roblox, «Зелье» и «В казну» над
-- ними, слева от «Удара» — столбик умений Q и W. На планшете прыжок крупнее, и всё сдвигается.
-- «Зелье» привязано не всегда — тогда пропускаем.
local UiFit = require(script.Parent:WaitForChild("UiFit"))
local HomeBaseRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HomeBaseRules"))
local function placeTouchButton(name)
	local b = UserInputService.TouchEnabled and UiFit.touchLayout(staminaGui)[name]
	if not b then
		return
	end
	pcall(ContextActionService.SetPosition, ContextActionService, name, UDim2.new(1, b.x, 1, b.y))
	local ok, button = pcall(ContextActionService.GetButton, ContextActionService, name)
	if ok and button then
		button.Size = UDim2.fromOffset(b.size, b.size)
		-- в лобби и на своей базе кнопок боя нет
		button.Visible = HomeBaseRules.showCombatButton(name, player:GetAttribute("InTrials"), player:GetAttribute("MatchSide"))
	end
end

-- Зелье — товар лавки гоблина: кнопка на экране появляется, только когда зелья куплены, и показывает запас
local potionBound = false
local function refreshPotionButton()
	local n = player:GetAttribute("Potions") or 0
	if n > 0 and not potionBound then
		potionBound = true
		ContextActionService:BindAction("HeroPotion", touchAction(function(down)
			if down then
				ActionEvent:FireServer("potion")
			end
		end), true, Enum.KeyCode.ButtonX)
		placeTouchButton("HeroPotion")
	elseif n <= 0 and potionBound then
		potionBound = false
		ContextActionService:UnbindAction("HeroPotion")
	end
	if potionBound then
		setTouchTitle("HeroPotion", "Зелье ×" .. n)
	end
end
player:GetAttributeChangedSignal("Potions"):Connect(refreshPotionButton)
refreshPotionButton()
setTouchTitle("HeroDeposit", "В казну")
local function placeTouchButtons()
	for _, name in ipairs({ "HeroAttack", "HeroHeavy", "HeroPotion", "HeroDeposit" }) do
		if (name ~= "HeroPotion" or potionBound) and (name ~= "HeroHeavy" or H.heavy.touchButton) then
			placeTouchButton(name)
		end
	end
end
UiFit.onResize(staminaGui, placeTouchButtons)
for _, attr in ipairs({ "MatchSide", "InTrials" }) do
	player:GetAttributeChangedSignal(attr):Connect(function()
		resetGestures() -- кнопка пропадает из-под пальца: отпускание может не дойти
		placeTouchButtons()
	end)
end

-- Круг зарядки на кнопке «Сильный»: растёт от середины к краю, полный и золотой — можно отпускать
local chargeDisc = nil
if H.heavy.touchButton and UserInputService.TouchEnabled then
	RunService.Heartbeat:Connect(function()
		if not charging then
			if chargeDisc then
				chargeDisc.Visible = false
			end
			return
		end
		if not chargeDisc or not chargeDisc.Parent then
			local ok, button = pcall(ContextActionService.GetButton, ContextActionService, "HeroHeavy")
			if not ok or not button then
				return
			end
			chargeDisc = Instance.new("Frame")
			chargeDisc.Name = "Charge"
			chargeDisc:SetAttribute("ThemeRole", "deco")
			chargeDisc.AnchorPoint = Vector2.new(0.5, 0.5)
			chargeDisc.Position = UDim2.fromScale(0.5, 0.5)
			chargeDisc.BorderSizePixel = 0
			chargeDisc.ZIndex = button.ZIndex
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(1, 0)
			round.Parent = chargeDisc
			chargeDisc.Parent = button
		end
		local k = math.clamp((os.clock() - chargeStart) / H.heavy.charge, 0, 1)
		chargeDisc.Visible = true
		chargeDisc.Size = UDim2.fromScale(k, k)
		chargeDisc.BackgroundColor3 = k >= 1 and Color3.fromRGB(255, 205, 80) or Color3.fromRGB(255, 130, 50)
		chargeDisc.BackgroundTransparency = k >= 1 and 0.15 or 0.4
	end)
end

-- Окно игры потеряло фокус (звонок, свернули, переключились): отпускание кнопок до нас не дойдёт,
-- поэтому всё зажатое снимается здесь, а заряженный удар не срывается сам
UserInputService.WindowFocusReleased:Connect(resetGestures)


------------------------------------------------------------------
-- Тычок по своему герою
------------------------------------------------------------------
KnockEvent.OnClientEvent:Connect(function(data)
	if typeof(data) == "table" and data.cancel then
		stopPush()
		return
	end
	if typeof(data) ~= "table" or typeof(data.velocity) ~= "Vector3" then
		return
	end
	local now = os.clock()
	if data.stun and data.stun > 0 then
		stunUntil = now + data.stun
		if charging then
			bodyStrike("stop")
		end
		charging = false
		restPose(0.1)
	end
	pushSelf(data.velocity, data.duration or H.knock.duration)
end)

------------------------------------------------------------------
-- Ответ сервера: цифра урона и чужие попадания (свои уже нарисованы, см. drawOwnHits)
------------------------------------------------------------------
local NOT_A_HIT = { dodge = true, block = true, slam = true, stun = true, mark = true, poison = true, rage = true, roar = true, opened = true }
local LABEL_TEXT = { push = "толчок", block = "блок", dodge = "уклон", slam = "БУМ!", stun = "оглушён", mark = "МЕТКА", poison = "яд",
	rage = "ЯРОСТЬ!", roar = "РЁВ!", opened = "РАСКРЫТ!" }
local LABEL_COLOR = {
	light = Color3.fromRGB(255, 255, 255),
	heavy = Color3.fromRGB(255, 170, 60),
	crit = Color3.fromRGB(255, 230, 60),
	push = Color3.fromRGB(170, 210, 255),
	block = Color3.fromRGB(150, 200, 255),
	dodge = Color3.fromRGB(180, 255, 180),
	slam = Color3.fromRGB(255, 120, 90),
	stun = Color3.fromRGB(255, 240, 140),
	skill = Color3.fromRGB(150, 190, 255),
	mark = Color3.fromRGB(255, 80, 80),
	poison = Color3.fromRGB(140, 230, 90),
	rage = Color3.fromRGB(255, 70, 50),
	stone = Color3.fromRGB(150, 150, 150),
	exposed = Color3.fromRGB(255, 210, 60),
	opened = Color3.fromRGB(255, 220, 90),
	roar = Color3.fromRGB(255, 150, 60),
}

local function sparks(position, heavy)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 235, 170))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.5, 0)
	pe.Lifetime = NumberRange.new(0.15, 0.3)
	pe.Speed = NumberRange.new(12, 22)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(heavy and 18 or 8)
	Debris:AddItem(holder, 1)
end

local function floatingText(position, text, color, big)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position + Vector3.new(0, 3, 0)
	holder.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(big and 90 or 70, big and 36 or 28)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	gui.Parent = holder
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Parent = gui
	TweenService:Create(holder, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		WorldPosition = holder.WorldPosition + Vector3.new(math.random(-10, 10) / 10, 3, 0),
	}):Play()
	TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(holder, 0.8)
end

HitEvent.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" or typeof(data.position) ~= "Vector3" then
		return
	end
	if data.gold or data.xp or data.shards or data.note then
		-- награды: золото в карман, опыт, куски реликвии; note — короткая надпись (лечение, покупка)
		local y = 0
		if data.gold and data.gold > 0 then
			floatingText(data.position, "+" .. tostring(data.gold) .. " золота", Color3.fromRGB(255, 210, 80), true)
			y += 1.5
		end
		if data.shards and data.shards > 0 then
			floatingText(data.position + Vector3.new(0, y, 0), "+" .. tostring(data.shards) .. " реликв.", Color3.fromRGB(190, 140, 255), true)
			y += 1.5
		end
		if data.xp and data.xp > 0 then
			floatingText(data.position + Vector3.new(0, y, 0), "+" .. tostring(data.xp) .. " опыта", Color3.fromRGB(130, 220, 255), false)
			y += 1.5
		end
		if data.note then
			floatingText(data.position + Vector3.new(0, y, 0), tostring(data.note), Color3.fromRGB(150, 255, 150), true)
		end
		return
	end
	local label = data.label or "light"
	local heavy = label == "heavy" or label == "crit"
	local text = LABEL_TEXT[label] or tostring(data.amount or 0)
	if label == "crit" then
		text ..= "!"
	elseif label == "stone" then
		text ..= " · камень" -- каменная кожа голема: урон вдвое меньше
	elseif label == "exposed" then
		text ..= "!!" -- раскрытый голем: урон вдвое больше
	end
	local color = LABEL_COLOR[label] or LABEL_COLOR.light
	local attacker = data.attacker
	if NOT_A_HIT[label] or (attacker == nil and data.target ~= character) then
		-- рёв, ярость, удар по земле, яд, блок: не попадание оружием
		if label ~= "dodge" then
			sparks(data.position, false)
			playSound(data.position)
		end
		if label == "rage" then
			Punch.white(data.target, false, Color3.fromRGB(255, 40, 40))
		end
		floatingText(data.position, text, color, false)
		return
	end

	local now = os.clock()
	local own = attacker == player
	local cls = attacker and Config.HeroClasses[attacker:GetAttribute("HeroClass")]
	local ranged = label ~= "skill" and cls ~= nil and cls.weapon ~= nil and cls.weapon.ranged == true and not attacker:GetAttribute("InTrials")
	local aroot = attacker and attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart")
	local wait = 0
	if ranged then
		-- заряд посоха ещё летит: цифра и вспышка ждут его
		wait = own and staffLandsAt - now or aroot and (data.position - aroot.Position).Magnitude / STAFF_SPEED or 0
		wait = math.clamp(wait, 0, 0.4)
		Punch.expect(data.target, now + wait)
	end
	if attacker then
		Punch.markHero(data.target)
	end
	local already = own and label ~= "skill" and data.target and (drawn[data.target] or 0) > now
	if already then
		drawn[data.target] = nil
	end
	local from = aroot and aroot.Position
	local function show()
		if not already then
			impact(data.target, data.position, from, heavy and 2 or 1, attacker, ranged)
		end
		floatingText(data.position, text, color, heavy)
		popTrialMonster(data.target)
	end
	if wait > 0.02 then
		task.delay(wait, show)
	else
		show()
	end
end)

------------------------------------------------------------------
-- Банкноты: пока золото уходит в казну, из рук героя летят купюры.
-- Летят в сундук: сдать золото можно только у него.
------------------------------------------------------------------
local noteAcc = 0
RunService.Heartbeat:Connect(function(dt)
	local where = player:GetAttribute("Depositing")
	if where ~= "near" or not alive() then -- сдать можно только у сундука казны
		return
	end
	noteAcc += dt
	local every = where == "near" and 0.08 or 0.25
	if noteAcc < every then
		return
	end
	noteAcc = 0
	local side = player:GetAttribute("MatchSide")
	local altars = workspace:FindFirstChild("HeroAltars")
	local chest = altars and side and altars:FindFirstChild("Treasury" .. side)
	local from = root.Position + root.CFrame.LookVector * 1.5 + Vector3.new(0, 1, 0)
	local to
	if where == "near" and chest and chest.PrimaryPart then
		to = chest.PrimaryPart.Position + Vector3.new(0, 2.5, 0)
	else
		to = from + Vector3.new((math.random() - 0.5) * 4, 7, (math.random() - 0.5) * 4)
	end
	local note = Instance.new("Part")
	note.Anchored = true
	note.CanCollide = false
	note.CanQuery = false
	note.CastShadow = false
	note.Size = Vector3.new(1.1, 0.05, 0.55)
	note.Color = Color3.fromRGB(110, 190, 90)
	note.Material = Enum.Material.SmoothPlastic
	note.CFrame = CFrame.new(from) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
	note.Parent = workspace
	local t = where == "near" and 0.45 or 0.8
	TweenService:Create(note, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.new(to) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
		Transparency = where == "near" and 0 or 1,
	}):Play()
	task.delay(t, function()
		note:Destroy()
	end)
end)
