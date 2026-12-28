-- ModuleScript "BossClips" -> StarterPlayerScripts.Client
-- Боссы Арены, чьи движения сняты клипами из Blender (tools/hdcloud/boss_clips.py), а не считаются позами, как у тролля.
-- Клипы лежат в BossClipData/<облик>.lua. Существо в бою ведёт BossLife, на выходе из ворот — TrialBoss.
--
--   actor = Clips.actor(look, bones)               bones — TrialBosses.bones(hd, look, туловище, Clips.names(look))
--   actor:play(слой, имя, секунда, плавность)      звать каждый кадр; сменилось имя — прежняя поза перетекает в новую
--   actor:play(слой, nil)                          слой отпускает свои кости
--   actor:step(dt, правка)                         ставит кости; правка(поза) — необязательная
--
-- Слоёв сколько угодно, старший номер важнее: слой 1 — тело, слой 2 — лицо. Клип меняет только те кости, что в нём есть,
-- поэтому эмоция играет поверх любого удара. actor.also[кость] = CFrame — поворот сверх клипа (голова за героем, пила).

local Clips = {}

local FADE = 0.16 -- за столько секунд одна поза перетекает в другую, если не сказано иначе
local folder = script.Parent:WaitForChild("BossClipData")

------------------------------------------------------------------
-- Данные
------------------------------------------------------------------
local loaded = {} -- [облик] = { rest, names, order, clips = { [имя] = { len, loop, bones = { [кость] = { at = {}, cf = {} } } } } }

local function unpackTrack(list, moves, fps)
	local at, cf, step = {}, {}, moves and 7 or 4
	for i = 1, #list, step do
		local x, y, z = list[i + 1] / 1000, list[i + 2] / 1000, list[i + 3] / 1000
		local w = math.sqrt(math.max(0, 1 - x * x - y * y - z * z))
		local px, py, pz = 0, 0, 0
		if moves then
			px, py, pz = list[i + 4] / 1000, list[i + 5] / 1000, list[i + 6] / 1000
		end
		table.insert(at, list[i] / fps)
		table.insert(cf, CFrame.new(px, py, pz, x, y, z, w))
	end
	return { at = at, cf = cf }
end

function Clips.has(look)
	return type(look) == "string" and folder:FindFirstChild(look) ~= nil
end

local function load(look)
	local d = loaded[look]
	if d then
		return d
	end
	local raw = require(folder:WaitForChild(look))
	d = { rest = raw.rest, names = {}, clips = {} }
	for bone in pairs(raw.rest) do
		d.names[bone] = true
	end
	for name, c in pairs(raw.clips) do
		local bones = {}
		for bone, list in pairs(c.keys) do
			bones[bone] = unpackTrack(list, raw.moves[bone], raw.fps)
		end
		local cuts = c.cuts and {} or nil
		for _, f in ipairs(c.cuts or {}) do
			cuts[f] = true
		end
		d.clips[name] = { len = c.len, loop = c.loop, bones = bones, cuts = cuts, fps = raw.fps }
	end
	loaded[look] = d
	return d
end

-- Все кости облика: { [имя] = true }
function Clips.names(look)
	return load(look).names
end

function Clips.rest(look) -- { [кость] = { родитель, точка сустава от пола } }
	return load(look).rest
end

-- Как сдвинуты кости от покоя: { [кость] = место } в осях босса, начало — на полу под ним. Точка p на кости стоит в место * p.
-- Для того, что надето на босса поверх модели (окна и купол ходячего города)
function Clips.places(actor)
	local rest, out = actor.data.rest, {}
	local function place(bone)
		if not out[bone] then
			local r = rest[bone]
			local pivot, also = CFrame.new(r[2], r[3], r[4]), actor.also[bone]
			local turn = actor.now[bone] or CFrame.identity
			out[bone] = (rest[r[1]] and place(r[1]) or CFrame.identity) * pivot * (also and turn * also or turn) * pivot:Inverse()
		end
		return out[bone]
	end
	for bone in pairs(rest) do
		place(bone)
	end
	return out
end

