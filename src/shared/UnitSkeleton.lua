-- ModuleScript "UnitSkeleton" -> ReplicatedStorage.Shared
-- Позы скелета для HD-бойцов со скелетом (риггинг Meshy, см. tools/hdcloud/units-rig.json).
-- Модуль только считает повороты костей; ставит их клиент (BattleFX) через Bone.Transform, каждый кадр и
-- без сети. Всё тело целиком (подпрыгнуть, упасть, отшатнуться) по-прежнему двигает UnitAnimator.pose.
--
-- Повороты задаются в осях юнита: перед смотрит в -Z, верх +Y, правая рука в +X.
--   X плюс: висящая рука или нога уходит вперёд; корпус и голова с минусом наклоняются вперёд.
--   Z плюс: правая рука в сторону от тела (левая — с минусом).
--   Y минус: корпус и голова поворачиваются вправо.
-- Клиент сам переводит поворот в оси каждой кости, поэтому модуль не зависит от того, как кости повёрнуты в модели.
--
-- Кости (как их называет Meshy): Hips, Spine02 (низ спины), Spine01, Spine (грудь), neck, Head,
-- LeftArm / RightArm (плечо), LeftForeArm / RightForeArm, LeftHand / RightHand,
-- LeftUpLeg / RightUpLeg (бедро), LeftLeg / RightLeg (голень), LeftFoot / RightFoot.

local Skeleton = {}

local sin, cos, abs, min, max, floor = math.sin, math.cos, math.abs, math.min, math.max, math.floor

Skeleton.Bones = {
	"Spine02", "Spine", "neck", "Head",
	"LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand",
	"LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot",
}

------------------------------------------------------------------
-- Характеры моделей
------------------------------------------------------------------
-- twoHand: оружие в двух руках, руки двигаются вместе (иначе вторая кисть отрывается от древка)
-- robot: движения рывками, без плавности
-- heavy: тяжёлая походка вперевалку, сутулость
-- attacks: приёмы по очереди; cheer: как празднует победу; idle: привычки в ожидании
Skeleton.Styles = {
	Kingdom_Spear = { attacks = { "thrust", "thrust", "bash" }, cheer = "raise", idle = { "look", "shift", "tap" } },
	Kingdom_Archer = { attacks = { "bow" }, cheer = "raiseLeft", idle = { "look", "quiver", "shift" } },
	Midnight_Spear = { twoHand = true, heavy = true, attacks = { "slam", "swing2" }, cheer = "chest", idle = { "neck", "shift", "look" } },
	Temple_Spear = { robot = true, attacks = { "chop", "thrust" }, cheer = "bow", idle = { "glitch", "look" } },
	Temple_Archer = { robot = true, attacks = { "palm", "palm2" }, cheer = "bow", idle = { "glitch", "breathe" } },
	Pirates_Spear = { attacks = { "slash", "bash", "slash" }, cheer = "jig", idle = { "twirl", "shift", "look" } },
	Pirates_Archer = { twoHand = true, attacks = { "musket" }, cheer = "musket", idle = { "shoulder", "look" } },
	-- Всадники и звери: скелет свой (tools/hdcloud/beasts-rig.json), позы считает mountPose ниже.
	-- mount: как устроены ноги. wolf — передние лапы это руки (RightArm/LeftArm), задние BackRight/BackLeft;
	-- quad — у скакуна FrontLeft/FrontRight/BackLeft/BackRight (Up — бедро, Low — голень), всадник сверху;
	-- crab — клешни ClawRight/ClawLeft, ноги пучком LegsRight/LegsLeft, всадник сверху.
	Midnight_Cavalry = { mount = "wolf", attacks = { "wolfR", "wolfL", "wolfBoth" } },
	Temple_Cavalry = { mount = "quad", tail = false, attacks = { "tigerSpear", "tigerPaw" } },
	Kingdom_Cavalry = { mount = "quad", attacks = { "lance", "lanceRear" } },
	Pirates_Cavalry = { mount = "crab", attacks = { "crabSlash", "crabClaws" } },
	-- Гиганты последних волн, у которых своё тело (tools/hdcloud/giant_sculpt.py). Имя с обликом: «Раса_Класс_Облик».
	-- wings — у четвероногого ещё шея, пасть, кончик хвоста и крылья; bird — две ноги LegRight/LegLeft (Up, Low, Foot…),
	-- крылья из двух звеньев, всадник сверху; giant — ходит на двух ногах, рук две, голов тоже (Head и Head2).
	Temple_Cavalry_3 = { mount = "quad", wings = true, attacks = { "dragonSpear", "dragonBite" } },
	Pirates_Cavalry_3 = { mount = "bird", attacks = { "birdPeck", "birdClaw" } },
	Midnight_Cavalry_3 = { mount = "giant", attacks = { "maulDown", "clawSwipe", "maulSide" } },
}
local DEFAULT_STYLE = { attacks = { "thrust" }, cheer = "raise", idle = { "look", "shift" } }

-- Чьи движения у модели: у гиганта с собственным телом свои, у остальных обликов общие на класс.
function Skeleton.kind(race, class, look)
	local kind = tostring(race) .. "_" .. class
	local own = kind .. "_" .. (look or 1)
	return Skeleton.Styles[own] and own or kind
end

function Skeleton.style(kind)
	return Skeleton.Styles[kind] or DEFAULT_STYLE
end

