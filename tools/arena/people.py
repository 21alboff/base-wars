"""Люди арены: python people.py <папка> <размер картинки> [draft] [имена]
Глашатай, трубач и восемь зрителей (около 400 треугольников каждый). Лепка и кости те же, что у жителей лобби (workers.py)."""
from sculpt import *
SC = .6875; ONLY = [a for a in sys.argv[3:] if a != 'draft']; ONLY = ONLY[0].split(',') if ONLY else None
BONES = {'Hips': (None, (0, 0, 3.6)), 'Spine': ('Hips', (0, 0, 3.8)), 'Head': ('Spine', (0, .02, 6.2)), 'RightArm': ('Spine', (1.05, 0, 5.75)), 'RightForeArm': ('RightArm', (1.36, -.05, 4.65)), 'LeftArm': ('Spine', (-1.05, 0, 5.75)), 'LeftForeArm': ('LeftArm', (-1.36, -.05, 4.65)), 'RightLeg': ('Hips', (.5, 0, 3.5)), 'LeftLeg': ('Hips', (-.5, 0, 3.5))}
LINEN, WHT, STRAW, WOOD, IRON = A3(232,216,184), A3(240,236,226), A3(232,194,108), A3(142,94,56), A3(138,146,160); NAVY, SEA, TERRA, OLIVE = A3(36,58,108), A3(48,122,176), A3(196,86,56), A3(116,128,62); BRN, BRN2, BLK = A3(120,78,50), A3(84,54,36), A3(52,44,46); GREY, PLUM = A3(214,210,204), A3(118,52,104)
def shade(V, C, a=.05, s=3.4): return C * (1 + a*noise3(V, s))[:, None]
def fold(p, a=.02, k=9): return a*np.sin(np.arctan2(p[..., 0], p[..., 1])*k)
class Who:
    def __init__(s, name, **k):
        s.n = name; s.__dict__.update(dict(fem=False, skin=A3(216,158,114), hair=A3(74,50,38), wide=1.0, belly=0, shirt=WHT, sleeve=.62, vest=None, pants=BRN, sash=TERRA, shoe=BRN2, robe=None, apron=None, eye=A3(84,58,38), glove=None, hem=0, lod=1.0), **k); s.bone = {}
    def g(s, b):
        if b not in s.bone: s.bone[b] = Group(f'{s.n}:{b}')
        return s.bone[b]
    def add(s, b, f, lo, hi, tris, res=.032, **k): layer(s.g(b), f, lo, hi, max(8, int(tris*s.lod)), res/math.sqrt(s.lod)**.4, **k)
