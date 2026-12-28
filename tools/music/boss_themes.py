"""Темы боссов Арены. Мелодии свои, у каждого босса свой жанр; удары стоят на тех же долях, что движения сценки.

Запуск: python3 tools/music/boss_themes.py ПАПКА [wolf king …]
Доли считаются от выхода из ворот. Числа темпа и долей — те же, что в TrialBosses.Own (walk, title, stop, steps, shout, loop)
и в развёртке сценки (BossActs, warp). Меняешь здесь — меняй и там.
"""
import os
import sys

from band import CLAP, CRASH, CRASH2, HH, KICK, OPEN, PED, RIDE, SHAKER, SIDE, SNARE, SR, TAMB, TOMS, Song, key, sw


def accent(d, b, vel=122, low=True):
    """Удар всей ударной установки."""
    for k, v in ((KICK, vel), (SNARE, vel - 10), (CRASH, vel - 6)) + (((TOMS[3], vel - 4),) if low else ()):
        d.note(b, k, 0.1, v, exact=True)


# --- 1. Серый волк: вестерн, дуэль в полдень. Свист, звонкая гитара, галоп -------------------------------------------
def wolf():
    s = Song(120, 28, 64, hall=1.6, wet=1.3, seed=1)
    d = s.part("drums", 0, drums=True, level=0.6, room=0.2)
    toms = s.part("toms", 116, level=0.6, room=0.35)
    bass = s.part("bass", 32, level=0.55, room=0.05)
    gal = s.part("gallop", 25, level=0.42, pan=40, room=0.12)
    tw = s.part("twang", 27, level=0.95, pan=78, room=0.4, fx="crunch")
    wh = s.part("whistle", 78, level=1.05, room=0.5)
    tpt = s.part("trumpet", 56, level=0.95, pan=56, room=0.45)
    ch = s.part("choir", 52, level=0.4, room=0.4)
    bell = s.part("bell", 14, level=0.6, room=0.5)

    def gallop(b, name, beats, vel=78):
        for i in range(beats):
            for off, v in ((0, 1), (0.5, 0.7), (0.75, 0.8)):
                gal.hit(b + i + off, name, 0.2, vel * v, 3, strum=0.008)

    # выход: сапоги по пустой улице
    for b in range(0, 6, 2):
        toms.note(b, "D2", 1, 104); toms.note(b + 1.5, "A1", 0.4, 74)
    tw.line(0, "D3:1.5 F3:.5 E3:1.5 C#3:.5 D3:2>", 104)
    d.beatbox(1, 3, 1, TAMB="x.")
    # след: свист короткими вздохами под нос волка, на 10 — тишина и погремушка
    wh.line(6, "-:.5 A5:.5 D6:1.5~ C6:.5 A5:1", 84)
    gal.hit(6, "Dm", 2, 60, 3, strum=0.06); gal.hit(8, "Bb", 1.8, 60, 3, strum=0.06)
    d.roll(10, 1, SHAKER, 0.125, 30, 100)
    bell.note(11, "D4", 3, 110, exact=True); tw.hit(11, "Dm", 1.6, 118, 3, strum=0.02); toms.note(11, "D2", 1, 118)
    wh.line(11.5, "D6:.5 F6:1~", 88)
    tw.line(13, "D3:.5 D3:.5 Eb3:.5 E3:.5 F3:.5 F#3:.5 G3:.25 G#3:.25 A3:.5>", 112)  # оскал: крадётся
    d.roll(13, 3, SNARE, 0.25, 30, 112); bass.line(13, "D2:1 D2:1 A1:1", 106)
    # имя: по ноте на букву
    accent(d, 16); bell.note(16, "D4", 3, 100)
    hook = "D5:.5 A5:.5 G5:.5 F5:.5 G5:1~"
    ans = "A5:.5 C6:.5 A5:.5 F5:.5 D5:1.5~"
    for p, up, v in ((wh, 12, 84), (tpt, 0, 108)):
        p.line(16, hook, v, up); p.line(19, ans, v, up)
    gallop(16, "Dm", 3); gallop(19, "F", 1); gallop(20, "Bb", 1); gallop(21, "Dm", 2)
    bass.line(16, "D2:1 A1:1 D2:1 F2:1 Bb1:1 D2:1 A1:1", 106)
    d.beatbox(16, 3, 1, KICK="xo", SNARE=".x"); d.beatbox(16, 7, 0.25, SHAKER="o.o-")
    tw.line(22.5, "D4:1.2>", 108)
    # перед воем: дробь, удар на 26
    d.roll(24, 2, SNARE, 0.25, 40, 118); ch.hit(24, "A", 1.9, 100, 3); bass.line(24, "A1:1 A1:1", 112)
    accent(d, 26, 126); bell.note(26, "D3", 3, 120); tw.hit(26, "Dm", 2, 126, 2, strum=0.015); ch.hit(26, "Dm", 2, 120, 4)
    tpt.hit(26, "Dm", 1.6, 118, 4); toms.note(26, "D2", 1, 126); bass.note(26, "D1", 1.8, 120)

    def fight(o):
        prog = "Dm Dm Bb C Dm F C A Dm Bb F C Gm Dm A Dm".split()
        roots = {"Dm": ("D2", "A1"), "Bb": ("Bb1", "F1"), "C": ("C2", "G1"), "F": ("F2", "C2"), "A": ("A1", "E1"), "Gm": ("G1", "D2")}
        for i, c in enumerate(prog):
            b = o + i * 4
            gallop(b, c, 4, 74)
            r, f = roots[c]
            bass.line(b, "%s:1.5 %s:.5 %s:1 %s:1" % (r, r, f, r), 100)
            d.beatbox(b, 1, 0.5, KICK="x..ox...", SIDE="..x...x.", SHAKER="o-o-o-o-")
            if i % 4 == 3:
                toms.line(b + 2, "D2:.5 D2:.5 A1:.5 D2:.5", 92)
        d.note(o, CRASH, 0.1, 84); d.note(o + 32, CRASH, 0.1, 90)
        wh.line(o, "D6:1.5 A5:.5 D6:1 E6:1 F6:3~ E6:1 D6:1.5 F6:.5 D6:1 Bb5:1 C6:3~ -:1", 74)
        wh.line(o + 16, "D6:1.5 A5:.5 D6:1 E6:1 F6:2~ A6:2~ G6:1.5 E6:.5 C6:1 E6:1 C#6:3~ -:1", 76)
        tpt.line(o + 32, "A5:2~ F5:1 D5:1 F5:3~ D5:1 C5:1.5 F5:.5 A5:2~ G5:3~ -:1", 92)
        tpt.line(o + 48, "Bb5:1.5 A5:.5 G5:1 D5:1 F5:2~ D5:2 E5:1 C#5:1 A4:1 C#5:1 D5:3~ -:1", 96)
        for i in (0, 8):
            tw.line(o + i * 4 + 6, "D4:.5 C4:.5 A3:.5 G3:.5", 96)
        tw.line(o + 60, "D3:.75 F3:.25 A3:.5 C4:.5 D4:2~", 104)
        ch.hit(o + 32, "Dm", 8, 58, 4); ch.hit(o + 40, "F", 8, 58, 3); ch.hit(o + 48, "Gm", 8, 62, 3); ch.hit(o + 56, "A", 4, 66, 3)
    s.fight(fight)
    return s


# --- 2. Пара волков: танго. Бандонеон и скрипка дерутся, как эти двое ------------------------------------------------
def pair():
    s = Song(126, 28, 64, hall=1.1, seed=2)
    d = s.part("drums", 0, drums=True, level=0.5, room=0.2)
    bass = s.part("bass", 32, level=0.6, room=0.06)
    pno = s.part("piano", 0, level=0.6, pan=44, room=0.18)
    ban = s.part("bandoneon", 23, level=1.0, pan=80, room=0.25)
    vln = s.part("violin", 40, level=0.95, pan=50, room=0.35)
    strs = s.part("strings", 48, level=0.38, room=0.35)
    piz = s.part("pizz", 45, level=0.42, room=0.3)

    def marcato(b, c, root, bars=1, v=92):  # раз, два, три, четыре с оттяжкой
        for r in range(bars):
            for i in range(4):
                pno.hit(b + r * 4 + i, c, 0.3, v if i % 2 == 0 else v - 14, 3)
            bass.line(b + r * 4, "%s:1. %s:1. %s:1. %s:.5 %s:.5." % (root, root, root, root, root), v + 14)
            d.beatbox(b + r * 4, 1, 0.5, KICK="x...o...", SIDE="..o...ox")

    bass.line(0, "A1:1. -:.5 G#1:.5 A1:1. C2:1. B1:.5 Bb1:.5 A1:1.", 112)
    piz.line(0, "-:1 A4+C5:1. -:1 A4+C5:1. -:1 G#4+B4:1.", 92)
    ban.line(3.5, "E4:.5 F4:.5 E4:.5 D#4:.5 E4:.4", 90)
    # косятся: скрипка скользит вверх, укусы на 9 и 10
    vln.line(6, "A4:1~ C5:.5 E5:.5 G#5:1<", 88); ban.line(6.5, "C4+E4:.5. -:.5 D4+F4:.5. -:.5 E4+G#4:.5.", 92)
    bass.line(6, "A1:1. A1:1. E2:1.", 100)
    for b, c, p in ((9, "Am", ban), (10, "E7", vln)):
        pno.hit(b, c, 0.25, 122, 3, exact=True); p.hit(b, c, 0.25, 122, 4, exact=True)
        d.note(b, CLAP, 0.1, 96, exact=True); d.note(b, KICK, 0.1, 118, exact=True); bass.note(b, "A1" if b == 9 else "E1", 0.4, 118)
    vln.line(10.5, "G#5:.25 A5:.25 G#5:.25 F5:.25 E5:.5>", 100)
    for p in (pno, strs, ban):  # головы разом к герою
        p.hit(12, "Dm6", 0.4, 116, 4, exact=True)
    accent(d, 12, 108); bass.note(12, "D2", 0.5, 118)
    strs.hit(13, "E7b9", 2.8, 76, 3); vln.line(13, "B4:.5 C5:.5 D5:.5 F5:.5 G#5:.5 B5:.5", 92); d.roll(14, 2, SNARE, 0.25, 28, 100)
    bass.line(14, "E2:.5 D2:.5 C2:.5 B1:.5", 110)
    # имя
    marcato(16, "Am", "A1"); marcato(20, "E7", "E2")
    accent(d, 16, 106)
    ban.line(16, "A5:.5. A5:.5. C6:.5. B5:.5. A5+E5:1.4~ -:.6", 112)
    vln.line(16, "A4:.5. A4:.5. C5:.5. B4:.5. A5:1.4~ -:.6", 100)
    ban.line(18, "E5:.5. G#5:.5. B5:.5. D6:.5. C6:.5. B5:.5. A5:1.2~", 112)
    vln.line(18, "E5:.5. G#5:.5. B5:.5. D6:.5. C6:.5. B5:.5. A5:1.2~", 104)
    vln.line(22.5, "E6:1.3>", 96)
    pno.line(24, "E3+E2:.5. F3+F2:.5. G#3+G#2:.5. B3+B2:.5.", 112); d.roll(24, 2, SNARE, 0.25, 36, 112); bass.line(24, "E2:.5. F2:.5. G#2:.5. B2:.5.", 112)
    accent(d, 26, 120)
    for p, o in ((pno, 3), (ban, 4), (strs, 3), (strs, 4)):
        p.hit(26, "Am", 1.2, 122, o, exact=True)
    vln.note(26, "A6", 1.4, 112, scoop=5, fall=9, vib=0.5); bass.note(26, "A1", 1.2, 124)

    def fight(o):
        prog = [("Am", "A1"), ("Am", "A1"), ("E7", "E2"), ("Am", "A1"), ("Dm", "D2"), ("Am", "A1"), ("B7", "B1"), ("E7", "E2"),
                ("F", "F2"), ("C", "C2"), ("G7", "G1"), ("C", "C2"), ("Dm6", "D2"), ("Am", "A1"), ("E7", "E2"), ("Am", "A1")]
        for i, (c, r) in enumerate(prog):
            marcato(o + i * 4, c, r, v=84)
        ban.line(o, "A4:.5. A4:.5. C5:.5. B4:.5. A4:1 E4:1 A4:.5 B4:.5 C5:.5 D5:.5 E5:2~ D5:.5. D5:.5. F5:.5. E5:.5. D5:1 B4:1 C5:.5 B4:.5 A4:.5 G#4:.5 A4:2~", 92)
        vln.line(o + 16, "F5:1.5 E5:.5 D5:1 A5:1 E5:3~ C5:1 D#5:1.5 F#5:.5 A5:1 F#5:1 G#5:3~> -:1", 90)
        vln.line(o + 32, "A5:2~ C6:1 A5:1 G5:3~ E5:1 F5:.5 E5:.5 D5:.5 F5:.5 B5:2~ C6:3~ -:1", 92)
        ban.line(o + 48, "F5:.5. F5:.5. A5:.5. G#5:.5. A5:1 F5:1 E5:.5. E5:.5. A5:.5. G#5:.5. A5:1 C5:1 B4:.5 C5:.5 D5:.5 E5:.5 F5:.5 E5:.5 D5:.5 B4:.5 A4:1. E5:1. A5:1. -:1", 98)
        piz.line(o + 32, " ".join(["-:.5 A4:.5. C5:.5. E5:.5."] * 2 + ["-:.5 G4:.5. C5:.5. E5:.5."] * 2 + ["-:.5 G4:.5. B4:.5. F5:.5."] * 2 + ["-:.5 G4:.5. C5:.5. E5:.5."] * 2), 74)
        for i, c in ((16, "Dm"), (20, "Am"), (24, "B7"), (28, "E7"), (48, "Dm"), (52, "Am"), (56, "E7")):
            strs.hit(o + i, c, 3.8, 62, 3)
    s.fight(fight)
    return s


