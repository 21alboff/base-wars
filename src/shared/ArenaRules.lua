-- ModuleScript "ArenaRules" -> ReplicatedStorage.Shared
-- Бой группой на арене: сбор на платформе, выравнивание силы, рост босса, кому идёт награда.
-- Без Roblox: игроки здесь — любые ключи (на сервере Player). Проверяет tests/arena.luau.
--
-- Как не дать сильным тащить слабых:
--   * на платформу зала встают только те, кому этот зал уже открыт;
--   * в группе все бьют с силой самого слабого (groupPower), поэтому сильный друг бой не ускоряет;
--   * здоровье босса растёт ровно по числу бойцов: вчетвером бой не короче, чем одному;
--   * кто почти не бил (меньше четверти своей доли урона), награды не получает.

local TrialRules
if script then
	TrialRules = require(script.Parent:WaitForChild("TrialRules"))
else
	TrialRules = require("./" .. "TrialRules")
end

local ArenaRules = {}

ArenaRules.MAX = 4
ArenaRules.COUNTDOWN = 3 -- секунд от «Начать» до подъёма
ArenaRules.WAIT = 30 -- старший не нажал «Начать»: столько секунд, и платформа едет сама
ArenaRules.MIN_SHARE = 0.25 -- доля от равной части урона, без которой награды нет

------------------------------------------------------------------
-- Сила группы и босс
------------------------------------------------------------------
-- Урон обычного удара игрока в зале hall
function ArenaRules.power(trials, hall)
	return TrialRules.weaponDamage(trials.weapon, trials.power2) * TrialRules.levelShare(trials.weapon, hall)
end

-- list: { trials, … }. Возвращает урон удара для всей группы и номер самого слабого
function ArenaRules.groupPower(list, hall)
	local best, who = math.huge, 1
	for i, trials in ipairs(list) do
		local p = ArenaRules.power(trials, hall)
		if p < best then
			best, who = p, i
		end
	end
	return best, who
end

-- Во сколько раз сильнее существа против n бойцов. Здоровье ×1,6 на двоих, ×2,2 на троих, ×2,8
-- на четверых: при ×n новичкам вместе было труднее, чем одному (решил ilias 25.12, отчёт dot 293). Урон и темп растут немного: целей больше,
-- и каждому достаётся меньше ударов.
function ArenaRules.bossScale(n)
	n = math.clamp(n, 1, ArenaRules.MAX)
	return { hp = 1 + 0.6 * (n - 1), damage = 1 + 0.1 * (n - 1), tempo = 1 / (1 + 0.12 * (n - 1)) }
end

-- Во сколько раз больнее босс бьёт героя, чьё оружие ниже уровня арки (просьба ilias 27.12: разницу в уровне должно быть
-- видно по урону). За каждый недостающий уровень ×1,5. Считается для каждого бойца отдельно.
ArenaRules.OVER_HURT = 1.5
function ArenaRules.hurt(weapon, hall)
	return ArenaRules.OVER_HURT ^ math.max(0, TrialRules.hallWeapon(hall) - math.max(1, weapon or 1))
end

-- Урон одного удара по герою. Усиленный разницей удар снимает не больше HURT_CAP полного здоровья: с первого же раза
-- видно, что босс сильнее, но целый герой от одного удара не падает.
ArenaRules.HURT_CAP = 0.75
function ArenaRules.blow(amount, weapon, hall, maxHealth)
	amount *= TrialRules.Levels[hall].might or 1
	return math.max(amount, math.min(amount * ArenaRules.hurt(weapon, hall), maxHealth * ArenaRules.HURT_CAP))
end

-- Строка для игрока или nil, если уровня хватает
function ArenaRules.hurtText(weapon, hall)
	local k = ArenaRules.hurt(weapon, hall)
	if k <= 1 then
		return nil
	end
	local times = k < 10 and string.gsub(string.format("%.1f раза", k), "%.", ",") or string.format("%.0f раз", k)
	return "Босс бьёт вас в " .. times .. " больнее"
end

-- Заслужил ли награду: dealt — его урон, total — урон всей группы из n бойцов
function ArenaRules.earned(dealt, total, n)
	return n <= 1 or dealt >= total / n * ArenaRules.MIN_SHARE
end

------------------------------------------------------------------
-- Платформа
------------------------------------------------------------------
-- pad.members — по порядку входа, первый — старший: он выбирает размер группы и кого пускать, и начинает бой.
-- Один старший ждёт сколько хочет. Как только на платформе двое, пошёл срок WAIT: ушедший от экрана старший
-- остальных не держит. Набралось сколько выбрано — отсчёт начинается сам.
function ArenaRules.newPad()
	return { members = {}, size = ArenaRules.MAX, friends = false, startAt = nil, autoAt = nil, hold = false }
end

function ArenaRules.leader(pad)
	return pad.members[1]
