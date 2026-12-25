-- ModuleScript "Grounding" -> ReplicatedStorage.Shared
-- Звери и всадники не проваливаются в землю. Тело поворачивается вокруг точки под серединой бойца, поэтому при
-- отшатывании, прыжке и гибели задние лапы и туша уходили бы под пол, у гигантов на несколько стадов.
-- Модуль считает, где в этой позе окажутся лапы и туша (точки в GroundRigs, их передают в new и back), и говорит, на сколько приподнять тело.
-- Заодно ведёт флаг за спиной бойца. Только счёт, без Instance; двигают модели BattleFX и Puppet.

local Grounding = {}

-- Запись бойца: Rigs — GroundRigs, kind — «Раса_Класс», look — облик, height — рост модели в стадах. nil — такой модели в списке нет.
function Grounding.new(Rigs, kind, look, height)
	local rig = Rigs[tostring(kind) .. ((look or 1) > 1 and "_" .. look or "")]
	if not rig or not height then
		return nil
	end
	local g = { bones = {}, height = height }
	for i, b in ipairs(rig) do
		local at = Vector3.new(b[3][1], b[3][2], b[3][3]) * height
		local parent = g.bones[b[2]]
		local bone = { name = b[1], parent = parent, at = at, offset = CFrame.new(parent and at - parent.at or at), points = {}, reach = 0 }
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
	Grounding.bend(g, {})
	return g
end

-- Место крепления флага на спине в долях роста (сервер ставит туда древко)
function Grounding.back(Rigs, kind, look)
	local rig = Rigs[tostring(kind) .. ((look or 1) > 1 and "_" .. look or "")]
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
function Grounding.lift(g, frame)
	local up = frame:VectorToObjectSpace(Vector3.yAxis)
	local floor = -frame.Position.Y - 0.01 * g.height
	local low = floor
	for _, b in ipairs(g.bones) do
		local y = up:Dot(b.cf.Position)
		if y - b.reach < low then
			local dir = b.cf:VectorToObjectSpace(up)
			for _, p in ipairs(b.points) do
				low = math.min(low, y + dir:Dot(p))
			end
		end
	end
	return floor - low
end

-- Поза тела body (UnitAnimator.pose) с поправкой. knock — отлёт от удара в осях корня (Punch.bend) или nil,
-- half — высота корня над землёй.
function Grounding.fix(g, body, knock, half)
	if not knock then
		return CFrame.new(0, Grounding.lift(g, body), 0) * body
	end
	local ground = CFrame.new(0, half, 0) * knock * CFrame.new(0, -half, 0)
	local up = Grounding.lift(g, ground * body)
	return CFrame.new(ground:VectorToObjectSpace(Vector3.new(0, up, 0))) * body
end

-- Поворот древка флага вслед за спиной: base — исходное место сустава J_Flag относительно тела
function Grounding.flag(g, base)
	local spine = g.spine
	return base:Inverse() * spine.cf * CFrame.new(-spine.at) * base
end

return Grounding
