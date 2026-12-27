-- ModuleScript "SealPrice" -> StarterPlayerScripts.Client
-- Цена в печатях: число и рисованная печать рядом, вместе по середине кнопки или плашки (просьба ilias, 27.12).
--   local price = SealPrice.new(button, { text = 17, icon = 24 })
--   price.set("250")            число и печать
--   price.set("250", "было 300") вторая строка мельче
--   price.set("Есть", nil, true) только надпись, без печати

local Theme = require(script.Parent:WaitForChild("Theme"))

local SealPrice = {}

local LETTER = 0.62 -- ширина жирного знака от высоты: по ней надпись и печать стоят вплотную

local function label(parent, name, size, font)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = font
	t.TextSize = size
	t.Text = ""
	t.Parent = parent
	return t
end

function SealPrice.new(parent, opts)
	local textSize, iconSize = opts.text or 16, opts.icon or 22
	local main = label(parent, "PriceText", textSize, Enum.Font.GothamBold)
	main.AnchorPoint = Vector2.new(0, 0.5)
	main.TextXAlignment = Enum.TextXAlignment.Right -- вплотную к печати, даже если буквы уже расчёта
	local icon = Theme.picture(parent, "SealIcon", "seal", iconSize, nil, { AnchorPoint = Vector2.new(0, 0.5) })
	local small = label(parent, "PriceNote", 11, Enum.Font.GothamMedium)
	small.AnchorPoint = Vector2.new(0.5, 0)
	small.Size = UDim2.new(1, -8, 0, 14)
	small.Position = UDim2.new(0.5, 0, 0.5, 6)

	local price = {}
	function price.set(text, note, plain)
		local w = math.ceil((utf8.len(text) or #text) * textSize * LETTER) + 2
		local y = note and -8 or 0
		main.Text = text
		small.Text = note or ""
		small.Visible = note ~= nil
		icon.Visible = not plain
		if plain then
			main.TextXAlignment = Enum.TextXAlignment.Center
			main.Size = UDim2.new(1, -8, 0, textSize + 6)
			main.Position = UDim2.new(0, 4, 0.5, y)
			return
		end
		local left = -(w + 4 + iconSize) / 2
		main.TextXAlignment = Enum.TextXAlignment.Right
		main.Size = UDim2.fromOffset(w, textSize + 6)
		main.Position = UDim2.new(0.5, left, 0.5, y)
		icon.Position = UDim2.new(0.5, left + w + 4, 0.5, y)
	end
	-- не хватает печатей или награда ещё закрыта: цена видна, но бледнее
	function price.dim(on)
		main.TextTransparency = on and 0.35 or 0
		icon.ImageTransparency = on and 0.35 or 0
	end
	return price
end

return SealPrice
