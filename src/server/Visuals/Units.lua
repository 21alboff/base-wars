-- ModuleScript "Units" -> Visuals
-- Модели юнитов: копейщик, стрелок, всадник, осадная катапульта с расчётом.
-- Цвет ткани показывает команду, силуэт — класс, богатство снаряжения — ранг:
--   I рекрут: простая одежда; II ветеран: нагрудник и плюмаж; III элита: плащ и золотая отделка;
--   IV легенда: золочёные доспехи и светящееся оружие.

local Kit = require(script.Parent.Kit)
local C, Mat = Kit.C, Kit.Mat

local Units = {}

local function glowLight(part, color, range)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 1.4
	light.Parent = part
end

-- Человек ростом около 5 стадов. o: tunic, sleeve, trousers, dy (сдвиг верха для всадника), seated,
-- armR / armL (наклон рук вперёд в градусах).
local function body(k, o)
	local dy = o.dy or 0
	local trousers = o.trousers or C.clothDark
	if o.seated then
		for _, e in ipairs({ -1, 1 }) do
			k.box(0.55, 1.5, 0.65, e * 0.92, 1.45 + dy, -0.25, trousers, Mat.Fabric, 28, 0, e * -10)
			k.box(0.6, 0.55, 1.0, e * 1.0, 0.75 + dy, -0.75, C.leatherDark, Mat.Leather)
			Kit.noShadow(k.box(0.7, 0.1, 0.5, e * 1.0, 0.45 + dy, -0.75, C.iron, Mat.Metal)) -- стремя
		end
	else
		for _, e in ipairs({ -1, 1 }) do
			local leg = k.joint(e == 1 and "LegR" or "LegL", e * 0.38, 2.1, 0) -- ось в бедре
			leg.box(0.58, 1.6, 0.62, e * 0.38, 1.3, 0, trousers, Mat.Fabric)
			leg.box(0.64, 0.6, 1.0, e * 0.38, 0.3, -0.1, C.leatherDark, Mat.Leather)
			Kit.noShadow(leg.box(0.66, 0.16, 0.66, e * 0.38, 0.75, 0, C.leather, Mat.Leather))
		end
	end
	k.box(1.5, 0.36, 0.82, 0, 2.2 + dy, 0, C.leather, Mat.Leather) -- пояс
	Kit.noShadow(k.box(0.3, 0.3, 0.1, 0, 2.2 + dy, -0.43, C.brass, Mat.Metal))
	k.box(1.55, 1.5, 0.85, 0, 3.1 + dy, 0, o.tunic, Mat.Fabric)
	k.box(2.1, 0.36, 0.9, 0, 3.72 + dy, 0, o.tunic, Mat.Fabric)
	local sleeve = o.sleeve or o.tunic
	local arms = {}
	for _, e in ipairs({ -1, 1 }) do
		local rx = (e == 1) and (o.armR or 12) or (o.armL or 12)
		local hand = (e == 1) and "R" or "L"
		local shoulder = k.joint("Arm" .. hand, e * 1.02, 3.75 + dy, 0) -- ось в плече
		arms[hand] = shoulder -- оружие и щит крепятся к руке и двигаются вместе с ней
		local a = shoulder.sub(e * 1.02, 3.75 + dy, 0, rx, 0, e * 4)
		a.box(0.44, 0.9, 0.5, 0, -0.45, 0, sleeve, Mat.Fabric)
		a.box(0.4, 0.75, 0.44, 0, -1.2, 0, o.bracer or sleeve, o.bracer and Mat.Leather or Mat.Fabric)
		Kit.noShadow(a.ball(0.4, 0, -1.7, 0, C.skin, Mat.Smooth))
	end
	Kit.noShadow(k.tube(0.42, 0.3, 0, 3.98 + dy, 0, C.skin, Mat.Smooth))
	-- голову раса может строить по-своему (череп, морда ящера, борода); центр головы на высоте 4.5
	if Kit.Shape.unitHead then
		Kit.Shape.unitHead(k, dy, o)
	else
		k.ball(0.96, 0, 4.5 + dy, 0, C.skin, Mat.Smooth)
		Kit.noShadow(k.box(0.1, 0.12, 0.06, -0.19, 4.58 + dy, -0.45, C.dark, Mat.Smooth))
		Kit.noShadow(k.box(0.1, 0.12, 0.06, 0.19, 4.58 + dy, -0.45, C.dark, Mat.Smooth))
	end
	if Kit.Shape.unitExtra then
		Kit.Shape.unitExtra(k, dy, o) -- хвост, борода поверх доспеха и прочее
	end
	return arms
end

