"""Big vehicles: vans, SWAT truck, ambulance, fire engine, semi and trailer."""
import math
import numpy as np
from PIL import Image, ImageDraw
from meshlib import *
from carbody import *
from parts import *


# ---------------------------------------------------------------- Express van family
def express(key, police=False, coroner=False):
    skins = ([WHITE] if police else [(20, 22, 27)] if coroner
             else [(232, 234, 238), (42, 76, 128), (196, 152, 42), (142, 38, 42), (46, 94, 64), (148, 154, 164)])
    v = Vehicle(key, skins)
    m = v.m
    b = Body(m, v.paint, -112, 106,
             w=[(-112, 40), (-106, 43), (-20, 43.6), (52, 43), (82, 41.6), (99, 39), (106, 34)],
             zb=[(-112, 20), (-104, 17), (-90, 16), (90, 16), (100, 17.5), (106, 21)],
             zs=[(-112, 52), (30, 52), (58, 50.6), (84, 46.4), (98, 41.4), (106, 33)],
             zm=32, crown=1.4, wt=1.4, arches=[(-64, 21.4), (68, 21.4)], wz=17.5, rocker=C(DARK),
             gh=dict(rb=-112.4, rt=-109.5, ft=30, fb=63, zr=[(-110, 85.5), (-60, 88), (10, 87), (30, 84)], wr=39, solid_rear=True,
                     windows=[[(56.5, 53.6), (34.5, 76.6), (15, 77.4), (15, 53.2)]])).build()
    interior(m, 52, 50, 42, 18, rear=False, floor=22)
    steering(v, -16, 44, 47)
    v.seat = (-16, 18, 29)
    m.box((0, 2, 50), (36, 1.2, 28), C((30, 31, 36)), bevel=0.4)
    black = C((18, 19, 22))
    fleet = police or coroner
    text = "187-7CST" if fleet else "TBMG-220"
    seams(b, [(59, 51), (13, 80), (-18, 82), (-58, 82)])
    b.line([(-19, 53), (-19, 80)], r=0.28, sides=(1,))
    b.line([(-60, 56), (-106, 56)], C((60, 64, 72)), r=0.6, sides=(1,))
    handles(b, [19, -22], 45, BLACK)
    mirrors(m, b.side_x(55, 55), 55, 56, black, big=True)
    b.band(C(DARK), -104, 96, 24.0, 27.0)
    grille(m, 105.8, 32.6, 17, 7.4, frame=BLACK if police else CHROME, bars=2, depth=1.0)
    for s in (1, -1):
        lamps(m, [(s*27.6, 104.6, 36.6)], (7.2, 1.2, 2.9), LAMP_W)
        lamps(m, [(s*27.6, 104.6, 30.6)], (7.2, 1.2, 1.9), LAMP_A, False)
    bumper(m, 104.6, 21.6, 40, 5.2, 4.0, black)
    lamps(m, [(39.6, -111.6, 46), (-39.6, -111.6, 46)], (2.6, 1.2, 9), LAMP_R)
    bumper(m, -110.6, 20, 41, 4.2, 3.4, black)
    rear = lambda z: -112.4 + 2.9*max(z-52, 0)/33.5
    m.tube([(0, -112.3, 26), (0, -112.5, 52), (0, rear(84)-0.1, 84)], 0.35, C(BLACK))
    for s in (1, -1):
        m.box((s*17, rear(72)-0.2, 72), (11.5, 0.4, 7.5), C(GLASS_DARK), bevel=0.3, pitch=-4.95)
        m.box((s*4, -112.7, 50), (2.6, 0.5, 0.8), black, bevel=0.3)
    plate(v, -112.5, 40, "back", text)
    plate(v, 112.8 if police else 109.0, 21.6, "front", text)
    for y, fr in ((68, True), (-64, False)):
        v.wheel(37.4, y, 17.5, 17.5, 5.0, "steel" if fleet else "alloy", fr)
    v.head = [(27.6, 107, 36.6), (-27.6, 107, 36.6)]
    v.tail = [(39.6, -114, 46), (-39.6, -114, 46)]
    v.turnf = [(33, 107, 30.6), (-33, 107, 30.6)]
    v.turnr = [(40, -113, 57), (-40, -113, 57)]
    v.rev = [(30, -113, 30), (-30, -113, 30)]
    v.phys.append(taper_hull(-109, 102, 16, 51, 40, 40))
    v.phys.append(taper_hull(-108, 60, 50, 87, 39, 36, -106, 32))
    if police:
        b.band(C(ROYAL), -110, 92, 49.0, 52.4)
        b.band(C(ROYAL), -108, 52, 30.0, 32.8)
        b.decal(v.badge(), 31, 42.4, 24, off=0.7)
        b.decal(v.txt("mcpd", ["MCPD"], ROYAL, size=190), -10, 41.4, 13.5)
        b.decal(v.txt("motto", ["CONTAIN", "PROSECUTION", "RESISTING"], ROYAL, "bold", size=72), -49, 44.2, 9.4)
        b.decal(v.txt("police", ["POLICE"], ROYAL, "black", size=80), 73, 44.6, 4.0)
        flat_decal(m, v.txt("mcpd", ["MCPD"], ROYAL, size=190), (0, -112.2, 62), 26, "back")
        pushbar(m, 109.0, 19, 15, 44, 36)
        antenna(m, 14, -60, 89, 12)
        v.lights(24, b.top_z(24, 0)+2.2, 28, BLUE_LAMP, RED_LAMP)
        v.grille_strobes(114, 36, 14, BLUE_LAMP, RED_LAMP)
    elif coroner:
        gold = (228, 184, 60)
        b.band(C(gold), -110, 92, 48.4, 50.4)
        b.decal(v.txt("cor", ["THE CORONER"], gold, "black", size=110), -40, 66, 9.0, maxw=58)
        b.decal(v.txt("sub", ["COUNTY MEDICAL EXAMINER  -  MCPD"], (226, 228, 232), "bold", size=64), -40, 57.6, 3.2, maxw=62)
        b.decal(v.badge(), 31, 41, 16, off=0.7)
        v.lights(24, b.top_z(24, 0)+2.2, 24, AMBER_LAMP, AMBER_LAMP)
    else:
        b.decal(v.txt("co", ["TBMG DELIVERY"], (210, 160, 40), "black", size=100), -45, 64, 8.0, maxw=52)
    return v


