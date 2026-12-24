"""Оркестр для тем боссов: ноты строкой, рисунки барабанов, рендер через fluidsynth, комната, сведение, петля для боя.

Нужны fluidsynth, ffmpeg, mido, numpy, scipy и бесплатный (MIT) набор инструментов MuseScore_General
(apt install fluidsynth musescore-general-soundfont).

Дорожка = показ (0 … song.loop долей) и петля song.body долей, которую игра повторяет весь бой. Петля сыграна с запасом в две доли:
игра крутит кусок song.region() — там всё, что звенело от прошлого круга, уже звенит, и шва не слышно.
"""
import os, re, subprocess, tempfile, warnings

import mido
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SF = "/usr/share/sounds/sf3/MuseScore_General_Full.sf3"
TPB, SR = 480, 44100
N = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
KICK, SIDE, SNARE, CLAP, HH, PED, OPEN, CRASH, RIDE, BELL, TAMB, CRASH2, SHAKER = 36, 37, 38, 39, 42, 44, 46, 49, 51, 53, 54, 57, 70
TOMS = (50, 48, 45, 43)
KINDS = {"": (0, 4, 7), "m": (0, 3, 7), "5": (0, 7, 12), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "9": (0, 4, 10, 14), "m9": (0, 3, 10, 14),
         "m6": (0, 3, 7, 9), "dim": (0, 3, 6, 9), "7b9": (0, 4, 10, 13), "7#9": (0, 4, 10, 15), "sus": (0, 5, 7)}


def key(name):
    if not isinstance(name, str):
        return int(name)
    return N[name[:-1]] + 12 * (int(name[-1]) + 1)


def chord(name, octave=3):
    root, kind = re.match(r"([A-G][b#]?)(.*)", name).groups()
    return [N[root] + 12 * (octave + 1) + i for i in KINDS[kind]]


def sw(b):
    """Прямая доля → свинг: слабая восьмая на 2/3, шестнадцатые между ними."""
    i, f = np.floor(b), b % 1
    return i + (f * 4 / 3 if f <= 0.5 else 2 / 3 + (f - 0.5) * 2 / 3)


