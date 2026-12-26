-- ModuleScript "MatchIntroRules" -> ReplicatedStorage.Shared
-- Заставка в начале матча: сцены, время, камера и слова. Чистые правила без Instance (проверка: luau tests/matchintro.luau).
-- Сервер (Server.MatchIntro) решает, кто смотрит и сколько ждать, рисует клиент (MatchIntro.client.lua).
--
-- Полная заставка (74 с) показывается один раз (профиль, introSeen): история короля Королевства и короля Детей
-- Полуночи, а по ходу её — как победить. Она идёт до постройки матча на своей карте: слева замок Королевства,
-- справа замок Детей Полуночи, поэтому сцены общие для обеих сторон (fixed). Дальше перед матчем идёт короткая:
-- чья Цитадель чья и «В бой!». Обе можно пропустить.
--
-- Координаты короткой записаны для синей стороны (её замок слева, X меньше нуля), красной они отражаются по X.

local Rules = {}

Rules.STORY = { "Kingdom", "Midnight" } -- чьи замки стоят на карте во время полной заставки
Rules.DECK = 46.1 -- пол крыши Цитадели: здесь стоит стол с картой
local D = Rules.DECK
local TX = -249.5 -- середина стола
Rules.TABLE = { TX, D - 0.55, 0 }

