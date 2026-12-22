"""Проверка серверного модуля Profiles без Studio: настоящий src/server/Profiles/init.lua
на заглушках служб Roblox, хранилище в памяти, время двигает тест.

Запуск:  python3 tests/profiles_server.py        (нужен luau в PATH или LUAU=...)
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LUAU = os.environ.get("LUAU", "luau")


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


def main():
    bundle = "\n".join([
        'local Schema = require("../src/shared/ProfileSchema")',
        'local MatchRewards = require("../src/shared/MatchRewards")',
        'local PlayerStats = require("../src/shared/PlayerStats")',
        'local SessionStore = require("../src/server/Profiles/SessionStore")',
        read("tests/lib/profiles_server_stub.luau"),
        "memory = SessionStore.memoryStore()",
        "local modules = { ProfileSchema = Schema, MatchRewards = MatchRewards, PlayerStats = PlayerStats, SessionStore = SessionStore }",
        "local Profiles = (function()",
        "local function require(m) return modules[m.__module] end",
        read("src/server/Profiles/init.lua"),
        "end)()",
        'local Races = require("../src/shared/Races")',
        "do",
        "local modules = { Races = Races, Profiles = Profiles }",
        "local function require(m) return modules[m.__module] end",
        'local script = { Parent = named("Server") }',
        read("src/server/ProfileServer.server.lua"),
        "end",
        'local Economy = require("../src/shared/Economy")',
        'local ShopProducts = require("../src/shared/ShopProducts")',
        "ShopProducts.weapon2, ShopProducts.stone = 9002, 9003",
        "local shopEvent",
        "do",
        "local modules = { Economy = Economy, ShopProducts = ShopProducts, Profiles = Profiles }",
        "local function require(m) return modules[m.__module] end",
        'local script = { Parent = named("Server") }',
        read("src/server/LobbyShopServer.server.lua"),
        "shopEvent = RequestEvent",
        "end",
        "local tutorialEvent",
        "do",
        "local function require() return Profiles end",
        "local script = { Parent = { FindFirstChild = function() return true end } }",
        read("src/server/TutorialServer.server.lua"),
        "tutorialEvent = TutorialEvent",
        "end",
        read("tests/lib/profiles_server_checks.luau"),
    ])
    path = os.path.join(ROOT, "tests", "_profiles_server_bundle.luau")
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
