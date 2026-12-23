"""Кадр главной комнаты подземелья: python scene_hypo.py <папка моделей> <картинка> [ширина] [проб]"""
from scenekit import *
D, OUT = sys.argv[1], sys.argv[2]; W = int(sys.argv[3]) if len(sys.argv) > 3 else 960; N = int(sys.argv[4]) if len(sys.argv) > 4 else 32
lib(D + '/hy/_hypo.glb')
XS = [-46.4, -23.2, 0, 23.2, 46.4]
for i, x in enumerate(XS):
    for j, y in enumerate((75.5, 106.5)):
        put('Hypo_Vault', T(x, y)); put('Hypo_Floor', T(x, y) @ RZ(180 * ((i + j) % 2)))
    put('Hypo_WallShrine' if i == 2 else 'Hypo_WallTwin', T(x, 122) @ RZ(180)); put('Hypo_WallTwin', T(x, 60))
    if i != 2: put('Hypo_Plinth', T(x, 122) @ RZ(180))
    for y in (60, 91, 122): put('Hypo_RibX', T(x, y))
put('Hypo_Step', T(0, 122) @ RZ(180))
for i in range(6):
    x = -58 + 23.2 * i
    for y in (60, 91, 122): put('Hypo_Pier', T(x, y))
    for y in (75.5, 106.5): put('Hypo_RibY', T(x, y) @ RZ(90))
for s in (-1, 1):
    for y in (75.5, 106.5):
        put('Hypo_WallTwin', T(s*58, y) @ RZ(90 if s > 0 else -90))
        for k in (-1, 1): put('Hypo_Fill', T(s*58, y + k*13.55) @ RZ(90 if s > 0 else -90))
FIRE = (1, .68, .40)
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'hypo_props.py')).read()) if os.path.exists(D + '/pr/_props.glb') else None
for x in XS:
    if x: light('SPOT', (x, 121, 17.2), 60000, (1, .86, .62), .4, to=(x*.93, 96, 0), spot_size=math.radians(24), spot_blend=.4)
light('SPOT', (0, 119.5, 20.4), 30000, (1,.86,.62), .3, to=(0, 117, 3), spot_size=math.radians(60)); light('SPOT', (-3, 92, 20), 90000, (1,.9,.7), .3, to=(0, 119, 6), spot_size=math.radians(26), spot_blend=.5)
world((.20,.25,.42), .8); light('AREA', (0, 76, 19), 1500, (.7,.8,1), 40, to=(0, 80, 0))
fog((-60, 58, -1), (60, 124, 22), .0016)
shot(OUT, (4.6, 93, 7.9), (-22, 118.7, 7.3), 85, W, W*9//16, N, exposure=.25)
