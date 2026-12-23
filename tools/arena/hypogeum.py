"""Подземелье арены: python hypogeum.py <папка> [размер]. Пролёт свода 23.2 x 31, пята 10, замок 21."""
from stone import *
out = sys.argv[1]; tex = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
A_, B_, S_, H_ = 11.6, 15.5, 10.0, 11.0
def web(name, a, b, seed):
    """распалубка: дуга вдоль x (полупролёт a), ряды идут вдоль y до b; две такие и две повёрнутые дают крестовый свод"""
    g = Group(name); R_ = random.Random(seed); n = 18; P = lambda th, y, d=0: V3(((a+d)*math.cos(th), y, S_ + (H_+d)*math.sin(th)))
    for k in range(n):
        t0, t1 = math.pi*k/n, math.pi*(k+1)/n; l0, l1 = b*abs(math.cos(t0)), b*abs(math.cos(t1)); L = b - min(l0, l1); m = max(1, round(L/3.0)); e = [0] + [(i + (.5 if k % 2 else 0) + R_.uniform(-.1,.1))/m for i in range(0 if k % 2 else 1, m)] + [1]
        slab(g, 'stone', lin(SANDM), [P(t0,l0,.25), P(t0,b,.25), P(t1,b,.25), P(t1,l1,.25)], [P(t0,l0,.6), P(t0,b,.6), P(t1,b,.6), P(t1,l1,.6)], 0) if min(b-l0, b-l1) > .01 else None
        for u, v in zip(e, e[1:]):
            q = lambda t, l, f, d: P(t, b - (b - l)*(1-f), d); s0, s1 = t0 + .006, t1 - .006; j = -R_.uniform(0, .1); du = .03/max(L,1)
            ps = [(s0,l0,u+du), (s0,l0,v-du), (s1,l1,v-du), (s1,l1,u+du)]
            if min(b-l0, b-l1) < .02:  # крайний ряд сходится в точку
                ps = [ps[0], ps[1], ps[2]] if b-l1 < .02 else [ps[0], ps[2], ps[3]]
            slab(g, 'stone', tint(R_, BRICK if k % 6 in (2,3) else HY, BRICK2 if k % 6 in (2,3) else HY2, .8), [q(*p, j) for p in ps], [q(*p, .7) for p in ps], .09)
    t = 0
    for k in range(10):
        t0, t1 = math.pi*k/10, math.pi*(k+1)/10; l0, l1 = b*abs(math.cos(t0)), b*abs(math.cos(t1)); w = (P(t1,0)-P(t0,0)).length
        mid = P((t0+t1)/2, 0); va, vb = vault_v(k, (2, 7)); N = lambda t_: V3((-math.cos(t_)/a, 0, -math.sin(t_)/H_)).normalized(); face(g, 'wall', [P(t0,l0), P(t0,b), P(t1,b), P(t1,l1)], [(l0,va), (b,va), (b,vb), (l1,vb)], V3((0,0,S_)) - mid, [N(t0), N(t0), N(t1), N(t1)]); t += w
def rib(name, a, seed):
    g = Group(name); R_ = random.Random(seed); n = 15 if a < 13 else 19; E = lambda th, d: (-(a+d)*math.cos(th), S_ + (H_+d)*math.sin(th))
    for i in range(n):
        t0, t1 = math.pi*i/n + .008, math.pi*(i+1)/n - .008; k = i == n//2
        g.prism('stone', tint(R_, HYL, HY, .8), [E(t0,-1), E(t1,-1), E(t1,.3), E(t0,.3)], (-1.15 - .15*k, 1.15 + .15*k), .16, low='')
    m = 10; t = 0
    for i in range(m):
        p, q, P, Q_ = (E(math.pi*j/m, d) for d in (-1, .3) for j in (i, i+1)); l = math.hypot(q[0]-p[0], q[1]-p[1]); f = lambda a_, yy: (a_[0], yy, a_[1]); mid = V3((-(p[0]+q[0])/2, 0, S_ - (p[1]+q[1])/2))
        N = lambda j: V3((math.cos(math.pi*j/m)/a, 0, -math.sin(math.pi*j/m)/H_)).normalized(); face(g, 'vous', [f(p,-1.15), f(q,-1.15), f(q,1.15), f(p,1.15)], [(t,0), (t+l,0), (t+l,2), (t,2)], mid, [N(i), N(i+1), N(i+1), N(i)])
        for s in (-1, 1): face(g, 'vous', [f(p,s*1.15), f(q,s*1.15), f(Q_,s*1.15), f(P,s*1.15)], [(t,0), (t+l,0), (t+l,1.3), (t,1.3)], (0,s,0))
        t += l
