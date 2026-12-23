"""Арена: python coliseum.py <папка> [размер]. Стена у песка, трибуны, аркада, ворота с балконом, створки, навес.
Лицо каждой детали это y = 0 и смотрит в +y, к середине арены."""
from stone import *
trims.sheet[0] = 'M'
out = sys.argv[1]; tex = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
MAR, MAR2 = (236,222,194), (204,184,150)
def disc(g, kind, col, x, z, r, y, bev=.06, n=18): g.prism(kind, lin(col), [(x + r*math.cos(2*math.pi*i/n), z + r*math.sin(2*math.pi*i/n)) for i in range(n)], y, bev, low='')
# ---------- стена у песка, 12.7 x 11.2
W = 6.35
def podium(name, gate):
    begin(name); g = Group(name); c = [(0, 2.3, 4.6, 2.3)] if gate else []
    rows(g, (-W, W), (1.4, 8.6), 0, 4, 3.2, holes=c, base=TRAV, alt=TRAV2, seed=5 + gate, wrap=True)
    if gate:
        lowwall(g, (-W, W), (1.4, 8.6), 0, [(0, 2.3, 4.6, 2.3)]); ring(g, c[0], -.5, .3, .9, 11, base=MAR, alt=MAR2, key=GOLD, z0=1.4, seed=8)
        bars(g, (-2.3, 2.3), -.4, (1.4, 6.9), 5, 3, .15, (92,86,86)); b = Group(name + '_back')  # прутья вылеплены, темнота за ними отдельно
        b.solid('stone', lin((26,20,20)), [[V3((-2.7,-.75,1.2)), V3((2.7,-.75,1.2)), V3((2.7,-.75,7.1)), V3((-2.7,-.75,7.1))]], 0); b.quad([(-2.65,-.75,1.3), (2.65,-.75,1.3), (2.65,-.75,7.05), (-2.65,-.75,7.05)])
    else:
        lowwall(g, (-W, W), (1.4, 8.6), 0); f = lambda k, y, z0, z1: [[V3((-k,y,z0)), V3((k,y,z0)), V3((k,y,z1)), V3((-k,y,z1))][::-1]]
        g.solid('gold', lin(GOLD), f(4.75, .1, 2.0, 7.95), 0); g.solid('plaster', lin(PLRED), f(4.6, .13, 2.15, 7.8), 0); g.solid('gold', lin(GOLD), f(4.2, .15, 2.55, 7.4), 0); g.solid('plaster', lin((168,54,42)), f(4.1, .17, 2.65, 7.3), 0)
        g.quad([(4.75,.2,2.0), (-4.75,.2,2.0), (-4.75,.2,7.95), (4.75,.2,7.95)])
        for s in (-1, 1):  # золотые лавровые ветки по бокам щита
            for i in range(7):
                for q in (-1, 1): t = i/6; x, z = s*(2.35 + .9*math.sin(t*2.2)), 3.2 + 3.4*t; dx, dz = q*.42, .3; flat(g, 'gold', lin(GOLD), [V3((x, .2, z)), V3((x + dx*.55 - .1*q, .2, z + dz*.9)), V3((x + dx, .2, z + dz)), V3((x + dx*.6, .2, z + dz*.2))])
    for z0, z1, d, co in ((0, .9, .7, MAR2), (.9, 1.4, .4, MAR)): blockrow(g, (-W, W), (-.4, d), (z0, z1), 4, co, TRAV2, 11, skip='BDLR')
    blockrow(g, (-W, W), (-.4, .35), (8.6, 9.3), 5, MAR2, TRAV2, 12, skip='BLR'); blockrow(g, (-W, W), (-2.4, .8), (9.9, 10.9), 4, MAR, MAR2, 13, skip='BLR'); g.box('stone', lin(TRAV2), (-W, W), (-.4, .1), (9.3, 9.9), low=False, bevel=0); tbox(g, 'dent', (-W, W), (-.4, .3), (9.3, 9.9), 'BLRTD')
    for i in range(12): x = -W + .53 + i*1.058; g.box('stone', lin(MAR), (x-.27, x+.27), (-.2, .45), (9.3, 9.9), low=False, bevel=.06)
