-- ModuleScript "KingdomHome" -> ReplicatedStorage.Shared.HomeWorlds
-- База Королевства: круглый остров, посередине замок игрока из матча (его ставит общая основа, castle = true).
-- Вокруг замка кольцевая дорога, от неё тропы к постройкам, они стоят равномерно по всему острову. Греция: оливы,
-- кипарисы, лаванда, виноградник, огороды, бухта рыбака с причалом. Договор — docs/home-worlds.md, модели — KingdomLand.
--
--      юг (-z): передние ворота, дорога к арке в лобби; к юго-западу бухта, первый приход на причал
--      у боковых ворот: лесопилка (восток) и рудник (запад); север (+z): площадь с фонтаном и деревня
--      запад: огороды, часовня на холме, маяк на мысу; восток: кузница, мельница на холме, винодельня с виноградником

local Home = {}

Home.castle = true
Home.radius = 270
Home.reach = 256
Home.bottom, Home.top = -32, 52
Home.water = -8
Home.rock = "Limestone"

local RING = 96 -- радиус дороги вокруг замка
local SQUARE = { x = 0, z = 122 } -- площадь с фонтаном за замком
local BAY = { x = -80, z = -188, r = 54 } -- бухта вдаётся в берег
Home.ring, Home.square, Home.bay = RING, SQUARE, BAY

Home.spawn = { x = 0, z = -118, yaw = 180 }
Home.exit = { x = 0, z = -136, yaw = 180 }
Home.trials = { x = 46, z = -112, yaw = 128 }
Home.sign = { x = 0, y = 66, z = 0 }

-- Первый приход: конец причала, дальше по берегу и по дороге к передним воротам
Home.arrive = { x = -84, z = -179, yaw = 180, y = Home.water + 3 }
Home.steward = { x = -94.5, z = -176, y = Home.water + 3 } -- управляющий на площадке сбоку, лицом к точке прихода
Home.route = { { -84, -172 }, { -84, -122 }, { -84, -98 }, { -62, -76 }, { -30, -92 }, { 0, -92 }, { 0, -76 } }
Home.sawmill = { x = 122, z = -66, yaw = 118 }
Home.quarry = { x = -122, z = -66, yaw = -118 }

Home.border = {
	{ 0, 204 }, { -78, 188 }, { -146, 144 }, { -190, 78 }, { -206, 0 }, { -206, -76 }, { -170, -132 }, { -140, -196 }, { -118, -244 }, { -36, -244 },
	{ -10, -204 }, { 78, -190 }, { 146, -146 }, { 192, -80 }, { 206, 0 }, { 192, 80 }, { 146, 146 }, { 78, 190 },
}

