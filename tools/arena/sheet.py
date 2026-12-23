"""Повторяющиеся листы: python sheet.py <папка> S|M|F [размер]. S подземелье, M мрамор арены, F плиты пола. Раскладка полос в trims.py.
Узор бесшовный: камни у края рисуются с обеих сторон, шум периодический. post в конце: только фактура по готовым raw_*.png. Поверх запечённого цвета и нормалей идёт мелкая фактура камня."""
from stone import *
import numpy as np
from PIL import Image
out, KIND = sys.argv[1], sys.argv[2]; tex = int(sys.argv[3]) if len(sys.argv) > 3 else 2048
L = trims.FLOOR if KIND == 'F' else trims.SIZE; trims.sheet[0] = KIND if KIND != 'F' else 'S'; ST = trims.STRIP[trims.sheet[0]]
begin('Sheet'); g = Group('sheet'); RR = random.Random({'S': 5, 'M': 6, 'F': 7}[KIND])
rad = L/(2*math.pi)
def np_(p):  # шум по цилиндру, для пола по тору: край сходится с краем
    a = p.x/rad; b = p.z/rad if KIND == 'F' else 0
    return Vector((rad*math.cos(a) + (rad*math.cos(b) if KIND == 'F' else 0), rad*math.sin(a), (rad*math.sin(b) if KIND == 'F' else p.z) + 40))
g.np = np_
def put(kind, col, x0, x1, y, z, bev):
    for d in (-L, 0, L):
        if x1 + d > -1 and x0 + d < L + 1: setkit.Group.box(g, kind, col, (x0+d, x1+d), y, z, low=False, bevel=bev)
def back(z, c): setkit.Group.box(g, 'stone', lin(c), (-2, L+2), (-1.2, -.22), z, low=False, bevel=0)
def course(z0, z1, bw, base, alt, off, bev=.14, amt=.8, gap=.05, jut=(-.06, .08), kind='stone', wild=.14):
    k = round(L/bw); w = L/k; J = [RR.uniform(-wild, wild)*w for _ in range(k)]
    for i in range(k):
        a, b = (i+off)*w + J[i], (i+1+off)*w + (J[(i+1) % k]); put(kind, tint(RR, base, alt, amt), a+gap, b-gap, (-1, RR.uniform(*jut)), (z0+gap, z1-gap), bev)
def wall(v, h, n, bw, base, alt, bands=()):
    back((v-.2, v+h+.2), SANDM); r_ = h/n
    for r in range(n):
        z0 = v + r*r_
        if r in bands:
            for q in range(3): course(z0+q*r_/3, z0+(q+1)*r_/3, 1.5, BRICK, BRICK2, (q % 2)*.5, .06, .8, .045)
        else: course(z0, z0+r_, bw, base, alt, (r % 2)*.5)
def strip(n, bw, base, alt, bev=.12, **k): v, h = ST[n]; back((v-.1, v+h+.1), SANDM); course(v-.02, v+h+.02, bw, base, alt, 0, bev, **k)
MA, MA2 = (236,222,194), (204,184,150)
if KIND == 'S':
    wall(ST['wall'][0], 21, 13, 3.1, HY, HY2, (3, 8)); strip('vous', 1.25, HYL, HY, .14, wild=.05); strip('brick', .82, BRICK, BRICK2, .07, wild=.04); strip('light', 2.7, HYL, HY); strip('dark', 2.7, HY2, (100,82,66))
    v, h = ST['wood']; setkit.Group.box(g, 'stone', lin((40,26,20)), (-2, L+2), (-1.2, -.25), (v-.1, v+h+.1), low=False, bevel=0)
    for i in range(2):
        course(v+i*1.5, v+i*1.5+1.5, 8, OAK, OAK2, i*.5, .07, .9, .04, kind='wood')
    v, h = ST['iron']; setkit.Group.box(g, 'gold', lin(IRONC), (-2, L+2), (-1, 0), (v-.02, v+h+.02), low=False, bevel=.08)
    for i in range(20): x = (i+.5)*L/20; put('gold', lin(IRONL), x-.11, x+.11, (-.2, .1), (v+h/2-.11, v+h/2+.11), .07)
