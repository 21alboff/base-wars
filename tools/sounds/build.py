import os, sys, time
from recipes import *
out = sys.argv[1]; only = sys.argv[2:]
os.makedirs(out, exist_ok=True)
for name, (level, drive, f) in SOUNDS.items():
    if only and not any(name.startswith(o) for o in only): continue
    x = master(lit(name), level, drive, tint(name))
    sf.write(os.path.join(out, name + ".wav"), x.astype(np.float32), SR, subtype="PCM_16")
    S = np.abs(np.fft.rfft(x)) ** 2; q = np.fft.rfftfreq(len(x), 1 / SR); t = S.sum()
    print("%-16s %.2fs loud %.1f (want %.1f) peak %.2f@%.3f start %.2f bands %s" % (name, len(x) / SR, loud(x), level, abs(x).max(), abs(x).argmax() / SR, abs(x[:50]).max(),
        " ".join("%2d" % (100 * S[(q >= a) & (q < b)].sum() / t) for a, b in ((0, 120), (120, 400), (400, 1500), (1500, 5000), (5000, 22050)))))
print(len(USED), "записей")
