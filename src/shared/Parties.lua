-- Группы друзей в лобби: приглашение, принять или отказаться, «готов», выход, лидер.
-- Игроки здесь — любые ключи (на сервере это Player), сервисов Roblox нет: правила проверяет tests/parties.luau.
--
-- В группе до Parties.MAX человек: вчетвером можно сыграть «2 на 2» между собой, вдвоём — «1 на 1»
-- друг против друга или «2 на 2» вместе против случайных соперников. Группа из одного человека
-- не держится: когда последний друг выходит, группа распадается. Режим выбирает лидер, начать матч
-- он может, когда все остальные нажали «Готов».
--
-- Стороны в «2 на 2»: первые двое по порядку состава — синие, остальные — красные
-- (Shared.Modes.splitGroups). Лидер меняет расстановку кнопкой «Стороны» (Parties.rotate).

local Parties = {}

Parties.MAX = 4
Parties.INVITE_TTL = 30 -- секунд живёт приглашение

function Parties.new()
	return {
		of = {}, -- [игрок] = группа
		invites = {}, -- [кого позвали] = { [кто позвал] = до какого времени }
	}
end

local function newParty(leader)
	return { leader = leader, members = { leader }, ready = {}, mode = nil, difficulty = nil }
end

function Parties.partyOf(s, p)
	return s.of[p]
end

function Parties.isLeader(s, p)
	local party = s.of[p]
	return party ~= nil and party.leader == p
end

-- Состав по порядку: лидер первым
function Parties.members(party)
	return table.clone(party.members)
end

-- Все, кроме лидера, нажали «Готов»
function Parties.allReady(party)
	for _, p in ipairs(party.members) do
		if p ~= party.leader and not party.ready[p] then
			return false
		end
	end
	return true
end

local function dissolve(s, party)
	for _, p in ipairs(party.members) do
		if s.of[p] == party then
			s.of[p] = nil
		end
	end
	table.clear(party.members)
end

-- Позвать to в группу from. Возвращает true или false, причина (текст для игрока).
function Parties.invite(s, from, to, now)
	if from == to then
		return false, "Нельзя позвать самого себя."
	end
	local mine = s.of[from]
	if mine and table.find(mine.members, to) then
		return false, "Вы уже в одной группе."
	end
	if mine and mine.leader ~= from then
		return false, "Звать в группу может только её лидер."
	end
	if mine and #mine.members >= Parties.MAX then
		return false, "В группе уже " .. Parties.MAX .. " человека."
	end
	s.invites[to] = s.invites[to] or {}
	s.invites[to][from] = now + Parties.INVITE_TTL
	return true
end

-- Кто сейчас зовёт игрока to (по порядку приглашений не важно)
function Parties.invitesFor(s, to, now)
	local list = {}
	for from, untilAt in pairs(s.invites[to] or {}) do
		if untilAt >= now then
			table.insert(list, from)
		else
			s.invites[to][from] = nil
		end
	end
	return list
end

-- Выйти из группы. Если лидер ушёл, лидером становится следующий; группа из одного распадается.
function Parties.leave(s, p)
	local party = s.of[p]
	if not party then
		return
	end
	s.of[p] = nil
	local i = table.find(party.members, p)
	if i then
		table.remove(party.members, i)
	end
	party.ready[p] = nil
	if party.leader == p then
		party.leader = party.members[1]
	end
	if #party.members < 2 then
		dissolve(s, party)
	end
end

-- to принимает приглашение from. Возвращает группу или nil, причина.
function Parties.accept(s, to, from, now)
	local untilAt = s.invites[to] and s.invites[to][from]
	s.invites[to] = s.invites[to] or {}
	s.invites[to][from] = nil
	if not untilAt or untilAt < now then
		return nil, "Приглашение уже не действует."
	end
	local party = s.of[from]
	if party and party.leader ~= from then
		return nil, "Позвавший уже не лидер группы."
	end
	if party and #party.members >= Parties.MAX then
		return nil, "В группе уже нет места."
	end
	Parties.leave(s, to) -- из прежней группы уходим
	if not party then
		party = newParty(from)
		s.of[from] = party
	end
	table.insert(party.members, to)
	s.of[to] = party
	party.ready[to] = false
	return party
end

function Parties.decline(s, to, from)
	if s.invites[to] then
		s.invites[to][from] = nil
	end
end

function Parties.setReady(s, p, ready)
	local party = s.of[p]
	if party and party.leader ~= p then
		party.ready[p] = ready == true
		return true
	end
	return false
end

-- Лидер выбирает режим группы
function Parties.setMode(s, p, mode, difficulty)
	local party = s.of[p]
	if not party or party.leader ~= p then
		return false
	end
	if party.mode ~= mode or party.difficulty ~= difficulty then
		-- напарник соглашался на другой режим или сложность: «Готов» нужно нажать заново
		Parties.resetReady(party)
	end
	party.mode, party.difficulty = mode, difficulty
	return true
end

-- После матча все «готов» сбрасываются: следующий бой снова по согласию
function Parties.resetReady(party)
	table.clear(party.ready)
end

-- Игрок вышел из игры: уходит из группы, его приглашения пропадают
function Parties.remove(s, p)
	Parties.leave(s, p)
	s.invites[p] = nil
	for _, list in pairs(s.invites) do
		list[p] = nil
	end
end

-- Собрать группу заново (после возвращения из комнаты матча). list — игроки, лидер первым;
-- все должны быть без группы. Возвращает группу или nil.
-- Лидер меняет расстановку сторон: все, кроме лидера, сдвигаются по кругу (лидер со вторым — синие).
-- Состав прежний, поэтому «Готов» сбрасывается: стороны — часть того, на что соглашались.
function Parties.rotate(s, p)
	local party = s.of[p]
	if not party or party.leader ~= p or #party.members < 3 then
		return false
	end
	local list = party.members
	local li = table.find(list, party.leader)
	table.remove(list, li)
	table.insert(list, 1, party.leader)
	table.insert(list, table.remove(list, 2))
	Parties.resetReady(party)
	return true
end

-- Стороны группы в «2 на 2» по порядку состава: { {синие}, {красные} }
function Parties.sides(party, perSide)
	local sides = { {}, {} }
	for i, p in ipairs(party.members) do
		table.insert(sides[i <= perSide and 1 or 2], p)
	end
	return sides
end

-- Друзья вернулись из матча: кого собрать в группу. pending[userId] = { key, at } — кто с каким матчем
-- и составом пришёл; key у каждого матча свой, поэтому записи двух матчей одного состава не смешиваются.
-- find(id) — игрок на этом сервере, если он свободен. partial — не все дошли: берём тех, кто есть.
-- Возвращает список игроков или nil (ждём остальных).
function Parties.gather(pending, ids, key, now, find, partial)
	local list = {}
	for _, id in ipairs(ids) do
		local mine = pending[id]
		local p = mine and mine.key == key and now - mine.at <= 120 and find(id) or nil
		if p then
			table.insert(list, p)
		elseif not partial then
			return nil
		end
	end
	return list
end

function Parties.form(s, list)
	if #list < 2 or #list > Parties.MAX then
		return nil
	end
	for _, p in ipairs(list) do
		if s.of[p] then
			return nil
		end
	end
	local party = newParty(list[1])
	for i, p in ipairs(list) do
		if i > 1 then
			table.insert(party.members, p)
			party.ready[p] = false
		end
		s.of[p] = party
	end
	return party
end

return Parties
