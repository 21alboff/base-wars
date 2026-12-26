-- Лобби — закрытая круглая площадь над обрывом, далеко за краем боевой карты (x = 1500). Здесь игроки появляются,
-- выбирают расу и режим, собирают группу; отсюда порталы ведут в бой, в свой замок и на Арену гладиаторов.
-- С площади не выйти: с одной стороны стена города, с другой обрыв, по кругу невидимые преграды.
-- В бой героев переносит сервер (к алтарю), после матча — обратно сюда.
--
-- Схема (вид сверху, CENTER — центр площади, радиус LobbyCastle.R):
--      восток (+X): стена города, посередине касса гоблина; за стеной город террасами (Visuals/LobbyCity)
--      вдоль стены от кассы к обрыву, по портальной арке на каждом месте:
--          к северу (-Z): «1 на 1», «1 против бота», Арена гладиаторов
--          к югу (+Z):    «2 на 2», «2 против 2 ботов», «Мой замок»
--      центр: статуя лучшего игрока (Visuals/LobbyStatue, выбирает TopPlayer.server.lua)
--      запад (-X): балюстрада над обрывом, внизу река, за ней замок; перед ней портал «Учебный матч»
--      точка появления — у обрыва, лицом к кассе: видно статую, порталы и город
--
-- Зона старта матча — светящийся круг перед порталом. Встал в круг — на экране открывается
-- выбор замка, класса и кнопка «Найти бой» (клиент DraftUI сам видит, в какой зоне герой).
-- Каждая зона — деталь "LobbyZone" в папке Zones: атрибуты Mode (режим Shared.Modes) и Radius.
-- build() выполняется первым при запуске сервера, поэтому в нём нельзя ждать и загружать модели.

local Kit = require(script.Parent:WaitForChild("Kit"))
local LobbyCity = require(script.Parent:WaitForChild("LobbyCity"))
local site = require(script.Parent:WaitForChild("LobbyHD")).site -- постройку из деталей потом сменит HD-модель
local LobbyGreen = require(script.Parent:WaitForChild("LobbyGreen"))
local LobbyStatue = require(script.Parent:WaitForChild("LobbyStatue"))
local LobbySurface = require(script.Parent:WaitForChild("LobbySurface"))
local PortalRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("PortalRules"))
local FolkRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("LobbyFolkRules"))
local WaterRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WaterRules"))
local M = Kit.Mat

local LobbyCastle = {}

LobbyCastle.CENTER = Vector3.new(1500, 60, 0) -- пол площади на высоте 60
LobbyCastle.R = 72 -- радиус площади
LobbyCastle.WALL_H = 22
LobbyCastle.WALL_DEG = 100 -- стена города занимает от -100 до +100 градусов, дальше обрыв

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local SAND = rgb(206, 184, 144)
local SAND_DARK = rgb(164, 142, 106)
local FLOOR = rgb(186, 172, 146)
local FLOOR_DARK = rgb(140, 126, 106)
local FLOOR_LIGHT = rgb(214, 202, 176)
local WOOD = rgb(98, 66, 42)
local IRON = rgb(58, 58, 62)
local GOLD = rgb(222, 178, 70)
local FRAME = rgb(184, 138, 52) -- рамки вывесок: крашеное дерево, а не металл, иначе край на закатном солнце слепит
local RED = rgb(186, 52, 44)
local CREAM = rgb(240, 226, 196)
local LEAF = rgb(62, 94, 48)

-- Таблички под статуей, пока лучшего игрока нет
LobbyCastle.EMPTY_PLATE = { name = "Место свободно", score = "побеждайте в 1 на 1 и 2 на 2" }

-- Порталы вдоль стены: угол от кассы, цвет. mode — круг старта матча, which — вход в свой замок или Арена
LobbyCastle.PORTALS = {
	{ mode = "duel", deg = -30, color = rgb(226, 84, 64) },
	{ mode = "bot", deg = -54, color = rgb(236, 180, 60) },
	{ which = "trials", deg = -78, color = rgb(255, 140, 60), title = "Арена гладиаторов" },
	{ mode = "team", deg = 30, color = rgb(74, 130, 240) },
	{ mode = "teambot", deg = 54, color = rgb(74, 200, 110) },
	{ which = "home", deg = 78, color = rgb(150, 110, 240), title = "Мой замок" },
	-- отдельно от стены, перед балюстрадой над обрывом: ближе всех к точке появления
	{ which = "tutorial", deg = 134, r = 68.5, color = rgb(40, 200, 214), title = "Учебный матч" },
}
local ZONE_R, ZONE_AT = 7, 58 -- радиус круга и расстояние от центра площади

-- Рамка на полу по углу и расстоянию от центра, лицом (-Z) к центру площади
local function ring(deg, r)
	local c = LobbyCastle.CENTER
	local x, z = LobbyCity.polar(deg, r)
	return CFrame.lookAt(c + Vector3.new(x, 0, z), c)
end

function LobbyCastle.floorY()
	return LobbyCastle.CENTER.Y
end

