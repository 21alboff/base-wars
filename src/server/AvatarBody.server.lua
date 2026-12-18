-- Script "AvatarBody" -> ServerScriptService.Server
-- Одно тело для всех героев: стандартные части тела Roblox и обычные пропорции, а одежда, аксессуары,
-- лицо и цвет кожи остаются свои. С пакетом тела другого формата герой стоял на месте и не ходил
-- (сообщение ilias 18.12), а в PvP у всех заодно одинаковый размер и одна зона попадания.
-- Сервер пересобирает героя по описанию аватара без пакета тела, когда облик игрока загрузился.

local Players = game:GetService("Players")

local BODY_PARTS = { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }
local SCALES = {
	HeightScale = 1,
	WidthScale = 1,
	DepthScale = 1,
	HeadScale = 1,
	BodyTypeScale = 0,
	ProportionScale = 0,
}

-- Описание уже стандартное: пересобирать нечего
local function isStandard(desc)
	for _, name in ipairs(BODY_PARTS) do
		if desc[name] ~= 0 then
			return false
		end
	end
	for name, value in pairs(SCALES) do
		if math.abs(desc[name] - value) > 1e-3 then
			return false
		end
	end
	return true
end

local function normalize(player, character)
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local ok, desc = pcall(hum.GetAppliedDescription, hum)
	if not ok or not desc or isStandard(desc) then
		return
	end
	local fixed = desc:Clone()
	for _, name in ipairs(BODY_PARTS) do
		fixed[name] = 0
	end
	for name, value in pairs(SCALES) do
		fixed[name] = value
	end
	-- Пока описание применяется, игрок мог уже уйти или возродиться
	if player.Character ~= character or not character.Parent then
		return
	end
	local applied, err = pcall(hum.ApplyDescription, hum, fixed)
	if not applied then
		warn("AvatarBody: не удалось поставить стандартное тело для " .. player.Name .. ": " .. tostring(err))
	end
end

local function onPlayer(player)
	player.CharacterAppearanceLoaded:Connect(function(character)
		normalize(player, character)
	end)
	if player.Character and player:HasAppearanceLoaded() then
		task.spawn(normalize, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end
