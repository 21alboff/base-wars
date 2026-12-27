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
		-- «Мощь» не предлагаем для способностей без урона и силы (дымовая шашка, костяная стена)
		local sk = card.power and card.slot and Config.HeroClasses[class] and Config.HeroClasses[class][card.slot]
			and Config.HeroClasses[class][card.slot][skills[card.slot]]
		if sk and sk.noPower then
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
		local t = { power = { Q = 0, W = 0 }, cd = { Q = 0, W = 0 }, charges = { Q = 1, W = 1 }, hp = 0, sword = 0, stamina = 0, mana = 0, souls = 0, reach = 0 }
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
				t.mana += c.mana or 0
				t.souls += c.souls or 0
				t.reach += c.reach or 0
				for _, k in ipairs({ "orbs", "radius", "slowTime", "markTime", "markSpeed", "poisonCharges", "maxSkeletons", "boom", "wallMult" }) do
					if c[k] then
						t[k] = c[k]
					end
				end
			end
		end
		return t
	end

	-- Название и описание карточки в окне выбора. Карточки способности (slot) называем по выбранной
	-- способности класса: «Мощь: Скачок» у мага, «Мощь: Рывок клинка» у Лиходея.
	-- cls — таблица класса из Config.HeroClasses, variantOf(slot) -> "A" | "B" | "C" | nil
	local SLOT_WORD = { Q = "первая способность", W = "вторая способность" }
	local KIND = {
		{ key = "power", title = "Мощь", note = "сильнее на 25%" },
		{ key = "cd", title = "Быстрая перезарядка", note = "готова на 15% быстрее" },
		{ key = "charges", title = "Второй заряд", note = "можно применить дважды подряд" },
	}
	local function skillName(card, cls, variantOf)
		local v = card.slot and variantOf and variantOf(card.slot)
		local sk = v and cls and cls[card.slot] and cls[card.slot][v]
		return sk and sk.name or nil
	end

	function M.title(card, cls, variantOf)
		local name = skillName(card, cls, variantOf)
		if name then
			for _, k in ipairs(KIND) do
				if card[k.key] then
					return k.title .. ": " .. name
				end
			end
		end
		return card.name
	end

	function M.note(card, cls, variantOf)
		local name = skillName(card, cls, variantOf)
		if name then
			for _, k in ipairs(KIND) do
				if card[k.key] then
					return "«" .. name .. "» " .. k.note
				end
			end
		end
		return card.note or (card.slot and SLOT_WORD[card.slot]) or ""
	end

	return M
end

return HeroUpgrades