-- Точка появления: у обрыва, чуть в стороне от статуи, лицом к кассе гоблина
function LobbyCastle.spawnFrame()
	local c = LobbyCastle.CENTER
	return CFrame.lookAt(c + Vector3.new(-42, 0.5, 26), c + Vector3.new(60, 0.5, 0))
end
function LobbyCastle.spawnPosition()
	return LobbyCastle.spawnFrame().Position
end

-- Точка на площади (с запасом на стены и прыжок)
function LobbyCastle.contains(p)
	local c, r = LobbyCastle.CENTER, LobbyCastle.R + 8
	local dx, dz = p.X - c.X, p.Z - c.Z
	return dx * dx + dz * dz <= r * r and p.Y >= c.Y - 10 and p.Y <= c.Y + 80
end

-- Герой рядом с площадью, но не на ней: как-то перебрался через преграду и упал в ущелье или в город
function LobbyCastle.fellFrom(p)
	local c = LobbyCastle.CENTER
	return math.abs(p.X - c.X) < 700 and math.abs(p.Z - c.Z) < 700 and not LobbyCastle.contains(p)
end

-- Подпись на лицевой стороне детали
local function label(gui, name, y, h, text, font, color)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromScale(0.04, y)
	t.Size = UDim2.fromScale(0.92, h)
	t.Font = font
	t.TextScaled = true
	t.TextColor3 = color
	t.TextStrokeTransparency = 0
	t.Text = text
	t.Parent = gui
	return t
end
-- Подложка рисуется в самом SurfaceGui и не зависит от света: закатное солнце бьёт прямо в вывески и выбеливает деталь
local function face(part, name, back)
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local bg = Instance.new("Frame")
	bg.Name = "Back"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = back
	bg.ZIndex = 0
	bg.Parent = gui
	gui.Parent = part
	return gui
end

local function floor(model, c)
	local R = LobbyCastle.R
	local k = Kit.new(model, CFrame.new(c))
	-- бастион, на котором стоит площадь: каменный барабан до самого дна ущелья
	k.tube(2 * R + 8, 84, 0, -43, 0, SAND_DARK, M.Stone).Name = "Rock"
	k.tube(2 * R + 12, 4, 0, -4, 0, SAND, M.Limestone)
	local base = Kit.solid(k.tube(2 * R + 4, 1, 0, -0.5, 0, FLOOR, M.Stone))
	base.Name = "Floor"
	base.CanTouch = true
	-- узор: кольца мозаики, каждое чуть выше прежнего. HD-модель — брусчатка со своей картинкой, она видна и в лёгкой графике
	local paving = Kit.new(site(model, "Lobby_Floor", k.origin * CFrame.new(0, 0.05, 0), { 128, 0.2, 128 }, { exact = true }), k.origin)
	for i, d in ipairs({ { 132, FLOOR_DARK }, { 128, FLOOR }, { 82, FLOOR_LIGHT }, { 62, FLOOR } }) do
		Kit.noShadow(paving.tube(d[1], 0.05 + i * 0.04, 0, 0, 0, d[2], M.Pavement))
	end
	-- плиты по краю площади и бордюры поверх стыков колец: у каждого кольца свой рисунок брусчатки, без бордюра виден шов
	site(model, "Lobby_Kerb", k.origin, { 146, 0.3, 146 }, { exact = true })
	-- дорожки от центра к порталам и кассе
	for _, deg in ipairs({ -78, -54, -30, 0, 30, 54, 78, 134 }) do
		local at = ring(deg, 41)
		local p = Kit.new(site(model, "Lobby_Path", at, { 6, 0.34, 22 }, { exact = true }), at)
		Kit.noShadow(p.box(6, 0.1, 22, 0, 0.27, 0, FLOOR_LIGHT, M.Pavement))
	end
end

