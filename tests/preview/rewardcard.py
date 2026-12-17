"""Превью карточки наград после матча (src/client/MatchRewardUI.client.lua) и окна коллекции
(src/client/CollectionUI.client.lua) без Studio.

Склеивает заглушку 2D-интерфейса из battlemap_shim.luau, сам скрипт карточки и итог матча, гоняет в luau,
рисует PNG и проверяет, что карточка целиком на экране и ничего не вылезает за её края.

Запуск:  python3 tests/preview/rewardcard.py <phone|tablet|desktop> <выход.png> [--case win|lose|note|done|claim|collection]
Нужны luau (в PATH или LUAU=...) и Pillow.
"""
import os, subprocess, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import battlemap as bm  # noqa: E402

ROOT = bm.ROOT

CASES = {
    "win": """{ result = "win", seals = 250, lines = {
        { text = "За победу", amount = 100 }, { text = "Обучение пройдено", amount = 120 }, { text = "Первый матч дня", amount = 30 } },
        unlocked = { "Нашивка новичка" },
        summary = { balance = 250, matches = 1, owned = 1, total = 12, next = { id = "banner_1", name = "Знамя своей расы", price = 140 },
            nextFree = { name = "Жест «Приветствие»", inMatches = 2 } } }""",
    "lose": """{ result = "lose", seals = 200, lines = {
        { text = "За матч", amount = 80 }, { text = "3-й матч недели", amount = 120 } }, unlocked = { "Жест «Приветствие»" },
        summary = { balance = 240, matches = 3, owned = 3, total = 12, next = { id = "sword_matte", name = "Меч «Матовая сталь»", price = 180 },
            nextFree = { name = "Рамка караульного", inMatches = 2 } } }""",
    "note": """{ result = "draw", seals = 330, lines = {
        { text = "За ничью", amount = 90 }, { text = "Обучение пройдено", amount = 120 }, { text = "Первый матч дня", amount = 30 }, { text = "3-й матч недели", amount = 120 } },
        unlocked = { "Нашивка новичка", "Жест «Приветствие»" },
        note = "Сохранение выключено: место не опубликовано. Прогресс держится до конца запуска.",
        summary = { balance = 90, matches = 3, owned = 2, total = 12, next = { id = "banner_1", name = "Знамя своей расы", price = 140 } } }""",
    "done": """{ result = "win", seals = 100, lines = { { text = "За победу", amount = 100 } }, unlocked = {},
        summary = { balance = 1460, matches = 40, owned = 12, total = 12 } }""",
}


def bundle(mode, case):
    w, h, touch = bm.SCREENS[mode]
    payload = CASES["win" if case in ("claim", "collection") else case]
    head = "local SCREEN_W, SCREEN_H, TOUCH, SIDE, BIG, TOTAL_SECONDS = %d, %d, %s, 1, false, 0\n" % (
        w, h, "true" if touch else "false")
    setup = """
local profileRemotes = new("Folder", "ProfileRemotes")
profileRemotes.Parent = replicated
local RewardEvent = new("RemoteEvent", "MatchReward")
RewardEvent.Parent = profileRemotes
local ClaimEvent = new("RemoteEvent", "ClaimReward")
ClaimEvent.Parent = profileRemotes
local claimsSent = {}
ClaimEvent.FireServer = function(_, id) table.insert(claimsSent, id) end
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
local ProfileClientStub = { profile = fakeProfile, onChanged = function() end }
local mrModule = new("ModuleScript", "MatchRewards")
mrModule.Parent = sharedFolder
local pcModule = new("ModuleScript", "ProfileClient")
pcModule.Parent = clientFolder
local shimRequire = require
local function require(x)
	if x == mrModule then
		return MatchRewardsReal
	elseif x == pcModule then
		return ProfileClientStub
	end
	return shimRequire(x)
end
"""
    drive = "RewardEvent.OnClientEvent:Fire(%s)\n" % payload
    if case == "collection":
        drive = 'playerGui:FindFirstChild("Collection"):FindFirstChild("Open"):Fire()\n'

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
	RewardEvent.OnClientEvent:Fire({ claim = true, ok = true, text = "Знамя: Королевство",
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
        setup,
        "do\n" + bm.read("src/client/MatchRewardUI.client.lua") + "\nend",
        "do\n" + bm.read("src/client/CollectionUI.client.lua") + "\nend",
        drive,
        dump,
    ])


def run(mode, case):
    path = os.path.join(ROOT, "tests", "preview", "_rewardcard_bundle.luau")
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
            tc=p[11], ts=int(float(p[12])), xa=p[13], ya=p[14], scaled=p[15] == "1",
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
            f = bm.font(it["ts"])
            lines = bm.layout_lines(bm.rich(it["text"], (0, 0, 0)), f, it["w"] * bm.SS)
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
