-- ModuleScript "Landmarks" -> Visuals
-- Приметные места на карте: водяная мельница на реке, ветряки на холмах, рыбацкий причал с лодкой,
-- военные лагеря, круг древних камней, руины дозорной башни, пшеничное поле, верстовые камни вдоль дорог.
-- На бой они не влияют и стоят в стороне от дорог: это ориентиры и жизнь вокруг поля боя.
-- Колесо мельницы и крылья ветряков собраны как отдельные модели "Spinner": их крутит клиент (Ambience).

local Kit = require(script.Parent.Kit)
local HDModels = require(script.Parent.HDModels)
local Castle = require(script.Parent.Castle)
local GrassRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GrassRules")) -- центры кэмпов
local C, Mat = Kit.C, Kit.Mat

local Landmarks = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Двускатная крыша: два ската вдоль оси Z, конёк на высоте y + rise
local function gableRoof(k, w, len, y, rise, color, material)
	local half = w / 2 + 0.6
	local slope = math.sqrt(half * half + rise * rise)
	local angle = math.deg(math.atan2(rise, half))
	for _, e in ipairs({ -1, 1 }) do
		k.box(slope + 0.5, 0.4, len + 1.6, e * half / 2, y + rise / 2, 0, color, material, 0, 0, e * -angle)
		Kit.noShadow(k.box(slope + 0.6, 0.14, 0.5, e * half / 2, y + rise / 2 + 0.3, len / 2 + 0.7, C.woodDark, Mat.Wood, 0, 0, e * -angle))
		Kit.noShadow(k.box(slope + 0.6, 0.14, 0.5, e * half / 2, y + rise / 2 + 0.3, -len / 2 - 0.7, C.woodDark, Mat.Wood, 0, 0, e * -angle))
	end
	Kit.noShadow(k.box(0.5, 0.5, len + 1.9, 0, y + rise + 0.15, 0, C.woodDark, Mat.Wood))
end

-- Фахверковый дом: каменный цоколь уходит в землю (чтобы стоять на склоне), белёные стены с балками
local function cottage(k, w, len, wallH, rng, roofColor)
	Kit.solid(k.box(w + 1, 9, len + 1, 0, -3, 0, C.stone, Mat.Stone))
	Kit.solid(k.box(w, wallH, len, 0, 1.5 + wallH / 2, 0, C.plaster, Mat.Plaster))
	for _, ex in ipairs({ -1, 1 }) do
		for _, ez in ipairs({ -1, 1 }) do
			k.box(0.6, wallH, 0.6, ex * w / 2, 1.5 + wallH / 2, ez * len / 2, C.woodDark, Mat.Wood)
		end
		Kit.noShadow(k.box(0.3, 0.5, len, ex * (w / 2 + 0.05), 1.5 + wallH * 0.55, 0, C.woodDark, Mat.Wood))
		Kit.noShadow(k.box(0.3, wallH * 1.05, 0.4, ex * (w / 2 + 0.05), 1.5 + wallH / 2, len * 0.2, C.woodDark, Mat.Wood, 32, 0, 0))
		-- окно со ставнями, вечером в нём горит свет
		Kit.noShadow(k.box(0.2, 1.8, 1.6, ex * (w / 2 + 0.08), 1.5 + wallH * 0.55, -len * 0.2, C.glow, Mat.Neon))
		Kit.noShadow(k.box(0.24, 2.0, 0.5, ex * (w / 2 + 0.1), 1.5 + wallH * 0.55, -len * 0.2 - 1.1, C.wood, Mat.Planks))
		Kit.noShadow(k.box(0.24, 2.0, 0.5, ex * (w / 2 + 0.1), 1.5 + wallH * 0.55, -len * 0.2 + 1.1, C.wood, Mat.Planks))
	end
	for _, ez in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(w, 0.5, 0.3, 0, 1.5 + wallH - 0.25, ez * (len / 2 + 0.05), C.woodDark, Mat.Wood))
		Kit.noShadow(k.box(w, 0.5, 0.3, 0, 1.75, ez * (len / 2 + 0.05), C.woodDark, Mat.Wood))
		-- фронтон
		k.box(w * 0.62, 2.4, 0.5, 0, 1.5 + wallH + 1.2, ez * (len / 2 - 0.05), C.plaster, Mat.Plaster)
		k.box(w * 0.3, 1.6, 0.5, 0, 1.5 + wallH + 3.1, ez * (len / 2 - 0.05), C.plaster, Mat.Plaster)
	end
	-- дверь с крыльцом
	k.box(2.2, 4, 0.3, 0, 3.5, -len / 2 - 0.1, C.wood, Mat.Planks)
	Kit.noShadow(k.box(2.6, 0.3, 0.4, 0, 5.6, -len / 2 - 0.15, C.woodDark, Mat.Wood))
	Kit.noShadow(k.ball(0.3, 0.7, 3.5, -len / 2 - 0.3, C.brass, Mat.Metal))
	Kit.solid(k.box(3.4, 0.5, 2, 0, 1.25, -len / 2 - 1, C.stoneDark, Mat.Stone))
	gableRoof(k, w, len, 1.5 + wallH, w * 0.42, roofColor or C.roof, Mat.Shingles)
	-- труба с дымом
	local chimney = k.box(1.4, 4.2, 1.4, w * 0.22, 1.5 + wallH + w * 0.42, len * 0.2, C.stoneDark, Mat.Brick)
	Kit.noShadow(k.box(1.7, 0.3, 1.7, w * 0.22, 1.5 + wallH + w * 0.42 + 2.2, len * 0.2, C.stone, Mat.Stone))
	local smoke = Instance.new("Smoke")
	smoke.Color = rgb(210, 208, 204)
	smoke.Opacity = 0.18
	smoke.RiseVelocity = 3
	smoke.Size = 1.2
	smoke.Parent = chimney
