"""Галерея с арками уровней, комната с платформой и ложа императора: python gallery.py <папка> [размер].
Детали галереи построены вокруг середины арены: y это расстояние от неё, сегмент занимает 22,5 градуса (Shared/ArenaMap)."""
from stone import *
out = sys.argv[1]; tex = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
TA = math.tan(math.radians(11.25)); RI, RO, CB, BARS_, PAD_ = 84, 100, 56, 67, 75.5; HI = 21
MAR, MAR2 = (236,222,194), (204,184,150); PUR, PUR2 = (104,42,116), (74,28,88)
RZ = lambda d: Matrix.Rotation(math.radians(d), 4, 'Z')
def disc(g, kind, col, x, z, r, y, bev=.06, n=18): g.prism(kind, lin(col), [(x + r*math.cos(2*math.pi*i/n), z + r*math.sin(2*math.pi*i/n)) for i in range(n)], y, bev, low='')
def halfcol(g, x, y, h, r, seed):
    """полуколонна у стыка сегментов, лицом в +y"""
    B = lambda w, d, z0, z1, c: g.box('stone', lin(c), (x-w, x+w), (y-.6, y+d), (z0, z1), skip='BD', bevel=.13)
    B(r*1.5, r*1.5, 0, 1.2, HY2); B(r*1.3, r*1.3, 1.2, 1.8, HYL); R_ = random.Random(seed); n = 5
    for i in range(n): a, b = 1.8 + (h-3.6)*i/n, 1.8 + (h-3.6)*(i+1)/n; g.box('stone', tint(R_, BRICK if i in (1,3) else HY, BRICK2 if i in (1,3) else HY2, .7), (x-r, x+r), (y-.6, y+r), (a+.03, b-.03), low=False, bevel=.14)
    tbox(g, 'wall', (x-r, x+r), (y-.6, y+r), (1.8, h-1.8), 'BTD', wall=True); B(r*1.25, r*1.25, h-1.8, h-1.2, HYL); B(r*1.6, r*1.6, h-1.2, h, HY)
# ---------- передняя стена с аркой уровня, лицом наружу, в галерею
ZV = 13.2  # выше стены закрыты сводом: их плоскость там не строим, иначе она рябит сквозь него
W = RI*TA + .05; c = (0, 6, 6.2, 6)
begin('Ring_Front'); g = Group('front'); g.T = T(0, RI)
rows(g, (-W, W), (0, HI), 0, 13, 3.1, holes=[c], seed=61, bands=(3, 8), depth=1.1); lowwall(g, (-W, W), (0, ZV), 0, [c])
ring(g, c, 0, .7, 1.7, 17, base=MAR, alt=HYL, key=GOLD, seed=62, bevel=.17, z0=0)
for s in (-1, 1):
    g.box('stone', lin(MAR2), tuple(sorted((s*5.8, s*8.2))), (-.6, 1.1), (5.7, 6.4), skip='B', bevel=.14)
    halfcol(g, s*(W - 1.9), 0, 13.2, 1.15, 63 + s)
    x = s*11.4  # щит со скрещёнными мечами над доской и факелом
    for q in (-1, 1): g.prism('gold', lin((168,170,178)), [(x + q*(-1.9) + k*.16, 10.0) for k in (-1, 1)] + [(x + q*1.9 + .16, 13.6), (x + q*2.05, 14.1), (x + q*1.9 - .16, 13.7)], (.0, .32), .03, low='')
    disc(g, 'gold', BRZL, x, 12.0, 1.55, (0, .5)); disc(g, 'plaster', PLRED, x, 12.0, 1.25, (0, .56), 0); disc(g, 'gold', GOLD, x, 12.0, .45, (0, .85), .12)
    for i in range(8): a = math.pi*i/4; g.prism('gold', lin(GOLD), [(x + r_*math.cos(a+d), 12.0 + r_*math.sin(a+d)) for r_, d in ((.5,-.2), (1.15,0), (.5,.2))], (0, .62), .02, low='')
    g.quad([(x + 1.55*math.cos(2*math.pi*i/12), .5, 12 + 1.55*math.sin(2*math.pi*i/12)) for i in range(12)][::-1])
