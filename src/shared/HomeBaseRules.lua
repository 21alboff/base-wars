-- ModuleScript "HomeBaseRules" -> ReplicatedStorage.Shared
-- Своя база игрока (этап В2): где она стоит, кто на ней живёт и куда жители ходят.
-- Модуль без обращений к Roblox (только числа и таблицы): его же проверяет tests/homebase.luau.
--
-- База это тот же замок расы, что и в бою, только далеко за краем карты и без врага. У каждого игрока
-- на сервере своё место (слот). Замок строит сервер (Server.HomeBase), а жители ходят только на экране
-- игрока (HomeResidents.client.lua): так база не нагружает сервер и сеть.
--
-- Все точки двора ниже даны в рамке замка: x вправо, -z вперёд (к воротам главной линии), центр в Цитадели.

local Rules = {}

-- Базы стоят к северу от карты (карта занимает z от -170 до 170). Арена гладиаторов стоит к югу, z от +1400.
Rules.ROW_Z = -1800
-- Шаг между базами разных игроков: локация расы радиусом до 340, и ещё дальше радиуса подгрузки мира (512),
-- чтобы чужая база не грузилась
Rules.SLOT_STEP = 1200
-- Пол базы: квадрат со стороной PLATE стадов вокруг центра замка
Rules.PLATE = 300
-- Сколько жителей можно поселить (как в профиле, ProfileSchema.MAX_RESIDENTS)
Rules.MAX_RESIDENTS = 12
Rules.MAX_RESIDENT_ROWS = 48 -- сколько строк присланного клиентом списка вообще смотрим
-- Игрок дальше этого от центра своей базы считается ушедшим (упал, переродился, его забрал матч)
Rules.LEAVE_DISTANCE = 220

Rules.Classes = { "Spear", "Archer", "Cavalry", "Siege" }
local CLASS_OK = { Spear = true, Archer = true, Cavalry = true, Siege = true }

-- Кто живёт на базе нового игрока: два пехотинца, два стрелка, всадник и осадная машина его расы
Rules.DEFAULT_CLASSES = { "Spear", "Spear", "Archer", "Archer", "Cavalry", "Siege" }

-- Слот i = 1, 2, 3, ... стоит по x: 0, +1200, -1200, +2400, -2400 ...
function Rules.slotX(i)
	local k = math.floor(i / 2)
	if i % 2 == 0 then
		return k * Rules.SLOT_STEP
	end
	return -k * Rules.SLOT_STEP
end

-- Центр двора (под Цитаделью) слота i: x, z мира. Перед замка смотрит в -z мира, прочь от карты,
-- поэтому рамка замка — просто сдвиг без поворота: CFrame.new(x, высота земли, z).
function Rules.slotCenter(i)
	return Rules.slotX(i), Rules.ROW_Z
end

------------------------------------------------------------------
-- Жители
------------------------------------------------------------------
-- Житель записан в профиле строкой "<раса>.<класс>"
function Rules.parseResident(s)
	if type(s) ~= "string" or #s > 40 then
		return nil
	end
	local race, class = string.match(s, "^(%w+)%.(%w+)$")
	if not race or not CLASS_OK[class] then
		return nil
	end
	return race, class
end

function Rules.residentId(race, class)
	return race .. "." .. class
end

-- Чистит список жителей из профиля или от клиента: только известные расы (isRace) и классы,
-- не больше MAX_RESIDENTS. Повторы разрешены: можно поселить трёх пехотинцев.
function Rules.cleanResidents(list, isRace)
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for i, s in ipairs(list) do
		if i > Rules.MAX_RESIDENT_ROWS then
			break -- список прислал клиент: дальше не читаем, даже если всё до этого было мусором
		end
		local race, class = Rules.parseResident(s)
		if race and isRace(race) then
			table.insert(out, Rules.residentId(race, class))
			if #out >= Rules.MAX_RESIDENTS then
				break
			end
		end
	end
	return out
end

function Rules.defaultResidents(race)
	local out = {}
	for _, class in ipairs(Rules.DEFAULT_CLASSES) do
		table.insert(out, { race = race, class = class })
	end
	return out