podium('Arena_Wall', 0); podium('Arena_WallGrate', 1)
begin('Arena_Pilaster'); g = Group('pil'); B = lambda w, d, z0, z1, c, bv=.12, skip='BD': g.box('stone', lin(c), (-w, w), (-.5, d), (z0, z1), skip=skip, bevel=bv)
B(1.2, 1.3, 0, 1.2, MAR2); B(1.05, 1.1, 1.2, 1.7, MAR); B(.85, .8, 1.7, 8.4, MAR, skip='BTD'); B(1.05, 1.05, 8.4, 9.0, MAR); B(1.25, 1.3, 9.0, 9.9, MAR2); B(1.3, 1.4, 9.9, 11.1, MAR)
for k in (-.45, 0, .45): g.box('stone', lin(TRAV2), (k-.1, k+.1), (.5, .82), (2.2, 7.9), low=False, bevel=.03)
# ---------- перила над стеной и ярус трибуны, 20 x 5 x 3
begin('Arena_Rail'); g = Group('rail'); [g.box('gold', lin(BRZL), (-W, W), (-.1, .1), (z, z+.18), skip='LR', bevel=.05) for z in (1.0, 2.0)]; [g.box('gold', lin(BRZ), (x-.12, x+.12), (-.12, .12), (0, 2.3), skip='TD', bevel=.05) for x in (-4.2, 0, 4.2)]
begin('Arena_Tier'); g = Group('tier'); X = 10
blockrow(g, (-X, X), (-.7, 0), (0, 2.45), 7, TRAV2, (132,106,80), 21, skip='BDTLR'); blockrow(g, (-X, X), (-2.6, .35), (2.45, 3.0), 6, MAR, MAR2, 22, skip='BLR', bevel=.14); blockrow(g, (-X, X), (-5.05, -2.6), (2.3, 2.96), 8, TRAV, TRAV2, 23, skip='BDFLR')
begin('Arena_Stair'); g = Group('stair')
for i in range(3): g.box('stone', tint(R, MAR, MAR2), (-1.5, 1.5), (-5, .9 - i*1.65), (i*1.0, i+1.03), skip='BD', bevel=.1)
# ---------- аркада, 21 x 20: две арки, полуколонны, карниз, аттик
begin('Arena_Arcade'); g = Group('arcade'); X = 10.6; c = [(-5.3, 3.5, 7.2, 3.5), (5.3, 3.5, 7.2, 3.5)]
rows(g, (-X, X), (0, 12.6), 0, 7, 2.8, holes=c, base=TRAV, alt=TRAV2, seed=31); lowwall(g, (-X, 0), (0, 12.6), 0, [c[0]]); lowwall(g, (0, X), (0, 12.6), 0, [c[1]])
for i, q in enumerate(c): ring(g, q, -.4, .3, 1.0, 13, base=MAR, alt=MAR2, seed=32+i); g.box('stone', lin(MAR), (q[0]-.55, q[0]+.55), (0, .55), (10.5, 12.0), skip='B', bevel=.12)
blockrow(g, (-X, X), (-2, .5), (12.6, 13.5), 7, MAR2, TRAV2, 33, skip='BLR'); blockrow(g, (-X, X), (-2, .9), (14.3, 15.2), 6, MAR, MAR2, 34, skip='BLR'); g.box('stone', lin(PLRED), (-X, X), (-1, .2), (13.5, 14.3), low=False, bevel=0); tbox(g, 'red', (-X, X), (-1, .2), (13.5, 14.3), 'BLRTD')
for i in range(14): x = -X + .75 + i*1.507; g.box('gold', lin(GOLD), (x-.22, x+.22), (0, .26), (13.65, 14.15), low=False, bevel=.05)
rows(g, (-X, X), (15.2, 19), -.3, 2, 3.0, base=TRAV, alt=TRAV2, seed=36); lowwall(Group.all[-1] if 0 else g, (-X, X), (15.2, 19), -.3); blockrow(g, (-X, X), (-2, .5), (19, 20), 6, MAR, MAR2, 37, skip='BLR')
g = Group('arcin', [T(x=-5.3), T(x=5.3)]); reveal(g, (0, 3.5, 7.2, 3.5), -2.6, 0, base=TRAV, alt=TRAV2, seed=38); blockrow(g, (-3.5, 3.5), (-2.6, .3), (0, .5), 3, MAR, MAR2, 39, skip='BDLR')
def column(name, h, r, seed=0):
    g = Group(name)
    if name == 'cols':  # колонны трибун целиком на полосах: их десятки, вторая сетка каждой ни к чему
        def ln(kind, col, prof, n=10): [face(g, 'light', [V3((q*math.cos(2*math.pi*(i+e)/n), q*math.sin(2*math.pi*(i+e)/n), z)) for q, z, e in ((r0,z0,0), (r0,z0,1), (r1,z1,1), (r1,z1,0))], [(i*r0*.63, 0), ((i+1)*r0*.63, 0), ((i+1)*r0*.63, max(.1, z1-z0)), (i*r0*.63, max(.1, z1-z0))]) for (r0, z0), (r1, z1) in zip(prof, prof[1:]) for i in range(n)]
        g.lathe = ln
    g.box('stone', lin(MAR2), (-r*1.45, r*1.45), (-r*1.45, r*1.45), (0, r*.7), skip='D', bevel=.1); g.lathe('stone', lin(MAR), [(r*1.4, r*.7), (r*1.4, r*1.1), (r*1.05, r*1.4)], n=10); z0, z1 = r*1.4, h - r*2.3; hi = 40; f = lambda a, k: r*(1.0 - .1*k)*(1 - .07*(.5 + .5*math.cos(a*16)))
    F = lambda i, k: V3((f(2*math.pi*i/160, k)*math.cos(2*math.pi*i/160), f(2*math.pi*i/160, k)*math.sin(2*math.pi*i/160), z0 + (z1-z0)*k)); g.solid('stone', lin(MAR), [[F(i,0), F(i+1,0), F(i+1,1), F(i,1)] for i in range(160)], 0)
    n = 12; W_ = lambda i, k, m=1: V3((r*(1-.1*k)*m*math.cos(2*math.pi*i/n), r*(1-.1*k)*m*math.sin(2*math.pi*i/n), z0 + (z1-z0)*k)); [face(g, 'flute', [W_(i,0), W_(i+1,0), W_(i+1,1), W_(i,1)], [(i*8/n,0), ((i+1)*8/n,0), ((i+1)*8/n,3), (i*8/n,3)], None, [V3((W_(j,0).x, W_(j,0).y, .01)) for j in (i, i+1, i+1, i)]) for i in range(n)]
    g.lathe('gold', lin(GOLD), [(r*1.02, z1), (r*1.02, z1 + r*.3)], n=10); g.lathe('stone', lin(MAR), [(r*.95, z1 + r*.3), (r*1.1, z1 + r*.9), (r*1.45, z1 + r*1.7)], n=10)
    for k in range(8): a = math.pi*k/4 + .39; g.solid('stone', lin(MAR2), [[V3(((r*q + .06)*math.cos(a+w), (r*q + .06)*math.sin(a+w), z1 + r*z)) for q, w, z in ((1.0,-.28,.35), (1.0,.28,.35), (1.22,.2,1.1), (1.45,0,1.5), (1.22,-.2,1.1))]], 0)
    g.box('stone', lin(MAR), (-r*1.5, r*1.5), (-r*1.5, r*1.5), (z1 + r*1.7, h), skip='', bevel=.1)