-- Шлем-шапель с наносником
local function helmet(k, dy, metal, plume)
	k.tube(1.02, 0.5, 0, 4.84 + dy, 0, metal, Mat.Metal)
	Kit.noShadow(k.ball(0.9, 0, 4.95 + dy, 0, metal, Mat.Metal))
	k.tube(1.36, 0.1, 0, 4.66 + dy, 0, metal, Mat.Metal)
	Kit.noShadow(k.box(0.13, 0.5, 0.1, 0, 4.48 + dy, -0.5, metal, Mat.Metal))
	if plume then
		k.box(0.16, 0.55, 1.0, 0, 5.55 + dy, 0.05, plume, Mat.Fabric)
		Kit.noShadow(k.box(0.16, 0.4, 0.4, 0, 5.3 + dy, 0.6, plume, Mat.Fabric))
	end
end

-- Меч в ножнах на левом бедре
local function sheathedSword(k, dy, gold)
	local s = k.sub(-0.9, 2.2 + dy, 0.1, -28, 0, 0)
	Kit.noShadow(s.box(0.2, 1.9, 0.3, 0, -0.9, 0, C.leatherDark, Mat.Leather))
	Kit.noShadow(s.box(0.7, 0.12, 0.2, 0, 0.1, 0, gold and C.gold or C.steel, Mat.Metal))
	Kit.noShadow(s.box(0.16, 0.5, 0.16, 0, 0.4, 0, C.leather, Mat.Leather))
	Kit.noShadow(s.ball(0.24, 0, 0.7, 0, gold and C.gold or C.steel, Mat.Metal))
end

local function cape(k, dy, color, long, trim)
	local len = long and 3.0 or 2.2
	k.box(1.6, len, 0.1, 0, 3.75 + dy - len / 2, 0.56, color, Mat.Fabric, 7, 0, 0)
	if trim then
		Kit.noShadow(k.box(1.6, 0.2, 0.12, 0, 3.8 + dy - len, 0.75, C.gold, Mat.Fabric, 7, 0, 0))
		Kit.noShadow(k.ball(0.26, -0.6, 3.85 + dy, -0.42, C.gold, Mat.Metal))
		Kit.noShadow(k.ball(0.26, 0.6, 3.85 + dy, -0.42, C.gold, Mat.Metal))
	end
end

