"""Доспех по поверхности тела: общее для статуи и манекена. Перед импортом sys.argv[1] это папка, BODY это имя .npz из statue_body.py"""
from sculpt import *
from scipy.spatial import cKDTree
BODY = os.path.basename(sys.argv[0])[:-3] + '_body.npz'; Z = np.load(os.path.join(out, BODY)); J = {k[2:]: Z[k] for k in Z.files if k[:2] == 'J_'}; Tr = cKDTree(Z['P']); BP, BN = Z['P'], Z['N']; _c = {}
def B(p):
    """расстояние до тела; одна и та же решётка считается один раз"""
    if _c.get('p') is not p: d, i = Tr.query(p, workers=-1); s = ((p - BP[i])*BN[i]).sum(-1); _c.update(p=p, d=np.where(d < .07, s, np.sign(s)*d))
    return _c['d']
def front(x, z, r=.12): q = (np.abs(BP[:, 0] - x) < r) & (np.abs(BP[:, 2] - z) < r) & (BP[:, 1] < 1.1); return BP[q, 1].max()
def seg(p, a, b): d = b - a; t = ((p - a) @ d)/(d @ d); return t, np.linalg.norm(p - a - np.clip(t, 0, 1)[..., None]*d, axis=-1)
mx = lambda *a: np.maximum.reduce(np.broadcast_arrays(*a)); mn = lambda *a: np.minimum.reduce(np.broadcast_arrays(*a))
HC = A3(-.09, .13, 0)
def kilt(p, add=0, f=.06):
    q = p - HC; h = np.clip((4.72 - p[..., 2])/1.5, 0, 1.1); a = np.arctan2(q[..., 0], q[..., 1]); ax, ay = .80 + .50*h, .62 + .42*h; r = np.hypot(q[..., 0]/ax, q[..., 1]/ay)
    return (r - 1)*np.minimum(ax, ay)*.9 - add - f*(.25 + h)*(np.sin(a*15 + 1.2*np.sin(a*3)) + .4*np.sin(a*31 + 2)), a, h
def skirt(p): d, a, h = kilt(p); return mx(np.abs(d) - .045, p[..., 2] - 4.75, 3.32 + .09*np.sin(a*5 + 1) - p[..., 2])
def strips(p):
    d, a, h = kilt(p, .1, .015); n = 18; u = (a*n/(2*math.pi) + .5) % 1 - .5; w = np.abs(u)*(.80 + .5*h)*2*math.pi/n - .115; e = 3.80 - p[..., 2]
    return mx(np.abs(d) - .04, w, p[..., 2] - 4.72, e + np.maximum(np.abs(u) - .15, 0)*.5)
def studs(p): d, a, h = kilt(p, .1, .015); n = 18; u = ((a*n/(2*math.pi) + .5) % 1 - .5)*(.80 + .5*h)*2*math.pi/n; z = (p[..., 2] - 3.96 + .11) % .22 - .11; return mx(np.sqrt(u*u + z*z + (d - .03)**2) - .055, p[..., 2] - 4.52, 3.88 - p[..., 2])
hx, hy = -.02, .13; HZ = 7.72
dome = lambda e: ell((hx, hy, HZ), (.47 + e, .57 + e, .53 + e))
def brim(p):
    x, y = p[..., 0] - hx, p[..., 1] - hy; r = np.hypot(x/.86, y); zc = HZ - .02 - .16*np.clip((r - .5)/.4, 0, 1)**1.3 - .10*np.clip(-y, 0, 1) + .06*np.clip(y, 0, 1); return mx(np.abs(p[..., 2] - zc) - .035, r - .92, .42 - r)
def crest(p, r0=.0, r1=.46, w=.10, hair=1):
    y, z = p[..., 1] - hy, p[..., 2] - HZ; r = np.hypot(y/1.07, z); a = np.arctan2(y, z); top = .50 + r1*np.cos(np.clip(a + .25, -1.9, 1.5)*.72)**.5; return mx(np.abs(p[..., 0] - hx) - w*(1 + .12*hair*np.sin(a*42)) , r - top - .02*hair*np.sin(a*42), .44 + r0 - r, a - 1.02, -2.0 - a, -.42 - z)
def shade(field, V):
    """затенение в щелях по самой форме; возвращает ещё и нормали"""
    e = 1e-3; N = np.stack([field(V + d)[0] - field(V - d)[0] for d in np.eye(3)*e], -1); N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    ao = np.clip(np.mean([field(V + N*h)[0]/h for h in (.05, .12, .28)], 0), 0, 1); return ao, N
def dump(gs):
    """DUMP=файл.npz: высокая модель для просмотра без запекания"""
    if not os.environ.get('DUMP'): return
    P_, T_, C_, n = [], [], [], 0
    for g in gs:
        for o in g.hi: me = o.data; me.calc_loop_triangles(); P_.append(np.array([v.co for v in me.vertices]) - np.array(g.off.translation)); T_.append(np.array([t.vertices for t in me.loop_triangles]) + n); q = np.empty(len(me.vertices)*4, np.float32); me.color_attributes['Col'].data.foreach_get('color', q); C_.append(q.reshape(-1, 4)); n += len(me.vertices)
    np.savez(os.environ['DUMP'], P=np.vstack(P_), T=np.vstack(T_), C=np.vstack(C_)); os._exit(0)
