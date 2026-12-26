-- ModuleScript "ThroneShow" -> StarterPlayerScripts.Client
-- Выход огра на троне (просьба ilias 25.12): четыре крысолюда выносят трон из ворот, огр сходит с него, танцует под джаз
-- и в конце указывает тростью прямо в камеру. Только картинка: босс в это время ждёт на сервере на своём месте.
--
-- Время — в долях джаза (0,375 с) от выхода из ворот, те же, что в TrialBosses.score(6) и tools/music/boss_themes.py:
--   0–12 несут; 12 трон встал; 13 и 15 стук трости, крысы подпрыгивают; 16 огр встаёт и прыгает через жерди, 18 приземлился;
--   20–36 танец;
--   24–38 крысы уносят пустой трон обратно в ворота; 38–43 трость смотрит в камеру; 44 бой.
-- Место — рамка stage: где босс стоит в бою, перёд −Z, к героям. Движения крыс — PorterClips (tools/hdcloud/porter_motion.py),
-- модели Boss_Porter, Boss_Throne и Creep_OgreSit раздаёт сервер (WeaponModels).
--
--   ThroneShow.throne(b)           — место трона
--   ThroneShow.porter(i, b)        — место крысолюда и повороты его костей
--   ThroneShow.camera(b, calm)     — куда смотрит камера
--   ThroneShow.load()              — скачать модели заранее: игрок вошёл на Арену
--   ThroneShow.new(parent), .step(show, stage, b), .sit(show, body, pose), .destroy(show) — то же на моделях в мире

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Clips = require(script.Parent:WaitForChild("PorterClips"))
local Ogre = require(script.Parent:WaitForChild("OgrePose"))

local Throne = {}
local clamp, sin, cos, exp, pi, max = math.clamp, math.sin, math.cos, math.exp, math.pi, math.max

Throne.SEAT = 11 -- трон встаёт в стольких стадах за местом босса: огр перепрыгивает жерди
Throne.FAR = 50 -- отсюда выносят и сюда уносят: ворота в 44
Throne.DOWN, Throne.KNOCKS, Throne.LAND, Throne.POINT = 12, { 13, 15 }, 18, 38 -- доли: удар о песок, стук трости, огр спрыгнул, трость в камеру
local GO, TURN = 26, 23.7 -- доли: пошли обратно; к этой крысы уже развернулись
local SPEED = (Throne.FAR - Throne.SEAT) / 11.5 -- стадов за долю
local STRIDE = 3.5 -- столько проходит крыса за круг походки, как в porter_motion.py
local POLE_X, POLE_LOW, POLE_HIGH = 3.144, 1.176, 4 -- жердь: в сторону от середины трона; высота на песке и на плечах
local ASIDE, ALONG = 0.95, 6.4 -- крыса снаружи жерди, у её конца
local PORTERS = { -- сторона, спереди или сзади, сдвиг круга походки, опоздание в сценке (доли)
	{ -1, -1, 0, 0 }, { 1, -1, 2.5, -0.12 }, { -1, 1, 1.5, -0.22 }, { 1, 1, 3, -0.07 },
}
local TINT = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(226, 214, 204), Color3.fromRGB(214, 220, 232), Color3.fromRGB(255, 232, 208) }

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Сколько трону ещё идти до своего места: к 12-й доле приехал, с 26-й уезжает. Разгон и торможение — по доле
local function away(b)
	if b < GO then
		local left = Throne.DOWN - b
		return left <= 0 and 0 or left < 1 and SPEED * left * left / 2 or SPEED * (left - 0.5)
	end
	local gone = b - GO
	return gone < 1 and SPEED * gone * gone / 2 or SPEED * (gone - 0.5)
end

-- Высота жерди: та же кривая, по которой в Blender стоят лапы (lower и lift в porter_motion.py)
local function pole(b)
	if b > 18 then
		b = 11 + clamp((GO - b) / 2.3, 0, 1) * 1.15
	end
	return POLE_HIGH + (POLE_LOW - POLE_HIGH) * clamp((b - 11.15) / 0.85, 0, 1) ^ 1.7
end

function Throne.throne(b)
	local far, up = away(b), pole(b) - POLE_LOW
	local held = up / (POLE_HIGH - POLE_LOW)
	local step = far / STRIDE * 2 * pi
	local since = b - Throne.DOWN
	local jolt = since > 0 and since < 4 and exp(-3 * since) * sin(since * 14) or 0 -- качнулся от удара о песок
	return CFrame.new(0, up + 0.05 * cos(2 * step) * held, Throne.SEAT + far)
		* CFrame.Angles(0.012 * sin(2 * step + 1) * held - 0.05 * jolt, 0, 0.022 * sin(step) * held)