elif KIND == 'M':
    wall(ST['wall'][0], 14.8, 8, 3.1, TRAV, TRAV2); strip('vous', 1.35, MA, MA2, .15, wild=.05); strip('light', 3.0, MA, MA2, amt=.6); strip('mid', 2.7, MA2, TRAV2, amt=.6); strip('dark', 2.7, TRAV2, (126,100,76)); strip('vousd', 1.2, TRAV2, (120,94,70), .13, wild=.05)
    v, h = ST['dent']; back((v-.1, v+h+.1), TRAV2); [put('stone', lin(MA), i*L/32+.22, i*L/32+.78, (-.6, .22), (v, v+h), .06) for i in range(32)]
    v, h = ST['red']; setkit.Group.box(g, 'plaster', lin(PLRED), (-2, L+2), (-1, 0), (v-.1, v+h+.1), low=False, bevel=0); [put('gold', lin(GOLD), (i+.5)*L/20-.22, (i+.5)*L/20+.22, (-.3, .12), (v+.15, v+h-.15), .05) for i in range(20)]
    v, h = ST['flute']; n = 64*8; P = lambda i, z: V3((i*L/n, -.16*(.5+.5*math.cos(2*math.pi*i/8))**1.5, z)); g.solid('stone', lin(MA), [[P(i+1, v-.1), P(i, v-.1), P(i, v+h+.1), P(i+1, v+h+.1)] for i in range(-16, n+16)], 0)
else:
    setkit.Group.box(g, 'stone', lin((104,80,56)), (-2, L+2), (-1.2, -.24), (-2, L+2), low=False, bevel=0); ny = 6
    for j in range(ny):
        n = (5, 6, 7, 5, 6, 7)[j]; w = L/n; J = [RR.uniform(-.2, .2)*w for _ in range(n)]
        for i in range(n):
            a, b = i*w + J[i] + j*1.7, (i+1)*w + J[(i+1) % n] + j*1.7; c = tint(RR, (164,142,114), (118,100,82), .9); o = [RR.uniform(.04, .17) for _ in range(4)]; y = RR.uniform(-.1, .02)
            for dx in (-L, 0, L, -2*L):
                for dz in (-L, 0, L):
                    if b+dx < -1 or a+dx > L+1 or (j+1)*L/ny + dz < -1 or j*L/ny + dz > L+1: continue
                    setkit.Group.box(g, 'stone', c, (a+dx+o[0], b+dx-o[1]), (-.8, y), (j*L/ny+dz+o[2], (j+1)*L/ny+dz-o[3]), low=False, bevel=.14)
g.quad([(L,.0,0), (0,.0,0), (0,.0,L), (L,.0,L)], [(1,0), (0,0), (0,1), (1,1)])
# ---------- запекание на один квадрат с точной развёрткой
select(g.hi, g.hi[0]); bpy.ops.object.join(); hi = bpy.context.view_layer.objects.active
me = bpy.data.meshes.new('low'); me.from_pydata([g.off.inverted() @ g.off @ p for p in g.v], [], [(0,1,2,3)]); uv = me.uv_layers.new(name='UVMap'); [setattr(uv.data[i], 'uv', c) for i, c in enumerate(g.uv[0])]; low = bpy.data.objects.new('low', me); scene.collection.objects.link(low)
m = bpy.data.materials.new('b'); m.use_nodes = True; me.materials.append(m); nt = m.node_tree; b = scene.render.bake; b.use_selected_to_active = True; b.margin = 0; b.max_ray_distance = 2; b.cage_extrusion = .6; res = {}
for kind, typ, smp in (('color', 'EMIT', 12), ('normal', 'NORMAL', 3)):
    f = os.path.join(out, f'raw_{KIND}_{kind}.png')
    if 'post' not in sys.argv: im = bpy.data.images.new(kind, tex*2, tex*2, alpha=False); im.colorspace_settings.name = 'sRGB' if kind == 'color' else 'Non-Color'; t = nt.nodes.new('ShaderNodeTexImage'); t.image = im; nt.nodes.active = t; scene.cycles.samples = smp; select([hi, low], low); bpy.ops.object.bake(type=typ); im.filepath_raw = f; im.file_format = 'PNG'; im.save()
    res[kind] = np.asarray(Image.open(f).convert('RGB').resize((tex, tex), Image.LANCZOS)).astype(np.float32)/255
