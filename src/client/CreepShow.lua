-- ModuleScript "CreepShow" -> StarterPlayerScripts.Client
-- Удары существ лагерей и Коридора (просьба ilias, третий ролик 22.12): рисует то, что идёт от самого зверя.
-- Волк и вожак рвут когтями, кабан бьёт клыками снизу вверх, тролль бьёт дубиной в землю, голем поднимает камни
-- и собирает валун. То, что приходится на зону на земле (кулаки, размах, разбег, рёв), рисует ZoneShow.
-- Зовёт CreepLife, когда видит у существа новый замах (WindupAt) или удар (StrikeAt). Урон считает сервер.

local Fx = require(script.Parent:WaitForChild("StrikeFx"))
local Zone = require(script.Parent:WaitForChild("ZoneShow"))
local BossFx = require(script.Parent:WaitForChild("BossFx"))

local Show = {}
local STONES, DUST, SLASH, BLADE = Zone.STONES, Zone.DUST, Zone.SLASH, Zone.BLADE
local BLOOD = Color3.fromRGB(226, 70, 52)

-- Бой на Арене: номер арки и облик главного босса, nil — боя нет. Удары, шаги и зоны берут почерк этого босса (BossFx)
function Show.arena(level, boss)
	Zone.look = BossFx.of(level, boss)
