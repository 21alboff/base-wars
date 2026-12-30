"""Превью карточки наград после матча (src/client/MatchRewardUI.client.lua), окна коллекции
(src/client/CollectionUI.client.lua) и окна статистики (src/client/StatsUI.client.lua) без Studio.

Склеивает заглушку 2D-интерфейса из battlemap_shim.luau, сам скрипт карточки и итог матча, гоняет в luau,
рисует PNG и проверяет, что карточка целиком на экране и ничего не вылезает за её края.

Запуск:  python3 tests/preview/rewardcard.py <phone|tablet|desktop> <выход.png> [--case win|lose|note|done|claim|again|collection|stats|stats-empty]
Нужны luau (в PATH или LUAU=...) и Pillow.
"""
import os, subprocess, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import battlemap as bm  # noqa: E402

ROOT = bm.ROOT

CASES = {
    "win": """{ result = "win", seals = 250, lines = {
        { text = "За победу", amount = 100 }, { text = "Учебный матч", amount = 120 }, { text = "Первый матч дня", amount = 30 } },
        unlocked = { "Нашивка новичка" },
        match = { result = "win", gold = 1240, camps = 6, towers = 3, armyLevel = 5, seconds = 872, records = { gold = true, fastestWin = true } },
        summary = { balance = 250, matches = 1, owned = 1, total = 12, next = { id = "banner_1", name = "Знамя своей расы", price = 140 },
            nextFree = { name = "Жест «Приветствие»", inMatches = 2 } } }""",
    "lose": """{ result = "lose", seals = 200, lines = {
        { text = "За матч", amount = 80 }, { text = "3-й матч недели", amount = 120 } }, unlocked = { "Жест «Приветствие»" },
        match = { result = "lose", gold = 12400, camps = 14, towers = 0, armyLevel = 12, seconds = 3725, records = {} },
        summary = { balance = 240, matches = 3, owned = 3, total = 12, next = { id = "sword_matte", name = "Меч «Матовая сталь»", price = 180 },
            nextFree = { name = "Рамка караульного", inMatches = 2 } } }""",
    "note": """{ result = "draw", seals = 330, lines = {
        { text = "За ничью", amount = 90 }, { text = "Учебный матч", amount = 120 }, { text = "Первый матч дня", amount = 30 }, { text = "3-й матч недели", amount = 120 } },
        unlocked = { "Нашивка новичка", "Жест «Приветствие»" },
        match = { result = "draw", gold = 860, camps = 4, towers = 2, armyLevel = 4, seconds = 1500, records = { armyLevel = true } },
        note = "Сохранение выключено: место не опубликовано. Прогресс держится до конца запуска.",
        summary = { balance = 90, matches = 3, owned = 2, total = 12, next = { id = "banner_1", name = "Знамя своей расы", price = 140 } } }""",
    "done": """{ result = "win", seals = 100, lines = { { text = "За победу", amount = 100 } }, unlocked = {},
        summary = { balance = 1460, matches = 40, owned = 12, total = 12 } }""",
}


