-- ModuleScript "MidnightLand" -> Visuals.Homes
-- Локация расы Midnight: посреди пещеры (стены и свод — меши с породой NightRock) замок расы ровно из боя, за ним
-- пропасть с призраком-стражем и гигантские врата, вокруг замка кольцом семь зданий за печати. Модели лепят скрипты Blender (Night_*), картинки у них общие по группам.
-- Твёрдые детали лежат внутри заготовок: пока HD-модели нет, видны они, потом остаются невидимыми стенками.
-- Числа и места: Shared.HomeWorlds.MidnightHome, как всё устроено: docs/home-worlds.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local MidnightLand = {}

local rgb = Color3.fromRGB
local STONE, ROOF = rgb(92, 92, 128), rgb(74, 54, 132)
local TEAL, VIOLET, EMBER, COLD = rgb(70, 230, 210), rgb(160, 96, 255), rgb(255, 156, 72), rgb(120, 200, 255)
local MILD = rgb(176, 208, 255) -- фонари у входа: почти белые, чтобы не красить гоблина и героя

-- Габарит и середина каждой модели от её начала координат: ширина, высота, глубина, x, y, z (файлы *_shapes.json из Blender)
local SHAPES = {
	Gate = { 199.78, 247.76, 46.821, 0, 123.88, -10.88 },
	Keep = { 61.305, 93.84, 63.015, 0.463, 46.92, -0.392 },
	Crypt = { 24.039, 40.42, 26.708, -0.005, 20.21, -0.046 },
	Lab = { 29.158, 45.5, 25.78, 0.037, 22.75, 0.09 },
	BatTower = { 23.833, 81.52, 21.462, 0, 40.76, -1.185 },
	Thunder = { 28.172, 37.95, 28.507, -0, 18.975, -0.168 },
	Observatory = { 26.018, 49.4, 27.2, -0.469, 24.7, -0.2 },
	GateGlow = { 187.816, 195.743, 20.758, 0, 97.872, -11.529 },
	GateEyes = { 117.5, 50.092, 5.35, 0, 114.582, -30.175 },
	KeepGlow = { 11.009, 54.804, 0.955, 0, 28.602, -24.173 },
	KeepViolet = { 6.84, 6.84, 6.84, 20, 95.75, 20 },
	KeepEmber = { 55.499, 57.705, 54.499, 0.023, 34.103, 0.523 },
	CryptGlow = { 19.95, 11.528, 16.6, 0, 6.664, -0.25 },
	LabEmber = { 26.554, 17.794, 18.054, -0.35, 11.697, -0.1 },
	LabViolet = { 18.172, 38.575, 15.44, 3.214, 19.988, -1.17 },
	BatTowerEmber = { 13.09, 16.82, 14.33, 0, 9.01, -0.62 },
	ThunderViolet = { 11.318, 11.9, 10.764, 0, 42.15, -0 },
	ObservatoryGlow = { 20.463, 56.073, 19.071, -2.05, 28.637, -1.354 },
	GhostBody = { 92.38, 145.146, 64.391, 0.19, 66.427, -2.479 },
	GhostHead = { 34.227, 59.022, 31.992, 0.087, 142.511, 0.01 },
	GhostSword = { 36.176, 89.316, 6.475, 0.007, 50.956, -31.012 },
	GhostEyes = { 9.1, 2.152, 0.05, 0, 139.3, -7.6 },
	GhostRunes = { 2.109, 39.094, 0.05, 0, 44.5, -32.065 },
	Pumpkin = { 10.8, 10.948, 10.586, 0, 5.313, -0.008 },
	Tree = { 11.273, 26.881, 13.446, -0.596, 12.391, 2.042 },
	TreeB = { 11.327, 22.634, 16.44, -1.639, 10.317, 3.479 },
	Mushrooms = { 12.608, 11.19, 11.567, 0.699, 4.591, -0.139 },
	Crystal = { 12.281, 14.889, 11.293, -0.099, 6.018, 1.049 },
	Path = { 10, 1, 10, 0, -0.1, -0 },
	Lamp = { 6.65, 13.82, 2.5, 2.025, 6.91, -0 },
	Fence = { 8.76, 6.3, 0.34, 0, 3.15, -0 },
	Grave = { 4.42, 6, 2, 0, 2.6, -0 },
	GraveB = { 3.9, 7.975, 2, 0, 3.587, -0 },
	Rubble = { 7.601, 3.981, 8.176, 0.113, 0.923, 0.86 },
	Plot = { 31.2, 7.9, 31.2, 0, 3.45, -0 },
	Bridge = { 26.007, 14.4, 18.4, 1.004, 0.2, -0 },
	Hut = { 26.7, 38.068, 26.727, -0.14, 18.966, 0.059 },
	Patch = { 26.9, 13.083, 25.6, 0, 6.142, 0.25 },
	CrystalGlow = { 8.702, 10.227, 8.642, -0.056, 3.951, 0.383 },
	LampGlow = { 1.302, 2.415, 1.128, 4.1, 9.707, -0 },
	PlotGlow = { 19.407, 0.05, 19.407, 0, 1.17, -0 },
	HutEmber = { 18.267, 5.54, 17.285, 0, 9.57, -1.336 },
	HutGlow = { 5.4, 0.05, 5.265, 8.8, 6.2, -9.6 },
	PumpkinEmber = { 6.8, 4.7, 0.65, 0, 3.95, -4.275 },
	PatchEmber = { 22.677, 10.196, 16.91, 0.013, 5.97, -1.877 },
	CaveWall_A = { 115.248, 279.961, 228.648, 174.32, 73.462, 159.324 },
	CaveWall_B = { 125.065, 280.431, 85.945, 62.533, 73.354, 289.25 },
	CaveWall_C = { 125.39, 279.24, 82.979, -62.695, 73.4, 291.181 },
	CaveWall_D = { 116.343, 277.675, 229.711, -173.012, 73.137, 157.051 },
	CaveWall_E = { 74.982, 277.833, 227.25, -193.407, 73.057, -68.625 },
	CaveWall_F = { 183.689, 277.264, 91.481, -91.844, 71.661, -195.831 },
	CaveWall_G = { 182.281, 277.005, 81.164, 91.14, 72.488, -199.987 },
	CaveWall_H = { 66.215, 276.378, 225.743, 196.199, 73.789, -67.872 },
	CaveDome_A = { 225.801, 227.48, 201.277, 112.901, 210.18, 145.638 },
	CaveDome_B = { 157.291, 148.113, 262.65, 78.645, 226.369, 176.325 },
	CaveDome_C = { 155.074, 242.796, 263.789, -77.537, 180.315, 176.894 },
	CaveDome_D = { 212.096, 208.726, 205.45, -106.048, 217.763, 146.966 },
	CaveDome_E = { 230.898, 316.181, 213.337, -115.449, 163.347, -46.419 },
	CaveDome_F = { 191.29, 267.964, 263.481, -78.698, 231.199, -86.74 },
	CaveDome_G = { 226.831, 293.133, 270.883, 54.474, 233.103, -90.442 },
	CaveDome_H = { 226.6, 311.875, 225.016, 110.573, 162.304, -61.645 },
}

