"""Кладка для арены и подземелья: стены рядами с проёмами, арки, своды. Оси: x вправо, y наружу к зрителю, z вверх."""
from citykit import *
import trims, setkit
from trims import face, tbox, strip_of
TRAV, TRAV2, TRAVL = (206,178,136), (158,130,98), (232,210,170)   # травертин
HY, HY2, HYL = (178,150,116), (124,102,80), (208,184,146)         # он же, закопчённый, в подземелье
BRICK, BRICK2 = (178,100,68), (134,70,50); SANDM = (120,98,74); PLRED, PLRED2 = (150,46,36), (108,32,28)
IRONC, IRONL = (62,58,62), (112,106,106); BRZ, BRZL = (150,104,52), (206,158,86); OAK, OAK2 = (122,78,48), (84,52,34)
V3 = Vector
FINE = [False]  # True: камень остаётся на общей картинке (мелкие предметы)
class Group(setkit.Group):
    """камень и дерево больших деталей берут полосы (trims.py), остальное место на общей картинке"""
    def _strip(s, kind, col):
        if FINE[0] or col is None: return None
        if kind == 'stone': return strip_of(col)
        if trims.sheet[0] == 'S' and kind == 'wood': return 'wood'
        if trims.sheet[0] == 'S' and kind == 'gold' and max(col[:3]) < .2 and max(col[:3]) - min(col[:3]) < .02: return 'iron'
    def box(s, kind, col, x, y, z, skip='', bevel=.12, low=True, hi=True):
        st = s._strip(kind, col) if low else None
        if st is None: return setkit.Group.box(s, kind, col, x, y, z, skip, bevel, low, hi)
        if hi: setkit.Group.box(s, kind, col, x, y, z, skip, bevel, False, True)
        tbox(s, st, x, y, z, skip)
    def prism(s, kind, col, P, y, bevel=.12, low='FS'):
        st = s._strip(kind, col) if low else None
        if st is None: return setkit.Group.prism(s, kind, col, P, y, bevel, low)
        setkit.Group.prism(s, kind, col, P, y, bevel, '')
        if sum(a[0]*b[1] - b[0]*a[1] for a, b in zip(P, P[1:] + P[:1])) > 0: P = P[::-1]
        h = trims.STRIP[trims.sheet[0]][st][1]; zs = [q[1] for q in P]; xs = [q[0] for q in P]; tall = max(zs) - min(zs); c = (sum(xs)/len(P), sum(zs)/len(P))
        big = tall > h*1.7 and st not in ('iron', 'wood'); fs = 'wall' if big else st; top = max(zs); f = (lambda a, b: (a, b - min(zs))) if big else (lambda a, b: (a, h - (top - b)*min(1, h/tall)))
        if 'F' in low: face(s, fs, [(a, y[1], b) for a, b in P], [f(a, b) for a, b in P], (0, 1, 0))
        if 'B' in low: face(s, fs, [(a, y[0], b) for a, b in P], [f(a, b) for a, b in P], (0, -1, 0))
        for i, (a, b) in enumerate(zip(P, P[1:] + P[:1])):
            if 'S' in low or str(i) in low:
                l = math.hypot(b[0]-a[0], b[1]-a[1]); w = y[1]-y[0]; m = V3((a[0]+b[0]-2*c[0], 0, a[1]+b[1]-2*c[1])); q = [(a[0],y[0],a[1]), (b[0],y[0],b[1]), (b[0],y[1],b[1]), (a[0],y[1],a[1])]
                k = min(1, h/w); face(s, st, q, [(0,h-w*k), (l,h-w*k), (l,h), (0,h)] if l > w else [(0,h-min(l,h)), (0,h), (w,h), (w,h-min(l,h))], m)
def low_only(g, f):
    k = g.v, g.f, g.uv, g.n, g.__dict__.get('tr', []); g.v, g.f, g.uv, g.n, g.tr = [], [], [], [], []; f(); g.v, g.f, g.uv, g.n, g.tr = k
