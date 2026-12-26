"""Превью окна прокачки армии (src/client/ArmyChoice.lua) без Studio: настоящие размеры, тексты и числа.

Запуск:  python3 tests/preview/armychoice.py <phone|tablet|desktop> <выход.png> [--level 3] [--side 2] [--case damage|building|armor] [--preview] [--vote 1] [--mate 2] [--wait] [--bg картинка] [--stage папка] [--frame N]
--stage — кадры сценок из tests/preview/cardstage.mjs, --frame — номер кадра (карточки начинают вразнобой, как в игре).
--mate — что выбрал напарник (2 на 2), --wait — полоска ожидания вместо окна.
--level — до какого уровня растёт армия. Проверяет, что окно на экране и тексты помещаются.
Нужны luau (в PATH или LUAU=...) и Pillow. Шрифт — ARMY_FONT=путь.ttf (в игре Gotham, он же Montserrat).
"""
import glob, os, re, subprocess, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import battlemap as bm  # noqa: E402

bm.FONT = os.environ.get("ARMY_FONT", bm.FONT)
CASES = {"damage": "11131211", "building": "22122322", "armor": "33233133"}  # что развивает враг


def icons():
    """rbxassetid -> имя картинки из Theme.Icons (файлы assets/icons/<имя>.png)."""
    src = bm.read("src/client/Theme.lua")
    return {m[1]: m[0] for m in re.findall(r'(\w+) = "(rbxassetid://\d+)"', src)}


def bundle(mode, level, side, case, preview, vote, mate, wait):
    w, h, touch = bm.SCREENS[mode]
    drv = bm.read("tests/preview/battlemap_driver.luau")
    dump = "-" * 66 + "\n" + drv[drv.index("-- Выгрузка видимых элементов"):]
    dump = dump.replace("local GUI = { Frame = true,", "local GUI = { ImageLabel = true, Frame = true,")
    dump = dump.replace('local text = o._props.Text or ""', 'local text = o._props.Text or o._props.Image or ""')
    return "\n".join([
        "local SCREEN_W, SCREEN_H, TOUCH, SIDE, BIG, TOTAL_SECONDS = %d, %d, %s, %d, false, 0" % (w, h, str(touch).lower(), side),
        bm.read("tests/preview/battlemap_shim.luau"),
        "UiFitReal = (function()\n" + bm.read("src/client/UiFit.lua") + "\nend)()",
        "ThemeReal = (function()\n" + bm.read("src/client/Theme.lua") + "\nend)()",
        "ColorSequence = ColorSequence or { new = function(...) return { ... } end }",
        "local RunStub = { RenderStepped = { Connect = function() end } }",
        "local StageStub = { new = function(parent) local o = { ready = true, set = function() end } return o end }",
        "local ArmyChoice = (function()\n" + bm.read("src/client/ArmyChoice.lua").replace('game:GetService("RunService")', "RunStub") + "\nend)()",
        'local AdviceReal = realRequire("../../src/shared/ArmyAdvice")',
        """
local gui = Instance.new("ScreenGui")
gui.Parent = playerGui
local Army = ArmyReal.new(Config)
local A = AdviceReal.new(Config, Army)
local LEVEL, PREVIEW, VOTE, MATE, WAIT = %d, %s, %s, %s, %s
local short, long = AdviceReal.contest(13, 20)
local foe = A.stateOf(LEVEL - 1, string.sub("%s", 1, LEVEL - 2))
local me = A.stateOf(LEVEL - 1, string.sub("12321312", 1, LEVEL - 2))
local win = ArmyChoice.new(gui, { Theme = ThemeReal, Stage = StageStub, light = function() return TOUCH end, onPick = function() end, onClose = function() end })
local v = A.view(LEVEL, me, foe, { 1, 0.6, 0.8 })
win.show({ preview = PREVIEW, level = LEVEL, ask = Config.Army.levels[LEVEL].ask, scales = v.scales, options = v.options, focus = MATE and long or v.focus, myVote = VOTE, mateVote = MATE,
	foot = PREVIEW and "Выбор откроется, когда казна наберёт нужное золото." or (MATE and "Не выберете — решит напарник, без него усилим слабое место." or "Не выберете — усилим ваше слабое место.") .. (TOUCH and "" or " Клавиши 1, 2 и 3.") })
win.setClock(PREVIEW and "В казне 20 из 56" or TOUCH and "Через 12 с берём левую" or "Осталось 12 с")
local compact = UiFitReal.compact(gui)
win.layout(compact)
if compact then
	UiFitReal.fit(win.panel)
else
	win.panel.AnchorPoint, win.panel.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 122)
end
if WAIT then
	local card = compact and UiFitReal.phoneTop(gui).card
	win.wait({ icon = v.options[3].icon, name = v.options[3].name, left = 12, short = short, long = long }, card and card.w or 560, compact)
	win.strip.Position = card and UDim2.fromOffset(card.x, card.y) or UDim2.new(0.5, -280, 0, 80)
end
win.panel.Visible, win.strip.Visible = not WAIT, WAIT
""" % (level, str(preview).lower(), vote or "nil", mate or "nil", str(wait).lower(), CASES[case]),
        dump,
    ])


