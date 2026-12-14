-- LocalScript "Interiors" -> StarterPlayer > StarterPlayerScripts
-- Вход в HD-постройки с интерьером. Сервер ставит внутри HD-модели комнату (Visuals/HDModels.room)
-- и помечает модель атрибутами Interior, InteriorFrame и InteriorSize. Когда игрок внутри комнаты,
-- этот клиент прячет у себя внешнюю модель и потолок, чтобы камера видела комнату.
-- Другие игроки и сервер ничего не замечают: меняется только LocalTransparencyModifier.

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local MARGIN = 0.6 -- запас у стен и двери, чтобы крыша не мигала на пороге

local hidden = setmetatable({}, { __mode = "k" }) -- модель постройки -> список спрятанных деталей

local function partsToHide(model)
	local list = {}
	local hd = model:FindFirstChild("HD")
	if hd then
		for _, d in ipairs(hd:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(list, d)
			end
		end
	end
	local room = model:FindFirstChild("Interior")
	if room then
		for _, d in ipairs(room:GetChildren()) do
			if d:IsA("BasePart") and d.Name == "Ceiling" then
				table.insert(list, d)
			end
		end
	end
	return list
end

local function setHidden(model, on)
	if on and not hidden[model] then
		local list = partsToHide(model)
		for _, p in ipairs(list) do
			p.LocalTransparencyModifier = 1
		end
		hidden[model] = list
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
	if arena then
		for _, model in ipairs(arena:GetChildren()) do
			if model:IsA("Model") and model:GetAttribute("Interior") then
				setHidden(model, hrp ~= nil and inside(model, hrp.Position))
			end
		end
	end
	task.wait(0.15)
end
