-- ModuleScript "Quest" -> ServerScriptService.Server.HomeBase
-- Начальный квест и работы своего замка: стол с договором в башне, лесопилка и рудник, сбор монет.
-- Правила шагов — Shared.HomeQuest, деньги — Shared.Economy, подсказки рисует клиент (HomeQuestUI).
-- Где что стоит, клиент читает из атрибутов модели базы: DeskAt, SawmillAt, QuarryAt, ReportAt (Vector3 в рамке локации).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local HomeQuest = require(Shared:WaitForChild("HomeQuest"))
local Server = script.Parent and script.Parent.Parent
local Visuals = require(Server:WaitForChild("Visuals"))
local Profiles = require(Server:WaitForChild("Profiles"))
local Heroes = require(Server:WaitForChild("Heroes"))

local Quest = {}

local REFRESH = 5 -- как часто обновляются таблички «накоплено»
-- Замок старого вида (своей локации у расы ещё нет): здания за боковыми стенами
local CLASSIC = { sawmill = { x = 116, z = -62, yaw = 118 }, quarry = { x = -116, z = -62, yaw = -118 } }
local NAMES = { sawmill = "Лесопилка", quarry = "Каменоломня" }
local WHOM = { sawmill = "лесопилку", quarry = "каменоломню" }

local function at(b, spec)
	return Visuals.Homes.frame(b.land, b.origin, spec)
end

-- Ошибка здесь не должна мешать входу в замок
local function safe(what, f, ...)
	local ok, err = pcall(f, ...)
	if not ok then
		warn("Своя база, " .. what .. ": " .. tostring(err))
	end
end

