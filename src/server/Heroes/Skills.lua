-- ModuleScript "Skills" -> ServerScriptService.Server.Heroes
-- Навыки классов героя в «Главнокомандующем»: бьют только существ из кэмпов (по чужому герою не действуют).
-- Настройки лежат в Config.HeroClasses, уровень и ранги считает Shared.HeroLevels.
-- Урон навыков считается в «ударах меча» героя, поэтому растёт вместе с уровнем и мечом.
--
-- У героя две активные способности (Q, W) и пассивная (E). Карточки усилений на уровнях — Config.HeroUpgrades.
-- Состояние для интерфейса уходит атрибутами игрока:
--   HeroClass       — класс ("mage" / "rogue" / "necro")
--   Skill_Q/W/E/R   — выбранный вариант ("A" / "B" / "C"), nil — ещё не выбран
--   CD_Q/W/R        — до какого времени сервера (workspace:GetServerTimeNow) копится следующий заряд
--   Stock_Q         — сколько зарядов готово, если карточка «Второй заряд» дала их больше одного
--   Upgrades        — взятые карточки "id,id", Cards — предложенные сейчас на выбор
--   MarkUntil       — до какого времени сервера держится Чёрная метка
--   HasteUntil      — до какого времени сервера герой бежит быстрее (карточка «Охота»)
--   ClonesUntil     — до какого времени сервера рядом бегут копии мага (рисует клиент, CloneShow)
--   FormUntil       — до какого времени сервера герой в облике «Арумагус» (рисует клиент, FormShow), FormEnergy — запас 0..1
--   BeamUntil, DrainUntil — до какого времени сервера бьёт луч и тянутся нити облика; CD_FormQ/W — его перезарядки

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Levels = require(Shared:WaitForChild("HeroLevels")).new(Config)
local Upgrades = require(Shared:WaitForChild("HeroUpgrades")).new(Config)
local Creeps = require(script.Parent.Creeps)
local Sight = require(Shared:WaitForChild("Sight"))
local HeroClones = require(Shared:WaitForChild("HeroClones"))
local TreeTrunks = require(script.Parent.Parent:WaitForChild("TreeTrunks"))

local HC = Config.HeroClasses
local Skills = {}

local deps = nil -- { broadcastHit, notify, swordHit, heal, stopPush, bolt }
local state = {} -- [Player] = { ... }
local summons = {} -- [Model] = { owner, hum, root, untilT, nextHit, hits }
local GC = Config.Goblin
local recentDeaths = {} -- { pos, time } — для «Армии павших»
local fxFolder = Instance.new("Folder")
fxFolder.Name = "SkillFx"
fxFolder.Parent = workspace

function Skills.init(d)
	deps = d
end

local function now()
	return os.clock()
end

local function stOf(player)
	local s = state[player]
	if not s then
		s = { cd = {}, stock = {}, casts = 0, poisonCharges = 0, poisons = {}, swordHits = 0, seen = {}, itemNext = {} }
		state[player] = s
	end
	return s
end

local function classOf(player)
	local c = player:GetAttribute("HeroClass")
	return table.find(HC.order, c) and c or "mage" -- только настоящие классы, не служебные поля таблицы
end

local function levelOf(player)
	return player:GetAttribute("HeroLevel") or 1
end

local function variantOf(player, slot)
	return player:GetAttribute("Skill_" .. slot)
end

-- Цели способностей: существа кэмпов и вражеские солдаты на линиях (их даёт BattleServer через Heroes).
-- По солдатам способности бьют вполсилы (Config.HeroLevels.soldierMult).
local soldiers = nil

function Skills.setSoldiers(provider)
	soldiers = provider
end

local function getT(model)
	return Creeps.get(model) or (soldiers and soldiers.get(model)) or nil
end

-- На одной ли высоте с точкой: предел перепада для урона способностей и предметов (Config.Hero.skillHeight)
local function levelWith(position, target)
	return math.abs(target.Y - position.Y) <= Config.Hero.skillHeight
end

-- anyHeight — без предела по высоте: рывок сам спускает героя, а скелеты идут к цели ногами
local function near(player, position, radius, anyHeight)
	local list = Creeps.inRadius(position, radius)
	local side = player and player:GetAttribute("MatchSide")
	if soldiers and side then
		for _, model in ipairs(soldiers.near(3 - side, position, radius)) do
			table.insert(list, model)
		end
	end
	if anyHeight then
		return list
	end
	local level = {}
	for _, model in ipairs(list) do
		local c = getT(model)
		if c and levelWith(position, c.root.Position) then
			table.insert(level, model)
		end
	end
	return level
end

local function dmgT(model, amount, player, dir, knock, sprint, opts)
	if Creeps.get(model) then
		return Creeps.damage(model, amount, player, dir, knock, sprint, opts)
	end
	if soldiers and soldiers.get(model) then
		return soldiers.damage(model, amount * Config.HeroLevels.soldierMult, player, dir, knock == "strong" and (opts and opts.each and "each" or true))
	end
	return 0
end

-- Взятые карточки усилений вместе
local function ups(player)
	return Upgrades.totals(Upgrades.split(player:GetAttribute("Upgrades")))
end

-- Предметы героя из лавки гоблина
local function itemsOf(player)
	local list = {}
	for _, it in ipairs(GC.items) do
		if not it.stack and player:GetAttribute("Item_" .. it.id) then
			table.insert(list, it)
		end
	end
	return list
end

-- Настройки навыка игрока и ранг (0 — закрыт или не выбран вариант)
local function skillOf(player, slot)
	local v = variantOf(player, slot)
	if not v then
		return nil, 0
	end
	local rank = Levels.rank(slot, levelOf(player))
	return Levels.skill(classOf(player), slot, v), rank, v
end

local function charParts(player)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 then
		return character, hum, root
	end
	return nil
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Где стоит герой: от этого зависит, подняты ли его ворота для взрывов и скелетов. Живого хозяина нет —
-- точка вдали от всех ворот: иначе Sight берёт за героя сам взрыв или скелета (отчёт dot 362)
local NOWHERE = Vector3.new(1e6, 0, 1e6)
local function heroAt(player)
	local _, _, root = charParts(player)
	return root and root.Position or NOWHERE
end

------------------------------------------------------------------
-- Эффекты: простые светящиеся детали, которые тают сами
------------------------------------------------------------------
local function fxPart(size, cf, color, life, shape, fadeTo)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.35
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Parent = fxFolder
	TweenService:Create(p, TweenInfo.new(life), { Transparency = fadeTo or 1 }):Play()
	Debris:AddItem(p, life)
	return p
end

-- Подпись детали для клиента: какая это способность и чья. По ней SkillAction рисует постановку вместо детали.
local function tagFx(part, tag, player, attrs)
	if part then
		part:SetAttribute("Fx", tag)
		part:SetAttribute("FxOwner", player.UserId)
		for name, value in pairs(attrs or {}) do
			part:SetAttribute(name, value)
		end
	end
end

-- Пол под точкой на том же этаже (под крышей и мостом — внутри, а не на них)
local function floorY(pos)
	return Sight.floorY(pos) or pos.Y - 3
end

