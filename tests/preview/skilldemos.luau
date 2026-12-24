-- Кадры показов способностей (Shared.SkillDemos) для tests/preview/skilldemos.mjs: перед этим текстом скрипт кладёт
-- заглушку Roblox, настоящие модули (Config, Poses, Demos, Shapes) и IDS, FPS, SIZE. Работает настоящий SkillDemo.lua:
-- печатаем то, что он расставил во ViewportFrame. Героя заменяет фигура из деталей: аватара игрока здесь нет.
local RS = game:GetService("ReplicatedStorage")
local models = Instance.new("Folder")
models.Name = "WeaponModels"
models.Parent = RS
for _, set in ipairs(SHAPES) do
	for name, shape in pairs(set) do
		if string.find(name, "^Weapon_") or string.find(name, "^Necro_") or name == "Creep_Wolf" then
			local m = Instance.new("Model")
			m.Name = name
			local p = Instance.new("Part") -- заглушка не считает MeshPart деталью
			p.Name = name
			p.Size = Vector3.new(shape.size[1], shape.size[2], shape.size[3])
			p.CFrame = CFrame.new(shape.center[1], shape.center[2], shape.center[3])
			p:SetAttribute("Mesh", name)
			p.Parent = m
			m.Parent = models
		end
	end
end

local function num(x)
	return string.format("%.4f", x)
end
local function list(...)
	local out = { ... }
	for i, v in ipairs(out) do
		out[i] = num(v)
	end
	return "[" .. table.concat(out, ",") .. "]"
end

local holder = Instance.new("Frame")
local demo = SkillDemo.new(holder, { ZIndex = 1 })
rawget(demo.view, "__props").AbsoluteSize = Vector2.new(SIZE[1], SIZE[2])
local clock = 0
for _, id in ipairs(IDS) do
	demo.set(id)
	local n = math.floor(Demos.length(id) * FPS)
	for f = 0, n - 1 do
		clock += 1
		-- первый шаг ставит начало сцены: дальше время от него
		if f == 0 then
			BASE = clock * 100
		end
		demo.step(BASE + f / FPS)
		local parts, texts = {}, {}
		for _, d in ipairs(demo.view:GetDescendants()) do
			if d.ClassName == "Part" and d.CFrame.Position.Y > -100 then
				local decal = d:FindFirstChildOfClass("Decal")
				local alpha = decal and 1 - (decal.Transparency or 0) or 1 - (d.Transparency or 0)
				if alpha > 0.02 and d.Size.X < 300 then
					local c = decal and decal.Color3 or d.Color
					local shape = decal and "glow" or d:GetAttribute("Mesh") or d.Shape and d.Shape.Name or "Block"
					table.insert(parts, string.format('{"s":"%s","m":%s,"z":%s,"c":%s,"a":%s,"n":%s}', shape, list(d.CFrame:GetComponents()),
						list(d.Size.X, d.Size.Y, d.Size.Z), list(c.R, c.G, c.B), num(alpha), tostring(d.Material == Enum.Material.Neon)))
				end
			elseif d.ClassName == "TextLabel" and d.Visible then
				local c = d.TextColor3
				table.insert(texts, string.format('{"t":"%s","x":%s,"y":%s,"h":%d,"c":%s,"a":%s}', d.Text, num(d.Position.X.Scale), num(d.Position.Y.Scale), d.TextSize,
					list(c.R, c.G, c.B), num(1 - d.TextTransparency)))
			end
		end
		local eye, look, fov = Demos.camera(id, SIZE[1] / SIZE[2])
		print(string.format('{"id":"%s","f":%d,"n":%d,"show":%s,"eye":%s,"look":%s,"fov":%s,"parts":[%s],"texts":[%s]}', id, f, n,
			num(1 - demo.view.ImageTransparency), list(eye[1], eye[2], eye[3]), list(look[1], look[2], look[3]), num(fov), table.concat(parts, ","), table.concat(texts, ",")))
	end
	demo.clear()
end
