-- Заставка матча без Studio: luau tests/matchintro.luau
local R = require("../src/shared/MatchIntroRules")
local Config = require("../src/shared/Config")
local Geo = require("../src/shared/MapGeo").new(Config)
local Schema = require("../src/shared/ProfileSchema")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- 1. Длина: полная до 40 секунд, короткая до 8 (её видят перед каждым матчем)
local full, short = R.length("full"), R.length("short")
check(full > 25 and full <= 40, "полная заставка " .. full)
check(short > 4 and short <= 8, "короткая заставка " .. short)
check(R.deadline("full") <= 46, "матч не ждёт заставку дольше 46 с")
check(#R.scenes("short") == 3 and R.scenes("short")[3].id == "go", "короткая: замки и «В бой!»")

-- 2. Кому какая
check(R.kind({ false }) == "full", "новичку полная")
check(R.kind({ false, false }) == "full", "двум новичкам полная")
check(R.kind({ false, true }) == "short" and R.kind({ true }) == "short", "видевший не ждёт")

-- 3. Сцены идут подряд, без дыр, после конца ничего
local seen, last = {}, 0
for i = 0, math.floor(full * 10) - 1 do
	local s, n, t = R.at("full", i / 10)
	check(s ~= nil and t >= 0 and t < s.time and (n == last or n == last + 1), "сцена в " .. i / 10)
	last = n
	seen[s.id] = true
end
for _, s in ipairs(R.Scenes) do
	check(seen[s.id], "сцена показана: " .. s.id)
	check(#s.text > 0 and utf8.len(s.text) <= 60, "короткие слова: " .. s.id)
	check(s.time >= utf8.len(s.text) / 14, "успеть прочитать: " .. s.id)
end
check(R.at("full", full + 0.01) == nil and R.at("short", short + 0.01) == nil, "после конца сцен нет")

-- 4. Камера: над землёй в любой миг, у красной стороны отражена, у общей сцены одна
for _, s in ipairs(R.Scenes) do
	for side = 1, 2 do
		for i = 0, 20 do
			local eye, at, fov = R.camera(s, s.time * i / 20, side, Geo.heightAt)
			check(eye[2] > Geo.heightAt(eye[1], eye[3]) + 1.5, string.format("камера над землёй: %s, сторона %d, %.1f", s.id, side, eye[2] - Geo.heightAt(eye[1], eye[3])))
			check(fov >= 45 and fov <= 70, "угол обзора: " .. s.id)
			check(math.abs(eye[1] - at[1]) + math.abs(eye[3] - at[3]) > 5, "есть куда смотреть: " .. s.id)
		end
	end
	local a = R.camera(s, 1, 1, function() return 0 end)
	local b = R.camera(s, 1, 2, function() return 0 end)
	check(math.abs(a[1] - b[1] * (s.fixed and 1 or -1)) < 1e-6 and a[3] == b[3], "отражение: " .. s.id)
end

-- 5. Места в сценах совпадают с картой из Config: сдвинули лагерь или алтарь — поправить и сцену
local function camp(kind)
	for _, c in ipairs(Config.Creeps.camps) do
		if c.kind == kind then
			return c
		end
	end
	error("нет лагеря " .. kind)
end
local function near(id, x, z, r)
	for _, s in ipairs(R.Scenes) do
		if s.id == id then
			local p = s.at[1]
			check(math.abs(p[1] - x) <= r and math.abs(p[3] - z) <= r, "сцена смотрит куда надо: " .. id)
		end
	end
end
near("camp", -camp("wolves").x, camp("wolves").z, 4)
near("shards", -camp("troll").x, camp("troll").z, 4)
near("own", -Config.Map.CitadelX, 0, 25)
near("foe", Config.Map.CitadelX, 0, 25)
near("treasury", -(Config.Map.CitadelX - Config.Hero.altarForward), Config.Army.treasuryOffset, 8)
for _, class in ipairs(R.Cast) do
	check(Config.Classes[class] ~= nil, "есть класс " .. class)
end

-- 6. Темнота только в начале первой и в конце последней сцены
local first, final = R.Scenes[1], R.Scenes[#R.Scenes]
check(R.dark(first, 0) == 1 and R.dark(first, 1) == 0 and R.dark(final, final.time) == 1 and R.dark(final, 1) == 0, "темнота")

-- 7. Метка в профиле: у нового и у старого игрока заставка ещё не показана
check(Schema.defaults().introSeen == false and Schema.migrate({ version = 1 }).introSeen == false, "метка introSeen")

if failed > 0 then
	error("заставка: ошибок " .. failed)
end
print(string.format("заставка в порядке: полная %.1f с, короткая %.1f с", full, short))
