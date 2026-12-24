-- ModuleScript "CooldownDial" -> StarterPlayerScripts.Client
-- Откат на круглой иконке способности: тёмный круг, который снимается по часовой стрелке от верха, как стрелка часов,
-- и небольшие цифры в середине. Готово — затемнения нет. Общий для способностей (SkillsUI) и Рога (HornUI).
--
-- Круг собран из двух половин: в каждой полный тёмный круг, обрезанный по своей половине, с градиентом прозрачности,
-- у которого резкая граница через центр. Граница поворачивается вместе со «стрелкой».

local CooldownDial = {}

local DARK = Color3.new(0, 0, 0)
local EDGE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.501, 1),
	NumberSequenceKeypoint.new(1, 1),
})

local function make(className, props, parent)
	local inst = Instance.new(className)
	inst:SetAttribute("ThemeRole", "deco") -- общая тема затемнение не оформляет
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

-- Поворот границы на половинах, когда от отката осталась доля share (1 — только начался, 0 — готово).
-- Возвращает угол правой и левой половины; правая снимается первой (от 12 до 6 часов), потом левая.
function CooldownDial.angles(share)
	local turn = 360 * (1 - math.clamp(share, 0, 1))
	return 180 + math.min(turn, 180), math.max(turn, 180) - 180
end

-- Секунды на иконке: «1:25», «42», под конец с десятыми
function CooldownDial.text(left)
	if left <= 0 then
		return ""
	elseif left >= 60 then
		local s = math.ceil(left)
		return string.format("%d:%02d", s // 60, s % 60)
	elseif left >= 10 then
		return tostring(math.ceil(left))
	end
	return string.format("%.1f", left)
end

function CooldownDial.new(button, textSize)
	local root = make("Frame", {
		Name = "Cooldown",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
	}, button)
	local halves = {}
	for i = 0, 1 do -- 0 — левая, 1 — правая
		local clip = make("Frame", {
			Name = i == 1 and "Right" or "Left",
			Size = UDim2.fromScale(0.5, 1),
			Position = UDim2.fromScale(i * 0.5, 0),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 3,
		}, root)
		local disc = make("Frame", {
			Name = "Disc",
			Size = UDim2.fromScale(2, 1),
			Position = UDim2.fromScale(-i, 0),
			BackgroundColor3 = DARK,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, clip)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
		halves[i] = { disc = disc, gradient = make("UIGradient", { Transparency = EDGE }, disc) }
	end
	local label = make("TextLabel", {
		Name = "Seconds",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.GothamBlack,
		TextSize = textSize or 16,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.2,
		Text = "",
		ZIndex = 4,
	}, root)

	local dial = {}
	-- share — сколько отката осталось, text — цифры, tint — цвет затемнения (не хватает маны — синий)
	function dial.set(share, text, tint)
		root.Visible = share > 0
		if share <= 0 then
			return
		end
		local right, left = CooldownDial.angles(share)
		halves[1].gradient.Rotation, halves[0].gradient.Rotation = right, left
		for _, h in pairs(halves) do
			h.disc.BackgroundColor3 = tint or DARK
		end
		label.Text = text
	end
	-- readyAt — когда готово, now — сейчас. Полный откат — сколько оставалось, когда увидели новое readyAt:
	-- карточки и предметы его сокращают, и число из Config не подошло бы. total — если полный откат известен.
	local seen, full = nil, 1
	function dial.wait(readyAt, now, total)
		if readyAt ~= seen then
			seen, full = readyAt, math.max(total or readyAt - now, 0.01)
		end
		local left = readyAt - now
		dial.set(left / full, CooldownDial.text(left))
	end
	return dial
end

return CooldownDial