-- eye, at — откуда и куда смотрит камера: в начале и в конце сцены.
-- rel = true: высота считается от земли под точкой; base = { x, z }: от земли под этой точкой, общей для всей сцены.
-- fov — угол обзора, roll — наклон камеры в градусах (в начале и в конце), ease = "in" — камера разгоняется,
-- "line" — идёт ровно. short — сцена короткой заставки, остальные — полной. music — трек SoundBank.Music с этой сцены.
-- look — свет сцены (MatchIntro.client.lua). text — подпись; hold — секунда, с которой она видна.
Rules.Scenes = {
	-- 1. карта на столе: одного флага не хватает
	{ id = "map", time = 4, fadeIn = true, music = "IntroTense", look = "table", fov = { 44, 38 },
		eye = { { TX - 4.4, D + 6.6, 3.4 }, { TX - 3.2, D + 5.4, 2.2 } }, at = { { TX + 0.1, D + 2.2, -0.2 }, { TX + 0.1, D + 2.2, 0 } } },
	-- 2. рука короля ставит последний флаг
	{ id = "flag", time = 3, look = "table", fov = { 46, 42 },
		eye = { { TX + 3.2, D + 4.5, 3.8 }, { TX + 2.8, D + 4.3, 3.4 } }, at = { { TX - 0.3, D + 3.4, 0 }, { TX - 0.2, D + 3.1, 0 } } },
	-- 3. король над картой, подходит советник
	{ id = "plan", time = 4, look = "table", fov = { 46, 42 },
		eye = { { TX + 5.4, D + 6.6, 7 }, { TX + 4.4, D + 6, 6.2 } }, at = { { TX - 1.6, D + 4, -1.4 }, { TX - 1.8, D + 4, -1 } } },
	-- 4. из-за спины короля: рука показывает на вражеский замок и закрывает кадр
	{ id = "point", time = 5, look = "table", fov = { 52, 48 },
		eye = { { TX - 9.4, D + 7.4, 1.9 }, { TX - 7, D + 5.6, 1.5 } }, at = { { TX + 30, D - 3, -1.5 }, { TX + 30, D - 1, -1.5 } } },
	-- 5. пролёт через всю карту
	{ id = "flight", time = 3, music = "IntroDark", look = "dusk", ease = "in", fov = { 60, 78 }, roll = { 0, 9 },
		eye = { { -222, 58, 6 }, { 160, 33, 11 } }, at = { { -60, 20, 0 }, { 258, 33, 0 } } },
	-- 6. король Детей Полуночи обходит строй
	{ id = "lord", time = 6, look = "dusk", base = { 219, -2 }, fov = { 50, 46 },
		eye = { { 214.6, 2.8, -8 }, { 210.6, 3.2, -13 } }, at = { { 221.5, 4.6, 6 }, { 221, 4.7, -3.4 } } },
	-- 7. король вырывается из ворот
	{ id = "charge", time = 4, music = "IntroHero", look = "day", ease = "line", base = { -168, 0 }, fov = { 60, 56 }, roll = { -2, -5 },
		eye = { { -172.5, 2, 3.6 }, { -144.5, 2.2, 4 } }, at = { { -184, 5, -0.6 }, { -156, 5, -0.8 } } },
	-- 8. первый лагерь: король еле держится
	{ id = "struggle", time = 5, look = "day", base = { -150, -66 }, fov = { 48, 44 },
		eye = { { -145.5, 3.2, -54.6 }, { -148.5, 2.8, -54.4 } }, at = { { -150.6, 3.2, -66 }, { -152, 3.2, -65.4 } },
		text = "Бейте лагеря: они дают опыт и золото" },
	-- 9. новый уровень, щит и меч получше
	{ id = "levelup", time = 4, look = "gold", base = { -150, -66 }, fov = { 46, 40 },
		eye = { { -159, 2, -56.4 }, { -157.6, 2.6, -57.6 } }, at = { { -150, 4, -66 }, { -150, 3.9, -66 } },
		text = "Растите в уровне и покупайте снаряжение" },
	-- 10. тот же лагерь разлетается с одного удара
	{ id = "smash", time = 4, look = "day", base = { -150, -66 }, fov = { 52, 50 }, roll = { 0, 5 },
		eye = { { -147.6, 2.8, -54.4 }, { -146, 2.4, -54.8 } }, at = { { -151.4, 3.6, -66 }, { -148.4, 3.9, -66.5 } } },
	-- 11. добыча едет в казну
	{ id = "treasury", time = 5, look = "day", base = { -222, 14 }, fov = { 48, 45 },
		eye = { { -214, 4.4, 28 }, { -217, 4.2, 27 } }, at = { { -216, 3, 14 }, { -219.4, 2.8, 14 } },
		text = "Золото в казне усиливает армию" },
	-- 12. король выбирает, кто пополнит строй
	{ id = "recruit", time = 6, look = "day", base = { -222, 14 }, fov = { 46, 44 },
		eye = { { -213.4, 4.4, -13.4 }, { -211.6, 4.2, -12.4 } }, at = { { -213.2, 3.1, 0 }, { -211, 3.1, 0 } },
		text = "Выбирайте, как усилить армию" },
	-- 13. соперничество: король рубит огра, антагонист застрял
	{ id = "ogre", time = 3, look = "day", base = { -55, -62 }, fov = { 60, 56 }, roll = { 0, 3 },
		eye = { { -50, 4.4, -49.8 }, { -50.6, 4, -50.6 } }, at = { { -56.4, 4.9, -61 }, { -56.2, 5.1, -61 } } },
	{ id = "rival", time = 3, look = "dusk", base = { 55, 65 }, fov = { 47, 43 }, roll = { 0, -3 },
		eye = { { 63.6, 3.6, 73.6 }, { 62.6, 3.4, 72.2 } }, at = { { 55.6, 3.8, 63.4 }, { 56.4, 4, 63 } } },
	-- 14. решающий лагерь: голем
	{ id = "golem", time = 4, look = "day", base = { -120, -35 }, fov = { 66, 58 }, roll = { -3, -6 },
		eye = { { -112.6, 3.6, -21.4 }, { -114, 3.3, -22.6 } }, at = { { -122.4, 6.8, -34 }, { -121, 7, -34.4 } } },
	-- 15. армия короля у вражеской Цитадели
	{ id = "siege", time = 5, look = "fire", base = { 225, 0 }, fov = { 62, 58 },
		eye = { { 192, 5, 14 }, { 197, 4.6, 12 } }, at = { { 238, 17, -1 }, { 238, 18, -1 } },
		text = "Снесите Цитадель, и вы победили" },
	-- 16. Цитадель падает, из дыма поднимается меч
	{ id = "fall", time = 6, fadeOut = true, look = "fire", base = { 208, 0 }, fov = { 58, 40 },
		eye = { { 191.6, 3.4, 4 }, { 193.4, 3.6, 2.6 } }, at = { { 232, 21, 0 }, { 208, 7.4, 0 } } },

	-- короткая
	{ id = "own", time = 2.6, short = true, race = "own", fov = { 52, 52 },
		eye = { { -150, 40, 46 }, { -158, 34, 34 } }, at = { { -240, 28, -6 }, { -246, 30, -4 } },
		text = "Ваша Цитадель" },
	{ id = "foe", time = 2.6, short = true, race = "foe", fov = { 52, 52 },
		eye = { { 150, 40, -46 }, { 158, 34, -34 } }, at = { { 240, 28, 6 }, { 246, 30, 4 } },
		text = "Цитадель врага" },
	{ id = "go", time = 2.4, short = true, rel = true, fadeOut = true, fov = { 64, 64 },
		eye = { { -228, 10, 8 }, { -230, 7.5, 3 } }, at = { { -205, 7, -4 }, { -205, 6, -1 } },
		text = "В бой!", big = true },
}
for _, s in ipairs(Rules.Scenes) do
	s.fixed = not s.short