def body(w):
    W, bl = w.wide, w.belly
    # туловище
    t = Blob().add(ell((0, 0, 5.2), (.92*W, .56 + .06*W, .86)), w.shirt).add(ell((0, .02 + .16*bl, 4.35), ((.74 if not w.fem else .62)*W + .12*bl, .5 + .34*bl, .72)), w.shirt, .25).add(cone((-.72*W, 0, 5.72), (.72*W, 0, 5.72), .36, .36), w.shirt, .2).add(cone((0, 0, 5.8), (0, .06, 6.45), .33, .29), w.skin, .1).add(cone((-.22, -.03, 6.02), (-.85*W, 0, 5.72), .18, .33), w.shirt, .1).add(cone((.22, -.03, 6.02), (.85*W, 0, 5.72), .18, .33), w.shirt, .1)
    if w.fem: t.add(ell((-.3, .42, 5.2), (.34, .3, .32)), w.shirt, .12).add(ell((.3, .42, 5.2), (.34, .3, .32)), w.shirt, .12)
    t.add(tor((0, .02 + .1*bl, 3.92), (0, 0, 1), (.62 if not w.fem else .56)*W + .1*bl, .17), w.sash, .03)
    def tp(V, C):
        x, y, z = V.T; C = shade(V, C); neck = (np.hypot(x, y - .03) < .37) & (z > 5.95) | ((y > .1) & (z > 5.55 + np.abs(x)*1.5)) if not w.robe is None or True else 0; C[neck] = shade(V[neck], np.broadcast_to(w.skin, C[neck].shape))
        b = z > 4.12
        if getattr(w, 'stripe', None) is not None: q = b & ~neck & (np.sin(z*19) > .1); C[q] = w.stripe
        if w.vest is not None:
            q = b & ~neck & ((y < .05) | (np.abs(x) > .3 + .12*(5.6 - z))); C[q] = shade(V[q], np.broadcast_to(w.vest, C[q].shape)); e = b & (y > .05) & (np.abs(np.abs(x) - .3 - .12*(5.6 - z)) < .03) & ~neck; C[e] = GOLDC*.95
        else: q = b & (y > .1) & (np.abs(x) < .025) & ~neck; C[q] = C[q]*.72
        if getattr(w, 'strap', None) is not None: q = (np.abs(np.abs(x) - .43*W) < .075) & (z > 5.2) & (y > -.1) | (y <= -.1) & (np.abs(np.abs(x) - (z - 4.0)*.24) < .075) & (z > 4.1); C[q] = w.strap
        s_ = (z < 4.08) & (z > 3.76); C[s_] = w.sash*(1 + .14*np.sin(z[s_]*50 + x[s_]*4))[:, None]; return C
    w.add('Spine', lambda p: (lambda r: (np.maximum(r[0] + .012*np.sin(p[..., 2]*13 + p[..., 0]*6)*(p[..., 2] < 5), 3.6 - p[..., 2]), r[1]))(t(p)), (-1.35*W, -.95, 3.5), (1.35*W, 1.35, 6.55), 256, .036, paint=tp)
    w.tf = lambda p: t(p)[0]
    # ноги и подол
    if w.robe is not None:
        r0, r1 = (.66*W + .1*bl, 1.08*W) if w.fem else (.68*W, .98*W); z0 = w.hem or (.55 if w.fem else .4)
        def rp(V, C): z = V[:, 2]; C = C*(1 + .16*np.sin(np.arctan2(V[:, 0], V[:, 1])*13))[:, None]; C[z < z0 + .2] = w.trim; C[(z > z0 + .3) & (z < z0 + .36)] = w.trim; return shade(V, C)
        w.add('Hips', solid(lambda p: np.maximum(cone((0, 0, 3.95), (0, 0, z0 - .6), r0, r1 + .1)(p) + fold(p, .035, 13)*np.clip((4 - p[..., 2])/2, 0, 1), np.maximum(z0 - p[..., 2], p[..., 2] - 4.0)), w.robe), (-1.4*W, -1.4*W, z0 - .1), (1.4*W, 1.4*W, 4.1), 130, .042, paint=rp)
    else: w.add('Hips', solid(ell((0, .0, 3.5), (.7*W, .52 + .1*bl, .42)), w.pants), (-.9*W, -.8, 2.9), (.9*W, .9, 4.05), 40, .05, paint=lambda V, C: shade(V, C))
    for sd, s in (('Right', 1), ('Left', -1)):
        hid = w.robe is not None; l = Blob()
        if hid: l.add(cone((s*.42, 0, (w.hem or 1.3) + .35), (s*.44, 0, .4), .27, .2), w.skin)
        else: l.add(cone((s*.42*W, 0, 3.4), (s*.5*W, .02, 1.95), .42*W, .36), w.pants).add(cone((s*.5*W, .02, 1.95), (s*.52*W, -.02, .95), .37, .33), w.pants, .08).add(cone((s*.52*W, -.02, 1.0), (s*.52*W, 0, .3), .235, .19), w.sock if hasattr(w, 'sock') else w.skin, .03)
        fx = s*(.52*W if not hid else .44); l.add(ell((fx, .22, .2), (.25, .5, .2)), w.shoe, .06).add(cone((fx, -.02, .2), (fx, 0, .62 if not hid else .3), .23, .25), w.shoe, .04)
        def lp(V, C): z = V[:, 2]; C = shade(V, C, .06); C[z < .07] = BRN2*.7; q = (np.abs(z - .6) < .05) & (not hid); C[q] = w.sash*.9; return C
        w.add(sd + 'Leg', lambda p, l=l: (lambda r: (np.maximum(r[0], .01 - p[..., 2]), r[1]))(l(p)), (min(s*-.05, s*1.05*W), -.65, -.05), (max(s*-.05, s*1.05*W), .9, 3.95 if not hid else (w.hem or 1.3) + .7), 110 if not hid else 60, .036, paint=lp)
    # руки
    for sd, s in (('Right', 1), ('Left', -1)):
        S, E, Wr = A3(s*1.05, 0, 5.75), A3(s*1.36, -.05, 4.65), A3(s*1.46, .22, 3.75); dv = (Wr - E)/np.linalg.norm(Wr - E); k = w.arm if hasattr(w, 'arm') else (.86 if w.fem else 1.0); sl = w.sleeve; short = sl < .1
        a = Blob().add(ell(S + A3(0, 0, -.1), (.4*k, .4*k, .38*k)), w.skin if short else w.shirt).add(cone(S - A3(0, 0, .12), E, .36*k, .29*k), w.skin if short else w.shirt, .08)
        def ap(V, C):
            C = shade(V, C); 
            if getattr(w, 'stripe', None) is not None: C[np.sin(V[:, 2]*19) > .1] = w.stripe
            if w.vest is not None: q = V[:, 2] > 5.86; C[q] = w.vest
            return C
        w.add(sd + 'Arm', a, (min(s*.5, s*1.85), -.6, 4.25), (max(s*.5, s*1.85), .6, 6.25), 54, .034, paint=ap)
        sx = A3(0, 1, 0) - dv*dv[1]; sx /= np.linalg.norm(sx); inn = np.cross(dv, sx); inn *= -s*np.sign(inn[0]); H = Wr + dv*.3; hc = w.glove if w.glove is not None else w.skin
        f = Blob().add(cone(E, Wr, .27*k, .19*k), w.skin).add(cone(Wr, H, .17*k, .2*k), hc, .06).add(ell(H + dv*.06, (.17*k, .27*k, .26*k)), hc, .06)
        for i in range(4): b = H + dv*.2 + sx*(.19 - .125*i)*k; m = b + dv*.2; f.add(cone(b, m, .082*k, .08*k), hc, .03).add(cone(m, m + dv*.02 + inn*.2, .08*k, .07*k), hc, .02)
        b = H + sx*.2*k; f.add(cone(b, b + sx*.1 + dv*.2 + inn*.12, .09*k, .075*k), hc, .04)
        if sl > .3: f.add(cone(E, E + dv*.93*sl*1.05, .31*k, .29*k), w.shirt, .02).add(tor(E + dv*.93*sl*1.05, dv, .25*k, .07), w.shirt, .02)
        if w.glove is not None: f.add(cone(Wr - dv*.35, Wr - dv*.05, .3*k, .23*k), hc, .02)
        def fp(V, C, E=E, dv=dv):
            C = shade(V, C); 
            if getattr(w, 'stripe', None) is not None and sl > .3: q = ((V - E) @ dv < .9*sl) & (np.sin(V[:, 2]*19) > .1); C[q] = w.stripe
            return C
        q_ = np.array([E - .42, E + .42, H + dv*.6 + .45, H + dv*.6 - .45]); w.add(sd + 'ForeArm', f, q_.min(0), q_.max(0), 126, .026, paint=fp, dens=1.1)
        w.__dict__['grip' + sd[0]] = (H + dv*.3 + inn*.1, sx, dv, inn)
