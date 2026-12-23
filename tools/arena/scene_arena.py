"""Кадр арены с песка на ворота: python scene_arena.py <папка моделей> <картинка> [ширина] [проб]"""
from scenekit import *
D, OUT = sys.argv[1], sys.argv[2]; WI = int(sys.argv[3]) if len(sys.argv) > 3 else 960; N = int(sys.argv[4]) if len(sys.argv) > 4 else 32
lib(D + '/co/_arena.glb'); lib(D + '/pr/_props.glb'); lib(D + '/st/_statue.glb'); bronze('Statue', .3, .45); rr = random.Random(5)
# как в игре: ворота на +y (в Roblox это +Z после поворота), центр песка в нуле
G = RZ(180); SIDES, R_ = 24, 48; TAN = math.tan(math.pi/SIDES)
def side(a, r): return RZ(a) @ T(0, r) @ RZ(180)   # a=0 у ворот; деталь стоит на радиусе r лицом к середине
CH = {}
for i in range(1, 9):
    f = D + f'/pe/_Crowd_{i}_full.glb'
    frozen(f'C{i}a', f, {'RightArm': (165, 0, -14), 'LeftArm': (168, 0, 12), 'RightForeArm': (8, 0, 0), 'Head': (6, 0, 0)}); frozen(f'C{i}b', f, {'RightArm': (150, 0, -8), 'RightForeArm': (30, 0, 0), 'LeftArm': (30, 0, 6), 'LeftForeArm': (70, 0, -20)}); frozen(f'C{i}c', f, {'RightArm': (52, 0, 6), 'RightForeArm': (62, 0, 34), 'LeftArm': (52, 0, -6), 'LeftForeArm': (62, 0, -34)})
crowd = 0
for s in range(-11, 13):
    a = 15.0*s
    if abs(s) <= 1: continue
    put('Arena_WallGrate' if s % 4 == 2 else 'Arena_Wall', side(a, R_)); 
    if s % 4 != 2: put('Trophy', side(a, R_) @ T(0, .1, 5.0) @ SC(.92))
    put('Arena_Pilaster', side(a + 7.5, 48.55)); put('Arena_Rail', side(a, 49.0) @ T(0, 0, 10.9))
    for k in range(6):
        r, z = 50 + 5*k, 10.5 + 3*k; w = 2*(r + .4)*TAN; put('Arena_Tier', side(a, r) @ T(0, 0, z - 3) @ SC(w/20 + .002, 1, 1)); put('Arena_Stair', RZ(a + 7.5) @ T(0, r/math.cos(math.pi/SIDES) + 4.4) @ RZ(180) @ T(0, 4.4, z)) if k < 5 else None
        rs = r + 2.6; half = rs*TAN - 1.7; n = int(half*2/1.9)
        for i in range(n):
            if rr.random() < .1: continue
            x = -half + (i + .5)*2*half/n + rr.uniform(-.2, .2); v = rr.random(); put(f"C{rr.randint(1, 8)}{'a' if v < .38 else 'b' if v < .7 else 'c'}", side(a, rs) @ T(x, rr.uniform(-.3, .3), z) @ RZ(rr.uniform(-22, 22)) @ SC(rr.uniform(.84, .98))); crowd += 1
    A = side(a, 80); put('Arena_Arcade', A @ T(0, 0, 25.5) @ SC(1.02, 1, 1))
    for x in (0, 10.55): put('Arena_ColumnS', A @ T(x, 1.0, 25.5))
    if s % 2 == 0: put('Statue', A @ T(5.3, -1.0, 26) @ SC(.9)); put('Statue', A @ T(-5.3, -1.0, 26) @ SC(.9))
    else: [put('Banner', A @ T(x, 1.1, 37.5) @ SC(.85, 1, .8)) for x in (5.3, -5.3)]
    for x in (-9.2, 9.2): put('Arena_Mast', A @ T(x, -.9, 45.5))
    if abs(s) > 2: put('Arena_Awning', A @ T(0, -.5, 50.5) @ SC(1.02, 1.25, 1.1))
print('зрителей', crowd)
g = side(0, 47); put('Arena_Gate', g)
for s in (-1, 1):
    put('Arena_Leaf', g @ T(-8.4, -1.2) @ RZ(-48)) if s < 0 else put('Arena_Leaf', g @ T(8.4, -1.2) @ RZ(180 + 48))
    put('Statue', g @ T(s*14.6, -1.6, 40) @ (SC(1.15) if s > 0 else SC(1.15))); put('Banner', g @ T(s*14.6, 1.75, 22.6) @ SC(1.25, 1, 1.35))
    put('Brazier', g @ T(s*10.6, 7.2) @ SC(1.25)); fl = put('Flame', g @ T(s*10.6, 7.2, 6.3) @ SC(3.0, 3.0, 2.3)); light('POINT', (g @ Vector((s*10.6, 8, 9.5))), 9000, (1, .5, .2), 1)
