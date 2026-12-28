-- Заглушка Roblox API для консольного Luau: настоящая математика Vector3/CFrame,
-- запись всех созданных деталей и заливок рельефа. Нужна, чтобы без Studio собрать карту
-- и нарисовать её в картинку (см. tests/preview/render.py).

local V = {}
V.__index = function(t, k)
	if k == "Magnitude" then
		return math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z)
	elseif k == "Unit" then
		local m = math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z)
		return V.new(t.X / m, t.Y / m, t.Z / m)
	end
	return V[k]
end
function V.new(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
end
local function isV(a)
	return getmetatable(a) == V
end
V.__add = function(a, b) assert(isV(a) and isV(b), "Vector3 + ?") return V.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) assert(isV(a) and isV(b), "Vector3 - ?") return V.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__unm = function(a) return V.new(-a.X, -a.Y, -a.Z) end
V.__mul = function(a, b)
	if type(a) == "number" then return V.new(a * b.X, a * b.Y, a * b.Z) end
	if type(b) == "number" then return V.new(a.X * b, a.Y * b, a.Z * b) end
	assert(isV(a) and isV(b), "Vector3 * ?")
	return V.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V.__div = function(a, b)
	assert(type(b) == "number", "Vector3 / ?")
	return V.new(a.X / b, a.Y / b, a.Z / b)
end
function V:Dot(o) return self.X * o.X + self.Y * o.Y + self.Z * o.Z end
function V:Cross(o)
	return V.new(self.Y * o.Z - self.Z * o.Y, self.Z * o.X - self.X * o.Z, self.X * o.Y - self.Y * o.X)
end
function V:Min(o) return V.new(math.min(self.X, o.X), math.min(self.Y, o.Y), math.min(self.Z, o.Z)) end
function V:Max(o) return V.new(math.max(self.X, o.X), math.max(self.Y, o.Y), math.max(self.Z, o.Z)) end
function V:Lerp(o, t) return self + (o - self) * t end
Vector3 = { new = V.new, zero = V.new(0, 0, 0), one = V.new(1, 1, 1), xAxis = V.new(1, 0, 0), yAxis = V.new(0, 1, 0), zAxis = V.new(0, 0, 1) }

-- CFrame: p (Vector3) и матрица поворота r (по строкам, 9 чисел)
local C = {}
local function mk(p, r)
	return setmetatable({ p = p, r = r }, C)
end
local ID = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function isC(a)
	return getmetatable(a) == C
end
local function mmul(a, b)
	local o = {}
	for i = 0, 2 do
		for j = 0, 2 do
			o[i * 3 + j + 1] = a[i * 3 + 1] * b[j + 1] + a[i * 3 + 2] * b[3 + j + 1] + a[i * 3 + 3] * b[6 + j + 1]
		end
	end
	return o
end
local function mvec(r, v)
	return V.new(r[1] * v.X + r[2] * v.Y + r[3] * v.Z, r[4] * v.X + r[5] * v.Y + r[6] * v.Z, r[7] * v.X + r[8] * v.Y + r[9] * v.Z)
end
C.__index = function(t, k)
	if k == "Position" then return t.p
	elseif k == "X" then return t.p.X
	elseif k == "Y" then return t.p.Y
	elseif k == "Z" then return t.p.Z
	elseif k == "LookVector" then return V.new(-t.r[3], -t.r[6], -t.r[9])
	elseif k == "RightVector" or k == "XVector" then return V.new(t.r[1], t.r[4], t.r[7])
	elseif k == "UpVector" or k == "YVector" then return V.new(t.r[2], t.r[5], t.r[8])
	elseif k == "ZVector" then return V.new(t.r[3], t.r[6], t.r[9])
	elseif k == "Rotation" then return mk(V.new(0, 0, 0), t.r)
	end
	return C[k]
end
C.__mul = function(a, b)
	assert(isC(a), "? * CFrame")
	if isV(b) then return mvec(a.r, b) + a.p end
	assert(isC(b), "CFrame * ?")
	return mk(mvec(a.r, b.p) + a.p, mmul(a.r, b.r))
end
C.__add = function(a, b) assert(isC(a) and isV(b)) return mk(a.p + b, a.r) end
C.__sub = function(a, b) assert(isC(a) and isV(b)) return mk(a.p - b, a.r) end
function C:Inverse()
	local r = self.r
	local t = { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] }
	return mk(-mvec(t, self.p), t)
