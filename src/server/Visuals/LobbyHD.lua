-- ModuleScript "LobbyHD" -> Visuals
-- HD-модели площади лобби. Площадь и город строятся из деталей сразу при запуске (build() не может ждать загрузку),
-- но каждая постройка сложена в свою «заготовку» — модель, которая помнит имя HD-шаблона, рамку и габарит.
-- Когда шаблоны загрузились, LobbyServer зовёт apply(): он ставит HD-модель и убирает детали заготовки.
-- Шаблона нет — остаётся постройка из деталей.
--
-- Шаблоны лежат в ServerStorage.HDModels: Lobby_* (генератор Roblox) и мелочь Prop_*. Варианты Имя_2, Имя_3
-- выбираются по месту. Модель смотрит в -Z (поправка — атрибут Yaw у шаблона).
-- При замене остаются невидимыми твёрдые детали (столкновения те же) и детали со светом или огнём.

local CanopyRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("CanopyRules"))
local HDModels = require(script.Parent:WaitForChild("HDModels"))
local Kit = require(script.Parent:WaitForChild("Kit"))
local Solids = require(script.Parent:WaitForChild("Solids"))

local LobbyHD = {}

-- Заготовка в parent. frame — середина подошвы, перед в -Z; box = { ширина, высота, глубина } HD-модели.
-- opts: exact — растянуть ровно в габарит (стены, башни, дома), иначе сохранить пропорции;
-- shadow — отбрасывает тень; base — глубина фундамента под HD-моделью (склон), baseColor — его цвет.
function LobbyHD.site(parent, name, frame, box, opts)
	local m = Instance.new("Model")
	m.Name = "Site"
	m:SetAttribute("HD", name)
	m:SetAttribute("Frame", frame)
	m:SetAttribute("Box", Vector3.new(box[1], box[2], box[3]))
	for key, value in pairs(opts or {}) do
		m:SetAttribute(key, value)
	end
	m.Parent = parent
	return m
end

-- Растягивает модель вдоль осей рамки ровно в габарит box. Детали должны стоять по осям рамки (иначе не трогаем).
local function stretch(model, frame, box)
	local parts, lo, hi = {}, Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			local rel = frame:ToObjectSpace(p.CFrame)
			local half = Vector3.zero -- половина габарита детали по осям рамки
			for axis, v in pairs({ X = rel.XVector, Y = rel.YVector, Z = rel.ZVector }) do
				local a = Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
				if math.max(a.X, a.Y, a.Z) < 0.999 then
					return
				end
				half += a * (p.Size[axis] / 2)
			end
			table.insert(parts, { part = p, rel = rel })
			lo, hi = lo:Min(rel.Position - half), hi:Max(rel.Position + half)
		end
	end
	if not parts[1] then
		return
	end
	local size = hi - lo
	local k = Vector3.new(box.X / math.max(size.X, 0.05), box.Y / math.max(size.Y, 0.05), box.Z / math.max(size.Z, 0.05))
	local foot = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	for _, e in ipairs(parts) do
		local rel, s = e.rel, e.part.Size
		local function along(v) -- во сколько раз тянуть ось детали, которая смотрит вдоль v
			return math.abs(v.X) * k.X + math.abs(v.Y) * k.Y + math.abs(v.Z) * k.Z
		end
		e.part.Size = Vector3.new(s.X * along(rel.XVector), s.Y * along(rel.YVector), s.Z * along(rel.ZVector))
		e.part.CFrame = frame * (rel - rel.Position + (rel.Position - foot) * k)
	end
end
LobbyHD.stretch = stretch

