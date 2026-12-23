"""Полосы кладки: большие стены, своды и карнизы берут не место на общей картинке, а повторяющуюся полосу, 64 точки на стад.
Лист 32 x 32 стада: вдоль u узор повторяется, поперёк v лежат полосы STRIP: имя -> (низ, высота) в стадах. Листы печёт sheet.py.
Низкие грани с полосами собираются в отдельную сетку <модель>_T, пол в <модель>_F."""
from mathutils import Vector
SIZE = 32.0; GAP = .18
def _lay(rows):
    d, v = {}, GAP
    for n, h in rows: d[n] = (v, h); v += h + GAP
    assert v <= SIZE, v; return d
STRIP = {
    'S': _lay([('wall', 21), ('vous', 2.0), ('brick', 1.2), ('light', 1.2), ('dark', 1.2), ('wood', 3.0), ('iron', .8)]),
    'M': _lay([('wall', 14.8), ('vous', 2.2), ('light', 1.4), ('mid', 1.4), ('dark', 1.4), ('dent', .6), ('red', .8), ('flute', 3.0), ('vousd', 1.6)]),
}
TILE = {('M', 'wall'), ('S', 'wood')}   # эти полосы бесшовны и поперёк
FLOOR = 24.0                            # стадов на повтор плит пола, в обе стороны
PAL = {'S': [('light', (208,184,146)), ('dark', (178,150,116)), ('dark', (124,102,80)), ('brick', (178,100,68)), ('light', (232,210,170)), ('light', (236,222,194))],
       'M': [('light', (236,222,194)), ('mid', (204,184,150)), ('mid', (206,178,136)), ('dark', (158,130,98)), ('dark', (126,100,76))]}
sheet = ['S']
def strip_of(col):
    """полоса по цвету камня (цвет уже линейный)"""
    c = [x ** (1/2.2) * 255 for x in col[:3]]; d, n = min((sum((a-b)**2 for a, b in zip(q, c)), n) for n, q in PAL[sheet[0]]); return n if d < 75**2 else None
def clip(P, k, lo, hi):
    """обрезает выпуклую грань [(точка, uv, нормаль)] по lo <= uv[k] <= hi"""
    for lim, sg in ((lo, 1), (hi, -1)):
        out = []
        for a, b in zip(P, P[1:] + P[:1]):
            da, db = (a[1][k] - lim) * sg, (b[1][k] - lim) * sg
            if da >= -1e-6: out.append(a)
            if (da > 1e-6 and db < -1e-6) or (da < -1e-6 and db > 1e-6):
                t = da / (da - db); out.append((a[0].lerp(b[0], t), tuple(x + (y-x)*t for x, y in zip(a[1], b[1])), a[2].lerp(b[2], t) if a[2] else None))
        P = out
        if len(P) < 3: return []
    return P
def face(g, strip, pts, uv, want=None, nrm=None):
    """грань с полосой strip; uv в стадах: u вдоль, v от низа полосы. strip='floor' это плиты пола"""
    P = []
    for i, (p, u) in enumerate(zip(pts, uv)):
        p = Vector(p)
        if not any((p - q[0]).length < 1e-3 for q in P): P.append((p, tuple(u), Vector(nrm[i]) if nrm else None))
    if len(P) < 3: return
    if want is not None and (P[1][0]-P[0][0]).cross(P[2][0]-P[0][0]).dot(Vector(want)) < 0: P = P[::-1]
    R = g.T.to_3x3(); sh = sheet[0]
    def add(kind, Q, f): g.__dict__.setdefault('tr', []).append((kind, [g.T @ q[0] for q in Q], [f(q[1]) for q in Q], [(R @ q[2]).normalized() for q in Q] if Q[0][2] else None))
    if strip == 'floor': return add('F', P, lambda u: (u[0]/FLOOR, u[1]/FLOOR))
    v0, h = STRIP[sh][strip]; lo, hi = min(q[1][1] for q in P), max(q[1][1] for q in P)
    if (sh, strip) in TILE:
        import math
        for n in range(math.floor(lo/h + 1e-4), math.ceil(hi/h - 1e-4)):
            Q = clip(P, 1, n*h, (n+1)*h)
            if Q: add('T', Q, lambda u: (u[0]/SIZE, (v0 + min(h, max(0, u[1] - n*h)))/SIZE))
        return
    if lo < -1e-3 or hi > h + 1e-3:  # не помещается: сдвигаем к верху полосы, а что выше её, сжимаем
        k = min(1, h/(hi-lo)); return add('T', P, lambda u: (u[0]/SIZE, (v0 + h - (hi - u[1])*k)/SIZE))
    add('T', P, lambda u: (u[0]/SIZE, (v0 + u[1])/SIZE))
def tbox(g, strip, x, y, z, skip='', wall=False):
    """коробка: у каждой видимой грани u идёт вдоль длинной стороны. wall: v это высота z в профиле стены"""
    (a, b), (c, d), (e, f) = x, y, z; V = lambda *p: Vector(p); h = STRIP[sheet[0]][strip][1]
    side = {'F': ([V(b,d,e), V(a,d,e), V(a,d,f), V(b,d,f)], 0, 2), 'B': ([V(a,c,e), V(b,c,e), V(b,c,f), V(a,c,f)], 0, 2), 'L': ([V(a,d,e), V(a,c,e), V(a,c,f), V(a,d,f)], 1, 2),
            'R': ([V(b,c,e), V(b,d,e), V(b,d,f), V(b,c,f)], 1, 2), 'T': ([V(a,c,f), V(b,c,f), V(b,d,f), V(a,d,f)], 0, 1), 'D': ([V(a,d,e), V(b,d,e), V(b,c,e), V(a,c,e)], 0, 1)}
    for k, (P, i, j) in side.items():
        if k in skip: continue
        if wall and k in 'FBLR': face(g, 'wall', P, [(p[i], p[2]) for p in P]); continue
        lo = [min(p[t] for p in P) for t in range(3)]; ex = [max(p[t] for p in P) - lo[t] for t in range(3)]
        if ex[j] > ex[i]: i, j = j, i
        top = max(p[j] for p in P); s = strip
        if ex[j] > h * 1.7 and strip not in ('iron', 'wood'): s = 'wall'
        if s == 'wall': face(g, s, P, [(p[i], (p[j] - lo[j]) if sheet[0] == 'M' or ex[j] < 21 else (p[j]-lo[j])*21/ex[j]) for p in P])
        else: k_ = min(1, h/ex[j]) if ex[j] else 1; face(g, s, P, [(p[i], h - (top - p[j])*k_) for p in P])
