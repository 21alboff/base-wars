"""Проверка общей темы интерфейса (src/client/Theme.lua) без Studio.

Склеивает маленькую заглушку Roblox (цвета, элементы, атрибуты, сигналы смены свойств), сам модуль темы
и проверки из tests/theme_checks.luau, гоняет в luau. Главное правило темы: она меняет только вид
и никогда не двигает и не прячет элементы (Position, Size, AnchorPoint, Visible, ZIndex),
поэтому раскладка телефона из UiFit остаётся как есть.

Запуск:  python3 tests/theme.py        (нужен luau в PATH или LUAU=...)
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LUAU = os.environ.get("LUAU", "luau")


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


def main():
    theme = read("src/client/Theme.lua")
    bundle = "\n".join([
        read("tests/lib/roblox_ui_stub.luau"),
        "local Theme = (function()\n" + theme + "\nend)()",
        read("tests/theme_checks.luau"),
    ])
    path = os.path.join(ROOT, "tests", "_theme_bundle.luau")
    with open(path, "w", encoding="utf-8") as f:
        f.write(bundle)
    try:
        res = subprocess.run([LUAU, path], capture_output=True, text=True, cwd=ROOT)
    finally:
        os.remove(path)
    sys.stdout.write(res.stdout)
    sys.stderr.write(res.stderr)
    sys.exit(res.returncode)


if __name__ == "__main__":
    main()