local function wall(model)
	local R, WH, D = LobbyCastle.R, LobbyCastle.WALL_H, LobbyCastle.WALL_DEG
	for deg = -D + 10, D - 10, 20 do
		local at = ring(deg, R + 3)
		local k = Kit.new(site(model, "Lobby_Wall", at, { 27.9, WH + 3.6, 7.6 }, { exact = true }), at)
		Kit.solid(k.box(27.6, WH, 6, 0, WH / 2, 0, SAND, M.Limestone)).Name = "Wall"
		Kit.noShadow(k.box(27.8, 3, 7, 0, 1.5, 0, SAND_DARK, M.Stone))
		Kit.noShadow(k.box(27.8, 1.4, 7.4, 0, WH - 1.5, 0, SAND_DARK, M.Limestone))
		for _, x in ipairs({ -9, 0, 9 }) do
			Kit.noShadow(k.box(5, 3.4, 2.4, x, WH + 1.7, -1.6, SAND, M.Limestone))
		end
	end
	-- башни, которыми стена упирается в обрыв
	for _, s in ipairs({ -1, 1 }) do
		local at = ring(s * (D + 4), R + 4)
		local all, k = Kit.new(model, at), Kit.new(site(model, "Lobby_WallTower", at, { 22, 64, 22 }, { exact = true, shadow = true }), at)
		Kit.solid(k.tube(19, 46, 0, 23, 0, SAND, M.Limestone))
		all.tube(20, 50, 0, -26, 0, SAND_DARK, M.Stone)
		k.tube(21.5, 3, 0, 38, 0, SAND_DARK, M.Limestone)
		LobbyCity.cone(k, 21, 18, 0, 46, 0, rgb(176, 92, 58), 5)
		Kit.noShadow(all.tube(0.6, 9, 0, 67, 0, WOOD, M.Wood))
		Kit.noShadow(all.box(6, 3.6, 0.3, 3, 69, 0, RED, M.Fabric)).Name = "SwayFlag"
		Kit.noShadow(k.box(2.2, 7, 1, 0, 28, -9.2, rgb(255, 190, 104), M.Neon))
	end
	-- между порталами: кипарис в кадке (на ±42 вместо него балконы, см. balconies)
	for _, deg in ipairs({ -66, -17, 17, 66 }) do
		local at = ring(deg, R - 3.4)
		local k = Kit.new(site(model, "Lobby_Cypress", at, { 5.4, 14.5, 5.4 }), at)
		Kit.solid(k.tube(5, 2.4, 0, 1.2, 0, SAND_DARK, M.Limestone))
		k.tube(3.8, 7, 0, 5.6, 0, LEAF, M.Leaf)
		k.tube(2.4, 5, 0, 11, 0, LEAF, M.Leaf)
	end
	-- балюстрада над обрывом: низкая, чтобы реку и замок было видно
	for deg = D + 15, 360 - D - 15, 10 do
		local at = ring(deg, R + 0.6)
		local k = Kit.new(site(model, "Lobby_Balustrade", at, { 13, 5, 2.8 }, { exact = true }), at)
		Kit.solid(k.box(12.9, 0.9, 2.2, 0, 3.6, 0, SAND, M.Limestone))
		Kit.solid(k.box(12.9, 0.8, 2.2, 0, 0.4, 0, SAND, M.Limestone))
		for _, x in ipairs({ -2.6, 2.6 }) do
			Kit.noShadow(k.tube(1.4, 2.6, x, 2, 0, SAND, M.Limestone))
		end
		k.box(2.2, 5, 2.8, 6.4, 2.5, 0, SAND_DARK, M.Limestone)
	end
end

-- Невидимые преграды по всему кругу до неба: ни через стену, ни в обрыв
local function barriers(model)
	for deg = 0, 350, 10 do
		local b = Kit.new(model, ring(deg, LobbyCastle.R)).box(13, 400, 2, 0, 200, 0, SAND, M.Smooth)
		b.Name = "LobbyBarrier"
		b.Transparency = 1
		b.CanCollide = true
		b.CastShadow = false
	end
end

