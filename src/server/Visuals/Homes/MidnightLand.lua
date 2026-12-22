-- ModuleScript "MidnightLand" -> Visuals.Homes
-- Локация расы Midnight: пещера (стены и свод — меши с породой NightRock), крепость, пропасть с призраком-стражем,
-- гигантские врата, семь зданий за печати. Модели лепят скрипты Blender (Night_*), картинки у них общие по группам.
-- Твёрдые детали лежат внутри заготовок: пока HD-модели нет, видны они, потом остаются невидимыми стенками.
-- Числа и места: Shared.HomeWorlds.MidnightHome, как всё устроено: docs/home-worlds.md.

local ServerStorage = game:GetService("ServerStorage")
local Castle = require(script.Parent.Parent:WaitForChild("Castle"))

local MidnightLand = {}

local rgb = Color3.fromRGB
local STONE, ROOF = rgb(92, 92, 128), rgb(74, 54, 132)
local TEAL, VIOLET, EMBER, COLD = rgb(70, 230, 210), rgb(160, 96, 255), rgb(255, 156, 72), rgb(120, 200, 255)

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
	CaveWall_A = { 71.274, 266.577, 193.647, 146.732, 69.872, 131.823 },
	CaveWall_B = { 116.446, 266.881, 71.353, 58.223, 69.935, 241.928 },
	CaveWall_C = { 119.496, 265.617, 67.722, -59.748, 70.035, 243.914 },
	CaveWall_D = { 73.299, 264.781, 194.542, -145.561, 69.469, 129.763 },
	CaveWall_E = { 58.732, 264.684, 192.136, -152.209, 69.517, -61.068 },
	CaveWall_F = { 144.812, 263.89, 77.174, -72.406, 68.218, -168.445 },
	CaveWall_G = { 143.26, 264.069, 68.644, 71.63, 69.053, -172.061 },
	CaveWall_H = { 52.194, 263.218, 190.354, 154.603, 70.316, -60.177 },
	CaveDome_A = { 177.796, 216.865, 171.966, 88.898, 200.205, 120.983 },
	CaveDome_B = { 125.236, 131.262, 221.795, 62.618, 220.61, 145.898 },
	CaveDome_C = { 125.523, 179.979, 222.849, -62.761, 197.309, 146.425 },
	CaveDome_D = { 181.952, 270.708, 180.185, -90.976, 171.282, 119.982 },
	CaveDome_E = { 181.809, 301.262, 170.512, -90.905, 155.63, -46.945 },
	CaveDome_F = { 137.278, 255.25, 222.534, -68.639, 220.167, -76.267 },
	CaveDome_G = { 178.607, 279.06, 228.786, 42.893, 221.935, -79.393 },
	CaveDome_H = { 178.426, 297.342, 188.516, 87.065, 154.703, -54.306 },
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

local function lamp(ctx, parent, x, z, yaw)
	local f = ctx.at(x, z, yaw)
	local s = put(ctx, parent, "Lamp", f)
	walls(ctx, s, f, 1, { { 1.4, 12, 1.4, 0, 0, 0, round = true } })
	put(ctx, parent, "LampGlow", f)
	light(ctx, parent, f * CFrame.new(4.1, 9.6, 0), COLD, 30, 1.7)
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
local KEEP = 0.85 -- крепость чуть меньше слепленной: с уступа над ней должны быть видны призрак и врата
local GHOST = 1.15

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
	local moon = ctx.Kit.newPart(folder, Vector3.new(96, 96, 96), ctx.origin * CFrame.new(17, 480, -155), rgb(214, 228, 255), Enum.Material.Neon, Enum.PartType.Ball)
	moon.Name, moon.CastShadow = "Moon", false
	-- холодный свет у пролома и слабые отсветы под сводом: по ним видно сталактиты
	for _, l in ipairs({ { 10, 250, -64, COLD, 4 }, { -70, 205, 10, VIOLET, 3 }, { 80, 205, 20, COLD, 3 }, { -60, 215, 100, COLD, 3 }, { 62, 215, 110, VIOLET, 3 }, { -85, 170, -100, COLD, 3 }, { 95, 170, -105, VIOLET, 3 },
		{ -105, 120, 60, VIOLET, 3 }, { 105, 120, 60, TEAL, 3 }, { -120, 110, -30, COLD, 3 }, { 120, 110, -30, VIOLET, 3 }, { -112, 95, 150, TEAL, 3 }, { 112, 95, 150, COLD, 3 }, { 0, 150, -150, COLD, 2.5 } }) do
		light(ctx, folder, ctx.origin * CFrame.new(l[1], l[2], l[3]), l[4], 60, l[5])
	end
