-- ModuleScript "SoundBank" -> ReplicatedStorage.Shared
-- Все звуки и музыка игры, кроме ударов и выстрелов, которые играет BattleFX по списку Config.Sounds.
-- Играет их клиентский скрипт Audio. Чтобы заменить звук, поменяйте номер id: это номер ассета
-- со страницы звука в Creator Store. volume — громкость (0..1). Пустой id выключает звук.
-- Номера подобраны по карточкам Creator Store (бесплатные, от Roblox и APM), отчёт dots/reports/07-sounds-music.md.

local SoundBank = {}

SoundBank.Enabled = true
SoundBank.MusicEnabled = true

-- Звуки событий. fallback — встроенный файл клиента, если ассет не загрузился.
-- rank — кто грузится раньше (2 — предупреждения, 1 — важное в бою); late — через сколько секунд сигнал
-- уже бесполезен: если звук до тех пор не загрузился, в этот раз он не играет.
SoundBank.Sfx = {
	-- шаги: один источник на линию, слышно не больше двух линий сразу
	StepSpear = { id = 9118688017, volume = 0.10, every = 0.55 },
	StepCavalry = { id = 9114128509, volume = 0.12, loop = true },
	StepArcher = { id = 9118687058, volume = 0.07, every = 0.45 },
	StepSiege = { id = 9120871852, volume = 0.10, loop = true },
	-- башни и Цитадель
	TowerShot = { id = 3149249837, volume = 0.30, fallback = "rbxasset://sounds/Rocket shot.wav" },
	GateChain = { id = 9113763150, volume = 0.35 },
	Volley = { id = 9120769331, volume = 0.45, rank = 1 },
	-- итог матча: один раз за матч
	Victory = { id = 1836860398, volume = 0.25, fallback = "rbxasset://sounds/victory.wav", rank = 1 },
	Defeat = { id = 9045918379, volume = 0.20, rank = 1 },
	-- интерфейс
	Buy = { id = 127645268874265, volume = 0.20, gap = 0.35 },
	Ready = { id = 9126073001, volume = 0.22, rank = 1 },
	Tick = { id = 9113880475, volume = 0.13, rank = 1, late = 0.5 },
	Click = { id = 15675059323, volume = 0.16, gap = 0.08 }, -- любая кнопка интерфейса
	-- герой и казна (всё короткое и тихое: на телефоне одновременно звучит не больше 8 коротких звуков)
	-- казна (слышит только сдающий): крышка сундука, звон монет по сумме, казна набрала на новый уровень, отказ
	Deposit = { id = 9113849162, volume = 0.24, gap = 0.4 }, -- немного монет (за 0,45 с ушло меньше DepositBigAt)
	DepositBig = { id = 9113849011, volume = 0.26, gap = 0.4 }, -- горсть монет сыплется в сундук
	TreasuryOpen = { id = 9120873380, volume = 0.24, gap = 0.6 }, -- начал сдавать у сундука
	TreasuryClose = { id = 9120872591, volume = 0.2, gap = 0.6 }, -- отпустил кнопку или золото кончилось
	TreasuryFull = { id = 9126073318, volume = 0.26, gap = 1.5 }, -- в казне хватает на следующий уровень армии
	GoldPickup = { id = 9119834424, volume = 0.22, gap = 0.15 }, -- подобрал золото или получил его за кэмп
	CampReward = { id = 9113849492, volume = 0.24, gap = 0.5 }, -- кэмп зачищен: доля золота в карман
	BeastWindup = { id = 9120788137, volume = 0.3, gap = 0.5, rank = 2, late = 0.4 }, -- зверь замахнулся (красный контур): уходи
	-- опасные зоны лагерей: три разных сигнала, каждый звучит, пока ещё можно уйти
	WarnVoid = { id = 9120310477, volume = 0.32, gap = 0.4, rank = 2, late = 1 }, -- под героем проступает лужа тьмы
	WarnOrbs = { id = 9125973984, volume = 0.2, gap = 1, rank = 2, late = 0.9 }, -- появились сферы, пока ещё безвредные
	WarnCollapse = { id = 9118749296, volume = 0.4, gap = 0.5, rank = 2, late = 1.6 }, -- сейчас обвал: ищите зелёный круг
	ArmyUp = { id = 9119816710, volume = 0.25, gap = 1 }, -- армия выросла на уровень
	-- новый уровень героя (LevelUpFX): шарик опыта долетел, полоска полна, взрыв
	XpOrb = { id = 9113880475, volume = 0.1, gap = 0.05 },
	LevelCharge = { id = 9126073318, volume = 0.2, gap = 0.4 },
	LevelUp = { id = 9119816710, volume = 0.3, gap = 0.5 },
	Horn = { id = 9113889788, volume = 0.35, gap = 2, rank = 1 }, -- Рог последнего рубежа, слышат обе стороны
	HeroDeath = { id = 9119903025, volume = 0.22, gap = 1, rank = 1 }, -- свой герой погиб
	HeroRespawn = { id = 9116394545, volume = 0.22, gap = 1 }, -- свой герой встал у алтаря
	ManaEmpty = { id = 9116406610, volume = 0.22, gap = 0.6 }, -- не хватило маны на умение
	Potion = { id = 9114171855, volume = 0.28, gap = 0.5 }, -- выпил зелье
	StaffCast = { id = 9125648149, volume = 0.14, gap = 0.06 }, -- выстрел посоха: короткий магический свист
	StaffHit = { id = 9116406375, volume = 0.3, gap = 0.06 }, -- заряд посоха попал: глухой магический хлопок (вместо звука меча)
	Teleport = { id = 9125805579, volume = 0.20, gap = 1.5 }, -- перенос героя на базу
	DoorOpen = { id = 9113763150, volume = 0.12, gap = 0.6 }, -- свои ворота поднимаются перед игроком
	GateClose = { id = 9116632772, volume = 0.22, gap = 0.6 }, -- и опускаются за ним
	RewardCard = { id = 9126072453, volume = 0.22, gap = 2 }, -- карточка наград после матча
	-- лавка гоблина: крышка сундука открывается и закрывается, касса звякает на удачную покупку
	ShopOpen = { id = 9120873789, volume = 0.22, gap = 0.4 },
	ShopClose = { id = 9120872578, volume = 0.18, gap = 0.4 },
	ShopBuy = { id = 9113728756, volume = 0.22, gap = 0.25 }, -- только когда сервер ответил «куплено»
	ShopDenied = { id = 9116406610, volume = 0.16, gap = 0.4 }, -- не хватает реликвии или зелье ещё не готово
	-- живность лобби (LobbyLife): стая вспорхнула, чайка над ущельем, ворота замка при смене караула
	PigeonFlap = { id = 9113444620, volume = 0.4, gap = 1.2 },
	Gull = { id = 9118858265, volume = 0.3, gap = 8 },
	-- выход босса на Арене (TrialBoss): гул, камни, карточка с именем, шаг великана, голоса
	BossRumble = { id = 9112775165, volume = 0.5, gap = 1 },
	BossRocks = { id = 9118693444, volume = 0.4, gap = 0.5 },
	BossGate = { id = 9116632786, volume = 0.45, gap = 0.6 },
	BossName = { id = 1837830084, volume = 0.6, gap = 1 },
	BossStep = { id = 9114362615, volume = 0.3, gap = 0.2 },
	BossRoar = { id = 9113980319, volume = 0.6, gap = 0.8 }, -- голем и тролль
	-- огр-щёголь хихикает весь бой: четыре разных смешка с закрытым ртом, pitch опускает их до баса (CreepLife)
	OgreGiggle1 = { id = 9116452741, volume = 0.55, gap = 1, pitch = 0.66 },
	OgreGiggle2 = { id = 9116452733, volume = 0.55, gap = 1, pitch = 0.6 },
	OgreGiggle3 = { id = 9116452853, volume = 0.55, gap = 1, pitch = 0.63 },
	OgreGiggle4 = { id = 9116452494, volume = 0.5, gap = 1, pitch = 0.62 },
	OgreLaugh = { id = 9116239118, volume = 0.6, gap = 2, pitch = 0.74 }, -- рассвирепел: хохочет в голос
	BossGrowl = { id = 9125470992, volume = 0.6, gap = 0.8 }, -- кабан
	-- сценки боссов перед боем (BossActs): оскал, нюх, фырканье, хруст пальцев и шеи, камень о камень, зевок
	BossSnarl = { id = 9120790847, volume = 0.45, gap = 0.25 },
	BossSniff = { id = 9119308485, volume = 0.4, gap = 0.2 },
	BossSnort = { id = 9114850608, volume = 0.5, gap = 0.3 },
	BossCrack = { id = 9113542363, volume = 0.5, gap = 0.1 },
	BossGrind = { id = 9113807053, volume = 0.4, gap = 0.4 },
	BossGroan = { id = 9114628818, volume = 0.45, gap = 0.6 },
	GraveSpit = { id = 112399021219412, volume = 0.8, gap = 1 }, -- могильщик гоняет слюну и плюёт: 1:1 с клипом GraveSpit, свой (tripo/skripty/mog_sfx.py)
	BossHowl = { id = 9120790529, volume = 0.5, gap = 0.8 }, -- волки
	-- йети-рыбак (YetiFx), свои звуки (tripo/skripty/yeti_igra_zvuk.py): весь выход 1:1 с показом, рыбина из-подо льда, бур и трещины
	YetiShow = { id = 81173714394587, volume = 0.9, gap = 1 },
	YetiBite = { id = 76999652422285, volume = 0.8, gap = 0.5 },
	YetiBreak = { id = 101900169325617, volume = 0.9, gap = 1 },
	-- ходячий город (CityFx): ракета из трубы, взрыв, пар из подошв, часы на башне, луч маяка
	CityLaunch = { id = 3149249837, volume = 0.32, gap = 0.12 },
	CircusFire = { id = 140545166864392, volume = 0.6, gap = 0.3 }, -- факир выдыхает огонь, свой (tripo/skripty/cirk_sfx.py)
	CircusDrum = { id = 99345291491601, volume = 0.45, gap = 0.1 }, -- кулак по барабану, свой
	CityBlast = { id = 9125869108, volume = 0.45, gap = 0.12 },
	CitySteam = { id = 9114850608, volume = 0.5, gap = 0.3 },
	CityBell = { id = 1837830084, volume = 0.45, gap = 0.5 },
	CityBeam = { id = 9120310477, volume = 0.45, gap = 0.5, rank = 2, late = 0.6 },
	-- трибуны Арены: ждут, ликуют, встречают рёв, недовольны; подъёмник под песком
	CrowdIdle = { id = 9112766166, volume = 0.16, gap = 4 },
	CrowdCheer = { id = 9120974911, volume = 0.4, gap = 1 },
	CrowdRoar = { id = 9119562307, volume = 0.4, gap = 2 },
	CrowdBoo = { id = 9120974976, volume = 0.35, gap = 2 },
	ArenaLift = { id = 9113807632, volume = 0.4, gap = 2 },
	Seal = { id = 9114026231, volume = 0.28, gap = 0.3 }, -- печати получены или потрачены на награду
}