end

-- Модель, которую крутит клиент: невидимая ось Hub и детали вокруг неё. Все детали закреплены,
-- клиент каждый кадр сам ставит каждую на место (так вращение не зависит от поведения сварки на клиенте).
-- axisCF — положение оси: вращение идёт вокруг её оси Z. speed — радианы в секунду.
local function spinner(parent, axisCF, speed, name)
	local model = Instance.new("Model")
	model.Name = "Spinner"
	local hub = Kit.newPart(model, Vector3.new(0.6, 0.6, 0.6), axisCF, C.dark)
	hub.Name = "Hub"
	hub.Transparency = 1
	model.PrimaryPart = hub
	model:SetAttribute("SpinSpeed", speed)
	model:SetAttribute("Kind", name)
	model.Parent = parent
	return Kit.new(model, axisCF, 1, nil)
end

------------------------------------------------------------------
-- Водяная мельница: дом на берегу, колесо в воде
------------------------------------------------------------------
local function watermill(parent, Geo, Config, site, rng)
	local Map = Config.Map
	-- дом смотрит дверью от реки, колесо со стороны воды
	local base = CFrame.new(site.x, site.h, site.z) * CFrame.Angles(0, math.rad(site.yaw), 0)
	local k = Kit.new(parent, base, 1, nil)
	cottage(k, 11, 13, 7, rng, C.roofDark)
	-- пристройка-амбар и мешки с мукой
	k.box(6, 5, 7, 8, 3, 2, C.wood, Mat.Planks)
	k.box(7.4, 0.35, 8.4, 8, 6.2, 2, C.roofDark, Mat.Shingles, 0, 0, -14)
	for i = 0, 2 do
		Kit.noShadow(k.box(1.6, 0.9, 1.1, 3 + i * 0.4, 1.7 + i * 0.75, -8.4, C.cloth, Mat.Fabric, 0, 20 * i, 0))
	end
	Castle.barrel(k, -3.5, 1.5, -8)
	Castle.crate(k, -5.5, 1.5, -8.2, 1.8, 24)
	-- ось колеса проходит сквозь стену; центр колеса над водой
	local wheelR = 6
	local axisY = (Map.WaterLevel + wheelR - 2.2) - site.h
	k.tube(0.9, 6.4, -8.4, axisY, 0, C.woodDark, Mat.Wood, 0, 0, 90)
	-- опора оси в воде: две сваи шалашом снаружи от колеса
	k.box(1.0, axisY + 9, 1.0, -11, (axisY - 8) / 2, 2.4, C.woodDark, Mat.Wood, 12, 0, 0)
	k.box(1.0, axisY + 9, 1.0, -11, (axisY - 8) / 2, -2.4, C.woodDark, Mat.Wood, -12, 0, 0)
	Kit.noShadow(k.box(1.3, 1.0, 3.4, -11, axisY, 0, C.wood, Mat.Wood))
	-- лоток, по которому вода идёт на колесо
	k.box(2.4, 0.3, 9, -8.2, axisY + wheelR + 0.3, 8, C.wood, Mat.Planks, -6, 0, 0)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.25, 0.9, 9, -8.2 + e * 1.2, axisY + wheelR + 0.7, 8, C.woodDark, Mat.Planks, -6, 0, 0))
	end
	local water = Kit.noShadow(k.box(1.8, 0.2, 8.6, -8.2, axisY + wheelR + 0.55, 8, rgb(150, 196, 210), Mat.Glass, -6, 0, 0))
	water.Transparency = 0.35

	-- колесо: вращается вокруг оси, направленной вдоль стены дома
	local axis = base * CFrame.new(-8.2, axisY, 0) * CFrame.Angles(0, math.rad(90), 0)
	local w = spinner(parent, axis, 0.7, "Watermill")
	for _, e in ipairs({ -1, 1 }) do
		for i = 0, 11 do
			local a = i * 30
			local s = w.sub(0, 0, e * 1.1, 0, 0, a)
			s.box(3.3, 0.5, 0.3, 0, wheelR - 0.25, 0, C.woodDark, Mat.Wood) -- сегмент обода
			if i % 3 == 0 then
				s.box(0.4, wheelR - 0.4, 0.3, 0, wheelR / 2, 0, C.wood, Mat.Wood) -- спица
			end
		end
	end
	for i = 0, 11 do
		local s = w.sub(0, 0, 0, 0, 0, i * 30 + 15)
		s.box(0.25, 1.5, 2.3, 0, wheelR - 0.5, 0, C.woodLight, Mat.Planks) -- лопасть
	end
	w.tube(1.6, 2.8, 0, 0, 0, C.iron, Mat.Metal, 90, 0, 0)
	-- пена там, где колесо бьёт по воде
	for i = 1, 4 do
		local foam = Kit.noShadow(k.tube(rng:NextNumber(2.5, 4.5), 0.12, -8.2 + rng:NextNumber(-1, 1), (Map.WaterLevel + 0.05) - site.h,
			rng:NextNumber(-4, 0) - i, C.white, Mat.Smooth))
		foam.Transparency = 0.45
	end
