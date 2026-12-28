"""Звуки боя: каждое имя в HeroAudio есть в HeroSounds, у каждого показа SkillShow есть звук, куски не налезают.
Потом HeroAudio играет все показы в подставном Roblox. Запуск: python3 tests/herosounds.py (нужен luau)."""
import os, re, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
read = lambda p: open(os.path.join(ROOT, p), encoding="utf8").read()
audio, data, show = read("src/client/HeroAudio.client.lua"), read("src/shared/HeroSounds.lua"), read("src/client/SkillShow.lua")
bad = []
clips = {m[1]: (m[2], float(m[3]), float(m[4])) for m in re.finditer(r'(\w+) = \{ "(\w+)", ([\d.]+), ([\d.]+)', data)}
for cls in ("mage", "rogue", "necro"):
    row = sorted((a, a + d, n) for n, (c, a, d) in clips.items() if c == cls)
    bad += ["куски налезают: %s и %s" % (p[2], q[2]) for p, q in zip(row, row[1:]) if p[1] > q[0]]
SILENT = {"mage.R.B.drain", "mage.R.B.boom", "rogue.R.A.cut", "rogue.R.A.burst"}  # звучат внутри соседнего звука
for tag in re.findall(r'^cast\["([^"]+)"\]', show, re.M):
    if '["%s"]' % tag not in audio and tag not in SILENT:
        bad.append("показ без звука: " + tag)
