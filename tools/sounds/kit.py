"""Слои для звуков боя: живые записи (CC0, номера Freesound в sources.json) и синтез. Всё моно, 44,1 кГц."""
import functools, os
import numpy as np
import soundfile as sf
from scipy import signal
from scipy.ndimage import maximum_filter1d, uniform_filter1d

SR = 44100
REC = os.environ.get("SOUND_REC", "/home/user/cc0/fsd")
USED = set()


def n(t):
    return max(1, int(round(t * SR)))


@functools.lru_cache(None)
def _load(name):
    x, r = sf.read(os.path.join(REC, str(name) + ".wav"), always_2d=True)
    x = x.mean(1)
    if r != SR:
        x = signal.resample_poly(x, SR, r)
    return x / (np.abs(x).max() + 1e-9)


def fade(x, a=0.002, b=0.02):
    x = x.copy()
    a, b = min(n(a), len(x)), min(n(b), len(x))
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


def speed(x, k):
    """k > 1 — быстрее и выше"""
    if abs(k - 1) < 1e-3:
        return x
    return np.interp(np.arange(0, len(x) - 1, k), np.arange(len(x)), x) if k <= 1 else signal.resample(x, max(8, int(len(x) / k)))


def band(x, lo=None, hi=None, order=2):
    if lo:
        x = signal.sosfilt(signal.butter(order, lo, "hp", fs=SR, output="sos"), x)
    if hi:
        x = signal.sosfilt(signal.butter(order, min(hi, 21000), "lp", fs=SR, output="sos"), x)
    return x


def rec(name, a=0, b=None, k=1, lo=None, hi=None, out=0.05, into=0.002, rev=False):
    """Кусок записи a..b секунд, k — скорость, lo/hi — срез низа и верха"""
    USED.add(str(name))
    x = _load(name)[n(a) if a else 0:n(b) if b else None]
    x = band(speed(x, k), lo, hi)
    if rev:
        x = x[::-1]
    x = fade(x, into, out)
    return x / (np.abs(x).max() + 1e-9)


def env(x, points):
    """Громкость по точкам (секунда, уровень)"""
    t, v = zip(*points)
    return x * np.interp(np.arange(len(x)) / SR, t, v)


def decay(x, tau):
    return x * np.exp(-np.arange(len(x)) / SR / tau)


def noise(dur, seed):
    return np.random.default_rng(seed).standard_normal(n(dur))


def whoosh(dur, freqs, peak=0.5, width=0.7, seed=1, sharp=2.2):
    """Свист воздуха: шум, у которого полоса едет по freqs, громче всего в момент peak (доля длины)"""
    x = noise(dur + 0.1, seed)
    f, t, Z = signal.stft(x, SR, nperseg=512, noverlap=448)
    k = np.clip(t / dur, 0, 1)
    c = np.exp(np.interp(k, np.linspace(0, 1, len(freqs)), np.log(freqs)))
    Z *= np.exp(-0.5 * (np.log2(np.maximum(f, 20)[:, None] / c[None, :]) / width) ** 2)
    y = signal.istft(Z, SR, nperseg=512, noverlap=448)[1][:n(dur)]
    k = np.arange(len(y)) / len(y)
    a = np.where(k < peak, (k / peak) ** sharp, np.clip((1 - k) / (1 - peak), 0, 1) ** sharp)
    y = y * a
    return y / (np.abs(y).max() + 1e-9)


def ring(base, dur, ratios=(1, 2.76, 5.40, 8.93, 13.34), tau=0.25, seed=1, bright=0.7):
    """Звон металла или стекла: негармоничные обертоны, у каждого пара близнецов для биения"""
    r = np.random.default_rng(seed)
    t = np.arange(n(dur)) / SR
    y = np.zeros_like(t)
    for i, q in enumerate(ratios):
        f = base * q
        if f > 17000:
            break
        for d in (1, 1 + r.uniform(0.0015, 0.006)):
            y += bright ** i * np.exp(-t / (tau / (1 + 0.45 * i))) * np.sin(2 * np.pi * f * d * t + r.uniform(0, 6.28))
    return fade(y / np.abs(y).max(), 0.001, 0.03)