def ledge(g, pts, uv, want): face(g, 'light', pts, uv, want)
COURSE = 21/13  # ряд кладки в полосе 'wall' листа S; ряды 3 и 8 кирпичные
def vault_v(i, brick): r = 3 if i in brick else (0, 9, 5, 11, 1, 10, 6)[i % 7]; return r*COURSE, (r+2)*COURSE
def poly(g, pts, uv, want):
    """низкая грань, развёрнутая в сторону want; одинаковые вершины выбрасываются"""
    P, U = [], []
    for p, u in zip(pts, uv):
        p = V3(p)
        if not any((p - q).length < 1e-3 for q in P): P.append(p); U.append(u)
    if len(P) < 3: return
    n = (P[1]-P[0]).cross(P[2]-P[0])
    if n.dot(V3(want)) < 0: P, U = P[::-1], U[::-1]
    g.quad(P, U)
def flat(g, kind, col, pts):
    """плоская накладка лицом в +y"""
    p = [V3(q) for q in pts]; g.solid(kind, col, [p if (p[1]-p[0]).cross(p[2]-p[0]).y > 0 else p[::-1]], 0)
def slab(g, kind, col, a, b, bevel=.12):
    """камень: четырёхугольник a и такой же b напротив"""
    a, b = [V3(p) for p in a], [V3(p) for p in b]; n = len(a)
    g.solid(kind, col, [a, b[::-1]] + [[a[i], b[i], b[(i+1) % n], a[(i+1) % n]] for i in range(n)], bevel)
def arch_hw(z, c):
    """половина проёма c=(cx, половина ширины, высота пяты, подъём) на высоте z"""
    cx, w, s, r = c[:4]
    if len(c) > 4 and z < c[4]: return 0
    if z <= s: return w
    t = (z - s) / r
    return w * math.sqrt(1 - t*t) if t < 1 else 0
def rows(g, x, z, y, n, bw, holes=(), base=HY, alt=HY2, seed=0, bands=(), depth=1.0, bevel=.15, wrap=True):
    """кладка на плоскости y с арочными проёмами; bands: ряды из тонкого кирпича"""
    RR = random.Random(seed); h = (z[1]-z[0]) / n
    def spans(z0, a, b):
        S = [(a, b)]
        for c in holes:
            w = arch_hw(z0, c)
            if w > 0: S = [t for u, v in S for t in ((u, min(v, c[0]-w)), (max(u, c[0]+w), v)) if t[1] - t[0] > .05]
        return S
    def course(z0, z1, bw, base, alt, off, bev, brick):
        for a, b in spans(z0, *x): g.box('stone', lin(SANDM), (a, b), (y-depth, y-.2), (z0, z1), low=False, bevel=0)
        k = max(1, round((x[1]-x[0]) / bw)); w = (x[1]-x[0]) / k; J = [RR.uniform(-.13, .13) * w for _ in range(k)]; cs = [tint(RR, base, alt, .75) for _ in range(k)]; ju = [RR.uniform(-.06, .08) for _ in range(k)]
        for i in range(-1 if off else 0, k):
            a = x[0] + (i + off) * w + (J[i % k] if (i > 0 or off) else 0); b = x[0] + (i + 1 + off) * w + (J[(i+1) % k] if (i + 1 < k or off) else 0); a, b = max(a, x[0]), min(b, x[1])
            for u, v in spans(z0, a, b):
                if v - u > .14: g.box('stone', cs[i % k], (u + .05, v - .05), (y-depth, y + ju[i % k]*(.5 if brick else 1)), (z0 + .05, z1 - .05), low=False, bevel=bev)
    for r in range(n):
        z0 = z[0] + r*h
        if r in bands:
            for q in range(3): course(z0 + q*h/3, z0 + (q+1)*h/3, 1.5, BRICK, BRICK2, (q % 2)*.5, .06, True)
        else: course(z0, z0 + h, bw, base, alt, (r % 2)*.5, bevel, False)
