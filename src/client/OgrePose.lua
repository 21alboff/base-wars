-- ModuleScript "OgrePose" -> StarterPlayerScripts.Client
-- Движения огра-щёголя: клипы из Blender (OgreClips — бой, OgreShow — выход на Арену; пишет tools/hdcloud/ogre_motion.py)
-- превращаются в повороты костей. Зовут CreepLife (бой и лагеря) и показ на Арене.
--
--   pose = Ogre.clip("Smash", t)      — поза клипа в момент t секунд
--   pose = Ogre.show(b)               — поза на троне и в танце, b — доля джаза от выхода из ворот; вторым — номер части:
--                                       "Sit" и "Stand" — начало на земле под серединой сиденья, "Dance" — на месте боя;
--                                       третьим — модель: до 16-й доли Creep_OgreSit, потом Creep_Ogre
--   Ogre.mix(a, b, k)                 — перевести позу a к b на долю k
--   Ogre.cane(pose)                   — где трость в осях туловища стоящего (её деталь приварена к Body); у сидящего (pose.Seat) точки сгиба свои
-- Поза: pose[имя] = CFrame. Body — сдвиг и поворот тела от его места у стоящего, остальные — поворот кости относительно
-- старшей, оси как в CreepLife. Transform кости = R⁻¹ · поворот · R. pose.Cane — трость в осях кисти.

local Clips = require(script.Parent:WaitForChild("OgreClips"))
local Show = require(script.Parent:WaitForChild("OgreShow"))

local Ogre = {}
local V3 = Vector3.new
local FPS = 30

-- Точки сгиба, те же, что в ogre_rig.py и ogre_motion.py: порядок имён — порядок каналов в клипах
local MID = {
	{ "Body", V3(0, 0, 0) }, { "Chest", V3(0, -1.2, 0.8), "Body" }, { "Belly", V3(0, -0.8, -0.4), "Body" }, { "Head", V3(0, 2.3, -1.1), "Chest" },
	{ "Jaw", V3(0, 2.36, -2.2), "Head" }, { "Chin", V3(0, 1.45, -3.1), "Jaw" },
}
local SIDE = {
	{ "Arm", V3(2.8, 2.4, 0.6), "Chest" }, { "Fore", V3(4.35, 0.95, 0.65), "Arm" }, { "Hand", V3(5.75, -0.55, 0.65), "Fore" },
	{ "Fing", V3(6.62, -1.5, 0.7), "Hand" }, { "Thumb", V3(5.8, -1.2, -0.1), "Hand" },
	{ "Leg", V3(1.75, -2.9, 0.5), "Body" }, { "Shin", V3(1.85, -3.65, 0.35), "Leg" }, { "Foot", V3(1.9, -4.35, 0.5), "Shin" },
}
local NAMES, AT, UP = {}, {}, {}
for _, b in ipairs(MID) do
	table.insert(NAMES, b[1])
	AT[b[1]], UP[b[1]] = b[2], b[3]
