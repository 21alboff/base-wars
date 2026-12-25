"""Неизвестные имена в скриптах игры: забытый require или вызов функции выше её объявления. Код при этом компилируется,
а в игре падает, когда до строки дойдёт дело (так молча падали окно решения по армии и стрелка урока).

Запуск: python3 tests/globals.py [файлы]. Без файлов проверяет весь src. Нужен luau-analyze (в PATH или LUAU_ANALYZE=...).
Код 1, если нашлось имя, которого нет ни в файле, ни в Roblox.
"""
import os, re, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ANALYZE = os.environ.get("LUAU_ANALYZE", "luau-analyze")
# глобальные имена Roblox, которых не знает сам Luau. Новое имя сюда добавляют, только если оно из документации Roblox
ROBLOX = set("""game workspace script task warn tick time wait delay spawn settings shared plugin elapsedTime
Axes BrickColor CFrame Color3 ColorSequence ColorSequenceKeypoint Content DateTime DockWidgetPluginGuiInfo Enum Faces Font
Instance NumberRange NumberSequence NumberSequenceKeypoint OverlapParams PathWaypoint PhysicalProperties Random Ray
RaycastParams Rect Region3 Region3int16 SharedTable TweenInfo UDim UDim2 Vector2 Vector2int16 Vector3 Vector3int16""".split())


def main():
    files = sys.argv[1:] or [os.path.join(d, f) for d, _, fs in os.walk(os.path.join(ROOT, "src")) for f in fs if f.endswith((".lua", ".luau"))]
    if not files:
        sys.exit("ОШИБКА: скрипты не найдены")
    lost = [f for f in files if not os.path.isfile(f)]  # опечатка в пути не должна выглядеть как пройденная проверка
    if lost:
        sys.exit("ОШИБКА: нет такого файла: " + ", ".join(lost))
    r = subprocess.run([ANALYZE, *files], capture_output=True, text=True, errors="replace")
    out = r.stdout + r.stderr
    names = re.findall(r"^(.*?)\((\d+),\d+\): \w+: Unknown global '([^']+)'", out, re.M)
    if r.returncode != 0 and not re.search(r"^.*?\(\d+,\d+\): \w+: ", out, re.M):  # упал сам анализатор, а не нашёл замечания
        sys.exit("ОШИБКА: luau-analyze завершился с кодом %d и ничего не сообщил:\n%s" % (r.returncode, out[-800:]))
    if len(files) > 20 and sum(n in ROBLOX for _, _, n in names) < 1000:  # сменился вид отчёта — молчать нельзя
        sys.exit("ОШИБКА: luau-analyze ответил не так, как ожидали:\n" + out[-800:])
    bad = sorted({(os.path.relpath(f, ROOT), int(line), n) for f, line, n in names if n not in ROBLOX})
    bad += sorted({(os.path.relpath(f, ROOT), int(line), "файл не разобран: " + t)
                   for f, line, t in re.findall(r"^(.*?)\((\d+),\d+\): SyntaxError: (.*)$", out, re.M)})
    for f, line, n in bad:
        print("%s:%d: %s" % (f, line, n))
    print("имена: файлов %d, неизвестных имён %d" % (len(files), len(bad)))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