end

local function keep(ctx, parent)
	local f = ctx.at(0, 0, 0)
	local list = { { 40, 46, 44, 0, 0, 0 }, { 24, 18, 40, 0, 46, 0, ROOF } }
	for _, sx in ipairs({ -20, 20 }) do
		for _, sz in ipairs({ -20, 20 }) do
			table.insert(list, { 15, 62, 15, sx, 0, sz, round = true })
		end
	end
	walls(ctx, put(ctx, parent, "Keep", f, KEEP, true), f, KEEP, list)
	for _, name in ipairs({ "KeepGlow", "KeepEmber", "KeepViolet" }) do
		put(ctx, parent, name, f, KEEP)
	end
	light(ctx, parent, f * CFrame.new(0, 12, -34), TEAL, 36, 2.2, true)
	light(ctx, parent, f * CFrame.new(0, 46, -34), COLD, 44, 1.6)
	light(ctx, parent, f * CFrame.new(17, 82, 17), VIOLET, 50, 2.4)
	for _, s in ipairs({ -1, 1 }) do
		light(ctx, parent, f * CFrame.new(s * 34, 24, -16), EMBER, 26, 1.4)
	end
end

local function gate(ctx, parent)
	local f = ctx.at(0, 218, 0)
	local s = put(ctx, parent, "Gate", f, 1, true)
	local k = ctx.Kit.new(s, f)
	k.box(120, 170, 14, 0, 85, 4, STONE, ctx.Kit.Mat.Slate)
	for _, sx in ipairs({ -1, 1 }) do
		k.tube(38, 190, sx * 78, 95, -4, STONE, ctx.Kit.Mat.Slate)
	end
	put(ctx, parent, "GateGlow", f)
	put(ctx, parent, "GateEyes", f)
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
	local f = ctx.origin * CFrame.new(0, 4, 149)
	for _, name in ipairs({ "GhostBody", "GhostHead", "GhostSword", "GhostEyes", "GhostRunes" }) do
		put(ctx, m, name, f, GHOST)
	end
	light(ctx, parent, f * CFrame.new(0, 70, -44), TEAL, 60, 3.4, true)
	light(ctx, parent, f * CFrame.new(0, 150, -34), TEAL, 60, 3)
	for _, x in ipairs({ -96, -52, 0, 52, 96 }) do
		light(ctx, parent, ctx.origin * CFrame.new(x, -26, 142), TEAL, 60, 3)
	end
	-- светящийся туман на дне пропасти: слои тем плотнее, чем глубже
	for i, y in ipairs({ -50, -42, -34 }) do
		local p = ctx.Kit.newPart(parent, Vector3.new(270, 0.4, 76), ctx.origin * CFrame.new(0, y, 142), rgb(30, 128 - i * 12, 126), Enum.Material.Neon)
		p.Name, p.Transparency, p.CastShadow = "Mist", 0.3 + i * 0.17, false
	end
end

-- Обломок моста у обрыва: дальше пролёт рухнул, там стоит призрак
local function bridge(ctx, parent)
	local f = ctx.origin * CFrame.new(0, 0.1, 98) * CFrame.Angles(0, -math.pi / 2, 0)
	walls(ctx, put(ctx, parent, "Bridge", f, 1, true), f, 1, { { 24, 6, 14, 0, -6, 0 }, { 24, 4, 1.6, 0, 0, 7.6 }, { 24, 4, 1.6, 0, 0, -7.6 } })
end

