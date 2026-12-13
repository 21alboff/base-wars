-- ModuleScript "RaceUnits" -> Visuals
-- Чем юниты рас отличаются от людей: голова, детали тела, скакун всадников и осадная машина.
-- Units вызывает эти узлы через Kit.Shape (unitHead, unitExtra, mount, siegeMachine, siegeExtra),
-- оружие, доспех и цвета команды остаются общими, а их цвета и материалы уже подменены палитрой расы.
-- Человек ростом около 5 стадов, центр головы на высоте 4.5 + dy, лицо смотрит в -Z.
-- Скакун: корпус на высоте около 3, седло около 4, морда в -Z, длина от -3 до +2.5.

local Kit = require(script.Parent.Kit)
local C, Mat = Kit.C, Kit.Mat

local RaceUnits = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function glow(part, color, range)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 1.2
	light.Parent = part
end

local function eyes(k, y, z, spread, size, color, material)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(size, size * 1.1, 0.06, e * spread, y, z, color or C.dark, material or Mat.Smooth))
	end
end

-- Нога зверя из двух частей. bend наклоняет ногу вперёд (шаг).
local function leg(k, x, y, z, upper, lower, d, color, hoof, bend, jointName)
	local l = (jointName and k.joint(jointName, x, y, z) or k).sub(x, y, z, bend or 0, 0, 0)
	l.box(d, upper, d * 1.1, 0, -upper / 2, 0, color, Mat.Smooth)
	l.box(d * 0.72, lower, d * 0.8, 0, -upper - lower / 2 + 0.1, 0, color, Mat.Smooth, -(bend or 0) * 1.2, 0, 0)
	Kit.noShadow(l.box(d * 0.85, 0.3, d * 0.9, 0, -upper - lower + 0.1, (bend or 0) ~= 0 and 0.2 or 0, hoof, Mat.Smooth))
end

-- Четыре ноги в шаге: одна передняя поднята
local function fourLegs(k, halfX, frontZ, backZ, y, upper, lower, d, color, hoof)
	for _, e in ipairs({ -1, 1 }) do
		local s = (e == 1) and "R" or "L"
		leg(k, e * halfX, y, frontZ, upper, lower, d, color, hoof, (e == 1) and -22 or 0, "HorseF" .. s)
		leg(k, e * halfX, y, backZ, upper, lower, d, color, hoof, 0, "HorseB" .. s)
	end
end

------------------------------------------------------------------
-- Подгорные кланы: бородачи с крупным носом, наездники на баранах, паровая пушка
------------------------------------------------------------------
local Deepforge = {}

function Deepforge.unitHead(k, dy, o)
	k.ball(1.0, 0, 4.5 + dy, 0, C.skin, Mat.Smooth)
	eyes(k, 4.62 + dy, -0.47, 0.2, 0.11)
	Kit.noShadow(k.box(0.7, 0.14, 0.2, 0, 4.78 + dy, -0.44, C.hair, Mat.Fabric)) -- брови
	Kit.noShadow(k.ball(0.42, 0, 4.42 + dy, -0.5, C.skin:Lerp(rgb(200, 90, 80), 0.25), Mat.Smooth)) -- нос
	-- борода ступенями до пояса, усы
	Kit.noShadow(k.box(1.0, 0.7, 0.5, 0, 4.15 + dy, -0.32, C.hair, Mat.Fabric))
	Kit.noShadow(k.box(0.9, 0.8, 0.3, 0, 3.55 + dy, -0.5, C.hair, Mat.Fabric))
	Kit.noShadow(k.box(0.6, 0.7, 0.26, 0, 2.9 + dy, -0.53, C.hair, Mat.Fabric))
	Kit.noShadow(k.box(0.3, 0.4, 0.22, 0, 2.45 + dy, -0.54, C.hair, Mat.Fabric))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.5, 0.18, 0.2, e * 0.3, 4.28 + dy, -0.56, C.hair, Mat.Fabric, 0, 0, e * -18))
		Kit.noShadow(k.box(0.16, 0.16, 0.16, e * 0.1, 2.95 + dy, -0.68, C.gold, Mat.Metal)) -- бусины в бороде
	end
end