SoundBank.DepositBigAt = 15 -- с такой суммы за 0,45 с сдача звенит горстью монет
SoundBank.MaxShort = 8 -- сколько коротких звуков может звучать сразу (телефон): общий счёт для Audio, BattleFX и HeroCombat
SoundBank.Reserve = 2 -- из них столько мест держится только для важных сигналов (Рог, залп, смерть героя, итог)
SoundBank.HornDuck = 0.75 -- Рог приглушает музыку слегка (около −2,5 дБ) и ненадолго
SoundBank.HornDuckTime = 0.8

-- Тема босса: у показа и боя одна дорожка. from — с какой секунды файла она идёт, fight — через сколько от начала вступает бой,
-- loop — кусок файла, который повторяется до конца боя. volume — громкость в показе, back — фоном в бою
local function theme(id, from, fight, first, last)
	return { id = id, volume = 0.5, back = 0.17, fade = 0.25, from = from, fight = fight, loop = NumberRange.new(first, last) }
end

-- Музыка: APM (лицензия только внутри Roblox). Темы рас звучат в лобби у выбранной расы
-- и в первый ход матча, когда игрок входит в свой замок.
SoundBank.Music = {
	Draft = { id = 1837429315, volume = 0.12 },
	Battle = { id = 1843083729, volume = 0.10 },
	Boss = { id = 1838618449, volume = 0.22 }, -- бой на Арене: одни барабаны, тяжёлые и медленные
	Kingdom = { id = 1841702081, volume = 0.15 },
	Midnight = { id = 1837417199, volume = 0.15 },
	Temple = { id = 1837116454, volume = 0.15 },
	Pirates = { id = 1835322563, volume = 0.15 },
	-- Темы боссов Арены: мелодии свои (tools/music/boss_themes.py), в одном файле по две, строки печатает tools/music/albums.py
	BossWolf = theme(95907464175039, 0.000, 14.000, 15.200, 47.200), -- вестерн
	BossRobot = theme(108535041968432, 0.000, 14.000, 15.200, 47.200), -- заводная ярмарка
	BossPair = theme(95907464175039, 51.000, 13.333, 65.476, 95.952), -- танго
	BossBoar = theme(117803469101180, 0.000, 14.286, 15.143, 49.429), -- рок-н-ролл
	BossYeti = theme(86917918324514, 6.200, 23.483, 37.183, 71.469), -- йети-рыбак: сонная гармошка, с поклёвки тяжёлые барабаны
	BossPack = theme(117803469101180, 53.000, 15.273, 69.582, 104.491), -- северные барабаны и хор
	BossGolem = theme(81254437672414, 0.000, 16.500, 18.300, 54.300), -- тяжёлый металл
	BossTroll = theme(70708597158423, 0.000, 16.500, 17.400, 53.400), -- нью-йоркский джаз под выход Стива на троне
	BossBoars = theme(138762693029162, 0.000, 14.400, 15.360, 40.960), -- балканская медь
	BossCouncil = theme(138762693029162, 44.600, 15.000, 60.691, 93.418), -- тёмный вальс
	BossFunk = theme(75598486712552, 0.000, 15.000, 16.286, 50.571), -- фанк
	BossKing = theme(75598486712552, 54.429, 15.556, 71.317, 106.873), -- коронация
	BossGrave = theme(128196798646089, 0.000, 16.000, 17.920, 69.120), -- могильщик: похоронный марш
	BossMaze = theme(129848147856970, 0.000, 14.000, 15.200, 47.200), -- минотавр: греческий танец
	BossCircus = theme(78561429638400, 0.000, 17.500, 18.000, 50.000), -- труппа: фальшивый марш, взрыв и огонь записаны прямо в выход (tripo/skripty/cirk_music.py, cirk_sfx.py)
	BossCity = theme(97139696008330, 0.000, 18.667, 20.267, 62.933), -- ходячий город: марш, орган и колокола
	BossFallen = theme(70527513561739, 6.200, 16.800, 24.440, 62.840), -- паладин тьмы: хор и орган; первые 6,2 с файла звучат до выхода
	-- заставка матча (MatchIntroRules): from — с какой секунды играть, fade — переход короче обычного
	IntroTense = { id = 1835262508, volume = 0.2, from = 0, fade = 0.3 }, -- тревожные струнные: король над картой
	IntroDark = { id = 1835248722, volume = 0.24, from = 0, fade = 0.25 }, -- низкие барабаны и медь: антагонист
	IntroHero = { id = 9043169852, volume = 0.26, from = 12, fade = 0.2 }, -- вдохновляющий подъём, развязка на 61-й секунде: на неё падает Цитадель
}

