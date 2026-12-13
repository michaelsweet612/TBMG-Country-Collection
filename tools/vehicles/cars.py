"""Passenger cars: Crown Victoria, Charger, Lamborghini, Explorer, sedan, pickups."""
import math
import numpy as np
from meshlib import *
from carbody import *
from parts import *


# ---------------------------------------------------------------- Focus Crown Victoria
def crown(key, police=True, parking=False, skins=None, taxi=False, detective=False):
    v = Vehicle(key, skins or [WHITE])
    m = v.m
    b = Body(m, v.paint, -108, 106,
             w=[(-108, 35), (-101, 39.5), (-72, 40.6), (0, 40), (72, 40.6), (97, 39), (106, 34.5)],
             zb=[(-108, 18), (-96, 13), (-80, 11.5), (80, 11.5), (96, 12.5), (106, 15.5)],
             zs=[(-108, 36.5), (-101, 40.5), (-74, 41.8), (-50, 41.2), (0, 40), (36, 39.4), (70, 38), (92, 36), (101, 34), (106, 30)],
             zm=[(-108, 27), (0, 27), (106, 25)], crown=1.5, wt=2.1, arches=[(-61, 19.6), (65, 19.6)], wz=16.5,
             gh=dict(rb=-60, rt=-35, ft=10, fb=38, zr=57.6, wr=29.5, black=[(-12, -8)],
                     windows=[[(32.5, 42.6), (12, 54.6), (-7.5, 55.2), (-7.5, 41.8)],
                              [(-12.5, 41.9), (-12.5, 55.2), (-30, 55.0), (-39, 52), (-43.5, 42.6)],
                              [(-46.5, 43.4), (-42.5, 50.8), (-49.5, 44)]])).build()
    interior(m, 30, 40, 39, -12)
    steering(v, -15, 19, 36.5)
    v.seat = (-15, -13, 17)
    seams(b, [(34, 40), (-10, 41), (-47, 40)])
    b.line([(34, 16), (-44, 16)], r=0.28)
    handles(b, [-5, -40], 36.6, BLACK if police or detective else CHROME)
    mirrors(m, b.side_x(33, 41), 33, 41.5, v.paint)
    # face: chrome grille with a blue oval, wide lamps with amber corners
    grille(m, 105.6, 29.5, 11, 4.2, bars=3)
    m.box((0, 107.0, 29.5), (3.0, 0.4, 1.5), C((20, 60, 150)), bevel=0.4)
    lamps(m, [(23.5, 105.2, 30.6), (-23.5, 105.2, 30.6)], (8.0, 1.0, 3.0), LAMP_W)
    lamps(m, [(32.6, 103.6, 30.4), (-32.6, 103.6, 30.4)], (2.2, 1.3, 2.6), LAMP_A, False)
    bumper(m, 104.6, 20.5, 37.5, 4.6, 3.4, v.paint)
    m.box((0, 108.2, 17.6), (18, 0.6, 2.0), C(BLACK), bevel=0.5)
    # tail: wide red lamps either side of the plate
    lamps(m, [(27, -108.2, 33.5), (-27, -108.2, 33.5)], (8.5, 0.9, 3.8), LAMP_R)
    lamps(m, [(16.5, -108.3, 33.5), (-16.5, -108.3, 33.5)], (2.0, 0.8, 3.6), LAMP_W, False)
    bumper(m, -106.6, 20.5, 38, 4.8, 3.4, v.paint)
    plate(v, -109.0, 30.5)
    m.tube([(-13, -109, 38), (13, -109, 38)], 0.6, C(CHROME, shiny=True))
    style = "cop"          # every Crown Vic (patrol, civilian, taxi) rides on black steelies
    for y, fr in ((65, True), (-61, False)):
        v.wheel(34.4, y, 16.5, 16.5, 4.6, style, fr)
    v.head = [(23.5, 107, 30.6), (-23.5, 107, 30.6)]
    v.tail = [(27, -110, 33.5), (-27, -110, 33.5)]
    v.turnf = [(33, 106, 30.4), (-33, 106, 30.4)]
    v.turnr = [(33, -109, 33.5), (-33, -109, 33.5)]
    v.rev = [(16.5, -110, 33.5), (-16.5, -110, 33.5)]
    car_phys(v, -108, 106, 40, 41, (-58, -35, 10, 37), 57, 28)
    if detective:
        unmarked(v, b)
        return v
    if not police and not taxi:
        return v
    black = C((18, 19, 22))
    if taxi:
        return taxi_livery(v, b)
    b.band(C(ROYAL), -104, 93, 34.7, 37.9)
    b.band(C(ROYAL), -44, 46, 19.2, 21.6)
    police_text(v, b, 0, -28, 22.5, 28.3, sh=15.5, mh=9.8)
    b.decal(v.txt("police", ["POLICE"], ROYAL, "black", size=80), 37, 31.0, 3.4, maxw=11)
    b.decal(v.txt("tbmg", ["TBMG"], ROYAL, "black", size=80), -87, 29, 3.6)
    pushbar(m, 108, 17, 13, 36, 33)
    for s in (1, -1):   # A-pillar spotlights
        x = b.side_x(35, 43)
        m.tube([(s*(x+1), 35, 42), (s*(x+4), 34, 45.5)], 0.6, black)
        m.cyl((s*(x+4), 32.6, 46.2), (s*(x+4), 36.0, 46.2), 2.7, black)
    antenna(m, -20, -66, b.top_z(-66, 20), 30)
    antenna(m, 18, -80, b.top_z(-80, 18), 22)
    lc, rc = (BLUE_LAMP, AMBER_LAMP) if parking else (BLUE_LAMP, RED_LAMP)
    v.lights(-14, b.top_z(-14, 0)+2.2, 24, lc, rc)
    v.grille_strobes(113, 30, 14, lc, rc)
    if parking:
        b.decal(v.txt("park", ["PARKING ENFORCEMENT"], ROYAL, "bold", size=80), -10, 19.0, 3.4)
    return v


