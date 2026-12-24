"""Тема мостового тролля: быстрый нью-йоркский свинг, ведёт саксофон. Мелодия своя, написана под его сценку (BossActs, уровень 6).

Запуск: python3 tools/music/troll_jazz.py ВЫХОД.ogg
Нужны fluidsynth, ffmpeg, mido, numpy, scipy и бесплатный (MIT) набор инструментов MuseScore_General
(apt install fluidsynth musescore-general-soundfont).

Время в долях от выхода из ворот: 160 ударов в минуту, доля 0,375 с, такт 1,5 с. Восьмые свингуют: слабая на 2/3 доли.
  такты 1–2   тролль идёт: контрабас, щелчки пальцев, хвостик баритона
  такт 3      воткнул дубину (доля 1), зевок саксофона
  такт 4      чмокнул два раза, сцепил пальцы
  такт 5      хруст, хруст-хруст — удары всего оркестра; перебор пальцев — пассаж
  такты 6–7   надпись: на каждую букву нота (Acts.Levels[6].sign)
  такт 8      закатил глаза и вздохнул — саксофон сползает вниз
  такт 9      два удара ногой
  такт 10     рёв: удар о песок на третьей доле, последний аккорд
"""
import os, subprocess, sys, tempfile

import mido
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SF = "/usr/share/sounds/sf3/MuseScore_General_Full.sf3"
BPM, TPB, SR = 160, 480, 44100
BEAT = 60 / BPM
LENGTH = 42 * BEAT  # вместе с хвостом
N = {"C": 0, "Db": 1, "D": 2, "Eb": 3, "E": 4, "F": 5, "Gb": 6, "G": 7, "Ab": 8, "A": 9, "Bb": 10, "B": 11}


def key(name):
    return N[name[:-1]] + 12 * (int(name[-1]) + 1)


class Part:
    """Одна дорожка: инструмент и события (доля, сообщение)."""

    def __init__(self, name, program, bank=0, drums=False, pan=64):
        self.name, self.ch, self.ev = name, 9 if drums else 0, []
        if bank:
            self.cc(0, 0, bank)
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

    def note(self, beat, pitch, length, vel=96, scoop=0.0, fall=0.0, vib=0.0):
        """scoop — подъезд снизу (полутоны), fall — срыв вниз в конце, vib — вибрато (полутоны) со второй трети ноты."""
        k = key(pitch) if isinstance(pitch, str) else pitch
        if scoop or fall or vib:
            n = max(4, int(length * 24))
            for i in range(n + 1):
                x = i / n
                b = -scoop * (1 - min(1, x * length / min(0.32, length * 0.5))) ** 2
                if fall and x > 0.55:
                    b -= fall * ((x - 0.55) / 0.45) ** 1.6
                if vib and x > 0.3:
                    b += vib * min(1, (x - 0.3) * 4) * np.sin(2 * np.pi * 5.6 * (x * length * BEAT))
                self.bend(beat + x * length, b)
            self.bend(beat + length + 0.02, 0)
        self.at(beat, mido.Message("note_on", channel=self.ch, note=k, velocity=int(vel)))
        self.at(beat + length, mido.Message("note_off", channel=self.ch, note=k, velocity=0))

    def render(self, folder):
        mid = mido.MidiFile(ticks_per_beat=TPB)
        tr = mido.MidiTrack()
        mid.tracks.append(tr)
        tr.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM)))
        last = 0
        for beat, _, msg in sorted(self.ev, key=lambda e: (round(e[0] * TPB), e[1])):
            t = round(beat * TPB)
            tr.append(msg.copy(time=t - last))
            last = t
        m, w = os.path.join(folder, self.name + ".mid"), os.path.join(folder, self.name + ".wav")
        mid.save(m)
        subprocess.run(["fluidsynth", "-ni", "-q", "-r", str(SR), "-g", "0.7", "-R", "0", "-C", "0", "-O", "float", "-T", "wav", "-F", w, SF, m], check=True, stdout=subprocess.DEVNULL)
        a = wavfile.read(w)[1].astype(np.float32)
        if a.max() > 4:
            a /= 32768
        out = np.zeros((int(LENGTH * SR), 2), np.float32)
        n = min(len(a), len(out))
        out[:n] = a[:n]
        return out