SoundBank.Music.BossFallen.lead = 6.2 -- столько секунд файла до from написано под подъём и глашатая: вместо конца круга
SoundBank.Music.BossYeti.lead = SoundBank.Music.BossYeti.from -- вступление от самого начала файла: у него сон, а не барабаны конца круга

SoundBank.MusicFade = 1.5 -- секунд на плавный переход между дорожками
SoundBank.DuckVolley = 0.3 -- во столько раз тише музыка, пока звучит залп Цитадели
SoundBank.DuckTime = 3

function SoundBank.assetId(entry)
	if not entry or not entry.id or entry.id == 0 or entry.id == "" then
		return nil
	end
	if type(entry.id) == "number" then
		return "rbxassetid://" .. string.format("%d", entry.id)
	end
	return entry.id
end

-- Скрипт Audio подменяет эти функции, когда загрузится. До этого они молчат.
-- SoundBank.ui("Buy") — звук интерфейса; SoundBank.at("GateClose", позиция, { pitch, volume, life, fade, important }) — звук в точке мира;
-- SoundBank.staffHit(data) — если удар нанёс посох мага, играет его звук и возвращает true.
function SoundBank.ui(_name, _pitch) end

-- Общий микшер звуков (телефон). Любой скрипт перед звуком зовёт SoundBank.claim(длина, важный?):
-- nil — пропустить; иначе место занято, и сразу после создания звука его надо отдать SoundBank.bind(место, звук).
-- Пока звук привязан, место держится до его настоящей остановки (кончился, уничтожен), петли шагов — пока
-- петля жива. Непривязанное место освобождается через длину. Обычные звуки берут до MaxShort − Reserve мест,
-- важные — до MaxShort.
local busy = {} -- { t = до какого времени (без звука), t0 = когда занято, sound = Sound? }
local function active(rec, now)
	local s = rec.sound
	if not s then
		return rec.t > now
	end
	if not s.Parent then
		return false
	end
	if s:GetAttribute("Released") then
		return false -- петлю остановили: место свободно сразу, хоть она ещё и затухает
	end
	if s.IsPlaying or s.Looped then
		return true
	end
	return not s.IsLoaded and now - rec.t0 < 3 -- ещё грузится
