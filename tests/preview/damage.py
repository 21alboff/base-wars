"""Сочный урон без Studio: настоящие HeroCombat, SkillsUI, CreepBars, ArmyBars и цифры урона на заглушке Roblox.

    LUAU=путь/к/luau python3 tests/preview/damage.py                     проверки
    LUAU=путь/к/luau python3 tests/preview/damage.py film out.mp4        ролик (phone — на экране телефона)
      --sprite creep.png — картинка существа с прозрачным фоном, --digits, --text — шрифты .ttf
"""
import argparse, os, subprocess, sys, tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render  # noqa: E402

render.MODULES["HeroCombatClient"] = "src/client/HeroCombat.client.lua"
render.MODULES["SkillShow"] = "src/client/SkillShow.lua"
render.MODULES["BlazeFx"] = "src/client/BlazeFx.lua"
render.MODULES["BlazeTex"] = "src/client/BlazeTex.lua"
render.MODULES["StaffTip"] = "src/client/StaffTip.lua"
DRIVER = os.path.join(render.ROOT, "tests/preview/damage.luau")


def build(name, path):
    render.bundle(name, driver=DRIVER, out=path)
    with open(path, encoding="utf8") as f:
        code = f.read()
    head = "__MODULES['HeroCombatClient'] = function()\nlocal script = "
    assert code.count(head + "{}") == 1
    with open(path, "w", encoding="utf8") as f:  # скрипт кладёт в себя поворот плеча: нужен настоящий объект
        f.write(code.replace(head + "{}", head + 'Instance.new("LocalScript")'))


def run(name):
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "damage.luau")
        build(name, path)
        res = subprocess.run([render.LUAU, path], capture_output=True, text=True, timeout=300)
    if res.returncode:
        sys.exit("\n".join(l for l in res.stdout.splitlines() if not l.startswith("-- G"))[-3000:] + res.stderr[-3000:])
    return res.stdout.splitlines()


def frames(lines):
    out = []
    for l in lines:
        if l.startswith("-- FRAME"):
            out.append((l.endswith("hit"), []))
        elif l.startswith("-- G\t") and out:
            *nums, text = l[5:].split("\t")
            out[-1][1].append((*map(float, nums), text))
    return out


def film(name, dest, sprite, digits, text):
    from PIL import Image, ImageDraw, ImageFont
    W, H = (844, 390) if name == "phone" else (960, 540)
    S = 2  # рисуем вдвое крупнее, чтобы дрожь и мелкие сдвиги были плавными
    back = Image.new("RGB", (W * S, H * S), (126, 158, 112))
    d = ImageDraw.Draw(back)
    d.rectangle((0, 0, W * S, H * S * 0.36), fill=(158, 196, 214))
    fonts = {}

    def font(kind, size):
        key = (kind, max(4, round(size * S)))
        if key not in fonts:
            f = ImageFont.truetype(digits if kind else text, key[1])
            if not kind:
                try:
                    f.set_variation_by_axes([800])
                except OSError:
                    pass
            fonts[key] = f
        return fonts[key]

    body = white = None
    if sprite:
        body = Image.open(sprite).convert("RGBA")
        body = body.resize((round(H * S * 0.52 * body.width / body.height), round(H * S * 0.52)))
        white = Image.new("RGBA", body.size, (255, 255, 255, 255))
        white.putalpha(body.getchannel("A"))
    enc = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (W * S, H * S), "-r", "30", "-i", "-",
                            "-pix_fmt", "yuv420p", "-crf", "18", dest], stdin=subprocess.PIPE)
    for hit, items in frames(run(name)):
        im = back.copy()
        if body:
            im.paste(white if hit else body, ((im.width - body.width) // 2, round(H * S * 0.74) - body.height), body)
        for z, x, y, w, h, rot, bt, r, g, b, tr, tg, tb, size, corner, line, tt, kind, words in sorted(items, key=lambda i: i[0]):
            if bt < 1 and w > 0 and h > 0:
                bw, bh = round(w * S), round(h * S)
                if bw < 1 or bh < 1:
                    continue
                mask = Image.new("L", (bw, bh), 0)
                a = round(255 * (1 - bt))
                ImageDraw.Draw(mask).rounded_rectangle((0, 0, bw - 1, bh - 1), radius=min(bh, bw) * 0.3 if corner else 0, fill=a)
                at = (round(x * S), round(y * S))
                if rot % 90:
                    mask = mask.rotate(-rot, expand=True)
                    at = (round((x + w / 2) * S - mask.width / 2), round((y + h / 2) * S - mask.height / 2))
                im.paste(tuple(round(v * 255) for v in (r, g, b)), (*at, at[0] + mask.width, at[1] + mask.height), mask)
            if words and tt < 1:
                f = font(int(kind), size)
                sw = max(1, round((line or 1) * S))
                box = f.getbbox(words, stroke_width=sw)
                layer = Image.new("RGBA", (box[2] - box[0] + 8, box[3] - box[1] + 8), (24, 16, 22, 0))
                ImageDraw.Draw(layer).text((4 - box[0], 4 - box[1]), words, font=f, fill=tuple(round(v * 255) for v in (tr, tg, tb)) + (255,),
                                           stroke_width=sw, stroke_fill=(24, 16, 22, 255))
                if rot:
                    layer = layer.rotate(-rot, expand=True, resample=Image.BICUBIC)
                if tt > 0:
                    layer.putalpha(layer.getchannel("A").point(lambda v: round(v * (1 - tt))))
                im.paste(layer, (round((x + w / 2) * S - layer.width / 2), round((y + h / 2) * S - layer.height / 2)), layer)
        enc.stdin.write(im.tobytes())
    enc.stdin.close()
    if enc.wait():
        sys.exit("ffmpeg не собрал ролик")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("name", nargs="?", default="check", choices=["check", "film", "phone"])
    ap.add_argument("out", nargs="?")
    ap.add_argument("--sprite")
    ap.add_argument("--digits")
    ap.add_argument("--text")
    a = ap.parse_args()
    if a.name == "check":
        print("\n".join(l[3:] for l in run("check") if l.startswith("-- ")))
    else:
        film(a.name, a.out, a.sprite, a.digits, a.text)
