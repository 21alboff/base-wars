-- ModuleScript "HomeBase" -> ServerScriptService.Server
-- Своя база игрока вне боя (этап В2). У каждой расы своя локация (Shared.HomeWorlds, Visuals/Homes, docs/home-worlds.md);
-- пока её нет, стоит замок из боя без врага. На базе есть места под здания, которые хозяин покупает за печати:
-- во дворе живут бойцы, которых игрок сам выбрал, тренируются у чучел и мишеней и уходят отдыхать в дома.
--
-- Где стоит: далеко к северу от карты (Shared.HomeBaseRules), у каждого игрока на сервере своё место.
-- Замок строится, когда игрок входит, и убирается через минуту после того, как на базе никого не осталось.
-- Что хранится: поле base профиля (ProfileSchema): race, residents, visitors. Сам замок не хранится.
--
-- Другие скрипты:
--   HomeBase.enter(player)              — на свою базу из лобби
--   HomeBase.back(player)               — с Арены в тот замок, откуда ушёл: свой или хозяина, у которого был в гостях
--   HomeBase.leave(player)              — с базы на поляну лобби
--   HomeBase.isInside(player)           — стоит ли игрок сейчас на какой-нибудь базе
-- Игрок на базе помечен атрибутом InHomeBase = true (интерфейс лобби прячется, бой его не трогает).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Races = require(Shared:WaitForChild("Races"))
local Economy = require(Shared:WaitForChild("Economy"))
local Schema = require(Shared:WaitForChild("ProfileSchema"))
local Rules = require(Shared:WaitForChild("HomeBaseRules"))
local HomeWorlds = require(Shared:WaitForChild("HomeWorlds")) -- описание локации каждой расы
local Server = script.Parent
local Quest = require(script:WaitForChild("Quest")) -- начальный квест, лесопилка, рудник, стол управляющего
local Architect = require(script:WaitForChild("Architect")) -- стол архитектора и облики зданий
local Visuals = require(Server:WaitForChild("Visuals"))
local Profiles = require(Server:WaitForChild("Profiles"))
local Heroes = require(Server:WaitForChild("Heroes"))
local Cosmetics = require(Server:WaitForChild("Cosmetics")) -- знамя хозяина у входа (награды между матчами)

local HomeBase = {}

local EMPTY_KEEP = 60 -- сколько секунд пустая база ещё стоит: вернулся быстро — строить заново не нужно
local REQUEST_GAP = 0.5 -- не чаще раза в полсекунды на игрока
local HELLO_GAP = 2 -- «пришли состояние» клиент шлёт один раз при запуске; чаще отвечать незачем
local PROMPT_REACH = 20 -- арка срабатывает, только если персонаж рядом (у подсказки 10 + запас на задержку сети)
local REBUILD_GAP = 4 -- смена расы перестраивает замок: не чаще раза в 4 секунды

------------------------------------------------------------------
-- Связь с клиентом
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "HomeBaseRemotes"
-- клиент -> сервер: ("enter", race?) | ("leave") | ("visit", userId) | ("setRace", race) | ("setResidents", { "Раса.Класс", ... })
--                   | ("setVisitors", "friends" | "all" | "nobody") | ("invite", userId) | ("letIn", userId)
--                   | ("decline", userId) | ("hello")
--                   | ("questStart", раса) | ("sign") | ("report") | ("collect") | ("exchange", сколько печатей на кнопке) — квест и стол управляющего (HomeBase.Quest)
--                   | ("buildPlot", id места) — построить здание из окна у таблички
--                   | ("setLook", { id, on }) — облик здания из редактора у стола архитектора
-- сервер -> клиент: состояние { inside, owner, ownerName, race, residents, visitors, players = { ... }, note }
--                   или всплывающее окно { popup = { kind = "invite" | "knock" | "picker" | "needQuest" | "contract" |
--                   "keys" | "desk" | "questDone" | "architect", from, name } }
local RequestEvent = Instance.new("RemoteEvent")
RequestEvent.Name = "Request"
RequestEvent.Parent = remotes
remotes.Parent = ReplicatedStorage

local folder = Instance.new("Folder")
folder.Name = "HomeBases"
folder.Parent = workspace

------------------------------------------------------------------
-- Базы на этом сервере
------------------------------------------------------------------
-- bases[ownerUserId] = { slot, origin, model, residents (Folder), clearGround, race, emptySince, owner }
local bases = {}
local slotTaken = {} -- slot -> ownerUserId
local where = {} -- player -> ownerUserId базы, на которой он стоит
local lastRequest = {}
local lastHello = {}
local lastRebuild = {}
local entering = {} -- player -> true, пока сервер переносит его в замок: второй запрос входа ждёт
local popupLog = {} -- кому и от кого недавно показывали окно (Rules.takePopup)
local building = {} -- player -> true, пока строится его база (второй вход в это время не строит ещё одну)
-- Приглашения в замок: invites[гость][хозяин] = до какого времени (os.clock). Хозяин позвал гостя
-- кнопкой «Позвать» или пустил постучавшего кнопкой «Пустить»: такой гость заходит при любой настройке.
local invites = {}
local calledIn = setmetatable({}, { __mode = "k" }) -- calledIn[гость] = хозяин, который сам его позвал или пустил
local knocks = {} -- knocks[хозяин][гость] = до какого времени: гость просил пустить

local function isRace(id)
	return Races.isValid(id)
end

local function freeSlot()
	local i = 1
	while slotTaken[i] do
		i += 1
	end
	return i
end

local function profileBase(player)
	local data = Profiles.get(player)
	return data and data.base, data
end

-- Базы рас, кроме Королевства, покупаются в лавке гоблина (Shared.Economy). Закрытую не ставим,
-- даже если в матче игрок выбрал эту расу. Пока профиль не загружен, известно только Королевство.
local function ownsBase(player, race)
	if not isRace(race) then
		return false
	end
	local data = Profiles.get(player)
	if not data then
		return race == Races.Default
	end
	return Economy.ownsBase(data, race)
end

local function raceOf(player)
	local base, data = profileBase(player)
	return Rules.baseRace(base, (data and data.lastRace) or player:GetAttribute("Race"), function(race)
		return ownsBase(player, race)
	end, Races.Default)
end

local function residentsOf(player, race)
	local base = profileBase(player)
	return Rules.residentsOf(base, race, isRace)
end

-- Игрок сервера по присланному клиентом номеру (nil, если номер не число или игрока нет)
local function playerById(id)
	if type(id) ~= "number" or id ~= id then
		return nil
	end
	return Players:GetPlayerByUserId(id)
