-- ModuleScript "NoteText" -> StarterPlayerScripts.Client
-- Фраза над героем: «Передышка: ворота закрыты до начала хода», «не хватает реликвий». Короткие надписи («+14», «куплено»)
-- вылетают и тают за 0,7 с (HeroCombat), а фразу длиннее двух слов надо успеть прочитать (отчёт dot 376): она стоит
-- над героем 2,5–5 с по длине, идёт вместе с ним и не ужимается в рамку короткой. Новая сменяет прежнюю,
-- а если прежнюю ещё не успели прочитать, та поднимается над новой (две башни пали почти вместе, отчёт dot 469).
-- Больше двух не бывает.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local UiFit = require(script.Parent:WaitForChild("UiFit"))

local NoteText = { WIDTH = 240, SIZE = 14 }

local FADE = 0.4
local FRESH = 2 -- фраза моложе стольких секунд ещё не прочитана
local current, above = nil, nil -- { holder, gui, text, at, h }: нижняя и поднятая над ней

local function words(text)
	local n = 0
	for _ in string.gmatch(text, "%S+") do
		n += 1
	end
	return n
end

-- Сколько секунд держать фразу; nil — надпись короткая
function NoteText.time(text)
	local n = words(text)
	return n > 2 and math.clamp(n * 0.4, 2.5, 5) or nil
end

-- root — тело своего героя, за ним фраза идёт. Возвращает false, если надпись короткая: её рисует тот, кто звал.
function NoteText.show(position, text, color, root)
	local time = NoteText.time(text)
	if not time then
		return false
	end
	local h = UiFit.textLines(text, NoteText.WIDTH, NoteText.SIZE) * 18 + 4
	local old = current
	local again = old ~= nil and old.text == text -- повтор обновляет срок нижней, верхняя остаётся
	if above and not again then
		above.holder:Destroy()
		above = nil
	end
	if old and (again or os.clock() - old.at >= FRESH) then
		old.holder:Destroy()
		old = nil
	end
	local holder = Instance.new("Attachment")
	holder.Name = "NoteText"
	if root and root.Parent and (position - root.Position).Magnitude < 12 then
		holder.Position = Vector3.new(0, position.Y - root.Position.Y + 2, 0)
		holder.Parent = root
	else
		holder.Position = position + Vector3.new(0, 2, 0) -- земля стоит в начале координат
		holder.Parent = workspace.Terrain
	end
	if again and above and above.holder.Parent then
		above.holder.Parent, above.holder.Position = holder.Parent, holder.Position
	elseif old and old.holder.Parent then
		old.holder.Parent, old.holder.Position = holder.Parent, holder.Position
		old.gui.SizeOffset = Vector2.new(0, (old.h + h) / 2 / old.h) -- в долях своей высоты: ровно над новой
		above = old
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(NoteText.WIDTH, h)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	gui.Parent = holder
	current = { holder = holder, gui = gui, text = text, at = os.clock(), h = h }
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = NoteText.SIZE
	label.TextWrapped = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Parent = gui
	-- стоит, потом гаснет
	TweenService:Create(label, TweenInfo.new(FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, time), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(holder, time + FADE + 0.1)
	return true
end

return NoteText