def unmarked(v, b):
    """The detective's car: the cop car with no words or stripes. Push bar, one spotlight, a light on the dash."""
    m = v.m
    black = C((18, 19, 22))
    pushbar(m, 108, 17, 13, 36, 33)
    x = b.side_x(35, 43)                                            # spotlight on the driver's pillar
    m.tube([(-(x+1), 35, 42), (-(x+4), 34, 45.5)], 0.6, black)
    m.cyl((-(x+4), 32.6, 46.2), (-(x+4), 36.0, 46.2), 2.7, black)
    m.cyl((-(x+4), 36.0, 46.2), (-(x+4), 36.4, 46.2), 2.2, C(LAMP_W, glow=True))
    # the dash light, behind the windscreen
    m.box((0, 31.5, 40.6), (7.6, 1.2, 1.2), black, bevel=0.4)
    for s, col in ((-1, BLUE_LAMP), (1, RED_LAMP)):
        m.box((s*3.8, 31.9, 42.4), (3.2, 1.0, 0.8), C(col, glow=True), bevel=0.4)
    v.strobes += [dict(p=(-3.8, 33.2, 42.4), c=BLUE_LAMP, ph=1), dict(p=(3.8, 33.2, 42.4), c=RED_LAMP, ph=2)]


def taxi_livery(v, b):
    """Yellow cab: checker stripe, door lettering and the roof sign (lit while for hire)."""
    m = v.m
    black, white = C((18, 19, 22)), C(WHITE)
    for i, ya in enumerate(range(-100, 90, 4)):
        for row, z0 in enumerate((33.6, 36.2)):
            b.band(black if (i + row) % 2 == 0 else white, ya, ya+4, z0, z0+2.6, top=38.8)
    b.decal(v.txt("taxi", ["TAXI"], BLACK, "black", size=190), 8, 26.5, 11)
    b.decal(v.txt("cab", ["TBMG CAB CO.", "555 - TAXI"], BLACK, "bold", size=72), -27, 26.5, 8.6, maxw=27)
    b.decal(v.txt("num", ["07"], BLACK, "black", size=120), -88, 28, 6)

    under, skirt = roof_mount(m, -14, b.top_z(-14, 0), 13.0, 5.0)
    v.bars = [Mesh(), Mesh(), Mesh()]
    label = v.txt("sign", ["TAXI"], BLACK, "black", size=150)
    for k, bm in enumerate(v.bars):
        face = C((255, 226, 90), glow=True) if k else C((150, 128, 60))
        skirt(bm, black)
        bm.box((0, -14, under+0.9), (13.2, 5.0, 0.9), black, bevel=0.5)
        bm.box((0, -14, under+6.0), (11.0, 3.2, 4.4), face, bevel=1.6)
        flat_decal(bm, label, (0, -10.55, under+6.0), 17, "front")
        flat_decal(bm, label, (0, -17.45, under+6.0), 17, "back")
    antenna(m, 0, -72, b.top_z(-72, 0), 18)
    return v


def top_stripe(b, mat, x0, x1, ya, yb, off=0.35):
    """A stripe lying on the hood / roof / deck."""
    b.m.new_group()
    ys = b.stations(ya, yb, 2.5)
    for y1, y2 in zip(ys, ys[1:]):
        b.m.quad((x0, y1, b.top_z(y1, x0)+off), (x1, y1, b.top_z(y1, x1)+off), (x1, y2, b.top_z(y2, x1)+off), (x0, y2, b.top_z(y2, x0)+off), mat)