def head(w):
    sk, hr = w.skin, w.hair; fz = .94 if w.fem else 1; hz = 7.02
    h = Blob().add(ell((0, .02, 7.12), (.6*fz, .64, .66)), sk).add(ell((0, .16, 6.72), (.47*fz, .46, .42)), sk, .18).add(ell((0, .5, 6.52), (.2*fz, .15, .15)), sk, .1)
    nl = .1 if w.fem else .15; h.add(cone((0, .6, 7.08), (0, .68 + nl*.7, 6.87), .06, nl*.95), sk*1.03, .05)
    for s in (-1, 1): h.add(ell((s*.6*fz, .02, 6.95), (.08, .14, .19)), sk, .04).add(ell((s*.3, .48, 6.8), (.17, .14, .13)), sk*1.02, .08).sub(ell((s*.23, .73, 7.04), (.13, .1, .085)), .05)
    hs = w.style
    if hs != 'bald':  # волосы шапкой
        h.add(lambda p: np.maximum(ell((0, -.06, 7.17), (.68*fz, .7, .7))(p), np.maximum(p[..., 1] - .28 - .35*np.clip(p[..., 2] - 7.35, 0, .4), 6.6 - p[..., 2] - .3*(p[..., 1] < -.2))), hr, .03).add(lambda p: np.maximum(ell((0, 0, 7.2), (.67*fz, .7, .67))(p), 7.42 - p[..., 2] + .1*np.sin(p[..., 0]*11)), hr, .03)
    if hs == 'braid':
        pts = [A3(0, -.66, 6.95), A3(0, -.8, 6.5), A3(0, -.78, 6.05), A3(0, -.74, 5.6), A3(0, -.72, 5.2)]
        for i, (a, b) in enumerate(zip(pts, pts[1:])): h.add(cone(a, b, .17 - .012*i, .155 - .012*i), hr, .03)
        h.add(ell(pts[-1] - A3(0, 0, .02), (.13, .12, .1)), TERRA, .02)
    if w.beard:  # длина бороды
        L = w.beard; h.add(cone((-.42, .24, 6.72), (0, .52, 6.5), .19, .2), hr, .06).add(cone((.42, .24, 6.72), (0, .52, 6.5), .19, .2), hr, .06).add(cone((0, .5, 6.5), (0, .56, 6.45 - L), .24, .1), hr, .1)
    if w.mous:
        for s in (-1, 1): h.add(cone((s*.03, .74, 6.74), (s*.22, .66, 6.7), .075, .07), hr, .03).add(cone((s*.22, .66, 6.7), (s*.38, .5, 6.72 + .06*w.mous), .065, .02), hr, .02)
    def hp(V, C):
        x, y, z = V.T; C = shade(V, C, .04); hairq = np.abs(C - hr).sum(1) < 46; C[hairq] = C[hairq]*(1 + .13*np.sin(z[hairq]*22 + np.abs(x[hairq])*17 + y[hairq]*9))[:, None]; f = (y > .3) & ~hairq; ax = np.abs(x)
        n = (np.exp(-((ax - .33)/.13)**2 - ((z - 6.83)/.1)**2)*(y > .3)*(.45 if w.fem else .3))[:, None]; C = C*(1-n) + A3(214,96,84)*n; n = (np.exp(-(x/.12)**2 - ((z - 6.87)/.1)**2)*(y > .7)*.3)[:, None]; C = C*(1-n) + A3(206,100,80)*n
        e = ((ax - .235)/.115)**2 + ((z - 7.03)/.085)**2; q = f & (e < 1); C[f & (e < 1.45) & (z > 7.0)] = BLK; C[q] = A3(248,244,236); q = f & (((ax - .225)/.062)**2 + ((z - 7.03)/.074)**2 < 1); C[q] = w.eye; q = f & (((ax - .225)/.032)**2 + ((z - 7.03)/.04)**2 < 1); C[q] = A3(22,18,20); q = f & ((x - .025 - np.sign(x)*.225)**2 + (z - 7.062)**2 < .02**2); C[q] = A3(255,255,255)
        q = f & (np.abs(z - 7.19 + .35*(ax - .22)**2 - (.02 if w.fem else 0)) < (.024 if w.fem else .045)) & (ax > .1) & (ax < .4); C[q] = hr*.85 if hr.sum() < 500 else hr*.93
        q = f & (y > .5) & (np.abs(z - 6.62 - .5*x*x) < (.032 if w.fem else .02)) & (ax < .16); C[q] = A3(190,72,72) if w.fem else A3(130,62,54); return C
    lo, hi = (-.85, -.95, 6.25 - (w.beard or 0) - (1.35 if hs == 'braid' else 0)), (.9, 1.1, 7.98); w.add('Head', h, lo, hi, 345, .024, paint=hp, dens=1.7)
