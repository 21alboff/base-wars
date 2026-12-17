-- ModuleScript "HeroUpgrades" -> ReplicatedStorage.Shared
-- Карточки усилений на уровнях героя (Config.HeroUpgrades): какие положены, какие можно предложить,
-- и что дают взятые вместе. Чистые функции, их проверяет tests/herolevels.luau.

local HeroUpgrades = {}

function HeroUpgrades.new(Config)
	local U = Config.HeroUpgrades
	local M = {}

	local byId = {}
	for _, card in ipairs(U.cards) do
		byId[card.id] = card
	end

	function M.card(id)
		return byId[id]
	end

	-- Сколько карточек положено герою этого уровня
	function M.earned(level)
		local n = 0
		for _, at in ipairs(U.levels) do
			if level >= at then
				n += 1
			end
		end
		return n
	end

	-- Строка "a,b,c" из атрибута -> список id
	function M.split(text)
		local list = {}
		if type(text) == "string" then
			for id in string.gmatch(text, "[^,]+") do
				if byId[id] then
					table.insert(list, id)
				end
			end
		end
		return list
	end

	-- Подходит ли карточка: свой класс, не взята, выбрана нужная способность.
	-- skills = { Q = "A", W = "C", E = nil } — выбранные варианты
	function M.allowed(card, class, taken, skills)
		if card.class and card.class ~= class then
			return false
		end
		if table.find(taken, card.id) then
			return false
		end
		-- усиление способности, которой ещё нет (вторая открывается на 3 уровне), не предлагаем
		if card.slot and skills[card.slot] == nil then
			return false
		end
		local needs = card.needs
		if needs then
			if needs.skeletons then
				if not (skills.W == "A" or skills.W == "C") then
					return false
				end
			end
			for slot, v in pairs(needs) do
				if slot ~= "skeletons" and skills[slot] ~= v then
					return false
				end
			end
		end
		return true
	end

	-- Предложить до U.choices карточек. rand(n) -> 1..n (для проверок подставляется свой).
	function M.offer(class, taken, skills, rand)
		rand = rand or math.random
		local pool = {}
		for _, card in ipairs(U.cards) do
			if M.allowed(card, class, taken, skills) then
				table.insert(pool, card.id)
			end
		end
		local out = {}
		while #out < U.choices and #pool > 0 do
			table.insert(out, table.remove(pool, rand(#pool)))
		end
		return out
	end

	-- Что дают взятые карточки вместе
	function M.totals(taken)
		local t = { power = { Q = 0, W = 0 }, cd = { Q = 0, W = 0 }, charges = { Q = 1, W = 1 }, hp = 0, sword = 0, stamina = 0 }
		for _, id in ipairs(taken) do
			local c = byId[id]
			if c then
				if c.slot and c.power then
					t.power[c.slot] += c.power
				end
				if c.slot and c.cd then
					t.cd[c.slot] += c.cd
				end
				if c.slot and c.charges then
					t.charges[c.slot] = math.max(t.charges[c.slot], c.charges)
				end
				t.hp += c.hp or 0
				t.sword += c.sword or 0
				t.stamina += c.stamina or 0
				for _, k in ipairs({ "orbs", "radius", "slowTime", "markTime", "markSpeed", "poisonCharges", "maxSkeletons", "boom", "wallMult" }) do
					if c[k] then
						t[k] = c[k]
					end
				end
			end
		end
		return t
	end

	return M
end

return HeroUpgrades