function Deepforge.mount(k, team, teamLight, teamDark, rank)
	-- боевой баран: кудлатое руно, короткие ноги, закрученные рога
	local wool = rgb(214, 204, 186)
	local face = rgb(70, 60, 56)
	k.box(1.7, 1.5, 3.2, 0, 3.0, 0, wool, Mat.Fabric)
	for _, p in ipairs({ { 0, 3.5, -1.0, 1.8 }, { 0, 3.5, 1.0, 1.8 }, { -0.6, 2.8, 0, 1.4 }, { 0.6, 2.8, 0, 1.4 }, { 0, 3.2, 1.7, 1.6 }, { 0, 3.1, -1.7, 1.6 } }) do
		Kit.noShadow(k.ball(p[4], p[1], p[2], p[3], wool, Mat.Fabric))
	end
	fourLegs(k, 0.55, -1.2, 1.2, 2.4, 1.0, 1.2, 0.5, face, C.dark)
	local head = k.sub(0, 3.6, -2.4, -10, 0, 0)
	head.box(0.85, 0.9, 1.3, 0, 0, -0.3, face, Mat.Smooth)
	Kit.noShadow(head.ball(1.0, 0, 0.35, 0.1, wool, Mat.Fabric))
	eyes(head, 0.15, -0.6, 0.44, 0.12, rgb(230, 190, 60), Mat.Smooth)
	for _, e in ipairs({ -1, 1 }) do
		-- рог: дуга из отрезков вокруг уха
		for i = 0, 6 do
			local a = math.rad(i * 50)
			local r = 0.45 - i * 0.02
			Kit.noShadow(head.tube(0.32 - i * 0.025, 0.42, e * (0.55 + i * 0.03), 0.3 + math.sin(a) * r, 0.1 + math.cos(a) * r,
				(rank >= 4) and C.gold or rgb(196, 170, 120), Mat.Smooth, math.deg(a), 0, 0))
		end
	end
	if rank >= 3 then
		Kit.noShadow(head.box(0.9, 0.3, 1.0, 0, 0.5, -0.4, C.steel, Mat.Metal)) -- налобник
		k.box(1.8, 1.0, 0.3, 0, 3.2, -1.95, C.steel, Mat.Metal)
	end
	Kit.noShadow(k.ball(0.7, 0, 3.3, 2.0, wool, Mat.Fabric)) -- хвостик
end

function Deepforge.siegeMachine(k, team, teamLight, teamDark, rank)
	local metal = (rank >= 4) and C.gold or C.steel
	-- лафет на четырёх колёсах
	k.box(3.0, 0.6, 5.6, 0, 1.5, 0, C.woodDark, Mat.Wood)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.8, 1.8 }) do
			k.tube(2.0, 0.5, e * 1.75, 1.0, z, C.iron, Mat.Metal, 0, 0, 90)
			Kit.noShadow(k.tube(0.8, 0.6, e * 1.75, 1.0, z, metal, Mat.Metal, 0, 0, 90))
		end
	end
	-- медный ствол, поднятый вперёд
	local barrel = k.sub(0, 2.6, -0.6, -18, 0, 0)
	barrel.tube(1.5, 4.6, 0, 0, -1.6, metal, Mat.Metal, 90, 0, 0)
	Kit.noShadow(barrel.tube(1.9, 0.5, 0, 0, -3.8, metal, Mat.Metal, 90, 0, 0))
	Kit.noShadow(barrel.tube(1.8, 0.4, 0, 0, -0.4, C.iron, Mat.Metal, 90, 0, 0))
	Kit.noShadow(barrel.tube(1.0, 0.1, 0, 0, -4.06, C.dark, Mat.Smooth, 90, 0, 0))
	-- котёл с топкой и трубой
	k.tube(1.9, 2.2, 0, 3.0, 1.8, C.iron, Mat.Metal)
	Kit.noShadow(k.tube(2.0, 0.3, 0, 3.6, 1.8, metal, Mat.Metal))
	Kit.noShadow(k.tube(2.0, 0.3, 0, 2.3, 1.8, metal, Mat.Metal))
	local fire = Kit.noShadow(k.box(0.9, 0.6, 0.1, 0, 2.5, 2.76, C.fire, Mat.Neon))
	glow(fire, C.fire, 8)
	k.tube(0.5, 2.0, 0.5, 5.0, 2.0, C.iron, Mat.Metal)
	local top = Kit.noShadow(k.tube(0.7, 0.3, 0.5, 6.0, 2.0, metal, Mat.Metal))
	local smoke = Instance.new("Smoke")
	smoke.Color = rgb(200, 200, 200)
	smoke.Size = 0.8
	smoke.Opacity = 0.15
	smoke.RiseVelocity = 4
	smoke.Parent = top
	-- трубы от котла к стволу и щит команды
	Kit.noShadow(k.box(0.3, 0.3, 1.6, -0.6, 2.9, 0.6, metal, Mat.Metal))
	k.tube(1.4, 0.16, 1.6, 2.4, -1.4, team, Mat.Smooth, 0, 0, 90)
	Kit.noShadow(k.tube(0.5, 0.2, 1.65, 2.4, -1.4, metal, Mat.Metal, 0, 0, 90))
	if rank >= 3 then
		k.box(3.4, 2.0, 0.3, 0, 2.6, -2.9, C.iron, Mat.Metal, -10, 0, 0)
		Kit.noShadow(k.box(1.0, 1.0, 0.34, 0, 2.7, -3.05, team, Mat.Smooth, -10, 0, 45))
	end
