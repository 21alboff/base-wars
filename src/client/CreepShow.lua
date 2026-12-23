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

Show.ground = Fx.ground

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

------------------------------------------------------------------
-- Рев в начале боя, топот и бег (просьба ilias 23.12: «издаёт рев и бьёт по земле, но эффекты очень слабые»)
------------------------------------------------------------------
local BREATH = Color3.fromRGB(255, 238, 208)

-- Точки кольцом вокруг места удара
local function around(center, r, count, f, turn)
	for i = 1, count do
		local a = (turn or 0) + i / count * 6.283
		f(center + Vector3.new(math.cos(a), 0, math.sin(a)) * r, Vector3.new(math.cos(a), 0, math.sin(a)), i)
	end
end

-- Зверь встал на дыбы, великан набирает воздух: из-под ног ползёт пыль, вокруг поднимаются камни.
-- c: cf() — рамка корня, s — масштаб, floor, len — сколько до удара, big — великан
function Show.gather(c)
	local ground, cf = groundOf(c), flat(c.cf())
	local size = c.big and 1.9 or c.s
	local feet = ground(cf.Position)
	Fx.lift({ at = function()
		return feet
	end, r = 3.6 * size, h = 4.4 * size, count = 12, life = c.len, colors = STONES })
	around(feet, 2.2 * size, Fx.n(6), function(p)
		Fx.puffs({ at = p + Vector3.new(0, 0.4, 0), color = DUST, count = 2, size = 1.6 * size, speed = 3, alpha = 0.7 })
	end)
end

-- Удар о землю в начале рева. Из точки удара кольцами встают каменные клыки, по песку бежит рисованная волна с пылью,
-- летят глыбы. hit — куда пришёлся удар (по умолчанию под передними лапами)
function Show.slam(c)
	local ground, cf = groundOf(c), flat(c.cf())
	local size = c.big and 1.9 or 1.1 * c.s ^ 0.7
	local at = ground(c.hit or cf * Vector3.new(0, 0, -1.9 * c.s))
	Fx.light(at + Vector3.new(0, 3, 0), BLADE, 30 * size, 0.45)
	Fx.ball({ center = at + Vector3.new(0, 0.6, 0), r = 0.5, r1 = 1.7 * size, color = BLADE, life = 0.12, alpha = 0.8 })
	Fx.boom({ center = at, r = 4.6 * size, count = 16, colors = STONES, dust = DUST, ground = ground, chips = 14 })
	-- клыки: ближнее кольцо сразу, дальнее следом; перед мордой пусто, чтобы зверя было видно
	local look = cf.LookVector
	for ring = 1, Fx.isLite() and 1 or 2 do
		local r, h = (3.4 + 3.1 * (ring - 1)) * size, (3.1 - 0.9 * (ring - 1)) * size
		around(at, r, ring == 1 and Fx.n(9) or 13, function(p, dir, i)
			if dir:Dot(-look) > (ring == 1 and 0.3 or 0.8) or dir:Dot(look) > 0.72 then
				return -- сзади стоит сам зверь, а спереди его должно быть видно
			end
			Fx.fang({ at = ground(p), dir = dir, lean = -3 - 5 * ring, h = h * Fx.rand(0.7, 1.15), color = STONES[i % 3 + 1], colors = STONES, life = Fx.rand(0.8, 1), delay = 0.03 + 0.09 * (ring - 1), crumble = i % 2 == 0 })
		end, Fx.rand(0, 1))
	end
	-- волна по песку: рисованные серпы по кругу и светлое кольцо
	local first = Fx.rand(0, 120)
	for wave = 0, 1 do
		for i = 0, 2 do
			Fx.slash({ cf = CFrame.new(at), y = 0.5 + 0.5 * wave, r = 2.5 * size, r1 = (11 + 5 * wave) * size, from = first + i * 120 + wave * 60, to = first + i * 120 + wave * 60 + 112, width = (2.6 - 0.6 * wave) * size,
				color = wave == 0 and SLASH or DUST, core = BLADE, dust = DUST, colors = wave == 0 and STONES or false, chip = 0.4 * size, life = 0.62, grow = 0.07, delay = 0.02 + wave * 0.13, spots = 4 })
		end
	end
	Fx.ring({ center = at, r = 1, r1 = 15 * size, width = 0.5 * size, color = DUST, core = false, life = 0.45, alpha = 0.45 })
	-- стена пыли расходится за волной
	for step = 1, 3 do
		Fx.after(0.05 + step * 0.09, function()
			around(at, 4.4 * step * size, Fx.n(5 + step * 2), function(p)
				Fx.puffs({ at = ground(p) + Vector3.new(0, 1.1, 0), color = DUST, count = 2, size = (3.4 - 0.4 * step) * size, speed = 7, alpha = 0.75, life = 1.2 })
			end, step)
		end)
	end