def boxf(c, r, ax=None, e=.04): c, r = A3(*c), A3(*r); return lambda p: (lambda q: np.linalg.norm(np.maximum(np.abs(q) - r + e, 0), axis=-1) + np.minimum((np.abs(q) - r + e).max(-1), 0) - e)((p - c) if ax is None else (p - c) @ ax)
def apron(w, col, z0, bib=True, trim=None, tris=70):
    W = w.wide; f0 = lambda p: np.minimum(w.tf(p), cone((0, 0, 4.0), (0, .05, 1.0), .7*W + .1*w.belly, .85*W if w.robe is None else 1.25*W)(p)); wx = lambda z: np.where(z > 4.05, .5, .72)*W
    f = lambda p: np.maximum(np.maximum(f0(p) - .12, np.abs(p[..., 0]) - wx(p[..., 2])), np.maximum(.3 - p[..., 1], np.maximum(z0 - p[..., 2], p[..., 2] - (5.55 if bib else 4.0))))
    def ap(V, C): x, z = np.abs(V[:, 0]), V[:, 2]; C = shade(V, C, .06); e = (z < z0 + .1) | (wx(z) - x < .05); C[e] = trim if trim is not None else col*.75; q = (np.abs(np.abs(z - 3.1) - .28) < .02) & (x < .38) | (np.abs(x - .38) < .02) & (np.abs(z - 3.1) < .28); C[q] = col*.7; return C
    lo_, hi_ = (-1.0*W, .05, z0 - .08), (1.0*W, 1.7, 5.7); w.add('Spine' if bib else 'Hips', solid(f, col), lo_, hi_, tris, .034, paint=ap)