g.box('gold', lin(BRZ), (-4.7, 4.7), (.3, 1.35), (13.7, 16.2), skip='B', bevel=.12); g.box('stone', lin((56,42,40)), (-4.35, 4.35), (.5, 1.42), (14.0, 15.9), low=False, bevel=.04)  # место для имени уровня
g = Group('frontin'); g.T = T(0, RI); reveal(g, c, -2.2, 0, base=HYL, alt=HY, seed=64); blockrow(g, (-6, 6), (-2.2, 1.6), (0, .22), 5, HYL, HY, 65, skip='BD')
# ---------- наружная стена, лицом внутрь: ниша с крашеной штукатуркой и лавкой
W2 = RO*TA + .1; n_ = (0, 7.5, 6.5, 5.5)
begin('Ring_Out'); g = Group('outer'); g.T = T(0, RO) @ RZ(180)
rows(g, (-W2, W2), (0, HI), 0, 13, 3.1, holes=[n_], seed=71, bands=(3, 8), depth=1.1); lowwall(g, (-W2, W2), (0, ZV), 0, [n_]); ring(g, n_, 0, .3, 1.25, 21, key=HYL, seed=72)
g = Group('outin'); g.T = T(0, RO) @ RZ(180); D = -1.5; reveal(g, n_, D, 0, seed=74); P = [(-7.7,0)] + [(-7.7*math.cos(math.pi*i/8), 6.5 + 5.7*math.sin(math.pi*i/8)) for i in range(9)] + [(7.7,0)]  # с запасом за края проёма: иначе по дуге светятся щели
g.solid('plaster', lin(PLRED), [[V3((8,D,2.8)), V3((-8,D,2.8)), V3((-8,D,13)), V3((8,D,13))]], 0); g.solid('plaster', lin((58,40,38)), [[V3((8,D,0)), V3((-8,D,0)), V3((-8,D,2.8)), V3((8,D,2.8))]], 0); g.quad([(a, D, b) for a, b in P])
for z in (2.75, 3.1): g.box('gold', lin((206,160,84)), (-7.6, 7.6), (D, D+.03), (z, z+.14), low=False, bevel=0)
def gladiator(g, x, s, col):  # роспись: силуэт бойца со щитом и мечом
    Y = D + .05; f = lambda pts, c_: flat(g, 'plaster', lin(c_), [V3((x + s*a, Y + c_[0]*1e-5, 3.4 + b)) for a, b in pts]); SK, DK = (222,164,108), (84,30,28)
    f([(-.5,0), (-.1,0), (.0,2.3), (-.35,2.4)], SK); f([(.75,0), (1.15,0), (.55,2.4), (.1,2.3)], SK); f([(-.6,2.0), (.8,2.0), (.45,3.2), (-.35,3.2)], col); f([(-.45,3.1), (.5,3.1), (.72,4.7), (-.62,4.7)], SK); f([(-.28,4.75), (.32,4.75), (.34,5.55), (-.3,5.55)], (214,164,80)); f([(-.6,5.3), (.62,5.3), (.6,5.5), (-.6,5.5)], (214,164,80)); f([(-.3,5.5), (.35,5.5), (.05,6.2), (-.55,6.0)], col)
    f([(-.55,4.6), (-1.5,5.3), (-1.6,5.05), (-.55,4.1)], SK); f([(-1.5,5.0), (-1.4,5.0), (-2.0,7.0), (-2.12,6.9)], (236,226,206)); f([(.7,2.3), (1.9,2.3), (1.9,4.7), (.7,4.7)], DK); f([(.82,2.42), (1.78,2.42), (1.78,4.58), (.82,4.58)], col); f([(1.15,3.35), (1.45,3.35), (1.45,3.65), (1.15,3.65)], (214,164,80))
gladiator(g, -3.4, -1, (196,150,70)); gladiator(g, 3.4, 1, (58,120,150))
g.box('stone', lin(HYL), (-5.6, 5.6), (D, 1.2), (1.5, 1.95), skip='BD', bevel=.12); [g.box('stone', lin(HY), (x-.6, x+.6), (D, .9), (0, 1.5), skip='BTD', bevel=.1) for x in (-4.2, 0, 4.2)]
# ---------- свод галереи: бочка между стенами, подпружная арка у стыка
begin('Ring_Vault'); g = Group('rvault'); RR = random.Random(81); YM, HW, ZS, RS = (RI+RO)/2, (RO-RI)/2, 13.2, 6.9
def BV(s, th, d=0): y = YM - (HW+d)*math.cos(th); return V3((s*y*TA, y, ZS + (RS+d)*math.sin(th)))
n = 16
for k in range(n):
    t0, t1 = math.pi*k/n + .008, math.pi*(k+1)/n - .008; m = 9; e = [-1] + [-1 + 2*(i + (.5 if k % 2 else 0) + RR.uniform(-.12,.12))/m for i in range(0 if k % 2 else 1, m)] + [1]; e = sorted(set(max(-1, min(1, v)) for v in e))
    g.solid('stone', lin(SANDM), [[BV(-1,t0-.01,.25), BV(1,t0-.01,.25), BV(1,t1+.01,.25), BV(-1,t1+.01,.25)]], 0)
    for a, b in zip(e, e[1:]):
        if b - a > .02: j = -RR.uniform(0, .12); br = k in (3, 4, 11, 12); slab(g, 'stone', tint(RR, BRICK if br else HY, BRICK2 if br else HY2, .8), [BV(a+.003,t0,j), BV(b-.003,t0,j), BV(b-.003,t1,j), BV(a+.003,t1,j)], [BV(a+.003,t0,.7), BV(b-.003,t0,.7), BV(b-.003,t1,.7), BV(a+.003,t1,.7)], .1)
