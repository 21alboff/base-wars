"""Манекен бойца: python dummy.py <папка> <размер картинки> [draft]. Нужно тело <папка>/dummy_body.npz (statue_body.py ... dummy).
Резное деревянное тело с лицом на столбе, бронзовый панцирь и шлем. DummyTint красится в цвет расы, DummyBoss это умбон щита."""
from armour import *
import armour
armour.HZ = HZ = 7.92  # шлем сдвинут на затылок, лицо открыто
WOOD_, WOOD2_, BRZ, POL, LEA, STEEL_, ROPE, IVORY, GILT = A3(196,142,88), A3(120,76,46), A3(186,132,66), A3(222,170,92), A3(96,58,40), A3(150,154,162), A3(206,174,116), A3(238,230,214), A3(236,192,92)
torso = lambda p: mx(np.abs(p[..., 0]) - 1.05, p[..., 1] - 1.0)
sR, eR, wR, sL, eL, wL = (J[k] for k in ('RightArm', 'RightForeArm', 'RightHand', 'LeftArm', 'LeftForeArm', 'LeftHand')); G, S_ = Z['G_Right'], Z['G_Left']
# ---------- дерево: тело до пояса, глаза, суставы, столб с крестовиной
w = Blob().add(lambda p: mx(B(p), 4.35 - p[..., 2]), WOOD_)
EYES = [A3(s*.148 - .005, front(s*.148 - .005, 7.66, .05) - .035, 7.66) for s in (-1, 1)]
for s, c in zip((-1, 1), EYES): w.add(ell(c, (.092, .055, .052)), A3(224,206,172), .008).add(cone(c + A3(-.085*s, .035, .085), c + A3(.10*s, .0, .115), .026, .018), WOOD2_, .012)  # резные глаза и брови
w.add(ell((0, .42, 7.38), (.20, .27, .22)), WOOD_, .02).add(ell((0, .50, 7.30), (.15, .222, .085)), WOOD_*.72, .01)  # рот и ноздри у основы сквозные
for s in (-1, 1): w.add(ell((s*.05, .70, 7.45), (.05, .08, .05)), WOOD_, .02)
for a, b, t in ((sR, eR, 1.0), (eR, wR, 1.0), (sL, eL, 1.0), (eL, wL, 1.0)):  # шарниры локтей и запястий
    c = a + (b - a)*t; w.sub(lambda p, a=a, b=b, c=c: mx(-(B(p) + .035), np.abs((p - c) @ (b - a))/np.linalg.norm(b - a) - .022, np.linalg.norm(p - c, axis=-1) - .55), .012)
post = Blob().add(cone((0, .08, .5), (0, .08, 4.5), .34, .30), WOOD2_).add(cyl((0, .08, .62), (0, 0, 1), .52, .40, .34, .06), WOOD2_, .05).add(cyl((0, .08, 3.0), (0, 0, 1), .37, .37, .10, .03), BRZ, .01)
boxf = lambda c, r, e=.05: (lambda p: (lambda q: np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - e)(np.abs(p - A3(*c)) - A3(*r) + e))
for r in ((2.05, .30, .27), (.30, 2.05, .27)): post.add(boxf((0, .08, .32), r), WOOD2_, .02)
for x, y in ((1.75, 0), (-1.75, 0), (0, 1.75), (0, -1.75)): post.add(cyl((x, y + .08, .55), (0, 0, 1), .13, .11, .1, .03), STEEL_, .01).add(boxf((x*.62, y*.62 + .08, .32), (.10 if x else .335, .10 if y else .335, .30), .03), STEEL_*.8, .01)
for z in np.arange(1.5, 2.3, .105): post.add(tor((0, .08, z), (.06, .03, 1), .345, .055), ROPE, .015)
# ---------- панцирь: грудь и живот отчеканены, край завальцован
cu = Blob().add(lambda p: B(p) - .085, BRZ)
for s in (-1, 1):
    x = s*.42; cu.add(ell((x, front(x, 6.30) - .03, 6.29), (.50, .15, .30), rotx(-.12)), BRZ, .07)
    for z, r in ((5.72, .20), (5.43, .19), (5.17, .175)): cu.add(ell((s*.185, front(s*.175, z) - .02, z), (r, .125, .16)), BRZ, .05)