local function ringFx(center, radius, color, life)
	local y = floorY(center) + 0.2
	return fxPart(Vector3.new(0.3, radius * 2, radius * 2), CFrame.new(center.X, y, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		color, life or 0.6, Enum.PartType.Cylinder)
end

local function boltFx(from, to, color, life)
	local d = to - from
	if d.Magnitude < 0.1 then
		return
	end
	return fxPart(Vector3.new(0.5, 0.5, d.Magnitude), CFrame.lookAt(from + d / 2, to), color, life or 0.3)
end

local function classColor(player)
	local c = HC[classOf(player)].color
	return Color3.fromRGB(c[1], c[2], c[3])
end


------------------------------------------------------------------
-- Урон навыками
------------------------------------------------------------------
-- Кинжал теней: первый урон по новому врагу двойной, ударом или способностью. Удар оружием по солдату берёт
-- только эту прибавку: пассивы и метки для него не действуют, а подпись вещи обещает любого врага (отчёт dot 375)
function Skills.firstHit(player, model)
	local s = stOf(player)
	local mult = 1
	if not s.seen[model] then
		s.seen[model] = true
		for _, it in ipairs(itemsOf(player)) do
			if it.firstHit then
				mult *= it.firstHit.mult
			end
		end
	end
	return mult
end

-- Модификаторы урона героя по существу: пассивы и метки. Работают и для меча, и для навыков.
-- Второй ответ — сработал ли крит «Удачи»: цифра урона показывает его крупно.
function Skills.modifyOutgoing(player, model, amount, fromPos)
	local c = getT(model)
	if not c then
		return amount
	end
	local cls = classOf(player)
	local s = stOf(player)
	local lucky = false
	local e, eRank = skillOf(player, "E")
	if cls == "rogue" and e and eRank > 0 then
		if variantOf(player, "E") == "A" then
			-- удар в спину: герой позади существа
			local look = flat(c.root.CFrame.LookVector)
			local toHero = flat(fromPos - c.root.Position)
			if look.Magnitude > 0 and toHero.Magnitude > 0 and look.Unit:Dot(toHero.Unit) < -0.3 then
				amount *= e.mult
			end
		elseif e.chance and math.random() < e.chance then
			-- крит только у «Удачи»; у «Лёгких ног» шанса нет (раньше каждый удар падал с ошибкой)
			amount *= e.mult
			lucky = true
		end
	end
	if cls == "necro" and e and eRank > 0 and variantOf(player, "E") == "A" then
		local _, _, root = charParts(player)
		if root and flat(c.root.Position - root.Position).Magnitude <= e.radius then
			amount *= e.mult
		end
	end
	if s.mark == model and now() < (s.markUntil or 0) then
		amount *= HC.rogue.W.C.mult
	end
	return amount * Skills.firstHit(player, model), lucky
end

local hitCreep, blast, echoHit -- ниже

-- Сила способности растёт только с её рангом (решение ilias: уровень героя качает здоровье и
-- обычную атаку, а способности — только их прокачка). База — удар меча на том уровне, где
-- способность получила текущий ранг: между рангами урон способности не растёт.
local function skillBase(player, slot)
	local ranks = HC.ranks[slot]
	if not ranks then
		return deps.swordHit(player)
	end
	local rank = math.max(1, Levels.rank(slot, levelOf(player)))
	return Levels.swordDamage(ranks[math.min(rank, #ranks)] or 1)
end

-- После удара мечом: яд, лечение от метки, Чародейский клинок
-- first — первая цель этого взмаха: «каждый третий удар» считает взмахи, а не задетых врагов (отчёт dot 199)
function Skills.afterSwordHit(player, model, dealt, first)
	local s = stOf(player)
	local e = skillOf(player, "E")
	if classOf(player) == "mage" and variantOf(player, "E") == "C" and e and first then
		s.swordHits += 1
		local c = getT(model)
		if c and s.swordHits % e.every == 0 then
			ringFx(c.root.Position, e.radius, Color3.fromRGB(150, 160, 255), 0.35)
			for _, m in ipairs(near(player, c.root.Position, e.radius)) do
				blast(player, m, e.hits, c.root.Position, nil)
			end
		end
	end
	if s.poisonCharges > 0 then
		s.poisonCharges -= 1
		local w, rank = skillOf(player, "W")
		if w and w.poisonHits then
			table.insert(s.poisons, {
				model = model,
				dps = Levels.byRank(w.poisonHits, rank) * skillBase(player, "W") * (player:GetAttribute("SkillPower") or 1) * (1 + (ups(player).power.W or 0)),
				untilT = now() + w.poisonTime,
			})
		end
	end
	if s.mark == model and now() < (s.markUntil or 0) then
		deps.heal(player, dealt * HC.rogue.W.C.heal)
	end
end

-- Урон навыком по одному существу: сила класса, предметы, карточка «Мощь», резонанс, пассивы.
-- slot — какая способность бьёт ("Q"/"W"), nil — предмет или пассивка. Возвращает нанесённый урон.
-- hero — где стоит герой, если fromPos не его место (см. blast)
-- landed — куда рывок приземлил героя: цель под ударом, если видна хоть оттуда, хоть от старта. С крыши
-- стоящих внизу закрывает её край (проверка в Studio 27.12)
function hitCreep(player, model, hits, fromPos, knock, mult, slot, hero, landed)
	local cls = classOf(player)
	local s = stOf(player)
	slot = slot or s.slotNow
	-- предметы и пассивки (slot = nil) бьют от меча, способности — от своего ранга
	local base = slot and skillBase(player, slot) or deps.swordHit(player)
	local amount = hits * base * (mult or 1) * (player:GetAttribute("SkillPower") or 1)
	if HC[cls].skillMult then
		amount *= HC[cls].skillMult
	end
	if slot then
		local extra = 0
		if slot == "W" then
			for _, it in ipairs(itemsOf(player)) do
				extra += it.powerW or 0 -- Корона затмения
			end
		end
		amount *= 1 + (ups(player).power[slot] or 0) + extra
		if s.slotNow == slot then
			amount *= s.resonance or 1
		end
	end
	local c = getT(model)
	if not c then
		return 0
	end
	-- способность не бьёт сквозь стены и закрытые ворота (взрыв, луч, рывок — от точки, откуда идёт удар)
	local ignore, side = { model, player.Character }, player:GetAttribute("MatchSide")
	if fromPos and not Sight.clear(fromPos, c.root.Position, ignore, side, nil, hero)
		and not (landed and Sight.clear(landed, c.root.Position, ignore, side)) then
		return 0
	end
	local lucky
	amount, lucky = Skills.modifyOutgoing(player, model, amount, fromPos)
	local dir = flat(c.root.Position - fromPos)
	dir = dir.Magnitude > 0.01 and dir.Unit or Vector3.xAxis
	local dealt = dmgT(model, amount, player, dir, knock or "weak", false, { skill = true, noKnock = knock == nil, each = s.form ~= nil })
	if dealt > 0 then
		deps.broadcastHit(player, model, c.root.Position, math.floor(dealt + 0.5), "skill", lucky)
		-- Отток: попадание способностью сокращает перезарядку другой (раз за применение)
		local e, eRank = skillOf(player, "E")
		if cls == "mage" and e and eRank > 0 and variantOf(player, "E") == "A" and slot and not s.echo and s.refundCast ~= s.casts then
			s.refundCast = s.casts
			local other = slot == "Q" and "W" or "Q"
			if s.cd[other] and s.cd[other] > now() then
				s.cd[other] -= e.refund
				player:SetAttribute("CD_" .. other, workspace:GetServerTimeNow() + math.max(0, s.cd[other] - now()))
			end
		end
	end
	return dealt
end

-- Взрыв в стороне от героя: свои ворота для него открыты, только если герой сам у ворот. Иначе взрыв, поставленный
-- к закрытой створке, доставал врага за ней (отчёт dot 349)
function blast(player, model, hits, center, knock, mult, slot)
	return hitCreep(player, model, hits, center, knock, mult, slot, heroAt(player))
end

-- Резонанс мага: каждый третий навык сильнее
local function castMult(player)
	local s = stOf(player)
	local e, eRank = skillOf(player, "E")
	if classOf(player) == "mage" and e and eRank > 0 and variantOf(player, "E") == "B" and s.casts % e.every == 0 then
		return e.mult
	end
	return 1
end

-- Существа на отрезке от from в направлении dir длиной len и шириной width
local function inLine(player, from, dir, len, width, anyHeight)
	local list = {}
	for _, model in ipairs(near(player, from + dir * (len / 2), len / 2 + width, anyHeight)) do
		local c = getT(model)
		local d = flat(c.root.Position - from)
		local along = d:Dot(dir)
		local side = (d - dir * along).Magnitude
		if along >= -1 and along <= len + 1 and side <= width / 2 + 1.5 then
			table.insert(list, model)
		end
	end
	return list
end

------------------------------------------------------------------
-- Призыв копий: ультимейт мага. На сервере копий нет, есть только их места рядом с героем, откуда идёт удар;
-- тела рисует каждый клиент (CloneShow). Звери копий не видят и не бьют.
------------------------------------------------------------------
local function clonesOf(player)
	local s = state[player]
	local cl = s and s.clones
	return cl and now() < cl.untilT and cl or nil
end

-- Каждая копия повторяет действие героя по очереди: act(где копия, доля урона, номер)
local function eachClone(player, act)
	local cl = clonesOf(player)
	if not cl then
		return
	end
	for i = 1, #cl.sk.places do
		task.delay(cl.sk.delay * i, function()
			local _, _, root = charParts(player)
			if root and clonesOf(player) == cl then
				local from = HeroClones.spot(Sight, root.Position, root.CFrame.LookVector, cl.sk.places[i], { player.Character }, player:GetAttribute("MatchSide"))
				act(from, cl.sk.share, i)
			end
		end)
	end
end

-- Заряд посоха копии: летит в первую цель, к остальным идут нити
local function cloneBolt(player, from, points, big)
	if #points > 0 then
		deps.bolt(from + Vector3.new(0, 1.5, 0), points[1], big == true, { table.unpack(points, 2) }, player)
	end
end

-- Достаёт ли заряд копии до цели: дальность посоха, прибавка на место копии сбоку от героя и на его бег за время delay.
-- Без этого после Скачка или переноса копии били цель через полкарты (отчёт dot 383) или с большой высоты (отчёт dot 398)
local function cloneReaches(player, from, at)
	local _, _, root = charParts(player)
	local reach = HC.mage.weapon.reach + (player:GetAttribute("ReachBonus") or 0) + 8
	return root ~= nil and levelWith(from, at) and flat(at - from).Magnitude <= reach + flat(root.Position - from).Magnitude
end

-- Удар копии способностью: доля урона героя, без отскока цели и без «Оттока»
function echoHit(player, model, hits, from, mult, slot)
	local s = stOf(player)
	s.echo = true
	local dealt = hitCreep(player, model, hits, from, nil, mult, slot, heroAt(player))
	s.echo = nil
	return dealt
end

-- Способность задела этих врагов — копии шлют в них по заряду
local function echoBolts(player, models, hits, mult, slot)
	eachClone(player, function(from, share)
		local points = {}
		for _, model in ipairs(models) do
			local c = getT(model)
			local at = c and c.root.Position
			if at and cloneReaches(player, from, at) and echoHit(player, model, hits, from, mult * share, slot) > 0 then
				table.insert(points, at)
			end
		end
		cloneBolt(player, from, points)
	end)
end

-- Обычный удар посоха: struck = { { model, amount } } — кого и с какой силой задел герой. Копии бьют тех же.
function Skills.echoStrike(player, struck, big)
	local side = player:GetAttribute("MatchSide")
	eachClone(player, function(from, share)
		local points = {}
		for _, hit in ipairs(struck) do
			local c = getT(hit.model)
			local at = c and c.root.Position
			if at and cloneReaches(player, from, at) and Sight.clear(from, at, { hit.model, player.Character }, side, nil, heroAt(player)) then
				local d = flat(at - from)
				local dir = d.Magnitude > 0.01 and d.Unit or Vector3.xAxis
				local dealt = dmgT(hit.model, hit.amount * share, player, dir, nil, false, { skill = true, noKnock = true })
				if dealt > 0 then
					table.insert(points, at)
					deps.broadcastHit(player, hit.model, at, math.floor(dealt + 0.5), "skill")
				end
			end
		end
		cloneBolt(player, from, points, big)
	end)
end

------------------------------------------------------------------
-- Скелеты Повелителя мёртвых
------------------------------------------------------------------
local function countSummons(owner)
	local n = 0
	for _, sm in pairs(summons) do
		if sm.owner == owner then
			n += 1
		end
	end
	return n
end

local function spawnSkeleton(owner, position, duration, hits)
	local u = ups(owner)
	if countSummons(owner) >= (u.maxSkeletons or HC.maxSkeletons) then
		return -- у одного героя не больше 6 призванных (с «Ордой» 9)
	end
	hits *= 1 + (u.power.W or 0) -- «Мощь» второй способности: скелеты сильнее (только здесь, один раз)
	for _, it in ipairs(itemsOf(owner)) do
		if it.skeletonTime then
			duration *= it.skeletonTime -- Корона костяного короля
		end
	end
	local model = Instance.new("Model")
	model.Name = "Skeleton"
	local bone = Color3.fromRGB(225, 220, 200)
	local y = floorY(position)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(1.4, 2, 1)
	root.CFrame = CFrame.new(position.X, y + 3, position.Z)
	root.Color = bone
	root.Material = Enum.Material.SmoothPlastic
	root.Parent = model
	local function add(name, size, offset)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = root.CFrame * offset
		p.Color = bone
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.Massless = true
		p.Parent = model
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
	end
	add("Head", Vector3.new(1, 1, 1), CFrame.new(0, 1.5, 0))
	add("LegL", Vector3.new(0.4, 1.8, 0.4), CFrame.new(-0.35, -1.9, 0))
	add("LegR", Vector3.new(0.4, 1.8, 0.4), CFrame.new(0.35, -1.9, 0))
	add("Blade", Vector3.new(0.2, 0.2, 2.2), CFrame.new(0.9, 0, -1))
	local hum = Instance.new("Humanoid")
	hum.HipHeight = 2
	hum.MaxHealth = HC.necro.W.A.hp
	hum.Health = HC.necro.W.A.hp
	hum.WalkSpeed = 18
	hum.DisplayName = "Скелет"
	hum.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("Summon", true)
	TreeTrunks.walker(model)
	model:SetAttribute("Owner", owner.UserId) -- свой скелет: удар и посох хозяина его не выбирают
	model.Parent = fxFolder
	root:SetNetworkOwner(nil)
	summons[model] = { owner = owner, hum = hum, root = root, untilT = now() + duration, nextHit = 0, hits = hits }
	hum.Died:Connect(function()
		summons[model] = nil
		Debris:AddItem(model, 0.5)
		-- Взрывные кости: скелет при гибели бьёт мобов рядом
		local boom = ups(owner).boom
		if boom and owner.Parent then
			ringFx(root.Position, 6, Color3.fromRGB(225, 220, 200), 0.4)
			for _, m in ipairs(near(owner, root.Position, 6)) do
				blast(owner, m, boom, root.Position, "weak", 1, "W")
			end
		end
	end)
	tagFx(ringFx(root.Position, 2.5, Color3.fromRGB(190, 110, 200), 0.5), "necro.W.A", owner)
end

------------------------------------------------------------------
-- Сами навыки. aim — точка, куда целится игрок (мышь или взгляд).
------------------------------------------------------------------
local Cast = {}

-- Умению нет места: подпись над героем и отказ. Мана и перезарядка не тратятся, герой не двигается.
local function noRoom(player, root, text)
	deps.notify(player, root.Position + Vector3.new(0, 3, 0), text)
	return false
end

local WALL_ROOM = 2.8 -- от центра героя до центра костяной стены: полстены 0,8 и полгероя с запасом

-- Место для скелета в 3 стадах от героя, но не за стеной и не в ней. В нужной стороне тесно — ищем рядом
-- по кругу, иначе скелет вставал герою на голову; тесно везде — берём самое просторное место.
local function besideHero(player, root, dir)
	local best, bestD = root.Position, -1
	for _, turn in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
		local at = Sight.reach(root.Position, root.Position + CFrame.Angles(0, math.rad(turn), 0) * dir * 3,
			{ player.Character }, player:GetAttribute("MatchSide"), 1)
		local d = flat(at - root.Position).Magnitude
		if d >= 2.2 then
			return at
		elseif d > bestD then
			best, bestD = at, d
		end
	end
	return best
end

Cast.mage = {
	Q = function(player, sk, rank, v, root, aim)
		if v == "A" then
			-- Скачок к точке прицела (мышь; на телефоне — вперёд), не дальше distance.
			-- На месте приземления вспышка бьёт и отталкивает всех рядом: им можно ворваться в стаю
			-- и сбить замахи, а можно уйти от удара голема или разбега кабана.
			local from = root.Position
			local look = flat(root.CFrame.LookVector).Unit
			local len = sk.distance
			if typeof(aim) == "Vector3" then
				local d = flat(aim - from)
				if d.Magnitude > 2 then
					look = d.Unit
					len = math.min(sk.distance, d.Magnitude)
				end
			end
			-- скачок останавливается перед стеной, а не переносит сквозь неё
			local to = Sight.reach(from, from + look * len, { player.Character }, player:GetAttribute("MatchSide"))
			local landing = Sight.landing(from, to, { player.Character })
			if not landing then
				return noRoom(player, root, "нет места для скачка")
			end
			player.Character:PivotTo(CFrame.lookAt(landing, landing + look))
			deps.stopPush(player)
			tagFx(ringFx(landing, sk.burstRadius, classColor(player), 0.45), "mage.Q.A", player, { FxFrom = from })
			local victims = near(player, landing, sk.burstRadius)
			for _, model in ipairs(victims) do
				hitCreep(player, model, Levels.byRank(sk.burst, rank), landing, "medium")
			end
			echoBolts(player, victims, Levels.byRank(sk.burst, rank), stOf(player).resonance or 1, "Q")
		else
			local s = stOf(player)
			s.shield = Levels.byRank(sk.shieldHits, rank) * skillBase(player, "Q") * (HC.mage.skillMult or 1) * (1 + (ups(player).power.Q or 0)) -- «Мощь» крепче щит
			s.shieldUntil = now() + sk.duration
			local bubble = fxPart(Vector3.new(7, 7, 7), root.CFrame, Color3.fromRGB(140, 170, 255), sk.duration, Enum.PartType.Ball, 1)
			tagFx(bubble, "hidden", player) -- кокон щита рисует SkillShow вокруг героя
			local weld = Instance.new("WeldConstraint")
			bubble.Anchored = false
			bubble.Massless = true
			weld.Part0 = root
			weld.Part1 = bubble
			weld.Parent = bubble
		end
		return true
	end,
	W = function(player, sk, rank, v, root, aim)
		local mult = 1
		local u = ups(player)
		if v == "C" then
			-- Мистическое затмение: шары сами бьют ближайших мобов
			local s = stOf(player)
			local orbs = u.orbs or sk.orbs
			s.eclipse = { untilT = now() + sk.duration, orbs = {}, hits = Levels.byRank(sk.hits, rank), radius = u.radius or sk.radius, sk = sk }
			-- шары выходят равномерно по кругу перезарядки: 4 шара — на треть больше выстрелов, чем 3
			local spacing = math.min(sk.every, sk.recharge / orbs)
			for i = 1, orbs do
				s.eclipse.orbs[i] = now() + (i - 1) * spacing
			end
			tagFx(ringFx(root.Position, s.eclipse.radius, Color3.fromRGB(120, 140, 255), 1), "hidden", player)
			return true
		end
		local hits = Levels.byRank(sk.hits, rank)
		local resonance = stOf(player).resonance or 1 -- копии повторяют способность позже, когда её множитель уже снят
		if v == "A" then
			-- from — кто колдует: сам герой или его копия, у которой воронка меньше на вид и встаёт рядом с воронкой героя
			local function warp(from, target, tag, hit)
				local d = flat(target - from)
				if d.Magnitude > sk.range then
					d = d.Unit * sk.range
				end
				-- взрыв не ставится за стену: центр не дальше первой преграды на пути от героя
				local center = Sight.reach(from, from + d, { player.Character }, player:GetAttribute("MatchSide"), 1)
				tagFx(ringFx(center, sk.radius, Color3.fromRGB(150, 120, 255), 0.7), tag, player, { FxFrom = from })
				for _, model in ipairs(near(player, center, sk.radius)) do
					hit(model, center)
				end
			end
			warp(root.Position, aim, "mage.W.A", function(model, center)
				if blast(player, model, hits, center, nil, mult) > 0 then
					Creeps.slow(model, 1 - sk.slow, sk.slowTime * (u.slowTime or 1))
				end
			end)
			eachClone(player, function(from, share, i)
				local turn = math.rad(120 * i)
				warp(from, aim + Vector3.new(math.cos(turn), 0, math.sin(turn)) * (sk.radius * 0.35), "mage.W.A.clone", function(model, center)
					echoHit(player, model, hits, center, resonance * share, "W")
				end)
			end)
		else
			local dir = flat(aim - root.Position)
			dir = dir.Magnitude > 0.1 and dir.Unit or flat(root.CFrame.LookVector).Unit
			local function arrow(from, dir, tag, hit)
				-- луч на вид кончается у стены, как и его урон
				tagFx(boltFx(from, Sight.shotEnd(from, from + dir * sk.length, { player.Character }, player:GetAttribute("MatchSide")), Color3.fromRGB(170, 200, 255), 0.4), tag, player)
				for _, model in ipairs(inLine(player, from, dir, sk.length, sk.width)) do
					hit(model)
				end
			end
			local focus, focusD = aim, math.huge -- куда целят копии: в первого, кого задел герой, иначе в точку прицела
			arrow(root.Position, dir, "mage.W.B", function(model)
				local at = getT(model).root.Position
				local d = flat(at - root.Position).Magnitude
				if d < focusD then
					focus, focusD = at, d
				end
				hitCreep(player, model, hits, root.Position, "weak", mult)
			end)
			eachClone(player, function(from, share)
				local d = flat(focus - from)
				arrow(from, d.Magnitude > 3 and d.Unit or dir, "mage.W.B.clone", function(model)
					echoHit(player, model, hits, from, resonance * share, "W")
				end)
			end)
		end
		return true
	end,
	R = function(player, sk, rank, v, root, aim)
		if v == "B" then
			return Cast.mage.form(player, sk, root)
		end
		stOf(player).clones = { sk = sk, untilT = now() + sk.duration }
		player:SetAttribute("ClonesUntil", workspace:GetServerTimeNow() + sk.duration)
		return true
	end,
	form = function(player, sk, root)
		local ends = workspace:GetServerTimeNow() + sk.duration
		stOf(player).form = { sk = sk, start = now(), untilT = now() + sk.duration, energy = 0, cd = {} }
		player:SetAttribute("FormEnergy", 0)
		player:SetAttribute("FormUntil", ends)
		player:SetAttribute("HasteMult", sk.speed)
		player:SetAttribute("HasteUntil", ends)
		deps.stopPush(player)
		return true
	end,
}

------------------------------------------------------------------
-- Арумагус: облик мага со своими способностями. Урон считается от удара посоха, поэтому растёт с уровнем героя.
------------------------------------------------------------------
local function charge(player, form, amount)
	form.energy = math.min(1, form.energy + amount)
	player:SetAttribute("FormEnergy", form.energy)
end

local function endForm(player)
	local s = stOf(player)
	s.form = nil
	for _, name in ipairs({ "FormUntil", "FormEnergy", "BeamUntil", "DrainUntil", "CD_FormQ", "CD_FormW", "HasteUntil", "HasteMult" }) do
		player:SetAttribute(name, nil)
	end
end

function Skills.inForm(player)
	local s = state[player]
	return s ~= nil and s.form ~= nil
end

-- Удар в облике — луч сквозь всех на прямой. true — удар забрал облик, посох не бьёт. Лиходей в танце руками не бьёт
function Skills.beam(player, root, look)
	if stOf(player).dance then
		return true
	end
	local form = stOf(player).form
	if not form then
		return false
	end
	if form.burstAt then
		return true -- герой уже сжимается перед взрывом
	end
	local beam = form.sk.form.beam
	player:SetAttribute("BeamUntil", workspace:GetServerTimeNow() + Config.Hero.light.time + 0.2)
	for _, model in ipairs(inLine(player, root.Position, look, beam.length, beam.width)) do
		if hitCreep(player, model, beam.hits, root.Position) > 0 then
			charge(player, form, beam.energy)
		end
	end
	return true
end

-- Сжатие: всех рядом рывком тянет к герою, через delay он взрывается (formTick)
local function collapse(player, form, root)
	local R = form.sk.form.R
	form.burstAt = now() + R.delay
	form.drain = nil
	player:SetAttribute("BeamUntil", nil)
	player:SetAttribute("DrainUntil", nil)
	tagFx(ringFx(root.Position, R.radius, classColor(player), R.delay), "mage.R.B.pull", player, { FxTime = R.delay })
	local ignore, side = player.Character, player:GetAttribute("MatchSide")
	for _, model in ipairs(near(player, root.Position, R.radius)) do
		local at = getT(model).root.Position
		local d = flat(root.Position - at)
		if d.Magnitude > 2 and Sight.clear(root.Position, at, { model, ignore }, side) then
			dmgT(model, R.pull * deps.swordHit(player) * (HC.mage.skillMult or 1), player, d.Unit, d.Magnitude > 7 and "strong" or "medium", false, { skill = true, each = true })
		end
	end
end

local function useForm(player, slot, root)
	local form = stOf(player).form
	local sk = form.sk.form[slot]
	local t = now()
	if form.burstAt then
		return
	end
	if slot == "R" then
		if t >= form.start + sk.after then
			collapse(player, form, root)
		end
		return
	end
	if t < (form.cd[slot] or 0) then
		return
	end
	local cd = sk.cooldown * (player:GetAttribute("CdMult") or 1)
	form.cd[slot] = t + cd
	player:SetAttribute("CD_Form" .. slot, workspace:GetServerTimeNow() + cd)
	if slot == "Q" then
		tagFx(ringFx(root.Position, sk.radius, classColor(player), 0.5), "mage.R.B.nova", player)
		for _, model in ipairs(near(player, root.Position, sk.radius)) do
			if hitCreep(player, model, sk.hits, root.Position, "strong") > 0 then
				charge(player, form, sk.energy)
			end
		end
	else
		form.drain = { untilT = t + sk.duration, next = t }
		player:SetAttribute("DrainUntil", workspace:GetServerTimeNow() + sk.duration)
	end
end

-- Обрывает Выкачивание. Перенос зовёт сразу: в уже загруженном месте он кончается раньше, чем formTick увидит отметку
-- Teleporting (отчёт dot 398)
function Skills.stopDrain(player)
	local s = state[player]
	if s and s.form and s.form.drain then
		s.form.drain = nil
		player:SetAttribute("DrainUntil", nil)
	end
end

local function formTick(player, s, t)
	local form = s.form
	local _, hum, root = charParts(player)
	if not root then
		endForm(player) -- погиб: облик гаснет без взрыва
		return
	end
	-- сел за пушку, переносится или схвачен: руки заняты, Выкачивание обрывается (отчёт dot 386)
	if form.drain and (player:GetAttribute("Gunner") ~= nil or player:GetAttribute("Teleporting") or player:GetAttribute("Held")) then
		Skills.stopDrain(player)
	end
	local drain, W, R = form.drain, form.sk.form.W, form.sk.form.R
	if drain and t >= drain.next then
		drain.next += W.every
		local dealt, drawn = 0, 0
		for _, model in ipairs(near(player, root.Position, W.radius)) do
			local at = getT(model).root.Position
			local got = hitCreep(player, model, W.hits, root.Position)
			if got > 0 then
				dealt += got
				charge(player, form, W.energy)
				if drawn < 8 then
					drawn += 1
					tagFx(boltFx(at, root.Position, classColor(player), 0.5), "mage.R.B.drain", player)
				end
			end
		end
		deps.heal(player, math.min(dealt * W.heal, hum.MaxHealth * W.healMax))
	end
	if drain and drain.next >= drain.untilT then
		form.drain = nil
	end
	if form.burstAt then
		if t >= form.burstAt then
			local power = form.energy
			tagFx(ringFx(root.Position, R.radius, classColor(player), 0.6), "mage.R.B.boom", player, { FxPower = power })
			for _, model in ipairs(near(player, root.Position, R.radius)) do
				hitCreep(player, model, R.hits[1] + (R.hits[2] - R.hits[1]) * power, root.Position, "strong")
			end
			endForm(player)
		end
	elseif t >= form.untilT - R.delay then
		collapse(player, form, root) -- время вышло: облик всегда кончается взрывом
	end
end

Cast.rogue = {
	Q = function(player, sk, rank, v, root, aim)
		if v == "A" then
			-- рывок по прицелу, как Скачок мага (на телефоне — вперёд); длина всегда полная: бьёт всех на линии
			local look = flat(root.CFrame.LookVector).Unit
			local from = root.Position
			if typeof(aim) == "Vector3" and flat(aim - from).Magnitude > 2 then
				look = flat(aim - from).Unit
			end
			-- рывок упирается в первую стену
			local to = Sight.reach(from, from + look * sk.distance, { player.Character }, player:GetAttribute("MatchSide"))
			local landing = Sight.landing(from, to, { player.Character })
			if not landing then
				return noRoom(player, root, "нет места для рывка")
			end
			-- бьёт по тому пути, который и правда пролетел: рывок могли укоротить (отчёт dot 136)
			local len = math.max(1, flat(landing - from).Magnitude)
			local victims = inLine(player, from, look, len, sk.width, true)
			tagFx(boltFx(from, landing, Color3.fromRGB(140, 240, 140), 0.25), "rogue.Q.A", player)
			player.Character:PivotTo(CFrame.lookAt(landing, landing + look))
			deps.stopPush(player)
			stOf(player).dashKillWindow = now() + 1
			for _, model in ipairs(victims) do
				-- высоту сравниваем с самим путём над целью: с крыши рывок ранит у приземления, но не под стартом (отчёт dot 363)
				local c = getT(model)
				local part = c and math.clamp(flat(c.root.Position - from):Dot(look) / len, 0, 1)
				if c and levelWith(from + (landing - from) * part, c.root.Position) then
					hitCreep(player, model, Levels.byRank(sk.hits, rank), from, "medium", nil, nil, nil, landing)
				end
			end
		else
			local s = stOf(player)
			s.smoke = { pos = root.Position, untilT = now() + sk.duration, radius = sk.radius, miss = sk.miss }
			local cloud = fxPart(Vector3.new(sk.radius * 2, sk.radius, sk.radius * 2), CFrame.new(root.Position),
				Color3.fromRGB(90, 90, 100), sk.duration, Enum.PartType.Ball, 1)
			tagFx(cloud, "rogue.Q.B", player, { FxTime = sk.duration })
			cloud.Material = Enum.Material.SmoothPlastic
			cloud.Transparency = 0.3
		end
		return true
	end,
	W = function(player, sk, rank, v, root, aim)
		if v == "C" then
			return Cast.rogue.mark(player, sk, rank, v, root, aim)
		end
		if v == "A" then
			stOf(player).poisonCharges = ups(player).poisonCharges or sk.charges
			deps.notify(player, root.Position + Vector3.new(0, 3, 0), "клинок отравлен")
		else
			local look = flat(root.CFrame.LookVector).Unit
			tagFx(fxPart(Vector3.new(sk.range * 1.6, 0.3, sk.range), root.CFrame * CFrame.new(0, -2.5, -sk.range / 2),
				Color3.fromRGB(140, 240, 140), 0.3), "hidden", player)
			for _, model in ipairs(near(player, root.Position, sk.range)) do
				local c = getT(model)
				local d = flat(c.root.Position - root.Position)
				if d.Magnitude < 2 or look:Dot(d.Unit) > 0.4 then
					if hitCreep(player, model, Levels.byRank(sk.hits, rank), root.Position, "strong") > 0 then
						Creeps.stun(model, Levels.byRank(sk.stun, rank))
					end
				end
			end
		end
		return true
	end,
	mark = function(player, sk, rank, v, root, aim)
		-- сначала мобы: по солдату метка не лечит и мечу не помогает, она уходила впустую на гиганта рядом (отчёт dot 377)
		local best, bestHp, bestBeast = nil, -1, false
		for _, model in ipairs(near(player, root.Position, sk.radius)) do
			local hp, beast = getT(model).hum.Health, Creeps.get(model) ~= nil
			if (beast and not bestBeast) or (beast == bestBeast and hp > bestHp) then
				best, bestHp, bestBeast = model, hp, beast
			end
		end
		if not best then
			return false
		end
		local s = stOf(player)
		local u = ups(player)
		s.mark = best
		s.markUntil = now() + (u.markTime or sk.duration)
		player:SetAttribute("MarkUntil", workspace:GetServerTimeNow() + (u.markTime or sk.duration)) -- срок прицела на экране
		if u.markSpeed then
			player:SetAttribute("HasteMult", 1 + u.markSpeed)
			player:SetAttribute("HasteUntil", workspace:GetServerTimeNow() + (u.markTime or sk.duration)) -- Охота
		end
		deps.broadcastHit(player, best, getT(best).root.Position, 0, "mark")
		return true
	end,
}

Cast.necro = {
	Q = function(player, sk, rank, v, root, aim)
		if v == "A" then
			-- Костяная стена
			local look = flat(root.CFrame.LookVector).Unit
			-- у самой стены или закрытых ворот стена костей встаёт перед преградой, а не внутри неё
			local center = Sight.reach(root.Position, root.Position + look * 6, { player.Character }, player:GetAttribute("MatchSide"), 1)
			-- вплотную к колонне стене встать негде: на самом герое она зажимала и выбрасывала его (Studio 22.12)
			if flat(center - root.Position).Magnitude < WALL_ROOM then
				return noRoom(player, root, "слишком тесно для стены")
			end
			local y = floorY(center)
			local wall = Instance.new("Part")
			wall.Name = "BoneWall"
			wall.Anchored = true
			wall.Size = Vector3.new(sk.length * (ups(player).wallMult or 1), 6, 1.6)
			wall.CFrame = CFrame.lookAt(Vector3.new(center.X, y + 3, center.Z), Vector3.new(center.X, y + 3, center.Z) + look)
			wall.Color = Color3.fromRGB(225, 220, 200)
			wall.Material = Enum.Material.Slate
			tagFx(wall, "necro.Q.A", player)
			wall.Parent = fxFolder
			Debris:AddItem(wall, sk.duration)
		else
			-- Хватка мёртвых
			local held = {} -- под кем рисовать руки: клиент не знает, кого хватка достала, а кто за стеной. Солдат она не держит
			for _, model in ipairs(near(player, root.Position, sk.radius)) do
				local c = getT(model)
				-- хватка не тянется сквозь стену
				if c and Sight.clear(root.Position, c.root.Position, { model, player.Character }, player:GetAttribute("MatchSide")) then
					Creeps.stun(model, Levels.byRank(sk.root, rank))
					local at = c.root.Position
					if #held < 6 and Creeps.get(model) then
						table.insert(held, string.format("%.1f,%.1f,%.1f", at.X, at.Y, at.Z))
					end
				end
			end
			tagFx(ringFx(root.Position, sk.radius, Color3.fromRGB(120, 200, 120), 0.8), "necro.Q.B", player, { FxTime = Levels.byRank(sk.root, rank), FxSpots = table.concat(held, ";") })
		end
		return true
	end,
	W = function(player, sk, rank, v, root, aim)
		if v == "A" then
			local n = Levels.byRank(sk.count, rank)
			for i = 1, n do
				local a = (i / n) * math.pi * 2
				local at = besideHero(player, root, Vector3.new(math.cos(a), 0, math.sin(a)))
				spawnSkeleton(player, at, sk.duration, HC.necro.W.A.hits)
			end
		elseif v == "B" then
			local best, bestD = nil, math.huge
			for _, model in ipairs(near(player, root.Position, sk.range)) do
				local d = (getT(model).root.Position - root.Position).Magnitude
				if d < bestD then
					best, bestD = model, d
				end
			end
			if not best then
				return false
			end
			stOf(player).tether = { model = best, reach = sk.range + sk.leash, untilT = now() + sk.duration, next = now(), perTick = Levels.byRank(sk.hitsPerSec, rank) * 0.5 }
		else
			-- Армия павших: встают те, кто погиб рядом за последние 10 с, и те, кто погибнет в ближайшие 10 с
			local s = stOf(player)
			s.army = { untilT = now() + sk.window, raised = 0, sk = sk, center = root.Position }
			tagFx(ringFx(root.Position, sk.radius, Color3.fromRGB(190, 110, 200), 1), "necro.W.C", player)
			for _, d in ipairs(recentDeaths) do
				if now() - d.time <= sk.window and flat(d.pos - root.Position).Magnitude <= sk.radius and s.army.raised < sk.max then
					s.army.raised += 1
					spawnSkeleton(player, d.pos, sk.duration, HC.necro.W.A.hits)
				end
			end
		end
		return true
	end,
}

------------------------------------------------------------------
-- Танец теней: ультимейт Лиходея. Герой невидим и неуязвим, ходит быстрее, а бьют за него тени (рисует UltShow).
------------------------------------------------------------------
Cast.rogue.R = function(player, sk, rank, v, root, aim)
	local seen = false
	for _, model in ipairs(near(player, root.Position, sk.radius)) do
		seen = seen or Sight.clear(root.Position, getT(model).root.Position, { model, player.Character }, player:GetAttribute("MatchSide"))
	end
	if not seen then
		return noRoom(player, root, "рядом нет врагов")
	end
	local time = sk.wait + sk.strikes * sk.beat
	local ends = workspace:GetServerTimeNow() + time
	local s = stOf(player)
	s.dance = { sk = sk, next = now() + sk.wait, n = 0, count = {}, last = root.Position }
	s.invulnUntil = math.max(s.invulnUntil or 0, now() + time + 0.4) -- вышел из тени: мгновение, чтобы осмотреться
	player:SetAttribute("DanceUntil", ends)
	player:SetAttribute("HasteMult", sk.speed)
	player:SetAttribute("HasteUntil", ends)
	deps.stopPush(player)
	tagFx(ringFx(root.Position, sk.radius, classColor(player), 0.5), "rogue.R.A", player, { FxTime = time })
	return true
end

local function endDance(player)
	stOf(player).dance = nil
	player:SetAttribute("DanceUntil", nil)
end

local function danceTick(player, s, t)
	local dance, sk = s.dance, s.dance.sk
	local _, _, root = charParts(player)
	if not root then
		endDance(player)
		return
	end
	while s.dance and t >= dance.next do
		dance.next += sk.beat
		if dance.n >= sk.strikes then
			-- все раны вспыхивают разом; кто успел уйти далеко или за стену, тех не достанет (отчёт dot 409)
			for model in pairs(dance.count) do
				local c = getT(model)
				local at = c and c.root.Position
				if at and levelWith(root.Position, at) and flat(at - root.Position).Magnitude <= sk.radius * 1.5 and hitCreep(player, model, sk.finish, root.Position, "strong") > 0 then
					tagFx(ringFx(at, 3, classColor(player), 0.4), "rogue.R.A.burst", player)
				end
			end
			tagFx(ringFx(root.Position, 5, classColor(player), 0.4), "rogue.R.A.end", player)
			endDance(player)
			return
		end
		dance.n += 1
		-- кого били реже, тот и следующий; поровну — кто ближе
		local list = {}
		for _, model in ipairs(near(player, root.Position, sk.radius)) do
			local at = getT(model).root.Position
			if Sight.clear(root.Position, at, { model, player.Character }, player:GetAttribute("MatchSide")) then
				table.insert(list, { model = model, at = at, key = (dance.count[model] or 0) * 1000 + (at - root.Position).Magnitude })
			end
		end
		table.sort(list, function(a, b)
			return a.key < b.key
		end)
		for i = 1, math.min(sk.targets, #list) do
			local e = list[i]
			if hitCreep(player, e.model, sk.hits, root.Position) > 0 then
				dance.count[e.model] = (dance.count[e.model] or 0) + 1
				if i == 1 and (e.at - dance.last).Magnitude > 0.5 then
					-- тень несётся от прошлой жертвы к новой
					tagFx(boltFx(dance.last, e.at, classColor(player), 0.3), "rogue.R.A.hit", player, { FxFrom = dance.last, FxCount = dance.n })
					dance.last = e.at
				else
					tagFx(ringFx(e.at, 2, classColor(player), 0.3), "rogue.R.A.cut", player, { FxCount = dance.n + 1 })
				end
			end
		end
	end
end

------------------------------------------------------------------
-- Костяной исполин: ультимейт Повелителя мёртвых. На сервере это невидимая деталь BoneGiant: сервер решает, где исполин
-- и что делает (атрибуты Act и ActAt), тело с движениями рисует каждый игрок у себя (UltShow). Ранить его нельзя.
------------------------------------------------------------------
local giants = {} -- [игрок] = { part, pos, look, sk, untilT, act, actAt, hitAt, swing }

local function dropGiant(player)
	local g = giants[player]
	if g then
		giants[player] = nil
		g.part:Destroy()
	end
end

local function giantAct(g, name, t)
	g.act, g.actAt = name, t
	g.part:SetAttribute("Act", name)
	g.part:SetAttribute("ActAt", workspace:GetServerTimeNow())
end

Cast.necro.R = function(player, sk, rank, v, root, aim)
	dropGiant(player)
	local look = flat(root.CFrame.LookVector).Unit
	local side = player:GetAttribute("MatchSide")
	local at = Sight.reach(root.Position, root.Position + look * sk.ahead, { player.Character }, side, 2)
	local pos = Vector3.new(at.X, floorY(at), at.Z)
	local part = Instance.new("Part")
	part.Name = "BoneGiant"
	part.Size = Vector3.new(1, 1, 1)
	part.Transparency = 1
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.CFrame = CFrame.lookAt(pos, pos + look)
	part:SetAttribute("Owner", player.UserId)
	local g = { part = part, pos = pos, look = look, sk = sk, untilT = now() + sk.rise + sk.duration, swing = 0 }
	giants[player] = g
	giantAct(g, "Rise", now())
	tagFx(ringFx(pos + Vector3.new(0, 3, 0), 7, classColor(player), 1), "necro.R.A", player, { FxTime = sk.rise })
	part.Parent = fxFolder
	return true
end

local function giantTick(player, g, t, step)
	local sk = g.sk
	local _, _, root = charParts(player)
	local passed = t - g.actAt
	if g.act == "Sink" then
		if passed >= sk.sink then
			dropGiant(player)
		end
		return
	elseif not root or flat(root.Position - g.pos).Magnitude > sk.leash * 2 then
		giantAct(g, "Sink", t) -- хозяин погиб или перенёсся на другой конец карты: начатый удар не доводит
		return
	elseif g.act == "Rise" then
		if passed < sk.rise then
			return
		end
	elseif g.act == "Slam" or g.act == "Sweep" then
		local move = g.act == "Slam" and sk.slam or sk.sweep
		if g.hitAt and passed >= move.at then
			g.hitAt = nil
			local chest = g.pos + Vector3.new(0, 3, 0)
			local center = chest + g.look * move.ahead
			for _, model in ipairs(near(player, center, move.radius)) do
				local c = getT(model)
				local d = flat(c.root.Position - chest)
				if g.act == "Slam" or d.Magnitude < 3 or g.look:Dot(d.Unit) > 0 then
					if hitCreep(player, model, move.hits, chest, "strong", nil, nil, heroAt(player)) > 0 and move.stun then
						Creeps.stun(model, move.stun)
					end
				end
			end
		end
		if passed < move.time + sk.rest then
			return
		end
	end
	if t >= g.untilT then
		giantAct(g, "Sink", t)
		return
	end
	-- к ближайшему врагу, а без врагов за хозяином
	local chest = g.pos + Vector3.new(0, 3, 0)
	local side = player:GetAttribute("MatchSide")
	local goal, best, stop = nil, math.huge, sk.reach
	for _, model in ipairs(near(player, chest, sk.sight)) do
		local at = getT(model).root.Position
		local d = flat(at - g.pos).Magnitude
		if d < best and flat(at - root.Position).Magnitude <= sk.leash and Sight.clear(chest, at, { model, player.Character }, side, nil, root.Position) then
			goal, best = at, d
		end
	end
	if goal and best <= sk.reach then
		if best > 0.5 then
			g.look = flat(goal - g.pos).Unit
		end
		g.part.CFrame = CFrame.lookAt(g.pos, g.pos + g.look)
		g.swing += 1
		g.hitAt = true
		giantAct(g, g.swing % 2 == 1 and "Slam" or "Sweep", t)
		return
	end
	if not goal then
		goal, stop = root.Position, 9
	end
	local d = flat(goal - g.pos)
	if d.Magnitude <= stop then
		if g.act ~= "Idle" then
			giantAct(g, "Idle", t)
		end
		return
	end
	local want = d.Unit
	local turned = g.look:Lerp(want, math.min(1, step * 5))
	g.look = turned.Magnitude > 0.05 and flat(turned).Unit or want
	local go = math.min(sk.speed * step, d.Magnitude - stop + 0.1)
	local to = Sight.reach(chest, chest + want * go, { player.Character }, side, 2)
	if flat(to - chest).Magnitude < go * 0.2 then
		if g.act ~= "Idle" then
			giantAct(g, "Idle", t) -- упёрся в стену: ждёт, пока путь откроется
		end
		g.part.CFrame = CFrame.lookAt(g.pos, g.pos + g.look)
		return
	end
	g.pos = Vector3.new(to.X, floorY(to), to.Z)
	g.part.CFrame = CFrame.lookAt(g.pos, g.pos + g.look)
	if g.act ~= "Walk" then
		giantAct(g, "Walk", t)
	end
end

------------------------------------------------------------------
-- Вход: выбор варианта и применение навыка
------------------------------------------------------------------
-- Новый уровень: если способность не ждёт выбора, а карточек положено больше, чем взято, — предложить три.
-- Карточки висят, пока герой не возьмёт одну; бой при этом не останавливается.
function Skills.offerCards(player)
	if player:GetAttribute("Cards") then
		return
	end
	local taken = Upgrades.split(player:GetAttribute("Upgrades"))
	if #taken >= Upgrades.earned(levelOf(player)) then
		return
	end
	local skills = { Q = variantOf(player, "Q"), W = variantOf(player, "W"), E = variantOf(player, "E") }
	local offer = Upgrades.offer(classOf(player), taken, skills)
	if #offer > 0 then
		player:SetAttribute("Cards", table.concat(offer, ","))
	end
end

function Skills.pickCard(player, id)
	local offered = Upgrades.split(player:GetAttribute("Cards"))
	if type(id) ~= "string" or not table.find(offered, id) then
		return false
	end
	local taken = Upgrades.split(player:GetAttribute("Upgrades"))
	table.insert(taken, id)
	player:SetAttribute("Upgrades", table.concat(taken, ","))
	player:SetAttribute("Cards", nil)
	local card = Upgrades.card(id)
	if card.charges and card.slot then
		local s = stOf(player)
		s.stock[card.slot] = (s.stock[card.slot] or 1) + (card.charges - 1) -- новый заряд сразу готов
		player:SetAttribute("Stock_" .. card.slot, s.stock[card.slot])
	end
	Skills.offerCards(player) -- если положена ещё одна (например, взял уровень через два)
	return true
end

-- [игрок] = номер матча, в котором взята первая способность (сам или игра за него); nil — вне матча
local firstMatch = setmetatable({}, { __mode = "k" })
local function noteFirst(player, slot)
	if slot == "Q" then
		firstMatch[player] = player:GetAttribute("MatchSide") and player:GetAttribute("MatchId") or nil
	end
end

function Skills.pick(player, slot, variant)
	if slot ~= "Q" and slot ~= "W" and slot ~= "E" and slot ~= "R" then
		return
	end
	local cls = HC[classOf(player)]
	if variant ~= "A" and variant ~= "B" and variant ~= "C" or not (cls[slot] and cls[slot][variant]) then
		return
	end
	if player:GetAttribute("Skill_" .. slot) then
		return -- вариант выбирается один раз до конца матча
	end
	if Levels.rank(slot, levelOf(player)) <= 0 then
		return
	end
	player:SetAttribute("Skill_" .. slot, variant)
	noteFirst(player, slot)
	Skills.offerCards(player)
end

-- Заряды способности: копятся по одному за перезарядку, до максимума (обычно 1, «Второй заряд» — 2)
local function maxCharges(player, slot)
	return ups(player).charges[slot] or 1
end

local function refill(player, slot)
	local s = stOf(player)
	local maxC = maxCharges(player, slot)
	local stock = s.stock[slot] or maxC
	while stock < maxC and now() >= (s.cd[slot] or 0) do
		stock += 1
		if stock < maxC then
			s.cd[slot] = (s.cd[slot] or now()) + (s.cdLen and s.cdLen[slot] or 0)
			player:SetAttribute("CD_" .. slot, workspace:GetServerTimeNow() + math.max(0, s.cd[slot] - now()))
		end
	end
	s.stock[slot] = stock
	if maxC > 1 then
		player:SetAttribute("Stock_" .. slot, stock)
	end
	return stock
end

------------------------------------------------------------------
-- Чем герой платит за способности: у мага мана (копится сама), у Повелителя мёртвых души павших врагов,
-- у Лиходея ничем (HeroLevels.resource). Запас любого вида лежит в атрибутах Mana и MaxMana, их видит интерфейс.
------------------------------------------------------------------
local MANA = Config.Hero.mana
local SOULS = Config.Hero.souls

function Skills.maxMana(player)
	return Levels.maxResource(classOf(player), levelOf(player), ups(player)) -- карточки «колодца» и «источника»
end

function Skills.mana(player)
	local start = Levels.resource(classOf(player)) == "souls" and SOULS.start or math.huge
	return player:GetAttribute("Mana") or math.min(start, Skills.maxMana(player))
end

-- Враг погиб в точке position: его душу получает каждый живой Повелитель мёртвых рядом.
-- side — сторона павшего солдата (свои души не отдают); nil — зверь
function Skills.soulFrom(position, side)
	for _, player in ipairs(Players:GetPlayers()) do
		if Levels.resource(classOf(player)) == "souls" and (side == nil or (player:GetAttribute("MatchSide") or side) ~= side) then
			local _, _, root = charParts(player)
			if root and flat(root.Position - position).Magnitude <= SOULS.radius then
				player:SetAttribute("Mana", math.min(Skills.maxMana(player), Skills.mana(player) + 1))
			end
		end
	end
end

local function manaTick(step)
	for _, player in ipairs(Players:GetPlayers()) do
		local max = Skills.maxMana(player)
		if player:GetAttribute("MaxMana") ~= max then
			player:SetAttribute("MaxMana", max)
		end
		local mana = Skills.mana(player)
		if mana > max then
			player:SetAttribute("Mana", max)
		elseif Levels.resource(classOf(player)) == "souls" then
			-- первые души приходят сами, остальные только от павших
			local s = stOf(player)
			s.soulWait = mana < SOULS.start and (s.soulWait or 0) + step or 0
			if s.soulWait >= SOULS.every then
				s.soulWait = 0
				player:SetAttribute("Mana", mana + 1)
			end
		elseif mana < max then
			local mult = MANA.classMult[classOf(player)] or 1
			local s = state[player]
			local calm = not s or now() - (s.lastCast or -math.huge) >= MANA.calmAfter
			local rate = calm and MANA.calmRegen or MANA.regen
			player:SetAttribute("Mana", math.min(max, mana + rate * mult * step))
		end
	end
end

function Skills.use(player, slot, aim)
	if slot ~= "Q" and slot ~= "W" and slot ~= "R" then
		return
	end
	local rank = Levels.rank(slot, levelOf(player))
	if rank <= 0 then
		return
	end
	local character, _, root = charParts(player)
	if not character then
		return
	end
	local s = stOf(player)
	if s.form then
		useForm(player, slot, root)
		return
	end
	if s.dance then
		return -- в тени: руки заняты
	end
	if refill(player, slot) <= 0 then
		return
	end
	local cls = classOf(player)
	local chosen = player:GetAttribute("Skill_" .. slot) ~= nil
	local sk, v
	if chosen then
		sk, _, v = skillOf(player, slot)
	elseif slot == "R" then
		return -- ультимейт один на весь матч: первым нажатием за игрока не выбираем
	else
		-- не выбрал — первый вариант, но закрепляем его только при настоящем применении:
		-- нажатие без маны не должно выбирать за игрока (отчёт dot 59)
		v = "A"
		sk = Levels.skill(cls, slot, v)
	end
	if not sk or not Cast[cls][slot] then
		return
	end
	local cost = Levels.skillCost(cls, slot)
	if Skills.mana(player) < cost then
		if deps.notify then
			deps.notify(player, root.Position + Vector3.new(0, 3, 0), string.format("мало %s: нужно %d", Levels.resource(cls) == "souls" and "душ" or "маны", cost))
		end
		return
	end
	if not chosen then
		player:SetAttribute("Skill_" .. slot, "A") -- на время применения; закрепится, только если оно удалось
		noteFirst(player, slot)
	end
	-- прицел: точка рядом с героем и без NaN/бесконечности (NaN проходит любое сравнение «больше»)
	local finite = typeof(aim) == "Vector3" and aim.X == aim.X and aim.Y == aim.Y and aim.Z == aim.Z
		and math.abs(aim.X) < 1e5 and math.abs(aim.Y) < 1e5 and math.abs(aim.Z) < 1e5
	if not finite or (aim - root.Position).Magnitude > 200 then
		aim = root.Position + root.CFrame.LookVector * 20
	end
	local counted = slot ~= "R" and 1 or 0 -- «Резонанс» считает обычные способности
	s.casts += counted
	s.slotNow = slot
	s.resonance = counted == 1 and castMult(player) or 1
	local ok = Cast[cls][slot](player, sk, rank, v, root, aim)
	s.slotNow = nil
	s.resonance = nil
	if not chosen then
		if ok then
			Skills.offerCards(player)
		else
			player:SetAttribute("Skill_" .. slot, nil) -- умение отказало: выбор остаётся за игроком (отчёт dot 72)
		end
	end
	if ok then
		if cost > 0 then
			player:SetAttribute("Mana", math.max(0, Skills.mana(player) - cost))
		end
		s.lastCast = now()
		for _, it in ipairs(itemsOf(player)) do
			if it.castHaste and not s.form and not s.dance then -- у облика и танца своя скорость
				player:SetAttribute("HasteMult", 1 + it.castHaste.mult)
				player:SetAttribute("HasteUntil", workspace:GetServerTimeNow() + it.castHaste.time)
			end
		end
		local cd = (Levels.byRank(sk.cooldown, rank) or 5) * (player:GetAttribute("CdMult") or 1) * (1 - (ups(player).cd[slot] or 0))
		s.cdLen = s.cdLen or {}
		s.cdLen[slot] = cd
		local maxC = maxCharges(player, slot)
		if s.stock[slot] >= maxC then
			s.cd[slot] = now() + cd -- копить следующий заряд начинаем только с полного запаса
		end
		s.stock[slot] -= 1
		if maxC > 1 then
			player:SetAttribute("Stock_" .. slot, s.stock[slot])
		end
		player:SetAttribute("CD_" .. slot, workspace:GetServerTimeNow() + math.max(0, s.cd[slot] - now()))
		if s.resetQ and slot == "Q" then
			s.cd.Q = 0
			s.stock.Q = maxC
			player:SetAttribute("CD_Q", 0)
			if maxC > 1 then
				player:SetAttribute("Stock_Q", s.stock.Q)
			end
		end
	else
		s.casts -= counted
	end
	s.resetQ = nil
end

-- Щит мага поглощает урон. Возвращает, сколько урона осталось.
function Skills.absorb(player, amount)
	local s = state[player]
	if s and s.form then
		amount *= 1 - s.form.sk.reduce
	end
	if not s or not s.shield or now() > (s.shieldUntil or 0) then
		return amount
	end
	local take = math.min(s.shield, amount)
	s.shield -= take
	if s.shield <= 0 then
		s.shield = nil
		player:SetAttribute("ShieldBroken", (player:GetAttribute("ShieldBroken") or 0) + 1) -- кокон гаснет у всех
	end
	return amount - take
end

-- Неупокоенный: смертельный удар оставляет живым. Возвращает true, если спас.
function Skills.preventDeath(player)
	if classOf(player) ~= "necro" or variantOf(player, "E") ~= "B" or Levels.rank("E", levelOf(player)) <= 0 then
		return false
	end
	local s = stOf(player)
	if now() < (s.undyingReady or 0) then
		return false
	end
	local e = HC.necro.E.B
	s.undyingReady = now() + e.cooldown
	s.invulnUntil = now() + e.invuln
	return true
end

function Skills.invulnerable(player)
	local s = state[player]
	return s ~= nil and now() < (s.invulnUntil or 0)
end

-- Дымовая шашка: шанс промаха существа по герою
function Skills.missChance(player)
	local s = state[player]
	if not s or not s.smoke or now() > s.smoke.untilT then
		return 0
	end
	local _, _, root = charParts(player)
	if root and flat(root.Position - s.smoke.pos).Magnitude <= s.smoke.radius then
		return s.smoke.miss
	end
	return 0
end

-- Существо убито: сброс рывка, прыжок метки, «Армия павших»
function Skills.onCreepKilled(killer, model, position)
	Skills.soulFrom(position, nil)
	table.insert(recentDeaths, { pos = position, time = now() })
	while #recentDeaths > 30 do
		table.remove(recentDeaths, 1)
	end
	if typeof(killer) == "Instance" and killer:IsA("Player") then
		local s = stOf(killer)
		local maskReset = false
		for _, it in ipairs(itemsOf(killer)) do
			maskReset = maskReset or it.killResetQ == true -- Маска охотника
		end
		if (maskReset or (now() < (s.dashKillWindow or 0) and classOf(killer) == "rogue")) and s.slotNow == "Q" then
			s.resetQ = true -- убил самим рывком: сброс после того, как рывок спишет свой заряд
		elseif maskReset or (now() < (s.dashKillWindow or 0) and classOf(killer) == "rogue") then
			s.cd.Q = 0
			s.stock.Q = maxCharges(killer, "Q")
			killer:SetAttribute("CD_Q", 0)
			if s.stock.Q > 1 then
				killer:SetAttribute("Stock_Q", s.stock.Q)
			end
		end
	end
	for player, s in pairs(state) do
		if s.mark == model and now() < (s.markUntil or 0) then
			-- метка перескакивает на ближайшее существо
			local best, bestD = nil, math.huge
			for _, m in ipairs(near(player, position, HC.rogue.W.C.radius)) do
				local d = (getT(m).root.Position - position).Magnitude
				if d < bestD then
					best, bestD = m, d
				end
			end
			s.mark = best
			if best then
				deps.broadcastHit(player, best, getT(best).root.Position, 0, "mark")
			end
		end
		local army = s.army
		if army and now() < army.untilT and army.raised < army.sk.max and flat(position - army.center).Magnitude <= army.sk.radius then
			army.raised += 1
			spawnSkeleton(player, position, army.sk.duration, HC.necro.W.A.hits)
		end
	end
end

-- Скелеты игрока исчезают: сброс героя или выход из матча
function Skills.dismiss(player)
	for model, sm in pairs(summons) do
		if sm.owner == player then
			model:Destroy()
			summons[model] = nil
		end
	end
end

-- Начало и конец матча: всё с чистого листа. keepFirst — первая способность (Q), взятая в этом же матче, остаётся: выбор
-- живёт до конца матча. Из лобби и прошлого матча она не переносится: окна выбора там нет, а нажатие Q в лобби или на
-- Арене молча закрепляло первый вариант, и окно в матче уже не открывалось. Поэтому её нет и в описании комнаты (Modes).
function Skills.reset(player, keepFirst)
	if state[player] and state[player].shield then
		player:SetAttribute("ShieldBroken", (player:GetAttribute("ShieldBroken") or 0) + 1) -- защиты больше нет: кокон гаснет у всех
	end
	state[player] = nil
	keepFirst = keepFirst and firstMatch[player] ~= nil and firstMatch[player] == player:GetAttribute("MatchId")
	for _, slot in ipairs({ "Q", "W", "E", "R" }) do
		if not (keepFirst and slot == "Q") then
			player:SetAttribute("Skill_" .. slot, nil)
		end
		player:SetAttribute("CD_" .. slot, nil)
		player:SetAttribute("Stock_" .. slot, nil)
	end
	player:SetAttribute("Upgrades", nil)
	player:SetAttribute("Cards", nil)
	player:SetAttribute("Mana", nil) -- запас как в начале
	player:SetAttribute("HasteUntil", nil)
	player:SetAttribute("MarkUntil", nil)
	player:SetAttribute("HasteMult", nil)
	player:SetAttribute("ClonesUntil", nil)
	endDance(player)
	dropGiant(player)
	endForm(player)
	state[player] = nil
	Skills.dismiss(player)
end

Players.PlayerRemoving:Connect(function(player)
	Skills.reset(player)
end)

------------------------------------------------------------------
-- Каждые 0,1 с: яд, связь, шары затмения, скелеты
------------------------------------------------------------------
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.1 then
		return
	end
	local step = acc
	acc = 0
	local t = now()
	manaTick(step)
	for _, player in ipairs(Players:GetPlayers()) do
		-- ультимейт на выбор только у мага, остальным он достаётся сам, как только открылся
		local cls = classOf(player)
		if HC[cls].R and not HC[cls].R.B and player:GetAttribute("MatchSide") and not player:GetAttribute("Skill_R") and Levels.rank("R", levelOf(player)) > 0 then
			Skills.pick(player, "R", "A")
			local _, _, root = charParts(player)
			if root then
				deps.notify(player, root.Position + Vector3.new(0, 4, 0), "новый ультимейт: " .. HC[cls].R.A.name)
			end
		end
	end
	for player, s in pairs(state) do
		if player.Parent then
			-- заряды «Второго заряда» копятся и без нажатий: интерфейс видит их сразу
			for _, slot in ipairs({ "Q", "W" }) do
				if player:GetAttribute("Stock_" .. slot) then
					refill(player, slot)
				end
			end
			-- яд
			for i = #s.poisons, 1, -1 do
				local p = s.poisons[i]
				if t > p.untilT or not getT(p.model) then
					table.remove(s.poisons, i)
				else
					local c = getT(p.model)
					dmgT(p.model, p.dps * step, player, Vector3.xAxis, "weak", false, { skill = true, noKnock = true })
					if math.random() < 0.15 then
						deps.broadcastHit(player, p.model, c.root.Position, 0, "poison")
					end
				end
			end
			-- похищение жизни
			local tether = s.tether
			if tether then
				local c = getT(tether.model)
				local _, _, root = charParts(player)
				-- отошёл дальше запаса — нить рвётся: лечиться издалека нельзя (отчёт dot 166)
				if t > tether.untilT or not c or not root or flat(c.root.Position - root.Position).Magnitude > tether.reach
					or not levelWith(root.Position, c.root.Position) then
					s.tether = nil
				elseif t >= tether.next then
					tether.next = t + 0.5
					local dealt = hitCreep(player, tether.model, tether.perTick, root.Position, nil, 1, "W")
					if dealt > 0 then -- за стеной нить не тянется и не лечит
						tagFx(boltFx(root.Position, c.root.Position, Color3.fromRGB(200, 60, 90), 0.45), "necro.W.B", player)
					end
					deps.heal(player, dealt)
				end
			end
			if s.form then
				formTick(player, s, t)
			end
			if s.dance then
				danceTick(player, s, t)
			end
			-- копии мага: срок вышел или герой погиб
			if s.clones and (t >= s.clones.untilT or not charParts(player)) then
				s.clones = nil
				player:SetAttribute("ClonesUntil", nil)
			end
			-- мистическое затмение
			local ec = s.eclipse
			if ec then
				local _, _, root = charParts(player)
				local over = player:GetAttribute("MatchSide") and workspace:GetAttribute("MatchOver") -- матч решён: шары гаснут и не бьют (отчёт dot 439)
				if t > ec.untilT or not root or over then
					s.eclipse = nil
				else
					for i, ready in ipairs(ec.orbs) do
						if t >= ready then
							local best, bestD = nil, math.huge
							for _, m in ipairs(near(player, root.Position, ec.radius)) do
								local pos = getT(m).root.Position
								local d = (pos - root.Position).Magnitude
								-- шар не тратится на цель за стеной: выбираем только видимых
								if d < bestD and Sight.clear(root.Position, pos, { m, player.Character }, player:GetAttribute("MatchSide")) then
									best, bestD = m, d
								end
							end
							if best then
								ec.orbs[i] = t + ec.sk.recharge
								tagFx(boltFx(root.Position + Vector3.new(0, 3, 0), getT(best).root.Position, Color3.fromRGB(150, 160, 255), 0.35), "mage.W.C.shot", player)
								hitCreep(player, best, ec.hits, root.Position, "weak", 1, "W")
								echoBolts(player, { best }, ec.hits, 1, "W")
							end
							break -- не больше одного выстрела за тик
						end
					end
				end
			end
		end
	end
	for player, g in pairs(giants) do
		giantTick(player, g, t, step)
	end
	-- предметы из лавки гоблина: разряд, волна, яд вокруг, скелет из фонаря.
	-- Эффекты одного вида не складываются: работает сильнейший (молния заменяет искру).
	for _, player in ipairs(Players:GetPlayers()) do
		local _, _, root = charParts(player)
		if root and player:GetAttribute("MatchSide") then
			local best = {}
			for _, it in ipairs(itemsOf(player)) do
				for _, kind in ipairs({ "bolt", "pulse", "skeleton" }) do
					local fx = it[kind]
					if fx then
						local key = kind == "pulse" and fx.poison and "poison" or kind
						if not best[key] or (fx.hits or 0) > (best[key].fx.hits or 0) then
							best[key] = { fx = fx, kind = kind }
						end
					end
				end
			end
			local s = stOf(player)
			for key, e in pairs(best) do
				local fx = e.fx
				if t >= (s.itemNext[key] or 0) then
					if e.kind == "bolt" then
						local target, bestD = nil, math.huge
						for _, m in ipairs(near(player, root.Position, fx.radius)) do
							local pos = getT(m).root.Position
							local d = (pos - root.Position).Magnitude
							if d < bestD and Sight.clear(root.Position, pos, { m, player.Character }, player:GetAttribute("MatchSide")) then
								target, bestD = m, d
							end
						end
						if target then
							s.itemNext[key] = t + fx.every
							boltFx(root.Position + Vector3.new(0, 4, 0), getT(target).root.Position, Color3.fromRGB(190, 210, 255), 0.3)
							hitCreep(player, target, fx.hits, root.Position, "weak")
						end
					elseif e.kind == "pulse" then
						local list = near(player, root.Position, fx.radius)
						if #list > 0 then
							s.itemNext[key] = t + fx.every
							ringFx(root.Position, fx.radius, fx.poison and Color3.fromRGB(140, 230, 90) or classColor(player), 0.5)
							local total = 0
							for _, m in ipairs(list) do
								total += hitCreep(player, m, fx.hits, root.Position, nil)
							end
							if fx.heal then
								deps.heal(player, total * fx.heal)
							end
						end
					elseif e.kind == "skeleton" then
						if #near(player, root.Position, 20) > 0 then
							s.itemNext[key] = t + fx.every
							spawnSkeleton(player, besideHero(player, root, flat(root.CFrame.RightVector)), fx.duration, HC.necro.W.A.hits)
						end
					end
				end
			end
		end
	end
	-- скелеты: идут к ближайшему существу рядом с хозяином и бьют его
	for model, sm in pairs(summons) do
		if t > sm.untilT or not sm.owner.Parent or sm.hum.Health <= 0 then
			summons[model] = nil
			model:Destroy()
		else
			local best, bestD = nil, math.huge
			for _, m in ipairs(near(sm.owner, sm.root.Position, 35, true)) do
				local d = (getT(m).root.Position - sm.root.Position).Magnitude
				if d < bestD then
					best, bestD = m, d
				end
			end
			if best then
				local c = getT(best)
				if bestD <= 4.5 and Sight.clear(sm.root.Position, c.root.Position, { best, model }, sm.owner:GetAttribute("MatchSide"), nil,
					heroAt(sm.owner)) then
					sm.hum:MoveTo(sm.root.Position)
					if t >= sm.nextHit then
						sm.nextHit = t + 1
						local dir = flat(c.root.Position - sm.root.Position)
						dir = dir.Magnitude > 0.01 and dir.Unit or Vector3.xAxis
						dmgT(best, sm.hits * skillBase(sm.owner, "W"), sm.owner, dir, "weak", false,
							{ skill = true, taunt = model, noKnock = true })
					end
				else
					sm.hum:MoveTo(c.root.Position)
				end
			else
				local _, _, oroot = charParts(sm.owner)
				if oroot and (oroot.Position - sm.root.Position).Magnitude > 8 then
					sm.hum:MoveTo(oroot.Position)
				end
			end
		end
	end
end)

return Skills