# ---------------------------------------------------------------- Dodge Charger widebody
def charger(key, police=True, skins=None):
    v = Vehicle(key, skins or [PINK])
    m = v.m
    b = Body(m, v.paint, -104, 106,
             w=[(-104, 36), (-95, 41), (-64, 43.8), (-36, 41.4), (-4, 39.6), (32, 40.2), (66, 43.6), (88, 41.6), (99, 38), (106, 32)],
             zb=[(-104, 19), (-94, 13.5), (-80, 11), (86, 10.5), (99, 11), (106, 13)],
             zs=[(-104, 39), (-96, 42.6), (-66, 43.6), (-30, 40.8), (10, 39), (40, 38.2), (68, 36.4), (90, 32.4), (100, 29), (106, 24.5)],
             zm=[(-104, 27), (-64, 30), (0, 25), (66, 28), (106, 20)], crown=1.0, wt=2.6,
             arches=[(-62, 20.4), (66, 20.4)], wz=17, flare=(v.paint, 1.2), rocker=C(BLACK),
             gh=dict(rb=-72, rt=-29, ft=3, fb=40, zr=55.4, wr=28, black=[(-13.5, -9.5)],
                     windows=[[(34, 41), (8, 52.2), (-9, 53), (-9.5, 40.8)],
                              [(-13.5, 40.9), (-13.5, 53), (-29, 52.6), (-44, 49.4), (-52, 43.2)]])).build()
    interior(m, 31, 39, 39, -12)
    steering(v, -15, 20, 35.5)
    v.seat = (-15, -13, 15)
    black = C((16, 17, 20))
    seams(b, [(36, 39), (-11, 40), (-50, 41)])
    handles(b, [-4, -40], 36.4, (210, 130, 170) if police else STEEL)
    mirrors(m, b.side_x(34, 41), 34, 41, v.paint)
    # nose: full-width black mouth, slim smoked headlights, splitter, hood scoop
    grille(m, 105.4, 21.6, 25, 5.2, frame=None, bars=4, depth=1.2)
    m.box((0, 104.6, 29.2), (27, 1.0, 1.9), black, bevel=0.8)
    lamps(m, [(21, 105.8, 29.3), (-21, 105.8, 29.3)], (6.4, 0.5, 0.8), LAMP_W, False)
    m.box((0, 104.2, 12.6), (35, 4.4, 1.2), black, bevel=0.8)
    for s in (1, -1):
        m.box((s*31, 103.0, 19), (3.6, 1.6, 4.6), black, bevel=1.2, yaw=-s*20)
    m.box((0, 68, b.top_z(68, 0)+0.3), (10, 11, 1.4), v.paint, bevel=1.3)
    m.box((0, 79.2, b.top_z(68, 0)+0.5), (8.4, 0.5, 0.9), black, bevel=0.4)
    crease = C((200, 110, 156) if police else (20, 20, 22))
    for s in (1, -1):
        b.line([(90, b.zs(90)+0.1), (48, b.zs(48)+0.1)], crease, r=0.5, sides=(s,))
    # tail: one full-width red bar, ducktail spoiler, diffuser
    m.box((0, -104.3, 36.2), (32, 0.9, 2.9), black, bevel=0.8)
    lamps(m, [(0, -105.0, 36.2)], (30, 0.6, 1.25), LAMP_R, False)
    m.box((0, -101.6, 43.6), (34, 3.4, 0.9), black if not police else v.paint, bevel=0.8, pitch=-8)
    m.box((0, -103.8, 18.6), (30, 2.2, 5.0), black, bevel=1.4)
    for s in (1, -1):
        m.cyl((s*19, -108, 17), (s*19, -103, 17), 2.6, C(CHROME, shiny=True))
    plate(v, -105.0, 28.4)
    for y, fr in ((66, True), (-62, False)):
        v.wheel(36.4, y, 17, 17, 5.6, "sport", fr)
    v.head = [(21, 107.5, 29.3), (-21, 107.5, 29.3)]
    v.tail = [(24, -107, 36.2), (-24, -107, 36.2)]
    v.turnf = [(33, 103, 28), (-33, 103, 28)]
    v.turnr = [(31, -106, 36.2), (-31, -106, 36.2)]
    v.rev = [(10, -106, 33), (-10, -106, 33)]
    car_phys(v, -104, 106, 41, 40, (-68, -29, 3, 38), 55, 27)
    if key == "suspect":   # getaway muscle car: twin black stripes
        for x0, x1 in ((3, 9), (-9, -3)):
            top_stripe(b, C((14, 14, 16)), x0, x1, 41.5, 66)
            top_stripe(b, C((14, 14, 16)), x0, x1, 80, 104.5)
            top_stripe(b, C((14, 14, 16)), x0, x1, -27, 1.5)
            top_stripe(b, C((14, 14, 16)), x0, x1, -99, -75)
    if not police:
        return v

    def stripe(y):
        return 34.6 + max(0, (-y-30))*0.075 - max(0, y-50)*0.07

    b.band(C(ROYAL), -101, 90, lambda y: stripe(y), lambda y: stripe(y)+3.0)
    b.band(C(GOLD), -101, 90, lambda y: stripe(y)-1.4, lambda y: stripe(y)-0.5, top=lambda y: stripe(y)+3.0)
    b.band(C(ROYAL), -44, 46, 17.6, 19.8)
    police_text(v, b, 2, -30, 27, 27.0, motto=("CONTAIN", "PROSECUTION", "RESISTING"), sh=17.5, mh=10.6)
    b.decal(v.txt("police", ["POLICE"], ROYAL, "black", size=80), 40, 31.4, 3.2, maxw=12)
    b.decal(v.badge(), -82, 40, 6, off=0.6)
    pushbar(m, 109.5, 16.5, 12, 33, 32)
    for s in (1, -1):
        x = b.side_x(36, 43)
        m.cyl((s*(x+3), 33.6, 45), (s*(x+3), 37.0, 45), 2.6, black)
    antenna(m, 0, -62, b.top_z(-62, 0), 9)
    v.lights(-15, b.top_z(-15, 0)+2.0, 23, BLUE_LAMP, RED_LAMP)
    v.grille_strobes(114, 28, 14, BLUE_LAMP, RED_LAMP)
    return v