# ---------------------------------------------------------------- Lenco style armored SWAT truck
def bearcat():
    v = Vehicle("swat_van", [(30, 33, 38)])
    m = v.m
    b = Body(m, v.paint, -108, 106,
             w=[(-108, 43), (-100, 46), (40, 46), (48, 44), (84, 43), (100, 40), (106, 37)],
             zb=[(-108, 26), (-98, 22), (100, 22), (106, 26)],
             zs=[(-108, 73), (40, 73), (47, 70), (64, 66), (96, 64), (106, 55)],
             zm=45, crown=0.5, wt=2.6, arches=[(-62, 27), (58, 27)], wz=22, flare=(C((22, 24, 28)), 2.6),
             gh=dict(rb=-108.4, rt=-106, ft=25, fb=44, zr=97, wr=38, solid_rear=True,
                     windows=[[(39.5, 76), (27.5, 91), (12, 91.5), (12, 76)],
                              [(-6, 80), (-6, 88), (-18, 88), (-18, 80)], [(-34, 80), (-34, 88), (-46, 88), (-46, 80)],
                              [(-62, 80), (-62, 88), (-74, 88), (-74, 80)], [(-90, 80), (-90, 88), (-100, 88), (-100, 80)]])).build()
    interior(m, 33, 72, 43, 8, rear=False, floor=30)
    steering(v, -17, 25, 68)
    v.seat = (-17, 9, 50)
    black, matte = C((16, 17, 20)), C((48, 52, 58))
    seams(b, [(42, 72), (9, 93), (-86, 93)])
    handles(b, [14], 66, STEEL)
    mirrors(m, b.side_x(40, 76), 40, 78, black, big=True)
    for s in (1, -1):
        m.box((s*47.4, -2, 22), (3.4, 36, 1.4), C(STEEL, shiny=True), bevel=0.8)
        for y in (-20, 16):
            m.tube([(s*44, y, 26), (s*47, y, 22)], 1.0, black)
    grille(m, 106.0, 45, 19, 10, frame=BLACK, bars=6, depth=1.4)
    for s in (1, -1):
        m.box((s*31, 105.2, 46), (8.6, 2.0, 9.5), black, bevel=1.2)
        for zz in (50.5, 41.5):
            lamps(m, [(s*31, 107.4, zz)], (4.6, 0.6, 2.4), LAMP_W, False)
    bumper(m, 108, 30, 46, 7.6, 5.2, black)
    m.box((0, 113.6, 30), (7, 0.9, 5.0), matte, bevel=1.0)
    bumper(m, -108.6, 28, 46, 5.0, 3.6, black)
    lamps(m, [(38, -109.8, 52), (-38, -109.8, 52)], (3.4, 0.9, 5), LAMP_R)
    m.tube([(0, -108.6, 30), (0, -108.6, 93)], 0.4, black)
    for s in (1, -1):
        m.box((s*19, -108.8, 82), (10, 0.5, 5), C(GLASS_DARK), bevel=0.3)
    m.cyl((0, -44, 95), (0, -44, 101), 17, black, n=20)      # roof hatch
    m.cyl((0, -44, 101), (0, -44, 103), 14, matte, n=20)
    for s in (1, -1):
        m.tube([(s*33, -100, 101), (s*33, -4, 101)], 1.1, black)
        for y in (-96, -52, -8):
            m.tube([(s*33, y, 97), (s*33, y, 101)], 0.9, black)
    blue = (58, 140, 255)
    b.decal(v.badge(), 26, 55, 24, off=0.7)
    b.decal(v.txt("mcpd", ["MCPD"], blue, size=190), -20, 58, 15)
    b.decal(v.txt("motto", ["CONTAIN", "PROSECUTION", "RESISTING"], blue, "bold", size=72), -20, 45, 9.0)
    b.decal(v.txt("swat", ["MCPD SWAT"], blue, size=150), -62, 70.5, 8.0, maxw=42)
    flat_decal(m, v.txt("tac", ["MCPD", "TACTICAL"], blue, size=110), (-19, -108.4, 66), 22, "back")
    plate(v, -112.6, 34, "back")
    plate(v, 115.0, 30, "front")
    for y, fr in ((58, True), (-62, False)):
        v.wheel(38.6, y, 22, 22, 7.6, "offroad", fr)
    pushbar(m, 113.6, 25, 24, 60, 42)
    v.lights(20, b.top_z(20, 0)+2.2, 32, BLUE_LAMP, RED_LAMP)
    v.head = [(31, 110, 50), (-31, 110, 50)]
    v.tail = [(38, -112, 52), (-38, -112, 52)]
    v.turnf = [(40, 108, 41), (-40, 108, 41)]
    v.turnr = [(42, -111, 61), (-42, -111, 61)]
    v.rev = [(24, -112, 40), (-24, -112, 40)]
    v.grille_strobes(118, 48, 12, BLUE_LAMP, RED_LAMP)
    v.phys.append(taper_hull(-106, 102, 22, 72, 43, 42))
    v.phys.append(taper_hull(-104, 42, 71, 97, 42, 36, -102, 26))
    return v


# ---------------------------------------------------------------- ambulance (open rear + interior; doors are separate models)
def star_of_life():
    s = 256
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for a in (0, 60, 120):
        bar = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        ImageDraw.Draw(bar).rectangle((s*0.37, 6, s*0.63, s-6), fill=(20, 82, 190, 255))
        im.alpha_composite(bar.rotate(a, resample=Image.BICUBIC))
    d.line((s/2, 42, s/2, s-42), fill=(255, 255, 255, 255), width=12)
    d.line([(s/2 + 20*math.sin(t/8.0), 60 + t*2.4) for t in range(0, 57)], fill=(255, 255, 255, 255), width=9)
    return im


AMB = dict(hw=47.5, y0=-124, y1=3, floor=39, top=110, open_hw=43.5, open_z=104)


def cab_front(v):
    """Conventional van cab used by the ambulance."""
    m = v.m
    b = Body(m, v.paint, 2, 106,
             w=[(2, 42), (52, 42.6), (82, 41.6), (99, 39), (106, 34)],
             zb=[(2, 18), (16, 16), (90, 16), (100, 17.5), (106, 21)],
             zs=[(2, 52), (30, 52), (58, 50.6), (84, 46.4), (98, 41.4), (106, 33)],
             zm=32, crown=1.4, wt=1.4, arches=[(68, 21.4)], wz=17.5, rocker=C(DARK),
             gh=dict(rb=1.6, rt=4.5, ft=30, fb=63, zr=[(4, 86), (30, 84)], wr=39, solid_rear=True,
                     windows=[[(56.5, 53.6), (34.5, 76.6), (11, 77.4), (11, 53.2)]])).build()
    interior(m, 52, 50, 41, 20, rear=False, floor=22)
    steering(v, -16, 44, 47)
    v.seat = (-16, 19, 29)
    black = C((18, 19, 22))
    seams(b, [(59, 51), (8, 80)])
    handles(b, [15], 45, BLACK)
    mirrors(m, b.side_x(55, 55), 55, 56, black, big=True)
    grille(m, 105.8, 32.6, 17, 7.4, frame=CHROME, bars=3, depth=1.0)
    for s in (1, -1):
        lamps(m, [(s*27.6, 104.6, 36.6)], (7.2, 1.2, 2.9), LAMP_W)
        lamps(m, [(s*27.6, 104.6, 30.6)], (7.2, 1.2, 1.9), LAMP_A, False)
        m.box((s*44, 30, 17.5), (3.4, 26, 1.2), C(STEEL, shiny=True), bevel=0.8)
    bumper(m, 104.6, 21.6, 40, 5.2, 4.0, C(CHROME, shiny=True))
    v.head = [(27.6, 107, 36.6), (-27.6, 107, 36.6)]
    v.turnf = [(33, 107, 30.6), (-33, 107, 30.6)]
    return b


def wall_x(m, s, x, y0, y1, z0, z1, mat, inner):
    m.new_group()
    m.quad((s*x, y0, z0), (s*x, y1, z0), (s*x, y1, z1), (s*x, y0, z1), mat)
    m.new_group()
    m.quad((s*(x-1.2), y0, z0), (s*(x-1.2), y1, z0), (s*(x-1.2), y1, z1), (s*(x-1.2), y0, z1), inner)


def box_decal(m, rect, s, x, y, z, h, maxw=None):
    w = h*rect[4]
    if maxw and w > maxw:
        w = maxw
    flat_decal(m, rect, (s*(x+0.35), y, z), w, "right" if s > 0 else "left")