def tool(w, side, f, col, r, tris, bone=None, **k): c = w.__dict__['grip' + side][0] if isinstance(r, (int, float)) else None; lo, hi = (c - r, c + r) if c is not None else r; w.add(bone or {'R': 'RightForeArm', 'L': 'LeftForeArm'}[side], solid(f, col) if not isinstance(col, Blob) else col, lo, hi, tris, k.pop('res', .022), **k)
def hatbrim(c, R, H, r0, col, n=(0, -.08, 1)): return Blob().add(cyl(c, n, R, R*.98, .09, .03), col).add(cyl(c, n, r0, r0*.86, H, .12), col, .06)
def run(name, fn): 
    if ONLY is None or name in ONLY: fn(name); print('GOT', name, flush=True)
PURP, CRIM, OCHRE, SKY_, MOSS_, ROSE = A3(108,44,116), A3(172,44,38), A3(214,160,72), A3(86,132,176), A3(110,128,70), A3(206,120,104); BRZ_, BRZ2_ = A3(206,152,78), A3(158,110,58)
def toga(w, col, trim, tris=150):
    """тога: полотнище через левое плечо к правому бедру"""
    def f(p):
        x, y, z = p[..., 0], p[..., 1], p[..., 2]; b = np.minimum(np.minimum(w.tf(p), cone((0, 0, 3.95), (0, 0, .5), .72*w.wide, 1.05*w.wide)(p)), cone((-.6, 0, 5.75), (-1.12, 0, 5.6), .42, .42)(p)); u = x*.62 + (z - 4.7)*.78; v = -x*.78 + (z - 4.7)*.62
        return np.maximum(np.maximum(b - .15 - .03*np.sin(v*17 + 2*np.sin(u)), .02 - b), np.maximum(np.abs(v*0 + (x*.80 + (z - 4.55)*.60)) - .62 - .12*(y < 0), np.maximum(z - 6.35, 2.5 - z)))
    def tp(V, C): e = (V[:, 0]*.80 + (V[:, 2] - 4.55)*.60); C = shade(V, C); C[(e < -.44)] = trim; return C * (1 + .1*np.sin((-V[:, 0]*.78 + V[:, 2]*.62)*17))[:, None]
    w.add('Spine', solid(f, col), (-1.6, -1.2, 2.4), (1.6, 1.4, 6.5), tris, .036, paint=tp)
