"""Кладёт звуки на показы способностей: время каждого звука взято из того же показа."""
import os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np, soundfile as sf
SR = 44100
out, films, dst = sys.argv[1:4]
os.makedirs(dst, exist_ok=True)
S = {f[:-4]: sf.read(os.path.join(out, f))[0] for f in os.listdir(out)}
BLOWS = (0.4, 1.02, 1.64)


def blows(cls, at):
    """серия автоатак: взмах начинается до касания, касание на +0,12"""
    c = []
    for i, t in enumerate(at):
        k = i % 3 + 1
        if cls == "Mage":
            c += [(t + 0.09, "MageCast%d" % k), (t + 0.22, "MageHit%d" % k)]
        else:
            peak = {"Rogue": 0.09, "Necro": 0.145}[cls] + 0.035 * (k == 3)
            c += [(t + 0.11 - peak, cls + "Swing%d" % k), (t + 0.12, cls + "Hit%d" % k)]
    return c


C = {
    "strike.mage": blows("Mage", BLOWS + tuple(t + 2.8 for t in BLOWS)), "strike.rogue": blows("Rogue", BLOWS + tuple(t + 2.8 for t in BLOWS)), "strike.necro": blows("Necro", BLOWS + tuple(t + 2.8 for t in BLOWS)),
    "mage.Q.A": [(0.6, "MageBlink")],
    "mage.Q.B": [(0.4, "MageShield"), (3.10, "MageShieldBreak")],
    "mage.W.A": [(0.5, "MageVortex")],
    "mage.W.B": [(0.6, "MageArrow")],
    "mage.W.C": [(0.3, "MageEclipse")] + [(1.2 + s * 1.35 + i * 0.2, "MageOrb%d" % (i % 2 + 1)) for s in (0, 1) for i in (1, 2, 3)],
    "mage.R.A": [(0.4, "MageClones")] + blows("Mage", (1.5, 2.1)) + [(b + 0.09 + 0.12 * i, "MageCast%d" % (i % 2 + 1), 0.6) for b in (1.5, 2.1) for i in (1, 2, 3)]
        + [(2.9, "MageArrow")] + [(2.9 + 0.12 * i, "MageArrow", 0.5) for i in (1, 2, 3)] + [(4.45, "MageCloneEnd")],
    "rogue.Q.A": [(0.5, "RogueDash"), (1.7, "RogueDash")],
    "rogue.Q.B": [(0.45, "RogueSmoke")],
    "rogue.W.A": [(0.2, "RoguePoison")] + blows("Rogue", (1.05, 1.47, 1.89)),
    "rogue.W.B": [(0.55, "RogueSweep")],
    "rogue.W.C": [(0.4, "RogueMark")] + blows("Rogue", (1.7, 2.2, 2.7)),
    "necro.Q.A": [(0.5, "NecroWall")],
    "necro.Q.B": [(0.5, "NecroGrasp"), (2.3, "NecroGraspEnd")],
    "necro.W.A": [(0.4, "NecroRaiseCast"), (0.6, "NecroRaise1"), (0.72, "NecroRaise2")],
    "necro.W.B": [(0.4, "NecroRaiseCast")] + [(0.75 + i * 0.4 - 0.26, "NecroDrain%d" % (i % 3 + 1)) for i in range(6)],
    "necro.W.C": [(1.1, "NecroArmy"), (1.65, "NecroRaise1", 0.7), (1.77, "NecroRaise2", 0.7)],
    "arumagus": [(0.3, "ArumagusGather"), (0.91, "ArumagusGrow", 0.8), (1.5, "ArumagusLand")] + [(2.11 + i * 0.34, "ArumagusStep%d" % (i % 2 + 1)) for i in range(4)]
        + [(3.4, "ArumagusBeam"), (5.4, "ArumagusNova"), (6.25, "ArumagusDrain"), (8.1, "ArumagusBoom")],
    "tanets-teney": [(0.4, "DanceStart")] + [(0.7 + (i - 1) * 0.26 - 0.06, "DanceHit%d" % ((i - 1) % 4 + 1), 0.75 + 0.035 * i) for i in range(1, 9)] + [(2.78 - 0.12, "DanceEnd")],
    "kostyanoy-ispolin": [(0.75, "GiantSummon"), (2.77, "GiantRoar")] + [(t, "GiantStep%d" % (i % 2 + 1)) for i, t in enumerate((3.6, 4.1, 4.6))]
        + [(6.03, "GiantSlam"), (7.55, "GiantSweep"), (9.45, "GiantSink")],
}