def ambulance():
    v = Vehicle("ambulance", [(244, 246, 250)])
    m = v.m
    b = cab_front(v)
    hw, y0, y1, fz, top, ohw, oz = (AMB[k] for k in ("hw", "y0", "y1", "floor", "top", "open_hw", "open_z"))
    inner, black, chrome, red = C((214, 218, 224)), C((18, 19, 22)), C(CHROME, shiny=True), C(RED)
    for s in (1, -1):
        wall_x(m, s, hw, y0, y1, fz, top, v.paint, inner)
        for a, c in ((y0, -86), (-42, y1)):   # lower skirts either side of the rear wheels
            m.box((s*(hw-1.0), (a+c)/2, 29.5), (1.0, (c-a)/2, 9.6), v.paint, bevel=0.5)
        m.tube([(s*hw, -64+23*math.cos(t), 17.5+23*math.sin(t)) for t in np.linspace(0.35, math.pi-0.35, 14)], 1.7, black)
        m.box((s*(hw-14), -64, 29), (1.0, 23, 10), C((8, 8, 10)))
        m.tube([(s*hw, y0, top), (s*hw, y1, top)], 1.2, v.paint)
        m.tube([(s*hw, y0, fz), (s*hw, y0, top)], 1.2, chrome)
    m.box((0, (y0+y1)/2, top+0.6), (hw, (y1-y0)/2, 1.0), v.paint, bevel=0.8)
    m.box((0, y1-0.6, (fz+top)/2), (hw, 0.6, (top-fz)/2), v.paint)
    m.box((0, (y0+y1)/2, fz-1), (hw-1.2, (y1-y0)/2, 1.0), C((116, 120, 130)))
    m.box((0, (y0+y1)/2, 27), (hw-18, (y1-y0)/2-2, 7), C((26, 28, 32)))
    for s in (1, -1):   # rear door frame
        m.box((s*(ohw+2.0), y0+0.7, (fz+oz)/2), (2.0, 0.7, (oz-fz)/2), v.paint)
    m.box((0, y0+0.7, (oz+top)/2), (hw, 0.7, (top-oz)/2), v.paint)
    m.box((0, y0-3.2, 28), (hw-4, 3.6, 2.4), C(STEEL, shiny=True), bevel=1.0)       # rear step
    for s in (1, -1):
        lamps(m, [(s*40, y0-1.0, 31.5)], (5, 0.8, 3.0), LAMP_R)
    # ---- patient compartment
    m.box((-11, -66, fz+13), (11, 34, 1.4), chrome, bevel=0.8)                       # stretcher
    m.box((-11, -66, fz+16.6), (10, 33, 2.4), C((230, 232, 236)), bevel=1.8)
    m.box((-11, -40, fz+20.4), (8, 7, 1.8), C((200, 40, 44)), bevel=1.4)
    for x in (-20, -2):
        for y in (-94, -38):
            m.cyl((x, y, fz), (x, y, fz+12), 0.9, chrome)
    for y in (-78, -56):
        m.tube([(-21.4, y, fz+19.4), (-1, y, fz+19.4)], 0.9, C((30, 30, 34)))
    m.box((34, -62, fz+8), (11, 38, 8), C((40, 74, 140)), bevel=2.4)                 # squad bench
    m.box((44, -62, fz+26), (2, 38, 10), C((40, 74, 140)), bevel=1.6)
    m.box((-40.2, -52, fz+46), (6, 44, 14), C((238, 240, 244)), bevel=1.0)           # cabinets
    for y in (-82, -52, -22):
        m.box((-34.0, y, fz+46), (0.5, 12, 11), C(GLASS_DARK), bevel=0.3)
        m.box((-33.5, y, fz+37), (0.4, 4, 0.7), chrome, bevel=0.3)
    m.box((-40.2, -16, fz+12), (6, 12, 12), C((200, 36, 40)), bevel=1.4)
    m.box((0, -62, top-1.6), (6, 52, 0.6), C((255, 250, 232), glow=True))           # ceiling light
    m.tube([(14, -108, top), (14, -108, top-6), (14, -16, top-6), (14, -16, top)], 0.8, chrome)   # grab rail
    m.box((24, -2, fz+34), (9, 4, 8), C((52, 56, 66)), bevel=1.2)                    # monitor
    m.box((24, -6.4, fz+36), (6, 0.4, 4), C((80, 220, 140), glow=True))
    # ---- livery
    for s in (1, -1):
        b.band(red, 4, 92, 40, 46, sides=(s,))
        m.box((s*(hw+0.15), (y0+y1)/2, 45), (0.2, (y1-y0)/2-1, 3.0), red)
        m.box((s*(hw+0.15), (y0+y1)/2, 101), (0.2, (y1-y0)/2-1, 1.3), red)
        m.box((s*(hw+0.3), -30, 71), (0.3, 16, 24), v.paint, bevel=0.3)               # side door
        for y in (-46, -14):
            m.tube([(s*(hw+0.7), y, 47), (s*(hw+0.7), y, 95)], 0.35, black)
        m.box((s*(hw+0.7), -40, 70), (0.6, 0.9, 3.0), chrome, bevel=0.4)
        m.box((s*(hw+0.7), -30, 84), (0.2, 9, 7), C(GLASS_DARK), bevel=0.3)
        box_decal(m, v.txt("amb", ["AMBULANCE"], RED, "black", size=110), s, hw, -86, 86, 11, maxw=64)
        box_decal(m, v.txt("ems", ["TBMG EMS  -  911"], (20, 66, 160), "bold", size=80), s, hw, -86, 74, 5.2, maxw=60)
        box_decal(m, v.atlas.add("star", star_of_life()), s, hw, -30, 62, 17)
    b.top_decal(v.txt("amb", ["AMBULANCE"], RED, "black", size=110), 86, 46)
    flat_decal(m, v.txt("amb", ["AMBULANCE"], RED, "black", size=110), (0, y0-0.3, 107), 40, "back")
    plate(v, y0-7.0, 28, "back", "EMS-911")
    plate(v, 109.4, 21.6, "front", "EMS-911")
    v.lights(19, b.top_z(19, 0)+2.2, 24, RED_LAMP, RED_LAMP)
    for x in (-41, -29, 29, 41):   # box-body flashers
        for yy, face in ((y1+0.2, 1), (y0-0.6, -1)):
            col = RED_LAMP if abs(x) > 35 else (255, 250, 236)
            for k, bm in enumerate(v.bars):
                on = k == (1 if (x < 0) == (abs(x) > 35) else 2)
                bm.box((x, yy, 106), (4.6, 0.8, 2.4), C(col, glow=True) if on else C(tuple(int(c*0.4) for c in col)), bevel=0.6)
            if abs(x) > 35:
                v.strobes.append(dict(p=(x, yy+face*1.5, 106), c=col, ph=1 if x < 0 else 2))
    for y, fr, dual in ((68, True, False), (-64, False, True)):
        v.wheel(37.4 if fr else 42.4, y, 17.5, 17.5, 4.6, "steel", fr, dual)
    v.tail = [(40, y0-3, 31.5), (-40, y0-3, 31.5)]
    v.turnr = [(46, y0-2, 38), (-46, y0-2, 38)]
    v.rev = [(30, y0-3, 31.5), (-30, y0-3, 31.5)]
    v.phys.append(taper_hull(4, 102, 16, 51, 40, 40))
    v.phys.append(taper_hull(5, 60, 50, 86, 39, 36, 7, 32))
    v.phys.append(taper_hull(y0, y1, 24, top, hw, hw))
    v.extra["doors"] = dict(models=("amb_door_l", "amb_door_r"), hinge=[(-ohw, y0, fz), (ohw, y0, fz)], swing=[-105, 105])
    return v


def amb_door(side):
    """side -1 = left door (hinged on the left edge), +1 = right. Origin at the hinge, bottom edge."""
    v = Vehicle("amb_door_l" if side < 0 else "amb_door_r", [(244, 246, 250)])
    m = v.m
    w, h = AMB["open_hw"], AMB["open_z"]-AMB["floor"]
    cx = -side*w/2
    m.box((cx, -0.2, h/2), (w/2-0.25, 1.1, h/2-0.2), v.paint, bevel=0.5)
    m.box((cx, -1.45, h-17), (w/2-7, 0.2, 10), C(GLASS_DARK), bevel=0.3)
    m.box((cx, 1.0, h-17), (w/2-7, 0.2, 10), C(GLASS_DARK), bevel=0.3)
    m.box((cx, -1.45, 6), (w/2-1, 0.2, 3.0), C(RED))
    flat_decal(m, v.atlas.add("star", star_of_life()), (cx, -1.75, h-42), 17, "back")
    m.box((-side*(w-4.5), -2.0, 26), (0.9, 0.7, 4.6), C(CHROME, shiny=True), bevel=0.4)
    for zz in (10, h-10):
        m.cyl((-side*0.8, -1.2, zz-4), (-side*0.8, -1.2, zz+4), 1.1, C(CHROME, shiny=True))
    return v


# ---------------------------------------------------------------- rescue engine
def big_cab(v):
    """Tall heavy-truck cab (fire engine, DOT heavy wrecker)."""
    m = v.m
    b = Body(m, v.paint, 6, 112,
             w=[(6, 45), (92, 45.5), (104, 43.5), (112, 39)],
             zb=[(6, 21), (100, 20), (112, 24)],
             zs=[(6, 58), (64, 58), (72, 57), (100, 55.6), (112, 50)],
             zm=38, crown=1.0, wt=1.2, arches=[(72, 25)], wz=20.5, rocker=C(DARK), flare=(C((20, 22, 26)), 2.0),
             gh=dict(rb=5.6, rt=8, ft=62, fb=88, zr=96, wr=41, solid_rear=True, black=[(36, 39)],
                     windows=[[(83, 61), (64, 87), (41, 87.6), (41, 60.6)], [(34, 60.6), (34, 87.6), (13, 87.6), (13, 60.6)]])).build()
    interior(m, 72, 55, 44, 44, rear=True, floor=30)
    steering(v, -17, 68, 53)
    v.seat = (-17, 43, 38)
    black, chrome, white = C((18, 19, 22)), C(CHROME, shiny=True), C((240, 242, 246))
    silver = C((190, 194, 202), shiny=True)
    yellow = (250, 196, 40)
    seams(b, [(85, 57), (37.5, 90), (10, 90)])
    handles(b, [42, 15], 54, CHROME)
    mirrors(m, b.side_x(78, 64), 78, 66, chrome, big=True)
    grille(m, 112.0, 40, 21, 9, frame=CHROME, bars=6, depth=1.0)
    for s in (1, -1):
        lamps(m, [(s*31, 110.6, 42)], (6.4, 1.2, 3.6), LAMP_W)
        lamps(m, [(s*31, 110.6, 34.6)], (6.4, 1.2, 1.6), LAMP_A, False)
    bumper(m, 114, 27, 46, 5.6, 5.6, chrome)
    m.cyl((-22, 116, 34), (-22, 121, 34), 4.6, chrome)
    return b