def lowwall(g, x, z, y, holes=(), seg=8):
    """низкая плоскость с арочными проёмами"""
    A = lambda a, b, c, d: face(g, 'wall', [(a,y,c), (b,y,c), (b,y,d), (a,y,d)], [(a,c), (b,c), (b,d), (a,d)], (0,1,0)); cur_ = x[0]
    for cx, w, s, r in sorted(holes):
        A(cur_, cx-w, *z); zs = max(z[0], 0)
        P = [(cx - w*math.cos(math.pi*i/seg), s + r*math.sin(math.pi*i/seg)) for i in range(seg+1)]
        for (a, za), (b, zb) in zip(P, P[1:]): face(g, 'wall', [(a,y,za), (b,y,zb), (b,y,z[1]), (a,y,z[1])], [(a,za), (b,zb), (b,z[1]), (a,z[1])], (0,1,0))
        cur_ = cx + w
    A(cur_, x[1], *z)
def vstrip(col): c = strip_of(lin(col)); return 'brick' if c == 'brick' else 'vous' if trims.sheet[0] == 'S' or c != 'dark' else 'vousd'
def across(st, w):  # полоса и масштаб для глубины w
    h = trims.STRIP[trims.sheet[0]][st][1]; return ('wall', 1) if w > h*2 else (st, h/w if w > h else 1)
def reveal(g, c, y0, y1, z0=0, seg=8, kind='stone', base=BRICK, alt=BRICK2, seed=0, low=True):
    """внутренняя сторона проёма от y0 (глубже) до y1"""
    cx, w, s, r = c; P = [(cx-w, z0)] + [(cx - w*math.cos(math.pi*i/seg), s + r*math.sin(math.pi*i/seg)) for i in range(seg+1)] + [(cx+w, z0)]; t = 0
    for (a, za), (b, zb) in zip(P, P[1:]):
        l = math.hypot(b-a, zb-za); mid = V3(((a+b)/2, 0, (za+zb)/2)); want = V3((cx, 0, max(z0, min(mid.z, s)))) - mid
        if low:
            st, k = across(vstrip(base), y1-y0); n_ = lambda a_, z_: V3((0,0,1)) if False else V3((cx-a_, 0, 0)) if z_ <= s + 1e-6 else V3(((cx-a_)/w**2, 0, -(z_-s)/r**2))
            nn = None if abs(b-a) < 1e-6 else [n_(a, za + 1e-3), n_(b, zb + 1e-3), n_(b, zb + 1e-3), n_(a, za + 1e-3)]; face(g, st, [(a,y0,za), (b,y0,zb), (b,y1,zb), (a,y1,za)], [(t,0), (t+l,0), (t+l,(y1-y0)*k), (t,(y1-y0)*k)], want, nn)
        t += l
    R_ = random.Random(seed); m = max(2, round((s-z0) / 1.5))
    for sg in (-1, 1):
        for i in range(m): g.box('stone', tint(R_, base, alt, .7), tuple(sorted((cx + sg*(w - .02), cx + sg*(w+.8)))), (y0, y1-.02), (z0 + (s-z0)*i/m + .04, z0 + (s-z0)*(i+1)/m - .04), low=False, bevel=.07)