NK = A3(0, .16, 7.02)
def cut(p, e=0):  # вырезы под шею и руки
    x, z = np.abs(p[..., 0]), p[..., 2]; return mx(np.abs(p[..., 0]) - 1.05, p[..., 1] - 1.3, 4.86 - z - e, .50 - e - np.linalg.norm((p - NK)*A3(.95, .9, 1.0), axis=-1), z - 6.98, x - .98 + .16*np.clip((6.55 - z)/.5, 0, 1) - e, *[(.43 - e) - np.hypot(np.hypot(p[..., 1] - c[1], p[..., 2] - c[2] + .16), .0) - np.maximum(.72 - x, 0)*2.2 for c in (sR,)])
hide = lambda p: mx(-B(p) - .02, -9)
cuir = lambda p: (lambda r: (mx(r[0], cut(p), hide(p), np.minimum(.32 - np.abs(p[..., 0]), p[..., 2] - 6.72)), r[1]))(cu(p))
trim = lambda p: mx(np.hypot(cu(p)[0] - .01, cut(p, 0)) - .042, hide(p), np.minimum(.32 - np.abs(p[..., 0]), p[..., 2] - 6.72))
c_ = Blob().add(lambda p: cuir(p)[0], BRZ).add(trim, POL, .012)
for k in range(12):  # солнце на груди
    a = k*math.pi/6; q0 = A3(0, front(0, 6.42) + .13, 6.42); d_ = A3(math.cos(a), 0, math.sin(a)); c_.add(cone(q0 + d_*.10, q0 + d_*(.26 if k % 2 else .20), .035, .008), POL, .01)
c_.add(ell((0, front(0, 6.42) + .12, 6.42), (.10, .06, .10)), POL, .01)
zb = 4.80; c_.add(lambda p: mx(B(p) - .15, np.abs(p[..., 2] - zb) - .17, torso(p), hide(p)), LEA, .012); fy = front(0, zb) + .06
for z in (zb - .16, zb + .16): c_.add(lambda p, z=z: mx(B(p) - .185, np.abs(p[..., 2] - z) - .032, torso(p), hide(p)), POL, .01)
c_.add(cyl((0, fy, zb), (0, 1, 0), .26, .23, .2, .04), POL, .02).add(ell((0, fy + .19, zb), (.11, .07, .11)), BRZ*.8, .01)
# кольчатый рукав, поручи, кожаные птеруги
def manica(p):
    t, d = seg(p, sR, eR); u, e = seg(p, eR, wR); s = np.where(d < e, (t - 1)*np.linalg.norm(eR - sR), u*np.linalg.norm(wR - eR)); w_ = (s/.17) % 1
    return mx(B(p) - .045 - .06*(1 - w_)**.7, np.minimum(d, e) - .6, (.06 - t)*1.1, (u - .95)*1.2, hide(p))