-- Дорожка плитами 10 на 10 от точки к точке
local function road(ctx, parent, a, b, lift)
	local from, to = Vector3.new(a[1], 0, a[2]), Vector3.new(b[1], 0, b[2])
	local n = math.max(1, math.floor((to - from).Magnitude / 9.6 + 0.5))
	local dir = (to - from).Unit
	for i = 1, n do
		local p = from:Lerp(to, (i - 0.5) / n)
		local h0, h1 = ctx.land.height(p.X - dir.X * 4, p.Z - dir.Z * 4), ctx.land.height(p.X + dir.X * 4, p.Z + dir.Z * 4)
		local y = (h0 + h1) / 2 - 0.25 + lift
		put(ctx, parent, "Path", ctx.origin * CFrame.lookAt(Vector3.new(p.X, y, p.Z), Vector3.new(p.X, y, p.Z) + dir + Vector3.new(0, (h1 - h0) / 8, 0)))
	end
end

function MidnightLand.build(ctx, parent)
	lookAll()
	local land, Kit = ctx.land, ctx.Kit
	cave(ctx, parent)
	keep(ctx, parent)
	gate(ctx, parent)
	ghost(ctx, parent)
	bridge(ctx, parent)

	for i, e in ipairs(land.edges) do
		road(ctx, parent, land.nodes[e[1]], land.nodes[e[2]], (i % 2) * 0.06)
	end
	road(ctx, parent, { -5, -176 }, { -5, -76 }, 0.03)
	road(ctx, parent, { 5, -176 }, { 5, -76 }, 0.1)
	road(ctx, parent, { 0, 74 }, { 0, 86 }, 0.12)

	for _, d in ipairs(land.dummies) do
		Castle.trainingDummy(Kit.new(parent, ctx.at(d[1], d[2], 180)))
	end
	for _, t in ipairs(land.targets) do
		Castle.archeryTarget(Kit.new(parent, ctx.at(t[1], t[2], 180)))
	end

	-- фонари: { x, z, yaw }, плечо смотрит вправо от yaw
	for _, l in ipairs({
		{ -14, -146, 0 }, { 14, -146, 180 }, { -17, -98, 0 }, { 17, -98, 180 }, { -22, -62, 0 }, { 22, -62, 180 }, { -52, -32, 60 }, { 52, -32, 120 },
		{ -66, 14, -90 }, { 66, 14, -90 }, { -30, 62, -30 }, { 30, 62, 210 }, { -14, 95, 0 }, { 14, 95, 180 }, { -78, -88, 90 }, { 78, -88, 90 },
	}) do
		lamp(ctx, parent, l[1], l[2], l[3])
	end

	-- кристаллы: у стен огромные, на площади поменьше. { x, z, yaw, во сколько раз, свет }
	for i, c in ipairs({
		{ -150, -70, 20, 3.6, VIOLET }, { 152, -72, 200, 3.8, COLD }, { -158, 14, 80, 3, COLD }, { 158, 10, 300, 3.2, VIOLET }, { -146, 78, 140, 3.8, VIOLET }, { 146, 80, 10, 3.6, TEAL },
		{ -92, -146, 60, 2.8, COLD }, { 92, -146, 240, 2.8, VIOLET }, { -112, 188, 30, 3.4, COLD }, { 112, 188, 210, 3.4, COLD },
		{ -122, 8, 0, 1, VIOLET }, { 122, 12, 90, 1.1, COLD }, { -30, -158, 45, 1, VIOLET }, { 31, -160, 160, 1.1, COLD }, { -98, 88, 200, 1.4, VIOLET }, { 104, 80, 70, 1.4, VIOLET },
	}) do
		local f = ctx.at(c[1], c[2], c[3]) * CFrame.new(0, c[4] > 2 and -2.2 * c[4] or 0, 0) -- большие стоят на склоне: глубже в землю
		put(ctx, parent, "Crystal", f, c[4])
		put(ctx, parent, "CrystalGlow", f, c[4])
		light(ctx, parent, f * CFrame.new(0, 7 * c[4], 0), c[5], c[4] > 2 and 58 or 28, c[4] > 2 and 3 or 1.6, i == 1 or i == 2)
	end

	-- кладбище справа у обрыва
	for i, g in ipairs({ { 52, 74 }, { 60, 72 }, { 68, 73 }, { 76, 71 }, { 54, 85 }, { 62, 87 }, { 71, 85 }, { 80, 84 }, { -112, 66 }, { -118, 74 }, { -106, 72 } }) do
		local f = ctx.at(g[1], g[2], (i * 37) % 24 - 12) * CFrame.Angles(math.rad((i * 13) % 9 - 4), 0, math.rad((i * 29) % 11 - 5))
		walls(ctx, put(ctx, parent, i % 3 == 0 and "GraveB" or "Grave", f, 1.1, true), f, 1.1, { { 3.4, 5.6, 1, 0, 0, 0 } })
	end
	for i = 0, 3 do
		put(ctx, parent, "Fence", ctx.at(50 + i * 9, 66, 0))
	end
	for _, t in ipairs({ { 86, 78, 30, 1.3 }, { 46, 92, 200, 1 }, { -116, -84, 70, 1.4 }, { 118, -90, 250, 1.3 }, { -84, -110, 10, 1.1 }, { 84, -112, 130, 1.2 }, { -88, 70, 300, 1.2 }, { 124, 60, 170, 1.3 }, { -126, 50, 20, 1.2 }, { -34, -132, 90, 1.1 }, { 36, -128, 0, 1.2 } }) do
		local f = ctx.at(t[1], t[2], t[3]) * CFrame.new(0, -0.4, 0)
		walls(ctx, put(ctx, parent, t[4] > 1.15 and "Tree" or "TreeB", f, t[4], true), f, t[4], { { 2.6, 8, 2.6, 0, 0, 0, rgb(80, 62, 88), round = true } })
	end

	-- тёплые пятна: тыквы у крепости и у спуска
	for i, p in ipairs({ { -14, -34, 10, 0.42 }, { -18, -32, 340, 0.3 }, { 14, -34, 350, 0.42 }, { 22, -36, 20, 0.28 }, { -21, -104, 330, 0.5 }, { 22, -103, 30, 0.45 }, { 57, 80, 15, 0.4 }, { -16, 92, 180, 0.4 }, { 40, -70, 340, 0.5 } }) do
		local f = ctx.at(p[1], p[2], p[3])
		put(ctx, parent, "Pumpkin", f, p[4])
		put(ctx, parent, "PumpkinEmber", f, p[4])
		if i % 2 == 1 then
			light(ctx, parent, f * CFrame.new(0, 3, -4), EMBER, 16, 1.3)
		end
	end

	-- мелочь у стен: лёгкая графика её не рисует
	local far = Instance.new("Folder")
	far.Name = "FarDetail"
	far.Parent = parent
	for i, m in ipairs({ { -128, -40, 1.4 }, { -124, -30, 0.8 }, { 128, -42, 1.5 }, { 125, -34, 0.9 }, { -78, 58, 0.9 }, { 82, 56, 1 }, { 122, 40, 1.6 }, { -36, -110, 0.8 }, { 58, -116, 1 }, { -100, -100, 1.5 }, { 102, -104, 1.3 }, { -24, -170, 0.9 }, { 24, -178, 0.8 }, { -74, 98, 1 }, { 90, 96, 1.2 } }) do
		put(ctx, far, "Mushrooms", ctx.at(m[1], m[2], i * 67), m[3])
	end
	for i, r in ipairs({ { -112, -118, 1.8 }, { 110, -120, 1.6 }, { -40, 97, 1.2 }, { 34, 98, 1.3 }, { 100, 92, 1.5 }, { -130, 24, 1.7 }, { 131, -4, 1.6 }, { -22, -120, 1.1 }, { 21, -128, 1.2 }, { -60, -138, 1.7 }, { 64, -138, 1.6 }, { -40, 186, 2 }, { 44, 187, 2.2 } }) do
		put(ctx, far, "Rubble", ctx.at(r[1], r[2], i * 53), r[3])
	end
end

return MidnightLand