# ---------- мелкая фактура: поры и зерно, те же на цвете и в нормали
r = np.random.default_rng(3); ppu = tex/L
def noise(lo, hi_, sx=1, sy=1):
    f = np.fft.fft2(r.standard_normal((tex, tex))); fx = np.fft.fftfreq(tex)*tex/L*sx; fy = np.fft.fftfreq(tex)*tex/L*sy; k = np.hypot(*np.meshgrid(fx, fy)); w = np.exp(-(k/hi_)**2) - np.exp(-(k/lo)**2); n = np.fft.ifft2(f*w).real; return n/n.std()
C, N = res['color'], res['normal']; zz = (tex - .5 - np.arange(tex))/ppu; stone_ = np.ones(tex, bool)
for n_ in ('wood', 'iron', 'red'):
    if KIND != 'F' and n_ in ST: v, h = ST[n_]; stone_ &= ~((zz > v-.1) & (zz < v+h+.1))
S_ = stone_[:, None].astype(np.float32)
grain, mid = noise(6, 16), noise(1.5, 5); pits = np.clip(noise(1.2, 5, 3, 1) - 1.75, 0, 1.2)*np.clip(noise(.2, .8) + .5, 0, 1.4); chip = np.clip(np.abs(noise(.8, 3)) , 0, 3)
crack = np.clip(1 - np.abs(noise(.25, 1.1))/.05, 0, 1)*np.clip(noise(.12, .4) - 1.25, 0, 1)*1.6
height = S_*(.0005*grain + .0017*mid - .005*pits - .010*crack)  # круче нельзя: при боковом свете камень арок рябит чёрным
if KIND == 'S': v, h = ST['vous']; height = height*np.where((zz > v) & (zz < v+h), .25, 1)[:, None]  # подпружные арки: факел светит вдоль камня снизу, видна каждая крупинка
if KIND == 'S': wd = noise(1.5, 8, 14, 1); v, h = ST['wood']; W_ = ((zz > v) & (zz < v+h))[:, None].astype(np.float32); height = height + W_*.012*wd
mul = 1 + S_*(.022*grain + .045*mid - .30*np.clip(pits, 0, 1) - .45*np.clip(crack, 0, 1))
if KIND == 'S': mul = mul*(1 + W_*.13*wd)
C = np.clip(C*mul[..., None], 0, 1); C = np.clip(C + .45*(C - np.stack([np.asarray(Image.fromarray((C[..., i]*255).astype(np.uint8)).resize((tex//4, tex//4), Image.BOX).resize((tex, tex), Image.BICUBIC)).astype(np.float32)/255 for i in range(3)], -1)), 0, 1)
gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1))*ppu/2; gy = (np.roll(height, 1, 0) - np.roll(height, -1, 0))*ppu/2
V = N*2 - 1; V[..., 0] -= gx*V[..., 2]; V[..., 1] -= gy*V[..., 2]; V /= np.linalg.norm(V, axis=-1, keepdims=True)
nm = {'S': 'Stone', 'M': 'Marble', 'F': 'Flags'}[KIND]; Image.fromarray((C*255).round().astype(np.uint8)).save(f'{out}/{nm}_color.png'); Image.fromarray(((V*.5+.5)*255).round().astype(np.uint8)).save(f'{out}/{nm}_normal.png'); print('DONE', nm)