end
for lr, side in pairs({ L = -1, R = 1 }) do
	for i, b in ipairs(SIDE) do
		NAMES[#MID + (lr == "R" and #SIDE or 0) + i] = b[1] .. lr
		AT[b[1] .. lr] = V3(side * b[2].X, b[2].Y, b[2].Z)
		UP[b[1] .. lr] = (b[3] == "Chest" or b[3] == "Body") and b[3] or b[3] .. lr
	end
end
Ogre.NAMES, Ogre.AT, Ogre.UP = NAMES, AT, UP
-- Сидящая модель: кости те же, места другие. Качается туловище, голова и рука с тростью, для трости хватает этой цепочки
local SEAT = {}
for name, at in pairs({
	Body = V3(0, 0, 0), Chest = V3(0, 0.35, 0.12), ArmR = V3(0.20, 0.60, 0.13), ForeR = V3(0.37, 0.49, 0.12), HandR = V3(0.425, 0.62, 0.07),
}) do
	SEAT[name] = name == "Body" and at or at * 11.3 - V3(0, 3.06, 1.9)
end
Ogre.SEAT = SEAT
Ogre.HEIGHT = 5 -- середина туловища стоящего над землёй
Ogre.BONES = {} -- кости модели: туловище двигает сустав Body
for _, name in ipairs(NAMES) do
	Ogre.BONES[name] = name ~= "Body" or nil
end

function Ogre.length(name)
	local c = Clips[name] or Show[name]
	return c and c.len
end

-- Канал в кадре f: между ключами по прямой
local function read(keys, f)
	if not keys then
		return 0
	end
	local n = #keys / 2
	if n == 1 or f <= keys[1] then
		return keys[2] / 1000
	elseif f >= keys[2 * n - 1] then
		return keys[2 * n] / 1000
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if keys[2 * mid - 1] <= f then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b = keys[2 * lo - 1], keys[2 * hi - 1]
	return (keys[2 * lo] + (keys[2 * hi] - keys[2 * lo]) * (f - a) / (b - a)) / 1000
end

local LAST = 3 + 3 * #NAMES
local function sample(c, t, only)
	local f = (c.loop and t % c.len or math.clamp(t, 0, c.len)) * FPS
	local out = {}
	for i, name in ipairs(NAMES) do
		if not only or only[name] then
			local at = 3 * i
			local turn = CFrame.Angles(read(c[at + 1], f), read(c[at + 2], f), read(c[at + 3], f))
			out[name] = name == "Body" and CFrame.new(read(c[1], f), read(c[2], f), read(c[3], f)) * turn or turn
		end
	end
	if not only then
		out.Cane = CFrame.new(read(c[LAST + 1], f), read(c[LAST + 2], f), read(c[LAST + 3], f))
			* CFrame.Angles(read(c[LAST + 4], f), read(c[LAST + 5], f), read(c[LAST + 6], f))
	end
	return out
end

function Ogre.clip(name, t, only)
	return sample(Clips[name], t, only)
end

-- Выход на Арену. Доли те же, что в TrialBosses.score(6): до 12-й едет на троне, 13 и 15 стучит тростью, 16–18 прыжок
-- (он весь внутри движения: рамка до 20-й доли — стоящий трон), 20–36 танец, 38 трость в камеру, 44 бой.
-- Сидит отдельная модель, на 16-й доле, где меняется кадр, вместо неё встаёт обычная
local BEAT, TAP, STAND, DANCE = 0.375, 12, 16, 20
function Ogre.show(b)
	if b < STAND then
		local pose = b < TAP and sample(Show.Sit, b * BEAT) or sample(Show.Tap, (b - TAP) * BEAT)
		pose.Seat = true
		return pose, "Sit", "Creep_OgreSit"
	elseif b < DANCE then
		-- в начале клипа он ещё сидит по-старому: сразу берём миг, когда ноги уже на подушке, и догоняем к 17-й доле
		return sample(Show.Stand, math.max(0.4 + 0.6 * (b - STAND), b - STAND) * BEAT), "Stand", "Creep_Ogre"
	end
	return sample(Show.Dance, (b - DANCE) * BEAT), "Dance", "Creep_Ogre"
end

function Ogre.mix(a, b, k)
	for name, to in pairs(b) do
		a[name] = a[name] and a[name]:Lerp(to, k) or to
	end
	return a
end

-- Хихиканье и вздрагивание поверх любого движения
function Ogre.add(pose, extra, k)
	for name, turn in pairs(extra) do
		pose[name] *= CFrame.identity:Lerp(turn, k)
	end
end

-- Место кости в осях туловища (Body), с её поворотом
function Ogre.place(pose, name)
	if name == "Body" then
		return CFrame.identity
	end
	local up = UP[name]
	local at = pose.Seat and SEAT or AT
	return Ogre.place(pose, up) * CFrame.new(at[name] - at[up]) * pose[name]
end

-- в модели трость стоит черепом вверх, в кулаке лежит черепом к большому пальцу, мордой туда же, куда костяшки
local SKULL_UP = CFrame.Angles(0, 0, math.asin(0.3)) * CFrame.Angles(-math.pi / 2, 0, 0)
function Ogre.cane(pose)
	if pose.Seat then -- кулак сидящего поднят: трость уже стоит черепом вверх
		return Ogre.place(pose, "HandR") * CFrame.new(pose.Cane.Position - SEAT.HandR) * pose.Cane.Rotation
	end
	return Ogre.place(pose, "HandR") * CFrame.new(pose.Cane.Position - AT.HandR) * pose.Cane.Rotation * SKULL_UP
end

-- Кости подробной модели: { [имя] = { кость, поворот в покое, обратный } } из Ogre.bones
function Ogre.bones(hd, body)
	local list = {}
	for _, d in ipairs(hd:GetDescendants()) do
		if d:IsA("Bone") and Ogre.BONES[d.Name] then
			d.Transform = CFrame.identity
			local r = body.CFrame:ToObjectSpace(d.WorldCFrame).Rotation
			list[d.Name] = { d, r, r:Inverse() }
		end
	end
	return next(list) and list or nil
end

function Ogre.bend(bones, pose)
	for name, b in pairs(bones) do
		b[1].Transform = b[3] * pose[name] * b[2]
	end
end

return Ogre
