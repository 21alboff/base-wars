# вставляется в scene_hypo.py: манекены, стойки, лавка огра, статуя, факелы
lib(D + '/pr/_props.glb'); lib(D + '/st/_statue.glb'); lib(D + '/st/_dummy.glb'); bronze('Statue'); rr = random.Random(11)
fm = flame(); LIB['Flame'].data.materials.clear(); LIB['Flame'].data.materials.append(fm)
def rack(m, level):
    """level: сколько видов оружия открыто; остальное висит тёмным"""
    put('Rack', m)
    for i in range(1, 11):
        c, r = (i-1) % 5, 0 if i > 5 else 1
        put(f'Weapon_{i}', m @ T(3.12 - 1.56*c, 1.0, (.75, 4.45)[r]) @ RX(4) @ SC(.72), None if i <= level else (74, 66, 66))
NAMES = dict(enumerate(('', 'Дубовая палка', 'Окованная дубина', 'Железный тесак', 'Волчий клинок', 'Каменный молот', 'Гроза троллей', 'Кабаний клык', 'Коготь вожака', 'Сердце голема', 'Корона гор')))
GT = emis('word', (1, .66, .26), .9)
def word(s, m, size=.95):
    c = bpy.data.curves.new('t', 'FONT'); c.body = s; c.align_x = 'CENTER'; c.size = size; o = bpy.data.objects.new('t', c); sc.collection.objects.link(o); o.matrix_world = m @ RZ(180) @ RX(90); c.materials.append(GT)
def spot(m, col, level):
    """m стоит у стены, +y в комнату"""
    rack(m @ T(0, -1.6), level); light('POINT', m @ Vector((0, 1.6, 9.6)), 420, (1, .8, .56), .5); q = m @ T(0, 3.6, 12.9) @ SC(.80); put('Plaque', q); word(NAMES[level] if level else '', q @ T(0, .38, -.33))  # вывеска висит на цепях перед столбами
    for s in (-1, 1): put('Chain', m @ T(s*2.9, 3.4, 17.35) @ SC(1, 1, .95))
    if level: d = m @ T(0, 8) @ RZ(40 + rr.uniform(-6, 6)); put('Hypo_Sand', m @ T(0, 9.0) @ RZ(rr.choice((0, 180)))); [put('Straw', m @ T(rr.uniform(-2.6, 2.6), 9 + rr.uniform(-3, 3), .16) @ RZ(rr.uniform(0, 360)) @ SC(rr.uniform(.8, 1.15))) for _ in range(4)];  put('Dummy', d); put('DummyTint', d, col); put('DummyBoss', d)
RACE = {'k': (46, 92, 190), 'p': (190, 44, 38), 't': (40, 142, 104), 'm': (122, 66, 170), 'f': (176, 132, 84)}
S_ = [('p', 7), ('t', 4), ('k', 9), ('m', 5), ('t', 10), ('k', 3), ('p', 6), ('m', 2)]; n = 0
for x in XS:
    if x == 0: continue
    for s in (-1, 1): spot(T(x + s*5.7, 122) @ RZ(180), RACE[S_[n][0]], S_[n][1]); n += 1
def torch(m, e=1500): put('Torch', m); put('Flame', m @ T(0, 1.3, .95) @ RZ(rr.uniform(0, 360)) @ SC(1.05, 1.05, 1.1)); p = m @ Vector((0, 1.7, 2.6)); light('POINT', p, e, FIRE, .45)
for x in (-34.8, -11.6, 11.6, 34.8):
    for y, a in ((93.0, 0), (89.0, 180)):
        if (x, y) != (-11.6, 93.0): torch(T(x, y, 6.2) @ RZ(a))
