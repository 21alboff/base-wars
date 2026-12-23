"""Бронзовая статуя гладиатора: python statue.py <папка> <размер картинки> [draft]
Тело из statue_body.py (<папка>/statue_body.npz), доспех вылеплен по его поверхности: каждая часть это тело, раздутое на толщину и обрезанное.
Рост 8 без гребня, смотрит в +y, стоит на своей бронзовой плите."""
from armour import *
R, L = 'Right', 'Left'; BRZ, POL, DRK, CLO, PAT = A3(164,110,58), A3(192,136,74), A3(112,74,44), A3(140,92,52), A3(84,146,126)
torso = lambda p: mx(np.abs(p[..., 0]) - 1.12, p[..., 1] - 1.05)
m = Blob().add(B, BRZ)
# мышцы груди и живота поверх основы
for s in (-1, 1):
    x = s*.42 - .03; m.add(ell((x, front(x, 6.30) - .115, 6.29), (.50, .14, .30), rotx(-.12)), BRZ, .07)
    for z, w in ((5.72, .20), (5.43, .19), (5.17, .175)): m.add(ell((s*.185 - .02, front(s*.175, z) - .105, z), (w, .125, .16)), BRZ, .05)
# пояс и пряжка
zb = 4.86; m.add(lambda p: mx(B(p) - .09, np.abs(p[..., 2] - zb) - .24, torso(p)), DRK, .015)
for z in (zb - .22, zb + .22): m.add(lambda p, z=z: mx(B(p) - .135, np.abs(p[..., 2] - z) - .04, torso(p)), POL, .015)
fy = front(0, zb); m.add(cyl((0, fy - .02, zb), (0, 1, 0), .30, .27, .2, .04), POL, .02).add(tor((0, fy + .17, zb), (0, 1, 0), .23, .03), POL, .01).add(ell((0, fy + .17, zb), (.12, .08, .12)), POL, .02)
for k in range(8): a = k*math.pi/4; m.add(ell((.17*math.cos(a), fy + .175, zb + .17*math.sin(a)), (.035, .03, .035)), POL, .01)
for x in (-.75, -.55, .55, .75): m.add(ell((x, front(x, zb, .06) + .1, zb), (.07, .06, .07)), POL, .01)
# юбка: складки ткани и полосы кожи с заклёпками от пояса
m.add(skirt, CLO, .02).add(strips, DRK, .012).add(studs, POL, .01)
# наколенники и поножи
for S in (R, L):
    k, a = J[S + 'Leg'], J[S + 'Foot']; fr = J[S + 'ToeBase'] - a; fr[2] = 0; fr /= np.linalg.norm(fr); ax = (k - a)/np.linalg.norm(k - a); side = np.cross(fr, ax)
    near = lambda p, a=a, k=k: seg(p, a, k)
    def grv(p, t0=.12, t1=1.12, th=.075, a=a, k=k, fr=fr): t, d = seg(p, a, k); f = (p - a - t[..., None]*(k - a)) @ fr; return mx(B(p) - th, (t0 - t)*1.8, (t - t1)*1.8, -.04 - f, d - .75)
    m.add(grv, POL*.96, .012); m.add(lambda p, g=grv: mx(g(p, .10, .17, .12)), POL, .01).add(lambda p, g=grv: mx(g(p, .84, .90, .12)), POL, .01)
    m.add(lambda p, g=grv, a=a, k=k, side=side: mx(g(p, .2, .82, .115), np.abs((p - a - seg(p, a, k)[0][..., None]*(k - a)) @ side) - .035), POL, .03)  # ребро спереди
    kc = k + fr*.27 + ax*.02; m.add(ell(kc, (.25, .16, .27)), POL, .04).add(tor(kc + fr*.12, fr, .2, .03), POL, .01)
    for t0 in (.28, .68): m.add(lambda p, t0=t0, a=a, k=k: (lambda q: mx(B(p) - .05, np.abs(q[0] - t0)*1.8 - .06, q[1] - .75))(seg(p, a, k)), DRK, .01)
    # сандалии: подошва и ремни
    tp_ = J[S + 'ToeBase']; g0 = BP[np.linalg.norm(BP[:, :2] - tp_[:2], axis=1) < .5][:, 2].min()
    m.add(lambda p, a=a, g0=g0, tp_=tp_: mx(np.hypot(np.maximum(B(p + A3(0, 0, .0)) - .05, 0), 0) + np.minimum(B(p) - .05, 0), p[..., 2] - g0 - .10, seg(p, a, tp_)[1] - .75), DRK, .01)
    ft = tp_ + fr*.45
    for t0 in (.0, .33, .66): m.add(lambda p, t0=t0, a=a, ft=ft: (lambda q: mx(B(p) - .045, np.abs(q[0] - t0)*np.linalg.norm(ft - a) - .055, q[1] - .5))(seg(p, a, ft)), DRK, .01)
