-- ModuleScript "CreepShow" -> StarterPlayerScripts.Client
-- Удары существ лагерей и Коридора (просьба ilias, третий ролик 22.12): рисует то, что идёт от самого зверя.
-- Волк и вожак рвут когтями, кабан бьёт клыками снизу вверх, тролль бьёт дубиной в землю, голем поднимает камни
-- и собирает валун. То, что приходится на зону на земле (кулаки, размах, разбег, рёв), рисует ZoneShow.
-- Зовёт CreepLife, когда видит у существа новый замах (WindupAt) или удар (StrikeAt). Урон считает сервер.

local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Zone = require(script.Parent:WaitForChild("ZoneShow"))

local Show = {}
local STONES, DUST, SLASH, BLADE = Zone.STONES, Zone.DUST, Zone.SLASH, Zone.BLADE
local BLOOD = Color3.fromRGB(226, 70, 52)

local function flat(cf)
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	return CFrame.lookAt(cf.Position, cf.Position + (look.Magnitude > 0.01 and look.Unit or -Vector3.zAxis))
end

-- Земля под точкой. floor — пол зала Коридора, у существ лагерей его нет
local function groundOf(c)
	return function(p)
		return c.floor and Vector3.new(p.X, c.floor, p.Z) or Fx.ground(p)
	end
end

-- Замах. c: kind (wolf, boar, golem, troll), cf() — рамка корня сейчас, s — масштаб, move, len — сколько длится, alive(), floor,
-- digs — доли замаха, когда кабан скребёт землю
function Show.windup(c)
	local cf = flat(c.cf())
	local ground = groundOf(c)
	local feet = ground(cf.Position)
	if c.move == "throw" then
		Fx.boulder({ r = c.kind == "golem" and 1.7 or 1.4, life = c.len, high = 9, colors = STONES, dust = DUST, alive = c.alive, from = function()
			return flat(c.cf()) * Vector3.new(1.6, 7.5, 0.6)
		end, to = function()
			local z = Zone.thrown
			return z and os.clock() - z.at < c.len + 1 and z.center + Vector3.new(0, 1, 0) or flat(c.cf()) * Vector3.new(0, -2, -14)
		end })
	elseif c.move == "slam" then
		Fx.lift({ at = function()
			return feet
		end, r = 4.6, h = 6, life = c.len, colors = STONES, alive = c.alive })
		Fx.puffs({ at = feet + Vector3.new(0, 0.6, 0), color = DUST, count = 5, size = 2.4, speed = 5 })
	elseif c.digs then -- кабан: из-под копыта летит земля на каждый гребок
		for i, at in ipairs(c.digs) do
			Fx.after(at * c.len, function()
				if not c.alive() then
					return
				end
				local now = flat(c.cf())
				local hoof = ground(now * Vector3.new((i % 2 == 1 and 0.74 or -0.74) * c.s, 0, -0.9 * c.s))
				Fx.puffs({ at = hoof + Vector3.new(0, 0.4, 0), color = DUST, count = 3, size = 1.2 * c.s, speed = 4 })
				Fx.chunks({ center = hoof, floor = hoof.Y, count = 5, size = 0.34 * c.s, speed = 9, up = 9, dir = -now.LookVector, colors = STONES })
			end)
		end
	elseif c.kind == "wolf" or c.kind == "boar" then -- лапы роют землю
		local at = cf * Vector3.new(0, 0, 1.2 * c.s)
		at = ground(at)
		Fx.puffs({ at = at + Vector3.new(0, 0.4, 0), color = DUST, count = 3, size = 1.1 * c.s, speed = 3 })
		Fx.chunks({ center = at, floor = at.Y, count = 3, size = 0.3 * c.s, speed = 6, up = 8, dir = -cf.LookVector, colors = STONES })
	end
end

local strike = {}

-- Три когтя наискось; через удар — с другой стороны
function strike.wolf(cf, s, n, ground)
	local side = n % 2 == 0 and 1 or -1
	for i = -1, 1 do
		local at = cf * CFrame.new(i * 1.15 * s, 1 * s, -2.1 * s + math.abs(i) * 0.3 * s)
		Fx.slash({ cf = at, r = 2 * s, r1 = 2.5 * s, from = 78, to = -58, tilt = 90 - 34 * side, width = 1.15 * s, color = i == 0 and BLOOD or SLASH, core = BLADE, dust = i == 0 and DUST or nil,
			colors = i == 0 and STONES or false, chip = 0.28 * s, life = 0.42, grow = 0.08, delay = (i * side + 1) * 0.035, spots = 4 })
	end
	local hit = ground(cf * Vector3.new(0, 0, -3.4 * s))
	Fx.puffs({ at = hit + Vector3.new(0, 0.5, 0), color = DUST, count = 7, size = 1.8 * s, speed = 6, alpha = 0.75 })
	Fx.chunks({ center = hit, floor = hit.Y, r = 0.8 * s, count = 8, size = 0.55 * s, speed = 9, up = 10, dir = cf.LookVector * 0.6, colors = STONES, delay = 0.06 })
end

-- Кабан вплотную: клыки снизу вверх
function strike.boar(cf, s)
	for i = -1, 1, 2 do
		Fx.slash({ cf = cf * CFrame.new(i * 0.6 * s, 0.4 * s, -1.4 * s), r = 1.6 * s, r1 = 1.9 * s, from = -60, to = 80, tilt = 90 + 20 * i, width = 0.9 * s, color = SLASH, core = BLADE, dust = DUST, colors = STONES,
			chip = 0.3 * s, life = 0.42, delay = 0.03 * (i + 1), spots = 4 })
	end
end

-- Дубина сверху вниз: вертикальный серп и вмятина с разлётом камней
function strike.troll(cf, _, _, ground)
	Fx.slash({ cf = cf * CFrame.new(0.9, 1.5, 0), r = 6.4, r1 = 7, from = 100, to = -38, tilt = 90, width = 3, color = SLASH, core = BLADE, dust = DUST, colors = STONES, chip = 0.5, life = 0.52 })
	local hit = ground(cf * Vector3.new(0.9, 0, -6))
	Fx.boom({ center = hit, r = 3.8, count = 11, colors = STONES, dust = DUST, delay = 0.06, ground = ground })
end

-- Удар. c: kind, cf, s, move, n — который по счёту
function Show.strike(c)
	if c.move == "melee" or c.move == nil or c.kind == "wolf" then
		local f = strike[c.kind]
		if f then
			f(flat(c.cf()), c.s, c.n or 1, groundOf(c))
		end
	end
end

return Show