# ---------------------------------------------------------------- Lamborghini interceptor
def lambo():
    v = Vehicle("interceptor", [(240, 242, 248)])
    m = v.m
    b = Body(m, v.paint, -104, 104,
             w=[(-104, 37), (-94, 42.6), (-62, 45), (-34, 41), (-2, 39), (38, 39.5), (66, 42.6), (86, 40), (97, 34), (104, 26)],
             zb=[(-104, 17), (-90, 11), (-76, 9), (84, 8.5), (98, 9), (104, 10.5)],
             zs=[(-104, 35), (-94, 38.5), (-64, 39), (-30, 35.5), (10, 32), (44, 32.4), (66, 34), (84, 27), (96, 19.5), (104, 14.5)],
             zm=[(-104, 25), (-62, 29), (0, 21), (66, 24), (104, 11.5)], crown=0.8, wt=3.0,
             arches=[(-64, 18.2), (66, 18.2)], wz=15.5, flare=(C((16, 17, 20)), 0.9), rocker=C(BLACK),
             gh=dict(rb=-62, rt=-22, ft=-3, fb=46, zr=46.2, wr=23, black=[(-22, -19)],
                     windows=[[(38, 32), (4, 43.4), (-17, 43.6), (-30, 36.6), (-12, 33)]])).build()
    interior(m, 36, 31, 37, -10, rear=False, floor=10)
    steering(v, -15, 24, 27.5)
    v.seat = (-15, -12, 7)
    black = C((16, 17, 20))
    for s in (1, -1):   # side intakes and the polished side pipe
        m.prism([(-30, 19), (-50, 21), (-47, 34), (-22, 28)], s*38.4, s*43.0, black)
        m.cyl((s*42.6, -34, 13.5), (s*42.6, 34, 13.5), 4.2, C(CHROME, shiny=True))
        m.cyl((s*42.6, 34, 13.5), (s*42.6, 40, 13.5), 4.2, C(STEEL, shiny=True), r1=2.6)
        for y in (-12, 14):
            m.cyl((s*42.6, y, 13.5), (s*42.6, y+1.6, 13.5), 4.6, black)
    mirrors(m, b.side_x(30, 34), 30, 34.5, v.paint)
    lamps(m, [(27, 99.6, 19.6), (-27, 99.6, 19.6)], (6, 1.6, 0.9), LAMP_W, True)
    for s in (1, -1):
        m.box((s*22, 101.4, 13), (11, 2.6, 3.4), black, bevel=1.4, yaw=-s*16)
    m.box((0, 101.5, 10), (36, 5.5, 0.9), black, bevel=0.6)
    m.box((0, -103.8, 30), (33, 1.0, 4.6), black, bevel=1.0)
    lamps(m, [(26, -104.8, 32), (-26, -104.8, 32)], (8, 0.6, 1.0), LAMP_R, False)
    m.box((0, -103, 18), (30, 2.6, 6), black, bevel=1.6)
    for s in (1, -1):
        m.cyl((s*9, -108, 22), (s*9, -103, 22), 3.2, C(STEEL, shiny=True))
        m.box((s*26, -90, 44), (1.0, 4.2, 5.4), black, bevel=0.6)
    m.box((0, -93, 49.6), (42, 6.2, 1.0), black, bevel=0.7, pitch=-6)
    plate(v, -105.6, 25)
    for y, fr in ((66, True), (-64, False)):
        v.wheel(37.4, y, 15.5, 15.5, 6.0, "lambo", fr)
    pale = C((110, 170, 232))
    b.line([(96, 17.5), (84, 24), (50, 29), (30, 29.6)], pale, r=0.45)
    b.line([(46, 15), (-42, 15)], pale, r=0.45)
    b.decal(v.badge(), 27.5, 24, 13)
    b.decal(v.txt("mcpd", ["MCPD"], ROYAL, size=190), 6, 27.4, 7.4)
    b.decal(v.txt("motto2", ["CONTAIN PROSECUTION", "RESISTING"], ROYAL, "bold", size=72), 6, 20.9, 4.6)
    for s in (1, -1):
        flat_decal(m, v.txt("mcpd", ["MCPD"], ROYAL, size=190), (s*46.95, 2, 13.6), 15, "right" if s > 0 else "left")
    b.decal(v.txt("tbmg", ["TBMG"], ROYAL, "black", size=80), 43, 25, 3.2)
    b.top_decal(v.txt("police", ["POLICE"], ROYAL, "black", size=80), 76, 30)
    pushbar(m, 106.5, 16, 9, 24, 31)
    antenna(m, -12, -42, b.top_z(-42, 12), 20)
    antenna(m, 12, -52, b.top_z(-52, 12), 16)
    v.lights(-12, b.top_z(-12, 0)+1.6, 21, BLUE_LAMP, RED_LAMP)
    v.head = [(27, 102, 19.6), (-27, 102, 19.6)]
    v.tail = [(26, -107, 32), (-26, -107, 32)]
    v.turnf = [(33, 97, 18), (-33, 97, 18)]
    v.turnr = [(35, -106, 32), (-35, -106, 32)]
    v.rev = [(14, -106, 26), (-14, -106, 26)]
    car_phys(v, -104, 104, 42, 31, (-56, -22, -3, 42), 45, 22, floor=11)
    return v