------------------------------------------------------------------
-- Ключевые кадры приёмов. t — доля длительности атаки (UnitAnimator.AttackTime), удар приходится на ~0.4.
-- Значение кости — { x, y, z } в радианах (см. оси в шапке).
------------------------------------------------------------------
local ATTACKS = {
	-- укол копьём: замах назад, древко ложится вперёд, выпад
	thrust = {
		{ 0, {} },
		{ 0.24, { RightArm = { -0.45, 0, 0.1 }, RightHand = { -0.4, 0, 0 }, Spine02 = { 0.08, -0.25, 0 }, LeftArm = { 0.3, 0, 0 } } },
		{ 0.42, { RightArm = { 0.95, 0, 0 }, RightForeArm = { 0.25, 0, 0 }, RightHand = { -2.0, 0, 0 }, Spine02 = { -0.28, 0.3, 0 },
			LeftArm = { 0.35, 0, -0.15 }, LeftUpLeg = { 0.45, 0, 0 }, LeftLeg = { -0.35, 0, 0 }, RightUpLeg = { -0.25, 0, 0 } } },
		{ 0.62, { RightArm = { 0.8, 0, 0 }, RightForeArm = { 0.2, 0, 0 }, RightHand = { -1.8, 0, 0 }, Spine02 = { -0.22, 0.25, 0 },
			LeftArm = { 0.3, 0, -0.1 }, LeftUpLeg = { 0.35, 0, 0 }, LeftLeg = { -0.3, 0, 0 }, RightUpLeg = { -0.2, 0, 0 } } },
		{ 1, {} },
	},
	-- удар щитом: корпус доворачивается, левая рука с щитом бьёт вперёд
	bash = {
		{ 0, {} },
		{ 0.25, { LeftArm = { -0.25, 0, -0.2 }, Spine02 = { 0.05, -0.35, 0 }, RightArm = { -0.2, 0, 0 } } },
		{ 0.42, { LeftArm = { 0.95, 0, 0.1 }, LeftForeArm = { 0.5, 0, 0 }, Spine02 = { -0.25, 0.4, 0 }, Head = { 0.1, -0.2, 0 },
			LeftUpLeg = { 0.4, 0, 0 }, LeftLeg = { -0.3, 0, 0 }, RightUpLeg = { -0.25, 0, 0 } } },
		{ 0.6, { LeftArm = { 0.7, 0, 0.05 }, LeftForeArm = { 0.4, 0, 0 }, Spine02 = { -0.18, 0.3, 0 }, LeftUpLeg = { 0.3, 0, 0 } } },
		{ 1, {} },
	},
	-- рубящий удар сверху (сабля, глефа): рука взлетает над плечом и падает наискось
	slash = {
		{ 0, {} },
		{ 0.26, { RightArm = { 2.1, 0, 0.55 }, RightForeArm = { 0.7, 0, 0 }, RightHand = { 0.3, 0, 0 }, Spine02 = { 0.15, -0.35, 0 }, Head = { -0.1, 0, 0 } } },
		{ 0.42, { RightArm = { 0.45, 0, -0.45 }, RightForeArm = { 0.15, 0, 0 }, RightHand = { -0.3, 0, 0 }, Spine02 = { -0.32, 0.4, 0 },
			LeftArm = { -0.2, 0, -0.35 }, LeftUpLeg = { 0.4, 0, 0 }, LeftLeg = { -0.3, 0, 0 } } },
		{ 0.65, { RightArm = { 0.3, 0, -0.3 }, Spine02 = { -0.2, 0.25, 0 }, LeftUpLeg = { 0.25, 0, 0 } } },
		{ 1, {} },
	},
	chop = {
		{ 0, {} },
		{ 0.28, { RightArm = { 2.4, 0, 0.2 }, RightForeArm = { 0.4, 0, 0 }, RightHand = { -0.2, 0, 0 }, Spine02 = { 0.2, -0.15, 0 } } },
		{ 0.42, { RightArm = { 0.7, 0, 0 }, RightHand = { -0.9, 0, 0 }, Spine02 = { -0.4, 0.2, 0 }, LeftUpLeg = { 0.4, 0, 0 }, LeftLeg = { -0.35, 0, 0 } } },
		{ 0.7, { RightArm = { 0.6, 0, 0 }, RightHand = { -0.8, 0, 0 }, Spine02 = { -0.3, 0.15, 0 } } },
		{ 1, {} },
	},
	-- два удара двуручным оружием: руки двигаются одинаково, работает корпус
	slam = {
		{ 0, {} },
		{ 0.3, { RightArm = { 2.0, 0, 0 }, LeftArm = { 2.0, 0, 0 }, Spine02 = { 0.3, 0, 0 }, Spine = { 0.1, 0, 0 }, Head = { -0.2, 0, 0 } } },
		{ 0.45, { RightArm = { 0.5, 0, 0 }, LeftArm = { 0.5, 0, 0 }, Spine02 = { -0.55, 0, 0 }, Spine = { -0.15, 0, 0 },
			LeftUpLeg = { 0.5, 0, 0 }, RightUpLeg = { 0.5, 0, 0 }, LeftLeg = { -0.7, 0, 0 }, RightLeg = { -0.7, 0, 0 }, LeftFoot = { 0.2, 0, 0 }, RightFoot = { 0.2, 0, 0 } } },
		{ 0.7, { RightArm = { 0.4, 0, 0 }, LeftArm = { 0.4, 0, 0 }, Spine02 = { -0.4, 0, 0 }, LeftUpLeg = { 0.3, 0, 0 }, RightUpLeg = { 0.3, 0, 0 },
			LeftLeg = { -0.45, 0, 0 }, RightLeg = { -0.45, 0, 0 } } },
		{ 1, {} },
	},
	swing2 = {
		{ 0, {} },
		{ 0.28, { RightArm = { 0.6, 0, 0 }, LeftArm = { 0.6, 0, 0 }, Spine02 = { 0.1, -0.7, 0 }, Spine = { 0, -0.3, 0 } } },
		{ 0.44, { RightArm = { 0.9, 0, 0 }, LeftArm = { 0.9, 0, 0 }, Spine02 = { -0.25, 0.75, 0 }, Spine = { 0, 0.3, 0 }, LeftUpLeg = { 0.35, 0, 0 } } },
		{ 0.7, { RightArm = { 0.6, 0, 0 }, LeftArm = { 0.6, 0, 0 }, Spine02 = { -0.15, 0.45, 0 } } },
		{ 1, {} },
	},
	-- Выстрелы: сервер сообщает о выстреле в момент, когда стрела уже летит. Поэтому приём стрелка делится на два:
	-- натяжение (DRAWS, s.draw от 0 до 1 — перед следующим выстрелом) и спуск (здесь, от момента выстрела).
	-- лук: спуск — правая рука рывком уходит назад от щеки, лук ещё миг на линии и опускается
	bow = {
		{ 0, { Spine02 = { 0.03, -0.6, 0 }, Head = { 0, 0.5, 0 }, LeftArm = { 1.5, 0, 0 }, LeftHand = { -1.5, 0, 0 },
			RightArm = { 1.1, 0, 0.6 }, RightForeArm = { 2.1, 0, 0 } } },
		{ 0.12, { Spine02 = { 0.1, -0.62, 0 }, Head = { 0, 0.5, 0 }, LeftArm = { 1.5, 0, 0 }, LeftHand = { -1.5, 0, 0 },
			RightArm = { 0.55, 0, 1.1 }, RightForeArm = { 0.4, 0, 0 } } },
		{ 0.45, { Spine02 = { 0.05, -0.5, 0 }, Head = { 0, 0.4, 0 }, LeftArm = { 1.3, 0, 0 }, LeftHand = { -1.3, 0, 0 },
			RightArm = { 0.4, 0, 0.8 }, RightForeArm = { 0.3, 0, 0 } } },
		{ 1, {} },
	},
	-- мушкет: стрелок стоит боком (корпус развёрнут вправо, голова к цели), приклад у плеча.
	-- Выстрел: ствол подбрасывает, корпус отдаёт назад, полшага назад
	musket = {
		{ 0, { Spine02 = { 0, -1.0, 0 }, Spine = { 0, -0.35, 0 }, Head = { 0, 1.1, 0 }, RightArm = { 0.3, 0, 0.3 }, LeftArm = { 0.3, 0, 0.3 } } },
		{ 0.1, { Spine02 = { 0.25, -1.0, 0 }, Spine = { 0.1, -0.35, 0 }, Head = { 0.2, 1.1, 0 }, RightArm = { 0.75, 0, 0.3 }, LeftArm = { 0.75, 0, 0.3 },
			RightUpLeg = { -0.3, 0, 0 }, RightLeg = { -0.25, 0, 0 } } },
		{ 0.45, { Spine02 = { 0.05, -0.8, 0 }, Spine = { 0, -0.25, 0 }, Head = { 0.05, 0.9, 0 }, RightArm = { 0.35, 0, 0.2 }, LeftArm = { 0.35, 0, 0.2 } } },
		{ 1, {} },
	},
	-- ладонь: шар ци срывается с ладони, корпус и ладонь выбрасываются вперёд
	palm = {
		{ 0, { RightArm = { 1.2, 0, 0 }, RightForeArm = { -0.4, 0, 0 }, Spine02 = { -0.3, 0.45, 0 }, LeftArm = { -0.4, 0, -0.3 },
			LeftUpLeg = { 0.5, 0, 0 }, LeftLeg = { -0.45, 0, 0 } } },
		{ 0.35, { RightArm = { 0.9, 0, 0 }, RightForeArm = { -0.2, 0, 0 }, Spine02 = { -0.15, 0.3, 0 }, LeftUpLeg = { 0.3, 0, 0 } } },
		{ 1, {} },
	},
	palm2 = {
		{ 0, { RightArm = { 1.3, 0, 0.15 }, LeftArm = { 1.3, 0, -0.15 }, RightForeArm = { -0.3, 0, 0 }, LeftForeArm = { -0.3, 0, 0 },
			Spine02 = { -0.35, 0, 0 }, RightUpLeg = { 0.45, 0, 0 }, RightLeg = { -0.4, 0, 0 } } },
		{ 0.35, { RightArm = { 0.9, 0, 0 }, LeftArm = { 0.9, 0, 0 }, Spine02 = { -0.15, 0, 0 } } },
		{ 1, {} },
	},
}
Skeleton.Attacks = ATTACKS

-- Натяжение перед выстрелом: s.draw от 0 (отдых) до 1 (прицелился, сейчас выстрелит)
local DRAWS = {
	bow = {
		{ 0, {} },
		{ 0.35, { Spine02 = { 0, -0.45, 0 }, Head = { 0, 0.35, 0 }, LeftArm = { 1.2, 0, 0 }, LeftHand = { -1.2, 0, 0 },
			RightArm = { 2.2, 0, 0.5 }, RightForeArm = { 1.6, 0, 0 } } }, -- тянется за стрелой в колчан
		{ 0.6, { Spine02 = { 0, -0.55, 0 }, Head = { 0, 0.45, 0 }, LeftArm = { 1.45, 0, 0 }, LeftHand = { -1.45, 0, 0 },
			RightArm = { 1.4, 0, 0.2 }, RightForeArm = { 1.2, 0, 0 } } }, -- стрела на тетиве
		{ 1, { Spine02 = { 0.03, -0.6, 0 }, Head = { 0, 0.5, 0 }, LeftArm = { 1.5, 0, 0 }, LeftHand = { -1.5, 0, 0 },
			RightArm = { 1.1, 0, 0.6 }, RightForeArm = { 2.1, 0, 0 } } }, -- тетива у щеки
	},
	musket = {
		{ 0, {} },
		{ 0.45, { Spine02 = { 0, -0.6, 0 }, Spine = { 0, -0.2, 0 }, Head = { 0, 0.6, 0 }, RightArm = { 0.5, 0, 0.1 }, LeftArm = { 0.5, 0, 0.1 } } },
		{ 1, { Spine02 = { 0, -1.0, 0 }, Spine = { 0, -0.35, 0 }, Head = { 0, 1.1, 0 }, RightArm = { 0.3, 0, 0.3 }, LeftArm = { 0.3, 0, 0.3 } } },
	},
	palm = {
		{ 0, {} },
		{ 0.6, { RightArm = { -0.4, 0, 0.35 }, RightForeArm = { 1.1, 0, 0 }, Spine02 = { 0.12, -0.5, 0 }, LeftArm = { 0.7, 0, 0.1 },
			LeftForeArm = { 0.4, 0, 0 }, Head = { 0, -0.2, 0 } } }, -- ладонь у бедра, собирает ци
		{ 1, { RightArm = { -0.5, 0, 0.4 }, RightForeArm = { 1.3, 0, 0 }, Spine02 = { 0.15, -0.55, 0 }, LeftArm = { 0.8, 0, 0.1 },
			RightUpLeg = { -0.2, 0, 0 }, LeftUpLeg = { 0.3, 0, 0 }, Head = { 0, -0.25, 0 } } },
	},
	palm2 = {
		{ 0, {} },
		{ 1, { RightArm = { 0.3, 0, 0.3 }, LeftArm = { 0.3, 0, -0.3 }, RightForeArm = { 1.4, 0, 0 }, LeftForeArm = { 1.4, 0, 0 },
			Spine02 = { 0.2, 0, 0 }, Head = { -0.15, 0, 0 } } }, -- обе ладони у груди
	},
}
Skeleton.Draws = DRAWS

------------------------------------------------------------------
-- Приёмы всадников и зверей. Подготовка (MOUNT_DRAWS) идёт за DrawTime до удара, удар (здесь) — с момента удара.
-- Удар у всадника приходится на начало: сервер шлёт событие, когда урон уже нанесён.
------------------------------------------------------------------
-- оборотень: правая лапа с тесаком взлетает над головой и рубит наискось вниз, корпус бросается вперёд
local WOLF_R_UP = { RightArm = { 1.7, 0, 0.35 }, RightForeArm = { 0.6, 0, 0 }, Spine = { 0.35, 0.25, 0 }, Head = { -0.25, -0.2, 0 },
	LeftArm = { 0.3, 0, -0.2 }, BackRightUp = { -0.2, 0, 0 }, BackLeftUp = { -0.2, 0, 0 } }
local WOLF_L_UP = { LeftArm = { 1.4, 0, -0.35 }, LeftForeArm = { 0.6, 0, 0 }, Spine = { 0.35, -0.25, 0 }, Head = { -0.25, 0.2, 0 },
	RightArm = { 0.3, 0, 0.2 }, BackRightUp = { -0.2, 0, 0 }, BackLeftUp = { -0.2, 0, 0 } }
