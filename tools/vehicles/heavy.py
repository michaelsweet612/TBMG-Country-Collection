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
    plate(v, -112.5, 40)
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
        b.decal(v.txt("sub", ["HOMICIDE & CRIME SCENE", "CLEAN-UP UNIT"], (226, 228, 232), "bold", size=64), -40, 56.0, 7.0, maxw=62)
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
    plate(v, -112.6, 34)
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
    plate(v, y0-7.0, 28)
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
    wx, z0, z1 = w/2-7, h-27, h-7                                    # the window
    m.box((cx, -0.2, z0/2), (w/2-0.25, 1.1, z0/2-0.1), v.paint, bevel=0.5)
    m.box((cx, -0.2, (z1+h-0.2)/2), (w/2-0.25, 1.1, (h-0.2-z1)/2), v.paint, bevel=0.5)
    for k in (1, -1):
        m.box((cx+k*(w/2-0.25+wx)/2, -0.2, (z0+z1)/2), ((w/2-0.25-wx)/2, 1.1, (z1-z0)/2), v.paint, bevel=0.4)
    m.quad((cx-wx, -0.2, z0), (cx+wx, -0.2, z0), (cx+wx, -0.2, z1), (cx-wx, -0.2, z1), GLASS)
    for y in (-1.45, 1.0):
        m.tube([(cx-wx, y, z0), (cx+wx, y, z0), (cx+wx, y, z1), (cx-wx, y, z1)], 0.6, C(BLACK), 6, closed=True)
    m.box((cx, -1.45, 6), (w/2-1, 0.2, 3.0), C(RED))
    flat_decal(m, v.atlas.add("star", star_of_life()), (cx, -1.75, h-42), 17, "back")
    m.box((-side*(w-4.5), -2.0, 26), (0.9, 0.7, 4.6), C(CHROME, shiny=True), bevel=0.4)
    for zz in (10, h-10):
        m.cyl((-side*0.8, -1.2, zz-4), (-side*0.8, -1.2, zz+4), 1.1, C(CHROME, shiny=True))
    return v


# ---------------------------------------------------------------- the EMS stretcher
def stretcher(low=False):
    """Origin on the floor under the middle, head at +Y. Mattress top: 31 up, 10 folded."""
    v = Vehicle("stretcher_low" if low else "stretcher", [(232, 234, 238)])
    m = v.m
    chrome, black = C(CHROME, shiny=True), C((24, 25, 30))
    top = 10.0 if low else 31.0
    deck = top - 3.0
    for s in (1, -1):
        m.tube([(s*11, -37, deck-1), (s*11, 37, deck-1)], 1.0, chrome, 8)              # frame
        m.tube([(s*12.4, -30, deck+1.5), (s*12.4, -26, deck+4.5), (s*12.4, 16, deck+4.5), (s*12.4, 20, deck+1.5)], 0.6, chrome, 6)
        for y in (-32, 32):
            m.cyl((s*8.6, y, 2.4), (s*11.4, y, 2.4), 2.4, black, n=12)                 # wheels
            if not low:
                m.tube([(s*10, y, 3.5), (s*10, y*0.55, deck-2)], 0.9, chrome, 8)       # legs
                m.tube([(s*10, y*0.55, 3.5), (s*10, y, deck-2)], 0.7, chrome, 6)
            else:
                m.tube([(s*10, y, 3.0), (s*10, y*0.55, deck-1.5)], 0.9, chrome, 8)
    for y in (-37, 37):
        m.tube([(-11, y, deck-1), (11, y, deck-1)], 1.0, chrome, 8)
    m.box((0, 0, deck+0.2), (10.6, 36, 0.7), black, bevel=0.3)
    m.box((0, 0, top-1.2), (10, 35.5, 1.4), C((232, 234, 238)), bevel=1.2)             # mattress
    m.box((0, 29, top+0.9), (7.5, 6, 1.0), C((250, 250, 252)), bevel=0.9)              # pillow
    m.box((0, -36.6, top-1.2), (10.4, 0.8, 2.2), C((200, 40, 44)), bevel=0.4)
    return v


# ---------------------------------------------------------------- the paramedics' heart monitor
def heart_monitor():
    """Sits on the ground, origin under the middle, screen facing +Y. The game draws the trace on it."""
    v = Vehicle("heart_monitor", [(232, 148, 28)])
    m = v.m
    orange, black, dark = C((232, 148, 28)), C((18, 19, 22)), C((48, 50, 58))
    m.box((0, 0, 6.0), (7.5, 3.6, 5.6), orange, bevel=1.4)                       # case
    m.box((0, 0, 0.5), (7.8, 3.9, 0.5), black, bevel=0.3)                        # rubber foot
    m.box((-1.2, 3.55, 6.8), (5.6, 0.35, 3.9), black, bevel=0.2)                 # screen bezel
    m.box((-1.2, 3.92, 6.8), (5.0, 0.05, 3.3), C((6, 22, 14)))                   # screen
    for z, col in ((9.2, (60, 190, 90)), (7.0, (226, 228, 232)), (4.8, (206, 44, 46))):
        m.cyl((5.9, 3.5, z), (5.9, 4.2, z), 0.75, C(col), n=10)                  # buttons
    m.box((-1.2, 3.7, 1.9), (5.0, 0.25, 0.7), dark, bevel=0.15)                  # lead sockets
    m.tube([(-5.2, 0, 11.2), (-4.4, 0, 13.6), (4.4, 0, 13.6), (5.2, 0, 11.2)], 0.75, black, 8)   # handle
    for s in (1, -1):
        m.box((s*8.3, 0, 5.2), (0.9, 2.9, 3.8), dark, bevel=0.6)                 # lead pouches
    return v


