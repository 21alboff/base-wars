--!nocheck
-- Сценарии для tests/ults.py: кого и сколько раз бьют ультимейты, когда кончаются и что бывает при гибели героя.
CLOCK = 0
os = { clock = function() return CLOCK end, time = function() return math.floor(CLOCK) end }
workspace.GetServerTimeNow = function() return 1000 + CLOCK end
task = { spawn = function(f, ...) f(...) end, defer = function(f, ...) f(...) end, delay = function() end, wait = function() return 0 end }
local V = Vector3.new

HERD = {} -- [модель] = { root, hum, hp }
local BEAT = {}
MODULES = {
	Creeps = function()
		return {
			get = function(m) return HERD[m] end,
			inRadius = function(pos, r)
				local list = {}
				for m, c in pairs(HERD) do
					local d = c.root.Position - pos
					if V(d.X, 0, d.Z).Magnitude <= r then
						table.insert(list, m)
					end
				end
				return list
			end,
			damage = function(m, amount)
				local c = HERD[m]
				c.taken += amount
				c.hits += 1
				return amount
			end,
			stun = function(m, seconds) HERD[m].stun = seconds end,
			inCamp = function() return false end,
		}
	end,
	Sight = function()
		return {
			clear = function(a, b) return not WALL or (a.X - WALL) * (b.X - WALL) > 0 end,
			reach = function(a, b, _, _, margin)
				if WALL and (a.X - WALL) * (b.X - WALL) <= 0 then
					return V(WALL - margin, b.Y, b.Z)
				end
				return b
			end,
			floorY = function() return 0 end,
		}
	end,
	TreeTrunks = function() return {} end,
}
local loaded = {}
local function item(name)
	return { __module = name, WaitForChild = function(_, n) return item(n) end }
end
function require(m)
	loaded[m.__module] = loaded[m.__module] or MODULES[m.__module]()
	return loaded[m.__module]
end
script = { Parent = setmetatable({ Creeps = item("Creeps") }, { __index = function() return item("Server") end }) }
PLAYERS = {}
local realGame = game
game = { GetService = function(_, name)
	if name == "Players" then
		return { GetPlayers = function() return PLAYERS end, PlayerRemoving = { Connect = function() end } }
	elseif name == "ReplicatedStorage" then
		return { WaitForChild = function() return item("Shared") end }
	elseif name == "RunService" then
		return { Heartbeat = { Connect = function(_, f) table.insert(BEAT, f) end } }
	elseif name == "Debris" then
		return { AddItem = function() end }
	elseif name == "TweenService" then
		return { Create = function() return { Play = function() end } end }
	end
	return realGame:GetService(name)
end }
TweenInfo = TweenInfo or { new = function() return {} end }
function STEP(seconds, each)
	for _ = 1, math.floor(seconds / 0.05 + 0.5) do
		CLOCK += 0.05
		for _, f in ipairs(BEAT) do
			f(0.05)
		end
		if each then
			each()
		end
	end
end
--@@SCENES@@
local Config = require({ __module = "Config" })
local Skills = require({ __module = "Skills" })
local fx = workspace:FindFirstChild("SkillFx")
local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local notes = {}
Skills.init({ swordHit = function() return 10 end, broadcastHit = function() end, heal = function() end, stopPush = function() end, notify = function(_, _, text) table.insert(notes, text) end, bolt = function() end })

local nextId = 0
local function hero(class)
	nextId += 1
	local p = Instance.new("Folder")
	local body, root, hum = Instance.new("Model"), Instance.new("Part"), Instance.new("Humanoid")
	root.Name, root.CFrame, root.Parent = "HumanoidRootPart", CFrame.lookAt(V(0, 3, 0), V(10, 3, 0)), body
	hum.Health, hum.MaxHealth, hum.Parent = 100, 100, body
	rawset(p, "Character", body)
	rawset(p, "UserId", nextId)
	p.Parent = workspace
	body.Parent = workspace
	p:SetAttribute("HeroClass", class)
	p:SetAttribute("HeroLevel", 6)
	p:SetAttribute("MatchSide", 1)
	PLAYERS = { p }
	return p, root, hum