end

------------------------------------------------------------------
-- Лесной народ: острые уши и длинные волосы, всадники на оленях, древень-метатель
------------------------------------------------------------------
local Sylvan = {}

function Sylvan.unitHead(k, dy, o)
	k.ball(0.92, 0, 4.52 + dy, 0, C.skin, Mat.Smooth)
	eyes(k, 4.6 + dy, -0.44, 0.18, 0.1, rgb(60, 120, 70))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.1, 0.62, 0.22, e * 0.5, 4.75 + dy, 0.02, C.skin, Mat.Smooth, 0, 0, e * -38)) -- острое ухо
	end
	-- длинные волосы до лопаток
	Kit.noShadow(k.box(0.9, 1.3, 0.3, 0, 4.2 + dy, 0.38, C.hair, Mat.Fabric))
	Kit.noShadow(k.box(0.94, 0.3, 0.9, 0, 4.92 + dy, 0.05, C.hair, Mat.Fabric))
end

function Sylvan.unitExtra(k, dy, o)
	-- наплечники из листьев
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.75, 0.16, 0.9, e * 1.05, 3.98 + dy, 0, C.moss, Mat.Leaf, 0, 0, e * -20))
		Kit.noShadow(k.box(0.6, 0.14, 0.7, e * 1.2, 3.8 + dy, -0.1, C.moss:Lerp(C.dark, 0.15), Mat.Leaf, 0, 0, e * -32))
	end
end

function Sylvan.mount(k, team, teamLight, teamDark, rank)
	-- олень: стройный корпус, длинные ноги, ветвистые рога
	local coat = rgb(170, 120, 74)
	local belly = rgb(230, 214, 186)
	k.box(1.3, 1.4, 3.3, 0, 3.2, 0, coat, Mat.Smooth)
	k.ball(1.5, 0, 3.3, -1.5, coat, Mat.Smooth)
	k.ball(1.5, 0, 3.3, 1.5, coat, Mat.Smooth)
	Kit.noShadow(k.box(1.0, 0.3, 2.6, 0, 2.5, 0, belly, Mat.Smooth))
	Kit.noShadow(k.ball(1.1, 0, 3.4, 2.1, belly, Mat.Smooth)) -- белое «зеркало»
	fourLegs(k, 0.45, -1.3, 1.4, 2.7, 1.3, 1.4, 0.4, coat, C.dark)
	local neck = k.sub(0, 3.7, -1.9, -28, 0, 0)
	neck.box(0.7, 2.0, 0.9, 0, 0.9, 0, coat, Mat.Smooth)
	local head = k.sub(0, 5.3, -2.85, -20, 0, 0)
	head.box(0.65, 0.7, 1.3, 0, 0, -0.25, coat, Mat.Smooth)
	Kit.noShadow(head.box(0.4, 0.4, 0.3, 0, -0.1, -0.95, C.dark, Mat.Smooth))
	eyes(head, 0.15, -0.3, 0.34, 0.12)
	local antler = (rank >= 4) and C.gold or rgb(226, 214, 186)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(head.box(0.14, 0.45, 0.3, e * 0.35, 0.45, 0.2, coat, Mat.Smooth, 0, 0, e * -50)) -- ухо
		local a = head.sub(e * 0.22, 0.4, 0.05, -15, 0, e * -25)
		Kit.noShadow(a.box(0.16, 1.8, 0.16, 0, 0.9, 0, antler, Mat.Smooth))
		Kit.noShadow(a.box(0.13, 0.8, 0.13, e * 0.25, 1.1, -0.2, antler, Mat.Smooth, -40, 0, e * -30))
		Kit.noShadow(a.box(0.13, 0.7, 0.13, e * 0.15, 1.6, 0.2, antler, Mat.Smooth, 40, 0, e * -20))
		Kit.noShadow(a.box(0.12, 0.6, 0.12, e * 0.3, 1.9, -0.1, antler, Mat.Smooth, 0, 0, e * -45))
	end
	if rank >= 3 then
		-- венок из листьев на шее
		Kit.noShadow(neck.tube(1.1, 0.35, 0, 0.4, 0, C.moss, Mat.Leaf))
		local bloom = Kit.noShadow(neck.ball(0.4, 0, 0.4, -0.55, C.glow, Mat.Neon))
		if rank >= 4 then
			glow(bloom, C.glow, 8)
		end
	end
	Kit.noShadow(k.box(0.3, 0.5, 0.2, 0, 3.8, 2.3, belly, Mat.Smooth, 30, 0, 0)) -- хвостик