local function dress(site, folder)
	local name = site:GetAttribute("HD")
	local frame, box = site:GetAttribute("Frame"), site:GetAttribute("Box")
	local n = 0
	while folder:FindFirstChild(n == 0 and name or name .. "_" .. (n + 1)) do
		n += 1
	end
	if n == 0 then
		return false
	end
	local p = frame.Position
	local pick = math.floor(math.abs(p.X * 7.31 + p.Z * 3.17)) % n + 1
	local old = site:GetDescendants()
	local chosen = pick == 1 and name or name .. "_" .. pick
	local model = HDModels.fitNamed(chosen, frame, { box.X, box.Y, box.Z }, site)
	if not model then
		return false
	end
	if site:GetAttribute("exact") then
		stretch(model, frame, box)
	end
	local shadow = site:GetAttribute("shadow") == true
	local crown = CanopyRules.homeStart(name)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if crown then -- крона прозрачна, когда закрывает героя или камера внутри неё (Canopy.client.lua)
				d:SetAttribute("CrownStart", crown)
				d:AddTag(CanopyRules.TAG)
			end
			d.CastShadow = shadow
			d:SetAttribute("LobbyCastle", true)
		end
	end
	for _, d in ipairs(old) do
		if d.Parent and d:IsA("BasePart") then
			if d.CanCollide or d:FindFirstChildWhichIsA("Light") or d:FindFirstChildOfClass("Fire") or d:FindFirstChildOfClass("ParticleEmitter") then
				d.Transparency = 1
				d.CastShadow = false
			else
				d:Destroy()
			end
		end
	end
	Solids.add(site, chosen, frame, box.Y)
	local base = site:GetAttribute("base")
	if base then
		Kit.noShadow(Kit.new(site, frame).box(box.X * 0.9, base, box.Z * 0.9, 0, -base / 2 + 0.6, 0,
			site:GetAttribute("baseColor") or Color3.fromRGB(168, 144, 106), Kit.Mat.Limestone)).MaterialVariant = "LobbyAshlar" -- как у LobbySurface
	end
	return true
end

