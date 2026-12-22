-- LocalScript "LobbyPortals" -> StarterPlayerScripts.Client
-- Живые порталы лобби: в каждой арке окно в другой мир. Сервер (Visuals/LobbyCastle) ставит в арку гладкую плиту
-- "PortalView" с атрибутами Scene и Tint, этот скрипт рисует на ней картинку из трёх слоёв, которые едут за взглядом
-- игрока, свет по краю, рябь и искры. Счёт — Shared.PortalRules, номера картинок — Shared.PortalArt (tools/portals),
-- частота и число искр — Config.Graphics.Portals, для телефона — Lite.Portals.
-- Углы картинки над полукругом арки прячет камень: плита стоит в толще арки, маска не нужна.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("PortalRules"))
local Art = require(Shared:WaitForChild("PortalArt"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local PX = Rules.PIXELS
local WHITE = Color3.new(1, 1, 1)
local RINGS = 2

local cfg = LiteMode.get("Portals", {})
local views = {} -- [плита] = { gui, layers, rims, rings, motes, scene, clock }

local function picture(gui, name, z, id, color)
	local l = Instance.new("ImageLabel")
	l.Name = name
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.5)
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.ScaleType = Enum.ScaleType.Stretch
	l.ZIndex = z
	l.Image = "rbxassetid://" .. id
	l.ImageColor3 = color or WHITE
	l.Parent = gui
	return l
end

-- Середина и размер в стадах от середины окна
local function place(l, x, y, w, h)
	l.Position = UDim2.new(0.5, x * PX, 0.5, -y * PX)
	l.Size = UDim2.fromOffset(w * PX, (h or w) * PX)
end

local function dress(part)
	local scene = part:GetAttribute("Scene")
	local art = scene and Art.Scenes[scene]
	if not art then
		return
	end
	local tint = part:GetAttribute("Tint") or WHITE
	local lite = cfg.Atlas == true
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PortalWorld"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PX
	gui.LightInfluence = 0 -- другой мир светит сам, закат площади на него не ложится
	gui.ClipsDescendants = true
	gui.Active = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global

	local v = { gui = gui, scene = scene, layers = {}, rims = {}, rings = {}, motes = {}, due = 0 }
	for i, l in ipairs(Rules.LAYERS) do
		local p = picture(gui, l.name, i * 2, lite and art.lite or art[l.name])
		if lite then -- три слоя в одной картинке; поле в точку, чтобы не просвечивал сосед
			p.ImageRectOffset = Vector2.new(l.tile[1] * 512 + 1, l.tile[2] * 512 + 1)
			p.ImageRectSize = Vector2.new(510, 510)
		end
		v.layers[i] = p
	end
	local kind = Rules.MOTES[scene]
	for k = 1, cfg.Motes or 0 do -- искры между героями и рамкой, каждая третья перед рамкой
		v.motes[k] = picture(gui, "Mote", k % 3 == 0 and 7 or 5, Art.Mote, Color3.fromRGB(kind.color[1], kind.color[2], kind.color[3]))
	end
	for k = 1, RINGS do
		v.rings[k] = picture(gui, "Ring", 8, Art.Ring, tint:Lerp(WHITE, 0.6))
	end
	picture(gui, "Shade", 9, Art.Shade, tint:Lerp(Color3.new(0, 0, 0), 0.72)).ImageTransparency = 0.3
	for k = 1, 2 do
		local r = picture(gui, "Rim", 10, Art.Rim, tint:Lerp(WHITE, 0.3))
		r.ImageRectSize = Vector2.new(Rules.RIM_CELL, Rules.RIM_CELL)
		v.rims[k] = r
	end
	gui.Parent = part
	views[part] = v
end

local function frameAt(n)
	return Vector2.new(n % Rules.RIM_GRID * Rules.RIM_CELL, n // Rules.RIM_GRID * Rules.RIM_CELL)
end

local function draw(v, x, y, dist, t)
	local near = Rules.nearness(dist)
	for i, l in ipairs(v.layers) do
		local dx, dy, size = Rules.layer(i, x, y, dist, t)
		place(l, dx, dy, size)
	end
	for k, l in ipairs(v.motes) do
		local mx, my, size, alpha = Rules.mote(v.scene, k, t)
		place(l, mx, my, size)
		l.ImageTransparency = alpha
	end
	for k, l in ipairs(v.rings) do
		local size, alpha = Rules.ring(k, RINGS, t, near)
		place(l, 0, 0, size)
		l.ImageTransparency = alpha
	end
	local a, b, mix = Rules.rim(t)
	v.rims[1].ImageRectOffset, v.rims[2].ImageRectOffset = frameAt(a), frameAt(b)
	-- вблизи край горит ярче: портал откликается на игрока
	local power = 0.72 + 0.28 * near
	v.rims[1].ImageTransparency, v.rims[2].ImageTransparency = 1 - power * (1 - mix), 1 - power * mix
end

RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	if not camera or next(views) == nil then
		return
	end
	local now, eye, look = os.clock(), camera.CFrame.Position, camera.CFrame.LookVector
	for part, v in pairs(views) do
		if not part:IsDescendantOf(workspace) then
			views[part] = nil -- площадь выгрузилась: вернётся — оденем заново
			v.gui:Destroy()
		elseif now >= v.due then
			local e = part.CFrame:PointToObjectSpace(eye) -- лицо плиты смотрит в -Z, правая рука зрителя — её -X
			local dist = -e.Z
			local seen = dist > 0 and dist < (cfg.View or 160) and (part.Position - eye):Dot(look) > -10
			if seen or not v.drawn then
				draw(v, -e.X, e.Y, math.abs(dist), now)
				v.drawn = true
				v.due = now + (dist < 45 and (cfg.Near or 0) or (cfg.Far or 0.05))
			else
				v.due = now + 0.2
			end
		end
	end
end)

local function check(d)
	if d.Name == "PortalView" and d:IsA("BasePart") and not views[d] and cfg.Enabled then
		dress(d)
	end
end
local function watch(lobby)
	lobby.DescendantAdded:Connect(check)
	for _, d in ipairs(lobby:GetDescendants()) do
		check(d)
	end
end

LiteMode.Changed:Connect(function()
	cfg = LiteMode.get("Portals", {})
	for _, v in pairs(views) do
		v.gui:Destroy()
	end
	table.clear(views)
	local lobby = workspace:FindFirstChild("LobbyCastle")
	for _, d in ipairs(lobby and lobby:GetDescendants() or {}) do
		check(d)
	end
end)

workspace.ChildAdded:Connect(function(child)
	if child.Name == "LobbyCastle" then
		watch(child)
	end
end)
if workspace:FindFirstChild("LobbyCastle") then
	watch(workspace.LobbyCastle)
end