end

-- Кто живёт на базе: из профиля, а если там пусто, то жители по умолчанию расы замка.
-- Возвращает список { race, class }.
function Rules.residentsOf(base, race, isRace)
	local ids = Rules.cleanResidents(base and base.residents, isRace)
	if #ids == 0 then
		return Rules.defaultResidents(race)
	end
	local out = {}
	for _, id in ipairs(ids) do
		local r, c = Rules.parseResident(id)
		table.insert(out, { race = r, class = c })
	end
	return out
end

-- Раса замка на базе: выбранная для базы, иначе последняя выбранная в бою, иначе раса по умолчанию
function Rules.baseRace(base, lastRace, isRace, default)
	if base and isRace(base.race) then
		return base.race
	end
	if isRace(lastRace) then
		return lastRace
	end
	return default
end

------------------------------------------------------------------
-- Двор: места тренировок, дорожки и двери домов (рамка замка, см. Castle.buildStatic)
------------------------------------------------------------------
-- Чучела для пехоты и всадников. Первые три стоят в замке и так (Castle.buildStatic), ещё три
-- ставит база справа от главного прохода. Боец стоит в 6 стадах перед чучелом и бьёт его.
Rules.Dummies = { { -24, -55 }, { -19, -55 }, { -14, -55 }, { 14, -55 }, { 20, -55 }, { 26, -55 } }
-- Мишени для стрелков: две стоят в замке (Castle.buildStatic), ещё две ставит база
Rules.Targets = { { -33, -44 }, { -27, -45 }, { 33, -44 }, { 39, -45 } }
-- Где стоят осадные машины: у стен по бокам Цитадели, стреляют за стену
Rules.SiegeSpots = { { -22, -18 }, { 22, -18 }, { -36, -30 }, { 36, -30 } }

local function makeSpot(x, z, tx, tz)
	return { x = x, z = z, tx = tx, tz = tz }
end

-- Место тренировки i-го жителя: { x, z — где стоит; tx, tz — куда бьёт или стреляет } в рамке замка.
-- Каждому классу свой ряд мест; кому места не хватило, тот гуляет по двору и отдыхает.
-- land — описание локации расы (Shared.HomeWorlds): её чучела, мишени и дорожки; без него — двор замка из боя.
function Rules.stations(residents, land)
	local dummies = land and land.dummies or Rules.Dummies
	local targets = land and land.targets or Rules.Targets
	local siege = land and land.siege or Rules.SiegeSpots
	local used = { melee = 0, archer = 0, siege = 0 }
	local out = {}
	for i, r in ipairs(residents) do
		local spot = nil
		if r.class == "Spear" or r.class == "Cavalry" then
			used.melee += 1
			local d = dummies[used.melee]
			if d then
				local back = r.class == "Cavalry" and 7.5 or 5.5
				spot = makeSpot(d[1], d[2] + back, d[1], d[2])
			end
		elseif r.class == "Archer" then
			used.archer += 1
			local t = targets[used.archer]
			if t then
				spot = makeSpot(t[1], t[2] + 20, t[1], t[2])
			end
		else
			used.siege += 1
			local s = siege[used.siege]
			if s then
				spot = makeSpot(s[1], s[2], s[1], s[2] - 30)
			end
		end
		out[i] = spot
	end
	return out
end

-- То же для одного жителя (для рендера и проверок)
function Rules.station(i, class)
	local list = {}
	for j = 1, i do
		list[j] = { class = (j == i) and class or "none" }
	end
	return Rules.stations(list)[i] or makeSpot(0, -40, 0, -50)
end

-- Узлы дорожек двора. Между узлами по рёбрам Edges путь свободен от построек, фонарей и бочек.
Rules.Nodes = {
	{ 0, -40 }, -- 1 плац перед Цитаделью
	{ -20, -36 }, -- 2 левая часть плаца
	{ 20, -36 }, -- 3 правая часть плаца
	{ -30, -8 }, -- 4 слева от Цитадели
	{ 30, -8 }, -- 5 справа от Цитадели
	{ -25, 21 }, -- 6 за Цитаделью слева
	{ 25, 21 }, -- 7 за Цитаделью справа
	{ 0, 24 }, -- 8 перед дверью казармы
	{ -18, 30 }, -- 9 у дома за казармой слева
	{ 18, 30 }, -- 10 у дома за казармой справа
}
Rules.Edges = { { 1, 2 }, { 1, 3 }, { 2, 4 }, { 3, 5 }, { 4, 6 }, { 5, 7 }, { 6, 8 }, { 7, 8 }, { 6, 9 }, { 7, 10 } }