local function portals(model)
	local zones = Instance.new("Folder")
	zones.Name = "Zones"
	for _, p in ipairs(LobbyCastle.PORTALS) do
		local k = Kit.new(model, ring(p.deg, p.r or LobbyCastle.R - 1.6))
		local all = k
		k = Kit.new(site(model, "Plaza_Arch", k.origin * CFrame.new(0, 0, -0.1), { 17.9, 21, 4.8 }, { exact = true, shadow = true }), k.origin)
		-- арка: ступень, столбы, полукруглый верх из клиновых камней
		k.box(17, 0.5, 5, 0, 0.25, -0.5, SAND_DARK, M.Limestone)
		for _, s in ipairs({ -1, 1 }) do
			Kit.solid(k.box(3, 12, 3.6, s * 6.6, 6, 0, SAND_DARK, M.Limestone))
			k.box(3.8, 1.2, 4.4, s * 6.6, 12, 0, SAND, M.Limestone)
			Kit.noShadow(all.box(0.3, 8.6, 0.5, s * 5.25, 6.6, -1.2, p.color, M.Neon)) -- светлая кромка проёма, остаётся и с HD-моделью
		end
		for i = 0, 4 do
			local a = math.rad(i * 45)
			k.box(6.3, 2.8, i == 2 and 4 or 3.4, math.cos(a) * 6.6, 12 + math.sin(a) * 6.6, 0, i == 2 and GOLD or SAND_DARK, M.Limestone, 0, 0, i * 45 - 90)
		end
		k = all
		-- Окно портала: гладкая плита в толще арки, углы над полукругом закрыты камнем. Живую картинку на ней рисует
		-- клиент (LobbyPortals), до его запуска видна тёмная плита цвета портала.
		local view = Kit.noShadow(k.box(PortalRules.W, PortalRules.H, 0.2, 0, PortalRules.H / 2, 0, p.color:Lerp(Color3.new(0, 0, 0), 0.7), M.Smooth))
		view.Name = "PortalView"
		view:SetAttribute("Scene", p.mode or p.which)
		view:SetAttribute("Tint", p.color)
		-- завеса — невидимое место входа: свет, искры и кнопка «Войти»
		local veil = Kit.noShadow(k.box(10.2, 12, 0.5, 0, 6, 0, p.color, M.Smooth))
		veil.Name = "PortalVeil"
		veil.Transparency = 1
		local light = Instance.new("PointLight")
		light.Color = p.color
		light.Range = 20
		light.Brightness = 1.4
		light.Shadows = false
		light.Parent = veil
		local sparks = Instance.new("ParticleEmitter")
		sparks.Rate = 6
		sparks.Lifetime = NumberRange.new(1.5, 2.5)
		sparks.Speed = NumberRange.new(1.5, 3)
		sparks.Size = NumberSequence.new(0.5, 0)
		sparks.Color = ColorSequence.new(p.color)
		sparks.LightEmission = 1
		sparks.EmissionDirection = Enum.NormalId.Front
		sparks.Parent = veil
		if p.which then
			veil:SetAttribute("Portal", p.which) -- по нему HomeBaseServer, TrialServer и TutorialPortal вешают кнопку «Войти»
		end

		-- вывеска над аркой: название и сколько людей ждут
		local board = k.box(17, 5.4, 0.6, 0, 22.4, -2, p.color:Lerp(Color3.new(0, 0, 0), 0.5), M.Planks)
		k.box(18, 6.4, 0.4, 0, 22.4, -1.7, FRAME, M.Wood)
		site(model, "Lobby_SignFrame", k.origin * CFrame.new(0, 18.85, -2.1), { 18.7, 8.85, 0.9 }, { exact = true })
		board.Name = p.mode and "ZoneSign" or "PortalSign"
		local gui = face(board, "ZoneLabel", p.color:Lerp(rgb(14, 12, 16), 0.82))
		label(gui, "Title", p.mode and 0.04 or 0.16, p.mode and 0.58 or 0.68, p.title or p.mode, Enum.Font.GothamBlack, rgb(255, 244, 214))

		if p.mode then
			label(gui, "Waiting", 0.62, 0.34, "встаньте в круг", Enum.Font.GothamBold, rgb(235, 235, 235))
			board:SetAttribute("Mode", p.mode)
			board.Parent = zones
			local z = Kit.new(zones, ring(p.deg, ZONE_AT))
			local disc = Kit.noShadow(z.tube(2 * ZONE_R, 0.3, 0, 0.3, 0, p.color:Lerp(FLOOR, 0.5), M.Smooth))
			disc.Name = "LobbyZone"
			disc.Transparency = 0.15
			disc:SetAttribute("Mode", p.mode)
			disc:SetAttribute("Radius", ZONE_R)
			for i = 0, 9 do
				local a = i * 36
				local rim = Kit.noShadow(z.box(2.2, 0.5, 0.8, math.sin(math.rad(a)) * ZONE_R, 0.45, math.cos(math.rad(a)) * ZONE_R, p.color, M.Neon, 0, a, 0))
				rim.Name = "ZoneRim"
			end
		end
	end
	zones.Parent = model
end