def firetruck():
    v = Vehicle("fire_truck", [(206, 24, 26)])
    m = v.m
    b = big_cab(v)
    black, chrome, white = C((18, 19, 22)), C(CHROME, shiny=True), C((240, 242, 246))
    silver = C((190, 194, 202), shiny=True)
    yellow = (250, 196, 40)
    # rear equipment body with roll-up compartments
    y0, y1, hw = -136, 5, 47.5
    for a, c in ((y0, -102), (-50, y1)):
        m.box((0, (a+c)/2, 33), (hw, (c-a)/2, 11), v.paint, bevel=0.8)
    m.box((0, (y0+y1)/2, 69), (hw, (y1-y0)/2, 27), v.paint, bevel=1.6)
    m.box((0, -76, 33), (hw-17, 27, 10), C((14, 14, 16)))
    for s in (1, -1):
        m.tube([(s*hw, -76+26*math.cos(t), 20.5+26*math.sin(t)) for t in np.linspace(0.3, math.pi-0.3, 14)], 2.0, black)
        for yc, wdt, z0, z1 in ((-117, 15, 26, 90), (-84, 15, 50, 90), (-52, 15, 50, 90), (-19, 20, 26, 90)):
            m.box((s*(hw+0.25), yc, (z0+z1)/2), (0.35, wdt, (z1-z0)/2), silver, bevel=0.3)
            for k in range(1, int((z1-z0)/4.5)):
                m.tube([(s*(hw+0.7), yc-wdt, z0+k*4.5), (s*(hw+0.7), yc+wdt, z0+k*4.5)], 0.25, C((110, 114, 124)), 4)
            m.tube([(s*(hw+1.0), yc-wdt*0.5, z0+3), (s*(hw+1.0), yc+wdt*0.5, z0+3)], 0.6, black)
        m.box((s*(hw+0.7), (y0+y1)/2, 45), (0.2, (y1-y0)/2-1, 2.6), white)
        m.box((s*(hw+0.7), (y0+y1)/2, 41.4), (0.2, (y1-y0)/2-1, 0.6), C(GOLD))
        b.band(white, 9, 98, 42.4, 47.6, sides=(s,))
        box_decal(m, v.txt("fd", ["TBMG FIRE DEPT"], yellow, "black", size=100), s, hw, -68, 93, 5.2, maxw=82)
        b.decal(v.txt("e1", ["ENGINE 01", "RESCUE"], yellow, "black", size=80), 24, 52, 9.5, sides=(s,))
    b.top_decal(v.txt("fdn", ["FIRE DEPT"], yellow, "black", size=100), 98, 40)
    m.box((0, y0-1.0, 62), (hw-3, 0.6, 28), silver, bevel=0.3)
    for i in range(-5, 6, 2):
        m.box((i*7.8, y0-1.7, 36), (3.9, 0.2, 9), C(yellow), roll=28)
    m.box((0, y0-3.4, 24), (hw-2, 3.4, 2.6), C(STEEL, shiny=True), bevel=1.0)
    for s in (1, -1):
        lamps(m, [(s*40, y0-1.6, 48)], (4, 0.8, 5), LAMP_R)
    # ladder, hose bed, roof deck
    for s in (1, -1):
        m.tube([(s*16, y0+6, 103), (s*16, -4, 103)], 1.3, silver)
        m.tube([(s*16, y0+6, 108), (s*16, -4, 108)], 1.3, silver)
        for y in (y0+10, -10):
            m.tube([(s*16, y, 96), (s*16, y, 108)], 1.1, black)
        m.box((s*34, -66, 98), (8, 56, 2.4), C((150, 30, 32)), bevel=1.0)
    for y in np.arange(y0+10, -6, 9):
        m.tube([(-16, float(y), 105.5), (16, float(y), 105.5)], 0.8, silver, 5)
    m.cyl((-30, -30, 103), (30, -30, 103), 4.6, C((190, 150, 70)))
    plate(v, y0-7.2, 30, "back", "FD-01")
    plate(v, 120.0, 27, "front", "FD-01")
    for y, fr, dual in ((72, True, False), (-76, False, True)):
        v.wheel(38.4 if fr else 43.6, y, 20.5, 20.5, 5.4, "steel", fr, dual)
    v.lights(52, b.top_z(52, 0)+2.2, 32, RED_LAMP, RED_LAMP)
    for x in (-40, 40):
        for k, bm in enumerate(v.bars):
            on = k == (1 if x < 0 else 2)
            bm.box((x, y0-1.6, 92), (5, 0.8, 3), C(RED_LAMP, glow=True) if on else C((100, 20, 20)), bevel=0.6)
        v.strobes.append(dict(p=(x, y0-3, 92), c=RED_LAMP, ph=1 if x < 0 else 2))
    v.head = [(31, 113, 42), (-31, 113, 42)]
    v.tail = [(40, y0-3, 48), (-40, y0-3, 48)]
    v.turnf = [(38, 113, 34.6), (-38, 113, 34.6)]
    v.turnr = [(44, y0-3, 56), (-44, y0-3, 56)]
    v.rev = [(26, y0-7, 24), (-26, y0-7, 24)]
    v.phys.append(taper_hull(8, 110, 20, 57, 44, 43))
    v.phys.append(taper_hull(8, 86, 56, 96, 43, 39, 10, 62))
    v.phys.append(taper_hull(y0, y1, 24, 96, hw, hw))
    return v


# ---------------------------------------------------------------- DOT heavy wrecker (tows the big rigs)
def heavywrecker():
    v = Vehicle("heavy_wrecker", [(244, 140, 18)])
    m = v.m
    b = big_cab(v)
    black, chrome, steel = C((18, 19, 22)), C(CHROME, shiny=True), C(STEEL, shiny=True)
    y0 = -150.0
    for s in (1, -1):
        m.box((s*20, (y0+10)/2, 32), (3.6, (10-y0)/2, 6.0), black)                      # frame rails
        m.box((s*38, -38, 49), (10, 42, 19), v.paint, bevel=2.0)                        # equipment lockers
        for yy in (-62, -38, -14):
            m.box((s*48.4, yy, 50), (0.4, 10.5, 14), steel, bevel=0.3)
            m.box((s*49.0, yy, 58), (0.3, 4.0, 0.8), black, bevel=0.2)
        m.box((s*44, -112, 45), (8, 31, 1.6), black, bevel=0.8)                         # tandem fenders
        m.box((s*44, -145, 30), (6, 3.0, 12), v.paint, bevel=1.0)
        m.box((s*48, -76, 28), (3.0, 4.0, 18), steel, bevel=0.8)                        # outriggers
        m.box((s*50, -76, 9), (6, 6, 1.6), black, bevel=0.6)
        lamps(m, [(s*40, y0-3.4, 33)], (6, 0.8, 3.0), LAMP_R)
        box_decal(m, v.txt("dot", ["TBMG DOT"], (18, 19, 22), "black", size=100), s, 49.0, -38, 44, 10, maxw=78)
        box_decal(m, v.txt("heavy", ["HEAVY RECOVERY"], (18, 19, 22), "black", size=90), s, 49.0, -38, 35, 5.0, maxw=78)
        b.decal(v.txt("dot", ["TBMG DOT"], (18, 19, 22), "black", size=100), 32, 52, 6.0, sides=(s,))
    m.box((0, -100, 40), (38, 52, 2.4), C((88, 90, 98), shiny=True), bevel=0.6)         # deck
    m.box((0, -40, 70), (30, 16, 3.0), black, bevel=1.0)                                # boom turntable
    m.cyl((0, -40, 72), (0, -40, 84), 12, steel, n=20)
    for s in (1, -1):                                                                   # twin recovery booms
        m.tube([(s*11, -40, 82), (s*13, -150, 128)], 4.4, v.paint, 8)
        m.tube([(s*13, -138, 123), (s*15, -176, 138)], 2.8, steel, 8)
        m.tube([(s*11, -68, 46), (s*12, -92, 103)], 2.2, chrome, 8)                     # lift rams
        m.tube([(s*15, -176, 138), (s*15, -176, 78)], 0.45, black, 5)                   # winch cable and hook
        m.tube([(s*15, -176, 78), (s*15, -180, 72), (s*15, -176, 68), (s*15, -172, 73)], 1.0, chrome, 6)
        m.cyl((s*8, -22, 76), (s*20, -22, 76), 6.0, steel, n=16)                        # winch drums
    m.tube([(-13, -150, 128), (13, -150, 128)], 2.4, v.paint, 8)
    m.tube([(-12, -96, 104), (12, -96, 104)], 1.8, v.paint, 8)
    m.box((0, -158, 16), (8, 16, 3.0), black, bevel=0.8)                                # underlift arm
    m.box((0, -173, 16), (40, 3.2, 2.8), steel, bevel=0.8)
    for s in (1, -1):
        m.box((s*36, -179, 19), (3.0, 4.0, 6.0), black, bevel=0.8)
    m.tube([(0, -146, 34), (0, -154, 18)], 3.0, chrome, 8)
    m.box((0, y0-1.6, 33), (48, 1.6, 6.0), black, bevel=0.8)
    for i in range(-5, 6, 2):
        m.box((i*8.6, y0-3.4, 33), (2.6, 0.3, 5.6), C((250, 196, 40)), roll=32)
    plate(v, y0-3.6, 45, "back", "DOT-HVY")
    plate(v, 120.0, 27, "front", "DOT-HVY")
    for yy, fr, dual in ((72, True, False), (-90, False, True), (-134, False, True)):
        v.wheel(38.4 if fr else 43.6, yy, 20.5, 20.5, 5.4, "steel", fr, dual)
    v.lights(52, b.top_z(52, 0)+2.2, 32, AMBER_LAMP, AMBER_LAMP)
    v.head = [(31, 113, 42), (-31, 113, 42)]
    v.tail = [(40, y0-4, 33), (-40, y0-4, 33)]
    v.turnf = [(38, 113, 34.6), (-38, 113, 34.6)]
    v.turnr = [(46, y0-2, 40), (-46, y0-2, 40)]
    v.rev = [(24, y0-4, 33), (-24, y0-4, 33)]
    v.phys.append(taper_hull(8, 110, 20, 57, 44, 43))
    v.phys.append(taper_hull(8, 86, 56, 96, 43, 39, 10, 62))
    v.phys.append(taper_hull(y0, 4, 24, 68, 48, 48))
    return v


