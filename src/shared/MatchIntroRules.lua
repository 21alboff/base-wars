-- ModuleScript "MatchIntroRules" -> ReplicatedStorage.Shared
-- Заставка в начале матча: сцены, время, камера и слова. Чистые правила без Instance (проверка: luau tests/matchintro.luau).
-- Сервер (Server.MatchIntro) решает, кто смотрит и сколько ждать, рисует клиент (MatchIntro.client.lua).
--
-- Полная заставка показывается один раз (профиль, introSeen): предыстория и как победить. Дальше перед матчем
-- идёт короткая: чья Цитадель чья и «В бой!». Обе можно пропустить.
--
-- Координаты сцен записаны для синей стороны (её замок слева, X меньше нуля). Красной стороне сцены отражаются
-- по X, как и сама карта; сцены с fixed общие и не отражаются.

local Rules = {}

-- eye, at — откуда и куда смотрит камера: в начале и в конце сцены. rel = true: высота считается от земли.
-- fov — угол обзора в начале и в конце. short — сцена есть и в короткой заставке.
-- text: %s заменяется названием расы (own — своей, foe — вражеской).
Rules.Scenes = {
	{ id = "clash", time = 5, fixed = true, fadeIn = true, fov = { 60, 60 },
		eye = { { -34, 72, 78 }, { -41, 15, 19 } }, at = { { 4, 2, -10 }, { 6, 5, -4 } },
		text = "Эту долину веками хранила реликвия" },
	{ id = "shards", time = 4.5, fixed = true, rel = true, fov = { 60, 60 },
		eye = { { -69, 5, -80 }, { -65.5, 3, -75 } }, at = { { -55, 7, -66 }, { -55, 8, -66 } },
		text = "Она раскололась,\nи осколки растащили лесные твари" },
	{ id = "own", time = 2.6, short = true, race = "own", fov = { 52, 52 },
		eye = { { -150, 40, 46 }, { -158, 34, 34 } }, at = { { -240, 28, -6 }, { -246, 30, -4 } },
		text = "Ваша Цитадель" },
	{ id = "foe", time = 2.6, short = true, race = "foe", fov = { 52, 52 },
		eye = { { 150, 40, -46 }, { 158, 34, -34 } }, at = { { 240, 28, 6 }, { 246, 30, 4 } },
		text = "Цитадель врага" },
	{ id = "lanes", time = 4.2, fov = { 62, 62 },
		eye = { { -205, 120, 0 }, { -190, 150, 0 } }, at = { { -20, -6, 0 }, { 20, -10, 0 } },
		text = "Армия сама идёт в бой по трём линиям" },
	{ id = "camp", time = 4.2, rel = true, fov = { 58, 58 },
		eye = { { -164, 7, -51 }, { -161, 5.5, -53 } }, at = { { -152, 3, -67 }, { -152, 3, -67 } },
		text = "Вы бьёте лагеря в лесу и забираете золото" },
	{ id = "treasury", time = 4.4, rel = true, fov = { 60, 60 },
		eye = { { -207, 8, 27 }, { -205, 9, 25 } }, at = { { -222, 4, 8 }, { -218, 4, 6 } },
		text = "Золото в казне делает армию сильнее" },
	{ id = "goal", time = 5.4, fov = { 58, 52 },
		eye = { { 52, 40, 36 }, { 128, 58, 48 } }, at = { { 110, 12, 0 }, { 244, 26, -6 } },
		text = "Снесите Цитадель врага, и вы победили",
		marks = { { text = "1  Башни", at = { 86, 40, 0 }, from = 0.6 }, { text = "2  Ворота", at = { 183, 40, 0 }, from = 1.9 },
			{ text = "3  Цитадель", at = { 252, 62, 0 }, from = 3.2, goal = true } } },
	{ id = "go", time = 2.4, short = true, rel = true, fadeOut = true, fov = { 64, 64 },
		eye = { { -228, 10, 8 }, { -230, 7.5, 3 } }, at = { { -205, 7, -4 }, { -205, 6, -1 } },
		text = "В бой!", big = true },
}

-- Актёры заставки: столько бойцов каждой стороны строит сервер, клиент расставляет их по сценам сам
Rules.Cast = { "Spear", "Spear", "Spear", "Spear", "Archer", "Archer", "Cavalry", "Siege" }

Rules.LOAD_WAIT = 3 -- столько клиент ждёт актёров на чёрном экране, потом играет с теми, кто есть
Rules.MARGIN = 2 -- и ещё столько сервер даёт сверх того на задержку сети
Rules.FADE = 0.45 -- темнота в начале первой сцены и в конце последней

-- Стороне 1 координаты достаются как есть, стороне 2 — отражёнными
function Rules.mirror(scene, side)
	return (side == 2 and not scene.fixed) and -1 or 1
end

function Rules.scenes(kind)
	if kind ~= "short" then
		return Rules.Scenes
	end
	local list = {}
	for _, s in ipairs(Rules.Scenes) do
		if s.short then
			table.insert(list, s)
		end
	end
	return list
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

-- Полная — только если её не видел никто из людей матча: иначе видевший ждал бы новичка полминуты.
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

-- Камера в секунду t сцены: глаз {x,y,z}, цель {x,y,z}, угол. heightAt(x, z) — высота земли.
function Rules.camera(scene, t, side, heightAt)
	local k = smooth(t / scene.time)
	local f = Rules.mirror(scene, side)
	local function point(pair)
		local a, b = pair[1], pair[2]
		-- высота земли берётся в концах пути, а не под камерой: иначе её трясло бы на буграх
		local ya = a[2] + (scene.rel and heightAt(a[1] * f, a[3]) or 0)
		local yb = b[2] + (scene.rel and heightAt(b[1] * f, b[3]) or 0)
		return { (a[1] + (b[1] - a[1]) * k) * f, ya + (yb - ya) * k, a[3] + (b[3] - a[3]) * k }
	end
	return point(scene.eye), point(scene.at), scene.fov[1] + (scene.fov[2] - scene.fov[1]) * k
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
