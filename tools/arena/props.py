"""Утварь подземелья и статуи: python props.py <папка> <размер> [draft]. Манекен, стойка, десять видов оружия, факел, лавка огра, статуя."""
from sculpt import *
from stone import OAK, OAK2, IRONC, IRONL, BRZ, BRZL, HYL, HY, HY2, blockrow, poly
WD, WD2, IR, IRL, BR, BR2 = (A3(*c) for c in (OAK, OAK2, (92,90,98), (168,170,178), BRZ, BRZL)); STRAW_, STRAW2 = A3(214,176,98), A3(168,128,64); IVORY = A3(238,230,214)
def boxf(c, r, ax=None, e=.04): c, r = A3(*c), A3(*r); return lambda p: (lambda q: np.linalg.norm(np.maximum(np.abs(q) - r + e, 0), axis=-1) + np.minimum((np.abs(q) - r + e).max(-1), 0) - e)((p - c) if ax is None else (p - c) @ ax)
def sh(V, C, a=.06, s=3.4): return C * (1 + a*noise3(V, s))[:, None]
def add(g, f, col, lo, hi, tris, res=.035, kind='cloth', paint=None, dens=1.0): layer(g, f if isinstance(f, Blob) else solid(f, col), lo, hi, tris, res, kind, paint or (lambda V, C: sh(V, C)), dens)
grain = lambda V, C: C * (1 + .13*np.sin(V[:,0]*31 + V[:,1]*23 + 1.5*np.sin(V[:,2]*1.3)) + .06*noise3(V, 5))[:, None]
def metal(V, C): return C * (1 + .10*noise3(V, 6) + .07*noise3(V, 15, 3))[:, None]
# ---------- манекен бойца: столб, соломенное тело, панцирь, шлем с гребнем
begin('Dummy'); g = Group('dummy')
for a in (0, 1): g.box('wood', tint(R, OAK2, OAK), (-2.3, 2.3) if a else (-.4, .4), (-.4, .4) if a else (-2.3, 2.3), (0, .7), skip='D', bevel=.1)
add(g, cone((0,0,.4), (0,0,3.2), .42, .38), WD, (-.6,-.6,.4), (.6,.6,3.4), 40, paint=grain)
body = Blob().add(ell((0,0,5.2), (1.25,.86,1.35)), STRAW_).add(ell((0,0,3.7), (1.0,.8,.8)), STRAW_, .3).add(cone((-2.35,.05,5.9), (2.35,.05,5.9), .42, .42), STRAW_, .25).add(cone((0,0,6.2), (0,0,7.0), .4, .4), STRAW_, .1).add(ell((0,.05,7.35), (.72,.78,.85)), A3(196,164,112), .05)
for x in (-1.9, 1.9): body.add(tor((x,.05,5.9), (1,0,0), .42, .08), A3(120,82,50), .02)
def strawp(V, C):
    C = sh(V, C, .08, 5); q = np.abs(V[:,0]) > 1.15; C = C * (1 + .16*np.sin(np.arctan2(V[:,1], V[:,2]-5.9)*14)*q + .14*np.sin(V[:,0]*26)*(~q))[:, None]; e = (np.abs(V[:,0]) > 2.42); C[e] = STRAW2; return C
add(g, body, None, (-2.9,-1.1,2.9), (2.9,1.1,8.4), 520, .04, paint=strawp)
cu = Blob().add(ell((0,0,5.3), (1.42,1.02,1.3)), BR).add(ell((-.55,.62,5.75), (.55,.42,.42)), BR, .12).add(ell((.55,.62,5.75), (.55,.42,.42)), BR, .12)
for z in (4.55, 4.95):
    for s in (-1, 1): cu.add(ell((s*.32,.9,z), (.3,.18,.18)), BR, .08)