def bundle(mode, case):
    w, h, touch = bm.SCREENS[mode]
    payload = CASES["win" if case in ("claim", "again", "collection", "stats", "stats-empty") else case]
    head = "local SCREEN_W, SCREEN_H, TOUCH, SIDE, BIG, TOTAL_SECONDS = %d, %d, %s, 1, false, 0\n" % (
        w, h, "true" if touch else "false")
    head += "local STATS_EMPTY, STATS_CASE = %s, %s\n" % ("true" if case == "stats-empty" else "false",
                                                    "true" if case.startswith("stats") else "false")
    setup = """
local profileRemotes = new("Folder", "ProfileRemotes")
profileRemotes.Parent = replicated
local RewardEvent = new("RemoteEvent", "MatchReward")
RewardEvent.Parent = profileRemotes
local ClaimEvent = new("RemoteEvent", "ClaimReward")
ClaimEvent.Parent = profileRemotes
local claimsSent = {}
local requestsSent = {}
ClaimEvent.FireServer = function(_, id, request) table.insert(claimsSent, id); table.insert(requestsSent, request) end
script.Name = "MatchRewardUI"
local cosRemotes = new("Folder", "CosmeticsRemotes")
cosRemotes.Parent = replicated
new("RemoteEvent", "Equip").Parent = cosRemotes
new("RemoteEvent", "Emote").Parent = cosRemotes
-- профиль для коллекции: часть наград открыта, нашивка, рамка и знамя надеты
local MatchRewardsReal = realRequire("../../src/shared/MatchRewards")
local SchemaReal = realRequire("../../src/shared/ProfileSchema")
local fakeProfile = SchemaReal.defaults()
fakeProfile.currencies.seals = 250
fakeProfile.stats.matches = 6
for kind, id in pairs({ badges = "rookie", emotes = "wave", frames = "guard", swords = "matte" }) do
	fakeProfile.unlocks[kind][id] = true
end
fakeProfile.unlocks.banners.Midnight = true
fakeProfile.equipped.badge, fakeProfile.equipped.frame, fakeProfile.equipped.banner = "rookie", "guard", "Midnight"
-- статистика для окна «Статистика»: настоящая запись матчей через Shared.PlayerStats
local PlayerStatsReal = realRequire("../../src/shared/PlayerStats")
local RacesReal = realRequire("../../src/shared/Races")
if STATS_CASE then
	fakeProfile.stats.matches = 0
end
if STATS_CASE and not STATS_EMPTY then
	local played = {
		{ "win", { mode = "tutorial", difficulty = "tutorial", race = "Kingdom", class = "mage", gold = 300, camps = 3, towers = 1, armyLevel = 3, seconds = 600 } },
		{ "win", { mode = "bot", difficulty = "easy", race = "Kingdom", class = "mage", gold = 900, camps = 5, towers = 2, armyLevel = 5, seconds = 1260 } },
		{ "lose", { mode = "bot", difficulty = "hard", race = "Temple", class = "rogue", gold = 1400, camps = 8, towers = 1, armyLevel = 6, seconds = 1720 } },
		{ "win", { mode = "duel", race = "Kingdom", class = "mage", gold = 2100, camps = 9, towers = 4, armyLevel = 7, seconds = 980 } },
		{ "lose", { mode = "team", race = "Temple", class = "mage", gold = 650, camps = 3, towers = 0, armyLevel = 4, seconds = 1900 } },
		{ "draw", { mode = "teambot", difficulty = "normal", race = "Kingdom", class = "necro", gold = 1200, camps = 6, towers = 3, armyLevel = 6, seconds = 2400 } },
	}
	for _, g in ipairs(played) do
		fakeProfile.stats.matches += 1
		if g[1] == "win" then
			fakeProfile.stats.wins += 1
		elseif g[1] == "lose" then
			fakeProfile.stats.losses += 1
		else
			fakeProfile.stats.draws += 1
		end
		PlayerStatsReal.record(fakeProfile, g[1], g[2])
	end
	fakeProfile.stats.left = 3
end
local psModule = new("ModuleScript", "PlayerStats")
psModule.Parent = sharedFolder
local racesModule = new("ModuleScript", "Races")
racesModule.Parent = sharedFolder
local configModule = sharedFolder:FindFirstChild("Config")
local ProfileClientStub = { profile = fakeProfile, onChanged = function() end }
local mrModule = new("ModuleScript", "MatchRewards")
mrModule.Parent = sharedFolder
local pcModule = new("ModuleScript", "ProfileClient")
pcModule.Parent = clientFolder
local lmModule = new("ModuleScript", "LiteMode")
lmModule.Parent = clientFolder
local LiteModeStub = { bind = function(b, separator)
	b.Text = "Графика" .. (separator or ": ") .. "авто (лёгкая)" -- самая длинная подпись
	b.BackgroundColor3 = Color3.fromRGB(46, 110, 64)
end }
local EconomyReal = realRequire("../../src/shared/Economy")
local TrialRulesReal = realRequire("../../src/shared/TrialRules")
local ShopProductsReal = realRequire("../../src/shared/ShopProducts")
local ecModule = new("ModuleScript", "Economy")
ecModule.Parent = sharedFolder
local trModule = new("ModuleScript", "TrialRules")
trModule.Parent = sharedFolder
local shModule = new("ModuleScript", "ShopProducts")
shModule.Parent = sharedFolder
local isModule = new("ModuleScript", "ItemStage")
isModule.Parent = clientFolder
local spModule = new("ModuleScript", "SealPrice")
spModule.Parent = clientFolder
local SealPriceReal = nil -- настоящий, грузится ниже: ему нужна тема
-- объёмных предметов тут нет: на их месте иконка, как в игре, пока модель не доехала
local ItemStageStub = { keyOf = function(c) return c.id end, new = function(parent, _, icon, props)
	local view = new("Frame", "Stage")
	view.BackgroundTransparency = 1
	view.Size, view.Position = props.Size, props.Position
	view.Parent = parent
	ThemeReal.picture(view, "StageIcon", icon, 56, UDim2.fromScale(0.5, 0.5), { AnchorPoint = Vector2.new(0.5, 0.5) })
	return { view = view, ready = false, step = function() end, dim = function() end, destroy = function() view:Destroy() end }
end }
local shimRequire = require
local function require(x)
	if x == mrModule then
		return MatchRewardsReal
	elseif x == psModule then
		return PlayerStatsReal
	elseif x == racesModule then
		return RacesReal
	elseif x == configModule then
		return Config
	elseif x == pcModule then
		return ProfileClientStub
	elseif x == lmModule then
		return LiteModeStub
	elseif x == ecModule then
		return EconomyReal
	elseif x == trModule then
		return TrialRulesReal
	elseif x == shModule then
		return ShopProductsReal
	elseif x == isModule then
		return ItemStageStub
	elseif x == spModule then
		return SealPriceReal
	end
	return shimRequire(x)
end
"""
    drive = "RewardEvent.OnClientEvent:Fire(%s)\n" % payload
    if case == "again":
        drive = 'player:SetAttribute("RematchBot", "normal")\nplayer:SetAttribute("Rematch", workspace:GetServerTimeNow() + 17)\n' + drive
    if case == "collection":
        drive = 'playerGui:FindFirstChild("Collection"):FindFirstChild("Open"):Fire()\n'
    if case in ("stats", "stats-empty"):
        drive = 'playerGui:FindFirstChild("Stats"):FindFirstChild("Open"):Fire()\n'

    if case == "win":
        drive += """
do -- на Арене и в замке карточки нет, в лобби она возвращается; закрытая не возвращается (отчёт dot 380)
	local gui = playerGui:FindFirstChild("MatchReward")
	local function shown(want, text)
		assert((gui.Enabled == true) == want, text)
	end
	local payload = %s
	shown(true, "в лобби карточка видна")
	for _, name in ipairs({ "InTrials", "InHomeBase" }) do
		player:SetAttribute(name, true)
		shown(false, name .. ": карточка спрятана")
		player:SetAttribute(name, nil)
		shown(true, name .. ": вернулся, карточка снова видна")
	end
	player:SetAttribute("InTrials", true)
	for _, c in ipairs(gui:FindFirstChild("Card")._children) do
		if c._props.Text == "Дальше" then
			c.Activated:Fire()
		end
	end
	player:SetAttribute("InTrials", nil)
	shown(false, "закрытая карточка не возвращается")
	player:SetAttribute("InHomeBase", true)
	RewardEvent.OnClientEvent:Fire(payload)
	shown(false, "опоздавшая награда не открывается в замке")
	player:SetAttribute("InHomeBase", nil)
	shown(true, "опоздавшая награда видна в лобби")
end
""" % payload

    if case == "claim":
        drive += """
do -- нажали «Взять»: сервер ответил, карточка показывает открытое и новую цель
	local card = playerGui:FindFirstChild("MatchReward"):FindFirstChild("Card")
	for _, c in ipairs(card._children) do
		if c.ClassName == "TextButton" and string.find(c._props.Text or "", "Взять") then
			c.Activated:Fire()
		end
	end
	assert(claimsSent[1] == "banner_1", "клиент попросил следующую награду")
	assert(type(requestsSent[1]) == "number", "клиент прислал номер запроса")
	-- поздняя отметка записи прошлой карточки не меняет эту
	RewardEvent.OnClientEvent:Fire({ saveResult = true, saved = false, card = 99 })
	-- старая квитанция (чужой номер) не считается ответом
	RewardEvent.OnClientEvent:Fire({ claim = true, item = "banner_1", request = requestsSent[1] + 7, ok = true, text = "чужая" })
	RewardEvent.OnClientEvent:Fire({ claim = true, item = "banner_1", request = requestsSent[1], ok = true, text = "Знамя: Королевство",
		summary = { balance = 110, matches = 1, owned = 2, total = 12, next = { id = "sword_matte", name = "Меч «Матовая сталь»", price = 180 },
			nextFree = { name = "Жест «Приветствие»", inMatches = 2 } } })
end
"""
    drv = bm.read("tests/preview/battlemap_driver.luau")
    dump = drv[drv.index("-- Выгрузка видимых элементов"):]
    dump = "-" * 66 + "\n" + dump
    return "\n".join([
        head,
        bm.read("tests/preview/battlemap_shim.luau"),
        "UiFitReal = (function()\n" + bm.read("src/client/UiFit.lua") + "\nend)()",
        "ThemeReal = (function()\n" + bm.read("src/client/Theme.lua") + "\nend)()",
        "CoreCornerReal = (function()\n" + bm.read("src/client/CoreCorner.lua") + "\nend)()",
        "OneWindowReal = (function()\n" + bm.read("src/client/OneWindow.lua") + "\nend)()",
        setup,
        "do\n" + bm.read("src/client/MatchRewardUI.client.lua") + "\nend",
        "SealPriceReal = (function()\n" + bm.read("src/client/SealPrice.lua") + "\nend)()",
        "do\nlocal RunService = { RenderStepped = Signal() } -- предметы тут не крутятся\n" + bm.read("src/client/CollectionUI.client.lua").replace("ReplicatedStorage.Shared:", 'ReplicatedStorage:WaitForChild("Shared"):').replace('local RunService = game:GetService("RunService")\n', "") + "\nend",
        "do\n" + bm.read("src/client/StatsUI.client.lua") + "\nend",
        drive,
        dump,
    ])