-- Касса гоблина-ростовщика посередине стены: каменный дом с окном на площадь, прилавок с решёткой, сейф и мешки.
-- Размеры в осях кассы (перед -Z, y от мостовой). Игрок внутрь не заходит, торгует через окно.
local BANK = {
	r = 63, -- начало осей от центра площади: задняя стена дома почти вплотную к стене города, крыша уходит в неё
	size = { 32.4, 28.45, 18.4 }, back = 0.15, -- габарит HD-модели Lobby_Bank и сдвиг его середины назад
	wall = 17, -- высота стен
	window = { w = 14, y0 = 3.6, y1 = 11.8 }, -- окно: ширина, верх прилавка, верх проёма
	front = -5.5, -- решётка окна
	counter = { -7.75, -3.7 }, -- прилавок от и до по глубине
	sign = { w = 14, h = 2.3, y = 15.3, z = -7.9 }, -- поле под название
	seller = CFrame.new(0, 0.6, -1.6), sellerH = 9.5, -- где стоит гоблин и его рост вместе с цилиндром
	-- огры-охранники: место вбок от середины (между колоннами и порталом помещается 9 в ширину), рост, цвет смокинга
	guards = { { name = "Folk_Guard", spare = "Ogre_Guard", x = 21, h = 13.1, suit = rgb(46, 48, 58) }, { name = "Folk_Guard_2", spare = "Ogre_Guard_2", x = -21, h = 12.65, suit = rgb(120, 32, 48) } },
	guardZ = -3.5,
}
LobbyCastle.BANK = BANK
local function bank(model)
	local shop = Instance.new("Model")
	shop.Name = "GoblinBank"
	local all = Kit.new(shop, ring(0, BANK.r))
	local W, D = 31, 15
	local win, front, top = BANK.window, BANK.front, BANK.wall
	local k = Kit.new(site(shop, "Lobby_Bank", all.origin * CFrame.new(0, 0, BANK.back), BANK.size, { exact = true, shadow = true }), all.origin)
	-- стены: по бокам от окна, под окном и над ним
	local side = (W - win.w) / 2
	for _, s in ipairs({ -1, 1 }) do
		Kit.solid(k.box(side, top, 3.2, s * (win.w + side) / 2, top / 2, front - 1.4, SAND, M.Limestone))
		Kit.solid(k.box(1.4, top, D - 3, s * (W / 2 - 0.7), top / 2, 1.4, SAND, M.Limestone))
		k.box(1.8, top + 0.4, 1.8, s * (W / 2 - 0.6), top / 2, front - 2.8, SAND_DARK, M.Stone)
		k.tube(1.3, win.y1, s * (win.w / 2 + 0.6), win.y1 / 2, front - 2.6, CREAM, M.Marble) -- колонны у окна
		-- фонари у окна
		local lamp = Kit.noShadow(k.ball(1.2, s * 10.6, 9.8, -8.4, rgb(255, 196, 110), M.Neon))
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 196, 120)
		light.Range = 16
		light.Shadows = false
		light.Parent = lamp
	end
	k.box(win.w + 3, 1.2, 2.4, 0, win.y1 + 0.6, front - 2, CREAM, M.Marble)
	Kit.solid(k.box(win.w, top - win.y1, 2.2, 0, (top + win.y1) / 2, front - 1, SAND, M.Limestone))
	Kit.solid(k.box(W, top, 1, 0, top / 2, 7.1, SAND_DARK, M.Stone))
	Kit.solid(k.box(W, 0.8, D, 0, top + 0.4, 0.5, SAND_DARK, M.Limestone))
	k.box(W - 2, 0.3, D - 2, 0, 0.45, 0.5, RED, M.Fabric)
	LobbyCity.gable(k, W + 1.6, BANK.size[2] - top - 0.8, D + 1.6, 0, top + 0.8, 0, rgb(120, 62, 44))
	-- решётка поднята под верх окна: гоблина видно целиком
	for i = -3, 3 do
		Kit.noShadow(k.tube(0.22, 2.4, i * 2, win.y1 - 1.2, front, IRON, M.Metal))
	end
	Kit.noShadow(k.box(win.w, 0.25, 0.25, 0, win.y1 - 2.3, front, GOLD, M.Metal))
	-- за спиной гоблина сейф, мешки и сундук с монетами
	k.box(6, 7, 3, 7.4, 3.5, 4.6, IRON, M.Metal)
	Kit.noShadow(k.tube(2.4, 0.5, 7.4, 4.2, 3, GOLD, M.Metal, 90))
	for i = 0, 2 do
		Kit.noShadow(k.ball(3 - i * 0.4, -9 + i * 2.2, 1.4, 4.2 - i % 2, rgb(176, 142, 92), M.Fabric))
	end
	-- свет внутри, чтобы гоблин не стоял в тени крыши
	local glow = Kit.noShadow(k.ball(0.9, 0, win.y1 - 1, -3.4, rgb(255, 206, 130), M.Neon))
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 206, 140)
	light.Range = 18
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = glow
	-- прилавок: на нём кнопка лавки и оси движений гоблина (GoblinLife)
	local z0, z1 = BANK.counter[1], BANK.counter[2]
	local counter = Kit.solid(k.box(win.w, win.y0, z1 - z0, 0, win.y0 / 2, (z0 + z1) / 2, WOOD, M.Planks))
	counter.Name = "Counter"
	k.box(win.w + 0.6, 0.35, z1 - z0 + 0.6, 0, win.y0, (z0 + z1) / 2, rgb(150, 108, 66), M.Wood)
	for i, n in ipairs({ 5, 3, 7 }) do -- столбики монет
		Kit.noShadow(k.tube(0.8, n * 0.16, -6.4 + i, win.y0 + 0.2 + n * 0.08, front - 1.2, GOLD, M.Metal))
	end
	-- в окно не пролезть
	local pane = Kit.solid(k.box(win.w, win.y1 - win.y0, 0.6, 0, (win.y1 + win.y0) / 2, front, CREAM, M.Smooth))
	pane.Name = "Pane"
	pane.Transparency = 1
	pane.CastShadow = false

	-- ковровая дорожка от мощёной дорожки к окну
	Kit.noShadow(all.box(11, 0.2, 6.4, 0, 0.35, -11.2, rgb(196, 150, 84), M.Fabric))
	Kit.noShadow(all.box(10, 0.24, 6.4, 0, 0.36, -11.2, rgb(24, 92, 74), M.Fabric))
	-- гоблин из деталей, пока не загрузилась модель
	local skin, robe = rgb(110, 160, 70), rgb(60, 48, 78)
	local g = all.sub(0, 0.6, BANK.seller.Z, 0, 0, 0, 1.45)
	local seller = {
		g.box(1.9, 3, 1.3, 0, 1.9, 0, robe, M.Fabric),
		g.box(1.7, 1.5, 1.5, 0, 4.2, 0, skin),
		g.box(1.3, 0.3, 0.4, -1.3, 4.5, 0, skin, nil, 0, 0, 20),
		g.box(1.3, 0.3, 0.4, 1.3, 4.5, 0, skin, nil, 0, 0, -20),
		g.box(0.4, 0.4, 0.8, 0, 4.1, -1, skin),
		g.ball(0.35, -0.4, 4.5, -0.75, rgb(255, 230, 90), M.Neon),
		g.ball(0.35, 0.4, 4.5, -0.75, rgb(255, 230, 90), M.Neon),
		g.box(1.9, 0.3, 1.8, 0, 5, 0, GOLD, M.Metal),
		g.box(0.5, 1.8, 0.5, -1.2, 2.6, -0.6, robe, M.Fabric, 50),
		g.box(0.5, 1.8, 0.5, 1.2, 2.6, -0.6, robe, M.Fabric, 50),
	}
	for _, p in ipairs(seller) do
		p.Name = "SellerPart"
	end
	shop:SetAttribute("SellerFrame", all.origin * BANK.seller)
	-- вывеска: доска у HD-модели своя, поэтому эту прячет LobbyServer, а надпись остаётся
	local sign = BANK.sign
	local board = Kit.noShadow(all.box(sign.w, sign.h, 0.3, 0, sign.y, sign.z, WOOD, M.Planks))
	board.Name = "Board"
	Kit.noShadow(k.box(sign.w + 0.8, sign.h + 0.8, 0.3, 0, sign.y, sign.z + 0.2, FRAME, M.Wood))
	label(face(board, "ShopLabel", rgb(52, 32, 22)), "Title", 0.12, 0.76, "Касса гоблина", Enum.Font.GothamBlack, rgb(255, 244, 214))
	-- кнопку слушает клиент (LobbyShopUI): открывается лавка
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MerchantShop"
	prompt.ActionText = "Открыть лавку"
	prompt.ObjectText = "Гоблин-ростовщик: оружие, база, облики"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
	shop.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- клиент берёт кассу целиком вместе с гоблином (GoblinLife)
	shop.Parent = model
	-- охрана: два огра в смокингах по бокам кассы. Стоят из деталей, пока не загрузились модели (LobbyServer), движения в OgreLife
	for _, g in ipairs(BANK.guards) do
		local ogre = Instance.new("Model")
		ogre.Name = "BankGuard"
		ogre:SetAttribute("HDName", g.name)
		ogre:SetAttribute("Spare", g.spare)
		ogre:SetAttribute("Height", g.h)
		ogre:SetAttribute("Frame", all.origin * CFrame.new(g.x, 0, BANK.guardZ))
		local o = Kit.new(ogre, ogre:GetAttribute("Frame"))
		local body = Kit.solid(o.box(5.6, g.h - 1, 4, 0, (g.h - 1) / 2, 0, g.suit, M.Smooth)) -- сквозь огра не пройти
		body.Name = "Body"
		body.Transparency = 1
		body.CastShadow = false
		local hide = rgb(196, 144, 106)
		for _, p in ipairs({
			o.box(2.2, 4, 2.4, -1.4, 2, 0, rgb(40, 40, 48), M.Fabric), o.box(2.2, 4, 2.4, 1.4, 2, 0, rgb(40, 40, 48), M.Fabric),
			o.box(6, 5.4, 3.8, 0, 6.6, 0, g.suit, M.Fabric), o.box(2.4, 4.6, 0.3, 0, 6.6, -1.9, CREAM, M.Fabric),
			o.box(7.6, 1.8, 2, 0, 7.4, -2, g.suit, M.Fabric), o.box(3, 2.8, 3, 0, 10.6, -0.4, hide),
			o.box(4.6, 0.6, 0.6, 0, 11, -0.2, hide), o.box(1.8, 0.6, 0.4, 0, 9.1, -2, rgb(44, 86, 178), M.Fabric),
		}) do
			p.Name = "OgrePart"
		end
		ogre.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		ogre.Parent = model
	end
