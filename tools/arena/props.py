"""Утварь подземелья и статуи: python props.py <папка> <размер> [draft]. Стойка, десять видов оружия, факел, огонь, лавка огра. Манекен в dummy.py, статуя в statue.py."""
from sculpt import *
import stone; stone.FINE[0] = True  # вся утварь на своих картинках, без полос
from stone import OAK, OAK2, IRONC, IRONL, BRZ, BRZL, HYL, HY, HY2, blockrow, poly
WD, WD2, IR, IRL, BR, BR2 = (A3(*c) for c in (OAK, OAK2, (92,90,98), (168,170,178), BRZ, BRZL)); STRAW_, STRAW2 = A3(214,176,98), A3(168,128,64); IVORY = A3(238,230,214)
def boxf(c, r, ax=None, e=.04): c, r = A3(*c), A3(*r); return lambda p: (lambda q: np.linalg.norm(np.maximum(np.abs(q) - r + e, 0), axis=-1) + np.minimum((np.abs(q) - r + e).max(-1), 0) - e)((p - c) if ax is None else (p - c) @ ax)
def sh(V, C, a=.06, s=3.4): return C * (1 + a*noise3(V, s))[:, None]
def add(g, f, col, lo, hi, tris, res=.035, kind='cloth', paint=None, dens=1.0): layer(g, f if isinstance(f, Blob) else solid(f, col), lo, hi, tris, res, kind, paint or (lambda V, C: sh(V, C)), dens)
grain = lambda V, C: C * (1 + .13*np.sin(V[:,0]*31 + V[:,1]*23 + 1.5*np.sin(V[:,2]*1.3)) + .06*noise3(V, 5))[:, None]
def metal(V, C): return C * (1 + .10*noise3(V, 6) + .07*noise3(V, 15, 3))[:, None]
# ---------- стойка и табличка
begin('Rack'); g = Group('rack'); R_ = random.Random(3)
for x in (-4.0, 4.0): g.box('wood', tint(R_, OAK2, OAK), (x-.3, x+.3), (0, .7), (0, 8.4), skip='BD', bevel=.1); g.box('gold', lin(BRZ), (x-.38, x+.38), (0, .8), (7.6, 8.0), low=False, bevel=.06); g.prism('wood', lin(OAK), [(x-.35,0), (x+.35,0), (x+.35,.5), (x-.35,.5)], (0,1.7), .08)
for z in (.7, 3.0, 4.4, 7.0): g.box('wood', tint(R_, OAK, OAK2), (-4.2, 4.2), (.1, .62), (z, z+.42), skip='B', bevel=.08)
for z in (3.2, 7.2):
    for i in range(6): x = -3.9 + 1.56*i; g.box('wood', lin(OAK), (x-.1, x+.1), (.5, 1.25), (z-.02, z+.2), skip='B', bevel=.03)
begin('Plaque'); g = Group('plaque'); g.box('gold', lin(BRZ), (-4.4, 4.4), (0, .22), (-1.0, 1.0), skip='B', bevel=.08); g.box('wood', lin((66,42,32)), (-4.1, 4.1), (.1, .28), (-.72, .72), low=False, bevel=.05)
for x in (-4.1, 4.1):
    for z in (-.75, .75): g.box('gold', lin(BRZL), (x-.14, x+.14), (.1, .36), (z-.14, z+.14), low=False, bevel=.06)
# ---------- десять видов оружия, рукоять внизу, рост около 5
def weapon(i, f, col, tris=150, paint=None, kind='cloth', box=1.0, h=5.6): begin(f'Weapon_{i}'); g = Group(f'weap{i}'); layer(g, f if isinstance(f, Blob) else solid(f, col), (-box, -.55, -.1), (box, .55, h), tris, .028, kind, paint or metal, 1.2)
hilt = lambda b, c1, c2, wd=.62: b.add(cone((0,0,.2), (0,0,1.35), .11, .12), c1).add(ell((0,0,.12), (.2,.18,.18)), c2, .02).add(boxf((0,0,1.42), (wd,.14,.1)), c2, .02)
def blade(b, w0, w1, z1, col, bend=0, tip=.9, z0=1.45, one=0):
    def f(p):
        z = p[...,2]; t = np.clip((z - z0)/(z1 - z0), 0, 1); w = (w0 + (w1-w0)*t) * np.clip((z1 - z)/tip, 0, 1)**.7; c = bend*np.sin(t*math.pi*.5)**2; x = p[...,0] - c + one*(w0 - w); return np.maximum((np.abs(x)/np.maximum(w,.02) + np.abs(p[...,1])/.11 - 1)*.085, np.maximum(z0 - z, z - z1))
    return b.add(f, col, .015)