begin('Arena_ColumnS'); column('cols', 12.6, .8)
# ---------- ворота: башни x от 9 до 20, проём 16.8 x 19, балкон на 25.5
begin('Arena_Gate'); c = (0, 8.4, 10.6, 8.4); g = Group('gatemid')
rows(g, (-9.6, 9.6), (0, 24.3), 0, 13, 3.2, holes=[c], base=TRAV, alt=TRAV2, seed=51); lowwall(g, (-9.6, 9.6), (0, 24.3), 0, [c]); ring(g, c, -.5, .8, 2.1, 19, base=MAR, alt=MAR2, key=GOLD, seed=52, bevel=.18); g2 = g
g = Group('gatein'); reveal(g, c, -6, 0, base=TRAV2, alt=(120,94,70), seed=53)
g = Group('tower', [T(x=-14.6), T(x=14.6)]); X = 5.4; Y = 1.6
rows(g, (-X, X), (3, 24.3), Y, 11, 3.0, base=TRAV, alt=TRAV2, seed=54); lowwall(g, (-X, X), (3, 24.3), Y)
for z0, z1, d, co in ((0, 2.2, 1.0, TRAV2), (2.2, 3, .55, MAR)): blockrow(g, (-X-d, X+d), (Y-3, Y+d+1.4), (z0, z1), 4, co, TRAV2 if z0 else (126,100,76), 55, skip='BD', bevel=.2)
rows(g, (-X, X), (28.2, 35.6), Y-.4, 4, 3.0, base=TRAV, alt=TRAV2, seed=56); lowwall(g, (-X, X), (28.2, 35.6), Y-.4)
g.quad([(3.1,Y-.18,29.3), (-3.1,Y-.18,29.3), (-3.1,Y-.18,34.5), (3.1,Y-.18,34.5)]); g.solid('gold', lin(GOLD), [[V3((x, Y-.3, z)) for x, z in ((3.1,29.3), (-3.1,29.3), (-3.1,34.5), (3.1,34.5))]], 0); g.solid('plaster', lin(PLRED), [[V3((x, Y-.26, z)) for x, z in ((2.85,29.55), (-2.85,29.55), (-2.85,34.25), (2.85,34.25))]], 0); disc(g, 'gold', GOLD, 0, 31.9, 1.75, (Y-.6, Y-.18)); disc(g, 'tile', (120,34,32), 0, 31.9, 1.4, (Y-.6, Y-.14), 0)
g.prism('gold', lin(GOLD), [(1.25*(1 if i % 2 == 0 else .42)*math.sin(math.pi*i/8), 31.9 + 1.25*(1 if i % 2 == 0 else .42)*math.cos(math.pi*i/8)) for i in range(16)], (Y-.6, Y-.1), .03, low='')
blockrow(g, (-X-.3, X+.3), (Y-4, Y+.7), (35.6, 36.4), 4, MAR2, TRAV2, 57, skip='BD'); blockrow(g, (-X-.9, X+.9), (Y-6, Y+1.4), (36.4, 37.6), 4, MAR, MAR2, 58, skip='B'); blockrow(g, (-3.4, 3.4), (Y-5, Y-.6), (37.6, 40), 3, MAR2, TRAV2, 59, skip='BD')
for s in (-1, 1): h = Group('towerside%d' % s, [T(x=-14.6), T(x=14.6)]); h.T = RZ(-90*s); rows(h, (-2.2, 2.2) , (3, 35.6), X, 17, 2.4, base=TRAV, alt=TRAV2, seed=61); face(h, 'wall', [(-2.2,X,3), (2.2,X,3), (2.2,X,35.6), (-2.2,X,35.6)], [(-2.2,3), (2.2,3), (2.2,35.6), (-2.2,35.6)], (0,1,0)); h.T = Matrix()
g = Group('entab', [T(x=-14.6), T(x=14.6)]); e = 6.3  # антаблемент над колоннами башни
blockrow(g, (-e, e), (0, 4.6), (24.3, 25.3), 4, MAR2, TRAV2, 62, skip='B'); g.box('plaster', lin(PLRED), (-e+.2, e-.2), (0, 4.3), (25.3, 26.9), skip='BTD', bevel=0); blockrow(g, (-e-.6, e+.6), (0, 5.3), (26.9, 28.2), 4, MAR, MAR2, 63, skip='B', bevel=.2)
for i in range(7): disc(g, 'gold', GOLD, -5.1 + 1.7*i, 26.1, .5, (4.0, 4.42)); 
column('colg', 21.3, 1.25); MODEL['Arena_Gate'] = [m for m in MODEL['Arena_Gate'] if m[0] != 'colg'] + [('colg', T(s*14.6 + k*4.1, 3.0, 3.0)) for s in (-1, 1) for k in (-1, 1)]
# балкон глашатая и стена за ним
g = Group('balcony'); blockrow(g, (-9.2, 9.2), (-6, 5.2), (24.3, 25.5), 7, MAR, MAR2, 71, skip='B', bevel=.2)
for x in (-7.6, -4.4, 4.4, 7.6): g.prism('stone', lin(MAR2), [(x-.6, 21.6), (x+.6, 21.6), (x+.6, 24.3), (x-.6, 24.3)], (0, 3.4), .25, low='FS'); g.prism('gold', lin(GOLD), [(x + .38*math.cos(2*math.pi*i/12), 23.2 + .38*math.sin(2*math.pi*i/12)) for i in range(12)], (3, 3.5), .06, low='')
g.box('stone', lin(MAR), (-9.2, 9.2), (4.0, 5.1), (28.0, 28.7), bevel=.14); g.box('stone', lin(MAR2), (-9.2, 9.2), (4.1, 5.0), (25.5, 25.9), skip='BD', bevel=.1)
g = Group('balus', [T(-7.7 + 1.4*i, 4.55, 25.9) for i in range(12)]); g.lathe('stone', lin(MAR), [(.42,0), (.36,.15), (.55,.7), (.5,1.0), (.26,1.5), (.3,1.85), (.42,2.1)], n=6)
g = Group('backwall'); c2 = (0, 5.2, 33.2, 4.2); rows(g, (-9.6, 9.6), (25.5, 41.2), -5.2, 8, 3.2, holes=[c2], base=TRAV, alt=TRAV2, seed=72)
A_ = lambda a, b, c_, d: face(g, 'wall', [(a,-5.2,c_), (b,-5.2,c_), (b,-5.2,d), (a,-5.2,d)], [(a,c_), (b,c_), (b,d), (a,d)], (0,1,0)); A_(-9.6, -5.2, 25.5, 41.2); A_(5.2, 9.6, 25.5, 41.2); P = [(-5.2*math.cos(math.pi*i/8), 33.2 + 4.2*math.sin(math.pi*i/8)) for i in range(9)]
for (a, za), (b, zb) in zip(P, P[1:]): face(g, 'wall', [(a,-5.2,za), (b,-5.2,zb), (b,-5.2,41.2), (a,-5.2,41.2)], [(a,za), (b,zb), (b,41.2), (a,41.2)], (0,1,0))
ring(g, c2, -5.6, -4.8, 1.2, 15, base=MAR, alt=MAR2, key=GOLD, seed=73)
g = Group('ped'); blockrow(g, (-10.2, 10.2), (-7, -4.2), (41.2, 42.4), 6, MAR, MAR2, 74, skip='B', bevel=.18)  # фронтон
g.prism('stone', lin(PLRED), [(-9.4, 42.4), (9.4, 42.4), (0, 47.0)], (-7, -4.9), .02, low='F'); disc(g, 'gold', GOLD, 0, 44.1, 1.3, (-5.2, -4.72)); disc(g, 'tile', (120,34,32), 0, 44.1, 1.0, (-5.2, -4.68), 0); g.prism('gold', lin(GOLD), [(.9*(1 if i % 2 == 0 else .42)*math.sin(math.pi*i/8), 44.1 + .9*(1 if i % 2 == 0 else .42)*math.cos(math.pi*i/8)) for i in range(16)], (-5.2, -4.64), .02, low='')
for s in (-1, 1):
    for i in range(5):
        for q in (-1, 1): t = i/4; x, z = s*(2.0 + 3.6*t), 43.5 - .5*t; flat(g, 'gold', lin(GOLD), [V3((x, -4.72, z)), V3((x + s*.5, -4.72, z + q*.45)), V3((x + s*1.0, -4.72, z + q*.3)), V3((x + s*.6, -4.72, z))])
    f = [(s*10.6, 42.2), (0, 47.4), (0, 48.8), (s*10.6, 43.4)]; g.prism('stone', lin(MAR), f if s > 0 else f, (-7, -4.1), .15, low='FS')
