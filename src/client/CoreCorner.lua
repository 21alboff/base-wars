-- ModuleScript "CoreCorner" -> StarterPlayerScripts.Client
-- Список игроков Roblox лежит поверх любых окон игры и перехватывает нажатия: на ПК он закрывал крестик в правом
-- верхнем углу. Пока открыто окно, список прячется, закрылось последнее — возвращается.
--   CoreCorner.follow(окно)                          -- само следит, открыто ли окно
--   CoreCorner.hold("PlayerList", "причина", true)   -- вручную, потом то же с false
-- Окна из OneWindow подключены сами. Чат ("Chat") прячут только окна на весь экран.

local StarterGui = game:GetService("StarterGui")

local CoreCorner = {}

local holds = {} -- "PlayerList" -> { причина = true }

function CoreCorner.hold(name, reason, on)
	local set = holds[name] or {}
	holds[name] = set
	local was = next(set) ~= nil
	set[reason] = on and true or nil
	local now = next(set) ~= nil
	if was ~= now then
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType[name], not now)
	end
end

function CoreCorner.held(name)
	return holds[name] ~= nil and next(holds[name]) ~= nil
end

-- Держать, пока окно на экране: window — Frame или ScreenGui. Frame выключенного экрана (AwayFromLobby) не в счёт
function CoreCorner.follow(window)
	local isGui = window:IsA("ScreenGui")
	local gui = isGui and window or window:FindFirstAncestorOfClass("ScreenGui")
	local function apply()
		CoreCorner.hold("PlayerList", window, (not gui or gui.Enabled) and (isGui or window.Visible))
	end
	if not isGui then
		window:GetPropertyChangedSignal("Visible"):Connect(apply)
	end
	if gui then
		gui:GetPropertyChangedSignal("Enabled"):Connect(apply)
	end
	apply()
end

-- Держать, пока у игрока стоит атрибут: им помечают открытые окна боя
function CoreCorner.followAttribute(player, attribute)
	local function apply()
		CoreCorner.hold("PlayerList", attribute, player:GetAttribute(attribute) ~= nil)
	end
	player:GetAttributeChangedSignal(attribute):Connect(apply)
	apply()
end

return CoreCorner
