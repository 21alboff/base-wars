"""Тело для статуи гладиатора: основа MakeHuman (аддон MPFB) в позе, с усиленной мускулатурой.
python statue_body.py <куда.npz> [dummy]. Нужен аддон MPFB в папке расширений Blender (см. README)."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mh_pose import *
from scipy import sparse
OUT = sys.argv[1]; K = 8/1.87  # рост 8 стадов
# человек смотрит в -y, правая рука в -x
D = dict(Spine=V3(.03, 0, 1), Spine1=V3(.04, .0, 1), Spine2=V3(-.02, .16, 1), Neck=V3(0, -.12, 1), Head=V3(-.02, -.02, 1),
 RightShoulder=V3(-.97, .02, .24), RightArm=V3(-.86, -.10, -.50), RightForeArm=V3(-.22, -.62, .78), RightHand=(V3(-.02, -1, .38), V3(-.10, .30, 1)),
 LeftArm=V3(.62, .02, -1), LeftForeArm=V3(.34, -.86, -.22), LeftHand=(V3(.05, -1, -.12), V3(.1, -.1, 1)),
 RightUpLeg=V3(-.17, .03, -1), RightLeg=V3(-.05, .07, -1), RightFoot=V3(-.34, -1, -.42), LeftUpLeg=V3(.28, -.34, -1), LeftLeg=V3(.10, .16, -1), LeftFoot=V3(.42, -1, -.40))
if 'dummy' in sys.argv:  # манекен: ровная стойка, меч перед собой, щит сбоку
    D.update(Spine=V3(0, 0, 1), Spine1=V3(0, 0, 1), Spine2=V3(0, .10, 1), Head=V3(0, 0, 1), RightShoulder=V3(-1, 0, .10), RightArm=V3(-.42, -.16, -1), RightForeArm=V3(-.10, -1, .06), RightHand=(V3(.06, -1, .12), V3(.05, .28, 1)), LeftArm=V3(.46, -.10, -1), LeftForeArm=V3(.20, -1, -.02), LeftHand=(V3(.1, -1, 0), V3(.1, 0, 1)))
TG = {'torso-muscle-pectoral-incr': .45, 'torso-muscle-dorsi-incr': .7, 'torso-vshape-incr': .5, 'stomach-tone-incr': 1.0, 'chin-width-incr': .5, 'neck-scale-horiz-incr': .5, 'neck-scale-depth-incr': .4}
for s_ in 'lr': TG.update({s_ + k: v for k, v in {'-upperarm-muscle-incr': .8, '-upperarm-shoulder-muscle-incr': 1.0, '-lowerarm-muscle-incr': .9, '-upperleg-muscle-incr': .8, '-lowerleg-muscle-incr': .8, '-hand-scale-incr': .5, '-hand-fingers-diameter-incr': .8}.items()})
b = make(dict(gender=1.0, age=.55, muscle=1.0, weight=.55, height=.6, proportions=1.0, african=0, asian=0, caucasian=1), TG, {}, D, curl=1.25, thumb_curl=.6)
V, F, ids = sub(b, b.grp['body'])
def lap(V, F, n):
    e = np.array([(q[i], q[(i+1) % len(q)]) for q in F for i in range(len(q))]); N = len(V); A = sparse.coo_matrix((np.ones(len(e)*2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (N, N)).tocsr(); A = sparse.diags(1/np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
    for _ in range(n): V = V*.4 + (A @ V)*.6
    return V
# рельеф мышц: добавляем то, чем тело отличается от сглаженного; лицо, кисти и стопы трогаем слабее
w = np.zeros(len(b.co)); bi = {n: i for i, n in enumerate(b.bones)}
fine = b.W[:, [bi[n] for n in bi if 'Hand' in n or 'Foot' in n or 'Toe' in n or n in ('Head', 'neck')]].sum(1)[ids]
V = V + (V - lap(V, F, 14))*(float(os.environ.get('SH', '.3'))*(1 - fine) + .12*fine)[:, None]
o = mesh('b', V, F); m = o.modifiers.new('s', 'SUBSURF'); m.levels = 2; me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
P = np.array([v.co for v in me.vertices]); N = np.array([v.normal for v in me.vertices]); T = np.array([p.vertices for p in me.polygons]); me.calc_loop_triangles(); T = np.array([t.vertices for t in me.loop_triangles])
R = np.array([-1, -1, 1]); z0 = P[:, 2].min(); P[:, 2] -= z0; f = lambda q: q*R*K
np.savez_compressed(OUT, P=f(P), N=N*R, T=T, **{'J_' + k: f(v - [0, 0, z0]) for k, v in b.J.items()}, **{'G_' + s: f(v - [0, 0, z0]) for s, v in b.grip.items()}, **{'A_' + s: v*R for s, v in b.across.items()})
print(P.min(0)*K, P.max(0)*K, len(P), {k: f(v).round(2).tolist() for k, v in b.J.items()}, {k: f(v).round(2).tolist() for k, v in b.grip.items()})
