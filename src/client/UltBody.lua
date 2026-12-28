-- ModuleScript "UltBody" -> StarterPlayerScripts.Client
-- Тела ультимейтов: Костяной исполин (UltShow) и Арумагус (FormShow). Модель со скелетом раздаёт WeaponModels в
-- ReplicatedStorage.BossProps, движения сняты клипами из Blender (BossClips). Тело только у игрока на экране: на сервере его нет.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrialBosses = require(Shared:WaitForChild("TrialBosses"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local UltBody = {}
UltBody.__index = UltBody

-- nil — модель ещё не приехала: зовущий обходится без неё
function UltBody.new(name, look, folder, scale)
	local store = ReplicatedStorage:FindFirstChild("BossProps")
	local proto = store and store:FindFirstChild(name)
	if not proto or not proto:FindFirstChildWhichIsA("MeshPart", true) then
		return nil
	end
	local model = proto:Clone()
	local bones = TrialBosses.bones(model, look, CFrame.new(), Clips.names(look), true) -- пока стоит в нуле: повороты покоя
	if next(bones) == nil then
		model:Destroy()
		return nil
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
			d.CastShadow = not LiteMode.isOn()
		end
	end
	model:ScaleTo(scale)
	model.Parent = folder
	return setmetatable({ model = model, actor = Clips.actor(look, bones), look = look, scale = scale, spin = {} }, UltBody)
end

-- at — рамка подошвы, лицом в -Z; clip — движение, t — секунда в нём, fade — за сколько перетекает из прежнего
function UltBody:show(at, clip, t, fade, dt)
	self.model:PivotTo(at)
	self.actor:play(1, clip, t, fade)
	self.actor:step(dt)
	if self.scale ~= 1 or next(self.spin) then
		for bone, b in pairs(self.actor.bones) do -- сдвиги костей в клипах — для модели в полный рост
			local cf = self.actor.now[bone] or CFrame.identity
			cf = CFrame.new(cf.Position * self.scale) * cf.Rotation
			b[1].Transform = b[3] * (self.spin[bone] and cf * self.spin[bone] or cf) * b[2]
		end
	end
end

function UltBody:length(clip)
	return Clips.length(self.look, clip)
end

function UltBody:destroy()
	self.model:Destroy()
end

return UltBody
