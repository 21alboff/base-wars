-- ModuleScript "SkillFilm" -> StarterPlayerScripts.Client
-- Живой показ способности в окне прокачки (просьба ilias 24.12: «реалистичная анимация»). Ролик снят заранее
-- настоящими эффектами игры и лежит листами кадров (Shared.SkillFilms): здесь их только листаем. Видео Roblox на
-- телефоне тяжелее, а ViewportFrame не рисует ни лент, ни искр, ни теней.
--
-- Film.new(parent, props) -> set(id, icon), step(now), clear(). Пока листы грузятся, видна картинка способности.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Films = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SkillFilms"))
local PER = Films.cols * Films.rows
local SHEETS = 4 -- больше листов ни у одного показа нет (проверяет tests/skilldemos.luau)

local Film = {}
local ready = {} -- [id показа] = true, когда все листы уже на устройстве

-- Загрузить листы заранее: окно откроется сразу с движением
local loading = {}
local RETRY = 4 -- не загрузилось (сеть): через столько секунд пробуем снова, пока показ открыт
local TRIES = 2 -- столько раз не вышло: показываем всё равно, движок порой сообщает о неудаче, которой не было
local retryAt, tries = {}, {}
function Film.load(id)
	local film = Films.films[id]
	if not film or loading[id] or os.clock() < (retryAt[id] or 0) then
		return
	end
	loading[id] = true
	task.spawn(function()
		local list = {}
		for i, n in ipairs(film.ids) do
			-- картинками, а не строками: для строк PreloadAsync отвечает неудачей (Studio, 28.12.2026)
			list[i] = Instance.new("ImageLabel")
			list[i].Image = "rbxassetid://" .. n
		end
		local whole = true
		local ok = pcall(ContentProvider.PreloadAsync, ContentProvider, list, function(_, status)
			if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
				whole = false
			end
		end)
		for _, image in ipairs(list) do
			image:Destroy()
		end
		tries[id] = (tries[id] or 0) + 1
		if ok and whole or tries[id] >= TRIES then -- лист не пришёл: он прозрачный, и под ним видна картинка способности
			ready[id] = true
		else
			loading[id], retryAt[id] = nil, os.clock() + RETRY -- пока на карточке картинка способности
		end
	end)
end

function Film.new(parent, props)
	local M = {}
	local view = Instance.new("Frame")
	view.Name = "Film"
	view.BackgroundTransparency = 1
	view.ClipsDescendants = true
	for k, v in pairs(props or {}) do
		view[k] = v
	end
	local pages = {}
	for i = 1, SHEETS do
		local p = Instance.new("ImageLabel")
		p.Name = "Page" .. i
		p:SetAttribute("ThemeRole", "deco")
		p.BackgroundTransparency = 1
		p.AnchorPoint = Vector2.new(0.5, 0.5)
		p.Position = UDim2.fromScale(0.5, 0.5)
		p.Size = UDim2.fromScale(1, 1)
		p.ScaleType = Enum.ScaleType.Crop
		p.ImageRectSize = Vector2.new(Films.w - 2, Films.h - 2) -- без крайней точки: соседний кадр не просвечивает
		p.ImageTransparency = 1
		p.ZIndex = view.ZIndex
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = p
		p.Parent = view
		pages[i] = p
	end
	view.Parent = parent
	M.view = view

	local film, current, start, shown = nil, nil, nil, 0
	-- все листы стоят на своих местах прозрачными: смена листа не мигает
	function M.set(id)
		if id == current then
			return
		end
		film, current, start, shown = Films.films[id], id, nil, 0
		for i, p in ipairs(pages) do
			p.Image = film and film.ids[i] and "rbxassetid://" .. film.ids[i] or ""
			p.ImageTransparency = 1
		end
		Film.load(id)
	end
	function M.step(now)
		if not film then
			return
		end
		if not ready[current] then
			Film.load(current)
			return
		end
		start = start or now
		local f = math.floor((now - start) * Films.fps) % film.n
		local page, cell = f // PER + 1, f % PER
		if page ~= shown then
			for i, p in ipairs(pages) do
				p.ImageTransparency = i == page and 0 or 1
			end
			shown = page
		end
		pages[page].ImageRectOffset = Vector2.new(cell % Films.cols * Films.w + 1, cell // Films.cols * Films.h + 1)
	end
	-- листы большие: окно закрыто — в памяти их не держим
	function M.clear()
		film, current = nil, nil
		for _, p in ipairs(pages) do
			p.Image = ""
			p.ImageTransparency = 1
		end
	end
	return M
end

return Film
