-- ModuleScript "UnitAnimator" -> ReplicatedStorage.Shared
-- Позы юнитов: шаг, удар, выстрел, отдача от попадания и падение. Модуль только считает, на сколько
-- сдвинуть и повернуть каждый сустав. Суставы создаёт Visuals/Kit (k.joint), а двигает клиент (BattleFX):
-- так анимация идёт каждый кадр и не нагружает сервер и сеть.
--
-- Имена суставов: Body (всё тело), LegL / LegR, ArmL / ArmR (оружие и щит висят на руке),
-- HorseFL / HorseFR / HorseBL / HorseBR, HorseHead, Tail, Wheel1..4, Catapult.
-- Перед модели смотрит в -Z, поэтому поворот вокруг X с минусом наклоняет вперёд.

local Animator = {}

-- Сколько секунд длится анимация атаки у класса
Animator.AttackTime = { Spear = 0.5, Cavalry = 0.7, Archer = 0.6, Siege = 1.5 }
-- Сколько секунд перед следующим ударом юнит к нему готовится (s.draw): стрелок натягивает тетиву,
-- конь встаёт на дыбы, зверь припадает к земле, катушка заряжается. Удар приходит с событием сервера.
Animator.DrawTime = { Spear = 0, Cavalry = 0.35, Archer = 0.5, Siege = 0.6 }
Animator.HitTime = 0.28
Animator.DeathTime = 0.75

-- Радианы шага на один стад пути
Animator.Stride = { Spear = 1.05, Archer = 1.05, Cavalry = 0.62, Siege = 0.8 }

local sin, cos, abs, min, max, rad = math.sin, math.cos, math.abs, math.min, math.max, math.rad
local IDENTITY = CFrame.new()
local bodyYawExtra = 0 -- поворот корпуса вокруг вертикали в этом кадре (краб доворачивается при ударе)

local function clamp01(x)
	return max(0, min(1, x))
end

-- Плавный холм: 0 в начале и в конце отрезка [a, b], 1 в середине
local function bump(t, a, b)
	if t <= a or t >= b then
		return 0
	end
	return sin((t - a) / (b - a) * math.pi)
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

-- Выпад оружием: сначала замах назад, потом резкий укол вперёд и возврат. Возвращает сдвиг в стадах (минус = вперёд).
local function thrust(t)
	if t < 0.22 then
		return 0.45 * smooth(t / 0.22)
	elseif t < 0.4 then
		return 0.45 - 1.75 * smooth((t - 0.22) / 0.18)
	end
	return -1.3 * (1 - smooth((t - 0.4) / 0.6))
end

-- Считает позу. s: cls, phase (радианы шага), move (0..1, насколько юнит идёт), now (секунды),
-- seed (сдвиг для разнобоя), atk / hit / die (секунды с момента события или nil),
-- kind (имя модели «Раса_Класс»: у зверей, призрака и машин свои движения), dieKind ("shot" | "melee" | "heavy"),
-- cheer / defeat (секунды с конца боя: победители радуются, проигравшие сникают).
-- out — таблица «имя сустава = CFrame», её можно передавать одну и ту же, чтобы не мусорить.
-- Работа ног в бою по классам (студы и радианы): side — размах кружения вбок, depth — вперёд-назад,
-- turn — доворот корпуса, rate — скорость кружения, dodge — отскок вбок, dodgeEvery — как часто бывает
-- случай для отскока (сработает примерно каждый второй), recoil — шаг назад после удара, knock — отброс попаданием.
Animator.Footwork = {
	-- размах крупный и движения медленные: на слабом компьютере (6–9 кадров в секунду) мелкое покачивание не видно
	Spear = { side = 3.0, depth = 1.6, turn = 0.6, rate = 0.7, dodge = 5, dodgeEvery = 3, recoil = 2.0, knock = 1.5 },
	Cavalry = { side = 4.5, depth = 2.5, turn = 0.7, rate = 0.55, dodge = 0, dodgeEvery = 3, recoil = 3.5, knock = 2.0 },
	Archer = { side = 1.8, depth = 0.8, turn = 0.3, rate = 0.45, dodge = 3.5, dodgeEvery = 3.5, recoil = 1.2, knock = 1.2 },
}

