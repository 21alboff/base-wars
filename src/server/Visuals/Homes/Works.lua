-- ModuleScript "Works" -> Visuals.Homes
-- Работы своего замка, общие для всех рас: лесопилка, рудник и стол управляющего с договором.
-- Модели Work_* слеплены в Blender (tools/hdcloud/village.json), пока их нет, видны простые детали.
-- Твёрдые коробки невидимы и остаются под моделью. Раса может поставить своё: Land.work(ctx, id, frame, parent).

local Visuals = script.Parent and script.Parent.Parent
local Kit = require(Visuals:WaitForChild("Kit"))
local LobbyHD = require(Visuals:WaitForChild("LobbyHD"))

local Works = {}

local M = Kit.Mat
local WOOD, DARK = Color3.fromRGB(150, 108, 66), Color3.fromRGB(92, 64, 42)
local ROOF, ROCK = Color3.fromRGB(150, 70, 48), Color3.fromRGB(134, 124, 110)
local GOLD, BLUE = Color3.fromRGB(214, 170, 80), Color3.fromRGB(40, 60, 120)

-- Невидимые твёрдые коробки: { w, h, d, x, y низа, z }
local function solids(parent, frame, list)
	for _, s in ipairs(list) do
		local p = Kit.solid(Kit.newPart(parent, Vector3.new(s[1], s[2], s[3]), frame * CFrame.new(s[4], s[5] + s[2] / 2, s[6]), ROCK))
		p.Name = "Solid"
		p.Transparency = 1
		p.CastShadow = false
	end
end

-- frame — середина площадки 28 на 24, перед в -Z
function Works.sawmill(frame, parent)
	local k = Kit.new(LobbyHD.site(parent, "Work_Sawmill", frame, { 30.8, 15.1, 24.6 }, { exact = true, shadow = true, base = 3 }), frame)
	k.box(22, 1, 15, -0.6, 11.5, 4, ROOF, M.Slate)
	k.box(20, 8, 0.8, -0.6, 4, 9.8, WOOD, M.Planks)
	for _, x in ipairs({ -10, 9 }) do
		k.box(1, 11, 1, x, 5.5, -1.4, DARK, M.Wood)
	end
	k.box(18, 4, 5, -1, 2, -8.4, WOOD, M.Wood)
	-- диск пилы крутит клиент (HomeQuestUI ищет атрибут SawBlade)
	local blade = LobbyHD.site(parent, "Work_Blade", frame * CFrame.new(-0.6, 1, 2.9), { 6.8, 6.8, 0.3 }, { exact = true })
	blade:SetAttribute("SawBlade", true)
	solids(parent, frame, { { 20, 12, 1, -0.6, 0, 9.8 }, { 1, 9, 12, -10.2, 0, 4 }, { 1, 9, 12, 9, 0, 4 }, { 16, 3.4, 3, -0.6, 0, 2.9 },
		{ 17, 4.5, 6, -1.2, 0, -9 }, { 5, 3, 15, 13, 0, 3 } })
end

function Works.quarry(frame, parent)
	local k = Kit.new(LobbyHD.site(parent, "Work_Quarry", frame, { 25.8, 16.6, 27.2 }, { exact = true, shadow = true, base = 3 }), frame)
	k.box(23, 9, 13, 0, 4.5, 4, ROCK, M.Rock)
	k.box(16, 5, 9, 0, 11, 4.5, ROCK, M.Rock)
	k.box(5.4, 6.4, 1, 0, 3.2, -2.8, Color3.fromRGB(26, 20, 18), M.Slate)
	k.box(8, 1, 4, 0, 7, -4.6, DARK, M.Wood)
	solids(parent, frame, { { 22, 13, 12.6, 0, 0, 4.6 }, { 8, 7.6, 1, 0, 0, -2.6 } })
end

-- Пустая площадка: колышки с верёвкой и сложенный материал
function Works.empty(frame, parent)
	local k = Kit.new(parent, frame)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			k.box(0.6, 2.6, 0.6, sx * 13, 1.3, sz * 11, DARK, M.Wood)
		end
		Kit.noShadow(k.box(0.15, 0.15, 22, sx * 13, 2.2, 0, GOLD, M.Fabric))
	end
	Kit.noShadow(k.box(26, 0.15, 0.15, 0, 2.2, 11, GOLD, M.Fabric))
	for i = 0, 2 do
		k.box(9, 0.6, 1.6, -5, 0.4 + (i // 2) * 0.6, 4 + (i % 2) * 1.8, WOOD, M.Planks)
	end
	k.box(3, 3, 3, 6, 1.5, 5, WOOD, M.Planks)
end

-- Стол: frame — середина на полу, игрок подходит со стороны -Z
function Works.desk(frame, parent)
	local k = Kit.new(LobbyHD.site(parent, "Work_Desk", frame, { 5.6, 4.6, 2.95 }, { exact = true }), frame)
	k.box(5.6, 0.4, 2.8, 0, 2.7, 0, WOOD, M.Wood)
	for _, x in ipairs({ -2.3, 2.3 }) do
		k.box(0.5, 2.6, 2.2, x, 1.3, 0, DARK, M.Wood)
	end
	k.box(1.8, 1.6, 0.1, 0, 1.9, -1.45, BLUE, M.Fabric)
	k.box(2.2, 0.06, 1.4, 0, 2.95, -0.2, Color3.fromRGB(236, 222, 184), M.Fabric)
	solids(parent, frame, { { 5.6, 3, 2.8, 0, 0, 0 } })
end

return Works
