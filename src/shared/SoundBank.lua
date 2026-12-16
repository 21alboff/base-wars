-- ModuleScript "SoundBank" -> ReplicatedStorage.Shared
-- Все звуки и музыка игры, кроме ударов и выстрелов, которые играет BattleFX по списку Config.Sounds.
-- Играет их клиентский скрипт Audio. Чтобы заменить звук, поменяйте номер id: это номер ассета
-- со страницы звука в Creator Store. volume — громкость (0..1). Пустой id выключает звук.
-- Номера подобраны по карточкам Creator Store (бесплатные, от Roblox и APM), отчёт dots/reports/07-sounds-music.md.

local SoundBank = {}

SoundBank.Enabled = true
SoundBank.MusicEnabled = true

-- Звуки событий. fallback — встроенный файл клиента, если ассет не загрузился.
SoundBank.Sfx = {
	-- шаги: один источник на линию, слышно не больше двух линий сразу
	StepSpear = { id = 9118688017, volume = 0.10, every = 0.55 },
	StepCavalry = { id = 9114128509, volume = 0.12, loop = true },
	StepArcher = { id = 9118687058, volume = 0.07, every = 0.45 },
	StepSiege = { id = 9120871852, volume = 0.10, loop = true },
	-- башни и Цитадель
	TowerShot = { id = 3149249837, volume = 0.30, fallback = "rbxasset://sounds/Rocket shot.wav" },
	GateChain = { id = 9113763150, volume = 0.35 },
	Volley = { id = 9120769331, volume = 0.45 },
	-- итог матча: один раз за матч
	Victory = { id = 1836860398, volume = 0.25, fallback = "rbxasset://sounds/victory.wav" },
	Defeat = { id = 9045918379, volume = 0.20 },
	-- интерфейс
	Buy = { id = 127645268874265, volume = 0.20, gap = 0.35 },
	Ready = { id = 9126073001, volume = 0.22 },
	Tick = { id = 9113880475, volume = 0.13 },
}

-- Музыка: APM (лицензия только внутри Roblox). Темы рас звучат в лобби у выбранной расы
-- и в первый ход матча, когда игрок входит в свой замок.
SoundBank.Music = {
	Draft = { id = 1837429315, volume = 0.12 },
	Battle = { id = 1843083729, volume = 0.10 },
	Kingdom = { id = 1841702081, volume = 0.15 },
	Midnight = { id = 1837417199, volume = 0.15 },
	Temple = { id = 1837116454, volume = 0.15 },
	Pirates = { id = 1835322563, volume = 0.15 },
}

SoundBank.MusicFade = 1.5 -- секунд на плавный переход между дорожками
SoundBank.DuckVolley = 0.3 -- во столько раз тише музыка, пока звучит залп Цитадели
SoundBank.DuckTime = 3

function SoundBank.assetId(entry)
	if not entry or not entry.id or entry.id == 0 or entry.id == "" then
		return nil
	end
	if type(entry.id) == "number" then
		return "rbxassetid://" .. string.format("%d", entry.id)
	end
	return entry.id
end

-- Скрипт Audio подменяет эту функцию, когда загрузится. Интерфейс зовёт SoundBank.ui("Buy") и т. п.
function SoundBank.ui(_name) end

return SoundBank
