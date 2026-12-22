-- ModuleScript "LobbyGreen" -> Visuals
-- Зелень лобби: плющ и цветы на стенах, клумбы и деревья на площади, кусты между домами, лианы на обрыве замка.
-- Листва — карточки: невидимая тонкая деталь с картинкой, у которой прозрачный фон (tools/textures/make_leaves.py).
-- Город и замок игрок видит только с площади, поэтому там хватает одной карточки лицом к ней.
-- Теней и столкновений у карточек нет. Дальняя зелень лежит в папке FarDetail: лёгкая графика её не рисует.
-- Плющ на постройках ставится по габариту заготовки (LobbyHD.site), поэтому подходит и под HD-модель.

local Kit = require(script.Parent:WaitForChild("Kit"))
local City = require(script.Parent:WaitForChild("LobbyCity"))
local site = require(script.Parent:WaitForChild("LobbyHD")).site
local M = Kit.Mat

local Green = {}

-- номера картинок: tools/textures/assets.json
Green.IMAGE = {
	Ivy = 133076376895890, -- плющ от земли вверх
	Bloom = 110506405922351, -- цветущая шапка, свисает
	Vines = 85361674202579, -- то же без цветов
	Bed = 84322596014400, -- клумба, вдвое шире высоты
	Crown = 124938821082509, -- купа листвы: куст или крона
	Blossom = 89879574381258, -- она же в розовом цвету
}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local STONE, SOIL, BARK = rgb(206, 184, 144), rgb(74, 54, 40), rgb(92, 68, 48)
local TINT = { rgb(255, 255, 255), rgb(236, 246, 214), rgb(214, 232, 206), rgb(255, 244, 206) } -- разный тон одной листвы

-- Карточка w × h: середина нижнего края в cf, лицом в -Z. both — видна и сзади
local function card(parent, kind, cf, w, h, tint, both)
	local p = Kit.newPart(parent, Vector3.new(w, h, 0.1), cf * CFrame.new(0, h / 2, 0), STONE, M.Smooth)
	p.Name = "Green" .. kind
	p.Transparency = 1
	p.CastShadow = false
	for _, side in ipairs(both and { Enum.NormalId.Front, Enum.NormalId.Back } or { Enum.NormalId.Front }) do
		local d = Instance.new("Decal")
		d.Texture = "rbxassetid://" .. Green.IMAGE[kind]
		d.Face = side
		d.Color3 = tint or TINT[1]
		d.Parent = p
	end
	return p
end

-- Дерево на площади: каменная кадка, крона из трёх карточек; когда загрузятся модели, его сменит HD-дерево
local function tree(parent, cf, hd, crown)
	local k = Kit.new(parent, cf)
	Kit.solid(k.tube(9, 1.8, 0, 0.9, 0, STONE, M.Limestone))
	Kit.noShadow(k.tube(7.6, 0.2, 0, 1.85, 0, SOIL, M.Ground))
	for i = 0, 2 do
		card(parent, "Bed", cf * CFrame.Angles(0, math.rad(i * 60), 0) * CFrame.new(0, 1.8, 0), 6.6, 2.6, nil, true)
	end
	local s = site(parent, hd, cf * CFrame.new(0, 1.8, 0), { 15, 18, 15 }, { shadow = true })
	Kit.solid(Kit.new(s, cf).tube(1.5, 8, 0, 5.8, 0, BARK, M.Wood))
	for i = 0, 2 do
		card(s, crown, cf * CFrame.Angles(0, math.rad(i * 60 + 15), 0) * CFrame.new(0, 6, 0), 14, 13, nil, true)
	end
end