# ---------------------------------------------------------------- semi tractor (cab) and trailer
TRUCK_PAINTS = [(178, 20, 20), (26, 56, 140), (235, 235, 230), (31, 31, 33), (242, 158, 20), (26, 97, 46)]
def semi(key, police=False):
    skins = [(244, 246, 250)] if police else TRUCK_PAINTS
    v = Vehicle(key, skins)
    v.xnose = True
    m = v.m
    black, chrome, steel = C((18, 19, 22)), C(CHROME, shiny=True), C(STEEL, shiny=True)
    hood = Body(m, v.paint, 68, 150,
                w=[(68, 33), (96, 29), (130, 25), (150, 23)],
                zb=36, zs=[(68, 84), (96, 82), (130, 77), (144, 73), (150, 68)], zm=60, crown=3.0, wt=3.5).build()
    cab = Body(m, v.paint, 22, 70,
               w=[(22, 46), (60, 46), (70, 43)], zb=38, zs=[(22, 86), (70, 85)], zm=62, crown=1.0, wt=1.6,
               gh=dict(rb=21.6, rt=24, ft=56, fb=71, zr=123, wr=43, solid_rear=True,
                       windows=[[(65, 88), (55, 113), (33, 114), (33, 88)]])).build()
    interior(m, 62, 84, 43, 34, rear=False, floor=58)
    steering(v, -20, 52, 80)
    v.seat = (-20, 34, 62)
    m.box((0, -8, 90), (46, 30, 52), v.paint, bevel=8)                                  # sleeper
    for s in (1, -1):
        m.box((s*46.1, -6, 119), (0.3, 9, 6), C(GLASS_DARK), bevel=0.3)
        m.prism([(56, 123), (20, 152), (-30, 152), (-30, 141), (16, 141)], s*40, s*1, v.paint)
    seams(cab, [(68, 84), (30, 116)])
    handles(cab, [34], 80, CHROME)
    for s in (1, -1):   # steer fenders
        arc = [(100+28*math.cos(t), 22+28*math.sin(t)) for t in np.linspace(0.05, math.pi-0.05, 13)]
        for (y1, z1), (y2, z2) in zip(arc, arc[1:]):
            m.new_group()
            m.quad((s*29, y1, z1), (s*51, y1, z1), (s*51, y2, z2), (s*29, y2, z2), v.paint)
            m.quad((s*51, y1, z1), (s*51, y1, z1-4), (s*51, y2, z2-4), (s*51, y2, z2), v.paint)
        lamps(m, [(s*38, 127.6, 44)], (6, 1.4, 4), LAMP_W)
        lamps(m, [(s*47, 126.4, 44)], (2.4, 1.2, 4), LAMP_A, False)
        m.box((s*40, 118, 44), (10.5, 9, 6), v.paint, bevel=3)
    grille(m, 150.6, 62, 17, 19, frame=CHROME, bars=9, depth=1.6, vertical=True)
    m.box((0, 156, 28), (49, 5.0, 8), black if police else chrome, bevel=3)
    m.box((0, 126, 34), (22, 24, 4), black, bevel=1)
    # frame, fifth wheel, tanks, steps, stacks
    for s in (1, -1):
        m.box((s*19, -4, 33), (2.6, 116, 4.6), black, bevel=0.6)
    for y in (-110, -76, -34, 40, 96):
        m.box((0, y, 33), (19, 2.2, 2.6), black)
    m.box((0, -66, 40.9), (23, 17, 3.4), C((44, 46, 52)), bevel=1.4)
    m.box((0, -66, 45), (6, 6, 1.4), black, bevel=0.6)
    for s in (1, -1):
        m.cyl((s*42, -20, 30), (s*42, 40, 30), 12, chrome, n=18)
        for y in (-8, 26):
            m.cyl((s*42, y, 30), (s*42, y+2.4, 30), 12.6, black, n=18)
        m.box((s*48, 52, 24), (6, 11, 1.2), steel, bevel=0.6)
        m.box((s*47, 52, 37), (5, 10, 1.2), steel, bevel=0.6)
        m.box((s*43, 52, 30.5), (1.0, 8, 7.7), black, bevel=0.4)                     # step hanger
        m.box((s*32, 52, 36), (11, 1.5, 1.5), black)
        for y in (-55, -95):                                                          # fender brackets
            m.box((s*21, y, 41), (1.5, 1.5, 5), black)
            m.box((s*28, y, 45), (8, 1.5, 1.2), black)
        m.box((s*28, -120.5, 38), (9, 1.5, 1.5), black)                               # mud flap arm
        m.box((s*19, 131.5, 33), (2.6, 20.5, 4.6), black, bevel=0.6)                  # bumper horn
        m.cyl((s*48.5, -40, 44), (s*48.5, -40, 158), 4.2, chrome, n=14)
        m.cyl((s*48.5, -40, 80), (s*48.5, -40, 130), 5.0, steel, n=14)
        for y in (-55, -95):
            m.box((s*46, y, 46.6), (12, 19, 1.4), black, bevel=1.0)
        m.box((s*45, -122, 24), (10, 1.0, 16), black, bevel=0.4)
        # mirrors, air horns
        m.tube([(s*(cab.side_x(66, 108)-0.6), 66, 108), (s*56, 70, 108), (s*56, 70, 78), (s*(cab.side_x(66, 80)-0.6), 66, 80)], 0.9, chrome)
        m.box((s*57, 69.6, 94), (2.6, 2.0, 12), C((240, 242, 246)) if police else v.paint, bevel=1.4)
        m.box((s*57, 67.4, 94), (2.0, 0.3, 10), C(SILVER, shiny=True))
        m.cyl((s*20, 26, 128), (s*20, 46, 128), 1.6, chrome)
        m.cyl((s*20, 46, 128), (s*20, 52, 128), 1.6, chrome, r1=3.6)
    m.box((0, 67, 120.6), (44, 7, 0.9), black, bevel=0.6, pitch=-16)                 # visor
    for x in (-36, -18, 0, 18, 36):
        m.box((x, 58.4, 124.4), (2.2, 2.6, 1.2), C(LAMP_A, glow=True), bevel=0.8)
    for s in (1, -1):
        lamps(m, [(s*31, -119.4, 36)], (6, 0.7, 3), LAMP_R)
    m.box((0, -118, 33), (40, 1.0, 3), black)
    v.wheel(42, 100, 22, 22, 7.0, "truck", True)
    for y in (-55, -95):
        v.wheel(44, y, 22, 22, 6.0, "truck", False, True)
    v.head = [(38, 130, 44), (-38, 130, 44)]
    v.tail = [(31, -121, 36), (-31, -121, 36)]
    v.turnf = [(47, 130, 44), (-47, 130, 44)]
    v.turnr = [(38, -121, 36), (-38, -121, 36)]
    v.extra["stacks"] = [(48.5, -40, 160), (-48.5, -40, 160)]
    v.phys.append(taper_hull(-118, 158, 24, 48, 48, 48))
    v.phys.append(taper_hull(-38, 70, 48, 142, 46, 44))
    v.phys.append(taper_hull(70, 150, 48, 82, 32, 24))
    bull = Mesh()   # heavy ram bar (aggressive drivers and police)
    for s in (1, -1):
        bull.tube([(s*22, 162, 22), (s*22, 165, 40), (s*22, 162, 72)], 2.4, black)
        bull.tube([(s*22, 164, 56), (s*48, 158, 56), (s*50, 152, 50)], 2.0, black)
        bull.box((s*42, 162.2, 28), (5, 0.6, 4), C((246, 170, 20)), bevel=0.4)
    for z in (40, 56, 72):
        bull.tube([(-22, 165, z), (22, 165, z)], 2.4, black)
    if not police:
        v.bull = bull
        white = (240, 240, 240)
        cab.decal(v.txt("co", ["TBMG FREIGHT"], white, "black", size=100), 48, 72, 8.0, maxw=38)
        for s in (1, -1):
            flat_decal(m, v.txt("dot", ["MAIN CITY, USA", "USDOT 1871977"], white, "bold", size=70), (s*46.3, -8, 66), 34, "right" if s > 0 else "left")
        plate(v, 161.4, 22, "front", "TRK-018")
        return v
    m.extend(bull)
    for s in (1, -1):
        face = "right" if s > 0 else "left"
        flat_decal(m, v.txt("mcpd", ["MCPD"], ROYAL, size=190), (s*46.35, -8, 100), 38, face)
        flat_decal(m, v.txt("motto", ["CONTAIN", "PROSECUTION", "RESISTING"], ROYAL, "bold", size=72), (s*46.35, -8, 76), 32, face)
        m.box((s*46.25, -8, 88), (0.15, 29, 1.6), C(ROYAL))
        cab.band(C(ROYAL), 24, 68, 78, 82, sides=(s,))
        cab.decal(v.badge(), 50, 68, 22, sides=(s,), off=0.7)
        hood.band(C(ROYAL), 72, 140, lambda y: 74-(y-72)*0.12, lambda y: 77.4-(y-72)*0.12, sides=(s,))
        hood.decal(v.txt("tbmg", ["TBMG"], ROYAL, "black", size=90), 82, 67, 6, sides=(s,))
    hood.top_decal(v.txt("police", ["POLICE"], ROYAL, "black", size=90), 134, 34)
    plate(v, 169.0, 28, "front")
    v.lights(8, 153, 30, BLUE_LAMP, RED_LAMP)    # on top of the sleeper roof
    v.grille_strobes(168, 56, 16, BLUE_LAMP, RED_LAMP)
    return v