def laurel(w, col, tris=110):
    m = Blob().add(tor((0, -.02, 7.4), (0, .2, 1), .66, .06), col*.8)
    for i in range(14): a = .5 + i*(2*math.pi - 1)/13 - math.pi/2 + math.pi; c = A3(.7*math.cos(a), .7*math.sin(a) - .02, 7.42 - .14*math.sin(a)); m.add(ell(c, (.15, .13, .11)), col*(1 if i % 2 else 1.15), .03)
    w.add('Head', m, (-1, -1, 7.05), (1, 1, 7.8), tris, .026)
def herald(n):  # глашатай
    w = Who(n, wide=1.08, belly=.35, hair=GREY, style='short', beard=.3, mous=1, shirt=A3(246,238,220), robe=A3(246,238,220), trim=PURP, sash=GOLDC, sleeve=0, shoe=BRN); body(w); head(w); toga(w, PURP, GOLDC, 220); laurel(w, GOLDC); G, sx, dv, inn = w.gripL
    tool(w, 'L', U(cone(G - sx*.75, G + sx*.75, .13, .13), cone(G - sx*.95, G + sx*.95, .06, .06)), PAPER, 1.1, 50, paint=lambda V, C: np.where((np.abs((V - G) @ sx) > .77)[:, None], GOLDC, shade(V, C)))
def trumpeter(n):  # трубач с длинной трубой
    w = Who(n, hair=BRN2, style='short', beard=0, mous=0, shirt=CRIM, robe=CRIM, trim=GOLDC, sash=BRN2, sleeve=0, shoe=BRN2, hem=2.0, vest=BRZ_); body(w); head(w)
    w.add('Head', Blob().add(lambda p: np.maximum(ell((0, -.04, 7.2), (.76, .8, .82))(p), 7.12 - p[..., 2]), BRZ_).add(tor((0, -.02, 7.14), (0, .05, 1), .77, .07), BRZ2_, .02).add(lambda p: np.maximum(np.maximum(np.abs(np.hypot(p[..., 1], p[..., 2] - 7.2) - 1.02) - .24, np.abs(p[..., 0]) - .1), 7.3 - p[..., 2]), CRIM, .02), (-.95, -1.4, 6.95), (.95, 1.4, 8.55), 190, .03, kind='gold')
    a, d = A3(0, .82, 6.62), A3(0, .93, .36); L = 4.3; w.add('Head', solid(U(cone(a, a + d*L, .07, .13), cyl(a + d*(L - .1), d, .13, .55, .75, .03), *[tor(a + d*k, d, .12, .05) for k in (.1, 1.5, 3.0)]), BRZ_), (-.7, .6, 6.3), (.7, 5.9, 9.1), 200, .034, kind='gold')
def person(**k):
    def f(n):
        tg = k.pop('toga', None); lr = k.pop('laurel', None); vl = k.pop('veil', None); w = Who(n, lod=.36, **k); body(w); head(w)
        if tg: toga(w, *tg, 130)
        if vl is not None: w.add('Head', solid(lambda p: np.maximum(np.maximum(ell((0, -.06, 7.15), (.76, .78, .8))(p), -ell((0, .24, 7.0), (.56, .75, .6))(p)), 6.3 - p[..., 2]), vl), (-.9, -.95, 6.2), (.9, .85, 8.05), 150, .034)
    return f