local WOLF_BOTH_UP = { RightArm = { 1.9, 0, 0.45 }, LeftArm = { 1.5, 0, -0.45 }, RightForeArm = { 0.5, 0, 0 }, LeftForeArm = { 0.5, 0, 0 },
	Spine = { 0.5, 0, 0 }, Head = { -0.4, 0, 0 }, BackRightUp = { -0.3, 0, 0 }, BackLeftUp = { -0.3, 0, 0 } }
-- тигр с монахом: монах опускает копьё вперёд, тигр поднимает переднюю лапу; удар — укол и шлепок лапой разом
local TIGER_SPEAR_UP = { RightArm = { -0.5, 0, 0.3 }, RightHand = { -1.3, 0, 0 }, Spine = { 0.15, -0.35, 0 },
	FrontRightUp = { 1.2, 0, 0 }, FrontRightLow = { -1.0, 0, 0 }, Chest = { 0.2, 0, 0 }, MountHead = { 0.25, 0, 0 } }
local TIGER_PAW_UP = { FrontLeftUp = { 1.4, 0, -0.2 }, FrontLeftLow = { -1.1, 0, 0 }, FrontRightUp = { 1.0, 0, 0.2 }, FrontRightLow = { -1.0, 0, 0 },
	Chest = { 0.35, 0, 0 }, MountHead = { 0.35, 0, 0 }, BackLeftUp = { -0.3, 0, 0 }, BackRightUp = { -0.3, 0, 0 },
	RightArm = { 1.3, 0, 0.3 }, RightForeArm = { 0.4, 0, 0 }, Spine = { 0.1, 0.2, 0 } }
-- рыцарь: копьё ложится вперёд (кисть опускает его), конь встаёт на дыбы
local LANCE_UP = { RightHand = { -1.35, 0, 0 }, RightArm = { -0.3, 0, 0.15 }, Spine = { 0.1, -0.25, 0 }, MountHead = { 0.2, 0, 0 } }
local LANCE_REAR_UP = { RightHand = { -1.35, 0, 0 }, RightArm = { -0.2, 0, 0.15 }, Spine = { -0.1, -0.2, 0 },
	FrontLeftUp = { 1.0, 0, 0 }, FrontLeftLow = { -1.4, 0, 0 }, FrontRightUp = { 0.75, 0, 0 }, FrontRightLow = { -1.3, 0, 0 },
	MountHead = { 0.45, 0, 0 }, Chest = { 0.15, 0, 0 } }
-- пират: сабля заносится за голову, краб разводит клешни
local CRAB_SLASH_UP = { RightArm = { 1.3, 0.4, 0 }, RightForeArm = { 0.4, 0, 0 }, Spine = { 0.15, 0.45, 0 }, Head = { 0, -0.3, 0 },
	ClawRightUp = { 0.5, 0, 0 }, ClawLeftUp = { 0.5, 0, 0 } }
local CRAB_CLAWS_UP = { ClawRightUp = { 1.0, 0.4, 0 }, ClawLeftUp = { 1.0, -0.4, 0 }, ClawRightLow = { 0.5, 0, 0 }, ClawLeftLow = { 0.5, 0, 0 },
	RightArm = { 0.9, 0.3, 0 }, Spine = { 0.1, 0.3, 0 } }

-- дракон: встаёт на дыбы, крылья вверх, шея отведена; удар — копьё сверху или бросок пасти
local DRAGON_SPEAR_UP = { RightArm = { -0.4, 0, 0.3 }, RightHand = { -1.3, 0, 0 }, Spine = { 0.15, -0.3, 0 },
	FrontRightUp = { 1.0, 0, 0 }, FrontRightLow = { -1.1, 0, 0 }, FrontLeftUp = { 0.7, 0, 0 }, FrontLeftLow = { -1.0, 0, 0 },
	Neck = { 0.25, 0, 0 }, MountHead = { -0.2, 0, 0 }, Jaw = { -0.25, 0, 0 }, WingRight = { 0, 0, 0.3 }, WingLeft = { 0, 0, -0.3 }, Tail = { -0.2, 0, 0 } }
local DRAGON_BITE_UP = { Neck = { 0.5, 0.25, 0 }, MountHead = { -0.35, 0.1, 0 }, Jaw = { -0.55, 0, 0 }, Chest = { 0.12, 0, 0 },
	WingRight = { 0.1, 0, 0.35 }, WingLeft = { 0.1, 0, -0.35 }, RightArm = { 0.9, 0, 0.3 }, Spine = { 0.1, 0.15, 0 }, TailTip = { -0.4, 0, 0 } }
-- попугай: откидывается, крылья вразлёт; удар клювом сверху вниз или лапой
local BIRD_PECK_UP = { Neck = { 0.5, 0, 0 }, MountHead = { 0.25, 0, 0 }, Jaw = { -0.5, 0, 0 }, WingRight = { 0.2, 0, 0.25 }, WingLeft = { 0.2, 0, -0.25 },
	WingRightTip = { 0, 0, 0.2 }, WingLeftTip = { 0, 0, -0.2 }, RightArm = { 1.2, 0.3, 0 }, RightForeArm = { 0.4, 0, 0 }, Spine = { 0.1, 0.35, 0 },
	FootRight = { -0.14, 0, 0 }, FootLeft = { -0.14, 0, 0 } } -- корпус откинут на 0.14, ступни остаются на земле
local BIRD_CLAW_UP = { LegRightUp = { 1.1, 0, 0.1 }, LegRightLow = { -0.6, 0, 0 }, FootRight = { 0.5, 0, 0 }, FootLeft = { -0.14, 0, 0 }, Neck = { 0.3, 0, 0 }, Jaw = { -0.45, 0, 0 },
	Tail = { 0.35, 0, 0 }, WingRight = { 0.1, 0, 0.3 }, WingLeft = { 0.1, 0, -0.3 }, RightArm = { 0.9, 0.3, 0 }, Spine = { 0, 0.25, 0 } }
-- исполин: молот над головой, замах когтями, молот сбоку
local MAUL_UP = { RightArm = { 2.3, 0, 0.35 }, RightForeArm = { 0.7, 0, 0 }, LeftArm = { 0.5, 0, -0.45 }, LeftForeArm = { 0.5, 0, 0 },
	Spine = { 0.22, 0.25, 0 }, Head = { -0.15, -0.15, 0 }, Head2 = { 0.2, 0, 0.2 }, Jaw = { -0.3, 0, 0 } }
local CLAW_UP = { LeftArm = { 1.5, 0, -0.9 }, LeftForeArm = { 0.6, 0, 0 }, RightArm = { -0.35, 0, 0.35 }, Spine = { 0.1, -0.4, 0 },
	Head = { 0, 0.3, 0 }, Jaw = { -0.3, 0, 0 } }
local MAUL_SIDE = { RightArm = { 0.7, 0, 1.15 }, RightForeArm = { 0.3, 0, 0 }, LeftArm = { 0.4, 0, -0.3 }, Spine = { 0.05, -0.6, 0 },
	Head = { 0, 0.45, 0 }, Jaw = { -0.2, 0, 0 } }

local MOUNT_DRAWS = {
	dragonSpear = { { 0, {} }, { 1, DRAGON_SPEAR_UP } },
	dragonBite = { { 0, {} }, { 1, DRAGON_BITE_UP } },
	birdPeck = { { 0, {} }, { 1, BIRD_PECK_UP } },
	birdClaw = { { 0, {} }, { 1, BIRD_CLAW_UP } },
	maulDown = { { 0, {} }, { 1, MAUL_UP } },
	clawSwipe = { { 0, {} }, { 1, CLAW_UP } },
	maulSide = { { 0, {} }, { 1, MAUL_SIDE } },
	wolfR = { { 0, {} }, { 1, WOLF_R_UP } },
	wolfL = { { 0, {} }, { 1, WOLF_L_UP } },
	wolfBoth = { { 0, {} }, { 1, WOLF_BOTH_UP } },
	tigerSpear = { { 0, {} }, { 1, TIGER_SPEAR_UP } },
	tigerPaw = { { 0, {} }, { 1, TIGER_PAW_UP } },
	lance = { { 0, {} }, { 1, LANCE_UP } },
	lanceRear = { { 0, {} }, { 1, LANCE_REAR_UP } },
	crabSlash = { { 0, {} }, { 1, CRAB_SLASH_UP } },
	crabClaws = { { 0, {} }, { 1, CRAB_CLAWS_UP } },
}
for k, v in pairs(MOUNT_DRAWS) do
	DRAWS[k] = v
end

