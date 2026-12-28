-- ModuleScript "HeroGhost" -> StarterPlayerScripts.Client
-- Слепок тела героя без суставов: детали закреплены, их двигает тот, кто попросил слепок.
-- Из него делают копии мага (CloneShow) и тени Лиходея (UltShow).

local CollectionService = game:GetService("CollectionService")

local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local HeroGhost = {}

function HeroGhost.parts(character)
	local list = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

-- Слепок тела героя character в папку folder. Возвращает модель и её детали в том же порядке, что parts у хозяина.
local KEEP = { BasePart = true, Humanoid = true, Clothing = true, ShirtGraphic = true, BodyColors = true, CharacterMesh = true, DataModelMesh = true,
	Decal = true, SurfaceAppearance = true, Model = true, Accoutrement = true, WrapTarget = true, FaceControls = true }
local function kept(d)
	if d:FindFirstChildWhichIsA("WrapLayer") then
		return false -- слоёная одежда садится на тело только у живого героя, у копии она висела в воздухе рядом (Studio, ef8e1d6)
	end
	for name in pairs(KEEP) do
		if d:IsA(name) then
			return true
		end
	end
	return false
end
-- o: name, owner (номер игрока), color — свечение, ghost — прозрачность оружия, dark — тело залито цветом (тень Лиходея)
function HeroGhost.copy(character, parts, folder, o)
	local archivable = character.Archivable
	character.Archivable = true
	for i, p in ipairs(parts) do
		p:SetAttribute("CloneIndex", i) -- по номеру найдём у слепка ту же деталь
	end
	local body = character:Clone()
	character.Archivable = archivable
	for _, p in ipairs(parts) do
		p:SetAttribute("CloneIndex", nil)
	end
	if not body then
		return nil
	end
	local own = {}
	for _, d in ipairs(body:GetDescendants()) do
		for _, tag in ipairs(CollectionService:GetTags(d)) do
			CollectionService:RemoveTag(d, tag)
		end
		if not kept(d) or o.dark and (d:IsA("SurfaceAppearance") or d:IsA("Decal") or d:IsA("Clothing") or d:IsA("ShirtGraphic")) then
			d:Destroy() -- суставы, скрипты, звуки, искры и таблички над головой копии не нужны
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			d.LocalTransparencyModifier = 0
			if o.dark then
				d.Color, d.Material = o.dark, Enum.Material.SmoothPlastic
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
			end
			local i = d:GetAttribute("CloneIndex")
			if i then
				own[i] = { part = d, seen = d.Transparency }
			end
		elseif d:IsA("Humanoid") then
			d.RequiresNeck = false
			d.BreakJointsOnDeath = false
			d.EvaluateStateMachine = false -- иначе Humanoid сам включает столкновения головы и торса
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	for _, tag in ipairs(CollectionService:GetTags(body)) do
		CollectionService:RemoveTag(body, tag)
	end
	for name in pairs(body:GetAttributes()) do
		body:SetAttribute(name, nil)
	end
	body.Name = o.name
	body:SetAttribute("CloneOf", o.owner)
	local weapon = body:FindFirstChild("HeroSword")
	if weapon then
		weapon:SetAttribute("Ghost", o.ghost) -- WeaponLook оденет посох копии полупрозрачным
	end
	if not LiteMode.isOn() then
		local glow = Instance.new("Highlight")
		glow.FillColor = o.dark or o.color
		glow.FillTransparency = o.dark and 0.15 or 0.72
		glow.OutlineColor = o.color:Lerp(Color3.new(1, 1, 1), 0.5)
		glow.OutlineTransparency = 0.35
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = body
	end
	body.Parent = folder
	return body, own
end

------------------------------------------------------------------
-- Спрятать самого героя: облик «Арумагус» и «Танец теней». Звать step каждый кадр после камеры: она сама меняет
-- видимость своего героя. stop возвращает тело
------------------------------------------------------------------
local Hide = {}
Hide.__index = Hide

function HeroGhost.hide(character)
	character:SetAttribute("FormHidden", true) -- оружие прячет WeaponLook, взмахи и поза облика — SkillAction
	return setmetatable({ character = character, parts = {}, at = 0 }, Hide)
end

function Hide:step(now)
	if now >= self.at then -- одежда и шляпа могли доехать позже
		self.at = now + 0.5
		table.clear(self.parts)
		for _, d in ipairs(self.character:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				table.insert(self.parts, d)
			end
		end
	end
	for _, d in ipairs(self.parts) do
		d.LocalTransparencyModifier = 1
	end
end

function Hide:stop()
	self.character:SetAttribute("FormHidden", nil)
	for _, d in ipairs(self.character:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = 0
		end
	end
end

return HeroGhost
