"""Общие детали дворца и собора: окна, знамёна, ворота."""
import math, random
import setkit
from setkit import *
kit.MOSS = .01; materials(); kit.MATS['cloth'] = kit.mat('cloth', 'tile')
WARM, WARM2, PALE = (212,190,150), (172,148,112), (232,214,178); SLATE, SLATE2 = (70,88,120), (112,132,164); TEAL, TEAL2 = (34,132,140), (92,186,176); BRONZE, BRONZE2 = (122,118,82), (92,100,76)
RED, CREAM = (204,58,44), (238,220,176); R = random.Random(8); RZ = lambda d: Matrix.Rotation(math.radians(d), 4, 'Z'); ROT8 = [RZ(45*i) for i in range(8)]
def flatwin(g, y, z, w, h, seed, fw, d, bars=2):
    """окно, у которого проём нарисован: низкая модель это плита по наружному краю наличника"""
    low, g.v, g.f, g.uv, g.n = (g.v, g.f, g.uv, g.n), [], [], [], []
    g.window(0, y, z, w, h, seed, fw=fw, d=d, base=PALE, bars=bars); g.v, g.f, g.uv, g.n = low
    W2, H2 = w/2 + fw, h + fw; pts = [(-W2, z-.6)] + [(-W2*math.cos(math.pi*i/4), z + H2 - W2 + W2*math.sin(math.pi*i/4)) for i in range(5)] + [(W2, z-.6)]
    V = lambda a, yy: Vector((a[0], yy, a[1])); g.quad([V(a, y+d) for a in pts])
    for a, b in zip(pts, pts[1:]): g.quad([V(a, y-.3), V(b, y-.3), V(b, y+d), V(a, y+d)])
def low_only(g, f):
    """f рисует высокую модель, а её низкие грани не нужны"""
    k = g.v, g.f, g.uv, g.n; g.v, g.f, g.uv, g.n = [], [], [], []; f(); g.v, g.f, g.uv, g.n = k
def banner(name, w, h, y, field, emblem):
    """знамя: верх на z = 0, свисает вниз раздвоенным хвостом, полотно на плоскости y"""
    g = Group(name); a = w/2; P = lambda pts, d: [Vector((x, y + d, z)) for x, z in pts]; out_ = lambda k: [(-a+k, -.2-k*.6), (a-k, -.2-k*.6), (a-k, -h+k*.3), (0, -h + a*.75 + k), (-a+k, -h+k*.3)]
    def sheet(pts, d, c):  # полосами, чтобы ткань шла складкой
        for q in ([pts[0], (0, pts[0][1]), pts[3], pts[4]], [(0, pts[0][1]), pts[1], pts[2], pts[3]]): g.solid('cloth', lin(c), [P(q, d)], 0)
    sheet(out_(0), 0, GOLD); sheet(out_(w*.07), .05, field); sheet(out_(w*.13), .09, GOLD); sheet(out_(w*.16), .13, field)
    disc = lambda r, k, d, c, z0=-h*.38, rot=0: g.solid('cloth', lin(c), [P([(r*math.cos(2*math.pi*i/k + rot), z0 + r*math.sin(2*math.pi*i/k + rot)) for i in range(k)][::-1], d)], 0)
    disc(w*.27, 28, .18, GOLD); disc(w*.215, 28, .22, field); emblem(P, disc, w, g, -h*.38)
    q = out_(0); L = [(x, z) for x, z in q]
    for tri in ([L[0], (0, L[0][1]), L[3], L[4]], [(0, L[0][1]), L[1], L[2], L[3]]): g.quad(P(tri, .16), [(a - x, z + h) for x, z in tri])
    g.box('wood', lin((92,62,42)), (-a - .5, a + .5), (y - .35, y + .45), (-.35, .25), skip='B', bevel=.1)
def star(P, disc, w, g, z0):
    r = w*.19; g.solid('cloth', lin(GOLD), [P([(0, z0), (r*(1 if i % 2 == 0 else .42)*math.sin(math.pi*i/4), z0 + r*(1 if i % 2 == 0 else .42)*math.cos(math.pi*i/4)), (r*(1 if i % 2 else .42)*math.sin(math.pi*(i+1)/4), z0 + r*(1 if i % 2 else .42)*math.cos(math.pi*(i+1)/4))], .27) for i in range(8)], 0)