end
function C:ToWorldSpace(o) return self * o end
function C:ToObjectSpace(o) return self:Inverse() * o end
function C:PointToObjectSpace(v) return self:Inverse() * v end
function C:PointToWorldSpace(v) return self * v end
function C:VectorToWorldSpace(v) return mvec(self.r, v) end
function C:VectorToObjectSpace(v) return mvec(self:Inverse().r, v) end
-- как в Roblox: место по прямой, поворот по кратчайшей дуге
function C:Lerp(o, t)
	local d = mmul({ self.r[1], self.r[4], self.r[7], self.r[2], self.r[5], self.r[8], self.r[3], self.r[6], self.r[9] }, o.r)
	local angle = math.acos(math.max(-1, math.min(1, (d[1] + d[5] + d[9] - 1) / 2)))
	local axis = V.new(d[8] - d[6], d[3] - d[7], d[4] - d[2])
	if angle < 1e-4 then
		return mk(self.p:Lerp(o.p, t), self.r)
	elseif axis.Magnitude < 1e-4 then -- ровно полоборота: ось берём из диагонали
		axis = V.new(math.sqrt(math.max(0, (d[1] + 1) / 2)), math.sqrt(math.max(0, (d[5] + 1) / 2)) * (d[2] < 0 and -1 or 1), math.sqrt(math.max(0, (d[9] + 1) / 2)) * (d[3] < 0 and -1 or 1))
	end
	return mk(self.p:Lerp(o.p, t), mmul(self.r, CFrame.fromAxisAngle(axis.Unit, angle * t).r))
end
-- typeof как в Roblox для своих векторов и CFrame, остальное как type
do
	local rawTypeof = typeof or type
	typeof = function(v)
		local mt = type(v) == "table" and getmetatable(v)
		if mt == V then
			return "Vector3"
		elseif mt == C then
			return "CFrame"
		elseif mt and rawget(v, "__props") ~= nil then
			return "Instance" -- экземпляры shim, как в Roblox
		end
		return rawTypeof(v)
	end
end
CFrame = {}
CFrame.identity = mk(V.new(0, 0, 0), ID)
function CFrame.new(a, b, c, r00, r01, r02, r10, r11, r12, r20, r21, r22)
	if r10 ~= nil and r11 == nil then -- место и кватернион x, y, z, w
		local x, y, z, w = r00, r01, r02, r10
		return CFrame.new(a, b, c, 1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
			2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y))
	end
	if a == nil then return mk(V.new(0, 0, 0), ID) end
	if r22 ~= nil then return mk(V.new(a, b, c), { r00, r01, r02, r10, r11, r12, r20, r21, r22 }) end
	if isV(a) then
		if isV(b) then return CFrame.lookAt(a, b) end
		return mk(a, ID)
	end
	assert(type(a) == "number" and type(b) == "number" and type(c) == "number", "CFrame.new bad args")
	return mk(V.new(a, b, c), ID)
end
function CFrame.lookAt(at, target, up)
	assert(isV(at) and isV(target), "lookAt bad args")
	up = up or V.new(0, 1, 0)
	local f = (target - at).Unit
	local rgt = f:Cross(up)
	if rgt.Magnitude < 1e-6 then
		rgt = V.new(1, 0, 0)
	else
		rgt = rgt.Unit
	end
	local u = rgt:Cross(f)
	return mk(at, { rgt.X, u.X, -f.X, rgt.Y, u.Y, -f.Y, rgt.Z, u.Z, -f.Z })
end
function CFrame.Angles(rx, ry, rz)
	assert(type(rx) == "number" and type(ry) == "number" and type(rz) == "number", "Angles bad args")
	local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
	local X = { 1, 0, 0, 0, cx, -sx, 0, sx, cx }
	local Y = { cy, 0, sy, 0, 1, 0, -sy, 0, cy }
	local Z = { cz, -sz, 0, sz, cz, 0, 0, 0, 1 }
	return mk(V.new(0, 0, 0), mmul(mmul(X, Y), Z))
end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
function C:GetComponents()
	return self.p.X, self.p.Y, self.p.Z, table.unpack(self.r)
end
function CFrame.fromMatrix(pos, vx, vy, vz)
	assert(isV(pos) and isV(vx) and isV(vy), "fromMatrix bad args")
	vz = vz or vx:Cross(vy).Unit
	return mk(pos, { vx.X, vy.X, vz.X, vx.Y, vy.Y, vz.Y, vx.Z, vy.Z, vz.Z })
end

function CFrame.fromAxisAngle(axis, angle)
	local u, c, k = axis.Unit, math.cos(angle), math.sin(angle)
	local t = 1 - c
	return mk(Vector3.zero, {
		c + u.X * u.X * t, u.X * u.Y * t - u.Z * k, u.X * u.Z * t + u.Y * k,
		u.Y * u.X * t + u.Z * k, c + u.Y * u.Y * t, u.Y * u.Z * t - u.X * k,
		u.Z * u.X * t - u.Y * k, u.Z * u.Y * t + u.X * k, c + u.Z * u.Z * t,
	})
end

local Col = {}
Col.__index = Col
local function col(r, g, b)
	return setmetatable({ R = r, G = g, B = b }, Col)
end
function Col:Lerp(o, t)
	assert(getmetatable(o) == Col and type(t) == "number", "Color3:Lerp bad args")
	return col(self.R + (o.R - self.R) * t, self.G + (o.G - self.G) * t, self.B + (o.B - self.B) * t)
end
Color3 = {
	fromRGB = function(r, g, b) assert(r and g and b, "fromRGB") return col(r / 255, g / 255, b / 255) end,
	new = function(r, g, b) return col(r or 0, g or 0, b or 0) end,
	fromHSV = function(h, s, v)
		local i = math.floor(h * 6)
		local f = h * 6 - i
		local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
		i = i % 6
		if i == 0 then return col(v, t, p) elseif i == 1 then return col(q, v, p) elseif i == 2 then return col(p, v, t)
		elseif i == 3 then return col(p, q, v) elseif i == 4 then return col(t, p, v) end
		return col(v, p, q)
	end,
}