# ---------------------------------------------------------------- Police Interceptor Utility
def explorer():
    v = Vehicle("foot_explorer", [WHITE])
    m = v.m
    b = Body(m, v.paint, -102, 106,
             w=[(-102, 37), (-92, 41.6), (-20, 41.4), (60, 41.8), (92, 40.2), (106, 35)],
             zb=[(-102, 21), (-92, 15.5), (-80, 13.5), (86, 13.5), (98, 14.5), (106, 17.5)],
             zs=[(-102, 46), (-90, 47.6), (-30, 46), (10, 45), (36, 45), (68, 44), (90, 41.5), (100, 39), (106, 35)],
             zm=31, crown=1.6, wt=2.2, arches=[(-60, 21.8), (66, 21.8)], wz=18, flare=(C((24, 25, 28)), 1.7),
             rocker=C(DARK), clad=lambda y: 21.0,
             gh=dict(rb=-103, rt=-93, ft=14, fb=42, zr=[(-103, 68), (-40, 70.6), (14, 69.4)], wr=31.5,
                     black=[(-12.5, -7), (-46, -40)],
                     windows=[[(35, 47.4), (15, 65.2), (-6.5, 66.4), (-7, 47.2)],
                              [(-12.5, 47.2), (-12.5, 66.4), (-40, 66.6), (-40, 47.8)],
                              [(-46, 48.4), (-46, 66.4), (-76, 65), (-88, 53), (-80, 48.6)]])).build()
    interior(m, 32, 45, 40, -8, floor=18)
    steering(v, -15, 22, 40.5)
    v.seat = (-15, -9, 22)
    black = C((18, 19, 22))
    seams(b, [(37, 45), (-9.5, 46), (-44, 46)])
    handles(b, [-3, -37], 41.6, BLACK)
    mirrors(m, b.side_x(36, 47), 36, 47.5, black)
    grille(m, 105.6, 33.5, 16.5, 7.4, frame=BLACK, bars=5, depth=1.0)
    m.box((0, 107.2, 33.5), (3.4, 0.4, 1.8), C((20, 60, 150)), bevel=0.4)
    lamps(m, [(27, 104.6, 37.4), (-27, 104.6, 37.4)], (7.6, 1.2, 2.2), LAMP_W)
    bumper(m, 104.2, 21, 38, 6.2, 3.8, black)
    lamps(m, [(36.2, -101.6, 46), (-36.2, -101.6, 46)], (2.8, 1.2, 7.0), LAMP_R)
    bumper(m, -101, 21, 39, 6.4, 3.4, black)
    m.box((0, -95.0, b.top_z(-91, 0)-0.2), (24, 4.0, 0.8), v.paint, bevel=0.6)
    for s in (1, -1):
        m.tube([(s*27, -86, 71.6), (s*27, 6, 72)], 1.0, black)
        for y in (-84, -40, 4):
            m.tube([(s*27, y, 69.6), (s*27, y, 71.6)], 0.8, black)
    plate(v, -103.0, 35)
    b.band(C(ROYAL), -98, 94, 40.2, 43.2)
    b.band(C(ROYAL), -38, 44, 24.0, 26.4)
    police_text(v, b, 1, -30, 24, 33.2, sh=16, mh=9.4)
    b.decal(v.txt("police", ["POLICE"], ROYAL, "black", size=80), 39, 33.5, 3.2, maxw=11)
    pushbar(m, 108.4, 17, 15, 41, 33)
    for s in (1, -1):
        x = b.side_x(38, 49)
        m.cyl((s*(x+3), 35.6, 52), (s*(x+3), 39.0, 52), 2.6, black)
    antenna(m, 0, -70, b.top_z(-70, 0), 14)
    for y, fr in ((66, True), (-60, False)):
        v.wheel(36, y, 18, 18, 5.4, "steel", fr)
    v.lights(-4, b.top_z(-4, 0)+2.2, 26, BLUE_LAMP, RED_LAMP)
    v.head = [(27, 107, 37.4), (-27, 107, 37.4)]
    v.tail = [(36, -104, 46), (-36, -104, 46)]
    v.turnf = [(34, 106, 36), (-34, 106, 36)]
    v.turnr = [(37, -103, 52), (-37, -103, 52)]
    v.rev = [(20, -103, 36), (-20, -103, 36)]
    v.grille_strobes(113, 33, 14, BLUE_LAMP, RED_LAMP)
    car_phys(v, -102, 106, 41, 45, (-98, -92, 14, 40), 70, 30, floor=14)
    return v