for k in range(10):
    t0, t1 = math.pi*k/10, math.pi*(k+1)/10; q = [BV(-1,t0), BV(1,t0), BV(1,t1), BV(-1,t1)]; va, vb = vault_v(k, (2, 7)); N = lambda t_: V3((0, math.cos(t_)/HW, -math.sin(t_)/RS)).normalized(); face(g, 'wall', q, [(q[0].x, va), (q[1].x, va), (q[2].x, vb), (q[3].x, vb)], V3((0, YM, ZS)) - (q[0]+q[2])/2, [N(t0), N(t0), N(t1), N(t1)])
begin('Ring_Rib'); g = Group('rrib'); g.T = RZ(-11.25) @ T(0, YM/math.cos(math.radians(11.25))) @ RZ(90); hw = HW/math.cos(math.radians(11.25)); E = lambda th, d: (-(hw+d)*math.cos(th), ZS + (RS+d)*math.sin(th)); m = 17; RR = random.Random(82)
for i in range(m): t0, t1 = math.pi*i/m + .008, math.pi*(i+1)/m - .008; g.prism('stone', tint(RR, HYL, HY, .8), [E(t0,-.75), E(t1,-.75), E(t1,.3), E(t0,.3)], (-.95, .95), .15, low='')
for i in range(10):
    p, q, P, Q_ = (E(math.pi*j/10, d) for d in (-.75, .3) for j in (i, i+1)); f = lambda a_, yy: (a_[0], yy, a_[1]); t = i*2.4; face(g, 'vous', [f(p,-.95), f(q,-.95), f(q,.95), f(p,.95)], [(t,0), (t+2.4,0), (t+2.4,1.9), (t,1.9)], V3((-(p[0]+q[0])/2, 0, ZS - (p[1]+q[1])/2)))
    for s in (-1, 1): face(g, 'vous', [f(p,s*.95), f(q,s*.95), f(Q_,s*.95), f(P,s*.95)], [(t,0), (t+2.4,0), (t+2.4,1.05), (t,1.05)], (0,s,0))
g = Group('rcol'); g.T = RZ(-11.25) @ T(0, RO/math.cos(math.radians(11.25))) @ RZ(180); halfcol(g, 0, 0, 13.2, 1.3, 73)  # столб под аркой один на стык
# ---------- пол сегмента: плиты веером
begin('Ring_Floor'); g = Group('rfloor'); RR = random.Random(83); FP = lambda s, y, z=0: V3((s*y*TA, y, z)); g.solid('stone', lin((172,140,96)), [[FP(-1,RI,-.16), FP(1,RI,-.16), FP(1,RO,-.16), FP(-1,RO,-.16)]], 0)
for j in range(4):
    y0, y1 = RI + 4*j, RI + 4*j + 4; n = RR.choice((6,7,8)); e = [-1] + [-1 + 2*(i + RR.uniform(-.18,.18))/n for i in range(1, n)] + [1]
    for a, b in zip(e, e[1:]): z = RR.uniform(-.1,.04); d = .004; q = [(a+d, y0+.12), (b-d, y0+.12), (b-d, y1-.12), (a+d, y1-.12)]; slab(g, 'stone', tint(RR, (164,142,114), (118,100,82), .9), [FP(s, y, z + RR.uniform(-.05,.03)) for s, y in q], [FP(s, y, -.6) for s, y in q], .14)
