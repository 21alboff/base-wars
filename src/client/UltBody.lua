-- ModuleScript "UltBody" -> StarterPlayerScripts.Client
-- Тела ультимейтов: Костяной исполин (UltShow) и Арумагус (FormShow). Модель со скелетом раздаёт WeaponModels в
-- ReplicatedStorage.BossProps, движения сняты клипами из Blender (BossClips). Тело только у игрока на экране: на сервере его нет.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrialBosses = require(Shared:WaitForChild("TrialBosses"))
local Clips = require(script.Parent:WaitForChild("BossClips"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local UltBody = {}
UltBody.__index = UltBody

-- Образец модели, приехавший целиком: сеток и костей столько, сколько сосчитал сервер (отчёт dot 424)
local function whole(name)
	local store = ReplicatedStorage:FindFirstChild("BossProps")
	local proto = store and store:FindFirstChild(name)
	if not proto or not proto:FindFirstChildWhichIsA("MeshPart", true) then
		return nil
	end
	local count = 0
	for _, d in ipairs(proto:GetDescendants()) do
		count += (d:IsA("MeshPart") or d:IsA("Bone")) and 1 or 0
	end
	return count >= (proto:GetAttribute("Pieces") or 1) and proto or nil
end

function UltBody.ready(name)
	return whole(name) ~= nil
end

-- nil — модель ещё не приехала: зовущий обходится без неё
function UltBody.new(name, look, folder, scale)
	local proto = whole(name)
	if not proto then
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

------------------------------------------------------------------
-- Краска заранее. Сетка приезжает раньше картинки, и первые секунды тело стояло белым (Studio, 28.12.2026). Поэтому, пока
-- в бою есть герой этого класса, просим картинки скачать, а потом время от времени показываем у нижнего края экрана крошечную
-- почти прозрачную копию: картинку, которой давно не было в кадре, движок выгружает. В лобби копии нет, после боя её убираем.
------------------------------------------------------------------
local TINY, AHEAD = 0.01, 5 -- размер копии и расстояние от камеры
local SHOWN, EVERY = 3, 40 -- секунд в кадре и через сколько снова

local function wanted(class)
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("HeroClass") == class and (p:GetAttribute("MatchSide") or p:GetAttribute("InTrials")) then
			return true
		end
	end
	return false
end

function UltBody.keepWarm(name, class, folder)
	task.spawn(function()
		local copy = nil
		while true do
			local need = wanted(class)
			local proto = need and whole(name)
			if not proto then
				if copy and not need then
					copy:Destroy()
					copy = nil
				end
				task.wait(2)
				continue
			end
			if not copy then
				pcall(ContentProvider.PreloadAsync, ContentProvider, { proto })
				if not wanted(class) then -- герой ушёл, пока картинки грузились
					continue
				end
				copy = proto:Clone()
				copy.Name = "Warm" .. name
				for _, d in ipairs(copy:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
						d.Transparency = 0.98
					end
				end
				copy:ScaleTo(TINY)
			end
			copy.Parent = folder
			local move = RunService.RenderStepped:Connect(function()
				local cam = workspace.CurrentCamera
				if cam then
					local low = math.tan(math.rad(cam.FieldOfView / 2)) * AHEAD * 0.95
					copy:PivotTo(cam.CFrame * CFrame.new(0, -low, -AHEAD))
				end
			end)
			task.wait(SHOWN)
			move:Disconnect()
			copy.Parent = nil
			task.wait(EVERY)
		end
	end)
end

return UltBody
