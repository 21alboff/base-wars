# вставляется в scene_arena.py: город вокруг арены из готовых моделей лобби
B = '/mnt/project-files/blender-proba/'
def dress(path, tex=None):
    """модель лобби; tex: картинки, если они лежат отдельно от .glb"""
    for o in load(B + path):
        if o.type != 'MESH': continue
        n = o.name.split('.')[0] if not path.endswith('WallTower.glb') else 'Lobby_WallTower'; LIB[n] = o; o.hide_render = o.hide_viewport = True
        if tex:
            nt = o.data.materials[0].node_tree; b = nt.nodes['Principled BSDF']
            for f, cs in ((tex + '_color.png', 'sRGB'), (tex + '_normal.png', 'Non-Color')):
                t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(B + f, check_existing=True); t.image.colorspace_settings.name = cs
                if cs == 'sRGB': nt.links.new(t.outputs[0], b.inputs['Base Color'])
                else: nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(t.outputs[0], nm.inputs[1]); nt.links.new(nm.outputs[0], b.inputs['Normal'])
for p in ('zamok/Lobby_CastleWall.glb', 'zamok/Lobby_Keep.glb'): dress(p, 'zamok/Castle')
for p in ('Lobby_House', 'Lobby_House_2', 'Lobby_House_3', 'Lobby_House_4', 'Lobby_HouseBig', 'Lobby_HouseBig_2', 'Lobby_HouseBig_3'): dress('doma/' + p + '.glb', 'doma/Houses')
dress('gorod/Lobby_Cathedral.glb', 'gorod/Temple'); dress('Lobby_WallTower.glb'); dress('zamok/Lobby_BellTower.glb')
def far(name, a, r, z, s, turn=0):
    """a: угол от ворот; дальний план не отбрасывает тень на песок"""
    o = put(name, RZ(a) @ T(0, r, z) @ RZ(180 + turn) @ SC(s)); o.visible_shadow = False; return o
RW, NW = 122, 12; WS = 2*RW*math.tan(math.pi/NW)/58  # стена города, 12 прясел, в стыках башни
for i in range(NW):
    far('Lobby_CastleWall', 30*i + 15, RW, 0, WS)
    if i: far('Lobby_WallTower', 30*i, RW/math.cos(math.pi/NW), 0, 1.45)  # за самими воротами башни нет: её закрыл бы фронтон
cr = random.Random(21); HS = ['Lobby_House', 'Lobby_House_2', 'Lobby_House_3', 'Lobby_House_4']; HB = ['Lobby_HouseBig', 'Lobby_HouseBig_2', 'Lobby_HouseBig_3']
KEEP, DOME = 15.5, -12.2  # углы замка и собора: перед ними дальний ряд домов прерван
for ring_, (r, z, n) in enumerate(((165, 49, 24), (215, 64, 28))):
    for i in range(n):
        a = (360*(i + .5*ring_)/n + cr.uniform(-2.5, 2.5) + 180) % 360 - 180; big = cr.random() < .45; zz = z + cr.uniform(-9, 6)
        if ring_ and (abs(a - KEEP) < 11 or abs(a - DOME) < 13): continue
        if not ring_ and min(abs(a - KEEP), abs(a - DOME)) < 9: zz -= 12
        far(cr.choice(HB if big else HS), a, r + cr.uniform(-8, 8), zz, cr.uniform(.95, 1.12)*(1 if big else 1.2), cr.uniform(-24, 24))
far('Lobby_Keep', KEEP, 380, 62, .95); far('Lobby_Cathedral', DOME, 280, 86, .95); far('Lobby_BellTower', 150, 235, 40, 1.0)