GLASS = (1, 2.32, 4.25, 6.63, 9.38)


def thump(f0, f1, dur, drop=0.04, tau=0.12, drive=2.0):
    """Низкий толчок: тон падает с f0 до f1. Насыщение даёт обертоны, чтобы удар слышал и динамик телефона"""
    t = np.arange(n(dur)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / drop)
    y = np.tanh(drive * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau))
    return fade(y, 0.001, 0.03)


def tone(freqs, dur, shape="saw", vib=0.0, rate=5, glide=None, seed=1, cut=None):
    """Аккорд из чуть расстроенных голосов"""
    r = np.random.default_rng(seed)
    t = np.arange(n(dur)) / SR
    g = np.ones_like(t) if glide is None else np.exp(np.interp(t / dur, np.linspace(0, 1, len(glide)), np.log(glide)))
    y = np.zeros_like(t)
    for f in freqs:
        for d in (0.994, 1, 1.007):
            p = np.cumsum(f * d * g * (1 + vib * np.sin(2 * np.pi * rate * t + r.uniform(0, 6)))) / SR + r.uniform()
            y += signal.sawtooth(2 * np.pi * p) if shape == "saw" else np.sin(2 * np.pi * p)
    if cut:
        y = band(y, None, cut, 3)
    return y / (np.abs(y).max() + 1e-9)


def sparkle(dur, notes, count, seed=1, tau=0.12, late=1.0):
    """Россыпь стеклянных искр. late > 1 — гуще в начале"""
    r = np.random.default_rng(seed)
    y = np.zeros(n(dur + 0.6))
    for _ in range(count):
        at = dur * r.uniform() ** late
        f = r.choice(notes) * r.choice([1, 2, 2, 4])
        if f > 11000:
            f /= 2
        b = ring(f, 0.5, GLASS[:3], tau * r.uniform(0.5, 1.4), int(r.integers(1e6)), 0.4) * r.uniform(0.3, 1)
        i = n(at)
        y[i:i + len(b)] += b[:len(y) - i]
    return y / (np.abs(y).max() + 1e-9)


def crackle(dur, rate, seed=1, lo=1500, hi=9000, bend=None):
    """Электрический треск: редкие щелчки через полосу"""
    r = np.random.default_rng(seed)
    k = n(dur)
    p = rate / SR * (np.ones(k) if bend is None else np.interp(np.linspace(0, 1, k), np.linspace(0, 1, len(bend)), bend))
    x = (r.uniform(size=k) < p) * r.normal(size=k) * r.uniform(0.2, 1, k)
    x = np.convolve(x, np.exp(-np.arange(n(0.004)) / SR / 0.0008) * r.normal(size=n(0.004)))[:k]
    x = band(x, lo, hi)
    return x / (np.abs(x).max() + 1e-9)


def room(x, t60=0.8, mix=0.25, bright=5000, pre=0.012, seed=7):
    """Хвост зала"""
    ir = noise(t60 * 1.1, seed) * 10 ** (-3 * np.arange(n(t60 * 1.1)) / SR / t60)
    ir = band(ir, 180, bright, 1)
    ir = np.concatenate([np.zeros(n(pre)), ir])
    ir /= np.sqrt((ir ** 2).sum())
    wet = signal.fftconvolve(x, ir)
    out = wet * mix
    out[:len(x)] += x
    return out


def grit(x, drive):
    return np.tanh(x * drive) / np.tanh(drive)


def flutter(x, rate, depth, seed=0):
    t = np.arange(len(x)) / SR
    return x * (1 - depth * (0.5 + 0.5 * np.sin(2 * np.pi * rate * t + seed)))


def mix(*layers, tail=0.03):
    """layers: (момент, громкость, звук) — или с "peak" в конце: момент относится к пику слоя, а не к началу"""
    put = []
    for q in layers:
        at, gain, x = q[:3]
        i = n(at) if at > 0 else 0
        if len(q) > 3:
            i = int(at * SR) - int(np.abs(x).argmax())
            if i < 0:
                x, i = fade(x[-i:], 0.002, 0.005), 0
        put.append((i, gain * x))
    y = np.zeros(max(i + len(x) for i, x in put))
    for i, x in put:
        y[i:i + len(x)] += x
    return fade(y, 0.0005, tail)