-- Общие картинки: у домов, у замка и у мелочи площади по одной на все модели, у собора и у брусчатки свои, поэтому сами меши загружены без картинок.
-- Шаблоны SurfaceAppearance лежат в ServerStorage (assets/materials); нет шаблона — модель остаётся как загружена.
local SKINS = {
	{ "Lobby_House", "HousesSkin" },
	{ "Lobby_CastleWall", "CastleSkin" },
	{ "Lobby_CastleTower", "CastleSkin" },
	{ "Lobby_Gatehouse", "CastleSkin" },
	{ "Lobby_Keep", "CastleSkin" },
	{ "Lobby_Cathedral", "TempleSkin" },
	{ "Lobby_Portal", "PlazaSkin" },
	{ "Lobby_Fountain", "PlazaSkin" },
	{ "Lobby_Knight", "PlazaSkin" },
	{ "Lobby_Sword", "PlazaSkin" },
	{ "Lobby_Bank", "BankSkin" },
	{ "Goblin_Banker", "BankerSkin" },
	{ "Goblin_Steward", "StewardSkin" },
	{ "Ogre_Guard_2", "Ogre2Skin" }, -- раньше первого: имя начинается так же
	{ "Ogre_Guard", "OgreSkin" },
	{ "Prop_QuestMark", "StewardSkin" },
	{ "Prop_BankCoin", "BankSkin" },
	{ "Lobby_Balcony", "StreetSkin" },
	{ "Prop_Laundry", "StreetSkin" },
	{ "Prop_BarrelTable", "StreetSkin" },
	{ "Pet_", "PetsSkin" },
	{ "Lobby_Lamp", "PlazaSkin" },
	{ "Lobby_SignFrame", "PlazaSkin" },
	{ "Lobby_PlateFrame", "PlazaSkin" },
	{ "Lobby_Terrace", "PlazaSkin" },
	{ "Lobby_Kerb", "PlazaSkin" },
	{ "Lobby_Floor", "PavingSkin" },
	{ "Lobby_Path", "PlazaSkin" },
	{ "Lobby_Forecourt", "PlazaSkin" },
	{ "Lobby_Banner", "CastleSkin" },
	{ "Lobby_Crest", "CastleSkin" },
	{ "Haven_Boat", "HarborSkin" },
	{ "Haven_Cargo", "HarborSkin" },
	{ "Haven_Crane", "HarborSkin" },
	{ "Haven_Lamp", "HarborSkin" },
	{ "Haven_Net", "HarborSkin" },
	{ "Haven_Pier", "HarborSkin" },
	{ "Haven_Plot", "HarborSkin" },
	{ "Haven_Shipyard", "HavenSkin" }, -- раньше Haven_Ship: берётся первое совпавшее начало имени
	{ "Haven_Ship", "HarborSkin" },
	{ "Haven_Arch", "HavenRockSkin" },
	{ "Haven_Boulder", "HavenRockSkin" },
	{ "Haven_Cliff", "HavenRockSkin" },
	{ "Haven_Skull", "HavenRockSkin" },
	{ "Haven_Stack", "HavenRockSkin" },
	{ "Haven_Stal", "HavenRockSkin" },
	{ "Haven_Palm", "HavenPalmSkin" },
	{ "Haven_Fern", "HavenPalmSkin" },
	{ "Haven_Banana", "HavenPalmSkin" },
	{ "Haven_Thicket", "HavenPalmSkin" },
	{ "Haven_", "HavenSkin" }, -- остальные постройки гавани
	-- база Лотоса (Visuals/Homes/TempleLand): сначала скалы, остальное — постройки
	{ "Lotus_Peak", "LotusRockSkin" },
	{ "Lotus_Spire", "LotusRockSkin" },
	{ "Lotus_Rock", "LotusRockSkin" },
	{ "Lotus_Icefall", "LotusRockSkin" },
	{ "Lotus_Moon", "LotusMoonSkin" }, -- пагода, парадная лестница, каменные фонари
	{ "Lotus_Frost", "LotusFrostSkin" }, -- деревья в инее
	{ "Lotus_", "LotusSkin" },
	{ "Home_", "IslandSkin" }, -- здания острова Королевства, своя база
	{ "Isle_", "VillageSkin" }, -- дома деревни у своего замка
	{ "Worker_", "WorkerSkin" }, -- жители Королевства, работники зданий
	{ "Work_", "VillageSkin" }, -- лесопилка, рудник и стол с договором
}
local function skin(folder)
	for _, m in ipairs(folder:GetChildren()) do
		for _, e in ipairs(SKINS) do
			local look = string.sub(m.Name, 1, #e[1]) == e[1] and game:GetService("ServerStorage"):FindFirstChild(e[2])
			if look and not m:GetAttribute("Skinned") then
				m:SetAttribute("Skinned", true)
				local parts = m:GetDescendants()
				table.insert(parts, m) -- шаблон может быть одной деталью
				for _, p in ipairs(parts) do
					if p:IsA("MeshPart") and p.TextureID == "" then
						local old = p:FindFirstChildOfClass("SurfaceAppearance")
						if old then
							old:Destroy()
						end
						p.Material = Kit.Mat.Smooth
						look:Clone().Parent = p
					end
				end
			end
		end
	end
end

LobbyHD.skin = skin

-- Ставит одну HD-модель сразу, без заготовки: вписывает в габарит box { ширина, высота, глубина }, frame — середина подошвы.
-- nil — шаблоны ещё не загрузились или такого нет
function LobbyHD.place(name, frame, box, parent)
	local folder = game:GetService("ServerStorage"):FindFirstChild("HDModels")
	if not folder then
		return nil
	end
	skin(folder)
	return HDModels.fitNamed(name, frame, box, parent)
end

-- Ставит HD-модели в заготовки, где их ещё нет: можно звать снова, когда шаблоны доехали. Возвращает, сколько поставил
-- сейчас и сколько заготовок ждало
function LobbyHD.apply(castle)
	local folder = game:GetService("ServerStorage"):FindFirstChild("HDModels")
	if not folder then
		return 0, 0
	end
	skin(folder)
	local sites = {}
	for _, d in ipairs(castle:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("HD") and not d:GetAttribute("Dressed") then
			table.insert(sites, d)
		end
	end
	local done = 0
	for i, site in ipairs(sites) do
		local ok, placed = pcall(dress, site, folder)
		if not ok then
			warn("HD лобби, " .. tostring(site:GetAttribute("HD")) .. ": " .. tostring(placed))
		elseif placed then
			site:SetAttribute("Dressed", true)
			done += 1
		end
		if i % 12 == 0 then
			task.wait()
		end
	end
	return done, #sites
end

return LobbyHD
