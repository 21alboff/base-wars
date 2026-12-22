-- ModuleScript "LobbyStatue" -> Visuals
-- Большая статуя в центре площади лобби. knight() — безымянный страж из деталей: стоит сразу при запуске
-- и пока лучшего игрока нет. ofPlayer() — золотая статуя с обликом игрока; кто лучший, решает TopPlayer.server.lua.

local Players = game:GetService("Players")
local Kit = require(script.Parent:WaitForChild("Kit"))
local LobbyHD = require(script.Parent:WaitForChild("LobbyHD"))
local M = Kit.Mat

local Statue = {}
Statue.HEIGHT = 26 -- рост фигуры без поднятого меча

local GOLD = Color3.fromRGB(196, 150, 62) -- не светлее: металл на закатном солнце выгорает
local GOLD_DARK = Color3.fromRGB(156, 114, 46)

-- Меч остриём вверх, рукоять в точке cf
local function sword(k, x, y, z)
	k.tube(0.9, 3.4, x, y, z, GOLD_DARK, M.Metal)
	k.ball(1.5, x, y - 2, z, GOLD, M.Metal)
	k.box(5.2, 0.9, 1.1, x, y + 1.9, z, GOLD, M.Metal)
	k.box(1.7, 14, 0.5, x, y + 9, z, GOLD, M.Metal)
	k.box(1.2, 1.2, 0.5, x, y + 16, z, GOLD, M.Metal, 0, 0, 45)
end

-- cf — верх постамента, лицом в -Z
function Statue.knight(parent, cf)
	local model = Instance.new("Model")
	model.Name = "TopStatue"
	-- детали потом сменит HD-модель; её габарит с мечом и плащом не симметричен, отсюда сдвиг подошвы
	local k = Kit.new(LobbyHD.site(model, "Lobby_Knight", cf * CFrame.new(0.33, -0.08, -1.67), { 22.57, 46.1, 13.77 }, { exact = true, shadow = true }), cf)
	for _, s in ipairs({ -1, 1 }) do
		k.box(3.6, 1.8, 5, s * 2.5, 0.9, -0.5, GOLD_DARK, M.Metal)
		k.box(3, 9, 3.2, s * 2.5, 6, 0, GOLD, M.Metal)
		k.box(3.5, 2, 3.7, s * 2.5, 6, -0.2, GOLD_DARK, M.Metal)
		k.box(4.4, 2.6, 4.6, s * 5.6, 18.4, 0, GOLD_DARK, M.Metal, 0, 0, s * -12)
	end
	k.box(8.4, 4, 4.6, 0, 11, 0, GOLD_DARK, M.Metal)
	k.box(9, 8, 5, 0, 15.6, 0, GOLD, M.Metal)
	k.box(4, 5, 0.6, 0, 16, -2.6, GOLD_DARK, M.Metal, 0, 0, 45)
	k.box(10, 17, 0.8, 0, 10.6, 3.4, GOLD_DARK, M.Metal, -5) -- плащ
	-- голова в шлеме с гребнем
	k.box(4.4, 5, 4.6, 0, 22.4, 0, GOLD, M.Metal)
	k.box(4.6, 0.8, 1, 0, 22.8, -2.1, Kit.C.dark, M.Smooth)
	k.box(0.9, 3, 6, 0, 25, 0.4, GOLD_DARK, M.Metal)
	-- левая рука со щитом, правая поднимает меч
	k.box(2.8, 8, 3, -6, 14, -1, GOLD, M.Metal, 20)
	k.box(7, 9, 0.9, -6.4, 11.6, -3.6, GOLD, M.Metal)
	k.box(3.2, 3.2, 1.2, -6.4, 11.6, -3.7, GOLD_DARK, M.Metal, 0, 0, 45)
	k.box(2.8, 9.5, 3, 6.4, 22.6, 0, GOLD, M.Metal, 0, 0, -8)
	sword(k, 7.2, 27.6, 0)
	model.Parent = parent
	return model
end

-- Статуя игрока: его облик, отлитый в золоте. Может ждать загрузку и бросить ошибку — зовите через pcall.
function Statue.ofPlayer(parent, cf, userId)
	local model = Players:CreateHumanoidModelFromUserId(userId)
	model.Name = "TopStatue"
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("Decal")
			or d:IsA("SurfaceAppearance") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("SpecialMesh") then
			d.TextureId = ""
		elseif d:IsA("BasePart") then
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
			d.Material = Enum.Material.Metal
			d.Color = GOLD
			d.Reflectance = 0.12
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	local hum = model:FindFirstChildOfClass("Humanoid")
	assert(root and hum, "у модели игрока нет тела")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.EvaluateStateMachine = false
	root.Transparency = 1
	root.Anchored = true
	-- победная поза: правая рука поднята (сустава может не быть у нестандартного тела)
	local shoulder = model:FindFirstChild("RightShoulder", true)
	if shoulder and shoulder:IsA("Motor6D") then
		shoulder.C0 = shoulder.C0 * CFrame.Angles(math.rad(165), 0, 0)
	end
	-- рост одинаковый у всех: меряем тело от стоп до макушки, без шляп и крыльев
	local function span()
		local lo, hi = math.huge, -math.huge
		for _, p in ipairs(model:GetChildren()) do
			if p:IsA("BasePart") and p ~= root and not string.find(p.Name, "Arm") and not string.find(p.Name, "Hand") then
				lo = math.min(lo, p.Position.Y - p.Size.Y / 2)
				hi = math.max(hi, p.Position.Y + p.Size.Y / 2)
			end
		end
		return lo, hi
	end
	-- собираем в стороне от глаз, на постамент ставим готовую
	model:PivotTo(cf * CFrame.new(0, -400, 0))
	model.Parent = parent
	task.wait(0.2)
	local lo, hi = span()
	assert(hi > lo, "у модели игрока нет тела")
	model:ScaleTo(model:GetScale() * math.clamp(Statue.HEIGHT / (hi - lo), 1, 8))
	task.wait(0.2)
	lo = span()
	model:PivotTo(cf * CFrame.new(0, model:GetPivot().Position.Y - lo, 0))
	task.wait(0.2)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	local hand = model:FindFirstChild("RightHand") or model:FindFirstChild("Right Arm")
	if hand and shoulder then
		local blade = Instance.new("Model")
		blade.Name = "Sword"
		local at = CFrame.new(hand.Position) * cf.Rotation
		if not LobbyHD.place("Lobby_Sword", at * CFrame.new(0, -2.9, 0), { 5.8, 20.1, 1.48 }, blade) then
			sword(Kit.new(blade, at), 0, 0, 0)
		end
		blade.Parent = model
	end
	return model
end

return Statue