cuf = lambda p: (lambda r: (np.maximum(np.maximum(r[0], 4.15 + .25*np.abs(p[...,0]) - p[...,2]), np.maximum(p[...,2] - 6.35 + .5*np.exp(-(p[...,0]/.55)**2), -cyl((-3,0,5.95), (1,0,0), .62, .62, 6, .02)(p))), r[1]))(cu(p))
def cup(V, C): C = metal(V, C); z, x = V[:,2], np.abs(V[:,0]); C[(z < 4.45 + .25*x)] = BR2; C[(np.abs(z-5.35) < .03) & (x > .9)] = BR*.6; C[(x < .03) & (V[:,1] > 0)] = BR*.7; return C
add(g, cuf, BR, (-1.6,-1.2,4.0), (1.6,1.3,6.6), 420, .032, 'gold', cup, 1.3) if False else layer(g, cuf, (-1.6,-1.2,4.0), (1.6,1.3,6.6), 420, .032, 'gold', cup, 1.3)
gl = Blob().add(ell((0,0,7.6), (.95,1.02,.95)), BR).add(lambda p: np.maximum(tor((0,.05,7.55), (0,-.12,1), 1.12, .12)(p), -9), BR2, .06).add(cone((0,-.95,8.2), (0,.95,8.35), .13, .13), BR2, .05)
def glf(p):
    d, c = gl(p); x, y, z = np.abs(p[...,0]), p[...,1], p[...,2]; d = np.maximum(d, 6.75 - z); vis = np.maximum(np.abs(x - .38) - .24, np.maximum(np.abs(z - 7.35) - .11, .3 - y)); sl = np.maximum(np.abs(x - .3) - .2, np.maximum(np.abs(((z*8) % 1.6)/8 - .1) - .035, np.maximum(np.abs(z - 6.98) - .2, .3 - y))); return np.maximum(d, -np.minimum(vis, sl) * .9), c
layer(g, glf, (-1.35,-1.35,6.6), (1.35,1.4,8.75), 460, .028, 'gold', metal, 1.4)
add(g, U(boxf((0,0,4.2), (1.1,.86,.17)), ell((0,.86,4.2), (.3,.14,.3))), WD2, (-1.3,-1.1,3.8), (1.3,1.2,4.6), 60)
hb = lambda p: boxf((-2.55,.55,6.2), (.13,.95,.13))(p)
g2 = Group('dsword'); add(g2, U(cone((-2.45,.0,5.9), (-2.45,.9,6.25), .11, .11), boxf((-2.45,.95,6.27), (.5,.09,.12)), boxf((-2.45,2.2,6.75), (.2,1.25,.07), rotx(.37))), WD*1.2, (-3.1,-.2,5.6), (-1.8,3.8,7.6), 110, .024, paint=grain)
begin('DummyTint')  # красится в цвет расы бойца: туника, гребень, щит
g = Group('tunic'); sk = lambda p: np.maximum(np.abs(cone((0,0,4.4), (0,0,2.2), 1.05, 1.55)(p) + .07*np.sin(np.arctan2(p[...,0], p[...,1])*14)) - .05, np.maximum(p[...,2] - 4.2, 2.35 + .12*np.sign(np.sin(np.arctan2(p[...,0], p[...,1])*7)) - p[...,2])); add(g, sk, IVORY, (-1.9,-1.9,2.1), (1.9,1.9,4.4), 260, .036, paint=lambda V, C: np.where((V[:,2] < 2.62)[:,None], A3(236,196,96), sh(V, C)*(1 + .14*np.sin(np.arctan2(V[:,0], V[:,1])*14))[:,None]))
g = Group('crest'); cr = lambda p: np.maximum(np.maximum(np.abs(np.hypot(p[...,1], p[...,2] - 7.55) - 1.32) - .38 , np.abs(p[...,0]) - .15 - .03*np.sin(np.arctan2(p[...,1], p[...,2]-7.55)*40)), 7.75 - p[...,2] - .4*(p[...,1] < 0)); add(g, cr, IVORY, (-.3,-1.9,7.1), (.3,1.9,9.5), 170, .028, paint=lambda V, C: C*(.86 + .2*np.sin(np.arctan2(V[:,1], V[:,2]-7.55)*40))[:,None])
def scutum(p): x, y, z = p[...,0] - 2.5, p[...,1] - 1.15, p[...,2] - 5.0; d = np.abs(np.hypot(x, y + 2.2) - 2.35) - .09; return np.maximum(np.maximum(d, np.abs(x) - 1.35), np.maximum(np.abs(z) - 2.1, -y - 1.2))
def scp(V, C):
    x, z = V[:,0] - 2.5, V[:,2] - 5.0; C = sh(V, C, .05); r = np.hypot(x, z); G_ = A3(236,190,92); e = (np.abs(x) > 1.2) | (np.abs(z) > 1.94); C[e] = G_
    for a in range(4): t = math.pi/4 + a*math.pi/2; u, w = x*math.cos(t) + z*math.sin(t), -x*math.sin(t) + z*math.cos(t); C[(np.abs(w) < .07) & (u > .5) & (u < 1.55)] = G_; C[(np.abs(np.abs(w) - .22*np.clip(u-.6, 0, .5)) < .06) & (u > .6) & (u < 1.35)] = G_
    C[np.abs(r - .72) < .05] = G_; C[V[:,1] < .95 - .0*x] *= 1; return C
