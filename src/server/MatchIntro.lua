-- ModuleScript "MatchIntro" -> ServerScriptService.Server
-- Заставка в начале матча, серверная часть: кому какую показать, актёры для сцен и ожидание.
-- Картинку, камеру и кнопку «Пропустить» рисует клиент (MatchIntro.client.lua), сцены — Shared.MatchIntroRules.
--
-- Полная (MatchIntro.story) идёт до постройки матча: BattleServer ставит на карту замки Королевства и Детей Полуночи,
-- здесь к ним добавляются Цитадели и действующие лица (папка workspace.MatchIntroCast), после неё карта строится
-- уже под расы матча. Короткая (MatchIntro.play) идёт у алтарей, на карте матча.
--
-- Атрибуты: workspace.MatchIntro ("расаСиних|расаКрасных") стоит, пока хоть кто-то смотрит: бить и колдовать в это время нельзя, как и в
-- фазе выбора класса. Player.MatchIntro = "full" / "short" — у того, кто смотрит. Досмотрел или пропустил —
-- клиент шлёт BattleRemotes.Intro, и метка снимается. Матч ждёт последнего, но не дольше Rules.deadline.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("MatchIntroRules"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))
local Visuals = require(script.Parent:WaitForChild("Visuals"))
local HDModels = require(script.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))

local MatchIntro = {}
MatchIntro.RACES = Rules.STORY

local STREAM_WAIT = 5

local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local IntroEvent = Instance.new("RemoteEvent") -- клиент -> сервер: заставка кончилась или пропущена
IntroEvent.Name = "Intro"
IntroEvent.Parent = remotes

local watching = {} -- [Player] = "full" | "short"

-- seen: досмотрел или пропустил сам. Показ, оборванный по сроку, просмотром не считается: покажем в другой раз.
local function stopWatching(player, seen)
	local kind = watching[player]
	if not kind then
		return
	end
	watching[player] = nil
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("MatchIntro", nil)
	pcall(function()
		player.ReplicationFocus = nil -- карта снова подгружается вокруг героя
	end)
	if kind == "full" and seen then
		Profiles.update(player, function(data)
			data.introSeen = true
		end)
	end
end

IntroEvent.OnServerEvent:Connect(function(player)
	stopWatching(player, true)
end) -- не смотрит — в таблице его нет, лишние нажатия ничего не делают

local function persistent(model)
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- клиент уводит их далеко от места на сервере
	end)
end

-- Бойцы для сцен: такие же, как выйдут в бой, но без номера, поэтому двигает их только клиент, а в бою их нет.
-- races — чьи бойцы у сторон (в полной), nil — расы матча.
local function buildCast(build, lists, races)
	local cast = {}
	for side = 1, 2 do
		local f = side == 1 and 1 or -1
		for i, class in ipairs(lists[side]) do
			local size = Config.Classes[class].size
			local _, model = build({ class = class, rank = 1, side = side, lane = 2, size = { size[1], size[2], size[3] },
				race = races and races[side], x = -f * (30 + i * 4), z = (i % 2 == 0) and 2.4 or -2.4, fx = f, fz = 0 })
			if model then
				table.insert(cast, model)
				model:SetAttribute("IntroCast", i)
				persistent(model)
			end
		end
	end
	return cast
end

-- Действующие лица и вещи полной заставки: клиент ставит их по сценам, на сервере они ждут под картой
local function buildRoles(folder)
	for i, r in ipairs(Rules.Roles) do
		local at = CFrame.new(i * 12, -200, 0)
		local model = HDModels.actor(r.model, at, r, r.fwd)
		if not model and r.unit then
			-- модель не загрузилась: вместо неё боец из деталей, клиент двигает его целиком
			local class = r.unit[2]
			local size = Config.Classes[class].size
			local root
			root, model = Visuals.buildUnit({ class = class, rank = 3, side = r.unit[1], lane = 2, race = Rules.STORY[r.unit[1]],
				size = { size[1], size[2], size[3] } }, at * CFrame.new(0, size[2] / 2, 0), folder)
			root.PivotOffset = CFrame.new(0, -size[2] / 2, 0)
		end
		if model and r.grip then
			model.WorldPivot *= CFrame.new(0, (r.grip == "mid" and 0.5 or r.grip) * r.height, 0) -- вещь держат за рукоять
		end
		if model then
			model.Name = r.role
			model:SetAttribute("Role", r.role)
			persistent(model)
			model.Parent = folder
		end
	end
end

-- Цитадели обоих королей. На крыше у синего стоит стол с картой из заставки: свой шатёр и мелочи там убраны.
local function buildCitadels(folder)
	for side = 1, 2 do
		local x = (side == 1 and -1 or 1) * Config.Map.CitadelX
		local _, model = Visuals.buildBuilding({ btype = "Citadel", side = side, x = x, z = 0, size = Config.Buildings.Citadel.size }, folder)
		model.Name = "Citadel" .. side
		persistent(model)
		for _, d in ipairs(side == 1 and model:GetDescendants() or {}) do
			if d:IsA("BasePart") and d.Position.Y > Rules.DECK + 0.4 and math.abs(d.Position.X - x) < 10.5 and math.abs(d.Position.Z) < 10.5 then
				d:Destroy()
			end
		end
	end
end