------------------------------------------------------------------
-- Вид шаблонов: общие картинки, порода и свечение. Меши загружены без картинок, шаблон одевается один раз
------------------------------------------------------------------
local LOOKS = { -- начало имени -> SurfaceAppearance из ServerStorage (assets/materials)
	{ "Night_Ghost", "NightGhostSkin" },
	{ "Night_Gate", "NightGateSkin" }, { "Night_Keep", "NightGateSkin" }, { "Night_Crypt", "NightGateSkin" }, { "Night_Lab", "NightGateSkin" },
	{ "Night_BatTower", "NightGateSkin" }, { "Night_Thunder", "NightGateSkin" }, { "Night_Observatory", "NightGateSkin" },
	{ "Night_", "NightTownSkin" },
}
local GLOWS = { -- конец имени -> цвет Neon
	{ "Eyes", rgb(170, 255, 244) }, { "Ember", rgb(255, 150, 60) }, { "Violet", rgb(168, 104, 255) }, { "Runes", rgb(110, 255, 232) },
	{ "LampGlow", rgb(130, 214, 255) }, { "CrystalGlow", rgb(120, 200, 255) }, { "Glow", rgb(74, 214, 196) },
}

local function look(template)
	local name = template.Name
	if string.sub(name, 1, 6) ~= "Night_" or template:GetAttribute("Skinned") then
		return
	end
	local rock = string.sub(name, 1, 10) == "Night_Cave"
	local neon, skin = nil, nil
	for _, e in ipairs(GLOWS) do
		if string.sub(name, -#e[1]) == e[1] then
			neon = e[2]
			break
		end
	end
	if not neon and not rock then
		for _, e in ipairs(LOOKS) do
			if string.sub(name, 1, #e[1]) == e[1] then
				skin = ServerStorage:FindFirstChild(e[2])
				break
			end
		end
	end
	template:SetAttribute("Skinned", true)
	local parts = template:GetDescendants()
	table.insert(parts, template) -- шаблон может быть одной деталью
	for _, p in ipairs(parts) do
		if p:IsA("MeshPart") then
			local old = p:FindFirstChildOfClass("SurfaceAppearance")
			if old then
				old:Destroy()
			end
			if neon then
				p.Material, p.Color = Enum.Material.Neon, neon
			elseif rock then
				p.Material, p.MaterialVariant = Enum.Material.Rock, "NightRock"
				p.Color = string.sub(name, 1, 14) == "Night_CaveDome" and rgb(206, 208, 240) or rgb(214, 220, 245)
			elseif skin then
				p.Material = Enum.Material.SmoothPlastic
				skin:Clone().Parent = p
			end
		end
	end
end

-- Общая картинка плит, тыкв и фонарей: клиент загружает её заранее, ещё в лобби (MidnightLife)
local town = ServerStorage:FindFirstChild("NightTownSkin")
if town and not ReplicatedStorage:FindFirstChild("NightTownSkin") then
	town:Clone().Parent = ReplicatedStorage
end

local watching = nil
local function lookAll()
	local folder = ServerStorage:FindFirstChild("HDModels")
	if not folder then
		return
	end
	for _, m in ipairs(folder:GetChildren()) do
		look(m)
	end
	if watching ~= folder then -- шаблоны, которые догружаются позже
		watching = folder
		folder.ChildAdded:Connect(look)
	end
end

------------------------------------------------------------------
-- Кисти
------------------------------------------------------------------
-- Заготовка под модель Night_<name>: frame — начало координат модели, scale — во сколько раз крупнее
local function put(ctx, parent, name, frame, scale, shadow)
	local s = SHAPES[name]
	scale = scale or 1
	return ctx.site(parent, "Night_" .. name, frame * CFrame.new(s[4] * scale, (s[5] - s[2] / 2) * scale, s[6] * scale),
		{ s[1] * scale, s[2] * scale, s[3] * scale }, { exact = true, shadow = shadow == true })
end

-- Огонь: невидимая деталь с точечным светом. keep — горит и на телефоне
local function light(ctx, parent, frame, color, range, brightness, keep)
	local p = ctx.Kit.newPart(parent, Vector3.new(0.4, 0.4, 0.4), frame, color)
	p.Name, p.Transparency, p.CastShadow = "Light", 1, false
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = color, range, brightness, false
	if keep then
		l:SetAttribute("KeepInLite", true)
	end
	l.Parent = p
	return l
end

-- Стенки: { ширина, высота, глубина, x, y низа, z, цвет }; round — цилиндр диаметром «ширина»
local function walls(ctx, site, frame, scale, list)
	local k = ctx.Kit.new(site, frame, scale)
	for _, b in ipairs(list) do
		local y = b[5] + b[2] / 2
		local p = b.round and k.tube(b[1], b[2], b[4], y, b[6], b[7] or STONE, ctx.Kit.Mat.Slate)
			or k.box(b[1], b[2], b[3], b[4], y, b[6], b[7] or STONE, ctx.Kit.Mat.Slate)
		ctx.Kit.solid(p)
	end
end

-- way — фонарь на пути от входа к замку: горит и на телефоне. Их там восемь подряд, вместе они выжигали землю добела,
-- поэтому каждый слабый. Дорогу видно и без них (фон в LightProfiles.Midnight): движок зажигает огни не сразу после входа
local function lamp(ctx, parent, x, z, yaw, way)
	local f = ctx.at(x, z, yaw)
	local s = put(ctx, parent, "Lamp", f)
	walls(ctx, s, f, 1, { { 1.4, 12, 1.4, 0, 0, 0, round = true } })
	put(ctx, parent, "LampGlow", f)
	light(ctx, parent, f * CFrame.new(4.1, 9.6, 0), way and MILD or COLD, 30, way and 0.4 or 1, way)
end

------------------------------------------------------------------
-- Здания за печати. Начало координат — середина площадки, перед в -Z
------------------------------------------------------------------
local BUILDINGS = {
	patch = { model = "Patch", glow = { "PatchEmber" }, lights = { { 0, 5, -9, EMBER, 24, 2 } },
		walls = { { 9, 8, 9, 0, 0, -1.8, rgb(206, 104, 40) }, { 6, 5, 6, -8, 0, -5, rgb(206, 104, 40) }, { 7, 6, 6, 7.6, 0, -6, rgb(206, 104, 40) }, { 6, 6, 6, -7.4, 0, 5, rgb(206, 104, 40) },
			{ 26, 4, 0.6, 0, 0, 12.6 }, { 0.6, 4, 24, -13, 0, 0 }, { 0.6, 4, 24, 13, 0, 0 } } },
	crypt = { model = "Crypt", glow = { "CryptGlow" }, lights = { { 0, 8, -15, TEAL, 26, 1.8 } },
		walls = { { 20, 18, 22, 0, 0, 0.5 }, { 12, 10, 18, 0, 18, 0.5, ROOF } } },
	hut = { model = "Hut", glow = { "HutEmber", "HutGlow" }, lights = { { 0, 9, -13, EMBER, 22, 1.8 }, { 8.8, 9, -9.6, TEAL, 16, 1.8 } },
		walls = { { 17.5, 14, 17.5, 0, 0, 0, round = true }, { 7.4, 6.5, 7.4, 8.8, 0, -9.6, round = true }, { 14, 10, 14, 0, 14, 0, ROOF, round = true } } },
	bats = { model = "BatTower", glow = { "BatTowerEmber" }, lights = { { 0, 9, -14, EMBER, 24, 1.8 }, { 0, 62, 0, VIOLET, 40, 2 } },
		walls = { { 18, 60, 18, 0, 0, 0, round = true } } },
	lab = { model = "Lab", glow = { "LabEmber", "LabViolet" }, lights = { { 9, 8, -14, VIOLET, 28, 2.4 }, { 10, 40, 5, VIOLET, 36, 1.6 } },
		walls = { { 20, 20, 20, -2, 0, 1 }, { 9, 28, 9, 9, 0, 5, round = true }, { 8, 9, 5, 9, 0, -9 } } },
	observatory = { model = "Observatory", glow = { "ObservatoryGlow" }, lights = { { 0, 9, -14, TEAL, 24, 1.8 }, { 0, 50, 0, COLD, 44, 2 } },
		walls = { { 21, 30, 21, 0, 0, 0, round = true } } },
	thunder = { model = "Thunder", glow = { "ThunderViolet" }, lights = { { 0, 42, -2, VIOLET, 54, 3 } },
		walls = { { 24, 5, 24, 0, 0, 0 }, { 13, 30, 13, 0, 5, 0, round = true } } },
}

-- Каменная площадка места: 28 на 28 стадов, верх на 1 стад выше земли
local function slab(ctx, frame, parent)
	local s = put(ctx, parent, "Plot", frame, 1, true)
	walls(ctx, s, frame, 1, { { 28, 2, 28, 0, -1, 0 } })
end

function MidnightLand.emptyPlot(ctx, _, frame, parent)
	lookAll()
	slab(ctx, frame, parent)
	put(ctx, parent, "PlotGlow", frame)
	light(ctx, parent, frame * CFrame.new(0, 3, 0), TEAL, 18, 0.9)
end

function MidnightLand.building(ctx, plot, frame, parent)
	lookAll()
	local b = BUILDINGS[plot.id]
	slab(ctx, frame, parent)
	local at = frame * CFrame.new(0, 1, 0)
	walls(ctx, put(ctx, parent, b.model, at, 1, true), at, 1, b.walls)
	for _, name in ipairs(b.glow) do
		put(ctx, parent, name, at)
	end
	for _, l in ipairs(b.lights) do
		light(ctx, parent, at * CFrame.new(l[1], l[2], l[3]), l[4], l[5], l[6])
	end
end

------------------------------------------------------------------
-- Локация
------------------------------------------------------------------
local GHOST, GHOST_Z = 1.2, 192
local GATE, GATE_Z = 1.05, 264

local function cave(ctx, parent)
	local folder = Instance.new("Model")
	folder.Name = "Cave"
	folder.Parent = parent
	for name in pairs(SHAPES) do
		if string.sub(name, 1, 4) == "Cave" then
			put(ctx, folder, name, ctx.origin)
		end
	end
	-- луна над проломом свода
	local moon = ctx.Kit.newPart(folder, Vector3.new(112, 112, 112), ctx.origin * CFrame.new(20, 505, -178), rgb(214, 228, 255), Enum.Material.Neon, Enum.PartType.Ball)
	moon.Name, moon.CastShadow = "Moon", false
	-- холодный свет у пролома и слабые отсветы под сводом: по ним видно сталактиты
	for _, l in ipairs({ { 13, 262, -72, COLD, 4 }, { -89, 215, 15, VIOLET, 3 }, { 102, 215, 27, COLD, 3 }, { -76, 226, 122, COLD, 3 }, { 79, 226, 134, VIOLET, 3 }, { -108, 178, -115, COLD, 3 }, { 121, 178, -121, VIOLET, 3 },
		{ -133, 126, 75, VIOLET, 3 }, { 133, 126, 75, TEAL, 3 }, { -152, 116, -32, COLD, 3 }, { 152, 116, -32, VIOLET, 3 }, { -142, 100, 181, TEAL, 3 }, { 142, 100, 181, COLD, 3 }, { 0, 158, -174, COLD, 2.5 } }) do
		light(ctx, folder, ctx.origin * CFrame.new(l[1], l[2], l[3]), l[4], 60, l[5])
	end
end

-- Замок расы из боя в центр ставит общая основа (land.castle). Здесь только холодный свет на его стенах: в пещере нет неба
local function castleLight(ctx, parent)
	for _, l in ipairs({ { 0, 24, -48, TEAL, 50, 1.5, true }, { -44, 24, 20, VIOLET, 50, 1.5 }, { 44, 24, 20, COLD, 50, 1.5 }, { 0, 22, -92, COLD, 48, 1.5 }, { -78, 22, -54, VIOLET, 46, 1.3 },
		{ 78, 22, -54, TEAL, 46, 1.3 }, { -78, 22, 48, COLD, 46, 1.3 }, { 78, 22, 48, VIOLET, 46, 1.3 }, { 0, 22, 92, TEAL, 46, 1.3 }, { 0, 64, 0, COLD, 56, 1.5 } }) do
		light(ctx, parent, ctx.origin * CFrame.new(l[1], l[2], l[3]), l[4], l[5], l[6], l[7])
	end
end

local function gate(ctx, parent)
	local f = ctx.origin * CFrame.new(0, 0, GATE_Z)
	local s = put(ctx, parent, "Gate", f, GATE, true)
	local k = ctx.Kit.new(s, f)
	k.box(120, 170, 14, 0, 85, 4, STONE, ctx.Kit.Mat.Slate)
	for _, sx in ipairs({ -1, 1 }) do
		k.tube(38, 190, sx * 78, 95, -4, STONE, ctx.Kit.Mat.Slate)
	end
	put(ctx, parent, "GateGlow", f, GATE)
	put(ctx, parent, "GateEyes", f, GATE)
	-- свет скользит по фасаду снизу и держит врата видимыми с уступа
	for _, l in ipairs({
		{ 0, 26, -38, TEAL, 60, 4, true }, { -50, 30, -36, TEAL, 60, 3 }, { 50, 30, -36, TEAL, 60, 3 }, { -78, 92, -40, VIOLET, 60, 3 }, { 78, 92, -40, VIOLET, 60, 3 },
		{ 0, 100, -40, COLD, 60, 3 }, { -42, 165, -38, COLD, 60, 2.6 }, { 42, 165, -38, COLD, 60, 2.6 }, { 0, 215, -36, VIOLET, 60, 2.6 },
	}) do
		light(ctx, parent, f * CFrame.new(l[1], l[2], l[3]), l[4], l[5], l[6], l[7])
	end
end

-- Призрак-страж стоит в пропасти перед вратами. Качает и поворачивает его клиент (HomeLife.MidnightLife)
local function ghost(ctx, parent)
	local m = Instance.new("Model")
	m.Name = "Guardian"
	m.Parent = parent
	local f = ctx.origin * CFrame.new(0, 4, GHOST_Z)
	for _, name in ipairs({ "GhostBody", "GhostHead", "GhostSword", "GhostEyes", "GhostRunes" }) do
		put(ctx, m, name, f, GHOST)
	end
	light(ctx, parent, f * CFrame.new(0, 70, -44), TEAL, 60, 3.4, true)
	light(ctx, parent, f * CFrame.new(0, 150, -34), TEAL, 60, 3)
	for _, x in ipairs({ -130, -66, 0, 66, 130 }) do
		light(ctx, parent, ctx.origin * CFrame.new(x, -26, 186), TEAL, 60, 3)
	end
	-- светящийся туман на дне пропасти: слои тем плотнее, чем глубже
	for i, y in ipairs({ -50, -42, -34 }) do
		local p = ctx.Kit.newPart(parent, Vector3.new(400, 0.4, 84), ctx.origin * CFrame.new(0, y, 186), rgb(30, 128 - i * 12, 126), Enum.Material.Neon)
		p.Name, p.Transparency, p.CastShadow = "Mist", 0.3 + i * 0.17, false
	end
end

-- Обломок моста у обрыва: дальше пролёт рухнул, там стоит призрак
local function bridge(ctx, parent)
	local f = ctx.origin * CFrame.new(0, 0.1, 140) * CFrame.Angles(0, -math.pi / 2, 0)
	walls(ctx, put(ctx, parent, "Bridge", f, 1, true), f, 1, { { 24, 6, 14, 0, -6, 0 }, { 24, 4, 1.6, 0, 0, 7.6 }, { 24, 4, 1.6, 0, 0, -7.6 } })
end

-- На уступе и спуске Roblox рисует камень неровно, местами выше записанного: замер в Studio показал плиты под землёй
-- на 0,1, а у подошвы спуска (z = -129) на 0,7. Там плиты лежат выше, к соседним подъём сходит плавно
local function overRock(z)
	return (z < -122 and 0.2 or 0) + 0.65 * math.max(0, 1 - math.abs(z + 129) / 18)
end

-- Дорожка плитами 10 на 10 от точки к точке
local function road(ctx, parent, a, b, lift)
	local from, to = Vector3.new(a[1], 0, a[2]), Vector3.new(b[1], 0, b[2])
	local n = math.max(1, math.floor((to - from).Magnitude / 9.6 + 0.5))
	local dir = (to - from).Unit
	for i = 1, n do
		local p = from:Lerp(to, (i - 0.5) / n)
		local h0, h1 = ctx.land.height(p.X - dir.X * 4, p.Z - dir.Z * 4), ctx.land.height(p.X + dir.X * 4, p.Z + dir.Z * 4)
		local y = (h0 + h1) / 2 - 0.25 + lift + overRock(p.Z)
		put(ctx, parent, "Path", ctx.origin * CFrame.lookAt(Vector3.new(p.X, y, p.Z), Vector3.new(p.X, y, p.Z) + dir + Vector3.new(0, (h1 - h0) / 8, 0)))
	end
end

function MidnightLand.build(ctx, parent)
	lookAll()
	-- сланец рельефа у Roblox зелёный. Красим его в холодный серый, а не меняем материал: форма земли остаётся прежней,
	-- плиты дорожек не тонут. Цвет общий на весь мир, рельефа из сланца за пределами пещер в игре нет
	workspace.Terrain:SetMaterialColor(Enum.Material.Slate, rgb(98, 102, 114))
	local land, Kit = ctx.land, ctx.Kit
	cave(ctx, parent)
	castleLight(ctx, parent)
	gate(ctx, parent)
	ghost(ctx, parent)
	bridge(ctx, parent)

	for i, e in ipairs(land.edges) do
		-- кольцо вокруг замка: узлы номер 12 и дальше. Основа может дать список целиком или только наружный
		if e[1] >= 12 and e[2] >= 12 then
			local shift = #land.nodes >= 23 and 0 or 10
			road(ctx, parent, land.nodes[e[1] - shift], land.nodes[e[2] - shift], (i % 2) * 0.06)
		end
	end
	road(ctx, parent, { -5, -210 }, { -5, -76 }, 0.03)
	road(ctx, parent, { 5, -210 }, { 5, -76 }, 0.1)
	road(ctx, parent, { 0, 118 }, { 0, 128 }, 0.12)
	for _, s in ipairs({ -1, 1 }) do -- от боковых ворот замка к кольцу
		road(ctx, parent, { s * 66, -38 }, { s * 100, -57 }, 0.12)
	end

	-- фонари: { x, z, yaw, на пути от входа }, плечо смотрит вправо от yaw
	for _, l in ipairs({
		{ -19, -206, 0, true }, { 19, -206, 180, true }, { -15, -182, 0, true }, { 15, -182, 180, true }, { -16, -157, 0, true }, { 16, -157, 180, true },
		{ -18, -132, 0, true }, { 18, -132, 180, true }, { -15, -118, 0 }, { 15, -118, 180 }, { -44, -112, -40 }, { 44, -112, 220 },
		{ -88, -78, 60 }, { 88, -78, 120 }, { -121, -34, 0 }, { 121, -34, 180 }, { -121, 20, 0 }, { 121, 20, 180 }, { -91, 77, 0 }, { 91, 77, 180 },
		{ -36, 116, -30 }, { 36, 116, 210 }, { -14, 134, 0 }, { 14, 134, 180 },
	}) do
		lamp(ctx, parent, l[1], l[2], l[3], l[4])
	end
	-- тёплый свет над местом прихода: лицо гоблина (он впереди сбоку) и спина героя теплее дорожки
	light(ctx, parent, ctx.at(land.arrive.x, land.arrive.z - 5) * CFrame.new(0, 13, 0), rgb(255, 206, 158), 32, 0.3, true)

	-- кристаллы: у стен огромные, на площади поменьше. { x, z, yaw, во сколько раз, свет }
	for i, c in ipairs({
		{ -192, -80, 20, 4, VIOLET }, { 194, -84, 200, 4.2, COLD }, { -202, 18, 80, 3.4, COLD }, { 202, 12, 300, 3.6, VIOLET }, { -188, 98, 140, 4.2, VIOLET }, { 188, 100, 10, 4, TEAL },
		{ -116, -172, 60, 3.2, COLD }, { 116, -172, 240, 3.2, VIOLET }, { -142, 226, 30, 4, COLD }, { 142, 226, 210, 4, COLD },
		{ -166, -36, 0, 1.4, VIOLET }, { 168, -38, 90, 1.5, COLD }, { -32, -192, 45, 1, VIOLET }, { 33, -195, 160, 1.1, COLD }, { -124, 118, 200, 1.5, VIOLET }, { 124, 122, 70, 1.6, VIOLET },
	}) do
		local f = ctx.at(c[1], c[2], c[3]) * CFrame.new(0, c[4] > 2 and -2.2 * c[4] or 0, 0) -- большие стоят на склоне: глубже в землю
		put(ctx, parent, "Crystal", f, c[4])
		put(ctx, parent, "CrystalGlow", f, c[4])
		light(ctx, parent, f * CFrame.new(0, 7 * c[4], 0), c[5], c[4] > 2 and 58 or 28, c[4] > 2 and 3 or 1.6, i == 1 or i == 2)
	end

	-- кладбище справа у обрыва, десятое место кольца
	for i, g in ipairs({ { 80, 94 }, { 88, 92 }, { 96, 93 }, { 104, 91 }, { 82, 105 }, { 90, 107 }, { 99, 105 }, { 108, 104 }, { -126, 84 }, { -132, 92 }, { -120, 90 } }) do
		local f = ctx.at(g[1], g[2], (i * 37) % 24 - 12) * CFrame.Angles(math.rad((i * 13) % 9 - 4), 0, math.rad((i * 29) % 11 - 5))
		walls(ctx, put(ctx, parent, i % 3 == 0 and "GraveB" or "Grave", f, 1.1, true), f, 1.1, { { 3.4, 5.6, 1, 0, 0, 0 } })
	end
	for i = 0, 3 do
		put(ctx, parent, "Fence", ctx.at(78 + i * 9, 84, 0))
	end
	for _, t in ipairs({ { 116, 98, 30, 1.4 }, { 74, 114, 200, 1 }, { -140, -94, 70, 1.5 }, { 146, -96, 250, 1.4 }, { -56, -136, 10, 0.9 }, { 58, -138, 130, 0.9 }, { -112, 74, 300, 1.2 }, { 160, 24, 170, 1.4 }, { -160, 22, 20, 1.4 }, { -84, -152, 90, 1.2 }, { 86, -154, 0, 1.3 }, { -56, 122, 40, 1.2 } }) do
		local f = ctx.at(t[1], t[2], t[3]) * CFrame.new(0, -0.4, 0)
		walls(ctx, put(ctx, parent, t[4] > 1.15 and "Tree" or "TreeB", f, t[4], true), f, t[4], { { 2.6, 8, 2.6, 0, 0, 0, rgb(80, 62, 88), round = true } })
	end

	-- тёплые пятна: тыквы на уступе, у ворот замка, у спуска и вдоль кольца
	for i, p in ipairs({ { -21, -194, 330, 0.5 }, { 21, -194, 30, 0.45 }, { -23, -114, 10, 0.5 }, { -29, -112, 340, 0.34 }, { 23, -114, 350, 0.45 }, { 29, -112, 20, 0.32 }, { -22, -138, 330, 0.55 }, { 23, -137, 30, 0.5 }, { 85, 100, 15, 0.45 }, { -17, 132, 180, 0.45 }, { 66, -104, 340, 0.5 }, { -117, -30, 240, 0.4 }, { 117, 24, 120, 0.4 } }) do
		local f = ctx.at(p[1], p[2], p[3])
		put(ctx, parent, "Pumpkin", f, p[4])
		put(ctx, parent, "PumpkinEmber", f, p[4])
		if i % 2 == 1 then
			light(ctx, parent, f * CFrame.new(0, 3, -4), EMBER, 16, 0.7)
		end
	end

	-- мелочь у стен: лёгкая графика её не рисует
	local far = Instance.new("Folder")
	far.Name = "FarDetail"
	far.Parent = parent
	for i, m in ipairs({ { -164, -72, 1.6 }, { -160, -60, 0.9 }, { 162, -74, 1.7 }, { 160, -64, 1 }, { -120, 22, 0.9 }, { 116, 74, 1 }, { 164, 60, 1.8 }, { -42, -140, 0.9 }, { 66, -132, 1.1 }, { -124, -128, 1.7 }, { 126, -130, 1.5 }, { -24, -206, 0.9 }, { 24, -214, 0.8 }, { -112, 134, 1.2 }, { 118, 136, 1.4 }, { -164, 72, 1.6 } }) do
		put(ctx, far, "Mushrooms", ctx.at(m[1], m[2], i * 67), m[3])
	end
	for i, r in ipairs({ { -138, -140, 2 }, { 138, -142, 1.8 }, { -50, 140, 1.3 }, { 46, 140, 1.4 }, { 128, 136, 1.6 }, { -166, 30, 1.9 }, { 168, 0, 1.8 }, { -24, -152, 1.1 }, { 23, -160, 1.2 }, { -76, -170, 1.8 }, { 80, -170, 1.7 }, { -48, 232, 2.2 }, { 52, 233, 2.4 } }) do
		put(ctx, far, "Rubble", ctx.at(r[1], r[2], i * 53), r[3])
	end
end

return MidnightLand