end

function Sylvan.siegeMachine(k, team, teamLight, teamDark, rank)
	-- древень-метатель: живое дерево на корнях-лапах, ветвь-рычаг с валуном в листьях
	local bark = C.bark
	for i = 0, 5 do
		local s = k.sub(0, 0, 0.4, 0, i * 60 + 30, 0)
		Kit.noShadow(s.box(0.7, 0.7, 2.4, 0, 0.35, -1.4, bark, Mat.Wood, 12, 0, 0)) -- корни
	end
	k.tube(2.6, 1.8, 0, 1.0, 0.4, bark, Mat.Wood)
	k.tube(2.1, 3.2, 0, 3.4, 0.4, bark, Mat.Wood)
	k.tube(1.7, 1.6, 0, 5.6, 0.5, bark, Mat.Wood)
	-- лицо в коре
	for _, e in ipairs({ -1, 1 }) do
		local eye = Kit.noShadow(k.box(0.36, 0.26, 0.1, e * 0.42, 3.9, -0.64, C.glow, Mat.Neon))
		if e == 1 and rank >= 2 then
			glow(eye, C.glow, 8)
		end
		Kit.noShadow(k.box(0.6, 0.2, 0.2, e * 0.42, 4.2, -0.62, C.barkDark, Mat.Wood, 0, 0, e * 15))
	end
	Kit.noShadow(k.box(0.7, 0.3, 0.1, 0, 3.3, -0.66, C.barkDark, Mat.Wood))
	-- крона
	for _, p in ipairs({ { 0, 6.9, 0.6, 2.4 }, { -0.9, 6.4, 1.0, 1.7 }, { 0.9, 6.5, 0.2, 1.8 }, { 0, 7.6, 0.4, 1.5 } }) do
		Kit.noShadow(k.ball(p[4], p[1], p[2], p[3], C.moss, Mat.Leaf))
	end
	-- ветвь-рычаг, взведённая назад, с валуном в чаше листьев
	local arm = k.sub(0.9, 4.6, 0.6, 58, 0, -10)
	arm.tube(0.55, 4.6, 0, 2.2, 0, bark, Mat.Wood)
	Kit.noShadow(arm.ball(1.4, 0, 4.6, 0, C.moss, Mat.Leaf))
	arm.ball(1.1, 0, 4.9, -0.4, (rank >= 4) and C.glow or C.stoneDark, (rank >= 4) and Mat.Neon or Mat.Slate)
	-- ветвь с флагом команды
	local fb = k.sub(-0.8, 5.4, 0.5, 0, 0, 30)
	fb.tube(0.25, 2.6, 0, 1.3, 0, bark, Mat.Wood)
	Kit.noShadow(fb.box(0.08, 1.1, 1.6, 0, 2.1, 0.8, team, Mat.Fabric))
	if rank >= 3 then
		for i = 0, 2 do
			Kit.noShadow(k.ball(0.5, math.cos(i * 2.1) * 1.2, 2.2 + i * 0.9, 0.4 + math.sin(i * 2.1) * 1.2, rgb(240, 200, 220), Mat.Smooth))
		end
	end
end

------------------------------------------------------------------
-- Костяной легион: черепа с зелёным огнём в глазницах, костяные кони, катапульта с черепами
------------------------------------------------------------------
local Bone = {}