ATTACKS.wolfR = {
	{ 0, WOLF_R_UP },
	{ 0.18, { RightArm = { 0.1, 0, -0.35 }, RightForeArm = { 0.25, 0, 0 }, Spine = { -0.35, -0.45, 0 }, Head = { 0.2, -0.35, 0 },
		LeftArm = { -0.3, 0, -0.1 }, BackRightUp = { 0.3, 0, 0 }, BackLeftUp = { 0.3, 0, 0 } } },
	{ 0.5, { RightArm = { 0.3, 0, -0.2 }, RightForeArm = { 0.3, 0, 0 }, Spine = { -0.2, -0.3, 0 }, Head = { 0.1, -0.2, 0 } } },
	{ 1, {} },
}
ATTACKS.wolfL = {
	{ 0, WOLF_L_UP },
	{ 0.18, { LeftArm = { -0.5, 0, 0.35 }, LeftForeArm = { -0.2, 0, 0 }, Spine = { -0.35, 0.45, 0 }, Head = { 0.2, 0.35, 0 },
		RightArm = { 0.2, 0, 0.1 }, BackRightUp = { 0.3, 0, 0 }, BackLeftUp = { 0.3, 0, 0 } } },
	{ 0.5, { LeftArm = { -0.3, 0, 0.2 }, RightArm = { 0.5, 0, 0.1 }, RightForeArm = { 0.5, 0, 0 }, Spine = { -0.2, 0.3, 0 }, Head = { 0.1, 0.2, 0 } } },
	{ 1, {} },
}
ATTACKS.wolfBoth = {
	{ 0, WOLF_BOTH_UP },
	{ 0.2, { RightArm = { 0.15, 0, -0.5 }, LeftArm = { -0.4, 0, 0.5 }, RightForeArm = { 0.25, 0, 0 }, LeftForeArm = { -0.2, 0, 0 },
		Spine = { -0.45, 0, 0 }, Head = { 0.3, 0, 0 }, BackRightUp = { 0.4, 0, 0 }, BackLeftUp = { 0.4, 0, 0 } } },
	{ 0.55, { RightArm = { 0.35, 0, -0.2 }, RightForeArm = { 0.35, 0, 0 }, LeftArm = { -0.2, 0, 0.2 }, Spine = { -0.25, 0, 0 }, Head = { 0.15, 0, 0 } } },
	{ 1, {} },
}
ATTACKS.tigerSpear = {
	{ 0, TIGER_SPEAR_UP },
	{ 0.15, { RightArm = { 0.9, 0, 0.1 }, RightHand = { -1.45, 0, 0 }, RightForeArm = { -0.3, 0, 0 }, Spine = { -0.3, 0.35, 0 },
		FrontRightUp = { 0.3, 0, 0 }, FrontRightLow = { -0.2, 0, 0 }, Chest = { -0.15, 0, 0 }, MountHead = { -0.2, 0, 0 } } },
	{ 0.5, { RightArm = { 0.5, 0, 0.1 }, RightHand = { -1.0, 0, 0 }, Spine = { -0.15, 0.2, 0 } } },
	{ 1, {} },
}
ATTACKS.tigerPaw = {
	{ 0, TIGER_PAW_UP },
	{ 0.16, { FrontLeftUp = { -0.2, 0, 0.35 }, FrontLeftLow = { 0.2, 0, 0 }, FrontRightUp = { 0.6, 0, -0.3 }, FrontRightLow = { -0.7, 0, 0 },
		Chest = { -0.2, -0.3, 0 }, MountHead = { -0.25, -0.3, 0 }, BackLeftUp = { 0.2, 0, 0 }, BackRightUp = { 0.2, 0, 0 },
		RightArm = { -0.6, 0, -0.3 }, RightForeArm = { -0.3, 0, 0 }, Spine = { -0.3, -0.45, 0 } } },
	{ 0.32, { FrontRightUp = { -0.2, 0, -0.3 }, FrontRightLow = { 0.1, 0, 0 }, Chest = { -0.15, 0.25, 0 }, MountHead = { -0.1, 0.3, 0 },
		RightArm = { -0.3, 0, -0.1 }, Spine = { -0.15, -0.2, 0 } } },
	{ 1, {} },
}
ATTACKS.dragonSpear = {
	{ 0, DRAGON_SPEAR_UP },
	{ 0.15, { RightArm = { 0.9, 0, 0.1 }, RightHand = { -1.45, 0, 0 }, RightForeArm = { -0.3, 0, 0 }, Spine = { -0.3, 0.3, 0 }, Neck = { -0.25, 0, 0 },
		Jaw = { -0.45, 0, 0 }, FrontRightUp = { 0.3, 0, 0 }, FrontLeftUp = { 0.2, 0, 0 }, WingRight = { 0, 0, -0.35 }, WingLeft = { 0, 0, 0.35 }, Tail = { 0.1, 0, 0 } } },
	{ 0.5, { RightArm = { 0.5, 0, 0.1 }, RightHand = { -1.0, 0, 0 }, Spine = { -0.15, 0.2, 0 }, Jaw = { -0.2, 0, 0 } } },
	{ 1, {} },
}
ATTACKS.dragonBite = {
	{ 0, DRAGON_BITE_UP },
	{ 0.14, { Neck = { -0.6, -0.1, 0 }, MountHead = { 0.3, -0.1, 0.1 }, Jaw = { -0.5, 0, 0 }, Chest = { -0.12, 0, 0 }, RightArm = { 0.3, 0, 0.2 }, Spine = { -0.2, 0, 0 },
		WingRight = { 0, 0, -0.4 }, WingLeft = { 0, 0, 0.4 }, TailTip = { 0.3, 0, 0 } } },
	{ 0.24, { Neck = { -0.55, -0.25, 0 }, MountHead = { 0.25, -0.2, 0.25 }, Jaw = { 0, 0, 0 }, Chest = { -0.1, 0, 0 }, WingRight = { 0, 0, -0.2 }, WingLeft = { 0, 0, 0.2 } } },
	{ 0.45, { Neck = { -0.35, 0.3, 0 }, MountHead = { 0.15, 0.2, -0.25 }, Jaw = { 0, 0, 0 } } }, -- треплет добычу
	{ 1, {} },
}
ATTACKS.birdPeck = {
	{ 0, BIRD_PECK_UP },
	{ 0.13, { Neck = { -0.75, 0, 0 }, MountHead = { -0.35, 0, 0 }, Jaw = { 0, 0, 0 }, Tail = { -0.3, 0, 0 }, WingRight = { 0, 0, -0.45 }, WingLeft = { 0, 0, 0.45 },
		WingRightTip = { 0, 0, -0.3 }, WingLeftTip = { 0, 0, 0.3 }, RightArm = { -0.5, -0.3, 0.5 }, RightForeArm = { -0.4, 0, 0 }, Spine = { -0.2, -0.4, 0 } } },
	{ 0.3, { Neck = { 0.1, 0, 0 }, Jaw = { -0.4, 0, 0 }, WingRight = { 0, 0, 0.2 }, WingLeft = { 0, 0, -0.2 }, Spine = { 0, -0.2, 0 } } },
	{ 0.42, { Neck = { -0.5, 0.15, 0 }, MountHead = { -0.25, 0, 0 }, Jaw = { 0, 0, 0 }, WingRight = { 0, 0, -0.25 }, WingLeft = { 0, 0, 0.25 } } }, -- второй клевок
	{ 1, {} },
}
ATTACKS.birdClaw = {
	{ 0, BIRD_CLAW_UP },
	{ 0.15, { LegRightUp = { 0.75, 0, 0 }, LegRightLow = { 0.35, 0, 0 }, FootRight = { 0.3, 0, 0 }, Neck = { 0.1, 0, 0 }, Jaw = { -0.55, 0, 0 }, WingRight = { 0, 0, -0.45 },
		WingLeft = { 0, 0, 0.45 }, RightArm = { -0.6, -0.3, 0.5 }, RightForeArm = { -0.4, 0, 0 }, Spine = { -0.2, -0.4, 0 } } },
	{ 0.4, { LegRightUp = { 0.1, 0, 0 }, Neck = { -0.3, 0, 0 }, WingRight = { 0, 0, 0.15 }, WingLeft = { 0, 0, -0.15 }, Spine = { -0.1, -0.2, 0 } } },
	{ 1, {} },
}
ATTACKS.maulDown = {
	{ 0, MAUL_UP },
	{ 0.14, { RightArm = { 0.85, 0, 0.05 }, RightForeArm = { 0.15, 0, 0 }, LeftArm = { -0.4, 0, -0.35 }, Spine = { -0.45, -0.15, 0 }, Head = { 0.3, 0.1, 0 },
		Head2 = { -0.25, 0, -0.1 }, Jaw = { -0.45, 0, 0 }, RightUpLeg = { 0.35, 0, 0 }, LeftUpLeg = { 0.35, 0, 0 }, RightLeg = { -0.4, 0, 0 }, LeftLeg = { -0.4, 0, 0 } } },
	{ 0.45, { RightArm = { 0.6, 0, 0.05 }, Spine = { -0.35, -0.1, 0 }, Head = { 0.2, 0, 0 }, RightUpLeg = { 0.25, 0, 0 }, LeftUpLeg = { 0.25, 0, 0 },
		RightLeg = { -0.3, 0, 0 }, LeftLeg = { -0.3, 0, 0 } } },
	{ 1, {} },
}
ATTACKS.clawSwipe = {
	{ 0, CLAW_UP },
	{ 0.16, { LeftArm = { 1.0, 0, 0.35 }, LeftForeArm = { 0.3, 0, 0 }, RightArm = { -0.2, 0, 0.4 }, Spine = { -0.25, 0.5, 0 }, Head = { 0.2, -0.3, 0 }, Jaw = { -0.5, 0, 0 } } },
	{ 0.45, { LeftArm = { 0.5, 0, 0.15 }, Spine = { -0.15, 0.3, 0 }, Head = { 0.1, -0.15, 0 } } },
	{ 1, {} },
}
ATTACKS.maulSide = {
	{ 0, MAUL_SIDE },
	{ 0.17, { RightArm = { 1.15, 0, -0.35 }, RightForeArm = { 0.2, 0, 0 }, LeftArm = { -0.3, 0, -0.5 }, Spine = { -0.2, 0.65, 0 }, Head = { 0.15, -0.4, 0 }, Jaw = { -0.45, 0, 0 } } },
	{ 0.45, { RightArm = { 0.6, 0, -0.2 }, Spine = { -0.12, 0.4, 0 }, Head = { 0.1, -0.2, 0 } } },
	{ 1, {} },
}
ATTACKS.lance = {
	{ 0, LANCE_UP },
	{ 0.15, { RightHand = { -1.5, 0, 0 }, RightArm = { 0.7, 0, 0.05 }, RightForeArm = { -0.2, 0, 0 }, Spine = { -0.35, 0.2, 0 },
		MountHead = { -0.3, 0, 0 }, Chest = { -0.1, 0, 0 } } },
	{ 0.5, { RightHand = { -1.1, 0, 0 }, RightArm = { 0.3, 0, 0.1 }, Spine = { -0.15, 0.1, 0 } } },
	{ 1, {} },
}
ATTACKS.lanceRear = {
	{ 0, LANCE_REAR_UP },
	{ 0.15, { RightHand = { -1.5, 0, 0 }, RightArm = { 0.8, 0, 0.05 }, Spine = { -0.35, 0.25, 0 },
		FrontLeftUp = { -0.3, 0, 0 }, FrontRightUp = { -0.2, 0, 0 }, MountHead = { -0.35, 0, 0 }, Chest = { -0.2, 0, 0 } } },
	{ 0.5, { RightHand = { -1.0, 0, 0 }, RightArm = { 0.3, 0, 0.1 }, Spine = { -0.1, 0.1, 0 } } },
	{ 1, {} },
}
ATTACKS.crabSlash = {
	{ 0, CRAB_SLASH_UP },
	{ 0.15, { RightArm = { -0.9, -0.3, 0.6 }, RightForeArm = { -0.5, 0, 0 }, Spine = { -0.2, -0.5, 0 }, Head = { 0, 0.2, 0 },
		ClawRightUp = { -0.2, 0, 0 }, ClawLeftUp = { -0.2, 0, 0 } } },
	{ 0.5, { RightArm = { -0.5, 0, 0.4 }, Spine = { -0.1, -0.25, 0 } } },
	{ 1, {} },
}
ATTACKS.crabClaws = {
	{ 0, CRAB_CLAWS_UP },
	{ 0.12, { ClawRightUp = { -0.3, -0.3, 0 }, ClawLeftUp = { 0.6, -0.2, 0 }, ClawRightLow = { -0.4, 0, 0 }, ClawLeftLow = { 0.3, 0, 0 },
		RightArm = { -0.7, 0, 0.5 }, RightForeArm = { -0.4, 0, 0 }, Spine = { -0.2, -0.4, 0 } } },
	{ 0.3, { ClawRightUp = { 0.4, 0.2, 0 }, ClawLeftUp = { -0.3, 0.3, 0 }, ClawRightLow = { 0.2, 0, 0 }, ClawLeftLow = { -0.4, 0, 0 },
		RightArm = { -0.4, 0, 0.3 }, Spine = { -0.1, -0.2, 0 } } },
	{ 0.6, { ClawRightUp = { 0.1, 0, 0 }, ClawLeftUp = { 0.1, 0, 0 } } },
	{ 1, {} },
}

