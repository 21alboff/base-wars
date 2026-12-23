"""Ищет рябь: видимые грани, которые лежат друг на друге ближе GAP и смотрят в одну сторону. Видеокарта вдали не
различает, какая из них ближе, и картинка мерцает при ходьбе.
  python3 flicker.py детали.txt <папка для загрузки> hall|arena [порог 0.12]
Печатает пары деталей, площадь наложения в квадратных стадах и место в осях Roblox от середины."""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__)); TXT, UP, TAG = sys.argv[1:4]; GAP = float(sys.argv[4]) if len(sys.argv) > 4 else .12
sys.argv = ['scene_game.py', TXT, UP, UP, 'none.jpg', TAG + '@0,7,0:1,7,0:70']; sys.path.insert(0, HERE)
src = open(os.path.join(HERE, 'scene_game.py')).read(); src = src[:src.index("print('деталей', n)")].replace("o = bpy.data.objects.new('p', seen[key])", "o = bpy.data.objects.new('p', seen[key]); LIST.append((name if name == kind or 'PartType' in kind else kind, seen[key], C @ M))")
src = src.replace("os.path.dirname(os.path.abspath(__file__))", repr(HERE)); LIST = []; src = src.replace("def mesh(name):", "def material(*a): return None\ndef mesh(name):"); exec(src)
import numpy as np, collections
from mathutils.bvhtree import BVHTree
V, F, own = [], [], []; cache = {}
for i, (n_, me, M) in enumerate(LIST):
    if id(me) not in cache:
        me.calc_loop_triangles(); cache[id(me)] = ([v.co.copy() for v in me.vertices], [tuple(t.vertices) for t in me.loop_triangles])
    vs, ts = cache[id(me)]; b = len(V); V += [M @ v for v in vs]; flip = M.determinant() < 0
    F += [tuple(b + k for k in (t[::-1] if flip else t)) for t in ts]; own += [i]*len(ts)
tree = BVHTree.FromPolygons(V, F); rnd = np.random.default_rng(1); area = collections.Counter(); where = {}; STEP = .5
for k, t in enumerate(F):
    a, b, c = (V[j] for j in t); x = (b-a).cross(c-a); s = x.length/2
    if s < .02: continue
    n_ = x.normalized(); m = max(1, int(s/STEP)); m = min(m, 400)
    for u, w in rnd.random((m, 2)):
        if u + w > 1: u, w = 1-u, 1-w
        p = a + (b-a)*u + (c-a)*w
        hit = tree.ray_cast(p + n_*(GAP + .01), n_, 1.2)  # закрыта другой деталью: не видна
        if hit[0]: continue
        o = p + n_*(GAP); left = GAP*2
        while left > 0:
            h, hn, idx, d = tree.ray_cast(o, -n_, left)
            if h is None: break
            if idx != k and abs((h-p).dot(n_)) < GAP:
                q = V[F[idx][1]] - V[F[idx][0]]; q = q.cross(V[F[idx][2]] - V[F[idx][0]]).normalized(); inner = min((h - V[F[idx][j]]).length for j in range(3))
                if q.dot(n_) > .9 and own[idx] != own[k] or (q.dot(n_) > .9 and own[idx] == own[k] and abs((h-p).dot(n_)) > 1e-4):
                    key = tuple(sorted((LIST[own[k]][0], LIST[own[idx]][0]))) + (round(abs((h-p).dot(n_)), 2),); area[key] += s/m/2; where[key] = tuple(round(v, 1) for v in (C.inverted() @ p)); break
            step = d + 1e-3; o = o - n_*step; left -= step
for key, s in area.most_common(60): print(f'{s:8.1f}  {key[0]} / {key[1]}  зазор {key[2]}  например {where[key]}')
print("всего", round(sum(area.values())))