end

------------------------------------------------------------------
-- Ветряная мельница
------------------------------------------------------------------
local function windmill(parent, site, rng, speed)
	local base = CFrame.new(site.x, site.h, site.z) * CFrame.Angles(0, math.rad(site.yaw), 0)
	local k = Kit.new(parent, base, 1, nil)
	Kit.solid(k.tube(13, 9, 0, -2.5, 0, C.stoneDark, Mat.Stone)) -- цоколь уходит в склон
	-- сужающаяся башня
	local y = 2
	for i, d in ipairs({ 11.5, 10.6, 9.7, 8.8 }) do
		local seg = k.tube(d, 5, 0, y + 2.5, 0, (i <= 1) and C.stone or C.plaster, (i <= 1) and Mat.Stone or Mat.Plaster)
		if i == 1 then
			Kit.solid(seg)
		end
		Kit.noShadow(k.tube(d + 0.3, 0.35, 0, y + 0.1, 0, C.woodDark, Mat.Wood))
		y += 5
	end
	-- галерея с перилами
	k.tube(14, 0.4, 0, 7.2, 0, C.wood, Mat.Planks)
	for i = 0, 11 do
		local s = k.sub(0, 0, 0, 0, i * 30, 0)
		Kit.noShadow(s.box(0.3, 1.6, 0.3, 0, 8.2, -6.7, C.woodDark, Mat.Wood))
		Kit.noShadow(s.box(3.6, 0.25, 0.25, 0, 9.0, -6.7, C.woodDark, Mat.Wood))
		if i % 3 == 0 then
			Kit.noShadow(s.box(0.4, 5.6, 0.4, 0, 4.6, -5.6, C.woodDark, Mat.Wood, -24, 0, 0)) -- подкосы
		end
	end
	-- дверь и светящиеся окна
	k.box(2.4, 4.2, 0.5, 0, 4.1, -5.6, C.wood, Mat.Planks)
	Kit.noShadow(k.box(2.8, 0.4, 0.6, 0, 6.3, -5.6, C.woodDark, Mat.Wood))
	for i, yy in ipairs({ 11, 16 }) do
		local s = k.sub(0, 0, 0, 0, i * 110, 0)
		Kit.noShadow(s.box(1.4, 1.8, 0.4, 0, yy, -(5.4 - i * 0.5), C.glow, Mat.Neon))
		Kit.noShadow(s.box(1.8, 0.3, 0.5, 0, yy - 1.05, -(5.4 - i * 0.5), C.woodDark, Mat.Wood))
	end
	-- шатёр-крыша
	for i, d in ipairs({ 9.8, 8.2, 6.2, 4.0, 1.8 }) do
		k.tube(d, 1.2, 0, 22 + (i - 1) * 1.15 + 0.6, 0, Kit.vary(C.roof, rng, 0.05), Mat.Shingles)
	end
	Kit.noShadow(k.tube(0.3, 2.2, 0, 28.6, 0, C.iron, Mat.Metal))
	Kit.noShadow(k.box(0.1, 0.9, 1.6, 0, 29.3, 0.8, C.cloth, Mat.Fabric))
	-- вал крыльев
	k.tube(1.1, 5.4, 0, 21, -5.6, C.woodDark, Mat.Wood, 90, 0, 0)
	k.box(3, 3, 2.4, 0, 21, -3.6, C.wood, Mat.Planks)

	local axis = base * CFrame.new(0, 21, -8.3)
	local w = spinner(parent, axis, speed, "Windmill")
	w.tube(1.5, 1.0, 0, 0, 0, C.iron, Mat.Metal, 90, 0, 0)
	for i = 0, 3 do
		local s = w.sub(0, 0, 0, 0, 0, i * 90 + 20)
		s.box(0.5, 15, 0.5, 0, 7.5, 0, C.woodDark, Mat.Wood) -- мах
		local sail = s.box(3.4, 11, 0.12, 1.9, 9, 0.1, C.cloth, Mat.Fabric, 0, 8, 0) -- парус
		sail.Transparency = 0.04
		for j = 0, 4 do
			Kit.noShadow(s.box(3.6, 0.2, 0.22, 1.9, 4.2 + j * 2.5, 0.05, C.wood, Mat.Wood, 0, 8, 0))
		end
		Kit.noShadow(s.box(0.22, 11.2, 0.22, 3.6, 9, 0.3, C.wood, Mat.Wood))
	end
end