def edge(c0, c1): return lambda V, C: metal(V, C)
weapon(1, Blob().add(cone((0,0,.1), (0,0,2.4), .13, .2), WD).add(cone((0,0,2.4), (0,0,4.6), .2, .42), WD, .1).add(ell((.3,.1,3.6), (.2,.2,.24)), WD, .08).add(ell((-.28,.1,4.2), (.2,.2,.2)), WD, .08), None, paint=grain)
b = Blob().add(cone((0,0,.1), (0,0,2.4), .13, .2), WD2).add(cone((0,0,2.4), (0,0,4.6), .22, .42), WD2, .1)
for z, r in ((2.7,.26), (3.5,.34), (4.3,.42)): b.add(tor((0,0,z), (0,0,1), r, .09), IR, .01)
for k in range(10): a = k*2.4; z = 3.1 + .8*(k % 2) + .02*k; b.add(cone((.3*math.cos(a), .3*math.sin(a), z), (.55*math.cos(a), .55*math.sin(a), z), .1, .02), IRL, .01)
weapon(2, b, None, 220, lambda V, C: metal(V, C))
weapon(3, blade(hilt(Blob(), WD2, IR), .3, .55, 4.7, IRL, .1, .5, one=.4), None)
weapon(4, blade(hilt(Blob(), A3(60,64,84), A3(150,164,190), .8), .36, .3, 5.2, A3(196,212,236)), None, paint=lambda V, C: np.where(((np.abs(V[:,0]) < .05) & (V[:,2] > 1.6) & (V[:,2] < 4.3))[:,None], A3(120,140,176), metal(V, C)))
st = A3(150,142,128); weapon(5, Blob().add(cone((0,0,.1), (0,0,4.4), .13, .13), WD).add(lambda p: boxf((0,0,4.4), (.95,.46,.55), None, .16)(p) + .03*noise3(p, 5), st, .02).add(boxf((0,0,4.4), (.2,.5,.6)), IR, .02), None, 170)
gr = A3(96,176,92); b = blade(hilt(Blob(), WD2, A3(70,96,60)), .42, .5, 5.1, gr, .15)
for k in range(5): b.add(cone((-.3 + .02*k, 0, 2.0 + .55*k), (-.75 + .03*k, 0, 2.3 + .55*k), .12, .02), gr*1.2, .03)
weapon(6, b, None, 190)
weapon(7, Blob().add(cone((0,0,.1), (0,0,1.4), .13, .13), WD2).add(tor((0,0,1.4), (0,0,1), .2, .09), BR2, .02).add(cone((0,0,1.4), (.3,0,2.7), .3, .28), A3(238,226,194), .02).add(cone((.3,0,2.7), (.2,0,3.9), .28, .2), A3(238,226,194), .1).add(cone((.2,0,3.9), (-.4,0,5.0), .2, .03), A3(248,240,216), .1), None)
rd = A3(208,74,54); b = hilt(Blob(), A3(50,40,44), BR); [b.add(cone((x,0,1.5), (x*1.6 + .25, 0, 3.2), .17, .15), rd, .04).add(cone((x*1.6 + .25,0,3.2), (x*1.7 - .25, 0, 4.9 - abs(x)), .15, .02), rd*1.15, .05) for x in (-.4, 0, .4)]; weapon(8, b, None, 230)
cy = A3(96,208,255); b = Blob().add(cone((0,0,.1), (0,0,4.4), .14, .14), WD2).add(lambda p: boxf((0,0,4.5), (1.0,.48,.62), None, .18)(p) + .05*noise3(p, 4), A3(108,112,124), .02).add(ell((0,.36,4.5), (.36,.28,.36)), cy, .02).add(ell((0,-.36,4.5), (.36,.28,.36)), cy, .02)
weapon(9, b, None, 220, lambda V, C: np.where((np.abs(noise3(V, 4.2, 1)) < .07)[:,None] & (V[:,2] > 3.9)[:,None], cy, sh(V, C)), box=1.2)
gd = A3(255,208,96); b = blade(hilt(Blob(), A3(120,40,44), gd, .95), .44, .34, 5.4, A3(255,232,160)); [b.add(cone((s*.9,0,1.42), (s*1.05,0,1.9), .1, .03), gd, .03) for s in (-1, 1)]; weapon(10, b.add(ell((0,.12,1.45), (.17,.12,.17)), A3(220,50,60), .01), None, 190, lambda V, C: np.where(((np.abs(V[:,0]) < .07) & (V[:,2] > 1.7) & (V[:,2] < 4.4))[:,None], gd*.8, metal(V, C)), box=1.2)
# ---------- факел, цепь, трофей, скамья, амфоры, бочка, жаровня
begin('Torch'); g = Group('torch'); add(g, U(boxf((0,.06,0), (.34,.08,.75)), cone((0,.1,-.35), (0,1.0,-.15), .1, .1), cone((0,1.05,-.9), (0,1.25,.7), .11, .14), tor((0,1.02,-.1), (0,.1,1), .2, .07), tor((0,1.27,.75), (0,.1,1), .36, .06), tor((0,1.3,1.15), (0,.1,1), .42, .06), *[cone((.3*math.cos(a), 1.25 + .3*math.sin(a), .6), (.44*math.cos(a), 1.32 + .44*math.sin(a), 1.35), .05, .05) for a in np.arange(6)*math.pi/3]), IR*.8, (-.6,-.05,-1.0), (.6,1.9,1.5), 300, .026, 'gold', metal)
def tongue(a, r, h, w, tw, lean=.0):  # один язык: сужается кверху и закручивается
    t = np.linspace(0, 1, 12); c = np.stack([(r*(1 - .75*t) + lean*t*t)*np.cos(a + tw*t) + .07*np.sin(t*7 + a*3)*t, (r*(1 - .75*t) + lean*t*t)*np.sin(a + tw*t) + .07*np.cos(t*6 + a*2)*t, h*t], -1); rr = w*np.sin(np.pi*np.clip(t*.80 + .20, 0, 1))**.85 + .004
    return lambda p: np.min([cone(c[k], c[k+1], rr[k], rr[k+1])(p) for k in range(11)], 0)