function Bone.unitHead(k, dy, o)
	local bone = C.skin
	k.ball(0.94, 0, 4.56 + dy, 0, bone, Mat.Smooth)
	Kit.noShadow(k.box(0.62, 0.34, 0.6, 0, 4.12 + dy, -0.14, bone, Mat.Smooth)) -- челюсть
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.26, 0.26, 0.1, e * 0.19, 4.6 + dy, -0.44, C.dark, Mat.Smooth))
		Kit.noShadow(k.box(0.1, 0.1, 0.08, e * 0.19, 4.6 + dy, -0.48, C.glow, Mat.Neon))
	end
	Kit.noShadow(k.box(0.1, 0.14, 0.08, 0, 4.4 + dy, -0.46, C.dark, Mat.Smooth))
	for i = -2, 2 do
		Kit.noShadow(k.box(0.06, 0.12, 0.06, i * 0.1, 4.2 + dy, -0.45, C.dark, Mat.Smooth))
	end
end

function Bone.unitExtra(k, dy, o)
	-- позвоночник и рёбра сквозь рваную одежду на спине
	for i = 0, 3 do
		Kit.noShadow(k.box(1.3 - i * 0.1, 0.12, 0.1, 0, 3.55 - i * 0.28 + dy, 0.45, C.skin, Mat.Smooth))
	end
	Kit.noShadow(k.box(0.16, 1.3, 0.12, 0, 3.15 + dy, 0.47, C.skin, Mat.Smooth))
end

function Bone.mount(k, team, teamLight, teamDark, rank)
	-- костяной конь: хребет, рёбра, череп с огнём, призрачная грива
	local bone = rgb(222, 214, 192)
	k.box(0.3, 0.3, 4.0, 0, 3.75, 0, bone, Mat.Smooth) -- хребет
	for i = 0, 5 do
		local z = -1.4 + i * 0.5
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(k.box(0.12, 1.4, 0.16, e * 0.6, 3.15, z, bone, Mat.Smooth, 0, 0, e * 18))
		end
		Kit.noShadow(k.box(0.9, 0.12, 0.16, 0, 2.5, z, bone, Mat.Smooth))
	end
	k.box(1.2, 0.8, 1.0, 0, 3.3, 1.8, bone, Mat.Smooth) -- таз
	k.box(1.2, 0.9, 0.8, 0, 3.4, -1.8, bone, Mat.Smooth) -- лопатки
	fourLegs(k, 0.5, -1.7, 1.8, 2.9, 1.3, 1.5, 0.28, bone, C.iron)
	local neck = k.sub(0, 3.7, -2.0, -34, 0, 0)
	for i = 0, 3 do
		Kit.noShadow(neck.box(0.36, 0.42, 0.4, 0, 0.25 + i * 0.5, 0, bone, Mat.Smooth))
	end
	local head = k.sub(0, 5.4, -3.0, -24, 0, 0)
	head.box(0.7, 0.75, 1.5, 0, 0, -0.3, bone, Mat.Smooth)
	eyes(head, 0.15, -0.2, 0.37, 0.2, C.glow, Mat.Neon)
	local flame = Kit.noShadow(neck.box(0.12, 2.2, 0.5, 0, 1.0, 0.45, C.glow, Mat.Neon)) -- грива
	flame.Transparency = 0.35
	if rank >= 3 then
		glow(flame, C.glow, 10)
		Kit.noShadow(head.box(0.8, 0.3, 1.2, 0, 0.42, -0.4, C.iron, Mat.Metal))
	end
	local tail = k.sub(0, 3.7, 2.4, 30, 0, 0)
	for i = 0, 3 do
		Kit.noShadow(tail.box(0.2, 0.36, 0.2, 0, -0.2 - i * 0.4, 0, bone, Mat.Smooth))
	end
end

-- Катапульта остаётся общей, но вместо ядра череп и на раме костяные шипы
function Bone.siegeExtra(k, team, teamLight, teamDark, rank, arm)
	if arm then
		local s = arm.sub(0, 5.95, -0.72, 0, 0, 0)
		s.ball(1.15, 0, 0, 0, C.skin, Mat.Smooth)
		for _, e in ipairs({ -1, 1 }) do
			Kit.noShadow(s.box(0.3, 0.3, 0.1, e * 0.24, 0.05, -0.55, C.glow, Mat.Neon))
		end
	end
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -3.2, 3.2 }) do
			Kit.noShadow(k.box(0.22, 1.4, 0.22, e * 1.55, 2.4, z, C.skin, Mat.Smooth, z < 0 and -30 or 30, 0, 0))
		end
	end
