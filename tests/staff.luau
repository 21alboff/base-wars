-- Сценарии для tests/staff.py. Начало (часы, очередь, сервисы) взято из tests/zones.luau.
local V = Vector3.new
local remotes = { Hit = HIT }
SENT, BOUND = {}, {} -- что ушло серверу и какие кнопки привязаны
local function remote(name)
	remotes[name] = remotes[name] or signal()
	return { OnClientEvent = remotes[name], FireServer = function(_, what)
		table.insert(SENT, tostring(what))
	end }
end
-- герой-маг стоит в начале координат и смотрит на -Z
local attrs = { HeroClass = "mage", Potions = 1 }
ME.GetAttribute = function(_, k)
	return attrs[k]
end
ME.GetAttributeChangedSignal = function()
	return signal()
end
local body = Instance.new("Model")
local hum = Instance.new("Humanoid")
hum.Health, hum.MaxHealth, hum.WalkSpeed, hum.Parent = 100, 100, 16, body
local root = Instance.new("Part")
root.Name, root.CFrame, root.Parent = "HumanoidRootPart", CFrame.new(0, 3, 0), body
body.PrimaryPart, body.Parent = root, workspace
ME.Character = body
local playersService = { LocalPlayer = ME, GetPlayers = function()
	return { ME }
end, GetPlayerFromCharacter = function(_, c)
	return c == body and ME or nil
end }
local wasService = game.GetService
game.GetService = function(self, name)
	if name == "Players" then
		return playersService
	elseif name == "ReplicatedStorage" then
		return { WaitForChild = function(_, n)
			return n == "Shared" and item("Shared") or { WaitForChild = function(_, e)
				return remote(e)
			end }
		end }
	end
	return wasService(self, name)
end
workspace.CurrentCamera = { CFrame = CFrame.new(0, 12, 14), CameraType = Enum.CameraType.Custom, ViewportSize = Vector2.new(844, 390) }
MODULES.DamageNumbers = function() -- цифры здесь не нужны
	return setmetatable({ COLORS = {} }, { __index = function()
		return function() end
	end })
end
for _, name in ipairs({ "PreSimulation", "WindowFocusReleased", "MenuOpened", "Died" }) do
	__SIGNALS[name] = true
end
Enum.RenderPriority = { Camera = { Value = 200 }, Last = { Value = 2000 } }
for _, name in ipairs({ "BindAction", "UnbindAction", "SetTitle", "SetPosition", "GetButton" }) do
	I[name] = function() end
end
I.BindAction = function(_, name, fn)
	BOUND[name] = fn
end
GUI.MenuOpened = signal()
script = Instance.new("LocalScript") -- HeroCombat кладёт в себя поворот плеча
rawget(script, "__props").Parent = item("client")
--@@CLIENT@@
local Fx = require({ __module = "StrikeFx" })
local Show = require({ __module = "SkillShow" })
local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local function step(seconds)
	local untilT = CLOCK + seconds
	while CLOCK < untilT do
		CLOCK += 0.02
		local due = queue
		queue = {}
		for _, q in ipairs(due) do
			if q[1] <= CLOCK then
				q[2](unpack(q[3]))
			else
				table.insert(queue, q)
			end
		end
		Fx.step(CLOCK)
	end
end

local shots, forks, embers = {}, {}, {}
local realShot, realFork, realEmber = Show.staffShot, Show.staffFork, Show.staffEmber
Show.staffShot = function(...)
	table.insert(shots, { ... })
	realShot(...)
end
Show.staffFork = function(...)
	table.insert(forks, { ... })
	realFork(...)
end
Show.staffEmber = function(target, ...)
	table.insert(embers, { CLOCK, target })
	realEmber(target, ...)
end
local function reset()
	table.clear(shots)
	table.clear(forks)
	table.clear(embers)
end

local wolves = {} -- стоят далеко друг от друга, чтобы время прилёта заметно отличалось
for i, z in ipairs({ -7, -15, -23 }) do
	local m, h, r = Instance.new("Model"), Instance.new("Humanoid"), Instance.new("Part")
	h.Health, h.MaxHealth, h.Parent = 1000, 1000, m
	r.Name, r.Size, r.CFrame, r.Parent = "HumanoidRootPart", V(2, 2, 2), CFrame.new(i - 2, 3, z), m
	m.PrimaryPart, m.Parent = r, workspace
	wolves[i] = m
end
local function at(i)
	return wolves[i].PrimaryPart.Position
end