face(g, 'floor', [FP(-1,RI), FP(1,RI), FP(1,RO), FP(-1,RO)], [(p.x, p.y) for p in (FP(-1,RI), FP(1,RI), FP(1,RO), FP(-1,RO))], (0,0,1))
# ---------- комната уровня: боковые стены, задняя, свод с люком над платформой
begin('Cell_Side'); g = Group('cside'); L = (RI - 1.6 - CB)/math.cos(math.radians(11.25)); g.T = RZ(-11.25) @ T(-.9, CB/math.cos(math.radians(11.25)) + L/2) @ RZ(90)  # правая стена, лицом в комнату; левая это её отражение, поэтому стена симметрична
rows(g, (-L/2, L/2), (0, HI), 0, 13, 3.0, seed=91, bands=(3, 8), depth=.9); lowwall(g, (-L/2, L/2), (0, HI), 0)
begin('Cell_SideL'); g = Group('csidel'); g.T = RZ(11.25) @ T(.9, CB/math.cos(math.radians(11.25)) + L/2) @ RZ(-90); rows(g, (-L/2, L/2), (0, HI), 0, 13, 3.0, seed=92, bands=(3, 8), depth=.9); lowwall(g, (-L/2, L/2), (0, HI), 0)
begin('Cell_Back'); g = Group('cback'); g.T = T(0, CB); WB = CB*TA + .2; cb = (0, 7, 5.5, 6); rows(g, (-WB, WB), (0, HI), 0, 13, 3.0, holes=[cb], seed=93, bands=(3,8), depth=1.0); lowwall(g, (-WB, WB), (0, HI), 0, [cb]); ring(g, cb, 0, .4, 1.4, 19, key=HYL, seed=94)
g = Group('cbackin'); g.T = T(0, CB); reveal(g, cb, -1.2, 0, seed=95); g.solid('plaster', lin((86,30,30)), [[V3((8,-1.2,0)), V3((-8,-1.2,0)), V3((-8,-1.2,12)), V3((8,-1.2,12))]], 0); P = [(-7,0)] + [(-7*math.cos(math.pi*i/8), 5.5 + 6*math.sin(math.pi*i/8)) for i in range(9)] + [(7,0)]; g.quad([(a, -1.2, b) for a, b in P])
RR = random.Random(96)  # следы когтей
for k in range(5):
    x0, z0, a = RR.uniform(-4.5,4), RR.uniform(3,8), RR.uniform(-.4,.4)
    for i in range(4): p = [(x0 + i*.42 + t*2.2*math.sin(a), z0 - t*2.6 + i*.1) for t in (0, .5, 1)]; flat(g, 'plaster', lin((206,176,142)), [(p[0][0]-.02,-1.15,p[0][1]), (p[1][0]-.09,-1.15,p[1][1]), (p[2][0],-1.15,p[2][1]), (p[1][0]+.09,-1.15,p[1][1])])
begin('Cell_Front'); g = Group('cfront'); g.T = T(0, RI - 2.2) @ RZ(180); WF = (RI - 2.2)*TA - .6; rows(g, (-WF, WF), (0, HI), 0, 13, 3.0, holes=[c], seed=99, bands=(3, 8), depth=.9); lowwall(g, (-WF, WF), (0, HI), 0, [c]); ring(g, c, 0, .35, 1.3, 17, key=HYL, seed=100, z0=0)  # передняя стена изнутри
begin('Cell_Floor'); g = Group('cfloor'); HP = 6.5; Y0_, Y1_ = PAD_ - HP, PAD_ + HP  # пол комнаты, вокруг платформы вырез
for q in ([(-CB*TA, CB), (CB*TA, CB), (Y0_*TA, Y0_), (-Y0_*TA, Y0_)], [(-Y1_*TA, Y1_), (Y1_*TA, Y1_), (RI*TA, RI), (-RI*TA, RI)], [(HP, Y0_), (Y0_*TA, Y0_), (Y1_*TA, Y1_), (HP, Y1_)], [(-Y0_*TA, Y0_), (-HP, Y0_), (-HP, Y1_), (-Y1_*TA, Y1_)]):
    g.solid('stone', lin((164,142,114)), [[V3((a, b, 0)) for a, b in q]], 0); face(g, 'floor', [(a, b, 0) for a, b in q], q, (0,0,1))
begin('Cell_Roof'); g = Group('croof'); HC_ = 6.6; RR = random.Random(97)  # плоский потолок на балках, над платформой открытый люк
def beam(x, y, z, c): g.box('wood', lin(c), x, y, z, skip='T', bevel=.12)
for y0, y1 in ((CB, PAD_-HC_), (PAD_+HC_, RI)):
    n = max(1, round((y1-y0)/1.5))
    for i in range(n): a, b = y0 + (y1-y0)*i/n, y0 + (y1-y0)*(i+1)/n; g.box('wood', tint(RR, OAK, OAK2, .9), (-b*TA, b*TA), (a+.04, b-.04), (HI-3.0, HI-2.5), low=False, bevel=.08)
    face(g, 'wood', [(-y0*TA,y0,HI-3), (y0*TA,y0,HI-3), (y1*TA,y1,HI-3), (-y1*TA,y1,HI-3)], [(-y0*TA,y0), (y0*TA,y0), (y1*TA,y1), (-y1*TA,y1)], (0,0,-1))