end

-- Стоит ли персонаж у арки: подсказку может прислать и клиент, который стоит далеко
function HomeBase.isNear(player, part)
	local root = player.Character and player.Character.PrimaryPart
	return root ~= nil and (root.Position - part.Position).Magnitude <= PROMPT_REACH
end

-- Место локации: spec = { x, z, yaw } на её земле
local function placeFrame(b, spec)
	return b.origin * CFrame.new(spec.x, spec.y or b.land.height(spec.x, spec.z), spec.z) * CFrame.Angles(0, math.rad(spec.yaw or 0), 0)
end

-- Боец базы стоит на якоре: двигает его только клиент, физика и сеть не нужны
local function still(root, model)
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- приходит к игроку целиком
	end)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
		end
	end
	if root then
		root.Anchored = true
	end
end

-- Жители: модели бойцов на их местах тренировки. Двигает их клиент (HomeResidents.client.lua).
local function buildResidents(b, list)
	if b.residents then
		b.residents:Destroy()
	end
	local holder = Instance.new("Model")
	holder.Name = "Residents"
	local land = b.land
	local stations = Rules.stations(list, land)
	for i, r in ipairs(list) do
		local spot = stations[i]
		local cf
		if spot then
			local y = land.height(spot.x, spot.z)
			cf = CFrame.lookAt(Vector3.new(spot.x, y, spot.z), Vector3.new(spot.tx, y, spot.tz))
		else
			-- кому не хватило чучела, стоит у узла дорожек и сразу идёт гулять
			local n = land.nodes[(i % #land.nodes) + 1]
			cf = CFrame.new(n[1], land.height(n[1], n[2]), n[2])
		end
		local ok, root, model = pcall(Visuals.buildResident, r.race, r.class, 1, b.origin * cf, holder)
		if ok and model then
			model.Name = "Resident" .. i
			model:SetAttribute("Resident", i)
			model:SetAttribute("Cls", r.class)
			if spot then
				model:SetAttribute("Station", cf) -- в рамке замка
				model:SetAttribute("Target", Vector3.new(spot.tx, land.height(spot.tx, spot.tz), spot.tz))
			end
			still(root, model)
		elseif not ok then
			warn("Своя база: не удалось поставить жителя " .. r.race .. "." .. r.class .. ": " .. tostring(root))
		end
	end
	-- караул локации: стоит на постах, в список жителей игрока не входит
	for i, g in ipairs(land.guards) do
		local cf = CFrame.new(g.x, land.height(g.x, g.z), g.z) * CFrame.Angles(0, math.rad(g.yaw or 0), 0)
		local ok, root, model = pcall(Visuals.buildResident, b.race, g.class or "Spear", g.rank or 1, b.origin * cf, holder)
		if ok and model then
			model.Name = "Guard" .. i
			model:SetAttribute("Resident", -i)
			model:SetAttribute("Guard", true)
			model:SetAttribute("Cls", g.class or "Spear")
			still(root, model)
		elseif not ok then
			warn("Своя база: не удалось поставить часового: " .. tostring(root))
		end
	end
	holder.Parent = b.model
	b.residents = holder
end

-- Арки базы: выход в лобби у главных ворот и вход на Арену гладиаторов у левых ворот
local function arch(parent, cf, title, color, promptText, attr)
	local model = Instance.new("Model")
	model.Name = attr
	local function part(size, offset, col, material)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = cf * offset
		p.Color = col
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local stone = Color3.fromRGB(120, 116, 110)
	part(Vector3.new(1.6, 10, 1.6), CFrame.new(-4.2, 5, 0), stone, Enum.Material.Cobblestone)
	part(Vector3.new(1.6, 10, 1.6), CFrame.new(4.2, 5, 0), stone, Enum.Material.Cobblestone)
	part(Vector3.new(10.4, 1.6, 2), CFrame.new(0, 10.6, 0), stone, Enum.Material.Cobblestone)
	local veil = part(Vector3.new(6.8, 9.2, 0.3), CFrame.new(0, 4.8, 0), color, Enum.Material.Neon)
	veil.Transparency = 0.55
	veil.CanCollide = false
	veil.CastShadow = false
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(220, 34)
	sign.StudsOffset = Vector3.new(0, 7.5, 6) -- ближе к игроку, чем стена и сама арка: иначе они срезают буквы
	sign.MaxDistance = 90
	sign.Parent = veil
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = title
	label.Parent = sign
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HomeBasePrompt"
	prompt.ActionText = promptText
	prompt.ObjectText = title
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(attr, true)
	prompt.Parent = veil
	model.Parent = parent
	return model, prompt, label, veil
end

local questApi = {} -- чем квест пользуется здесь: заполняется ниже
local markOut, broadcast, plotPrompt -- описаны ниже: снять метку базы; разослать всем состояние; кнопка «Построить»

local function trialsModule()
	local m = Server and Server:FindFirstChild("Trials")
	if not m then
		return nil
	end
	local ok, t = pcall(require, m)
	if ok and type(t) == "table" and type(t.enter) == "function" then
		return t
	end
	return nil
end

-- leaving — гости, которых сейчас переносят в лобби: перенос ждёт подгрузки мира до 5 секунд, и всё это время пол
-- под ними должен стоять. Сама база для игры пропадает сразу, модель, рельеф и место в ряду освобождаются потом.
local DEMOLISH_WAIT = 6
local function destroyBase(ownerId, leaving)
	local b = bases[ownerId]
	if not b then
		return
	end
	bases[ownerId] = nil
	local function demolish()
		slotTaken[b.slot] = nil
		if b.model then
			b.model:Destroy()
		end
		if b.clearGround then
			pcall(b.clearGround)
		end
	end
	local function waiting()
		for _, p in ipairs(leaving or {}) do
			if p.Parent == Players and p:GetAttribute("Teleporting") then
				return true
			end
		end
		return false
	end
	if not waiting() then
		demolish()
		return
	end
	if b.model then
		b.model.Name = "HomeBaseOld" -- хозяин может тут же построить новую: по имени её ищут клиент и облики
	end
	task.spawn(function()
		local deadline = os.clock() + DEMOLISH_WAIT
		repeat
			task.wait(0.25)
		until os.clock() >= deadline or not waiting()
		demolish()
	end)
end

------------------------------------------------------------------
-- Здания за монеты замка
------------------------------------------------------------------
-- Хозяин строит здание на месте plot. Сначала ставим модель, потом списываем монеты: сбой постройки ничего не стоит.
local function build(player, b, plot)
	if not Quest.settled(player) then
		return
	end
	local base, data = profileBase(player)
	if Rules.builtOf(base, b.race, b.land)[plot.id] then
		return
	end
	if not Quest.mayBuild(player, b.race) then
		Heroes.notify(player, "Сначала закончите задание управляющего.")
		return
	end
	local offer = Economy.plotOffer(data, b.race, b.land.plots, plot.id)
	local coins = Economy.castle(data, b.race, os.time()).coins
	if coins < offer.price then
		Heroes.notify(player, "Не хватает монет замка: нужно " .. offer.price .. ", в казне " .. coins .. ". Соберите доход зданий.")
		return
	end
	local ok, err = pcall(Visuals.Homes.setPlot, b.home, plot, true)
	if not ok then
		warn("Своя база: " .. tostring(err))
		Heroes.notify(player, "Построить не получилось, монеты не потрачены.")
		return
	end
	local paid, bonus = Profiles.update(player, function(d)
		local done, _, gift = Economy.buildPlot(d, b.race, b.land.plots, plot.id, os.time())
		return done, gift
	end)
	if not paid then
		Visuals.Homes.setPlot(b.home, plot, false)
		plotPrompt(b, plot)
		return
	end
	local grown, why = pcall(Visuals.Homes.village, b.home, HomeWorlds.count(b.land, Rules.builtOf(profileBase(player), b.race, b.land)))
	if not grown then
		warn("Своя база: " .. tostring(why))
	end
	Heroes.notify(player, "Построено: " .. plot.name .. ". Доход +" .. offer.rate .. " в час"
		.. (bonus and ". Премия управляющего за первое здание: +" .. bonus .. " монет" or ""))
	broadcast()
end

-- Табличка с ценой и кнопкой на пустом месте, рядом прозрачная модель будущего здания. Пока квест не сдан, их нет.
-- Кнопка открывает у хозяина окно с описанием (HomePlots), покупка приходит просьбой "buildPlot".
function plotPrompt(b, plot)
	local ownerId = b.owner.UserId
	local base, data = profileBase(b.owner)
	local holder = b.model:FindFirstChild("Plot_" .. plot.id)
	if not b.home or not holder or holder:FindFirstChild("PlotSign") or (data and not Quest.mayBuild(b.owner, b.race))
		or Rules.builtOf(base, b.race, b.land)[plot.id] then
		return
	end
	local offer = Economy.plotOffer(data or Schema.defaults(), b.race, b.land.plots, plot.id)
	local p = Instance.new("Part")
	p.Name = "PlotSign"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = placeFrame(b, plot) * CFrame.new(0, 3.5, -plot.d / 2 - 2)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PlotPrompt"
	prompt:SetAttribute("Plot", plot.id)
	prompt:SetAttribute("Owner", ownerId)
	prompt.ActionText = "Подробнее"
	prompt.ObjectText = plot.name .. ", " .. offer.price .. " монет"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = p
	p.Parent = holder
	Visuals.Homes.board(b.home, plot, holder, offer.price, offer.rate)
	Visuals.Homes.ghost(b.home, plot, holder)
end

-- Квест сдан: на всех местах появляются таблички
local function openPlots(b)
	for _, plot in ipairs(b.land.plots) do
		plotPrompt(b, plot)
	end
end

-- Хозяин нажал «Построить» в окне здания
local function buildAsked(player, plotId)
	local b = bases[where[player]]
	if not b or b.owner ~= player or type(plotId) ~= "string" then
		return
	end
	local plot = HomeWorlds.plot(b.land, plotId)
	local holder = plot and b.model:FindFirstChild("Plot_" .. plotId)
	local sign = holder and holder:FindFirstChild("PlotSign")
	if sign and questApi.near(player, sign, 30) then
		build(player, b, plot)
	end
end

-- Что должно стоять на базе по прогрессу хозяина, одной строкой: по ней видно, что база построена не по тому прогрессу
local function standsNow(owner, race, land)
	local base = profileBase(owner)
	local c = base and base.castles[race]
	local list = { c and c.sawmill == true and "sawmill" or "", c and c.quarry == true and "quarry" or "" }
	local done = Rules.builtOf(base, race, land)
	for _, plot in ipairs(land.plots) do
		table.insert(list, done[plot.id] and plot.id or "")
	end
	return race .. ":" .. table.concat(list, ",")
end

-- sameSlot — место прежнего замка при перестройке; без него берётся первое свободное
local function buildBase(owner, sameSlot)
	local ownerId = owner.UserId
	local slot = sameSlot or freeSlot()
	slotTaken[slot] = ownerId
	local race = raceOf(owner)
	local cx, cz = Rules.slotCenter(slot)
	local own = Visuals.Homes.has(race)
	local land = own and HomeWorlds.get(race) or HomeWorlds.Classic
	local origin = CFrame.new(cx, land.level, cz)
	local model = Instance.new("Model")
	model.Name = "HomeBase_" .. ownerId
	model:SetAttribute("Owner", ownerId)
	model:SetAttribute("Origin", origin)
	model:SetAttribute("Race", race)
	-- emptySince: пока никто не вошёл, база считается пустой и уберётся сама, если вход не случился
	local b = { slot = slot, origin = origin, model = model, race = race, land = land, owner = owner, emptySince = os.clock() }
	bases[ownerId] = b
	-- Модель сразу в мире: HD-дома, казарма и Цитадель ищут пол лучом, и пол базы (каменный двор) должен
	-- уже быть в workspace, иначе луч проходит до рельефа под ним. Всё строится в одном кадре, без пауз.
	model.Parent = folder
	Quest.prepare(owner, race)
	b.stands = standsNow(owner, race, land)
	if own then
		Profiles.update(owner, function(data)
			Economy.syncCastle(data, race, land.plots, os.time())
		end)
	end
	local ok, err = pcall(function()
		if own then
			b.home = Visuals.Homes.build(race, origin, model, Rules.builtOf(profileBase(owner), race, land))
			b.clearGround, b.paintGround = b.home.ground.clear, b.home.ground.paint
		else
			b.clearGround, b.paintGround = Visuals.buildHomeGround(origin, model)
			Visuals.buildHomeCastle(race, origin, model)
		end
	end)
	if not ok then
		error("замок не построился: " .. tostring(err)) -- недостроенное уберёт safeBuild
	end
	Quest.build(b, questApi)
	local okDesk, deskError = pcall(Architect.build, b, questApi)
	if not okDesk then
		warn("Своя база, стол архитектора: " .. tostring(deskError)) -- без него замок всё равно открывается
	end
	buildResidents(b, residentsOf(owner, race))
	-- знамя хозяина стоит в (8, -40) от переданной рамки: у своей локации сдвигаем рамку так, чтобы оно встало в land.banner
	pcall(Cosmetics.homeBanner, model, land.banner and placeFrame(b, land.banner) * CFrame.new(-8, 0, 40) or origin, owner)
	openPlots(b)
	local _, exitPrompt, _, exitVeil = arch(model, placeFrame(b, land.exit), "Выход в лобби", Color3.fromRGB(120, 180, 255),
		"Вернуться в лобби", "HomeExit")
	exitPrompt.Triggered:Connect(function(player)
		if where[player] == ownerId and HomeBase.isNear(player, exitVeil) then
			HomeBase.leave(player)
		end
	end)
	local trialsCf = placeFrame(b, land.trials)
	local _, trialsPrompt, trialsLabel, trialsVeil = arch(model, trialsCf, "Арена гладиаторов", Color3.fromRGB(255, 190, 90),
		"Войти", "HomeTrials")
	trialsPrompt.Triggered:Connect(function(player)
		if where[player] ~= ownerId or player:GetAttribute("MatchSide") or player:GetAttribute("InTrials")
			or not HomeBase.isNear(player, trialsVeil) then
			return
		end
		local trials = trialsModule()
		if not trials then
			Heroes.notify(player, "Арена гладиаторов ещё строится. Скоро здесь откроется вход.")
			return
		end
		player:SetAttribute("HomeBaseReturn", ownerId) -- Арена вернёт игрока сюда через HomeBase.back
		local okEnter, e = pcall(trials.enter, player)
		if not okEnter then
			warn("Своя база: вход на Арену не удался: " .. tostring(e))
		end
		if player:GetAttribute("InTrials") then
			markOut(player) -- он уже на Арене: на базе его нет сразу, а не через секунду присмотра
			broadcast()
		else
			player:SetAttribute("HomeBaseReturn", nil)
		end
	end)
	if not trialsModule() then
		trialsLabel.Text = "Арена гладиаторов (скоро)"
	end
	-- Чей это замок: надпись над главным зданием видна со всего двора
	local signPart = Instance.new("Part")
	signPart.Name = "OwnerSign"
	signPart.Anchored = true
	signPart.CanCollide = false
	signPart.CanQuery = false
	signPart.CanTouch = false
	signPart.Transparency = 1
	signPart.Size = Vector3.new(1, 1, 1)
	signPart.CFrame = origin * CFrame.new(land.sign.x, land.sign.y, land.sign.z)
	signPart.Parent = model
	local ownerSign = Instance.new("BillboardGui")
	ownerSign.Size = UDim2.fromOffset(320, 44)
	ownerSign.MaxDistance = 400
	ownerSign.Parent = signPart
	local ownerLabel = Instance.new("TextLabel")
	ownerLabel.BackgroundTransparency = 1
	ownerLabel.Size = UDim2.fromScale(1, 1)
	ownerLabel.Font = Enum.Font.GothamBlack
	ownerLabel.TextScaled = true
	ownerLabel.TextColor3 = Color3.fromRGB(246, 217, 140)
	ownerLabel.TextStrokeTransparency = 0.2
	ownerLabel.Text = "Замок игрока " .. owner.DisplayName
	ownerLabel.Parent = ownerSign
	return b
end

-- Перестроить стоящий замок на том же месте. Старый прячется, а не удаляется: новый ищет пол лучом, и крыши
-- старого ему мешали бы. Не вышло построить — старый возвращается. Всё в одном кадре, игроки этого не видят.
-- Рельеф у рас разный: старый убираем до постройки нового, при неудаче кладём обратно.
local function rebuildBase(owner)
	local ownerId = owner.UserId
	local old = bases[ownerId]
	old.model.Parent = nil
	if old.clearGround then
		old.clearGround()
	end
	bases[ownerId] = nil
	building[owner] = true
	local ok, result = pcall(buildBase, owner, old.slot)
	building[owner] = nil
	if ok then
		old.model:Destroy()
		return result
	end
	warn("Своя база: " .. tostring(result))
	local broken = bases[ownerId]
	if broken then
		broken.model:Destroy()
		if broken.clearGround then
			broken.clearGround()
		end
	end
	if old.paintGround then
		old.paintGround()
	end
	bases[ownerId] = old
	old.model.Parent = folder
	return nil
end

-- То же, и всех, кто был на базе, поставить ко входу новой. false — новая не построилась, стоит прежняя.
local putInside
local function rebuildWithVisitors(owner)
	-- гости и хозяин остаются на месте, пол под ними не пропадает
	local visitors = {}
	for p, id in pairs(where) do
		if id == owner.UserId then
			table.insert(visitors, p)
		end
	end
	local nb = rebuildBase(owner)
	if not nb then
		return false
	end
	for _, p in ipairs(visitors) do
		putInside(p, nb)
	end
	return true
end

-- Построить базу; если не вышло, убрать недостроенное и вернуть nil
local function safeBuild(owner)
	building[owner] = true
	local ok, result = pcall(buildBase, owner)
	building[owner] = nil
	if not ok then
		warn("Своя база: " .. tostring(result))
		destroyBase(owner.UserId)
		return nil
	end
	return result
end

------------------------------------------------------------------
-- Состояние для клиента
------------------------------------------------------------------
-- Все игроки сервера, кроме самого игрока: чей замок можно открыть и как туда попасть
local function playerList(viewer)
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= viewer then
			local data = Profiles.get(p)
			local b = bases[p.UserId]
			local guests = 0
			for _, id in pairs(where) do
				if id == p.UserId then
					guests += 1
				end
			end
			table.insert(out, {
				userId = p.UserId,
				name = p.DisplayName,
				race = (b and b.race) or raceOf(p),
				open = b ~= nil, -- замок уже стоит
				people = guests, -- сколько сейчас в нём
				rule = data and data.base and data.base.visitors or "friends",
				invited = Rules.hasInvite(invites, viewer, p.UserId, os.clock()), -- этот хозяин позвал меня
				inMatch = p:GetAttribute("MatchSide") ~= nil,
			})
		end
	end
	return out
end

local function sendState(player, note)
	local base = profileBase(player)
	local ownerId = where[player]
	local b = ownerId and bases[ownerId]
	local race = (b and b.race) or raceOf(player)
	local own = {}
	for _, r in ipairs(residentsOf(player, raceOf(player))) do
		table.insert(own, Rules.residentId(r.race, r.class))
	end
	local owned = {} -- какие базы открыты: { раса = true }
	for _, id in ipairs(Races.Order) do
		owned[id] = ownsBase(player, id) or nil
	end
	RequestEvent:FireClient(player, {
		inside = b ~= nil,
		owner = ownerId,
		ownerName = b and b.owner.DisplayName or nil,
		race = race,
		myRace = raceOf(player),
		ownedRaces = owned,
		residents = own,
		maxResidents = Rules.MAX_RESIDENTS,
		visitors = base and base.visitors or "friends",
		players = playerList(player),
		saving = Profiles.status(player),
		note = note,
	})
end

function broadcast()
	for _, p in ipairs(Players:GetPlayers()) do
		sendState(p)
	end
end

------------------------------------------------------------------
-- Вход и выход
------------------------------------------------------------------
local function spawnFrame(b, player)
	return placeFrame(b, Quest.arrival(player, b) or b.land.spawn) * CFrame.new(0, 3.5, 0)
end

local BASE_CLOSED = "Эта база ещё закрыта. Её продаёт гоблин в лавке на площади."
local BLOCK_TEXT = {
	match = "Во время матча на базу не попасть. Сначала доиграйте или выйдите из матча.",
	trials = "Сначала выйдите с Арены.",
	room = "Своя база открывается из лобби, а это комната матча.",
	world = "Мир ещё строится, попробуйте через несколько секунд.",
}

-- Пускаем ли игрока в замок сейчас; если нет, пишем ему почему
local function canEnter(player)
	if player.Parent ~= Players then
		return false
	end
	local why = Rules.entryBlock({
		match = player:GetAttribute("MatchSide") ~= nil,
		trials = player:GetAttribute("InTrials") ~= nil,
		room = workspace:GetAttribute("MatchRoom"),
		world = Visuals.worldBuilt or Visuals.worldFailed ~= nil, -- база стоит за краем карты и без неё обходится
		body = player.Character ~= nil and player.Character.PrimaryPart ~= nil,
	})
	if why and BLOCK_TEXT[why] then
		sendState(player, BLOCK_TEXT[why])
	end
	return why == nil
end

-- На базе ownerId стало на одного меньше: если никого не осталось, пошёл отсчёт до уборки замка
local function noteEmpty(ownerId)
	local b = ownerId and bases[ownerId]
	if not b then
		return
	end
	for _, id in pairs(where) do
		if id == ownerId then
			return
		end
	end
	b.emptySince = os.clock()
end

-- onArrived (необязательно) вызывается, когда персонаж действительно оказался в замке: подгрузка мира перед
-- переносом длится до 5 секунд, и за это время игрока может забрать матч или более новый перенос
function putInside(player, b, onArrived)
	local ownerId = b.owner.UserId
	local before = where[player]
	where[player] = ownerId
	b.emptySince = nil
	if before ~= ownerId then
		noteEmpty(before) -- перешёл из замка в замок: прежний мог опустеть
	end
	player:SetAttribute("InHomeBase", true)
	player:SetAttribute("HomeRace", b.race) -- по ним клиент включает свет и погоду локации (HomeWorld.client.lua)
	player:SetAttribute("HomeOrigin", b.origin)
	if player == b.owner then
		Architect.refresh(b) -- облики могли купить в лавке, пока замок стоял
	end
	player:SetAttribute("HomeBaseReturn", nil)
	-- пока мир подгружался, игрока мог забрать матч или Арена: тогда этот перенос уже не нужен
	task.spawn(function()
		local character = player.Character
		local valid = false
		Heroes.teleport(player, spawnFrame(b, player), function()
			-- погибшего Heroes.teleport не переносит: без этой проверки приглашение сгорало, а гость оставался в лобби
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			valid = where[player] == ownerId and not player:GetAttribute("MatchSide") and not player:GetAttribute("InTrials")
				and not (hum and hum.Health <= 0)
			return valid
		end)
		if valid and player.Parent == Players and character and character.Parent and player.Character == character then
			-- камера после переноса смотрит туда же, куда смотрела в лобби: клиент ставит её за спину героя
			RequestEvent:FireClient(player, { popup = { kind = "arrived", look = character:GetPivot().LookVector } })
			if onArrived then
				onArrived()
			end
		end
	end)
end

-- Один перенос в замок за раз: внутри входа есть паузы, и второй запрос не должен вклиниться в первый
local function oneEntry(player, f, ...)
	if entering[player] then
		return false
	end
	entering[player] = true
	local ok, result = pcall(f, player, ...)
	entering[player] = nil
	if not ok then
		warn("Своя база: вход не удался: " .. tostring(result))
		return false
	end
	return result
end

local applyRace -- описана ниже: меняет расу замка в профиле и перестраивает стоящий замок

-- Смена расы идёт не чаще раза в REBUILD_GAP секунд, откуда бы её ни попросили
local function takeRebuild(player)
	local now = os.clock()
	if building[player] or now - (lastRebuild[player] or -99) < REBUILD_GAP then
		sendState(player, "Замок ещё перестраивается, подождите пару секунд.")
		return false
	end
	lastRebuild[player] = now
	return true
end

local function enterOwn(player, race)
	-- метка «вернуть в замок после Арены» одноразовая: не вышло вернуть сейчас, позже не вернёт
	player:SetAttribute("HomeBaseReturn", nil)
	if not canEnter(player) then
		return false
	end
	if building[player] then
		sendState(player, "Замок ещё строится, подождите пару секунд.")
		return false
	end
	if isRace(race) and not ownsBase(player, race) then
		sendState(player, BASE_CLOSED)
		return false
	end
	local target = isRace(race) and race or raceOf(player)
	local open, why = Quest.mayEnter(player, target)
	if not open then
		sendState(player, why)
		RequestEvent:FireClient(player, { popup = { kind = "needQuest", race = target } })
		return false
	end
	if target ~= raceOf(player) then
		if not takeRebuild(player) then
			return false
		end
		applyRace(player, target)
	end
	local b = bases[player.UserId]
	if not b then
		-- замок строится за один кадр и на слабом компьютере подвисает: сначала предупреждаем
		sendState(player, "Строим вашу базу...")
		task.wait(0.1)
		if not canEnter(player) then
			return false -- за это время игрок ушёл или его забрал матч
		end
		-- пока ждали, замок мог построить гость, который шёл сюда же
		b = bases[player.UserId] or safeBuild(player)
		if not b then
			sendState(player, "Базу построить не удалось, попробуйте ещё раз.")
			return false
		end
	end
	putInside(player, b)
	broadcast()
	return true
end

-- race (необязательно): какой замок поставить — игрок выбирает расу, когда идёт в свой замок
function HomeBase.enter(player, race)
	return oneEntry(player, enterOwn, race)
end

-- Замок хозяина: стоящий или построенный сейчас (хозяин может быть в лобби — гость всё равно зайдёт)
local function ensureBase(owner)
	local b = bases[owner.UserId]
	if b then
		return b
	end
	if building[owner] then
		return nil
	end
	return safeBuild(owner)
end

local function isFriend(a, bId)
	local ok, f = pcall(function()
		return a:IsFriendsWith(bId)
	end)
	return ok and f == true
end

local function popup(player, kind, from)
	RequestEvent:FireClient(player, { popup = { kind = kind, from = from and from.UserId, name = from and from.DisplayName } })
end

-- Можно ли гостю в замок хозяина прямо сейчас: настройка хозяина, дружба и живое приглашение
local function mayVisit(player, owner, friend)
	local data = Profiles.get(owner)
	local rule = data and data.base and data.base.visitors or "friends"
	return Rules.visitDecision(rule, friend, Rules.hasInvite(invites, player, owner.UserId, os.clock())) == "go"
end

local function visitOther(player, owner)
	local ownerId = owner.UserId
	if where[player] == ownerId then
		sendState(player, "Вы уже в этом замке.")
		return false
	end
	if not canEnter(player) then
		return false
	end
	local friend = isFriend(player, ownerId) -- спрашивает Roblox и может ждать ответа
	if owner.Parent ~= Players then
		sendState(player, "Этого игрока уже нет на сервере.")
		return false
	end
	if not mayVisit(player, owner, friend) then
		local now = os.clock()
		-- стучим: хозяин решает сам, кнопками «Пустить» или «Нет»
		if owner:GetAttribute("MatchSide") then
			sendState(player, owner.DisplayName .. " сейчас в матче. Попросите пустить позже.")
			return false
		end
		if not Rules.takePopup(popupLog, owner, player, now) then
			sendState(player, "Просьбу уже отправили недавно. Подождите несколько секунд.")
			return false
		end
		knocks[owner] = knocks[owner] or {}
		knocks[owner][player] = now + Rules.INVITE_TTL
		popup(owner, "knock", player)
		sendState(player, "Попросили " .. owner.DisplayName .. " пустить вас в замок. Ждём ответа.")
		return false
	end
	sendState(player, "Идём в замок игрока " .. owner.DisplayName .. "...")
	task.wait(0.1)
	if not canEnter(player) then
		return false
	end
	if owner.Parent ~= Players then
		sendState(player, "Этого игрока уже нет на сервере.")
		return false
	end
	if not mayVisit(player, owner, friend) then
		sendState(player, owner.DisplayName .. " больше не пускает гостей.") -- закрыл замок, пока мы собирались
		return false
	end
	local b = ensureBase(owner)
	if not b then
		sendState(player, "Замок не построился, попробуйте ещё раз.")
		return false
	end
	calledIn[player] = Rules.hasInvite(invites, player, ownerId, os.clock()) and ownerId or nil
	putInside(player, b, function()
		-- приглашение одноразовое, но тратится только теперь, когда гость действительно в замке
		if invites[player] then
			invites[player][ownerId] = nil
		end
		if knocks[owner] then
			knocks[owner][player] = nil
		end
		if owner.Parent == Players then
			Heroes.notify(owner, player.DisplayName .. " зашёл к вам в замок")
		end
	end)
	broadcast()
	return true
end

local function visit(player, ownerId)
	local owner = playerById(ownerId)
	if owner == player then
		return HomeBase.enter(player)
	end
	if not owner then
		sendState(player, "Этого игрока уже нет на сервере.")
		return false
	end
	return oneEntry(player, visitOther, owner)
end

-- С Арены обратно. Гостя, которого хозяин звал сам, пускаем снова без просьбы; если больше не пускают, он идёт
-- в лобби (false), а не стучится и не попадает в свой замок.
function HomeBase.back(player)
	local ownerId = player:GetAttribute("HomeBaseReturn")
	player:SetAttribute("HomeBaseReturn", nil)
	if ownerId == player.UserId then
		return HomeBase.enter(player)
	end
	local owner = type(ownerId) == "number" and playerById(ownerId)
	if not owner then
		return false
	end
	if calledIn[player] == ownerId then
		Rules.addInvite(invites, player, ownerId, os.clock())
	end
	return mayVisit(player, owner, isFriend(player, ownerId)) and oneEntry(player, visitOther, owner)
end

-- Хозяин зовёт игрока в свой замок: у гостя всплывает «X зовёт вас в свой замок» с «Пойти» и «Нет»
local function invite(owner, guestId)
	local guest = playerById(guestId)
	if not guest or guest == owner then
		return
	end
	if owner:GetAttribute("MatchSide") or owner:GetAttribute("InTrials") or workspace:GetAttribute("MatchRoom") then
		sendState(owner, "Звать в замок можно из лобби или из самого замка.")
		return
	end
	if guest:GetAttribute("MatchSide") then
		sendState(owner, guest.DisplayName .. " сейчас в матче, позовите позже.")
		return
	end
	if guest:GetAttribute("InTrials") then
		sendState(owner, guest.DisplayName .. " сейчас на Арене, позовите позже.")
		return
	end
	if where[guest] == owner.UserId then
		sendState(owner, guest.DisplayName .. " уже у вас в замке.")
		return
	end
	local now = os.clock()
	if not Rules.takePopup(popupLog, guest, owner, now) then
		sendState(owner, guest.DisplayName .. " недавно уже получил приглашение. Подождите несколько секунд.")
		return
	end
	Rules.addInvite(invites, guest, owner.UserId, now)
	popup(guest, "invite", owner)
	sendState(owner, "Позвали " .. guest.DisplayName .. ". Как только он согласится, окажется у вас в замке.")
	sendState(guest)
end

-- Хозяин пускает постучавшего: тот сразу переносится в замок
local function letIn(owner, guestId)
	local guest = playerById(guestId)
	local list = knocks[owner]
	if not guest or not list or not list[guest] or list[guest] < os.clock() then
		sendState(owner, "Этот игрок уже не ждёт.")
		return
	end
	list[guest] = nil
	Rules.addInvite(invites, guest, owner.UserId, os.clock())
	if not visit(guest, owner.UserId) and guest.Parent == Players then
		-- приглашение осталось: гость зайдёт сам из окна выбора замка, когда освободится
		sendState(owner, guest.DisplayName .. " сейчас не может войти. Разрешение действует ещё минуту.")
		sendState(guest)
	end
end

-- Отказ: гость не пошёл по приглашению или хозяин не пустил постучавшего
local function decline(player, otherId)
	local other = playerById(otherId)
	if not other then
		return
	end
	if invites[player] and invites[player][otherId] then
		invites[player][otherId] = nil
		sendState(other, player.DisplayName .. " не пойдёт в замок сейчас.")
	end
	if knocks[player] and knocks[player][other] then
		knocks[player][other] = nil
		sendState(other, player.DisplayName .. " сейчас не пускает гостей.")
	end
end

-- Ушёл с базы (сам, переродился, его забрал матч). teleport = false: никуда не переносим.
function markOut(player)
	local ownerId = where[player]
	where[player] = nil
	player:SetAttribute("InHomeBase", nil)
	player:SetAttribute("HomeRace", nil)
	player:SetAttribute("HomeOrigin", nil)
	noteEmpty(ownerId)
end

function HomeBase.leave(player)
	if not where[player] then
		return
	end
	markOut(player)
	local lobbySpawn = workspace:FindFirstChild("LobbySpawn")
	if lobbySpawn then
		task.spawn(Heroes.teleport, player, lobbySpawn.CFrame + Vector3.new(0, 4, 0), function()
			return not player:GetAttribute("MatchSide") and not player:GetAttribute("InTrials")
		end)
	end
	broadcast()
end

-- Прогресс игрока подменили (тестовый режим): убрать его замок, следующий вход построит новый.
-- Гости возвращаются в лобби. false — замок сейчас строится или в него входят.
function HomeBase.reset(player)
	if building[player] or entering[player] then
		return false
	end
	local leaving = {}
	for p, id in pairs(table.clone(where)) do
		if id == player.UserId then
			HomeBase.leave(p)
			table.insert(leaving, p)
		end
	end
	destroyBase(player.UserId, leaving)
	broadcast()
	return true
end

-- Арка «Моя база» в лобби: открыть игроку окно выбора замка (раса, «Войти», замки других игроков)
function HomeBase.openPicker(player)
	if where[player] or player:GetAttribute("MatchSide") or player:GetAttribute("InTrials") then
		return
	end
	RequestEvent:FireClient(player, { popup = { kind = "picker" } })
end

function HomeBase.isInside(player)
	return where[player] ~= nil
end

------------------------------------------------------------------
-- Настройки базы
------------------------------------------------------------------
function applyRace(player, race)
	local oldRace = raceOf(player)
	local savedRace, savedResidents
	Profiles.update(player, function(data)
		savedRace, savedResidents = data.base.race, data.base.residents
		data.base.race = race
		-- жители прошлой расы переезжают вместе с замком: те же классы, новая раса
		local moved = {}
		for _, id in ipairs(Rules.cleanResidents(data.base.residents, isRace)) do
			local r, c = Rules.parseResident(id)
			table.insert(moved, Rules.residentId(r == oldRace and race or r, c))
		end
		data.base.residents = moved
	end)
	local b = bases[player.UserId]
	if b and b.race ~= race then
		if not rebuildWithVisitors(player) then
			-- остаётся прежний замок, и в профиле прежняя раса; все стоят там, где стояли
			Profiles.update(player, function(data)
				data.base.race, data.base.residents = savedRace, savedResidents
			end)
			sendState(player, "Новый замок не построился, оставили прежний.")
		end
	end
	broadcast()
end

local function setRace(player, race)
	if not isRace(race) then
		return
	end
	if not ownsBase(player, race) then
		sendState(player, BASE_CLOSED)
		return
	end
	local open, why = Quest.mayEnter(player, race)
	if not open then
		sendState(player, why)
		return
	end
	if takeRebuild(player) then
		applyRace(player, race)
		local b = bases[player.UserId]
		if b and where[player] == player.UserId then
			Quest.begin(player, b)
		end
	end
end

local function setResidents(player, list)
	local clean = Rules.cleanResidents(list, isRace)
	Profiles.update(player, function(data)
		data.base.residents = clean
	end)
	local b = bases[player.UserId]
	if b then
		buildResidents(b, residentsOf(player, b.race))
	end
	sendState(player)
end

local VISITOR_RULES = { friends = true, all = true, nobody = true }

-- Кого настройка хозяина не пускает, те уходят в лобби. keepInvited: кого он позвал сам, остаются
local function evict(owner, keepInvited)
	local base = profileBase(owner)
	local rule = base and base.visitors or "friends"
	if rule == "all" then
		return
	end
	local guests = {}
	for p, id in pairs(where) do
		if id == owner.UserId and p ~= owner and not (keepInvited and calledIn[p] == id) then
			table.insert(guests, p)
		end
	end
	for _, p in ipairs(guests) do
		local stay = rule == "friends" and isFriend(p, owner.UserId)
		-- пока спрашивали про дружбу, гость мог уйти сам
		if not stay and where[p] == owner.UserId then
			HomeBase.leave(p)
			Heroes.notify(p, owner.DisplayName .. " сейчас не пускает гостей.")
		end
	end
end

local function setVisitors(player, rule)
	if not VISITOR_RULES[rule] then
		return
	end
	Profiles.update(player, function(data)
		data.base.visitors = rule
	end)
	if rule ~= "all" then -- замок закрыли: прежние приглашения больше не пускают, и с Арены тоже. Позвать можно заново
		for _, list in pairs(invites) do
			list[player.UserId] = nil
		end
		for guest, ownerId in pairs(calledIn) do
			if ownerId == player.UserId then
				calledIn[guest] = nil
			end
		end
	end
	evict(player)
	sendState(player)
end

RequestEvent.OnServerEvent:Connect(function(player, action, arg)
	if type(action) ~= "string" then
		return
	end
	local now = os.clock()
	if action == "hello" then
		-- свой счёт времени: первый запрос клиента проходит всегда и не задерживает нажатие кнопки сразу после него
		if now - (lastHello[player] or -99) >= HELLO_GAP then
			lastHello[player] = now
			sendState(player)
		end
		return
	end
	if now - (lastRequest[player] or -99) < REQUEST_GAP then
		return
	end
	lastRequest[player] = now
	if action == "enter" then
		HomeBase.enter(player, arg)
	elseif action == "invite" then
		invite(player, arg)
	elseif action == "letIn" then
		letIn(player, arg)
	elseif action == "decline" then
		decline(player, arg)
	elseif action == "leave" then
		HomeBase.leave(player)
	elseif action == "visit" then
		visit(player, arg)
	elseif action == "setRace" then
		setRace(player, arg)
	elseif action == "setResidents" then
		setResidents(player, arg)
	elseif action == "setVisitors" then
		setVisitors(player, arg)
	elseif action == "buildPlot" then
		buildAsked(player, arg)
	elseif action == "setLook" then
		Architect.choose(player, bases[where[player]], arg, Quest.settled)
	else
		Quest.request(player, action, bases[where[player]], questApi, arg)
	end
end)

questApi.near = function(player, part, reach)
	local root = player.Character and player.Character.PrimaryPart
	return root ~= nil and (root.Position - part.Position).Magnitude <= reach
end
questApi.stands = function(player, b, part) -- на этой базе и у этой кнопки
	return where[player] == b.owner.UserId and HomeBase.isNear(player, part)
end
questApi.popup = popup
questApi.openPlots = openPlots
questApi.enter = HomeBase.enter
questApi.owns = ownsBase
questApi.race = raceOf
questApi.goblin = function() -- деталь у ног гоблина-управляющего (ставит HomeBaseServer)
	local castle = workspace:FindFirstChild("LobbyCastle")
	local shop = castle and castle:FindFirstChild("QuestGoblin")
	return shop and shop:FindFirstChild("Counter")
end
Quest.watch(bases)
-- Настоящий прогресс догрузился вместо временного: база построена по временному. Не те здания или раса — строим заново
-- на том же месте; закрытая база (не куплена или квест не взят) — все возвращаются в лобби.
Profiles.onReloaded(function(player)
	while building[player] or entering[player] do
		task.wait(0.2)
	end
	local b = bases[player.UserId]
	if not b or player.Parent ~= Players then
		return
	end
	local race = raceOf(player)
	local open, why = Quest.mayEnter(player, race)
	if not open then
		HomeBase.reset(player)
		Heroes.notify(player, why)
		return
	end
	evict(player, true) -- гости вошли по временным настройкам
	b = bases[player.UserId] -- пока спрашивали про дружбу, база могла уйти
	if not b or player.Parent ~= Players or building[player] then
		return
	end
	local land = Visuals.Homes.has(race) and HomeWorlds.get(race) or HomeWorlds.Classic
	if b.stands ~= standsNow(player, race, land) then
		if rebuildWithVisitors(player) then
			Heroes.notify(player, "Прогресс загрузился, замок обновлён.")
		end
		broadcast()
	else
		buildResidents(b, residentsOf(player, race))
		Quest.begin(player, b)
		Quest.refresh(b)
		Architect.refresh(b)
		openPlots(b)
		broadcast()
	end
end)

------------------------------------------------------------------
-- Присмотр: кто ушёл с базы сам, какие базы пора убрать
------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(1)
		local changed = false
		for player, ownerId in pairs(where) do
			local b = bases[ownerId]
			local root = player.Character and player.Character.PrimaryPart
			local gone = player.Parent ~= Players or not b
			if not gone and player:GetAttribute("MatchSide") then
				gone = true -- игрока забрал матч из очереди: его уже перенесли на крышу
			end
			if not gone and root and not player:GetAttribute("Teleporting") then
				local d = root.Position - b.origin.Position
				gone = Vector3.new(d.X, 0, d.Z).Magnitude > b.land.radius
				if not gone and d.Y < (b.land.fall or -40) then
					putInside(player, b) -- упал в ущелье или в воду под городом: обратно ко входу на базу
				end
			end
			if gone then
				markOut(player)
				changed = true
			end
		end
		local now = os.clock()
		Rules.pruneInvites(invites, now)
		for owner, list in pairs(knocks) do
			for guest, untilT in pairs(list) do
				if untilT <= now then
					list[guest] = nil
				end
			end
			if next(list) == nil then
				knocks[owner] = nil
			end
		end
		for ownerId, b in pairs(bases) do
			if b.owner.Parent ~= Players or (b.emptySince and now - b.emptySince > EMPTY_KEEP) then
				destroyBase(ownerId)
				changed = true
			end
		end
		if changed then
			broadcast()
		end
	end
end)

-- Начался матч с этим игроком (из очереди, с экрана режимов): метка базы снимается сразу, а не через секунду
-- присмотра, чтобы интерфейс боя не остался спрятанным. Переносит игрока сервер боя.
local function watchMatch(player)
	player:GetAttributeChangedSignal("MatchSide"):Connect(function()
		if player:GetAttribute("MatchSide") then
			player:SetAttribute("HomeBaseReturn", nil)
			if where[player] then
				markOut(player)
				broadcast()
			elseif player:GetAttribute("InHomeBase") then
				player:SetAttribute("InHomeBase", nil) -- метка без базы: на всякий случай
			end
		end
	end)
end
Players.PlayerAdded:Connect(watchMatch)
for _, p in ipairs(Players:GetPlayers()) do
	watchMatch(p)
end

Players.PlayerRemoving:Connect(function(player)
	local wasAt = where[player]
	where[player] = nil
	noteEmpty(wasAt) -- гость вышел из игры, стоя в чужом замке
	lastRequest[player] = nil
	lastHello[player] = nil
	lastRebuild[player] = nil
	building[player] = nil
	entering[player] = nil
	popupLog[player] = nil
	invites[player] = nil
	knocks[player] = nil
	for _, list in pairs(invites) do
		list[player.UserId] = nil
	end
	for _, list in pairs(knocks) do
		list[player] = nil
	end
	for _, list in pairs(popupLog) do
		list[player] = nil
	end
	local b = bases[player.UserId]
	if b then
		-- гости уходящего хозяина возвращаются в лобби до того, как замок исчезнет
		local leaving = {}
		for p, id in pairs(table.clone(where)) do
			if id == player.UserId then
				HomeBase.leave(p)
				table.insert(leaving, p)
			end
		end
		destroyBase(player.UserId, leaving)
	end
	broadcast()
end)

-- Профиль загрузился позже, чем клиент спросил состояние: шлём ещё раз
Profiles.onLoaded(function(player)
	sendState(player)
end)

-- Базу купили в лавке: окно «Мой замок» узнаёт об этом сразу, а не после захода в замок
local ownedSeen = setmetatable({}, { __mode = "k" }) -- игрок -> сколько баз было открыто
Profiles.onChanged(function(player, data)
	local n = 0
	for _ in pairs(data.base.owned) do
		n += 1
	end
	if ownedSeen[player] ~= n then
		ownedSeen[player] = n
		sendState(player)
	end
end)

return HomeBase