end

LobbyCastle.PEDESTAL = 17 -- высота фонтана с постаментом: на ней стоит статуя
local function monument(model, c)
	local k = Kit.new(model, CFrame.new(c))
	-- чаша с водой вокруг постамента
	Kit.noShadow(k.tube(35.6, 0.6, 0, 1.2, 0, rgb(70, 150, 178), M.Smooth)).Name = "FountainWater"
	k = Kit.new(site(model, "Plaza_Fountain", k.origin, { 41.9, LobbyCastle.PEDESTAL, 41.9 }, { exact = true, shadow = true }), k.origin)
	-- струи по кругу чаши и плеск (струи в лёгкой графике гаснут сами)
	for i = 0, 5 do
		local a = math.rad(i * 60 + 30)
		local nozzle = Kit.noShadow(k.tube(0.8, 1.2, math.cos(a) * 15.4, 1.5, math.sin(a) * 15.4, GOLD, M.Metal))
		local jet = Instance.new("ParticleEmitter")
		jet.EmissionDirection = Enum.NormalId.Right -- труба лежит на боку (Kit.tube): вверх у неё смотрит ось X
		jet.Rate = 16
		jet.Lifetime = NumberRange.new(1, 1.15)
		jet.Speed = NumberRange.new(13, 14)
		jet.Acceleration = Vector3.new(-math.cos(a) * 3, -26, -math.sin(a) * 3)
		jet.SpreadAngle = Vector2.new(3, 3)
		jet.Size = NumberSequence.new(0.7, 1.3)
		jet.Transparency = NumberSequence.new(0.1, 0.7)
		jet.Color = ColorSequence.new(rgb(214, 238, 248))
		jet.Parent = nozzle
		if i == 0 then
			local splash = Instance.new("Sound")
			splash.Name = "FountainSplash"
			splash.SoundId = "rbxassetid://9120557693"
			splash.Looped = true
			splash.Volume = 0.12
			splash.RollOffMode = Enum.RollOffMode.InverseTapered
			splash.RollOffMinDistance = 14
			splash.RollOffMaxDistance = 60
			splash.Playing = true
			splash.Parent = nozzle
		end
	end
	for i = 0, 11 do
		local s = k.sub(0, 0, 0, 0, i * 30, 0)
		Kit.solid(s.box(11, 3.4, 2.6, 0, 1.7, 19.4, SAND, M.Limestone))
	end
	-- постамент: цоколь, тело с колоннами и карниз
	Kit.solid(k.box(18, 5.6, 18, 0, 2.8, 0, SAND_DARK, M.Limestone))
	Kit.solid(k.box(14.6, 9, 14.6, 0, 10.1, 0, SAND, M.Limestone))
	k.box(17, 2.4, 17, 0, LobbyCastle.PEDESTAL - 1.2, 0, SAND_DARK, M.Limestone)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			k.tube(1.8, 9, sx * 6.6, 10.1, sz * 6.6, GOLD, M.Metal)
			-- фонари по углам площади вокруг статуи
			local l = Kit.new(model, CFrame.new(c) * CFrame.new(sx * 10, 0, sz * 30))
			local post = Kit.new(site(model, "Plaza_Lamp", l.origin, { 3.86, 14.2, 3.45 }, { exact = true, shadow = true }), l.origin)
			Kit.solid(post.tube(1, 9, 0, 4.5, 0, IRON, M.Metal))
			local lamp = Kit.noShadow(l.ball(1.4, 0, 9.7, 0, rgb(255, 206, 130), M.Neon))
			local light = Instance.new("PointLight")
			light.Color = rgb(255, 200, 130)
			light.Range = 18
			light.Shadows = false
			light.Parent = lamp
		end
	end
	-- таблички с именем: к точке появления (запад) и к кассе (восток)
	for _, s in ipairs({ -1, 1 }) do
		local p = Kit.new(model, CFrame.lookAt(c + Vector3.new(s * 8.3, 10.1, 0), c + Vector3.new(s * 40, 10.1, 0)))
		p.box(13.6, 6.8, 0.4, 0, 0, 0.1, GOLD, M.Metal)
		site(model, "Lobby_PlateFrame", p.origin * CFrame.new(0, -3.9, -0.1), { 13.7, 7.2, 0.9 }, { exact = true })
		local plate = p.box(12.8, 6, 0.6, 0, 0, 0, rgb(52, 40, 34), M.Smooth)
		plate.Name = "TopPlate"
		local gui = face(plate, "TopLabel", rgb(36, 28, 26))
		label(gui, "Rank", 0.05, 0.25, "ЛУЧШИЙ ИГРОК", Enum.Font.GothamBlack, rgb(255, 214, 110))
		label(gui, "PlayerName", 0.31, 0.36, LobbyCastle.EMPTY_PLATE.name, Enum.Font.GothamBlack, rgb(255, 255, 255))
		label(gui, "Score", 0.7, 0.23, LobbyCastle.EMPTY_PLATE.score, Enum.Font.GothamBold, rgb(225, 215, 195))
	end
	-- гербы на двух других досках постамента
	for _, s in ipairs({ -1, 1 }) do
		local at = CFrame.lookAt(c + Vector3.new(0, 7.4, s * 6.5), c + Vector3.new(0, 7.4, s * 40))
		Kit.noShadow(Kit.new(site(model, "Lobby_Crest", at, { 4.6, 5.6, 0.8 }), at).box(3.4, 4.6, 0.3, 0, 2.8, 0, GOLD, M.Metal))
	end
	LobbyStatue.knight(model, LobbyCastle.statueFrame())
