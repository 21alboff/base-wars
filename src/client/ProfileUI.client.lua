-- LocalScript "ProfileUI" -> StarterPlayerScripts.Client
-- Короткая надпись при входе: что дадут за матчи сегодня и на неделе (или почему сохранение не работает).
-- Экраны магазина, коллекции и настроек будут читать профиль через ProfileClient.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ProfileClient = require(script.Parent:WaitForChild("ProfileClient"))
local MatchRewards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MatchRewards"))

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "ProfileToast"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.new(0.5, 0, 0, 12)
label.Size = UDim2.new(0, 520, 0, 0)
label.AutomaticSize = Enum.AutomaticSize.Y
label.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
label.BackgroundTransparency = 0.25
label.TextColor3 = Color3.fromRGB(240, 240, 240)
label.Font = Enum.Font.GothamMedium
label.TextSize = 16
label.TextWrapped = true
label.Visible = false
label.Parent = gui
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 8)
pad.PaddingBottom = UDim.new(0, 8)
pad.PaddingLeft = UDim.new(0, 12)
pad.PaddingRight = UDim.new(0, 12)
pad.Parent = label
Instance.new("UICorner").Parent = label
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(520, math.huge)
sizeLimit.Parent = label

local shown = false
local wasTest = false
local temporary = false -- при входе была временная копия: настоящий профиль ещё догружается
local function show(text, seconds, warnColor)
	label.Text = text
	label.TextColor3 = warnColor and Color3.fromRGB(255, 210, 120) or Color3.fromRGB(240, 240, 240)
	label.TextTransparency = 0
	label.BackgroundTransparency = 0.25
	label.Visible = true
	task.delay(seconds, function()
		if label.Text ~= text then
			return
		end
		local info = TweenInfo.new(0.6)
		TweenService:Create(label, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		task.wait(0.6)
		if label.Text == text then
			label.Visible = false
		end
	end)
end

-- Новичок ещё листает слайды первого входа (IntroUI, они во весь экран): надпись под ними никто бы не увидел
-- (отчёт dot 246). Смотрим в профиль, а не на атрибут IntroSeen: он мог ещё не дойти.
local function slidesAhead(profile)
	local step = type(profile.tutorial) == "table" and tonumber(profile.tutorial.step) or 0
	return step < 1 and player:GetAttribute("IntroFinished") ~= true and workspace:GetAttribute("MatchRoom") ~= true
end

local function onProfile(profile, status, note)
	-- тестовый режим включили или выключили
	if shown and ProfileClient.test ~= wasTest then
		wasTest = ProfileClient.test
		show(wasTest and note or "Тестовый режим выключен, снова ваш настоящий прогресс.", 8, wasTest)
	end
	-- настоящий профиль догрузился: теперь можно показать и цель дня (отчёт dot 230)
	if temporary and status ~= "readonly" then
		temporary = false
		shown = false
	end
	-- по временной копии слайды не показывают, поэтому её предупреждение не ждёт
	if shown or (status ~= "readonly" and slidesAhead(profile)) then
		return
	end
	shown = true
	temporary = status == "readonly"
	if note then
		show(note, 10, true) -- настоящего прогресса здесь нет или он не сохранится: награды не обещаем
	elseif workspace:GetAttribute("MatchRoom") ~= true then -- в комнате боя надпись только мешала бы
		-- слайды первого входа закрывают экран: цель показываем, когда игрок их долистал
		local function goal()
			if player:GetAttribute("IntroSeen") ~= false then
				show(MatchRewards.goalText(profile, workspace:GetServerTimeNow()), 8, false)
				return true
			end
			return false
		end
		if not goal() then
			local link
			link = player:GetAttributeChangedSignal("IntroSeen"):Connect(function()
				if goal() then
					link:Disconnect()
				end
			end)
		end
	end
end
ProfileClient.onChanged(onProfile)
player:GetAttributeChangedSignal("IntroFinished"):Connect(function()
	if ProfileClient.profile then
		onProfile(ProfileClient.profile, ProfileClient.status, ProfileClient.note)
	end
end)