def gate_door(g, w, h, seed, z=0):
    """дубовые створки в арке: доски, кованые петли, заклёпки и кольца"""
    RR = random.Random(seed); r = w/2; top = lambda x: h - r + math.sqrt(max(0, r*r - x*x)); n = 8
    g.solid('wood', lin((70,44,32)), [[Vector((a, .34, z + b)) for a, b in [(-r, 0)] + [(-r*math.cos(math.pi*i/24), h - r + r*math.sin(math.pi*i/24)) for i in range(25)] + [(r, 0)]]], 0)
    for i in range(n):
        x0, x1 = -r + w*i/n + .05, -r + w*(i+1)/n - .05; g.prism('wood', tint(RR, (128,80,48), (92,58,38), .7), [(x0, z), (x1, z), (x1, z + top(x1)*.995), ((x0+x1)/2, z + top((x0+x1)/2)*.995), (x0, z + top(x0)*.995)], (.2, .7), .07, low='')
    for zz in (h*.17, h*.58):
        for s in (-1, 1):
            g.box('gold', lin((78,72,72)), tuple(sorted((s*r, s*r*.18))), (.3, .92), (z + zz - .35, z + zz + .35), low=False, bevel=.06)
            for k in range(3): x = s*r*(.3 + .28*k); g.box('gold', lin((150,138,120)), (x-.16, x+.16), (.5, 1.05), (z + zz - .16, z + zz + .16), low=False, bevel=.06)
    for s in (-1, 1): g.prism('gold', lin(GOLD), [(s*r*.16 + .5*math.cos(2*math.pi*i/14), z + h*.4 + .5*math.sin(2*math.pi*i/14)) for i in range(14)], (.5, 1.05), .08, low=''); g.prism('wood', lin((60,40,32)), [(s*r*.16 + .26*math.cos(2*math.pi*i/10), z + h*.4 + .26*math.sin(2*math.pi*i/10)) for i in range(10)], (.5, 1.09), 0, low='')
def ridge_cap(name):
    """конёк длиной 32 с золотыми шишками"""
    g = Group(name)  # конёк с золотыми шишками
    for i in range(16): g.box('gold', lin((120,128,140) if i % 4 else GOLD), (-16 + 2*i + .04, -14 + 2*i - .04), (-.8, .8), (-.7, .9 if i % 4 else 1.2), low=False, bevel=.25)
    g.box('gold', None, (-16, 16), (-.8, .8), (-.7, .9), skip='LRD', hi=False)
def lucarne(name, WARM=WARM, WARM2=WARM2, PALE=PALE):
    """слуховое окно для крутого ската"""
    g = Group(name); g.prism('stone', lin(WARM), [(2.6, 0), (-2.6, 0), (-2.6, 5), (0, 8), (2.6, 5)], (-1, 0), .05, low='F'); low_only(g, lambda: g.window(0, .1, 1, 2, 4.6, 70, fw=.5, d=.35, base=PALE))  # слуховое окно
    for s in (-1, 1):
        a, b = Vector((s*3.1, .7, 4.5)), Vector((0, .7, 8.4)); q = [a, b, b - Vector((0, 8, 0)), a - Vector((0, 5, 0))]; q = q if s < 0 else q[::-1]
        if (q[1]-q[0]).cross(q[2]-q[0]).z < 0: q = q[::-1]
        g.solid('tile', lin(SLATE), [q], 0); g.quad(q)
        for k in range(4):  # гонтины крыши окна
            for j in range(3):
                c, d = a.lerp(b, k/4 + .012), a.lerp(b, (k+1)/4 - .012); lc, ld = 5+3*k/4, 5+3*(k+1)/4; q = [c - Vector((0, lc*(j+.03)/3, 0)), d - Vector((0, ld*(j+.03)/3, 0)), d - Vector((0, ld*(j+.97)/3, 0)), c - Vector((0, lc*(j+.97)/3, 0))]
                if (q[1]-q[0]).cross(q[2]-q[0]).z < 0: q = q[::-1]
                g.solid('tile', tint(R, SLATE, SLATE2, .8), [[p + Vector((0, 0, .12)) for p in q]], 0)
        g.quad([(s*2.6, 0, 0), (s*2.6, 0, 5), (s*2.6, -4.6, 5)] if s < 0 else [(2.6, 0, 5), (2.6, 0, 0), (2.6, -4.6, 5)]); g.solid('stone', lin(WARM2), [[(s*2.6, 0, 0), (s*2.6, 0, 5), (s*2.6, -4.6, 5)] if s < 0 else [(2.6, 0, 5), (2.6, 0, 0), (2.6, -4.6, 5)]], 0)
def pennant(name, col=(178,40,40)):
    g = Group(name); fl = [(0, 0), (0, 3.4), (7.5, 1.9)]  # вымпел, виден с обеих сторон
    for s in (1, -1):
        q = [Vector((x, .02*s, z)) for x, z in fl][::s]; g.quad(q); g.solid('cloth', lin(col), [[p + Vector((0, .05*s, 0)) for p in q]], 0)
        q2 = [Vector((x, .12*s, z)) for x, z in ((0, 1.2), (0, 2.2), (6.2, 1.95))][::s]; g.solid('cloth', lin(GOLD), [q2], 0)
def shield(g, z0, field, k=1.0, d=0):
    """щит со звездой: середина на высоте z0"""
    sh = [(-3, 3.4), (3, 3.4), (3, -.4), (1.9, -2.6), (0, -4), (-1.9, -2.6), (-3, -.4)]; mid = lambda q: [(x*q*k, z0 + z*q*k) for x, z in sh]
    g.prism('gold', lin(GOLD), mid(1), (-.2, d + .7), .12, low='FS'); g.prism('tile', lin(field), mid(.82), (-.2, d + .78), .05, low='')
    g.prism('gold', lin(GOLD), [(1.9*k*(1 if i % 2 == 0 else .42)*math.sin(math.pi*i/5), z0 + .4*k + 1.9*k*(1 if i % 2 == 0 else .42)*math.cos(math.pi*i/5)) for i in range(10)], (-.2, d + .86), .05, low='')
