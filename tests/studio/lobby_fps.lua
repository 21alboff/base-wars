-- Что в лобби стоит дороже всего. Запуск: Play, герой на площади, вид «Client», вставить весь файл в Command Bar.
-- Около пяти минут ничего не трогать. Скрипт по очереди убирает одну часть картинки только у этого игрока, меряет
-- кадры и возвращает её обратно. Итог — таблица в Output между строками LOBBY FPS. На сервер ничего не идёт.
-- Лёгкую графику меряет тот же скрипт: перед запуском включить её клавишей L.
-- Последние опыты (рельеф, всё убрано) не откатываются: после прогона Play надо остановить.

local RunService, Lighting = game:GetService("RunService"), game:GetService("Lighting")
local Stats, Player = game:GetService("Stats"), game:GetService("Players").LocalPlayer
local castle = workspace:WaitForChild("LobbyCastle", 10)
assert(castle, "площади нет: запустите Play в лобби")
local C = Vector3.new(1500, 60, 0)
local VIEWS = {
	{ "город", CFrame.lookAt(C + Vector3.new(-54, 8, 30), C + Vector3.new(60, 8, 0)) },
	{ "замок", CFrame.lookAt(C + Vector3.new(30, 12, 24), C + Vector3.new(-100, 24, -4)) },
}
local cam = workspace.CurrentCamera

local function each(root, test, change) -- меняет подходящие объекты и возвращает откат
	local undo = {}
	for _, d in ipairs(root:GetDescendants()) do
		if test(d) then
			table.insert(undo, change(d))
		end
	end
	return function()
		for _, f in ipairs(undo) do
			f()
		end
	end
end
local function set(key, value)
	return function(d)
		local was = d[key]
		d[key] = value
		return function()
			d[key] = was
		end
	end
end
local function hide(...)
	local list = {}
	for _, o in ipairs({ ... }) do
		table.insert(list, { o, o.Parent })
		o.Parent = nil
	end
	return function()
		for _, e in ipairs(list) do
			e[1].Parent = e[2]
		end
	end
end
local function isPart(d)
	return d:IsA("BasePart")
end

local TESTS = {
	{ "как есть", function() end },
	{ "как есть, прогретое", function() end },
	{ "без интерфейса", function()
		return each(Player.PlayerGui, function(d) return d:IsA("ScreenGui") and d.Enabled end, set("Enabled", false))
	end },
	{ "без теней", function() return set("GlobalShadows", false)(Lighting) end },
	{ "рельеф без тени", function() return set("CastShadow", false)(workspace.Terrain) end },
	{ "без точечного света", function()
		return each(workspace, function(d) return d:IsA("Light") and d.Enabled end, set("Enabled", false))
	end },
	{ "без частиц и огня", function()
		return each(workspace, function(d) return (d:IsA("ParticleEmitter") or d:IsA("Fire")) and d.Enabled end, set("Enabled", false))
	end },
	{ "без прозрачных деталей", function()
		return each(castle, function(d) return isPart(d) and d.Transparency > 0 and d.Transparency < 1 end, set("LocalTransparencyModifier", 1))
	end },
	{ "без эффектов кадра", function()
		return each(Lighting, function(d) return d:IsA("PostEffect") and d.Enabled end, set("Enabled", false))
	end },
	{ "без дымки", function()
		local a = Lighting:FindFirstChildOfClass("Atmosphere")
		return a and hide(a)
	end },
	{ "без своих текстур", function()
		return each(castle, function(d) return isPart(d) and d.MaterialVariant ~= "" end, set("MaterialVariant", ""))
	end },
	{ "всё гладкое", function()
		return each(castle, isPart, set("Material", Enum.Material.SmoothPlastic))
	end },
	{ "без живности", function() return workspace:FindFirstChild("LobbyLife") and hide(workspace.LobbyLife) end },
	{ "без зелени", function()
		local g = castle:FindFirstChild("Green") or castle:FindFirstChild("LobbyGreen")
		return g and hide(g)
	end },
	{ "без города", function() return hide(castle.City) end },
	{ "без замка", function() return hide(castle.FarCastle) end },
	{ "без моря и дали", function() return hide(castle.Horizon) end },
	{ "без поля боя и прочего мира", function() return workspace:FindFirstChild("World") and hide(workspace.World) end },
	{ "без людей", function()
		return each(workspace, function(d) return isPart(d) and d:FindFirstAncestorOfClass("Model") ~= nil
			and d:FindFirstAncestorOfClass("Model"):FindFirstChildOfClass("Humanoid") ~= nil end, set("LocalTransparencyModifier", 1))
	end },
	{ "как есть, ещё раз", function() end }, -- насколько числа плывут за прогон
	{ "без рельефа", function() workspace.Terrain:Clear() end },
	{ "и без площади", function() castle.Parent = nil end },
}

local function stat(name)
	local ok, v = pcall(function() return Stats[name] end)
	return ok and type(v) == "number" and v or 0
end
-- (единицы двух Render*FrameTime Roblox не называет, поэтому печатаются как есть)
-- вызовы и треугольники важны для телефона, времена (мс) показывают, упёрлось ли в скрипты, процессор или видеокарту
local STATS = { "SceneDrawcallCount", "SceneTriangleCount", "HeartbeatTime",
	"RenderCPUFrameTime", "RenderGPUFrameTime", "ShadowsDrawcallCount", "ShadowsTriangleCount", "UI2DDrawcallCount" }
local function measure(seconds)
	local n, t0 = 0, os.clock()
	local sum = {}
	while os.clock() - t0 < seconds do
		RunService.RenderStepped:Wait()
		n += 1
		for i, name in ipairs(STATS) do
			sum[i] = (sum[i] or 0) + stat(name)
		end
	end
	for i in ipairs(STATS) do
		sum[i] /= n
	end
	return n / (os.clock() - t0), sum
end

task.spawn(function()
	local was = cam.CameraType
	cam.CameraType = Enum.CameraType.Scriptable
	local rows = {}
	for _, t in ipairs(TESTS) do
		local ok, undo = pcall(t[2])
		local row = t[1] .. (ok and "" or " (не вышло: " .. tostring(undo) .. ")")
		for _, v in ipairs(VIEWS) do
			cam.CFrame = v[2]
			task.wait(1.2)
			local fps, m = measure(5)
			row ..= string.format(" | %s %.1f к/с, вызовов %d, треуг. %d, скрипты %.1f мс, проц %.4g, видео %.4g, тени %d/%d, интерфейс %d",
				v[1], fps, m[1], m[2], m[3] * 1000, m[4], m[5], m[6], m[7], m[8])
		end
		table.insert(rows, row)
		if ok and undo then
			undo()
		end
	end
	cam.CameraType = was
	print("LOBBY FPS\n" .. table.concat(rows, "\n") .. "\nLOBBY FPS конец")
end)