------------------------------------------------------------------
-- Копейщик
------------------------------------------------------------------
local function spear(k, team, teamLight, teamDark, rank, militia)
	local metal = (rank >= 4) and C.gold or C.steel
	if militia then
		-- Ополченец: рубаха, соломенная шляпа и вилы
		local arms = body(k, { tunic = C.cloth, trousers = C.leather, armR = 40 })
		k.tube(1.7, 0.12, 0, 4.9, 0, C.hay, Mat.Fabric)
		k.tube(0.9, 0.5, 0, 5.1, 0, C.hay, Mat.Fabric)
		Kit.noShadow(k.box(0.3, 1.2, 0.08, 0, 3.0, -0.45, team, Mat.Fabric, 0, 0, 30)) -- повязка
		local f = arms.R.sub(1.1, 2.3, -0.6, -72, 0, 0)
		f.tube(0.14, 5.6, 0, 1.4, 0, C.wood, Mat.Wood)
		f.box(0.9, 0.1, 0.1, 0, 4.2, 0, C.iron, Mat.Metal)
		for _, x in ipairs({ -0.4, 0, 0.4 }) do
			Kit.noShadow(f.box(0.08, 0.9, 0.08, x, 4.65, 0, C.iron, Mat.Metal))
		end
		return
	end

	local arms = body(k, { tunic = team, trousers = C.clothDark, sleeve = C.steelDark, armR = 42, armL = 30, bracer = C.leather })
	k.box(1.62, 0.55, 0.9, 0, 2.05, 0, C.steelDark, Mat.Metal) -- кольчужная юбка
	-- накидка с гербом
	Kit.noShadow(k.box(1.0, 1.9, 0.08, 0, 2.85, -0.46, team, Mat.Fabric))
	Kit.noShadow(k.box(0.46, 0.46, 0.1, 0, 3.2, -0.5, teamLight, Mat.Fabric, 0, 0, 45))
	Kit.noShadow(k.box(1.0, 1.9, 0.08, 0, 2.85, 0.46, team, Mat.Fabric))
	if rank >= 2 then
		k.box(1.64, 0.9, 0.2, 0, 3.35, -0.4, metal, Mat.Metal) -- нагрудник
		for _, e in ipairs({ -1, 1 }) do
			k.ball(0.74, e * 1.06, 3.82, 0, metal, Mat.Metal)
			Kit.noShadow(k.box(0.5, 0.2, 0.6, e * 1.1, 3.5, 0, (rank >= 3) and C.gold or C.steelDark, Mat.Metal))
		end
	else
		for _, e in ipairs({ -1, 1 }) do
			k.box(0.6, 0.3, 0.7, e * 1.05, 3.85, 0, C.leather, Mat.Leather)
		end
	end
	helmet(k, 0, metal, rank >= 2 and ((rank >= 3) and teamLight or team) or nil)
	sheathedSword(k, 0, rank >= 3)
	if rank >= 3 then
		cape(k, 0, teamDark, rank >= 4, true)
	end

	-- щит на левой руке
	local sh = arms.L.sub(-1.25, 2.9, -0.75, 0, 12, 0)
	if rank >= 3 then
		sh.box(1.7, 2.0, 0.16, 0, 0.3, 0, team, Mat.Smooth) -- каплевидный
		sh.box(1.2, 0.9, 0.16, 0, -1.0, 0, team, Mat.Smooth)
		Kit.noShadow(sh.box(0.6, 0.6, 0.16, 0, -1.55, 0, team, Mat.Smooth, 0, 0, 45))
		Kit.noShadow(sh.box(1.82, 0.16, 0.2, 0, 1.3, 0, C.gold, Mat.Metal))
		Kit.noShadow(sh.box(0.2, 2.6, 0.2, 0, 0, -0.02, C.gold, Mat.Metal))
		Kit.noShadow(sh.box(1.5, 0.2, 0.2, 0, 0.5, -0.02, C.gold, Mat.Metal))
	else
		sh.tube(2.0, 0.14, 0, 0, 0.03, C.steelDark, Mat.Metal, 90, 0, 0)
		sh.tube(1.8, 0.18, 0, 0, 0, team, Mat.Smooth, 90, 0, 0)
		Kit.noShadow(sh.box(0.7, 0.7, 0.2, 0, 0, -0.02, teamLight, Mat.Smooth, 0, 0, 45))
		Kit.noShadow(sh.ball(0.42, 0, 0, -0.14, C.steel, Mat.Metal))
	end

	-- копьё в правой руке, остриём вперёд и вверх
	local sp = arms.R.sub(1.12, 2.35, -1.0, -68, 0, 0)
	sp.tube(0.15, 7.4, 0, 1.3, 0, C.wood, Mat.Wood)
	Kit.noShadow(sp.tube(0.24, 0.3, 0, 4.9, 0, metal, Mat.Metal))
	local tip = Kit.noShadow(sp.box(0.3, 1.0, 0.1, 0, 5.55, 0, (rank >= 4) and C.glow or C.steel, (rank >= 4) and Mat.Neon or Mat.Metal))
	Kit.noShadow(sp.box(0.16, 0.4, 0.1, 0, 6.2, 0, (rank >= 4) and C.glow or C.steel, (rank >= 4) and Mat.Neon or Mat.Metal))
	if rank >= 3 then
		Kit.noShadow(sp.box(0.06, 0.55, 1.1, 0, 4.3, 0.6, team, Mat.Fabric)) -- флажок
	end
	if rank >= 4 then
		glowLight(tip, Color3.fromRGB(255, 210, 120), 10)
	end
end