begin('Flame'); g = Group('flame'); fl = Blob().add(ell((0,0,.12), (.42,.42,.18)), A3(255,214,110)).add(tongue(.4, .06, 2.05, .17, 1.9, .10), A3(255,190,70), .05); RF = random.Random(9)
for i in range(9): fl.add(tongue(i*2*math.pi/9 + RF.uniform(-.2,.2), .33, RF.uniform(.75, 1.7), RF.uniform(.085, .125), RF.uniform(.6, 1.7), RF.uniform(.10, .34)), A3(255,150,50), .025)
for i in range(6): a = RF.uniform(0, 6.3); q = A3(.30*math.cos(a), .30*math.sin(a), RF.uniform(1.3, 2.2)); fl.add(cone(q, q + A3(.03,.02,.17), .038, .006), A3(255,130,40), .01)  # оторвавшиеся клочки
add(g, fl, None, (-.75,-.75,-.1), (.75,.75,2.5), 700, .018, 'glow')
begin('Straw'); g = Group('straw'); RS_ = random.Random(31)
for i in range(46):
    a, r_, d, l, h0 = RS_.uniform(0, 6.28), 1.9*RS_.random()**.7, RS_.gauss(.5, .8), RS_.uniform(.45, 1.15), RS_.uniform(.03, .10) + .22*max(0, RS_.random() - .45); x, y = r_*math.cos(a), r_*math.sin(a); u = Vector((math.cos(d), math.sin(d), 0)); v = Vector((-u.y, u.x, 0)); w_ = RS_.uniform(.028, .048); c = Vector((x, y, h0)); tl = RS_.uniform(-.10, .10); bend = Vector((0, 0, .05))
    p = [c - u*l + Vector((0,0,-tl)), c + bend + v*RS_.uniform(-.08,.08), c + u*l + Vector((0,0,tl))]; p = [Vector((q.x, q.y, max(q.z, .02))) for q in p]; col = tint(RS_, (226,188,108), (170,126,62), .9)
    for m0, m1 in zip(p, p[1:]):
        for s_ in (1, -1): q = [m0 - v*w_*s_, m1 - v*w_*s_, m1 + Vector((0,0,w_*1.1)), m0 + Vector((0,0,w_*1.1))]; q = q if s_ > 0 else q[::-1]; g.quad(q); g.solid('cloth', col, [q], 0)
