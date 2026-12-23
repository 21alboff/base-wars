"""Огр-оружейник подземелья: python ogre_smith.py <папка вывода> <размер текстуры> [draft]
Голова та же, что у огров-охранников; вместо смокинга голый торс, кожаный фартук, перевязь и наручи.
Смотрит в +y (glTF -Z), ноги на z = 0. Кости: Hips, Spine, Head, Jaw, Right/LeftLid, Right/LeftEar, Right/LeftArm, Right/LeftForeArm, Right/LeftLeg."""
from sculpt import *
B = True; NAME = 'Ogre_Smith'
SK, SK2, SKD = (A3(196,142,108), A3(216,166,130), A3(150,98,74)) if B else (A3(214,160,116), A3(232,186,142), A3(168,114,80))
JK, JK2, SAT, SAT2 = (A3(112,30,50), A3(84,20,38), A3(44,34,42), A3(62,50,58)) if B else (A3(46,48,58), A3(34,35,44), A3(26,112,90), A3(38,140,112))
TR, TR2 = A3(44,44,54), A3(32,32,40); BLU, BLU2 = A3(44,92,196), A3(28,62,146); HORN = A3(226,206,164); STUB = A3(132,112,104)
EYE = {1: A3(.33, 1.13, 7.98), -1: A3(-.33, 1.13, 7.98)}; ER = .19
BONES = {'Hips': (None, (0, 0, 2.6)), 'Spine': ('Hips', (0, 0, 2.9)), 'Head': ('Spine', (0, .2, 6.75)), 'Jaw': ('Head', (0, .4, 7.35)), 'RightLid': ('Head', tuple(EYE[1])), 'LeftLid': ('Head', tuple(EYE[-1])), 'RightEar': ('Head', (.78, .35, 7.75)), 'LeftEar': ('Head', (-.78, .35, 7.75)),
         'RightArm': ('Spine', (2.0, 0, 5.95)), 'RightForeArm': ('RightArm', (2.66, -.1, 4.4)), 'LeftArm': ('Spine', (-2.0, 0, 5.95)), 'LeftForeArm': ('LeftArm', (-2.66, -.1, 4.4)), 'RightLeg': ('Hips', (.9, 0, 2.6)), 'LeftLeg': ('Hips', (-.9, 0, 2.6))}
def shade(V, C, a=.05, s=3.2): return C * (1 + a*noise3(V, s))[:, None]
def put(C, q, col): C[q] = col
# ---------- голова
head = Blob().add(ell((0, .4, 7.95), (.78, .8, .84)), SK).add(ell((0, .85, 7.6), (.7, .6, .36)), SK, .2).add(cone((0, .1, 6.3), (0, .32, 7.4), .92, .7), SK, .2).add(cone((-.42, -.3, 7.12), (.42, -.3, 7.12), .2, .2), SK, .08).add(cone((-.4, -.42, 6.78), (.4, -.42, 6.78), .22, .22), SK, .08)
for s in (-1, 1): head.add(ell((s*.45, 1.05, 7.62), (.27, .27, .22)), SK2, .12).add(cone((s*.68, .92, 8.2), (s*.12, 1.2, 8.12), .15, .17), SK, .1).sub(ell((s*.33, 1.34, 7.97), (.21, .24, .17)), .07, SKD)
head.add(cone((0, 1.1, 8.1), (0, 1.42, 7.82), .13, .17), SK, .1).add(ell((0, 1.5, 7.72), (.25, .22, .19)), SK2, .08)
for s in (-1, 1): head.add(ell((s*.22, 1.36, 7.66), (.15, .17, .13)), SK2, .07).sub(ell((s*.17, 1.52, 7.56), (.065, .1, .06)), .03, SKD)
head.add(cone((-.42, 1.25, 7.47), (0, 1.42, 7.5), .1, .11), SK2, .08).add(cone((.42, 1.25, 7.47), (0, 1.42, 7.5), .1, .11), SK2, .08).add(tor((0, 1.02, 8.52), (0, .5, 1), .2, .09), SK, .1)
for x, y, z, r in ((.62, .95, 7.75, .05), (-.5, 1.22, 7.72, .045), (-.45, .7, 8.62, .05)): head.add(ell((x, y, z), (r, r, r)), SK2, .04)
if B: head.sub(cone((-.62, 1.02, 8.42), (-.5, 1.33, 7.5), .045, .035), .05, SKD)  # шрам через бровь
def headf(p):
    d, c = head(p); x, y, z = p[..., 0], p[..., 1], p[..., 2]; w = np.exp(-((z - 8.38)/.13)**2) * np.sin(z*44 + np.cos(x*4)) * .014 * (y > .6); w = w + np.exp(-((z - 7.0)/.2)**2) * np.sin(z*34) * .02 * (y < .3); return np.maximum(d + w, -np.maximum(np.maximum(z - 7.44, 7.1 - z), .55 - y)), c