def sw(b):
    """Прямая доля → свинг: слабая восьмая на 2/3, шестнадцатые между ними."""
    i, f = np.floor(b), b % 1
    return i + (f * 4 / 3 if f <= 0.5 else 2 / 3 + (f - 0.5) * 2 / 3)


def song():
    rng = np.random.default_rng(6)
    parts = {
        "bass": Part("bass", 32), "drums": Part("drums", 32, drums=True), "piano": Part("piano", 0, pan=44),
        "tenor": Part("tenor", 66, pan=66), "alto": Part("alto", 65, pan=70), "bari": Part("bari", 67, pan=54),
        "tpt": Part("tpt", 56, pan=84), "tbn": Part("tbn", 57, pan=40),
    }
    P = parts
    hum = lambda: float(rng.normal(0, 0.012))
    d = lambda b, k, v: P["drums"].note(max(0, b + hum() * 0.6), k, 0.1, v)
    KICK, SIDE, SNARE, CLAP, HH, PED, OPEN, CRASH, RIDE, BELL, TOMS = 36, 37, 38, 39, 42, 44, 46, 49, 51, 53, (50, 48, 45, 43)

    # --- контрабас: шагает четвертями всю тему, в ударах вместе со всеми
    walk = ["C2", "G1", "Bb1", "B1", "C2", "Eb2", "D2", "Db2",  # выход: тяжело, с полутонами
            "C2", None, None, None, "C2", None, "Ab1", "G1", "G1", "G1", None, None,
            "C2", "Eb2", "F2", "Gb2", "G2", "F2", "Eb2", "D2", "Ab1", "C2", "G1", "B1"]
    for i, n in enumerate(walk):
        if n:
            P["bass"].note(i + (0 if i in (8, 16) else hum()), n, 0.86, 116 if i % 4 in (1, 3) else 108)
    P["bass"].note(sw(7.5), "D2", 0.3, 96)
    P["bass"].note(sw(23.5), "G2", 0.3, 96)

    # --- выход: щелчки на 2 и 4, баритон ворчит
    for b in range(8):
        if b % 2:
            d(b, SIDE, 78); d(b + 0.01, CLAP, 46); d(b, PED, 70)
        elif b:
            d(b, KICK, 58)
    for b, n, l, v in ((3.5, "G2", 0.35, 88), (4, "Bb2", 0.6, 104), (5.5, "C3", 0.3, 88), (6, "Eb3", 0.45, 104), (6.5, "D3", 0.3, 88), (7, "C3", 0.8, 108)):
        P["bari"].note(sw(b), n, l, v, scoop=1.2 if l > 0.5 else 0)

    def stab(b, tpt, tbn, bari, length=0.32, vel=118, fall=0.0):
        for n in tpt:
            P["tpt"].note(b, n, length, vel, fall=fall)
        for n in tbn:
            P["tbn"].note(b, n, length, vel - 4, fall=fall)
        P["bari"].note(b, bari, length, vel, fall=fall)

    C7 = (("Bb4", "Eb5", "A5"), ("E3", "Bb3", "D4"), "C2")  # C7(#9,13)
    G7 = (("B4", "Eb5", "Ab5"), ("F3", "B3", "Db4"), "G2")
    AB7 = (("Gb4", "C5", "F5"), ("C3", "Gb3", "Bb3"), "Ab2")

    # --- такт 3: дубина в песок, зевок
    d(9, KICK, 120); d(9, TOMS[3], 112); d(9, CRASH, 60)
    P["bari"].note(9, "C2", 0.7, 118, fall=3); P["tbn"].note(9, "C2", 0.7, 104, fall=3)
    P["tenor"].note(10, "G4", 2.1, 104, scoop=7, fall=9, vib=0.5)
    # --- такт 4: чмок-чмок, сцепил пальцы
    P["alto"].note(13, "Eb5", 0.14, 98, scoop=2); d(13, SIDE, 80)
    P["alto"].note(13 + 2 / 3, "Bb4", 0.14, 92, scoop=2); d(13 + 2 / 3, SIDE, 74)
    for i in range(6):
        d(14 + i / 3, SNARE, 44 + i * 11)
    for i, n in enumerate(("G3", "B3", "Db4", "F4", "Ab4", "B4")):
        P["tenor"].note(14 + i / 3, n, 0.3, 78 + i * 6)
    # --- такт 5: хруст, хруст-хруст
    for b, c, v in ((16, G7, 124), (17, G7, 112), (17 + 2 / 3, C7, 122)):
        stab(b, *c, vel=v, fall=2 if b > 17.5 else 0)
        d(b, SNARE, v); d(b, KICK, v); d(b, CRASH if b == 16 else SIDE, 96)
    run = ["C5", "Eb5", "F5", "Gb5", "G5", "Gb5", "F5", "Eb5", "Gb5", "F5", "Eb5", "C5"]  # пальцы: триоли, по одной на палец
    for i, n in enumerate(run[:7]):
        P["tenor"].note(18 - 1 / 3 + 2 / 3 + i / 4, n, 0.24, 92 + (i % 4 == 0) * 16)

    # --- такты 6–8: полный свинг
    for b in range(20, 32):
        d(b, RIDE, 96 if b % 2 else 82); d(sw(b + 0.5), RIDE, 70 if b % 2 else 0) if b % 2 else None
        d(b, PED, 84) if b % 2 else d(b, KICK, 70)
        if b % 2:
            d(b, SNARE, 74)
        if b % 4 == 2:
            d(sw(b + 0.5), SNARE, 52)
    d(20, CRASH, 100); d(20, KICK, 112); d(24, CRASH, 84)
    comp = {20.5: ("Bb3", "Eb4", "G4"), 22: ("A3", "Eb4", "G4"), 23.5: ("Bb3", "E4", "A4"), 25.5: ("Ab3", "C4", "Eb4"), 27: ("F3", "B3", "Eb4"), 28.5: ("Gb3", "C4", "F4"), 30.5: ("F3", "B3", "Eb4")}
    for b, ch in comp.items():
        for n in ch:
            P["piano"].note(sw(b) + hum(), n, 0.3, 90)
    # Крючок: восемь восьмых (МОСТОВОЙ), шесть восьмых (ТРОЛЛЬ)
    hook = ["C5", "Eb5", "F5", "Gb5", "G5", "Eb5", "Bb5", "G5"]
    answer = ["C6", "Bb5", "G5", "Gb5", "F5", "Eb5"]
    for i, n in enumerate(hook):
        last = i == 7
        for p, dv in (("tenor", 0), ("alto", -16)):
            P[p].note(sw(20 + i / 2), key(n) - (12 if p == "tenor" else 0), 0.6 if not i % 2 else 0.3, (114 if i % 2 else 104) + dv, scoop=1.5 if i in (0, 6) else 0, fall=2 if last else 0)
    for i, n in enumerate(answer):
        for p, dv in (("tenor", 0), ("alto", -16)):
            P[p].note(sw(24 + i / 2), key(n) - (12 if p == "tenor" else 0), 0.6 if not i % 2 else 0.3, (118 if i % 2 else 108) + dv, scoop=2.5 if i == 0 else 0)
    P["tenor"].note(27, "C4", 0.9, 120, scoop=2, vib=0.4)
    P["alto"].note(27, "C5", 0.9, 104, scoop=2, vib=0.4)
    for b, c, v in ((sw(22.5), AB7, 88), (sw(26.5), G7, 104), (27, C7, 120)):
        stab(b, *c, length=0.28, vel=v)
    d(27, CRASH, 90)
    # --- такт 8: фраза и вздох
    for b, n, l, v in ((28, "Eb4", 0.3, 104), (28.5, "F4", 0.3, 110), (29, "Gb4", 0.3, 108), (29.5, "G4", 0.3, 114)):
        P["tenor"].note(sw(b), n, l, v)
        P["alto"].note(sw(b), key(n) + 12, l, v - 20)
    P["tenor"].note(30, "Bb4", 1.7, 116, scoop=1, fall=12, vib=0.7)
    # --- такт 9: два удара ногой
    for b, c in ((33, AB7), (35, G7)):
        stab(b, *c, length=0.5, vel=124, fall=1.5)
        for k, v in ((KICK, 126), (TOMS[3], 120), (CRASH, 104), (SNARE, 108)):
            d(b, k, v)
        P["bass"].note(b, "Ab1" if b == 33 else "G1", 0.7, 124)
    for b, n in ((33.5, "C5"), (34, "Eb5"), (34.5, "Gb5")):
        P["tenor"].note(sw(b), key(n) - 12, 0.3, 108); P["alto"].note(sw(b), n, 0.3, 96)
    # --- такт 10: разгон и последний аккорд на ударе о песок
    for i in range(8):
        d(36 + i / 4, TOMS[i // 2], 74 + i * 7)
        P["tenor"].note(36 + i / 4, ("G4", "Ab4")[i % 2], 0.24, 88 + i * 4)
        P["alto"].note(36 + i / 4, ("Eb5", "F5")[i % 2], 0.24, 76 + i * 4)
    stab(38, *C7, length=1.7, vel=127, fall=5)
    P["tenor"].note(38, "C5", 1.7, 127, scoop=3, fall=10, vib=0.8)
    P["alto"].note(38, "Gb5", 1.7, 112, scoop=3, fall=10, vib=0.8)
    P["bass"].note(38, "C2", 1.7, 124)
    for k, v in ((KICK, 127), (SNARE, 120), (CRASH, 122), (57, 116), (TOMS[3], 118)):
        d(38, k, v)
    return parts


def band(a, lo, hi):
    return sosfilt(butter(2, [lo, hi], "band", fs=SR, output="sos"), a, axis=0).astype(np.float32)


def main(out):
    mix = np.zeros((int(LENGTH * SR), 2), np.float32)
    wet = np.zeros_like(mix)
    t = np.arange(len(mix)) / SR
    level = {"bass": 1.15, "drums": 0.95, "piano": 0.6, "tenor": 1.5, "alto": 0.62, "bari": 0.95, "tpt": 0.55, "tbn": 0.7}
    room = {"bass": 0.03, "drums": 0.14, "piano": 0.16, "tenor": 0.2, "alto": 0.24, "bari": 0.12, "tpt": 0.3, "tbn": 0.24}
    with tempfile.TemporaryDirectory() as tmp:
        for name, part in song().items():
            a = part.render(tmp)
            peak = np.abs(a).max()
            print("%-6s пик %.2f" % (name, peak))
            if name in ("tenor", "bari"):  # хрипотца: быстрая дрожь громкости и перегруз
                a = a / peak
                env = np.sqrt(sosfilt(butter(1, 12, fs=SR, output="sos"), (a ** 2).mean(1)).clip(0))
                a = a * (1 + 0.16 * env / env.max() * np.sin(2 * np.pi * 31 * t)).astype(np.float32)[:, None]
                a = np.tanh(a * 2.0) / np.tanh(2.0) * 0.8 + 0.25 * band(a, 1200, 3800)
                a *= 0.5
            mix += a * level[name]
            wet += a * level[name] * room[name]
    # небольшой клуб: затухающий шум, ранние отражения
    rng = np.random.default_rng(3)
    n = int(0.9 * SR)
    ir = rng.normal(0, 1, (n, 2)) * np.exp(-np.arange(n) / SR * 6.5)[:, None]
    ir = band(ir.astype(np.float32), 250, 6000)
    ir[: int(0.012 * SR)] = 0
    ir /= np.sqrt((ir ** 2).sum(0))
    L = len(mix) + n
    rev = np.fft.irfft(np.fft.rfft(wet, L, axis=0) * np.fft.rfft(ir, L, axis=0), L, axis=0)[: len(mix)]
    mix = mix + rev.astype(np.float32) * 1.6
    mix = sosfilt(butter(2, 55, "high", fs=SR, output="sos"), mix, axis=0)
    mix = np.tanh(mix / np.abs(mix).max() * 1.35)
    mix *= 0.89 / np.abs(mix).max()
    end = int(0.6 * SR)
    mix[-end:] *= np.linspace(1, 0, end)[:, None] ** 2
    wav = out + ".wav"
    wavfile.write(wav, SR, (mix * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "6", out], check=True)
    os.remove(wav)
    print("%s: %.2f с" % (out, LENGTH))


if __name__ == "__main__":
    main(sys.argv[1])
