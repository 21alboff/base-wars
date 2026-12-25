-- Кадры сценок на карточках прокачки для tests/preview/cardstage.mjs: перед этим текстом скрипт кладёт заглушку Roblox,
-- настоящие модули (Animator, Skeleton, Scenes, Stage, Config) и LEVELS, FPS, RACES. Печатает JSON по строке на кадр.
local function num(x)
	return string.format("%.4f", x)
end
local function matrix(cf)
	local out = {}
	for i, v in ipairs({ cf:GetComponents() }) do
		out[i] = num(v)
	end
	return "[" .. table.concat(out, ",") .. "]"
end
local FACING = { us = CFrame.Angles(0, -math.pi / 2, 0), foe = CFrame.Angles(0, math.pi / 2, 0) }

for _, level in ipairs(LEVELS) do
	for card, option in ipairs(Config.Army.levels[level].options) do
		local cast = Scenes.cast(option, false, level, Config.Army.looks)
		for f = 0, math.floor(Scenes.LENGTH * FPS) - 1 do
			local time = f / FPS
			local frame = Scenes.at(cast, time)
			local actors, fx = {}, {}
			for i, s in ipairs(frame.actors) do
				local kind = RACES[s.side == "us" and 1 or 2] .. "_" .. s.cls
				local look = s.cls ~= "Tower" and cast.look[s.side] or 1
				local name = kind .. (look > 1 and "_" .. look or "")
				kind = Skeleton.Styles[name] and name or kind -- у гиганта со своим телом свои движения
				local at = CFrame.new(s.x, 0, s.z)
				local bones, body = {}, CFrame.new()
				if s.cls == "Tower" then
					at *= CFrame.Angles(0, 0, -s.tilt) * FACING[s.side]
				else
					at *= FACING[s.side]
					local bash = table.find(Skeleton.style(kind).attacks, "bash")
					local a = Stage.args(s, kind, (i - 1) * 1.3, bash and bash - 1, time, {})
					body = Animator.pose(a, {}).Body
					a.atkTime, a.wounded = Animator.AttackTime[a.cls], 0
					for name, r in pairs(Skeleton.pose(a, {})) do
						table.insert(bones, string.format('"%s":[%s,%s,%s]', name, num(r[1]), num(r[2]), num(r[3])))
					end
				end
				local def = Config.Classes[s.cls]
				table.insert(actors, string.format('{"kind":"%s","h":%s,"at":%s,"body":%s,"bones":{%s},"fade":%s}', name,
					num(def and (HEIGHTS[name] or def.size[2] * 1.12) or 10), matrix(at), matrix(body), table.concat(bones, ","), num(Stage.ghost(kind, s.die))))
			end
			for _, e in ipairs(frame.fx) do
				local look = ""
				if e.kind == "arrow" then
					local shot = Stage.SHOTS[RACES[e.side == "us" and 1 or 2] .. "_Archer"]
					look = string.format("[%s],[%s],%s", table.concat(shot[1], ","), table.concat(shot[2], ","), tostring(shot[3]))
				end
				table.insert(fx, string.format('{"kind":"%s","p":[%s,%s,%s],"tilt":%s,"size":%s,"alpha":%s,"tone":"%s","shot":[%s]}', e.kind,
					num(e.x), num(e.y), num(e.z), num(e.tilt or 0), num(e.size or 1), num(e.alpha or 1), e.tone or "", look))
			end
			local eye, look, fov = Scenes.camera(cast, time)
			print(string.format('{"level":%d,"card":%d,"f":%d,"show":%s,"eye":[%s,%s,%s],"look":[%s,%s,%s],"fov":%s,"actors":[%s],"fx":[%s]}',
				level, card, f, num(frame.show), num(eye[1]), num(eye[2]), num(eye[3]), num(look[1]), num(look[2]), num(look[3]), num(fov),
				table.concat(actors, ","), table.concat(fx, ",")))
		end
	end
end