end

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
-- digs — доли замаха, когда кабан скребёт землю; hold() — где сейчас валун в руке, без неё он висит над плечом;
-- at() — куда он летит (nil — ещё не пришло, пока целит перед собой); без at — в последний показанный круг
function Show.windup(c)
	local look = c.floor and Zone.look
	local STONES, DUST = look and look.chips or STONES, look and look.dust or DUST
	local cf = flat(c.cf())
	local ground = groundOf(c)
	local feet = ground(cf.Position)
	if c.kind == "ogre" then
		return -- бросает трость, а не валун; замах виден по самому огру
	elseif c.move == "throw" then
		Fx.boulder({ r = c.kind == "golem" and 1.7 or 1.4, life = c.len, high = 9, colors = STONES, dust = DUST, alive = c.alive, from = function()
			return c.hold and c.hold() or flat(c.cf()) * Vector3.new(1.6, 7.5, 0.6)
		end, to = function()
			if c.at then
				local at = c.at()
				return at and at + Vector3.new(0, 1, 0) or flat(c.cf()) * Vector3.new(0, -2, -14)
			end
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
local sceneOf

-- Когти наискось; через удар — с другой стороны. У босса Арены свой рисунок: сколько когтей и как легли
local CLAWS = { { 56, -1.15 }, { 56, 0 }, { 56, 1.15 } }
function strike.wolf(cf, s, n, ground, look)
	local side = n % 2 == 0 and 1 or -1
	local claws = look and look.claws or CLAWS
	local mid = math.ceil(#claws / 2)
	for i, c in ipairs(claws) do
		local at = cf * CFrame.new(c[2] * s, 1 * s, -2.1 * s + math.abs(c[2]) * 0.26 * s)
		local main = i == mid
		Fx.slash({ cf = at, r = 2 * s, r1 = 2.5 * s, from = 78, to = -58, tilt = 90 - (90 - c[1]) * side, width = 1.15 * s, color = look and look.slash or main and BLOOD or SLASH, core = look and look.core or BLADE,
			dust = main and (look and look.dust or DUST) or nil, colors = main and (look and look.chips or STONES) or false, chip = 0.28 * s, life = 0.42, grow = 0.08, delay = (side > 0 and i - 1 or #claws - i) * 0.035, spots = 4 })
	end
	local hit = ground(cf * Vector3.new(0, 0, -3.4 * s))
	Fx.puffs({ at = hit + Vector3.new(0, 0.5, 0), color = look and look.dust or DUST, count = 7, size = 1.8 * s, speed = 6, alpha = 0.75 })
	Fx.chunks({ center = hit, floor = hit.Y, r = 0.8 * s, count = 8, size = 0.55 * s, speed = 9, up = 10, dir = cf.LookVector * 0.6, colors = look and look.chips or STONES, delay = 0.06 })
	return hit, s
end

-- Кабан вплотную: клыки снизу вверх
function strike.boar(cf, s, _, ground, look)
	for i = -1, 1, 2 do
		Fx.slash({ cf = cf * CFrame.new(i * 0.6 * s, 0.4 * s, -1.4 * s), r = 1.6 * s, r1 = 1.9 * s, from = -60, to = 80, tilt = 90 + 20 * i, width = 0.9 * s, color = look and look.slash or SLASH, core = look and look.core or BLADE,
			dust = look and look.dust or DUST, colors = look and look.chips or STONES, chip = 0.3 * s, life = 0.42, delay = 0.03 * (i + 1), spots = 4 })
	end
	return ground(cf * Vector3.new(0, 0, -3 * s)), s
end

-- Дубина сверху вниз: вертикальный серп и вмятина с разлётом камней
function strike.troll(cf, _, _, ground, look)
	local chips, dust = look and look.chips or STONES, look and look.dust or DUST
	Fx.slash({ cf = cf * CFrame.new(0.9, 1.5, 0), r = 6.4, r1 = 7, from = 100, to = -38, tilt = 90, width = 3, color = look and look.slash or SLASH, core = look and look.core or BLADE, dust = dust, colors = chips, chip = 0.5, life = 0.52 })
	local hit = ground(cf * Vector3.new(0.9, 0, -6))
	Fx.boom({ center = hit, r = 3.8, count = 11, colors = chips, dust = dust, delay = 0.06, ground = ground })
	return hit, 1
end

-- Огр-щёголь: дуги трости и кулака. Удар сверху и бросок приходятся на красный круг, их рисует ZoneShow
function strike.ogre(cf, _, _, ground, look, move)
	local chips, dust = look and look.chips or STONES, look and look.dust or DUST
	local color, core = look and look.slash or SLASH, look and look.core or BLADE
	if move == "spin" then
		for half = 0, 1 do
			Fx.slash({ cf = cf * CFrame.new(0, -1.6, 0), r = 7.6, r1 = 9, from = half * 180, to = half * 180 + 168, width = 2.6, color = color, core = core,
				dust = dust, colors = half == 0 and chips or false, chip = 0.4, life = 0.5, grow = 0.16, delay = half * 0.12, spots = 5 })
		end
	elseif move == "hit" or move == "punch" then
		local r = move == "hit" and 7 or 5
		Fx.slash({ cf = cf * CFrame.new(0, 0.4, 0), r = r, r1 = r + 0.6, from = -95, to = 60, tilt = -8, width = move == "hit" and 2.4 or 1.6, color = color, core = core,
			dust = dust, colors = chips, chip = 0.35, life = 0.42, grow = 0.1, spots = 4 })
	end
	return ground(cf * Vector3.new(0, 0, -6)), 1
end

-- Удар. c: kind, cf, s, move, n — который по счёту
function Show.strike(c)
	if c.kind == "ogre" then
		strike.ogre(flat(c.cf()), 1, 1, groundOf(c), c.floor and Zone.look or nil, c.move)
	elseif c.move == "melee" or c.move == nil or c.kind == "wolf" then
		local f = strike[c.kind]
		if f then
			local look = c.floor and Zone.look or nil -- существа лагерей пола зала не знают
			local hit, size = f(flat(c.cf()), c.s, c.n or 1, groundOf(c), look)
			if look and look.hit then
				look.hit(hit, size, flat(c.cf()))
			end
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

-- Место показа для BossFx: точка удара на песке, рамка существа на песке, размер
function sceneOf(c)
	local ground, cf = groundOf(c), flat(c.cf())
	local size = c.big and 1.35 or 1.1 * c.s ^ 0.7
	return { at = ground(c.hit or cf * Vector3.new(0, 0, -1.9 * c.s)), cf = cf - cf.Position + ground(cf.Position), size = size, ground = ground, mouth = c.mouth }
end

-- Зверь встал на дыбы, великан набирает воздух: из-под ног ползёт пыль. Камней в показе нет:
-- ilias 23.12 посмотрел ролик и назвал их лишними.
-- c: cf() — рамка корня, s — масштаб, floor, len — сколько до удара, big — великан
function Show.gather(c)
	local ground, cf = groundOf(c), flat(c.cf())
	if Zone.look then
		return Zone.look.gather(sceneOf(c))
	end
	local size = c.big and 1.9 or c.s
	local feet = ground(cf.Position)
	around(feet, 2.2 * size, Fx.n(6), function(p)
		Fx.puffs({ at = p + Vector3.new(0, 0.4, 0), color = DUST, count = 2, size = 1.6 * size, speed = 3, alpha = 0.7 })
	end)
end

-- Удар о землю в начале рева: вспышка, по песку бежит рисованная волна, за ней стена пыли. hit — куда пришёлся удар (по умолчанию под передними лапами)
function Show.slam(c)
	local ground, cf = groundOf(c), flat(c.cf())
	if Zone.look then
		return Zone.look.slam(sceneOf(c))
	end
	local size = c.big and 1.9 or 1.1 * c.s ^ 0.7
	local at = ground(c.hit or cf * Vector3.new(0, 0, -1.9 * c.s))
	Fx.light(at + Vector3.new(0, 3, 0), BLADE, 30 * size, 0.45)
	Fx.ball({ center = at + Vector3.new(0, 0.6, 0), r = 0.5, r1 = 1.7 * size, color = BLADE, life = 0.12, alpha = 0.8 })
	Fx.puffs({ at = at + Vector3.new(0, 1, 0), color = DUST, count = 10, size = 4.4 * size, speed = 7 * size, life = 1.2, alpha = 0.8 })
	-- волна по песку: рисованные серпы по кругу и светлое кольцо
	local first = Fx.rand(0, 120)
	for wave = 0, 1 do
		for i = 0, 2 do
			Fx.slash({ cf = CFrame.new(at), y = 0.5 + 0.5 * wave, r = 2.5 * size, r1 = (11 + 5 * wave) * size, from = first + i * 120 + wave * 60, to = first + i * 120 + wave * 60 + 112, width = (2.6 - 0.6 * wave) * size,
				color = wave == 0 and SLASH or DUST, core = BLADE, dust = DUST, colors = false, life = 0.62, grow = 0.07, delay = 0.02 + wave * 0.13, spots = 4 })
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
	if Zone.look then
		return Zone.look.howl(sceneOf(c))
	end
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
				end
			end
		end)
	end
end

-- Шаг великана: ступня продавила землю. at — где, power — 0..1, clean — только пыль, без камешков
function Show.stomp(at, power, floor, clean)
	local look = floor and Zone.look
	local STONES, DUST, BREATH = look and look.chips or STONES, look and look.dust or DUST, look and look.core or BREATH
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
	if look and look.step then
		look.step(p, power, ground)
	end
	around(p, 1.5, Fx.n(6), function(q)
		Fx.puffs({ at = ground(q) + Vector3.new(0, 0.5, 0), color = DUST, count = 2, size = 1.8 + 1.8 * power, speed = 5 + 5 * power, alpha = 0.7 })
	end)
	if not clean then
		Fx.chunks({ center = p, floor = p.Y, r = 1.4, count = 3 + 6 * power, size = 0.4 + 0.5 * power, speed = 7 + 5 * power, up = 8 + 6 * power, colors = STONES })
	end
end

-- Лапа на бегу: из-под неё летит пыль и крошка назад
function Show.paw(at, back, s, clean, arena)
	local look = arena and Zone.look
	local STONES, DUST = look and look.chips or STONES, look and look.dust or DUST
	Fx.puffs({ at = at + Vector3.new(0, 0.3, 0) + back * 0.4, color = DUST, count = 2, size = 0.95 * s, speed = 2.5, alpha = 0.55, life = 0.6 })
	if not clean and not Fx.isLite() then
		Fx.chunks({ center = at, floor = at.Y, count = 1, size = 0.22 * s, speed = 6, up = 7, dir = back, colors = STONES, rest = 0.4 })
	end
end

return Show