begin('Chain'); g = Group('chain'); add(g, U(*[(lambda p, k=k: (lambda q: np.hypot(np.hypot(q[...,0 if k % 2 else 1], np.maximum(np.abs(q[...,2]) - .2, 0)) - .19, q[...,1 if k % 2 else 0]) - .065)(p - A3(0, .3, -.32 - .6*k))) for k in range(6)]), IR*.85, (-.35,-.05,-3.8), (.35,.65,.1), 260, .024, 'gold', metal)
begin('Trophy'); g = Group('trophy'); sd = lambda c, a: (lambda p: (lambda q: np.minimum(np.maximum((np.abs(q[...,0])/np.maximum(.3*np.clip((3.3 - q[...,2])/.9, 0, 1), .02) + np.abs(q[...,1])/.1 - 1)*.08, -2.0 - q[...,2]), np.minimum(boxf((0,0,-2.0), (.75,.12,.1))(q), cone((0,0,-3.2), (0,0,-2.0), .12, .12)(q))))((p - A3(0,.22,0)) @ np.array([[math.cos(a),0,math.sin(a)],[0,1,0],[-math.sin(a),0,math.cos(a)]])))
add(g, U(sd(0,.75), sd(0,-.75)), IRL, (-2.9,-.05,-2.9), (2.9,.6,2.9), 200, .034, 'gold', metal)
def rsh(p): r = np.hypot(p[...,0], p[...,2]); return np.maximum(np.abs(p[...,1] - .75 + .1*r*r*.8) - .1, r - 1.75)
def rsp(V, C): r = np.hypot(V[:,0], V[:,2]); a = np.arctan2(V[:,2], V[:,0]); C = metal(V, C); C[(r > 1.52)] = BR2; C[(r < 1.52) & (np.cos(a*8) > .1 + (r-.5)*.5) & (r > .5)] = A3(158,44,38); C[np.abs(r-.5) < .06] = BR2; return C
add(g, U(rsh, ell((0,.72,0), (.42,.3,.42))), BR, (-1.9,.2,-1.9), (1.9,1.2,1.9), 200, .034, 'gold', rsp, 1.3)
begin('Bench'); g = Group('bench'); g.box('wood', lin(OAK), (-3.6, 3.6), (-.9, .9), (1.6, 2.0), bevel=.1); [g.box('wood', lin(OAK2), (x-.25, x+.25), (-.7, .7), (0, 1.6), skip='TD', bevel=.08) for x in (-2.8, 2.8)]
begin('Amphora'); g = Group('amph'); am = Blob().add(ell((0,0,1.75), (.82,.82,1.15)), A3(186,104,66)).add(cone((0,0,.2), (0,0,.9), .28, .5), A3(186,104,66), .15).add(cone((0,0,2.7), (0,0,3.6), .3, .27), A3(186,104,66), .15).add(tor((0,0,3.62), (0,0,1), .3, .09), A3(200,120,78), .02).add(cyl((0,0,0), (0,0,1), .42, .34, .24), A3(170,92,60), .04)
for s in (-1, 1): am.add(cone((s*.28,0,3.35), (s*.72,0,3.2), .08, .08), A3(170,92,60), .03).add(cone((s*.72,0,3.2), (s*.66,0,2.4), .08, .09), A3(170,92,60), .03)
def amp(V, C): C = sh(V, C, .08); z = V[:,2]; a = np.arctan2(V[:,1], V[:,0]); C[np.abs(z-2.05) < .28] = A3(52,40,40); C[(np.abs(z-2.05) < .15) & (np.sin(a*10 + np.sign(np.sin(a*5))*0) > .1)] = A3(214,150,90); C[np.abs(np.abs(z-2.05)-.36) < .03] = A3(52,40,40); return C
add(g, am, None, (-1,-1,-.05), (1,1,3.8), 260, .032, paint=amp)
begin('Barrel'); g = Group('barrel'); bw = lambda p: np.maximum(np.abs(np.hypot(p[...,0], p[...,1]) - (1.45 + .22*np.cos((p[...,2]-1.7)*.75)) + .1) - .1, np.abs(p[...,2]-1.7) - 1.7)
def bap(V, C): a = np.arctan2(V[:,1], V[:,0]); C = grain(V, C); C[np.abs(np.sin(a*9)) < .07] *= .55; z = V[:,2]; q = np.minimum(np.abs(z-.7), np.abs(z-2.7)) < .17; C[q] = IR*.75; return C
add(g, U(bw, lambda p: np.maximum(np.hypot(p[...,0], p[...,1]) - 1.5, np.abs(p[...,2]-.3) - .2)), WD, (-1.9,-1.9,-.05), (1.9,1.9,3.55), 260, .04, paint=bap)
begin('Brazier'); g = Group('braz'); bz = Blob().add(lambda p: np.maximum(np.abs(np.linalg.norm(p - A3(0,0,5.3), axis=-1) - 1.7) - .1, p[...,2] - 5.2), IR*.8).add(tor((0,0,5.2), (0,0,1), 1.72, .16), BR, .02).add(cone((0,0,1.0), (0,0,3.7), .2, .24), IR*.8, .04)
for k in range(3): a = k*2.094 + .5; bz.add(cone((0,0,1.2), (1.5*math.cos(a), 1.5*math.sin(a), .15), .16, .14), IR*.8, .06).add(cone((1.0*math.cos(a),1.0*math.sin(a),2.6), (1.5*math.cos(a),1.5*math.sin(a),4.6), .1, .1), IR*.8, .03).add(cone((.1*math.cos(a),.1*math.sin(a),2.4), (1.0*math.cos(a),1.0*math.sin(a),2.6), .1, .1), IR*.8, .03)
bz.add(lambda p: ell((0,0,4.9), (1.5,1.5,.4))(p) + .12*noise3(p, 5), A3(70,40,34), .02); add(g, bz, None, (-2.0,-2.0,-.05), (2.0,2.0,5.6), 520, .045, 'gold', metal)
# ---------- лавка огра: прилавок, навес, точильный камень, наковальня
begin('Stall'); g = Group('stall'); R_ = random.Random(8)
for i in range(9): x = -7 + 14*i/9; g.box('wood', tint(R_, OAK, OAK2, .8), (x+.04, x+14/9-.04), (3.2, 5.0), (.2, 3.5), low=False, bevel=.08)
g.box('wood', None, (-7,7), (3.2,5.0), (0,3.5), skip='BTD', hi=False); g.box('wood', lin((146,96,58)), (-7.5,7.5), (2.7,5.5), (3.5,3.95), bevel=.12)
for x in (-6.4, 0, 6.4): g.box('gold', lin(IRONC), (x-.3, x+.3), (4.9, 5.07), (.3, 3.4), low=False, bevel=.05)
for x in (-3.3, 3.3): g.prism('gold', lin(BRZL), [(x + 1.0*math.cos(2*math.pi*i/16), 1.9 + 1.0*math.sin(2*math.pi*i/16)) for i in range(16)], (4.9, 5.07), .05, low=''); g.prism('gold', lin((150,46,36)), [(x + .72*math.cos(2*math.pi*i/16), 1.9 + .72*math.sin(2*math.pi*i/16)) for i in range(16)], (4.9, 5.1), .02, low='')
for x in (-7, 7):
    for y in (-3.2, 4.9): g.box('wood', tint(R_, OAK2, OAK), (x-.28, x+.28), (y-.28, y+.28), (0, 14.4 if y < 0 else 13.2), skip='TD', bevel=.09)