------------------------------------------------------------------
-- Места под здания: перед смотрит на замок. work — работник и занятие у здания (docs/home-worlds.md),
-- точки в осях площадки: { x, z, поворот }
------------------------------------------------------------------
Home.plots = {
	{ id = "market", name = "Рыночные ряды", about = "Лавки с сыром, рыбой и пряностями. Первое место на острове, где звенят монеты.", price = 150, x = -42, z = -120, yaw = -160, w = 30, d = 18,
		work = { who = "Торговка", look = "Market", at = { 6.5, -7.5, 0 }, use = { 0, -8, 180 }, kind = "craft", action = "Помочь за прилавком",
			title = "Весы торговки", text = "Поймайте стрелку на зелёном, когда весы сойдутся", hit = "Ровно!", miss = "Перевес" },
	},
	{ id = "forge", name = "Кузница и оружейная", about = "Горн, наковальня и стойка с оружием. Можно рассмотреть клинки вблизи.", price = 180, x = 122, z = 11, yaw = 85, w = 26, d = 24,
		work = { who = "Кузнец", look = "Forge", at = { -1, -5, 0 }, use = { -2, -14, 180 }, kind = "inspect", action = "Осмотреть оружие",
			title = "Оружейная стойка", show = { 6, 4.4, -13 } },
	},
	{ id = "tavern", name = "Таверна", about = "Каменный дом с аркадой и столами на воздухе. Сюда приходят перевести дух.", price = 200, x = 50, z = 122, yaw = 22, w = 26, d = 24,
		work = { who = "Трактирщик", look = "Tavern", at = { 3, -9.5, 10 }, use = { 6, -14, 0 }, kind = "rest", action = "Отдохнуть",
			title = "Отдых у таверны", lines = { "Хозяин ставит на стол кружку и сыр.", "Ветер с моря, скрипит вывеска.", "Дух переведён. Можно и в бой." } },
	},
	{ id = "stable", name = "Конюшня", about = "Лошади, сено и круг вокруг замка для скачек на время.", price = 220, x = 90, z = -122, yaw = 143, w = 36, d = 26,
		work = { who = "Конюх", look = "Stable", at = { 8, -13, 0 }, use = { 0, -16, 0 }, kind = "race", action = "Скачка вокруг замка",
			title = "Круг вокруг замка", seconds = 75 },
	},
	{ id = "winery", name = "Винодельня", about = "Бочки, пресс и свой виноградник на склоне.", price = 260, x = 104, z = 104, yaw = 45, w = 30, d = 26,
		work = { who = "Винодел", look = "Winery", at = { 5, -12, 0 }, use = { -1, -14, 180 }, kind = "craft", action = "Давить виноград",
			title = "Виноградный пресс", text = "Жмите на пресс, когда стрелка на зелёном", hit = "Сок пошёл!", miss = "Мимо" },
	},
	{ id = "chapel", name = "Часовня", about = "Белая часовня на холме. Тихо, и весь замок как на ладони.", price = 300, x = -138, z = 74, yaw = -62, w = 26, d = 34,
		work = { who = "Звонарь", look = "Chapel", at = { 6, -14, 0 }, use = { -1, -17, 0 }, kind = "rest", action = "Посидеть в тишине",
			title = "Тишина у часовни", lines = { "Колокол молчит, внизу шумит море.", "Отсюда виден весь ваш замок.", "На душе спокойно." } },
	},
	{ id = "mill", name = "Ветряная мельница", about = "Мельница на восточном холме, крылья крутит морской ветер.", price = 340, x = 172, z = -14, yaw = 95, w = 26, d = 26,
		work = { who = "Мельник", look = "Mill", at = { 7, -11, 0 }, use = { 0, -13, 180 }, kind = "view", action = "Подняться на мельницу",
			title = "Вид с мельницы", height = 44 },
	},
	{ id = "lighthouse", name = "Маяк", about = "Башня с огнём на западном мысу, самая высокая точка острова.", price = 400, x = -172, z = -98, yaw = -120, w = 24, d = 24,
		work = { who = "Смотритель маяка", look = "Lighthouse", at = { 6, -11, 0 }, use = { 0, -12, 180 }, kind = "view", action = "Подняться на маяк",
			title = "Вид с маяка", height = 58 },
	},
}

-- Круг скачки: середина кольцевой дороги, старт у ближней к игроку точки
Home.track = {}
for i = 0, 7 do
	Home.track[i + 1] = { RING * math.sin(math.rad(i * 45 + 22.5)), RING * math.cos(math.rad(i * 45 + 22.5)) }
end

-- Дома деревни, все разные: x, z, поворот, вид (модель Isle_House<вид>)
Home.houses = {
	{ x = -114, z = 22, yaw = -79, kind = "Potter" },
	{ x = -84, z = 92, yaw = -42, kind = "Round" },
	{ x = -48, z = 122, yaw = -21, kind = "Balcony" },
	{ x = 0, z = 156, yaw = 0, kind = "Dome" },
	{ x = 116, z = 54, yaw = 65, kind = "Corner" },
	{ x = 126, z = -28, yaw = 103, kind = "Tall" },
	{ x = -178, z = -38, yaw = -102, kind = "Thatch" },
}

------------------------------------------------------------------
-- Дорожки: ломаные { ширина, { x, z }, ... }
------------------------------------------------------------------
local around = { 6 }
for i = 0, 24 do
	table.insert(around, { RING * math.sin(math.rad(i * 15)), RING * math.cos(math.rad(i * 15)) })
