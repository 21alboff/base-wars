-- ModuleScript "OgreFight" -> ServerScriptService.Server
-- Бой огра-щёголя на сервере: приёмы, хватка и брошенная трость. Числа и выбор приёма — Shared/OgreRules.
-- Один на лагеря (Heroes/Creeps) и Арену (Trials/Monsters): они отвечают за цель, погоню, здоровье и тычки,
-- а каждый шаг мысли (0,1 с) сначала зовут step: true — огр занят приёмом и никуда не идёт.
--
-- host — чем существо отличается в лагере и на Арене:
--   model, root, hum
--   hit(герой, доля урона, { knock, from, stun }) → попал ли
--   mark(центр, радиус, секунд) — красный круг на земле; unmark() — убрать его и подсветку замаха;
--   take() — отдать круг: дальше он живёт сам по себе, круг хохота или оглушение его не сотрут; warn(да) — подсветка замаха
--   onGround(root) → стоит ли герой на земле, а не на стене; say(место, подпись) — удар видят и слышат игроки
--   rage() → множитель пауз
--   Только Арена: sharp — короткие замахи, что идут за героем (OgreRules.Sharp); ahead(герой, секунд) → где он будет;
--   aim(место, замер ли) — передвинуть красный круг; flash() — огр вспыхнул: пора уходить
-- Клиенту (CreepLife, OgrePose) приём называют атрибуты: Act — движение, ActAt — когда началось (время сервера),
-- ActLen — за сколько его сыграть (у замаха). CaneAt, CaneLen, CaneTo — трость летит; CaneBack — вернулась в руку.
-- HeldId — кого держит.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("OgreRules"))

local Ogre = {}
Ogre.__index = Ogre

local held = {} -- [игрок] = бой, в котором его держат
local HOLD_AT = CFrame.new(0, 0.1, -4.95) * CFrame.Angles(0, math.pi, 0) -- середина героя в осях туловища, лицом к огру
local AWAY = 15

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

function Ogre.new(host, now)
	return setmetatable({ host = host, brain = Rules.new(now, host.sharp), moves = host.sharp and Rules.Sharp or Rules.Moves, busyUntil = 0, seenAt = now }, Ogre)
end

function Ogre:show(name, value)
	self.host.model:SetAttribute(name, value)
end

function Ogre:play(act, len)
	self:show("Act", act)
	self:show("ActLen", len)
	self:show("ActAt", workspace:GetServerTimeNow())
end

-- Занят приёмом: тычок его не сбивает
-- В зоне ли герой. На Арене хозяин прощает задержку сети (host.caught), в лагере судим по месту на сервере
function Ogre:caught(h, inside)
	if self.host.caught then
		return self.host.caught(h, inside)
	end
	return inside(h.root.Position)
end

function Ogre:busy()
	return self.act ~= nil or self.hold ~= nil
end

-- Хохочет: рассвирепел или ревёт на стаю
function Ogre:laugh(now, seconds)
	self:stop()
	self:play("Laugh")
	self.busyUntil = now + seconds
	self.brain.next = math.max(self.brain.next, now + seconds)
end

------------------------------------------------------------------
-- Хватка
------------------------------------------------------------------
local function free(hold)
	local p, root = hold.player, hold.root
	if held[p] == hold.fight then
		held[p] = nil
		p:SetAttribute("Held", nil)
		p:SetAttribute("HeldTaps", nil)
	end
	if root.Parent then
		root.Anchored = false
	end
end

-- Отпускает героя. how: "free" — вырвался, "done" — огр наелся и отбросил сам, nil — огра сбили или бой кончился
function Ogre:release(now, how)
	local hold = self.hold
	if not hold then
		return
	end
	self.hold = nil
	free(hold)
	self:show("HeldId", nil)
	if how then
		self:play("Drop")
		self.busyUntil = now + self.moves.grab.drop
		self.brain.next = math.max(self.brain.next, self.busyUntil + 0.3)
		if how == "free" then
			self.host.say(hold.root.Position, "freed")
		end
	end
