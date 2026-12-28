-- ModuleScript "BossPuppet" -> StarterPlayerScripts.Client
-- Босс с клипами (BossClips) на выходе из ворот: какой клип показать в каждый миг показа. Копию модели ставит TrialBoss.
--   a, speed — доля выхода и скорость на нём, стадов в секунду; role, t — сценка (BossActs: role.clips) и её секунда;
--   beat, unit — доля темы босса от выхода и сколько секунд она длится; style.show(состояние, info) → клип, секунда, плавность — показ целиком по долям;
--   shout — сколько секунд прошло с удара рёва (до него — меньше нуля); left — сколько осталось до конца показа.

local Clips = require(script.Parent:WaitForChild("BossClips"))

local Puppet = {}
local RUN = 11 -- быстрее этого босс из ворот бежит, медленнее — идёт

-- Клип сценки на секунде t: имя, секунда клипа, плавность. clips = { { с какой секунды сценки, клип, с какой секунды клипа, скорость, плавность } }
function Puppet.scene(clips, t)
	local now = clips[1]
	for _, c in ipairs(clips) do
		now = t >= c[1] and c or now
	end
	return now[2], (now[3] or 0) + (t - now[1]) * (now[4] or 1), now[5] or 0.2
end

function Puppet.choose(st, style, info)
	if st.play then -- труппа: клипы ведёт CircusShow
		return table.unpack(st.play)
	end
	if style.show then
		local name, t, fade = style.show(st, info)
		if name then
			return name, t, fade
		end
	end
	if style.roll and (info.a < 1 or st.shown == style.roll and not info.role) then -- катится: поворот — по пройденному пути, у места он снова стоит ровно
		return style.roll, (-st.away / style.rollPace) % 1 * Clips.length(st.actor.look, style.roll), 0.05
	elseif info.a < 1 and info.speed > 0.5 then
		local dash = info.speed > RUN
		st.walk = (st.walk or 0) + info.dt * math.clamp(info.speed / (dash and style.runPace or style.pace), 0.4, 1.8)
		return dash and style.dash or style.walk, st.walk, 0.22
	elseif info.role and info.role.clips then
		return Puppet.scene(info.role.clips, info.t)
	elseif info.shout > -style.shout and info.left > 0.4 then
		return style.roar, info.shout + style.shout, 0.2
	end
	return style.idle, info.now, 0.35 -- к концу показа босс уже в боевой стойке: с неё начинает BossLife
end

-- Ставит кости; st.ground — где босс стоит (рамка на песке), st.away — сколько стадов ему до места. onStep(вбок, вперёд, сила) — копыто встало
function Puppet.step(st, style, info, onStep)
	st.beat = info.beat
	local name, t, fade = Puppet.choose(st, style, info)
	if st.shown == name and st.shownAt <= t then
		Clips.falls(st.actor.look, style.steps, name, st.shownAt, t, function(s)
			onStep(s[2], s[3], s[4])
		end)
	end
	st.shown, st.shownAt, st.a = name, t, info.a
	st.actor:play(1, name, t, fade)
	if info.role and info.role.faces and info.a >= 1 and name ~= style.roar then -- лицо сценки: role.faces, как role.clips
		st.actor:play(2, Puppet.scene(info.role.faces, info.t))
	elseif style.face then
		st.actor:play(2, style.face(st, info.now, name, t))
	end
	if style.also then
		style.also(st, info.now, info.dt)
	end
	for bone in pairs(st.swayed or {}) do
		st.actor.also[bone] = nil
	end
	st.swayed = info.role and info.role.also and info.role.also(info.t) or nil
	for bone, cf in pairs(st.swayed or {}) do
		st.actor.also[bone] = cf
	end
	st.actor:step(info.dt)
	if style.after then
		style.after(st, info.now, info.dt)
	end
end

return Puppet