# где лежит показ: ролик, начало, длина (секунды)
FILMS = {}
for film, scenes in {
    "sposobnosti-mag": (("strike.mage", 5.6), ("mage.Q.A", 3), ("mage.Q.B", 3.6), ("mage.W.A", 3.4), ("mage.W.B", 3), ("mage.W.C", 4.4), ("mage.R.A", 4.8)),
    "sposobnosti-lihodey": (("strike.rogue", 5.6), ("rogue.Q.A", 3.4), ("rogue.Q.B", 4), ("rogue.W.A", 4), ("rogue.W.B", 3.2), ("rogue.W.C", 4)),
    "sposobnosti-povelitel-mertvyh": (("strike.necro", 5.6), ("necro.Q.A", 3.8), ("necro.Q.B", 3.4), ("necro.W.A", 4.2), ("necro.W.B", 3.8), ("necro.W.C", 4.6)),
    "ultimeyty-mogilnoe-plamya": (("tanets-teney", 4.4), ("kostyanoy-ispolin", 10.9), ("arumagus", 9.9)),
}.items():
    at = 0
    for tag, dur in scenes:
        FILMS[tag] = (film, at, dur)
        at = round(at + dur, 3)


def track(cues, total):
    y = np.zeros(int(SR * (total + 8)))
    for at, name, *g in cues:
        i = round(at * SR); y[i:i + len(S[name])] += S[name] * (g[0] if g else 1)
    y = y[:int(total * SR)]
    y[-3000:] *= np.linspace(1, 0, 3000)
    return np.where(np.abs(y) > 0.8, np.sign(y) * (0.8 + 0.18 * np.tanh((np.abs(y) - 0.8) / 0.18)), y)


def mux(args, y, name):
    w = "/tmp/clip-%s.wav" % name
    sf.write(w, y, SR)
    subprocess.check_call(["ffmpeg", "-v", "error", "-y", *args, "-i", w, "-map", "0:v", "-map", "1:a", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", *extra[name], os.path.join(dst, name + ".mp4")])
    os.remove(w)


def make(tag):
    """один показ: вырезан из ролика, последний кадр ждёт, пока звук дотает"""
    film, start, dur = FILMS[tag]
    last = max(at + len(S[name]) / SR for at, name, *_ in C[tag])
    total = max(dur, min(last, dur + 1.6))
    extra[tag] = ["-vf", "tpad=stop_mode=clone:stop_duration=%.3f" % (total - dur + 0.1), "-t", "%.3f" % total, "-c:v", "libx264", "-crf", "23", "-pix_fmt", "yuv420p"]
    mux(["-ss", str(start), "-t", str(dur), "-i", os.path.join(films, film + ".mp4")], track(C[tag], total), tag)
    return "%-18s %.2f" % (tag, total)


def whole(film):
    """целый ролик со звуком, картинка не перекодируется"""
    cues = [(start + q[0], *q[1:]) for tag, (f, start, _) in FILMS.items() if f == film for q in C[tag]]
    extra[film] = ["-c:v", "copy"]
    mux(["-i", os.path.join(films, film + ".mp4")], track(cues, sum(d for f, _, d in FILMS.values() if f == film)), film)
    return film


extra = {}
with ThreadPoolExecutor(3) as p:
    for r in p.map(whole, {f for f, _, _ in FILMS.values()}): print(r)
    for r in p.map(make, C): print(r)