# правая рука в кольчатом рукаве, наплечник и ремень через грудь
sh, el_, wr = J['RightArm'], J['RightForeArm'], J['RightHand']
def manica(p):
    t, d = seg(p, sh, el_); u, e = seg(p, el_, wr); arm = np.where(d < e, 1 - t, -u); s = np.where(d < e, (t - 1)*np.linalg.norm(el_ - sh), u*np.linalg.norm(wr - el_)); w = (s/.185) % 1
    return mx(B(p) - .045 - .065*(1 - w)**.7, np.minimum(d, e) - .62, (.22 - t)*1.1, (u - .97)*1.2)
m.add(manica, POL*.92, .008)
for i, (r, off) in enumerate(((.60, 0), (.55, .24), (.50, .46))):  # три пластины внахлёст
    d_ = (el_ - sh)/np.linalg.norm(el_ - sh); up = A3(.15, 0, 1) - d_*(A3(.15, 0, 1) @ d_); up /= np.linalg.norm(up); c = sh + d_*(off - .02)
    m.add(lambda p, c=c, r=r, d_=d_, up=up: mx(np.abs(ell(c, (r, r*1.02, r))(p)) - .035, -.12 - (p - c) @ up, (p - c) @ d_ - .30, -.36 - (p - c) @ d_), POL, .008)
    m.add(lambda p, c=c, r=r, d_=d_, up=up: mx(np.abs(ell(c, (r, r*1.02, r))(p) - .02) - .045, -.12 - (p - c) @ up, np.abs((p - c) @ d_ - .28) - .035), POL, .008)
bn = A3(.62, 0, .78); bc = A3(-.05, 0, 6.12) @ bn
m.add(lambda p: mx(B(p) - .06, np.abs(p @ bn - bc) - .105, torso(p), 5.1 - p[..., 2], np.abs(p[..., 0]) - .98), DRK, .012)
for t in np.linspace(-.6, .75, 6):
    q = A3(-.05, 0, 6.12) + A3(.78, 0, -.62)*-t; m.add(ell((q[0], front(q[0], q[2], .07) + .05, q[2]), (.06, .05, .06)), POL, .01)
# плащ: лежит на левом плече и падает за спиной
def cape(p):
    x, y, z = p[..., 0], p[..., 1], p[..., 2]; h = np.clip((6.95 - z)/4.9, 0, 1); xc = -.22 - .12*h; w = .80 + .42*h; f = np.sin((x - xc)*11/(w) + 1.5*h + .6*np.sin(z*1.3)); yb = -.52 - .62*h - .10*f*(.35 + h) + .30*((x - xc)/w)**2
    return mx(np.abs(y - yb)*.8 - .05, np.abs(x - xc) - w, z - 6.85, 2.0 + .1*f - z)