end

-- Рамка, от которой идут движения огра (OgrePose.show): трон, а с 20-й доли — его боевое место. Прыжок — в самих движениях
function Throne.boss(b)
	if b < 16 then
		return Throne.throne(b)
	end
	return CFrame.new(0, 0, b < 20 and Throne.SEAT or 0)
end

------------------------------------------------------------------
-- Движения: строки PorterClips → таблицы векторов
------------------------------------------------------------------
local PAIR = {} -- кость слева ↔ справа
local function decode(clip)
	local digit = {}
	for i = 1, #Clips.ALPHA do
		digit[string.byte(Clips.ALPHA, i)] = i - 1
	end
	local out, base = {}, #Clips.ALPHA
	for name, text in pairs(clip.bones) do
		local list, n = table.create(#text / 6), 0
		for at = 1, #text, 6 do
			local a, b, c, d, e, f = string.byte(text, at, at + 5)
			n += 1
			list[n] = Vector3.new((digit[a] * base + digit[b] - Clips.ZERO) / 1000, (digit[c] * base + digit[d] - Clips.ZERO) / 1000,
				(digit[e] * base + digit[f] - Clips.ZERO) / 1000)
		end
		out[name] = list
		local side = string.sub(name, -1)
		PAIR[name] = (side == "L" or side == "R") and string.sub(name, 1, -2) .. (side == "L" and "R" or "L") or name
	end
	return { bones = out, last = clip.beats * Clips.PER, beats = clip.beats }
end
local CARRY, ACT = decode(Clips.Carry), decode(Clips.Act)
Throne.BONES = { Hips = true }
for _, clip in ipairs({ CARRY, ACT }) do
	for name in pairs(clip.bones) do
		if name ~= "Root" and name ~= "Shift" then
			Throne.BONES[name] = true
		end
	end
end

local function at(clip, name, beat)
	local list = clip.bones[name]
	if not list then
		return Vector3.zero
	end
	local f = beat * Clips.PER
	local i = clamp(math.floor(f), 0, clip.last - 1)
	return list[i + 1]:Lerp(list[i + 2], clamp(f - i, 0, 1))
end

local function turned(v)
	local a = v.Magnitude
	return a < 1e-5 and CFrame.identity or CFrame.fromAxisAngle(v / a, a)
end

-- Место крысолюда i в осях stage и повороты костей { [имя] = CFrame } в осях его тела относительно старшей кости
function Throne.porter(i, b, moves)
	moves = moves or {}
	local side, front, phase, late = table.unpack(PORTERS[i])
	local far, back = away(b), b >= TURN
	-- в сценке каждый пугается и танцует чуть вразнобой, а ставят и поднимают вместе
	local own = b + late * smooth((b - 12.6) / 0.4) * (1 - smooth((b - 21.5) / 0.7))
	local act = clamp(own - Clips.START, 0, ACT.beats)
	local walk = b < GO and -far / STRIDE + phase or far / STRIDE + phase
	walk %= CARRY.beats
	local k = b < 18 and smooth((b - Clips.START) / 0.3) or 1 - smooth((b - GO) / 0.35) -- 0 — походка, 1 — сценка
	local flip = side > 0 -- движения записаны для того, у кого жердь справа
	local flipWalk = flip ~= back -- обратно жердь на другом плече
	local function value(name)
		local v
		if k < 1 then
			v = at(CARRY, flipWalk and PAIR[name] or name, walk)
			if flipWalk then
				v = Vector3.new(v.X, -v.Y, -v.Z)
			end
		end
		if k > 0 then
			local a = at(ACT, flip and PAIR[name] or name, act)
			if flip then
				a = Vector3.new(a.X, -a.Y, -a.Z)
			end
			v = v and v:Lerp(a, k) or a
		end
		return v
	end
	for name in pairs(Throne.BONES) do
		moves[name] = turned(value(name))
	end
	-- сдвиги: у зеркального меняется только «вбок»
	local s, r = at(ACT, "Shift", act), at(ACT, "Root", act)
	s = Vector3.new(flip and -s.X or s.X, s.Y, s.Z)
	local w = at(CARRY, "Shift", walk)
	w = Vector3.new(flipWalk and -w.X or w.X, w.Y, w.Z)
	moves.Hips = CFrame.new(w:Lerp(s, k) * Clips.HEIGHT) * moves.Hips
	local yaw = back and (flip and -pi or pi) or r.Y * (flip and -1 or 1)
	return CFrame.new(side * (POLE_X + ASIDE), r.X * Clips.HEIGHT, Throne.SEAT + far + front * ALONG) * CFrame.Angles(0, yaw, 0), moves
end

------------------------------------------------------------------
-- Камера
------------------------------------------------------------------
-- { доля, доля, eye =, to = (куда приедет), look =, lookTo =, fov =, with = едет вместе с троном }
local SHOTS = {
	{ 0, 6.2, eye = { 6, 5, -23 }, to = { 7, 9.5, -21 }, look = { 0, 7.8, -2 }, lookTo = { 0, 7.8, 0 }, fov = 56, with = true }, -- пятится перед носилками
	{ 6.2, 10.9, eye = { -14.5, 5, 3 }, to = { -12.5, 8, -6 }, look = { 0, 7.2, -1 }, lookTo = { 0, 7.4, 0 }, fov = 58, with = "look" }, -- лапы семенят, Стив качается
	{ 10.9, 16, eye = { 10, 9.6, -10.5 }, to = { 8.5, 9, -8.5 }, look = { 0, 6.3, 9.5 }, fov = 56 }, -- трон встал, стук, крысы подпрыгивают
	{ 16, 20, eye = { -7, 2.2, -14 }, to = { -5.5, 2.8, -17 }, look = { 0, 8.4, 10 }, lookTo = { 0, 5.6, 0 }, fov = 58, ease = "out" }, -- прыгает на песок
	{ 20, 28, eye = { 4.6, 5.8, -22 }, to = { 5.2, 6.0, -20.5 }, look = { 5.4, 6.0, 0 }, fov = 50, wide = 1.7 }, -- танец; огр справа, имя слева
	{ 28, 32, eye = { -8.5, 3, -13.5 }, to = { -11, 4, -11.5 }, look = { 0, 5, 1.5 }, fov = 56 }, -- сбоку: за спиной уносят трон
	{ 32, 36, eye = { 3.5, 8.4, -17 }, to = { 0.6, 7.6, -15 }, look = { 0, 5.4, 0 }, lookTo = { 0, 6, 0 }, fov = 54 },
	-- трость идёт вдоль x = 2,35 на высоте 6,5: камера стоит на этой прямой чуть выше, лицо видно над черепом
	{ 36, 38, eye = { 1.2, 7.8, -19 }, to = { 2.2, 8, -17.4 }, look = { 0, 6.4, 0 }, lookTo = { 0.4, 6.8, 0 }, fov = 52, ease = "in" }, -- замах
	{ 38, 44, eye = { 2.3, 7.8, -16.2 }, to = { 2.3, 7.6, -15.4 }, look = { 0.6, 6.9, 0 }, fov = 50 }, -- трость прямо в камеру
}
local function v3(t)
	return Vector3.new(t[1], t[2], t[3])
end

-- eye, look (в осях stage), угол обзора, wide (на экране уже такого угол шире). calm — камера не едет внутри плана
function Throne.camera(b, calm)
	local shot = SHOTS[#SHOTS]
	for _, s in ipairs(SHOTS) do
		if b < s[2] then
			shot = s
			break
		end
	end
	local a = clamp((b - shot[1]) / (shot[2] - shot[1]), 0, 1)
	a = calm and 1 or shot.ease == "in" and a * a or shot.ease == "out" and 1 - (1 - a) ^ 2 or smooth(a)
	local eye, look = v3(shot.eye), v3(shot.look)
	eye, look = eye:Lerp(shot.to and v3(shot.to) or eye, a), look:Lerp(shot.lookTo and v3(shot.lookTo) or look, a)
	if shot.with then
		local ride = Vector3.new(0, 0, Throne.SEAT + away(b))
		look += ride
		if shot.with == true then
			eye += ride
		end
	end
	return eye, look, shot.fov, shot.wide
end

------------------------------------------------------------------
-- Модели в мире
------------------------------------------------------------------
local function dress(name, parent)
	local store = ReplicatedStorage:FindFirstChild("BossProps")
	local proto = store and store:FindFirstChild(name)
	local copy = proto and proto:Clone()
	if copy then
		copy.Parent = parent
	end
	return copy
end

-- Кости рассчитаны на рост Clips.HEIGHT; повороты в покое считаем один раз, пока модель стоит как загрузилась
local function bonesOf(model, names)
	local list, frame = {}, model:GetPivot()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Bone") and names[d.Name] then
			local cf, host = d.CFrame, d.Parent
			while host:IsA("Bone") do
				cf = host.CFrame * cf
				host = host.Parent
			end
			local r = (frame:Inverse() * host.CFrame * cf).Rotation
			list[d.Name] = { d, r, r:Inverse() }
		end
	end
	return list
end

-- Скачивает list вместе с картинками и ждёт. true — всё здесь
function Throne.fetch(list)
	local failed = {}
	local ok = pcall(function()
		ContentProvider:PreloadAsync(list, function(content, status)
			if status ~= Enum.AssetFetchStatus.Success then
				table.insert(failed, content)
			end
		end)
	end)
	for _, content in ipairs(failed) do -- движок порой сообщает о неудаче, которой не было
		local asked, status = pcall(ContentProvider.GetAssetFetchStatus, ContentProvider, content)
		ok = ok and asked and status == Enum.AssetFetchStatus.Success
	end
	return ok
end

-- Картинки модели игра качает, только когда её видно: при первом выходе Стив около секунды сидел белым (Studio, 5c46201).
-- Поэтому просим всё заранее, а пока не приехало, трон не выносим
local PAUSE, PAUSE_MAX = 3, 60
local MODELS = { "Creep_OgreSit", "Boss_Throne", "Boss_Porter" }
local PATIENT = PAUSE * 8 -- за 21 с кость так и не пришла: значит, её нет в самой модели, выносим трон без неё
local WHOLE = { Creep_OgreSit = Ogre.BONES, Boss_Porter = Throne.BONES } -- эти кости двигает показ: нужны все до одной
local function whole(model, names)
	local have = {}
	for _, d in ipairs(model:GetDescendants()) do
		have[d.Name] = have[d.Name] or d:IsA("Bone")
	end
	for name in pairs(names or {}) do
		if not have[name] then
			return false
		end
	end
	return true
end
local asked, loaded = false, false
local function try(pause)
	local store, list = ReplicatedStorage:FindFirstChild("BossProps"), {}
	for _, name in ipairs(MODELS) do
		local model = store and store:FindFirstChild(name)
		if model and model:FindFirstChildWhichIsA("MeshPart", true) and (pause >= PATIENT or whole(model, WHOLE[name])) then
			table.insert(list, model)
		end
	end
	loaded = #list == #MODELS and Throne.fetch(list)
	if not loaded then
		task.delay(pause, try, math.min(pause * 2, PAUSE_MAX))
	end
end
function Throne.load()
	if not asked then
		asked = true
		task.spawn(try, PAUSE)
	end
end

-- nil — модели ещё не приехали: босс выйдет пешком
function Throne.new(parent)
	if not loaded then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "ThroneShow"
	local show = { folder = folder, porters = {}, throne = dress("Boss_Throne", folder), sitter = dress("Creep_OgreSit", folder) }
	for i = 1, #PORTERS do
		local model = dress("Boss_Porter", folder)
		if not model then
			break
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("SurfaceAppearance") then
				d.Color = TINT[i]
			end
		end
		show.porters[i] = { model = model, bones = bonesOf(model, Throne.BONES), moves = {} }
	end
	if not show.throne or not show.sitter or #show.porters < #PORTERS then
		folder:Destroy()
		return nil
	end
	show.sitting = bonesOf(show.sitter, Ogre.BONES)
	folder.Parent = parent
	return show
end

function Throne.step(show, stage, b)
	local gone = b > Throne.POINT + 0.5 -- уже за воротами: не рисуем
	if gone ~= (show.gone or false) then
		show.gone = gone
		for _, d in ipairs(show.folder:GetDescendants()) do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = gone and 1 or 0
			end
		end
	end
	if gone then
		return
	end
	b = max(b, 0)
	show.throne:PivotTo(stage * Throne.throne(b))
	for i, p in ipairs(show.porters) do
		local place, moves = Throne.porter(i, b, p.moves)
		p.model:PivotTo(stage * place)
		for name, bone in pairs(p.bones) do
			bone[1].Transform = bone[3] * moves[name] * bone[2]
		end
	end
end

-- Сидящий Стив: body — рамка его туловища. nil вместо позы — встал, модель убрана (на 16-й доле, вместе со сменой кадра)
function Throne.sit(show, body, pose)
	if pose then
		show.sitter:PivotTo(body * CFrame.new(0, -Ogre.HEIGHT, 0))
		Ogre.bend(show.sitting, pose)
	elseif show.sitter.Parent then
		show.sitter.Parent = nil
	end
end

function Throne.destroy(show)
	show.sitter:Destroy()
	show.folder:Destroy()
end

return Throne