end
Home.paths = {
	around,
	{ 9, { 0, -68 }, { 0, -136 } }, -- от передних ворот к арке
	{ 6, { 55, -32 }, { 83, -48 }, { 106, -58 } }, -- восточные ворота, лесопилка
	{ 6, { -55, -32 }, { -83, -48 }, { -106, -58 } }, -- западные ворота, рудник
	{ 5, { -62, -76 }, { -84, -98 }, { -84, -126 } }, -- к бухте
	{ 4, { 0, -106 }, { -36, -106 } }, -- к рынку
	{ 4, { 0, -110 }, { 38, -110 } }, -- к Коридору испытаний
	{ 4, { 62, -74 }, { 80, -106 } }, -- к конюшне
	{ 4, { -84, -108 }, { -128, -98 }, { -160, -96 } }, -- к маяку
	{ 4, { -85, 45 }, { -124, 66 } }, -- к часовне
	{ 4, { -112, 60 }, { -140, 38 }, { -148, 6 }, { -154, -32 }, { -146, -96 } }, -- мимо огородов
	{ 5, { 0, 96 }, { 0, 144 } }, -- на площадь
	{ 4, { 95, -9 }, { 140, -9 }, { 160, -13 } }, -- к мельнице
	{ 4, { 68, 68 }, { 94, 94 } }, -- к винодельне
}

------------------------------------------------------------------
-- Жители и караул: узлы 1–10 дворовые, здесь с 11
------------------------------------------------------------------
Home.nodes = {
	{ 0, -76 }, { 0, -96 }, { 68, -68 }, { 96, 0 }, { 68, 68 }, { 0, 97 }, { -68, 68 }, { -96, 0 }, { -68, -68 }, -- 11–19 ворота и кольцо
	{ -84, -98 }, { -84, -118 }, -- 20–21 к бухте
	{ 83, -48 }, { -83, -48 }, { 57, -33 }, { -57, -33 }, -- 22–25 боковые ворота
	{ -110, 58 }, { 92, 92 }, -- 26–27 к часовне и винодельне
}
Home.edges = {
	{ 1, 11 }, { 11, 12 }, { 12, 13 }, { 13, 22 }, { 22, 14 }, { 14, 15 }, { 15, 16 }, { 16, 17 }, { 17, 18 }, { 18, 23 }, { 23, 19 }, { 19, 12 },
	{ 19, 20 }, { 20, 21 }, { 3, 24 }, { 24, 22 }, { 2, 25 }, { 25, 23 }, { 17, 26 }, { 15, 27 },
}
Home.village = 8 -- семь домов и хижина рыбака; house у двери — номер дома, без него дверь есть всегда
Home.homes = {
	{ door = { -101, 20 }, node = 18, house = 1 },
	{ door = { -44, 111 }, node = 16, house = 3 },
	{ door = { 101, 46 }, node = 14, house = 5 },
	{ door = { 112, -25 }, node = 14, house = 6 },
}
Home.guards = {
	{ x = -10, z = -76, yaw = 0, class = "Spear", rank = 2 },
	{ x = 10, z = -76, yaw = 0, class = "Spear", rank = 2 },
	{ x = -9, z = -130, yaw = 180, class = "Spear" },
	{ x = 9, z = -130, yaw = 180, class = "Spear" },
}

------------------------------------------------------------------
-- Форма земли
------------------------------------------------------------------
local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Ровные места: x, z, радиус ровного, ширина схода, высота (без неё — высота холма под серединой)
local FLAT = {}
local function flat(x, z, r, fade, h)
	table.insert(FLAT, { x = x, z = z, r = r, fade = fade or 14, h = h })
end
flat(0, 0, 100, 16, 0) -- замок и дорога вокруг него
flat(0, -122, 22, 14, 0)
flat(SQUARE.x, SQUARE.z, 24, 14, 0)
flat(-84, -122, 12, 8, -3) -- у причала
for _, p in ipairs(Home.plots) do
	flat(p.x, p.z, math.sqrt(p.w ^ 2 + p.d ^ 2) / 2 + 1)
end
for _, p in ipairs({ Home.sawmill, Home.quarry }) do
	flat(p.x, p.z, 20)
end
for _, h in ipairs(Home.houses) do
	flat(h.x, h.z, 14, 10)
end