fm = flame(); LIB['Flame'].data.materials.clear(); LIB['Flame'].data.materials.append(fm)
put('Arena_Drape', g @ T(0, -5.0, 25.5) @ SC(1.06, 1, .98))
H0 = g @ T(0, 1.6, 25.5); bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.matrix_world = H0 @ T(0, 0, .8) @ SC(3.6, 2.6, 1.6); m = bpy.data.materials.new('step'); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (.62, .5, .36, 1); o.data.materials.append(m)
figure(D + '/pe/_Herald_full.glb', H0 @ T(0, .2, 1.6), {'RightArm': (158, 0, -26), 'RightForeArm': (12, 0, 0), 'LeftArm': (40, 0, 6), 'LeftForeArm': (66, 0, -24), 'Head': (6, 0, 0)}, 1.12)
for s in (-1, 1): figure(D + '/pe/_Trumpeter_full.glb', H0 @ T(s*5.6, .4, .1) @ RZ(-s*14), {'RightArm': (112, 0, 16), 'RightForeArm': (34, 0, 22), 'LeftArm': (28, 0, 4), 'LeftForeArm': (74, 0, -46)}, 1.08)
# тёмный ход за воротами, песок
def flatmat(n, c): m = bpy.data.materials.new(n); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; b.inputs[0].default_value = tuple(c) + (1,); b.inputs['Roughness'].default_value = 1; return m
dk = flatmat('dark', (.035, .028, .025))
for x, y, z, sx, sy, sz in ((-9, 66, 10, 1, 28, 20), (9, 66, 10, 1, 28, 20), (0, 66, 20, 20, 28, 1), (0, 80, 10, 20, 1, 20)): bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z)); o = bpy.context.object; o.scale = (sx, sy, sz); o.data.materials.append(dk)
bpy.ops.mesh.primitive_plane_add(size=180); o = bpy.context.object; m = bpy.data.materials.new('sand'); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = .95; o.data.materials.append(m)
tc = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); nt.links.new(tc.outputs['Object'], mp.inputs[0]); mp.inputs['Scale'].default_value = (1/32,)*3
for f, cs, tgt in (('Sand_color', 'sRGB', 0), ('Sand_normal', 'Non-Color', 1)):
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(f'{D}/co/{f}.png'); t.image.colorspace_settings.name = cs; nt.links.new(mp.outputs[0], t.inputs[0])
    if tgt: nm = nt.nodes.new('ShaderNodeNormalMap'); nm.inputs[0].default_value = 1.3; nt.links.new(t.outputs[0], nm.inputs[1]); nt.links.new(nm.outputs[0], b.inputs['Normal'])
    else: nt.links.new(t.outputs[0], b.inputs['Base Color'])
# на песке: брошенное оружие, щит, амфоры
put('Weapon_4', T(13, 8, .05) @ RZ(40) @ RX(84)); put('Weapon_2', T(-22, 24, .3) @ RZ(-70) @ RX(88)); put('Trophy', T(-17, 6, .1) @ RZ(30) @ RX(90) @ SC(.9)); put('Weapon_5', T(23, 21, .4) @ RZ(120) @ RX(86))
gol = '/mnt/project-files/hdcloud/creeps-v2/Creep_Golem/model.glb'  # голем уже в игре, файл лежит в файлах проекта
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'golem.py')).read())
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'city.py')).read())
w = world((.30, .52, .95), .85); nt = w.node_tree; bg = nt.nodes['Background']; tx = nt.nodes.new('ShaderNodeTexCoord'); sp = nt.nodes.new('ShaderNodeSeparateXYZ'); rp = nt.nodes.new('ShaderNodeValToRGB'); nt.links.new(tx.outputs['Generated'], sp.inputs[0]); nt.links.new(sp.outputs[2], rp.inputs[0]); nt.links.new(rp.outputs[0], bg.inputs[0])
rp.color_ramp.elements[0].position = 0; rp.color_ramp.elements[0].color = (.95, .80, .58, 1); rp.color_ramp.elements[1].position = .42; rp.color_ramp.elements[1].color = (.10, .32, .85, 1)
su = light('SUN', (0, 0, 0), 5.2, (1, .84, .60)); su.data.angle = .012; su.rotation_euler = Vector((.62, .55, -.62)).to_track_quat('-Z', 'Y').to_euler()
fog((-95, -95, -1), (95, 95, 30), 0.0005, .6, (1, .88, .68))
shot(OUT, (-9, -36, 7.2), (1.6, 47, 20.5), 70, WI, WI*9//16, N)