end
local function creep(x, z)
	local m, root = Instance.new("Model"), Instance.new("Part")
	root.CFrame = CFrame.new(x, 3, z)
	m.Parent = workspace
	HERD[m] = { model = m, root = root, hum = { Health = 1e6, MaxHealth = 1e6 }, taken = 0, hits = 0 }
	return HERD[m]
end
local function clear()
	table.clear(HERD)
	WALL = nil
end
local function tags()
	local n = {}
	for _, o in ipairs(fx:GetChildren()) do
		local t = o:GetAttribute("Fx")
		if t then
			n[t] = (n[t] or 0) + 1
		end
	end
	return n
end
local function giant()
	return fx:FindFirstChild("BoneGiant")
end

-- Танец теней ---------------------------------------------------
local D, G = Config.HeroClasses.rogue.R.A, Config.HeroClasses.necro.R.A
local p, root = hero("rogue")
STEP(0.2)
check(p:GetAttribute("Skill_R") == "A", "на 6 уровне ультимейт не открылся сам")
Skills.use(p, "R")
check(p:GetAttribute("DanceUntil") == nil and p:GetAttribute("CD_R") == nil, "танец без врагов начался")
local a, b, c, far = creep(6, 0), creep(8, 4), creep(-9, 2), creep(40, 0)
Skills.use(p, "R")
check(p:GetAttribute("DanceUntil") ~= nil, "танец не начался")
check((p:GetAttribute("CD_R") or 0) > 85, "нет перезарядки 90 с: " .. tostring(p:GetAttribute("CD_R")))
STEP(0.5)
check(Skills.invulnerable(p), "в танце героя можно ранить")
check(Skills.beam(p, root, V(1, 0, 0)), "в танце герой бьёт руками")
local cd = p:GetAttribute("CD_Q")
Skills.use(p, "Q", V(5, 3, 0))
check(p:GetAttribute("CD_Q") == cd, "в танце сработала другая способность")
STEP(3)
local sum = a.hits + b.hits + c.hits
check(sum == D.strikes * D.targets + 3, "ударов " .. sum .. " вместо " .. D.strikes * D.targets + 3)
check(math.min(a.hits, b.hits, c.hits) >= 5, "удары не поровну: " .. a.hits .. " " .. b.hits .. " " .. c.hits)
check(math.abs(a.taken + b.taken + c.taken - (D.strikes * D.targets * D.hits + 3 * D.finish) * 10) < 1, "урон танца " .. a.taken + b.taken + c.taken)
check(far.hits == 0, "танец достал дальнего")
check(p:GetAttribute("DanceUntil") == nil and not Skills.invulnerable(p), "танец не кончился")
local t = tags()
check(t["rogue.R.A"] == 1 and t["rogue.R.A.burst"] == 3 and t["rogue.R.A.end"] == 1 and (t["rogue.R.A.hit"] or 0) + (t["rogue.R.A.cut"] or 0) == D.strikes * D.targets, "детали для показа танца")
-- один враг: бьют его, показ есть на каждый удар
clear()
fx:ClearAllChildren()
p = hero("rogue")
a = creep(5, 0)
STEP(0.2)
Skills.use(p, "R")
STEP(3)
check(a.hits == D.strikes + 1, "по одному врагу ударов " .. a.hits)
t = tags()
check((t["rogue.R.A.hit"] or 0) + (t["rogue.R.A.cut"] or 0) == D.strikes, "один враг: удары без показа")
-- сброс посреди танца
clear()
p = hero("rogue")
a = creep(5, 0)
STEP(0.2)
Skills.use(p, "R")
STEP(0.8)
local before = a.hits
Skills.reset(p)
STEP(2)
check(a.hits == before and p:GetAttribute("DanceUntil") == nil, "после сброса танец продолжается")

-- раненые, которые ушли далеко или за стену, в конце не взрываются
clear()
p, root = hero("rogue")
a, b, c = creep(6, 0), creep(5, 4), creep(-6, 0)
STEP(0.2)
Skills.use(p, "R")
STEP(1.2)
check(a.hits > 0 and b.hits > 0 and c.hits > 0, "танец ранил не всех троих")
a.root.CFrame, b.root.CFrame, WALL = CFrame.new(120, 3, 0), CFrame.new(8, 3, 0), 7
local wasA, wasB, wasC = a.hits, b.hits, c.hits
STEP(3)
check(a.hits == wasA and b.hits == wasB, "взрыв достал дальнего или за стеной: " .. a.hits - wasA .. " " .. b.hits - wasB)
check(c.hits > wasC, "ближнего взрыв не достал")