def headp(V, C):
    x, y, z = V.T; C = shade(V, C); n = np.exp(-((y - 1.6)/.3)**2 - (x/.45)**2 - ((z - 7.7)/.25)**2)[:, None]*.35; C = C*(1-n) + A3(206,104,84)*n; e = (np.exp(-((np.abs(x) - .33)/.27)**2 - ((z - 7.95)/.19)**2)*(y > .9)*.45)[:, None]; C = C*(1-e) + A3(132,84,72)*e; sp = noise3(V, 7, 2) > 1.0; C[sp] = C[sp]*.9
    st = ((z < 7.55) & (y < .9) & (z > 6.9) & (noise3(V, 24) > -.2)); C[st] = C[st]*.94
    if B:
        a = np.abs(x + .33 - .02*np.sin(z*9)); C[(a < .1 + .05*np.sin(z*3)) & (z > 8.3) & (y < 1.0)] = BLU; C[(np.abs(x + .62) < .045) & (z > 8.15) & (y < .8)] = BLU
    return C
g = Group('Head'); layer(g, headf, (-1.05, -1.0, 6.2), (1.05, 1.95, 8.95), 820, .03, paint=headp, dens=1.5)
hp0, hp1, hp2 = A3(0, 1.0, 8.45), A3(0, 1.22, 8.86), A3(0, 1.22, 9.34); hr = U(cone(hp0, hp1, .25, .165), cone(hp1, hp2, .165, .03))
hornf = (lambda p: np.maximum(hr(p), p[..., 2] - 8.93 - .07*np.sin(p[..., 0]*30) - .05*np.cos(p[..., 1]*37))) if B else hr
layer(g, solid(hornf, HORN), (-.35, .65, 8.3), (.35, 1.6, 9.45), 90, .018, paint=lambda V, C: C * (.8 + .2*np.clip((V[:, 2] - 8.4)/.6, 0, 1) + .1*np.sin(V[:, 2]*46))[:, None], dens=1.3)
if B: layer(g, solid(tor((0, 1.13, 8.7), (0, .5, 1), .19, .045), GOLDC), (-.35, .75, 8.45), (.35, 1.5, 8.95), 40, .016, 'gold')
for s in (-1, 1):
    for i in range(1): layer(g, lambda p, s=s: (lambda b: (b(p)[0] + .012*np.sin(p[..., 0]*40), b(p)[1]))(Blob().add(cone((s*.13, 1.33, 8.14), (s*.42, 1.24, 8.24), .075, .085), STUB*.62).add(cone((s*.42, 1.24, 8.24), (s*.72, 1.0, 8.17), .085, .04), STUB*.62, .04)), (min(s*.02, s*.85), .85, 8.0), (max(s*.02, s*.85), 1.5, 8.4), 70, .018, paint=lambda V, C: C * (1 + .12*np.sin(V[:, 0]*46))[:, None])