-- Расстояние от берега внутрь острова (меньше нуля — море)
local function inland(x, z)
	local a = math.atan2(z, x)
	local shore = 217 + 10 * math.sin(2 * a + 0.9) + 7 * math.sin(5 * a + 2) + 4 * math.sin(11 * a)
	local d = shore - math.sqrt(x * x + z * z)
	local bx, bz = x - BAY.x, z - BAY.z
	return math.min(d, math.sqrt(bx * bx + bz * bz) - BAY.r)
end
Home.inland = inland

-- Насколько берег крутой: 0 — пляж, 1 — скала. Пляж в бухте и на юге, дальше обрывы.
local function cliff(x, z)
	return smooth((z + 150) / 60) * smooth((math.abs(x) - 60) / 60) + smooth((math.abs(x) - 150) / 30) * (1 - smooth((z + 150) / 60))
end

local function hill(x, z, cx, cz, r, h)
	local d = math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2) / r
	return h * smooth(1 - d)
end

local function relief(x, z)
	return hill(x, z, 178, -8, 84, 17) + hill(x, z, 150, 66, 70, 7) + hill(x, z, -152, 82, 80, 13) + hill(x, z, -176, -100, 62, 9)
		+ 0.9 * math.noise(x / 37 + 5.1, z / 37 - 2.7)
end
for _, f in ipairs(FLAT) do
	f.h = f.h or relief(f.x, f.z)
end

function Home.height(x, z)
	local h = relief(x, z)
	-- ближние к середине места важнее дальних: каждое тянет землю к своей высоте
	local sum, near = 0, 0
	for _, f in ipairs(FLAT) do
		local d = math.sqrt((x - f.x) ^ 2 + (z - f.z) ^ 2) - f.r
		if d < f.fade then
			local w = smooth(1 - d / f.fade)
			sum += (w ^ 3) * f.h
			near = math.max(near, w)
			f.w = w ^ 3
		else
			f.w = 0
		end
	end
	if near > 0 then
		local total = 0
		for _, f in ipairs(FLAT) do
			total += f.w
		end
		h += (sum / total - h) * near
	end
	local d = inland(x, z)
	if d < 40 then
		local steep = cliff(x, z)
		local beach = -8 + (h + 8) * smooth((d + 3) / 34)
		local rock = h + (-20 - h) * smooth((9 - d + 2.5 * math.noise(x / 9, z / 9)) / 9)
		h = beach + (rock - beach) * steep
		if d < 0 then
			h = math.min(h, -8 + d * (0.35 + 0.8 * steep))
		end
	end
	return math.max(h, -28)
end

-- По чему ходят: у причала настил, а не дно
function Home.floor(x, z)
	local h = Home.height(x, z)
	local pier = math.abs(x + 84) < 6 and z < -114 and z > -184 or math.abs(x + 84) < 16 and math.abs(z + 178) < 6
	return pier and math.max(h, Home.water + 3) or h
end

local function pathDistance(x, z)
	local best = math.huge
	for _, p in ipairs(Home.paths) do
		for i = 2, #p - 1 do
			local a, b = p[i], p[i + 1]
			local vx, vz = b[1] - a[1], b[2] - a[2]
			local t = math.clamp(((x - a[1]) * vx + (z - a[2]) * vz) / (vx * vx + vz * vz), 0, 1)
			local d = math.sqrt((x - a[1] - vx * t) ^ 2 + (z - a[2] - vz * t) ^ 2) - p[1] / 2
			best = math.min(best, d)
		end
	end
	return best
end
-- Расстояние до ближайшей дорожки (меньше нуля — на ней)
Home.pathDistance = pathDistance

function Home.material(x, z, h)
	local d = inland(x, z)
	if h < -20 then
		return "Limestone"
	end
	local slope = math.max(math.abs(h - Home.height(x + 3, z)), math.abs(h - Home.height(x, z + 3))) / 3
	if slope > 0.85 then
		return "Limestone"
	end
	if h < -4.5 or d < 12 + 5 * math.noise(x / 14, z / 14) and h < -1.5 then
		return "Sand"
	end
	if pathDistance(x, z) < 0.6 then
		return "Ground"
	end
	if math.noise(x / 26 + 9.2, z / 26 - 4.4) > 0.14 then
		return "LeafyGrass"
	end
	return "Grass"
end

return Home
