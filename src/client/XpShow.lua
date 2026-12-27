-- ModuleScript "XpShow" -> StarterPlayerScripts.Client
-- Опыт своего героя, каким его видит игрок: отстаёт от настоящего, пока летят шарики и идёт праздник уровня.
-- SkillsUI рисует по нему полоску и придерживает окно выбора усиления, LevelUpFX рисует шарики и взрыв.
-- Если LevelUpFX выключить, опыт появится в полоске сам через LevelUpRules.LATE секунд.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local LevelUpRules = require(Shared:WaitForChild("LevelUpRules"))
local HeroLevels = require(Shared:WaitForChild("HeroLevels"))
local Levels = HeroLevels.new(Config)
local Rules = LevelUpRules.new(Config, HeroLevels)
local player = Players.LocalPlayer

local XpShow = { frame = nil, tip = nil } -- frame — круг уровня, tip(доля) — точка дуги от его середины (ставит SkillsUI): туда летят шарики

local function realXp()
	return player:GetAttribute("XP") or 0
end

local target = realXp() -- настоящий опыт
local state = Rules.start(target)
local lateAt = nil -- когда перестать ждать шарики
local holdUntil = 0 -- до какого времени на экране надпись о новом уровне
local wasBusy = false

local listeners = { bar = {}, gain = {}, charge = {}, burst = {}, free = {}, reset = {} }
-- bar() — полоска изменилась; gain(опыт) — опыт получен; charge() — полоска полна; burst(старый, новый) — взрыв;
-- free() — праздник кончился; reset() — опыт сброшен (новый матч), всё нарисованное убрать
function XpShow.on(name, fn)
	table.insert(listeners[name], fn)
end
local function fire(name, ...)
	for _, fn in ipairs(listeners[name]) do
		task.spawn(fn, ...)
	end
end

function XpShow.bar()
	return Rules.bar(state)
end

-- Уровень на полоске; вне праздника — настоящий
function XpShow.level()
	return XpShow.busy() and state.level or player:GetAttribute("HeroLevel") or 1
end

-- Идёт ли праздник нового уровня (или шарики, которые к нему приведут)
function XpShow.busy()
	return state.phase ~= "idle" or os.clock() < holdUntil or Levels.levelFor(target) > state.level
end

-- Шарик долетел и принёс amount опыта
function XpShow.deliver(amount)
	state.arrived = math.min(target, state.arrived + amount)
end

local function reset()
	target = realXp()
	state = Rules.start(target)
	lateAt, holdUntil = nil, 0
	fire("reset")
	fire("bar")
end

player:GetAttributeChangedSignal("XP"):Connect(function()
	local xp = realXp()
	local gained = xp - target
	if gained < 0 or player:GetAttribute("MatchSide") == nil then
		reset()
	elseif gained > 0 then
		target = xp
		lateAt = os.clock() + LevelUpRules.LATE
		fire("gain", gained)
	end
end)
player:GetAttributeChangedSignal("MatchSide"):Connect(reset)

RunService.Heartbeat:Connect(function(dt)
	if lateAt and os.clock() >= lateAt then
		state.arrived, lateAt = target, nil
	end
	if not Rules.idle(state) then
		local what, old, new = Rules.step(state, math.min(dt, 0.2))
		if what == "burst" then
			holdUntil = os.clock() + Rules.hold(old, new)
		end
		if what then
			fire(what, old, new)
		end
		fire("bar")
	end
	local busy = XpShow.busy()
	if wasBusy and not busy then
		fire("bar")
		fire("free")
	end
	wasBusy = busy
end)

return XpShow