layer(g, solid(ell((0, .85, 7.3), (.56, .52, .3)), (96,30,34)), (-.65, .2, 6.9), (.65, 1.45, 7.65), 40, .035)
def eyep(sx):
    d0 = A3(-.05*sx, 1, -.02); d0 /= np.linalg.norm(d0)
    def f(V, C): q = V - EYE[sx]; q = q/np.linalg.norm(q, axis=1, keepdims=True); a = np.degrees(np.arccos(np.clip(q @ d0, -1, 1))); C[:] = A3(246,236,214); C[a < 36] = A3(70,46,30); C[a < 31] = A3(94,142,190) if not B else A3(170,112,52); C[a < 22] = A3(132,182,220) if not B else A3(206,150,76); C[a < 14] = A3(24,20,24); C[((q - A3(.2, .92, .28))**2).sum(1) < .016] = A3(255,255,255); return C
    return f
for s in (-1, 1): e = EYE[s]; layer(g, solid(ell(e, (ER, ER, ER)), WHITE), e - .23, e + .23, 76, .011, 'cloth', eyep(s), 3.0)
# ---------- челюсть с клыками
jaw = Blob().add(ell((0, .72, 7.08), (.76, .72, .36)), SK).add(ell((0, 1.28, 6.98), (.44, .32, .3)), SK2, .15).add(cone((-.5, 1.18, 7.28), (0, 1.44, 7.24), .1, .12), SK2, .08).add(cone((.5, 1.18, 7.28), (0, 1.44, 7.24), .1, .12), SK2, .08).sub(ell((0, .9, 7.42), (.44, .42, .16)), .05, SKD).sub(ell((0, 1.62, 6.94), (.05, .08, .1)), .06)
def jawp(V, C): x, y, z = V.T; C = shade(V, C); q = (z < 7.2) & (noise3(V, 21) + .6*noise3(V, 33, 2) > -.1); C[q] = C[q]*.66 + STUB*.34; return C
g = Group('Jaw'); layer(g, jaw, (-.95, -.15, 6.55), (.95, 1.85, 7.55), 280, .028, paint=jawp, dens=1.4)
for s in (-1, 1):
    tl = .3 if not (B and s < 0) else .22; t0 = A3(s*.36, 1.28, 7.26); t1 = t0 + A3(s*.07, .1, tl*.6); t2 = t1 + A3(s*.02, .0, tl*.55); col = GOLDC if B and s < 0 else BONE_
    layer(g, solid(U(cone(t0, t1, .125, .1), cone(t1, t2, .1, .03)), col), np.minimum(t0, t2) - .16, np.maximum(t0, t2) + .16, 56, .013, 'gold' if B and s < 0 else 'cloth', dens=1.3)
for x in (-.17, -.03, .12): layer(g, solid(ell((x, 1.31, 7.36), (.065, .055, .08)), BONE_), (x-.09, 1.2, 7.25), (x+.09, 1.4, 7.47), 10, .02)
for sd, s in (('Right', 1), ('Left', -1)):
    c = EYE[s]; nl = A3(0, -math.sin(.42), math.cos(.42)); g = Group(sd + 'Lid'); k = ER/.29
    layer(g, solid(lambda p, c=c: np.maximum(np.linalg.norm(p - c, axis=-1) - .345*k, -((p - c) @ nl)), SK*.86), c - .3, c + .3, 84, .013, paint=lambda V, C: shade(V, C, .06, 6), low_=lidmesh(c, nl, ER))
    fl = A3(1, .5, 1); g = Group(sd + 'Ear'); ear = Blob().add(cone((s*.7, .32, 7.72), (s*1.0, .22, 7.8), .2, .24, fl), SK, .08).add(cone((s*1.0, .22, 7.8), (s*1.3, .08, 8.02), .22, .05, fl), SK, .08).sub(cone((s*.92, .36, 7.8), (s*1.18, .23, 7.93), .12, .04, fl), .05, PINK)
    layer(g, ear, (min(s*.55, s*1.4), -.15, 7.4), (max(s*.55, s*1.4), .55, 8.2), 130, .02, paint=lambda V, C: shade(V, C), dens=1.1)
    if B and s > 0: layer(g, solid(tor((s*1.02, .22, 7.5), (1, .2, 0), .13, .035), GOLDC), (.9, 0, 7.3), (1.15, .45, 7.7), 30, .014, 'gold')