ADS = [
    ((18, 72, 138), (255, 240, 90), "WE SELL POISONED WATER!", "100% CERTIFIED BEST WATER IN THE WORLD! (Totally Legal!)"),
    ((148, 22, 22), (255, 228, 75), "FREE MONEY INSIDE THIS TRUCK!", "Do NOT step in front of truck. Zero refunds. No money inside."),
    ((185, 32, 24), (255, 235, 65), "HOT DOGS - 50% OFF!!", "ORIGINALLY $100.00 -> NOW $20.99!! (DON'T CHECK OUR MATH)"),
    ((34, 38, 48), (115, 230, 255), "INVISIBLE BRICKS - $499 EACH!", "IF YOU CAN'T SEE THEM, THAT MEANS THEY'RE WORKING!"),
    ((165, 92, 18), (255, 248, 175), "EAT MORE ASBESTOS CEREAL!", "DOCTOR APPROVED*  (*Our doctor is a Headcrab)"),
    ((22, 54, 112), (255, 255, 255), "TBMG AIRLINES: ONLY 2 CRASHES A WEEK!", "Voted #1 Safest Airline in Main City (By Ourselves!)"),
    ((28, 92, 46), (255, 235, 72), "BUY 1 CAR, PAY FOR 3!!", "0% WORKING BRAKES GUARANTEED - MAIN CITY MOTORS"),
    ((98, 22, 118), (155, 255, 80), "BATTERY ACID ENERGY DRINK!", "100% ORGANIC LEAD & RADIOACTIVE FLAVOR - LEGAL IN MAIN CITY!"),
]


def ad_image(i):
    bg, fg, title, line = ADS[i]
    im = Image.new("RGBA", (1024, 256), bg+(255,))
    d = ImageDraw.Draw(im)
    d.rectangle((14, 14, 1009, 241), outline=(255, 255, 255, 255), width=6)
    for text, size, y, col in ((title, 74, 82, fg), (line, 36, 182, (240, 244, 248))):
        while font("black", size).getlength(text) > 960:
            size -= 2
        d.text((512, y), text, font=font("black", size), fill=col+(255,), anchor="mm")
    return im


def trailer():
    v = Vehicle("trailer", [(232, 234, 238)])
    v.xnose = True
    m = v.m
    white, black, alu = v.paint, C((18, 19, 22)), C(SILVER, shiny=True)
    m.box((0, -18, 100), (52, 176, 52), white, bevel=2.0)
    for s in (1, -1):
        for z in (50, 150):
            m.box((s*52.2, -18, z), (0.6, 176, 2.0), alu, bevel=0.3)
        for y in np.arange(-188, 156, 24):
            m.box((s*52.15, float(y), 100), (0.2, 0.5, 48), C((200, 204, 212)))
        m.box((s*31, -18, 46), (2.6, 174, 3.0), black)
        m.box((s*30, 82, 26), (2.2, 2.2, 22), black)                                  # landing gear
        m.box((s*30, 82, 4), (5, 5, 1.4), black, bevel=0.6)
        m.box((s*44, -190, 22), (10, 0.8, 20), black, bevel=0.3)
        m.box((s*48, -40, 34), (2.0, 62, 2.0), alu, bevel=0.6)
        m.box((s*48, -40, 22), (2.0, 62, 2.0), alu, bevel=0.6)
        # advert panel: uv covers the whole texture, one material per skin
        m.new_group()
        y0, y1, z0, z1, x = -150, 120, 62, 132, s*52.9
        a = (x, y0 if s > 0 else y1, z1)
        bb = (x, y1 if s > 0 else y0, z1)
        c = (x, y1 if s > 0 else y0, z0)
        d = (x, y0 if s > 0 else y1, z0)
        m.quad(a, bb, c, d, ("trailer_ad1", (0, 0)), [(0, 0), (1, 0), (1, 1), (0, 1)])
    m.box((0, -140, 38), (34, 46, 5), black, bevel=1.0)
    for s in (1, -1):   # fleet stripes, repainted in game to match the tractor
        m.box((s*52.4, -18, 56), (0.3, 172, 3.2), ("trailer_stripe", (0.5, 0.5)))
        m.box((s*52.4, -18, 141), (0.3, 172, 3.2), ("trailer_stripe", (0.5, 0.5)))
    m.box((0, -194.6, 100), (0.5, 0.4, 50), black)
    for x in (-30, -10, 10, 30):
        m.tube([(x, -194.8, 52), (x, -194.8, 148)], 0.6, alu)
    for i in range(-5, 6, 2):
        m.box((i*8.6, -195.4, 32), (4.3, 0.5, 3.0), C((220, 40, 36)))
    m.box((0, -195, 32), (50, 0.4, 3.0), C((236, 238, 242)))
    for s in (1, -1):
        lamps(m, [(s*42, -196, 52)], (6, 0.7, 3), LAMP_R)
        m.box((s*42, -194.6, 52), (7, 1.2, 4), black)                        # tail lamp housing
        m.box((s*31, -190, 36), (2, 5.4, 4), black)                          # underride bar bracket
        m.box((s*37, -188, 40), (9, 2.4, 1.2), black)                        # mud flap arm
        for y in (-80, -28, 24):                                             # side guard hangers
            m.box((s*48, y, 35), (1.2, 1.2, 14), black)
    m.box((0, 135, 45.8), (24, 24, 2.6), black, bevel=0.8)
    for y in (-118, -162):
        v.wheel(44, y, 22, 22, 6.0, "truck", False, True)
    v.tail = [(42, -198, 52), (-42, -198, 52)]
    v.turnr = [(49, -198, 44), (-49, -198, 44)]
    v.phys.append(taper_hull(-195, 158, 44, 152, 52, 52))
    return v


