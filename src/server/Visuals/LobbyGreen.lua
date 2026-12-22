-- ModuleScript "LobbyGreen" -> Visuals
-- Природа лобби, Греция: оливы, кипарисы и сосны-зонтики, маквис, олеандры, лаванда, сухая трава,
-- плющ и бугенвиллея на стенах. Площадь, рощи по обе стороны от неё, город и обрыв замка.
-- Растения — меши Green_* (tools/textures/make_foliage.py): ветки делятся на меньшие, листва — резные веточки
-- с общей картинки. Каждое стоит заготовкой LobbyHD.site: до загрузки моделей её замещает плоская карточка
-- (tools/textures/make_leaves.py). Тени дают только деревья площади, столкновений нет ни у чего, кроме стволов на ней.
-- Около половины дальних растений лежит в папке FarDetail: лёгкая графика их не рисует.

local ServerStorage = game:GetService("ServerStorage")

local Kit = require(script.Parent:WaitForChild("Kit"))
local City = require(script.Parent:WaitForChild("LobbyCity"))
local site = require(script.Parent:WaitForChild("LobbyHD")).site
local M = Kit.Mat

local Green = {}

-- номера картинок для карточек: tools/textures/assets.json
Green.IMAGE = {
	Ivy = 133076376895890, -- плющ от земли вверх
	Bloom = 110506405922351, -- цветущая шапка, свисает
	Bed = 84322596014400, -- клумба, вдвое шире высоты
	Crown = 124938821082509, -- купа листвы
}

-- Растение: карточка-замена и её ширина в долях высоты
local PLANT = {
	Olive = { "Crown", 1.2 },
	Pine = { "Crown", 0.9 },
	Cypress = { "Crown", 0.28 },
	Maquis = { "Crown", 1.3 },
	Oleander = { "Bed", 1.3 },
	Lavender = { "Bed", 1.4 },
	Grass = { "Bed", 1.5 },
	Flowers = { "Bed", 2 },
	Ivy = { "Ivy" },
	Bougain = { "Bloom" },
}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local STONE, SOIL, BARK = rgb(206, 184, 144), rgb(74, 54, 40), rgb(92, 68, 48)

-- Карточка w × h: середина нижнего края в cf, лицом в -Z
local function card(parent, kind, cf, w, h)
	local p = Kit.newPart(parent, Vector3.new(w, h, 0.1), cf * CFrame.new(0, h / 2, 0), STONE, M.Smooth)
	p.Name = "Green" .. kind
	p.Transparency = 1
	p.CastShadow = false
	local d = Instance.new("Decal")
	d.Texture = "rbxassetid://" .. Green.IMAGE[kind]
	d.Face = Enum.NormalId.Front
	d.Parent = p
end

-- Дерево, куст или пучок высотой h. cf — земля под ним, -Z к зрителю; turn — поворот самой модели
local function plant(parent, name, cf, h, turn, opts)
	local s = site(parent, "Green_" .. name, cf * CFrame.Angles(0, turn or 0, 0), { h * 3, h, h * 3 }, opts)
	card(s, PLANT[name][1], cf, h * PLANT[name][2], h)
	return s
end

-- Ковёр плюща или бугенвиллеи w × h на стене. cf — середина нижнего края на самой стене, -Z наружу
local function climb(parent, name, cf, w, h)
	local s = site(parent, "Green_" .. name, cf * CFrame.new(0, 0, -1), { w, h, 2.2 }, { exact = true })
	card(s, PLANT[name][1], cf * CFrame.new(0, 0, -0.3), w, h)
end

-- Дерево на площади в каменной кадке, под ним цветы
local function tub(parent, cf, name, h, turn)
	local k = Kit.new(parent, cf)
	Kit.solid(k.tube(9, 1.8, 0, 0.9, 0, STONE, M.Limestone))
	Kit.noShadow(k.tube(7.6, 0.2, 0, 1.85, 0, SOIL, M.Ground))
	for i = 0, 3 do
		local around = cf * CFrame.Angles(0, math.rad(i * 90 + 45), 0) * CFrame.new(0, 1.8, -2.6)
		plant(parent, i % 2 == 0 and "Lavender" or "Flowers", around, i % 2 == 0 and 2.2 or 1.6)
	end
	local s = plant(parent, name, cf * CFrame.new(0, 1.8, 0), h, turn, { shadow = true })
	Kit.solid(Kit.new(s, cf).tube(1.5, 8, 0, 5.8, 0, BARK, M.Wood))
