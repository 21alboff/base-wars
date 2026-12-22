-- ModuleScript "ProfileClient" -> StarterPlayerScripts.Client
-- Профиль игрока на стороне клиента: последняя копия от сервера и сигнал об изменениях.
-- Менять профиль клиент не может, кроме своих настроек (ProfileClient.setSetting).
--   local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
--   ProfileClient.onChanged(function(profile, status, note) ... end)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = ReplicatedStorage:WaitForChild("ProfileRemotes")
local SnapshotEvent = remotes:WaitForChild("Snapshot")
local SettingEvent = remotes:WaitForChild("SetSetting")

local ProfileClient = {
	profile = nil, -- nil, пока сервер не прислал
	status = nil, -- "ok" | "offline" | "readonly"
	test = false, -- включён тестовый режим (Shared.TestMode)
	note = nil, -- текст для игрока, если сохранение не работает
}

local changed = Instance.new("BindableEvent")

SnapshotEvent.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" or type(payload.profile) ~= "table" then
		return
	end
	ProfileClient.profile = payload.profile
	ProfileClient.status = payload.status
	ProfileClient.note = payload.note
	ProfileClient.test = payload.test == true
	changed:Fire(payload.profile, payload.status, payload.note)
end)

-- fn(profile, status, note) вызывается при каждом обновлении и сразу, если профиль уже есть
function ProfileClient.onChanged(fn)
	if ProfileClient.profile then
		task.spawn(fn, ProfileClient.profile, ProfileClient.status, ProfileClient.note)
	end
	return changed.Event:Connect(fn)
end

function ProfileClient.setSetting(key, value)
	if ProfileClient.profile then
		ProfileClient.profile.settings[key] = value -- сразу для интерфейса; сервер проверит и пришлёт своё
	end
	SettingEvent:FireServer(key, value)
end

-- Сервер мог отправить профиль раньше, чем этот скрипт подписался: просим ещё раз
SnapshotEvent:FireServer()

return ProfileClient