-- 1. Свой выстрел: один заряд в ближнего, нити к остальным задетым; ответ сервера второго заряда не рисует
for swing, hits in ipairs({ 2, 2, 3 }) do
	reset()
	local began = CLOCK
	SHOOT({ wolves[3], wolves[1], wolves[2] }, swing) -- порядок целей не важен: ближнего выбирает сам
	check(#shots == 1 and (shots[1][2] - at(1)).Magnitude < 3, "удар " .. swing .. ": зарядов " .. #shots .. " или летит не в ближнего")
	check(#forks == hits - 1, "удар " .. swing .. ": нитей " .. #forks .. " вместо " .. hits - 1)
	for i, f in ipairs(forks) do
		check((f[3] - at(i + 1)).Magnitude < 3, "удар " .. swing .. ": нить " .. i .. " не к своей цели")
	end
	for i = 1, hits do
		HIT:fire({ attacker = ME, target = wolves[i], position = at(i), amount = 10, label = "light" })
	end
	step(0.4)
	check(#shots == 1 and #forks == hits - 1, "удар " .. swing .. ": ответ сервера нарисовал лишний заряд")
	check(#embers == hits, "удар " .. swing .. ": попаданий нарисовано " .. #embers .. " вместо " .. hits)
	for _, e in ipairs(embers) do
		local i = table.find(wolves, e[2])
		local fly = (at(i) - shots[1][1]).Magnitude / Show.STAFF_SPEED
		check(math.abs(e[1] - began - fly) < 0.05, string.format("удар %d: цель %d вспыхнула через %.2f с, а заряд летит %.2f", swing, i, e[1] - began, fly))
	end
	step(3)
end

-- 2. Промах: заряд есть, нитей нет
reset()
SHOOT({}, 1)
check(#shots == 1 and #forks == 0 and shots[1][4] == true, "промах нарисован не так")
step(3)

-- 3. Чужой выстрел рисуется по точкам сервера; от бота нитей не приходит
reset()
remotes.StaffBolt:fire({ Character = body }, V(20, 3, 0), at(1), true, { at(2), at(3) })
check(#shots == 1 and shots[1][3] == 3 and #forks == 2, "чужой третий удар: зарядов " .. #shots .. ", нитей " .. #forks)
remotes.StaffBolt:fire(nil, V(20, 3, 0), at(1), false)
check(#shots == 2 and #forks == 2, "выстрел бота нарисован не так")
remotes.StaffBolt:fire(ME, V(0, 3, 0), at(1), false, { at(2) })
check(#shots == 2, "свой выстрел, пришедший с сервера, нарисован второй раз")
step(3)

-- 4. Нить и правда видна в полёте и убирает за собой
local _, _, _, before = Fx.count()
realFork(V(0, 4, -3), at(1), at(3))
step(0.05)
check(select(4, Fx.count()) > before, "нить не видна")
step(3)
local beams, parts, live, puffs = Fx.count()
check(beams == 0 and parts == 0 and live == 0 and puffs == 0, "посох не убрал за собой: " .. beams .. " " .. parts .. " " .. live .. " " .. puffs)

-- Хватка мёртвых: руки там, где зверь остановился, а не где его схватили; за стеной рук нет
do
	local blaze = require({ __module = "BlazeFx" })
	local real, mesh, hands = blaze.hand, Fx.mesh, {}
	Fx.mesh = function() end -- сеток камней и рук под заглушкой нет
	blaze.hand = function(_, to, _, hold)
		table.insert(hands, { to = to, at = CLOCK, hold = hold })
	end
	local function grab(c)
		table.clear(hands)
		c.center, c.r, c.root, c.dur = V(0, 0, 0), 8, 1.8, 1.8
		Show.play("necro.Q.B", c)
		step(3)
	end
	step(0.1)
	local start = CLOCK
	local function boar() -- едет ещё 0,3 с по 18 стадов в секунду
		return V(2 + 18 * math.min(0.3, CLOCK - start), 3, 0)
	end
	grab({ foes = function() return { V(2, 3, 0) } end, prey = function() return boar end })
	check(#hands == 3, "рук под одним зверем: " .. #hands)
	for _, h in ipairs(hands) do
		check(math.abs(h.to.X - 7.4) < 0.1 and h.at - start < 0.6, "рука схватила пустое место: " .. h.to.X)
	end
	grab({ foes = function() return { V(2, 3, 0) } end, prey = function() return function() return nil end end })
	check(#hands == 0, "руки под погибшим зверем")
	grab({ foes = function() return {} end, clear = function(at) return at.X < 1 end })
	check(#hands > 0, "пустая зона без рук")
	for _, h in ipairs(hands) do
		check(h.to.X < 1, "рука за стеной")
	end
	blaze.hand, Fx.mesh = real, mesh
end

-- картинки лучей держатся в кадре крошечными квадратиками и в запас лучей не входят
do
	require({ __module = "BlazeFx" }).preload()
	require({ __module = "BlazeFx" }).preload()
	local fxFolder = workspace:FindFirstChild("StrikeFx")
	local warm = fxFolder and fxFolder:FindFirstChild("WarmTextures")
	local seen, count = {}, 0
	for _, b in ipairs(warm and warm:GetChildren() or {}) do
		if b:IsA("Beam") then
			count += 1
			check(not seen[b.Texture], "картинка держится дважды")
			seen[b.Texture] = true
		end
	end
	check(count == 34, "в кадре держится картинок лучей: " .. count .. " вместо 34")
	check(seen[require({ __module = "BlazeTex" }).Fx_Ring], "кольцо не держится в кадре")
	check((Fx.count()) == 0, "квадратики с картинками заняли запас лучей")
end

-- разряд, шар плазмы и граница мага: держатся свой срок, убирают за собой, разряд не повторяет кадр подряд
do
	local Blaze, Tex = require({ __module = "BlazeFx" }), require({ __module = "BlazeTex" })
	local V, folder = Vector3.new, workspace:FindFirstChild("StrikeFx")
	local at = CLOCK + 50
	CLOCK = at
	Fx.step(at)
	local before = Fx.count()
	Blaze.arc(V(0, 3, 0), V(8, 3, 0), 2, 0.4)
	Blaze.orb(function(t)
		return V(t * 10, 3, 0)
	end, 4, 0.4)
	Blaze.edge(V(0, 0, 0), 6, nil, 0.4)
	local last, changed, ring, card = nil, 0, 0, nil
	for i = 1, 11 do
		CLOCK = at + i * 0.03
		Fx.step(CLOCK)
		ring = 0
		for _, b in ipairs(folder:GetChildren()) do
			if b.Name == "FxCard" and b.Enabled then
				card = b
			elseif b.ClassName == "Beam" and b.Enabled then
				if b.Texture == Tex.FxMage_Edge then
					ring += 1
				elseif string.find(b.Texture, "%d") and b.FaceCamera ~= false then
					changed += last and last ~= b.Texture and 1 or 0
					last = b.Texture
				end
			end
		end
	end
	check(ring >= 8, "граница мага не нарисована: " .. ring)
	check(last ~= nil and changed == 0, "струя мага мерцает, как молния: " .. changed) -- молнии ilias отклонил 28.12.2026
	check(card ~= nil and math.abs(card.Adornee.WorldPosition.X - 3.3) < 0.2, "шар плазмы не едет за точкой")
	CLOCK = at + 1
	Fx.step(CLOCK)
	check((Fx.count()) == 0 and before == 0, "эффекты мага не убрали за собой: " .. (Fx.count()))
	check(card ~= nil and not card.Enabled, "шар плазмы остался на экране")
end

-- «Зелье» на телефоне: касание пьёт, палец уехал с кнопки или касание прервано — не пьёт
do
	local function press(shift, ending)
		SENT = {}
		local touch = { UserInputType = Enum.UserInputType.Touch, Position = V(600, 300, 0) }
		BOUND.HeroPotion("HeroPotion", Enum.UserInputState.Begin, touch)
		check(#SENT == 0, "зелье выпито до отпускания")
		touch.Position = V(600 + shift, 300, 0)
		BOUND.HeroPotion("HeroPotion", ending, touch)
		return table.find(SENT, "potion") ~= nil
	end
	check(press(0, Enum.UserInputState.End), "касание не пьёт зелье")
	check(press(20, Enum.UserInputState.End), "палец чуть сполз, зелье не выпито")
	check(not press(60, Enum.UserInputState.End), "палец уехал с кнопки, а зелье выпито")
	check(not press(0, Enum.UserInputState.Cancel), "касание прервано, а зелье выпито")
	SENT = {}
	BOUND.HeroPotion("HeroPotion", Enum.UserInputState.Begin, { UserInputType = Enum.UserInputType.Gamepad1 })
	check(#SENT == 1, "кнопка геймпада не пьёт зелье")
end

-- шар без r1 (взрыв бомбы труппы, Studio 28.12.2026) не роняет кадр и остаётся своего размера
do
	local at = CLOCK + 50
	CLOCK = at
	Fx.step(at)
	Fx.ball({ center = Vector3.new(0, 3, 0), r = 2, color = Color3.new(1, 1, 1), life = 0.2 })
	CLOCK = at + 0.1
	check(pcall(Fx.step, CLOCK), "шар без r1 роняет эффекты")
	CLOCK = at + 1
	Fx.step(CLOCK)
end

-- вспышки способностей в толпе делят один запас света: вся земля не должна становиться цветной
do
	local Fx, Blaze = require({ __module = "StrikeFx" }), require({ __module = "BlazeFx" })
	local real, sum, far = Fx.light, 0, 0
	Fx.light = function(_, _, range, _, bright)
		sum += bright
		far = math.max(far, range)
	end
	for _ = 1, 8 do
		Blaze.light(Vector3.new(0, 1, 0), Color3.new(0, 1, 0), 40, 0.5)
	end
	Fx.light = real
	check(sum > 1 and sum <= 3.01 and far <= 22, "вспышки способностей складываются: яркость " .. sum .. ", дальность " .. far)
end

print(failed == 0 and "посох: все проверки прошли" or "ошибок: " .. failed)
if failed > 0 then
	error("посох")
end