end

local function plaza(parent, c, R, model)
	-- рамка на полу: угол и расстояние от центра, -Z к центру
	local function at(deg, r, y)
		local x, z = City.polar(deg, r)
		return CFrame.lookAt(c + Vector3.new(x, 0, z), c) + Vector3.new(0, y or 0, 0)
	end
	-- точка на стене города: стена гранёная (звенья через 20°), ковёр лежит вдоль своего звена
	local function wall(deg, y)
		local mid = math.round((deg - 10) / 20) * 20 + 10
		return at(mid, R + 3) * CFrame.new(-math.tan(math.rad(deg - mid)) * R, y, -3.6)
	end
	for _, s in ipairs({ -1, 1 }) do
		climb(parent, "Bougain", wall(s * 17, 11), 9, 11.6)
		climb(parent, "Ivy", wall(s * 42, 0), 10, 13)
		climb(parent, "Bougain", wall(s * 42, 12), 10, 10.6)
		climb(parent, "Ivy", wall(s * 66, 0), 11, 21)
		climb(parent, "Ivy", wall(s * 91, 0), 11, 16)
		climb(parent, "Bougain", wall(s * 90, 11), 13, 11.6)
		climb(parent, "Ivy", at(s * 104, R + 4) * CFrame.new(0, 0, -8.2), 9.5, 27) -- башня у обрыва: радиус ствола модели около 9
		-- лаванда и цветы по сторонам кадок с кипарисами
		for _, deg in ipairs({ 17, 42, 66 }) do
			for _, side in ipairs({ -1, 1 }) do
				plant(parent, side == s and "Lavender" or "Flowers", at(s * deg, R - 3) * CFrame.new(side * 4.4, 0, 0), side == s and 3 or 2.4, deg)
			end
		end
		tub(parent, at(s * 92, 60), "Olive", 15, s)
		tub(parent, at(s * 116, 61), "Pine", 23, s)
		-- низкая зелень вдоль балюстрады, замок и реку не закрывает
		for _, deg in ipairs({ 134, 148, 162 }) do
			plant(parent, "Lavender", at(s * (deg - 2), R - 1.6), 2.9, deg)
			plant(parent, deg == 148 and "Oleander" or "Flowers", at(s * (deg + 1.6), R - 1.8), deg == 148 and 3.4 or 2.4, deg)
		end
	end
	-- лаванда и луговые цветы вокруг чаши фонтана
	for i = 0, 15 do
		plant(parent, i % 2 == 0 and "Lavender" or "Flowers", at(i * 22.5, 22.3), i % 2 == 0 and 2.7 or 2.1, i * 1.3)
	end
	-- кипарисы у стены: кадка остаётся, дерево становится мешем
	for _, m in ipairs(model:GetChildren()) do
		if m:IsA("Model") and m:GetAttribute("HD") == "Lobby_Cypress" then
			for _, p in ipairs(m:GetChildren()) do
				if p:IsA("BasePart") and p.CanCollide then
					p.Parent = parent
				end
			end
			m:SetAttribute("HD", "Green_Cypress")
			m:SetAttribute("Frame", m:GetAttribute("Frame") * CFrame.new(0, 2.2, 0))
			m:SetAttribute("Box", Vector3.new(30, 14.5, 30))
		end
	end
end