g = Group('scutum'); add(g, scutum, IVORY, (1.0,-.4,2.8), (4.0,1.6,7.2), 130, .03, paint=scp, dens=1.7)
begin('DummyBoss'); g = Group('boss'); add(g, ell((2.5,1.32,5.0), (.42,.3,.42)), BR2, (2,.9,4.5), (3,1.7,5.5), 60, .03, 'gold', metal)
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
begin('Flame'); g = Group('flame'); fl = Blob().add(ell((0,0,.5), (.36,.36,.5)), A3(255,190,70)).add(cone((0,0,.6), (.12,.05,1.9), .3, .02), A3(255,140,40), .2).add(cone((-.1,.1,.5), (-.22,.1,1.4), .2, .02), A3(255,150,50), .1); add(g, fl, None, (-.6,-.6,-.1), (.6,.6,2.1), 110, .034, 'glow')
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
# ---------- статуя гладиатора: бронза с патиной, рост 8 без меча
begin('Statue'); g = Group('statue'); K = A3(150,112,66); m = Blob()
m.add(ell((0,0,5.3), (1.0,.62,.95)), K).add(ell((0,.03,4.35), (.72,.5,.7)), K, .3).add(ell((-.42,.42,5.6), (.48,.3,.36)), K, .1).add(ell((.42,.42,5.6), (.48,.3,.36)), K, .1).add(cone((0,0,6.0), (0,.05,6.8), .32, .3), K, .1)
for z in (4.3, 4.65, 5.0): [m.add(ell((s*.22,.46,z), (.2,.14,.16)), K, .06) for s in (-1, 1)]
hipsR, kR, aR = A3(.42,0,3.6), A3(.75,.75,2.0), A3(.85,.55,.45); hipsL, kL, aL = A3(-.42,0,3.6), A3(-.75,-.1,2.0), A3(-.95,-.75,.45)
for h, k, a in ((hipsR,kR,aR), (hipsL,kL,aL)): m.add(cone(h, k, .54, .39), K, .15).add(cone(k, a, .37, .24), K, .06).add(ell((k+a)/2 + A3(0,-.12,.2), (.33,.36,.55)), K, .1).add(ell(a + A3(0,.3,-.28), (.3,.55,.22)), K, .06).add(cone(k + A3(0,.1,.1), a + A3(0,.16,.1), .41, .31), BR2*.9, .02)
m.add(lambda p: np.maximum(cone((0,0,4.0), (0,0,2.6), .78, 1.0)(p) + .06*np.sin(np.arctan2(p[...,0], p[...,1])*10), np.maximum(p[...,2] - 4.0, 2.75 + .4*np.abs(p[...,0]) - p[...,2])), K*1.05, .06).add(tor((0,0,3.98), (0,0,1), .72, .17), BR2, .03)
sR, eR, wR = A3(1.05,0,5.85), A3(1.85,.1,6.6), A3(1.65,.45,7.9); sL, eL, wL = A3(-1.05,0,5.85), A3(-1.5,.5,4.8), A3(-1.2,1.35,4.75)
for s, e_, w in ((sR,eR,wR), (sL,eL,wL)): m.add(ell(s, (.45,.42,.42)), K, .15).add(cone(s, e_, .43, .34), K, .1).add(cone(e_, w, .34, .23), K, .06).add(ell(w, (.24,.24,.24)), K, .05)
for t in np.linspace(.1, .9, 6): c = eR + (wR-eR)*t; m.add(tor(c, wR-eR, .3 - .07*t, .05), BR2*.9, .03)
m.add(ell((0,.05,7.2), (.62,.68,.72)), K, .05).add(tor((0,.08,7.2), (0,-.1,1), .78, .09), BR2, .05).add(lambda p: np.maximum(np.maximum(np.abs(np.hypot(p[...,1], p[...,2]-7.2) - .95) - .26, np.abs(p[...,0]) - .11), 7.35 - p[...,2]), K*1.15, .03)
sw = wR; m.add(cone(sw + A3(0,-.35,-.05), sw + A3(0,.35,.05), .1, .1), BR2, .02).add(boxf(sw + A3(-.02,0,.35), (.45,.12,.08)), BR2, .02); m.add(lambda p: (lambda q: np.maximum((np.abs(q[...,0])/np.maximum(.24*np.clip((2.7 - q[...,2])/.7, 0, 1), .02) + np.abs(q[...,1])/.1 - 1)*.08, .3 - q[...,2]))(p - sw), BR2, .02)
sc_ = wL + A3(0,.32,0); m.add(lambda p: (lambda q: np.maximum(np.abs(q[...,1] + .12*(q[...,0]**2 + q[...,2]**2)) - .08, np.hypot(q[...,0], q[...,2]) - 1.45))(p - sc_), K, .02).add(tor(sc_ + A3(0,-.2,0), (0,1,0), 1.4, .09), BR2, .02).add(ell(sc_ + A3(0,.05,0), (.35,.24,.35)), BR2, .03)
def stf(p): d, c = m(p); x, y, z = np.abs(p[...,0]), p[...,1], p[...,2]; return np.maximum(d, -np.maximum(np.maximum(np.abs(x-.26) - .17, np.abs(z-7.08) - .075), .45 - y)), c
def stp(V, C): C = metal(V, C); q = np.clip(noise3(V, 2.6, 4)*.8 + noise3(V, 9)*.4 - .25, 0, .55)[:, None]; return C*(1-q) + A3(92,142,118)*q
layer(g, stf, (-2.9,-1.4,-.02), (2.4,2.3,10.8), 1700, .042, 'gold', stp, 1.0)
# ---------- знамя
def helm(P, disc, w, g, z0):
    r = w*.17; N = lambda L: [(x*r, z0 + z*r) for x, z in L]; H = [(-.75,-1), (-.2,-1), (-.2,-.15), (.2,-.15), (.2,-1), (.75,-1), (.85,.1), (.55,.75), (0,.95), (-.55,.75), (-.85,.1)]
    for q in ([H[0],H[1],H[2],H[10]], [H[3],H[4],H[5],H[6]], [H[10],H[2],H[3],H[6],H[7],H[8],H[9]]): g.solid('cloth', lin(GOLD), [P(N(q)[::-1], .27)], 0)
    for i in range(9): a, b = (math.pi*(.08 + .84*j/9) for j in (i, i+.82)); g.solid('cloth', lin(GOLD), [P(N([(1.05*math.cos(a),1.05*math.sin(a)), (1.45*math.cos(a),1.45*math.sin(a)), (1.45*math.cos(b),1.45*math.sin(b)), (1.05*math.cos(b),1.05*math.sin(b))])[::-1], .27)], 0)
begin('Banner'); banner('banner', 5, 12, .25, (150,34,32), helm)
import setkit; setkit.DENSITY.update(statue=1.0, dummy=1.5, scutum=1.6, banner=1.2, torch=1.6, chain=1.3, stall=.9, awning=.8, grind=1.2, anvil=1.2, plaque=1.3, **{f'weap{i}': 1.9 for i in range(1, 11)})
kit.FILL = True; finish('Props', out, tex, '_props.glb', cage=.13, ray=.3)