end

function Ogre:catch(now, h)
	local g = self.moves.grab
	local root = h.root
	-- якорь держит героя на месте и не даёт рвануть умением; снимается в release, а если бой оборвался — сам
	local hold = { fight = self, player = h.player, root = root, at = now, biteAt = now + g.catch + g.teeth, bites = 0, taps = 0, allies = 0 }
	self.hold = hold
	held[h.player] = self
	h.player:SetAttribute("HeldTaps", 0)
	h.player:SetAttribute("Held", g.taps)
	root.Anchored = true
	root.CFrame = self.host.root.CFrame * HOLD_AT
	self:show("HeldId", h.player.UserId)
	self:play("Grab")
	task.delay(g.catch + g.bite * (g.bites + 1) + 1, function()
		if self.hold == hold then
			self:release(os.clock())
		end
	end)
end

-- Игрок нажимает «вырваться»
function Ogre.tap(player)
	local fight = held[player]
	local hold = fight and fight.hold
	if hold and hold.player == player then
		local out = Rules.tap(hold, os.clock())
		player:SetAttribute("HeldTaps", hold.taps)
		if out then
			fight:release(os.clock(), "free")
		end
	end
end

-- Героя переносят (вышел с Арены, лобби, новый ход) или он выбыл: сначала огр разжимает руки
function Ogre.letGo(player)
	local fight = held[player]
	if fight then
		fight:release(os.clock(), "done")
	end
end

function Ogre.holds(player)
	return held[player] ~= nil
end

-- Огра ударили: союзник схваченного освобождает его
function Ogre:struck(now, who)
	local hold = self.hold
	if hold and who ~= hold.player then
		hold.allies += 1
		if hold.allies >= self.moves.grab.allies then
			self:release(now, "free")
		end
	end
end

function Ogre:chew(now)
	local g, hold = self.moves.grab, self.hold
	local hum = hold.root.Parent and hold.root.Parent:FindFirstChildOfClass("Humanoid")
	-- героя унесло из рук (перенос): держать некого
	if not hold.player.Parent or not hum or hum.Health <= 0 or (hold.root.Position - self.host.root.Position).Magnitude > AWAY then
		self:release(now, "done")
		return
	end
	if hold.bites == 0 and not hold.chewing and now >= hold.at + g.catch then
		hold.chewing = true
		self:play("Bite")
	end
	if now >= hold.biteAt then
		hold.bites += 1
		hold.biteAt += g.bite
		local last = hold.bites >= g.bites
		if last then
			self:release(now, "done")
		end
		self.host.hit(hold, g.mult, { knock = last and "medium" or "none" })
	end
end

------------------------------------------------------------------
-- Трость
------------------------------------------------------------------
function Ogre:hurl(now)
	local t, act = self.moves.throw, self.act
	local len = math.max(0.3, flat(act.to - self.host.root.Position).Magnitude / t.speed)
	self.brain.cane = false
	self.cane = { to = act.to, landAt = now + t.leave + len, mark = self.host.take() }
	if self.cane.mark then
		Debris:AddItem(self.cane.mark, t.leave + len + 0.5) -- даже если бой оборвётся, круг не останется на земле
	end
	self:show("CaneBack", nil)
	self:show("CaneTo", act.to)
	self:show("CaneLen", len)
	self:show("CaneAt", workspace:GetServerTimeNow() + t.leave)
end

-- Трость в воздухе: новый круг (хохот на стаю) подождёт, пока она упадёт
function Ogre:throwing()
	return self.cane ~= nil and not self.cane.landed
end

function Ogre:unmarkCane()
	local mark = self.cane and self.cane.mark
	if mark then
		mark:Destroy()
		self.cane.mark = nil
	end
end