end

------------------------------------------------------------------
-- Клыкастая орда: зелёные громилы с клыками, наездники на кабанах, таран-тотем
------------------------------------------------------------------
local Tusk = {}

function Tusk.unitHead(k, dy, o)
	k.ball(1.06, 0, 4.48 + dy, 0, C.skin, Mat.Smooth)
	Kit.noShadow(k.box(0.86, 0.42, 0.5, 0, 4.12 + dy, -0.28, C.skin, Mat.Smooth)) -- тяжёлая челюсть
	Kit.noShadow(k.box(0.86, 0.18, 0.24, 0, 4.76 + dy, -0.44, C.skin:Lerp(C.dark, 0.2), Mat.Smooth)) -- надбровье
	eyes(k, 4.6 + dy, -0.5, 0.2, 0.1, rgb(220, 60, 40), Mat.Neon)
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.12, 0.34, 0.12, e * 0.28, 4.4 + dy, -0.55, C.white, Mat.Smooth)) -- клыки
		Kit.noShadow(k.box(0.12, 0.4, 0.26, e * 0.56, 4.62 + dy, 0, C.skin, Mat.Smooth, 0, 0, e * -50)) -- ухо
	end
	Kit.noShadow(k.box(0.24, 0.3, 1.0, 0, 5.0 + dy, 0.05, C.hair, Mat.Fabric)) -- гребень волос
end

function Tusk.unitExtra(k, dy, o)
	-- шкура на плечах и охряная полоса раскраски
	Kit.noShadow(k.box(2.2, 0.4, 1.0, 0, 3.95 + dy, 0.02, C.cloth, Mat.Fabric))
	Kit.noShadow(k.box(0.5, 0.12, 0.08, 0, 4.48 + dy, -0.5, C.brass, Mat.Fabric))
end

function Tusk.mount(k, team, teamLight, teamDark, rank)
	-- боевой кабан: низкий массивный корпус, щетинистый гребень, клыки
	local hide = rgb(92, 66, 50)
	local snout = rgb(170, 120, 110)
	k.box(1.9, 1.7, 3.4, 0, 2.9, 0.2, hide, Mat.Fabric)
	k.ball(2.2, 0, 3.1, -1.0, hide, Mat.Fabric)
	k.ball(1.9, 0, 2.9, 1.5, hide, Mat.Fabric)
	for i = 0, 6 do
		Kit.noShadow(k.box(0.24, 0.6 - math.abs(i - 3) * 0.08, 0.36, 0, 4.15 - math.abs(i - 3) * 0.08, -1.5 + i * 0.5, C.hair, Mat.Fabric))
	end
	fourLegs(k, 0.62, -1.3, 1.5, 2.1, 0.9, 1.0, 0.55, hide, C.dark)
	local head = k.sub(0, 2.9, -2.5, 8, 0, 0)
	head.box(1.2, 1.1, 1.3, 0, 0, -0.1, hide, Mat.Fabric)
	head.box(0.8, 0.6, 0.6, 0, -0.2, -0.9, snout, Mat.Smooth)
	Kit.noShadow(head.box(0.5, 0.3, 0.06, 0, -0.15, -1.22, C.dark, Mat.Smooth))
	eyes(head, 0.3, -0.76, 0.35, 0.12, rgb(220, 60, 40), Mat.Neon)
	for _, e in ipairs({ -1, 1 }) do
		local t = head.sub(e * 0.45, -0.35, -0.85, -40, 0, e * -20)
		Kit.noShadow(t.box(0.18, 0.8, 0.18, 0, 0.35, 0, (rank >= 4) and C.gold or C.white, Mat.Smooth))
		Kit.noShadow(head.box(0.2, 0.5, 0.4, e * 0.6, 0.6, 0.2, hide, Mat.Fabric, 0, 0, e * -30)) -- ухо
	end
	if rank >= 3 then
		-- ржавые наплечные пластины с шипами
		for _, e in ipairs({ -1, 1 }) do
			k.box(0.2, 1.2, 2.0, e * 1.0, 3.2, -0.9, C.iron, Mat.Metal)
			Kit.noShadow(k.box(0.15, 0.6, 0.15, e * 1.15, 3.6, -0.9, C.steel, Mat.Metal, 0, 0, e * -60))
		end
	end
	Kit.noShadow(k.box(0.15, 0.8, 0.15, 0, 3.0, 2.5, hide, Mat.Fabric, 40, 0, 0))