local function stub()
	return setmetatable({}, { __index = function() return function() return {} end end })
end
-- UDim / UDim2 / Vector2 настоящие: тест раскладки интерфейса считает по ним, где окно на экране
local UDimMT = { __typename = "UDim" }
UDimMT.__index = UDimMT
UDim = { new = function(s, o) return setmetatable({ Scale = s or 0, Offset = o or 0 }, UDimMT) end }
local UDim2MT = { __typename = "UDim2" }
UDim2MT.__index = UDim2MT
UDim2MT.__eq = function(a, b)
	return a.X.Scale == b.X.Scale and a.X.Offset == b.X.Offset and a.Y.Scale == b.Y.Scale and a.Y.Offset == b.Y.Offset
end
local function udim2(xs, xo, ys, yo)
	return setmetatable({ X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }, UDim2MT)
end
UDim2MT.__add = function(a, b)
	return udim2(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset)
end
UDim2 = {
	new = function(xs, xo, ys, yo) return udim2(xs or 0, xo or 0, ys or 0, yo or 0) end,
	fromOffset = function(x, y) return udim2(0, x or 0, 0, y or 0) end,
	fromScale = function(x, y) return udim2(x or 0, 0, y or 0, 0) end,
}
TweenInfo = { new = function() return {} end }
NumberSequence = { new = function() return {} end }
NumberSequenceKeypoint = { new = function() return {} end }
ColorSequence = { new = function() return {} end }
ColorSequenceKeypoint = { new = function() return {} end }
NumberRange = { new = function(a, b) return { Min = a, Max = b or a } end }
local V2MT = { __typename = "Vector2" }
V2MT.__index = V2MT
V2MT.__eq = function(a, b) return a.X == b.X and a.Y == b.Y end
V2MT.__add = function(a, b) return Vector2.new(a.X + b.X, a.Y + b.Y) end
V2MT.__sub = function(a, b) return Vector2.new(a.X - b.X, a.Y - b.Y) end
V2MT.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return Vector2.new(a.X * b, a.Y * b)
end
V2MT.__index = function(t, k)
	if k == "Magnitude" then return math.sqrt(t.X * t.X + t.Y * t.Y) end
	if k == "Lerp" then return function(a, b, u) return a + (b - a) * u end end
	return nil
end
Vector2 = { new = function(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, V2MT) end }
Vector2.zero = Vector2.new(0, 0)
RaycastParams = { new = function() return {} end }
OverlapParams = { new = function() return {} end }

-- Enum.Material.X и т.п.: любой путь даёт объект с именем. Список материалов сверяется с настоящим.
local MATERIALS = {}
for _, n in ipairs({ "Plastic", "SmoothPlastic", "Neon", "Wood", "WoodPlanks", "Marble", "Basalt", "Slate", "CrackedLava", "Concrete",
	"Limestone", "Granite", "Pavement", "Brick", "Pebble", "Cobblestone", "Rock", "Sandstone", "CorrodedMetal", "DiamondPlate", "Foil",
	"Metal", "Grass", "LeafyGrass", "Sand", "Fabric", "Snow", "Mud", "Ground", "Asphalt", "Salt", "Ice", "Glacier", "Glass", "ForceField",
	"Air", "Water", "Cardboard", "Carpet", "CeramicTiles", "ClayRoofTiles", "RoofShingles", "Leather", "Plaster", "Rubber" }) do
	MATERIALS[n] = true
end
-- два обращения к Enum.KeyCode.L дают разные таблицы, но сравниваются как равные (как в Roblox)
local function enumEq(a, b)
	return rawget(a, "__path") == rawget(b, "__path")