end

-- Бойцы короткой заставки: столько каждой стороны строит сервер, клиент расставляет их по сценам сам
Rules.Cast = { "Spear", "Spear", "Spear", "Spear", "Archer", "Archer", "Cavalry", "Siege" }
-- Войска полной: король берёт в поход своих, антагонист обходит свой строй
Rules.StoryCast = {
	{ "Spear", "Spear", "Spear", "Spear", "Archer", "Archer", "Archer", "Cavalry", "Cavalry", "Siege" },
	{ "Spear", "Archer", "Cavalry", "Spear", "Archer", "Cavalry", "Spear", "Archer", "Cavalry", "Spear", "Archer", "Cavalry" },
}
-- Действующие лица и вещи полной: имя роли, модель в HDModels, рост в студах; unit — боец вместо модели,
-- если она не загрузилась; across — вместо роста длина самой большой стороны;
-- fwd — на сколько таз впереди середины габарита (доля роста: плащ и копьё сдвигают середину); grip — где у вещи рукоять (доля высоты), "mid" — середина.
Rules.Roles = {
	{ role = "King", model = "Intro_King", height = 5.9, fwd = 0.036, unit = { 1, "Spear" } },
	{ role = "Lord", model = "Intro_Lord", height = 6.9, fwd = 0.034, unit = { 2, "Spear" } },
	{ role = "Advisor", model = "Intro_Advisor", height = 5.6, unit = { 1, "Archer" } },
	{ role = "Recruit", model = "Intro_Recruit", height = 5.6, fwd = -0.039, unit = { 1, "Spear" } },
	{ role = "Rejected", model = "Kingdom_Archer", height = 5.6, unit = { 1, "Archer" } },
	{ role = "Sword", model = "Intro_Sword", height = 4.6, grip = 0.13 },
	{ role = "DarkSword", model = "Intro_DarkSword", height = 5.2, grip = 0.12 },
	{ role = "Shield", model = "Intro_Shield", height = 2.9, grip = "mid" },
	{ role = "Map", model = "Intro_Map", across = 6.4 },
	{ role = "Chest", model = "Prop_Chest", height = 1.9 },
	{ role = "Hoard", model = "Treasury_Coins", height = 4.5 },
	{ role = "Leader", model = "Creep_WolfLeader", height = 5.2 },
	{ role = "Wolf1", model = "Creep_Wolf", height = 4 },
	{ role = "Wolf2", model = "Creep_Wolf", height = 4 },
	{ role = "Boar1", model = "Creep_Boar", height = 4.4 },
	{ role = "Boar2", model = "Creep_Boar", height = 4.4 },
	{ role = "Golem", model = "Creep_ForestGolem", height = 10.5 },
	{ role = "Ogre", model = "Creep_Ogre", height = 9.73 }, -- Стив, огр-щёголь
	{ role = "OgreCane", model = "Creep_OgreCane", height = 6.2 }, -- его трость, в том же масштабе
}

