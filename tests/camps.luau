-- Кэмпы и лавка гоблина без Studio: luau tests/camps.luau
local Config = require("../src/shared/Config")
local Geo = require("../src/shared/MapGeo").new(Config)
local Rewards = require("../src/shared/Rewards")
local CC = Config.Creeps

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Лестница сложности: уровни 1–6, по одному кэмпу каждого. Чем выше уровень, тем крепче и больнее кэмп
-- и тем больше награда. Герой 1 уровня берёт первые два, но не старшие.
local H = Config.Hero
local heroDps = H.swordDamage * ((1 + 1 + 1.5) / 3) / H.light.time -- серия ударов 1 уровня
local seenLevel = {}
local prev = nil
for _, def in ipairs(CC.camps) do
	local pack = CC.packs[def.kind]
	check(pack ~= nil, "есть состав кэмпа " .. def.kind)
	local lv = CC.levels[def.level]
	check(lv ~= nil, "награда за уровень " .. def.level)
	check(not seenLevel[def.level], "кэмп " .. def.level .. " уровня один")
	seenLevel[def.level] = true
	local hp, dps, leader = 0, 0, false
	for _, e in ipairs(pack) do
		local spec = CC[e[1]]
		check(spec ~= nil, "есть существо " .. e[1])
		hp += spec.hp * lv.hpMult
		dps += spec.damage * lv.dmgMult / spec.cooldown
		leader = leader or spec.leader == true
	end
	if leader then
		dps *= CC.howlMult
	end
	-- опасности кэмпа (лужи, сферы, обвал), если стоять и не уходить: оценка урона в секунду
	local hz = lv.hazards or {}
	local hzDps = 0
	if hz.void then
		hzDps += hz.void.damage / hz.void.tick * math.min(1, hz.void.life / hz.void.every)
	end
	if hz.orbs then
		hzDps += hz.orbs.count * hz.orbs.damage / hz.orbs.hitCooldown * 0.25 -- сфера рядом примерно четверть времени
	end
	if hz.safe then
		hzDps += hz.safe.damage / hz.safe.every
	end
	local base = hp / heroDps * dps
	dps += hzDps * lv.dmgMult
	local killTime = hp / heroDps
	local taken = killTime * dps -- сколько урона герой 1 уровня получит, если не уворачиваться
	print(string.format("кэмп %d «%s»: здоровье %.0f, урон %.1f/с, герой 1 ур. бьёт %.0f с и получает %.0f", def.level, lv.name, hp, dps, killTime, taken))
	if prev then
		check(taken > prev.taken, "кэмп " .. def.level .. " труднее предыдущего")
		check(lv.gold > prev.lv.gold and lv.xp > prev.lv.xp and lv.shards >= prev.lv.shards, "кэмп " .. def.level .. " даёт больше предыдущего")
		check(lv.rec >= prev.lv.rec, "рекомендуемый уровень растёт")
	end
	if def.level <= 2 then
		-- без ошибок в механиках (опасности обходит): по силам; стоять в лужах — уже смертельно
		check(base < H.hp * 0.7, "кэмп " .. def.level .. " по силам герою 1 уровня, если обходить опасности")
	elseif def.level >= 5 then
		check(taken > H.hp * 2, "кэмп " .. def.level .. " не по силам герою 1 уровня")
	end
	prev = { taken = taken, lv = lv }