def run(*args):
    path = os.path.join(bm.ROOT, "tests", "preview", "_armychoice_bundle_%d.luau" % os.getpid())
    with open(path, "w", encoding="utf-8") as f:
        f.write(bundle(*args))
    try:
        res = subprocess.run([bm.LUAU, path], capture_output=True, text=True, cwd=bm.ROOT)
    finally:
        os.remove(path)
    if res.returncode != 0:
        sys.stderr.write(res.stdout[-3000:] + res.stderr[-3000:])
        raise SystemExit("luau упал")
    items = []
    for line in res.stdout.splitlines():
        if line.startswith("G\t"):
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

    def opt(name, default):
        return args[args.index(name) + 1] if name in args else default
    W, H, _ = bm.SCREENS[mode]
    vote = opt("--vote", None)
    items = run(mode, int(opt("--level", 3)), int(opt("--side", 1)), opt("--case", "damage"), "--preview" in args, vote, opt("--mate", None), "--wait" in args)
    SS, card, problems, names = bm.SS, items[0], [], icons()
    k = 1 if "--wait" in args else card["w"] / 600  # на телефоне окно уменьшено целиком (UIScale), вместе с буквами
    if card["x"] < 0 or card["y"] < 36 or card["x"] + card["w"] > W or card["y"] + card["h"] > H:
        problems.append("окно не помещается: %r" % card)
    bg = opt("--bg", None)
    if bg:
        back = Image.open(bg).convert("RGB").resize((W * SS, H * SS), Image.LANCZOS).convert("RGBA")
    else:
        back = Image.new("RGBA", (W * SS, H * SS), (70, 96, 70, 255))
    ImageDraw.Draw(back).rectangle([0, 0, W * SS, 36 * SS], fill=(0, 0, 0, 90))
    stage, sky = opt("--stage", None), 0
    if stage:
        length = len(glob.glob(os.path.join(stage, "%s_1_*.jpg" % opt("--level", 3))))
    for it in items:
        it["ts"] = it["ts"] * k
        if it["text"].startswith("rbxassetid"):
            pic = Image.open(os.path.join(bm.ROOT, "assets", "icons", names[it["text"]] + ".png")).convert("RGBA")
            pic = pic.resize((int(it["w"] * SS), int(it["h"] * SS)), Image.LANCZOS)
            back.alpha_composite(pic, (int(it["x"] * SS), int(it["y"] * SS)))
            continue
        if it["text"]:
            f = bm.font(it["ts"])
            lines = bm.layout_lines(bm.rich(it["text"], (0, 0, 0)), f, it["w"] * SS)
            wide = max(sum(f.getlength(w) for w, _ in ln) + f.getlength(" ") * (len(ln) - 1) for ln in lines)
            if len(lines) * it["ts"] * 1.2 > it["h"] + 1 or wide > it["w"] * SS + 1:
                problems.append("текст не влезает (%d строк в %d px): %r" % (len(lines), it["h"], it["text"]))
        bm.draw_box(back, it)
        if it["bg"] == "255,255,255" and it["bgt"] < 0.5 and it["h"] > 40:  # небо сценки
            sky += 1
            size = (round(it["w"] * SS), round(it["h"] * SS))
            if stage:
                n = (int(opt("--frame", 0)) + sky * 28) % length
                pic = Image.open(os.path.join(stage, "%s_%d_%03d.jpg" % (opt("--level", 3), sky, n))).resize(size, Image.LANCZOS)
                mask = Image.new("L", size, 0)
                ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], 8 * k * SS, fill=255)
                back.paste(pic, (round(it["x"] * SS), round(it["y"] * SS)), mask)
        bm.draw_text(back, it)
    back.convert("RGB").save(out)
    print("сохранено", out, "окно %dx%d, масштаб %.2f" % (card["w"], card["h"], k))
    if problems:
        print("\n".join(problems))
        raise SystemExit(1)


if __name__ == "__main__":
    main()