def run(mode, case):
    path = os.path.join(ROOT, "tests", "preview", f"_rewardcard_bundle_{os.getpid()}.luau")
    with open(path, "w", encoding="utf-8") as f:
        f.write(bundle(mode, case))
    try:
        res = subprocess.run([bm.LUAU, path], capture_output=True, text=True, cwd=ROOT)
    finally:
        os.remove(path)
    if res.returncode != 0:
        sys.stderr.write(res.stdout[-3000:] + res.stderr[-3000:])
        raise SystemExit("luau упал")
    items = []
    for line in res.stdout.splitlines():
        if not line.startswith("G\t"):
            continue
        p = line.split("\t")
        items.append(dict(
            x=float(p[1]), y=float(p[2]), w=float(p[3]), h=float(p[4]), rot=float(p[5]),
            bg=p[6], bgt=float(p[7]), corner=int(float(p[8])), stroke=p[9], strokeT=float(p[10]),
            tc=p[11], ts=int(float(p[12])), xa=p[13], ya=p[14], scaled=p[15] == "1", nowrap=p[15] == "n",
            text=p[16].replace("\\n", "\n") if len(p) > 16 else ""))
    return items


def main():
    args = sys.argv[1:]
    mode, out = args[0], args[1]
    case = args[args.index("--case") + 1] if "--case" in args else "win"
    W, H, _ = bm.SCREENS[mode]
    items = run(mode, case)
    assert items, "карточка не показана"
    card = items[0]
    problems = []
    top = 36  # полоса Roblox
    if card["x"] < 0 or card["y"] < top or card["x"] + card["w"] > W or card["y"] + card["h"] > H:
        problems.append("карточка не помещается на экран %dx%d: %s" % (W, H, card))
    for it in items[1:]:
        if it["x"] < card["x"] - 0.5 or it["y"] < card["y"] - 0.5 or it["x"] + it["w"] > card["x"] + card["w"] + 0.5 \
                or it["y"] + it["h"] > card["y"] + card["h"] + 0.5:
            problems.append("вылезает за карточку: %r" % it["text"])
        if it["text"]:
            f = bm.font(min(it["ts"], 9) if it["scaled"] else it["ts"])  # TextScaled сжимается сам, мельче 9 уже не прочесть
            lines = bm.layout_lines(bm.rich(it["text"], (0, 0, 0)), f, 0 if it["nowrap"] else it["w"] * bm.SS)
            # шрифт картинки шире игрового примерно на седьмую часть: строке без переноса столько и прощаем
            if it["nowrap"] and max(f.getlength(part) for part in it["text"].split("\n")) > it["w"] * bm.SS * 1.15:
                problems.append("строка шире места (%d px): %r" % (it["w"], it["text"]))
            lh = (f.getbbox("Ay")[3] + 2 * bm.SS) / bm.SS
            if len(lines) * lh > it["h"] + 2:
                problems.append("текст не влезает (%d строк в %d px): %r" % (len(lines), it["h"], it["text"]))
    back = Image.new("RGBA", (W * bm.SS, H * bm.SS), (70, 96, 70, 255))
    d = ImageDraw.Draw(back)
    d.rectangle([0, 0, W * bm.SS, top * bm.SS], fill=(0, 0, 0, 90))
    for it in items:
        bm.draw_box(back, it)
        bm.draw_text(back, it)
    back.convert("RGB").save(out)
    print("сохранено", out, "карточка %dx%d в точке (%d, %d)" % (card["w"], card["h"], card["x"], card["y"]))
    if problems:
        print("\n".join(problems))
        raise SystemExit(1)


if __name__ == "__main__":
    main()