begin('Hypo_Vault'); web('webx', A_, B_, 1); MODEL['Hypo_Vault'] = [('webx', m) for m in HALF]; web('weby', B_, A_, 2); MODEL['Hypo_Vault'] = [('webx', m) for m in HALF] + [('weby', RZ(d)) for d in (90, 270)]
begin('Hypo_RibX'); rib('ribx', A_, 3); begin('Hypo_RibY'); rib('riby', B_, 4)
# ---------- столб
begin('Hypo_Pier'); kit_rot = ROT
g = Group('pierside', ROT); W = 2.0
rows(g, (-W, W), (2.2, 8.2), W, 4, 2.0, base=HY, alt=HY2, seed=5, bands=(1,3), wrap=False); lowwall(g, (-W, W), (2.2, 8.2), W)
g = Group('pierbase', ROT)
for w, z0, z1, c in ((2.9, 0, 1.1, HY2), (2.6, 1.1, 1.7, HYL), (2.3, 1.7, 2.2, HY)): g.prism('stone', lin(c), [(-w, z0), (w, z0), (w, z1), (-w, z1)], (0, w), .14, low='F')
for w0, w1, z in ((2.9, 2.6, 1.1), (2.6, 2.3, 1.7), (2.3, 2.0, 2.2)): ledge(g, [(-w0,w0,z), (w0,w0,z), (w1,w1,z), (-w1,w1,z)], [(-w0,z), (w0,z), (w1,z+w0-w1), (-w1,z+w0-w1)], (0,0,1))
g = Group('piercap', ROT)
for w, z0, z1, c in ((2.3, 8.2, 8.7, HYL), (2.75, 8.9, 9.5, HY), (3.0, 9.5, 10.4, HYL)): g.prism('stone', lin(c), [(-w, z0), (w, z0), (w, z1), (-w, z1)], (0, w), .12, low='F')
for w0, w1, z0, z1, u in ((2.0, 2.3, 8.2, 8.2, -1), (2.3, 2.75, 8.7, 8.9, -1), (2.75, 3.0, 9.5, 9.5, -1), (3.0, 1.0, 10.4, 10.4, 1)): ledge(g, [(-w0,w0,z0), (w0,w0,z0), (w1,w1,z1), (-w1,w1,z1)], [(-w0,z0), (w0,z0), (w1,z0+abs(w0-w1)), (-w1,z0+abs(w0-w1))], (0,0,u))
for x in (-1.7, -.85, 0, .85, 1.7): g.prism('stone', lin(HYL), [(x + .3*math.cos(2*math.pi*i/10), 9.2 + .24*math.sin(2*math.pi*i/10)) for i in range(10)], (2, 2.92), .05, low='')
# ---------- стена с двумя нишами бойцов и окном под сводом
def lunette(g, cx=0, z=14.2, w=2.6, h=2.0):
    c = (cx, w, z+h, w*.8); g.solid('glow', lin((255,236,190)), [[V3((cx-w,-.7,z)), V3((cx+w,-.7,z)), V3((cx+w,-.7,z+5)), V3((cx-w,-.7,z+5))][::-1]], 0)
    ring(g, c, -.8, .2, .8, 9, base=HYL, alt=HY, z0=z, seg=6); low_only(g, lambda: bars(g, (cx-w, cx+w), -.35, (z, z+5), 5, 2, .13)); P = [(cx-w,z)] + [(cx - w*math.cos(math.pi*i/6), z+h + w*.8*math.sin(math.pi*i/6)) for i in range(7)] + [(cx+w,z)]
    g.quad([(a, -.1, b) for a, b in P][::1], [(a, b) for a, b in P], None); g.box('stone', lin(HYL), (cx-w-1, cx+w+1), (-.6, .5), (z-.6, z), skip='B', bevel=.12); return (cx, w, z+h, w*.8)