-- Двери, за которыми жители отдыхают: точка у двери и ближайший узел дорожек
Rules.Homes = {
	{ door = { -38, 8 }, node = 4 }, -- дом слева
	{ door = { 38, 8 }, node = 5 }, -- дом справа
	{ door = { -17, 42 }, node = 9 }, -- дом за казармой слева
	{ door = { 17, 42 }, node = 10 }, -- дом за казармой справа
	{ door = { 0, 30 }, node = 8 }, -- казарма
}

------------------------------------------------------------------
-- Замок в середине локации расы (land.castle): тот же, что в матче, центр в (0, 0), передние ворота в -z
------------------------------------------------------------------
Rules.CASTLE_FLAT = 84 -- до этого расстояния от центра земля ровная на высоте 0
Rules.CASTLE_BLEND = 100 -- дальше этого рельеф целиком расы; ближе она ничего не строит
-- От центра до грани двора-соты: внутри вместо земли каменный пол. Он шире (70): рельеф сглажен на целую клетку, и когда
-- земля кончалась на 68, у боковых ворот перед краем пола была канава, а край стоял ступенькой, в которую упирался герой
Rules.CASTLE_YARD = 62
Rules.CASTLE_PAVED = 71 -- до этой грани земля вымощена: полоса у края пола
Rules.CASTLE_GATE = { x = 0, z = -76 } -- за передними воротами, сюда приходит дорога

-- Точка внутри двора-соты (грани смотрят вперёд, назад и под 60° к ним)
function Rules.inYard(x, z, apothem)
	local a = apothem or Rules.CASTLE_YARD
	return math.abs(z) < a and math.abs(x) * 0.8660254 + math.abs(z) * 0.5 < a
end

local function append(first, own)
	local out = {}
	for _, list in ipairs({ first, own or {} }) do
		for _, v in ipairs(list) do
			table.insert(out, v)
		end
	end
	return out
end

-- Roblox рисует поверхность рельефа на полклетки выше записанной: ровная земля на высоте 0 лежала на 2,0 (замер лучом
-- в Studio) и закрывала дорожки, плиты и ноги. Поэтому земля пишется ниже, а видна на своей высоте.
-- Воду Roblox рисует ровно на записанной высоте, она без поправки.
-- У Лотоса и пиратов клетки свои (land.cell), та же поправка стоит у них.
local V = 4 -- воксель Roblox
Rules.LIFT = 2.1
local YARD = -4 -- земля под каменным полом замка: её не опускаем, иначе у края пола видна щель
-- Клетка по общему правилу: y — её низ, h — высота земли или nil, roof — низ свода или nil.
-- Возвращает "skin" (верхний слой), "rock", "water" или nil и заполнение 0..1
function Rules.voxel(land, y, h, roof)
	local soil = h and (h == YARD and h or h - Rules.LIFT)
	local sea = land.water
	local shallow = h and sea and h < sea and y < sea and sea <= y + V -- дно у самого берега: здесь уже вода, а не сырой песок
	if soil and soil > y and not shallow then
		return soil - y > 2 * V and "rock" or "skin", math.min((soil - y) / V, 1)
	elseif roof and y + V > roof then
		return "rock", math.min((y + V - roof) / V, 1)
	end
	if sea and y < sea then
		return "water", math.min((sea - y) / V, 1)
	end
	return nil, 0
end