for s in (-1, 1):
    y0, y1 = PAD_-HC_, PAD_+HC_; q = [(s*HC_,y0), (s*y0*TA,y0), (s*y1*TA,y1), (s*HC_,y1)]; g.solid('wood', lin(OAK), [[V3((a,b,HI-3)) for a, b in q], [V3((a,b,HI-2.5)) for a, b in q]], 0); face(g, 'wood', [(a,b,HI-3) for a, b in q], q, (0,0,-1))
for y in (PAD_-HC_-.5, PAD_+HC_-.3): beam((-y*TA, y*TA), (y, y+.9), (HI-4.0, HI-3.0), OAK2)
for s in (-1, 1): beam((s*(HC_+.45)-.45, s*(HC_+.45)+.45), (PAD_-HC_, PAD_+HC_), (HI-3.9, HI-3.0), OAK2)
for a, b in (((-HC_, HC_), (PAD_-HC_-.05, PAD_-HC_+.1)), ((-HC_, HC_), (PAD_+HC_-.1, PAD_+HC_+.05))): g.box('gold', lin(IRONC), a, b, (HI-3.6, HI+1), skip='TD', bevel=.03)
for s in (-1, 1): g.box('gold', lin(IRONC), tuple(sorted((s*HC_-.08*s, s*HC_+.08*s))), (PAD_-HC_, PAD_+HC_), (HI-3.6, HI+1), skip='TD', bevel=.03)
# ---------- платформа подъёмника: дубовый щит в железной раме, по углам кольца; решётка клетки
begin('Cell_Pad'); g = Group('cpad'); RR = random.Random(98); P_ = 6
for i in range(8): a, b = -P_ + 12*i/8, -P_ + 12*(i+1)/8; g.box('wood', tint(RR, (156,102,62), OAK, .9), (a+.05, b-.05), (-P_+.2, P_-.2), (.05, .5), low=False, bevel=.08)
g.box('wood', None, (-P_, P_), (-P_, P_), (0, .52), skip='D', hi=False)
for a, b in (((-P_,P_), (-P_,-P_+.8)), ((-P_,P_), (P_-.8,P_)), ((-P_,-P_+.8), (-P_,P_)), ((P_-.8,P_), (-P_,P_))): g.box('gold', lin(IRONC), a, b, (0, .62), low=False, bevel=.07)
for i in range(7):
    for s in (-1, 1): t = -5.1 + 1.7*i; g.box('gold', lin(BRZL), (t-.14, t+.14), (s*5.6-.14, s*5.6+.14), (.5, .74), low=False, bevel=.07); g.box('gold', lin(BRZL), (s*5.6-.14, s*5.6+.14), (t-.14, t+.14), (.5, .74), low=False, bevel=.07)
def fl(kind, col, pts, z): g.solid(kind, col, [[V3((a, b, z)) for a, b in pts]], 0)
ro = lambda r, n, k=0: [(r*math.cos(2*math.pi*i/n + k), r*math.sin(2*math.pi*i/n + k)) for i in range(n)]
for r, c_, z in ((3.6, GOLD, .53), (3.3, (128,38,32), .54), (1.35, GOLD, .56), (1.1, (128,38,32), .57)): fl('gold' if c_ == GOLD else 'wood', lin(c_), ro(r, 32), z)
for i in range(12): a = math.pi*i/6; fl('gold', lin(GOLD), [(1.5*math.cos(a-.16), 1.5*math.sin(a-.16)), (1.5*math.cos(a+.16), 1.5*math.sin(a+.16)), (3.05*math.cos(a), 3.05*math.sin(a))], .55)
for sx in (-1, 1):
    for sy in (-1, 1): g.box('gold', lin(IRONL), (sx*5.5-.32, sx*5.5+.32), (sy*5.5-.32, sy*5.5+.32), (.6, 1.5), skip='D', bevel=.12)