Rules.LOAD_WAIT = 3 -- столько клиент ждёт актёров на чёрном экране, потом играет с теми, кто есть
Rules.LAG = 1 -- настолько показ может отстать от часов на медленном телефоне (меньше MARGIN)
Rules.MARGIN = 2 -- и ещё столько сервер даёт сверх того на задержку сети
Rules.FADE = 0.45 -- темнота в начале первой сцены и в конце последней

-- Стороне 1 координаты достаются как есть, стороне 2 — отражёнными
function Rules.mirror(scene, side)
	return (side == 2 and not scene.fixed) and -1 or 1
end

function Rules.scenes(kind)
	local list = {}
	for _, s in ipairs(Rules.Scenes) do
		if (s.short == true) == (kind == "short") then
			table.insert(list, s)
		end
	end
	return list
end

function Rules.role(name)
	for _, r in ipairs(Rules.Roles) do
		if r.role == name then
			return r
		end
	end
	return nil
end

function Rules.length(kind)
	local sum = 0
	for _, s in ipairs(Rules.scenes(kind)) do
		sum += s.time
	end
	return sum
end

-- Сколько сервер самое большее ждёт заставку: дольше матч не задерживает никто
function Rules.deadline(kind)
	return Rules.length(kind) + Rules.LOAD_WAIT + Rules.MARGIN
end

-- Полная — только если её не видел никто из людей матча: иначе видевший ждал бы новичка больше минуты.
-- Новичок увидит полную в следующем матче, метка ему не ставится.
function Rules.kind(seen)
	for _, was in ipairs(seen) do
		if was then
			return "short"
		end
	end
	return "full"
end

-- Сцена в секунду t: сама сцена, её номер и сколько секунд она уже идёт. После конца — nil.
function Rules.at(kind, t)
	for i, s in ipairs(Rules.scenes(kind)) do
		if t < s.time then
			return s, i, t
		end
		t -= s.time
	end
	return nil
end

local function smooth(k)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
Rules.smooth = smooth

-- Камера в секунду t сцены: глаз {x,y,z}, цель {x,y,z}, угол, наклон. heightAt(x, z) — высота земли.
function Rules.camera(scene, t, side, heightAt)
	local u = math.clamp(t / scene.time, 0, 1)
	local k = scene.ease == "in" and u * u * (2 - u) or scene.ease == "line" and u or smooth(u)
	local f = Rules.mirror(scene, side)
	local base = scene.base and heightAt(scene.base[1] * f, scene.base[2]) or 0
	local function point(pair)
		local a, b = pair[1], pair[2]
		-- высота земли берётся в концах пути, а не под камерой: иначе её трясло бы на буграх
		local ya = a[2] + base + (scene.rel and heightAt(a[1] * f, a[3]) or 0)
		local yb = b[2] + base + (scene.rel and heightAt(b[1] * f, b[3]) or 0)
		return { (a[1] + (b[1] - a[1]) * k) * f, ya + (yb - ya) * k, a[3] + (b[3] - a[3]) * k }
	end
	local roll = scene.roll and scene.roll[1] + (scene.roll[2] - scene.roll[1]) * k or 0
	return point(scene.eye), point(scene.at), scene.fov[1] + (scene.fov[2] - scene.fov[1]) * k, roll
end

-- Насколько экран чёрный: 1 — совсем
function Rules.dark(scene, t)
	local d = 0
	if scene.fadeIn then
		d = math.max(d, 1 - t / Rules.FADE)
	end
	if scene.fadeOut then
		d = math.max(d, 1 - (scene.time - t) / Rules.FADE)
	end
	return math.clamp(d, 0, 1)
end

return Rules