end

-- Верх постамента, лицом к точке появления
function LobbyCastle.statueFrame()
	local top = LobbyCastle.CENTER + Vector3.new(0, LobbyCastle.PEDESTAL, 0)
	return CFrame.lookAt(top, top + Vector3.new(-42, 0, 26))
end

-- Предметы у стен: скамьи, трофей у арки Арены и сокровища у кассы. Места в стороне от дорожек жителей (LobbyFolkRules).
local function decor(model)
	-- две скамьи под балконами, две в тени деревьев у башен; все лицом к фонтану
	for _, e in ipairs({ { -42, LobbyCastle.R - 4.6 }, { 42, LobbyCastle.R - 4.6 }, { -104, 60 }, { 104, 60 } }) do
		local at = ring(e[1], e[2])
		local k = Kit.new(site(model, "Plaza_Bench", at, { 8.5, 5.3, 4.2 }, { shadow = true }), at)
		Kit.solid(k.box(8.2, 2.4, 2.8, 0, 1.2, -0.4, WOOD, M.Planks))
		Kit.solid(k.box(8.2, 5, 0.8, 0, 2.5, 1.5, WOOD, M.Planks))
		if math.abs(e[1]) == 42 then -- между спинкой и стеной узкая щель: прыжком туда попадали и застревали
			local gap = Kit.solid(k.box(8.2, 16, 3.2, 0, 8, 3.5, WOOD, M.Smooth))
			gap.Name = "BenchGap"
			gap.Transparency = 1
			gap.CastShadow = false
		end
	end
	local at = ring(-70, 60)
	local k = Kit.new(site(model, "Plaza_Trophy", at, { 6.3, 11, 3.8 }, { shadow = true }), at)
	Kit.solid(k.tube(3.4, 4.2, 0, 2.1, 0, SAND, M.Limestone))
	k.box(2.8, 5, 2.4, 0, 7.4, 0, GOLD, M.Metal)
	at = ring(0, LobbyCastle.BANK.r) * CFrame.new(11.8, 0, -12.2)
	k = Kit.new(site(model, "Plaza_Treasure", at, { 7.2, 5.4, 5.4 }, { shadow = true }), at)
	Kit.solid(k.box(5.4, 4, 4.4, 0, 2, 0, IRON, M.Metal))
