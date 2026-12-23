# вставляется в сцены: галерея и комнаты уровней. Угол как в ArenaMap: 0 смотрит в главную комнату
STEP = 22.5; FIRST = 78.75
NAMES10 = ('Волчья стая', 'Кабан', 'Скелеты', 'Вожак волков', 'Голем', 'Тролль', 'Секач', 'Стая вожака', 'Каменный страж', 'Тролль-чемпион')
def seg(i): return RZ(-(FIRST + STEP*(i - 1)))
def ring(halls, lit=lambda i: True, name=None):
    """halls: номера сегментов; 0 и 11 это глухие простенки у главной комнаты"""
    for i in halls:
        S = seg(i); put('Ring_Out', S); put('Ring_Vault', S); put('Ring_Rib', S); put('Ring_Floor', S)
        put('Torch', S @ T(-11.4, 84.05, 6.4)); put('Flame', S @ T(-11.4, 85.35, 7.35) @ SC(1.05, 1.05, 1.1)); 
        put('Torch', S @ RZ(-11.25) @ T(0, 98.9, 6.6) @ RZ(180)); put('Flame', S @ RZ(-11.25) @ T(0, 97.6, 7.55) @ SC(1.05, 1.05, 1.1))
        for x, y in ((9.7, 98.6), (-9.5, 98.4)): put('Amphora', S @ T(x, y) @ RZ(i*70 + x*9) @ SC(.9 + .06*((i*3 + int(x)) % 4)))
        if lit(i): light('POINT', S @ Vector((-11.4, 86.4, 8.6)), 1500, FIRE, .45); light('POINT', S @ RZ(-11.25) @ Vector((0, 96.4, 8.8)), 1500, FIRE, .45)
        put('Ring_Front', S)
        if not 1 <= i <= 10: continue
        for p in ('Cell_Side', 'Cell_SideL', 'Cell_Back', 'Cell_Roof', 'Cell_Bars'): put(p, S)
        put('Cell_Pad', S @ T(0, 75.5)); put('Hypo_Floor', S @ T(0, 70, -.02) @ SC(1.45, .95, 1))
        for x in (-5.5, 5.5):
            for y in (70, 81):
                for k in range(4): put('Chain', S @ T(x, y, 17.4 - 3.75*k) @ RZ(90*(k % 2)))
        if name: name(i, S)
def mouths():
    """проходы из главной комнаты в галерею и клин за ними; комната стоит по +y"""
    for s, n in ((1, 'R'), (-1, 'L')):
        put('Ring_Mouth' + n, T(s*58, 75.5) @ RZ(s*90)); put('Ring_Wedge' + n, T()); put('Ring_Rib', RZ(-s*45) @ RZ(11.25))
