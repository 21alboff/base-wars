"""Алтарь, казна и гоблин стоят на земле, даже если в их точке кто-то есть: python3 tests/altarground.py

Берёт настоящий src/server/Ground.lua и карту, где над мостовой замка стоят герой-бот, боец, существо и старый алтарь.
Нужен luau (в PATH или LUAU=...).
"""
import os, re, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
read = lambda p: open(os.path.join(ROOT, p), encoding="utf8").read()

STUBS = """
local Vector3 = { new = function(x, y, z) return { X = x, Y = y, Z = z } end }
local Enum = { RaycastFilterType = { Include = "Include", Exclude = "Exclude" } }
local RaycastParams = { new = function() return { FilterType = "Exclude", FilterDescendantsInstances = {} } end }
local things = {} -- что лежит в workspace: { root = папка, y = верх }
local folders = { Terrain = { Name = "Terrain" } }
local function add(name, y)
	folders[name] = folders[name] or { Name = name }
	table.insert(things, { root = folders[name], y = y })
end
local workspace = { Terrain = folders.Terrain }
function workspace:FindFirstChild(name) return folders[name] end
function workspace:Raycast(from, dir, params)
	local best
	for _, t in ipairs(things) do
		local listed = table.find(params.FilterDescendantsInstances, t.root) ~= nil
		if listed == (params.FilterType == "Include") and t.y <= from.Y and t.y >= from.Y + dir.Y and (not best or t.y > best) then best = t.y end
	end
	return best and { Position = Vector3.new(from.X, best, from.Z) } or nil
end
local node = {}
function node:WaitForChild(n) return n == "Shared" and node or n end
local game = { GetService = function() return node end }
local function require(n) return n == "MapGeo" and { new = function() return { walkHeight = function() return 10 end } end } or {} end
"""
CHECKS = """
assert(Ground.floor(222, 0) == 10, "карты ещё нет: расчётная высота")
add("Terrain", 11)
assert(Ground.floor(222, 0) == 11, "рельеф")
add("World", 12)
for name, y in pairs({ BotHero2 = 16.1, Arena = 15, Creeps = 18, HeroAltars = 17, Player = 17 }) do add(name, y) end
assert(Ground.floor(222, 0) == 12, "земля под алтарём: " .. Ground.floor(222, 0) .. " вместо 12")
print("алтарь стоит на земле: проверено")
"""
# все места в Heroes, где ставят на землю, берут высоту отсюда
heroes = read("src/server/Heroes/init.lua")
assert re.search(r'local groundY = require\(script\.Parent:WaitForChild\("Ground"\)\)\.floor', heroes), "Heroes считает землю сам"
with tempfile.TemporaryDirectory() as d:
    path = os.path.join(d, "t.luau")
    open(path, "w", encoding="utf8").write(STUBS + "local Ground = (function()\n" + read("src/server/Ground.lua") + "\nend)()\n" + CHECKS)
    sys.exit(subprocess.run([os.environ.get("LUAU", "luau"), path]).returncode)
