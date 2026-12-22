-- ModuleScript "LevelShow" -> StarterPlayerScripts.Client
-- Новый уровень героя в мире: свет стягивается к герою, потом столб света и кольцо по земле (рисует StrikeFx).
-- Посмотреть без Studio: node tests/preview/skillshow.mjs папка levelup

local Fx = require(script.Parent:WaitForChild("StrikeFx"))

local Show = {}
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 196, 60)
local AMBER = Color3.fromRGB(255, 140, 40)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- ось цилиндра по X, ставим её вертикально

-- Нарастание: кольцо сжимается к ногам, вокруг тела поднимаются ленты
function Show.charge(ground, life)
	Fx.ring({ center = ground, r = 7, r1 = 1.4, width = 0.5, color = AMBER, life = life })
	for i = 1, Fx.isLite() and 2 or 3 do
		Fx.helix({ a = ground + Vector3.new(0, 0.3, 0), b = ground + Vector3.new(0, 6.5, 0), r = 3.4, r1 = 1.2, turns = 0.8,
			phase = i * 2.1, width = 0.4, color = i % 2 == 0 and AMBER or GOLD, life = life, draw = 0.75, tail = 0.3 })
	end
end

local function pillar(ground, height, width, color, alpha, life)
	Fx.solid({ shape = Enum.PartType.Cylinder, color = color, life = life, step = function(k)
		local grow = Fx.out(k * 5)
		local w = width * grow * (1 - 0.75 * math.clamp((k - 0.25) / 0.75, 0, 1))
		local h = height * grow
		return CFrame.new(ground + Vector3.new(0, h / 2, 0)) * UPRIGHT, Vector3.new(h, w, w), 1 - alpha * (1 - k * k)
	end })
end

-- Взрыв. small — уровень взял другой игрок: только столб и кольцо
function Show.burst(ground, small)
	pillar(ground, small and 26 or 44, 5.5, GOLD, 0.35, 0.9)
	pillar(ground, small and 26 or 44, 2, WHITE, 0.55, 0.4)
	Fx.ring({ center = ground, r = 1, r1 = small and 8 or 11, width = 0.9, color = GOLD, life = 0.75 })
	if small then
		return
	end
	Fx.ring({ center = ground, r = 0.5, r1 = 7, width = 0.6, color = AMBER, life = 0.6, delay = 0.1 })
	Fx.fountain({ center = ground + Vector3.new(0, 1.5, 0), r = 5, count = 8, width = 0.4, colors = { GOLD, AMBER, WHITE }, life = 0.7, thin = true })
	Fx.sparks(ground + Vector3.new(0, 3, 0), GOLD, 26, 20)
	Fx.light(ground + Vector3.new(0, 4, 0), GOLD, 26, 0.7)
end

return Show
