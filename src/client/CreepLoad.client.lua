-- LocalScript "CreepLoad" -> StarterPlayerScripts
-- Пока телефон качает подробную модель существа (дочерняя «HD»), игрок видит существо из деталей.
-- Сервер прячет детали, как только модель есть у него самого, а у игрока сетка в это время может ещё ехать: зверь или
-- босс бил бы невидимым. Поэтому здесь детали возвращаются на экран и прячутся, когда сетка точно приехала.
-- Работает для лагерей (workspace.Creeps) и для Арены (метка TrialBosses.TAG). Меняется только картинка у этого игрока.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrialBosses = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrialBosses"))

local GRACE = 0.3 -- столько ждём, прежде чем показать детали: на обычной сети модель успевает и ничего не мелькает
local RETRY, RETRY_MAX = 3, 60
local LOOK = 0.25 -- так часто смотрим, не приехала ли сетка
local LONG, SLOW = 60, 2 -- не приехала за минуту: смотрим реже, она может не прийти совсем

local ready = {} -- [сетка] = true: у игрока уже есть, следующие такие звери приходят сразу готовыми
local seen = setmetatable({}, { __mode = "k" })

local function status(id)
	local ok, s = pcall(ContentProvider.GetAssetFetchStatus, ContentProvider, id)
	return ok and s == Enum.AssetFetchStatus.Success
end

local function meshesOf(hd)
	local list = {}
	for _, d in ipairs(hd:GetDescendants()) do
		if d:IsA("MeshPart") then
			table.insert(list, d)
		end
	end
	if hd:IsA("MeshPart") then
		table.insert(list, hd)
	end
	return list
end

-- Все сетки модели уже здесь? Без картинки зверь хотя бы виден, поэтому судим по сеткам.
-- Сетки одной модели доходят с сервера не разом: сколько их всего, сервер пишет в Meshes (HDModels.fitExact)
local function here(hd)
	local meshes = meshesOf(hd)
	for _, p in ipairs(meshes) do
		if not ready[p.MeshId] then
			if not status(p.MeshId) then
				return false
			end
			ready[p.MeshId] = true
		end
	end
	return #meshes >= math.max(1, hd:GetAttribute("Meshes") or 1)
end

local function stand(model, hd)
	if seen[hd] or here(hd) then
		return
	end
	seen[hd] = true
	local shown, veiled, swapped, done = {}, {}, false, false
	local since = os.clock()
	local function pace(t)
		return os.clock() - since > LONG and SLOW or t
	end
	-- Детали на экран, а сетки, которые приехали раньше остальных, пока прячем. Зовётся не раз: деталь или сетка
	-- может дойти до телефона и позже
	local function swap()
		for _, p in ipairs(model:GetChildren()) do
			if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" and p.Transparency >= 1 then
				p.Transparency = 0
				table.insert(shown, p)
			end
		end
		for _, p in ipairs(meshesOf(hd)) do
			veiled[p] = true
			p.LocalTransparencyModifier = 1 -- каждый раз заново: конец показа (TrialBoss.hideReal) открывает всю модель
		end
	end
	task.delay(GRACE, function()
		if not done and model.Parent then
			swapped = true
			swap()
		end
	end)
	task.spawn(function() -- просит скачать; не вышло — просит ещё, всё реже
		local pause = RETRY
		while not done do
			local meshes = meshesOf(hd)
			if #meshes > 0 then
				local good, ask = {}, {}
				for _, p in ipairs(meshes) do
					if not ready[p.MeshId] then
						table.insert(ask, p)
					end
				end
				pcall(ContentProvider.PreloadAsync, ContentProvider, ask, function(id, s)
					good[id] = s == Enum.AssetFetchStatus.Success
				end)
				for _, p in ipairs(meshes) do
					ready[p.MeshId] = ready[p.MeshId] or good[p.MeshId]
				end
				if here(hd) then
					return
				end
				local bad = false
				for _, p in ipairs(meshes) do
					bad = bad or not ready[p.MeshId]
				end
				task.wait(bad and pause or pace(0.1)) -- все пришедшие скачаны, но это ещё не вся модель: ждём остальных
				pause = bad and math.min(pause * 2, RETRY_MAX) or pause
			else
				task.wait(pace(0.1)) -- сама модель ещё в пути
			end
		end
	end)
	task.spawn(function()
		-- сетка могла приехать и сама, между просьбами: смотрим часто, иначе зверь стоял бы двойным (Studio, 2994941)
		while model.Parent and hd.Parent and not here(hd) do
			if swapped then
				swap()
			end
			task.wait(pace(LOOK))
		end
		done = true
		seen[hd] = nil -- может дойти ещё одна сетка: тогда ждём заново
		local body = model:FindFirstChild("Body")
		if not (body and body.LocalTransparencyModifier >= 1) then -- лопнувшего зверя HitPunch.hide спрятал насовсем
			for p in pairs(veiled) do
				p.LocalTransparencyModifier = 0
			end
		end
		for _, p in ipairs(shown) do
			p.Transparency = 1
		end
	end)
end

local watched = setmetatable({}, { __mode = "k" })
local function attend(model, hd)
	local function again()
		stand(model, hd)
	end
	-- сетка или их число могли дойти, когда модель уже сочли готовой
	hd.DescendantAdded:Connect(again)
	hd:GetAttributeChangedSignal("Meshes"):Connect(again)
	again()
end

local function watch(model)
	if watched[model] or not model:IsA("Model") then
		return
	end
	watched[model] = true
	model.ChildAdded:Connect(function(d)
		if d.Name == "HD" then
			attend(model, d)
		end
	end)
	local hd = model:FindFirstChild("HD")
	if hd then
		attend(model, hd)
	end
end

CollectionService:GetInstanceAddedSignal(TrialBosses.TAG):Connect(watch)
for _, m in ipairs(CollectionService:GetTagged(TrialBosses.TAG)) do
	watch(m)
end

local function onFolder(c)
	if c.Name == "Creeps" and c:IsA("Folder") then
		c.ChildAdded:Connect(watch)
		for _, m in ipairs(c:GetChildren()) do
			watch(m)
		end
	end
end
workspace.ChildAdded:Connect(onFolder)
local folder = workspace:FindFirstChild("Creeps")
if folder then
	onFolder(folder)
end