c_.add(manica, STEEL_, .008); c_.add(lambda p: (lambda q: mx(B(p) - .06, .30 - q[0], q[0] - .92, q[1] - .5, hide(p)))(seg(p, eL, wL)), LEA, .01)
for t0 in (.33, .62, .90): c_.add(lambda p, t0=t0: (lambda q: mx(B(p) - .10, np.abs(q[0] - t0)*1.15 - .035, q[1] - .5, hide(p)))(seg(p, eL, wL)), POL, .01)
c_.add(strips, LEA, .01).add(studs, POL, .01)
# ---------- шлем с открытым лицом: купол, поля, нащёчники
h = Blob().add(lambda p: mx(np.abs(dome(0)(p) + .01) - .035, HZ - .06 - p[..., 2]), BRZ).add(brim, BRZ, .03).add(lambda p: np.hypot(np.hypot((p[..., 0] - hx)/.86, p[..., 1] - hy) - .92, p[..., 2] - (HZ - .17 - .10*np.clip(hy - p[..., 1], 0, 1) + .06*np.clip(p[..., 1] - hy, 0, 1))) - .05, POL, .02).add(lambda p: mx(np.abs(dome(.03)(p)) - .03, np.abs(p[..., 2] - HZ - .10) - .07), POL, .01)
shell = lambda p: np.hypot((p[..., 0] - hx)/1.0, (p[..., 1] - hy - .02)/1.24) - .455 + .13*np.clip(7.5 - p[..., 2], 0, 1)
def cheek(p, e=0): x, y, z = np.abs(p[..., 0] - hx), p[..., 1], p[..., 2]; f = .56 - .20*np.exp(-((z - 7.42)/.13)**2) ; return mx(np.abs(shell(p)) - .035 - e, z - HZ, 7.10 + .5*np.clip(y - .30, 0, 1) - z, y - f - .02, -.55 - y, 7.12 + 1.05*np.clip(.12 - y, 0, .3) - z, .235 - x - (y < 0)*.5)
h.add(cheek, BRZ, .02).add(lambda p: mx(cheek(p, .02), .045 - np.abs(cheek(p) + .055) - .0*p[..., 0] - .02), POL, .01)
for s in (-1, 1): h.add(ell((hx + s*.47, hy + .02, 7.57), (.06, .10, .10)), POL, .01)
h.add(lambda p: crest(p, 0, .12, .14, 0), POL, .012)
# ---------- деревянный меч
ax = Z['A_Right']/np.linalg.norm(Z['A_Right']); ax = ax + A3(.30, .25, 0); ax /= np.linalg.norm(ax); ex = np.cross(ax, A3(0, 1, 0)); ex /= np.linalg.norm(ex); ey = np.cross(ax, ex)
def sq(p): q = p - G; return q @ ex, q @ ey, q @ ax
sw = Blob().add(lambda p: (lambda q: mx(np.hypot(q[1]/np.where(q[2] > 2.2, np.clip((2.75 - q[2])/.55, .05, 1), 1)/.20, q[0]/.075)*.075 - .075, .3 - q[2], q[2] - 2.72))(sq(p)), WOOD_*1.02).add(cone(G - ax*.34, G + ax*.30, .085, .085), LEA, .01).add(lambda p: (lambda q: mx(np.abs(q[1]) - .36, np.abs(q[0]) - .12, np.abs(q[2] - .34) - .07))(sq(p)), WOOD2_, .03).add(ell(G - ax*.42, (.16, .16, .14)), WOOD2_, .02)
# ---------- красится в цвет расы: юбка, гребень, щит
sn = A3(-.62, .80, 0); sn /= np.linalg.norm(sn); su = np.cross(sn, A3(0, 0, 1)); sc_ = S_ + sn*.34 + A3(-.05, 0, -.35); SW, SH = .98, 1.62
def shq(p): q = p - sc_; x, z, d = q @ su, q @ A3(0, 0, 1), q @ sn; return x, z, d + .30*x*x
def scut(p): x, z, d = shq(p); return mx(np.abs(d) - .05, np.abs(x) - SW, np.abs(z) - SH + .12*x*x)
rim = lambda x, z: np.minimum(SW - np.abs(x), SH - .12*x*x - np.abs(z))
def relief(p):
    x, z, d = shq(p); r = np.hypot(x, z*.8); a = np.arctan2(z, x); bolt = np.minimum(mx(np.abs(np.abs(x) - .10 - .10*((np.abs(z)*2.4) % 1)) - .045, .52 - np.abs(z), np.abs(z) - 1.32), mx(np.abs(np.abs(z) - .10 - .09*((np.abs(x)*2.6) % 1)) - .045, .50 - np.abs(x), np.abs(x) - .80))
    return mx(np.abs(d - .05) - .035, mn(bolt, np.abs(r - .47) - .035))