------------------------------------------------------------------
-- Стрелок
------------------------------------------------------------------
local function archer(k, team, teamLight, teamDark, rank)
	local green = Color3.fromRGB(64, 78, 48)
	local arms = body(k, { tunic = C.leather, trousers = green, sleeve = C.cloth, armL = 62, armR = 20, bracer = C.leatherDark })
	-- куртка со шнуровкой и перевязь цвета команды
	k.box(1.62, 1.2, 0.9, 0, 3.0, 0, C.leather, Mat.Leather)
	for i = 0, 2 do
		Kit.noShadow(k.box(0.4, 0.06, 0.06, 0, 2.7 + i * 0.3, -0.47, C.rope, Mat.Fabric))
	end
	Kit.noShadow(k.box(0.34, 2.1, 0.1, 0, 3.1, -0.48, team, Mat.Fabric, 0, 0, 38))
	Kit.noShadow(k.box(0.5, 0.6, 0.4, 0.75, 2.0, -0.2, C.leatherDark, Mat.Leather)) -- поясная сумка
	-- капюшон и плащ
	k.ball(1.14, 0, 4.6, 0.14, teamDark, Mat.Fabric)
	k.box(1.3, 0.6, 0.6, 0, 3.98, 0.3, teamDark, Mat.Fabric)
	Kit.noShadow(k.box(0.5, 0.4, 0.3, 0, 5.15, 0.45, teamDark, Mat.Fabric, 30, 0, 0))
	cape(k, 0, teamDark, rank >= 3, rank >= 3)
	if rank >= 2 then
		Kit.noShadow(k.box(0.08, 0.9, 0.3, 0.5, 5.2, 0.1, C.white, Mat.Fabric, -20, 0, -15)) -- перо
		k.ball(0.66, 1.05, 3.85, 0, C.leatherDark, Mat.Leather)
	end
	if rank >= 4 then
		Kit.noShadow(k.box(0.9, 0.34, 0.1, 0, 4.3, -0.44, teamDark, Mat.Fabric)) -- платок на лице
		Kit.noShadow(k.tube(1.2, 0.1, 0, 4.9, 0.1, C.gold, Mat.Metal, 20, 0, 0))
	end

	-- колчан со стрелами за спиной
	local q = k.sub(0.35, 3.3, 0.72, 0, 0, -22)
	q.tube(0.5, 1.7, 0, 0, 0, C.leatherDark, Mat.Leather)
	Kit.noShadow(q.tube(0.54, 0.14, 0, 0.6, 0, (rank >= 3) and C.gold or C.leather, Mat.Leather))
	for _, p in ipairs({ { -0.12, 0.1 }, { 0.12, -0.08 }, { 0, 0.14 }, { 0.1, 0.1 } }) do
		Kit.noShadow(q.tube(0.05, 0.9, p[1], 1.2, p[2], C.woodLight, Mat.Wood))
		Kit.noShadow(q.box(0.18, 0.3, 0.04, p[1], 1.55, p[2], (rank >= 3) and team or C.white, Mat.Fabric))
	end

	-- длинный лук в вытянутой левой руке
	local bow = arms.L.sub(-1.1, 3.15, -1.55, 0, 0, 0)
	local wood = (rank >= 4) and C.gold or ((rank >= 3) and C.woodDark or C.wood)
	bow.box(0.16, 1.0, 0.18, 0, 0, 0, C.leather, Mat.Leather)
	bow.box(0.13, 1.5, 0.14, 0, 1.15, 0.2, wood, Mat.Wood, 17, 0, 0)
	bow.box(0.13, 1.5, 0.14, 0, -1.15, 0.2, wood, Mat.Wood, -17, 0, 0)
	Kit.noShadow(bow.box(0.11, 0.7, 0.12, 0, 2.1, 0.55, wood, Mat.Wood, 34, 0, 0))
	Kit.noShadow(bow.box(0.11, 0.7, 0.12, 0, -2.1, 0.55, wood, Mat.Wood, -34, 0, 0))
	local string = Kit.noShadow(bow.box(0.04, 4.7, 0.04, 0, 0, 0.76, (rank >= 4) and C.glow or C.white, (rank >= 4) and Mat.Neon or Mat.Fabric))
	if rank >= 4 then
		glowLight(string, Color3.fromRGB(255, 220, 140), 9)
	end
	-- стрела на тетиве
	Kit.noShadow(bow.tube(0.06, 2.6, 0, 0.1, -0.4, C.woodLight, Mat.Wood, 90, 0, 0)).Name = "Ammo" -- клиент прячет на время выстрела
	Kit.noShadow(bow.box(0.14, 0.14, 0.3, 0, 0.1, -1.8, C.steel, Mat.Metal)).Name = "Ammo"
end

