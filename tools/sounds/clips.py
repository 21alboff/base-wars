"""Кладёт звуки на показы способностей: время каждого звука взято из того же показа."""
import os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np, soundfile as sf
SR = 44100
out, films, ult, dst = sys.argv[1:5]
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
    "strike.mage": blows("Mage", BLOWS), "strike.rogue": blows("Rogue", BLOWS), "strike.necro": blows("Necro", BLOWS),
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
    "necro.Q.B": [(0.5, "NecroGrasp")],
    "necro.W.A": [(0.4, "NecroRaiseCast"), (0.6, "NecroRaise1"), (0.72, "NecroRaise2")],
    "necro.W.B": [(0.4, "NecroRaiseCast")] + [(0.75 + i * 0.4 - 0.26, "NecroDrain%d" % (i % 3 + 1)) for i in range(6)],
    "necro.W.C": [(1.1, "NecroArmy"), (1.65, "NecroRaise1", 0.7), (1.77, "NecroRaise2", 0.7)],
    "arumagus": [(0.3, "ArumagusGather"), (0.91, "ArumagusGrow", 0.8), (1.5, "ArumagusLand")] + [(2.11 + i * 0.34, "ArumagusStep%d" % (i % 2 + 1)) for i in range(4)]
        + [(3.4, "ArumagusBeam"), (5.4, "ArumagusNova"), (6.25, "ArumagusDrain"), (8.1, "ArumagusBoom")],
    "tanets-teney": [(0.4, "DanceStart")] + [(0.7 + (i - 1) * 0.26 - 0.06, "DanceHit%d" % ((i - 1) % 4 + 1), 0.75 + 0.035 * i) for i in range(1, 9)] + [(2.78 - 0.12, "DanceEnd")],
    "kostyanoy-ispolin": [(0.75, "GiantSummon"), (2.77, "GiantRoar")] + [(t, "GiantStep%d" % (i % 2 + 1)) for i, t in enumerate((3.6, 4.1, 4.6))]
        + [(6.03, "GiantSlam"), (7.55, "GiantSweep"), (9.45, "GiantSink")],
}


def make(tag):
    src = os.path.join(ult, tag + ".mp4") if "." not in tag else None
    if src:
        dur = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", src]))
        if tag == "tanets-teney": dur = 4.4 # дальше в ролике замедленный повтор
    else:
        dur = len([f for f in os.listdir(os.path.join(films, tag)) if f.endswith(".jpg")]) / 24
    last = max(at + len(S[name]) / SR for at, name, *_ in C[tag])
    total = max(dur, min(last, dur + 1.6))                        # последний кадр ждёт, пока звук дотает
    y = np.zeros(int(SR * (total + 6)))
    for at, name, *g in C[tag]:
        i = round(at * SR); y[i:i + len(S[name])] += S[name] * (g[0] if g else 1)
    y = y[:int(total * SR)]
    y[-2000:] *= np.linspace(1, 0, 2000)
    over = np.abs(y).max()
    y = np.where(np.abs(y) > 0.8, np.sign(y) * (0.8 + 0.18 * np.tanh((np.abs(y) - 0.8) / 0.18)), y)
    w = "/tmp/clip-%s.wav" % tag
    sf.write(w, y, SR)
    v = ["-t", str(dur), "-i", src] if src else ["-framerate", "24", "-start_number", str(min(int(f[:-4]) for f in os.listdir(os.path.join(films, tag)) if f.endswith(".jpg"))), "-i", os.path.join(films, tag, "%03d.jpg")]
    subprocess.check_call(["ffmpeg", "-v", "error", "-y", *v, "-i", w, "-map", "0:v", "-map", "1:a", "-vf", "scale=960:-2:flags=lanczos,tpad=stop_mode=clone:stop_duration=%.3f" % (total - dur + 0.05),
        "-t", "%.3f" % total, "-c:v", "libx264", "-crf", "24", "-preset", "medium", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", os.path.join(dst, tag + ".mp4")])
    os.remove(w)
    return "%-18s %.2fs кадры %.2f пик до ограничения %.2f" % (tag, total, dur, over)


with ThreadPoolExecutor(3) as p:
    for r in p.map(make, C): print(r)