def wrap_decal(m, rect, s, r, zc, y, h, width, dz=0):
    """Lettering wrapped onto the side of a round tank (radius r, centre height zc), dz above its middle."""
    u0, v0, u1, v1, asp = rect
    if h*asp > width: h = width/asp
    w = h*asp
    half = math.asin(min(h/2/r, 0.95))
    m.new_group()
    n = 8
    def P(i, j):
        a = math.asin(dz/r) + half - 2*half*j/n
        return (s*(r+0.65)*math.cos(a), y + s*(i-0.5)*w, zc + (r+0.65)*math.sin(a))     # just over the hoops
    uv = lambda i, j: (u0 + (u1-u0)*i, v0 + (v1-v0)*j/n)
    for j in range(n):
        m.quad(P(0, j), P(1, j), P(1, j+1), P(0, j+1), ("decal", (0, 0)), [uv(0, j), uv(1, j), uv(1, j+1), uv(0, j+1)])

def hazard_placard():
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(128, 4), (252, 128), (128, 252), (4, 128)], fill=(200, 28, 28, 255), outline=(255, 255, 255, 255))
    d.line([(128, 18), (238, 128), (128, 238), (18, 128), (128, 18)], fill=(255, 255, 255, 255), width=5)
    for text, size, yy in (("FLAMMABLE", 30, 128), ("3", 48, 196), ("1203", 36, 76)):
        d.text((128, yy), text, font=font("black", size), fill=(255, 255, 255, 255), anchor="mm")
    return im

# ---- the tank after it has blown up: burnt, swollen, ripped open with the metal peeled back
CHAR, RUSTED, SOOT, SCORCHED, INNER = (20, 18, 18), (104, 66, 46), (58, 50, 46), (128, 124, 122), (34, 24, 20)
HOLE_A, HOLE_Y, HOLE_HA, HOLE_HY = math.radians(78), -26.0, math.radians(92), 92.0


def hole_dist(a, y):
    """Below 1 is inside the rip. a = angle round the tank (90 degrees = top)."""
    da = (a - HOLE_A + math.pi) % (2*math.pi) - math.pi
    return math.hypot(da/HOLE_HA, (y - HOLE_Y)/HOLE_HY)


def facing(m, a, b, c, mat, want):
    """A triangle wound so it is seen from the `want` side."""
    if np.dot(np.cross(np.subtract(b, a), np.subtract(c, a)), want) < 0:
        b, c = c, b
    m.tri(a, b, c, mat)


def blown_tank(m, R, ZC, y0, y1):
    rng = np.random.default_rng(11)
    NA, NY = 32, 28
    out = lambda a: (math.cos(a), 0.0, math.sin(a))
    back = lambda a: (-math.cos(a), 0.0, -math.sin(a))

    def pt(a, y, r):
        return (r*math.cos(a), y, ZC + r*math.sin(a))

    grid = {}
    for i in range(NA):
        for j in range(NY+1):
            a, y = 2*math.pi*i/NA, y0 + (y1-y0)*j/NY
            if 0 < j < NY and hole_dist(a, y) < 1.6:     # ragged edge
                a += rng.uniform(-0.09, 0.09)
                y += rng.uniform(-5.0, 5.0)
            swell = 1.0 + 0.11*max(0.0, 1.75 - hole_dist(a, y))
            grid[i, j] = (a, y, R*swell)
    shell = m.new_group()
    inside = m.new_group()
    for i in range(NA):
        for j in range(NY):
            q = [grid[i, j], grid[(i+1) % NA, j], grid[(i+1) % NA, j+1], grid[i, j+1]]
            for tri in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                ax = math.atan2(sum(math.sin(p[0]) for p in tri), sum(math.cos(p[0]) for p in tri))
                ay = sum(p[1] for p in tri)/3
                d = hole_dist(ax, ay)
                if d < 1.0:
                    continue
                col = (CHAR if d < 1.22 else RUSTED if d < 1.45 else SOOT if d < 1.9 else SCORCHED)
                if col is SCORCHED and rng.random() < 0.28:
                    col = SOOT
                m.group = shell
                facing(m, *[pt(*p) for p in tri], C(col), out(ax))
                m.group = inside
                facing(m, *[pt(p[0], p[1], p[2]-1.8) for p in tri], C(INNER), back(ax))
    # metal petals folded back out of the rip
    n = 17
    for k in range(n):
        t = 2*math.pi*k/n
        def edge(tt, scale, lift):
            a = HOLE_A + math.cos(tt)*HOLE_HA*scale
            y = min(max(HOLE_Y + math.sin(tt)*HOLE_HY*scale, y0+3), y1-3)
            return pt(a, y, R*(1.0 + 0.11*0.75) + lift), a
        (p0, a0), (p1, a1) = edge(t - 0.17, 1.04, 0), edge(t + 0.17, 1.04, 0)
        tip, a2 = edge(t + float(rng.uniform(-0.15, 0.15)), float(rng.uniform(1.12, 1.5)), float(rng.uniform(10, 34)))
        m.new_group()
        facing(m, p0, p1, tip, C(CHAR if k % 3 else RUSTED), out(a2))
        m.new_group()
        facing(m, p0, p1, tip, C(INNER), back(a2))
    # two big slabs blown straight up
    for base_y, lean, h in ((-66.0, -28.0, 52.0), (22.0, 34.0, 40.0)):
        a = math.radians(34 if lean > 0 else 130)
        p0, p1 = pt(a, base_y-22, R+3), pt(a, base_y+20, R+3)
        p2 = (p1[0] + lean, base_y+8, p1[2] + h)
        p3 = (p0[0] + lean*0.7, base_y-30, p0[2] + h*0.62)
        for col, side in ((SOOT, out(a)), (INNER, back(a))):
            m.new_group()
            facing(m, p0, p1, p2, C(col), side)
            facing(m, p0, p2, p3, C(col), side)
    # torn baffle walls you can see inside
    for by in (-68.0, 14.0):
        arc = [math.radians(x) for x in range(180, 361, 20)]
        rim = [pt(a, by, R-3) for a in arc]
        jag = [pt(a, by + float(rng.uniform(-6, 6)), R*float(rng.uniform(0.15, 0.6))) for a in arc]
        for k in range(len(arc)-1):
            for col, side in ((RUSTED, (0, 1, 0)), (INNER, (0, -1, 0))):
                m.new_group()
                facing(m, rim[k], rim[k+1], jag[k+1], C(col), side)
                facing(m, rim[k], jag[k+1], jag[k], C(col), side)


