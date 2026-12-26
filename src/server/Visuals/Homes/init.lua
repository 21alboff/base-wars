-- ModuleScript "Homes" -> Visuals
-- Локации своей базы: общая часть для всех рас. Что строить и где, описывает Shared.HomeWorlds.<Раса>Home,
-- как строить — модуль <Раса>Land рядом (docs/home-worlds.md). Здесь рельеф, невидимый край, места под здания и HD-модели.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local HomeWorlds = require(Shared:WaitForChild("HomeWorlds"))
local Rules = require(Shared:WaitForChild("HomeBaseRules"))
local Config = require(Shared:WaitForChild("Config"))
local Visuals = script.Parent
local Kit = require(Visuals:WaitForChild("Kit"))
local LobbyHD = require(Visuals:WaitForChild("LobbyHD"))

local Works = require(script:WaitForChild("Works"))

local Homes = {}

local LANDS = {
	Kingdom = require(script:WaitForChild("KingdomLand")),
	Midnight = require(script:WaitForChild("MidnightLand")),
	Temple = require(script:WaitForChild("TempleLand")),
	Pirates = require(script:WaitForChild("PiratesLand")),
}

-- Рамка места: spec = { x, z, yaw, y? }. Без y стоит на земле локации.
function Homes.frame(land, origin, spec)
	return origin * CFrame.new(spec.x, spec.y or land.height(spec.x, spec.z), spec.z) * CFrame.Angles(0, math.rad(spec.yaw or 0), 0)
end

------------------------------------------------------------------
-- Рельеф
------------------------------------------------------------------
local V = 4 -- воксель Roblox
local CHUNK = 64
local NEAR = 96 -- земля у точки появления и у центра ложится сразу, остальная следующими кадрами

-- Один кусок рельефа. Клетка: сначала land.cell(x, y, z, h), если он есть, иначе земля по height, вода и своды.
local function paintChunk(terrain, land, origin, x0, z0)
	local bottom, top = land.bottom or -40, land.top or 60
	local ny, n = (top - bottom) / V, CHUNK / V
	local materials, occupancy = table.create(n), table.create(n)
	local Air, Water = Enum.Material.Air, Enum.Material.Water
	for i = 1, n do
		materials[i], occupancy[i] = table.create(ny), table.create(ny)
		for j = 1, ny do
			materials[i][j], occupancy[i][j] = table.create(n, Air), table.create(n, 0)
		end
	end
	local any = false
	for i = 1, n do
		for k = 1, n do
			local x, z = x0 + (i - 0.5) * V, z0 + (k - 0.5) * V
			local h = land.ground and land.ground(x, z) or land.height(x, z) -- nil: земли здесь нет
			local roof = land.ceiling and land.ceiling(x, z)
			local skin = h and land.material and Enum.Material[land.material(x, z, h)] or Enum.Material.Grass
			local rock = Enum.Material[land.rock or "Rock"]
			for j = 1, ny do
				local y = bottom + (j - 1) * V -- низ клетки
				local m, o = nil, 0
				if land.cell then
					local name, fill = land.cell(x, y + V / 2, z, h)
					if name then
						m, o = Enum.Material[name], fill or 1
					end
				end
				if not m then
					local kind, fill = Rules.voxel(land, y, h, roof)
					m, o = kind == "skin" and skin or kind == "rock" and rock or kind == "water" and Water or nil, fill
				end
				if m and o > 0 then
					materials[i][j][k], occupancy[i][j][k] = m, o
					any = true
				end
			end
		end
	end
	if any then
		local p = origin.Position + Vector3.new(x0, bottom, z0)
		terrain:WriteVoxels(Region3.new(p, p + Vector3.new(CHUNK, top - bottom, CHUNK)), V, materials, occupancy)
	end
end

