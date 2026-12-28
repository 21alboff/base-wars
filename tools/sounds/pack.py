"""Складывает звуки боя в три файла, по одному на класс, и пишет src/shared/HeroSounds.lua: pack.py ПАПКА_WAV ПАПКА_OGG

Roblox разрешает немного загрузок в месяц, поэтому звуки лежат подряд в одном файле, а игра включает нужный кусок.
Номера файлов (Files.*.id) при пересборке сохраняются: загрузили новый файл — впишите новый номер.
"""
import os, re, sys
import numpy as np
import soundfile as sf

SR, GAP = 44100, 0.25
LUA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "src", "shared", "HeroSounds.lua")
OWNER = {"Mage": "mage", "Arumagus": "mage", "Rogue": "rogue", "Dance": "rogue", "Necro": "necro", "Giant": "necro"}
HOLD = {"ArumagusBeam": (0.35, 1.2)}  # этот кусок повторяется, пока держится луч


def seamless(x, a, b, w=0.12):
    """Конец повторяемого куска перетекает в его начало, шва не слышно"""
    a, b, w = int(a * SR), int(b * SR), int(w * SR)
    k = np.linspace(0, 1, w)
    x = x.copy()
    x[b - w:b] = x[b - w:b] * np.sqrt(1 - k) + x[a - w:a] * np.sqrt(k)
    return x


src, dst = sys.argv[1:3]
os.makedirs(dst, exist_ok=True)
old = open(LUA, encoding="utf8").read() if os.path.exists(LUA) else ""
files = {c: [np.zeros(int(0.1 * SR))] for c in ("mage", "rogue", "necro")}
rows = []
for f in sorted(os.listdir(src)):
    name = f[:-4]
    cls = OWNER[re.match("[A-Z][a-z]+", name).group()]
    x, r = sf.read(os.path.join(src, f))
    assert r == SR and x.ndim == 1, f
    if name in HOLD:
        x = seamless(x, *HOLD[name])
    at = sum(map(len, files[cls])) / SR
    files[cls] += [x, np.zeros(int(GAP * SR))]
    rows.append('\t%s = { "%s", %.3f, %.3f%s },' % (name, cls, at, len(x) / SR, ", hold = { %.2f, %.2f }" % HOLD[name] if name in HOLD else ""))
ids = {}
for c, parts in files.items():
    y = np.concatenate(parts).astype(np.float32)
    # кусками: libsndfile падает на длинной записи ogg одним вызовом
    with sf.SoundFile(os.path.join(dst, "boy-%s.ogg" % c), "w", SR, 1, format="OGG", subtype="VORBIS") as o:
        for i in range(0, len(y), SR):
            o.write(y[i:i + SR])
    m = re.search(r"%s = \{ id = (\d+)" % c, old)
    ids[c] = int(m.group(1)) if m else 0
    print(c, "%.1f с" % (len(y) / SR), os.path.getsize(os.path.join(dst, "boy-%s.ogg" % c)) // 1024, "КБ")
open(LUA, "w", encoding="utf8").write("""-- ModuleScript "HeroSounds" -> ReplicatedStorage.Shared
-- Звуки автоатак и способностей: какой кусок какого файла. Файл пишет tools/sounds/pack.py, руками меняют только id.
-- Пока id = 0, у класса звучат прежние звуки, а способности молчат. Играет HeroAudio.

return {
	Files = {
%s
	},
	-- имя = { класс, с какой секунды файла, сколько секунд }; hold — повторяемый кусок длинного звука
	Clips = {
%s
	},
}
""" % ("\n".join("\t\t%s = { id = %d }," % q for q in ids.items()), "\n".join("\t" + r for r in rows)))
