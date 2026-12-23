-- ModuleScript "Intro" -> ReplicatedStorage.Shared
-- Три слайда при первом входе в игру: матчи, своя база, Коридор. Крупная картинка и минимум слов, как на баннерах Roblox.
-- Показывает Client/IntroUI, один раз на игрока (профиль, tutorial.step; пишет TutorialServer).
-- Картинки рисует tools/tutorial/scenes.py: на каждой три части слева направо, под каждой своя подпись.
-- image заполняет tools/tutorial/upload.py, руками не менять.

local Intro = {}

Intro.ASPECT = 16 / 9
Intro.WAIT = 5 -- столько секунд ждём загрузку картинок, потом показываем слайд как есть

Intro.Slides = {
	{ id = "match", title = "МАТЧИ", image = "rbxassetid://76862972868486", steps = { "Бейте зверей", "Золото в казну", "Снесите Цитадель" } },
	{ id = "base", title = "СВОЯ БАЗА", image = "rbxassetid://98553261034400", steps = { "Возьмите замок", "Стройте здания", "Собирайте монеты" } },
	{ id = "trials", title = "КОРИДОР", image = "rbxassetid://104610243430295", steps = { "Качайте оружие", "Побеждайте чудовищ", "Забирайте награды" } },
}

-- Кнопка слайда i: на последнем начинается игра
function Intro.button(i)
	return i >= #Intro.Slides and "Играть" or "Дальше"
end

return Intro