begin('Hypo_WallTwin'); X = A_; N = [(-5.7, 4.5, 6.2, 4.5), (5.7, 4.5, 6.2, 4.5)]
g = Group('twin'); win = lunette(g); hole = N + [win]
rows(g, (-X, X), (0, 21), 0, 13, 3.1, holes=N + [win + (13.6,)], seed=7, bands=(3, 8), depth=1.1)
for (a, b) in ((-X, 0), (0, X)): lowwall(g, (a, b), (0, 11.4), 0, [c for c in N if a < c[0] < b])
lowwall(g, (-X, X), (11.4, 21), 0)
for i, c in enumerate(N): ring(g, c, -.4, .08, 1.05, 15, key=HYL, seed=20+i); g.box('stone', lin(HYL), (c[0]-c[1]-1.05, c[0]-c[1]+.1), (-.6, .4), (5.7, 6.2), skip='B'); g.box('stone', lin(HYL), (c[0]+c[1]-.1, c[0]+c[1]+1.05), (-.6, .4), (5.7, 6.2), skip='B')
g = Group('niche', [T(x=-5.7), T(x=5.7)]); c = (0, 4.5, 6.2, 4.5); D = -1.7; reveal(g, c, D, 0, seed=31)  # ниша: крашеная штукатурка, понизу тёмная полоса
g.solid('plaster', lin(PLRED), [[V3((5,D,2.6)), V3((-5,D,2.6)), V3((-5,D,11)), V3((5,D,11))]], 0); g.solid('plaster', lin((58,40,38)), [[V3((5,D,0)), V3((-5,D,0)), V3((-5,D,2.6)), V3((5,D,2.6))]], 0)
for z in (2.55, 2.85): g.box('gold', lin((206,160,84)), (-4.6, 4.6), (D, D+.03), (z, z+.13), low=False, bevel=0)
P = [(-4.5,0)] + [(-4.5*math.cos(math.pi*i/8), 6.2 + 4.5*math.sin(math.pi*i/8)) for i in range(9)] + [(4.5,0)]; g.quad([(a, D, b) for a, b in P][::1] if 0 else [(a, D, b) for a, b in P[::-1]][::-1])
# ---------- средний пролёт: высокая ниша статуи
begin('Hypo_WallShrine'); c = (0, 5.6, 9.4, 5.6)
g = Group('shrine'); rows(g, (-X, X), (0, 21), 0, 13, 3.1, holes=[c], seed=9, bands=(3, 8), depth=1.1); lowwall(g, (-X, X), (0, 21), 0, [c]); ring(g, c, -.4, .4, 1.5, 17, base=HYL, alt=HY, key=GOLD, seed=33)
g = Group('shrinein'); D = -3.2; reveal(g, c, D, 0, base=HY, alt=HY2, seed=34)
g.solid('plaster', lin(PLRED), [[V3((6,D,0)), V3((-6,D,0)), V3((-6,D,16)), V3((6,D,16))]], 0); P = [(-5.6,0)] + [(-5.6*math.cos(math.pi*i/8), 9.4 + 5.6*math.sin(math.pi*i/8)) for i in range(9)] + [(5.6,0)]; g.quad([(a, D, b) for a, b in P])
for i in range(18): t = math.pi*(i+.5)/18; g.solid('gold', lin(GOLD), [[V3((r*math.cos(t+d), D+.04, 9.4 + r*math.sin(t+d))) for r, d in ((3.4,-.03), (5.1,-.012), (5.1,.012), (3.4,.03))][::-1]], 0)
begin('Hypo_Step'); g = Group('step')
blockrow(g, (-7.4, 7.4), (0, 4.4), (0, .8), 5, HYL, HY, 41); blockrow(g, (-6.4, 6.4), (0, 2.9), (.8, 1.6), 4, HYL, HY, 42)
begin('Hypo_Pedestal'); g = Group('pedestal'); blockrow(g, (-3.4, 3.4), (-2.6, 2.6), (0, .7), 3, HYL, HY, 44, skip='D'); g.box('stone', lin((196,176,146)), (-2.8, 2.8), (-2.1, 2.1), (.7, 2.5), skip='BTD', bevel=.1); blockrow(g, (-3.2, 3.2), (-2.5, 2.5), (2.5, 3.1), 2, HYL, HY, 45, skip='D')
g.box('gold', lin(BRZ), (-2.1, 2.1), (2, 2.2), (1.0, 2.2), low=False, bevel=.05); g.box('stone', lin((60,44,40)), (-1.95, 1.95), (2, 2.24), (1.12, 2.08), low=False, bevel=.02)
begin('Hypo_Sand'); g = Group('sandpad'); rs = random.Random(77); E_ = [(math.cos(2*math.pi*i/20)*4.6*rs.uniform(.82, 1.06), math.sin(2*math.pi*i/20)*5.4*rs.uniform(.82, 1.06)) for i in range(20)]  # песок под манекеном
def mound(r, a, nz=0):  # невысокий холмик песка с рваным краем
    k = (a/(2*math.pi)*20) % 20; k0 = int(k); f_ = k - k0; ex = E_[k0 % 20][0]*(1-f_) + E_[(k0+1) % 20][0]*f_; ey_ = E_[k0 % 20][1]*(1-f_) + E_[(k0+1) % 20][1]*f_
    return V3((ex*r, ey_*r, .02 + .26*(1 - r*r)**.7 + nz*(.05*math.sin(ex*r*5.1 + 2*math.sin(ey_*r*2)) + .03*math.sin(ey_*r*9 + ex*r*4))*(1 - r**4)))