begin('Cell_Bars'); g = Group('cbars'); g.T = T(0, BARS_); WB = BARS_*TA - 1.1; NB = 13
for i in range(NB): x = -WB + .3 + (2*WB-.6)*i/(NB-1); g.box('gold', tint(RR, IRONC, (112,74,52), .6), (x-.2, x+.2), (-.2, .2), (0, HI-3), skip='TD', bevel=.07); g.box('gold', lin(IRONL), (x-.3, x+.3), (-.3, .3), (8.6, 9.1), low=False, bevel=.1)
for z in (1.0, 6.0, 12.0): g.box('gold', lin(IRONC), (-WB, WB), (-.32, .32), (z, z+.55), skip='LR', bevel=.09)
g.box('gold', lin(IRONL), (-1.5, 1.5), (-.4, .6), (5.4, 7.2), bevel=.12); g.prism('gold', lin((40,34,34)), [(-.2,5.8), (.2,5.8), (.3,6.6), (0,6.9), (-.3,6.6)], (.5, .64), 0, low='')
# ---------- ложа императора: мраморный помост, четыре колонны, пурпурный навес, трон
trims.sheet[0] = 'M'; begin('Arena_Imperial'); g = Group('imp'); X, Y0, Y1 = 9, -9, 1.2  # лицом в +y, к песку; пол на z=0
blockrow(g, (-X, X), (Y0, Y1), (-1.3, 0), 6, MAR, MAR2, 101, skip='B', bevel=.2); g.box('plaster', lin(PUR), (-X+.3, X-.3), (Y0, Y1-.25), (-3.6, -1.3), skip='BTD', bevel=0); blockrow(g, (-X-.2, X+.2), (Y0, Y1+.1), (-4.4, -3.6), 5, MAR2, TRAV2, 102, skip='BD')
for i in range(5): x = -7 + 3.5*i; disc(g, 'gold', GOLD, x, -2.4, .85, (Y1-.3, Y1-.05)); disc(g, 'plaster', PUR2, x, -2.4, .62, (Y1-.3, Y1-.02), 0); disc(g, 'gold', GOLD, x, -2.4, .25, (Y1-.3, Y1+.06), .05)
g.box('stone', lin(MAR), (-X, -2.4), (.2, 1.0), (2.2, 2.8), bevel=.12); g.box('stone', lin(MAR), (2.4, X), (.2, 1.0), (2.2, 2.8), bevel=.12)
g.box('gold', lin(GOLD), (-2.4, 2.4), (.5, .7), (2.3, 2.6), bevel=.05)
for i in range(3): g.box('stone', tint(RR, MAR, MAR2), (-3.4 + .5*i, 3.4 - .5*i), (Y0+.4, -2.2 - 1.3*i), (.4*i, .4*i + .42), skip='BD', bevel=.1)
g.box('plaster', lin((150,36,34)), (-1.5, 1.5), (-1.9, 1.1), (0, .05), skip='D', bevel=0)
# трон: львиные подлокотники, высокая спинка с солнцем
g.box('gold', lin(GOLD), (-1.7, 1.7), (-7.6, -5.0), (1.2, 2.6), skip='D', bevel=.15); g.box('cloth', lin((150,36,34)), (-1.35, 1.35), (-7.0, -4.9), (2.6, 2.95), skip='DB', bevel=.14)
for s in (-1, 1): g.box('gold', lin(GOLD), (s*1.55-.32, s*1.55+.32), (-7.4, -4.9), (2.6, 3.9), skip='D', bevel=.15); g.box('gold', lin(BRZL), (s*1.55-.42, s*1.55+.42), (-5.4, -4.6), (3.4, 4.2), low=False, bevel=.3)
bk = [(-1.7, 1.2), (1.7, 1.2), (1.8, 6.4), (1.1, 7.4), (0, 7.8), (-1.1, 7.4), (-1.8, 6.4)]; g.prism('gold', lin(GOLD), bk, (-8.2, -7.5), .15, low='FS'); g.prism('cloth', lin((150,36,34)), [(a*.76, 3.0 + (b-1.2)*.60) for a, b in bk], (-7.7, -7.4), .1, low='')
for i in range(13): a = math.pi*i/12; g.prism('gold', lin(GOLD), [(1.0*math.cos(a-.10), 7.2 + 1.0*math.sin(a-.10)), (1.0*math.cos(a+.10), 7.2 + 1.0*math.sin(a+.10)), ((1.9 if i % 2 == 0 else 1.5)*math.cos(a), 7.2 + (1.9 if i % 2 == 0 else 1.5)*math.sin(a))], (-8.0, -7.6), .03, low='FB')
g = Group('ibal', [T(s*(3.3 + 1.25*i), .6, 0) for s in (-1, 1) for i in range(5)]); g.lathe('stone', lin(MAR), [(.42,0), (.36,.15), (.55,.75), (.5,1.05), (.26,1.6), (.3,1.95), (.42,2.2)], n=6)
def icol(name, h, r):
    g = Group(name, [T(s*8.1, y) for s in (-1, 1) for y in (-.6, -8.0)]); g.box('stone', lin(MAR2), (-r*1.5, r*1.5), (-r*1.5, r*1.5), (0, r*.8), skip='D', bevel=.1); g.lathe('stone', lin(MAR), [(r*1.35, r*.8), (r*1.35, r*1.2), (r, r*1.5), (r*.86, h - r*2.2)], n=10); g.lathe('gold', lin(GOLD), [(r*.95, h-r*2.2), (r*1.1, h-r*1.9), (r*.95, h-r*1.7), (r*1.45, h-r*.6)], n=10); g.box('stone', lin(MAR), (-r*1.55, r*1.55), (-r*1.55, r*1.55), (h-r*.6, h), bevel=.1)