end
function SoundBank.busy()
	local now = os.clock()
	local n = 0
	for i = #busy, 1, -1 do
		if active(busy[i], now) then
			n += 1
		else
			table.remove(busy, i)
		end
	end
	return n
end
-- Слышно ли отсюда звук в точке pos с радиусом far. Дальний неслышный звук не должен занимать место в микшере,
-- поэтому спрашивать надо до claim. Слушатель в Roblox по умолчанию — камера.
function SoundBank.audible(pos, far)
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - pos).Magnitude <= far
end
-- Мест нет, а звук важный: обрывает самый старый обычный звук. Петли шагов не трогает, ими управляет Audio.
-- important = "top" (обвал лагеря, Рог, гибель своего героя, итог матча): если обычных не осталось, обрывает и самый старый важный, кроме другого "top".
local function evict(overImportant)
	for i, rec in ipairs(busy) do -- в списке звуки идут от старых к новым
		local s = rec.sound
		local weaker = not rec.important or (overImportant and rec.important ~= "top")
		if s and weaker and not s.Looped then
			table.remove(busy, i)
			s:Stop()
			return true
		end
	end
	return false
end
function SoundBank.claim(length, important)
	local limit = SoundBank.MaxShort - (important and 0 or SoundBank.Reserve)
	if SoundBank.busy() >= limit and not (important and (evict() or (important == "top" and evict(true)))) then
		return nil
	end
	local now = os.clock()
	local rec = { t = now + math.clamp(length or 1, 0.2, 2), t0 = now, important = important }
	table.insert(busy, rec)
	return rec
end
-- Отпустить место раньше, чем звук исчезнет (петля начала затухать)
function SoundBank.release(sound)
	if sound then
		sound:SetAttribute("Released", true)
	end
end
function SoundBank.bind(rec, sound)
	if rec and sound then
		rec.sound = sound
	end
	return sound
end
function SoundBank.at(_name, _pos, _opts) end
function SoundBank.staffHit(_data)
	return false
end
-- Звуки классов (HeroAudio): попадание { attacker, position, power, ranged, skill } и выстрел посоха.
-- true — сыграно своим звуком класса, прежний не нужен
function SoundBank.heroHit(_data)
	return false
end
function SoundBank.heroCast(_from, _power, _who)
	return false
end

return SoundBank
