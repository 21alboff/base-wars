-- ModuleScript "BossMaze" -> StarterPlayerScripts.Client
-- Выход минотавра: перед воротами из песка встают стены лабиринта, он проламывает переднюю и выходит к герою.
-- Только картинка на время показа: стены есть лишь у игрока, без столкновений, и к концу сценки уходят в песок.
--   m = Maze.new(stage, parent, walk)   stage — место босса на песке (лицом по −Z, ворота в +Z), walk — сколько секунд он идёт
--   Maze.step(m, t)                     t — секунды от начала выхода, до него — меньше нуля
--   m.breakAt                           когда рога бьют в стену

local Bosses = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("TrialBosses"))

local Maze = {}
local rgb = Color3.fromRGB

Maze.WALL = 20 -- передняя стена: столько стадов до места босса
Maze.RISE = { -1.15, -0.1 } -- стены встают, пока под воротами гудит
Maze.SINK = { 3.3, 4.5 } -- и уходят, пока он нюхает песок
local ROW, LONG, THICK = 2.5, 5, 2.4
local HOLE = 7.6 -- вылетают камни, чья середина ближе к оси
local REACH = 5.6 -- рога впереди середины тела на бегу
local G = 70
local STONE, CAP = { rgb(150, 136, 112), rgb(136, 122, 100), rgb(162, 148, 122) }, rgb(176, 122, 62)

local function hash(i, k)
	local x = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
	return x - math.floor(x)
end

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Камни: { at — середина на месте босса, size, turn, fly — вылетает, late — задержка подъёма стены, cap — бронзовый верх }
function Maze.blocks()
	local list = {}
	-- стена от a до b на полу, rows рядов, кладка вразбежку
	local function wall(ax, az, bx, bz, rows, late, front)
		local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
		local dx, dz = (bx - ax) / len, (bz - az) / len
		local turn = math.atan2(-dz, dx)
		for row = 1, rows do
			local x = row % 2 == 0 and -LONG / 2 or 0
			while x < len - 0.05 do
				local a, b = math.max(0, x), math.min(len, x + LONG)
				local mid = (a + b) / 2
				local p = Vector3.new(ax + dx * mid, (row - 0.5) * ROW, az + dz * mid)
				table.insert(list, { at = p, size = Vector3.new(b - a - 0.14, ROW - 0.12, THICK), turn = turn, late = late,
					fly = front and math.abs(p.X) < HOLE, cap = row == rows })
				x += LONG
			end
		end
	end
	local z = Maze.WALL
	wall(-15, z, 15, z, 6, 0, true)
	wall(-15, z + 1.4, -15, z + 13, 5, 0.12)
	wall(15, z + 1.4, 15, z + 13, 5, 0.12)
	wall(-25, z - 7, -11, z - 7, 3, 0.22) -- низкие повороты перед стеной
	wall(11, z - 7, 25, z - 7, 3, 0.22)
	wall(-25, z - 8.4, -25, z - 16, 2, 0.3)
	wall(25, z - 8.4, 25, z - 16, 2, 0.3)
	return list
end

function Maze.breakAt(walk)
	local rig = { look = "minotaur", height = 8 }
	for i = 0, 200 do
		if Bosses.walk(rig, i / 200) <= Maze.WALL + THICK / 2 + REACH then
			return i / 200 * walk
		end
	end
	return walk
end

-- Где камень номер i на секунде t, от места босса. nil — под песком
function Maze.at(b, i, t, breakAt)
	local up = smooth((t - Maze.RISE[1] - b.late) / (Maze.RISE[2] - Maze.RISE[1] - 0.3))
	local down = smooth((t - Maze.SINK[1] - 0.3 * hash(i, 9)) / (Maze.SINK[2] - Maze.SINK[1] - 0.3))
	if up <= 0 or down >= 1 then
		return nil
	end
	local p = b.at + Vector3.new(0, (up - 1) * 15.5, 0)
	local rot = CFrame.Angles(0, b.turn, 0)
	local since = b.fly and t - breakAt - 0.012 * math.abs(b.at.X) - 0.02 * math.abs(b.at.Y - 9) / ROW or 0
	if since > 0 then
		local side = b.at.X + (hash(i, 1) - 0.5) >= 0 and 1 or -1
		local v = Vector3.new(side * (9 + 9 * hash(i, 2)) + b.at.X * 0.9, 5 + 11 * hash(i, 3), -(8 + 11 * hash(i, 4)))
		local rest = b.size.Y / 2
		local land = (v.Y + math.sqrt(v.Y * v.Y + 2 * G * math.max(0, b.at.Y - rest))) / G
		local s = math.min(since, land)
		local slide = 0.22 * (1 - math.exp(-5 * math.max(0, since - land))) -- проехал по песку
		p = b.at + Vector3.new(v.X * (s + slide), v.Y * s - G * s * s / 2, v.Z * (s + slide))
		-- в воздухе кувыркается, ложится плашмя
		local flat = math.floor(1 + 2 * hash(i, 5)) * math.pi * s / land
		rot = CFrame.Angles(-flat, b.turn + side * (0.4 + 1.6 * hash(i, 6)) * s / land, 0)
	end
	return CFrame.new(p - Vector3.new(0, down * (b.at.Y > 0 and p.Y + 2.2 or 0), 0)) * rot
end

function Maze.new(stage, parent, walk)
	local m = { stage = stage, breakAt = Maze.breakAt(walk), blocks = Maze.blocks(), parts = {} }
	m.model = Instance.new("Model")
	m.model.Name = "BossMaze"
	for i, b in ipairs(m.blocks) do
		local p = Instance.new("Part")
		p.Name = "Stone"
		p.Size = b.size
		p.Color = b.cap and CAP or STONE[1 + math.floor(hash(i, 7) * 3)]
		p.Material = b.cap and Enum.Material.Metal or Enum.Material.Slate
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
		p.CFrame = CFrame.new(0, -500, 0)
		p.Parent = m.model
		m.parts[i] = p
	end
	m.model.Parent = parent
	return m
end

function Maze.step(m, t)
	local cfs = {}
	for i, b in ipairs(m.blocks) do
		local cf = Maze.at(b, i, t, m.breakAt)
		cfs[i] = cf and m.stage * cf or CFrame.new(0, -500, 0)
	end
	workspace:BulkMoveTo(m.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

function Maze.destroy(m)
	m.model:Destroy()
end

return Maze
