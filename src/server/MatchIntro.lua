-- ModuleScript "MatchIntro" -> ServerScriptService.Server
-- Заставка в начале матча, серверная часть: кому какую показать, актёры для сцен и ожидание.
-- Картинку, камеру и кнопку «Пропустить» рисует клиент (MatchIntro.client.lua), сцены — Shared.MatchIntroRules.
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

local MatchIntro = {}

local STREAM_WAIT = 5

local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local IntroEvent = Instance.new("RemoteEvent") -- клиент -> сервер: заставка кончилась или пропущена
IntroEvent.Name = "Intro"
IntroEvent.Parent = remotes

local watching = {} -- [Player] = "full" | "short"

local function stopWatching(player)
	local kind = watching[player]
	if not kind then
		return
	end
	watching[player] = nil
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("MatchIntro", nil)
	if kind == "full" then
		Profiles.update(player, function(data)
			data.introSeen = true
		end)
	end
end

IntroEvent.OnServerEvent:Connect(stopWatching) -- не смотрит — в таблице его нет, лишние нажатия ничего не делают

-- Бойцы для сцен: такие же, как выйдут в бой, но без номера, поэтому двигает их только клиент, а в бою их нет
local function buildCast(build)
	local cast = {}
	for side = 1, 2 do
		local f = side == 1 and 1 or -1
		for i, class in ipairs(Rules.Cast) do
			local size = Config.Classes[class].size
			local _, model = build({ class = class, rank = 1, side = side, lane = 2, size = { size[1], size[2], size[3] },
				x = -f * (30 + i * 4), z = (i % 2 == 0) and 2.4 or -2.4, fx = f, fz = 0 })
			if model then
				table.insert(cast, model)
				model:SetAttribute("IntroCast", i)
				pcall(function()
					model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- клиент уводит их далеко от места на сервере
				end)
			end
		end
	end
	return cast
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

-- Показывает заставку игрокам players и ждёт её конца. sideOf(player) — его сторона (nil — вышел из матча),
-- races — расы сторон, build(e) — строит бойца, aborted() — матч сорвался.
function MatchIntro.play(players, sideOf, races, build, aborted)
	local seen = {}
	for _, p in ipairs(players) do
		local data = Profiles.get(p)
		table.insert(seen, data == nil or data.introSeen == true) -- профиль не загрузился: метку не поставить, показываем короткую
	end
	if #players == 0 then
		return
	end
	local kind = Rules.kind(seen)
	table.clear(watching)
	workspace:SetAttribute("MatchIntro", races[1] .. "|" .. races[2]) -- клиенту: чьи замки он показывает
	local ok, cast = pcall(buildCast, build)
	if not ok then
		warn("Заставка: актёры не построились: " .. tostring(cast)) -- сцены пройдут без них
		cast = {}
	end
	for _, p in ipairs(players) do
		watching[p] = kind
		streamAhead(p, kind, sideOf(p))
		p:SetAttribute("MatchIntro", kind)
	end
	local deadline = os.clock() + Rules.deadline(kind)
	while os.clock() < deadline and not aborted() do
		for p in pairs(table.clone(watching)) do
			if p.Parent ~= Players or sideOf(p) == nil then
				watching[p] = nil -- вышел из матча: остальных не держит
				p:SetAttribute("MatchIntro", nil)
			end
		end
		if next(watching) == nil then
			break
		end
		task.wait(0.1)
	end
	for p in pairs(table.clone(watching)) do
		stopWatching(p)
	end
	workspace:SetAttribute("MatchIntro", nil)
	for _, model in ipairs(cast) do
		model:Destroy()
	end
end

-- Матч кончился или упал: меток не остаётся ни у кого
function MatchIntro.clear()
	for p in pairs(watching) do
		p:SetAttribute("MatchIntro", nil)
	end
	table.clear(watching)
	workspace:SetAttribute("MatchIntro", nil)
end

return MatchIntro