icol('icol', 11, .62)
g = Group('iroof'); g.box('stone', lin(MAR), (-X-.3, X+.3), (Y0-.2, Y1+.2), (11, 11.9), skip='', bevel=.15); g.box('gold', lin(GOLD), (-X-.1, X+.1), (Y0, Y1+.05), (11.9, 12.3), skip='D', bevel=.08)
H = [(-1,-1), (1,-1), (1,1), (-1,1)]; RM = lambda i, u, v: V3(((1 - .86*v)*X*(H[i][0]*(1-u) + H[(i+1)%4][0]*u), (Y0+Y1)/2 + (1 - .86*v)*(Y1-Y0)/2*(H[i][1]*(1-u) + H[(i+1)%4][1]*u), 12.2 + 4.2*(v**.8) - .8*math.sin(math.pi*v)*.6 - .25*math.sin(math.pi*u*1)**2*(1-v)))
for i in range(4): surf(g, 'cloth', lambda u, v: lin(PUR if int(u*8) % 2 else PUR2) if v > .06 else lin(GOLD), lambda u, v, i=i: RM(i, u, v), (32, 12), (6, 4), size=(16 if i % 2 == 0 else 9, 9))
def val(u, v): return V3((-X-.3 + (2*X+.6)*u, Y1 + .32, 11.9 - (1-v)*(1.3 + .55*abs(math.sin(math.pi*7*u)))))
surf(g, 'cloth', lambda u, v: lin(GOLD) if v < .16 else lin(PUR if int(u*14) % 2 else (150,36,34)), val, (84, 10), (42, 1), two=True, size=(18, 2))
g.lathe('gold', lin(GOLD), [(1.5, 15.6), (.9, 16.4), (.5, 16.9), (.75, 17.4), (.5, 17.9), (.02, 18.8)], at=(0, (Y0+Y1)/2), n=8)
for s in (-1, 1):  # собранные занавеси у задних колонн и полотнище за троном
    surf(g, 'cloth', lambda u, v: lin(GOLD) if v < .04 else lin(PUR if int(u*12) % 2 else PUR2), lambda u, v, s=s: V3((s*(8.4 - (3.4*(1 - .72*math.sin(math.pi*min(1, v*1.3))*.9))*u) , -8.3 + .22*math.sin(u*math.pi*9), 11*v)), (48, 18), (14, 5), two=True, size=(4, 11))
surf(g, 'cloth', lambda u, v: lin((150,36,34)) if .08 < u < .92 else lin(GOLD), lambda u, v: V3((-4.4 + 8.8*u, -8.75 + .12*math.sin(u*math.pi*8), 11*v)), (40, 8), (10, 1), size=(9, 11))
# ---------- первая арка: пролёт северной стены главной комнаты, лицом в +y, в комнату; ширина пролёта 23.2, пята свода 10
trims.sheet[0] = 'S'; begin('Hypo_WallArch'); g = Group('arch1'); XA = 11.6; c = (0, 6, 6.2, 6)
rows(g, (-XA, XA), (0, HI), 0, 13, 3.1, holes=[c], seed=131, bands=(3, 8), depth=1.1); lowwall(g, (-XA, XA), (0, HI), 0, [c]); ring(g, c, 0, .8, 1.6, 17, base=MAR, alt=HYL, key=GOLD, seed=132, bevel=.17, z0=0)
for s in (-1, 1):
    halfcol(g, s*8.75, 0, 13.2, .8, 133 + s); g.box('stone', lin(MAR2), tuple(sorted((s*5.8, s*7.9))), (-.6, 1.2), (5.7, 6.4), skip='B', bevel=.14)