# ---------------------------------------------------------------- the coroner's body bag
def body_bag():
    """A full black bag lying on the ground, origin under the middle, head at +Y. Only colours
    already in the palette, so no other model's colours move."""
    v = Vehicle("body_bag", [(18, 19, 22)])
    m = v.m
    black, fold, zip_ = C((18, 19, 22)), C((48, 50, 58)), C(SILVER)
    #          y,  half width, height  (feet, legs, hips, chest, shoulders, neck, head)
    shape = [(-37, 3.0, 2.0), (-35, 7.0, 8.0), (-31, 7.4, 8.4), (-23, 7.6, 6.4), (-12, 9.4, 7.8), (-2, 11.0, 9.0),
             (9, 11.6, 10.6), (19, 12.6, 9.2), (24, 7.8, 6.8), (29, 8.6, 10.0), (34, 7.6, 8.6), (37, 3.0, 2.6)]
    n = 12
    rings = []
    for y, w, h in shape:
        rings.append([(w * math.cos(math.pi * i / n), y, 0.3 + h * abs(math.sin(math.pi * i / n)) ** 0.75)
                      for i in range(n + 1)])
    m.new_group()
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            m.quad(a[i], b[i], b[i + 1], a[i + 1], black)
        m.quad(a[n], b[n], b[0], a[0], black)                     # underneath
    for ring, out in ((rings[0], 1), (rings[-1], -1)):            # both ends closed
        m.new_group()
        mid = (0, ring[0][1], 1.2)
        for i in range(n):
            if out > 0: m.tri(mid, ring[i], ring[i + 1], black)
            else: m.tri(mid, ring[i + 1], ring[i], black)
    m.tube([(0, y, h + 0.45) for y, w, h in shape[1:-1]], 0.45, zip_, 6)          # zip, head to foot
    m.box((0, 34.2, 9.6), (0.9, 1.3, 0.5), zip_, bevel=0.2)                       # zip pull
    for y, w, h in (shape[2], shape[4], shape[6]):                                # carrying straps
        for s in (1, -1):
            m.tube([(s*w*0.93, y - 4, 2.6), (s*(w + 2.2), y - 2, 1.0), (s*(w + 2.2), y + 2, 1.0), (s*w*0.93, y + 4, 2.6)],
                   0.6, fold, 6)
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
    plate(v, y0-7.2, 30)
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
# Built to the reference photo: a red long-hood conventional with a sleeper and a heavy
# integrated wrecker body.  Brand names are made up (Petersbuilt cab, Jerry-Dan body).
WRECK_RED = (204, 20, 26)

def side_text(m, rect, x, c, width, tilt=0.0):
    """Lettering on both flat sides at |x|, optionally leaning with a part (tilt: rise per unit toward the tail)."""
    u0, v0, u1, v1, asp = rect
    h = width/asp
    for s in (1, -1):
        def P(a, b):
            y = c[0] + s*(a-0.5)*width
            return (s*x, y, c[1] + (c[0]-y)*tilt + (0.5-b)*h)
        m.new_group()
        m.quad(P(0, 0), P(1, 0), P(1, 1), P(0, 1), ("decal", (0, 0)), [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])