local function city(near, detail, c, model)
	local rng = Random.new(41)
	for _, m in ipairs(model:GetDescendants()) do
		local hd = m:IsA("Model") and m:GetAttribute("HD")
		if hd == "Lobby_House" then -- плети на фасадах двух ближних рядов
			local cf, box = m:GetAttribute("Frame"), m:GetAttribute("Box")
			local r = math.sqrt((cf.X - c.X) ^ 2 + (cf.Z - c.Z) ^ 2)
			if r < 150 and rng:NextNumber() < 0.55 then
				local w = box.X * rng:NextNumber(0.42, 0.6)
				local h = w * rng:NextNumber(0.9, 1.2)
				climb(r < 112 and near or detail, rng:NextNumber() < 0.65 and "Bougain" or "Ivy",
					cf * CFrame.new((box.X * 0.9 - w) / 2 * (rng:NextNumber() < 0.5 and -1 or 1), box.Y / 1.3 * 0.97 - h, -box.Z / 2 + 0.6), w, h)
			end
		elseif hd == "Lobby_Cathedral" or hd == "Lobby_BellTower" or hd == "Lobby_Palace" then
			local cf, box = m:GetAttribute("Frame"), m:GetAttribute("Box")
			local w = math.min(box.X * 0.4, 30)
			for _, s in ipairs({ -1, 1 }) do
				climb(near, "Ivy", cf * CFrame.new(s * (box.X - w) / 2, -20, -box.Z / 2), w, 18 + w * rng:NextNumber(0.8, 1.3))
			end
		elseif hd == "Prop_Oak" or hd == "Lobby_Cypress" and m:FindFirstAncestor("City") then -- деревья города
			local box = m:GetAttribute("Box")
			m:SetAttribute("HD", hd == "Lobby_Cypress" and "Green_Cypress" or rng:NextNumber() < 0.6 and "Green_Olive" or "Green_Pine")
			m:SetAttribute("Box", Vector3.new(box.Y * 3, box.Y * 1.15, box.Y * 3))
		end
	end
	-- деревья в просветах между домами, выше крыш. Ряд: радиус, шаг, крайний угол, высота дерева
	local n = 0
	for i, row in ipairs({ { 99, 24, 84, 47 }, { 146, 22, 82.5, 56 }, { 193, 20, 77, 64 }, { 244, 19, 71.25, 72 }, { 299, 18, 58.5, 80 } }) do
		for deg = -row[3], row[3], row[2] do
			local a, r = deg + rng:NextNumber(-1, 1), row[1] + rng:NextNumber(-3, 3)
			-- перед собором, колокольней и дворцом чисто
			if not (i >= 2 and i <= 4 and math.abs(a + 8) < 17) and not (i == 2 and math.abs(a + 36) < 9) and not (i >= 5 and math.abs(a - 33) < 15) then
				local x, z = City.polar(a, r)
				local p = c + Vector3.new(x, City.height(x, z) - 1, z)
				n += 1
				plant(n % 3 > 0 and near or detail, rng:NextNumber() < 0.68 and "Cypress" or "Pine",
					CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z)), row[4] * rng:NextNumber(0.85, 1.15), a)
			end
		end
	end
end

-- Рощи по обе стороны площади, за её пределами: от стены города до обрыва. Чем дальше, тем крупнее деревья
local function groves(near, detail, c)
	local rng = Random.new(47)
	local n = 0
	for _, s in ipairs({ -1, 1 }) do
		for i, r0 in ipairs({ 84, 97, 112, 129, 148, 169, 192, 217 }) do
			local step = 620 / r0 -- около 11 стадов вдоль дуги, дальше реже
			for deg = 95 + (i % 2) * step / 2, 142, step * (1 + i * 0.08) do
				local x, z = City.polar(s * (deg + rng:NextNumber(-1.2, 1.2)), r0 + rng:NextNumber(-3, 3))
				local y = City.height(x, z)
				if y > -26 then
					local p = c + Vector3.new(x, y - 0.6, z)
					local cf = CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z))
					local turn, q = rng:NextNumber(0, 6), rng:NextNumber()
					local steep = y < -5 -- на самом обрыве растут кусты и сосны
					n += 1
					local parent = n % 2 == 0 and near or detail
					if i <= 2 and not steep then -- у балюстрады низко: лаванда рядами, трава, кусты
						local name = q < 0.45 and "Lavender" or q < 0.62 and "Grass" or q < 0.82 and "Oleander" or "Maquis"
						plant(parent, name, cf, (name == "Lavender" or name == "Grass") and 4 or 6.5 * rng:NextNumber(0.9, 1.3), turn)
						if i == 2 and n % 3 == 0 then
							plant(near, q < 0.5 and "Cypress" or "Olive", cf * CFrame.new(4, 0, 5), (q < 0.5 and 30 or 17) * rng:NextNumber(0.85, 1.15), turn)
						end
					elseif steep then
						plant(parent, q < 0.3 and "Pine" or "Maquis", cf, q < 0.3 and 24 or 10 * rng:NextNumber(0.8, 1.3), turn)
					else
						local name = q < 0.4 and "Olive" or q < 0.66 and "Cypress" or q < 0.86 and "Pine" or "Maquis"
						local h = ({ Olive = 17, Cypress = 33, Pine = 28, Maquis = 9 })[name]
						plant(parent, name, cf, h * (0.85 + r0 / 500) * rng:NextNumber(0.85, 1.2), turn)
					end
				end
			end
		end
	end