------------------------------------------------------------------
-- Помощники
------------------------------------------------------------------
local function clamp01(x)
	return max(0, min(1, x))
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

-- Плавный холм: 0 в начале и в конце отрезка [a, b], 1 в середине
local function bump(t, a, b)
	if t <= a or t >= b then
		return 0
	end
	return sin((t - a) / (b - a) * math.pi)
end

-- Накопитель поворотов: { [кость] = { x, y, z } }
local function add(acc, bone, x, y, z, w)
	w = w or 1
	local v = acc[bone]
	if not v then
		v = { 0, 0, 0 }
		acc[bone] = v
	end
	v[1] += x * w
	v[2] += y * w
	v[3] += z * w
end

local function addPose(acc, pose, w)
	for bone, r in pairs(pose) do
		add(acc, bone, r[1], r[2], r[3], w)
	end
end

-- Поза ключевых кадров в момент t (0..1). robot: переходы рывком.
local function sampleKeys(keys, t, acc, w, robot)
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t >= a[1] and t <= b[1] then
			local f = (t - a[1]) / math.max(b[1] - a[1], 1e-4)
			f = robot and smooth(clamp01((f - 0.3) / 0.4)) or smooth(f)
			for bone, r in pairs(a[2]) do
				add(acc, bone, r[1], r[2], r[3], (1 - f) * w)
			end
			for bone, r in pairs(b[2]) do
				add(acc, bone, r[1], r[2], r[3], f * w)
			end
			return
		end
	end
end

-- Случайное, но стабильное для юнита число 0..1 по номеру события
local function hash(seed, n)
	local x = sin(seed * 12.9898 + n * 78.233) * 43758.5453
	return x - floor(x)
end

------------------------------------------------------------------
-- Привычки в ожидании: раз в несколько секунд юнит делает что-то своё
------------------------------------------------------------------
local IDLE_PERIOD = 6.5
local IDLE_TIME = 2.2

