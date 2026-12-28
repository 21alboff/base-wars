-- Живые показы способностей в окне прокачки без Studio: luau tests/skilldemos.luau
local Config = require("../src/shared/Config")
local Demos = require("../tools/skillfilm/SkillDemos").use(require("../src/shared/SkillPoses"))

local failed, scenes = 0, 0
local seenError = {}
local function check(ok, text)
	if not ok and not seenError[text] then
		seenError[text] = true
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- у каждой способности каждого класса есть свой показ, и у ударов оружием тоже
local want = {}
for _, class in ipairs(Config.HeroClasses.order) do
	want["strike." .. class] = true
	for _, slot in ipairs({ "Q", "W", "E", "R" }) do
		for v in pairs(Config.HeroClasses[class][slot] or {}) do
			want[class .. "." .. slot .. "." .. v] = true
			local info = Config.SkillInfo[class][slot][v]
			check(type(info) == "string" and utf8.len(info) >= 50 and utf8.len(info) <= 140, class .. "." .. slot .. "." .. v .. ": описание для окна прокачки")
		end
	end
end
want["mage.W.C.orb"], want["rogue.W.A.five"] = true, true -- усиления «Четвёртый шар» и «Крепкий яд»
for id in pairs(want) do
	check(Demos.scenes[id] ~= nil, id .. ": нет показа")
end

-- и снятый ролик: листов ровно столько, сколько нужно кадрам, и не больше, чем умеет SkillFilm.lua
local Films = require("../src/shared/SkillFilms")
for id in pairs(want) do
	local film = Films.films[id]
	check(film ~= nil, id .. ": нет ролика")
	if film then
		check(#film.ids == math.ceil(film.n / (Films.cols * Films.rows)) and #film.ids <= 4, id .. ": число листов")
		check(film.n >= 2 * Films.fps, id .. ": ролик короче двух секунд")
	end
end

local function finite(v, text)
	for k, x in pairs(v) do
		if type(x) == "number" then
			check(x == x and math.abs(x) < 400, text .. "." .. tostring(k) .. " = " .. tostring(x))
		elseif type(x) == "table" then
			finite(x, text)
		end
	end
end

for id in pairs(Demos.scenes) do
	check(want[id], id .. ": показ есть, а способности нет")
	scenes += 1
	local length = Demos.length(id)
	check(length >= 2.5 and length <= (string.find(id, ".R.", 1, true) and 11 or 5), id .. ": длина " .. length)
	local fx, moved, foes, first = 0, 0, nil, nil
	for f = 0, math.floor(length * 60) - 1 do
		local s = Demos.at(id, f / 60)
		local count = {}
		finite(s.hero, id .. " герой")
		finite(s.foes, id .. " волк")
		finite(s.bones, id .. " скелет")
		foes = foes or #s.foes
		check(#s.foes == foes and foes <= (string.find(id, ".R.", 1, true) and 5 or 3), id .. ": волки пропадают")
		check(s.show >= 0 and s.show <= 1, id .. ": видимость")
		for _, e in ipairs(s.fx) do
			count[e.kind] = (count[e.kind] or 0) + 1
			finite(e, id .. " " .. e.kind)
			check(e.a > 0 and e.a <= 1.0001, id .. " " .. e.kind .. ": видимость " .. e.a)
			check(e.kind ~= "text" or utf8.len(e.text) <= 18, id .. ": длинная подпись " .. tostring(e.text))
			fx += 1
		end
		for kind, n in pairs(count) do
			check(Demos.LIMIT[kind] and n <= Demos.LIMIT[kind], string.format("%s: %s %d штук", id, kind, n))
		end
		first = first or s.hero.x
		moved += (next(s.hero.pose) ~= nil or s.hero.x ~= first) and 1 or 0
	end
	check(fx > 0 or id == "necro.R.A", id .. ": без эффектов") -- исполин виден сам, модель ставит съёмка
	-- герой что-то делает, а не стоит столбом
	check(moved > 15, id .. ": герой не двигается")
	local a, b = Demos.at(id, 0.5), Demos.at(id, 0.5 + length)
	check(math.abs(a.hero.x - b.hero.x) < 1e-6 and #a.fx == #b.fx, id .. ": круг не повторяется")
end
print("показов: " .. scenes .. ", ошибок: " .. failed)
assert(failed == 0, "показы способностей")