def loud(x):
    """Громкость самого громкого куска в 0,1 с, дБ, с поправкой на слух (грубо: K-фильтр)"""
    y = signal.sosfilt(signal.butter(2, 100, "hp", fs=SR, output="sos"), x)
    y = y + 0.6 * band(y, 1800)
    w = n(0.1)
    p = np.convolve(y ** 2, np.ones(w) / w, "full")
    return 10 * np.log10(p.max() + 1e-12)


EDGES = (20, 120, 400, 1500, 5000, 20000)


def shares(x):
    """Доли энергии по полосам: низ, тело, середина, чёткость, воздух"""
    p, f = np.abs(np.fft.rfft(x)) ** 2, np.fft.rfftfreq(len(x), 1 / SR)
    q = np.array([p[(f >= a) & (f < b)].sum() for a, b in zip(EDGES, EDGES[1:])]) + 1e-12
    return q / q.sum()


def balance(x, want, limit=10):
    """Подтягивает баланс полос к want (доли в процентах) плавной кривой, не больше limit дБ на полосу.
    Без этого слои с низом глушат верх, и на телефоне от удара остаётся глухой стук."""
    want = np.array(want) / sum(want)
    total = np.zeros(5)
    mid = np.log(np.sqrt(np.array(EDGES[:-1]) * np.array(EDGES[1:])))
    pad = n(0.4)
    src = np.concatenate([np.zeros(pad), x, np.zeros(pad)])
    y = src
    for _ in range(4):
        step = 10 * np.log10(want / shares(y))
        total = np.clip(total + 0.7 * (step - np.median(step)), -limit, limit)
        f = np.maximum(np.fft.rfftfreq(len(src), 1 / SR), 20)
        y = np.fft.irfft(np.fft.rfft(src) * 10 ** (np.interp(np.log(f), mid, total) / 20), len(src))
    return fade(y[pad:pad + len(x)], 0.0005, 0.03)


def master(x, level, drive=1.4, want=None):
    """Склейка слоёв лёгким насыщением, срез лишнего низа, хвост тишины, громкость под level"""
    x = band(x, 38)
    if want:
        x = balance(x, want)
    x = x / (np.abs(x).max() + 1e-9)
    x = grit(x, drive)
    quiet = np.where(np.abs(x) > 0.006)[0]
    x = fade(x[:quiet[-1] + 1], 0.0005, 0.06)
    x *= 10 ** ((level - loud(x)) / 20)
    # ограничитель: прижимает пики на миллисекунды вокруг них, остальное не трогает
    top = maximum_filter1d(np.abs(x), n(0.004))
    g = uniform_filter1d(np.minimum(1, 0.94 / np.maximum(top, 1e-9)), n(0.004))
    return np.clip(x * g, -0.98, 0.98)


def choir(freqs, dur, glide=None, seed=1, vowel=(420, 780, 2300)):
    """Призрачный хор: пила через три резонанса гласной"""
    x = tone(freqs, dur, "saw", 0.006, 5.2, glide, seed) + 0.25 * noise(dur, seed)[:n(dur)]
    y = sum(g * signal.sosfilt(signal.butter(2, (f * 0.86, f * 1.16), "bp", fs=SR, output="sos"), x) for f, g in zip(vowel, (1, 0.7, 0.3)))
    return y / (np.abs(y).max() + 1e-9)


def bubbles(dur, count, lo=300, hi=1100, seed=1):
    r = np.random.default_rng(seed)
    y = np.zeros(n(dur + 0.2))
    for _ in range(count):
        d = r.uniform(0.025, 0.07)
        t = np.arange(n(d)) / SR
        f = np.exp(r.uniform(np.log(lo), np.log(hi)))
        b = np.sin(2 * np.pi * (f * t + f * 5 * t * t)) * np.sin(np.pi * t / d) ** 0.6 * r.uniform(0.3, 1)
        i = n(r.uniform(0, dur))
        y[i:i + len(b)] += b[:len(y) - i]
    return y / np.abs(y).max()