-- Возвращает { paint, clear }: положить рельеф локации и убрать его. Старое дописывание прекращается само.
local function ground(land, origin)
	local terrain = workspace.Terrain
	local reach = math.ceil((land.reach or land.radius) / CHUNK) * CHUNK
	local bottom, top = land.bottom or -40, land.top or 60
	local run = 0
	local list = {}
	for x = -reach, reach - CHUNK, CHUNK do
		for z = -reach, reach - CHUNK, CHUNK do
			local cx, cz = x + CHUNK / 2, z + CHUNK / 2
			local d = math.min(math.sqrt(cx * cx + cz * cz), math.sqrt((cx - land.spawn.x) ^ 2 + (cz - land.spawn.z) ^ 2))
			table.insert(list, { x = x, z = z, d = d })
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	-- море за куском рельефа (land.sea): та же вода и дно, чтобы у края не было шва. Четыре блока вокруг квадрата reach
	local function sea(water, sand)
		local s = land.sea
		if not s then
			return
		end
		for _, r in ipairs({ { -s.side, s.side, -s.front, -reach }, { -s.side, s.side, reach, s.back }, { -s.side, -reach, -reach, reach }, { reach, s.side, -reach, reach } }) do
			local function fill(low, high, material)
				terrain:FillBlock(origin * CFrame.new((r[1] + r[2]) / 2, (low + high) / 2, (r[3] + r[4]) / 2), Vector3.new(r[2] - r[1], high - low, r[4] - r[3]), material)
			end
			fill(bottom, land.water, water)
			if sand then
				fill(bottom, s.bed, sand)
			end
		end
	end
	local g = {}
	function g.paint()
		run += 1
		local mine = run
		sea(Enum.Material.Water, Enum.Material.Sand)
		local i = 1
		while list[i] and list[i].d < NEAR do
			paintChunk(terrain, land, origin, list[i].x, list[i].z)
			i += 1
		end
		task.spawn(function()
			while list[i] do
				task.wait()
				if run ~= mine then
					return
				end
				for _ = 1, 3 do
					if list[i] then
						paintChunk(terrain, land, origin, list[i].x, list[i].z)
						i += 1
					end
				end
			end
		end)
	end
	function g.clear()
		run += 1
		terrain:FillBlock(origin * CFrame.new(0, (bottom + top) / 2, 0), Vector3.new(2 * reach, top - bottom, 2 * reach), Enum.Material.Air)
		sea(Enum.Material.Air)
	end
	return g
end