def heavywrecker():
    v = Vehicle("heavy_wrecker", [WRECK_RED])
    m = v.m
    red = v.paint
    black, chrome, steel = C((18, 19, 22)), C(CHROME, shiny=True), C(STEEL, shiny=True)
    dred, white = C((150, 12, 18)), C((236, 240, 246), glow=True)
    plate_floor = C((168, 172, 180), shiny=True)
    silver_txt = (236, 238, 244)

    # ---- frame
    for s in (1, -1):
        m.box((s*20, 10, 30), (3.4, 140, 6.0), black)

    # ---- wrecker body: deck box over the tandem, lockers down to the rails between the arches
    y0, y1, hw = -138.0, 26.0, 48.0
    m.box((0, (y0+y1)/2, 62), (hw, (y1-y0)/2, 16), red, bevel=2.0)
    m.box((0, (-44+y1)/2, 37), (hw, (y1+44)/2, 9.6), red, bevel=1.0)
    arches = (-112.0, -68.0)
    R = 24.0
    t0 = math.asin(8.0/R)
    for s in (1, -1):
        x = s*(hw-0.3)
        for wc in arches:
            m.box((s*23, wc, 40), (0.8, 23, 6), C((12, 12, 14)))                           # dark wheel well
            pts = [(wc + R*math.cos(t), 21 + R*math.sin(t)) for t in np.linspace(t0, math.pi-t0, 16)]
            m.new_group()
            for (ya, za), (yb, zb) in zip(pts, pts[1:]):                                   # body side round the arch
                m.quad((x, ya, za), (x, yb, zb), (x, yb, 47), (x, ya, 47), red)
            m.tube([(s*(hw+0.6), y, z) for y, z in pts], 1.3, chrome, 8)                   # chrome fender trim
        for ya, yb in ((y0, -134.8), (-89.2, -90.8), (-45.2, -43)):                        # body between the arches
            ya, yb = min(ya, yb), max(ya, yb)
            m.quad((x, ya, 29), (x, yb, 29), (x, yb, 47), (x, ya, 47), red)

        # roll-up doors in chrome frames
        for ya, yb, z0, z1 in ((-133, -92, 52, 69), (-89, -49, 52, 69), (-43, -14, 31, 73), (-10, 5, 31, 73), (8, 24, 31, 73)):
            m.box((s*(hw+0.2), (ya+yb)/2, (z0+z1)/2), (0.3, (yb-ya)/2, (z1-z0)/2), red, bevel=0.2)
            for k in range(1, int((z1-z0)/3.0)):
                m.tube([(s*(hw+0.55), ya+0.8, z0+k*3.0), (s*(hw+0.55), yb-0.8, z0+k*3.0)], 0.22, dred, 4)
            m.tube([(s*(hw+0.8), ya, z0), (s*(hw+0.8), yb, z0), (s*(hw+0.8), yb, z1), (s*(hw+0.8), ya, z1)],
                   0.55, chrome, 6, closed=True)
            m.tube([(s*(hw+1.3), ya+1.5, z0+3), (s*(hw+1.3), yb-1.5, z0+3)], 0.7, chrome, 6)   # latch rod
            for yy in (ya+4, (ya+yb)/2, yb-4):
                m.box((s*(hw+1.2), yy, z0+3), (0.6, 0.9, 1.5), black, bevel=0.3)
        m.box((s*(hw+0.4), (-43+y1)/2, 28.6), (0.6, (y1+43)/2, 1.8), chrome, bevel=0.6)        # chrome sill
        for yy in (-130, -112, -94, -50, -36, -20, -4, 12):                                   # oval marker lamps
            m.cyl((s*(hw-0.2), float(yy), 75.6), (s*(hw+0.9), float(yy), 75.6), 1.5, chrome, n=12)
            m.cyl((s*(hw+0.9), float(yy), 75.6), (s*(hw+1.1), float(yy), 75.6), 0.9, white, n=10)
        for yy in (-90, -46):
            m.box((s*(hw+0.5), yy, 49.6), (0.5, 2.6, 1.3), white, bevel=0.5)
        m.box((s*42, y0-2.6, 25), (6.4, 0.7, 11), black, bevel=0.4)                          # mud flaps
        flat_decal(m, v.txt("flap", ["JERRY-DAN"], (220, 30, 34), "serif", size=80), (s*42, y0-3.45, 22), 11.6, "back")

    side_text(m, v.txt("jd", ["JERRY-DAN"], silver_txt, "serif", size=100), hw+0.95, (-70, 73.6), 25)
    m.box((0, -54, 78.6), (hw-3, 66, 0.7), plate_floor, bevel=0.3)                            # diamond plate deck

    # ---- tail: body end with lamp strips
    for s in (1, -1):
        m.box((s*44, y0-0.6, 52), (3.6, 0.8, 22), chrome, bevel=0.6)
        for zz in (68, 60):
            m.box((s*44, y0-1.6, zz), (2.0, 0.6, 3.0), C(LAMP_R, glow=True), bevel=0.6)
        for zz in (50, 42):
            m.box((s*44, y0-1.6, zz), (2.0, 0.6, 3.0), white if zz == 42 else C(LAMP_A, glow=True), bevel=0.6)

    # ---- rear recovery unit: black spade legs, red crossbar, underlift with forks
    for s in (1, -1):
        m.box((s*31, -147, 48), (6.5, 7.5, 32), black, bevel=1.2)
        m.box((s*31, -152, 12), (7.5, 9, 4.5), black, bevel=1.0)
        m.tube([(s*31, -155, 60), (s*31, -156.5, 52), (s*31, -155, 46)], 2.0, red, 8)        # D rings
        m.tube([(s*16, -146, 34), (s*16, -160, 17)], 2.6, black, 8)
    m.box((0, -147, 83), (47, 3.6, 3.6), red, bevel=1.0)
    for s in (1, -1):
        m.box((s*51, -147, 83), (4.0, 2.6, 2.6), red, bevel=0.6)
        m.cyl((s*40, -151.2, 83), (s*40, -149.6, 83), 2.2, chrome, n=12)
    m.box((0, -161, 17), (9, 17, 4.0), black, bevel=1.0)                                     # underlift boom
    m.box((0, -177, 17), (40, 3.4, 3.2), black, bevel=0.8)                                   # crossbar
    for s in (1, -1):
        m.box((s*34, -180, 20), (4.0, 4.0, 6.5), red, bevel=0.8)                             # forks
        m.box((s*34, -186, 14.6), (4.0, 3.4, 1.4), red, bevel=0.5)
    m.box((0, -139.5, 30), (30, 2.0, 7.0), black, bevel=0.8)

    # ---- the boom
    def beam(pts, w, mat):
        m.prism(pts, -w, w, mat)
    beam([(-12, 79), (-12, 98), (-40, 100), (-40, 79)], 16, black)                            # pedestal
    beam([(-16, 82), (-18, 100), (-140, 136), (-152, 120), (-56, 80)], 10, black)             # main boom
    side_text(m, v.txt("jdb", ["JERRY-DAN"], (244, 246, 250), "serif", size=130), 10.3, (-116, 116.5), 42, tilt=0.31)
    for s in (1, -1):                                                                         # lift cylinders
        m.tube([(s*13.5, -100, 79), (s*13.5, -86, 91)], 3.6, red, 10)
        m.tube([(s*13.5, -86, 91), (s*13.5, -74, 101)], 2.0, chrome, 10)
        m.cyl((s*10.5, -74, 101), (s*16, -74, 101), 2.4, black, n=10)
    beam([(-138, 122), (-139, 140), (-160, 146), (-166, 130), (-154, 120)], 13, red)          # boom head
    for s, col in ((1, (30, 120, 225)), (-1, (28, 140, 70))):                                 # blue and green blocks
        sheave = C(col)
        m.cyl((s*5, -164, 141), (s*11, -164, 141), 6.0, black, n=18)
        m.cyl((s*11, -164, 141), (s*12, -164, 141), 1.8, chrome, n=10)
        m.box((s*8, -167, 131), (2.8, 3.0, 9), sheave, bevel=1.0)
        for k in range(9):                                                                    # chain
            z = 120 - k*4.8
            ring = [(s*8 + (1.6*math.cos(t) if k % 2 else 0), -167 + (0 if k % 2 else 1.6*math.cos(t)), z + 2.6*math.sin(t))
                    for t in np.linspace(0, 2*math.pi, 9)[:-1]]
            m.tube(ring, 0.6, sheave, 5, closed=True)
        m.tube([(s*8, -167, 76), (s*8, -167, 71), (s*8, -170, 68), (s*8, -172.5, 71.5), (s*8, -171.5, 74)], 1.2, sheave, 8)
        # winches and cable
        m.cyl((s*3, -34, 108), (s*17, -34, 108), 6.0, C((120, 96, 62)), n=18)                 # wound drum
        for x in (3, 17):
            m.cyl((s*x, -34, 108), (s*(x+1.6), -34, 108), 8.6, red, n=18)
        m.cyl((s*18.6, -34, 108), (s*23, -34, 108), 5.0, red, n=12)
        m.box((s*10, -34, 100.5), (9, 5, 2.4), black, bevel=0.6)
        m.tube([(s*8, -36, 114), (s*8, -150, 147), (s*8, -164, 147.2), (s*8, -169, 137)], 0.5, C((150, 132, 96)), 5)

    # ---- light tree behind the sleeper
    for s in (1, -1):
        m.prism([(14, 79), (30, 79), (26, 124), (20, 124)], s*34, s*38.5, red)
        m.prism([(16, 98), (32, 98), (27.5, 122), (22, 122)], s*38.5, s*39.4, chrome)
    side_text(m, v.txt("jd2", ["JERRY-DAN"], (190, 22, 28), "serif", size=80), 39.7, (24, 102), 14)
    m.box((0, 23, 126), (40, 5.0, 2.4), red, bevel=1.0)

    # ---- sleeper
    m.box((0, 45, 82), (44, 15, 42), red, bevel=4.0)
    for s in (1, -1):
        m.box((s*44.2, 43, 100), (0.3, 7.5, 9), C(GLASS_DARK), bevel=0.3)
        m.tube([(s*44.6, 34, 44), (s*44.6, 50, 44), (s*44.6, 50, 70), (s*44.6, 34, 70)], 0.45, chrome, 5, closed=True)
        m.box((s*44.8, 37, 57), (0.5, 1.4, 1.4), chrome, bevel=0.4)

    # ---- day cab, hood, fenders
    cab = Body(m, red, 60, 98, w=[(60, 43), (88, 43), (98, 40)], zb=38, zs=[(60, 82), (98, 81)], zm=62,
               crown=1.0, wt=1.6,
               gh=dict(rb=59.6, rt=62, ft=82, fb=98.5, zr=117, wr=39, solid_rear=True,
                       windows=[[(93.5, 84), (83, 108), (68, 109), (68, 84)]])).build()
    interior(m, 90, 82, 40, 68, rear=False, floor=54)
    steering(v, -18, 86, 76)
    v.seat = (-18, 68, 58)
    seams(cab, [(96, 80), (65, 112)])
    handles(cab, [70], 76, CHROME)
    hood = Body(m, red, 96, 156, w=[(96, 33), (124, 29), (146, 25), (156, 23)], zb=36,
                zs=[(96, 83), (122, 80), (144, 75), (156, 68)], zm=60, crown=3.0, wt=3.5).build()
    brand = v.txt("pb", ["Petersbuilt"], (240, 242, 248), "serif", size=80)
    for s in (1, -1):
        x = hood.side_x(112, 68) + 0.5
        m.box((s*x, 112, 68), (0.4, 9, 5.5), black, bevel=0.3)                                # hood side vent
        for k in range(-3, 4):
            m.tube([(s*(x+0.5), 112+k*2.4-1.5, 63.5), (s*(x+0.5), 112+k*2.4+1.5, 72.5)], 0.35, steel, 4)
        xb = hood.side_x(112, 76.5) + 0.3
        m.box((s*xb, 112, 76.5), (0.35, 6.4, 2.4), C((180, 16, 22), shiny=True), bevel=1.6)    # badge
        flat_decal(m, brand, (s*(xb+0.6), 112, 76.5), 11, "right" if s > 0 else "left")
    grille(m, 156.6, 54, 17, 15, frame=CHROME, bars=13, depth=1.6, vertical=True)
    m.box((0, 157.6, 71.5), (6.5, 0.6, 2.4), C((180, 16, 22), shiny=True), bevel=1.4)
    flat_decal(m, brand, (0, 158.5, 71.5), 11, "front")
    for s in (1, -1):   # separate bulbous front fenders
        arc = [(128+27*math.cos(t), 21+27*math.sin(t)) for t in np.linspace(0.22, math.pi-0.22, 14)]
        m.new_group()
        for (ya, za), (yb, zb) in zip(arc, arc[1:]):
            m.quad((s*24, ya, za+3), (s*49, ya, za+1), (s*49, yb, zb+1), (s*24, yb, zb+3), red)
            m.quad((s*49, ya, za+1), (s*49, ya, za-5), (s*49, yb, zb-5), (s*49, yb, zb+1), red)
        m.tube([(s*49.5, y, z-4.4) for y, z in arc], 1.0, chrome, 6)
        m.box((s*38, 154.6, 45), (9.5, 4.0, 5.0), red, bevel=2.4)
        m.box((s*38, 159, 45.4), (6.4, 0.8, 3.0), black, bevel=1.0)
        lamps(m, [(s*35.5, 159.6, 45.4)], (2.8, 0.6, 2.2), LAMP_W, False)
        lamps(m, [(s*41.8, 159.6, 45.4)], (2.4, 0.6, 2.2), LAMP_W, False)
        lamps(m, [(s*47.6, 156.4, 45)], (1.4, 1.2, 2.4), LAMP_A, False)
        # big mirrors
        m.tube([(s*40, 96, 108), (s*54, 100, 110), (s*55, 100, 90), (s*41, 96, 86)], 0.9, chrome, 6)
        m.box((s*55, 99.4, 99), (2.8, 2.4, 11), red, bevel=1.4)
        m.box((s*55, 96.8, 99), (2.3, 0.3, 10), C(SILVER, shiny=True))
        # tall chrome stacks between cab and sleeper
        m.cyl((s*48.6, 60, 34), (s*48.6, 60, 146), 4.0, chrome, n=16)
        m.cyl((s*48.6, 60, 96), (s*48.6, 60, 140), 4.6, chrome, n=16)
        m.tube([(s*48.6, 60, 144), (s*48.6, 58.8, 151), (s*48.6, 55.6, 156)], 3.8, chrome, 12)
        m.tube([(s*49.8, 66, 62), (s*50.6, 66, 100)], 0.7, chrome, 6)                         # grab rail
        for zz in (62, 100):
            m.tube([(s*43, 66, zz), (s*49.8 if zz == 62 else s*50.6, 66, zz)], 0.7, chrome, 6)
        # polished fuel tank and diamond plate step box
        m.cyl((s*37, 46, 27), (s*37, 80, 27), 12.0, chrome, n=20)
        for y in (52, 73):
            m.cyl((s*37, y, 27), (s*37, y+1.6, 27), 12.4, black, n=20)
        m.box((s*42, 90.5, 31), (7, 9.5, 11), plate_floor, bevel=1.0)
        for zz in (26, 37):
            m.box((s*49.3, 90.5, zz), (0.5, 9, 0.8), black, bevel=0.3)
        antenna(m, s*41, 52, 120, 46)
        for x in (10, 24, 36):
            m.box((s*x, 82.5, 118.6), (1.8, 1.8, 1.0), C(LAMP_A, glow=True), bevel=0.7)
    bumper(m, 163, 29, 50, 7.0, 4.6, chrome)
    m.box((0, 167.8, 27), (16, 0.6, 3.0), black, bevel=0.5)

    plate(v, y0-3.8, 34)
    for yy, fr, dual in ((128, True, False), (-68, False, True), (-112, False, True)):
        v.wheel(41.5 if fr else 43.8, yy, 21, 21, 5.8, "alum", fr, dual)
    v.lights(23, 130, 34, AMBER_LAMP, AMBER_LAMP)
    v.head = [(38.6, 161, 45.4), (-38.6, 161, 45.4)]
    v.tail = [(44, y0-3, 64), (-44, y0-3, 64)]
    v.turnf = [(47.6, 158.4, 45), (-47.6, 158.4, 45)]
    v.turnr = [(44, y0-3, 50), (-44, y0-3, 50)]
    v.rev = [(44, y0-3, 42), (-44, y0-3, 42)]
    v.extra["stacks"] = [(48.6, 55, 158), (-48.6, 55, 158)]
    v.phys.append(taper_hull(96, 166, 20, 80, 46, 30))
    v.phys.append(taper_hull(30, 100, 26, 118, 45, 40))
    v.phys.append(taper_hull(y0, 26, 27, 78, 48, 48))
    v.phys.append(taper_hull(-182, y0, 14, 40, 40, 34))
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
    m.box((0, -119, 36), (19.5, 1.0, 1.4), black)                                     # plate bar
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
    plate(v, -120, 36)
    if not police:
        v.bull = bull
        white = (240, 240, 240)
        cab.decal(v.txt("co", ["TBMG FREIGHT"], white, "black", size=100), 48, 72, 8.0, maxw=38)
        for s in (1, -1):
            flat_decal(m, v.txt("dot", ["MAIN CITY, USA", "USDOT 1871977"], white, "bold", size=70), (s*46.3, -8, 66), 34, "right" if s > 0 else "left")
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
    plate(v, -194.8, 62)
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
    m.box((-20, -195, 37.5), (2.0, 0.5, 3.5), black)                        # plate bracket on the bumper
    plate(v, -195, 39.8, x=-20)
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
    m.box((0, y0-2.4, 26.5), (9.5, 2.0, 4.4), black)                                   # plate holder
    plate(v, y0-4.7, 26)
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