# ---------- туловище: голый живот, перевязь, фартук
L1, L2, L3 = A3(134,84,50), A3(92,56,36), A3(172,116,70); IR_ = A3(120,122,130); BRZ_ = A3(206,152,78)
torso = Blob().add(ell((0, .62, 4.2), (1.98, 1.92, 1.72)), SK).add(ell((0, .12, 5.6), (1.9, 1.34, 1.15)), SK, .5).add(cone((-1.3, -.05, 6.0), (1.3, -.05, 6.0), .7, .7), SK, .3).add(cone((-.2, -.15, 6.55), (-1.6, -.05, 6.0), .5, .6), SK, .2).add(cone((.2, -.15, 6.55), (1.6, -.05, 6.0), .5, .6), SK, .2).add(ell((0, .05, 3.1), (1.72, 1.35, .7)), SK, .4)
for s in (-1, 1): torso.add(ell((s*.85, 1.05, 5.55), (.95, .6, .62)), SK2, .16).add(ell((s*.95, 1.62, 5.35), (.11, .08, .11)), SKD, .03)
bd = lambda p: torso(p)[0]
def torp(V, C):
    x, y, z = V.T; C = shade(V, C); sp = noise3(V, 6, 2) > 1.05; C[sp] = C[sp]*.9; h = np.exp(-(x/.5)**2 - ((z - 5.4)/.5)**2)*(y > 1)*(noise3(V, 17) > .2); C[h > .35] = C[h > .35]*.72
    for x0, z0, a, l in ((-1.1, 4.7, .6, .5), (-.95, 4.55, .6, .4), (1.3, 5.9, -.8, .45)): u = (x-x0)*np.cos(a) + (z-z0)*np.sin(a); w = -(x-x0)*np.sin(a) + (z-z0)*np.cos(a); q = (np.abs(w) < .035) & (np.abs(u) < l) & (y > 0); C[q] = A3(236,176,150)
    t = (np.abs(np.abs(x) - 1.35) < .3) & (z > 5.9) & (np.sin(z*22 + np.abs(x)*9) > .15); C[t] = BLU; return C
g = Group('Spine'); layer(g, torso, (-2.4, -1.7, 2.3), (2.4, 2.75, 7.2), 620, .045, paint=torp)
wx = lambda z: np.where(z > 3.9, .75 + .28*np.clip(5.4 - z, 0, 1.5), 1.5)
def aprf(p): x, y, z = np.abs(p[..., 0]), p[..., 1], p[..., 2]; b = np.minimum(bd(p), cone((0, .75, 3.6), (0, .55, .9), 1.72, 1.75)(p)); return np.maximum(np.maximum(b - .16, .02 - b), np.maximum(x - wx(z), np.maximum(.1 - y, np.maximum(1.25 + .12*np.sin(p[..., 0]*7) - z, z - 5.55))))
def aprp(V, C):
    x, z = np.abs(V[:, 0]), V[:, 2]; C = shade(V, C, .11, 3); e = (wx(z) - x < .1) | (z > 5.42); C[e] = L2; e = (np.abs(wx(z) - x - .17) < .025) & (np.sin(z*30) > 0); C[e] = L3; q = (np.abs(z - 2.6) < .5) & (x < .75); C[q & ((np.abs(np.abs(z - 2.6) - .47) < .03) | (np.abs(x - .72) < .03))] = L3; b = noise3(V, 4.4, 7) > .95; C[b] = C[b]*.6; return C