def drape(p): x, z = p[..., 0], p[..., 2]; f = np.sin((x*.75 + z*.45 + p[..., 1]*.5)*22); return mx(B(p) - .12 - .035*f, 6.52 + .5*(x + .62) - z, x + .18, -1.22 - x, p[..., 1] - .72, np.linalg.norm(p - A3(-.62, .1, 6.85), axis=-1) - .82)
m.add(cape, CLO, .05).add(drape, CLO, .07); fc = A3(-.52, front(-.52, 6.72) + .1, 6.72); m.add(ell(fc, (.13, .06, .13)), POL, .01).add(tor(fc + A3(0, .03, 0), (0, 1, .2), .13, .03), POL, .01)
# шлем: купол, поля, забрало с решёткой, гребень
m.add(lambda p: mx(dome(0)(p), HZ - .05 - p[..., 2]), POL, .02)
m.add(brim, POL, .03); m.add(lambda p: np.hypot(np.hypot((p[..., 0] - hx)/.86, p[..., 1] - hy) - .92, p[..., 2] - (HZ - .17 - .10*np.clip(hy - p[..., 1], 0, 1) + .06*np.clip(p[..., 1] - hy, 0, 1))) - .05, POL, .02)
m.add(lambda p: mx(dome(.035)(p), np.abs(p[..., 2] - HZ - .10) - .07), POL*1.05, .01)
vis = lambda p, e=0: np.hypot(np.hypot((p[..., 0] - hx)/1.0, (p[..., 1] - hy - .02)/1.24) - .455 + .10*np.clip(7.3 - p[..., 2], 0, 1), 0) - .035 - e
visor = lambda p, e=0: mx(vis(p, e), p[..., 2] - HZ, 6.98 + .22*np.clip(p[..., 1]*-1 + .25, 0, 1) - p[..., 2], hy - .22 - p[..., 1])
EY = [(hx + s*.185, 7.50) for s in (-1, 1)]; er = lambda p, e: np.hypot(p[..., 0] - e[0], (p[..., 2] - e[1])*1.05)
def visor_(p):
    d = visor(p); x, z = p[..., 0], p[..., 2]
    for e in EY: d = mx(d, .135 - er(p, e))
    for s in (-1, 1):
        for i in range(3): d = mx(d, -mx(np.abs(z - 7.22 + .075*i) - .02, np.abs(np.abs(x - hx) - .17 + .015*i) - .085))  # прорези для дыхания
    return d