end

local function reset(pad)
	pad.size, pad.friends, pad.startAt, pad.autoAt, pad.hold = ArenaRules.MAX, false, nil, nil, false
end

-- Сверить группу с теми, кто сейчас стоит на платформе. present — игроки по порядку, isFriend(старший, игрок).
-- Возвращает changed и refused = { [игрок] = "friends" | "full" | "going" } — кто стоит, но в группу не попал.
function ArenaRules.sync(pad, present, isFriend, now)
	local here, changed, refused = {}, false, {}
	local first = pad.members[1]
	for _, p in ipairs(present) do
		here[p] = true
	end
	for i = #pad.members, 1, -1 do
		if not here[pad.members[i]] then
			table.remove(pad.members, i)
			changed = true
		end
	end
	if #pad.members == 0 and changed then
		reset(pad)
	elseif pad.members[1] ~= first and pad.friends and not pad.startAt then
		-- «только друзья» теперь про нового старшего: чужие ему выходят
		for i = #pad.members, 2, -1 do
			if not isFriend(pad.members[1], pad.members[i]) then
				table.remove(pad.members, i)
			end
		end
	end
	for _, p in ipairs(present) do
		if not table.find(pad.members, p) then
			local first = pad.members[1]
			if first and pad.startAt then
				refused[p] = "going"
			elseif #pad.members >= pad.size then
				refused[p] = "full" -- раньше вопроса о дружбе: он стоит запросов к Roblox
			elseif first and pad.friends and not isFriend(first, p) then
				refused[p] = "friends"
			else
				table.insert(pad.members, p)
				changed, pad.hold = true, false
			end
		end
	end
	if #pad.members < 2 then
		pad.autoAt = nil
	elseif not pad.autoAt then
		pad.autoAt = now + ArenaRules.WAIT
	end
	if #pad.members > 0 and not pad.startAt then
		if pad.size > 1 and #pad.members >= pad.size and not pad.hold then
			pad.startAt, changed = now + ArenaRules.COUNTDOWN, true
		elseif pad.autoAt and now >= pad.autoAt - ArenaRules.COUNTDOWN then
			pad.startAt, changed = pad.autoAt, true
		end
	end
	return changed, refused
end

-- Настройки меняет только старший и только до отсчёта. Возвращает true, если что-то изменилось.
-- Лишние и не-друзья из группы выходят сразу.
function ArenaRules.set(pad, who, size, friends, isFriend, now)
	if pad.members[1] ~= who or pad.startAt then
		return false
	end
	if type(size) == "number" and size % 1 == 0 and size >= 1 and size <= ArenaRules.MAX then
		pad.size = size
	end
	if type(friends) == "boolean" then
		pad.friends = friends
	end
	for i = #pad.members, 2, -1 do
		if i > pad.size or (pad.friends and not isFriend(who, pad.members[i])) then
			table.remove(pad.members, i)
		end
	end
	pad.autoAt = nil -- старший здесь и выбирает: срок начинается заново
	return true
end

-- «Начать» и «Отмена»: только старший
function ArenaRules.start(pad, who, now)
	if pad.members[1] ~= who or pad.startAt then
		return false
	end
	pad.startAt = now + ArenaRules.COUNTDOWN
	return true
end
function ArenaRules.cancel(pad, who, now)
	if pad.members[1] ~= who or not pad.startAt then
		return false
	end
	pad.startAt, pad.autoAt, pad.hold = nil, nil, true -- hold: полная группа не начнёт отсчёт сама
	return true
end

-- Пора ехать: возвращает состав и освобождает платформу, иначе nil
function ArenaRules.depart(pad, now)
	if not pad.startAt or now < pad.startAt or #pad.members == 0 then
		return nil
	end
	local group = pad.members
	pad.members = {}
	reset(pad)
	return group
end

-- Что игроку делать дальше: его ведут подсказка на экране и дорожка на полу (ArenaGuide).
-- state — состояние с сервера: weapon, reached, best. { kind = "pad" или "dummy", hall }; nil — всё пройдено.
-- kind = "outdated": профиль новее сервера, на Арену не пустят — говорим сразу, а не у платформы.
function ArenaRules.goal(state)
	if state.outdated then
		return { kind = "outdated" }
	end
	local hall = math.min(state.reached or 1, #TrialRules.Levels)
	local best = state.best
	if best and best[hall] then -- последняя открытая пройдена: зовём к новым боссам, что встали в очередь раньше неё
		hall = nil
		for i, def in ipairs(TrialRules.Levels) do
			if not best[i] and not def.soon and i <= (state.reached or 1) then
				hall = i
				break
			end
		end
		if not hall then
			return nil
		end
	end
	return { kind = (state.weapon or 1) < TrialRules.hallWeapon(hall) and "dummy" or "pad", hall = hall }
end

return ArenaRules