end
-- одно и то же значение — одна таблица (как в Roblox): годится ключом таблицы
local ENUM_CACHE = {}
local function enumNode(path)
	local key = table.concat(path, ".")
	if ENUM_CACHE[key] then
		return ENUM_CACHE[key]
	end
	local node
	node = setmetatable({ Name = path[#path], __path = key }, {
		__eq = enumEq,
		__index = function(_, k)
			if path[1] == "Material" and #path == 1 and not MATERIALS[k] then
				error("нет такого материала: Enum.Material." .. tostring(k))
			end
			local p = table.clone(path)
			table.insert(p, k)
			return enumNode(p)
		end,
		__tostring = function() return "Enum." .. table.concat(path, ".") end,
	})
	ENUM_CACHE[key] = node
	return node
end
Enum = setmetatable({}, { __index = function(_, k) return enumNode({ k }) end })

-- Instance
__ALL = {}
__TERRAIN = {}
__SIGNALS = { AncestryChanged = true, Died = true, HealthChanged = true, MouseButton1Click = true, MouseEnter = true, MouseLeave = true, PlayerRemoving = true, DescendantRemoving = true, RenderStepped = true, Heartbeat = true, OnClientEvent = true, OnServerEvent = true, Triggered = true, Activated = true, Event = true, InputBegan = true, WindowFocused = true, WindowFocusReleased = true, PromptTriggered = true, JumpRequest = true, LastInputTypeChanged = true, InputEnded = true, InputChanged = true, TouchStarted = true, TouchEnded = true, TouchMoved = true, Loaded = true, Destroying = true }
local PART_CLASSES = { Part = true, WedgePart = true, TrussPart = true, CornerWedgePart = true, SpawnLocation = true, Seat = true }
local Inst = {}
Inst.__index = function(t, k)
	local v = Inst[k]
	if v ~= nil then return v end
	local props = rawget(t, "__props")
	local pv = props[k]
	if pv ~= nil then return pv end
	if k == "Position" and props.CFrame then return props.CFrame.Position end
	local children = rawget(t, "__children")
	for _, c in ipairs(children) do
		if c.Name == k then return c end
	end
	-- события (ChildAdded, RenderStepped, OnClientEvent...): простая заглушка, которую тест может «выстрелить» через __fire
	if type(k) == "string" and (__SIGNALS[k] or string.match(k, "Added$") or string.match(k, "Removed$")) then
		local sig = { handlers = {} }
		function sig:Connect(f)
			table.insert(self.handlers, f)
			local list = self.handlers
			return { Disconnect = function()
				local i = table.find(list, f)
				if i then table.remove(list, i) end
			end }
		end
		function sig:Once(f)
			local link
			link = self:Connect(function(...)
				link.Disconnect()
				f(...)
			end)
			return link
		end
		function sig:__fire(...)
			for _, f in ipairs(table.clone(self.handlers)) do f(...) end
		end
		props[k] = sig
		return sig
	end
	-- как в Roblox: у игрока нет своих полей, чтение p.bot бросает ошибку (так в живом тесте оборвался матч)
	if rawget(t, "ClassName") == "Player" and type(k) == "string" and string.match(k, "^%l") then
		error(tostring(k) .. " is not a valid member of Player", 2)
	end
	return nil
end
local REFS = { Parent = true, Adornee = true, PrimaryPart = true, Part0 = true, Part1 = true, Attachment0 = true, Attachment1 = true }
local FLAGS = { Visible = true, Enabled = true, Anchored = true, CanCollide = true, CanQuery = true, CanTouch = true, CastShadow = true, AlwaysOnTop = true }
Inst.__newindex = function(t, k, v)
	local props = rawget(t, "__props")
	-- как в Roblox: false вместо пустой ссылки бросает ошибку (так в живой игре пропали карточка квеста и дорожка)
	if REFS[k] and v ~= nil and type(v) ~= "table" then
		error("Unable to assign property " .. k .. ". Object expected, got " .. type(v), 2)
	elseif FLAGS[k] and v ~= nil and type(v) ~= "boolean" then
		error("Unable to assign property " .. k .. ". bool expected, got " .. type(v), 2)
	end
	if k == "Parent" then
		local old = props.Parent
		if old then
			local ch = rawget(old, "__children")
			local i = table.find(ch, t)
			if i then table.remove(ch, i) end
		end
		-- как в Roblox: главной детали, которой больше нет внутри модели, у модели нет
		local up = old
		while up do
			local p = rawget(up, "__props")
			if p.PrimaryPart == t then
				local inside = v
				while inside and inside ~= up do inside = rawget(inside, "__props").Parent end
				if not inside then p.PrimaryPart = nil end
			end
			up = p.Parent
		end
		props.Parent = v
		if v then table.insert(rawget(v, "__children"), t) end
		return
	end
	if k == "CFrame" then assert(isC(v), "CFrame expected for " .. tostring(props.Name)) end
	if k == "Size" and PART_CLASSES[rawget(t, "ClassName")] then assert(isV(v), "Vector3 Size expected") end
	if k == "Color" and PART_CLASSES[rawget(t, "ClassName")] then assert(getmetatable(v) == Col, "Color3 expected") end
	if k == "Position" and PART_CLASSES[rawget(t, "ClassName")] then
		assert(isV(v))
		props.CFrame = mk(v, props.CFrame and props.CFrame.r or ID)
		return
	end
	local old = props[k]
	props[k] = v
	-- GetPropertyChangedSignal: сообщаем подписчикам, если значение поменялось
	local sigs = rawget(t, "__propSignals")
	if sigs and sigs[k] and old ~= v then
		sigs[k]:__fire()
	end
	if k == "Health" and old ~= v and props.HealthChanged then
		props.HealthChanged:__fire(v)
	end
end
function Inst:Destroy()
	self.Parent = nil
	rawset(self, "__dead", true)
	for _, c in ipairs(table.clone(rawget(self, "__children"))) do c:Destroy() end
end
local function newSignal()
	local sig = { handlers = {} }
	function sig:Connect(f)
		table.insert(self.handlers, f)
		local list = self.handlers
		return { Disconnect = function()
			local i = table.find(list, f)
			if i then table.remove(list, i) end
		end }
	end
	function sig:Once(f)
		local link
		link = self:Connect(function(...)
			link.Disconnect()
			f(...)
		end)
		return link
	end
	function sig:__fire(...)
		for _, f in ipairs(table.clone(self.handlers)) do f(...) end
	end
	return sig
end
function Inst:GetAttributeChangedSignal(k)
	local sigs = rawget(self, "__attrSignals")
	if not sigs then
		sigs = {}
		rawset(self, "__attrSignals", sigs)
	end
	sigs[k] = sigs[k] or newSignal()
	return sigs[k]
end
function Inst:GetPropertyChangedSignal(k)
	local sigs = rawget(self, "__propSignals")
	if not sigs then
		sigs = {}
		rawset(self, "__propSignals", sigs)
	end
	sigs[k] = sigs[k] or newSignal()
	return sigs[k]
end
function Inst:SetAttribute(k, v)
	local attrs = rawget(self, "__attrs")
	local old = attrs[k]
	attrs[k] = v
	local sigs = rawget(self, "__attrSignals")
	if old ~= v and sigs and sigs[k] then
		sigs[k]:__fire()
	end
end
function Inst:GetAttribute(k) return rawget(self, "__attrs")[k] end
function Inst:IsClient() return false end -- RunService: превью играет за сервер
function Inst:Raycast() return nil end
function Inst:SetNetworkOwner() end
function Inst:GetNetworkPing() return 0 end
function Inst:SetTextureOffset() end
function Inst:SetStateEnabled() end
function Inst:FindFirstChild(n, recursive)
	for _, c in ipairs(rawget(self, "__children")) do
		if c.Name == n then return c end
	end
	if recursive then
		for _, d in ipairs(self:GetDescendants()) do
			if d.Name == n then return d end
		end
	end
	return nil
end
function Inst:WaitForChild(n) return self:FindFirstChild(n) end -- второй аргумент — срок, не поиск вглубь
function Inst:GetChildren() return table.clone(rawget(self, "__children")) end
function Inst:GetGuiInset() return Vector2.zero, Vector2.zero end -- GuiService: превью рисует без полосы Roblox
function Inst:ClearAllChildren()
	for _, c in ipairs(table.clone(rawget(self, "__children"))) do
		c:Destroy()
	end
end
function Inst:GetDescendants()
	local out = {}
	local function walk(n)
		for _, c in ipairs(rawget(n, "__children")) do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end
function Inst:IsA(c)
	local cn = rawget(self, "ClassName")
	return cn == c or (c == "BasePart" and PART_CLASSES[cn] == true)
		or (c == "Light" and (cn == "PointLight" or cn == "SpotLight" or cn == "SurfaceLight"))
		or (c == "GuiObject" and rawget(self, "__guiObject") == true)
		or (c == "LayerCollector" and (cn == "ScreenGui" or cn == "BillboardGui" or cn == "SurfaceGui"))
end
function Inst:FindFirstAncestorWhichIsA(c)
	local p = self.Parent
	while p do
		if p:IsA(c) then return p end
		p = p.Parent
	end
	return nil
end
function Inst:FindFirstAncestor(name)
	local p = self.Parent
	while p do
		if p.Name == name then return p end
		p = p.Parent
	end
	return nil
end
function Inst:FindFirstAncestorOfClass(c)
	local p = self.Parent
	while p do
		if rawget(p, "ClassName") == c then return p end
		p = p.Parent
	end
	return nil
end
function Inst:FindFirstChildOfClass(c)
	for _, ch in ipairs(rawget(self, "__children")) do
		if rawget(ch, "ClassName") == c then return ch end
	end
	return nil
end
function Inst:FindFirstChildWhichIsA(c, recursive)
	for _, ch in ipairs(recursive and self:GetDescendants() or rawget(self, "__children")) do
		if ch:IsA(c) then return ch end
	end
	return nil
end
function Inst:IsDescendantOf(a)
	local n = rawget(self, "__props").Parent
	while n do
		if n == a then return true end
		n = rawget(n, "__props").Parent
	end
	return false
end
function Inst:Create(target, _, goals) -- TweenService: в рендере твин сразу приходит в конец
	return { Cancel = function() end, Play = function()
		for key, value in pairs(goals or {}) do target[key] = value end
	end }
end
warn = function(...) print("-- warn:", ...) end
__FIRED = {} -- всё, что сервер отправил клиентам: { remote = имя, player = игрок или nil, data = первый аргумент, args = все }
function Inst:Emit() end -- частицы в превью не рисуем
function Inst:FireClient(player, data, ...) table.insert(__FIRED, { remote = self.Name, player = player, data = data, args = table.pack(data, ...) }) end
function Inst:FireAllClients(data, ...) table.insert(__FIRED, { remote = self.Name, data = data, args = table.pack(data, ...) }) end
function Inst:GetPlayers() return table.clone(rawget(self, "__players") or {}) end
function Inst:GetPlayerFromCharacter(ch)
	for _, p in ipairs(rawget(self, "__players") or {}) do
		if ch ~= nil and p.Character == ch then
			return p
		end
	end
	return nil
end
function Inst:GetServerTimeNow() return os.clock() end
function Inst:MoveTo(p) rawset(self, "__moveTo", p) end
function Inst:TakeDamage(n)
	local before = self.Health or 0
	self.Health = math.max(0, before - n)
	-- как в Roblox: на нуле здоровья срабатывает Died (кэмп узнаёт, что он зачищен)
	if before > 0 and self.Health <= 0 and self.ClassName == "Humanoid" then
		self.Died:__fire()
	end
end
function Inst:AddItem() end
function Inst:Play() end
-- Опора модели (Model:GetPivot/PivotTo), масштаб (ScaleTo) и копия (Clone): нужны HD-моделям
local function partsOf(n)
	local out = {}
	for _, d in ipairs(n:GetDescendants()) do
		if PART_CLASSES[rawget(d, "ClassName")] then table.insert(out, d) end
	end
	return out
end
function Inst:GetPivot()
	local props = rawget(self, "__props")
	if PART_CLASSES[rawget(self, "ClassName")] then return props.CFrame end
	-- как в Roblox: у модели с PrimaryPart опора — эта деталь (у героя — HumanoidRootPart)
	if props.PrimaryPart then return props.PrimaryPart.CFrame end
	if props.WorldPivot then return props.WorldPivot end
	return CFrame.new()
end
function Inst:GetExtentsSize() -- габарит по осям мира
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ipairs(partsOf(self)) do
		local c, s = p.CFrame, p.Size / 2
		local x, y, z = c.XVector, c.YVector, c.ZVector
		local r = Vector3.new(math.abs(x.X) * s.X + math.abs(y.X) * s.Y + math.abs(z.X) * s.Z, math.abs(x.Y) * s.X + math.abs(y.Y) * s.Y + math.abs(z.Y) * s.Z,
			math.abs(x.Z) * s.X + math.abs(y.Z) * s.Y + math.abs(z.Z) * s.Z)
		lo = Vector3.new(math.min(lo.X, c.X - r.X), math.min(lo.Y, c.Y - r.Y), math.min(lo.Z, c.Z - r.Z))
		hi = Vector3.new(math.max(hi.X, c.X + r.X), math.max(hi.Y, c.Y + r.Y), math.max(hi.Z, c.Z + r.Z))
	end
	return hi.X < lo.X and Vector3.new(0, 0, 0) or hi - lo
end
function Inst:PivotTo(cf)
	if PART_CLASSES[rawget(self, "ClassName")] then self.CFrame = cf return end
	if rawget(self, "ClassName") ~= "Model" then return end
	-- место деталей относительно опоры запоминается: иначе за сотни кадров подряд копится ошибка округления
	local props = rawget(self, "__props")
	local memo, back = props.__pivotMemo or {}, nil
	for _, p in ipairs(partsOf(self)) do
		local m = memo[p]
		if not (m and props.__pivotLast == props.WorldPivot and rawequal(m.now, p.CFrame)) then
			back = back or self:GetPivot():Inverse()
			m = { off = back * p.CFrame }
			memo[p] = m
		end
		m.now = cf * m.off
	end
	for p, m in pairs(memo) do p.CFrame = m.now end
	props.__pivotMemo, props.__pivotLast, props.WorldPivot = memo, cf, cf
end
function Inst:GetScale() return rawget(self, "__props").__scale or 1 end
function Inst:ScaleTo(s)
	local props = rawget(self, "__props")
	local k = s / (props.__scale or 1)
	local pv = self:GetPivot().Position
	for _, p in ipairs(partsOf(self)) do
		local cf = p.CFrame
		p.CFrame = cf - cf.Position + (pv + (cf.Position - pv) * k)
		p.Size = p.Size * k
	end
	props.__scale = s
end
function Inst:GetAttributes()
	return table.clone(rawget(self, "__attrs"))
end
function Inst:Clone()
	local map = {}
	local function copy(n)
		local t = setmetatable({ ClassName = rawget(n, "ClassName"), __props = table.clone(rawget(n, "__props")),
			__children = {}, __attrs = table.clone(rawget(n, "__attrs")) }, Inst)
		rawget(t, "__props").Parent = nil
		map[n] = t
		table.insert(__ALL, t)
		for _, c in ipairs(rawget(n, "__children")) do
			local cc = copy(c)
			cc.Parent = t
		end
		return t
	end
	local root = copy(self)
	for old, new in pairs(map) do -- ссылки внутри копии (PrimaryPart, Part0/Part1) ведут на копии
		local props = rawget(new, "__props")
		for key, v in pairs(props) do
			if map[v] and key ~= "Parent" then props[key] = map[v] end
		end
		local _ = old
	end
	return root
end
GUI_CLASSES = { Frame = true, TextButton = true, TextLabel = true, TextBox = true, ScrollingFrame = true, ImageButton = true, ImageLabel = true }
Instance = {}
function Instance.new(className, parent)
	local t = setmetatable({ ClassName = className, __props = { Name = className }, __children = {}, __attrs = {} }, Inst)
	if PART_CLASSES[className] then
		t.Size = V.new(4, 1, 2)
		t.CFrame = CFrame.new()
		t.Color = col(0.64, 0.64, 0.64)
		t.Transparency = 0
		t.CastShadow = true
		t.CanCollide = true
		t.Shape = Enum.PartType.Block
		t.Material = Enum.Material.Plastic
	end
	if className == "ViewportFrame" then
		t.AbsoluteSize = Vector2.new(320, 200)
	end
	if className == "Humanoid" then
		t.HipHeight = 0 -- как в Roblox: всегда число
	end
	if className == "ScreenGui" then
		t.Enabled = true -- как в Roblox: экран по умолчанию включён
	end
	if GUI_CLASSES[className] then
		-- как в Roblox: у окон и кнопок есть размер, место и точка привязки по умолчанию
		rawset(t, "__guiObject", true)
		local props = rawget(t, "__props")
		props.Size = UDim2.new(0, 100, 0, 100)
		props.Position = UDim2.new()
		props.AnchorPoint = Vector2.zero
		props.Visible = true
		props.AbsoluteSize = Vector2.zero -- превью не считает раскладку: размер на экране 0
		if className == "ScrollingFrame" then
			props.CanvasSize = UDim2.new()
		end
	end
	table.insert(__ALL, t)
	if parent then t.Parent = parent end
	return t
end

workspace = Instance.new("Workspace")
-- лучей нет: Raycast ничего не находит, здания остаются на своей высоте
RaycastParams = { new = function() return {} end }
function workspace:Raycast()
	return nil
end
local terrain = Instance.new("Terrain")
terrain.Parent = workspace
rawset(terrain, "FillBlock", function(_, cf, size, material)
	assert(isC(cf) and isV(size) and material, "FillBlock bad args")
	table.insert(__TERRAIN, { "B", cf, size, material.Name })
end)
rawset(terrain, "FillBall", function(_, center, radius, material)
	assert(isV(center) and type(radius) == "number" and material, "FillBall bad args")
	table.insert(__TERRAIN, { "S", CFrame.new(center), V.new(radius * 2, radius * 2, radius * 2), material.Name })
end)
rawset(terrain, "FillCylinder", function(_, cf, height, radius, material)
	assert(isC(cf) and type(height) == "number" and type(radius) == "number" and material, "FillCylinder bad args")
	table.insert(__TERRAIN, { "B", cf, V.new(radius * 2, height, radius * 2), material.Name })
end)
-- воксели: каждый столбец клеток складывается в бруски одного материала
Region3 = { new = function(lo, hi) return { lo = lo, hi = hi } end }
rawset(terrain, "WriteVoxels", function(_, region, step, materials, occupancy)
	local lo, size = region.lo, region.hi - region.lo
	assert(step == 4 and lo.X % 4 == 0 and lo.Y % 4 == 0 and lo.Z % 4 == 0, "WriteVoxels: область не по сетке")
	assert(#materials * 4 == size.X and #materials[1] * 4 == size.Y and #materials[1][1] * 4 == size.Z, "WriteVoxels: размер")
	local ny = #materials[1]
	for i = 1, #materials do
		for k = 1, #materials[1][1] do
			local j = 1
			while j <= ny do
				local m = materials[i][j][k]
				local from = j
				while j < ny and materials[i][j + 1][k] == m do
					j += 1
				end
				if m.Name ~= "Air" then
					local h = (j - from) * 4 + 4 * occupancy[i][j][k]
					local y = lo.Y + (from - 1) * 4
					if from > 1 and occupancy[i][from][k] < 1 and materials[i][from - 1][k].Name == "Air" then -- свод: снизу неполная клетка
						h, y = (j - from) * 4 + 4 * occupancy[i][from][k], y + 4 * (1 - occupancy[i][from][k])
					end
					table.insert(__TERRAIN, { "B", CFrame.new(lo.X + (i - 0.5) * 4, y + h / 2, lo.Z + (k - 0.5) * 4), V.new(4, h, 4), m.Name })
				end
				j += 1
			end
		end
	end
end)
rawset(terrain, "Clear", function() __TERRAIN = {} end)
rawset(terrain, "SetMaterialColor", function(_, material, color)
	assert(material and getmetatable(color) == Col, "SetMaterialColor bad args")
end)

-- BulkMoveTo: то же, что выставить CFrame каждой детали
function workspace:BulkMoveTo(parts, cframes)
	assert(#parts == #cframes, "BulkMoveTo: разное число деталей и положений")
	for i, p in ipairs(parts) do
		p.CFrame = cframes[i]
	end
end
-- Vector2, UDim, UDim2 из этой заглушки тоже узнаются typeof (поверх общей обёртки выше)
do
	local baseTypeof = typeof
	typeof = function(v)
		local mt = type(v) == "table" and getmetatable(v)
		if mt and type(mt) == "table" and rawget(mt, "__typename") then
			return rawget(mt, "__typename")
		end
		return baseTypeof(v)
	end
end
-- RemoteEvent:FireServer с клиента: в тестах интерфейса просто запоминаем
function Inst:FireServer(...)
	table.insert(__FIRED, { remote = self.Name, client = true, data = { ... } })
end
-- BindableEvent:Fire передаёт значения подписчикам .Event
function Inst:Fire(...)
	self.Event:__fire(...)
end

-- Метки: CollectionService и part:AddTag — один список
local tags = {}
local function tagList(tag)
	tags[tag] = tags[tag] or {}
	return tags[tag]
end
function Inst:AddTag(a, b)
	local who, tag = b and a or self, b or a -- service:AddTag(part, tag) и part:AddTag(tag)
	if not table.find(tagList(tag), who) then
		table.insert(tagList(tag), who)
	end
end
function Inst:RemoveTag(a, b)
	local list = tagList(b or a)
	local i = table.find(list, b and a or self)
	if i then
		table.remove(list, i)
	end
end
function Inst:HasTag(a, b) return table.find(tagList(b or a), b and a or self) ~= nil end
function Inst:GetTagged(tag) return table.clone(tagList(tag)) end
function Inst:GetInstanceAddedSignal() return { Connect = function() return { Disconnect = function() end } end } end
function Inst:GetInstanceRemovedSignal() return { Connect = function() return { Disconnect = function() end } end } end

-- Группы столкновений: ошибка на незнакомое имя, как в Roblox
local groups = { Default = true }
function Inst:IsCollisionGroupRegistered(name) return groups[name] == true end
function Inst:RegisterCollisionGroup(name) groups[name] = true end
function Inst:CollisionGroupSetCollidable(a, b) assert(groups[a] and groups[b], "нет такой группы столкновений") end

local services = {}
game = {
	GetService = function(_, name)
		if name == "Workspace" then return workspace end
		if not services[name] then
			services[name] = Instance.new(name)
		end
		return services[name]
	end,
}

local RNG = {}
RNG.__index = RNG
function RNG:NextNumber(a, b)
	self.s = (self.s * 1103515245 + 12345) % 2147483648
	local u = self.s / 2147483648
	if a then return a + u * (b - a) end
	return u
end
function RNG:NextInteger(a, b)
	return math.min(b, a + math.floor(self:NextNumber() * (b - a + 1)))
end
Random = { new = function(seed) return setmetatable({ s = (seed or 1) * 7919 + 17 }, RNG) end }

task = { wait = function() end, spawn = function(f, ...) f(...) end, defer = function(f, ...) f(...) end, delay = function() end }

-- Выгрузка сцены: по строке на деталь и на заливку рельефа
-- Сводка нагрузки: сколько деталей в каждой группе мира, сколько из них отбрасывают тень,
-- сколько твёрдых, сколько источников света и огней. Печатается строками, которые render.py показывает как есть.
function __STATS()
	local function groupOf(t)
		local n, name = t, "прочее"
		while n do
			local parent = rawget(n, "__props").Parent
			if parent == workspace then
				return name == "прочее" and rawget(n, "__props").Name or name
			end
			if parent and rawget(parent, "__props").Name == "World" then
				name = rawget(n, "__props").Name
			end
			n = parent
		end
		return nil
	end
	local groups, order = {}, {}
	local total = { parts = 0, shadow = 0, solid = 0, lights = 0, fires = 0 }
	for _, t in ipairs(__ALL) do
		local g = groupOf(t)
		if g then
			local rec = groups[g]
			if not rec then
				rec = { parts = 0, shadow = 0, solid = 0, lights = 0, fires = 0 }
				groups[g] = rec
				table.insert(order, g)
			end
			local p = rawget(t, "__props")
			local function add(key)
				rec[key] += 1
				total[key] += 1
			end
			if PART_CLASSES[t.ClassName] then
				add("parts")
				if p.CastShadow ~= false and (p.Transparency or 0) < 1 then add("shadow") end
				if p.CanCollide then add("solid") end
			elseif t.ClassName == "PointLight" or t.ClassName == "SpotLight" or t.ClassName == "SurfaceLight" then
				add("lights")
			elseif t.ClassName == "Fire" or t.ClassName == "Smoke" or t.ClassName == "ParticleEmitter" then
				add("fires")
			end
		end
	end
	table.sort(order)
	print("-- нагрузка: группа | деталей | с тенью | твёрдых | света | огней")
	for _, g in ipairs(order) do
		local r = groups[g]
		print(string.format("-- %-12s | %6d | %6d | %6d | %4d | %4d", g, r.parts, r.shadow, r.solid, r.lights, r.fires))
	end
	print(string.format("-- %-12s | %6d | %6d | %6d | %4d | %4d", "ВСЕГО", total.parts, total.shadow, total.solid, total.lights, total.fires))
end

function __DUMP()
	__STATS()
	local function alive(t)
		local n = t
		while n do
			if n == workspace then return true end
			n = rawget(n, "__props").Parent
		end
		return false
	end
	local out = {}
	for _, t in ipairs(__ALL) do
		if PART_CLASSES[t.ClassName] and alive(t) then
			local p = rawget(t, "__props")
			local c, s, r = p.CFrame, p.Size, p.CFrame.r
			table.insert(out, string.format("P|%s|%s|%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f|%.3f,%.3f,%.3f|%.2f|%s",
				t.ClassName, p.Shape.Name, s.X, s.Y, s.Z, c.p.X, c.p.Y, c.p.Z, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9],
				p.Color.R, p.Color.G, p.Color.B, p.Transparency or 0, p.Material.Name))
		end
	end
	for _, f in ipairs(__TERRAIN) do
		local c, s, r = f[2], f[3], f[2].r
		table.insert(out, string.format("T|%s|%s|%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f|0,0,0|0|%s",
			f[1], f[1], s.X, s.Y, s.Z, c.p.X, c.p.Y, c.p.Z, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], f[4]))
	end
	print(table.concat(out, "\n"))
end