------------------------------------------------------------------
-- Всадник
------------------------------------------------------------------
local function cavalry(k, team, teamLight, teamDark, rank)
	local metal = (rank >= 4) and C.gold or C.steel
	local coat = (rank >= 3) and C.horseGrey or C.horse
	local dark = C.horseDark

	-- скакун: раса может посадить всадника на своего зверя (баран, олень, кабан, ящер); седло на высоте около 4
	local customMount = Kit.Shape.mount ~= nil
	local head
	if customMount then
		Kit.Shape.mount(k, team, teamLight, teamDark, rank)
	else
		-- конь
		k.box(1.5, 1.6, 3.4, 0, 3.0, 0, coat, Mat.Smooth)
		k.ball(1.75, 0, 3.1, -1.55, coat, Mat.Smooth)
		k.ball(1.8, 0, 3.15, 1.5, coat, Mat.Smooth)
		local headJoint = k.joint("HorseHead", 0, 3.5, -1.9) -- шея и голова кивают на скаку
		local neck = headJoint.sub(0, 3.5, -1.9, -34, 0, 0)
		neck.box(0.85, 2.0, 1.1, 0, 0.9, 0, coat, Mat.Smooth)
		neck.box(0.22, 1.9, 0.5, 0, 1.0, 0.62, dark, Mat.Fabric) -- грива
		head = headJoint.sub(0, 5.15, -3.05, -24, 0, 0)
		head.box(0.75, 0.85, 1.5, 0, 0, -0.3, coat, Mat.Smooth)
		head.box(0.6, 0.62, 0.55, 0, -0.08, -1.2, coat:Lerp(dark, 0.45), Mat.Smooth)
		Kit.noShadow(head.box(0.14, 0.4, 0.18, -0.26, 0.6, 0.3, coat, Mat.Smooth))
		Kit.noShadow(head.box(0.14, 0.4, 0.18, 0.26, 0.6, 0.3, coat, Mat.Smooth))
		Kit.noShadow(head.box(0.08, 0.14, 0.14, -0.39, 0.15, -0.3, C.dark, Mat.Smooth))
		Kit.noShadow(head.box(0.08, 0.14, 0.14, 0.39, 0.15, -0.3, C.dark, Mat.Smooth))
		Kit.noShadow(head.box(0.2, 0.5, 0.4, 0, 0.5, 0.0, dark, Mat.Fabric)) -- чёлка
		-- уздечка и поводья
		Kit.noShadow(head.box(0.8, 0.1, 0.12, 0, -0.1, -0.85, C.leatherDark, Mat.Leather))
		Kit.noShadow(head.box(0.8, 0.9, 0.08, 0, 0, 0.1, C.leatherDark, Mat.Leather))
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(k.box(0.06, 0.08, 2.9, e * 0.5, 4.75, -1.5, C.leatherDark, Mat.Leather, 12, 0, 0))
		end
		for _, e in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1.35, 1.4 }) do
				local front = z < 0
				local bend = (front and e == 1) and -24 or 0 -- одна передняя нога в шаге
				local hip = k.joint("Horse" .. (front and "F" or "B") .. (e == 1 and "R" or "L"), e * 0.5, 2.5, z)
				local leg = hip.sub(e * 0.5, 2.5, z, bend, 0, 0)
				leg.box(0.55, 1.3, 0.6, 0, -0.55, 0, coat, Mat.Smooth)
				leg.box(0.38, 1.25, 0.42, 0, -1.75, bend ~= 0 and 0.25 or 0, coat:Lerp(dark, 0.3), Mat.Smooth, -bend * 1.4, 0, 0)
				Kit.noShadow(leg.box(0.48, 0.32, 0.52, 0, -2.38, bend ~= 0 and 0.55 or 0, dark, Mat.Smooth, -bend * 1.4, 0, 0))
			end
		end
		local tail = k.joint("Tail", 0, 3.6, 2.35).sub(0, 3.6, 2.35, 24, 0, 0)
		tail.box(0.32, 1.9, 0.34, 0, -0.9, 0, dark, Mat.Fabric)
		Kit.noShadow(tail.box(0.4, 0.8, 0.42, 0, -1.9, 0, dark, Mat.Fabric))

	end

	-- попона цвета команды, седло
	k.box(1.62, 0.14, 2.2, 0, 3.86, 0.1, team, Mat.Fabric)
	for _, e in ipairs({ -1, 1 }) do
		k.box(0.08, 1.35, 3.0, e * 0.8, 3.05, 0.1, team, Mat.Fabric)
		Kit.noShadow(k.box(0.1, 0.2, 3.0, e * 0.81, 2.42, 0.1, C.gold, Mat.Fabric))
		Kit.noShadow(k.box(0.1, 0.5, 0.5, e * 0.82, 3.2, 0.9, teamLight, Mat.Fabric, 45, 0, 0))
	end
	k.box(1.1, 0.34, 1.4, 0, 4.05, 0.1, C.leatherDark, Mat.Leather)
	Kit.noShadow(k.box(0.9, 0.5, 0.25, 0, 4.25, 0.8, C.leatherDark, Mat.Leather))
	Kit.noShadow(k.box(0.5, 0.45, 0.25, 0, 4.25, -0.6, C.leatherDark, Mat.Leather))
	if rank >= 3 and not customMount then
		-- конский доспех: налобник и нагрудник
		head.box(0.82, 0.3, 1.3, 0, 0.42, -0.4, metal, Mat.Metal)
		k.box(1.7, 1.1, 0.3, 0, 3.2, -2.35, metal, Mat.Metal)
		k.box(1.66, 0.5, 1.2, 0, 3.96, 1.6, metal, Mat.Metal)
		Kit.noShadow(k.box(0.5, 0.5, 0.32, 0, 3.3, -2.5, team, Mat.Smooth, 0, 0, 45))
	end

	-- всадник
	local dy = 1.95
	local arms = body(k, { tunic = team, trousers = C.clothDark, sleeve = C.steelDark, dy = dy, seated = true, armR = 50, armL = 35, bracer = C.steelDark })
	k.box(1.64, 1.1, 0.95, 0, 3.25 + dy, 0, metal, Mat.Metal) -- кираса
	Kit.noShadow(k.box(0.5, 0.5, 0.1, 0, 3.3 + dy, -0.5, team, Mat.Smooth, 0, 0, 45))
	for _, e in ipairs({ -1, 1 }) do
		k.ball(0.78, e * 1.06, 3.82 + dy, 0, metal, Mat.Metal)
	end
	if rank >= 2 then
		-- закрытый шлем с плюмажем
		k.tube(1.06, 1.0, 0, 4.6 + dy, 0, metal, Mat.Metal)
		Kit.noShadow(k.ball(1.02, 0, 5.0 + dy, 0, metal, Mat.Metal))
		Kit.noShadow(k.box(0.7, 0.1, 0.1, 0, 4.62 + dy, -0.5, C.dark, Mat.Smooth))
		Kit.noShadow(k.box(0.1, 0.5, 0.1, 0, 4.4 + dy, -0.52, C.dark, Mat.Smooth))
		k.box(0.18, 0.9, 1.3, 0, 5.75 + dy, 0.25, (rank >= 3) and teamLight or team, Mat.Fabric, 14, 0, 0)
	else
		helmet(k, dy, metal, nil)
	end
	if rank >= 3 then
		cape(k, dy, teamDark, true, true)
	end
	sheathedSword(k, dy, rank >= 3)
	-- щит и пика
	local sh = arms.L.sub(-1.3, 3.0 + dy, -0.5, 0, 20, 0)
	sh.box(1.5, 1.7, 0.16, 0, 0.25, 0, team, Mat.Smooth)
	sh.box(1.0, 0.8, 0.16, 0, -0.9, 0, team, Mat.Smooth)
	Kit.noShadow(sh.box(1.62, 0.16, 0.2, 0, 1.1, 0, metal, Mat.Metal))
	Kit.noShadow(sh.box(0.6, 0.6, 0.2, 0, 0.2, -0.02, teamLight, Mat.Smooth, 0, 0, 45))
	local lance = arms.R.sub(1.15, 2.6 + dy, -0.9, -82, 0, 0)
	lance.tube(0.18, 9, 0, 1.6, 0, C.wood, Mat.Wood)
	Kit.noShadow(lance.tube(0.5, 0.5, 0, -0.4, 0, metal, Mat.Metal)) -- гарда
	local tip = Kit.noShadow(lance.box(0.3, 1.1, 0.12, 0, 6.6, 0, (rank >= 4) and C.glow or C.steel, (rank >= 4) and Mat.Neon or Mat.Metal))
	Kit.noShadow(lance.box(0.06, 0.6, 1.4, 0, 5.4, 0.75, team, Mat.Fabric))
	Kit.noShadow(lance.box(0.06, 0.3, 0.6, 0, 5.4, 1.7, teamLight, Mat.Fabric))
	if rank >= 4 then
		glowLight(tip, Color3.fromRGB(255, 210, 120), 12)
	end