-- Копыта, вставшие между секундами before и t клипа: fn(шаг). steps — BossStyles[облик].steps
function Clips.falls(look, steps, name, before, t, fn)
	local clip = load(look).clips[name]
	local a, b = before, t
	if clip.loop then
		a, b = before % clip.len, t % clip.len
	end
	for _, s in ipairs(steps[name] or {}) do
		local at = s[1] * clip.len
		if a <= b and at > a and at <= b or a > b and (at > a or at <= b) and clip.loop then
			fn(s)
		end
	end
end

function Clips.length(look, name)
	return load(look).clips[name].len
end

-- Поворот кости в клипе на секунде t. nil — этой кости в клипе нет
function Clips.at(look, name, bone, t)
	local clip = load(look).clips[name]
	local track = clip.bones[bone]
	if not track then
		return nil
	end
	t = clip.loop and t % clip.len or math.clamp(t, 0, clip.len)
	if clip.cuts and clip.cuts[t * clip.fps // 1 + 1] then -- между этими кадрами локоть перекинуло: середины у них нет
		t = (t * clip.fps + 0.5) // 1 / clip.fps
	end
	local at, cf = track.at, track.cf
	local lo, hi = 1, #at
	if t >= at[hi] then
		return cf[hi]
	end
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if at[mid] <= t then
			lo = mid
		else
			hi = mid
		end
	end
	return cf[lo]:Lerp(cf[hi], (t - at[lo]) / (at[hi] - at[lo]))
end

------------------------------------------------------------------
-- Проигрыватель
------------------------------------------------------------------
local Actor = {}
Actor.__index = Actor

function Clips.actor(look, bones)
	return setmetatable({ look = look, data = load(look), bones = bones, layers = {}, now = {}, also = {} }, Actor)
end

function Actor:play(layer, name, t, fade)
	local l = self.layers[layer]
	if not l then
		if not name then
			return
		end
		l = { from = {}, k = 1 }
		self.layers[layer] = l
		self.top = math.max(self.top or 0, layer)
	end
	if l.name ~= name then
		local first = l.name == nil and next(self.now) == nil -- только что появился: перетекать не из чего
		l.name = name
		l.from = first and {} or table.clone(self.now)
		l.k, l.fade = first and 1 or 0, fade or FADE
	end
	l.t = t
end

function Actor:step(dt, fix) -- fix(поза) — последняя правка костей перед показом
	local pose = {}
	for i = 1, self.top or 0 do
		local l = self.layers[i]
		if l then
			l.k = l.fade and l.fade > 0 and math.min(1, l.k + dt / l.fade) or 1
			local k = l.k * l.k * (3 - 2 * l.k)
			for bone in pairs(self.data.names) do
				local want = l.name and Clips.at(self.look, l.name, bone, l.t)
				if want then
					pose[bone] = k < 1 and l.from[bone] and l.from[bone]:Lerp(want, k) or want
				elseif k < 1 and i > 1 and l.from[bone] and l.last and l.last[bone] then -- слой отпускает кость
					pose[bone] = l.from[bone]:Lerp(pose[bone] or CFrame.identity, k)
				end
			end
			if k >= 1 then
				l.last = l.name and self.data.clips[l.name].bones or nil
			end
		end
	end
	if fix then
		fix(pose)
	end
	self.now = pose
	for bone, b in pairs(self.bones) do
		local cf = pose[bone] or CFrame.identity
		local also = self.also[bone]
		b[1].Transform = b[3] * (also and cf * also or cf) * b[2]
	end
end

-- Секунда клипа посреди замаха: passed прошло, len длится весь замах, strike — кадр удара. Короткий замах ускоряет клип
-- целиком, длинный растягивает только занос: сам удар последние SNAP секунд идёт в полную силу
local SNAP = 0.4
function Clips.windup(passed, len, strike)
	passed = math.clamp(passed, 0, len)
	if len <= strike or strike <= SNAP then
		return passed / len * strike
	end
	if passed > len - SNAP then
		return strike - (len - passed)
	end
	return passed / (len - SNAP) * (strike - SNAP)
end

return Clips