# ---------------------------------------------------------------- modern sedan (civilian traffic)
def sedan():
    skins = [(198, 204, 212), (54, 108, 168), (156, 42, 46), (48, 104, 68), (232, 232, 228), (86, 92, 102), (178, 152, 114)]
    v = Vehicle("civilian", skins)
    m = v.m
    b = Body(m, v.paint, -102, 104,
             w=[(-102, 34), (-93, 39), (-62, 40.4), (-10, 39.4), (40, 39.8), (80, 39.2), (96, 36), (104, 29.5)],
             zb=[(-102, 19), (-90, 13.5), (-76, 11.5), (82, 11), (96, 12), (104, 14)],
             zs=[(-102, 38), (-93, 42.4), (-62, 43), (-20, 40), (30, 38.4), (58, 36), (86, 31.6), (97, 28), (104, 23.5)],
             zm=[(-102, 28), (-60, 28), (0, 25), (80, 23), (104, 19)], crown=1.4, wt=2.4,
             arches=[(-60, 19.2), (64, 19.2)], wz=16, rocker=C(DARK),
             gh=dict(rb=-74, rt=-30, ft=2, fb=42, zr=57.6, wr=27.5, black=[(-14, -10)],
                     windows=[[(35.5, 41), (7, 54.2), (-9.5, 55.2), (-10, 40.6)],
                              [(-14, 40.8), (-14, 55.2), (-32, 54.2), (-46, 49), (-54, 43.6)]])).build()
    interior(m, 32, 38.5, 38, -12)
    steering(v, -15, 21, 35)
    v.seat = (-15, -13, 16)
    seams(b, [(37, 38), (-12, 40), (-52, 41)])
    handles(b, [-5, -42], 36.2, CHROME)
    mirrors(m, b.side_x(34, 40), 34, 40, v.paint)
    grille(m, 103.6, 19.5, 17, 4.6, frame=CHROME, bars=3)
    lamps(m, [(23, 101.8, 27), (-23, 101.8, 27)], (7.6, 1.4, 2.0), LAMP_W)
    strip = face_y(m, 0.0, 26.6, True) + 0.3
    m.tube([(-14, strip, 26.6), (14, strip, 26.6)], 0.6, C(CHROME, shiny=True))
    for s in (1, -1):
        m.box((s*29, 100.4, 15.5), (3.4, 1.4, 2.0), C(BLACK), bevel=0.8, yaw=-s*25)
    lamps(m, [(25.5, -102.2, 36), (-25.5, -102.2, 36)], (8.5, 0.9, 2.4), LAMP_R)
    m.box((0, -101, 18), (28, 2.0, 4.0), C(DARK), bevel=1.4)
    for s in (1, -1):
        m.cyl((s*21, -104.6, 16.5), (s*21, -101, 16.5), 2.2, C(CHROME, shiny=True))
    plate(v, -103.0, 28)
    for y, fr in ((64, True), (-60, False)):
        v.wheel(34, y, 16, 16, 4.6, "alloy", fr)
    antenna(m, 0, -58, b.top_z(-58, 0), 5)
    v.head = [(23, 104, 27), (-23, 104, 27)]
    v.tail = [(25.5, -104, 36), (-25.5, -104, 36)]
    v.turnf = [(31, 101, 26), (-31, 101, 26)]
    v.turnr = [(33, -102, 36), (-33, -102, 36)]
    v.rev = [(14, -104, 32), (-14, -104, 32)]
    car_phys(v, -102, 104, 40, 39, (-70, -30, 2, 40), 57, 26)
    return v


def dot_gear(v, b):
    """Amber light bar and an arrow board; its lamps are drawn by cl_init.lua of the DOT truck."""
    m = v.m
    black = C((18, 19, 22))
    v.lights(2, b.top_z(2, 0)+2.2, 24, AMBER_LAMP, AMBER_LAMP)
    for s in (1, -1):
        m.tube([(s*26, -68, 34), (s*26, -68, 80)], 1.5, black)
        m.tube([(s*26, -68, 62), (s*26, -52, 34)], 1.0, black)
    v.extra["board"] = (0, -68, 80)     # the board itself is its own model so the crew can fold it down


def dot_board():
    """The arrow board. Origin at its bottom edge, where it hinges; lamps face -Y."""
    v = Vehicle("dot_board", [(244, 140, 18)])
    black = C((18, 19, 22))
    v.m.box((0, 0, 14), (36, 1.6, 14), black, bevel=0.8)
    for s in (1, -1):
        v.m.cyl((s*24.5, 0, 0), (s*27.5, 0, 0), 2.0, C(CHROME, shiny=True))
    return v