end

------------------------------------------------------------------
-- Осадная катапульта с расчётом
------------------------------------------------------------------
local function wheel(k0, x, y, z, index)
	local k = k0.joint("Wheel" .. index, x, y, z) -- колёса крутятся на ходу
	k.tube(2.5, 0.42, x, y, z, C.woodDark, Mat.Wood, 0, 0, 90)
	Kit.noShadow(k.tube(2.1, 0.46, x, y, z, C.wood, Mat.Planks, 0, 0, 90))
	Kit.noShadow(k.tube(0.7, 0.7, x, y, z, C.iron, Mat.Metal, 0, 0, 90))
	for i = 0, 3 do
		Kit.noShadow(k.box(0.5, 2.3, 0.16, x, y, z, C.woodDark, Mat.Wood, i * 45, 0, 0))
	end
end

local function siege(k, team, teamLight, teamDark, rank)
	-- свою осадную машину раса строит целиком; расчёт у ворота остаётся общим
	if Kit.Shape.siegeMachine then
		Kit.Shape.siegeMachine(k, team, teamLight, teamDark, rank)
		local crew = k.sub(-2.9, 0, 2.6, 0, 150, 0, 0.92)
		body(crew, { tunic = team, trousers = C.clothDark, armR = 55, armL = 55 })
		Kit.noShadow(crew.box(1.6, 1.3, 0.1, 0, 2.9, -0.45, C.leather, Mat.Leather))
		return
	end
	local metal = (rank >= 4) and C.gold or C.iron
	-- рама
	for _, e in ipairs({ -1, 1 }) do
		k.box(0.55, 0.55, 6.6, e * 1.55, 1.6, 0, C.wood, Mat.Wood)
		Kit.noShadow(k.box(0.6, 0.6, 0.4, e * 1.55, 1.6, -3.2, metal, Mat.Metal))
		Kit.noShadow(k.box(0.6, 0.6, 0.4, e * 1.55, 1.6, 3.2, metal, Mat.Metal))
	end
	for _, z in ipairs({ -2.9, -0.4, 2.9 }) do
		k.box(3.7, 0.5, 0.55, 0, 1.6, z, C.woodDark, Mat.Wood)
	end
	k.box(2.6, 0.2, 5.4, 0, 1.25, 0, C.woodLight, Mat.Planks)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -2.1, 2.1 }) do
			wheel(k, e * 2.1, 1.25, z, (e == 1 and 1 or 3) + (z > 0 and 1 or 0))
		end
	end
	k.tube(0.3, 4.4, 0, 1.25, -2.1, C.iron, Mat.Metal, 0, 0, 90)
	k.tube(0.3, 4.4, 0, 1.25, 2.1, C.iron, Mat.Metal, 0, 0, 90)
	-- стойки с укосинами и перекладина-упор
	for _, e in ipairs({ -1, 1 }) do
		k.box(0.5, 3.5, 0.5, e * 1.25, 3.4, -0.6, C.wood, Mat.Wood)
		k.box(0.36, 3.6, 0.36, e * 1.25, 2.95, 0.75, C.woodDark, Mat.Wood, 38, 0, 0)
		k.box(0.36, 2.6, 0.36, e * 1.25, 2.7, -1.6, C.woodDark, Mat.Wood, -34, 0, 0)
		if rank >= 2 then
			Kit.noShadow(k.box(0.56, 0.3, 0.56, e * 1.25, 4.4, -0.6, metal, Mat.Metal))
			Kit.noShadow(k.box(0.56, 0.3, 0.56, e * 1.25, 2.4, -0.6, metal, Mat.Metal))
		end
	end
	k.tube(0.5, 3.1, 0, 5.0, -0.6, C.woodDark, Mat.Wood, 0, 0, 90)
	k.tube(0.8, 1.2, 0, 5.0, -0.6, C.rope, Mat.Fabric, 0, 0, 90) -- обмотка упора
	-- торсион из канатов и взведённый рычаг с ковшом
	k.tube(0.95, 3.0, 0, 2.2, -0.4, C.rope, Mat.Fabric, 0, 0, 90)
	local arm = k.joint("Catapult", 0, 2.2, -0.4).sub(0, 2.2, -0.4, 68, 0, 0)
	arm.box(0.42, 5.4, 0.42, 0, 2.6, 0, C.wood, Mat.Wood)
	if rank >= 2 then
		Kit.noShadow(arm.box(0.48, 0.3, 0.48, 0, 1.2, 0, metal, Mat.Metal))
		Kit.noShadow(arm.box(0.48, 0.3, 0.48, 0, 3.6, 0, metal, Mat.Metal))
	end
	arm.box(1.2, 0.3, 1.2, 0, 5.45, -0.1, C.woodDark, Mat.Wood)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(arm.box(0.14, 0.2, 1.2, e * 0.55, 5.45, -0.42, C.woodDark, Mat.Wood))
	end
	local stoneMat = (rank >= 4) and Mat.Neon or Mat.Slate
	local shot = arm.ball(1.0, 0, 5.45, -0.72, (rank >= 4) and C.fire or C.stoneDark, stoneMat)
	shot.Name = "Ammo" -- после броска клиент прячет ядро, пока рычаг взводится
	if rank >= 4 then
		glowLight(shot, Color3.fromRGB(255, 160, 70), 14)
		local fire = Instance.new("Fire")
		fire.Size = 3
		fire.Heat = 5
		fire.Parent = shot
	end
	-- ворот с рукоятями и канат к рычагу
	k.tube(0.5, 3.6, 0, 2.1, 2.9, C.woodDark, Mat.Wood, 0, 0, 90)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.14, 1.5, 0.14, e * 1.95, 2.1, 2.9, C.wood, Mat.Wood, 40, 0, 0))
		Kit.noShadow(k.box(0.14, 1.5, 0.14, e * 1.95, 2.1, 2.9, C.wood, Mat.Wood, -50, 0, 0))
	end
	Kit.noShadow(k.tube(0.7, 1.0, 0, 2.1, 2.9, C.rope, Mat.Fabric, 0, 0, 90))
	Kit.noShadow(k.box(0.08, 0.08, 1.9, 0, 3.1, 3.4, C.rope, Mat.Fabric, -62, 0, 0))
	-- щиты команды на бортах и флаг
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs((rank >= 2) and { -1.2, 0.8 } or { -0.2 }) do
			k.tube(1.5, 0.16, e * 1.9, 2.5, z, team, Mat.Smooth, 0, 0, 90)
			Kit.noShadow(k.tube(0.5, 0.22, e * 1.9, 2.5, z, C.steel, Mat.Metal, 0, 0, 90))
		end
	end
	k.tube(0.18, 3.4, -1.25, 6.4, -0.6, C.woodDark, Mat.Wood)
	k.box(0.08, 1.1, 1.7, -1.25, 7.4, 0.3, team, Mat.Fabric)
	Kit.noShadow(k.box(0.1, 0.5, 0.5, -1.25, 7.4, 0.3, teamLight, Mat.Fabric, 45, 0, 0))
	-- запас ядер в корзине
	k.box(1.3, 0.7, 1.3, 0.6, 1.7, -2.2, C.rope, Mat.Fabric)
	for _, p in ipairs({ { 0.35, -2.4 }, { 0.85, -2.0 }, { 0.6, -2.25 } }) do
		Kit.noShadow(k.ball(0.7, p[1], 2.25 + (p[1] == 0.6 and 0.5 or 0), p[2], C.stoneDark, Mat.Slate))
	end
	if rank >= 3 then
		-- мантелет: дощатый щит спереди
		k.box(4.4, 3.4, 0.3, 0, 3.0, -3.7, C.wood, Mat.Planks, -8, 0, 0)
		Kit.noShadow(k.box(4.5, 0.4, 0.34, 0, 4.2, -3.9, metal, Mat.Metal, -8, 0, 0))
		Kit.noShadow(k.box(4.5, 0.4, 0.34, 0, 2.0, -3.6, metal, Mat.Metal, -8, 0, 0))
		Kit.noShadow(k.box(1.3, 1.3, 0.34, 0, 3.1, -3.78, team, Mat.Smooth, -8, 0, 45))
	end
	if Kit.Shape.siegeExtra then
		Kit.Shape.siegeExtra(k, team, teamLight, teamDark, rank, arm)
	end
	-- расчёт: воин у ворота
	local crew = k.sub(-2.9, 0, 2.6, 0, 150, 0, 0.92)
	body(crew, { tunic = team, trousers = C.clothDark, armR = 55, armL = 55 })
	crew.tube(1.0, 0.35, 0, 4.9, 0, C.leather, Mat.Leather)
	Kit.noShadow(crew.box(1.6, 1.3, 0.1, 0, 2.9, -0.45, C.leather, Mat.Leather)) -- фартук
