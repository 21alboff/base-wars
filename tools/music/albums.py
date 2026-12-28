"""Собирает темы боссов по две в файл (загрузок звука в месяц мало), грузит и печатает строки для SoundBank.Music.

Запуск: python3 tools/music/albums.py ПАПКА [--upload] — сперва boss_themes.py ПАПКА. Уже загруженный файл второй раз не грузит (albums.json).
"""
import hashlib, json, os, subprocess, sys

import numpy as np

from boss_themes import THEMES

HERE = os.path.dirname(os.path.abspath(__file__))
SR, PAUSE = 44100, 3
NAMES = {"wolf": "BossWolf", "pair": "BossPair", "boar": "BossBoar", "pack": "BossPack", "golem": "BossGolem", "troll": "BossTroll",
         "boars": "BossBoars", "council": "BossCouncil", "funk": "BossFunk", "king": "BossKing",
         "robot": "BossRobot", "maze": "BossMaze", "grave": "BossGrave", "fallen": "BossFallen"}


def main(folder, send):
    memory = os.path.join(HERE, "albums.json")
    known = json.load(open(memory)) if os.path.exists(memory) else {}
    names, lines = list(NAMES), []
    pairs = [names[i:i + 2] for i in range(0, 10, 2)]
    pairs[2:3] = [["golem"], ["troll"]]  # джаз переписан под выход на троне и лежит отдельно
    for i, pair in enumerate(pairs + [[n] for n in names[10:]]):  # новые боссы — по одной теме в файле
        parts, at = [], 0.0
        for name in pair:
            raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(folder, name + ".ogg"), "-f", "s16le", "-ar", str(SR), "-ac", "2", "-"], capture_output=True, check=True).stdout
            a = np.frombuffer(raw, np.int16).reshape(-1, 2)
            s = THEMES[name]()
            lo, hi = s.region()
            lines.append([NAMES[name], None, at, s.loop * s.beat, at + lo, at + hi])
            parts += [a, np.zeros((PAUSE * SR, 2), np.int16)]
            at += len(a) / SR + PAUSE
        out = os.path.join(folder, "album%d.ogg" % (i + 1))
        pcm = np.concatenate(parts[:-1])
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "6", out], input=pcm.tobytes(), check=True)
        mark = hashlib.sha1(pcm.tobytes()).hexdigest()
        if pair == ["golem"]:
            known.setdefault(mark, 81254437672414)  # первая половина прежнего файла, вторая (старый джаз) больше не играет
        if send and mark not in known:
            from upload_music import upload
            known[mark], state = upload(out, "BossMusic" + "And".join(p.title() for p in pair))
            json.dump(known, open(memory, "w"), indent=1)
            print(out, known[mark], state)
        for line in lines[-len(pair):]:
            line[1] = known.get(mark, 0)
    for name, asset, at, fight, lo, hi in lines:
        print("\t%s = theme(%d, %.3f, %.3f, %.3f, %.3f)," % (name, asset, at, fight, lo, hi))


if __name__ == "__main__":
    main(sys.argv[1], "--upload" in sys.argv)
