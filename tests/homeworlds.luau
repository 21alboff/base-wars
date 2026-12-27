-- Проверка описаний локаций своей базы без Studio: luau tests/homeworlds.luau (что должно быть — docs/home-worlds.md)
local Rules = require("../src/shared/HomeBaseRules")
local Economy = require("../src/shared/Economy")
local LANDS = {
	Kingdom = require("../src/shared/HomeWorlds/KingdomHome"),
	Midnight = require("../src/shared/HomeWorlds/MidnightHome"),
	Temple = require("../src/shared/HomeWorlds/TempleHome"),
	Pirates = require("../src/shared/HomeWorlds/PiratesHome"),
}

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local function inside(poly, x, z)
	local c, j = false, #poly
	for i = 1, #poly do
		local a, b = poly[i], poly[j]
		if (a[2] > z) ~= (b[2] > z) and x < (b[1] - a[1]) * (z - a[2]) / (b[2] - a[2]) + a[1] then
			c = not c
		end
		j = i
	end
	return c
end

local ready = {}
for race, land in pairs(LANDS) do
	if land then
		table.insert(ready, race)
		local function say(ok, text)
			check(ok, race .. ": " .. text)
		end
		local ownHeight = land.height
		Rules.withCastle(land)
		if land.castle then
			say(land.height(0, 0) == 0 and land.height(50, -60) == 0, "под замком земля не ровная")
			for i = 0, 35 do
				local a = math.rad(i * 10)
				local x, z = math.sin(a) * 100, math.cos(a) * 100
				say(math.abs(land.height(x, z) - ownHeight(x, z)) < 0.01, "рельеф у края замка")
			end
		end
		local height = land.height or function() return 0 end
		say(type(land.radius) == "number" and land.radius <= 340, "radius не больше 340")
		say(((land.bottom or -40) % 4 == 0) and ((land.top or 60) % 4 == 0), "bottom и top кратны 4")
		-- невидимая стена выше земли у края: по гребню скалы за неё не перешагнуть (отчёт dot 346)
		local ridge = -math.huge
		for i, a in ipairs(land.border) do
			local b = land.border[i % #land.border + 1]
			for n = 0, 20 do
				local x, z = a[1] + (b[1] - a[1]) * n / 20, a[2] + (b[2] - a[2]) * n / 20
				local h = height(x, z)
				ridge = math.max(ridge, h)
				for y = land.cell and 60 or math.huge, 240, 2 do
					local m, fill = land.cell(x, y, z, h)
					if m ~= "Air" and m ~= "Water" and fill > 0 then
						ridge = math.max(ridge, y + 1)
					end
				end
			end
		end
		say(ridge + 20 < (land.borderTop or 120), string.format("невидимая стена ниже скалы у края: земля до %.0f", ridge))
		local spots = {}
		local function spot(x, z, what)
			say(type(x) == "number" and type(z) == "number", what .. ": нет координат")
			if type(x) ~= "number" or type(z) ~= "number" then
				return
			end
			say(math.sqrt(x * x + z * z) < land.radius, what .. " дальше radius")
			say(inside(land.border, x, z), what .. " за невидимым краем")
			say(type(height(x, z)) == "number", what .. ": height не число")
			table.insert(spots, { x, z })
		end
		for _, key in ipairs({ "spawn", "exit", "trials" }) do
			spot(land[key].x, land[key].z, key)
			say(type(land[key].yaw) == "number", key .. ": нет yaw")
		end
		say(type(land.sign.y) == "number", "sign: нет y")
		say(math.abs(land.spawn.x - land.exit.x) + math.abs(land.spawn.z - land.exit.z) > 8, "появляемся не внутри арки выхода")
		for key, n in pairs({ dummies = 6, targets = 4, siege = 4 }) do
			say(#land[key] >= n, key .. ": нужно " .. n)
			for i, p in ipairs(land[key]) do
				spot(p[1], p[2], key .. " " .. i)
			end
		end
		-- дорожки связны, двери у существующих узлов
		local near = {}
		for i, n in ipairs(land.nodes) do
			spot(n[1], n[2], "узел " .. i)
			near[i] = {}
		end
		for _, e in ipairs(land.edges) do
			say(near[e[1]] ~= nil and near[e[2]] ~= nil, "ребро к несуществующему узлу")
			if near[e[1]] and near[e[2]] then
				table.insert(near[e[1]], e[2])
				table.insert(near[e[2]], e[1])
			end
		end
		local seen, queue = { [1] = true }, { 1 }
		while #queue > 0 do
			for _, n in ipairs(near[table.remove(queue)]) do
				if not seen[n] then
					seen[n] = true
					table.insert(queue, n)
				end
			end
		end
		for i in ipairs(land.nodes) do
			say(seen[i], "до узла " .. i .. " не дойти")
		end
		for i, h in ipairs(land.homes) do
			check(not h.house or h.house <= (land.village or 0), race .. ": дверь дома, которого не бывает")
			spot(h.door[1], h.door[2], "дверь " .. i)
			say(land.nodes[h.node] ~= nil, "дверь " .. i .. ": нет узла")
		end
		for i, g in ipairs(land.guards) do
			spot(g.x, g.z, "часовой " .. i)
		end
		-- замок в центре: свои постройки вне его круга; квест базы: первый приход, путь и две площадки
		if land.castle then
			local function clear(p, half, what)
				say(math.sqrt(p.x * p.x + p.z * p.z) - half > Rules.CASTLE_FLAT, what .. " налезает на замок")
			end
			for _, p in ipairs(land.plots) do
				clear(p, math.min(p.w, p.d) / 2, "место " .. p.id)
			end
			if race == "Temple" then
				for _, p in ipairs({ { 0, 114 }, { 17, 130 }, { -17, 146 }, { 104, 34 }, { -104, 34 } }) do
					say(land.height(p[1], p[2]) - land.ground(p[1], p[2]) >= 3, "под лестницей рельеф опущен " .. p[1] .. " " .. p[2])
				end
				say(land.ground(0, 150) == land.height(0, 150), "у верха лестницы нет щели")
				local name, fill = land.cell(0, -2, -216, 0) -- ровный снег: верхняя клетка заполнена наполовину
				say(name == "Snow" and math.abs(fill - 0.475) < 0.01 and land.cell(0, 2, -216, 0) == "Air", "снег лежит на своей высоте")
			end
			-- видимая земля (верхняя клетка, половина клетки сверху от Roblox) лежит на расчётной высоте: ничего не тонет и не висит
			local function seen(x, z, water)
				local h = land.ground(x, z)
				for y = (land.top or 60) - 4, land.bottom or -40, -4 do
					local name, fill
					if land.cell then
						name, fill = land.cell(x, y + 2, z, h)
						name = name ~= "Air" and (name == "Water" and "water" or "skin") or nil
					else
						name, fill = Rules.voxel(land, y, h, nil)
					end
					if name and (name == "water") == water and (not land.cell or y < math.max(h, 0) + 8) then
						return y + (water and 0 or 2) + 4 * fill
					end
				end
				return -math.huge
			end
			-- у трёх ворот земля вровень с каменным полом (0): ни канавы, ни ступеньки, в которую упирается герой. Roblox сглаживает
			-- рельеф на клетку, поэтому глубокая земля двора должна кончаться под полом (до 70) хотя бы за клетку до его края
			if race ~= "Pirates" then -- замок пиратов стоит на настиле
				for _, phi in ipairs({ -60, 0, 60 }) do
					local a = math.rad(phi)
					for d = 66, 88 do
						for w = -7, 7, 3.5 do
							local x, z = d * math.sin(a) + w * math.cos(a), -d * math.cos(a) + w * math.sin(a)
							local cx, cz = math.floor(x / 4) * 4 + 2, math.floor(z / 4) * 4 + 2 -- середина клетки рельефа
							local h = seen(cx, cz, false)
							say(h > -0.45 and h < 0.45, string.format("у ворот %d в %d от центра земля на %.1f", phi, d, h))
						end
					end
				end
			end
			local points = { land.arrive, land.spawn, land.sawmill, land.quarry }
			for _, n in ipairs(land.nodes) do
				table.insert(points, { x = n[1], z = n[2] })
			end
			for _, p in ipairs(land.plots) do
				table.insert(points, p)
			end
			for _, p in ipairs(points) do
				local h = land.ground(p.x, p.z)
				if h ~= -4 and (not land.water or h > land.water) and not (race == "Pirates" and p.x ^ 2 + p.z ^ 2 < 125 ^ 2) then -- замок пиратов стоит на настиле
					say(math.abs(seen(p.x, p.z, false) - h) < 0.45, string.format("земля в %.0f, %.0f видна на %.1f, а по расчёту %.1f", p.x, p.z, seen(p.x, p.z, false), h))
				end
			end
			if land.water then
				local x, z = race == "Kingdom" and -60 or 20, race == "Kingdom" and -200 or -230
				say(math.abs(seen(x, z, true) - land.water) < 0.2, "вода видна на своей высоте")
				-- берег там же, где по расчёту: суша не под водой, вода не отступила
				local wrong, all = 0, 0
				for x = -240, 240, 4 do
					for z = -300, -110, 4 do
						local h = land.ground(x + 2, z + 2)
						if h and math.abs(h - land.water) < 3 and math.abs(h - land.water) > 0.3 and not (land.crest and land.crest(x + 2, z + 2) > -10) then -- где скала, там стена
							all += 1
							wrong += (seen(x + 2, z + 2, true) > -math.huge) == (h < land.water) and 0 or 1
						end
					end
				end
				print(string.format("%s: берег, клеток %d, не на месте %d", race, all, wrong))
				say(all > 50 and wrong <= all * 0.03, "берег не на месте")
			end
			if land.sawmill and land.quarry and land.arrive then
				spot(land.arrive.x, land.arrive.z, "arrive")
				local s, a = require("../src/shared/HomeQuest").steward(land), land.arrive
				local t = math.rad(a.yaw or 0)
				local dx, dz = s.x - a.x, s.z - a.z
				local side, ahead = dx * math.cos(t) - dz * math.sin(t), -dx * math.sin(t) - dz * math.cos(t)
				spot(s.x, s.z, "управляющий")
				say(ahead >= 2 and math.abs(side) >= 8 and math.abs(side) < ahead + 12, "управляющий впереди и сбоку, а не у камеры при первом приходе")
				for i, r in ipairs(land.route or {}) do
					spot(r[1], r[2], "route " .. i)
				end
				for _, key in ipairs({ "sawmill", "quarry" }) do
					local w = land[key]
					say(type(w.yaw) == "number" and inside(land.border, w.x, w.z), key .. ": нет yaw или за краем")
					clear(w, 12, key)
					for _, p in ipairs(land.plots) do
						say(math.sqrt((p.x - w.x) ^ 2 + (p.z - w.z) ^ 2) > 14 + math.max(p.w, p.d) / 2, key .. " налезает на место " .. p.id)
					end
				end
			else
				print("ЗАМЕЧАНИЕ: " .. race .. ": нет arrive, sawmill или quarry, квест базы пойдёт у точки появления")
			end
		end
		-- места под здания: от 5 до 8, свои id, цена, не налезают друг на друга и на важные точки
		say(#land.plots >= 5 and #land.plots <= 8, "мест под здания от 5 до 8, сейчас " .. #land.plots)
		say(#land.plots <= #Economy.PlotCost and #land.plots <= #Economy.PlotRate, "у каждого места есть цена и доход в Economy")
		-- работники и занятия (экран: HomePlay)
		local KINDS = { rest = "lines", craft = "text", inspect = "show", view = "height", race = "seconds", mix = "results", shoot = "text", ["repeat"] = "done" }
		for _, p in ipairs(land.plots) do
			say(type(p.about) == "string" and utf8.len(p.about) <= 90, "место " .. tostring(p.id) .. ": нет описания about или оно длиннее 90 знаков")
			local w = p.work
			if w then
				local what = "занятие " .. tostring(p.id)
				say(KINDS[w.kind] ~= nil and w[KINDS[w.kind]] ~= nil, what .. ": неизвестный вид или нет поля " .. tostring(KINDS[w.kind]))
				say(type(w.who) == "string" and type(w.action) == "string" and type(w.title) == "string" and type(w.look) == "string", what .. ": нет подписей")
				say((#w.at == 3 or #w.at == 4) and #w.use == 3, what .. ": at и use это { x, z, поворот }")
				say((w.kind ~= "mix" and w.kind ~= "repeat") or #w.items == 4, what .. ": нужно четыре items")
			say(w.kind ~= "mix" or #w.results == 6, what .. ": нужно шесть results")
			say(w.kind ~= "race" or (land.track and #land.track >= 4), what .. ": для скачки нужен track")
			end
		end
		local ids = {}
		for i, p in ipairs(land.plots) do
			local what = "место " .. tostring(p.id)
			say(type(p.id) == "string" and string.match(p.id, "^%w+$") ~= nil and not ids[p.id], what .. ": id латиницей и без повторов")
			ids[p.id] = true
			say(type(p.name) == "string" and #p.name > 0, what .. ": нет name")
			say(type(p.price) == "number" and p.price > 0 and p.price % 1 == 0, what .. ": цена целая и больше нуля")
			local r = math.sqrt(p.w ^ 2 + p.d ^ 2) / 2
			local px, pz = p.x, p.z
			for _, s in ipairs(spots) do
				local a = math.rad(p.yaw or 0)
				local dx, dz = s[1] - px, s[2] - pz
				local lx, lz = dx * math.cos(a) - dz * math.sin(a), dx * math.sin(a) + dz * math.cos(a)
				say(math.abs(lx) > p.w / 2 or math.abs(lz) > p.d / 2, what .. string.format(" закрывает точку %.0f, %.0f", s[1], s[2]))
			end
			for j = 1, i - 1 do
				local q = land.plots[j]
				local r2 = math.sqrt(q.w ^ 2 + q.d ^ 2) / 2
				say(math.sqrt((q.x - px) ^ 2 + (q.z - pz) ^ 2) > math.max(r, r2), what .. " стоит на месте " .. q.id)
			end
			say(math.sqrt(px * px + pz * pz) < land.radius and inside(land.border, px, pz), what .. " за краем")
		end
		-- жители получают места, дорога между любыми дверями есть
		local list = {}
		for i = 1, 12 do
			list[i] = { race = race, class = Rules.Classes[(i - 1) % 4 + 1] }
		end
		for _, s in pairs(Rules.stations(list, land)) do
			say(inside(land.border, s.x, s.z), string.format("житель тренируется за краем: %.0f, %.0f", s.x, s.z))
		end
	end
end

if failed == 0 then
	print("homeworlds: все проверки прошли, своих локаций " .. #ready)
else
	error("homeworlds: ошибок " .. failed)
end
