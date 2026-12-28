-- ModuleScript "BossStyles" -> StarterPlayerScripts.Client
-- Какой клип (BossClips) на какое действие босса. Ключ — облик (атрибут Look).
--   idle, walk, dash, stuck, roar, sleep — имена клипов; pace — скорость шага в клипе walk, стадов в секунду;
--   runPace — скорость бега в клипе dash; shout — секунда клипа roar, на которой босс бьёт о песок и ревёт (показ);
--   moves[Move] = { clip, strike } — strike: секунда клипа, на которой приходит удар;
--   steps[клип] = { { доля клипа, вбок, вперёд, сила } } — когда копыто бьёт о землю;
--   popAt — на какой секунде гибели босс лопается; colors — цвета кубиков;
--   face(состояние, время, клип, секунда) → имя, секунда, плавность — клип лица поверх тела; also(состояние, время, dt) — повороты сверх клипов.
--   quick — во сколько раз быстрее клипа walk может перебирать ногами, не больше (иначе 1.8)
--   choose(состояние, время) → имя, секунда, плавность — свои действия босса (взлёт), раньше общих; after(состояние, время, dt) — когда кости
--   уже стоят: одежда поверх модели; leave() — показ выхода кончился; dieRate — во сколько раз быстрее играть гибель
--   death — имя клипа гибели, если не Death
--   feet — ступни, которые держит на песке BossFeet: { [кость] = с какой доли клипа walk стоит }
--   show — весь выход по долям темы (BossPuppet); torch(доля, номер) → сила огня и цвет факела в показе; gone(состояние) — босса больше нет
--   roll — из ворот не идёт, а катится: клип на один оборот; rollPace — сколько стадов за оборот

local Robot = require(script.Parent:WaitForChild("RobotFx"))
local Grave = require(script.Parent:WaitForChild("GravediggerFx"))

local City = require(script.Parent:WaitForChild("CityFx"))
local Circus = require(script.Parent:WaitForChild("CircusFx"))
local Yeti = require(script.Parent:WaitForChild("YetiFx"))

local Paladin = require(script.Parent:WaitForChild("PaladinFx"))

local rgb = Color3.fromRGB