rg = [0, .35, .7, .9, 1]; pol = lambda n, m, nz, rr: [[mound(rr[j], 2*math.pi*i/n, nz), mound(rr[j+1], 2*math.pi*i/n, nz), mound(rr[j+1], 2*math.pi*(i+1)/n, nz), mound(rr[j], 2*math.pi*(i+1)/n, nz)] for i in range(n) for j in range(m)]
g.solid('stone', lin((212,176,122)), [q if (q[0]-q[3]).length > 1e-4 else q[:3] for q in pol(100, 24, 1, [k/24 for k in range(25)])], 0)
for q in pol(20, 4, 0, rg): q = q if (q[0]-q[3]).length > 1e-4 else q[:3]; g.quad(q, [(p.x*.7, p.y*.7) for p in q], [V3((p.x*.05, p.y*.05, 1)) for p in q])
begin('Hypo_Fill'); g = Group('fill'); rows(g, (-1.95, 1.95), (0, 21), 0, 13, 3.0, seed=12, bands=(3, 8), depth=1.1); lowwall(g, (-1.95, 1.95), (0, 21), 0)
begin('Hypo_Plinth'); g = Group('plinth'); blockrow(g, (-X, X), (0, .55), (0, 1.5), 7, HY2, (100,82,66), 43)
# ---------- пол: истёртые плиты, песок в швах
begin('Hypo_Floor'); g = Group('floor'); F = 15.5; FX = 11.6; R_ = random.Random(50); ny = 7
g.solid('stone', lin((172,140,96)), [[V3((-FX,-F,-.16)), V3((FX,-F,-.16)), V3((FX,F,-.16)), V3((-FX,F,-.16))]], 0)
for j in range(ny):
    n = R_.choice((4,5,6)); e = [-FX] + [-FX + 2*FX*(i + R_.uniform(-.2,.2))/n for i in range(1, n)] + [FX]; y0, y1 = -F + 2*F*j/ny, -F + 2*F*(j+1)/ny
    for a, b in zip(e, e[1:]):
        w = lambda: R_.uniform(.04, .2); z = R_.uniform(-.1, .04); q = [(a+w(), y0+w()), (b-w(), y0+w()), (b-w(), y1-w()), (a+w(), y1-w())]; slab(g, 'stone', tint(R_, (164,142,114), (118,100,82), .9), [(p, r, z + R_.uniform(-.05,.03)) for p, r in q], [(p, r, -.6) for p, r in q], .14)
for i in range(70):  # сколы, выбоины и трещины
    x, y, d_, l = R_.uniform(-FX+1, FX-1), R_.uniform(-F+1, F-1), R_.uniform(0, 6.28), R_.uniform(.25, .9); p = [V3((x, y, .12))]
    for k in range(4): d_ += R_.uniform(-.7, .7); p.append(p[-1] + V3((math.cos(d_)*l*.5, math.sin(d_)*l*.5, 0)))
    for k in range(4): n_ = (p[k+1] - p[k]).cross(V3((0,0,1))).normalized()*(.035*(1 - k/5)); g.solid('stone', lin((74,60,50)), [[p[k] - n_, p[k+1] - n_*.7, p[k+1] + n_*.7, p[k] + n_][::-1 if n_.cross(p[k+1] - p[k]).z > 0 else 1]], 0)
face(g, 'floor', [(-FX,-F,0), (FX,-F,0), (FX,F,0), (-FX,F,0)], [(-FX,-F), (FX,-F), (FX,F), (-FX,F)], (0,0,1))
kit.FILL = True; finish('Hypo', out, tex, '_hypo.glb')
