-- LocalScript "Interiors" -> StarterPlayer > StarterPlayerScripts
-- Вход в HD-постройки с интерьером. Сервер ставит внутри HD-модели комнату (Visuals/HDModels.room)
-- и помечает модель атрибутами Interior, InteriorFrame и InteriorSize. Когда игрок внутри комнаты,
-- этот клиент прячет у себя внешнюю модель (её части могут заходить в комнату). Потолок остаётся:
-- камера упирается в него и смотрит на игрока изнутри.
-- Ещё он открывает дверь (модель Door: створки с атрибутом Hinge, у самой двери Center), когда игрок рядом, и закрывает,
-- когда отошёл. Другие игроки и сервер ничего не замечают: всё меняется только на этом клиенте.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local MARGIN = 0.6 -- запас у стен и двери, чтобы крыша не мигала на пороге

local hidden = setmetatable({}, { __mode = "k" }) -- модель постройки -> список спрятанных деталей

-- Двери: у модели Door две створки (LeafL, LeafR), у каждой атрибуты Hinge (петля) и Dir (куда крутить).
-- Угол открытия плавно догоняет цель, детали створки поворачиваются вокруг своей петли. Открываются внутрь.
local DOOR_DISTANCE = 13 -- ближе этого (от середины проёма) дверь открывается
local DOOR_ANGLE = math.rad(90) -- створка встаёт вдоль края проёма (HDModels.room); дальше она вошла бы в стену
local DOOR_SPEED = math.rad(260) -- градусов в секунду
-- Обычная таблица, не слабая: иначе сборщик мусора мог выбросить запись открытой двери, и она «забывала»
-- закрытое положение. Записи убираются сами, когда дверь удалена (door.Parent == nil).
local doors = {} -- модель Door -> { leaves = { { hinge, dir, parts } }, angle, want }

-- Детали двери приходят с сервера не разом: в момент, когда клиент впервые видит модель Door, части створок
-- (доски, полосы, кольца) могут ещё не доехать. Поэтому створки и их детали добираем при каждом проходе:
-- деталь, которую мы ещё не двигали, стоит в закрытом положении, и её место относительно петли считается верно
-- при любом текущем угле двери.
local function doorState(door)
	local st = doors[door]
	if not st then
		st = { leaves = {}, byModel = {}, angle = 0, want = 0, dirty = false }
		doors[door] = st
	end
	for _, leafModel in ipairs(door:GetChildren()) do
		local leaf = st.byModel[leafModel]
		if not leaf then
			local hinge = leafModel:GetAttribute("Hinge")
			if typeof(hinge) == "CFrame" then
				leaf = { hinge = hinge, dir = tonumber(leafModel:GetAttribute("Dir")) or 1, parts = {} }
				st.byModel[leafModel] = leaf
				table.insert(st.leaves, leaf)
			end
		end
		if leaf then
			for _, d in ipairs(leafModel:GetDescendants()) do
				if d:IsA("BasePart") and leaf.parts[d] == nil then
					leaf.parts[d] = leaf.hinge:ToObjectSpace(d.CFrame)
					-- дверь сама открывается задолго до героя, поэтому упираться в створку незачем: тяжёлые створки зала
					-- длиной 5 стадов на бегу сталкивали героя с дороги
					d.CanCollide = false
					st.dirty = true
				end
			end
		end
	end
	if #st.leaves == 0 then
		return nil
	end
	return st
end

RunService.RenderStepped:Connect(function(dt)
	for door, st in pairs(doors) do
		if not door.Parent then
			doors[door] = nil
		elseif st.angle ~= st.want or st.dirty then
			st.dirty = false
			local step = DOOR_SPEED * dt
			if math.abs(st.want - st.angle) <= step then
				st.angle = st.want
			else
				st.angle += (st.want > st.angle) and step or -step
			end
			for _, leaf in ipairs(st.leaves) do
				local turn = leaf.hinge * CFrame.Angles(0, st.angle * leaf.dir, 0)
				for part, rel in pairs(leaf.parts) do
					if part.Parent then
						part.CFrame = turn * rel
					end
				end
			end
		end
	end
end)

