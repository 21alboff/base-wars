-- LocalScript "ArenaHub" -> StarterPlayerScripts.Client
-- Подземелье Арены глазами этого игрока: доски у арок (что открыто, лучшее время, хватает ли оружия), цвет платформ,
-- живой огр за прилавком и свет: факелы внизу, закат наверху. Строит всё сервер (Server.Trials.Hypogeum).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Map = require(Shared:WaitForChild("ArenaMap"))
local Rules = require(Shared:WaitForChild("TrialRules"))
local Bosses = require(Shared:WaitForChild("TrialBosses"))
local LightDirector = require(script.Parent:WaitForChild("LightDirector"))

local player = Players.LocalPlayer
local StateEvent = ReplicatedStorage:WaitForChild("TrialRemotes"):WaitForChild("State")

local rgb = Color3.fromRGB
local LOCKED, OK, HARD, DEADLY = rgb(150, 142, 130), rgb(170, 240, 150), rgb(255, 220, 110), rgb(255, 120, 100)
local GLOW, DARK, MINE = rgb(228, 178, 84), rgb(70, 58, 48), rgb(120, 230, 120)

local state = nil

local function hub()
	local all = workspace:FindFirstChild("TrialCorridors")
	return all and all:FindFirstChild("Hypogeum")
end

local function dressCell(cell)
	local hall = cell:GetAttribute("Hall")
	local board, glow = cell:FindFirstChild("Board"), cell:FindFirstChild("PadGlow")
	local label = board and board:FindFirstChild("Text", true)
	if not state or not hall then
		return
	end
	local open = hall <= (state.reached or 1)
	if label then
		local def = Rules.Levels[hall]
		local best = state.best and state.best[hall]
		local lines = string.format("Оружие уровня %d · %d с", hall, def.time)
		if not open then
			lines ..= "\nЗакрыто: победите в арке " .. Map.roman(hall - 1)
		elseif best then
			lines ..= string.format("\nЛучшее время %d:%02d", math.floor(best / 60), math.floor(best % 60))
		else
			lines ..= "\nСтаньте на платформу"
		end
		label.Text = lines
		local diff = Rules.difficulty({ weapon = state.weapon or 1, reached = state.reached or 1 }, hall)
		label.TextColor3 = not open and LOCKED or diff == "ok" and OK or diff == "hard" and HARD or DEADLY
	end
	if glow then
		local mine = state.pad and state.pad.hall == hall and not state.pad.refused
		glow.Color = mine and MINE or open and GLOW or DARK
		glow.Material = (mine or open) and Enum.Material.Neon or Enum.Material.Metal
	end
end

local function dress()
	local h = hub()
	for _, cell in ipairs(h and h:GetChildren() or {}) do
		if cell.Name == "Cell" then
			dressCell(cell)
		end
	end
end

-- Дальние комнаты подгружаются по мере подхода: пишем их, когда приехали
task.spawn(function()
	local all = workspace:WaitForChild("TrialCorridors", 120)
	if all then
		all.DescendantAdded:Connect(function(d)
			if d.Name == "Board" or d.Name == "PadGlow" or d.Name == "Sign" then
				task.defer(function()
					local cell = d:FindFirstAncestor("Cell")
					if cell then
						dressCell(cell)
					end
				end)
			end
		end)
	end
end)

StateEvent.OnClientEvent:Connect(function(s)
	if typeof(s) ~= "table" then
		return
	end
	state = s
	-- дома свет ведёт HomeWorld: возвращаем лобби, только если сами его меняли
	if s.inside then
		LightDirector.use(s.arena and "Arena" or "Hypogeum")
	elseif LightDirector.current() == "Arena" or LightDirector.current() == "Hypogeum" then
		LightDirector.use(nil)
	end
	if s.inside then
		dress()
	end
end)

------------------------------------------------------------------
-- Огр за прилавком: дышит, переминается, поворачивает голову к покупателю
------------------------------------------------------------------
local ogre = nil -- { model, hd, bones, frame, rig }
RunService.Heartbeat:Connect(function()
	if not state or not state.inside or state.arena then
		return
	end
	local h = hub()
	local model = h and h:FindFirstChild("OgreSeller")
	local hd = model and model:FindFirstChild("HD")
	local cam = workspace.CurrentCamera
	local frame = model and model:GetAttribute("BodyFrame")
	if not hd or not frame or not cam or (cam.CFrame.Position - frame.Position).Magnitude > 90 then
		return
	end
	if not ogre or ogre.hd ~= hd then
		local bones = Bosses.bones(hd, model:GetAttribute("Look"), frame)
		if not bones then
			return -- кости ещё едут
		end
		ogre = { hd = hd, bones = bones, turn = 0, rig = { look = model:GetAttribute("Look"), scale = model:GetAttribute("Scale") or 1, height = model:GetAttribute("RootHeight") } }
	end
	local t = os.clock()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local goal = 0
	if root then
		local rel = frame:PointToObjectSpace(root.Position)
		if rel.Z < -2 and rel.Magnitude < 40 then
			goal = math.clamp(math.atan2(-rel.X, -rel.Z), -0.8, 0.8)
		end
	end
	ogre.turn += (goal - ogre.turn) * 0.08
	local moves = Bosses.pose(ogre.rig, 1)
	local breath = math.sin(t * 1.7)
	moves.Head = CFrame.Angles(math.rad(2 * breath), ogre.turn, 0) * moves.Head
	moves.ArmL = CFrame.Angles(math.rad(10 + 3 * breath), 0, math.rad(-4 - 2 * breath)) * moves.ArmL
	moves.ArmR = CFrame.Angles(math.rad(6 + 3 * breath), 0, math.rad(4 + 2 * breath)) * moves.ArmR
	Bosses.bend(ogre.bones, moves)
end)
