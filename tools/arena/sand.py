"""Песок арены: python sand.py <папка>. Плитка 32 x 32 стада без швов: рябь от граблей, следы ног и колёс."""
import sys, math, numpy as np
from PIL import Image
out = sys.argv[1]; N = 1024; rg = np.random.default_rng(5); X, Y = np.meshgrid(np.arange(N)/N, np.arange(N)/N)
def noise(f, p=1.0):
    F = np.fft.fft2(rg.standard_normal((N, N))); k = np.hypot(np.fft.fftfreq(N)[:, None], np.fft.fftfreq(N)[None])*N; A = np.fft.ifft2(F*np.exp(-((k - f)/(f*.6))**2)).real; return (A/A.std())*p
H = noise(4)*.5 + noise(11)*.35 + noise(40)*.16 + noise(180)*.10; w = noise(3)*.10 + noise(7)*.03; M = np.clip(noise(3) + .3, 0, 1)
H += np.sin(2*math.pi*(26*Y + 3*X + w*7))*.42*M  # грабли
def stamp(cx, cy, a, l, wd, d):
    global H
    dx, dy = (X - cx + .5) % 1 - .5, (Y - cy + .5) % 1 - .5; u, v = (dx*math.cos(a) + dy*math.sin(a))/l, (-dx*math.sin(a) + dy*math.cos(a))/wd; r = np.hypot(u, v); H = H - d*np.exp(-r**4) + .45*d*np.exp(-((r - 1.35)/.28)**2)
for t in range(9):  # цепочки следов
    x, y, a = *rg.random(2), rg.random()*6.28
    for i in range(12): a += rg.normal(0, .12); x += math.cos(a)*.052; y += math.sin(a)*.052; s = (-1)**i*.013; stamp(x - math.sin(a)*s, y + math.cos(a)*s, a, .017, .0085, 1.5)
for t in range(3):  # борозды от когтей
    x, y, a = *rg.random(2), rg.random()*6.28
    for k in (-1, 0, 1): stamp(x - math.sin(a)*k*.018, y + math.cos(a)*k*.018, a, .07, .0045, 1.6)
for t in range(130): stamp(*rg.random(2), rg.random()*6.28, .003 + .003*rg.random(), .003 + .002*rg.random(), -1.4)
gx, gy = np.roll(H, -1, 1) - np.roll(H, 1, 1), np.roll(H, -1, 0) - np.roll(H, 1, 0); s = 1.1; n = np.dstack([-gx*s, gy*s, np.ones_like(H)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
lo, hi = np.array([172, 128, 80.]), np.array([238, 202, 144.]); t = np.clip(.60 + .13*H + noise(5)*.07 + (gx - gy)*.10, 0, 1)[..., None]; C = lo + (hi - lo)*t; C *= (1 + noise(300)*.022)[..., None]
Image.fromarray(np.clip(C, 0, 255).astype('uint8')).save(out + '/Sand_color.png'); Image.fromarray(((n*.5 + .5)*255).astype('uint8')).save(out + '/Sand_normal.png')