end

function Tusk.siegeMachine(k, team, teamLight, teamDark, rank)
	local metal = (rank >= 4) and C.gold or C.iron
	-- таран-тотем: бревно с резной мордой кабана под навесом из шкур
	k.box(3.0, 0.5, 5.4, 0, 1.4, 0.2, C.woodDark, Mat.Wood)
	for _, e in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1.6, 1.8 }) do
			k.tube(2.2, 0.5, e * 1.7, 1.1, z, C.wood, Mat.Wood, 0, 0, 90)
			Kit.noShadow(k.tube(0.6, 0.6, e * 1.7, 1.1, z, metal, Mat.Metal, 0, 0, 90))
		end
		-- стойки навеса
		k.box(0.4, 3.4, 0.4, e * 1.3, 3.1, -1.4, C.wood, Mat.Wood)
		k.box(0.4, 3.4, 0.4, e * 1.3, 3.1, 2.0, C.wood, Mat.Wood)
	end
	-- навес из шкур скатом
	for _, e in ipairs({ -1, 1 }) do
		k.box(1.9, 0.2, 4.4, e * 0.75, 5.0, 0.3, C.roof, Mat.Leather, 0, 0, e * -28)
	end
	Kit.noShadow(k.box(0.3, 0.3, 4.6, 0, 5.45, 0.3, C.woodDark, Mat.Wood))
	-- бревно на цепях
	k.tube(1.1, 5.6, 0, 2.6, -0.6, C.wood, Mat.Wood, 90, 0, 0)
	for _, z in ipairs({ -1.2, 1.0 }) do
		Kit.noShadow(k.box(0.12, 2.2, 0.12, 0, 3.8, z, C.iron, Mat.Metal))
	end
	-- голова кабана с клыками на торце
	k.box(1.6, 1.5, 1.2, 0, 2.6, -3.7, metal, Mat.Metal)
	Kit.noShadow(k.box(1.0, 0.7, 0.6, 0, 2.4, -4.5, metal, Mat.Metal))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.22, 1.0, 0.22, e * 0.6, 2.6, -4.6, C.white, Mat.Smooth, -40, 0, e * -15))
		Kit.noShadow(k.box(0.24, 0.24, 0.1, e * 0.4, 3.0, -4.32, C.fire, Mat.Neon))
	end
	-- тотем с черепом и знаменем команды сзади
	k.tube(0.5, 4.0, 0, 3.4, 2.7, C.woodDark, Mat.Wood)
	Kit.noShadow(k.box(1.4, 1.6, 0.1, 0.8, 4.6, 2.7, team, Mat.Fabric))
	Kit.noShadow(k.ball(0.9, 0, 5.6, 2.7, C.plaster, Mat.Smooth))
end

------------------------------------------------------------------
-- Чешуйчатые племена: головы ящеров с гребнем и хвостом, всадники на двуногих ящерах
------------------------------------------------------------------
local Scaled = {}

function Scaled.unitHead(k, dy, o)
	k.ball(0.9, 0, 4.55 + dy, 0.05, C.skin, Mat.Smooth)
	k.box(0.6, 0.42, 0.8, 0, 4.4 + dy, -0.55, C.skin, Mat.Smooth) -- морда
	Kit.noShadow(k.box(0.56, 0.1, 0.7, 0, 4.2 + dy, -0.55, C.skin:Lerp(C.white, 0.35), Mat.Smooth))
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.06, 0.18, 0.2, e * 0.42, 4.68 + dy, -0.2, rgb(250, 210, 60), Mat.Neon)) -- глаза по бокам
		Kit.noShadow(k.box(0.06, 0.06, 0.06, e * 0.15, 4.52 + dy, -0.96, C.dark, Mat.Smooth)) -- ноздри
	end
	-- гребень
	for i = 0, 3 do
		Kit.noShadow(k.box(0.1, 0.5 - i * 0.08, 0.3, 0, 5.05 + dy - i * 0.12, 0.05 + i * 0.25, C.hair, Mat.Smooth, -20, 0, 0))
	end
end

