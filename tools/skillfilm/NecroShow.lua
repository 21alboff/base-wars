-- Сцена для сравнения стилей: Повелитель мёртвых бьёт сериями, потом «Хватка мёртвых», души и исполин.
-- Подключает skillfilm.py при SCENE=этот файл: дописывается в конец SkillDemos, эффекты рисует effects.js.
local N = { hits = { 0.6, 1.12, 1.64, 2.5, 3.02, 3.54 }, grab = 4.7, souls = 6.2, blows = { 6.95, 7.25, 7.55, 7.85, 8.15 }, ult = 8.9, x = 0.6, z = -1.8 }
N.rise, N.slam = N.ult + 0.3, N.ult + 3.1
N.smash = N.slam + 0.88
local HELD = { { 4.4, -3.6 }, { 9.7, -0.2 }, { 4.6, 2.6 }, { 10.6, -5.4 } }
S["necro.show"] = { time = 15.6, wide = 26, play = function(t, s)
	s.hero.x = -4
	for i, at in ipairs(N.hits) do
		strike(s, t, at, "necro", (i - 1) % 3 + 1)
	end
	cast(s, t, N.grab, "necro", "Q", "B")
	cast(s, t, N.souls, "necro", "W", "A")
	cast(s, t, N.ult, "necro", "R", "A")
	local f = foe(s, 1.1, 0)
	for i, at in ipairs(N.hits) do
		hurt(f, t, at + 0.12, i % 3 == 0 and 0.5 or 0.12)
	end
	die(f, t, N.hits[6] + 0.14)
	for i, at in ipairs(HELD) do
		local g = foe(s, at[1] + 12 * (1 - out(part(t, 3.3 + i * 0.1, N.grab + 0.1))), at[2])
		local hold = part(t, N.grab + 0.2, N.grab + 0.4) * (1 - part(t, N.rise + 0.6, N.rise + 1))
		g.x += 0.1 * hold * sin(t * 27 + i * 2)
		g.tilt += 0.1 * hold * sin(t * 9 + i)
		for k, b in ipairs(N.blows) do
			if (k + i) % 2 == 0 then
				hurt(g, t, b, 0.08)
			end
		end
		g.x -= 0.6 * part(t, N.rise + 1, N.slam)
		hurt(g, t, N.smash + 0.03 + i * 0.02, 1.6)
		g.y += 3.4 * sin(pi * part(t, N.smash + 0.03, N.smash + 0.6))
		die(g, t, N.smash + 0.12)
	end
	s.giant = {}
	for i, c in ipairs({ { "Rise", N.rise }, { "Slam", N.slam }, { "Idle", N.slam + 1.7 } }) do
		local after = ({ N.slam, N.slam + 1.7, 99 })[i]
		if t >= c[2] and t < after + 0.18 then
			table.insert(s.giant, { c[1], t - c[2], (i == 1 and 1 or part(t, c[2], c[2] + 0.18)) * (1 - part(t, after, after + 0.18)), N.x, N.z })
		end
	end
end }