local function plaza(parent, c, R)
	-- рамка на полу: угол и расстояние от центра, -Z к центру
	local function at(deg, r, y)
		local x, z = City.polar(deg, r)
		return CFrame.lookAt(c + Vector3.new(x, 0, z), c) + Vector3.new(0, y or 0, 0)
	end
	-- точка на стене города: стена гранёная (звенья через 20°), карточка лежит вдоль своего звена
	local function wall(deg, y)
		local mid = math.round((deg - 10) / 20) * 20 + 10
		return at(mid, R + 3) * CFrame.new(-math.tan(math.rad(deg - mid)) * R, y, -4.1)
	end
	for _, s in ipairs({ -1, 1 }) do
		card(parent, "Ivy", wall(s * 42, 0), 11, 13)
		card(parent, "Bloom", wall(s * 42, 13), 10, 9.6)
		card(parent, "Ivy", wall(s * 66, 0), 11, 17, TINT[2])
		card(parent, "Vines", wall(s * 66, 14), 10, 8.6)
		card(parent, "Bloom", wall(s * 17, 12), 9, 10.6)
		card(parent, "Ivy", wall(s * 91, 0), 12, 19)
		card(parent, "Bloom", wall(s * 90, 13), 12, 9.6)
		-- башни у обрыва: плющ обнимает ствол тремя карточками
		for i = -1, 1 do
			card(parent, "Ivy", at(s * 104, R + 4) * CFrame.Angles(0, math.rad(i * 38), 0) * CFrame.new(0, 0, -11.2), 8.6, i == 0 and 24 or 17, TINT[1 + (i + 1) % 3])
		end
		-- клумбы по сторонам кадок с кипарисами
		for _, deg in ipairs({ 17, 42, 66 }) do
			for _, side in ipairs({ -1, 1 }) do
				card(parent, "Bed", at(s * deg, R - 3) * CFrame.new(side * 4.6, 0, 0) * CFrame.Angles(math.rad(-10), 0, 0), 5, 2.7)
			end
		end
		tree(parent, at(s * 92, 60), "Prop_CherryTree", "Blossom")
		tree(parent, at(s * 116, 61), "Prop_Oak", "Crown")
		-- низкая зелень вдоль балюстрады, замок и реку не закрывает
		for _, deg in ipairs({ 134, 148, 162 }) do
			card(parent, "Bed", at(s * deg, R - 1.4), 9, 2.9, nil, true)
		end
	end
	-- два ряда цветов вокруг чаши фонтана
	for i = 0, 11 do
		card(parent, "Bed", at(i * 30, 21.7), 8.6, 2.6, nil, true)
		card(parent, "Bed", at(i * 30 + 15, 23), 7.4, 1.9, TINT[4], true)
	end
end

local function city(near, detail, c, model)
	local rng = Random.new(41)
	-- цветы и лианы на фасадах, плющ у подножия больших зданий
	for _, m in ipairs(model:GetDescendants()) do
		local hd = m:IsA("Model") and m:GetAttribute("HD")
		if hd == "Lobby_House" then
			local cf, box = m:GetAttribute("Frame"), m:GetAttribute("Box")
			local dx, dz = cf.X - c.X, cf.Z - c.Z
			local r = math.sqrt(dx * dx + dz * dz)
			if r < 260 and rng:NextNumber() < 0.6 then
				local w = box.X * rng:NextNumber(0.42, 0.6)
				local h = w * rng:NextNumber(0.9, 1.2)
				card(r < 112 and near or detail, rng:NextNumber() < 0.6 and "Bloom" or "Vines",
					cf * CFrame.new((box.X * 0.9 - w) / 2 * (rng:NextNumber() < 0.5 and -1 or 1), box.Y / 1.3 * 0.97 - h, -box.Z / 2 - 0.3), w, h, TINT[rng:NextInteger(1, 4)])
			end
		elseif hd == "Lobby_Cathedral" or hd == "Lobby_BellTower" or hd == "Lobby_Palace" then
			local cf, box = m:GetAttribute("Frame"), m:GetAttribute("Box")
			local w = math.min(box.X * 0.4, 30)
			for _, s in ipairs({ -1, 1 }) do
				card(near, "Ivy", cf * CFrame.new(s * (box.X - w) / 2, -2, -box.Z / 2 - 0.4), w, w * rng:NextNumber(1, 1.5), TINT[rng:NextInteger(1, 3)])
			end
		end
	end
	-- кроны в просветах между домами: низ прячут крыши ряда впереди, поэтому ствол не нужен.
	-- Ряд: радиус, шаг домов, крайний угол, высота низа кроны, её размер. Каждая вторая остаётся и в лёгкой графике
	local n = 0
	for i, row in ipairs({ { 99, 12, 84, 22, 15 }, { 146, 11, 82.5, 25, 19 }, { 193, 10, 77, 27, 24 }, { 244, 9.5, 71.25, 30, 27 }, { 299, 9, 58.5, 35, 31 }, { 356, 8.5, 42.75, 41, 35 } }) do
		for deg = -row[3], row[3], row[2] do
			local a, r = deg + rng:NextNumber(-1.5, 1.5), row[1] + rng:NextNumber(-3, 3)
			-- перед собором, колокольней и дворцом чисто
			if not (i >= 2 and i <= 4 and math.abs(a + 8) < 17) and not (i == 2 and math.abs(a + 36) < 9) and not (i >= 5 and math.abs(a - 33) < 15) then
				local x, z = City.polar(a, r)
				local p = c + Vector3.new(x, City.height(x, z) + row[4] * rng:NextNumber(0.85, 1.2), z)
				local w = row[5] * rng:NextNumber(0.85, 1.25)
				n += 1
				card(n % 2 == 0 and near or detail, i <= 3 and rng:NextNumber() < 0.14 and "Blossom" or "Crown",
					CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z)), w, w * rng:NextNumber(0.9, 1.1), TINT[rng:NextInteger(1, 4)])
			end
		end
	end