local function idleHabit(style, s, acc, w)
	local seed = s.seed or 0
	local now = (s.now or 0) + seed * 3.1
	local n = floor(now / IDLE_PERIOD)
	local t = now - n * IDLE_PERIOD
	if t > IDLE_TIME then
		return
	end
	local list = style.idle
	local habit = list[1 + floor(hash(seed, n) * #list) % #list]
	local side = hash(seed, n + 50) < 0.5 and 1 or -1
	local k = bump(t, 0, IDLE_TIME) * w
	if style.robot then
		k = smooth(clamp01((k - 0.2) / 0.3)) * w -- рывком
	end
	if habit == "look" then
		add(acc, "Head", 0.05, 0.6 * side, 0, k)
		add(acc, "Spine", 0, 0.2 * side, 0, k)
	elseif habit == "shift" then
		add(acc, side > 0 and "RightUpLeg" or "LeftUpLeg", 0.25, 0, 0, k)
		add(acc, side > 0 and "RightLeg" or "LeftLeg", -0.45, 0, 0, k)
		add(acc, "Spine02", 0, 0, 0.06 * side, k)
	elseif habit == "tap" then
		-- постукивает древком о землю
		local tap = abs(sin(t * 7)) * k
		add(acc, "RightArm", 0.25 * tap, 0, 0)
		add(acc, "Head", -0.1, 0, 0, k)
	elseif habit == "quiver" then
		-- тянется за стрелой в колчан за спиной
		add(acc, "RightArm", 2.4, 0, 0.5, k)
		add(acc, "RightForeArm", 1.4, 0, 0, k)
		add(acc, "Head", 0, -0.3, 0, k)
	elseif habit == "neck" then
		-- разминает шею
		add(acc, "Head", 0.1, 0, sin(t * 5) * 0.45, k)
		add(acc, "Spine", 0, 0, sin(t * 5) * 0.08, k)
	elseif habit == "twirl" then
		-- крутит саблю в руке
		add(acc, "RightForeArm", 0.9, 0, 0, k)
		add(acc, "RightHand", 0, sin(t * 9) * 1.4, 0, k)
		add(acc, "Head", 0.15, 0.2, 0, k)
	elseif habit == "shoulder" then
		-- закидывает мушкет на плечо
		add(acc, "RightArm", 1.0, 0, 0, k)
		add(acc, "LeftArm", 1.0, 0, 0, k)
		add(acc, "Spine02", 0.1, 0, 0, k)
	elseif habit == "glitch" then
		-- робот: голова дёргается и замирает
		local j = floor(t * 3)
		add(acc, "Head", (hash(seed, n * 7 + j) - 0.5) * 0.6, (hash(seed, n * 5 + j) - 0.5) * 1.2, 0, k)
	elseif habit == "breathe" then
		-- монах собирает ци: руки сходятся перед грудью
		add(acc, "RightArm", 0.8, 0, -0.2, k)
		add(acc, "LeftArm", 0.8, 0, 0.2, k)
		add(acc, "RightForeArm", 1.0, 0, 0, k)
		add(acc, "LeftForeArm", 1.0, 0, 0, k)
		add(acc, "Head", -0.15, 0, 0, k)
	end
end

------------------------------------------------------------------
-- Празднование победы и поражение
------------------------------------------------------------------
local function cheerPose(style, s, acc, w)
	local t = s.cheer + (s.seed or 0) * 0.37
	local pump = abs(sin(t * 5))
	local kind = style.cheer
	if kind == "raise" or kind == "raiseLeft" then
		-- оружие вверх и потрясает им
		local arm = kind == "raise" and "RightArm" or "LeftArm"
		local side = kind == "raise" and 1 or -1
		add(acc, arm, 2.6 + 0.25 * pump, 0, 0.25 * side, w)
		add(acc, kind == "raise" and "RightHand" or "LeftHand", -0.3, 0, 0, w)
		add(acc, kind == "raise" and "LeftArm" or "RightArm", 0.3, 0, -0.35 * side, w)
		add(acc, "Head", 0.35, 0, 0, w)
		add(acc, "Spine02", 0.1, 0, 0, w)
	elseif kind == "jig" then
		-- пиратская пляска: ноги по очереди, руки вверх
		local a = sin(t * 7)
		add(acc, "LeftUpLeg", max(0, a) * 0.9, 0, 0, w)
		add(acc, "LeftLeg", -max(0, a) * 1.2, 0, 0, w)
		add(acc, "RightUpLeg", max(0, -a) * 0.9, 0, 0, w)
		add(acc, "RightLeg", -max(0, -a) * 1.2, 0, 0, w)
		add(acc, "RightArm", 2.3 + 0.3 * a, 0, 0.3, w)
		add(acc, "LeftArm", 0.4, 0, -0.9 - 0.3 * a, w)
		add(acc, "Spine02", 0, 0.25 * a, 0.08 * a, w)
		add(acc, "Head", 0.2, -0.2 * a, 0, w)
	elseif kind == "chest" then
		-- голем бьёт себя в грудь и ревёт
		local a = sin(t * 6)
		add(acc, "Spine02", 0.3, 0, 0, w)
		add(acc, "Head", 0.5, 0, 0, w)
		add(acc, "RightArm", 0.9 + 0.4 * max(0, a), 0, -0.2, w)
		add(acc, "LeftArm", 0.9 + 0.4 * max(0, -a), 0, 0.2, w)
		add(acc, "RightForeArm", 1.2, 0, 0, w)
		add(acc, "LeftForeArm", 1.2, 0, 0, w)
	elseif kind == "bow" then
		-- монахи кланяются: поклон, пауза, выпрямились
		local cycle = t % 3
		local b = smooth(cycle / 0.5) * (1 - smooth((cycle - 1.6) / 0.5))
		add(acc, "Spine02", -0.75 * b, 0, 0, w)
		add(acc, "Head", -0.3 * b, 0, 0, w)
		add(acc, "RightArm", 0.9, 0, -0.3, w)
		add(acc, "RightForeArm", 1.3, 0, 0, w)
		add(acc, "LeftArm", 0.9, 0, 0.3, w)
		add(acc, "LeftForeArm", 1.3, 0, 0, w)
	elseif kind == "musket" then
		-- мушкет над головой двумя руками
		add(acc, "RightArm", 2.7 + 0.2 * pump, 0, 0, w)
		add(acc, "LeftArm", 2.7 + 0.2 * pump, 0, 0, w)
		add(acc, "Head", 0.35, 0, 0, w)
		add(acc, "Spine02", 0.12, 0, 0, w)
	end
end

local function defeatPose(s, acc, w)
	local k = smooth((s.defeat or 0) / 0.8) * w
	add(acc, "Spine02", -0.35, 0, 0, k)
	add(acc, "Head", -0.55, 0, 0, k)
	add(acc, "LeftUpLeg", 0.55, 0, 0, k)
	add(acc, "RightUpLeg", 0.55, 0, 0, k)
	add(acc, "LeftLeg", -0.95, 0, 0, k)
	add(acc, "RightLeg", -0.95, 0, 0, k)
	add(acc, "LeftFoot", 0.4, 0, 0, k)
	add(acc, "RightFoot", 0.4, 0, 0, k)
	add(acc, "RightArm", 0.15, 0, 0, k)
	add(acc, "LeftArm", 0.15, 0, 0, k)
end

------------------------------------------------------------------
-- Гибель: как падает, зависит от того, чем убили
------------------------------------------------------------------
local function deathPose(s, acc)
	local d = s.die / 0.75
	local kind = s.dieKind or "back"
	local fall = smooth(d)
	if kind == "shot" then
		-- стрела: хватается за грудь, потом руки разлетаются
		local clutch = bump(d, 0, 0.7)
		add(acc, "RightArm", 0.6 * clutch, 0, -0.4 * clutch)
		add(acc, "LeftArm", 0.6 * clutch, 0, 0.4 * clutch)
		add(acc, "RightForeArm", 1.5 * clutch, 0, 0)
		add(acc, "LeftForeArm", 1.5 * clutch, 0, 0)
		add(acc, "RightArm", 0, 0, 1.2, smooth((d - 0.5) / 0.4))
		add(acc, "LeftArm", 0, 0, -1.2, smooth((d - 0.5) / 0.4))
		add(acc, "Head", 0.5 * fall, 0, 0)
		add(acc, "LeftUpLeg", 0.4 * fall, 0, 0)
		add(acc, "LeftLeg", -0.6 * fall, 0, 0)
	elseif kind == "melee" then
		-- рубленый удар: колени подгибаются, падает лицом вперёд
		local buckle = smooth(d / 0.4)
		add(acc, "LeftUpLeg", 0.8 * buckle, 0, 0)
		add(acc, "RightUpLeg", 0.6 * buckle, 0, 0)
		add(acc, "LeftLeg", -1.3 * buckle, 0, 0)
		add(acc, "RightLeg", -1.1 * buckle, 0, 0)
		add(acc, "Spine02", -0.4 * fall, 0, 0)
		add(acc, "RightArm", 1.4 * fall, 0, 0.3 * fall)
		add(acc, "LeftArm", 1.4 * fall, 0, -0.3 * fall)
		add(acc, "Head", 0.35 * fall, 0, 0)
	else -- heavy: снесло ядром или конём, руки и ноги болтаются
		local flail = sin(s.die * 18) * (1 - fall)
		add(acc, "RightArm", 2.0 * fall + flail * 0.4, 0, 0.8)
		add(acc, "LeftArm", 1.6 * fall - flail * 0.4, 0, -0.8)
		add(acc, "LeftUpLeg", 0.6 + flail * 0.3, 0, 0)
		add(acc, "RightUpLeg", 0.2 - flail * 0.3, 0, 0)
		add(acc, "LeftLeg", -0.8, 0, 0)
		add(acc, "Head", 0.6 * fall, 0, 0)
	end
	if Skeleton.style(s.kind).twoHand then
		-- оружие держат обе руки: порознь они растянули бы его вместе с телом
		local lift = ((acc.RightArm and acc.RightArm[1] or 0) + (acc.LeftArm and acc.LeftArm[1] or 0)) / 2
		acc.RightArm, acc.LeftArm = { lift, 0, 0 }, { lift, 0, 0 }
		acc.RightForeArm, acc.LeftForeArm = nil, nil
	end
end

------------------------------------------------------------------
-- Всадники и звери
------------------------------------------------------------------
-- Шаг на четырёх ногах: диагональные пары вместе (рысь), голень подгибается, когда нога идёт вперёд
local function gait(acc, front, back, phase, amp, w)
	local sw = sin(phase)
	local fl, fr, bl, br = front .. "Left", front .. "Right", back .. "Left", back .. "Right"
	add(acc, fl .. "Up", amp * sw, 0, 0, w)
	add(acc, fr .. "Up", -amp * sw, 0, 0, w)
	add(acc, bl .. "Up", -amp * sw, 0, 0, w)
	add(acc, br .. "Up", amp * sw, 0, 0, w)
	add(acc, fl .. "Low", -0.9 * amp * max(0, cos(phase)), 0, 0, w)
	add(acc, fr .. "Low", -0.9 * amp * max(0, -cos(phase)), 0, 0, w)
	add(acc, bl .. "Low", 0.6 * amp * max(0, -cos(phase)), 0, 0, w)
	add(acc, br .. "Low", 0.6 * amp * max(0, cos(phase)), 0, 0, w)
end

-- Крылья взмахивают вместе, lift > 0 — вверх
local function wings(acc, lift, tips)
	add(acc, "WingRight", 0, 0, lift)
	add(acc, "WingLeft", 0, 0, -lift)
	if tips then
		add(acc, "WingRightTip", 0, 0, tips)
		add(acc, "WingLeftTip", 0, 0, -tips)
	end
end

-- Приём: подготовка или удар
local function strike(style, s, acc)
	local list = style.attacks
	local drawKeys = s.draw and s.draw > 0 and DRAWS[list[1 + (((s.atkN or 0) + 1) % #list)]]
	if drawKeys then
		sampleKeys(drawKeys, s.draw, acc, 1)
	elseif s.atk and s.atkTime and s.atk >= 0 and s.atk < s.atkTime then
		sampleKeys(ATTACKS[list[1 + ((s.atkN or 0) % #list)]], s.atk / s.atkTime, acc, 1)
	end
end

-- Боевой попугай с капитаном: бежит на двух лапах, крылья помогают, голова кивает
local function birdPose(style, s, acc)
	local move, phase, now, seed = s.move or 0, s.phase or 0, s.now or 0, s.seed or 0
	if s.die and s.die >= 0 then
		-- валится набок: крылья складываются, лапы поджаты, капитан вытягивается вдоль земли
		local fall = smooth(s.die / 0.6)
		local kick = sin(s.die * 16) * (1 - fall)
		add(acc, "Spine", -0.5 * fall, 0, -0.1 * fall)
		add(acc, "Head", 0.4 * fall, 0, 0)
		add(acc, "RightArm", 0.5 * fall, 0, 0.3 * fall)
		add(acc, "LeftArm", 0.3 * fall, 0, -0.8 * fall)
		add(acc, "LegRightUp", 0.6 * fall + kick * 0.4, 0, 0)
		add(acc, "LegLeftUp", 0.3 * fall - kick * 0.4, 0, 0)
		add(acc, "LegRightLow", -0.7 * fall, 0, 0)
		add(acc, "LegLeftLow", -0.5 * fall, 0, 0)
		add(acc, "Neck", -0.35 * fall, 0, 0)
		add(acc, "Jaw", -0.35 * fall, 0, 0)
		wings(acc, 0.85 * fall + kick * 0.4) -- крылья складываются за спиной и ложатся на землю
		return
	end
	local breath = sin(now * 1.8 + seed)
	add(acc, "Spine", breath * 0.03, 0, 0)
	add(acc, "Neck", breath * 0.03, 0, 0)
	-- по-птичьи дёргает головой, раз в пару секунд новый поворот
	local n = floor(now * 0.7 + seed)
	local turn = (hash(seed, n) - 0.5) * 0.7 * (1 - move) * (1 - (s.combat or 0))
	add(acc, "MountHead", 0, turn, turn * 0.4)
	add(acc, "Tail", sin(now * 1.3 + seed) * 0.05, sin(now * 0.9 + seed) * 0.08, 0)
	wings(acc, sin(now * 1.5 + seed) * 0.05 * (1 - move), breath * 0.04)
	if move > 0.01 then
		local sw = sin(phase)
		for i, side in ipairs({ "Left", "Right" }) do
			local d = i == 1 and 1 or -1
			local up = 0.6 * d * sw * move
			local low = -0.75 * max(0, d * cos(phase)) * move
			add(acc, "Leg" .. side .. "Up", up, 0, 0)
			add(acc, "Leg" .. side .. "Low", low, 0, 0)
			add(acc, "Foot" .. side, -(up + low) * 0.6, 0, 0)
		end
		add(acc, "Neck", -0.12 * move + 0.10 * sin(phase * 2) * move, 0, 0)
		add(acc, "MountHead", 0.10 * move - 0.08 * sin(phase * 2) * move, 0, 0)
		add(acc, "Tail", -0.12 * move + 0.08 * sin(phase * 2 + 1) * move, 0, 0)
		wings(acc, (0.20 + 0.18 * sin(phase * 2)) * move, (0.10 + 0.16 * sin(phase * 2 - 0.9)) * move)
		add(acc, "Spine", -0.10 * move + 0.05 * sin(phase * 2) * move, 0, 0)
		add(acc, "RightArm", 0.12 * sin(phase * 2) * move, 0, 0)
	end
	strike(style, s, acc)
	if s.hit and s.hit >= 0 and s.hit < 0.3 then
		local h = bump(s.hit, 0, 0.3)
		add(acc, "Neck", 0.3, 0, 0, h)
		add(acc, "Jaw", -0.5, 0, 0, h)
		add(acc, "Spine", 0.25, 0, 0, h)
		wings(acc, 0.3 * h, 0.2 * h)
	end
	if s.cheer then
		local w = smooth(s.cheer / 0.4)
		local flap = sin(s.cheer * 9 + seed)
		wings(acc, 0.3 * flap * w, 0.25 * sin(s.cheer * 9 + seed - 0.9) * w)
		add(acc, "Neck", 0.35 * w, 0, 0)
		add(acc, "Jaw", -0.45 * w * max(0, flap), 0, 0)
		add(acc, "RightArm", (1.4 + 0.25 * flap) * w, 0, 0.6 * w)
	elseif s.defeat then
		local w = smooth(s.defeat / 1.2)
		add(acc, "Neck", -0.6 * w, 0, 0)
		add(acc, "MountHead", -0.3 * w, 0, 0)
		add(acc, "Spine", -0.35 * w, 0, 0)
		add(acc, "Head", 0.4 * w, 0, 0)
		wings(acc, -0.45 * w, -0.35 * w)
	end
end

-- Сшитый исполин: тяжёлая поступь вразвалку, молот тянет плечо, малая голова живёт сама по себе
local function giantPose(style, s, acc)
	local move, phase, now, seed = s.move or 0, s.phase or 0, s.now or 0, s.seed or 0
	if s.die and s.die >= 0 then
		-- колени подгибаются, исполин рушится ничком, руки раскинуты
		local fall = smooth(s.die / 0.6)
		local shake = sin(s.die * 14) * (1 - fall)
		add(acc, "RightArm", -0.15 * fall + shake * 0.2, 0, 0.6 * fall)
		add(acc, "LeftArm", 2.35 * fall - shake * 0.2, 0, -0.35 * fall)
		add(acc, "LeftForeArm", 0.3 * fall, 0, 0)
		add(acc, "RightUpLeg", -0.15 * fall, 0, 0.12 * fall)
		add(acc, "LeftUpLeg", 0.1 * fall, 0, -0.15 * fall)
		add(acc, "LeftLeg", -0.35 * fall, 0, 0)
		add(acc, "Head", 0.45 * fall, 0.3 * fall, 0)
		add(acc, "Head2", 0.3 * fall, 0, 0.3 * fall)
		add(acc, "Jaw", -0.35 * fall, 0, 0)
		return
	end
	local breath = sin(now * 1.2 + seed)
	add(acc, "Spine", breath * 0.03, 0, 0)
	add(acc, "RightArm", breath * 0.03, 0, 0.04)
	add(acc, "LeftArm", -breath * 0.04, 0, -0.04)
	add(acc, "Head", 0, sin(now * 0.6 + seed) * 0.18 * (1 - move), 0)
	add(acc, "Head2", sin(now * 2.3 + seed) * 0.08, sin(now * 1.1 + seed * 2) * 0.35, sin(now * 1.7 + seed) * 0.10)
	add(acc, "Jaw", -0.10 - 0.08 * breath, 0, 0)
	if move > 0.01 then
		local sw = sin(phase)
		add(acc, "LeftUpLeg", 0.5 * sw * move, 0, 0)
		add(acc, "RightUpLeg", -0.5 * sw * move, 0, 0)
		add(acc, "LeftLeg", -0.7 * max(0, cos(phase)) * move, 0, 0)
		add(acc, "RightLeg", -0.7 * max(0, -cos(phase)) * move, 0, 0)
		add(acc, "LeftArm", -0.45 * sw * move, 0, -0.08 * move)
		add(acc, "LeftForeArm", 0.25 * move, 0, 0)
		add(acc, "RightArm", 0.28 * sw * move, 0, -0.06 * move) -- молот ближе к ноге: иначе заденет косяк ворот
		add(acc, "Spine", -0.16 * move, 0.14 * sw * move, 0.07 * sw * move)
		add(acc, "Head", 0.12 * move, -0.12 * sw * move, 0)
	end
	strike(style, s, acc)
	if s.hit and s.hit >= 0 and s.hit < 0.3 then
		local h = bump(s.hit, 0, 0.3)
		add(acc, "Spine", 0.22, 0, 0, h)
		add(acc, "Head", 0.25, 0, 0.15, h)
		add(acc, "Head2", 0.4, 0, -0.2, h)
		add(acc, "LeftArm", 0, 0, -0.3, h)
	end
	if s.cheer then
		-- ревёт и трясёт молотом
		local w = smooth(s.cheer / 0.4)
		local pump = sin(s.cheer * 6 + seed)
		add(acc, "RightArm", (2.1 + 0.25 * pump) * w, 0, 0.4 * w)
		add(acc, "LeftArm", (0.9 - 0.2 * pump) * w, 0, -0.7 * w)
		add(acc, "LeftForeArm", 0.8 * w, 0, 0)
		add(acc, "Spine", 0.2 * w, 0, 0)
		add(acc, "Head", 0.25 * w, 0, 0)
		add(acc, "Jaw", -0.5 * w, 0, 0)
		add(acc, "Head2", 0.2 * w, 0, 0.25 * pump * w)
	elseif s.defeat then
		local w = smooth(s.defeat / 1.2)
		add(acc, "Spine", -0.4 * w, 0, 0)
		add(acc, "Head", -0.3 * w, 0, 0)
		add(acc, "Head2", -0.35 * w, 0, 0)
		add(acc, "RightArm", 0.35 * w, 0, 0)
		add(acc, "LeftArm", 0.35 * w, 0, 0)
	end
end

-- Дракон — четвероногий с крыльями: движения коня плюс шея волной, пасть, хвост и крылья
local function dragonExtra(s, acc)
	local move, phase, now, seed = s.move or 0, s.phase or 0, s.now or 0, s.seed or 0
	if s.die and s.die >= 0 then
		local fall = smooth(s.die / 0.6)
		add(acc, "Neck", -0.35 * fall, 0, 0)
		add(acc, "Jaw", -0.4 * fall, 0, 0)
		wings(acc, 0.8 * fall) -- крылья складываются за спиной и ложатся на землю
		return
	end
	local breath = sin(now * 1.6 + seed)
	add(acc, "Neck", breath * 0.04 + 0.08 * sin(phase * 2 + 0.8) * move, sin(now * 0.6 + seed) * 0.10, 0)
	add(acc, "Jaw", -0.05 - 0.05 * breath, 0, 0)
	add(acc, "TailTip", sin(now * 1.4 + seed) * 0.10, sin(now * 1.9 + seed - 0.8) * 0.35, 0)
	wings(acc, breath * 0.05 + (0.12 + 0.18 * sin(phase * 2 - 0.4)) * move)
	if s.hit and s.hit >= 0 and s.hit < 0.3 then
		local h = bump(s.hit, 0, 0.3)
		add(acc, "Jaw", -0.4, 0, 0, h)
		wings(acc, 0.3 * h)
	end
	if s.cheer then
		local w = smooth(s.cheer / 0.4)
		wings(acc, 0.28 * sin(s.cheer * 6 + seed) * w)
		add(acc, "Neck", 0.2 * w, 0, 0)
		add(acc, "MountHead", 0.5 * w, 0, 0) -- запрокинул голову и ревёт
		add(acc, "Jaw", -0.5 * w, 0, 0)
	elseif s.defeat then
		wings(acc, -0.5 * smooth(s.defeat / 1.2))
	end
end

local function mountPose(style, s, acc)
	local move = s.move or 0
	local phase = s.phase or 0
	local now = s.now or 0
	local seed = s.seed or 0
	local kind = style.mount
	if kind == "bird" then
		return birdPose(style, s, acc)
	elseif kind == "giant" then
		return giantPose(style, s, acc)
	elseif style.wings then
		dragonExtra(s, acc)
	end

	-- гибель: всадник валится набок, лапы и ноги подламываются (само тело роняет UnitAnimator)
	if s.die and s.die >= 0 then
		local fall = smooth(s.die / 0.6)
		local kick = sin(s.die * 16) * (1 - fall)
		if kind == "wolf" then
			add(acc, "RightArm", -0.6 * fall + kick * 0.3, 0, 1.1 * fall)
			add(acc, "LeftArm", -0.4 * fall - kick * 0.3, 0, -0.5 * fall)
			add(acc, "Head", 0.5 * fall, 0, 0.3 * fall)
			add(acc, "BackRightUp", 0.5 * fall, 0, 0)
		else
			add(acc, "Spine", -0.5 * fall, 0, (kind == "quad" and -0.1 or 0.7) * fall) -- на боку всадник вытягивается вдоль земли
			add(acc, "Head", 0.4 * fall, 0, 0)
			add(acc, "RightArm", 0.5 * fall, 0, (kind == "quad" and 0.3 or 1.0) * fall)
			add(acc, "LeftArm", 0.3 * fall, 0, -0.8 * fall)
			if kind == "quad" then
				add(acc, "FrontLeftUp", 0.9 * fall + kick * 0.3, 0, 0)
				add(acc, "FrontLeftLow", -1.2 * fall, 0, 0)
				add(acc, "FrontRightUp", 0.7 * fall - kick * 0.3, 0, 0)
				add(acc, "FrontRightLow", -1.1 * fall, 0, 0)
				add(acc, "MountHead", -0.4 * fall, 0, 0)
			else
				-- краб ложится на брюхо: ноги разъезжаются вверх, клешни вытягиваются вперёд
				add(acc, "ClawRightUp", 0.35 * fall, 0, 0)
				add(acc, "ClawLeftUp", 0.35 * fall, 0, 0)
				add(acc, "LegsRight", 0, 0, (1.1 + kick * 0.4) * fall)
				add(acc, "LegsLeft", 0, 0, -(1.1 - kick * 0.4) * fall)
			end
		end
		return
	end

	-- дыхание и хвост
	local breath = sin(now * 1.6 + seed)
	if kind == "wolf" then
		add(acc, "Spine", breath * 0.04, 0, 0)
		add(acc, "Tail", 0, sin(now * 2.3 + seed) * 0.25 + sin(phase) * 0.4 * move, 0)
	else
		add(acc, "Spine", breath * 0.03, 0, 0)
		if kind == "quad" then
			add(acc, "Chest", breath * 0.025, 0, 0)
			add(acc, "MountHead", sin(now * 0.9 + seed) * 0.06, sin(now * 0.5 + seed * 3) * 0.15, 0)
			add(acc, "Tail", 0, sin(now * 1.9 + seed) * 0.3, 0)
		else
			-- краб шевелит клешнями и пощёлкивает
			add(acc, "ClawRightUp", sin(now * 1.3 + seed) * 0.08, 0, 0)
			add(acc, "ClawLeftUp", sin(now * 1.1 + seed + 1) * 0.08, 0, 0)
			add(acc, "ClawRightLow", max(0, sin(now * 3.1 + seed)) * 0.15, 0, 0)
		end
	end

	-- бег
	if move > 0.01 then
		if kind == "wolf" then
			-- галоп: передние лапы вместе, задние вместе, спина волной
			local sw = sin(phase)
			-- правая лапа держит тесак: назад она отходит меньше и согнута, иначе клинок режет землю
			add(acc, "RightArm", (sw > 0 and 0.8 or 0.35) * sw * move, 0, 0)
			add(acc, "LeftArm", 0.7 * sin(phase + 0.4) * move, 0, 0)
			add(acc, "RightForeArm", 0.35 * move, 0, 0)
			add(acc, "LeftForeArm", -0.5 * max(0, cos(phase + 0.4)) * move, 0, 0)
			add(acc, "BackRightUp", -0.7 * sw * move, 0, 0)
			add(acc, "BackLeftUp", -0.6 * sin(phase + 0.4) * move, 0, 0)
			add(acc, "BackRightLow", 0.5 * max(0, -cos(phase)) * move, 0, 0)
			add(acc, "BackLeftLow", 0.5 * max(0, -cos(phase + 0.4)) * move, 0, 0)
			add(acc, "Spine", 0.15 * cos(phase) * move, 0, 0)
			add(acc, "Head", -0.12 * cos(phase) * move, 0, 0)
		elseif kind == "quad" then
			gait(acc, "Front", "Back", phase, 0.55 * move, 1)
			add(acc, "MountHead", 0.1 * sin(phase * 2) * move, 0, 0)
			add(acc, "Spine", -0.08 * move + 0.06 * sin(phase * 2) * move, 0, 0)
		else
			-- краб бежит боком: ноги перебирают пучками, клешни раскачиваются
			add(acc, "LegsRight", 0.35 * sin(phase * 2) * move, 0, 0.3 * max(0, cos(phase * 2)) * move)
			add(acc, "LegsLeft", -0.35 * sin(phase * 2) * move, 0, -0.3 * max(0, -cos(phase * 2)) * move)
			add(acc, "ClawRightUp", 0.15 * sin(phase) * move, 0, 0)
			add(acc, "ClawLeftUp", -0.15 * sin(phase) * move, 0, 0)
			add(acc, "Spine", 0, 0, 0.1 * sin(phase * 2) * move)
		end
		if kind ~= "wolf" then
			add(acc, "RightArm", 0.1 * sin(phase * 2) * move, 0, 0) -- всадник покачивается в седле
		end
	end

	-- удары
	strike(style, s, acc)

	-- попадание: отшатывается
	if s.hit and s.hit >= 0 and s.hit < 0.3 then
		local h = bump(s.hit, 0, 0.3)
		add(acc, "Spine", 0.3, 0, 0, h)
		add(acc, "Head", 0.3, 0, 0.2, h)
		if kind == "quad" then
			add(acc, "MountHead", 0.4, 0, 0, h)
		end
	end

	-- победа: оборотень встаёт и воет, лапы вверх; всадник потрясает оружием, конь и тигр вскидывают голову
	if s.cheer then
		local w = smooth(s.cheer / 0.4)
		local pump = sin(s.cheer * 6 + seed) * 0.25
		if kind == "wolf" then
			add(acc, "Spine", 0.6, 0, 0, w)
			add(acc, "Head", 0.5, 0, 0, w)
			add(acc, "RightArm", 1.9 + pump, 0, 0.5, w)
			add(acc, "LeftArm", 1.2 - pump * 0.5, 0, -0.6, w) -- выше левая лапа тянет перевязь
		else
			add(acc, "RightArm", 1.4 + pump, 0, 0.6, w)
			add(acc, "RightForeArm", 0.3, 0, 0, w)
			add(acc, "Head", -0.2, 0, 0, w)
			if kind == "quad" then
				add(acc, "MountHead", -0.4 + pump * 0.5, 0, 0, w)
				add(acc, "FrontLeftUp", 0.6 + pump, 0, 0, w)
				add(acc, "FrontLeftLow", -1.0, 0, 0, w)
			else
				add(acc, "ClawRightUp", 1.1 + pump, 0, 0, w)
				add(acc, "ClawLeftUp", 1.1 - pump, 0, 0, w)
			end
		end
	elseif s.defeat then
		local w = smooth(s.defeat / 1.2)
		add(acc, "Spine", -0.35, 0, 0, w)
		add(acc, "Head", 0.5, 0, 0, w)
		if kind == "wolf" then
			add(acc, "Tail", -0.6, 0, 0, w)
		elseif kind == "quad" then
			add(acc, "MountHead", -0.5, 0, 0, w)
		else
			add(acc, "ClawRightUp", -0.4, 0, 0, w)
			add(acc, "ClawLeftUp", -0.4, 0, 0, w)
		end
	end
end

------------------------------------------------------------------
-- Главная функция
------------------------------------------------------------------
-- s: kind (имя модели, например Kingdom_Spear), cls, phase, move (0..1), now, seed,
-- atk / hit / die (секунды с события или nil), atkN (номер атаки, для смены приёмов),
-- draw (0..1: стрелок готовит следующий выстрел, см. DRAWS),
-- combat (0..1: бой рядом — боевая стойка), wounded (0..1: насколько ранен),
-- cheer / defeat (секунды с конца матча), mourn (секунды с гибели соседа) и mournYaw (куда смотреть),
-- dieKind ("shot" | "melee" | "heavy").
-- out: { [кость] = { x, y, z } } — можно передавать одну и ту же таблицу.
function Skeleton.pose(s, out)
	out = out or {}
	for key in pairs(out) do
		out[key] = nil
	end
	local style = Skeleton.style(s.kind)
	local move = s.move or 0
	local phase = s.phase or 0
	local now = s.now or 0
	local seed = s.seed or 0

	if style.mount then
		mountPose(style, s, out)
		return out
	end

	if s.die and s.die >= 0 then
		deathPose(s, out)
		return out
	end

	-- стойка: тяжёлые сутулятся, в бою все пригибаются
	local combat = s.combat or 0
	if style.heavy then
		add(out, "Spine02", -0.12, 0, 0)
		add(out, "Head", 0.1, 0, 0)
	end
	if combat > 0 then
		add(out, "LeftUpLeg", 0.3, 0, -0.08, combat * (1 - move))
		add(out, "RightUpLeg", 0.15, 0, 0.08, combat * (1 - move))
		add(out, "LeftLeg", -0.45, 0, 0, combat * (1 - move))
		add(out, "RightLeg", -0.3, 0, 0, combat * (1 - move))
		add(out, "LeftFoot", 0.15, 0, 0, combat * (1 - move))
		add(out, "RightFoot", 0.15, 0, 0, combat * (1 - move))
		add(out, "Spine02", -0.12, 0, 0, combat)
	end

	-- дыхание
	add(out, "Spine", sin(now * 1.7 + seed) * 0.03, 0, 0)

	-- шаг: бедро, колено сгибается, когда нога идёт вперёд, руки встречно
	if move > 0.01 then
		local wounded = s.wounded or 0
		local amp = (style.heavy and 0.6 or 0.5) * move
		local swing = sin(phase)
		local limpL = 1 - 0.55 * wounded -- раненый бережёт левую ногу
		add(out, "LeftUpLeg", amp * swing * limpL, 0, 0)
		add(out, "RightUpLeg", -amp * swing, 0, 0)
		add(out, "LeftLeg", -0.8 * move * max(0, cos(phase)) * limpL, 0, 0)
		add(out, "RightLeg", -0.8 * move * max(0, -cos(phase)), 0, 0)
		add(out, "LeftFoot", 0.25 * move * max(0, cos(phase)), 0, 0)
		add(out, "RightFoot", 0.25 * move * max(0, -cos(phase)), 0, 0)
		if not style.twoHand then
			local arm = (style.robot and 0.15 or 0.3) * move
			add(out, "LeftArm", -arm * swing, 0, 0)
			add(out, "RightArm", arm * swing * 0.6, 0, 0) -- рука с оружием машет меньше
		end
		add(out, "Spine02", -0.06 * move - 0.15 * wounded * move, (style.heavy and 0.12 or 0.06) * swing * move, 0)
		add(out, "Head", 0.05 * move, -0.04 * swing * move, 0)
	end

	-- атака: приёмы по очереди
	local list = style.attacks
	local drawKeys = s.draw and s.draw > 0 and DRAWS[list[1 + (((s.atkN or 0) + 1) % #list)]]
	if drawKeys then
		-- стрелок готовит следующий выстрел: натягивает, вскидывает, собирает ци
		sampleKeys(drawKeys, s.draw, out, 1, style.robot)
	elseif s.atk and s.atkTime and s.atk >= 0 and s.atk < s.atkTime then
		local name = list[1 + ((s.atkN or 0) % #list)]
		sampleKeys(ATTACKS[name], s.atk / s.atkTime, out, 1, style.robot)
	elseif move < 0.2 and combat < 0.5 and not s.cheer and not s.defeat then
		idleHabit(style, s, out, 1 - combat * 2)
	end

	-- попадание: корпус отшатывается, голова запрокидывается
	if s.hit and s.hit >= 0 and s.hit < 0.3 then
		local h = bump(s.hit, 0, 0.3)
		local side = (seed % 2 < 1) and 1 or -1
		add(out, "Spine02", 0.3, 0.2 * side, 0, h)
		add(out, "Head", 0.35, 0, 0.15 * side, h)
		add(out, "LeftArm", 0, 0, -0.3, h)
		add(out, "RightArm", 0, 0, 0.3, h)
	end

	-- сосед погиб: оглядывается на него
	if s.mourn and s.mourn >= 0 and s.mourn < 1.6 and s.mournYaw then
		local k = bump(s.mourn, 0, 1.6)
		local yaw = math.clamp(s.mournYaw, -1.2, 1.2)
		add(out, "Head", 0.1, yaw * 0.6, 0, k)
		add(out, "Spine", 0, yaw * 0.35, 0, k)
	end

	if s.cheer then
		local w = smooth(s.cheer / 0.4)
		cheerPose(style, s, out, w)
	elseif s.defeat then
		defeatPose(s, out, 1)
	end
	return out
end

return Skeleton