function Scaled.unitExtra(k, dy, o)
	if o.seated then
		return
	end
	-- хвост, уходящий назад и вниз
	for i = 0, 4 do
		local d = 0.6 - i * 0.1
		Kit.noShadow(k.box(d, d, 0.7, 0, 1.9 - i * 0.32 + dy, 0.75 + i * 0.55, C.skin, Mat.Smooth, -24, 0, 0))
	end
end

function Scaled.mount(k, team, teamLight, teamDark, rank)
	-- двуногий ящер: корпус горизонтально, длинный хвост назад, голова на шее вперёд
	local scales = rgb(70, 130, 90)
	local belly = rgb(220, 200, 140)
	k.box(1.4, 1.5, 3.0, 0, 3.4, 0.3, scales, Mat.Smooth)
	k.ball(1.6, 0, 3.4, -1.1, scales, Mat.Smooth)
	Kit.noShadow(k.box(1.1, 0.3, 2.6, 0, 2.7, 0.2, belly, Mat.Smooth))
	-- мощные задние ноги
	for _, e in ipairs({ -1, 1 }) do
		local l = k.joint(e == 1 and "LegR" or "LegL", e * 0.7, 3.2, 0.9).sub(e * 0.7, 3.2, 0.9, (e == 1) and -18 or 10, 0, 0)
		l.box(0.7, 1.5, 1.1, 0, -0.6, 0, scales, Mat.Smooth)
		l.box(0.42, 1.4, 0.5, 0, -1.8, 0.35, scales, Mat.Smooth, 25, 0, 0)
		Kit.noShadow(l.box(0.5, 0.25, 1.1, 0, -2.55, 0.0, C.dark, Mat.Smooth))
	end
	-- хвост
	for i = 0, 5 do
		local d = 1.0 - i * 0.14
		Kit.noShadow(k.box(d, d, 0.9, 0, 3.5 - i * 0.12, 1.9 + i * 0.75, scales, Mat.Smooth, -6, 0, 0))
	end
	-- шея и голова с пастью
	local neck = k.sub(0, 3.8, -1.7, -40, 0, 0)
	neck.box(0.7, 1.8, 0.8, 0, 0.8, 0, scales, Mat.Smooth)
	local head = k.sub(0, 5.1, -2.65, 0, 0, 0)
	head.box(0.8, 0.6, 1.4, 0, 0.1, -0.35, scales, Mat.Smooth)
	head.box(0.7, 0.25, 1.1, 0, -0.32, -0.4, belly, Mat.Smooth, 10, 0, 0) -- нижняя челюсть
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(head.box(0.06, 0.16, 0.2, e * 0.42, 0.25, -0.1, rgb(250, 210, 60), Mat.Neon))
		for i = 0, 2 do
			Kit.noShadow(head.box(0.06, 0.14, 0.06, e * 0.3, -0.18, -0.9 + i * 0.28, C.white, Mat.Smooth))
		end
	end
	-- гребень из перьев цвета команды
	for i = 0, 3 do
		Kit.noShadow(head.box(0.1, 0.6 - i * 0.1, 0.3, 0, 0.6 - i * 0.05, 0.1 + i * 0.28, (i % 2 == 0) and team or C.hair, Mat.Fabric, -25, 0, 0))
	end
	-- маленькие передние лапы
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.22, 0.8, 0.22, e * 0.5, 2.9, -1.6, scales, Mat.Smooth, -30, 0, 0))
	end
	if rank >= 3 then
		Kit.noShadow(head.box(0.86, 0.2, 0.9, 0, 0.45, -0.3, C.gold, Mat.Metal)) -- золотая маска
	end
end

-- Катапульта остаётся общей: на рычаге солнечный диск, на раме нефритовые пластины
function Scaled.siegeExtra(k, team, teamLight, teamDark, rank, arm)
	if arm then
		Kit.noShadow(arm.tube(1.3, 0.2, 0, 2.6, 0.3, C.gold, Mat.Metal, 90, 0, 0))
	end
	for _, e in ipairs({ -1, 1 }) do
		Kit.noShadow(k.box(0.2, 1.0, 5.0, e * 1.85, 1.6, 0, C.roof, Mat.RoofTiles))
	end
end

RaceUnits.Deepforge = Deepforge
RaceUnits.Sylvan = Sylvan
RaceUnits.Bone = Bone
RaceUnits.Tusk = Tusk
RaceUnits.Scaled = Scaled

return RaceUnits