------------------------------------------------------------------
-- Рыбацкий причал с лодкой
------------------------------------------------------------------
local function rowboat(k, color)
	if HDModels.prop(k, "Rowboat", nil) then
		return
	end
	k.box(2.6, 0.3, 7, 0, 0.15, 0, color, Mat.Planks)
	for _, e in ipairs({ -1, 1 }) do
		k.box(0.3, 1.3, 7.2, e * 1.5, 0.75, 0, color, Mat.Planks, 0, 0, e * -16)
		Kit.noShadow(k.box(0.36, 0.2, 7.3, e * 1.7, 1.42, 0, C.woodDark, Mat.Wood, 0, 0, e * -16))
		k.box(0.3, 1.3, 2.6, e * 0.9, 0.8, -4.4, color, Mat.Planks, 0, e * 30, e * -12) -- нос
		-- весло
		Kit.noShadow(k.tube(0.16, 5.6, e * 2.6, 1.5, 0.2, C.wood, Mat.Wood, 0, 0, e * 72))
		Kit.noShadow(k.box(0.1, 1.4, 0.6, e * 5.0, 0.72, 0.2, C.woodLight, Mat.Wood, 0, 0, e * 72))
	end
	k.box(3.0, 1.3, 0.3, 0, 0.8, 3.5, color, Mat.Planks) -- корма
	Kit.noShadow(k.box(2.8, 0.2, 0.9, 0, 0.95, 1.2, C.wood, Mat.Planks))
	Kit.noShadow(k.box(2.6, 0.2, 0.9, 0, 0.95, -1.6, C.wood, Mat.Planks))
end

local function pier(parent, Geo, Config, site, rng)
	local Map = Config.Map
	-- ось Z причала смотрит на воду
	local base = CFrame.new(site.x, 0, site.z) * CFrame.Angles(0, math.rad(site.yaw), 0)
	local k = Kit.new(parent, base, 1, nil)
	local deckY = Map.WaterLevel + 1.5
	local len = 16
	for i = 0, 7 do
		Kit.solid(k.box(5.4, 0.35, 1.9, rng:NextNumber(-0.1, 0.1), deckY, -len + i * 2.05 + 1, Kit.vary(C.wood, rng, 0.08), Mat.Planks))
	end
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -len + 1, -len + 6, -len + 11, -len + 16 }) do
			k.tube(0.7, 9, e * 2.6, deckY - 3.4, z, C.woodDark, Mat.Wood)
			Kit.noShadow(k.tube(0.9, 0.3, e * 2.6, deckY + 1.0, z, C.rope, Mat.Fabric))
		end
		Kit.noShadow(k.box(0.3, 0.3, len, e * 2.6, deckY - 0.3, -len / 2 + 1, C.woodDark, Mat.Wood))
	end
	-- лодка у причала и вторая, вытащенная на берег
	rowboat(k.sub(5.4, Map.WaterLevel - 0.15, -len + 5, 0, 8, 0), rgb(104, 82, 60))
	Kit.noShadow(k.box(0.1, 0.1, 3.2, 3.6, deckY - 0.4, -len + 3.4, C.rope, Mat.Fabric, -14, 40, 0))
	rowboat(k.sub(-6, Geo.heightAt((base * CFrame.new(-6, 0, 4)).X, (base * CFrame.new(-6, 0, 4)).Z) + 0.3, 4, 6, -64, -14), rgb(70, 96, 110))
	-- сушилка с сетью и рыбой, бочки, корзина, удочка
	local gy = Geo.heightAt((base * CFrame.new(5, 0, 5)).X, (base * CFrame.new(5, 0, 5)).Z)
	local d = k.sub(5, gy, 5, 0, 30, 0)
	d.box(0.3, 4.4, 0.3, -2.6, 2.2, 0, C.woodDark, Mat.Wood)
	d.box(0.3, 4.4, 0.3, 2.6, 2.2, 0, C.woodDark, Mat.Wood)
	d.box(5.8, 0.25, 0.25, 0, 4.3, 0, C.woodDark, Mat.Wood)
	local net = Kit.noShadow(d.box(4.6, 3.0, 0.08, 0, 2.7, 0, C.rope, Mat.Fabric))
	net.Transparency = 0.45
	for i = 0, 3 do
		Kit.noShadow(d.box(0.25, 1.0, 0.5, -1.8 + i * 1.2, 3.6, 0.2, rgb(150, 160, 168), Mat.Smooth, 0, 0, 8))
	end
	Castle.barrel(k, 1.4, deckY + 0.2, -len + 2.2)
	Castle.barrel(k, -1.2, deckY + 0.2, -4)
	Castle.crate(k, 1.3, deckY + 0.2, -6.5, 1.6, 18)
	Kit.noShadow(k.tube(0.1, 6.5, -1.6, deckY + 2.6, -len + 0.2, C.woodLight, Mat.Wood, -52, 0, 0))
	Kit.noShadow(k.box(0.04, 3.6, 0.04, -1.6, deckY + 2.9, -len - 2.4, C.white, Mat.Fabric))
	-- фонарь на конце причала
	k.tube(0.3, 4.6, 2.6, deckY + 3.2, -len + 1, C.iron, Mat.Metal)
	k.box(0.9, 1.1, 0.9, 2.6, deckY + 5.6, -len + 1, C.iron, Mat.Metal)
	Castle.flame(k, 2.6, deckY + 5.6, -len + 1, 0.5)
end

------------------------------------------------------------------
-- Военный лагерь стороны
------------------------------------------------------------------
local function camp(parent, Geo, site, side, rng)
	local P = Castle.props
	local function at(dx, dz, yaw)
		local x, z = site.x + dx, site.z + dz
		return Kit.new(parent, CFrame.new(x, Geo.heightAt(x, z), z) * CFrame.Angles(0, math.rad(yaw), 0), 1, nil)
	end
	Castle.campfire(at(0, 0, 20))
	for i, a in ipairs({ 20, 140, 255 }) do
		local r = math.rad(a)
		P.tent(at(math.cos(r) * 11, math.sin(r) * 11, 90 - a + 180), side, rng)
	end
	P.weaponRack(at(-9, 9, 40), side)
	P.haystack(at(13, -11, 0), rng)
	P.cart(at(-14, -8, 70))
	-- штандарт лагеря
	local b = at(4, 7, side == 1 and 90 or -90)
	Castle.flagPole(b, 0, 0, 0, 13, side, true)
	-- котёл над костром
	local pot = at(0, 0, 20)
	for i = 0, 2 do
		Kit.noShadow(pot.tube(0.2, 5, 0, 2.3, 0, C.iron, Mat.Metal, 22, i * 120, 0))
	end
	Kit.noShadow(pot.ball(1.5, 0, 2.3, 0, C.iron, Mat.Metal))