end

local function castle(near, detail, c, model)
	local rng = Random.new(43)
	local far = model:FindFirstChild("FarCastle")
	local ground = c.Y + City.CASTLE_Y
	for _, m in ipairs(far and far:GetDescendants() or {}) do
		local hd = m:IsA("Model") and m:GetAttribute("HD")
		if hd == "Lobby_CastleWall" then
			local cf, box = m:GetAttribute("Frame"), m:GetAttribute("Box")
			if cf.LookVector.X > 0.2 then -- звено смотрит на площадь
				local w = math.min(box.X * 0.5, 34)
				card(near, "Ivy", cf * CFrame.new(box.X * rng:NextNumber(-0.16, 0.16), -1, -box.Z / 2 - 0.3), w, w * rng:NextNumber(0.8, 1.1), TINT[3])
				-- по подпорной стене вниз, к обрыву
				card(near, "Vines", cf * CFrame.new(box.X * rng:NextNumber(-0.1, 0.1), -30, -box.Z / 2 - 0.5), w * 1.2, 31, TINT[2])
			end
		elseif hd == "Lobby_CastleTower" then
			local cf, box = m:GetAttribute("Frame"), m:GetAttribute("Box")
			if cf.X > c.X - 330 and cf.Y < ground - 12 and box.X < 38 then -- башни кольца, не привратные
				local w = box.X * 0.75
				local p = Vector3.new(cf.X, ground - 14, cf.Z)
				card(near, "Ivy", CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z)) * CFrame.new(0, 0, -box.Z / 2 - 0.3), w, w * rng:NextNumber(1.6, 2.1), TINT[rng:NextInteger(1, 3)])
			end
		end
	end
	-- кусты на уступах обрыва острова: идём от реки к замку, пока скала не поднимется до нужной высоты.
	-- Середина (|z| < 36) свободна: там терраса караула и водопады
	local n = 0
	for z = -165, 165, 11 do
		for _, level in ipairs({ -46, -18, 6 }) do
			local zz = z + rng:NextNumber(-5, 5)
			if math.abs(zz) > 36 and rng:NextNumber() < 0.8 then
				local goal = level + rng:NextNumber(-8, 8)
				for x = -128, -330, -2 do
					if City.height(x, zz) >= goal then
						local w = rng:NextNumber(14, 25)
						local p = c + Vector3.new(x + 6, goal - 5, zz)
						n += 1
						card(n % 2 == 0 and near or detail, rng:NextNumber() < 0.72 and "Crown" or "Vines", CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z)),
							w, w * rng:NextNumber(0.7, 1), TINT[rng:NextInteger(1, 4)])
						break
					end
				end
			end
		end
	end
end

-- model — готовая площадь с городом и замком (LobbyCastle.build), c — центр площади, R — её радиус
function Green.build(model, c, R)
	local near = Instance.new("Folder")
	near.Name = "Green"
	local detail = Instance.new("Folder")
	detail.Name = "FarDetail"
	detail.Parent = near
	city(near, detail, c, model)
	castle(near, detail, c, model)
	plaza(near, c, R)
	near.Parent = model
	return near
end

return Green
