-- Проход через ворота: боец на экране не задевает косяки и не прыгает (BattleSim.viewPoint, отчёт dot 325).
-- Запуск: luau tests/gateview.luau
local Config = require("../src/shared/Config")
local Sim = require("../src/shared/BattleSim").new(Config)
local Map = Config.Map
local failed, passed, worst = 0, 0, 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local function gate(u) -- { вдоль стены от середины проёма, от стены } для точки на экране
	local f = u.side == 1 and -1 or 1 -- наружу от вражеских ворот
	local phi = math.rad((u.lane - 2) * 60)
	local nx, nz = f * math.cos(phi), math.sin(phi)
	local x, z = Sim.viewPoint(u)
	local dx, dz = x + f * Map.GateX[u.lane], z - Map.GateZ[u.lane]
	return dz * nx - dx * nz, dx * nx + dz * nz, x, z
end
for side = 1, 2 do
	for lane = 1, 3 do
		for look = 1, 3 do
			local m = Sim.newMatch()
			Sim.buildBases(m)
			Sim.startWar(m)
			m.units = {}
			for _, b in ipairs(m.buildings) do
				if b.side ~= side and b.btype == "Tower" then
					b.hp = 0
				end
			end
			m.gateOpen[3 - side][lane] = true
			local f = side == 1 and 1 or -1
			local wave = {}
			for i = 1, 6 do
				table.insert(wave, { lane = lane, class = i == 1 and "Cavalry" or "Spear", rank = 3, look = look })
			end
			Sim.spawnWave(m, side, wave, 1, 99, 1)
			for _, u in ipairs(m.units) do -- сразу к чужим воротам
				u.x = f * (Map.GateX[lane] - 40) + (u.x + f * Map.GateX[lane])
				u.z = Sim.laneZ(lane, u.x)
				u.hp = 1e6
			end
			local last = {}
			for _ = 1, 400 do
				Sim.step(m, 0.1)
				for _, u in ipairs(m.units) do
					local t, n, x, z = gate(u)
					local big = u.class == "Cavalry" and look == 3
					if math.abs(n) < 5 and u.throughGate then
						passed += 1
						local room = big and 0 or math.max(0, Map.GateWidth / 2 - u.size[1] / 2 - 0.5)
						check(math.abs(t) <= room + 0.01, string.format("линия %d, вид %d: %s в %.1f от середины проёма, можно %.1f", lane, look, u.class, t, room))
					end
					if last[u] then
						local step = math.sqrt((x - last[u][1]) ^ 2 + (z - last[u][2]) ^ 2)
						local own = math.sqrt((u.x - last[u][3]) ^ 2 + (u.z - last[u][4]) ^ 2)
						worst = math.max(worst, step - own)
						check(step - own < 1.2, string.format("линия %d: %s прыгнул на %.1f, а шёл %.1f", lane, u.class, step, own))
					end
					last[u] = { x, z, u.x, u.z }
				end
			end
		end
	end
end
-- Толчки героя в проёме: точка боя не уходит за косяк, а герой находит бойца там, где его видно (отчёт dot 337)
local pushed, found = 0, 0
for side = 1, 2 do
	for lane = 1, 3 do
		for look = 1, 3 do
			local m = Sim.newMatch()
			Sim.buildBases(m)
			Sim.startWar(m)
			m.units = {}
			m.gateOpen[3 - side][lane] = true
			Sim.spawnWave(m, side, { { lane = lane, class = "Cavalry", rank = 3, look = look } }, 1, 99, 1)
			local u = m.units[1]
			local f = side == 1 and 1 or -1
			local phi = math.rad((lane - 2) * 60)
			local nx, nz = -f * math.cos(phi), math.sin(phi)
			for _, way in ipairs({ -1, 1 }) do
				u.x, u.z, u.throughGate = f * Map.GateX[lane], Map.GateZ[lane], true
				for _ = 1, 6 do
					Sim.pushUnits(m, side, u.x, u.z, 1, -nz * way, nx * way, 4)
					local dx, dz = u.x - f * Map.GateX[lane], u.z - Map.GateZ[lane]
					local t = math.abs(dz * nx - dx * nz)
					pushed = math.max(pushed, t)
					check(t <= Map.GateWidth / 2, string.format("линия %d: толчок вынес бойца на %.1f от середины проёма", lane, t))
					local vx, vz = Sim.viewPoint(u)
					local near = Sim.unitsNear(m, side, vx, vz, 0, true)
					check(#near == 1, "герой не нашёл бойца там, где его видно")
					found += #near
				end
			end
		end
	end
end
check(pushed > 1 and found > 0, "толчок в проёме не сдвинул никого")

check(passed > 500, "в проёме почти никого не было: " .. passed)
if failed == 0 then
	print(string.format("ворота: всё в порядке, точек в проёме %d, лишний шаг не больше %.2f", passed, worst))
else
	print(string.format("ворота: ошибок %d", failed))
	os.exit(1)
end