end

------------------------------------------------------------------
-- Круг древних камней
------------------------------------------------------------------
local function stoneCircle(parent, Geo, site, rng)
	local function at(dx, dz, yaw)
		local x, z = site.x + dx, site.z + dz
		return Kit.new(parent, CFrame.new(x, Geo.heightAt(x, z) - 0.6, z) * CFrame.Angles(0, math.rad(yaw), 0), 1, nil)
	end
	local grey = { rgb(128, 128, 124), rgb(112, 114, 112), rgb(140, 136, 128) }
	local n = 10
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		local k = at(math.cos(a) * 10, math.sin(a) * 10, -math.deg(a) + 90)
		local h = rng:NextNumber(6, 8.5)
		local fallen = (i == 3 or i == 7)
		local color = grey[rng:NextInteger(1, #grey)]
		if fallen then
			Kit.solid(k.box(2.6, 1.8, h, rng:NextNumber(-1, 1), 1.2, 2.5, color, Mat.Rock, rng:NextNumber(-6, 6), rng:NextNumber(-20, 20), 0))
		else
			Kit.solid(k.box(2.6, h, 1.7, 0, h / 2, 0, color, Mat.Rock, rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5)))
			Kit.noShadow(k.box(2.2, 0.3, 1.5, 0, h * 0.35, -0.2, C.moss, Mat.Grass, 0, 0, rng:NextNumber(-8, 8)))
			-- руна, едва светится
			local rune = Kit.noShadow(k.box(0.9, 1.3, 0.1, 0, h * 0.65, -0.86, rgb(140, 220, 235), Mat.Neon))
			rune.Transparency = 0.35
			if i % 2 == 0 and not (i == 2 or i == 6) then
				-- перекладина на двух соседних камнях
				local nextA = (i + 1) / n * math.pi * 2
				local mx, mz = (math.cos(a) + math.cos(nextA)) * 5, (math.sin(a) + math.sin(nextA)) * 5
				local lk = at(mx, mz, -math.deg((a + nextA) / 2) + 90)
				lk.box(7.4, 1.5, 2.0, 0, 8.6, 0, grey[1], Mat.Rock, 0, 0, rng:NextNumber(-3, 3))
			end
		end
	end
	-- алтарь в центре
	local k = at(0, 0, 15)
	Kit.solid(k.box(5, 1.6, 3, 0, 1.2, 0, grey[2], Mat.Rock))
	k.box(5.6, 0.5, 3.6, 0, 2.2, 0, grey[3], Mat.Rock)
	local orb = Kit.noShadow(k.ball(1.0, 0, 3.3, 0, rgb(150, 230, 245), Mat.Neon))
	orb.Transparency = 0.2
	local light = Instance.new("PointLight")
	light.Color = rgb(150, 225, 245)
	light.Range = 22
	light.Brightness = 1.1
	light.Parent = orb
	for i = 0, 5 do
		local s = k.sub(0, 0, 0, 0, i * 60, 0)
		Kit.noShadow(s.box(0.4, 0.06, 2.6, 0, 0.72, -4.6, rgb(140, 220, 235), Mat.Neon)).Transparency = 0.5
	end
end

-- Растение из файла места (Green_*, сетка и картинка — tools/textures/make_foliage.py) точно в размер size,
-- серединой подошвы в cf. Возвращает false, если шаблона нет: тогда ставится старая замена из деталей.
local function green(parent, name, cf, size)
	local folder = game:GetService("ServerStorage"):FindFirstChild("HDModels")
	local template = folder and folder:FindFirstChild(name)
	if not template or not template:IsA("BasePart") then
		return false
	end
	local p = template:Clone()
	p.Size = size
	p.CFrame = cf * CFrame.new(0, size.Y / 2, 0)
	p.Parent = parent
	return true
end

------------------------------------------------------------------
-- Руины дозорной башни
------------------------------------------------------------------
local function ruin(parent, Geo, site, rng)
	local k = Kit.new(parent, CFrame.new(site.x, site.h - 0.8, site.z) * CFrame.Angles(0, math.rad(site.yaw), 0), 1, nil)
	-- кольцо стены из сегментов разной высоты: одна сторона обрушена
	local n = 14
	for i = 0, n - 1 do
		local a = i / n * 360
		local s = k.sub(0, 0, 0, 0, a, 0)
		local broken = math.abs(((a + 180) % 360) - 180)
		local h = math.max(2.5, 17 - broken * 0.085 + rng:NextNumber(-2, 2))
		if broken > 150 then
			h = rng:NextNumber(1.5, 3)
		end
		Kit.solid(s.box(3.3, h, 1.8, 0, h / 2, -6.2, Kit.vary(C.stone, rng, 0.07), Mat.Stone))
		if h > 9 then
			Kit.noShadow(s.box(1.0, 2.2, 0.4, 0, h * 0.6, -7.0, C.dark, Mat.Slate)) -- бойница
		end
		if rng:NextNumber() < 0.5 then
			local w, y = rng:NextNumber(2, 5), rng:NextNumber(2, 4)
			if not green(parent, "Green_Ivy", s.origin * CFrame.new(0, 0, -7.5), Vector3.new(4.2, math.min(h + 0.6, w * 2.2), 1.2)) then
				Kit.noShadow(s.box(2.6, w, 0.2, 0, y, -7.15, C.moss, Mat.Grass)) -- плющ
			end
		end
	end
	k.tube(11, 0.5, 0, 0.6, 0, C.stoneDark, Mat.Stone)
	-- упавшие блоки и балка
	for _ = 1, 9 do
		local a = math.rad(rng:NextNumber(110, 250))
		local r = rng:NextNumber(7, 14)
		local s = rng:NextNumber(1.2, 2.6)
		k.box(s * 1.5, s, s, math.sin(a) * r, s * 0.35, -math.cos(a) * r, Kit.vary(C.stone, rng, 0.08), Mat.Stone,
			rng:NextNumber(-20, 20), rng:NextNumber(0, 180), rng:NextNumber(-20, 20))
	end
	k.tube(0.8, 9, 2, 3, 1, C.woodDark, Mat.Wood, 62, 30, 0)
	k.tube(0.8, 7, -2, 1.2, 3, C.woodDark, Mat.Wood, 84, -50, 0)
	-- гнездо на вершине
	Kit.noShadow(k.tube(2.6, 0.7, 0, 17.4, -6.2, C.bark, Mat.Wood))
end

------------------------------------------------------------------
-- Пшеничное поле с пугалом
------------------------------------------------------------------
local function field(parent, Geo, site, rng)
	local yawCF = CFrame.Angles(0, math.rad(site.yaw), 0)
	local function at(dx, dz, yaw)
		local p = CFrame.new(site.x, 0, site.z) * yawCF * CFrame.new(dx, 0, dz)
		return Kit.new(parent, CFrame.new(p.X, Geo.heightAt(p.X, p.Z), p.Z) * yawCF * CFrame.Angles(0, math.rad(yaw or 0), 0), 1, nil)
	end
	-- грядки пшеницы повторяют рельеф: каждая из трёх кусков
	for row = -5, 5 do
		for seg = -3, 2 do
			local k = at(row * 2.3 + rng:NextNumber(-0.15, 0.15), seg * 4.1 + 2.05)
			local tall = rng:NextNumber(1.5, 2.0)
			if green(parent, "Green_Grass", k.origin * CFrame.new(0, -0.15, 0) * CFrame.Angles(0, (row + seg) % 2 * math.pi, 0), Vector3.new(2.7, tall + 0.9, 5)) then
				continue
			end
			Kit.noShadow(k.box(1.2, tall, 4.3, 0, tall / 2 - 0.5, 0, Kit.vary(rgb(176, 150, 70), rng, 0.07), Mat.Grass, 0, 0, rng:NextNumber(-4, 4)))
			Kit.noShadow(k.box(1.5, 0.45, 4.3, 0, tall - 0.3, 0, Kit.vary(rgb(226, 196, 104), rng, 0.06), Mat.Grass, 0, 0, rng:NextNumber(-6, 6)))
		end
	end
	-- пугало
	local k = at(3.4, -2)
	if not HDModels.prop(k, "Scarecrow", rng) then
		k.box(0.3, 7, 0.3, 0, 3.5, 0, C.woodDark, Mat.Wood)
		k.box(5, 0.3, 0.3, 0, 5.2, 0, C.woodDark, Mat.Wood)
		k.box(2.0, 2.4, 0.8, 0, 4.4, 0, rgb(120, 70, 60), Mat.Fabric)
		Kit.noShadow(k.box(1.0, 1.6, 0.5, -1.9, 4.9, 0, rgb(120, 70, 60), Mat.Fabric, 0, 0, 80))
		Kit.noShadow(k.box(1.0, 1.6, 0.5, 1.9, 4.9, 0, rgb(120, 70, 60), Mat.Fabric, 0, 0, -80))
		k.ball(1.5, 0, 6.5, 0, C.cloth, Mat.Fabric)
		k.tube(2.6, 0.15, 0, 7.1, 0, C.hay, Mat.Fabric)
		Kit.noShadow(k.tube(1.3, 0.9, 0, 7.5, 0, C.hay, Mat.Fabric))
	end
	-- тюки сена и изгородь по краю
	for i = 1, 4 do
		local b = at(-16 + rng:NextNumber(-1, 1), -10 + i * 5.5, rng:NextNumber(0, 180))
		if not HDModels.prop(b, "HayBale", rng) then
			b.tube(3.2, 3.6, 0, 1.6, 0, Kit.vary(C.hay, rng, 0.06), Mat.Grass, 0, 0, 90)
			Kit.noShadow(b.tube(3.3, 0.3, 0.8, 1.6, 0, C.rope, Mat.Fabric, 0, 0, 90))
		end
	end
	for _, e in ipairs({ -1, 1 }) do
		for i = -3, 3 do
			local f = at(i * 4.4, e * 14.5)
			f.box(0.4, 2.6, 0.4, -2.2, 1.3, 0, C.woodDark, Mat.Wood)
			Kit.noShadow(f.box(4.4, 0.25, 0.25, 0, 2.0, 0, C.wood, Mat.Wood, 0, 0, rng:NextNumber(-3, 3)))
			Kit.noShadow(f.box(4.4, 0.25, 0.25, 0, 1.1, 0, C.wood, Mat.Wood, 0, 0, rng:NextNumber(-3, 3)))
		end
	end
end

------------------------------------------------------------------
-- Верстовые камни, придорожные святилища, камни с пеной в реке
------------------------------------------------------------------
local function roadside(parent, Geo, Config, rng)
	local Map = Config.Map
	local side = Map.RoadWidth / 2
	for lane = 1, 3 do
		local rx = Geo.riverX(Map.LaneOffset[lane])
		local i = 0
		for x = -150, 150, 50 do
			i += 1
			if math.abs(x - rx) > Map.RiverHalf + 16 and math.abs(math.abs(x) - Map.OuterTowerX) > 12 then
				local e = (i % 2 == 0) and -1 or 1
				local z = Geo.laneZ(lane, x) + e * (side + 3.4)
				local k = Kit.new(parent, CFrame.new(x, Geo.heightAt(x, z) - 0.3, z) * CFrame.Angles(0, math.rad(rng:NextNumber(-12, 12)), 0), 1, nil)
				if HDModels.prop(k, "Milestone", rng) then
					continue
				end
				Kit.solid(k.box(1.5, 2.6, 0.9, 0, 1.3, 0, C.stoneLight, Mat.Stone, rng:NextNumber(-4, 4), 0, rng:NextNumber(-4, 4)))
				Kit.noShadow(k.tube(1.5, 0.9, 0, 2.6, 0, C.stoneLight, Mat.Stone, 90, 0, 0))
				Kit.noShadow(k.box(0.8, 0.5, 0.1, 0, 1.9, -e * 0.48, C.stoneDark, Mat.Slate))
			end
		end
	end
	-- святилища у средней дороги, по одному на сторону
	for _, f in ipairs({ -1, 1 }) do
		local x, z = f * 42, (side + 6) * f
		local k = Kit.new(parent, CFrame.new(x, Geo.heightAt(x, z) - 0.3, z) * CFrame.Angles(0, math.rad(f == 1 and 180 or 0), 0), 1, nil)
		if HDModels.prop(k, "Shrine", nil) then
			continue
		end
		Kit.solid(k.box(3.4, 1.0, 3.0, 0, 0.5, 0, C.stoneDark, Mat.Stone))
		Kit.solid(k.box(2.4, 3.6, 2.0, 0, 2.8, 0.2, C.stone, Mat.Stone))
		k.box(1.4, 1.8, 0.6, 0, 3.1, -0.75, C.dark, Mat.Slate) -- ниша
		local candle = Kit.noShadow(k.tube(0.25, 0.7, 0, 2.7, -0.8, C.white, Mat.Smooth))
		Castle.flame(k, 0, 3.2, -0.8, 0.28)
		candle.CastShadow = false
		k.box(3.4, 0.3, 3.0, -0.9, 5.2, 0.1, C.roofDark, Mat.Shingles, 0, 0, 30)
		k.box(3.4, 0.3, 3.0, 0.9, 5.2, 0.1, C.roofDark, Mat.Shingles, 0, 0, -30)
		for i = -1, 1 do
			Kit.noShadow(k.ball(0.5, i * 0.9, 1.25, -1.2, (i == 0) and rgb(230, 200, 90) or rgb(214, 96, 96), Mat.Smooth)) -- подношения
		end
	end
	-- валуны в русле, вокруг них пена
	for z = -Map.HalfZ + 14, Map.HalfZ - 14, 23 do
		local laneD = math.min(math.abs(z - Map.LaneOffset[1]), math.abs(z), math.abs(z - Map.LaneOffset[3]))
		if laneD > 20 then
			local x = Geo.riverX(z) + rng:NextNumber(-6, 6)
			local s = rng:NextNumber(3, 5.5)
			local k = Kit.new(parent, CFrame.new(x, Map.WaterLevel, z) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), 1, nil)
			Kit.solid(k.box(s, s * 0.8, s * 0.9, 0, -s * 0.12, 0, rgb(104, 106, 104), Mat.Rock, rng:NextNumber(-12, 12), 0, rng:NextNumber(-12, 12)))
			k.ball(s * 0.6, s * 0.5, -s * 0.1, s * 0.3, rgb(92, 94, 94), Mat.Rock)
			local foam = Kit.noShadow(k.tube(s * 1.7, 0.1, 0, 0.06, 0, C.white, Mat.Smooth))
			foam.Transparency = 0.55
			Kit.noShadow(k.box(s * 0.6, 0.2, s * 0.5, 0, s * 0.3, 0, C.moss, Mat.Grass, 0, rng:NextNumber(0, 180), 0))
		end
	end
	-- пена у опор мостов
	for lane = 1, 3 do
		local z0 = Map.LaneOffset[lane]
		local rx = Geo.riverX(z0)
		for _, dx in ipairs({ -1, 1 }) do
			local k = Kit.new(parent, CFrame.new(rx + dx * (Map.RiverHalf + 9) * 0.45, Map.WaterLevel + 0.06, z0), 1, nil)
			local foam = Kit.noShadow(k.box(6.5, 0.1, Map.RoadWidth + 9, 0, 0, 0, C.white, Mat.Smooth))
			foam.Transparency = 0.6
		end
	end