return {
	minotaur = {
		idle = "Idle", walk = "Walk", dash = "ChargeRun", stuck = "ChargeStuck", roar = "RageRoar", sleep = "Kneel",
		pace = 7.3, runPace = 22, shout = 0.98,
		moves = {
			charge = { clip = "ChargeWindup", strike = 1.5 },
			sweep = { clip = "AxeSweep", strike = 1.1 },
			slam = { clip = "AxeSlam", strike = 1.33 },
		},
		steps = {
			Walk = { { 0.03, -2.4, 2, 0.5 }, { 0.53, 2.4, 2, 0.5 } },
			ChargeRun = { { 0.03, -2.2, 2, 0.6 }, { 0.53, 2.2, 2, 0.6 } },
			ChargeWindup = { { 0.36, -2.4, 0, 0.35 }, { 0.65, -2.4, 0, 0.35 } },
			AxeSweep = { { 0.4, 2.6, -1, 0.5 } },
			AxeSlam = { { 0.48, -2.8, 2.4, 0.7 } },
			RageRoar = { { 0.32, 0, 0, 0.9 } },
			Death = { { 0.38, 0, 1, 0.8 }, { 0.71, 0, 5, 1 } },
		},
		popAt = 1.35,
		colors = { rgb(150, 82, 44), rgb(74, 44, 36), rgb(150, 122, 70) },
	},
	robot = {
		idle = "Idle", walk = "Walk", dash = "Walk", stuck = "Idle", roar = "Rage", sleep = "Sleep",
		pace = 4.2, runPace = 4.2, shout = 0.75, quick = 2.4, roll = "Roll", rollPace = 25.2,
		feet = { FootR = 0, FootL = 0.5 },
		moves = {
			saw = { clip = "AttackSaw", strike = 0.92 },
			steam = { clip = "AttackSteam", strike = 0.92 },
			hammer = { clip = "AttackHammer", strike = 1.29 },
			ladle = { clip = "AttackLadle", strike = 1.13 },
		},
		steps = {
			Walk = { { 0.05, 2.6, 2.4, 0.35 }, { 0.55, -2.6, 2.4, 0.35 } },
			AttackHammer = { { 0.565, -3.9, 5.3, 1 } },
			Death = { { 0.6, 0, 0, 0.8 } },
			Unpack = { { 0.172, 0, 0, 0.8 } },
		},
		popAt = 1.35,
		colors = { rgb(184, 104, 58), rgb(92, 62, 48), rgb(255, 150, 50) },
		face = Robot.face,
		also = Robot.also,
	},
	gravedigger = {
		idle = "Idle", walk = "Walk", dash = "Walk", stuck = "Idle", roar = "RaiseBones", sleep = "Idle",
		pace = 5.6, runPace = 5.6, shout = 1.12, quick = 2,
		moves = {
			slap = { clip = "ShovelSlap", strike = 1.3 },
			throw = { clip = "DirtThrow", strike = 1.14 },
			pit = { clip = "DigPit", strike = 1.75 },
		},
		steps = {
			Walk = { { 0.03, -0.7, 1.4, 0.3 }, { 0.53, 0.7, 1.4, 0.3 } },
			ShovelSlap = { { 0.542, -0.9, 7.5, 1 } },
			RaiseBones = { { 0.4, 1.3, 2, 0.6 }, { 0.571, 1.3, 2, 0.6 } },
			GraveSpit = { { 0.531, 2.05, 2.35, 0.4 } },
			Death = { { 0.3, 0, 0, 0.5 } },
		},
		popAt = 1.4,
		colors = { rgb(34, 32, 38), rgb(58, 48, 42), rgb(120, 170, 210) },
		also = Grave.also,
	},
	fakir = { -- труппа: у каждого артиста свои клипы, выход ведёт CircusShow
		idle = "FakirIdle", walk = "FakirWalk", dash = "FakirWalk", stuck = "FakirIdle", roar = "FireEater", sleep = "FakirIdle", death = "FakirDeath",
		pace = 5.45, runPace = 5.45, shout = 1.4, quick = 2.4,
		moves = {
			stream = { clip = "FireStream", strike = 1.62 },
			ring = { clip = "FireRing", strike = 1.72 },
		},
		steps = {
			FakirWalk = { { 0.03, -0.6, 1.3, 0.25 }, { 0.53, 0.6, 1.3, 0.25 } },
			FakirDeath = { { 0.5, 0, 0, 0.5 } },
		},
		popAt = 1.9,
		colors = { rgb(170, 40, 40), rgb(226, 176, 70), rgb(60, 96, 170) },
		choose = Circus.choose, also = Circus.also,
	},
	juggler = {
		idle = "RockJuggle", walk = "RideJuggle", dash = "RideJuggle", stuck = "RockJuggle", roar = "BombDrop", sleep = "RockJuggle", death = "JugglerDeath",
		pace = 8, runPace = 8, shout = 0, quick = 2.2,
		moves = { bomb = { clip = "BombThrow", strike = 1.06 } },
		steps = { JugglerDeath = { { 0.42, 0, 0, 0.4 } } },
		popAt = 1.7,
		colors = { rgb(122, 140, 58), rgb(206, 44, 44), rgb(240, 190, 70) },
		choose = Circus.choose, also = Circus.also,
	},
	drummer = {
		idle = "DrummerIdle", walk = "DrumMarch", dash = "DrumMarch", stuck = "DrummerIdle", roar = "DrumBeat", sleep = "DrummerIdle", death = "DrummerDeath",
		pace = 4.4, runPace = 4.4, shout = 0, quick = 2.6,
		moves = { hoop = { clip = "HoopRoll", strike = 1.2 } },
		steps = { DrummerDeath = { { 0.5, 0, 0, 0.35 } } },
		popAt = 1.6,
		colors = { rgb(122, 140, 58), rgb(60, 96, 170), rgb(236, 226, 206) },
		choose = Circus.choose, also = Circus.also,
	},
	paladin = { -- приём — один клип целиком, какой и с какой секунды, говорит PaladinFx.choose
		idle = "Idle", walk = "Walk", dash = "Walk", stuck = "Idle", roar = "Verdict", sleep = "Pray",
		pace = 7, runPace = 7, shout = 1.2, quick = 2,
		moves = {},
		steps = {
			Walk = { { 0.03, 1.4, 2.5, 0.4 }, { 0.53, -1.4, 2.5, 0.4 } },
			WalkHoly = { { 0.03, 1.4, 2.5, 0.3 }, { 0.53, -1.4, 2.5, 0.3 } },
			WalkDark = { { 0.03, 1.4, 2.5, 0.6 }, { 0.53, -1.4, 2.5, 0.6 } },
			Death = { { 0.19, 0, 1, 0.8 } },
		},
		popAt = 2.9, dieRate = 2.15,
		colors = { rgb(226, 218, 204), rgb(150, 120, 96), rgb(158, 70, 255) },
		show = Paladin.show, choose = Paladin.choose, also = Paladin.also, after = Paladin.after, leave = Paladin.leave,
		gone = Paladin.gone, torch = Paladin.torch,
	},
	yeti = { -- рёва у него нет: roar нужен только как имя
		idle = "Idle", walk = "Walk", dash = "Walk", stuck = "Idle", roar = "Idle", sleep = "Idle",
		pace = 4.35, runPace = 4.35, shout = 0, quick = 2.4,
		moves = {
			hook = { clip = "HookThrow", strike = 1.56 },
			slap = { clip = "FishSlap", strike = 1.24 },
			bite = { clip = "IceBite", strike = 2.33 },
			["break"] = { clip = "IceBreak", strike = 1.5 },
		},
		steps = {
			Walk = { { 0.03, -2.35, 1.6, 0.5 }, { 0.53, 2.35, 1.6, 0.5 } },
			IceBite = { { 0.125, 4.4, 3.4, 0.4 }, { 0.256, 4.4, 3.4, 0.4 } },
			IceBreak = { { 0.376, -1.3, 4.7, 1 } },
			Death = { { 0.372, 0, 1, 0.6 }, { 0.683, 0, 4, 1 } },
		},
		popAt = 2.7, dieRate = 2,
		colors = { rgb(226, 234, 244), rgb(112, 74, 48), rgb(150, 190, 214) },
		after = Yeti.after, leave = Yeti.leave,
	},
	city = { -- на выходе бьёт ногой (Stomp), а клип ярости с трещиной купола ставит City.choose
		idle = "Idle", walk = "Walk", dash = "Walk", stuck = "Overheat", roar = "Stomp", sleep = "Sleep",
		pace = 5.9, runPace = 5.9, shout = 1.2, quick = 2.4,
		moves = {
			punch = { clip = "Punch", strike = 1.1 },
			stomp = { clip = "Stomp", strike = 1.2 },
			beam = { clip = "Beam", strike = 1.3 },
		},
		steps = {
			Walk = { { 0.03, 2.4, 1.5, 0.7 }, { 0.53, -2.4, 1.5, 0.7 } },
			Punch = { { 0.345, 2.7, 7.8, 1 } },
			Stomp = { { 0.501, -2.9, 1.6, 1 } },
			Land = { { 0.394, 0, 0, 1 } },
			Death = { { 0.345, 0, 0, 0.9 }, { 0.712, 0, 6, 1 } },
		},
		popAt = 2.32, dieRate = 1.75,
		colors = { rgb(128, 104, 88), rgb(84, 74, 78), rgb(255, 206, 110) },
		choose = City.choose, also = City.also, after = City.after, leave = City.leave,
	},
}