end

-- Сам рев: из пасти идут кольца воздуха, растут и гаснут, песок перед зверем сдувает.
-- mouth() — рамка пасти сейчас, взгляд — куда ревёт; time — сколько ревёт
function Show.howl(c)
	local size = c.big and 1.9 or 1.1 * c.s ^ 0.7
	local ground = groundOf(c)
	local count = Fx.isLite() and 3 or 5
	for i = 0, count - 1 do
		Fx.after(i / count * (c.time or 0.55), function()
			-- рисованные серпы ветра поперёк взгляда: каждый следующий дальше и шире
			local m, far, turn = c.mouth(), (0.9 + 0.95 * i) * size, i * 97
			for half = 0, 1 do
				Fx.slash({ cf = m * CFrame.new(0, 0, -far), pitch = 90, r = (0.6 + 0.2 * i) * size, r1 = (1.7 + 0.35 * i) * size, from = turn + half * 180, to = turn + half * 180 + 150, width = (0.6 + 0.07 * i) * size,
					color = i % 2 == 0 and DUST or SLASH, core = BREATH, colors = false, life = 0.34, grow = 0.09, spots = 1 })
			end
			if i % 2 == 0 then
				local look = flat(m)
				for side = -1, 1 do
					local p = ground(look * Vector3.new(side * 2.4 * size, 0, -(4 + i * 1.3) * size))
					Fx.puffs({ at = p + Vector3.new(0, 0.6, 0), color = DUST, count = 3, size = 2.2 * size, speed = 9, alpha = 0.7 })
					Fx.chunks({ center = p, floor = p.Y, count = 1, size = 0.5 * size, speed = 13 * size, up = 7, dir = look.LookVector, colors = STONES })
				end
			end
		end)
	end
end

-- Шаг великана: ступня продавила землю. at — где, power — 0..1
function Show.stomp(at, power, floor)
	local p = floor and Vector3.new(at.X, floor, at.Z) or Fx.ground(at)
	local ground = function(q)
		return floor and Vector3.new(q.X, floor, q.Z) or Fx.ground(q)
	end
	if power > 0.7 then -- тяжёлый топот: волна пыли. Ровного кольца не рисуем: в бою оно похоже на опасную зону
		local first = Fx.rand(0, 180)
		for half = 0, 1 do
			Fx.slash({ cf = CFrame.new(p), y = 0.4, r = 1.6, r1 = 5.5 * power, from = first + half * 180, to = first + half * 180 + 140, width = 1.5, color = DUST, core = BREATH, colors = false, life = 0.4, grow = 0.07, spots = 2 })
		end
	end
	around(p, 1.5, Fx.n(6), function(q)
		Fx.puffs({ at = ground(q) + Vector3.new(0, 0.5, 0), color = DUST, count = 2, size = 1.8 + 1.8 * power, speed = 5 + 5 * power, alpha = 0.7 })
	end)
	Fx.chunks({ center = p, floor = p.Y, r = 1.4, count = 3 + 6 * power, size = 0.4 + 0.5 * power, speed = 7 + 5 * power, up = 8 + 6 * power, colors = STONES })
end

-- Лапа на бегу: из-под неё летит пыль и крошка назад
function Show.paw(at, back, s)
	Fx.puffs({ at = at + Vector3.new(0, 0.3, 0) + back * 0.4, color = DUST, count = 2, size = 0.95 * s, speed = 2.5, alpha = 0.55, life = 0.6 })
	if not Fx.isLite() then
		Fx.chunks({ center = at, floor = at.Y, count = 1, size = 0.22 * s, speed = 6, up = 7, dir = back, colors = STONES, rest = 0.4 })
	end
end

return Show