end

------------------------------------------------------------------
-- Места и сборка
------------------------------------------------------------------

-- Свободно ли место радиуса r: не на арене кэмпа и не на другом приметном месте. busy — список { x, z, r }
local function apart(busy, x, z, r)
	for _, b in ipairs(busy) do
		if (x - b.x) ^ 2 + (z - b.z) ^ 2 < (r + b.r) ^ 2 then
			return false
		end
	end
	return true
end

-- Ищет рядом с точкой (x0, z0) самое ровное место под площадку радиуса r, в стороне от дорог, реки, замков и busy
local function findFlat(Geo, Config, x0, z0, r, search, busy)
	local Map = Config.Map
	local best, bestScore = nil, math.huge
	for dx = -search, search, 4 do
		for dz = -search, search, 4 do
			local x, z = x0 + dx, z0 + dz
			local laneD = Geo.laneDist(x, z)
			local riverD = math.abs(x - Geo.riverX(z))
			if laneD > r + 12 and riverD > Map.RiverHalf + r + 8 and not Geo.inCastle(x, z, r + 16)
				and apart(busy, x, z, r) and math.abs(x) < Map.HalfX - 12 and math.abs(z) < Map.HalfZ - 6 then
				local h = Geo.heightAt(x, z)
				local rough = 0
				for i = 0, 5 do
					local a = i * math.pi / 3
					rough = math.max(rough, math.abs(Geo.heightAt(x + math.cos(a) * r, z + math.sin(a) * r) - h))
				end
				local score = rough + (math.abs(dx) + math.abs(dz)) * 0.04
				if score < bestScore then
					best, bestScore = { x = x, z = z, h = h, r = r }, score
				end
			end
		end
	end
	return best
