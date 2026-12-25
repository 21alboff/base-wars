-- ModuleScript "Grounding" -> ReplicatedStorage.Shared
-- Звери и всадники не проваливаются в землю. Тело поворачивается вокруг точки под серединой бойца, поэтому при
-- отшатывании, прыжке и гибели задние лапы и туша уходили бы под пол, у гигантов на несколько стадов.
-- Модуль считает, где в этой позе окажутся лапы и туша (точки в GroundRigs, их передают в new и back), и говорит, на сколько приподнять тело.
-- Заодно ведёт флаг за спиной бойца. Только счёт, без Instance; двигают модели BattleFX и Puppet.

local Grounding = {}

-- Туша павшего лежит на корпусе. Хвост, всадник, его руки и оружие её не подпирают: они могут чуть уйти в землю,
-- иначе конь зависал на локте всадника, а оборотень на хвосте и шипах хребта.
local SOFT = { Tail = true, Spine = true, Head = true, RightArm = true, RightForeArm = true, RightHand = true, LeftArm = true,
	LeftForeArm = true, LeftHand = true, RiderLegR = true, RiderLegL = true, MountHead = true, Neck = true, Jaw = true,
	TailTip = true, WingRight = true, WingRightTip = true, WingLeft = true, WingLeftTip = true, Head2 = true }
-- На сколько долей роста вминается туша. Оборотень падает на спину: шипы хребта и пояс уходят в землю, у каждого облика свои.
local SPINES = { 0.04, 0.08, 0.17 }

-- Точки модели. У гиганта с собственным телом облик уже в имени (UnitSkeleton.kind).
local function find(Rigs, kind, look)
	kind = tostring(kind)
	return Rigs[kind .. ((look or 1) > 1 and "_" .. look or "")] or (kind:match("_%d$") and Rigs[kind]) or nil
end

-- Запись бойца: Rigs — GroundRigs, kind — «Раса_Класс» или «Раса_Класс_Облик», look — облик, height — рост модели в стадах. nil — такой модели в списке нет.
function Grounding.new(Rigs, kind, look, height)
	local rig = find(Rigs, kind, look)
	if not rig or not height then
		return nil
	end
	local whole = kind == "Midnight_Cavalry_3" -- у исполина Spine — это и есть туша, а не всадник
	local g = { bones = {}, height = height, sink = kind == "Midnight_Cavalry" and SPINES[look or 1] or 0.04 }
	for i, b in ipairs(rig) do
		local at = Vector3.new(b[3][1], b[3][2], b[3][3]) * height
		local parent = g.bones[b[2]]
		local bone = { name = b[1], parent = parent, at = at, offset = CFrame.new(parent and at - parent.at or at), points = {}, reach = 0,
			soft = SOFT[b[1]] and not (whole and b[1] == "Spine") }
		for k, p in ipairs(b[4]) do
			local point = Vector3.new(p[1], p[2], p[3]) * height
			bone.points[k] = point
			bone.reach = math.max(bone.reach, point.Magnitude)
		end
		g.bones[i] = bone
		if b[1] == "Spine" then
			g.spine = bone
		end
	end
	-- кости без опорных точек, от которых ничего не зависит, в каждом кадре не считаем
	local need = {}
	for i = #g.bones, 1, -1 do
		local bone = g.bones[i]
		if #bone.points > 0 or bone == g.spine or need[bone] then
			if bone.parent then
				need[bone.parent] = true
			end
		else
			table.remove(g.bones, i)
		end
	end
	Grounding.bend(g, {})
	return g
end

-- Место крепления флага на спине в долях роста (сервер ставит туда древко)
function Grounding.back(Rigs, kind, look)
	local rig = find(Rigs, kind, look)
	return rig and Vector3.new(rig.back[1], rig.back[2], rig.back[3]) or nil
end

-- Запомнить позу костей (UnitSkeleton.pose)
function Grounding.bend(g, pose)
	for _, b in ipairs(g.bones) do
		local r = pose[b.name]
		local cf = b.parent and b.parent.cf * b.offset or b.offset
		if r then
			cf *= CFrame.Angles(r[1], r[2], r[3])
		end
		b.cf = cf
	end
end

-- На сколько стадов приподнять тело, повёрнутое как frame (в осях бойца от земли под ним), чтобы ничего не ушло
-- под землю. Лапа может вдавиться на сотую долю роста: так шаг не выглядит парящим.
-- Считается каждый кадр, поэтому кость, которая до земли заведомо не достаёт, пропускаем целиком: обычно остаются одни ноги.
-- trunk — считать опорой только корпус и ноги.
function Grounding.lift(g, frame, trunk)
	local up = frame:VectorToObjectSpace(Vector3.yAxis)
	local floor = -frame.Position.Y - (trunk and g.sink or 0.01) * g.height -- тяжёлая туша чуть вминается
	local low = floor
	for _, b in ipairs(g.bones) do
		local y = up:Dot(b.cf.Position)
		if y - b.reach < low and not (trunk and b.soft) then
			local dir = b.cf:VectorToObjectSpace(up)
			for _, p in ipairs(b.points) do
				low = math.min(low, y + dir:Dot(p))
			end
		end
	end
	return floor - low
end

-- Поза тела body (UnitAnimator.pose) с поправкой. knock — отлёт от удара в осях корня (Punch.bend) или nil,
-- half — высота корня над землёй. fall — насколько боец уже упал (0–1, nil — жив): к концу падения опорой остаётся корпус.
local function rise(g, frame, fall)
	local up = Grounding.lift(g, frame)
	if fall and up > 0 then
		up += (Grounding.lift(g, frame, true) - up) * fall
	end
	return up
end

function Grounding.fix(g, body, knock, half, fall)
	if not knock then
		return CFrame.new(0, rise(g, body, fall), 0) * body
	end
	local ground = CFrame.new(0, half, 0) * knock * CFrame.new(0, -half, 0)
	local up = rise(g, ground * body, fall)
	return CFrame.new(ground:VectorToObjectSpace(Vector3.new(0, up, 0))) * body
end

-- Поворот древка флага вслед за спиной: base — исходное место сустава J_Flag относительно тела
function Grounding.flag(g, base)
	if g.flagBase ~= base then
		g.flagBase, g.flagLeft, g.flagRight = base, base:Inverse(), CFrame.new(-g.spine.at) * base
	end
	return g.flagLeft * g.spine.cf * g.flagRight
end

return Grounding