-- Дополняет описание локации замком: ровная земля под ним, чучела, мишени и дорожки двора.
-- Узлы 1–10, их рёбра и двери — дворовые, узлы самой локации идут следом и нумеруются с 11.
function Rules.withCastle(land)
	if not land.castle or land.castleReady then
		return land
	end
	land.castleReady = true
	local function toRace(x, z) -- 0 — земля замка, 1 — рельеф расы
		local t = math.clamp((math.sqrt(x * x + z * z) - Rules.CASTLE_FLAT) / (Rules.CASTLE_BLEND - Rules.CASTLE_FLAT), 0, 1)
		return t * t * (3 - 2 * t)
	end
	local height, ground, material = land.height, land.ground or land.height, land.material
	function land.height(x, z)
		local k = toRace(x, z)
		return k == 0 and 0 or height(x, z) * k
	end
	function land.ground(x, z)
		if Rules.inYard(x, z) then
			return YARD -- под каменным полом: сглаженный рельеф не вылезает в дома
		end
		local k = toRace(x, z)
		if k == 0 then
			return 0
		end
		local h = ground(x, z)
		return h and h * k
	end
	if material then
		function land.material(x, z, h)
			return Rules.inYard(x, z, Rules.CASTLE_PAVED) and "Cobblestone" or material(x, z, h)
		end
	end
	land.dummies, land.targets, land.siege = Rules.Dummies, Rules.Targets, Rules.SiegeSpots
	land.nodes, land.edges, land.homes = append(Rules.Nodes, land.nodes), append(Rules.Edges, land.edges), append(Rules.Homes, land.homes)
	return land
end

-- Ближайший узел дорожек к точке (x, z)
function Rules.nearestNode(x, z, land)
	local best, bestD = 1, math.huge
	for i, n in ipairs(land and land.nodes or Rules.Nodes) do
		local d = (n[1] - x) ^ 2 + (n[2] - z) ^ 2
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end

-- Кратчайший по числу рёбер путь между узлами a и b: список номеров узлов от a до b
function Rules.nodePath(a, b, land)
	if a == b then
		return { a }
	end
	local nb = {}
	for _, e in ipairs(land and land.edges or Rules.Edges) do
		nb[e[1]] = nb[e[1]] or {}
		nb[e[2]] = nb[e[2]] or {}
		table.insert(nb[e[1]], e[2])
		table.insert(nb[e[2]], e[1])
	end
	local prev = { [a] = a }
	local queue = { a }
	local head = 1
	while queue[head] do
		local cur = queue[head]
		head += 1
		for _, n in ipairs(nb[cur] or {}) do
			if prev[n] == nil then
				prev[n] = cur
				if n == b then
					local path = { b }
					local x = b
					while x ~= a do
						x = prev[x]
						table.insert(path, 1, x)
					end
					return path
				end
				table.insert(queue, n)
			end
		end
	end
	return { a, b }
end

-- Путь от точки (x1, z1) до точки (x2, z2) по дорожкам: список точек { x, z }, первая — сама начальная точка
function Rules.route(x1, z1, x2, z2, land)
	local path = Rules.nodePath(Rules.nearestNode(x1, z1, land), Rules.nearestNode(x2, z2, land), land)
	local out = { { x1, z1 } }
	for _, i in ipairs(path) do
		local n = (land and land.nodes or Rules.Nodes)[i]
		table.insert(out, { n[1], n[2] })
	end
	table.insert(out, { x2, z2 })
	return out
end

------------------------------------------------------------------
-- Гости: кто заходит сразу, кто просит хозяина
------------------------------------------------------------------
-- Приглашение хозяина (или его «Пустить» на стук гостя) живёт столько секунд
Rules.INVITE_TTL = 60

-- Можно ли зайти в чужой замок сразу. rule — настройка хозяина ("friends" | "all" | "nobody"),
-- isFriend — гость в друзьях хозяина в Roblox, invited — хозяин позвал этого гостя и приглашение не истекло.
-- "go" — сразу в замок; "ask" — постучать: хозяину придёт «X хочет зайти» с кнопками «Пустить» и «Нет».
function Rules.visitDecision(rule, isFriend, invited)
	if invited then
		return "go"
	end
	if rule == "all" or (rule == "friends" and isFriend) then
		return "go"
	end
	return "ask"
end