function Ogre:flyingCane(now, heroes)
	local c, t = self.cane, self.moves.throw
	if not c then
		return
	elseif not c.landed then
		if now >= c.landAt then
			c.landed = true
			self:unmarkCane()
			local late = now > c.landAt + 0.5 -- огр терял цель: круг давно погас, никого не бьём
			for _, h in ipairs(late and {} or heroes) do
				if self:caught(h, function(p)
					return flat(p - c.to).Magnitude <= t.radius
				end) and self.host.onGround(h.root) then
					self.host.hit(h, t.mult, { knock = "medium", from = c.to })
				end
			end
			self.host.say(c.to, "slam")
		end
	elseif now >= c.landAt + t.stay and not self:busy() and now >= self.busyUntil then
		self:play("Catch")
		self:show("CaneBack", workspace:GetServerTimeNow() + t.back)
		self.cane = nil
		self.brain.cane = true
		self.busyUntil = now + t.catch
		self.brain.next = math.max(self.brain.next, self.busyUntil)
	end
end

------------------------------------------------------------------
-- Приёмы
------------------------------------------------------------------
local WINDUP = { hit = "HitWindup", punch = "PunchWindup", smash = "SmashWindup", grab = "GrabWindup", throw = "ThrowWindup" }

function Ogre:begin(now, move, target)
	local m, host = self.moves[move], self.host
	local pos = host.root.Position
	local aim = m.lock and host.ahead and move ~= "throw" and host.ahead(target, m.windup) or target.root.Position -- Арена: сразу целит по бегущему
	local d = flat(aim - pos)
	local look = d.Magnitude > 0.1 and d.Unit or flat(host.root.CFrame.LookVector).Unit
	host.hum:MoveTo(pos)
	host.root.CFrame = CFrame.lookAt(pos, pos + look)
	Rules.began(self.brain, move, now, host.rage())
	local act = { move = move, target = target.player, look = look, from = pos, aimAt = now, at = now + (m.windup or 0) }
	self.act = act
	if move == "smash" then
		act.to = pos + look * m.ahead
		host.mark(act.to, m.radius, m.windup)
	elseif move == "throw" then
		-- метит туда, куда герой идёт: стоять и бежать прямо одинаково опасно, свернуть — безопасно
		local v = flat(target.root.AssemblyLinearVelocity or Vector3.zero)
		local lead = v * m.lead
		act.to = target.root.Position + (lead.Magnitude > 7 and lead.Unit * 7 or lead)
		host.mark(act.to, m.radius, m.windup + m.leave + math.max(0.3, flat(act.to - pos).Magnitude / m.speed))
	end
	if WINDUP[move] then
		host.warn(true)
		self:play(WINDUP[move], m.windup)
		self:show("Move", move)
		self:show("WindupLen", m.windup)
		self:show("WindupAt", workspace:GetServerTimeNow())
	else
		self:strike(now, target.heroes)
	end
end

-- Замах на Арене идёт за героем: огр поворачивается, красный круг едет, целит туда, куда герой бежит. За lock секунд
-- до удара всё замирает
function Ogre:aim(now, heroes)
	local act, host = self.act, self.host
	local m = self.moves[act.move]
	local dt = math.clamp(now - act.aimAt, 0, 0.3)
	act.aimAt = now
	if not m.lock or act.locked then
		return
	end
	local locked = now >= act.at - m.lock
	act.locked = locked
	local h
	for _, one in ipairs(heroes) do
		h = one.player == act.target and one or h
	end
	if h and not locked then
		local pos = host.root.Position
		local lead = m.lead
		if act.move == "throw" then
			lead *= m.lock + m.leave + math.max(0.3, flat(h.root.Position - pos).Magnitude / m.speed)
		end
		local to = host.ahead(h, lead)
		local d = flat(to - pos)
		if d.Magnitude > 1 then
			local most = Rules.TURN * dt
			local turn = math.atan2(act.look.Z * d.X - act.look.X * d.Z, act.look:Dot(d))
			act.look = CFrame.Angles(0, math.clamp(turn, -most, most), 0) * act.look
			host.root.CFrame = CFrame.lookAt(pos, pos + act.look)
		end
		if act.move == "throw" then
			act.to = to
		elseif act.move == "smash" then
			act.to = pos + act.look * math.clamp(d.Magnitude, m.ahead - 2, m.ahead + 2)
		end
	end
	if act.to then
		host.aim(act.to, locked)
	end
	if locked then
		host.flash()
	end