shd = Blob().add(scut, IVORY).add(lambda p: mx(np.abs(shq(p)[2]) - .10, scut(p) - .02, rim(*shq(p)[:2]) - .10), GILT, .01).add(relief, GILT, .01)
skc = lambda p: (skirt(p), np.where(((p[..., 2] - 3.32 - .09*np.sin(np.arctan2(*(np.moveaxis(p - HC, -1, 0)[:2]))*5 + 1)) < .13)[..., None], GILT, IVORY))
crc = lambda p: (mx(crest(p, .10), .56 - np.hypot((p[..., 1] - hy)/1.07, p[..., 2] - HZ)), np.broadcast_to(IVORY, p.shape).copy())
boss = Blob().add(ell(sc_ + sn*.04, (.32, .32, .32)), POL).add(tor(sc_ + sn*.05, sn, .33, .05), BRZ, .02)
def paint(field, wood=0, k=1.0):
    def f(V, C):
        ao, N = shade(field, V); C = C*(.62 + .46*ao)[:, None]*(1 + .05*noise3(V, 1.8))[:, None]
        if wood:  # волокна идут вдоль тела, вокруг сучков расходятся
            q = np.abs(C - WOOD_*C.mean(1, keepdims=True)/WOOD_.mean()).sum(1) < 40; g_ = np.sin((V[:, 0]*1.0 + V[:, 1]*.6 + .10*np.sin(V[:, 2]*2.2) + .05*noise3(V, 3))*46); C = C*(1 + .085*g_*q)[:, None]
            for c in EYES: x, z = V[:, 0] - c[0], V[:, 2] - c[2]; d = np.hypot(x, z); e = V[:, 1] > c[1] - .03; o_ = np.hypot(x/.108, z/.064); C[(o_ > .86) & (o_ < 1.12) & e] = A3(58,34,24); C[(d < .044) & e] = A3(70,96,70); C[(d < .022) & e] = A3(24,18,16); C[(np.hypot(x + .014, z - .016) < .010) & e] = A3(255,250,240)
        else: C = C*(1 + .05*noise3(V, 13, 3))[:, None]
        return C
    return f
begin('Dummy'); g = Group('dummy'); lay = lambda g, f, lo, hi, tris, res, **k: layer(g, f, lo, hi, tris, res, dens=k.pop('dens', 1.0), **k)
body = (-2.0, -1.0, 4.3), (2.0, 2.6, 8.4)
lay(g, w, *body, 2400, .026, kind='cloth', paint=paint(w, 1)); lay(g, post, (-2.2, -2.1, 0), (2.2, 2.3, 4.6), 520, .034, kind='cloth', paint=paint(post))
lay(g, c_, (-2.0, -1.3, 3.6), (2.0, 2.6, 7.2), 3400, .026, kind='gold', paint=paint(c_)); lay(g, h, (-1.0, -1.1, 6.9), (1.0, 1.3, 8.8), 1300, .022, kind='gold', paint=paint(h), dens=1.2)
q = np.array([G - ax*.6, G + ax*2.8]); lay(g, sw, q.min(0) - .45, q.max(0) + .45, 160, .024, kind='cloth', paint=paint(sw, 1))
begin('DummyTint'); g2 = Group('dtint'); lay(g2, skc, (-1.7, -1.3, 3.1), (1.6, 1.5, 4.85), 700, .028, kind='cloth', paint=paint(skc)); lay(g2, crc, (-.3, -1.2, 7.3), (.3, 1.4, 9.2), 260, .024, kind='cloth', paint=paint(crc)); lay(g2, shd, sc_ - 1.75, sc_ + 1.75, 420, .024, kind='cloth', paint=paint(shd), dens=1.1)
begin('DummyBoss'); g3 = Group('dboss'); lay(g3, boss, sc_ - .5, sc_ + .5, 90, .024, kind='gold', paint=paint(boss))
dump([g, g2, g3]); kit.FILL = True; finish('Dummy', out, tex, '_dummy.glb', cage=.05, ray=.14)