script = r'''
local clips = (function() %s end)()
clips.Files.mage.id, clips.Files.rogue.id, clips.Files.necro.id = 1, 2, 3
local now, waiting, played, lost = 0, {}, {}, {}
local V = {} V.__index = V
local function vec(x) return setmetatable({ x = x, Magnitude = math.abs(x) }, V) end
V.__sub = function(a, b) return vec(a.x - b.x) end
V.__add = function(a, b) return vec(a.x + b.x) end
V.__div = function(a, b) return vec(a.x / b) end
local typeof = function(v) return getmetatable(v) == V and "Vector3" or type(v) == "table" and v.isInstance and "Instance" or type(v) end
local os = { clock = function() return now end }
local task = {}
local function run(co, ...) local ok, e = coroutine.resume(co, ...) assert(ok, e) end
function task.wait(t) table.insert(waiting, { now + (t or 0.03), coroutine.running() }) coroutine.yield() end
function task.spawn(f, ...) run(coroutine.create(f), ...) end
function task.delay(t, f, ...) table.insert(waiting, { now + t, coroutine.create(f), ... }) end
local function pass(t)
	local stop = now + t
	while true do
		table.sort(waiting, function(a, b) return a[1] < b[1] end)
		if not waiting[1] or waiting[1][1] > stop then break end
		local q = table.remove(waiting, 1)
		now = math.max(now, q[1])
		run(q[2], table.unpack(q, 3))
	end
	now = stop
end
local NumberRange = { new = function(a, b) assert(b > a and a >= 0) return { a, b } end }
local TweenInfo = { new = function() return {} end }
local Enum = { RollOffMode = { InverseTapered = 1 } }
local Instance = { new = function(kind)
	local o = { isInstance = true, kind = kind }
	function o:Play() o.playing = true assert(o.PlaybackRegion and o.Parent) table.insert(played, o) end
	function o:Destroy() o.Parent = nil end
	return o
end }
local workspace = { Terrain = {} }
local bank = { Enabled = true, assetId = function(f) return f.id end, audible = function() return true end, claim = function() return {} end,
	bind = function(_, s) return s end, release = function(s) s.released = true end }
local show = {}
local me = { isInstance = true, GetAttribute = function() return "mage" end }
local folder = { WaitForChild = function(_, n) return n end }
local mods = { SoundBank = bank, HeroSounds = clips, SkillShow = show, SoundLoader = { add = function(_, ids, f) f(ids[1]) end } }
local require = function(n) return mods[n] end
local script = { Parent = folder, SetAttribute = function() end }
local game = { GetService = function(_, n)
	if n == "Players" then return { LocalPlayer = me } end
	if n == "ReplicatedStorage" then return { WaitForChild = function() return folder end } end
	if n == "Debris" then return { AddItem = function(_, o, t) assert(o and t > 0) end } end
	if n == "TweenService" then return { Create = function(_, s) return { Play = function() s.faded = true end } end } end
	return { FindFirstChild = function() end }
end }
local realBank = (function() %s end)()
local source = function() %s end
source()
local function names(from)
	local out = {}
	for i = from, #played do
		local s = played[i]
		for n, c in pairs(clips.Clips) do
			if math.abs(c[2] + c[3] - s.PlaybackRegion[2]) < 0.002 and clips.Files[c[1]].id == s.SoundId then table.insert(out, n) end
		end
	end
	return table.concat(out, " ")
end
local held = true
for _, tag in { %s } do
	local n = #played + 1
	local alive = function() return held end
	local at = function() return vec(3) end
	local c = { center = vec(1), dur = 1, n = 2, alive = alive, follow = at, from = vec(0), to = vec(2) }
	if tag == "mage.R.B.beam" then c.from, c.to = at, at end
	show.heard(tag, c)
	pass(4)
	print(tag, names(n))
	if #played < n then table.insert(lost, tag) end
end
local beam = nil
for _, s in played do if s.Looped then beam = s end end
assert(beam and not beam.released, "луч держится, пока жив")
held = false
pass(1)
assert(beam.released and beam.faded, "луч затих")
for _, class in { "rogue", "necro" } do for i = 1, 3 do local n = #played show.struck(class, i, { Position = vec(0) }) assert(#played == n + 1) pass(1) end end
local function hero(class) return { isInstance = true, GetAttribute = function() return class end } end
for _, q in { { "rogue", false, false, 1 }, { "necro", false, false, 1 }, { "mage", true, false, 1 }, { "mage", false, true, 0 } } do
	local n = #played
	assert(bank.heroHit({ attacker = hero(q[1]), position = vec(0), power = 2, ranged = q[2], skill = q[3] }) and #played == n + q[4])
	pass(1)
end
assert(not bank.heroHit({ attacker = hero("mage"), position = vec(0), power = 1 }), "на Арене маг бьёт по-старому")
assert(not bank.heroHit({ position = vec(0) }), "без героя звук прежний")
assert(bank.heroCast(vec(0), 3))
-- Несколько героев сразу: слышно каждого, а своего громче, где бы ни стояла цель
local other, mage2 = hero("mage"), hero("mage")
local function count(f) local n = #played f() local k = #played - n pass(1) return k end
assert(count(function() for _, w in { me, other, mage2 } do show.heard("mage.W.A", { who = w, center = vec(5) }) end end) == 3, "три Искажения разом: три звука")
assert(count(function() for _ = 1, 3 do show.heard("mage.W.A", { who = other, center = vec(5) }) end end) == 1, "один герой не двоит звук")
show.heard("mage.W.B", { who = me, from = vec(90) })
local loud = played[#played].Volume
show.heard("mage.W.B", { who = other, from = vec(0) })
assert(loud > played[#played].Volume, "свой далёкий выстрел громче чужого рядом")
pass(1)
-- Два луча: у каждого своя петля, конец одного не глушит другой. Нет места или файла — луч пробует снова
local on = { true, true }
local n = #played
for i, w in { me, other } do show.heard("mage.R.B.beam", { who = w, from = function() return vec(i) end, alive = function() return on[i] end }) end
assert(#played == n + 2, "два луча: две петли")
on[1] = false
pass(1)
assert(played[n + 1].released and not played[n + 2].released, "второй луч звучит дальше")
on[2] = false
pass(1)
local claim, live = bank.claim, true
bank.claim = function() end
n = #played
show.heard("mage.R.B.beam", { who = me, from = function() return vec(0) end, alive = function() return live end })
pass(1)
assert(#played == n)
bank.claim = claim
pass(1)
assert(#played == n + 1, "луч зазвучал, когда нашлось место")
live = false
pass(1)
-- Луч мигнул на 0,2 с (редкие кадры): та же петля, новая не начинается
local first, second = true, false
n = #played
show.heard("mage.R.B.beam", { who = me, from = function() return vec(0) end, alive = function() return first end })
pass(0.5)
first = false
pass(0.2)
second = true
show.heard("mage.R.B.beam", { who = me, from = function() return vec(0) end, alive = function() return second end })
pass(1)
assert(#played == n + 1 and not played[#played].released, "луч мигнул, а звук не прервался")
second = false
pass(1)
assert(played[#played].released, "луч кончился, звук тоже")
-- Свои способности важные, чужие и повторы копий обычные
local asked
bank.claim = function(_, important) asked = important return {} end
for _, q in { { "mage.Q.A", me, true }, { "mage.Q.A", other, false }, { "mage.W.A.clone", me, false }, { "mage.W.C.shot", me, false } } do
	show.heard(q[1], { who = q[2], center = vec(0) })
	assert((asked or false) == q[3], "важность: " .. q[1])
	pass(1)
end
bank.claim = claim
-- Щит: пробит — звон, герой погиб — тишина
for _, dead in { false, true } do
	local up = true
	show.heard("mage.Q.B", { who = me, center = vec(0), dur = 5, alive = function() return up end, gone = function() return dead end })
	n = #played
	up = false
	pass(1)
	assert(#played == n + (dead and 0 or 1), "звук разбитого щита")
end
-- Микшер: Рог, гибель героя и итог матча ("top") проходят, даже когда все места заняты важными звуками
do
	local Bank = realBank
	local stopped = {}
	local function fill(important)
		local slot = Bank.claim(1, important)
		if slot then
			local s = { Parent = true, IsPlaying = true, IsLoaded = true, GetAttribute = function() end }
			function s:Stop()
				s.IsPlaying = false
				table.insert(stopped, s)
			end
			Bank.bind(slot, s)
		end
		return slot ~= nil
	end
	for i = 1, Bank.MaxShort do
		assert(fill(true), "важный звук " .. i .. " не получил места")
	end
	assert(not fill(true) and not fill(false) and #stopped == 0, "звук прошёл сверх предела")
	assert(fill("top") and #stopped == 1 and Bank.busy() == Bank.MaxShort, "главный сигнал не прошёл или предел вырос")
end
assert(#lost == 0, "молчат: " .. table.concat(lost, ", "))
''' % (data, read("src/shared/SoundBank.lua"), audio, ", ".join('"%s"' % t for t in re.findall(r'^cast\["([^"]+)"\]', show, re.M) if t not in SILENT))
used = set(re.findall(r'"((?:Mage|Arumagus|Rogue|Dance|Necro|Giant)\w+)"', audio))
bad += ["нет такого куска: " + n for n in used if n not in clips and n + "1" not in clips]
if not bad:
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8") as f:
        f.write(script)
    r = subprocess.run([os.environ.get("LUAU", "luau"), f.name], capture_output=True, text=True)
    os.remove(f.name)
    print(r.stdout.strip())
    if r.returncode or r.stderr:
        bad.append(r.stderr.strip() or r.stdout[-800:])
if bad:
    sys.exit("ОШИБКА:\n" + "\n".join(bad))
print("звуки боя: %d кусков, все показы звучат" % len(clips))