blockrow(g, (-9.6, 9.6), (-.3, 1.5), (13.2, 13.75), 7, HYL, HY, 134, skip='B')
g.box('gold', lin(BRZ), (-4.7, 4.7), (.3, 1.35), (13.7, 16.2), skip='B', bevel=.12); g.box('stone', lin((56,42,40)), (-4.35, 4.35), (.5, 1.42), (14.0, 15.9), low=False, bevel=.04)  # имя уровня
for s in (-1, 1):
    x = s*7.1; disc(g, 'gold', BRZL, x, 15.2, 1.3, (0, .5)); disc(g, 'plaster', PLRED, x, 15.2, 1.05, (0, .56), 0); disc(g, 'gold', GOLD, x, 15.2, .4, (0, .85), .12)
    for i in range(8): a = math.pi*i/4; g.prism('gold', lin(GOLD), [(x + r_*math.cos(a+d), 15.2 + r_*math.sin(a+d)) for r_, d in ((.45,-.2), (.95,0), (.45,.2))], (0, .62), .02, low='')
    g.quad([(x + 1.3*math.cos(2*math.pi*i/12), .5, 15.2 + 1.3*math.sin(2*math.pi*i/12)) for i in range(12)][::-1])
g = Group('arch1in'); reveal(g, c, -2.2, 0, base=HYL, alt=HY, seed=135); blockrow(g, (-6, 6), (-2.2, 1.6), (0, .22), 5, HYL, HY, 136, skip='BD')
# ---------- вход из главной комнаты: стена пролёта с проходом и клин между комнатой и галереей; в осях комнаты (y вглубь)
trims.sheet[0] = 'S'
def mouth(name, sg):
    begin(name); c = (-4*sg, 7.5, 7.6, 7.5); X = 15.5
    for k, (g, h) in enumerate(((Group(name + 'a'), c), (Group(name + 'b'), (-c[0],) + c[1:]))):  # лицом в комнату и лицом в клин
        if k: g.T = T(0, -2.12) @ RZ(180)
        rows(g, (-X, X), (0, HI), 0, 13, 3.1, holes=[h], seed=111 + k, bands=(3, 8), depth=.9); lowwall(g, (-X, X), (0, HI), 0, [h]); ring(g, h, 0, .5, 1.6, 21, base=HYL, alt=HY, key=GOLD, seed=113 + k)
    g = Group(name + 'in'); reveal(g, c, -2.12, 0, seed=115)
def wedge(name, sg):
    begin(name); A, B, C_ = (60, 84), (72.1, 72.1), (60, 60.2); f = lambda p, z: V3((sg*p[0], p[1], z)); L = math.hypot(B[0]-A[0], B[1]-A[1])/2
    g = Group(name + 'w'); g.T = T(sg*(A[0]+B[0])/2, (A[1]+B[1])/2) @ RZ(sg*135); rows(g, (-L, L), (0, HI), 0, 13, 3.1, seed=116, bands=(3, 8), depth=1); lowwall(g, (-L, L), (0, HI), 0)
    g = Group(name + 'c'); o = 1 if sg > 0 else -1
    for z, n in ((20.6, -1), (-.02, 1)): q = [f(p, z) for p in (A, B, C_)]; g.solid('stone', lin(HY2 if n < 0 else (150,126,98)), [q if (q[1]-q[0]).cross(q[2]-q[0]).z*n > 0 else q[::-1]], 0); face(g, 'floor' if n > 0 else 'wall', q, [(p.x, p.y if n > 0 else p.y - 60) for p in q], (0, 0, n))
    r0, r1 = RI/math.cos(math.radians(11.25)), RO/math.cos(math.radians(11.25)); hw = (r1-r0)/2; rm = (r0+r1)/2; P = lambda u, z: V3((sg*(rm+u)*.70711, (rm+u)*.70711 + .02, z)); E = lambda th: (-hw*math.cos(th)*1.02, ZS + (RS+.25)*math.sin(th)); m = 12  # стена над устьем свода
    for i in range(m):
        a, b = E(math.pi*i/m), E(math.pi*(i+1)/m); q = [P(a[0], a[1]), P(b[0], b[1]), P(b[0], HI), P(a[0], HI)]; nn = (q[1]-q[0]).cross(q[2]-q[0]); q = q if nn.y > 0 else q[::-1]; g.solid('stone', lin(HY), [q], 0); face(g, 'wall', q, [((p.xy.to_3d()-P(0,0)).length*(1 if p.x*sg > rm*.7 else -1), min(21, p.z)) for p in q], (-sg, 1, 0))
import setkit
mouth('Ring_MouthR', 1); mouth('Ring_MouthL', -1); wedge('Ring_WedgeR', 1); wedge('Ring_WedgeL', -1)
setkit.DENSITY.update(cpad=1.2, imp=.75, iroof=.7, outin=1.3, front=1.2, arch1=1.2)
MODEL['Cell_Room'] = [q for n in ('Cell_Side', 'Cell_SideL', 'Cell_Back', 'Cell_Front', 'Cell_Roof') for q in MODEL.pop(n)]  # одна сетка на комнату
kit.FILL = True; finish('Ring', out, tex, '_ring.glb', cage=.4, ray=1.1)