-- Приглашения: invites[гость][хозяин] = до какого времени. Возвращает true, если есть живое приглашение.
function Rules.hasInvite(invites, guest, owner, now)
	local list = invites[guest]
	local untilT = list and list[owner]
	return untilT ~= nil and untilT > now
end

function Rules.addInvite(invites, guest, owner, now)
	invites[guest] = invites[guest] or {}
	invites[guest][owner] = now + Rules.INVITE_TTL
end

-- Убирает истёкшие приглашения (и пустые списки)
function Rules.pruneInvites(invites, now)
	for guest, list in pairs(invites) do
		for owner, untilT in pairs(list) do
			if untilT <= now then
				list[owner] = nil
			end
		end
		if next(list) == nil then
			invites[guest] = nil
		end
	end
end

-- Всплывающие окна «зовёт в замок» и «хочет зайти» не должны закрывать экран одно за другим.
-- log[кому][от кого] = когда показали. Одному игроку: от одного и того же не чаще раза в POPUP_GAP секунд
-- и не больше POPUP_MAX окон от разных за то же время. true — показывать можно, показ записан.
Rules.POPUP_GAP = 10
Rules.POPUP_MAX = 3
function Rules.takePopup(log, to, from, now)
	local list = log[to] or {}
	local recent = 0
	for sender, shownAt in pairs(list) do
		if now - shownAt >= Rules.POPUP_GAP then
			list[sender] = nil
		else
			recent += 1
		end
	end
	if list[from] or recent >= Rules.POPUP_MAX then
		return false
	end
	list[from] = now
	log[to] = list
	return true
end

-- Можно ли сейчас перейти в замок. s = { match, trials, room, world, body }:
-- игрок в матче, на Арене, это комната матча, мир построен, персонаж есть.
-- Возвращает nil, если можно, иначе причину: "match" | "trials" | "room" | "world" | "body"
function Rules.entryBlock(s)
	if s.match then
		return "match"
	elseif s.trials then
		return "trials"
	elseif s.room then
		return "room"
	elseif not s.world then
		return "world"
	elseif not s.body then
		return "body"
	end
	return nil
end

------------------------------------------------------------------
-- Здания, которые хозяин покупает за печати: профиль, base.built["<раса>.<id>"] = true
------------------------------------------------------------------
function Rules.builtKey(race, id)
	return race .. "." .. id
end

-- Набор id построенных зданий расы: { id = true }
function Rules.builtOf(base, race, land)
	local out = {}
	for _, p in ipairs(land.plots) do
		out[p.id] = base ~= nil and type(base.built) == "table" and base.built[Rules.builtKey(race, p.id)] == true
	end
	return out
end

------------------------------------------------------------------
-- Интерфейс лобби вне лобби (AwayFromLobby.client.lua)
------------------------------------------------------------------
-- Окна лобби и боя (имена ScreenGui), которые прячутся на своей базе и на Арене
Rules.LobbyGuis = { "BattleUI", "SkillsUI", "SkillsModal", "ClassPicker", "TutorialUI", "ShopUI", "FriendsUI" }

-- Какие кнопки боя нужны на сенсорном экране. В лобби и на своей базе бить некого, а казны и зелий там нет;
-- на Арене нужен только «Удар». name: HeroAttack, HeroPotion или HeroDeposit. «В казну» видна только у казны
-- своей базы и с золотом в кармане (просьба ilias 27.12.2026) — это говорит canDeposit.
function Rules.showCombatButton(name, inTrials, matchSide, canDeposit)
	if name == "HeroDeposit" then
		return matchSide ~= nil and canDeposit == true
	end
	return matchSide ~= nil or (inTrials ~= nil and name == "HeroAttack")
end

-- Прятать ли интерфейс лобби. Значения атрибутов игрока InHomeBase, InTrials и MatchSide.
-- Если игрок в матче (MatchSide), интерфейс боя виден всегда, даже если метка базы или Арены
-- почему-то осталась: без него не выбрать бойца.
function Rules.hideLobbyUi(inHomeBase, inTrials, matchSide)
	if matchSide ~= nil then
		return false
	end
	return inHomeBase ~= nil or inTrials ~= nil
end

return Rules