# --- 3. Кабан: рок-н-ролл на перегрузе, прёт напролом ----------------------------------------------------------------
def boar():
    s = Song(168, 40, 96, hall=0.7, seed=3)
    d = s.part("drums", 16, drums=True, level=0.9, room=0.12)
    bass = s.part("bass", 34, level=0.6, room=0.04)
    gl = s.part("guitarL", 29, level=0.5, pan=24, room=0.08, fx="amp")
    gr = s.part("guitarR", 30, level=0.5, pan=104, room=0.08, fx="amp")
    lead = s.part("lead", 29, level=0.95, pan=70, room=0.25, fx="crunch")
    sax = s.part("sax", 67, level=0.85, pan=56, room=0.12, fx="growl")
    pno = s.part("piano", 3, level=0.32, pan=88, room=0.15)

    def both(b, name, n=0.4, v=112, o=2):
        gl.hit(b, name, n, v, o, strum=0.01); gr.hit(b, name, n, v, o, strum=0.02)

    def shuffle(b, root, bars=1):  # качалка: квинта, секста, септима
        k = key(root)
        for r in range(bars):
            for i, top in enumerate((7, 7, 9, 9, 10, 10, 9, 9)):
                v = 104 if i % 2 == 0 else 84
                for g in (gl, gr):
                    g.note(b + r * 4 + i / 2, k, 0.4, v); g.note(b + r * 4 + i / 2, k + top, 0.4, v)
                bass.note(b + r * 4 + i / 2, k - 12 if k >= 40 else k, 0.42, 108 if i % 2 == 0 else 90)

    def drums(b, bars, hat="HH"):
        d.beatbox(b, bars, 0.5, KICK="x..xx...", SNARE="..x...x.", **{hat: "xoxoxoxo"})

    # выход: топот — томы и бас
    for b in range(0, 8):
        d.note(b, TOMS[3], 0.1, 112 if b % 2 == 0 else 84); d.note(b, KICK, 0.1, 104)
        bass.note(b, "E1" if b % 4 < 3 else "G1", 0.7, 110)
    for b, n in ((3, "G2"), (7, "Bb2")):
        sax.note(b, n, 0.8, 110, scoop=2, fall=4)
    # фырк на 9, рывки 11 12 13 14, копыто 16 и 18
    sax.note(9, "E2", 0.9, 124, scoop=3, fall=7); d.note(9, OPEN, 0.1, 100)
    d.beatbox(8, 1, 1, KICK="x.x.", SNARE=".x.x")
    for i, (b, c) in enumerate(((11, "E5"), (12, "G5"), (13, "A5"), (14, "Bb5"))):
        both(b, c, 0.45, 120); bass.note(b, key(c[:-1] + "1"), 0.5, 118); accent(d, b, 112, i % 2 == 0)
        d.note(b + 0.5, SNARE, 0.1, 66)
    both(15, "B5", 0.9, 124); accent(d, 15, 118)
    for b in (16, 18):
        d.roll(b, 1, TOMS[2], 0.25, 80, 112); sax.note(b, "B2", 0.7, 104, scoop=2)
    d.roll(19, 1, SNARE, 0.25, 70, 122); lead.line(17, "B3:.5 D4:.5 E4:.5 G4:.5 A4:.5 B4:1.4~", 110)
    # имя: каждая буква — удар
    accent(d, 20)
    drums(20, 3, "OPEN")
    shuffle(20, "E2", 2); shuffle(28, "A2")
    lead.line(20, "E5:1 G5:1 A5:1 Bb5:1 B5:1.5~ A5:.5 G5:1 E5:1", 118)
    sax.line(20, "E3:1 G3:1 A3:1 Bb3:1 B3:1.5~ A3:.5 G3:1 E3:1", 112)
    lead.line(28, "B5:1.5~ -:.5 B5:1.9>", 116)
    d.roll(32, 4, TOMS[1], 0.5, 90, 122); d.beatbox(32, 4, 1, KICK="x"); both(32, "B5", 3.8, 110)
    lead.line(32, " ".join(["B4:.25 D5:.25"] * 4 + ["D5:.25 F#5:.25"] * 4), 104)
    accent(d, 36, 126); both(36, "E5", 3.4, 126, 1); both(36, "E5", 3.4, 120); bass.note(36, "E1", 3.2, 124); lead.note(36, "E5", 2.8, 122, scoop=4, fall=10, vib=0.5)
    sax.note(36, "E2", 2.4, 124, fall=6)
    d.beatbox(39, 1, 0.25, SNARE="oxxx")

    def fight(o):
        blues = "E2 E2 E2 E2 A2 A2 E2 E2 B2 A2 E2 B2".split()
        for r in range(2):
            for i, n in enumerate(blues):
                b = o + r * 48 + i * 4
                shuffle(b, n)
                drums(b, 1, "HH" if r == 0 else "RIDE")
                if i % 4 == 3:
                    d.beatbox(b + 3, 1, 0.25, SNARE="ooxx")
                for k in (1, 2.5):
                    pno.hit(b + k, n[:-1] + "7", 0.25, 92, 4)
            d.note(o + r * 48, CRASH, 0.1, 104)
        riff = "E4:.5 G4:.5 A4:.5 Bb4:.5 B4:1~ E5:1 D5:.5 B4:.5 A4:.5 G4:.5 E4:1.5~ -:.5"
        lead.line(o, riff + " " + riff, 104)
        lead.line(o + 16, "A4:.5 C5:.5 D5:.5 Eb5:.5 E5:1~ G5:1 E5:.5 D5:.5 C5:.5 A4:.5 G4:1.5~ -:.5 E4:.5 G4:.5 A4:.5 Bb4:.5 B4:3~ -:3", 106)
        lead.line(o + 32, "F#5:1< D#5:.5 B4:.5 A4:1 B4:1 E5:1< C#5:.5 A4:.5 G4:1 A4:1 B4:.5 D5:.5 B4:.5 A4:.5 G4:.5 E4:.5 G4:1~ B4:1. B4:1. D5:1. -:1", 108)
        sax.line(o + 48, "E3:1. G3:.5 A3:.5. -:1 B3:1< A3:.5 G3:.5 E3:1. -:2 E3:1. G3:.5 A3:.5. -:1 D4:1< B3:.5 A3:.5 G3:1 E3:2~", 110)
        sax.line(o + 64, "A3:1. C4:.5 D4:.5. -:1 E4:1< D4:.5 C4:.5 A3:1. -:2 E3:1. G3:.5 A3:.5. -:1 B3:1< A3:.5 G3:.5 E3:2~ -:1", 112)
        sax.line(o + 80, "B3:1 D4:1 F#4:2~> A3:1 C#4:1 E4:2~> E4:.5 D4:.5 B3:.5 A3:.5 G3:.5 E3:.5 G3:1 B3:1. B3:1. B3:1. -:1", 114)
    s.fight(fight)
    return s


# --- 4. Вожак и стая: северные барабаны, хор и рог. Вожак рыкнул — стая притихла --------------------------------------
def pack():
    s = Song(110, 28, 64, hall=2.0, wet=1.4, seed=4)
    war = s.part("taiko", 116, level=0.9, room=0.3, loose=0.006)
    tomp = s.part("tom", 117, level=0.5, pan=48, room=0.3)
    timp = s.part("timpani", 47, level=0.6, room=0.3)
    d = s.part("drums", 48, drums=True, level=0.5, room=0.3)
    low = s.part("cello", 43, level=0.5, pan=74, room=0.2)
    cel = s.part("strings", 48, level=0.4, pan=48, room=0.3)
    ch = s.part("choir", 52, level=0.75, room=0.45)
    men = s.part("voices", 53, level=0.75, room=0.4, pan=56)
    horn = s.part("horn", 60, level=1.05, pan=76, room=0.45)
    br = s.part("brass", 61, level=0.65, room=0.35)

    def drumline(b, bars, v=112):
        for r in range(bars):
            for i, c in enumerate("x..xo.x."):
                if c != ".":
                    war.note(b + r * 4 + i / 2, "D2" if i < 4 else "A1", 0.6, v if c == "x" else v - 26)
            for i, c in enumerate("..o.xooo..o.xoxx"):
                if c != ".":
                    tomp.note(b + r * 4 + i / 4, "D3" if i % 4 else "A2", 0.3, 96 if c == "x" else 66)

    # выход: шаги стаи — барабан как сердце
    for b in (0, 0.5, 2, 2.5, 4, 4.5):
        war.note(b, "D2" if b % 2 == 0 else "A1", 0.6, 118 if b % 2 == 0 else 86)
    men.hit(0, "D5", 5.6, 84, 2); low.line(0, "D2:4 C2:2", 96); d.roll(4, 2, CRASH2, 0.25, 10, 60)
    horn.line(2, "D3:1 A3:2.6~", 92)
    # рык влево на 8, вправо на 10, потом тишина и глаза на героя (13,5)
    for b, c in ((8, "Dm"), (10, "Eb")):
        accent(d, b, 118); war.note(b, "D1", 1, 126, exact=True); timp.note(b, "D2" if b == 8 else "Eb2", 1.4, 122)
        br.hit(b, c, 0.8, 122, 2, exact=True); men.hit(b, c, 0.9, 118, 3)
        war.note(b + 1, "A1", 0.5, 70); war.note(b + 1.5, "A1", 0.5, 60)
    low.line(12, "D2:4", 70); ch.hit(12, "D5", 3.8, 60, 4); timp.line(12, "D2:.5? D2:.5?", 80)
    horn.line(13.5, "D4:.5 Eb4:.5 D4:1.4~", 96); d.roll(14, 2, SNARE, 0.25, 24, 106); war.line(15, "D2:.25 D2:.25 D2:.25 D2:.25", 106)
    # имя
    accent(d, 16)
    drumline(16, 2, 118)
    for p, up, v in ((horn, 0, 112), (br, 0, 100), (cel, 12, 100), (men, 0, 100)):
        p.line(16, "D4:.5 F4:.5 G4:.5 A4:.5 C5:1~", v, up); p.line(19, "Bb4:.5 A4:.5 G4:.5 F4:.5 D4:1.4~", v, up)
    ch.hit(16, "Dm", 2.8, 96, 4); ch.hit(19, "Bb", 1.9, 96, 3); ch.hit(21, "Dm", 2, 90, 3)
    low.line(16, "D2:1 D2:1 D2:1 Bb1:1 Bb1:1 D2:2", 112)
    horn.line(22.5, "D4:1.3>", 96)
    d.roll(24, 2, SNARE, 0.25, 36, 120); war.line(24, " ".join(["D2:.25"] * 8), 104); ch.hit(24, "A", 1.9, 112, 3); br.hit(24, "A", 1.9, 96, 3); timp.line(24, " ".join(["A2:.25"] * 8), 96)
    accent(d, 26, 126); war.note(26, "D1", 2, 127, exact=True); timp.note(26, "D2", 2, 126)
    for p, o in ((ch, 4), (men, 3), (br, 3), (horn, 3), (low, 1)):
        p.hit(26, "Dm", 1.9, 122, o)

    def fight(o):
        prog = "Dm Dm C Dm Bb C Dm Dm Gm Dm Bb F Gm Bb A Dm".split()
        lo = {"Dm": "D2", "C": "C2", "Bb": "Bb1", "Gm": "G1", "F": "F1", "A": "A1"}
        for i, c in enumerate(prog):
            b = o + i * 4
            drumline(b, 1, 100)
            low.line(b, " ".join(["%s:.5" % lo[c], "%s:.5." % lo[c]] * 4), 88)  # гребёт восьмыми
            cel.hit(b, c, 3.8, 58, 3)
            if i % 4 == 0:
                timp.note(b, lo[c], 1.5, 104); d.note(b, CRASH, 0.1, 70)
            if i % 4 == 3:
                d.beatbox(b + 2, 1, 0.25, SNARE="-o-oooxx")
        horn.line(o, "D4:1.5 E4:.5 F4:1 D4:1 A4:3~ G4:1 E4:1.5 F4:.5 G4:1 E4:1 D4:3~ -:1", 92)
        horn.line(o + 16, "F4:1.5 G4:.5 Bb4:1 F4:1 G4:2 E4:2 F4:1 E4:.5 F4:.5 A4:2~ D4:3~ -:1", 94)
        men.line(o + 32, "G3+D4:1.5 A3+D4:.5 Bb3+D4:2 A3+D4:3 -:1 Bb3+D4:1.5 C4+F4:.5 D4+F4:2 C4+F4:3 -:1", 96)
        ch.line(o + 32, "D5:4 F5:4 F5:4 C5:4 D5:4 F5:4 E5:4 D5:3", 74)
        horn.line(o + 48, "G4:1 A4:1 Bb4:2~ D5:1.5 C5:.5 Bb4:2~ A4:1 G4:.5 F4:.5 E4:1 C#4:1 D4:3~ -:1", 100)
        br.line(o + 48, "G3+D4:1. G3+D4:1. -:2 Bb3+F4:1. Bb3+F4:1. -:2 A3+E4:1. A3+E4:1. A3+C#4:1. -:1 D3+A3:3 -:1", 90)
    s.fight(fight)
    return s


# --- 5. Каменный голем: медленный тяжёлый металл и колокол -----------------------------------------------------------
def golem():
    s = Song(80, 22, 48, hall=1.8, seed=5)
    d = s.part("drums", 16, drums=True, level=0.95, room=0.25)
    bass = s.part("bass", 34, level=0.5, room=0.04, fx="crunch")
    gl = s.part("guitarL", 30, level=0.6, pan=20, room=0.1, fx="amp")
    gr = s.part("guitarR", 29, level=0.6, pan=108, room=0.1, fx="amp")
    lead = s.part("lead", 30, level=0.8, room=0.4, fx="crunch")
    bell = s.part("bell", 14, level=0.65, room=0.6)
    org = s.part("organ", 19, level=0.35, room=0.4)
    ch = s.part("choir", 52, level=0.5, room=0.5)

    def riff(b, text, v=112):
        gl.line(b, text, v); gr.line(b, text, v - 4); bass.line(b, text, v)
        gl.line(b, text, v - 6, 7); gr.line(b, text, v - 10, 7)

    # выход: каждый шаг — удар
    for b in range(4):
        d.note(b, KICK, 0.1, 122); d.note(b, TOMS[3], 0.1, 112)
        bass.note(b, "D1" if b < 3 else "Eb1", 0.9, 116)
    bell.note(0, "D3", 4, 112); org.hit(2, "D5", 2, 70, 2)
    # шея: хрусть 5, хрусть 6; ладонь; кулак 8; удары 9 и 10,5
    for b, n in ((5, "D2"), (6, "G#1")):
        riff(b, n + ":.3", 122); accent(d, b, 110); bell.note(b, n[:-1] + "4", 1.5, 74)
    org.line(6.5, "D3+A3:1.4", 72); lead.line(6.75, "D4:.25 F4:.25 G#4:.75>", 88)
    d.roll(7.5, 0.5, SNARE, 0.125, 50, 112)
    riff(8, "D2:.75", 118); accent(d, 8, 112, False)
    for b in (9, 10.5):
        riff(b, "D1:.6!", 118); accent(d, b, 126); bell.note(b, "D3", 2, 118)
    d.roll(11, 1, TOMS[2], 0.125, 60, 118); riff(11, "D2:.25 Eb2:.25 F2:.25 G#2:.25", 116)
    # имя: восемь шестнадцатых, потом пять ударов
    accent(d, 12)
    riff(12, "D2:.25 D2:.25 D2:.25 F2:.25 D2:.25 D2:.25 G#2:.25 G2:.25", 122)
    lead.line(12, "D4:.25 D4:.25 D4:.25 F4:.25 D4:.25 D4:.25 G#4:.25 G4:.25", 112)
    d.beatbox(12, 1, 0.25, KICK="xxxxxxxx", SNARE="....x...", OPEN="x.x.x.x.")
    for i, n in enumerate(("D2", "F2", "G#2", "G2", "D2")):
        riff(14 + i / 2, n + (":.45" if i < 4 else ":1.4~"), 124); accent(d, 14 + i / 2, 118, i % 2 == 0)
        lead.line(14 + i / 2, n[:-1] + ("4:.45" if i < 4 else "4:1.4~"), 110)
        ch.hit(14 + i / 2, n[:-1] + "5", 0.5 if i < 4 else 1.6, 104, 3)
    bell.note(16, "D3", 3, 120); lead.line(17, "D4:.9>", 104)
    riff(18, "D2:.5 F2:.5", 116); accent(d, 19, 122); riff(19, "G#1:.8", 122); d.roll(19.25, 0.75, SNARE, 0.125, 60, 122)
    accent(d, 20, 127); riff(20, "D1:1.9!", 122); bell.note(20, "D3", 4, 126); ch.hit(20, "Dm", 1.9, 118, 3); org.hit(20, "Dm", 1.9, 100, 3)

    def fight(o):
        a = "D2:.75 D2:.25 F2:.5 D2:.5 G#2:.75 G2:.25 F2:.5 D2:.5"
        c = "D2:.75 D2:.25 F2:.5 D2:.5 C2:.5 C2:.5 Eb2:.5 E2:.5"
        slow = "Bb1:1.5 Bb1:.5 C2:1.5 C2:.5 D2:1 D2:.5 F2:.5 A1:1 A1:.5 C#2:.5"
        for r in range(2):
            b = o + r * 24
            riff(b, a, 108); riff(b + 4, c, 108); riff(b + 8, a, 108); riff(b + 12, c, 108); riff(b + 16, slow, 108)
            d.beatbox(b, 4, 0.25, KICK="x..x..o.x..xo...", SNARE="....x.......x...", HH="x.o.x.o.x.o.x.o.")
            d.beatbox(b + 16, 2, 0.25, KICK="x...x.x.x...x.x.", SNARE="....x.......x...", RIDE="x...x...x...x...")
            d.roll(b + 23, 1, TOMS[2], 0.25, 80, 116)
            bell.note(b, "D3", 4, 96); d.note(b, CRASH, 0.1, 108); d.note(b + 16, CRASH, 0.1, 104)
            for i, k in ((16, "Bb"), (18, "C"), (20, "Dm"), (22, "A")):
                ch.hit(b + i, k, 1.9, 84, 3); org.hit(b + i, k, 1.9, 64, 3)
        lead.line(o + 8, "D4:1.5~ F4:.5 G4:.5 G#4:.5 G4:.5 F4:.5 D4:1 C4:1 D4:1.8~", 94)
        lead.line(o + 16, "D4:1 F4:1 E4:1 G4:1 F4:.5 E4:.5 D4:1 C#4:1.8~", 92)
        lead.line(o + 24, "A4:.5< G#4:.5 G4:.5 F4:.5 D4:2~ A4:.5< G#4:.5 G4:.5 F4:.5 C5:1.9~ D5:1.5~ C5:.5 G#4:.5 G4:.5 F4:1 D4:3~ -:1", 98)
        lead.line(o + 40, "F4:.5 G4:.5 Bb4:1~ G4:.5 A4:.5 C5:1~ A4:.5 F4:.5 D4:1 E4:.5 G4:.5 C#5:1>", 100)
    s.fight(fight)
    return s


