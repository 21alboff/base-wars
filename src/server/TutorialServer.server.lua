-- Script "TutorialServer" -> ServerScriptService.Server
-- Помнит, прошёл ли игрок обучение. Само обучение показывает клиент (Client/TutorialUI).
-- Если в игре есть сохранение прогресса (модуль Server.Profiles), флаг хранится в профиле
-- (tutorial.done) и переживает перезаход. Без него флаг живёт до выхода с сервера.
-- Клиент видит флаг в атрибуте игрока TutorialDone: nil — ещё не известно, true / false — известно.
-- Ещё помнит, что игрок пролистал слайды первого входа (Client/IntroUI): профиль tutorial.step = 1, атрибут IntroSeen
-- с теми же nil / true / false.
-- Флаг ставится по слову клиента, поэтому за него нельзя ничего давать (печати, предметы, достижения).
-- Награда за обучение (120 печатей) начисляется на сервере по концу учебного матча против бота
-- (BattleServer -> Profiles.finishMatch -> Shared.MatchRewards), а не по этому флагу.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = Instance.new("Folder")
remotes.Name = "TutorialRemotes"
remotes.Parent = ReplicatedStorage
local TutorialEvent = Instance.new("RemoteEvent")
TutorialEvent.Name = "Tutorial" -- клиент -> сервер: "done" (прошёл или пропустил) / "reset" (пройти заново) / "intro" (пролистал слайды)
TutorialEvent.Parent = remotes

local Profiles = nil
local module = script.Parent:FindFirstChild("Profiles")
if module then
	local ok, result = pcall(require, module)
	if ok then
		Profiles = result
	else
		warn("Обучение: сохранение прогресса не подключилось, флаг обучения живёт до выхода: " .. tostring(result))
	end
end

local PROFILE_WAIT = 15 -- столько секунд ждём профиль, потом считаем игрока новичком

local function fromProfile(data)
	return type(data) == "table" and type(data.tutorial) == "table" and data.tutorial.done == true
end

-- Отметка, которую игрок прислал до загрузки профиля: [Player] = true / false.
-- Профиль, пришедший позже, её не затирает, а получает.
local pending = {}
local introPending = {} -- то же для слайдов первого входа: [Player] = true

local function writeProfile(player, done)
	return Profiles.update(player, function(data)
		if type(data.tutorial) ~= "table" then
			data.tutorial = { done = false, step = 0 }
		end
		data.tutorial.done = done
		return true
	end) == true
end

local function writeIntro(player)
	return Profiles.update(player, function(data)
		if type(data.tutorial) ~= "table" then
			data.tutorial = { done = false, step = 0 }
		end
		data.tutorial.step = math.max(1, tonumber(data.tutorial.step) or 0)
		return true
	end) == true
end

if Profiles then
	local function apply(player, data)
		local seen = type(data) == "table" and type(data.tutorial) == "table" and (tonumber(data.tutorial.step) or 0) >= 1
		if introPending[player] then
			if not Profiles.isBusy(player) then
				introPending[player] = nil
			end
			writeIntro(player)
		elseif seen or not Profiles.isBusy(player) then
			-- временная копия ничего не знает о прошлых входах: ждём настоящий профиль, а не показываем слайды снова
			player:SetAttribute("IntroSeen", seen)
		end
		local wanted = pending[player]
		if wanted ~= nil then
			if not Profiles.isBusy(player) then
				pending[player] = nil -- временной копии мало: ждём настоящий профиль
			end
			writeProfile(player, wanted)
			player:SetAttribute("TutorialDone", wanted)
		else
			player:SetAttribute("TutorialDone", fromProfile(data))
		end
	end
	Profiles.onLoaded(apply)
	Profiles.onReloaded(apply) -- профиль был занят другим сервером и догрузился (отчёт dot 138)
end

local function onPlayer(player)
	if not Profiles then
		player:SetAttribute("TutorialDone", false)
		player:SetAttribute("IntroSeen", false)
		return
	end
	task.delay(PROFILE_WAIT, function()
		if player.Parent == Players and player:GetAttribute("TutorialDone") == nil then
			player:SetAttribute("TutorialDone", false) -- профиль не загрузился: обучение предложим, вреда нет
		end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end

local lastAt = {}
TutorialEvent.OnServerEvent:Connect(function(player, action)
	if action == "intro" then
		if player:GetAttribute("IntroSeen") == false then
			player:SetAttribute("IntroSeen", true)
			if Profiles and (not writeIntro(player) or Profiles.isBusy(player)) then
				introPending[player] = true
			end
		end
		return
	end
	local now = os.clock()
	if now - (lastAt[player] or 0) < 1 then
		return
	end
	lastAt[player] = now
	if action ~= "done" and action ~= "reset" then
		return
	end
	local done = action == "done"
	player:SetAttribute("TutorialDone", done)
	if Profiles and (not writeProfile(player, done) or Profiles.isBusy(player)) then
		pending[player] = done -- профиль ещё грузится или занят другим сервером: запишем, когда придёт
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastAt[player] = nil
	pending[player] = nil
	introPending[player] = nil
end)