local function partsToHide(model)
	local list = {}
	for _, name in ipairs({ "HD", "Look_facade" }) do -- обычный дом и другой облик (LookDraw)
		local hd = model:FindFirstChild(name)
		for _, d in ipairs(hd and hd:GetDescendants() or {}) do
			if d:IsA("BasePart") then
				table.insert(list, d)
			end
		end
	end
	-- потолок комнаты не прячем: он твёрдый и виден камере, поэтому камера остаётся в комнате и не смотрит
	-- сквозь крышу сверху
	return list
end

-- Лампа, приехавшая вместе с домом, числится включённой, но не светит, пока не выйдет из мира и не вернётся (Studio, 7f8dd113)
local function wake(root)
	for _, l in ipairs(root:GetDescendants()) do
		if l:IsA("Light") then
			local home = l.Parent
			l.Parent = nil
			l.Parent = home
		end
	end
end

local shown = setmetatable({}, { __mode = "k" }) -- дом -> какой облик фасада спрятан
local setHidden
function setHidden(model, on)
	local look = model:FindFirstChild("Look_facade")
	local changed = shown[model] ~= look
	shown[model] = look
	if changed and hidden[model] then
		setHidden(model, false) -- облик сменили, пока смотрели изнутри: прячем заново
	end
	if on and not hidden[model] then
		local list = partsToHide(model)
		for _, p in ipairs(list) do
			p.LocalTransparencyModifier = 1
		end
		hidden[model] = list
		for _, name in ipairs({ "Interior", "Look_interior" }) do -- в комнату вошли: лампы в ней должны светить
			if model:FindFirstChild(name) then
				wake(model[name])
			end
		end
	elseif not on and hidden[model] then
		for _, p in ipairs(hidden[model]) do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		hidden[model] = nil
	end
end

local function inside(model, pos)
	local frame = model:GetAttribute("InteriorFrame")
	local size = model:GetAttribute("InteriorSize")
	if typeof(frame) ~= "CFrame" or typeof(size) ~= "Vector3" then
		return false
	end
	local p = frame:PointToObjectSpace(pos)
	return math.abs(p.X) < size.X / 2 - MARGIN and math.abs(p.Z) < size.Z / 2 - MARGIN
		and p.Y > -1 and p.Y < size.Y + 1
end

while true do
	local arena = workspace:FindFirstChild("Arena")
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	for model in pairs(hidden) do
		if not model.Parent then
			hidden[model] = nil
		end
	end
	-- постройки с комнатой: казармы и Цитадели лежат в Arena, дома двора помечены HDInterior (стоят в замке)
	local list = arena and arena:GetChildren() or {}
	for _, model in ipairs(CollectionService:GetTagged("HDInterior")) do
		if model.Parent ~= arena then
			table.insert(list, model)
		end
	end
	do
		for _, model in ipairs(list) do
			if model:IsA("Model") and model:GetAttribute("Interior") then
				-- редактор обликов (ArchitectUI) смотрит на здания своей камерой: прячем оболочку того дома, куда заглянул он
				local edit = model:GetAttribute("LookEditing")
				if edit then
					setHidden(model, edit == "interior")
				else
					setHidden(model, hrp ~= nil and inside(model, hrp.Position))
				end
				local door = model:FindFirstChild("Door")
				local st = door and doorState(door)
				if st then
					local c = door:GetAttribute("Center")
					local near = false
					if hrp ~= nil and typeof(c) == "Vector3" then
						-- по земле, без высоты: дверь открывается одинаково, стоит игрок, прыгает или бежит
						local d = hrp.Position - c
						near = Vector2.new(d.X, d.Z).Magnitude < DOOR_DISTANCE and math.abs(d.Y) < 12
					end
					st.want = near and DOOR_ANGLE or 0
				end
			end
		end
	end
	task.wait(0.15)
end