end

-- Список мест: считается один раз, по нему же природа оставляет поляны
function Landmarks.sites(Geo, Config)
	local Map = Config.Map
	local list = {}
	local busy = {}
	for _, c in ipairs(GrassRules.camps(Config)) do
		table.insert(busy, { x = c.x, z = c.z, r = 14 }) -- арена кэмпа остаётся пустой
	end
	local function add(kind, site, extra)
		if site then
			site.kind = kind
			for key, value in pairs(extra or {}) do
				site[key] = value
			end
			table.insert(list, site)
			table.insert(busy, site)
		end
	end
	-- Самый низкий берег реки между дорогами: e = 1 восточный, -1 западный
	local function lowBank(zFrom, zTo, e)
		local bestZ, bestH = zFrom, math.huge
		for z = zFrom, zTo, 2 do
			local x = Geo.riverX(z) + e * (Map.RiverHalf + 15)
			local h = Geo.heightAt(x, z)
			if h < bestH and apart(busy, x, z, 16) then
				bestZ, bestH = z, h
			end
		end
		return bestZ
	end
	-- водяная мельница на восточном берегу, причал на западном
	local zm = lowBank(34, 96, 1)
	local xm = Geo.riverX(zm) + Map.RiverHalf + 10 -- колесо (на 8 стадов западнее дома) попадает в воду
	add("watermill", { x = xm, z = zm, h = math.clamp(Geo.heightAt(xm + 2, zm), 0.5, 3), r = 18 }, { yaw = 0 })
	local zp = lowBank(-96, -34, -1)
	local xp = Geo.riverX(zp) - Map.RiverHalf - 3
	add("pier", { x = xp, z = zp, h = 0, r = 13 }, { yaw = -90 })
	add("windmill", findFlat(Geo, Config, -128, -68, 9, 44, busy), { yaw = 100, speed = 0.5 })
	add("windmill", findFlat(Geo, Config, 128, 68, 9, 44, busy), { yaw = -80, speed = -0.45 })
	add("camp", findFlat(Geo, Config, -112, 52, 17, 44, busy), { side = 1 })
	add("camp", findFlat(Geo, Config, 112, -52, 17, 44, busy), { side = 2 })
	add("circle", findFlat(Geo, Config, -58, -66, 14, 44, busy))
	add("ruin", findFlat(Geo, Config, 62, -66, 11, 44, busy), { yaw = 40 })
	add("field", findFlat(Geo, Config, 62, 70, 18, 44, busy), { yaw = 0 })
	return list
end

function Landmarks.build(parent, Geo, Config, sites)
	local folder = Instance.new("Folder")
	folder.Name = "Landmarks"
	folder.Parent = parent
	local rng = Random.new(4242)
	for _, site in ipairs(sites) do
		if site.kind == "watermill" then
			watermill(folder, Geo, Config, site, rng)
		elseif site.kind == "pier" then
			pier(folder, Geo, Config, site, rng)
		elseif site.kind == "windmill" then
			windmill(folder, site, rng, site.speed)
		elseif site.kind == "camp" then
			camp(folder, Geo, site, site.side, rng)
		elseif site.kind == "circle" then
			stoneCircle(folder, Geo, site, rng)
		elseif site.kind == "ruin" then
			ruin(folder, Geo, site, rng)
		elseif site.kind == "field" then
			field(folder, Geo, site, rng)
		end
	end
	roadside(folder, Geo, Config, rng)
	return folder
end

return Landmarks
