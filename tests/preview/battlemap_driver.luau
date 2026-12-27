-- Сценарий превью мини-карты: настоящий бой BattleSim несколько минут, сводка раз в секунду, как с сервера.
-- Склеивается после battlemap_shim.luau и BattleMap.client.lua (см. battlemap.py).
do
	local Sim = BattleSimReal.new(Config)
	local Army = ArmyReal.new(Config)
	local m = Sim.newMatch()
	m.buildingHpMult = Config.Army.buildingHpMult
	Sim.buildBases(m)
	Sim.startWar(m)
	local armies = { Army.newState(), Army.newState() }
	StateEvent.OnClientEvent:Fire({ phase = "battle", matchId = 7, side = SIDE })

	-- свой герой у лагеря волков, вражеский бот у моста нижней линии
	local char = new("Model", "Character")
	local root = new("Part", "HumanoidRootPart")
	root.Parent = char
	local hum = new("Humanoid", "Humanoid")
	hum.Health = 100
	hum.Parent = char
	local mySign = SIDE == 1 and -1 or 1
	root.Position = Vector3.new(mySign * 98, 0, 82 * -mySign)
	root.CFrame = { LookVector = Vector3.new(-mySign * 0.8, 0, 0.6 * mySign) }
	player.Character = char

	local lastPack = nil
	local waveIndex = 0
	local seconds = TOTAL_SECONDS
	local t = 0
	for step = 1, seconds * 10 do
		if (step - 1) % (Config.Army.waveEvery * 10) == 0 then
			waveIndex += 1
			-- армия стороны 1 растёт быстрее: к концу у неё перевес
			armies[1].level = math.min(9, 1 + waveIndex)
			armies[2].level = math.min(9, 1 + math.floor(waveIndex / 2))
			for side = 1, 2 do
				local st = armies[side]
				Sim.spawnWave(m, side, Army.wave(st, waveIndex), Army.multiplier(st), Config.Army.maxAlivePerLane, Army.siegeMult(st))
			end
		end
		Sim.step(m, 0.1)
		if step % 10 == 0 then
			t += 1
			fakeClock = t
			local power = ArmyPowerReal.compute(m.units)
			local towers = { {}, {} }
			for side = 1, 2 do
				for lane = 1, 3 do
					local alive = {}
					for i, tw in ipairs(m.towers[side][lane]) do
						alive[i] = tw.hp > 0
					end
					towers[side][lane] = alive
				end
			end
			local camps, campSpots = {}, {}
			local perSide = #Config.Creeps.camps
			for i = 1, 2 * perSide do
				camps[i] = not (i == 1 or i == 2 or i == perSide + 2) -- пара своих лагерей и один вражеский зачищены
				local def = Config.Creeps.camps[(i - 1) % perSide + 1]
				local sgn = i <= perSide and -1 or 1
				campSpots[i] = { i <= perSide and 1 or 2, sgn * def.x, def.z }
			end
			local towerSpots = { {}, {} }
			for side = 1, 2 do
				for lane = 1, 3 do
					for _, tw in ipairs(m.towers[side][lane]) do
						table.insert(towerSpots[side], { tw.x, tw.z, tw.hp > 0 })
					end
				end
			end
			-- свой герой у лагеря волков, вражеский — у моста, в обзоре
			local heroes = {
				{ SIDE, mySign * 98, 82 * -mySign, true },
				{ 3 - SIDE, mySign * 40, 82 * -mySign },
			}
			local view = ArmyPowerReal.forSide(SIDE, { units = m.units, heroes = heroes, towers = towerSpots, camps = campSpots }, Config.Map)
			local campState = {}
			for i, known in ipairs(view.campsKnown) do
				campState[i] = known and camps[i] or false
			end
			local b = ArmyPowerReal.pack({
				total = power.total,
				lanes = power.lanes,
				towers = towers,
				camps = campState,
				campsKnown = view.campsKnown,
				heroes = view.heroes,
				units = view.units,
			}, Config.Map.HalfX, Config.Map.HalfZ)
			lastPack = b
			IntelEvent.OnClientEvent:Fire(b, 7)
			services.RunService.Heartbeat:Fire(1) -- фронт дошёл до места
			if DEBUG and t % 20 == 0 then
				print(string.format("t=%d units=%d power %.0f / %.0f", t, #m.units, power.total[1], power.total[2]))
			end
		end
	end
	if BIG then
		for _, o in ipairs(all) do
			if o.ClassName == "TextButton" and o.Parent and o.Parent.Name == "MiniMap" then
				o.Activated:Fire()
			end
		end
		IntelEvent.OnClientEvent:Fire(lastPack, 7)
	end
end

------------------------------------------------------------------
-- Выгрузка видимых элементов в порядке рисования
------------------------------------------------------------------
local function visibleChain(o)
	local p = o
	while p do
		if p.ClassName == "ScreenGui" then
			return p._props.Enabled ~= false
		end
		if p._props.Visible == false then
			return false
		end
		p = rawget(p, "_parent")
	end
	return false
end

local function num(v)
	return string.format("%.2f", v)
end
local function col(c)
	if not c then
		return "-"
	end
	return string.format("%d,%d,%d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local GUI = { Frame = true, TextLabel = true, TextButton = true }
local function emit(o)
	if o.ClassName == "ImageLabel" and visibleChain(o) then
		local p, s = absOf(o)
		local at, size = o._props.ImageRectOffset or Vector2.zero, o._props.ImageRectSize or Vector2.zero
		print(table.concat({ "I", num(p.X), num(p.Y), num(s.X), num(s.Y), num(o._props.Rotation or 0), o._props.Image or "",
			num(at.X), num(at.Y), num(size.X), num(size.Y), o._props.ImageColor3 and col(o._props.ImageColor3) or "255,255,255",
			num(o._props.ImageTransparency or 0) }, "\t"))
	end
	if GUI[o.ClassName] and visibleChain(o) then
		local p, s = absOf(o)
		local cornerR, strokeC, strokeT = 0, "-", 0
		local maxText = nil
		for _, c in ipairs(o._children) do
			if c.ClassName == "UICorner" then
				cornerR = c._props.CornerRadius and c._props.CornerRadius.Offset or 0
			elseif c.ClassName == "UIStroke" then
				strokeC, strokeT = col(c._props.Color), c._props.Thickness or 1
			elseif c.ClassName == "UITextSizeConstraint" then
				maxText = c._props.MaxTextSize
			end
		end
		local text = o._props.Text or ""
		print(table.concat({
			"G", num(p.X), num(p.Y), num(s.X), num(s.Y), num(o._props.Rotation or 0),
			col(o._props.BackgroundColor3), num(o._props.BackgroundTransparency or 0),
			tostring(cornerR), strokeC, num(strokeT),
			col(o._props.TextColor3), tostring(maxText or o._props.TextSize or 14),
			tostring(o._props.TextXAlignment or "Center"), tostring(o._props.TextYAlignment or "Center"),
			o._props.TextScaled and "1" or o._props.TextWrapped and "0" or "n", -- n: одной строкой, без переноса
			(text:gsub("\t", " "):gsub("\n", "\\n")),
		}, "\t"))
	end
	local kids = table.clone(o._children)
	table.sort(kids, function(a, b)
		local za, zb = a._props.ZIndex or 1, b._props.ZIndex or 1
		if za ~= zb then
			return za < zb
		end
		return a._order < b._order
	end)
	for _, c in ipairs(kids) do
		emit(c)
	end
end

local guis = {}
for _, c in ipairs(playerGui._children) do
	if c.ClassName == "ScreenGui" then
		table.insert(guis, c)
	end
end
table.sort(guis, function(a, b)
	return (a._props.DisplayOrder or 0) < (b._props.DisplayOrder or 0)
end)
for _, g in ipairs(guis) do
	emit(g)
end