end

local BUILDERS = { Spear = spear, Archer = archer, Cavalry = cavalry, Siege = siege }

-- Общие части для моделей рас (RaceTemple и другие строят свои классы из тех же деталей)
Units.body = body
Units.cape = cape
Units.glowLight = glowLight

-- Собирает модель юнита. Возвращает невидимую корневую деталь (на ней висит полоска здоровья) и модель.
-- builders — свои модели расы по классам (необязательно); чего в них нет, строится общей моделью.
function Units.build(e, rootCFrame, parent, Config, builders)
	local cls = Config.Classes[e.class]
	local scale = e.size[2] / cls.size[2]
	local model = Instance.new("Model")
	model.Name = e.isMilitia and "Militia" or (e.class .. e.rank)

	local root = Kit.newPart(model, Vector3.new(e.size[1], e.size[2], e.size[3]), rootCFrame, C.white)
	root.Name = "Root"
	root.Transparency = 1
	model.PrimaryPart = root

	local team, light, dark = Kit.Team[e.side], Kit.TeamLight[e.side], Kit.TeamDark[e.side]
	local origin = rootCFrame * CFrame.new(0, -e.size[2] / 2, 0)
	-- Всё тело висит на суставе Body: клиент качает его на ходу, подаёт вперёд при ударе и роняет при гибели
	local k = Kit.new(model, origin, scale, root).joint("Body", 0, 0, 0)
	model:SetAttribute("Cls", e.class) -- по классу клиент выбирает анимацию
	local build = (builders and builders[e.class]) or BUILDERS[e.class]
	build(k, team, light, dark, e.rank, e.isMilitia)
	if Kit.Shape.aura and not e.isMilitia then
		Kit.Shape.aura(k, e.class, e.rank) -- «аура» старших рангов, если раса её рисует
	end

	model.Parent = parent
	return root, model
end

return Units