m.add(visor_, POL, .008)
for e in EY: m.add(lambda p, e=e: mx(visor(p, .035), np.abs(er(p, e) - .155) - .03), POL*1.05, .008).add(lambda p, e=e: mx(vis(p, -.005), er(p, e) - .15, np.minimum(np.abs((p[..., 0] - e[0] + .035) % .07 - .035), np.abs((p[..., 2] - e[1] + .035) % .07 - .035)) - .012, hy - p[..., 1]), DRK, .004)
m.add(lambda p: mx(visor(p, .05), np.abs(p[..., 0] - hx) - .035 - .05*np.clip(7.3 - p[..., 2], 0, .3)), POL*1.05, .02)  # ребро забрала
m.add(crest, BRZ*.95, .02); m.add(lambda p: crest(p, 0, .12, .14, 0), POL, .012)
# плита и камень под левой ногой
lf = J['LeftToeBase']; m.add(cyl((-.15, .1, -.34), (0, 0, 1), 2.02, 1.92, .33, .05), BRZ*.9, .03).add(tor((-.15, .1, -.06), (0, 0, 1), 1.93, .05), POL, .02)
gl = BP[np.linalg.norm(BP[:, :2] - lf[:2], axis=1) < .5][:, 2].min(); print('под левой ногой', gl, flush=True)
if gl > .04: m.add(lambda p: mx(ell((lf[0]*.88, lf[1] - .34, -.10), (.62, .84, gl + .12))(p) + .03*noise3(p, 3.5, 2), p[..., 2] - gl - .01), DRK, .03)
# ---------- меч и щит
G, S_ = Z['G_Right'], Z['G_Left']; ax = Z['A_Right'] if 'A_Right' in Z.files else A3(.1, -.30, 1); ax = ax/np.linalg.norm(ax); ex = np.cross(ax, A3(0, 1, 0)); ex /= np.linalg.norm(ex); ey = np.cross(ax, ex)
def sq(p): q = p - G; return q @ ex, q @ ey, q @ ax
def blade(p): u, v, h = sq(p); w = .19 - .05*np.sin(np.clip((h - .4)/1.6, 0, 1)*math.pi)*.8; w = np.where(h > 2.3, .17*np.clip((2.95 - h)/.65, 0, 1), w); th = .05; return mx((np.abs(u)/np.maximum(w, .01) + np.abs(v)/th - 1)*.045, .3 - h, h - 2.96)
sword = Blob().add(blade, POL*1.08).add(lambda p: (lambda q: mx(np.abs(q[0]) - .015, np.abs(np.abs(q[1]) - .05) - .012, .4 - q[2], q[2] - 2.2))(sq(p)), POL, .01)
sword.add(cone(G - ax*.36, G + ax*.32, .085, .085), DRK, .01).add(lambda p: (lambda q: mx(np.abs(q[0]) - .34, np.abs(q[1]) - .13, np.abs(q[2] - .36) - .07))(sq(p)), POL, .03).add(ell(G - ax*.45, (.17, .17, .15)), POL, .02)
for t in np.linspace(-.28, .24, 7): sword.add(tor(G + ax*t, ax, .085, .02), DRK, .01)
sn = A3(-.72, .69, .06); sn /= np.linalg.norm(sn); sc_ = S_ + sn*.36 + A3(-.02, -.18, -.02); su = np.cross(sn, A3(0, 0, 1)); su /= np.linalg.norm(su); sv = np.cross(su, sn); RS = 1.38
def shq(p): q = p - sc_; x, z, h = q @ su, q @ sv, q @ sn; r = np.hypot(x, z); return r, np.arctan2(x, z), h + .17*r*r - .05
def plate(p): r, a, h = shq(p); return mx(np.abs(h) - .05, r - RS)
def rays(p): r, a, h = shq(p); n = 12; u = np.abs((a*n/(2*math.pi) + .5) % 1 - .5)*2*math.pi*r/n; return mx(np.abs(h - .05) - .035, u - .13*np.clip((.95 - r)/.6, 0, 1), .3 - r, r - .95)
def wreath(p): r, a, h = shq(p); n = 26; u = ((a*n/(2*math.pi)) % 1 - .5)*2*math.pi*r/n; v = r - 1.10; s = np.where(v > 0, 1, -1); return mx(np.sqrt(((u - s*.02 + np.abs(v)*.6)/.10)**2 + ((np.abs(v) - .065)/.06)**2 + ((h - .05)/.05)**2) - 1, -9)*.04
shield = Blob().add(plate, BRZ).add(rays, POL, .012).add(wreath, POL, .012).add(lambda p: (lambda q: np.hypot(q[0] - RS, q[2]) - .085)(shq(p)), POL, .02).add(lambda p: (lambda q: np.hypot(q[0] - .95, q[2] - .05) - .035)(shq(p)), POL, .01).add(ell(sc_ + sn*.08, (.33, .33, .33)), POL, .03).add(tor(sc_ + sn*.09, sn, .33, .05), POL, .01).add(cone(S_ - sv*.42, S_ + sv*.42, .07, .07), DRK, .02)
for s in (-1, 1): shield.add(cone(S_ + sv*.42*s, sc_ + sv*.5*s - sn*.02, .07, .09), DRK, .03)
def paint(field):
    def f(V, C):
        ao, N = shade(field, V)
        C = C*(.70 + .42*ao)[:, None]*(1 + .06*noise3(V, 1.7))[:, None]*(1 + .035*noise3(V, 9, 3))[:, None]
        q = np.clip((.80 - ao)*1.5 + .26*noise3(V*A3(1, 1, .35), 3.1, 4) - .10, 0, .72)*np.clip(1.15 - .1*V[:, 2] + .35*N[:, 2], .25, 1); return C*(1 - q[:, None]) + PAT*(.62 + .5*ao)[:, None]*q[:, None]
    return f
begin('Statue'); g = Group('statue', [Matrix.Translation((0, 0, .34))]); K_ = dict(kind='gold')
layer(g, m, (-2.3, -2.05, -.36), (2.75, 2.5, 9.0), 8600, .026, paint=paint(m), dens=1.0, **K_)
def around(pts, r): q = np.array(pts); return q.min(0) - r, q.max(0) + r
layer(g, sword, *around([G - ax*.5, G + ax*2.95], .4), 520, .012, paint=paint(sword), dens=1.0, **K_)
layer(g, shield, *around([sc_ + su*RS, sc_ - su*RS, sc_ + sv*RS, sc_ - sv*RS, S_], .5), 1200, .022, paint=paint(shield), dens=1.0, **K_)
dump([g]); kit.FILL = True; finish('Statue', out, tex, '_statue.glb', cage=.05, ray=.14)