------------------------------------------------------------------
-- Невидимый край: многоугольник land.border, за него не выйти. Верх стены land.borderTop, если горы у края выше обычного
------------------------------------------------------------------
local function border(land, origin, parent)
	local f = Instance.new("Folder")
	f.Name = "Edge"
	local list = land.border
	local low, top = -40, land.borderTop or 120
	local up = Vector3.new(0, (low + top) / 2, 0)
	for i, a in ipairs(list) do
		local b = list[i % #list + 1]
		local pa, pb = Vector3.new(a[1], 0, a[2]), Vector3.new(b[1], 0, b[2])
		local p = Kit.newPart(f, Vector3.new(2, top - low, (pb - pa).Magnitude + 2), origin * CFrame.lookAt((pa + pb) / 2 + up, pb + up),
			Color3.new(1, 1, 1))
		p.Transparency = 1
		p.CanCollide = true
		p.CastShadow = false
	end
	f.Parent = parent
end

------------------------------------------------------------------
-- Места под здания
------------------------------------------------------------------
-- Пустое место: колышки с верёвкой по углам. Своё место модуль расы рисует в <Раса>Land.emptyPlot(ctx, plot, k, parent).
local function emptyPlot(k, plot)
	local c = Kit.C
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			k.box(0.6, 2.6, 0.6, sx * plot.w / 2, 1.3, sz * plot.d / 2, c.wood, Kit.Mat.Wood)
		end
		Kit.noShadow(k.box(0.15, 0.15, plot.d, sx * plot.w / 2, 2.2, 0, c.rope, Kit.Mat.Fabric))
		Kit.noShadow(k.box(plot.w, 0.15, 0.15, 0, 2.2, sx * plot.d / 2, c.rope, Kit.Mat.Fabric))
	end
	Kit.noShadow(k.box(plot.w - 1, 0.3, plot.d - 1, 0, 0.1, 0, Color3.fromRGB(124, 100, 72), Kit.Mat.Ground))
end

-- Ставит на место здание (built) или пустую площадку. Прежнее содержимое места убирается. Ошибка постройки бросается.
function Homes.setPlot(home, plot, built)
	local holder = Instance.new("Model")
	holder.Name = "Plot_" .. plot.id
	holder:SetAttribute("Plot", plot.id)
	holder:SetAttribute("Built", built == true)
	local frame = Homes.frame(home.land, home.origin, plot)
	local builder = LANDS[home.race]
	local ok, err = pcall(function()
		if built then
			builder.building(home.ctx, plot, frame, holder)
			if plot.work then
				Works.staff(plot, frame, holder)
			end
		elseif builder.emptyPlot then
			builder.emptyPlot(home.ctx, plot, frame, holder)
		else
			emptyPlot(Kit.new(holder, frame), plot)
		end
	end)
	if not ok then
		holder:Destroy()
		error("здание " .. plot.id .. ": " .. tostring(err))
	end
	Kit.trimShadows(holder, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
	local old = home.model:FindFirstChild(holder.Name)
	if old then
		old:Destroy()
	end
	holder.Parent = home.model
	Homes.dress(holder)
	return holder
end

-- Жилые дома: на новом острове их нет, с каждым купленным зданием (built — сколько их) встают следующие.
-- Число стоящих домов лежит в атрибуте Houses: по нему жители выбирают двери (HomeResidents).
function Homes.village(home, built)
	local land, builder = home.land, LANDS[home.race]
	local want = HomeWorlds.houses(land, built)
	local have = home.model:GetAttribute("Houses") or 0
	while have < want do
		have += 1
		local house = Instance.new("Model")
		house.Name = "House_" .. have
		local ok, err = pcall(builder.house, home.ctx, have, house)
		if not ok then
			house:Destroy()
			error("дом " .. have .. ": " .. tostring(err))
		end
		Kit.trimShadows(house, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
		house.Parent = home.model
		home.model:SetAttribute("Houses", have)
		Homes.dress(house)
	end
end

-- Лесопилка или рудник (id) в holder: здание (built) или пустая площадка. home — своя локация расы или nil.
function Homes.work(home, race, id, frame, holder, built)
	local land = LANDS[race]
	if not built then
		Works.empty(frame, holder)
	elseif home and land and land.work then
		land.work(home.ctx, id, frame, holder)
	else
		Works[id](frame, holder)
	end
	Kit.trimShadows(holder, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
end

-- Будущее здание на пустом месте: белая модель Ghost, невидимая, пока игрок не подойдёт. Показывает её
-- у себя клиент (HomePlots). Собирается в фоне: сначала ждёт HD-модели, потом остаётся только форма.
local GHOST_PARTS = 60
function Homes.ghost(home, plot, holder)
	task.spawn(function()
		task.wait(1) -- сначала сам остров
		if not holder:IsDescendantOf(workspace) then
			return
		end
		local ghost = Instance.new("Model")
		ghost.Name = "Ghost"
		local ok, err = pcall(function()
			LANDS[home.race].building(home.ctx, plot, Homes.frame(home.land, home.origin, plot), ghost)
			LobbyHD.apply(ghost)
		end)
		local parts = {}
		for _, d in ipairs(ghost:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 0.95 then
				table.insert(parts, d)
			end
		end
		if not ok or not holder:IsDescendantOf(workspace) then
			if not ok then
				warn("Своя база, контур " .. plot.id .. ": " .. tostring(err))
			end
			ghost:Destroy()
			return
		end
		table.sort(parts, function(a, b)
			return a.Size.Magnitude > b.Size.Magnitude
		end)
		local clean = Instance.new("Model")
		clean.Name = "Ghost"
		for i = 1, math.min(#parts, GHOST_PARTS) do
			local p = parts[i]
			for _, d in ipairs(p:GetChildren()) do
				if not d:IsA("DataModelMesh") then
					d:Destroy()
				end
			end
			if p:IsA("MeshPart") then
				p.TextureID = ""
			end
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Kit.Mat.Smooth
			p.Color = Color3.new(1, 1, 1)
			p.Transparency = 1
			p.Parent = clean
		end
		ghost:Destroy()
		clean.Parent = holder
	end)
end

-- Табличка с ценой у переднего края места. Возвращает деталь, на которую вешается кнопка
function Homes.board(home, plot, holder, price, rate)
	local frame = Homes.frame(home.land, home.origin, plot) * CFrame.new(0, 0, -plot.d / 2 - 1)
	return Works.board(frame, holder, plot.name, price, rate)
end

-- Управляющий на пристани
function Homes.steward(frame, parent)
	return require(Visuals:WaitForChild("QuestGoblin")).place(parent, frame)
end

-- Стол управляющего с договором
function Homes.desk(frame, holder)
	Works.desk(frame, holder)
end

------------------------------------------------------------------
-- HD-модели: заготовки LobbyHD.site одеваются следующими кадрами, пока модель стоит в мире
------------------------------------------------------------------
function Homes.dress(model)
	task.spawn(function()
		local ok, err = pcall(LobbyHD.apply, model)
		if not ok then
			warn("Своя база, HD-модели: " .. tostring(err))
		end
	end)
end

------------------------------------------------------------------
-- Локация целиком
------------------------------------------------------------------
-- Есть ли у расы своя локация (иначе база строится по-старому, Visuals.buildHomeCastle)
function Homes.has(race)
	return LANDS[race] ~= nil and LANDS[race] ~= false and not HomeWorlds.get(race).classic
end

-- Строит локацию расы в model (модель уже в мире). built — набор id построенных зданий.
-- Возвращает home = { race, land, origin, model, ground = { paint, clear } }.
function Homes.build(race, origin, model, built)
	local land = HomeWorlds.get(race)
	local home = { race = race, land = land, origin = origin, model = model, ground = ground(land, origin) }
	local ctx = {
		race = race,
		land = land,
		origin = origin,
		model = model,
		Kit = Kit,
		site = LobbyHD.site, -- заготовка под HD-модель
		at = function(x, z, yaw, y) -- рамка на земле локации
			return Homes.frame(land, origin, { x = x, z = z, yaw = yaw, y = y })
		end,
	}
	-- На сколько опустить то, что стоит на склоне, чтобы нижний край не висел: r — радиус основания
	function ctx.sink(x, z, r)
		local at = land.ground or land.height
		local h = at(x, z) or 0
		local low = math.min(at(x + r, z) or h, at(x - r, z) or h, at(x, z + r) or h, at(x, z - r) or h)
		return math.min(h - low, 1.5)
	end
	home.ctx = ctx
	home.ground.paint()
	local ok, err = pcall(function()
		if land.castle then
			Homes.castle(race, origin, model) -- замок из матча, задаёт Visuals (он знает Homes, а не наоборот)
		end
		local scene = Instance.new("Model")
		scene.Name = "Land"
		scene.Parent = model
		LANDS[race].build(ctx, scene)
		border(land, origin, model)
		Kit.trimShadows(scene, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
		Homes.dress(scene)
		for _, plot in ipairs(land.plots) do
			Homes.setPlot(home, plot, built[plot.id] == true)
		end
		Homes.village(home, HomeWorlds.count(land, built))
	end)
	if not ok then
		home.ground.clear() -- модель уберёт HomeBase, а рельеф знает только эта функция
		error(err, 0)
	end
	return home
end

return Homes