end
check(#CC.camps == 7, "семь кэмпов на сторону: шесть лесенкой и горное святилище")

-- Тактика: у каждого уровня свои приёмы, и чем выше уровень, тем их больше (решение ilias).
-- Все замахи с меткой на земле не короче 0,9 с: читаются и при 6–9 кадрах в секунду.
local function tricks(kind, level)
	local set = {}
	for _, e in ipairs(CC.packs[kind]) do
		local sp = CC[e[1]]
		if sp.leader then set.howl = true end
		if sp.behavior == "charge" then set.charge = true end
		if sp.avenge then set.avenge = true end
		if sp.behavior == "slam" then set.slam = true end
		if sp.stoneSkin then set.stoneSkin = true end
		if sp.throw then set.throw = true end
		if sp.regen then set.regen = true end
		if sp.sweep then set.sweep = true end
		if sp.enrage then set.enrage = true end
		for _, w in ipairs({ sp.windup, sp.throw and sp.throw.windup, sp.sweep and sp.sweep.windup }) do
			if sp.behavior ~= "melee" or sp.sweep then
				check(w == nil or w >= 0.9, e[1] .. ": замах " .. tostring(w) .. " с читается и при низкой частоте кадров")
			end
		end
	end
	local roar = CC.levels[level].roar
	if roar then
		set.roar = true
		check(roar.windup >= 0.9, "рёв: замах читается")
	end
	for k, h in pairs(CC.levels[level].hazards or {}) do
		set[k] = true
		check((h.windup or h.warn or 0) >= 1.5, k .. ": предупреждение до первого удара не короче 1,5 с")
		local hit = h.damage * CC.levels[level].dmgMult * CC.hazardGrowthMax
		check(hit < H.hp, string.format("%s кэмпа %d: один удар (%.0f) не убивает героя 1 уровня с полного здоровья", k, level, hit))
	end
	local n, names = 0, {}
	for k in pairs(set) do
		n += 1
		table.insert(names, k)
	end
	table.sort(names)
	return n, table.concat(names, ", ")
end
local prevTricks = 0
for _, def in ipairs(CC.camps) do
	local n, names = tricks(def.kind, def.level)
	print(string.format("кэмп %d: приёмов %d (%s)", def.level, n, names))
	check(n >= def.level - 1 and n >= 1, "у кэмпа " .. def.level .. " не меньше " .. math.max(1, def.level - 1) .. " приёмов")
	prevTricks = n
end
check(prevTricks >= 6, "у логова тролля не меньше 6 приёмов")

-- Места: не на дороге, не в реке, не в замке, не на крутом склоне, далеко друг от друга, на своей половине
for side = 1, 2 do
	local f = side == 1 and 1 or -1
	local placed = {}
	for _, def in ipairs(CC.camps) do
		local x, z = -f * def.x, def.z
		local name = string.format("кэмп %s (%d, %d) стороны %d", def.kind, x, z, side)
		check(Geo.laneDist(x, z) >= 25, name .. ": не на дороге")
		check(math.abs(x - Geo.riverX(z)) >= 20, name .. ": не в реке")
		check(Geo.castleDist(x, z) >= 30, name .. ": не у стены замка")
		check(math.abs(z) <= Config.Map.HalfZ - 20, name .. ": не в горах")
		check((side == 1) == (x < 0), name .. ": на своей половине")
		local h = Geo.heightAt(x, z)
		local slope = math.max(math.abs(Geo.heightAt(x + 6, z) - h), math.abs(Geo.heightAt(x, z + 6) - h))
		check(slope <= 5, name .. ": ровное место")
		for _, p in ipairs(placed) do
			local d = math.sqrt((p[1] - x) ^ 2 + (p[2] - z) ^ 2)
			check(d >= CC.aggro * 1.5, name .. ": не будит соседний кэмп")
		end
		table.insert(placed, { x, z })
	end
end

-- Золото по доле урона: без потерь, остаток самому сильному
local g = Rewards.byDamage(16, { { who = "a", dealt = 245 }, { who = "b", dealt = 105 } })
check(g[1].got + g[2].got == 16, "золото делится без потерь")
check(g[1].got == 12 and g[2].got == 4, "70% урона — 70% золота (с остатком)")
local one = Rewards.byDamage(8, { { who = "a", dealt = 350 } })
check(one[1].got == 8, "один герой берёт всё золото")
local tri = Rewards.byDamage(26, { { who = "a", dealt = 1 }, { who = "b", dealt = 1 }, { who = "c", dealt = 1 } })
check(tri[1].got + tri[2].got + tri[3].got == 26, "три героя: золото без потерь")

-- Куски поровну, лишний тому, кто бил больше
local sh = Rewards.even(3, 2)
check(sh[1] == 2 and sh[2] == 1, "3 куска на двоих: 2 и 1")
local e = Rewards.even(2, 2)
check(e[1] == 1 and e[2] == 1, "2 куска на двоих поровну")

-- Лавка: все товары с ценой и описанием. У каждого класса своя линейка: по два предмета
-- на раннюю (3–4 куска), среднюю (7–8) и позднюю (13–14) игру; ранние дешевле поздних.
local ids = {}
local byClass = {}
for _, it in ipairs(Config.Goblin.items) do
	check(type(it.price) == "number" and it.price > 0, "цена у " .. it.id)
	check(type(it.note) == "string", "описание у " .. it.id)
	check(not ids[it.id], "товар не повторяется: " .. it.id)
	ids[it.id] = true
	if it.class then
		check(Config.HeroClasses[it.class] ~= nil, it.id .. ": класс есть")
		byClass[it.class] = byClass[it.class] or {}
		table.insert(byClass[it.class], it)
	end
end
check(ids.potion, "зелье на месте")
local PHASE = { ["ранняя"] = { 3, 4 }, ["средняя"] = { 7, 8 }, ["поздняя"] = { 13, 14 } }
for _, cls in ipairs(Config.HeroClasses.order) do
	local list = byClass[cls] or {}
	check(#list == 6, cls .. ": шесть предметов")
	local count, sword, hp = {}, 0, 0
	for _, it in ipairs(list) do
		local range = PHASE[it.phase]
		check(range ~= nil and it.price >= range[1] and it.price <= range[2], it.id .. ": цена по фазе игры")
		count[it.phase] = (count[it.phase] or 0) + 1
		sword += it.sword or 0
		hp += it.hp or 0
		local pulse = it.pulse or it.bolt
		if it.pulse then
			check(it.pulse.hits <= 0.5 and it.pulse.every >= 5, it.id .. ": урон по области не больше 0,5 удара раз в 5 с")
		end
	end
	check(count["ранняя"] == 2 and count["средняя"] == 2 and count["поздняя"] == 2, cls .. ": по два предмета на фазу")
	-- потолок для четырёх лучших: не больше +35% урона и не больше +300 здоровья
	check(sword <= 0.5, cls .. ": урона в линейке в меру (" .. sword .. ")")
	check(hp <= 400, cls .. ": здоровья в линейке в меру (" .. hp .. ")")
end

-- Экономика за матч: сколько даёт полный обход своих кэмпов за ход
local goldPerTurn, shardsPerTurn, xpPerTurn = 0, 0, 0
for _, def in ipairs(CC.camps) do
	local lv = CC.levels[def.level]
	local k = 1 / lv.respawnTurns
	goldPerTurn += lv.gold * k
	shardsPerTurn += lv.shards * k
	xpPerTurn += lv.xp * k
end
print(string.format("Свои кэмпы за ход, если чистить все: золото %.0f, реликвии %.1f, опыт %.0f", goldPerTurn, shardsPerTurn, xpPerTurn))
-- лес — единственный доход казны (решение ilias): за 5 ходов полная зачистка даёт примерно цену 6-го уровня армии
check(goldPerTurn * 5 >= 550 and goldPerTurn * 5 <= 800, string.format("лес за 5 ходов даёт %.0f золота: столько стоят уровни армии до 6-го (~520) с запасом", goldPerTurn * 5))

-- Обвал: у каждого кэмпа на обеих сторонах при любом повороте находятся все безопасные круги,
-- они сухие, пологие, внутри метки и не внахлёст (отчёт dot 109: круг попадал в воду)
for _, def in ipairs(CC.camps) do
	local S = (CC.levels[def.level].hazards or {}).safe
	for _, f in ipairs(S and { -1, 1 } or {}) do
		local cx, cz = f * def.x, def.z
		local least, bad = math.huge, 0
		for k = 0, 71 do
			local spots = Geo.safeSpots(cx, cz, S.area, S.safeRadius, S.count, k / 72 * math.pi * 2)
			least = math.min(least, #spots)
			for i, p in ipairs(spots) do
				if not Geo.standable(cx, cz, p.x, p.z, S.safeRadius)
					or math.sqrt((p.x - cx) ^ 2 + (p.z - cz) ^ 2) + S.safeRadius > S.area + 1e-6 then
					bad += 1
				end
				for j = 1, i - 1 do
					if math.sqrt((p.x - spots[j].x) ^ 2 + (p.z - spots[j].z) ^ 2) < 2 * S.safeRadius then
						bad += 1
					end
				end
			end
		end
		print(string.format("обвал %s (%d): кругов не меньше %d из %d", def.kind, cx, least, S.count))
		check(least == S.count and bad == 0, "обвал " .. def.kind .. ": все круги на годном месте (плохих " .. bad .. ")")
	end
end

-- Этажи: лужа на мосту не жжёт того, кто под мостом, и наоборот прыжок от неё не спасает
do
	local z = Config.Map.LaneOffset[3]
	local x = Geo.riverX(z)
	local deck, bed = Geo.walkHeight(x, z), Geo.heightAt(x, z)
	check(deck - bed > 5, "под нижним мостом есть этаж")
	local function at(y) return { X = x, Y = y, Z = z } end
	check(Geo.onFloor(at(deck + 3)) and Geo.onFloor(at(deck + 10)), "на мосту и в прыжке над ним опасно")
	check(not Geo.onFloor(at(bed + 3)), "под мостом лужа с моста не достаёт")
	check(not Geo.onFloor(at(deck + 20)), "высоко над землёй безопасно")
end

-- Из круга удара о землю успевает выйти и тот, кто стоял в центре: заметил через 0,65 с, задержка 200 мс, шаг 16 (отчёт dot 332)
do
	local g = Config.Creeps.Golem
	check((g.windup - 0.65 - 0.2) * 16 >= g.radius, "от удара голема не уйти: замах " .. g.windup)
end

-- Кэмпы матереют с ходами и крепче в 2 на 2 (замечание ilias 17.12: поздние кэмпы зачищались слишком быстро)
do
	local Brain = require("../src/shared/BotBrain").new(Config, require("../src/shared/HeroLevels"))
	local h1, d1 = Brain.campScale(1, 1)
	local h10, d10 = Brain.campScale(10, 1)
	local h20 = Brain.campScale(20, 1)
	local t2h, t2d = Brain.campScale(1, 2)
	print(string.format("Кэмпы: здоровье ×%.2f и урон ×%.2f на 10 ходу; в 2 на 2 здоровье ×%.2f, урон ×%.2f", h10, d10, t2h, t2d))
	check(h1 == 1 and d1 == 1, "на 1 ходу кэмпы обычной силы")
	check(h10 >= 1.8 and h10 <= 2.6 and d10 > 1.3 and d10 <= 1.8, "к 10 ходу кэмпы примерно вдвое крепче и бьют больнее")
	check(h20 == Brain.campScale(Config.Creeps.scale.maxTurn, 1), "рост кэмпов останавливается на ходу maxTurn")
	check(t2h >= 1.5 and t2d > 1, "в 2 на 2 кэмпы крепче: героев на стороне двое")
end

if failed == 0 then
	print("кэмпы и лавка в порядке")
else
	print("провалено проверок: " .. failed)
	os.exit(1)
end