-- Костяной исполин ----------------------------------------------
clear()
fx:ClearAllChildren()
p, root = hero("necro")
STEP(0.2)
check(p:GetAttribute("Skill_R") == "A", "у Повелителя мёртвых ультимейт не открылся")
a, b = creep(24, 0), creep(25, 3)
Skills.use(p, "R")
check(giant() ~= nil and giant():GetAttribute("Act") == "Rise", "исполин не встаёт")
STEP(G.rise - 0.2)
check(a.hits == 0 and giant():GetAttribute("Act") == "Rise", "бьёт, пока не вылез")
local acts, longest, last = {}, 0, giant().CFrame.Position
STEP(G.duration - 1, function()
	local g = giant()
	if g then
		acts[g:GetAttribute("Act")] = true
		longest = math.max(longest, (g.CFrame.Position - last).Magnitude)
		last = g.CFrame.Position
	end
end)
check(acts.Walk and acts.Slam and acts.Sweep, "исполин не ходит или не бьёт")
check(longest <= G.speed * 0.11, "исполин прыгает на " .. longest)
check(a.hits >= 5 and b.hits >= 5, "исполин бил мало: " .. a.hits .. " " .. b.hits)
check(a.stun == G.slam.stun, "удар кулаками не оглушает")
check(math.abs(last.Y) < 0.01, "исполин не на земле")
STEP(1 + G.slam.time + G.rest + G.sink + 0.5)
check(giant() == nil, "исполин не ушёл")
-- хозяин погиб или перенёсся посреди замаха: удар не проходит
for _, how in ipairs({ "погиб", "перенёсся" }) do
	clear()
	fx:ClearAllChildren()
	local hum
	p, root, hum = hero("necro")
	a = creep(12, 0)
	STEP(0.2)
	Skills.use(p, "R")
	local tries = 0
	while giant():GetAttribute("Act") ~= "Slam" and tries < 200 do
		STEP(0.05)
		tries += 1
	end
	check(giant():GetAttribute("Act") == "Slam" and a.hits == 0, "исполин не замахнулся")
	if how == "погиб" then
		hum.Health = 0
	else
		root.CFrame = CFrame.new(900, 3, 0)
	end
	STEP(G.slam.at + 0.5)
	check(a.hits == 0, "хозяин " .. how .. ", а удар прошёл")
	STEP(G.sink + 0.5)
	check(giant() == nil, "хозяин " .. how .. ", а исполин остался")
end
-- Хватка мёртвых говорит клиенту, под кем рисовать руки: за стеной никого
clear()
fx:ClearAllChildren()
p = hero("necro")
p:SetAttribute("Skill_Q", "B")
a, b, WALL = creep(4, 1), creep(6.5, 0), 6
STEP(0.2)
Skills.use(p, "Q")
local spots
for _, o in ipairs(fx:GetChildren()) do
	spots = o:GetAttribute("FxSpots") or spots
end
check(spots == "4.0,3.0,1.0" and a.stun and not b.stun, "руки хватки не там: " .. tostring(spots))
-- стена: не проходит сквозь неё и сквозь неё не бьёт
clear()
p, root = hero("necro")
WALL = 16
a = creep(22, 0)
STEP(0.2)
Skills.use(p, "R")
STEP(10)
check(a.hits == 0 and giant().CFrame.Position.X < WALL, "исполин прошёл сквозь стену")
-- без врагов идёт за хозяином, а герой погиб — уходит
clear()
root.CFrame = CFrame.new(-30, 3, 0)
STEP(5)
check((giant().CFrame.Position - V(-30, 0, 0)).Magnitude < 12, "исполин отстал от хозяина")
Skills.reset(p)
check(giant() == nil, "после сброса исполин остался")

print(failed == 0 and "ультимейты: всё в порядке" or "ультимейты: ошибок " .. failed)
assert(failed == 0)