g.box('wood', lin(OAK2), (-7.3,7.3), (4.6,5.2), (12.8,13.3), bevel=.1)
def awn(u, v): x = -8 + 16*u; y = 7.4 - 11*v; z = 12.3 + 3.0*v - .5*math.sin(math.pi*v)*1 - .35*abs(math.sin(math.pi*4*u)); return V3_(x, y, z)
V3_ = lambda x, y, z: Vector((x, y, z)); g = Group('awning'); surf(g, 'cloth', lambda u, v: lin((158,44,38) if int(u*8) % 2 else (232,212,170)), awn, (32, 10), (16, 3), size=(16, 11))
surf(g, 'cloth', lambda u, v: lin((158,44,38) if int(u*8) % 2 else (232,212,170)) if v > .16 else lin(GOLD), lambda u, v: V3_(-8 + 16*u, 7.42, 12.3 - .35*abs(math.sin(math.pi*4*u)) - (1-v)*(1.0 + .45*abs(math.sin(math.pi*8*u)))), (64, 6), (32, 1), size=(16, 1.5))
begin('Grindstone'); g = Group('grind'); gs = Blob().add(lambda p: np.maximum(np.hypot(p[...,1], p[...,2]-2.7) - 1.7, np.abs(p[...,0]) - .36), A3(158,146,130)).add(cone((-1.4,0,2.7), (1.7,0,2.7), .14, .14), IR, .01).add(cone((1.7,0,2.7), (1.7,.7,2.4), .1, .1), IR, .02).add(cone((1.7,.7,2.4), (2.3,.7,2.4), .12, .12), WD, .01)
for s in (-1, 1): gs.add(cone((s*1.0,-1.5,.1), (s*1.0,0,2.8), .2, .2), WD, .01).add(cone((s*1.0,1.5,.1), (s*1.0,0,2.8), .2, .2), WD, .01)
add(g, gs, None, (-1.7,-1.9,-.05), (2.5,1.9,4.5), 420, .045)
begin('Anvil'); g = Group('anvil'); add(g, Blob().add(cyl((0,0,0), (0,0,1), 1.15, 1.0, 1.7, .08), WD2).add(boxf((0,0,2.0), (.8,.6,.35), None, .1), IR*.8, .02).add(boxf((0,0,2.5), (.5,.4,.4), None, .1), IR*.8, .1).add(boxf((0,0,3.05), (1.25,.6,.32), None, .08), IR, .06).add(cone((1.1,0,3.08), (2.3,0,3.15), .36, .05), IR, .06), None, (-1.5,-1.3,-.05), (2.5,1.3,3.5), 260, .04)
# ---------- знамя
def helm(P, disc, w, g, z0):
    r = w*.17; N = lambda L: [(x*r, z0 + z*r) for x, z in L]; H = [(-.75,-1), (-.2,-1), (-.2,-.15), (.2,-.15), (.2,-1), (.75,-1), (.85,.1), (.55,.75), (0,.95), (-.55,.75), (-.85,.1)]
    for q in ([H[0],H[1],H[2],H[10]], [H[3],H[4],H[5],H[6]], [H[10],H[2],H[3],H[6],H[7],H[8],H[9]]): g.solid('cloth', lin(GOLD), [P(N(q)[::-1], .27)], 0)
    for i in range(9): a, b = (math.pi*(.08 + .84*j/9) for j in (i, i+.82)); g.solid('cloth', lin(GOLD), [P(N([(1.05*math.cos(a),1.05*math.sin(a)), (1.45*math.cos(a),1.45*math.sin(a)), (1.45*math.cos(b),1.45*math.sin(b)), (1.05*math.cos(b),1.05*math.sin(b))])[::-1], .27)], 0)
begin('Banner'); banner('banner', 5, 12, .25, (150,34,32), helm)
import setkit; setkit.DENSITY.update(straw=1.4, flame=1.3, banner=1.2, torch=1.6, chain=1.3, stall=.9, awning=.8, grind=1.2, anvil=1.2, plaque=1.3, **{f'weap{i}': 1.9 for i in range(1, 11)})
# две картинки: BIG=1 крупное (лавка, стойка, жаровня), без неё мелочь и оружие
import setkit; BIG = os.environ.get('BIG'); GOODS = {'Rack', 'Bench', 'Amphora', 'Barrel', 'Brazier', 'Stall', 'Banner', 'Trophy', 'Plaque'}
for n in [n for n in MODEL if (n in GOODS) != bool(BIG)]:
    for d, _ in MODEL.pop(n):
        g = PIECE.pop(d, None)
        if g: kit.Group.all.remove(g); [bpy.data.objects.remove(o) for o in g.hi]
kit.FILL = True; finish('Goods' if BIG else 'Props', out, tex, '_props.glb', cage=.13, ray=.3)