for x in (-34.8, -11.6, 11.6, 34.8): torch(T(x, 120, 6.2) @ RZ(180), 1100)
put('Hypo_Pedestal', T(0, 122.4, 1.6) @ RZ(180)); put('Statue', T(0, 122.2, 4.65) @ RZ(203) @ SC(.98))
for s in (-1, 1):
    put('Brazier', T(s*9.0, 116.5)); put('Flame', T(s*9.0, 116.5, 5.0) @ SC(2.7, 2.7, 1.8)); light('POINT', (s*9.0, 116, 8), 2600, FIRE, .8)
# лавка огра у левой стены
Q = T(-50.5, 101) @ RZ(-84); put('Stall', Q)
figure(D + '/og/_Ogre_Smith_full.glb', Q @ T(0, .2), {'RightArm': (48, 0, 0), 'RightForeArm': (34, 0, 24), 'LeftArm': (22, 0, 0), 'LeftForeArm': (62, 0, -22), 'Head': (-4, 0, -14), 'Jaw': (-4, 0, 0)}, 1.12)
put('Weapon_6', Q @ T(1.6, 4.4, 4.05) @ RZ(18) @ RY(90) @ SC(.85)); put('Weapon_4', Q @ T(-6.0, 3.6, 4.05) @ RZ(6) @ RY(90) @ SC(.85)); put('Weapon_10', Q @ T(-3.6, 4.7, 4.05) @ RZ(-10) @ RY(90) @ SC(.8))
for k in (-5.7, 5.7): rack(T(-58, 106.5 + k) @ RZ(-90) @ T(0, .1), 10)
B0 = Q @ T(9.6, 5.5); put('Barrel', B0)
for i, (w, a, b) in enumerate(((3, 12, 0), (7, -10, 60), (2, 9, 140), (5, -7, 200), (4, 13, 290))): put(f'Weapon_{w}', B0 @ RZ(b) @ T(.5, 0, 5.0) @ RY(a) @ RX(180) @ T(0, 0, -.2) @ SC(.85))
put('Grindstone', Q @ T(-11.2, .5) @ RZ(70)); put('Anvil', Q @ T(-10.8, 9.0) @ RZ(200))
for i, (x, y, s) in enumerate(((-55.5, 85.5, 1.15), (-53.4, 84.6, .95), (-55.0, 82.6, 1.05), (-7.9, 119.2, 1.0), (-14.9, 118.4, 1.2), (31, 119, 1.1), (38.2, 118.6, 1.0), (-9.3, 88.4, 1.0), (-14.2, 88.0, 1.15))): put('Amphora', T(x, y) @ RZ(i*50) @ SC(s))
put('Bench', T(-23.2, 118.2) @ RZ(0)); put('Barrel', T(-34.4, 117.6))
DAY, BAR = emis('day', (1, .84, .58), 4), emis('bar', (.03, .02, .02), 1)
def pane(m):
    """окно под сводом: дневной свет за решёткой; в игре это неоновая вставка"""
    P = [(-2.55, 0, 14.25)] + [(-2.55*math.cos(math.pi*i/10), 0, 16.2 + 2.05*math.sin(math.pi*i/10)) for i in range(11)] + [(2.55, 0, 14.25)]; me = bpy.data.meshes.new('pane'); me.from_pydata(P, [], [tuple(range(len(P)))]); me.materials.append(DAY); o = bpy.data.objects.new('pane', me); sc.collection.objects.link(o); o.matrix_world = m @ T(0, .04)
    for x in (-1.7, -.85, 0, .85, 1.7): bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.matrix_world = m @ T(x, .1, 16.2) @ SC(.2, .06, 3.9 - abs(x)*.55); o.data.materials.append(BAR)
    for z in (15.4, 16.7): bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.matrix_world = m @ T(0, .1, z) @ SC(5.0, .06, .2); o.data.materials.append(BAR)
for x in XS:
    if x: pane(T(x, 122) @ RZ(180))
for y in (75.5, 106.5): pane(T(-58, y) @ RZ(-90))
light('POINT', Q @ Vector((-2, 6.5, 10)), 2600, (1, .74, .46), .8); light('POINT', Q @ Vector((3, -1, 9.2)), 500, (1, .7, .4), .5)