-- Места, куда смотрит камера, далеко от героя: просим Roblox прислать их заранее
local function streamAhead(player, kind, side)
	for _, s in ipairs(Rules.scenes(kind)) do
		local at = s.at[2]
		task.spawn(function()
			pcall(function()
				player:RequestStreamAroundAsync(Vector3.new(at[1] * Rules.mirror(s, side), at[2], at[3]), STREAM_WAIT)
			end)
		end)
	end
end

local function kindFor(players)
	local seen = {}
	for _, p in ipairs(players) do
		local data = Profiles.get(p)
		table.insert(seen, data == nil or data.introSeen == true) -- профиль не загрузился: метку не поставить, показываем короткую
	end
	return Rules.kind(seen)
end

-- Есть ли кому показать полную: все люди матча новички
function MatchIntro.wantsStory(players)
	return #players > 0 and kindFor(players) == "full"
end

-- Ждёт, пока все досмотрят или пропустят. tick(секунда показа) — каждый шаг ожидания.
local function show(players, kind, sideOf, races, aborted, tick)
	table.clear(watching)
	workspace:SetAttribute("MatchIntro", races[1] .. "|" .. races[2]) -- клиенту: чьи замки он показывает
	for _, p in ipairs(players) do
		watching[p] = kind
		streamAhead(p, kind, sideOf(p))
		p:SetAttribute("MatchIntro", kind)
	end
	local from = os.clock()
	while os.clock() < from + Rules.deadline(kind) and not aborted() do
		for p in pairs(table.clone(watching)) do
			if p.Parent ~= Players or sideOf(p) == nil then
				watching[p] = nil -- вышел из матча: остальных не держит
				p:SetAttribute("MatchIntro", nil)
				pcall(function()
					p.ReplicationFocus = nil
				end)
			end
		end
		if next(watching) == nil then
			break
		end
		if tick then
			tick(os.clock() - from)
		end
		task.wait(0.1)
	end
	for p in pairs(table.clone(watching)) do
		stopWatching(p)
	end
	workspace:SetAttribute("MatchIntro", nil)
end

-- Полная заставка. На карте уже стоят замки Rules.STORY, arena — папка с их воротами: туда же встают бойцы.
function MatchIntro.story(players, sideOf, arena, aborted)
	local folder = Instance.new("Folder")
	folder.Name = "MatchIntroCast"
	local cast = {}
	local ok, err = pcall(function()
		buildCitadels(folder)
		buildRoles(folder)
		cast = buildCast(function(e)
			return Visuals.buildUnit(e, CFrame.new(e.x, -200, e.z), arena)
		end, Rules.StoryCast, Rules.STORY)
	end)
	if not ok then
		warn("Заставка: действующие лица не построились: " .. tostring(err)) -- сцены пройдут без них
	end
	for _, m in ipairs(arena:GetChildren()) do
		if m.Name == "Gate" then
			m:SetAttribute("Broken", true) -- ворота в заставке двигают сцены, а не GateDoors
		end
	end
	folder.Parent = workspace
	-- Карта вокруг камеры приезжает на клиент: центр подгрузки едет по сценам с опережением
	local focus = Instance.new("Part")
	focus.Name, focus.Anchored, focus.Transparency = "Focus", true, 1
	focus.CanCollide, focus.CanQuery, focus.CanTouch = false, false, false
	focus.Size = Vector3.new(1, 1, 1)
	focus.Position = Vector3.new(Rules.TABLE[1], Rules.DECK, 0)
	focus.Parent = folder
	folder:SetAttribute("Count", #folder:GetChildren()) -- клиент ждёт, пока доедут все
	for _, p in ipairs(players) do
		pcall(function()
			p.ReplicationFocus = focus
		end)
	end
	ok, err = pcall(show, players, "full", sideOf, Rules.STORY, aborted, function(t)
		local scene = Rules.at("full", t + 1.5)
		if scene then
			focus.Position = Vector3.new(scene.at[1][1], 20, scene.at[1][3])
		end
	end)
	for _, model in ipairs(cast) do
		model:Destroy()
	end
	folder:Destroy()
	if not ok then
		error(err, 0)
	end
end

-- Короткая заставка игрокам players: ждёт её конца. sideOf(player) — его сторона (nil — вышел из матча),
-- races — расы сторон, build(e) — строит бойца, aborted() — матч сорвался.
function MatchIntro.play(players, sideOf, races, build, aborted)
	if #players == 0 then
		return
	end
	local ok, cast = pcall(buildCast, build, { Rules.Cast, Rules.Cast })
	if not ok then
		warn("Заставка: актёры не построились: " .. tostring(cast)) -- сцены пройдут без них
		cast = {}
	end
	local fine, err = pcall(show, players, "short", sideOf, races, aborted)
	for _, model in ipairs(cast) do
		model:Destroy()
	end
	if not fine then
		error(err, 0)
	end
end

-- Матч кончился или упал: меток не остаётся ни у кого
function MatchIntro.clear()
	for p in pairs(watching) do
		p:SetAttribute("MatchIntro", nil)
		pcall(function()
			p.ReplicationFocus = nil
		end)
	end
	table.clear(watching)
	local left = workspace:FindFirstChild("MatchIntroCast")
	if left then
		left:Destroy()
	end
	workspace:SetAttribute("MatchIntro", nil)
end

return MatchIntro
