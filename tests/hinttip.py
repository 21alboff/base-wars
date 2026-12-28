"""Проверка всплывающих описаний боя (src/client/HintTip.lua) без Studio: само ли пропадает описание
после удержания, касания и наведения, при любом порядке событий кнопки.

Запуск:  python3 tests/hinttip.py        (нужен luau в PATH или LUAU=...)
"""
import os, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GLOBALS = ("game", "script", "require", "Instance", "Enum", "Color3", "UDim", "UDim2", "Vector2", "task", "os", "typeof")


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


def main():
    names = "\n".join("local %s = env.%s" % (g, g) for g in GLOBALS)
    bundle = "local function loadTip(env)\n%s\n%s\nend\n%s" % (names, read("src/client/HintTip.lua"), read("tests/hinttip.luau"))
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "hinttip.luau")
        with open(path, "w", encoding="utf-8") as f:
            f.write(bundle)
        res = subprocess.run([os.environ.get("LUAU", "luau"), path], capture_output=True, text=True)
    sys.stdout.write(res.stdout)
    sys.stderr.write(res.stderr)
    sys.exit(res.returncode)


if __name__ == "__main__":
    main()