function Animator.pose(s, out)
	out = out or {}
	for key in pairs(out) do
		out[key] = nil
	end
	local cls = s.cls
	local move = s.move or 0
	local phase = s.phase or 0
	local now = s.now or 0
	local seed = s.seed or 0
	local swing = sin(phase)

	local bodyY = sin(now * 1.7 + seed) * 0.03 -- дыхание
	local bodyZ, bodyPitch, bodyRoll = 0, 0, 0
	bodyYawExtra = 0

	-- атака: доля пройденной анимации от 0 до 1
	local atk = nil
	if s.atk then
		local a = s.atk / (Animator.AttackTime[cls] or 0.5)
		if a >= 0 and a < 1 then
			atk = a
		end
	end

	if cls == "Cavalry" then
		-- галоп: диагональные пары ног, корпус качается, голова кивает
		bodyY += abs(swing) * 0.3 * move
		bodyPitch += sin(phase * 2) * 0.035 * move
		local a = swing * 0.62 * move
		out.HorseFL = CFrame.Angles(a, 0, 0)
		out.HorseBR = CFrame.Angles(a * 0.9, 0, 0)
		out.HorseFR = CFrame.Angles(-a, 0, 0)
		out.HorseBL = CFrame.Angles(-a * 0.9, 0, 0)
		out.HorseHead = CFrame.Angles(sin(phase * 2 + 0.6) * 0.07 * move + sin(now * 0.9 + seed) * 0.02, 0, 0)
		out.Tail = CFrame.Angles(sin(phase * 1.3) * 0.2 * move, 0, sin(now * 2.1 + seed) * 0.1)
		-- зверь с двумя ногами (ящер) или шагающий наездник
		out.LegL = CFrame.Angles(a, 0, 0)
		out.LegR = CFrame.Angles(-a, 0, 0)
		local armR, armL = IDENTITY, CFrame.Angles(sin(phase * 2) * 0.05 * move, 0, 0)
		if atk then
			local th = thrust(atk)
			armR = CFrame.new(0, 0, th) * CFrame.Angles(-0.1 * bump(atk, 0.2, 0.7), 0, 0)
			bodyZ += th * 0.45
			bodyPitch -= 0.1 * bump(atk, 0.2, 0.75)
		end
		out.ArmR, out.ArmL = armR, armL
		-- HD-всадники цельные: весь приём играет тело. draw — подготовка к удару, held — на сколько успел подготовиться.
		local kind = s.kind
		local draw = s.draw or 0
		local held = (s.drawHeld or 0) * (1 - smooth((s.atk or 0) / 0.12))
		if kind == "Midnight_Cavalry" or kind == "Temple_Cavalry" then
			-- зверь припадает к земле, отводит корпус назад и прыгает на врага; волк на лету бьёт лапой
			local crouch = max(draw, atk and held or 0)
			bodyY -= 0.4 * crouch
			bodyZ += 0.45 * crouch
			bodyPitch -= 0.1 * crouch
			if atk then
				local j = bump(atk, 0, 0.5)
				bodyY += 2.0 * j
				bodyZ -= 2.6 * bump(atk, 0, 0.62)
				bodyPitch += 0.3 * bump(atk, 0, 0.28) - 0.28 * bump(atk, 0.3, 0.7)
				if kind == "Midnight_Cavalry" then
					bodyRoll += 0.25 * bump(atk, 0.2, 0.55) * ((seed % 2 < 1) and 1 or -1)
				end
				bodyY -= 0.25 * bump(atk, 0.55, 0.85) -- приземление с упором
			end
		elseif kind == "Midnight_Cavalry_3" then
			-- исполин не прыгает: переваливается с ноги на ногу, откидывается под молот и обрушивает его шагом вперёд
			bodyRoll += swing * 0.03 * move
			local up = max(draw, atk and held or 0)
			bodyPitch += 0.10 * up
			bodyZ += 0.35 * up
			if atk then
				bodyPitch -= 0.14 * bump(atk, 0.02, 0.55)
				bodyZ -= 1.6 * bump(atk, 0, 0.6)
				bodyY -= 0.2 * bump(atk, 0.1, 0.4)
			end
		elseif kind == "Pirates_Cavalry_3" then
			-- попугай приседает, подпрыгивает на крыльях и бьёт сверху
			local crouch = max(draw, atk and held or 0)
			bodyY -= 0.35 * crouch
			bodyPitch += 0.14 * crouch
			if atk then
				bodyY += 1.7 * bump(atk, 0, 0.5)
				bodyZ -= 2.2 * bump(atk, 0, 0.62)
				bodyPitch -= 0.24 * bump(atk, 0.05, 0.55)
			end
		elseif kind == "Pirates_Cavalry" then
			-- краб ходит боком вразвалку, задирает клешни и щёлкает дважды с разворотом
			bodyRoll += sin(phase * 1.6) * 0.08 * move
			local up = max(draw, atk and held or 0)
			bodyPitch += 0.35 * up
			bodyY += 0.2 * up
			if atk then
				bodyPitch -= 0.3 * bump(atk, 0, 0.22) + 0.25 * bump(atk, 0.3, 0.52)
				bodyYawExtra = 0.35 * bump(atk, 0, 0.3) - 0.35 * bump(atk, 0.28, 0.58)
				bodyZ -= 0.6 * bump(atk, 0, 0.6)
			end
		elseif kind then
			-- конь встаёт на дыбы перед ударом и обрушивается вперёд с копьём
			local rear = max(draw, atk and held or 0)
			bodyPitch += 0.5 * rear
			bodyY += 0.9 * rear
			bodyZ += 0.3 * rear
			if atk then
				bodyPitch -= 0.2 * bump(atk, 0.08, 0.5)
				bodyZ -= 1.8 * bump(atk, 0.05, 0.6)
				bodyY -= 0.15 * bump(atk, 0.2, 0.5)
			end
		end
	elseif cls == "Siege" then
		-- колёса катятся, расчёт шагает рядом
		local roll = CFrame.Angles(-phase, 0, 0) -- шаг осадной машины подобран под радиус колеса
		out.Wheel1, out.Wheel2, out.Wheel3, out.Wheel4 = roll, roll, roll, roll
		bodyY += abs(sin(phase * 0.5)) * 0.05 * move
		bodyPitch += sin(phase * 0.5) * 0.012 * move
		local leg = sin(phase * 1.3) * 0.6 * move
		out.LegL = CFrame.Angles(leg, 0, 0)
		out.LegR = CFrame.Angles(-leg, 0, 0)
		local crank = 0
		local d = s.draw or 0
		if d > 0 and s.kind == "Midnight_Siege" then
			-- катушка заряжается: машину трясёт всё сильнее
			bodyZ += sin(now * 63) * 0.05 * d
			bodyRoll += sin(now * 47) * 0.03 * d
		elseif d > 0 and s.kind == "Temple_Siege" then
			-- бревно отводят назад: машина чуть кренится
			bodyPitch += 0.04 * d
		elseif d > 0 then
			-- катапульту взводят и пушку наводят: машина приседает на задние колёса и задирает нос
			bodyPitch += 0.07 * d
			bodyZ += 0.25 * d
			bodyY -= 0.1 * d
		end
		if s.atk and s.atk >= 0 and s.atk < Animator.AttackTime.Siege then
			local t = s.atk
			-- бросок: рычаг за 0.12 с летит вперёд до упора, дрожит и медленно взводится обратно
			local angle
			if t < 0.12 then
				angle = -rad(74) * smooth(t / 0.12)
			elseif t < 0.4 then
				angle = -rad(74) + rad(5) * sin((t - 0.12) * 40) * (1 - (t - 0.12) / 0.28)
			else
				angle = -rad(74) * (1 - smooth((t - 0.4) / (Animator.AttackTime.Siege - 0.4)))
				crank = sin(t * 14) * 0.5 -- расчёт крутит ворот
			end
			out.Catapult = CFrame.Angles(angle, 0, 0)
			-- отдача: машину отбрасывает назад и подбрасывает нос
			local kick = bump(t, 0, 0.45) * (1 - t / 0.45 * 0.5)
			if s.kind == "Pirates_Siege" then
				kick *= 2.4 -- пушку откатывает далеко назад
			end
			bodyZ += kick * 0.5
			bodyPitch += kick * 0.06
			if s.kind == "Temple_Siege" then
				-- колокол гудит: машину раскачивает из стороны в сторону и затухает
				bodyRoll += sin(t * 13) * 0.1 * (1 - t / Animator.AttackTime.Siege)
			elseif s.kind == "Midnight_Siege" then
				-- молния: машину трясёт мелкой дрожью
				local shake = (1 - min(1, t / 0.6))
				bodyZ += sin(t * 71) * 0.06 * shake
				bodyRoll += sin(t * 53 + 1) * 0.04 * shake
			end
		end
		out.ArmR = CFrame.Angles(crank + sin(phase * 1.3) * 0.2 * move, 0, 0)
		out.ArmL = CFrame.Angles(-crank - sin(phase * 1.3) * 0.2 * move, 0, 0)
	elseif s.kind == "Midnight_Archer" then
		-- призрак не шагает, а плывёт над землёй и колышется
		bodyY += 0.45 + sin(now * 1.4 + seed) * 0.3
		bodyRoll += sin(now * 0.9 + seed) * 0.08
		bodyPitch -= 0.12 * move
		-- перед криком набирает воздух: поднимается и откидывается назад
		local d = s.draw or 0
		bodyY += 0.6 * d
		bodyPitch += 0.25 * d
		if atk then
			-- крик: рывок вперёд и вверх
			bodyZ -= 0.6 * bump(atk, 0, 0.6)
			bodyPitch -= 0.2 * bump(atk, 0, 0.5)
		end
	else
		-- пеший: копейщик, стрелок и их версии у рас
		bodyY += abs(swing) * 0.16 * move
		bodyRoll += swing * 0.03 * move
		bodyPitch -= 0.05 * move -- на ходу чуть наклонён вперёд
		local leg = swing * 0.72 * move
		out.LegL = CFrame.Angles(leg, 0, 0)
		out.LegR = CFrame.Angles(-leg, 0, 0)
		local armL = CFrame.Angles(-swing * 0.16 * move, 0, 0)
		local armR = CFrame.Angles(swing * 0.16 * move, 0, 0)
		if atk then
			if cls == "Archer" then
				-- выстрел: рука с луком вскидывается, вторая рывком уходит назад, корпус отдаёт
				local kick = bump(atk, 0, 0.5)
				armL = CFrame.Angles(-0.16 * kick, 0, 0)
				armR = CFrame.new(0, 0, 0.5 * kick) * CFrame.Angles(0.2 * kick, 0, 0)
				bodyPitch += 0.07 * kick
				bodyZ += 0.12 * kick
			else
				local th = thrust(atk)
				armR = CFrame.new(0, 0, th) * CFrame.Angles(-0.18 * bump(atk, 0.2, 0.75), 0, 0)
				armL = CFrame.Angles(-0.25 * bump(atk, 0.1, 0.8), 0, 0) -- щит вперёд
				bodyZ += th * 0.4
				bodyPitch -= 0.16 * bump(atk, 0.2, 0.75)
				leg = -0.35 * bump(atk, 0.2, 0.8) -- шаг в выпаде
				out.LegR = CFrame.Angles(leg, 0, 0) * out.LegR
			end
		end
		out.ArmL, out.ArmR = armL, armR
	end

	-- попадание: тело коротко отшатывается назад
	if s.hit and s.hit >= 0 and s.hit < Animator.HitTime then
		local h = bump(s.hit, 0, Animator.HitTime)
		bodyZ += 0.28 * h
		bodyPitch += 0.14 * h
	end

	-- конец боя: победители радуются (пешие подпрыгивают, конь встаёт на дыбы, машину качает), проигравшие сникают
	local bodyYaw = bodyYawExtra
	if s.cheer and s.cheer >= 0 then
		local t = s.cheer + seed * 0.37
		local w = smooth(s.cheer / 0.4)
		if cls == "Cavalry" then
			local rear = max(0, sin(t * 2.2))
			bodyPitch += 0.45 * rear * w
			bodyY += 0.8 * rear * w
		elseif cls == "Siege" then
			bodyRoll += sin(t * 4) * 0.06 * w
			bodyY += abs(sin(t * 4)) * 0.15 * w
		elseif s.kind == "Midnight_Archer" then
			bodyYaw += t * 4 * w -- призрак кружится
			bodyY += 0.6 * w
		else
			bodyY += abs(sin(t * 5)) * 0.55 * w
		end
	elseif s.defeat and s.defeat >= 0 then
		local k = smooth(s.defeat / 0.8)
		bodyPitch -= 0.12 * k
		bodyY -= (cls == "Siege" and 0.3 or 0.25) * k
	end

	-- Работа ног в бою: только картинка, сервер про неё не знает и исход боя не меняется.
	-- Пехота кружит вокруг противника, подшагивает и отходит после удара, изредка отскакивает вбок;
	-- всадник гарцует и разворачивается; стрелок переступает и после выстрела отступает на полшага.
	local bodyX = 0
	local combat = s.combat or 0
	local fw = Animator.Footwork[cls]
	if fw and combat > 0 and not (s.die and s.die >= 0) and not s.cheer and not s.defeat then
		local w = smooth(combat) * (1 - move)
		local t = now * fw.rate + seed * 1.7
		-- кружение: вбок и вперёд-назад по эллипсу, корпус доворачивается к противнику
		bodyX += sin(t) * fw.side * w
		bodyZ += sin(t * 1.6 + seed) * fw.depth * w
		bodyYaw -= sin(t) * fw.turn * w
		-- отскок вбок раз в несколько секунд (у каждого бойца в своё время)
		local slot = math.floor(now / fw.dodgeEvery + seed)
		local inSlot = (now / fw.dodgeEvery + seed) % 1
		if fw.dodge > 0 and (slot * 7919) % 2 == 0 then
			local dir = (slot % 2 == 0) and 1 or -1
			local hop = bump(inSlot, 0, 0.18)
			bodyX += dir * fw.dodge * smooth(inSlot / 0.12) * (1 - smooth((inSlot - 0.3) / 0.5)) * w
			bodyY += 0.35 * hop * w
			bodyRoll -= dir * 0.12 * hop * w
		end
		-- после удара или выстрела — шаг назад, к следующему удару снова подходит
		if atk then
			bodyZ += fw.recoil * bump(atk, 0.45, 1) * w
		end
		-- попадание отбрасывает заметнее
		if s.hit and s.hit >= 0 and s.hit < Animator.HitTime then
			bodyZ += fw.knock * bump(s.hit, 0, Animator.HitTime) * w
		end
	end

	-- на мосту вбок не дальше края настила (s.sideMax считает BattleFX)
	-- Сдвиг тела проецируется на поперечную ось моста (s.sideAxis — мировой Z в осях юнита), и зажимается только
	-- эта составляющая: при развороте отдача и отскок тоже не выносят силуэт за край настила.
	if s.sideMax then
		local ax = s.sideAxis
		if ax then
			local lateral = bodyX * ax.X + bodyZ * ax.Z
			local over = lateral - math.clamp(lateral, -s.sideMax, s.sideMax)
			if over ~= 0 then
				local len2 = ax.X * ax.X + ax.Z * ax.Z
				if len2 > 1e-4 then
					bodyX -= over * ax.X / len2
					bodyZ -= over * ax.Z / len2
				end
			end
		else
			bodyX = math.clamp(bodyX, -s.sideMax, s.sideMax)
		end
	end

	local body = CFrame.new(bodyX, bodyY, bodyZ) * CFrame.Angles(bodyPitch, bodyYaw, bodyRoll)
	-- гибель: как падает, зависит от того, чем убили. Стрела или ядро издали — назад, удар в ближнем бою — вперёд,
	-- ядро вблизи или натиск всадника — отбрасывает назад с разворотом.
	if s.die and s.die >= 0 then
		local d = clamp01(s.die / Animator.DeathTime)
		local fall = d * d
		local side = (seed % 2 < 1) and 1 or -1
		local kind = s.dieKind
		if kind == "melee" then
			body = CFrame.new(0, 0.2 * fall, -0.7 * fall) * CFrame.Angles(-rad(82) * fall, 0, rad(10) * fall * side)
		elseif kind == "heavy" then
			local fly = sin(min(d, 1) * math.pi) * 1.2
			body = CFrame.new(0, 0.3 * fall + fly, 2.2 * smooth(d)) * CFrame.Angles(rad(95) * fall, rad(40) * fall * side, rad(20) * fall * side)
		else
			body = CFrame.new(0, 0.25 * fall, 0.6 * fall) * CFrame.Angles(rad(84) * fall, 0, rad(14) * fall * side)
		end
		if s.kind == "Midnight_Cavalry" then
			-- оборотень всегда валится на спину: головой вперёд он вставал на нос, а тесак уходил в землю
			local fly = kind == "heavy" and sin(d * math.pi) * 1.2 or 0
			body = CFrame.new(0, fly, (kind == "heavy" and 2.2 or 0.6) * fall) * CFrame.Angles(rad(108) * fall, 0, rad(6) * fall) -- таз на земле, шипы хребта уходят в неё, лопатки ложатся
		elseif s.kind == "Midnight_Cavalry_3" then
			-- исполин всегда рушится ничком: на спине баки, на них он не ляжет. Крен один и тот же, на сторону молота:
			-- от другого крена рука с молотом повисала над землёй. От бойца к бойцу меняется только разворот.
			local fly = kind == "heavy" and sin(d * math.pi) * 0.8 or 0
			body = CFrame.new(0, fly, (kind == "heavy" and 1.6 or -0.6) * fall) * CFrame.Angles(0, rad(10) * fall * side, 0) * CFrame.Angles(rad(-84) * fall, rad(4) * fall, rad(2.5) * fall)
		elseif s.kind == "Pirates_Cavalry" then
			-- краб плоский: не встаёт на ребро, а оседает на подломившихся ногах и клонится к удару или от него
			local fly = kind == "heavy" and sin(d * math.pi) * 1.2 or 0
			body = CFrame.new(0, fly - 4 * fall, (kind == "heavy" and 2.2 or 0) * fall)
				* CFrame.Angles(rad(kind == "melee" and -8 or 14) * fall, rad(12) * fall * side, rad(20) * fall * side)
		elseif cls == "Cavalry" then
			-- конь и тигр валятся набок, на левый: головой вперёд или на спину они встали бы свечкой,
			-- а оружие в правой руке ушло бы в землю
			local fly = kind == "heavy" and sin(d * math.pi) * 1.2 or 0
			local back = kind == "heavy" and 2.2 * smooth(d) or (kind == "melee" and -0.5 or 0.5) * fall
			body = CFrame.new(0, fly, back)
				* CFrame.Angles(rad(kind == "melee" and -12 or 12) * fall, rad(kind == "heavy" and 40 or 14) * fall * side, rad(82) * fall)
		end
		if s.kind == "Midnight_Archer" then
			-- призрак не падает, а уносится вверх и тает (прозрачность ставит BattleFX)
			body = CFrame.new(0, 0.45 + 3 * smooth(d), 0) * CFrame.Angles(0, d * 6, 0)
		end
		if cls == "Siege" then
			-- машина не падает, а разваливается: проседает и кренится
			body = CFrame.new(0, -0.9 * fall, 0) * CFrame.Angles(rad(10) * fall, 0, rad(16) * fall * side)
		end
	end
	out.Body = body
	return out
end

return Animator
