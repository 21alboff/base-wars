-- Заставка матча без Studio: luau tests/matchintro.luau
local R = require("../src/shared/MatchIntroRules")
local Config = require("../src/shared/Config")
local Geo = require("../src/shared/MapGeo").new(Config)
local Schema = require("../src/shared/ProfileSchema")

local Races = require("../src/shared/Races")

local function raceKnown(id)
	return Races.List[id] ~= nil
end

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- 1. Длина: полная (история двух королей, один раз) до 75 секунд, короткая до 8 (её видят перед каждым матчем)
local full, short = R.length("full"), R.length("short")
check(full > 60 and full <= 75, "полная заставка " .. full)
check(short > 4 and short <= 8, "короткая заставка " .. short)
check(R.deadline("full") <= full + 6 and R.deadline("short") <= short + 6, "матч не ждёт заставку дольше её длины и 6 с")
check(#R.scenes("short") == 3 and R.scenes("short")[3].id == "go", "короткая: замки и «В бой!»")

check(R.LAG < R.MARGIN, "на медленном телефоне показ успевает закончиться до срока")

-- Камера не ныряет под землю: рельеф в игре лежит клетками по 4 стада и бывает выше расчёта
for _, kind in ipairs({ "full", "short" }) do
	for side = 1, 2 do
		for _, scene in ipairs(R.scenes(kind)) do
			local low = math.huge
			for i = 0, 20 do
				local eye = R.camera(scene, scene.time * i / 20, side, Geo.heightAt)
				for dx = -4, 4, 4 do
					for dz = -4, 4, 4 do
						low = math.min(low, eye[2] - Geo.heightAt(eye[1] + dx, eye[3] + dz))
					end
				end
			end
			check(low >= 1.99, string.format("камера над землёй: %s, сторона %d, %.2f", scene.id, side, low))
		end
	end
end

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
for _, s in ipairs(R.scenes("full")) do
	check(seen[s.id], "сцена показана: " .. s.id)
end
local captions = 0
for _, s in ipairs(R.Scenes) do
	if s.text then
		captions += s.short and 0 or 1
		check(#s.text > 0 and utf8.len(s.text) <= 60, "короткие слова: " .. s.id)
		check(s.time >= utf8.len(s.text) / 14, "успеть прочитать: " .. s.id)
	end
	check(s.text ~= nil or not s.short, "в короткой у каждой сцены есть слова: " .. s.id)
end
check(captions == 5, "в истории пять подписей о правилах, а не " .. captions)
check(R.at("full", full + 0.01) == nil and R.at("short", short + 0.01) == nil, "после конца сцен нет")

-- 4. Камера: над землёй в любой миг, у красной стороны отражена, у общей сцены одна
for _, s in ipairs(R.Scenes) do
	for side = 1, 2 do
		for i = 0, 20 do
			local eye, at, fov, roll = R.camera(s, s.time * i / 20, side, Geo.heightAt)
			check(eye[2] > Geo.heightAt(eye[1], eye[3]) + 1, string.format("камера над землёй: %s, сторона %d, %.1f", s.id, side, eye[2] - Geo.heightAt(eye[1], eye[3])))
			check(fov >= 28 and fov <= 80, "угол обзора: " .. s.id)
			check(math.abs(roll) <= 25, "наклон камеры: " .. s.id)
			local far = math.sqrt((eye[1] - at[1]) ^ 2 + (eye[2] - at[2]) ^ 2 + (eye[3] - at[3]) ^ 2)
			check(far > 2.5, "есть куда смотреть: " .. s.id)
		end
	end
	local a = R.camera(s, 1, 1, function() return 0 end)
	local b = R.camera(s, 1, 2, function() return 0 end)
	check(math.abs(a[1] - b[1] * (s.fixed and 1 or -1)) < 1e-6 and a[3] == b[3], "отражение: " .. s.id)
end

-- 5. Места в сценах совпадают с картой из Config: сдвинули лагерь или Цитадель — поправить и сцену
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
			return
		end
	end
	check(false, "нет сцены " .. id)
end
local citadel = Config.Map.CitadelX
near("map", -citadel, 0, 8) -- совет на крыше Цитадели
near("struggle", -camp("wolves").x, camp("wolves").z, 8)
near("smash", -camp("wolves").x, camp("wolves").z, 8)
near("troll", -camp("troll").x, camp("troll").z, 8)
near("siege", citadel, 0, 16)
near("own", -citadel, 0, 25)
near("foe", citadel, 0, 25)
for _, list in ipairs({ R.Cast, R.StoryCast[1], R.StoryCast[2] }) do
	check(#list > 0, "есть бойцы")
	for _, class in ipairs(list) do
		check(Config.Classes[class] ~= nil, "есть класс " .. tostring(class))
	end
end
check(raceKnown(R.STORY[1]) and raceKnown(R.STORY[2]), "расы истории есть в игре")
-- у каждого действующего лица есть загруженная модель
local HD = require("../src/shared/HDAssets")
for _, r in ipairs(R.Roles) do
	check(r.model == nil or HD[r.model] ~= nil or (HD.Models and HD.Models[r.model] ~= nil), "модель действующего лица: " .. tostring(r.model))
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