# ---------------------------------------------------------------- the two small rollback flatbeds
# Built to the reference photos.  Brand names are made up: "Intercontinental" trucks,
# "Centennial" and "Jerry-Dan" beds.  Both load a car exactly like the first tow truck.
RB_TOP = 48.0      # sv_tbmg_dot.lua: BED_HEIGHT


def brand_diamond(m, y, z, r):
    """The maker's mark: an orange diamond in a chrome frame."""
    m.box((0, y, z), (r, 0.5, r), C(CHROME, shiny=True), roll=45)
    m.box((0, y+0.5, z), (r*0.72, 0.4, r*0.72), C((228, 96, 24), shiny=True), roll=45)


def rollback(key):
    mv = key == "flatbed_mv"
    v = Vehicle(key, [(244, 246, 250) if mv else (184, 190, 200)])
    m = v.m
    paint = v.paint
    black, chrome, steel = C((18, 19, 22)), C(CHROME, shiny=True), C(STEEL, shiny=True)
    grey = C((92, 96, 104), shiny=True)
    bright = chrome if mv else grey          # the white truck wears chrome, the silver one grey plastic

    # ---- day cab
    cab = Body(m, paint, 4, 56, w=[(4, 42), (42, 43), (56, 40)], zb=30, zs=[(4, 70), (56, 68)], zm=50,
               crown=1.2, wt=1.6,
               gh=dict(rb=3.6, rt=6, ft=36, fb=56.5, zr=104, wr=36, solid_rear=True,
                       windows=[[(51, 72), (39, 97), (17, 98), (17, 72)]])).build()
    interior(m, 46, 68, 40, 22, rear=False, floor=40)
    steering(v, -17, 40, 63)
    v.seat = (-17, 22, 45)
    seams(cab, [(53, 66), (12, 99)])
    handles(cab, [18], 62, CHROME if mv else BLACK)

    # ---- hood and front fenders
    if mv:
        hood = Body(m, paint, 54, 112, w=[(54, 31), (80, 28), (100, 25), (112, 22)], zb=34,
                    zs=[(54, 70), (84, 66), (104, 62), (112, 57)], zm=52, crown=4.0, wt=4.0).build()
        for s in (1, -1):
            arc = [(86+27*math.cos(t), 20+27*math.sin(t)) for t in np.linspace(0.12, math.pi-0.12, 16)]
            m.new_group()
            for (ya, za), (yb, zb) in zip(arc, arc[1:]):
                m.quad((s*24, ya, za+5), (s*42, ya, za+3), (s*42, yb, zb+3), (s*24, yb, zb+5), paint)
                m.quad((s*42, ya, za+3), (s*47, ya, za-1), (s*47, yb, zb-1), (s*42, yb, zb+3), paint)
                m.quad((s*47, ya, za-1), (s*47, ya, za-6), (s*47, yb, zb-6), (s*47, yb, zb-1), paint)
            m.box((s*33, 108, 45), (10, 5, 9), paint, bevel=4.0)
            m.box((s*46.6, 66, 45), (0.8, 2.4, 1.6), C(LAMP_A, glow=True), bevel=0.6)
        nose = 112.6
    else:
        hood = Body(m, paint, 54, 112, w=[(54, 43), (90, 42), (104, 38), (112, 32)], zb=[(54, 30), (100, 30), (112, 34)],
                    zs=[(54, 68), (80, 66), (100, 62), (112, 55)], zm=46, crown=5.0, wt=4.0,
                    arches=[(86, 24)], wz=20, flare=(C((58, 62, 70)), 2.2)).build()
        for s in (1, -1):
            x = hood.side_x(64, 60) + 0.4
            m.box((s*x, 64, 60), (0.4, 7, 3.6), black, bevel=0.3)                        # black side vent
        nose = 112.4

    # ---- face
    if mv:
        m.prism([(nose-3, 34), (nose+2, 34), (nose+2, 66), (nose-1, 70), (nose-5, 68)], -22, 22, chrome)
        grille(m, nose+2.2, 52, 17.5, 13.5, frame=CHROME, bars=0, depth=0.8)
        for i in range(17):
            x = -16.4 + i*2.05
            m.tube([(x, nose+3.3, 39.4), (x, nose+3.3, 64.6)], 0.5, chrome, 5)
        brand_diamond(m, nose+4.0, 65.6, 3.2)
        for s in (1, -1):
            m.box((s*31, 111.6, 49), (8.6, 2.0, 5.0), black, bevel=1.6)
            lamps(m, [(s*29, 113.6, 49.6)], (6.0, 0.8, 3.6), LAMP_W, False)
            lamps(m, [(s*37.4, 113.4, 49.6)], (2.4, 0.8, 3.0), LAMP_A, False)
    else:
        grille(m, nose+0.4, 48, 18, 12.5, frame=None, bars=0, depth=1.4)
        m.tube([(-19, nose+2.0, 35), (-19, nose+2.0, 58), (-13, nose+2.0, 61.4), (13, nose+2.0, 61.4),
                (19, nose+2.0, 58), (19, nose+2.0, 35)], 1.6, grey, 8)
        for i in range(11):
            x = -15 + i*3.0
            m.tube([(x, nose+2.2, 37), (x, nose+2.2, 59.4)], 0.55, grey, 5)
        brand_diamond(m, nose+3.6, 61.4, 2.4)
        for s in (1, -1):
            m.box((s*25.6, 111.6, 49), (5.6, 2.0, 5.6), black, bevel=1.6)
            lamps(m, [(s*24.4, 113.6, 49)], (3.6, 0.8, 4.0), LAMP_W, False)
            lamps(m, [(s*29.6, 112.8, 50)], (1.8, 1.0, 3.6), LAMP_A, False)
    bumper(m, 114 if mv else 113, 27 if mv else 28, 46, 7.0, 5.0, bright, wrap=10)
    for s in (1, -1):
        m.box((s*22, 119.2 if mv else 118.2, 27), (7, 0.5, 3.0), black, bevel=0.5)

    # ---- roof: marker lights, visor, mirrors, aerial
    if mv:
        m.box((0, 41, 106.6), (37, 4.6, 2.6), paint, bevel=1.8)
        for x in (-30, -7, 0, 7, 30):
            m.box((x, 45.6, 106.8), (2.0, 0.8, 1.2), C(LAMP_A, glow=True), bevel=0.6)
        antenna(m, -30, 44, 106, 34)
    else:
        for x in (-28, -7, 0, 7, 28):
            m.box((x, 35.6, cab.top_z(35.6, x)+0.8), (2.0, 1.4, 0.9), C(LAMP_A, glow=True), bevel=0.6)
    for s in (1, -1):
        arm, head = (chrome, chrome) if mv else (black, black)
        m.tube([(s*40, 52, 88), (s*53, 56, 92), (s*53, 56, 70), (s*41, 52, 66)], 1.1, black if mv else arm, 6)
        m.box((s*54.6, 55.6, 83), (3.2, 2.8, 12), head, bevel=1.4)
        m.box((s*54.6, 52.6, 83), (2.6, 0.3, 11), C(SILVER, shiny=True))
        m.box((s*53, 55.6, 68), (2.4, 2.4, 2.8), head, bevel=1.2)
        v_badge = v.txt("series", ["MW" if mv else "TerraKing"], (36, 38, 46), "black", size=80)
        flat_decal(m, v_badge, (s*(44.2 if not mv else 43.4), 50 if mv else 58, 60 if mv else 53),
                   8 if mv else 13, "right" if s > 0 else "left")
        # black cab steps
        for zz, out in ((22, 46.5), (34, 43.5)):
            m.box((s*(out-3.5), 30, zz), (4.5, 13, 1.0), black, bevel=0.5)
            for k in range(6):
                m.box((s*(out-3.5), 19+k*4.4, zz+1.1), (4.0, 0.8, 0.25), steel)
        m.box((s*36, 30, 30), (1.4, 10, 9), black, bevel=0.4)

    # ---- the rollback bed
    y0, y1, top = TOW_BED["y0"], -4.0, RB_TOP
    mid, half = (y0+y1)/2, (y1-y0)/2
    for s in (1, -1):
        m.box((s*20, (y0+100)/2, 30), (3.4, (100-y0)/2, 5.0), black)                     # frame rails
        m.box((s*45.4, mid, top-3.0), (1.6, half, 4.2), black, bevel=0.6)                # bed side beam
        m.tube([(s*45.4, y0+6, top+1.0), (s*45.4, y1, top+1.0)], 1.0, chrome if not mv else black, 6)
        if mv:                                                                            # raised side rail
            m.tube([(s*45.4, y0+26, top+1), (s*45.4, y0+31, top+8), (s*45.4, y1-42, top+8), (s*45.4, y1-37, top+1)], 1.1, black, 6)
            for y in (y0+66, y0+106, y0+146):
                m.tube([(s*45.4, y, top+1), (s*45.4, y, top+8)], 1.0, black, 6)
        for y in (y0+6, y0+50, y0+94, y0+138, y1-6):
            m.cyl((s*46.8, y, top-3), (s*(47.6), y, top-3), 1.7, C(LAMP_A, glow=True), n=10)
        # stainless tool box behind the cab
        m.box((s*38, -28, 29), (8, 21, 9.5), chrome, bevel=1.0)
        for y in (-40, -16):
            m.box((s*46.2, y, 32), (0.3, 1.4, 2.0), black, bevel=0.3)
        m.box((s*43.4, -174, 24), (6.0, 1.0, 14), black, bevel=0.4)   # mud flaps
    name = v.txt("bed", ["JERRY-DAN" if mv else "CENTENNIAL"], (236, 118, 30) if mv else (240, 242, 248), "serif", size=100)
    for s in (1, -1):
        flat_decal(m, name, (s*47.3, -40, top-3.0), 34 if mv else 40, "right" if s > 0 else "left")
    m.box((0, mid, top-1.6), (44, half, 1.6), C((48, 50, 56) if mv else (88, 90, 98), shiny=True), bevel=0.4)
    for k in range(int(half*2/16)):
        m.box((0, y0+12+k*16, top+0.1), (41, 0.8, 0.25), C((30, 32, 38)))
    # headboard, winch
    for s in (1, -1):
        m.prism([(-6, top), (-1, top), (1, 100), (-3, 100)], s*34, s*41, black)
    for x in (-19, 0, 19):
        m.tube([(x, -3, top), (x, -3, 84)], 1.1, black, 8)
    for z in (68, 84):
        m.tube([(-36, -3, z), (36, -3, z)], 1.3, black, 8)
    m.cyl((-14, -12, top+5), (14, -12, top+5), 4.4, steel)
    for s in (1, -1):
        m.box((s*16, -12, top+4), (1.6, 6, 5), black, bevel=0.8)
    m.tube([(0, -14, top+2), (0, -40, top+0.8)], 0.35, chrome, 5)
    # tail
    m.box((0, y0-2.0, top-5), (47, 2.4, 3.4), black, bevel=1.0)
    for s in (1, -1):
        m.box((s*38, y0+2, 28), (8, 2.0, 5.0), black, bevel=0.8)
        lamps(m, [(s*38, y0-0.6, 28)], (6, 0.8, 2.6), LAMP_R)
    m.box((0, y0+2, 24), (30, 1.6, 2.4), black)

    tag = "DOT-513" if mv else "DOT-512"
    m.box((0, y0+1.0, 29.5), (9.5, 1.0, 5.2), black)                                   # plate holder
    plate(v, y0-0.3, 30)
    v.lights(12, cab.top_z(12, 0)+2.2, 24, AMBER_LAMP, AMBER_LAMP)
    v.wheel(39.0, 86, 20, 20, 5.4, "alum", True)
    v.wheel(42.0, -140, 20, 20, 5.0, "alum", False, True)
    v.head = [(30, 115, 49), (-30, 115, 49)] if mv else [(25, 115, 49), (-25, 115, 49)]
    v.tail = [(38, y0-2, 28), (-38, y0-2, 28)]
    v.turnf = [(37.4, 114.6, 49.6), (-37.4, 114.6, 49.6)] if mv else [(30, 114.4, 50), (-30, 114.4, 50)]
    v.turnr = [(46, y0-3, 43), (-46, y0-3, 43)]
    v.rev = [(26, y0-3, 28), (-26, y0-3, 28)]
    v.phys.append(taper_hull(54, 116, 18, 72, 44, 36))
    v.phys.append(taper_hull(5, 56, 30, 106, 43, 37, 7, 38))
    v.phys.append(taper_hull(y0, y1, 22, top, 46, 46))
    return v