end

-- Балконы жителей на стене между порталами и бочка трактирщика на площади. Самих жителей рисует клиент (LobbyFolk),
-- рамку балкона он берёт из атрибута Folk: начало на стене у низа кронштейнов, -Z к площади.
local function folk(model)
	local B = FolkRules.BALCONY
	for _, s in ipairs({ -1, 1 }) do
		local mid = math.round((s * B.deg - 10) / 20) * 20 + 10 -- стена гранёная, балкон висит вдоль своего звена
		local at = ring(mid, LobbyCastle.R + 3) * CFrame.new(-math.tan(math.rad(s * B.deg - mid)) * LobbyCastle.R, B.y, -3.5)
		local m = site(model, "Lobby_Balcony", at * CFrame.new(0, 0, B.centerZ * B.scale), { B.size[1] * B.scale, B.size[2] * B.scale, B.size[3] * B.scale }, { shadow = true })
		m:SetAttribute("Folk", at)
		m:SetAttribute("Side", s)
		local k = Kit.new(m, at)
		local y = B.floor * B.scale
		k.box(9.7, 0.5, 4, 0, y - 0.25, -2, WOOD, M.Planks)
		Kit.noShadow(k.box(9.7, 0.3, 0.4, 0, y + 2.7, -3.8, WOOD, M.Wood))
		for i = -4, 4 do
			Kit.noShadow(k.box(0.3, 2.6, 0.3, i * 1.15, y + 1.3, -3.8, WOOD, M.Wood))
		end
		Kit.noShadow(k.box(3, 6, 0.3, 0, y + 3, -0.1, rgb(255, 200, 120), M.Smooth))
	end
	local t = FolkRules.TABLE
	local at = CFrame.lookAt(LobbyCastle.CENTER + Vector3.new(t.x, 0, t.z), LobbyCastle.CENTER)
	local k = Kit.new(site(model, "Plaza_Table", at, { 3.6, 4.3, 3.6 }, { shadow = true }), at)
	Kit.solid(k.tube(2.3, 2.7, 0, 1.35, 0, WOOD, M.Wood))
	k.tube(3.6, 0.3, 0, 2.85, 0, WOOD, M.Planks)
end

function LobbyCastle.build(parent, room)
	local c = LobbyCastle.CENTER
	local model = Instance.new("Model")
	model.Name = "LobbyCastle"
	floor(model, c)
	wall(model)
	barriers(model)
	portals(model)
	bank(model)
	monument(model, c)
	folk(model)
	decor(model)
	Kit.trimShadows(model, 7) -- тень дают только крупные детали площади: статуя, стена, арки, навес
	for _, name in ipairs({ "Floor", "Rock" }) do
		Kit.noShadow(model:FindFirstChild(name))
	end
	LobbyCity.build(model, c, room)
	if not room then
		model:SetAttribute("WaterCenter", c + Vector3.new(0, LobbyCity.WATER_Y, 0)) -- по нему клиент кладёт ленты реки (Water)
		model:SetAttribute("WaterLine", WaterRules.encode(LobbyCity.riverLine()))
		LobbyGreen.build(model, c, LobbyCastle.R) -- плющ, цветы, деревья
	end
	LobbySurface.apply(model) -- свои рисованные материалы вместо встроенных

	model.Parent = parent
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d:SetAttribute("LobbyCastle", true)
		end
	end
	-- Модель приходит игроку по частям, ближнее первым: город и замок не задерживают площадь. Дыр под ногами нет:
	-- вся площадь ближе StreamingMinRadius, а пока это не загружено, движок держит игрока на паузе (MinimumRadiusPause).
	return model
end

-- Портал «Мой замок» (home), Арены (trials) или учебного матча (tutorial): завеса, к которой крепится кнопка «Войти»
function LobbyCastle.portal(which)
	local model = workspace:FindFirstChild("LobbyCastle")
	for _, d in ipairs(model and model:GetChildren() or {}) do
		if d.Name == "PortalVeil" and d:GetAttribute("Portal") == which then
			return d
		end
	end
	return nil
end

return LobbyCastle