# ---------- полог на балконе, створка, навес
begin('Arena_Drape'); g = Group('drape'); PU, PU2 = (96,38,108), (70,26,84)  # пурпурный занавес за глашатаем
surf(g, 'cloth', lambda u, v: lin(GOLD) if v < .05 else lin(PU if int(u*22) % 2 else PU2), lambda u, v: V3((-5 + 10*u, .35*math.sin(u*math.pi*11), 12*v)), (88, 20), (22, 2), size=(10, 12))
begin('Arena_Leaf'); g = Group('leaf'); L = 8.35; top = lambda x: 10.6 + math.sqrt(max(0, 8.4**2 - (8.4 - x)**2)); n = 6; RR = random.Random(9)
for sd in (0, 1):
    g.T = Matrix() if sd == 0 else T(L, 0) @ RZ(180) @ Matrix()  # обе стороны
    X_ = (lambda x: x) if sd == 0 else (lambda x: L - x); tp = lambda x: top(X_(x))
    g.solid('wood', lin((58,38,30)), [[V3((x, .3, z)) for x, z in [(0,0)] + [(L*i/16, tp(L*i/16)-.02) for i in range(17)] + [(L,0)]]], 0)
    for i in range(n): x0, x1 = L*i/n + .05, L*(i+1)/n - .05; g.prism('wood', tint(RR, (140,88,52), (96,60,40), .8), [(x0,.1), (x1,.1), (x1,tp(x1)-.05), ((x0+x1)/2, tp((x0+x1)/2)-.05), (x0,tp(x0)-.05)], (.1,.6), .08, low='')
    for z in (1.6, 6.0, 10.2):
        g.box('gold', lin((84,78,80)), (.05, L-.05), (.3, .72), (z-.5, z+.5), low=False, bevel=.08)
        for k in range(7): x = .7 + k*1.16; disc(g, 'gold', BRZL, x, z, .24, (.5, .92), .08, 10)
    for x in (.35, L-.35): g.box('gold', lin((84,78,80)), (x-.32, x+.32), (.3, .7), (.05, tp(x)-.25), low=False, bevel=.08)
    disc(g, 'gold', BRZ, L/2, 8.1, 1.15, (.4, .85), .12); disc(g, 'gold', BRZL, L/2, 8.1, .8, (.4, 1.0), .2); disc(g, 'gold', (70,52,40), L/2, 7.9, .28, (.4, 1.03), .02)
    for s in (-1, 1): disc(g, 'gold', (60,40,34), L/2 + s*.3, 8.35, .12, (.4, 1.04), 0, 8)
    for i in range(12): a = 2*math.pi*i/12; g.prism('gold', lin(GOLD), [(L/2 + r*math.cos(a+d), 8.1 + r*math.sin(a+d)) for r, d in ((1.05,-.16), (1.5,0), (1.05,.16))], (.4, .8), .04, low='')
    g.quad([(x, .62, z) for x, z in [(0,0)] + [(L*i/8, tp(L*i/8)) for i in range(9)] + [(L,0)]], [(x, z) for x, z in [(0,0)] + [(L*i/8, tp(L*i/8)) for i in range(9)] + [(L,0)]])