local function handle(parent, cf, name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function sign(part, text, up)
	local gui = Instance.new("BillboardGui")
	gui.Name = "WorkSign"
	gui.Size = UDim2.fromOffset(190, 44)
	gui.StudsOffset = Vector3.new(0, up or 3, 0)
	gui.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(246, 217, 140)
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = gui
	gui.Parent = part
	return label
end

-- Пока вместо настоящего прогресса временная копия (сохранение занято или не загрузилось), шаги квеста, постройки
-- и монеты закрыты: после догрузки всё сделанное пропало бы, а здание осталось бы стоять.
local function temporary(player)
	local status = Profiles.status(player)
	return status ~= "ok" and status ~= "offline"
end
function Quest.settled(player)
	if not temporary(player) then
		return true
	end
	Heroes.notify(player, "Прогресс ещё загружается, попробуйте чуть позже.")
	return false
end

-- Кнопка только для хозяина, который стоит рядом
local function prompt(b, api, part, action, object, fn)
	local p = Instance.new("ProximityPrompt")
	p.Name = "WorkPrompt"
	p.ActionText, p.ObjectText = action, object
	p.HoldDuration = 0 -- удержание при низкой частоте кадров растягивается на секунды: все кнопки квеста срабатывают сразу
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.Parent = part
	p.Triggered:Connect(function(player)
		if not api.stands(player, b, part) then
			return
		end
		if player ~= b.owner then
			Heroes.notify(player, "Это может делать только хозяин замка.")
			return
		end
		fn(player)
	end)
	return p
end

------------------------------------------------------------------
-- Лесопилка и рудник
------------------------------------------------------------------
-- id — у какого здания собирают: для прежних игроков это и есть шаг квеста. У стола его нет
local function collect(b, player, id)
	if not Quest.settled(player) then
		return
	end
	local got, stepped = Profiles.update(player, function(data)
		return Economy.collect(data, b.race, os.time()), id ~= nil and HomeQuest.work(data, b.race, id)
	end)
	got = got or 0
	if stepped and got == 0 then
		Heroes.notify(player, NAMES[id] .. " работает, шаг выполнен.")
		return
	end
	Heroes.notify(player, got > 0 and ("В казну замка: +" .. got .. " монет") or "Пока ничего не накопилось, загляните позже.")
	Quest.refresh(b)
end
Quest.collect = collect

local function workText(b, id)
	local data = Profiles.get(b.owner)
	local c = data and Economy.castle(data, b.race, os.time())
	if not c then
		return NAMES[id]
	end
	return string.format("%s\nнакоплено %d из %d монет", NAMES[id], c.stored, c.cap)
end

local setWork
local function placeWork(b, api, id, player)
	if not Quest.settled(player) then
		return
	end
	local data = Profiles.get(player)
	if HomeQuest.unsigned(data, b.race) then
		Heroes.notify(player, "Сначала подпишите договор в главной башне замка.")
		return
	end
	local c = data.base.castles[b.race]
	if c and c[id] then
		return
	end
	local ok, err = pcall(setWork, b, api, id, true)
	if not ok then
		warn("Своя база, " .. NAMES[id] .. ": " .. tostring(err))
		Heroes.notify(player, "Поставить не получилось, попробуйте ещё раз.")
		return
	end
	Profiles.update(player, function(d)
		Economy.startProducer(d, b.race, id, os.time())
		HomeQuest.work(d, b.race, id)
	end)
	Heroes.notify(player, NAMES[id] .. " работает: +" .. Economy.Producers[id].rate .. " монеты в час")
	Quest.refresh(b)
end

-- Ставит здание (built) или пустую площадку с кнопкой. Прежнее убирается, когда новое готово.
function setWork(b, api, id, built)
	local holder = Instance.new("Model")
	holder.Name = "Work_" .. id
	local frame = at(b, b.works[id])
	local label = nil
	local ok, err = pcall(function()
		Visuals.Homes.work(b.home, b.race, id, frame, holder, built)
		-- у здания кнопка перед ним, у пустой площадки у её края
		local part = handle(holder, frame * CFrame.new(0, 3.5, -15), "WorkHandle")
		if built then
			label = sign(part, workText(b, id))
			prompt(b, api, part, "Собрать монеты", NAMES[id], function(player)
				collect(b, player, id)
			end)
		else
			sign(part, "Место под " .. WHOM[id])
			prompt(b, api, part, "Поставить " .. WHOM[id], "Бесплатно", function(player)
				placeWork(b, api, id, player)
			end)
		end
	end)
	if not ok then
		holder:Destroy()
		error(err)
	end
	local old = b.model:FindFirstChild(holder.Name)
	if old then
		old:Destroy()
	end
	b.labels[id] = label
	holder.Parent = b.model
	Visuals.Homes.dress(holder)
end

------------------------------------------------------------------
-- Стол управляющего
------------------------------------------------------------------
-- В зале главной башни, лицом к двери. Если зала нет, то снаружи, сбоку от входа.
local function deskFrame(b)
	for _, m in ipairs(b.model:GetDescendants()) do
		if m:IsA("Model") and m.Name == "Citadel" and m:GetAttribute("InteriorFrame") then
			return m:GetAttribute("InteriorFrame") * CFrame.new(0, 0.3, 0.8)
		end
	end
	return b.origin * CFrame.new(9, 0, -20)
end

local function desk(b, api)
	local frame = deskFrame(b)
	local holder = Instance.new("Model")
	holder.Name = "QuestDesk"
	Visuals.Homes.desk(frame, holder)
	local part = handle(holder, frame * CFrame.new(0, 3.4, -1), "DeskHandle")
	prompt(b, api, part, "Подойти к столу", "Стол управляющего", function(player)
		local data = Profiles.get(player)
		if data and Quest.settled(player) then
			api.popup(player, HomeQuest.unsigned(data, b.race) and "contract" or "desk")
		end
	end)
	holder.Parent = b.model
	Visuals.Homes.dress(holder)
	b.desk = part
end

-- Управляющий ждёт на пристани: ему сдают работу
local function steward(b)
	local frame = at(b, HomeQuest.steward(b.land))
	local model = Visuals.Homes.steward(frame, b.model)
	b.steward = model:FindFirstChild("Counter")
	b.model:SetAttribute("ReportAt", b.origin:PointToObjectSpace((frame * CFrame.new(0, 3.5, -4)).Position))
end

------------------------------------------------------------------
-- Наружу: зовёт Server.HomeBase
------------------------------------------------------------------
-- Можно ли войти на свою базу race; если нет, вторым приходит текст для игрока
function Quest.mayEnter(player, race)
	local data = Profiles.get(player)
	if not data then
		return false, "Прогресс ещё загружается, попробуйте через несколько секунд."
	end
	-- временная копия (сохранение недоступно): настоящий прогресс неизвестен, поэтому не держим
	if HomeQuest.isOpen(data, race) or Profiles.status(player) == "readonly" then
		return true
	end
	return false, "Эта база пока закрыта. Возьмите её квест у гоблина-управляющего рядом с кассой на площади."
end

-- Перед постройкой базы: если квест сдан, здания работают сразу
function Quest.prepare(owner, race)
	Profiles.update(owner, function(data)
		if HomeQuest.autoWorks(data, race) then
			for _, id in ipairs(HomeQuest.WORKS) do
				Economy.startProducer(data, race, id, os.time())
			end
		end
	end)
end

function Quest.build(b, api)
	b.labels, b.works = {}, {}
	local data = Profiles.get(b.owner)
	local c = data and data.base.castles[b.race]
	for _, id in ipairs(HomeQuest.WORKS) do
		b.works[id] = b.land[id] or (b.land.classic and CLASSIC[id])
		if b.works[id] then
			safe(NAMES[id], setWork, b, api, id, c ~= nil and c[id] == true)
		end
	end
	safe("стол управляющего", desk, b, api)
	safe("управляющий", steward, b)
	local function mark(name, position)
		b.model:SetAttribute(name, b.origin:PointToObjectSpace(position))
	end
	if b.desk then
		mark("DeskAt", b.desk.Position)
	end
	for _, id in ipairs(HomeQuest.WORKS) do
		if b.works[id] then
			mark(id == "sawmill" and "SawmillAt" or "QuarryAt", (at(b, b.works[id]) * CFrame.new(0, 3.5, -15)).Position)
		end
	end
end

-- Хозяин на своей базе, а её квест не взят: он играл до появления квестов или прогресс временный. Квест начинается
-- здесь же, иначе на острове нет ни заданий, ни дорожки. На временном прогрессе замок только осматривают: квест
-- начнётся, когда загрузится настоящий.
function Quest.begin(player, b)
	local data = Profiles.get(player)
	if player == b.owner and data and not temporary(player) and HomeQuest.step(data, b.race) == "talk" then
		Profiles.update(player, function(d)
			HomeQuest.start(d, b.race)
		end)
	end
end

-- Первый приход: игрок с заданием «подписать договор» попадает на пристань
function Quest.arrival(player, b)
	local data = Profiles.get(player)
	Quest.begin(player, b)
	if player == b.owner and b.land.arrive and data and HomeQuest.unsigned(data, b.race) then
		return b.land.arrive
	end
	return nil
end

function Quest.refresh(b)
	for id, label in pairs(b.labels or {}) do
		label.Text = workText(b, id)
	end
end

-- Можно ли строить здания: места открываются, когда квест сдан
function Quest.mayBuild(player, race)
	local data = Profiles.get(player)
	return data ~= nil and HomeQuest.plotsOpen(data, race)
end

-- Просьбы клиента. b — база, где стоит игрок (своя), или nil. Возвращает true, если просьба была наша.
-- arg — у questStart раса базы, чей квест берут
function Quest.request(player, action, b, api, arg)
	if action == "questStart" then
		local goblin = api.goblin()
		if goblin and api.near(player, goblin, 30) then
			local race = type(arg) == "string" and api.owns(player, arg) and arg or api.race(player)
			if not temporary(player) then
				Profiles.update(player, function(data)
					HomeQuest.start(data, race)
				end)
			end
			if Quest.mayEnter(player, race) then
				api.enter(player, race)
			end
		end
		return true
	elseif action == "report" then
		if b and b.owner == player and b.steward and api.near(player, b.steward, 24) and Quest.settled(player)
			and Profiles.update(player, function(data)
				local done = HomeQuest.finish(data, b.race)
				if done then
					Economy.questReward(data, b.race, os.time())
				end
				return done
			end) then
			-- облёт показывает и дальний берег: просим прислать весь остров
			task.spawn(function()
				pcall(function()
					player:RequestStreamAroundAsync(b.origin.Position, 5)
				end)
			end)
			api.openPlots(b)
			api.popup(player, "questDone")
		end
		return true
	elseif action == "sign" or action == "collect" or action == "exchange" then
		if not b or b.owner ~= player or not b.desk or not api.near(player, b.desk, 24) then
			return true
		end
		if not Quest.settled(player) then
			return true
		end
		if action == "sign" then
			if Profiles.update(player, function(data)
				return HomeQuest.sign(data, b.race)
			end) then
				api.popup(player, "keys")
			end
		elseif action == "collect" then
			collect(b, player)
		else
			if Economy.exchangeOffer(Profiles.get(player), os.time(), b.race).locked then
				Heroes.notify(player, Economy.EXCHANGE_LOCKED .. ".")
				return true
			end
			local got = Profiles.update(player, function(data)
				return Economy.exchange(data, os.time(), b.race, arg or 0) -- не больше, чем было написано на кнопке
			end) or 0
			Heroes.notify(player, got > 0 and ("Обмен: +" .. got .. " печатей") or "Менять пока нечего.")
		end
		return true
	end
	return false
end

-- Таблички «накоплено» у баз, где кто-то есть
function Quest.watch(bases)
	task.spawn(function()
		while true do
			task.wait(REFRESH)
			for _, b in pairs(bases) do
				if not b.emptySince then
					safe("таблички", Quest.refresh, b)
				end
			end
		end
	end)
end

return Quest