def dot_cargo(v):
    """What rides in the back of the DOT truck: stacked cones, a gas can, a tool box and racked hand tools."""
    m = v.m
    orange, white, black = C((250, 108, 12)), C((236, 238, 240)), C((24, 24, 28))
    red, wood, steel, yellow = C((188, 30, 30)), C((172, 122, 68)), C((150, 156, 166), shiny=True), C((236, 188, 24))
    floor = 34.0
    for x in (-23, 0, 23):                      # three stacks of five cones against the cab
        for k in range(5):
            z = floor + k * 4.2
            m.box((x, -39, z + 0.8), (7.4, 7.4, 0.8), black, bevel=0.5)
            m.cyl((x, -39, z + 1.4), (x, -39, z + 23), 6.0, orange, n=12, caps=(k == 4), r1=1.1)
            m.cyl((x, -39, z + 9.0), (x, -39, z + 13.5), 4.55, white, n=12, caps=False, r1=3.45)
    # red gas can with a handle and a black spout
    m.box((27, -100, floor + 9.5), (5.0, 8.5, 9.5), red, bevel=2.0)
    m.tube([(27, -105, floor + 19), (27, -105, floor + 22.5), (27, -97, floor + 22.5), (27, -97, floor + 19)], 1.1, red)
    m.cyl((27, -94, floor + 18), (27, -90.5, floor + 25), 1.3, black, n=8)
    for dx in (-5.1, 5.1):                      # the pressed X on its sides
        for dy in (1, -1):
            m.tube([(27 + dx, -100 - 6 * dy, floor + 4), (27 + dx, -100 + 6 * dy, floor + 15)], 0.6, red)
    # tool box
    m.box((-8, -101, floor + 5.5), (13, 6.5, 5.5), yellow, bevel=1.2)
    m.box((-8, -101, floor + 11.6), (13.4, 6.9, 0.9), black, bevel=0.4)
    m.tube([(-14, -101, floor + 12), (-14, -101, floor + 15), (-2, -101, floor + 15), (-2, -101, floor + 12)], 0.8, black)
    for s in (1, -1):                           # a rack on each side, tools standing head up
        m.tube([(s*37, -54, floor + 20), (s*37, -94, floor + 20)], 0.9, black)
        for y in (-54, -94):
            m.tube([(s*37, y, floor), (s*37, y, floor + 20)], 0.9, black)

    def handle(x, y, top):
        m.cyl((x, y, floor + 0.5), (x, y, floor + top), 0.95, wood, n=8)

    # left rack: shovel, push broom, pickaxe
    handle(-35, -60, 38)
    m.box((-35, -60, floor + 39.5), (1.0, 1.2, 2.5), steel, bevel=0.4)
    m.box((-35, -60, floor + 47), (0.55, 5.0, 6.0), steel, bevel=2.6)
    handle(-35, -74, 40)
    m.box((-35, -74, floor + 42), (2.0, 7.0, 1.7), wood, bevel=0.6)
    m.box((-35, -74, floor + 45.6), (1.7, 6.6, 2.0), black, bevel=0.4)
    handle(-35, -87, 37)
    m.tube([(-35, -96, floor + 33), (-35, -87, floor + 37.5), (-35, -78, floor + 33)], 1.3, black)
    # right rack: rake, sledgehammer, stop/slow paddle
    handle(35, -60, 42)
    m.box((35, -60, floor + 42.5), (1.0, 7.5, 0.9), steel, bevel=0.4)
    for dy in range(-6, 7, 3):
        m.box((35, -60 + dy, floor + 46), (0.5, 0.5, 3.0), steel, bevel=0.2)
    handle(35, -73, 34)
    m.box((35, -73, floor + 36), (2.6, 5.2, 2.8), black, bevel=0.9)
    handle(35, -87, 44)
    m.cyl((34.2, -87, floor + 52), (35.8, -87, floor + 52), 8.8, red, n=8)
    flat_decal(m, v.txt("stop", ["STOP"], (244, 244, 244), "black", size=90), (36.0, -87, floor + 52), 13, "right")
    flat_decal(m, v.txt("slow", ["SLOW"], (244, 244, 244), "black", size=90), (34.0, -87, floor + 52), 13, "left")