def ring(g, c, y0, y1, th, n, kind='stone', base=BRICK, alt=BRICK2, key=None, seed=0, low=True, z0=None, seg=8, bevel=.1):
    """клинчатая арка вокруг проёма: n камней толщиной th, лицом на y1"""
    cx, w, s, r = c; R_ = random.Random(seed); E = lambda a, d: (cx - (w+d)*math.cos(a), s + (r+d)*math.sin(a))
    for i in range(n):
        a0, a1 = math.pi*i/n + .012, math.pi*(i+1)/n - .012; am = (a0+a1)/2; k = key and i == n//2; d = th; q = [E(a0,0), E(am,0), E(a1,0), E(a1,d), E(am,d), E(a0,d)]
        g.prism(kind, lin(key) if k else tint(R_, base, alt, .8), q, (y0, y1 + (.3 if k else R_.uniform(-.03,.05))), bevel, low='')
    if z0 is not None:
        m = max(1, round((s-z0)/(th*.9)))
        for sg in (-1, 1):
            for i in range(m): g.box(kind, tint(R_, base, alt, .8), tuple(sorted((cx+sg*w, cx+sg*(w+th*(1.12 if i % 2 else .95))))), (y0, y1), (z0+(s-z0)*i/m+.04, z0+(s-z0)*(i+1)/m-.04), low=False, bevel=bevel)
    if low:
        A = [math.pi*i/seg for i in range(seg+1)]
        I, O = [E(a, 0) for a in A], [E(a, th) for a in A]
        if z0 is not None: I = [(cx-w, z0)] + I + [(cx+w, z0)]; O = [(cx-w-th, z0)] + O + [(cx+w+th, z0)]
        t = 0; st = vstrip(base); hh = trims.STRIP[trims.sheet[0]][st][1]
        if key: E0 = s + r; col = lin(key); mk = 'gold' if key[0] - key[2] > 90 else kind; g.prism(mk, col, [(cx-.42, E0-.12), (cx+.42, E0-.12), (cx+.62, E0+th+.12), (cx-.62, E0+th+.12)], (y1-.3, y1+.3), .1, low='FS')
        for p, q, P, Q_ in zip(I, I[1:], O, O[1:]):
            l = math.hypot(Q_[0]-P[0], Q_[1]-P[1]); f = lambda a, yy: (a[0], yy, a[1]); m_ = ((p[0]+q[0])/2 - cx, 0, (p[1]+q[1])/2 - s if (p[1]+q[1])/2 > s else 0)
            face(g, st, [f(p,y1), f(q,y1), f(Q_,y1), f(P,y1)], [(t,0), (t+l,0), (t+l,hh), (t,hh)], (0,1,0)); d = min(hh, y1-y0)
            face(g, st, [f(P,y0), f(Q_,y0), f(Q_,y1), f(P,y1)], [(t,0), (t+l,0), (t+l,d), (t,d)], m_)
            face(g, st, [f(p,y0), f(q,y0), f(q,y1), f(p,y1)], [(t,0), (t+l,0), (t+l,d), (t,d)], [-v for v in m_]); t += l
def blockrow(g, x, y, z, n, base, alt, seed=0, bevel=.16, skip='BD', kind='stone', amt=.6):
    """ряд камней: карниз, цоколь, ступень"""
    R_ = random.Random(seed); w = (x[1]-x[0]) / n; e = [x[0]] + [x[0] + w*(i + R_.uniform(-.15,.15)) for i in range(1, n)] + [x[1]]
    for i, (a, b) in enumerate(zip(e, e[1:])): g.box(kind, tint(R_, base, alt, amt), (a + (.04 if i else 0), b - (.04 if i < n-1 else 0)), y, z, low=False, bevel=bevel)
    if FINE[0]: g.box(kind, None, x, y, z, skip=skip, hi=False)
    else: tbox(g, strip_of(lin(base)), x, y, z, skip)
def bars(g, x, y, z, nx, nz, r=.16, col=IRONC, low=True):
    """кованая решётка в прямоугольнике"""
    for i in range(nx): c = x[0] + (x[1]-x[0])*(i+.5)/nx; g.box('gold', lin(col), (c-r, c+r), (y-r, y+r), z, skip='TDB', bevel=.05, low=low)
    for i in range(nz): c = z[0] + (z[1]-z[0])*(i+1)/(nz+1); g.box('gold', lin(IRONL if 0 else col), x, (y-r*1.5, y+r*1.5), (c-r*1.3, c+r*1.3), skip='LRB', bevel=.05, low=low)