B_ = dict(beard=0, mous=0, style='short', sleeve=0)
CROWD = {'Crowd_1': person(**{**B_, **dict(shirt=WHT, robe=WHT, trim=CRIM, sash=CRIM, hem=1.9)}), 'Crowd_2': person(**{**B_, **dict(fem=True, style='braid', hair=A3(66,42,34), shirt=SKY_, robe=SKY_, trim=GOLDC, sash=GOLDC)}),
 'Crowd_3': person(**{**B_, **dict(hair=GREY, beard=.4, mous=1, shirt=WHT, robe=WHT, trim=PURP, sash=WHT, belly=.3, toga=(A3(240,228,204), PURP))}), 'Crowd_4': person(**{**B_, **dict(hair=A3(150,84,44), beard=.15, mous=1, shirt=OCHRE, robe=OCHRE, trim=BRN2, sash=BRN2, hem=2.0)}),
 'Crowd_5': person(**{**B_, **dict(fem=True, style='braid', hair=A3(150,84,44), shirt=TERRA, robe=TERRA, trim=WHT, sash=WHT, veil=A3(240,222,186))}), 'Crowd_6': person(**{**B_, **dict(style='bald', beard=.35, mous=1, belly=.8, wide=1.15, shirt=MOSS_, robe=MOSS_, trim=GOLDC, sash=BRN2, hem=1.8)}),
 'Crowd_7': person(**{**B_, **dict(skin=A3(134,88,60), hair=BLK, shirt=GOLDC, robe=GOLDC, trim=CRIM, sash=CRIM, hem=1.9, eye=A3(50,34,26))}), 'Crowd_8': person(**{**B_, **dict(fem=True, style='braid', skin=A3(196,140,100), hair=BLK, shirt=PURP, robe=PURP, trim=GOLDC, sash=GOLDC)})}
for nm, fn in [('Herald', herald), ('Trumpeter', trumpeter)] + list(CROWD.items()): run(nm, fn)
cnt = {}
for g in Group.all: k = g.name.split(':')[0]; cnt[k] = cnt.get(k, 0) + len(g.f)
print('TRIS', cnt, flush=True)
# ---------- запекание на общую картинку и сборка по одной фигуре
for g in Group.all: g.uv = [[(x*2.6, y*2.6) for x, y in u] for u in g.uv]
kit.FILL = True; kit.bake('People', out, tex, cage=.055, ray=.16, assemble=False, single=True, around=False)
for who in cnt:
    arm = bpy.data.objects.new(who + '_Rig', bpy.data.armatures.new('Rig')); kit.scene.collection.objects.link(arm); kit.select([arm], arm); bpy.ops.object.mode_set(mode='EDIT')
    for n, (par, h) in BONES.items(): b = arm.data.edit_bones.new(n); b.head = Vector(h)*SC; b.tail = Vector(h)*SC + Vector((0, 0, .3)); b.parent = arm.data.edit_bones[par] if par else None
    bpy.ops.object.mode_set(mode='OBJECT'); obs = []
    for g in Group.all:
        if g.name.split(':')[0] != who: continue
        o = g.low; ns = [l.vector.copy() for l in o.data.corner_normals]; o.data.transform(g.off.inverted()); o.data.transform(Matrix.Scale(SC, 4)); o.data.normals_split_custom_set(ns); o.hide_render = False; vg = o.vertex_groups.new(name=g.name.split(':')[1]); vg.add(range(len(o.data.vertices)), 1.0, 'REPLACE'); obs.append(o)
    kit.select(obs, obs[0]); bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = o.data.name = who; o.parent = arm; o.modifiers.new('a', 'ARMATURE').object = arm; V = [v.co for v in o.data.vertices]; o.data.calc_loop_triangles()
    print('DONE', who, len(o.data.loop_triangles), [round(max(v[k] for v in V) - min(v[k] for v in V), 2) for k in range(3)], round(min(v[2] for v in V), 3), flush=True)
    for fn, im in ((who + '.glb', 'NONE'), ('_' + who + '_full.glb', 'AUTO')): kit.select([arm, o], arm); bpy.ops.export_scene.gltf(filepath=os.path.join(out, fn), use_selection=True, export_image_format=im, export_animations=False)