# ---------------------------------------------------------------- Focus A-250 and the TbMg Rancher
def pickup(key, fictional=False, dot=False):
    skins = ([(244, 140, 18)] if dot else [(196, 90, 24), (60, 84, 60), (34, 36, 40), (170, 150, 116), (150, 30, 34)] if fictional
             else [(24, 62, 124), (168, 30, 34), (236, 238, 240), (30, 32, 36), (140, 146, 156)])
    v = Vehicle(key, skins)
    m = v.m
    b = Body(m, v.paint, -116, 108,
             w=[(-116, 40), (-108, 42), (-20, 41.6), (70, 42.8), (98, 41.6), (108, 38)],
             zb=[(-116, 24), (-104, 20), (-90, 18), (90, 18), (100, 19.5), (108, 23)],
             zs=[(-116, 51), (-108, 52), (-24, 52), (40, 51.6), (70, 50.6), (94, 48.6), (103, 46), (108, 42)],
             zm=36, crown=1.4, wt=1.8, arches=[(-68, 23.6), (70, 23.6)], wz=19.5,
             flare=(C((22, 23, 26)), 2.3 if fictional else 1.6), rocker=C(DARK), bed=(-112, -26, 34),
             clad=(lambda y: 27.0) if fictional else None,
             gh=dict(rb=-24, rt=-21, ft=20, fb=45, zr=76, wr=33, black=[(-2, 2)],
                     windows=[[(39, 54), (21, 71.6), (2.5, 72.4), (2, 53.6)],
                              [(-2, 53.6), (-2, 72.4), (-18, 71.8), (-18, 53.8)]])).build()
    interior(m, 35, 51, 41, -2, rear=False, floor=24)
    steering(v, -16, 26, 47)
    v.seat = (-16, -1, 30)
    m.box((0, -17, 34), (32, 6.5, 3.0), C((52, 50, 54)), bevel=2.2)
    black, chrome = C((18, 19, 22)), C(CHROME, shiny=True)
    seams(b, [(41, 51), (0, 52), (-23, 52), (-25, 52)])
    handles(b, [6, -14], 48, BLACK if fictional else CHROME)
    mirrors(m, b.side_x(40, 54), 40, 55, black, big=True)
    for s in (1, -1):
        m.box((s*44.2, 8, 17), (3.2, 35, 1.3), black if fictional else chrome, bevel=1.0)
        for yy in (-18, 34):
            m.tube([(s*38, yy, 20), (s*44, yy, 17)], 1.0, black)
    m.box((0, -113.6, 50.6), (40, 1.0, 1.2), black, bevel=0.6)
    m.box((0, -116.6, 47), (7, 0.6, 1.6), black, bevel=0.5)
    if fictional:
        white = (240, 240, 240)
        grille(m, 108.0, 37, 22, 9.0, frame=BLACK, bars=3, depth=1.2)
        m.box((0, 109.5, 37), (21, 0.6, 1.7), C((210, 36, 30)), bevel=0.5)
        flat_decal(m, v.txt("ranch", ["RANCHER"], white, "black", size=90), (0, 110.2, 37), 24, "front")
        for s in (1, -1):
            for zz in (42.5, 34.5):
                lamps(m, [(s*29.5, 107.4, zz)], (4.0, 1.6, 2.9), LAMP_W)
        bumper(m, 107, 23.5, 41, 5.6, 4.4, black)
        for s in (1, -1):
            m.tube([(s*23, 112, 20), (s*23, 114, 44), (s*23, 109, 47)], 1.6, black)
        for zz in (44, 30.5):
            m.tube([(-23, 114, zz), (23, 114, zz)], 1.4, black)
        for s in (1, -1):   # roll bar
            m.tube([(s*36, -34, 52), (s*34, -34, 74), (s*20, -34, 78)], 2.0, black)
            m.tube([(s*36, -52, 52), (s*34, -36, 72)], 1.6, black)
        m.tube([(-20, -34, 78), (20, -34, 78)], 2.0, black)
        for x in (-18, -6, 6, 18):   # roof lamps
            lamps(m, [(x, 18, 79.6)], (3.6, 2.0, 2.0), LAMP_W)
        b.band(C((236, 232, 220)), -108, 94, 40.0, 42.4)
        b.decal(v.txt("r4", ["RANCHER 4x4"], (236, 232, 220), "black", size=90), -92, 46.5, 5.0, maxw=30)
        flat_decal(m, v.txt("tail", ["RANCHER 1500"], white, "black", size=90), (0, -116.35, 40.5), 42, "back")
    else:
        silver = (226, 230, 236)
        grille(m, 108.0, 37.5, 20, 9.6, frame=CHROME, bars=0, depth=1.2)
        for zz in (41.5, 33.5):
            m.tube([(-20, 109.6, zz), (20, 109.6, zz)], 1.6, chrome)
        m.box((0, 109.8, 37.5), (6.2, 0.7, 2.6), C((20, 60, 150)), bevel=1.3)
        flat_decal(m, v.txt("focus", ["Focus"], (240, 244, 250), "serif", size=90), (0, 110.7, 37.5), 9.2, "front")
        for s in (1, -1):   # C-shaped lamps
            lamps(m, [(s*29, 108.2, 43.0)], (6.6, 1.2, 1.6), LAMP_W, False)
            lamps(m, [(s*29, 108.2, 32.4)], (6.6, 1.2, 1.4), LAMP_W, False)
            lamps(m, [(s*33.8, 107.8, 37.7)], (1.8, 1.2, 4.6), LAMP_W, False)
            m.box((s*28, 107.4, 37.7), (8.4, 1.0, 7.4), black, bevel=0.8)
        bumper(m, 107.4, 23, 42, 5.2, 4.0, chrome)
        if dot:
            b.decal(v.txt("dot", ["TBMG DOT"], (18, 19, 22), "black", size=100), 8, 41, 7.5)
        else:
            b.decal(v.txt("a250", ["A-250"], silver, "black", size=90), 46, 44, 4.6)
        flat_decal(m, v.txt("tail", ["A-250"], silver, "black", size=90), (0, -116.35, 40.5), 24, "back")
        m.box((0, -116.2, 45), (4.2, 0.4, 2.0), C((20, 60, 150)), bevel=1.0)
    lamps(m, [(37.6, -115.6, 43), (-37.6, -115.6, 43)], (2.8, 1.2, 7.2), LAMP_R)
    bumper(m, -115, 23, 42, 4.6, 3.4, black if fictional else chrome)
    m.box((0, -119.6, 18), (2.4, 2.6, 2.4), black, bevel=0.5)
    plate(v, -118.8, 27)
    for y, fr in ((70, True), (-68, False)):
        v.wheel(37.6, y, 19.5, 19.5, 6.0, "offroad" if fictional else "pickup", fr)
    antenna(m, 36, 46, 52, 14)
    v.head = [(29, 109, 40), (-29, 109, 40)]
    v.tail = [(37.6, -118, 43), (-37.6, -118, 43)]
    v.turnf = [(36, 108, 40), (-36, 108, 40)]
    v.turnr = [(39, -117, 48), (-39, -117, 48)]
    v.rev = [(30, -117, 30), (-30, -117, 30)]
    if dot:
        dot_gear(v, b)
        dot_cargo(v)
        v.phys.append(cuboid(-31, 31, -47, -31, 33.9, 57))      # things rest on the cone stacks
    # an open bed things can really sit in: floor, two sides and the tailgate
    v.phys.append(taper_hull(-112, 104, 18, 34, 39, 39))
    v.phys.append(taper_hull(-26, 103.8, 33.9, 51, 38.8, 38))
    for s in (1, -1):
        v.phys.append(cuboid(min(s*36.6, s*40.6), max(s*36.6, s*40.6), -112.2, -25.8, 33.8, 51.6))
    v.phys.append(taper_hull(-114.6, -110.6, 33.7, 51.2, 36.4, 36.4))
    v.phys.append(taper_hull(-23, 43, 50, 76, 37, 31, -20, 20))
    return v