# --- 6. Мостовой тролль: нью-йоркский свинг, ведёт саксофон ------------------------------------------------------------
def troll():
    """Доли от выхода из ворот. 0–12 крысы несут трон; 12 трон встал; 13 и 15 трость стучит, крысы пищат;
    16 огр встаёт и прыгает, 18 приземлился; 20–36 танец: на 20 и 24 имя, по ноте на букву, на 28 и 32 ответы меди; 36 замах, 38 трость в камеру;
    43 затакт, с 44 бой."""
    s = Song(160, 44, 96, hall=0.9, seed=6)
    P = {
        "bass": s.part("bass", 32, level=0.55, room=0.03), "drums": s.part("drums", 32, drums=True, level=0.5, room=0.14),
        "piano": s.part("piano", 0, pan=44, level=0.4, room=0.16), "tenor": s.part("tenor", 66, pan=66, level=1.35, room=0.2, fx="growl"),
        "alto": s.part("alto", 65, pan=70, level=0.5, room=0.24), "bari": s.part("bari", 67, pan=54, level=0.7, room=0.12, fx="growl"),
        "tpt": s.part("tpt", 56, pan=84, level=0.6, room=0.3), "tbn": s.part("tbn", 57, pan=40, level=0.55, room=0.24),
    }
    for p in P.values():
        p.loose = 0  # оттяжку расставляет hum ниже
    P["xylo"] = s.part("xylo", 13, level=0.42, pan=90, room=0.2)
    hum = lambda: s.hum(0.012)
    d = lambda b, k, v: P["drums"].note(b + hum() * 0.6, k, 0.1, v)

    # --- контрабас: тяжёлый шаг носильщиков, потом шагает четвертями весь танец
    walk = ["C2", "G1", "Bb1", "B1", "C2", "Eb2", "D2", "Db2", "C2", "G1", "Ab1", "B1",
            "C2", None, None, None, "G1", None, None, "B1",
            "C2", "Eb2", "F2", "Gb2", "G2", "F2", "Eb2", "D2", "F2", "Ab2", "C3", "B2", "Bb2", "A2", "Ab2", "G2"]
    for i, n in enumerate(walk):
        if n:
            P["bass"].note(i + (0 if i in (12, 16) else hum()), n, 0.86, 116 if i % 4 in (1, 3) else 108)
    for b, n in ((7.5, "D2"), (11.5, "Db2"), (23.5, "G2"), (31.5, "A2")):
        P["bass"].note(sw(b), n, 0.3, 96)

    # --- такты 1–3: щелчки на 2 и 4, баритон пыхтит за носильщиков
    for b in range(12):
        if b % 2:
            d(b, SIDE, 78); d(b + 0.01, CLAP, 46); d(b, PED, 70)
        else:
            d(b, KICK, 64)
    grunt = ((3.5, "G2", 0.35, 88), (4, "Bb2", 0.6, 104), (5.5, "C3", 0.3, 88), (6, "Eb3", 0.45, 104), (6.5, "D3", 0.3, 88), (7, "C3", 0.8, 108),
             (8.5, "C3", 0.3, 90), (9, "Eb3", 0.3, 100), (9.5, "F3", 0.3, 96), (10, "Gb3", 0.6, 110), (11, "G3", 0.7, 114))
    for b, n, l, v in grunt:
        P["bari"].note(sw(b), n, l, v, scoop=1.2 if l > 0.5 else 0)

    def stab(b, tpt, tbn, bari, length=0.32, vel=118, fall=0.0):
        for n in tpt:
            P["tpt"].note(b, n, length, vel, fall=fall)
        for n in tbn:
            P["tbn"].note(b, n, length, vel - 4, fall=fall)
        P["bari"].note(b, bari, length, vel, fall=fall)

    C7 = (("Bb4", "Eb5", "A5"), ("E3", "Bb3", "D4"), "C2")  # C7(#9,13)
    G7 = (("B4", "Eb5", "Ab5"), ("F3", "B3", "Db4"), "G2")
    AB7 = (("Gb4", "C5", "F5"), ("C3", "Gb3", "Bb3"), "Ab2")

    # --- такт 4: трон ударил о песок, трость стучит, крысы пискнули
    for k, v in ((KICK, 124), (TOMS[3], 118), (CRASH, 84)):
        d(12, k, v)
    P["bari"].note(12, "C2", 0.7, 118, fall=3); P["tbn"].note(12, "C2", 0.7, 104, fall=3)
    for b, c in ((13, G7), (15, C7)):
        stab(b, *c, length=0.22, vel=116)
        for k, v in ((SIDE, 124), (KICK, 112), (TOMS[1], 96)):
            d(b, k, v)
    for b, n in ((13.5, "Eb6"), (14, "F6"), (14.5, "Gb6"), (15.5, "G6")):
        P["alto"].note(sw(b), key(n) - 12, 0.14, 92, scoop=2)
    # --- такт 5: огр встаёт на подушку вместе с тенором, прыжок, удар о песок на 18, крысы подскакивают
    P["tenor"].note(16, "G3", 0.6, 104, scoop=5)
    for i, n in enumerate(("G3", "B3", "Db4", "F4", "Ab4")):
        P["tenor"].note(16 + (i + 1) / 3, n, 0.3, 78 + i * 8)
    stab(18, *AB7, length=0.5, vel=124)
    for k, v in ((KICK, 126), (TOMS[3], 122), (TOMS[1], 100), (CRASH, 104)):
        d(18, k, v)
    P["bass"].note(18, "Ab1", 0.7, 120)
    for i in range(5):
        P["xylo"].note(18 + 1 / 3 + i / 3, 91 - i * 2 + (i % 2) * 5, 0.16, 96 - i * 3)
    for i in range(3):
        d(19 + i / 3, SNARE, 70 + i * 18)
    stab(19, *G7, length=0.3, vel=108)

    # --- такты 6–9: танец, полный свинг
    for b in range(20, 36):
        d(b, RIDE, 96 if b % 2 else 82)
        d(b, PED, 84) if b % 2 else d(b, KICK, 78)
        if b % 2:
            d(sw(b + 0.5), RIDE, 70); d(b, SNARE, 78)
        if b % 4 == 2:
            d(sw(b + 0.5), SNARE, 52)
    d(20, CRASH, 100); d(20, KICK, 112); d(24, CRASH, 84); d(28, CRASH, 96); d(32, CRASH, 84)
    comp = {20.5: ("Bb3", "Eb4", "G4"), 22: ("A3", "Eb4", "G4"), 23.5: ("Bb3", "E4", "A4"), 25.5: ("Ab3", "C4", "Eb4"), 27: ("F3", "B3", "Eb4"),
            28.5: ("A3", "Eb4", "G4"), 30: ("A3", "D4", "G4"), 31.5: ("Ab3", "D4", "F4"), 33.5: ("Bb3", "E4", "A4"), 35: ("F3", "B3", "Eb4")}
    for b, ch in comp.items():
        for n in ch:
            P["piano"].note(sw(b) + hum(), n, 0.3, 90)
    # Крючок: восемь восьмых (МОСТОВОЙ), шесть восьмых (ТРОЛЛЬ)
    hook = ["C5", "Eb5", "F5", "Gb5", "G5", "Eb5", "Bb5", "G5"]
    answer = ["C6", "Bb5", "G5", "Gb5", "F5", "Eb5"]
    for i, n in enumerate(hook):
        last = i == 7
        for p, dv in (("tenor", 0), ("alto", -16)):
            P[p].note(sw(20 + i / 2), key(n) - (12 if p == "tenor" else 0), 0.6 if not i % 2 else 0.3, (114 if i % 2 else 104) + dv, scoop=1.5 if i in (0, 6) else 0, fall=2 if last else 0)
    for i, n in enumerate(answer):
        for p, dv in (("tenor", 0), ("alto", -16)):
            P[p].note(sw(24 + i / 2), key(n) - (12 if p == "tenor" else 0), 0.6 if not i % 2 else 0.3, (118 if i % 2 else 108) + dv, scoop=2.5 if i == 0 else 0)
    P["tenor"].note(27, "C4", 0.9, 120, scoop=2, vib=0.4)
    P["alto"].note(27, "C5", 0.9, 104, scoop=2, vib=0.4)
    for b, c, v in ((sw(22.5), AB7, 88), (sw(26.5), G7, 104), (27, C7, 120)):
        stab(b, *c, length=0.28, vel=v)
    d(27, CRASH, 90)
    # второй круг танца: фраза, медь отвечает, каблук на 31 и 35
    for at, phrase in ((28, ((0, "F5", 0.3), (0.5, "Ab5", 0.3), (1, "C6", 0.9), (2, "Bb5", 0.3), (2.5, "Ab5", 0.3))),
                       (32, ((0, "Bb5", 0.3), (0.5, "G5", 0.3), (1, "Eb5", 0.6), (1.5, "E5", 0.3), (2, "G5", 0.3), (2.5, "Bb5", 0.3)))):
        for o4, n, l in phrase:
            for p, dv in (("tenor", 0), ("alto", -16)):
                P[p].note(sw(at + o4), key(n) - (12 if p == "tenor" else 0), l, 112 + dv, scoop=2 if l > 0.5 else 0, vib=0.4 if l > 0.8 else 0)
    for b, c in ((31, AB7), (35, G7)):
        stab(b, *c, length=0.4, vel=120, fall=1.5)
        for k, v in ((KICK, 122), (TOMS[3], 110), (SNARE, 100)):
            d(b, k, v)
    # --- такт 10: замах, на 38 трость в камеру
    for i in range(8):
        d(36 + i / 4, TOMS[i // 2], 74 + i * 7)
        P["tenor"].note(36 + i / 4, ("G4", "Ab4")[i % 2], 0.24, 88 + i * 4)
        P["alto"].note(36 + i / 4, ("Eb5", "F5")[i % 2], 0.24, 76 + i * 4)
    stab(38, *C7, length=1.7, vel=127, fall=5)
    P["tenor"].note(38, "C5", 1.7, 127, scoop=3, fall=10, vib=0.8)
    P["alto"].note(38, "Gb5", 1.7, 112, scoop=3, fall=10, vib=0.8)
    P["bass"].note(38, "C2", 1.7, 124)
    for k, v in ((KICK, 127), (SNARE, 120), (CRASH, 122), (57, 116), (TOMS[3], 118)):
        d(38, k, v)
    P["bass"].note(43, "G1", 0.4, 104); P["bass"].note(sw(43.5), "B1", 0.4, 104)
    for i in range(3):
        d(43 + i / 3, SNARE, 66 + i * 14)

    def fight(o):
        blues = "C7 F7 C7 C7 F7 F7 C7 A7 D7 G7 C7 G7".split()
        steps = {"C7": "C2 E2 G2 A2", "F7": "F2 A2 C3 D3", "A7": "A1 C#2 E2 G2", "D7": "D2 F#2 A2 C3", "G7": "G1 B1 D2 F2"}
        for r in range(2):
            for i, c in enumerate(blues):
                b = o + r * 48 + i * 4
                walk = steps[c].split()
                after = blues[(i + 1) % 12]
                if after == c:
                    walk = walk if i % 2 == 0 else walk[::-1]
                else:
                    walk[3] = key(steps[after].split()[0]) + 1  # полутоном в следующий аккорд
                for j, n in enumerate(walk):
                    P["bass"].note(b + j + hum(), n, 0.86, 104 if j % 2 else 96)
                for j in range(4):
                    d(b + j, RIDE, 88 if j % 2 else 76)
                    if j % 2:
                        d(sw(b + j + 0.5), RIDE, 62); d(b + j, PED, 78)
                    else:
                        d(b + j, KICK, 56)
                d(sw(b + 2.5) if i % 2 else b + 3, SNARE, 58)
                for j in ((0.5, 2) if i % 2 else (1.5, 3)):
                    P["piano"].hit(sw(b + j) + hum(), {"C7": "Gm6", "F7": "Cm6", "A7": "Em6", "D7": "Am6", "G7": "Dm6"}[c], 0.3, 82, 4 if c in ("F7", "D7", "G7") else 3)
            d(o + r * 48, CRASH, 76)

        def sax(beat, text, who, up=0, vel=100):
            for w in text.split():
                n, z = w.split(":")
                tail = z.strip("0123456789."); z = float(z.rstrip("~<>.!"))
                if n != "-":
                    P[who].note(sw(beat), key(n) + up, (0.3 if beat % 1 else 0.6) if z == 0.5 else z * 0.92, vel + (8 if beat % 1 else 0),
                                scoop=1.6 if "<" in tail else 0, fall=5 if ">" in tail else 0, vib=0.4 if "~" in tail else 0)
                beat += z

        # первый круг: тема тенором с альтом, медь отвечает
        for who, up, v in (("tenor", -12, 104), ("alto", 0, 84)):
            sax(o, "C5:.5 Eb5:.5 F5:.5 Gb5:.5 G5:.5 Eb5:.5 Bb5:.5 G5:1.5> -:3 C5:.5 Eb5:.5 F5:.5 Gb5:.5 G5:1~ C5:1> -:4", who, up, v)
            sax(o + 16, "F5:.5 Ab5:.5 Bb5:.5 B5:.5 C6:.5 Ab5:.5 F5:.5 Eb5:1.5> -:3 C5:.5 Eb5:.5 F5:.5 Gb5:.5 G5:.5 Bb5:1~ A5:1 G5:.5 E5:.5 C#5:.5 A4:1", who, up, v)
            sax(o + 32, "F#5:.5 A5:.5 C6:1< A5:.5 F#5:.5 D5:1 F5:.5 Ab5:.5 B5:1< G5:.5 F5:.5 D5:1 Eb5:.5 E5:.5 G5:.5 C5:1.5~> -:5", who, up, v)
        for b in (6, 14.5, 22, 45):
            for p, o4 in (("tpt", 4), ("tbn", 3)):
                P[p].hit(sw(o + b), "C7#9" if b != 22 else "F9", 0.3, 96, o4); P[p].hit(sw(o + b + 1.5), "C7#9" if b != 22 else "F9", 0.3, 88, o4)
        # второй круг: баритон ворчит соло, тенор подпевает
        sax(o + 48, "-:.5 C3:.5 Eb3:.5 E3:.5 G3:1< Bb3:.5 G3:.5 F3:.5 Eb3:.5 C3:1.5~ -:1.5 C4:.5< Bb3:.5 G3:.5 F3:.5 Gb3:.5 F3:.5 Eb3:.5 C3:2~ -:2.5", "bari", 0, 108)
        sax(o + 64, "-:.5 F3:.5 Ab3:.5 A3:.5 C4:1< Eb4:.5 C4:.5 B3:.5 Ab3:.5 F3:1.5~ -:1.5 G3:.5 Bb3:.5 C4:1.5~< Bb3:.5 G3:.5 E3:.5 C#3:.5 E3:.5 G3:.5 A3:1", "bari", 0, 110)
        sax(o + 80, "C4:.5 A3:.5 F#3:.5 D3:1.5 F#3:.5 A3:.5 B3:.5 Ab3:.5 F3:.5 D3:1.5~ G2:1 C3:.5 Eb3:.5 E3:.5 G3:.5 C4:1.5~> -:4.5", "bari", 0, 112)
        for b in (54, 70, 78):
            sax(o + b, "G4:.5 Bb4:.5 C5:1~", "tenor", 0, 88)
        for p, o4 in (("tpt", 4), ("tbn", 3)):
            for b, c in ((80, "D9"), (84, "G7b9"), (88, "C7#9"), (89.5, "C7#9"), (93, "G7b9"), (94.5, "G7b9")):
                P[p].hit(sw(o + b), c, 0.35, 98, o4)
    s.fight(fight)
    return s


# --- 7. Два секача: балканская свадьба, медь и туба, гости уже дерутся -------------------------------------------------
def boars():
    s = Song(150, 36, 64, hall=0.7, seed=7)
    d = s.part("drums", 0, drums=True, level=0.6, room=0.12)
    big = s.part("bigdrum", 116, level=0.5, room=0.12)
    tuba = s.part("tuba", 58, level=0.7, room=0.1, pan=56)
    alt = s.part("offbeat", 60, level=0.45, room=0.12, pan=40)
    t1 = s.part("trumpet1", 56, level=0.9, room=0.18, pan=48)
    t2 = s.part("trumpet2", 56, level=0.6, room=0.18, pan=92)
    cl = s.part("clarinet", 71, level=0.95, room=0.18, pan=76)
    acc = s.part("accordion", 21, level=0.32, room=0.15, pan=30)
    tbn = s.part("trombone", 57, level=0.7, room=0.12, pan=70)

    def oom(b, bars, c, r1, r2, v=100):
        for r in range(bars):
            for i in range(4):
                tuba.note(b + r * 4 + i, r1 if i % 2 == 0 else r2, 0.55, v + 10)
                alt.hit(b + r * 4 + i + 0.5, c, 0.22, v - 10, 3); acc.hit(b + r * 4 + i + 0.5, c, 0.2, v - 14, 4)
            for i, k in enumerate("x.oox.ox"):
                if k != ".":
                    big.note(b + r * 4 + i / 2, "D2", 0.4, 112 if k == "x" else 76)
            d.beatbox(b + r * 4, 1, 0.25, SNARE="..x...x...x..ox.", HH="x.o.x.o.x.o.x.o.")

    # выход: двое идут не в ногу
    for b in range(0, 8):
        tuba.note(b, ("D2", "A1")[b % 2], 0.6, 112); big.note(b, "D2", 0.4, 114 if b % 2 == 0 else 84)
        tbn.note(b + 0.5, ("F2", "E2")[b % 2], 0.3, 86)
    cl.line(5, "D5:.5 Eb5:.5 F#5:.5 G5:.5 A5:.9~", 88)
    # плечо в плечо на 10 и 12, увидели героя на 14, копыта 17 и 18
    for b in (8, 9, 11):
        tuba.note(b, "D2", 0.5, 104); alt.hit(b + 0.5, "D", 0.2, 88, 3)
    d.roll(9, 1, SNARE, 0.25, 50, 104); d.roll(11, 1, SNARE, 0.25, 60, 118)
    for b, c, f in ((10, "Gm", 3), (12, "D7", 7)):
        for p, o in ((t1, 4), (t2, 4), (tbn, 2)):
            p.hit(b, c, 0.6, 122, o, exact=True)
        accent(d, b, 122); big.note(b, "D1", 1, 126); tuba.note(b, "G1" if b == 10 else "D1", 0.7, 124, fall=f)
    tbn.note(12.75, "A3", 1.1, 104, fall=11)
    for p in (t1, t2, cl):
        p.line(14, "F#5:.4! -:1.1 F#5:.25 G5:.25", 108)
    accent(d, 14, 108, False)
    for b in (17, 18):
        big.note(b, "D2", 0.5, 120); tuba.note(b, "A1", 0.6, 112); alt.hit(b + 0.5, "A7", 0.2, 96, 3)
    cl.line(16, "A5:.25 Bb5:.25 A5:.25 G5:.25 A5:.5 -:.5 A5:.25 Bb5:.25 A5:.25 G5:.25 F#5:.5 -:.5", 96); d.roll(18.5, 1.5, SNARE, 0.25, 50, 116)
    # имя: «ДВА» — три удара, «СЕКАЧА» — перебежка
    accent(d, 20)
    oom(20, 1, "Gm", "G1", "D2"); oom(24, 1, "Cm", "C2", "G1"); oom(28, 1, "D", "D2", "A1")
    for p, up, v in ((t1, 0, 118), (t2, -5, 104), (cl, 12, 92), (tbn, -24, 104)):
        p.line(20, "G5:1 Bb5:1 D6:1.6~ -:.4", v, up)
        p.line(24, "C6:.5 Bb5:.5 A5:.5 G5:.5 F#5:.5 Eb5:.5 D5:1.6~", v, up if p is not t2 else -3)
        p.line(28, "F#5:.5 G5:.5 A5:.5 F#5:.5", v, up)
    tbn.note(30, "D4", 1.6, 108, fall=12)
    d.roll(32, 2, SNARE, 0.25, 46, 120); tuba.line(32, "D2:.5 E2:.5 F#2:.5 A2:.5", 112)
    for p in (t1, cl):
        p.line(32, "A5:.25 Bb5:.25 A5:.25 Bb5:.25 A5:.25 Bb5:.25 C6:.25 C#6:.25", 106)
    accent(d, 34, 126); big.note(34, "D1", 1, 127); tuba.note(34, "G1", 1.4, 124)
    for p, o in ((t1, 5), (t2, 4), (tbn, 3), (acc, 4), (alt, 3)):
        p.hit(34, "Gm", 1.3, 120, o)

    def fight(o):
        prog = [("Gm", "G1", "D2"), ("Gm", "G1", "D2"), ("Cm", "C2", "G1"), ("Gm", "G1", "D2"), ("Cm", "C2", "G1"), ("Gm", "G1", "D2"), ("D7", "D2", "A1"), ("Gm", "G1", "D2"),
                ("Bb", "Bb1", "F2"), ("F", "F2", "C2"), ("Eb", "Eb2", "Bb1"), ("D7", "D2", "A1"), ("Cm", "C2", "G1"), ("Gm", "G1", "D2"), ("D7", "D2", "A1"), ("Gm", "G1", "D2")]
        for i, (c, a, b) in enumerate(prog):
            oom(o + i * 4, 1, c, a, b, 90)
        d.note(o, CRASH, 0.1, 96); d.note(o + 32, CRASH, 0.1, 100)
        tune = ("G5:.5 A5:.5 Bb5:.5 A5:.5 G5:.5 F#5:.5 G5:1 D5:.5 G5:.5 Bb5:.5 D6:.5 C6:.5 Bb5:.5 A5:1 Eb5:.5 G5:.5 C6:.5 Bb5:.5 A5:.5 G5:.5 A5:1 Bb5:.5 A5:.5 G5:.5 F#5:.5 G5:1.5~ -:.5")
        tune2 = ("C6:.5 C6:.5 Eb6:.5 D6:.5 C6:.5 Bb5:.5 C6:1 Bb5:.5 Bb5:.5 D6:.5 C6:.5 Bb5:.5 A5:.5 Bb5:1 A5:.5 Bb5:.5 C6:.5 A5:.5 F#5:.5 Eb5:.5 D5:1 G5:.5 F#5:.5 G5:.5 A5:.5 G5:1. -:1")
        cl.line(o, tune, 86); cl.line(o + 16, tune2, 88)
        t2.line(o + 16, tune2, 78, -12)
        for p, up, v in ((t1, 0, 98), (t2, -4, 84)):
            p.line(o + 32, "D6:1.5 C6:.5 Bb5:1 F5:1 A5:1.5 Bb5:.5 C6:2~ Bb5:1 G5:.5 Bb5:.5 Eb6:1 Bb5:1 A5:2~> -:2", v, up)
            p.line(o + 48, "Eb6:.5. Eb6:.5. D6:.5 C6:.5 Bb5:.5 C6:.5 D6:1 D6:.5. D6:.5. C6:.5 Bb5:.5 A5:.5 Bb5:.5 G5:1 A5:.5 C6:.5 Bb5:.5 A5:.5 G5:.5 F#5:.5 A5:1 G5:1. D5:1. G5:1. -:1", v + 4, up)
        for b in (7, 15, 23, 39, 47, 55):
            tbn.note(o + b - 1, "D4", 1.4, 92, fall=8)
    s.fight(fight)
    return s


# --- 8. Совет вожаков: тёмный вальс «семьи». Мандолина, кларнет, контрабас --------------------------------------------
def council():
    s = Song(132, 33, 72, hall=1.3, wet=1.1, seed=8)
    d = s.part("drums", 40, drums=True, level=0.35, room=0.2)
    bass = s.part("bass", 32, level=0.6, room=0.08)
    man = s.part("mandolin", 25, level=0.95, pan=80, room=0.3, loose=0.006)
    gtr = s.part("guitar", 24, level=0.5, pan=44, room=0.2)
    cl = s.part("clarinet", 71, level=1.0, pan=56, room=0.35)
    acc = s.part("accordion", 21, level=0.32, pan=70, room=0.25)
    strs = s.part("strings", 48, level=0.38, room=0.35)
    tpt = s.part("trumpet", 59, level=0.8, pan=48, room=0.35)
    bell = s.part("bell", 14, level=0.45, room=0.5)
    low = s.part("tuba", 58, level=0.55, room=0.2)

    def waltz(b, bars, c, r1, r2=None, v=84):
        for r in range(bars):
            bass.note(b + r * 3, r2 if r2 and r % 2 else r1, 0.9, v + 24)
            for i in (1, 2):
                gtr.hit(b + r * 3 + i, c, 0.4, v, 3, strum=0.015); acc.hit(b + r * 3 + i, c, 0.3, v - 18, 4)
            d.beatbox(b + r * 3, 1, 1, KICK="o..", SIDE=".-o", HH=".--")

    def tremolo(b, text, vel=92, up=0):  # мандолина тянет ноту дрожью
        for w in text.split():
            n, z = w.split(":")
            tail = z.strip("0123456789."); z = float(z.rstrip("~<>!?"))
            if n != "-":
                k = max(1, int(round(z / 0.1667)))
                for i in range(k):
                    for m in n.split("+"):
                        man.note(b + i * z / k, key(m) + up, z / k * 0.9, vel * (1 if i == 0 else 0.72 + 0.18 * (i / k)))
            b += z

    # выход: контрабас на цыпочках
    bass.line(0, "C2:1. G1:1. Ab1:1. G1:1. F#1:1. G1:1.", 112); gtr.line(0, "-:1 Eb4+G4:1. Eb4+G4:1. -:1 D4+F4:1. D4+F4:1.", 88); bell.note(0, "C4", 4, 92)
    # спор: реплики 7,5 и 9, оба на 10,5; взгляд на героя 12
    for p, b, t in ((cl, 6, "G4:.5 Ab4:.5 G4:.5"), (tpt, 7.5, "C5:.4! Eb5:.4! D5:.7>"), (low, 9, "G2:.4! B2:.4! C3:.7>")):
        p.line(b, t, 108)
    for b in (7.5, 9):
        gtr.hit(b, "Fm" if b < 8 else "G7", 0.3, 108, 3, strum=0.01); d.note(b, SNARE, 0.1, 92); bass.note(b, "F1" if b < 8 else "G1", 0.8, 114)
    tpt.line(10.5, "G5:.25! Ab5:.25! G5:.25! F5:.25! Eb5:.4", 108); low.line(10.5, "G2:.5! F2:.5! Eb2:.4", 112); accent(d, 10.5, 106, False)
    for p, o in ((strs, 3), (gtr, 3), (acc, 4)):
        p.hit(12, "Cm", 0.4, 112, o, exact=True)
    bass.note(12, "C2", 0.7, 118); bell.note(12, "C4", 4, 104); accent(d, 12, 100, False)
    tremolo(13, "G4:.5 Ab4:.5 B4:.5 C5:.5 D5:.5 F5:.5 Ab5:1 G5:1", 84); strs.hit(14.5, "G7b9", 3.4, 74, 3); d.roll(15, 3, SNARE, 0.25, 16, 96); bass.line(15, "G1:1 F1:1 D1:.9", 104)
    # имя
    waltz(18, 1, "Cm", "C2"); waltz(21, 1, "Fm", "F1"); waltz(24, 1, "Cm", "C2")
    accent(d, 18, 104, False)
    a, b = "G5:.5 Eb5:.5 D5:.5 C5:.5 G5:.9", "Ab5:.5 G5:.5 F5:.5 Eb5:.5 F5:.5 D5:.5 C5:1.9"
    tremolo(18, a, 104); tremolo(21, b, 104)
    for p, up, v in ((cl, -12, 104), (acc, 0, 100), (strs, 0, 84)):
        p.line(18, a + "~", v, up); p.line(21, b + "~", v, up)
    cl.line(26, "C5:.9>", 92)
    d.roll(27, 3, SNARE, 0.25, 26, 116); strs.hit(27, "G7b9", 2.9, 100, 3); low.line(27, "G2:1. Ab2:1. B2:1.", 110); bass.line(27, "G1:1 Ab1:1 B1:1", 110)
    tremolo(27, "D5:1 F5:1 Ab5:.9", 98)
    accent(d, 30, 120); bell.note(30, "C4", 4, 118); bass.note(30, "C1", 1.8, 122)
    for p, o in ((strs, 3), (strs, 4), (tpt, 4), (low, 2), (acc, 4), (gtr, 3)):
        p.hit(30, "Cm", 1.8, 116, o)

    def fight(o):
        prog = [("Cm", "C2", "G1"), ("Fm", "F1", "C2"), ("G7", "G1", "D2"), ("Cm", "C2", "G1"), ("Fm", "F1", "C2"), ("Cm", "C2", "G1"), ("D7", "D2", "A1"), ("G7", "G1", "B1"),
                ("Ab", "Ab1", "Eb2"), ("Eb", "Eb2", "Bb1"), ("Fm", "F1", "C2"), ("G7", "G1", "D2")]
        for i, (c, r1, r2) in enumerate(prog):
            waltz(o + i * 6, 2, c, r1, r2, 78)
        tremolo(o, "G5:2 Eb5:1 D5:1 Eb5:1 C5:1 Ab5:2 F5:1 C5:3 B4:1 D5:1 F5:1 Ab5:2 G5:1 G5:5 -:1", 84)
        cl.line(o + 24, "C5:2~ Ab4:1 F4:2 Ab4:1 G4:2~ Eb4:1 C4:2 Eb4:1 F#4:1 A4:1 C5:1 Eb5:2~ D5:1 B4:3~ G4:2~ -:1", 96)
        cl.line(o + 48, "Ab4:1 C5:1 Eb5:1 Ab5:2~ G5:1 G5:3~ Eb5:2 -:1", 98); tremolo(o + 48, "C5:3 C5:3 Bb4:3 G4:2 -:1", 76)
        cl.line(o + 60, "F5:1 Eb5:1 D5:1 C5:2 Ab4:1 G4:1 B4:1 D5:1 F5:1.5~ D5:1", 98)
        for i, c in ((48, "Ab"), (54, "Eb"), (60, "Fm"), (66, "G7")):
            strs.hit(o + i, c, 5.7, 64, 3)
        for i in (22, 46):
            tpt.line(o + i, "G4:.5. G4:.5. B4:.5.", 84)
        bell.note(o, "C4", 4, 72); bell.note(o + 48, "Ab3", 4, 72)
    s.fight(fight)
    return s


# --- 9. Голем и его стая: фанк семидесятых, хозяин вышел на прогулку с собаками ---------------------------------------
def funk():
    s = Song(112, 28, 64, hall=0.6, seed=9)
    d = s.part("drums", 0, drums=True, level=0.9, room=0.08, loose=0.006)
    con = s.part("conga", 0, drums=True, level=0.3, room=0.12)
    bass = s.part("bass", 36, level=0.85, room=0.03)
    gtr = s.part("wah", 28, level=0.42, pan=30, room=0.1, fx="wah")
    clav = s.part("clavinet", 7, level=0.4, pan=96, room=0.08)
    org = s.part("organ", 16, level=0.38, room=0.2)
    tpt = s.part("trumpet", 56, level=0.75, pan=80, room=0.2)
    ten = s.part("tenor", 66, level=0.95, pan=60, room=0.15, fx="growl")
    tbn = s.part("trombone", 57, level=0.55, pan=46, room=0.15)
    strs = s.part("strings", 48, level=0.28, room=0.35)

    def groove(b, bars, open_=False):
        d.beatbox(b, bars, 0.25, KICK="x..x..o...x..x..", SNARE="..-.x.-o.-..x.-.", HH="x-o-x-o-x-o-x-o-")
        if open_:
            d.beatbox(b, bars, 0.25, OPEN="..............x.")
        for r in range(bars):
            for i, c in enumerate("..xo..x...xo.xo."):
                if c != ".":
                    con.note(b + r * 4 + i / 4, 64 if c == "o" else 63, 0.1, 86 if c == "x" else 64)

    BASS = "E1:.5. E1:.25. -:.25 G1:.25 A1:.25 -:.5 B1:.25. D2:.25 E2:.5. -:.25 D2:.25 B1:.25 -:.25"
    BASSA = "A1:.5. A1:.25. -:.25 C2:.25 D2:.25 -:.5 E2:.25. G2:.25 A2:.5. -:.25 G2:.25 E2:.25 -:.25"

    def scratch(b, bars, name, v=88):
        for r in range(bars):
            for i, c in enumerate("x.xo.xx.x.ox.xo."):
                if c != ".":
                    gtr.hit(b + r * 4 + i / 4, name, 0.12, v if c == "x" else v - 26, 3)

    def horns(b, name, n=0.25, v=116, fall=0.0):
        for p, o in ((tpt, 4), (ten, 3), (tbn, 2)):
            for k in name if isinstance(name, tuple) else (name,):
                p.hit(b, k, n, v, o, exact=True)
        if fall:
            ten.note(b + n, "E4", 0.5, v - 20, fall=fall)

    # выход: шаг великана — бас с бочкой, хай-хэт цокает
    for b in range(6):
        d.note(b, KICK, 0.1, 118); bass.note(b, "E1", 0.5, 118) if b % 2 == 0 else d.note(b, SNARE, 0.1, 100)
    d.beatbox(0, 6, 0.25, HH="x-o-"); bass.line(1, "G1:.25 A1:.25 Bb1:.25 B1:.25", 104); bass.line(5, "D2:.25 B1:.25 A1:.25 G1:.25", 108)
    scratch(2, 1, "E9", 74)
    # мох с плеча на 8, «вот этого» на 10, кулак на 12
    bass.line(6, "E1:.5. -:.5 G1:.5. A1:.5", 112); d.beatbox(6, 1, 0.25, HH="x-o-x-o-", KICK="x.......", SNARE="....x...")
    horns(8, "E9", 0.2); accent(d, 8, 108, False); ten.line(8.5, "E4:.25 G4:.25 A4:.25 Bb4:.25", 100); bass.line(8, "E1:.5 -:.5 E2:.25 D2:.25 B1:.25 A1:.25", 114)
    horns(10, "E7#9", 0.9, 122, 6); accent(d, 10, 120); bass.note(10, "E1", 1.3, 122)
    clav.line(11.25, "E4:.25 G4:.25 E4:.25", 104)
    horns(12, "A9", 0.2, 120); accent(d, 12, 114); bass.line(12, "A1:.5 -:.25 A1:.25 B1:.25 C2:.25 C#2:.25 D2:.25", 116)
    d.roll(13, 1, SNARE, 0.125, 40, 116); org.hit(12.5, "B7", 1.4, 88, 3)
    # имя
    accent(d, 14); groove(14, 2, True); groove(22, 1)
    bass.line(14, BASS, 114); bass.line(18, BASSA, 114); scratch(14, 1, "E9"); scratch(18, 1, "A9")
    for p, up, v in ((tpt, 0, 118), (ten, -12, 112), (tbn, -24, 104), (clav, 0, 92)):
        p.line(14, "E5:.5. G5:.5. A5:.5. B5:.5. D6:.9~ -:.1", v, up)
        p.line(17, "B5:.5. A5:.5. G5:.5. A5:.5. B5:.5. D6:.5. E6:.5. B5:.9~", v, up)
    ten.line(22.5, "B4:1.3>", 104); bass.line(22, "E1:.5. E2:.25 D2:.25 B1:.5 A1:.5", 112)
    # топот 25, рёв 26
    d.roll(24, 1, SNARE, 0.125, 46, 110); horns(25, "D9", 0.3, 116); accent(d, 25, 120); bass.line(24, "B1:.5 D2:.5 D1:.8", 116); d.roll(25.25, 0.75, TOMS[1], 0.125, 70, 120)
    accent(d, 26, 126); horns(26, "E7#9", 1.8, 124); bass.note(26, "E1", 1.8, 124); org.hit(26, "E7#9", 1.8, 112, 3)

    def fight(o):
        for i, c in enumerate("E E E E A A E E E E A A C D E E".split()):
            b = o + i * 4
            groove(b, 1, i % 2 == 1)
            if c == "E":
                bass.line(b, BASS, 102)
            elif c == "A":
                bass.line(b, BASSA, 102)
            else:
                bass.line(b, BASSA, 104, 3 if c == "C" else 5)
            scratch(b, 1, c + "9", 76)
            clav.line(b, "-:.5 E4:.25. G4:.25. -:.5 E4:.25. -:.75 D4:.25. E4:.25. -:1", 74, {"E": 0, "A": 5, "C": 8, "D": 10}[c])
            if i in (4, 5, 10, 11, 12, 13):
                strs.line(b, {"A": "E5+G5:3.6", "C": "G5+Bb5:3.6", "D": "A5+C6:3.6"}[c], 66)
        hook = "E5:.5. G5:.5. A5:.5. B5:.5. D6:.9~ B5:.6 A5:.5"
        for r in (0, 32):
            for p, up, v in ((tpt, 0, 92), (ten, -12, 92), (tbn, -24, 84)):
                p.line(o + r, hook, v, up); p.line(o + r + 8, hook, v, up)
                p.line(o + r + 16, "-:1 A5:.25. A5:.25. -:1 C6:.5. A5:.5. -:2.5 A5:.25. C6:.25. D6:.9>", v, up)
        ten.line(o + 4, "-:1 B4:.25 D5:.25 E5:.5~ D5:.25 B4:.25 A4:.5 G4:.25 E4:.75", 96)
        ten.line(o + 12, "-:.5 E5:.5< D5:.25 B4:.25 D5:.5 B4:.25 A4:.25 G4:.25 A4:.25 E4:1~", 98)
        ten.line(o + 24, "G4:.5< A4:.5 B4:.5 D5:1~ B4:.25 A4:.25 G4:1 -:.5 E5:.75< D5:.25 B4:.5 A4:.25 G4:.25 E4:1.4~", 100)
        org.line(o + 36, "-:2 B4+D5+E5:.25. -:.25 B4+D5+E5:1", 82); org.line(o + 44, "-:2 B4+D5+E5:.25. -:.25 B4+D5+E5:1", 82)
        for b, c in ((48, "C9"), (52, "D9")):
            horns(o + b, c, 1.4, 100); horns(o + b + 2.5, c, 0.2, 104)
        horns(o + 56, "E7#9", 0.3, 112); horns(o + 57.5, "E7#9", 0.3, 104)
        ten.line(o + 58, "E5:1.5~< D5:.25 B4:.25 A4:.25 G4:.25 E4:1.4~", 104)
    s.fight(fight)
    return s


# --- 10. Король троллей: коронация. Клавесин и фанфары, и сквозь них всё тот же мостовой джаз --------------------------
def king():
    s = Song(108, 28, 64, hall=1.9, wet=1.2, seed=10)
    d = s.part("drums", 48, drums=True, level=0.55, room=0.25)
    kit = s.part("kit", 16, drums=True, level=0.6, room=0.12)
    timp = s.part("timpani", 47, level=0.55, room=0.3)
    hps = s.part("harpsichord", 6, level=0.6, pan=84, room=0.25)
    tpt = s.part("trumpet", 56, level=1.0, pan=48, room=0.35)
    tpt2 = s.part("trumpet2", 56, level=0.5, pan=74, room=0.35)
    br = s.part("brass", 61, level=0.5, room=0.3)
    horn = s.part("horn", 60, level=0.6, pan=80, room=0.35)
    tuba = s.part("tuba", 58, level=0.55, room=0.2)
    strs = s.part("strings", 48, level=0.4, pan=46, room=0.3)
    org = s.part("organ", 19, level=0.35, room=0.45)
    ch = s.part("choir", 52, level=0.45, room=0.45)
    bari = s.part("bari", 67, level=0.95, room=0.15, fx="growl")

    def pomp(b, name, n=0.8, v=116):
        for p, o in ((tpt, 4), (tpt2, 4), (br, 3), (horn, 3)):
            p.hit(b, name, n, v, o)

    # выход: шествие
    for b, n in ((0, "C2"), (1.5, "C2"), (2, "G1"), (3.5, "G1"), (4, "Ab1"), (5, "G1")):
        timp.note(b, n, 0.8, 116 if b % 2 == 0 else 84); tuba.note(b, n, 0.8, 110)
    d.beatbox(0, 3, 0.25, SNARE="x..xx.oo")
    tpt.line(0, "C5:.75 G4:.25 C5:.5 D5:.5 Eb5:1.5 D5:.5 C5:1 B4:.9", 108); horn.line(0, "Eb4:2 G4:2 Ab4:1 G4:.9", 96)
    # дубина в песок 7, корона 8, ногти 9–10 (клавесин), зевок 11, «иди сюда» 12
    timp.note(7, "C2", 1, 122); accent(d, 7, 112); tuba.note(7, "C2", 0.8, 118)
    hps.line(8, "C6:.125 D6:.125 Eb6:.125 F6:.125 G6:.4", 104); d.note(8, 81, 0.1, 100, exact=True)
    hps.line(9, "Eb5:.25 D5:.25 Eb5:.25 C5:.25 F5:.25 Eb5:.25 D5:.25 C5:.25", 96); hps.line(9, "C3:1 G3:1", 88)
    bari.note(10.75, "G3", 1.1, 112, scoop=6, fall=9, vib=0.5); strs.hit(10.75, "G7", 1, 62, 3)
    for i in range(3):  # манит трижды
        bari.line(12 + i * 0.5, "G2:.2 C3:.25.", 108); kit.note(12 + i * 0.5, SIDE, 0.1, 84)
    d.roll(13, 1, SNARE, 0.125, 34, 112); timp.line(13, " ".join(["G1:.125"] * 8), 92); hps.line(13.5, "G4:.125 B4:.125 D5:.125 F5:.125", 100)
    # имя
    accent(d, 14, 122)
    a, b = "C5:.5 Eb5:.5 G5:.5 Ab5:.5 G5:.5 F5:.45", "Eb5:.5 F5:.5 G5:.5 C6:.5 B5:.5 G5:.5 C6:1.4~"
    for p, up, v in ((tpt, 0, 118), (tpt2, -5, 90), (strs, 0, 100), (bari, -24, 112)):
        if p is tpt2:
            p.line(14, "G4:1.5 C5:1.4", v); p.line(17, "C5:1.5 D5:1.5 E5:1.4", v)
        else:
            p.line(14, a, v, up); p.line(17, b, v, up)
    hps.line(14, " ".join(["C5+Eb5+G5:.25. C5+Eb5+G5:.25."] * 6 + ["C5+Eb5+G5:.25. C5+Eb5+G5:.25."] * 3 + ["B4+D5+G5:.25. B4+D5+G5:.25."] * 3), 84)
    for b0, n in ((14, "C2"), (15, "G1"), (16, "Ab1"), (17, "C2"), (18, "Eb2"), (18.5, "G1"), (19.5, "G1"), (20, "C2")):
        tuba.note(b0, n, 0.6, 114); timp.note(b0, n, 0.6, 108)
    kit.beatbox(14, 3, 0.5, KICK="x.xo", SNARE="..x.", RIDE="xoxo"); ch.hit(14, "Cm", 2.9, 92, 4); ch.hit(17, "Cm", 1.4, 92, 4); ch.hit(18.5, "G7", 1.4, 96, 3); ch.hit(20, "C", 1.8, 100, 4)
    hps.line(21, "C6:.125 B5:.125 G5:.125 F5:.125 Eb5:.125 D5:.125 C5:.5", 100)
    # трон шатается: 23 и 24,5, рёв 26
    for b0, c, n in ((23, "Ab7", "Ab1"), (24.5, "G7b9", "G1")):
        pomp(b0, c, 0.5, 120); accent(d, b0, 122); accent(kit, b0, 116); timp.note(b0, n, 1, 122); tuba.note(b0, n, 0.7, 120)
    bari.line(23.75, "C3:.25 Eb3:.25 Gb3:.25", 110); d.roll(25, 1, SNARE, 0.125, 50, 122); timp.line(25, " ".join(["G1:.125"] * 8), 100)
    accent(d, 26, 127); accent(kit, 26, 124); pomp(26, "Cm", 1.8, 124); org.hit(26, "Cm", 1.8, 112, 3); ch.hit(26, "Cm", 1.8, 118, 4); timp.note(26, "C2", 1.8, 126); tuba.note(26, "C2", 1.8, 122)
    bari.note(26, "C3", 1.6, 122, scoop=4, fall=10, vib=0.6)

    def fight(o):
        prog = "Cm G7 Cm Fm Ab Eb Fm G7 Cm Cm Fm Cm Ab Fm G7 Cm".split()
        lo = {"Cm": ("C2", "G1"), "G7": ("G1", "D2"), "Fm": ("F1", "C2"), "Ab": ("Ab1", "Eb2"), "Eb": ("Eb2", "Bb1")}
        for i, c in enumerate(prog):
            b = o + i * 4
            r, f = lo[c]
            tuba.line(b, "%s:1. %s:.5. %s:.5. %s:1. %s:1." % (r, r, r, f, f), 98)
            kit.beatbox(b, 1, 0.5, KICK="x..xx...", SNARE="..x...x.", RIDE="xoxoxoxo")
            if i % 2 == 0:
                timp.note(b, r, 1, 100)
            if i % 4 == 3:
                d.beatbox(b + 2, 1, 0.25, SNARE="o.ooxoxx")
            k = {"Cm": "C5 G4 Eb5 G4", "G7": "B4 G4 D5 F4", "Fm": "C5 Ab4 F5 Ab4", "Ab": "C5 Ab4 Eb5 Ab4", "Eb": "Bb4 G4 Eb5 G4"}[c].split()
            hps.line(b, " ".join("%s:.25" % n for n in k * 4), 74)
            strs.hit(b, c, 3.7, 58, 3)
        d.note(o, CRASH, 0.1, 96); d.note(o + 32, CRASH, 0.1, 104)
        tpt.line(o, "C5:.5 Eb5:.5 G5:1.5 Ab5:.5 G5:.5 F5:.5 D5:1 F5:.5 D5:.5 B4:1.5~ -:.5 Eb5:.5 F5:.5 G5:1 C6:1~ B5:.5 C6:.5 Ab5:2~ F5:1.5 -:.5", 92)
        tpt.line(o + 16, "Eb5:1.5 F5:.5 Ab5:1 C6:1 Bb5:1.5 G5:.5 Eb5:2~ F5:.5 Ab5:.5 C6:1 Ab5:.5 G5:.5 F5:1 G5:3~ -:1", 94)
        # середина: баритон вспоминает мостовой джаз, медь отвечает
        bari.line(o + 32, "C3:.5 Eb3:.5 F3:.5 F#3:.5 G3:1~ Bb3:.5 G3:.5 F3:.5 Eb3:.5 C3:1.5~> -:1.5 C4:.5< Bb3:.5 Ab3:.5 G3:.5 F3:1 Ab3:1 G3:1 Eb3:.5 C3:1.5~ -:1", 108)
        for b, c in ((34.5, "Cm"), (38, "Cm"), (39, "Cm"), (42.5, "Fm"), (46, "Cm"), (47, "Cm")):
            br.hit(o + b, c, 0.3, 100, 3); horn.hit(o + b, c, 0.3, 96, 3)
        for p, up, v in ((tpt, 0, 100), (horn, -12, 92)):
            p.line(o + 48, "Ab5:1.5 G5:.5 Ab5:1 C6:1 F5:1.5 G5:.5 Ab5:2~ G5:.5 F5:.5 D5:.5 B4:.5 G5:1 B5:1 C6:3~ -:1", v, up)
        ch.hit(o + 48, "Ab", 3.8, 78, 3); ch.hit(o + 52, "Fm", 3.8, 78, 3); ch.hit(o + 56, "G7", 3.8, 84, 3); ch.hit(o + 60, "Cm", 3, 84, 3)
        org.hit(o + 56, "G7", 3.8, 66, 3); org.hit(o + 60, "Cm", 3, 66, 3)
    s.fight(fight)
    return s


# --- Медный робот: заводная ярмарка. Шарманка и туба, поверх лязг железа и тяжёлая гитара ------------------------------
def robot():
    s = Song(120, 28, 64, hall=1.3, seed=7)
    d = s.part("drums", 0, drums=True, level=0.75, room=0.18)
    clank = s.part("clank", 113, level=0.6, pan=84, room=0.45)  # железо о железо
    tick = s.part("tick", 115, level=0.4, pan=44, room=0.2)  # шестерёнки
    tuba = s.part("tuba", 58, level=0.7, room=0.12)
    gt = s.part("guitar", 30, level=0.55, pan=30, room=0.1, fx="amp")
    org = s.part("barrel", 20, level=0.95, pan=70, room=0.35)
    pic = s.part("piccolo", 72, level=0.6, pan=52, room=0.4)
    box = s.part("box", 10, level=0.6, pan=90, room=0.5)
    bone = s.part("bone", 57, level=0.75, pan=50, room=0.3)
    ch = s.part("choir", 52, level=0.4, room=0.45)
    bell = s.part("bell", 14, level=0.55, room=0.6)

    def low(b, text, v=108):
        tuba.line(b, text, v); gt.line(b, text, v)

    # выход: катится шаром, железо громыхает на каждом обороте (оборот — две доли), шарманка раскручивается
    d.roll(0, 7.5, TOMS[3], 0.25, 104, 56)
    for b in range(0, 8, 2):
        tuba.note(b, "G1", 0.7, 112); tuba.note(b + 1, "D2", 0.7, 100); d.note(b, KICK, 0.1, 116); clank.note(b + 1, "G4", 0.5, 104)
    org.line(0, "G4:.5. Bb4:.5. D5:.5. Bb4:.5. G4:.5. Bb4:.5. D5:.5. F#5:.5.", 80)
    org.line(4, "G4:.25 Bb4:.25 D5:.25 Bb4:.25 G4:.25 Bb4:.25 D5:.25 F#5:.25 G5:.25 F#5:.25 F5:.25 E5:.25 Eb5:.25 D5:.25 C#5:.25 C5:.25", 94)
    # качается, как неваляшка, и на 10 выскакивают ноги
    org.line(8, "Bb4:.5~ A4:.5~ Bb4:.25 A4:.25", 84); box.line(8, "D6:.5 C#6:.5 D6:.5", 80)
    accent(d, 10, 116); low(10, "G1:.8>", 118); clank.note(10, "G5", 1, 118, exact=True)
    # руки: пила 11, молот 11,5, шланг 12, ковш 12,5 — лязг и нота выше прежней
    for b, n, c in ((11, "D4", "C6"), (11.5, "F#4", "D6"), (12, "A4", "E6"), (12.5, "C5", "F#6")):
        d.note(b, SNARE, 0.1, 112, exact=True); d.note(b, KICK, 0.1, 108, exact=True); clank.note(b, c, 0.4, 118, exact=True)
        bone.line(b, n + ":.35.", 108); org.line(b, n + ":.4.", 104, 12)
    # копит пар с 13 и на 15 просыпается
    d.roll(13, 2, SHAKER, 0.125, 40, 122); d.roll(13.5, 1.5, SNARE, 0.125, 34, 120); pic.line(13, "D6:.5 Eb6:.5 F6:.5 F#6:.5", 92); low(13, "D2:.5 Eb2:.5 E2:.5 F#2:.5", 104)
    accent(d, 15, 127); low(15, "G1:.9!", 126); clank.note(15, "G5", 1, 124, exact=True); bell.note(15, "G2", 4, 122, exact=True); org.hit(15, "Gm", 0.8, 112, 4); bone.hit(15, "Gm", 0.8, 116, 3)
    # имя на 16: музыкальная шкатулка подмигивает, с 18 он пританцовывает
    box.line(16, "G5:.5 Bb5:.5 D6:.5 G6:.5", 100); clank.note(17, "E6", 0.4, 92, exact=True); org.line(17.5, "D5:.5~", 84)
    hook = "G5:.5. G5:.25 F#5:.25 G5:.5. Bb5:.5. A5:.5. F#5:.5. D5:1~"
    org.line(18, hook, 104); pic.line(18, hook, 84, 12); bone.line(18, "G3:1. D4:1. D4:1. F#4:1>", 100)
    d.beatbox(18, 1, 0.5, KICK="x.x.x.x.", SNARE=".x.x.x.x"); low(18, "G1:.5. G2:.5. D2:.5. G2:.5. A1:.5. F#2:.5. D2:1", 108)
    # с 22 до 24 щурится: свист и дрожь
    d.roll(22, 2, OPEN, 0.125, 116, 60); accent(d, 22, 118); pic.line(22, "D6:1.9~>", 104); low(22, "Eb2:1 D2:1>", 116); ch.hit(22, "Eb", 1.8, 92, 3)
    d.roll(24, 2, SNARE, 0.125, 40, 122); org.line(24, "D5:.25 Eb5:.25 E5:.25 F5:.25 F#5:.25 G5:.25 G#5:.25 A5:.25", 104); low(24, "D2:.5 D2:.5 F#2:.5 A2:.5", 114)
    accent(d, 26, 127); low(26, "G1:1.8!", 126); org.hit(26, "Gm", 1.8, 112, 4); bone.hit(26, "Gm", 1.8, 118, 3); bell.note(26, "G2", 4, 126); clank.note(26, "G5", 1, 124, exact=True)

    def fight(o):
        prog = "Gm Gm D7 Gm Cm Gm D7 D7 Gm Gm D7 Gm Eb Cm D7 Gm".split()
        lo = {"Gm": ("G1", "D2"), "D7": ("D2", "A1"), "Cm": ("C2", "G1"), "Eb": ("Eb2", "Bb1")}
        for i, c in enumerate(prog):  # ум-па: туба на раз, гитара и малый на два
            b = o + i * 4
            r, f = lo[c]
            tuba.line(b, "%s:1. %s:1. %s:1. %s:1." % (r, f, r, f), 104)
            gt.line(b, "%s:.5. %s:.25 %s:.25 %s:.5. %s:.5. %s:.5. %s:.25 %s:.25 %s:1." % (r, r, r, f, r, r, r, r, f), 96)
            for k in (0.5, 1.5, 2.5, 3.5):
                bone.hit(b + k, c, 0.22, 74, 3)
            d.beatbox(b, 1, 0.25, KICK="x...x..ox...x.o.", SNARE="..x...x...x...xo" if i % 4 != 3 else "..x...x.ooxoxxxx", HH="o.x.o.x.o.x.o.x.")
            tick.line(b, "C5:.25 G5:.25 C5:.25 C5:.25 " * 4, 58)
            clank.note(b + 3, "C6" if i % 2 else "G5", 0.4, 88)
        d.note(o, CRASH, 0.1, 104); d.note(o + 32, CRASH2, 0.1, 104)
        tune = "G5:.5. G5:.25 F#5:.25 G5:.5. Bb5:.5. A5:.5. F#5:.5. D5:1 G5:.5. A5:.5. Bb5:.5. D6:.5. C6:1~ Bb5:.5. G5:.5. F#5:.75 G5:.25 A5:.5. C6:.5. Bb5:.5. A5:.5. G5:.5. F#5:.5. G5:2~ D5:1 -:1"
        org.line(o, tune, 100)
        org.line(o + 16, "C5:.5. Eb5:.5. G5:.5. C6:.5. Bb5:1 G5:1 Bb5:.5. A5:.5. G5:.5. D5:.5. G5:2~ F#5:.5. A5:.5. C6:.5. A5:.5. D6:1 C6:1 Bb5:.25 A5:.25 G5:.25 F#5:.25 E5:.25 D5:.25 C5:.25 A4:.25 D5:1. -:1", 98)
        org.line(o + 32, tune, 92); pic.line(o + 32, tune, 84, 12)
        for p, up, v in ((org, 0, 100), (pic, 12, 74)):
            p.line(o + 48, "Eb5:1 G5:1 Bb5:1 G5:1 C6:1 Bb5:.5 Ab5:.5 G5:1 Eb5:1 D5:.5. F#5:.5. A5:.5. C6:.5. Eb6:1 D6:1 G5:.5. D5:.5. Bb4:.5. D5:.5. G5:1.5 -:.5", v, up)
        bone.line(o + 32, "G3:1.5~ D4:.5 Bb3:1 A3:1 G3:1.5~ Bb3:.5 D4:2>", 92)
        box.line(o + 14, "G6:.25 D6:.25 Bb5:.25 D6:.25 G6:.5 -:.5", 84); box.line(o + 30, "D6:.25 F#6:.25 A6:.25 F#6:.25 D6:.5 -:.5", 84)
        for b, c in ((48, "Eb"), (52, "Cm"), (56, "D7"), (60, "Gm")):
            ch.hit(o + b, c, 3.8, 78, 3)
    s.fight(fight)
    return s


# --- 8. Минотавр: греческий танец. Бузуки, бубен и тяжёлая медь ------------------------------------------------------
def maze():
    s = Song(120, 28, 64, hall=1.4, wet=1.1, seed=11)
    d = s.part("drums", 0, drums=True, level=0.5, room=0.2)
    war = s.part("taiko", 116, level=0.75, room=0.3, loose=0.006)
    bass = s.part("bass", 32, level=0.6, room=0.05)
    bz = s.part("bouzouki", 15, level=1.0, pan=74, room=0.22, loose=0.008)
    bz2 = s.part("bouzouki2", 25, level=0.75, pan=90, room=0.22)
    gt = s.part("guitar", 24, level=0.5, pan=40, room=0.15)
    cl = s.part("clarinet", 71, level=0.85, pan=54, room=0.35)
    low = s.part("tuba", 58, level=0.7, room=0.2)
    br = s.part("brass", 61, level=0.7, room=0.35)
    men = s.part("voices", 53, level=0.6, room=0.4)

    def both(b, text, v=100):  # два бузуки в терцию по ладу хиджаз: ре, ми-бемоль, фа-диез, соль, ля, си-бемоль, до
        scale = [N0 + 12 * o for o in range(1, 8) for N0 in (2, 3, 6, 7, 9, 10, 12)]
        bz.line(b, text, v)
        for word in text.split():
            name, tail = word.split(":")
            size = float(tail.rstrip(".~<>!?"))
            if name != "-":
                k = key(name)
                if k in scale:
                    bz2.note(b, scale[scale.index(k) - 2], size * (0.42 if tail.endswith(".") else 0.94), v - 14)
            b += size

    def tremolo(b, name, beats, lo=70, hi=104):
        n = int(beats * 8)
        for i in range(n):
            bz.note(b + i / 8, name, 0.11, lo + (hi - lo) * i / n)

    def dance(b, c, r, f, v=86):  # бас на раз, аккорд на слабую
        for i in range(4):
            bass.note(b + i, r if i % 2 == 0 else f, 0.45, v + 16)
            gt.hit(b + i + 0.5, c, 0.2, v, 3, strum=0.01)

    # выход: топот, рога из глубины лабиринта
    for b in range(6):
        war.note(b, "D2" if b % 2 == 0 else "A1", 0.8, 118 if b % 2 == 0 else 92)
        d.note(b + 0.5, TAMB, 0.1, 60)
    low.line(0, "D2:1.5 Eb2:.5 D2:2~ C2:1 D2:.9>", 112)
    # колено на 8, нюхает; на 10 поднимает голову, на 12 встал
    bz.line(6, "A4:.5 G4:.5 F#4:.5 Eb4:.5", 84)
    war.note(8, "D1", 1.5, 122, exact=True); low.note(8, "D2", 1.8, 104); bz.hit(8, "D", 1.4, 96, 3, strum=0.05)
    for b in (8.75, 9.25):
        d.note(b, SHAKER, 0.1, 74); cl.line(b, "Eb4:.2 D4:.2", 66)
    cl.line(10, "D4:.5 Eb4:.5 F#4:.5 G4:.5 A4:1.6~", 90); men.hit(10, "D5", 1.9, 70, 3)
    accent(d, 12, 112); war.note(12, "D1", 1, 124, exact=True); br.hit(12, "D", 0.8, 108, 3)
    tremolo(12.5, "A4", 1.4)
    # роет копытом на 14 и 15
    for b in (14, 15):
        war.note(b, "D2", 0.5, 120, exact=True); d.note(b, CLAP, 0.1, 96, exact=True); low.note(b, "D2" if b == 14 else "Eb2", 0.6, 116)
    bz.line(14, "D5:.25 C5:.25 Bb4:.25 A4:.25 G4:.25 F#4:.25 Eb4:.25 D4:.25 D4:.25 Eb4:.25 F#4:.25 G4:.25 A4:.25 Bb4:.25 C5:.25 C#5:.25", 100)
    # имя: по ноте на букву
    accent(d, 16)
    both(16, "D5:.5 A4:.5 Bb4:.5 A4:.5 G4:.5 F#4:.5 G4:.5 A4:.5", 114)
    br.line(16, "D4:.5. A3:.5. Bb3:.5. A3:.5. G3:.5. F#3:.5. G3:.5. A3:.5.", 104)
    both(20, "Bb4:.5 A4:.5 G4:.25 F#4:.25 Eb4:.5 D4:1.5", 114); br.line(20, "Bb3:.5. A3:.5. Eb3:1 D3:1.4~", 104)
    dance(16, "D", "D2", "A1", 92); dance(20, "Cm", "C2", "G1", 92)
    d.beatbox(16, 2, 0.5, KICK="x.o.x.o.", CLAP="..x...x.", TAMB="xoxoxoxo")
    cl.line(22.5, "D5:.25 Eb5:.25 D5:.8>", 92)
    d.roll(24, 2, SNARE, 0.25, 40, 118); tremolo(24, "A4", 2, 80, 118); bass.line(24, "A1:.5 A1:.5 Bb1:.5 C2:.5", 112); br.hit(24, "Cm", 1.8, 104, 3)
    accent(d, 26, 126); war.note(26, "D1", 2, 127, exact=True)
    for p, o in ((br, 3), (men, 4), (low, 1), (gt, 3)):
        p.hit(26, "D", 1.8, 122, o)
    both(26, "D5:1.8~", 120)

    def fight(o):
        prog = "D D Cm D D Gm Cm D Gm Gm D D Cm Cm Eb D".split()
        lo = {"D": ("D2", "A1"), "Cm": ("C2", "G1"), "Gm": ("G1", "D2"), "Eb": ("Eb2", "Bb1")}
        for i, c in enumerate(prog):
            b = o + i * 4
            dance(b, c, *lo[c], 80)
            d.beatbox(b, 1, 0.5, KICK="x.o.x.o.", CLAP="..o...o.", TAMB="oxoxoxox" if i >= 8 else "-o-o-o-o")
            war.note(b, "D2", 0.6, 104); war.note(b + 3, "A1", 0.4, 78); war.note(b + 3.5, "A1", 0.4, 88)
            if i % 4 == 3:
                d.roll(b + 3, 1, SNARE, 0.25, 40, 92)
        d.note(o, CRASH, 0.1, 80); d.note(o + 32, CRASH, 0.1, 88)
        both(o, "D4:1 F#4:.5 G4:.5 A4:1.5 Bb4:.5 A4:.5 G4:.5 F#4:.5 G4:.5 A4:2 G4:.5 Eb4:.5 G4:.5 F#4:.5 Eb4:1 C4:1 D4:3 -:1", 92)
        both(o + 16, "D5:1 C5:.5 Bb4:.5 A4:1.5 G4:.5 Bb4:.5 A4:.5 G4:.5 A4:.5 Bb4:2 C5:.5 Bb4:.5 A4:.5 G4:.5 F#4:.5 G4:.5 Eb4:1 D4:3 -:1", 94)
        cl.line(o + 32, "G4:1.5 A4:.5 Bb4:1 D5:1 C5:.5 Bb4:.5 A4:.5 Bb4:.5 G4:2~ F#4:1.5 G4:.5 A4:2~ Bb4:.5 A4:.5 G4:.5 F#4:.5 A4:2~", 92)
        run = "D4:.25 Eb4:.25 F#4:.25 G4:.25 A4:.25 G4:.25 F#4:.25 Eb4:.25"
        for b in (32, 36, 40, 44):
            bz.line(o + b + 2, run, 74)
        both(o + 48, "Eb5:.5 D5:.5 C5:.5 Bb4:.5 C5:1 G4:1 C5:.5 Bb4:.5 A4:.5 G4:.5 A4:1 Eb4:1 G4:.5 F#4:.5 Eb4:.5 F#4:.5 G4:.5 A4:.5 Bb4:.5 C5:.5 D5:1 A4:1 D4:1 -:1", 100)
        low.line(o + 48, "C2:2 G2:2 C2:2 Eb2:2 Eb2:2 G2:2 D2:1 A2:1 D2:1.5 -:.5", 98)
        men.hit(o + 48, "Cm", 7.6, 70, 3); men.hit(o + 56, "Eb", 3.8, 74, 3); men.hit(o + 60, "D", 3, 78, 3)
    s.fight(fight)
    return s


# --- Могильщик: похоронный марш. Глухой колокол, низкие струнные, фагот крадётся, челеста капает холодом ----------------
def grave():
    s = Song(75, 20, 64, hall=1.8, wet=1.3, seed=13)
    d = s.part("drums", 0, drums=True, level=0.5, room=0.3)
    drum = s.part("drum", 116, level=0.7, room=0.4)
    bell = s.part("bell", 14, level=0.95, room=0.6)
    low = s.part("low", 43, level=0.8, room=0.3)
    strs = s.part("strings", 48, level=0.5, room=0.4)
    trem = s.part("trem", 44, level=0.45, room=0.4)
    fag = s.part("fagott", 70, level=1.0, pan=54, room=0.3)
    vla = s.part("viola", 42, level=0.95, pan=74, room=0.4)
    cel = s.part("celesta", 8, level=0.6, pan=90, room=0.5)
    piz = s.part("pizz", 45, level=0.7, pan=42, room=0.3)
    ch = s.part("choir", 52, level=0.5, room=0.5)

    def toll(b, v=112, p="D3"):
        bell.note(b, p, 4, v, exact=True); drum.note(b, "D1", 1.5, v - 6)

    def march(b, c, root, fifth, v=84):  # тяжёлый шаг за гробом: раз, три и две коротких
        low.line(b, "%s:1.6 -:.4 %s:1. %s:.5. %s:.5." % (root, fifth, fifth, root), v + 18)
        piz.hit(b + 1, c, 0.3, v, 3); piz.hit(b + 3, c, 0.3, v - 8, 3)
        drum.note(b, "D2", 0.6, v + 12); drum.note(b + 2, "D2", 0.5, v - 6); drum.note(b + 2.75, "D2", 0.3, v - 22); drum.note(b + 3, "D2", 0.5, v)

    # темнота, колокол; лопата режет песок, рука, фонарь
    toll(0); low.line(0, "D1:3.5~", 84); trem.hit(1.2, "Dm", 3, 46, 4)
    drum.note(2.27, "A1", 0.4, 116); drum.note(2.42, "D1", 0.6, 124); drum.note(3.55, "A1", 0.5, 100); drum.note(3.87, "D1", 1, 120)
    toll(4, 104); cel.line(4.4, "D6:.25 F6:.25 A6:.25 C#7:.25 E7:1.2", 92); strs.hit(4.4, "Dm", 1.6, 52, 3)
    fag.line(5, "D3:.5. Eb3:.5. D3:.5. C#3:.5.", 92)
    ch.hit(6.2, "Bb", 1.6, 70, 3); trem.hit(6.2, "Dm", 1.6, 60, 4)  # лицо
    fag.line(6.5, "F3:.5. E3:.5.", 90); low.line(7.5, "A1:.5 Bb1:.5 C#2:.5 D2:.7", 108)  # встаёт
    toll(8.75, 112); strs.hit(8.75, "Dm", 1, 84, 3)
    for b in (9.0, 9.25, 9.5):  # отряхивается
        d.note(b, SHAKER, 0.1, 78); piz.note(b, "A3", 0.2, 86)
    drum.note(10.02, "D1", 1, 124, exact=True); piz.hit(10.02, "Dm", 0.4, 112, 3); cel.note(10.8, "A6", 0.8, 82)
    cel.line(11.5, "D7:.25 F7:.6", 88)  # свеча
    # имя: меряет лентой, мелодия по слогам
    toll(12, 116); march(12, "Dm", "D2", "A1"); low.line(16, "A1:1. A1:.5. C#2:.5.", 110)
    vla.line(12, "D4:.75 E4:.25 F4:.5 E4:.5 D4:.5 A3:.5 Bb3:.5 C#4:.5", 106); fag.line(12, "D3:.75 E3:.25 F3:.5 E3:.5 D3:.5 A2:.5 Bb2:.5 C#3:.5", 98)
    vla.line(16, "D4:.5 F4:.5 A4:1~", 108); cel.line(14, "A6:.5 -:.5 G6:.5 -:.5 C#7:.5 -:.5 D7:.5", 74)
    d.roll(16.5, 1.5, SNARE, 0.125, 24, 108); trem.hit(16, "A", 2, 78, 4)
    toll(18, 126); accent(d, 18, 118); low.note(18, "D1", 1.6, 124); strs.hit(18, "Dm", 1.5, 116, 3); ch.hit(18, "Dm", 1.5, 112, 4)

    def fight(o):
        prog = [("Dm", "D2", "A1"), ("Dm", "D2", "A1"), ("Gm", "G1", "D2"), ("A", "A1", "E2"), ("Dm", "D2", "A1"), ("Bb", "Bb1", "F2"), ("Gm", "G1", "D2"), ("A", "A1", "E2"),
                ("F", "F1", "C2"), ("C", "C2", "G1"), ("Bb", "Bb1", "F2"), ("Dm", "D2", "A1"), ("Gm", "G1", "D2"), ("Dm", "D2", "A1"), ("A", "A1", "E2"), ("Dm", "D2", "A1")]
        for i, (c, r, f) in enumerate(prog):
            b = o + i * 4
            march(b, c, r, f, 80)
            d.beatbox(b, 1, 0.5, SHAKER="o-o-o-ox", SIDE="..x...x.")
            strs.hit(b, c, 3.8, 48, 3)
            if i % 4 == 0:
                bell.note(b, "D3", 4, 92)
            if i % 4 == 3:
                d.roll(b + 3, 1, SNARE, 0.25, 24, 70)
        fag.line(o, "D3:.75. E3:.25 F3:.5. E3:.5. D3:1 A2:1 F3:.75. G3:.25 A3:.5. G3:.5. F3:1 D3:1 G3:.5. Bb3:.5. A3:.5. G3:.5. F3:1 D3:1 E3:.5. F3:.5. E3:.5. C#3:.5. A2:2~", 96)
        vla.line(o + 16, "D4:1.5 E4:.5 F4:1 A4:1 Bb4:2~ A4:.5 G4:.5 F4:1 G4:1.5 A4:.5 Bb4:1 G4:1 A4:1.5 E4:.5 C#4:2~", 96)
        cel.line(o + 32, "A6:.5 C7:.5 F6:1 A6:.5 G6:.5 F6:1 G6:.5 E6:.5 C6:1 E6:1 G6:1 F6:.5 D6:.5 Bb5:1 D6:1 F6:1 E6:.5 D6:.5 C#6:.5 D6:.5 A5:2", 84)
        vla.line(o + 32, "C4:3~ D4:1 E4:3~ C4:1 D4:3~ F4:1 D4:2 A3:2~", 78)
        vla.line(o + 48, "Bb4:1 A4:.5 G4:.5 D4:2~ F4:1 E4:.5 D4:.5 A3:2~ C#4:.5 D4:.5 E4:.5 G4:.5 F4:1 E4:1 D4:3~ -:1", 100)
        fag.line(o + 48, "G3:.5. D3:.5. Bb2:.5. D3:.5. G3:1. G2:1. F3:.5. D3:.5. A2:.5. D3:.5. F3:1. D3:1. E3:.5. C#3:.5. A2:.5. C#3:.5. E3:1. A2:1. D3:3~ -:1", 90)
        ch.hit(o + 48, "Gm", 3.8, 60, 3); ch.hit(o + 52, "Dm", 3.8, 60, 3); ch.hit(o + 56, "A", 3.8, 64, 3); ch.hit(o + 60, "Dm", 3, 60, 3)
    s.fight(fight)
    return s


# --- Ходячий город: марш огромных шагов. Часы на башне, орган, туманный горн маяка и колокола ---------------------------
def city():
    s = Song(90, 28, 64, hall=2.0, wet=1.25, seed=9)
    d = s.part("drums", 0, drums=True, level=0.75, room=0.22)
    toms = s.part("steps", 116, level=0.9, room=0.35)
    tick = s.part("tick", 115, level=0.35, pan=84, room=0.3)  # часы на башне
    clank = s.part("clank", 113, level=0.4, pan=40, room=0.4)
    box = s.part("box", 10, level=0.7, pan=78, room=0.6)  # огни городка
    org = s.part("organ", 19, level=0.6, room=0.45)
    tuba = s.part("tuba", 58, level=0.8, room=0.2)
    horn = s.part("horn", 60, level=0.8, pan=50, room=0.45)
    brass = s.part("brass", 61, level=0.65, pan=76, room=0.35)
    bass = s.part("bass", 43, level=0.7, room=0.12)
    st = s.part("strings", 48, level=0.5, pan=44, room=0.35)
    ch = s.part("choir", 52, level=0.45, room=0.5)
    bell = s.part("bell", 14, level=0.7, room=0.7)

    # выход, доли 0–11: темнота, шаг на каждую долю, над шагами музыкальная шкатулка спящего городка
    for b in range(11):
        toms.note(b, "D2" if b % 2 == 0 else "A1", 0.9, 84 + 3 * b, exact=True)
        d.note(b, KICK, 0.1, 78 + 3 * b, exact=True)
        tick.line(b + 0.5, "C5:.25 -:.25", 50 + b)
    box.line(0, "D5:.5 A5:.5 F5:.5 A5:.5 D6:.5 A5:.5 F5:.5 E5:.5 Bb4:.5 F5:.5 D5:.5 F5:.5 Bb5:.5 A5:.5 G5:.5 F5:.5 "
                "G4:.5 D5:.5 Bb4:.5 D5:.5 C#5:.5 E5:.5", 76)
    tuba.line(4, "D2:4~ G1:2~ A1:1~", 84)
    st.hit(8, "Gm", 2, 56, 3); st.hit(10, "A7", 1, 64, 3)
    # 12: вспыхивает маяк, туманный горн; луч ищет игрока, на 16 находит
    bell.note(12, "D5", 4, 112, exact=True); tuba.line(12, "D2:3.5~", 118); horn.line(12, "D3:3.5~", 104); ch.hit(12, "Dm", 3.5, 66, 3)
    tick.line(12, "C5:.5 G5:.5 " * 4, 70); st.line(13, "D4:.5 E4:.5 F4:.5 G4:.5 G#4:.5 A4:.5", 78)
    accent(d, 16, 108); st.line(16, "A4:.25 A4:.25 A4:.25 A4:.25", 104); d.roll(16, 1, SNARE, 0.125, 40, 118)
    # 17: кулак о кулак; 18–22: имя, орган во весь голос
    accent(d, 17, 126); clank.note(17, "D5", 1, 126, exact=True); bell.note(17, "D4", 4, 118, exact=True)
    for p, up, v in ((org, 0, 108), (brass, -12, 96)):
        p.line(18, "D5:1 F5:.5 E5:.5 D5:1 A4:1~", v, up)
    org.hit(18, "Dm", 2, 84, 3); org.hit(20, "Bb", 1, 84, 3); org.hit(21, "A7", 1, 88, 3)
    tuba.line(18, "D2:1. D2:1. Bb1:1. A1:1.", 112); d.beatbox(18, 1, 0.5, KICK="x.x.x.x.", SNARE="..x...xo", TAMB=".x.x.x.x")
    d.roll(22, 2, SNARE, 0.125, 36, 122); tuba.line(22, "A1:.5 Bb1:.5 C#2:.5 E2:.5", 112); org.line(22, "A4:.25 Bb4:.25 C#5:.25 D5:.25 E5:.25 F5:.25 G5:.25 G#5:.25", 102)
    accent(d, 24, 127); org.hit(24, "Dm", 3, 118, 3); brass.hit(24, "Dm", 2.6, 116, 3); tuba.line(24, "D1:3~", 122); bell.note(24, "D4", 4, 124); ch.hit(24, "Dm", 3, 90, 3)
    d.roll(27, 1, TOMS[2], 0.125, 70, 120)

    def fight(o):
        prog = "Dm Dm Bb A7 Dm Gm A7 Dm Dm Bb Gm A7 Bb Gm A7 Dm".split()
        lo = {"Dm": ("D2", "A1"), "Bb": ("Bb1", "F1"), "A7": ("A1", "E2"), "Gm": ("G1", "D2")}
        for i, c in enumerate(prog):
            b = o + i * 4
            r, f = lo[c]
            tuba.line(b, "%s:1. %s:1. %s:1. %s:1." % (r, r, f, r), 106)  # шаги
            bass.line(b, "%s:.25. %s:.25. %s:.5. " % (r, r, f) * 4, 96)
            st.line(b, " ".join("%s:.25." % n for n in {"Dm": "D4 F4 A4 F4", "Bb": "D4 F4 Bb4 F4", "A7": "C#4 E4 A4 E4", "Gm": "D4 G4 Bb4 G4"}[c].split() * 4), 74)
            d.beatbox(b, 1, 0.25, KICK="x..ox...x..ox.o.", SNARE="....x.......x..o" if i % 4 != 3 else "....x...x.xoxxxx", HH="x.o.x.o.x.o.x.o.")
            tick.line(b, "C5:.5 G5:.5 " * 4, 52); clank.note(b + 2, "A4" if i % 2 else "D5", 0.5, 84)
            toms.note(b, "D2", 0.9, 108); toms.note(b + 2, "A1", 0.9, 96)
        for k in (0, 32):
            d.note(o + k, CRASH, 0.1, 106); bell.note(o + k, "D4", 4, 104)
        a = "D5:1. F5:.5 E5:.5 D5:1. A4:1 D5:.5 E5:.5 F5:1 G5:.5 F5:.5 E5:1 F5:.5 E5:.5 D5:1 Bb4:1 C#5:1.5 E5:.5 A4:1~ -:1"
        z = "D5:1. F5:.5 E5:.5 D5:1. A5:1 G5:1 F5:.5 E5:.5 G5:1 Bb5:1 A5:.5 G5:.5 F5:.5 E5:.5 C#5:1 E5:1 D5:2~ -:2"
        org.line(o, a, 102); org.line(o + 16, z, 104); brass.line(o + 16, z, 84, -12)
        # середина: городок под куполом, шкатулка и хор, потом снова марш
        box.line(o + 32, "D6:.5 A5:.5 F5:.5 A5:.5 D6:.5 A5:.5 F5:.5 E5:.5 F5:.5 D5:.5 Bb4:.5 D5:.5 F5:.5 Bb5:.5 A5:.5 F5:.5 "
                         "G5:.5 D5:.5 Bb4:.5 D5:.5 G5:.5 Bb5:.5 A5:.5 G5:.5 E5:.5 C#5:.5 A4:.5 C#5:.5 E5:.5 G5:.5 F5:.5 E5:.5", 88)
        horn.line(o + 32, "D4:3~ A3:1 Bb3:3~ F3:1 G3:3~ Bb3:1 A3:4~", 92)
        for b, c in ((32, "Dm"), (36, "Bb"), (40, "Gm"), (44, "A7")):
            ch.hit(o + b, c, 3.8, 74, 3)
        end = "F5:1 D5:.5 F5:.5 Bb5:1.5 A5:.5 G5:1 D5:.5 G5:.5 Bb5:1.5 G5:.5 A5:.5 G5:.5 F5:.5 E5:.5 C#5:1 E5:1 D5:2~ A4:1 -:1"
        for p, up, v in ((org, 0, 106), (brass, -12, 92)):
            p.line(o + 48, end, v, up)
    s.fight(fight)
    return s


# --- Паладин тьмы: гимн света ломается в похоронный орган. 100 ударов ------------------------------------------------
def fallen():
    s = Song(100, 28, 64, hall=2.6, wet=1.5, seed=19)
    org = s.part("organ", 19, level=0.95, room=0.6)
    ped = s.part("pedal", 19, level=0.7, room=0.45)
    ch = s.part("choir", 52, level=0.8, room=0.6)
    st = s.part("strings", 48, level=0.55, pan=48, room=0.5)
    hrn = s.part("horns", 60, level=0.7, pan=76, room=0.5)
    br = s.part("brass", 57, level=0.7, pan=80, room=0.4)
    bell = s.part("bells", 14, level=0.7, room=0.6)
    harp = s.part("harp", 46, level=0.55, pan=84, room=0.5)
    tim = s.part("timpani", 47, level=0.8, room=0.4)
    d = s.part("drums", 0, drums=True, level=0.55, room=0.25)

    # свет: шаги по две доли, гимн в ре мажоре
    ch.line(0, "D4+F#4+A4:2 E4+A4+C#5:2 F#4+B4+D5:2 G4+B4+D5:1 A4+C#5+E5:1", 84)
    st.line(0, "D3+A3+D4:2 A2+E3+C#4:2 B2+F#3+D4:2 G2+D3+B3:1 A2+E3+C#4:1", 74)
    hrn.line(0, "F#4:1.5 A4:.5 E4:1 A4:1 D5:1.5 C#5:.5 B4:1 C#5:1", 86)
    for b in range(0, 8, 2):
        tim.note(b, "D2" if b % 4 == 0 else "A2", 1, 78)
        for i, n in enumerate(("D5", "F#5", "A5", "D6")):
            harp.note(b + i * 0.25, n, 1, 66)
    # молот к небу: всё тянется вверх
    ch.line(8, "F#4+A4+D5+F#5:4", 104)
    st.line(8, "D3+A3+D4+F#4:3.95", 92)
    hrn.line(8, "D5:1 F#5:2.95~", 100)
    br.line(8, "D4+F#4+A4:3.95", 90)
    bell.note(8, "D5", 3, 104, exact=True); bell.note(10, "A5", 2, 84)
    d.roll(10, 2, CRASH, 0.25, 20, 70)
    tim.line(10, "D2:.25 D2:.25 D2:.25 D2:.25 D2:.25 D2:.25 D2:.25 D2:.25", 88)
    # 12: солнце гаснет, хор обрывается, остаётся низкий орган
    accent(d, 12, 124); tim.note(12, "D2", 2, 126, exact=True)
    org.hit(12, [38, 39, 45, 50, 51], 3.2, 112, exact=True); ped.note(12, "D1", 5, 120, exact=True)
    for i, n in enumerate(("A6", "F6", "Eb6", "C#6", "A5", "F5", "Eb5", "C#5", "A4", "F4", "Eb4", "D4")):
        harp.note(12.15 + i * 0.14, n, 0.8, 92 - i * 3)
    ch.line(13.5, "D3+Eb3:2.4?", 70)
    for b, v in ((14, 80), (14.4, 58), (15, 88), (15.4, 62), (16, 96), (16.4, 70)):
        tim.note(b, "D2", 0.5, v)
    # 17: поднял голову
    org.hit(17, [38, 45, 50, 53, 57], 0.6, 116, exact=True); ped.note(17, "D1", 0.6, 118, exact=True); bell.note(17, "D4", 4, 112, exact=True)
    # имя: тема органа, буква на треть доли; на 20–23 тяжёлые шаги
    org.line(17.67, "D5:.33 E5:.33 F5:.67 E5:.33 D5:.33 A4:.34 Bb4:.67 A4:.33 G4:.33 F4:.34 E4:.33 F4:.33 A4:1.67~ C#5:1", 104)
    ch.line(17.67, "D3+A3+D4+F4:2.33 Bb2+F3+Bb3+D4:1 G2+D3+G3+Bb3:1 A2+E3+A3+C#4:2", 92)
    ped.line(17.67, "D2:2.33 Bb1:1 G1:1 A1:2", 104)
    for b in range(20, 24):
        tim.note(b, "D2" if b < 23 else "A2", 1, 118); d.note(b, KICK, 0.1, 112); d.note(b, TOMS[3], 0.1, 104)
    # 24–26: замах, 26 — удар
    st.line(24, "A3+C#4:.5 Bb3+D4:.5 C#4+E4:.5 D4+F4:.47", 100)
    d.roll(24, 2, SNARE, 0.125, 24, 112); tim.line(24, "A2:.25 A2:.25 A2:.25 A2:.25 A2:.25 A2:.25 A2:.25 A2:.25", 96)
    accent(d, 26); tim.note(26, "D2", 2, 127, exact=True); bell.note(26, "D4", 3, 118, exact=True)
    org.hit(26, [38, 45, 50, 53, 57, 62], 1.5, 122, exact=True); ped.note(26, "D1", 1.8, 122, exact=True); ch.line(26, "D4+F4+A4+D5:1.6", 108)
    d.beatbox(27.5, 1, 0.125, SNARE="ooxx")

    # бой: органная токката, хор отвечает, медь ведёт вторую половину
    def fight(o):
        prog = ["Dm", "Bb", "Gm", "A"] * 2 + ["Bb", "C", "Dm", "Dm", "Gm", "Dm", "A", "A"]
        low = {"Dm": "D2", "Bb": "Bb1", "Gm": "G1", "A": "A1", "C": "C2"}
        run = {"Dm": "D5 A4 F4 A4 E5 A4 F5 A4", "Bb": "D5 Bb4 F4 Bb4 F5 Bb4 D5 Bb4", "Gm": "D5 Bb4 G4 Bb4 Eb5 Bb4 D5 Bb4",
               "A": "C#5 A4 E4 A4 E5 A4 G5 A4", "C": "E5 C5 G4 C5 G5 C5 E5 C5"}
        chant = {"Dm": "D4+F4+A4", "Bb": "D4+F4+Bb4", "Gm": "D4+G4+Bb4", "A": "C#4+E4+A4", "C": "E4+G4+C5"}
        for i, c in enumerate(prog):
            b, big = o + i * 4, i >= 8
            org.line(b, " ".join(n + ":.25" for n in run[c].split() * 2), 88 if big else 98)
            for x, l in ((0, 0.9), (1.5, 0.4), (2, 0.9), (3.5, 0.4)):
                ped.note(b + x, low[c], l, 108)
            ch.line(b, chant[c] + (":3.8" if big else ":.75 -:.75 " + chant[c] + ":.4 -:.1 " + chant[c] + ":1.6"), 92)
            st.line(b, " ".join([chant[c] + ":.5."] * 8), 70)
            tim.note(b, low[c], 1, 108); tim.note(b + 2.5, low[c], 0.5, 84)
            d.beatbox(b, 1, 0.25, KICK="x.....x.x..o....", SNARE="....x.......x..o", HH="o-o-o-o-o-o-o-o-")
            if i % 4 == 0:
                d.note(b, CRASH, 0.1, 104); bell.note(b, "D4" if c == "Dm" else "Bb4", 3, 96)
        tune = "D5:1.5 E5:.5 F5:1 D5:1 E5:1.5 F5:.5 G5:1 E5:1 F5:1.5 E5:.5 D5:1 A4:1 D5:3~ -:1 Bb4:1.5 A4:.5 G4:1 Bb4:1 A4:2 F4:2 E4:1 G4:1 A4:1 C#5:1 E5:3~ -:1"
        br.line(o + 32, tune, 100); hrn.line(o + 32, tune, 88, -12)
        hrn.line(o + 14, "A3:.5 C#4:.5 E4:1>", 100); hrn.line(o + 30, "A3:.5 C#4:.5 E4:1>", 104)
        d.roll(o + 30, 2, SNARE, 0.25, 40, 104); d.roll(o + 62, 2, SNARE, 0.25, 40, 112)

    s.fight(fight)
    # рассвет: ворота ещё закрыты, хор уже звучит. 31/3 доли = 6,2 с, столько игра показывает до выхода (TrialBosses.START)
    lead = 31 / 3
    for p in s.parts.values():
        p.ev = [(b + lead if b > 0 or m.type.startswith("note") else b, i, m) for b, i, m in p.ev]
    s.loop += lead; s.beats += lead; s.samples = int(s.beats * s.beat * SR)
    a = lead - 10
    ch.line(a, "D4+A4:4 D4+G4+B4:2 E4+A4+C#5:3.9", 66)
    st.line(a, "D3+A3:4 G3+B3:2 A2+E3+A3:3.9", 56)
    hrn.line(a + 6, "A3:1 C#4:1 E4:1.9", 78)
    bell.note(a, "D5", 3, 78); bell.note(a + 4, "B4", 3, 74)
    for i in range(16):
        harp.note(a + 6 + i * 0.25, ("A4", "C#5", "E5", "A5")[i % 4], 0.8, 50 + i * 2)
    tim.line(a + 8, " ".join(["A2:.25"] * 8), 62); d.roll(a + 8, 2, CRASH, 0.25, 14, 62)
    return s


THEMES = {"fallen": fallen, "wolf": wolf, "pair": pair, "boar": boar, "pack": pack, "golem": golem, "troll": troll, "boars": boars, "council": council, "funk": funk, "king": king, "robot": robot, "maze": maze, "city": city, "grave": grave}

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name in sys.argv[2:] or THEMES:
        print(name)
        THEMES[name]().render(os.path.join(out, name + ".ogg"))