end

local function castle(near, detail, c, model)
	local rng = Random.new(43)
	local far = model:FindFirstChild("FarCastle")
	for _, m in ipairs(far and far:GetDescendants() or {}) do
		if m:IsA("Model") and m:GetAttribute("HD") == "Lobby_CastleWall" then
			local cf, box = m:GetAttribute("Frame"), m:GetAttribute("Box")
			if cf.LookVector.X > 0.2 then -- звено смотрит на площадь: плющ снизу и плети по подпорной стене
				local w = math.min(box.X * 0.5, 34)
				climb(near, "Ivy", cf * CFrame.new(box.X * rng:NextNumber(-0.16, 0.16), -1, -box.Z / 2 + 1), w, w * rng:NextNumber(0.8, 1.1))
				climb(near, "Ivy", cf * CFrame.new(box.X * rng:NextNumber(-0.1, 0.1), -30, -box.Z / 2 + 0.6), w * 1.2, 31)
			end
		end
	end
	-- склон острова: идём от реки к замку, пока скала не поднимется до нужной высоты. Наверху, под стенами, кипарисы
	-- и сосны, ниже оливы и маквис. Середина (|z| < 36) свободна: там терраса караула и водопады
	local n = 0
	for z = -172, 172, 10 do
		for i, level in ipairs({ -50, -24, 0, 11 }) do
			local zz = z + rng:NextNumber(-4, 4)
			if math.abs(zz) > 38 and not (math.abs(math.abs(zz) - 66) < 9) and rng:NextNumber() < 0.86 then
				local goal = level + rng:NextNumber(-7, 3)
				for x = -128, -330, -2 do
					if City.height(x, zz) >= goal then
						local q, p = rng:NextNumber(), c + Vector3.new(x + 1, goal - 3, zz)
						local name = i >= 3 and (q < 0.5 and "Cypress" or q < 0.78 and "Pine" or "Olive") or (q < 0.2 and "Pine" or q < 0.4 and "Olive" or "Maquis")
						local h = ({ Cypress = 36, Pine = 30, Olive = 20, Maquis = 13 })[name]
						n += 1
						plant(n % 5 < 3 and near or detail, name, CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z)), h * rng:NextNumber(0.8, 1.2), q * 6)
						break
					end
				end
			end
		end
	end
end

-- Одевает загруженные модели Green_* в общую картинку листвы (ServerStorage.GreenSkin). Зовут до LobbyHD.apply:
-- у шаблона прозрачность картинки задаётся только через SurfaceAppearance, а его в файле GLB передать нельзя.
function Green.skin()
	local folder, skin = ServerStorage:FindFirstChild("HDModels"), ServerStorage:FindFirstChild("GreenSkin")
	if not (folder and skin) then
		return
	end
	for _, m in ipairs(folder:GetChildren()) do
		if m.Name:sub(1, 6) == "Green_" and not m:GetAttribute("Skinned") then
			m:SetAttribute("Skinned", true)
			local parts = m:GetDescendants()
			table.insert(parts, m)
			for _, p in ipairs(parts) do
				if p:IsA("MeshPart") then
					local old = p:FindFirstChildOfClass("SurfaceAppearance")
					if old then
						old:Destroy()
					end
					p.Color = rgb(150, 160, 110) -- у чёрной детали листья получают тёмную кайму
					p.Material = M.Smooth
					skin:Clone().Parent = p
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
	groves(near, detail, c)
	castle(near, detail, c, model)
	plaza(near, c, R, model)
	near.Parent = model
	return near
end

return Green
