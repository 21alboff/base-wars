"""Переходы лобби ↔ комната матча без Studio: настоящий BattleServer (и Rooms, Modes, Parties, Heroes) на заглушках
из tests/preview, время двигает тест, переносы между серверами записываются в журнал.
Каждый сценарий — отдельный запуск: сервер в нём свежий и работает либо лобби, либо комнатой матча.

Запуск:  python3 tests/roomflow.py [сценарий ...]        (нужен luau в PATH или LUAU=...)
"""
import os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(ROOT, "tests", "preview"))
import render  # сборка модулей игры в один файл — та же, что у превью

LUAU = os.environ.get("LUAU", "luau")
DRIVER = os.path.join(ROOT, "tests", "lib", "roomflow.luau")
SCENARIOS = 43  # не меньше стольких сценариев: пропавший — тоже поломка. Добавили или убрали — поправьте число


def run(name):
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "roomflow.luau")
        render.bundle(name, driver=DRIVER, out=path)
        try:
            res = subprocess.run([LUAU, path], capture_output=True, text=True, timeout=300)
        except subprocess.TimeoutExpired:
            return name, False, "не закончился за 300 с"
    ok = res.returncode == 0 and "СЦЕНАРИЙ ПРОШЁЛ" in res.stdout
    keep = [l for l in res.stdout.splitlines() if l.startswith(("ОШИБКА", "--")) and "загрузить ассет" not in l]
    return name, ok, "\n".join(keep[-12:] + ([] if ok else [res.stderr[-1500:]]))


def main():
    with open(DRIVER, encoding="utf-8") as f:
        names = re.findall(r'^SCENARIOS\["([^"]+)"\]', f.read(), re.M)
    failed = 0
    if len(names) < SCENARIOS:
        failed = 1
        print("НЕТ найдено сценариев %d, а должно быть не меньше %d" % (len(names), SCENARIOS))
    names = sys.argv[1:] or names
    with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
        for name, ok, text in pool.map(run, names):
            print(("да  " if ok else "НЕТ ") + name)
            if not ok:
                failed += 1
                print(text)
    print("переходы: сценариев %d, ошибок %d" % (len(names), failed))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
