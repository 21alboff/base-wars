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

-- Здоровье кэмпа по уровню, как в дизайне: 350 / 700 / 1200
local EXPECT_HP = { [1] = 350, [2] = 700, [3] = 1200 }
for _, def in ipairs(CC.camps) do
	local pack = CC.packs[def.kind]
	check(pack ~= nil, "есть состав кэмпа " .. def.kind)
	local hp = 0
	for _, e in ipairs(pack) do
		local spec = CC[e[1]]
		check(spec ~= nil, "есть существо " .. e[1])
		hp += spec.hp
	end
	check(hp == EXPECT_HP[def.level], string.format("кэмп %s %d уровня: здоровье %d", def.kind, def.level, hp))
	check(CC.levels[def.level] ~= nil, "награда за уровень " .. def.level)
end

-- По уровням: 3 кэмпа 1 уровня, 2 кэмпа 2 уровня, 1 кэмп 3 уровня
local byLevel = { 0, 0, 0 }
for _, def in ipairs(CC.camps) do
	byLevel[def.level] += 1
end
check(byLevel[1] == 3 and byLevel[2] == 2 and byLevel[3] == 1, "кэмпы по уровням 3/2/1")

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

-- Лавка: все товары с ценой и описанием, зелий не больше двух
local ids = {}
for _, it in ipairs(Config.Goblin.items) do
	check(type(it.price) == "number" and it.price > 0, "цена у " .. it.id)
	check(type(it.note) == "string", "описание у " .. it.id)
	check(not ids[it.id], "товар не повторяется: " .. it.id)
	ids[it.id] = true
end
check(ids.potion and ids.whetstone and ids.boots and ids.leather and ids.runic, "все товары этапа на месте")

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
check(goldPerTurn * 5 >= 300 and goldPerTurn * 5 <= 450, "лес за матч даёт столько золота, сколько в дизайне у среднего игрока (~380)")

if failed == 0 then
	print("кэмпы и лавка в порядке")
else
	print("провалено проверок: " .. failed)
	os.exit(1)
end