layer(g, solid(aprf, L1), (-1.75, 0, 1.0), (1.75, 2.95, 5.7), 420, .036, paint=aprp, dens=1.1)
bel = lambda p: np.maximum(np.maximum(bd(p) - .36, .02 - bd(p)), np.abs(p[..., 2] - 3.35 + .1*p[..., 1]) - .27)
layer(g, solid(bel, L2), (-2.4, -1.8, 2.7), (2.4, 2.95, 3.9), 170, .042, paint=lambda V, C: np.where((np.sin(np.arctan2(V[:, 0], V[:, 1])*22) > .9)[:, None], BRZ_, shade(V, C, .08)))
bc = A3(0, 2.62, 3.08); layer(g, solid(lambda p: np.maximum(np.abs(np.maximum(np.abs(p[..., 0]) - .5, np.abs(p[..., 2] - 3.2) - .38)) - .1, np.abs(p[..., 1] - 2.74) - .1), BRZ_), (-.75, 2.5, 2.6), (.75, 3.0, 3.8), 60, .024, 'gold')
def strapf(p): x, z = p[..., 0], p[..., 2]; b = bd(p); u = (x*.72 + (z - 5.2)*.69)*1.0; return np.maximum(np.maximum(b - .14, .01 - b), np.maximum(np.abs(x*.69 - (z - 5.35)*.72 + .15) - .24, 3.2 - z))
layer(g, solid(strapf, L2), (-2.2, -1.7, 3.1), (2.2, 2.6, 7.1), 200, .042, paint=lambda V, C: np.where((np.sin((V[:, 0]*.72 + V[:, 2]*.69)*11) > .86)[:, None], IR_, shade(V, C, .08)))
sp0 = A3(-1.75, -.02, 6.55); pad = lambda p: np.maximum(np.maximum(np.abs(np.linalg.norm((p - A3(-1.95, 0, 5.75))/A3(1, 1, .95), axis=-1) - 1.02) - .08, 5.75 - p[..., 2] - .25*p[..., 0] - .5), p[..., 0] + 1.05)  # железный наплечник
layer(g, solid(U(pad, *[cone((-1.95 - .75*math.sin(a), .55*math.cos(k*1.05), 5.75 + 1.0*math.cos(a)*.9), (-1.95 - 1.05*math.sin(a), .75*math.cos(k*1.05), 5.75 + 1.42*math.cos(a)), .14, .02) for k, a in ((0, .5), (1, .5), (2, .5), (3, .5))]), IR_), (-3.4, -1.3, 5.2), (-.9, 1.3, 7.5), 220, .036, 'gold', paint=lambda V, C: shade(V, C, .1, 5))
# ---------- ноги
g = Group('Hips'); layer(g, solid(U(ell((0, .05, 2.75), (1.62, 1.22, .72)), ), TR), (-1.75, -1.3, 1.9), (1.75, 1.4, 3.55), 90, .045, paint=lambda V, C: shade(V, C))
for sd, s in (('Right', 1), ('Left', -1)):
    g = Group(sd + 'Leg'); lg = Blob().add(ell((s*.88, 0, 2.5), (.84, .92, .8)), TR).add(cone((s*.9, 0, 2.3), (s*1.04, .05, .62), .86, .66), TR, .2)
    lf = lambda p, lg=lg: (lambda r: (np.maximum(r[0] + .03*np.sin(p[..., 2]*10 + p[..., 1]*2)*np.exp(-((p[..., 2] - .75)/.4)**2), .3 - p[..., 2]), r[1]))(lg(p))
    def legp(V, C, s=s): x, y, z = V.T; C = shade(V, C, .06); q = (np.abs(y - .02) < .1) & ((x*s) > 1.0); C[q] = L2; C[(np.abs(np.abs(y - .02) - .1) < .018) & ((x*s) > 1.0)] = L3; return C
    layer(g, lf, (min(s*-.05, s*1.95), -1.05, .2), (max(s*-.05, s*1.95), 1.1, 3.4), 180, .042, paint=legp)
    sh = Blob().add(ell((s*1.06, .3, .3), (.62, .98, .4)), (92,58,38)).add(ell((s*1.1, .92, .3), (.6, .56, .36)), (92,58,38), .15).sub(lambda p: p[..., 2] - .02, .03)
    def shp(V, C): x, y, z = V.T; C = shade(V, C, .06); C[z < .12] = A3(96,66,46); C[(z >= .12) & (z < .16)] = GOLDC*.85; C[(z > .16) & (np.abs(y - .86 - .1*np.cos((x - s*1.08)*5)) < .03)] = GOLDC*.85; return C
    layer(g, sh, (min(s*.35, s*1.8), -.85, -.05), (max(s*.35, s*1.8), 1.65, .85), 150, .032, paint=shp)
