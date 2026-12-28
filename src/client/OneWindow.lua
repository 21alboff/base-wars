-- ModuleScript "OneWindow" -> StarterPlayerScripts.Client
-- Большие окна лобби и замка (гоблин-управляющий, «Мой замок», лавка, коллекция, статистика) не лежат друг на друге:
-- открылось одно, остальные закрываются. Окно добавляет себя само:
--   OneWindow.add(frame, "Visible") или OneWindow.add(screenGui, "Enabled")

local CoreCorner = require(script.Parent:WaitForChild("CoreCorner"))

local OneWindow = {}

local windows = {} -- { окно, свойство }

function OneWindow.add(window, property)
	table.insert(windows, { window, property })
	CoreCorner.follow(window) -- список игроков Roblox не закрывает крестик
	window:GetPropertyChangedSignal(property):Connect(function()
		if window[property] then
			for _, w in ipairs(windows) do
				if w[1] ~= window and w[1][w[2]] then
					w[1][w[2]] = false
				end
			end
		end
	end)
end

-- Открыто ли сейчас хоть одно
function OneWindow.any()
	for _, w in ipairs(windows) do
		if w[1][w[2]] then
			return true
		end
	end
	return false
end

return OneWindow