g.T = Matrix(); poly(g, [(L,-.62,0), (L,.62,0), (L,.62,top(L)), (L,-.62,top(L))], [(0,0), (1.2,0), (1.2,19), (0,19)], (1,0,0)); g.box('wood', lin((90,56,38)), (L-.4, L), (-.6,.6), (0, 18.8), low=False, bevel=.05)
begin('Arena_Awning'); g = Group('awn'); f = lambda u, v: V3((-8.6 + 17.2*u, 17*v, -4.6*v - 1.7*math.sin(math.pi*v)*.9 - .9*math.sin(math.pi*u)*(.4 + .6*v)))
surf(g, 'cloth', lambda u, v: lin(GOLD) if v > .955 else lin((172,46,40) if int(u*10) % 2 else (240,224,186)), f, (40, 24), (10, 6), size=(17, 18))
begin('Arena_Mast'); g = Group('mast'); g.lathe('wood', lin(OAK2), [(.42, -6), (.34, 5), (.26, 8)], n=6, hin=16); g.lathe('gold', lin(GOLD), [(.3, 8), (.55, 8.4), (.45, 8.9), (.02, 9.6)], n=6, hin=16)
begin('Arena_Pennant'); pennant('pen', (172,42,38))
import setkit; setkit.DENSITY.update(leaf=1.1)
kit.FILL = True; finish('Arena', out, tex, '_arena.glb', cage=.45, ray=1.2)