def tanker(wreck=False):
    v = Vehicle("tanker_wreck" if wreck else "tanker", [(206, 212, 222)])
    v.xnose = True
    m = v.m
    steel, black, alu = C((206, 212, 222), shiny=True), C((18, 19, 22)), C(SILVER, shiny=True)
    R, ZC, y0, y1 = 46.0, 102.0, -174.0, 136.0
    dome = C(SOOT) if wreck else steel
    if wreck:
        blown_tank(m, R, ZC, y0, y1)
    else:
        m.cyl((0, y0, ZC), (0, y1, ZC), R, steel, n=28, caps=False)
    for a, b in ((y0, y0-12), (y1, y1+12)):                                 # domed ends
        m.cyl((0, a, ZC), (0, (a+b)/2, ZC), R, dome, n=28, caps=False, r1=R*0.88)
        m.cyl((0, (a+b)/2, ZC), (0, b, ZC), R*0.88, dome, n=28, r1=R*0.55)
    for y in (y0+1.6, -96, -18, 60, y1-1.6):                                # reinforcing hoops
        if not wreck:
            m.cyl((0, y-1.6, ZC), (0, y+1.6, ZC), R+0.5, alu, n=28, caps=False)
            continue
        for i in range(24):
            t0, t1 = 2*math.pi*i/24, 2*math.pi*(i+1)/24
            if hole_dist((t0+t1)/2, y) > 1.12:
                r0 = (R+0.8)*(1 + 0.11*max(0, 1.75-hole_dist(t0, y)))
                r1 = (R+0.8)*(1 + 0.11*max(0, 1.75-hole_dist(t1, y)))
                m.tube([(r0*math.cos(t0), y, ZC+r0*math.sin(t0)), (r1*math.cos(t1), y, ZC+r1*math.sin(t1))], 1.4, C(RUSTED), 6)
    for y in (-130, -18, 100):                                              # saddles down to the frame
        m.box((0, y, 54), (33, 9, 9), black, bevel=2.0)
    for s in (1, -1):
        m.box((s*31, -18, 46), (2.6, 174, 3.0), black)
        m.box((s*30, 82, 26), (2.2, 2.2, 22), black)                        # landing gear
        m.box((s*30, 82, 4), (5, 5, 1.4), black, bevel=0.6)
        m.box((s*44, -190, 22), (10, 0.8, 20), black, bevel=0.3)
        m.tube([(s*34, -40, 40), (s*34, 30, 40)], 4.0, black, 10)           # discharge pipes
        m.tube([(s*9, -189, 30), (s*9, -189, ZC+R+9), (s*9, -150, ZC+R+9)], 0.9, alu, 6)   # rear ladder
        if wreck:
            continue
        m.tube([(s*9, -150, ZC+R+9), (s*9, 120, ZC+R+9)], 0.7, alu, 6)      # catwalk rails
        for y in range(-150, 121, 45):
            m.tube([(s*9, y, ZC+R-1), (s*9, y, ZC+R+9)], 0.6, alu, 6)
        wrap_decal(m, v.txt("fuel", ["TBMG FUEL CO."], (26, 56, 140), "black", size=120), s, R, ZC, -30, 17, 150)
        wrap_decal(m, v.txt("danger", ["DANGER  -  HIGHLY FLAMMABLE"], (190, 24, 24), "black", size=90), s, R, ZC, -30, 7.5, 140, dz=-20)
        wrap_decal(m, v.atlas.add("haz", hazard_placard()), s, R, ZC, 93, 27, 40)
        m.box((s*31.6, -18, 56), (0.3, 172, 2.6), ("trailer_stripe", (0.5, 0.5)))
    if wreck:                                                                 # walkway torn loose
        m.box((-30, 66, ZC+R+12), (9, 44, 0.8), C(SOOT), roll=-38, pitch=9)
        m.tube([(9, 40, ZC+R+4), (26, 8, ZC+R+30), (44, -6, ZC+R+22)], 0.8, C(SOOT), 6)
    else:
        m.box((0, -10, ZC+R+0.6), (10, 140, 0.8), black)                        # walkway and filler hatches
        for y in (-110, -20, 70):
            m.cyl((0, y, ZC+R), (0, y, ZC+R+4.5), 9, alu, n=18)
    for z in range(40, 150, 13):
        m.tube([(-9, -189, z), (9, -189, z)], 0.6, alu, 5)
    if not wreck:
        flat_decal(m, v.atlas.add("haz", hazard_placard()), (0, -186.6, ZC), 28, "back")
    for i in range(-5, 6, 2):
        m.box((i*8.6, -195.4, 32), (4.3, 0.5, 3.0), C((220, 40, 36)))
    m.box((0, -195, 32), (50, 0.4, 3.0), C((236, 238, 242)))
    for s in (1, -1):
        lamps(m, [(s*42, -196, 52)], (6, 0.7, 3), LAMP_R)
        m.box((s*42, -192, 46), (8, 4, 2), black)
        m.box((s*31, -190, 36), (2, 5.4, 8), black)                          # underride bar bracket
        m.box((s*37, -188, 42), (9, 2.4, 1.8), black)                        # mud flap arm
    m.box((0, 135, 45), (30, 24, 1.6), black, bevel=0.8)
    for y in (-118, -162):
        v.wheel(44, y, 22, 22, 6.0, "truck", False, True)
    v.tail = [(42, -198, 52), (-42, -198, 52)]
    v.turnr = [(49, -198, 44), (-49, -198, 44)]
    v.phys.append(taper_hull(-186, 148, 40, 136 if wreck else 148, 46, 40))
    return v


# ---------------------------------------------------------------- DOT flatbed tow truck
TOW_BED = dict(y0=-206.0, y1=-2.0, top=43.0)     # sv_tbmg_dot.lua loads the car at (0, -104, 43)


def towtruck():
    v = Vehicle("tow_truck", [(244, 140, 18)])
    m = v.m
    b = cab_front(v)
    black, chrome, steel = C((18, 19, 22)), C(CHROME, shiny=True), C(STEEL, shiny=True)
    y0, y1, top = TOW_BED["y0"], TOW_BED["y1"], TOW_BED["top"]
    mid, half = (y0+y1)/2, (y1-y0)/2
    for s in (1, -1):
        m.box((s*20, (y0+8)/2, 29), (3.2, (8-y0)/2, 4.0), black)                      # frame rails
        m.box((s*45, mid, top+1.6), (1.4, half, 2.2), v.paint, bevel=0.6)             # bed side rails
        m.box((s*45.4, mid, top-3.6), (0.8, half, 2.0), black)
        m.box((s*42, -44, 30), (5, 22, 8), v.paint, bevel=1.4)                        # tool boxes
        m.box((s*47.2, -44, 33), (0.4, 14, 0.8), chrome, bevel=0.3)
        m.box((s*43, -140, 37.6), (7, 27, 1.0), black, bevel=0.6)                     # fenders
        for y in (-196, -150, -104, -58, -12):
            lamps(m, [(s*46.6, y, top-3.6)], (1.0, 3.0, 1.2), LAMP_A, False)
    m.box((0, mid, top-1.6), (44, half, 1.6), C((88, 90, 98), shiny=True), bevel=0.4)  # deck
    for k in range(int(half*2/18)):
        m.box((0, y0+12+k*18, top+0.1), (40, 1.0, 0.25), C((50, 52, 58)))             # grip strips
    for x in (-38, -19, 0, 19, 38):                                                   # headboard
        m.tube([(x, -1, top), (x, -1, 82)], 1.2, black, 8)
    for z in (60, 82):
        m.tube([(-40, -1, z), (40, -1, z)], 1.4, black, 8)
    m.cyl((-14, -8, top+5), (14, -8, top+5), 4.4, steel)                              # winch
    for s in (1, -1):
        m.box((s*16, -8, top+4), (1.6, 6, 5), black, bevel=0.8)
    m.tube([(0, -10, top+2), (0, -36, top+0.8)], 0.35, chrome, 5)
    m.box((0, y0-2.4, 35), (46, 2.4, 4.4), black, bevel=1.0)                          # tail board
    for i in range(-4, 5):
        m.box((i*10, y0-5.0, 35), (2.6, 0.3, 4.2), C((250, 196, 40)), roll=32)
    for s in (1, -1):
        lamps(m, [(s*40, y0-5.2, 25)], (6, 0.8, 2.6), LAMP_R)
        m.box((s*40, y0-2.6, 26), (7, 2.0, 3.4), black)
        b.decal(v.txt("dot", ["TBMG DOT"], (18, 19, 22), "black", size=100), 24, 43, 6.4, sides=(s,))
        b.decal(v.txt("tow", ["TOWING  -  511"], (18, 19, 22), "bold", size=80), 24, 35.6, 3.8, sides=(s,))
    plate(v, y0-5.6, 26, "back", "DOT-511")
    plate(v, 109.4, 21.6, "front", "DOT-511")
    v.lights(19, b.top_z(19, 0)+2.2, 26, AMBER_LAMP, AMBER_LAMP)
    for y, fr, dual in ((68, True, False), (-140, False, True)):
        v.wheel(37.4 if fr else 41.4, y, 17.5, 17.5, 4.6, "steel", fr, dual)
    v.tail = [(40, y0-6, 25), (-40, y0-6, 25)]
    v.turnr = [(46, y0-4, 33), (-46, y0-4, 33)]
    v.rev = [(28, y0-6, 25), (-28, y0-6, 25)]
    v.phys.append(taper_hull(4, 106, 16, 51, 40, 38))
    v.phys.append(taper_hull(5, 60, 50, 86, 39, 36, 7, 32))
    v.phys.append(taper_hull(y0, y1, 22, top, 45, 45))
    return v