# ---------- руки: голые, с кожаными наручами
for sd, s in (('Right', 1), ('Left', -1)):
    S, E, Wr = A3(s*2.0, 0, 5.95), A3(s*2.66, -.1, 4.4), A3(s*2.82, .35, 3.0)
    g = Group(sd + 'Arm'); d1 = (E - S)/np.linalg.norm(E - S); a = Blob().add(ell(S + A3(s*.02, 0, -.04), (.84, .84, .82)), SK).add(cone(S + d1*.3, E, .74, .56), SK, .2).add(ell((S+E)/2 + A3(s*.05, .25, .05), (.5, .55, .7)), SK, .15)
    def armp(V, C, s=s): C = shade(V, C); t = (V - S) @ d1; q = (np.abs(t - .75) < .22) & (np.sin(np.arctan2(V[:, 1], (V[:, 0] - S[0])*s)*7) > -.1); C[q] = BLU if s > 0 else C[q]; return C
    layer(g, a, (min(s*1.2, s*3.7), -1.05, 3.75), (max(s*1.2, s*3.7), 1.1, 7.15), 230, .042, paint=armp)
    g = Group(sd + 'ForeArm'); dv = (Wr - E)/np.linalg.norm(Wr - E); a = Blob().add(cone(E, Wr, .6, .44), SK).add(ell(E + dv*.35, (.62, .64, .62)), SK, .15).add(cone(E + dv*.62, Wr - dv*.02, .66, .54), L1, .02).add(tor(E + dv*.62, dv, .6, .08), L2, .02).add(tor(Wr - dv*.05, dv, .5, .08), L2, .02)
    def slp(V, C, s=s): C = shade(V, C, .06); t = (V - E) @ dv; q = (np.minimum(np.abs(t - .85), np.abs(t - 1.2)) < .05); C[q] = BRZ_; return C
    layer(g, a, np.minimum(E, Wr) - .85, np.maximum(E, Wr) + .85, 230, .042, paint=slp)
    H = Wr + dv*.6; sx = A3(0, 1, 0) - dv*dv[1]; sx /= np.linalg.norm(sx); inn = np.cross(dv, sx); inn *= -s*np.sign(inn[0]); hnd = Blob().add(cone(Wr, H, .36, .42), SK).add(ell(H + dv*.08, (.32, .52, .42)), SK, .14); tips = []
    for i in range(4):
        b = H + dv*.34 + sx*(.36 - .24*i); m = b + dv*(.36 - .04*abs(i - 1)) + sx*(.04 - .03*i) + inn*.06; e = m + dv*.24 + inn*.2; hnd.add(cone(b, m, .155, .145), SK, .06).add(cone(m, e, .145, .12), SK2, .03); tips.append((e, dv*.6 + inn*.35))
    b = H + sx*.36 - dv*.08; m = b + sx*.28 + dv*.24 + inn*.14; e = m + dv*.28 + inn*.12; hnd.add(cone(b, m, .19, .165), SK, .08).add(cone(m, e, .165, .13), SK2, .03); tips.append((e, dv))
    q_ = np.array([Wr - .45, Wr + .45, H + dv*1.05 + .75, H + dv*1.05 - .75, H + .85, H - .85])
    def hp_(V, C): C = shade(V, C); q = np.sin((V @ sx)*26) > .75; k = np.abs((V - H) @ dv - .34) < .1; C[q & k] = C[q & k]*.88; return C
    layer(g, hnd, q_.min(0), q_.max(0), 270, .03, paint=hp_, dens=1.2)
    out_ = -inn; nl_ = U(*[ell(e + out_*.075 + d*.06, (.07, .085, .085)) for e, d in tips]); layer(g, solid(nl_, (112,84,70)), np.min([e for e, _ in tips], 0) - .25, np.max([e for e, _ in tips], 0) + .25, 30, .02)
build(NAME, 'OgreSmith', BONES)