end

function Ogre:strike(now, heroes)
	local act, host = self.act, self.host
	local move, m = act.move, self.moves[act.move]
	local pos = host.root.Position
	self.busyUntil = now + m.rest
	self:show("WindupAt", nil)
	self:show("Move", move)
	if move == "throw" then
		self:play("Throw")
		self:hurl(now)
		host.warn(false)
		self.act = nil
		self:show("StrikeAt", workspace:GetServerTimeNow())
		return -- круг лежит, пока трость не долетит (hurl)
	end
	self.act = nil
	host.unmark()
	self:show("StrikeAt", workspace:GetServerTimeNow())
	if move == "smash" then
		self:play("Smash")
		for _, h in ipairs(heroes) do
			if self:caught(h, function(p)
				return flat(p - act.to).Magnitude <= m.radius
			end) and host.onGround(h.root) then
				host.hit(h, m.mult, { knock = "huge", from = act.to })
			end
		end
		host.say(act.to, "slam")
	elseif move == "spin" then
		self:play("Spin")
		for _, h in ipairs(heroes) do
			if flat(h.root.Position - pos).Magnitude <= m.radius and host.onGround(h.root) then
				host.hit(h, m.mult, { knock = "medium" })
			end
		end
	else
		for _, h in ipairs(heroes) do
			if h.player == act.target and self:caught(h, function(p)
				local d = flat(p - pos)
				local ahead = d.Magnitude < 1 or d.Unit:Dot(act.look) >= m.cos -- зашёл за спину — мимо
				return ahead and d.Magnitude <= m.reach + 1
			end) and host.onGround(h.root) then
				if move ~= "grab" then
					host.hit(h, m.mult, { knock = "medium" })
				elseif not held[h.player] and not h.player:GetAttribute("Teleporting") and host.hit(h, 0.2, { knock = "none" }) then
					self:catch(now, h)
					return
				end
			end
		end
		self:play(move == "grab" and "Miss" or move == "punch" and "Punch" or "Hit")
	end
end

-- Огра сбили, оглушили, он потерял цель или погиб: замах пропадает, герой свободен. Брошенная трость летит дальше
function Ogre:stop()
	self:release(os.clock())
	if self.act then
		self.act = nil
		self.host.unmark()
		self:show("WindupAt", nil)
	end
	self:show("Act", nil)
	self.busyUntil = 0
end

-- Лагерь успокоился: всё сначала, трость в руке
function Ogre:reset(now)
	self:stop()
	if self.cane then
		self:unmarkCane()
		self.cane = nil
	end
	self:show("CaneAt", nil)
	self:show("CaneBack", nil)
	self.brain = Rules.new(now, self.host.sharp)
end

-- heroes — все, кого можно задеть; target — за кем гонится ({ player, root }), он есть и в heroes
function Ogre:step(now, heroes, target)
	local dt = math.min(now - self.seenAt, 0.5)
	self.seenAt = now
	self:flyingCane(now, heroes)
	if self.hold then
		self:chew(now)
		return true
	end
	local dist = flat(target.root.Position - self.host.root.Position).Magnitude
	Rules.watch(self.brain, dt, dist)
	if self.act then
		if now >= self.act.at then
			self:strike(now, heroes)
		else
			self:aim(now, heroes)
		end
		return true
	elseif now < self.busyUntil then
		return true
	end
	local person = typeof(target.player) == "Instance" and target.player:IsA("Player") and not held[target.player]
	local move = Rules.pick(self.brain, now, dist, person)
	if move then
		target.heroes = heroes
		self:begin(now, move, target)
		return true
	end
	return false
end

return Ogre