class Part:
    """Одна дорожка: инструмент и события (доля, сообщение)."""

    def __init__(self, song, name, program, drums=False, pan=64, level=1.0, room=0.15, fx=None, loose=0.012):
        self.song, self.name, self.ch, self.ev = song, name, 9 if drums else 0, []
        self.level, self.room, self.fx, self.loose = level, room, fx, loose
        self.at(0, mido.Message("program_change", channel=self.ch, program=program))
        self.cc(0, 10, pan)
        for c, v in ((101, 0), (100, 0), (6, 12)):  # бенд на октаву в обе стороны
            self.cc(0, c, v)

    def at(self, beat, msg):
        self.ev.append((max(0, beat), len(self.ev), msg))

    def cc(self, beat, c, v):
        self.at(beat, mido.Message("control_change", channel=self.ch, control=c, value=int(np.clip(v, 0, 127))))

    def bend(self, beat, semis):
        self.at(beat, mido.Message("pitchwheel", channel=self.ch, pitch=int(np.clip(semis / 12 * 8191, -8191, 8191))))

    def note(self, beat, pitch, length, vel=96, scoop=0.0, fall=0.0, vib=0.0, exact=False):
        """scoop — подъезд снизу (полутоны), fall — срыв вниз в конце, vib — вибрато (полутоны) со второй трети ноты."""
        k = key(pitch)
        if self.song.swing:
            beat = sw(beat)
        if not exact and beat > 0.05:
            beat += self.song.hum(self.loose)
        if scoop or fall or vib:
            n = max(4, int(length * 24))
            for i in range(n + 1):
                x = i / n
                b = -scoop * (1 - min(1, x * length / min(0.32, length * 0.5))) ** 2
                if fall and x > 0.55:
                    b -= fall * ((x - 0.55) / 0.45) ** 1.6
                if vib and x > 0.3:
                    b += vib * min(1, (x - 0.3) * 4) * np.sin(2 * np.pi * 5.6 * (x * length * self.song.beat))
                self.bend(beat + x * length, b)
            self.bend(beat + length + 0.02, 0)
        self.at(beat, mido.Message("note_on", channel=self.ch, note=k, velocity=int(np.clip(vel, 1, 127))))
        self.at(beat + length, mido.Message("note_off", channel=self.ch, note=k, velocity=0))

    def line(self, beat, text, vel=96, up=0):
        """Мелодия строкой: «D5:1 F5+A5:.5. -:1 C5:2~». Хвостики: . коротко, ~ вибрато, < подъезд, > срыв, ! громче, ? тише."""
        for word in text.split():
            m = re.match(r"([^:]+):([\d/.]*\d)(.*)$", word)
            names, size, tail = m.groups()
            size = eval(size) if "/" in size else float(size)
            if names != "-":
                v = vel * (1.2 if "!" in tail else 0.72 if "?" in tail else 1)
                for name in names.split("+"):
                    self.note(beat, key(name) + up, size * (0.42 if "." in tail else 0.94), v, vib=0.35 if "~" in tail else 0,
                              scoop=1.6 if "<" in tail else 0, fall=5 if ">" in tail else 0)
            beat += size
        return beat

    def hit(self, beat, name, length=0.5, vel=100, octave=3, strum=0.0, exact=False):
        for i, k in enumerate(chord(name, octave) if isinstance(name, str) else name):
            self.note(beat + i * strum, k, length, vel - i * 2, exact=exact)

    def beatbox(self, beat, bars, size, **rows):
        """Рисунок барабанов: KICK="x..o" — громко, o тише, . пусто; size — доля одной клетки, bars — сколько раз повторить."""
        for name, row in rows.items():
            for r in range(bars):
                for i, c in enumerate(row):
                    if c in "xo-":
                        self.note(beat + (r * len(row) + i) * size, globals()[name], 0.1, {"x": 108, "o": 74, "-": 48}[c] + self.song.hum(5))

    def roll(self, beat, beats, k=SNARE, step=0.25, lo=36, hi=110):
        n = int(round(beats / step))
        for i in range(n):
            self.note(beat + i * step, k, 0.1, lo + (hi - lo) * (i / n) ** 1.4)

    def render(self, folder):
        mid = mido.MidiFile(ticks_per_beat=TPB)
        tr = mido.MidiTrack()
        mid.tracks.append(tr)
        tr.append(mido.MetaMessage("set_tempo", tempo=round(60e6 / self.song.bpm)))
        last = 0
        for beat, _, msg in sorted((e for e in self.ev if e[0] < self.song.beats), key=lambda e: (round(e[0] * TPB), e[1])):
            t = round(beat * TPB)
            tr.append(msg.copy(time=t - last))
            last = t
        m, w = os.path.join(folder, self.name + ".mid"), os.path.join(folder, self.name + ".wav")
        mid.save(m)
        subprocess.run(["fluidsynth", "-ni", "-q", "-r", str(SR), "-g", "0.7", "-R", "0", "-C", "0", "-O", "float", "-T", "wav", "-F", w, SF, m], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            a = wavfile.read(w)[1].astype(np.float32)
        os.remove(w)
        if a.max() > 4:
            a /= 32768
        out = np.zeros((self.song.samples, 2), np.float32)
        n = min(len(a), len(out))
        out[:n] = a[:n]
        return out


def band(a, lo, hi):
    return sosfilt(butter(2, [lo, hi], "band", fs=SR, output="sos"), a, axis=0).astype(np.float32)


def amp(a, drive=7.0):
    """Гитарный усилитель: перегруз и колонка."""
    a = band(a / max(1e-6, np.abs(a).max()), 90, 7000)
    a = np.tanh(a * drive + 0.12) - np.tanh(0.12)
    return band(a, 80, 4300) * 0.5


def growl(a, t):
    """Хрипотца духовых: быстрая дрожь громкости и лёгкий перегруз."""
    a = a / max(1e-6, np.abs(a).max())
    env = np.sqrt(sosfilt(butter(1, 12, fs=SR, output="sos"), (a ** 2).mean(1)).clip(0))
    a = a * (1 + 0.16 * env / env.max() * np.sin(2 * np.pi * 31 * t)).astype(np.float32)[:, None]
    return (np.tanh(a * 2.0) / np.tanh(2.0) * 0.8 + 0.25 * band(a, 1200, 3800)) * 0.5


def wah(a, t, beat):
    """Квакушка: полоса ходит вверх и вниз по восьмым."""
    k = (0.5 - 0.5 * np.cos(2 * np.pi * t / beat))[:, None].astype(np.float32)
    return (band(a, 350, 900) * (1 - k) + band(a, 1100, 2600) * k) * 2.2


def heard(a):
    """Насколько дорожка громкая на слух, когда играет: низ слышен хуже, верх лучше."""
    w = sosfilt(butter(1, 100, "high", fs=SR, output="sos"), a[:, 0] + a[:, 1]) / 2
    w = w + 0.6 * sosfilt(butter(1, 1800, "high", fs=SR, output="sos"), w)
    n = int(0.3 * SR)
    loud = np.sqrt((w[: len(w) // n * n].reshape(-1, n) ** 2).mean(1))
    loud = loud[loud > loud.max() * 0.12]
    return max(1e-6, np.percentile(loud, 70))


class Song:
    """bpm — темп, loop — доля, с которой идёт петля боя (там же кончается показ), body — длина петли в долях."""

    def __init__(self, bpm, loop, body, swing=False, hall=0.9, wet=1.0, seed=1):
        self.bpm, self.beat, self.loop, self.body, self.swing = bpm, 60 / bpm, loop, body, swing
        self.hall, self.wet, self.seed = hall, wet, seed
        self.beats = loop + body + 4
        self.samples = int(self.beats * self.beat * SR)
        self.parts, self.rng = {}, np.random.default_rng(seed)

    def hum(self, amount):
        return float(np.clip(self.rng.normal(0, amount), -2 * amount, 2 * amount))

    def part(self, name, program, **more):
        self.parts[name] = Part(self, name, program, **more)
        return self.parts[name]

    def fight(self, play):
        """play(b) пишет один круг петли от доли b. Второй круг — тот же до последней мелочи."""
        for r in range(2):
            self.rng = np.random.default_rng(self.seed + 100)
            play(self.loop + r * self.body)

    def region(self):
        """Кусок, который игра повторяет в бою, секунды."""
        a = (self.loop + 2.4) * self.beat  # между восьмыми: на стыке ничего не вступает
        return a, a + self.body * self.beat

    def render(self, out, log=True):
        mix, wet = np.zeros((self.samples, 2), np.float32), np.zeros((self.samples, 2), np.float32)
        t = np.arange(self.samples) / SR
        with tempfile.TemporaryDirectory() as tmp:
            for name, part in self.parts.items():
                a = part.render(tmp)
                if part.fx == "amp":
                    a = amp(a)
                elif part.fx == "crunch":
                    a = amp(a, 2.6)
                elif part.fx == "growl":
                    a = growl(a, t)
                elif part.fx == "wah":
                    a = wah(a, t, self.beat)
                a = a * (0.1 / heard(a))  # level — громкость на слух: 1 ведёт мелодию
                if log:
                    print("  %-8s пик %.2f, средняя %.3f" % (name, np.abs(a).max() * part.level, np.sqrt((a ** 2).mean()) * part.level))
                mix += a * part.level
                wet += a * part.level * part.room
        # комната: затухающий шум, ранние отражения; hall — сколько секунд гаснет
        rng = np.random.default_rng(3)
        n = int(self.hall * SR)
        ir = rng.normal(0, 1, (n, 2)) * np.exp(-np.arange(n) / SR * 5.8 / self.hall)[:, None]
        ir = band(ir.astype(np.float32), 250, 6000)
        ir[: int(0.012 * SR)] = 0
        ir /= np.sqrt((ir ** 2).sum(0))
        size = len(mix) + n
        rev = np.fft.irfft(np.fft.rfft(wet, size, axis=0) * np.fft.rfft(ir, size, axis=0), size, axis=0)[: len(mix)]
        mix = mix + rev.astype(np.float32) * 1.6 * self.wet
        mix = sosfilt(butter(2, 45, "high", fs=SR, output="sos"), mix, axis=0)
        mix = mix - 0.35 * sosfilt(butter(1, 130, fs=SR, output="sos"), mix, axis=0)  # низ не должен съедать мелодию
        # одинаковая громкость у всех тем: средняя по громким местам, потом мягкий потолок
        total = np.cumsum((mix.astype(np.float64) ** 2).mean(1))
        loud = np.sqrt((total[SR // 2:] - total[:-(SR // 2)]) / (SR // 2))
        mix *= 0.21 / np.percentile(loud, 85)
        mix = np.tanh(mix * 1.15)
        mix *= min(1, 0.9 / np.abs(mix).max())
        a, b = (int(x * SR) for x in self.region())
        n = int(0.03 * SR)  # шов: последние 30 мс круга перетекают в то, что звучит перед его началом
        k = np.linspace(0, 1, n)[:, None]
        mix[b - n:b] = mix[b - n:b] * (1 - k) + mix[a - n:a] * k
        end = int(0.4 * SR)
        mix[-end:] *= np.linspace(1, 0, end)[:, None] ** 2
        wav = out + ".wav"
        wavfile.write(wav, SR, (mix * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "6", out], check=True)
        os.remove(wav)
        print("%s: %.2f с, бой с %.3f, круг %.3f–%.3f" % ((out, self.samples / SR, self.loop * self.beat) + self.region()))
