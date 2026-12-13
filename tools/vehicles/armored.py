"""The armored cash truck (an Intercontinental DuraKing with a vault body), traced from
side, front, rear and top pictures. Design space: +Y nose, +X the truck's right.

Plain, it is a privately owned truck. The commercial ones carry a company livery: TBMG Bank and
two made-up takes on real cash carriers (names and logos are our own)."""
import math
import numpy as np
from PIL import Image, ImageDraw
from meshlib import *
from carbody import *
from parts import *
from heavy import brand_diamond

W = 48.0                      # half width of the vault
VAULT_REAR, CAB_BACK = -122.0, 38.0
ROOF = 114.0
FRONT_Y, REAR_Y, AXLE_Z, TYRE = 104.0, -74.0, 22.0, 22.0
PLAIN = (226, 229, 233)
COMPANIES = {
    "tbmg": dict(paint=(232, 234, 230), band=(24, 88, 54), trim=(214, 172, 56), ink=(24, 88, 54),
                 name="TBMG BANK", sub="ARMORED CASH SERVICES", number="204518"),
    "blinks": dict(paint=(228, 231, 236), band=(20, 42, 104), trim=(204, 36, 40), ink=(20, 42, 104),
                   name="BLINK'S", sub="SECURE TRANSPORT", number="118306"),
    "lumis": dict(paint=(26, 40, 68), band=(24, 146, 128), trim=(232, 236, 240), ink=(240, 243, 247),
                  name="LUMIS", sub="CASH LOGISTICS", number="337291"),
}


def emblem(company):
    """Each company's badge, 512 pixels square."""
    co = COMPANIES[company]
    im = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    band, trim, white = co["band"]+(255,), co["trim"]+(255,), (246, 247, 249, 255)
    if company == "tbmg":                                     # a bank front in a gold ring
        d.ellipse((6, 6, 506, 506), fill=trim)
        d.ellipse((40, 40, 472, 472), fill=band)
        d.polygon([(110, 208), (256, 110), (402, 208)], fill=white)
        d.rectangle((124, 222, 388, 248), fill=white)
        for x in (142, 216, 290, 348):
            d.rectangle((x, 262, x+30, 362), fill=white)
        d.rectangle((118, 374, 394, 402), fill=white)
    elif company == "blinks":                                 # a hexagon with a B and a red slash
        d.polygon([(256, 6), (478, 132), (478, 380), (256, 506), (34, 380), (34, 132)], fill=band)
        d.polygon([(256, 40), (448, 150), (448, 362), (256, 472), (64, 362), (64, 150)], outline=white, width=12)
        b = text_image(["B"], (246, 247, 249), "black", size=330)
        im.alpha_composite(b, (256-b.width//2, 256-b.height//2))
        d.polygon([(88, 380), (132, 410), (430, 132), (386, 102)], fill=trim)
    else:                                                     # a sunrise
        d.ellipse((6, 6, 506, 506), fill=band)
        for a in range(-72, 73, 24):
            s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
            d.line((256+150*s, 330-150*c, 256+225*s, 330-225*c), fill=white, width=30)
        d.pieslice((140, 214, 372, 446), 180, 360, fill=white)
        d.rectangle((70, 352, 442, 380), fill=white)
    return im


def lockup(company):
    """Badge, name and line of business side by side, for the vault walls."""
    co = COMPANIES[company]
    name = text_image([co["name"]], co["ink"], "black", size=190)
    sub = text_image([co["sub"]], co["ink"], "bold", size=70)
    wide = max(name.width, sub.width)
    im = Image.new("RGBA", (300+40+wide, 300), co["ink"]+(0,))
    im.alpha_composite(emblem(company).resize((300, 300), Image.LANCZOS), (0, 0))
    im.alpha_composite(name, (340+(wide-name.width)//2, 40))
    im.alpha_composite(sub, (340+(wide-sub.width)//2, 40+name.height+34))
    return im


def livery(v, company):
    m, co = v.m, COMPANIES[company]
    for s in (1, -1):
        side = "right" if s > 0 else "left"
        plate_on(m, s, rect(-121.4, 76, 52.6, 60.4), C(co["band"]), 0.25)
        plate_on(m, s, rect(-121.4, 76, 61.4, 63.0), C(co["trim"]), 0.25)
        flat_decal(m, v.atlas.add("lockup", lockup(company)), (s*(W+0.6), -69, 87), 90, side)
        flat_decal(m, v.atlas.add("emblem", emblem(company)), (s*(W+0.8), 52.5, 71), 12, side)
        flat_decal(m, v.txt("commercial", ["COMMERCIAL", "No. " + co["number"]], (246, 247, 249), "bold", size=60),
                   (s*(W+0.9), 52, 56.5), 20, side)
    flat_decal(m, v.txt("rear", [co["name"]], co["ink"], "black", size=110), (0, VAULT_REAR-0.9, 102), 30, "back")


def plate_on(m, s, pts, mat, t=0.5, off=0.0):
    """A flat shape [(y, z), ...] standing proud of the side wall s (+1 right, -1 left)."""
    x0, x1 = s*(W+off), s*(W+off+t)
    m.prism(pts, min(x0, x1), max(x0, x1), mat)


def rect(y0, y1, z0, z1, r=0.0):
    if not r:
        return [(y0, z0), (y1, z0), (y1, z1), (y0, z1)]
    return [(y0+r, z0), (y1-r, z0), (y1, z0+r), (y1, z1-r), (y1-r, z1), (y0+r, z1), (y0, z1-r), (y0, z0+r)]


def gun_port(m, s, y, z, chrome, black):
    plate_on(m, s, [(y-3.6, z-2.8), (y+3.6, z-2.8), (y+2.2, z+2.8), (y-2.2, z+2.8)], chrome, 0.7)
    plate_on(m, s, rect(y-1.6, y+1.6, z-1.4, z+1.2), black, 0.2, 0.7)


def grab_bar(m, s, y0, z0, y1, z1, chrome):
    x = s*(W+2.2)
    m.tube([(s*W, y0, z0), (x, y0, z0), (x, y1, z1), (s*W, y1, z1)], 0.8, chrome, 8)


def outline(m, s, y0, y1, z0, z1, mat):
    x = s*(W+0.15)
    m.tube([(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)], 0.32, mat, 4, True)


def armored(key="armored_truck", company=None):
    v = Vehicle(key, [COMPANIES[company]["paint"] if company else PLAIN])
    m = v.m
    paint = v.paint
    black, chrome, steel = C((18, 19, 22)), C(CHROME, shiny=True), C(STEEL, shiny=True)
    tint, dark = C((16, 19, 25), shiny=True), C((34, 36, 40))
    red, amber = C((204, 32, 28), glow=True), C((250, 160, 26), glow=True)

    # ---- the vault: flat armor, roof lip and hatches
    m.box((0, (VAULT_REAR+CAB_BACK)/2, (52+ROOF)/2), (W, (CAB_BACK-VAULT_REAR)/2, (ROOF-52)/2), paint, bevel=1.2)
    m.box((0, (-20+CAB_BACK)/2, 45.5), (W, (CAB_BACK+20)/2, 6.5), paint, bevel=0.6)
    m.box((0, -20, ROOF+1.6), (W+0.8, 102.6, 2.0), paint, bevel=1.2)
    for y in (-92, -6):
        m.box((0, y, ROOF+4.2), (9, 8, 0.9), paint, bevel=0.7)
        m.box((0, y+8.4, ROOF+4.6), (8, 0.8, 0.8), black)
    # lower body round the rear wheels, cut to the arch
    def skirt(y):
        d = abs(y-REAR_Y)
        return max(18.0, AXLE_Z + math.sqrt(27.0**2-d*d)) if d < 27 else 18.0
    ys = np.linspace(VAULT_REAR, -20.0, 52)
    for s in (1, -1):
        m.new_group()
        for a, b in zip(ys, ys[1:]):
            za, zb = min(skirt(a), 52), min(skirt(b), 52)
            m.quad((s*W, a, za), (s*W, b, zb), (s*W, b, 52), (s*W, a, 52), paint)
        arc = [(s*(W+0.4), REAR_Y+27.6*math.cos(t), AXLE_Z+27.6*math.sin(t)) for t in np.linspace(0.02, math.pi-0.02, 20)]
        m.tube(arc, 1.7, black, 8)
        m.box((s*(W-2), -101, 16), (10, 0.7, 9), black, bevel=0.3)                     # mud flap
    m.box((0, VAULT_REAR+1.2, 35.8), (W-0.1, 1.2, 17.8), paint)
    m.box((0, -21.2, 35.8), (W-0.1, 1.2, 17.8), paint)
    m.box((0, -71, 45), (30, 50, 9), black)                                           # inner wheel wells
    m.box((W-1.6, 9.5, 34.5), (1.6, 15, 6), paint, bevel=0.6)                        # the side door reaches lower

    # ---- the cab: walls built round real window openings
    for s in (1, -1):
        x0, x1 = (45.6, 48.0) if s > 0 else (-48.0, -45.6)
        m.prism([(CAB_BACK, 39), (74, 39), (91, 80), (CAB_BACK, 80)], x0, x1, paint)
        m.prism([(CAB_BACK, 80), (46, 80), (46, 100), (CAB_BACK, 100)], x0, x1, paint)
        m.prism([(75, 80), (91, 80), (84.6, 100), (75, 100)], x0, x1, paint)
        m.prism([(CAB_BACK, 100), (84.6, 100), (81, 111), (CAB_BACK, 111)], x0, x1, paint)
        m.quad((s*46.8, 46, 80), (s*46.8, 75, 80), (s*46.8, 75, 100), (s*46.8, 46, 100), GLASS)
        m.tube([(s*48.1, y, z) for y, z in ((46, 82), (46, 98), (49, 100.4), (73, 100.4), (75, 98), (75, 82), (72, 79.6), (49, 79.6))],
               0.8, black, 6, True)
        # windshield: a corner pane angled round each side
        m.quad((s*36, 92.2, 80), (s*46.6, 90.4, 80), (s*46.6, 81.2, 109), (s*36, 83.0, 109), GLASS)
        for x, yb, yt in ((36, 92.4, 83.2), (47, 90.6, 81.4)):
            m.tube([(s*x, yb, 79.5), (s*x, yt, 110)], 1.7 if x == 47 else 1.3, paint, 8)
    m.quad((-35, 92.4, 80), (35, 92.4, 80), (35, 83.2, 109), (-35, 83.2, 109), GLASS)
    m.tube([(-47, 90.8, 79.6), (-36, 92.6, 79.6), (36, 92.6, 79.6), (47, 90.8, 79.6)], 1.4, paint, 8)
    m.box((0, 87.6, 76.4), (46, 3.6, 3.0), paint, bevel=1.6)                           # cowl
    m.box((0, 84.6, 57), (44, 1.4, 18), paint)                                         # firewall
    m.box((0, 61, 112.6), (W, 23, 2.6), paint, bevel=1.2)                              # roof
    m.box((0, 84, 113.6), (W+0.8, 5.6, 3.8), paint, bevel=1.6)                         # front lip
    for x in (-45, -9, 0, 9, 45):
        m.box((x, 89.8, 113.4), (2.2, 0.8, 1.6), black, bevel=0.5)
        m.box((x, 90.6, 113.4), (1.6, 0.8, 1.1), amber, bevel=0.5)
    for s in (1, -1):                                                                  # wipers
        m.tube([(s*4, 93.4, 80), (s*22, 90.4, 89), (s*26, 89.8, 90)], 0.45, black, 5)
    interior(m, 79, 80, 45, 46, rear=False, floor=50)
    steering(v, -19, 68, 75)
    v.seat = (-19, 54, 54)

    # ---- side doors, ports, windows, handles and the black rub rails
    edge = C((60, 63, 70))
    for s in (1, -1):
        outline(m, s, 39.5, 74, 42, 106, edge)                                          # cab door
        for z in (50, 70, 92):
            m.cyl((s*(W+0.6), 76.2, z-3), (s*(W+0.6), 76.2, z+3), 0.9, chrome, 8)
        plate_on(m, s, rect(39.6, 46.8, 63, 71), chrome, 0.6)
        m.cyl((s*(W+0.6), 43, 67), (s*(W+1.6), 43, 67), 1.4, black, 10)
        grab_bar(m, s, 46, 68, 41.5, 54, chrome)                                       # door pull
        gun_port(m, s, 63.5, 71, chrome, black)
        plate_on(m, s, [(30.5, 80), (32.5, 83), (34, 92), (32.5, 101), (30, 101), (27, 92), (27.5, 85)], tint, 0.35)
        plate_on(m, s, rect(64, 70, 57, 59), amber, 0.5)
        for y, z, r in ((-115, 108, 2.4), (-116, 57, 3.4)):                             # marker lamps
            m.cyl((s*W, y, z), (s*(W+1.0), y, z), r+0.8, black, 12)
            m.cyl((s*(W+1.0), y, z), (s*(W+1.6), y, z), r, red, 12)
        plate_on(m, s, rect(-112, -107, 38.4, 40.2), red, 0.4)
    # left: a small vault window
    plate_on(m, -1, rect(-12, 10, 90.5, 102.5, 2.2), tint, 0.35)
    m.tube([(-(W+0.5), y, z) for y, z in ((-12, 92.7), (-12, 100.3), (-9.8, 102.5), (7.8, 102.5), (10, 100.3), (10, 92.7),
                                           (7.8, 90.5), (-9.8, 90.5))], 0.7, black, 6, True)
    gun_port(m, -1, -1, 83, chrome, black)
    grab_bar(m, -1, 34, 88, 31.5, 72, chrome)
    # right: the guard's side door
    outline(m, 1, -5, 24, 30, 108, edge)
    plate_on(m, 1, rect(0, 17, 80, 100, 2.0), tint, 0.35)
    gun_port(m, 1, 9, 72, chrome, black)
    plate_on(m, 1, rect(-3.6, 2.8, 59, 66), chrome, 0.6)
    grab_bar(m, 1, 3.5, 66, -1, 53, chrome)
    grab_bar(m, 1, 28, 88, 27, 72, chrome)
    for z in (40, 70, 100):
        m.cyl((W+0.6, 25.6, z-3.5), (W+0.6, 25.6, z+3.5), 0.9, chrome, 8)
    rails = {-1: ((39.6, 74), (-58, 36.5), (-119, -92)), 1: ((39.6, 74), (25.5, 36.5), (-4.6, 23.6), (-58, -6), (-119, -92))}
    for s, spans in rails.items():
        for y0, y1 in spans:
            m.box((s*(W+0.9), (y0+y1)/2, 48.5), (0.9, (y1-y0)/2, 2.3), black, bevel=0.6)
            m.box((s*(W+1.9), (y0+y1)/2, 48.5), (0.3, (y1-y0)/2-2, 0.7), dark)

    # ---- the back: armored door, lamps, bumper step
    back = VAULT_REAR
    m.tube([(x, back-0.2, z) for x, z in ((-21, 23), (21, 23), (21, 106), (-21, 106))], 0.4, edge, 4, True)
    m.box((0, back-0.3, 64), (20, 0.3, 41), paint, bevel=0.2)
    m.box((0, back-0.8, 31), (19, 0.3, 7), C(SILVER, shiny=True), bevel=0.2)           # kick plate
    m.box((0, back-0.8, 92), (8, 0.3, 5), tint, bevel=0.3)
    m.tube([(x, back-1.2, z) for x, z in ((-8.4, 86.8), (8.4, 86.8), (8.4, 97.2), (-8.4, 97.2))], 0.6, black, 6, True)
    m.prism([(back-1.4, 74), (back-0.4, 74), (back-0.4, 81), (back-1.4, 81)], -3.2, 3.2, chrome)
    m.box((0, back-1.6, 77), (1.4, 0.3, 1.8), black)
    m.box((14.5, back-1.0, 61), (3.4, 0.5, 4.2), chrome, bevel=0.3)                     # latch
    m.tube([(14.5, back-1.4, 61), (14.5, back-3.6, 61), (10, back-3.6, 52)], 0.8, chrome, 8)
    m.cyl((-22.4, back-0.9, 26), (-22.4, back-0.9, 103), 0.9, steel, 8)                 # long hinge
    for s in (1, -1):
        for z in (68, 58, 46):
            m.cyl((s*37, back, z), (s*37, back-1.0, z), 4.4, black, 14)
            m.cyl((s*37, back-1.0, z), (s*37, back-1.8, z), 3.2, red, 14)
        m.box((s*44, back-0.6, 108), (2.4, 0.6, 1.6), red, bevel=0.4)
    for x in (-8, 0, 8):
        m.box((x, back-0.6, 111), (2.4, 0.6, 1.4), red, bevel=0.4)
    m.box((0, back-7.5, 24), (46, 7.5, 2.0), black, bevel=0.6)                          # step bumper
    m.box((0, back-14.2, 20), (46, 0.9, 3.0), black)
    for i in range(16):
        m.box((-43+i*5.74, back-15.3, 21), (2.87, 0.3, 2.2), C((214, 40, 36)) if i % 2 == 0 else C((238, 240, 244)))
    for s in (1, -1):
        m.box((s*30, back-2, 18), (2.0, 4.0, 5.0), black)

    # ---- hood, fenders, grille, lamps and bumper
    hood = Body(m, paint, 84, 130, w=[(84, 30), (104, 28), (120, 25), (130, 23)], zb=40,
                zs=[(84, 73), (104, 68), (120, 63), (130, 59)], zm=54, crown=3.2, wt=4.0).build()
    for s in (1, -1):
        arc = [(FRONT_Y+28*math.cos(t), AXLE_Z+28*math.sin(t)) for t in np.linspace(0.14, math.pi-0.3, 18)]
        m.new_group()
        for (ya, za), (yb, zb) in zip(arc, arc[1:]):
            m.quad((s*24, ya, za+9), (s*42, ya, za+6), (s*42, yb, zb+6), (s*24, yb, zb+9), paint)
            m.quad((s*42, ya, za+6), (s*48, ya, za+1), (s*48, yb, zb+1), (s*42, yb, zb+6), paint)
            m.quad((s*48, ya, za+1), (s*48, ya, za-4), (s*48, yb, zb-4), (s*48, yb, zb+1), paint)
        m.box((s*34, 123, 49), (11.5, 6.5, 8), paint, bevel=5.0)                        # lamp pod
        m.box((s*34, 129.2, 48.6), (11.6, 1.2, 3.5), C(SILVER, shiny=True), bevel=1.7)    # swept headlamp
        m.box((s*33.4, 130.0, 48.4), (10.4, 1.0, 2.7), black, bevel=1.3)
        lamps(m, [(s*29, 130.9, 48.4)], (4.0, 0.5, 1.9), LAMP_W, False)
        lamps(m, [(s*38, 130.9, 48.6)], (2.0, 0.5, 1.7), (206, 214, 226), False)
        lamps(m, [(s*42.6, 130.4, 48.8)], (1.0, 0.5, 1.6), LAMP_A, False)
        m.box((s*48.4, 100, 53.5), (0.7, 3.4, 1.8), amber, bevel=0.5)
        x = hood.side_x(100, 66) + 0.3                                                  # hood vent
        m.box((s*x, 100, 66.5), (0.5, 9, 3.8), black, bevel=0.4)
        for z in (64.4, 66.6, 68.8):
            m.box((s*(x+0.5), 100, z), (0.3, 8, 0.45), steel)
        # round mirrors on stalks on the fenders
        m.tube([(s*31, 113, 66), (s*45, 120, 80)], 0.55, chrome, 6)
        m.tube([(s*33, 123, 62), (s*45, 120, 80)], 0.55, chrome, 6)
        m.cyl((s*45, 119, 83), (s*45, 122, 83), 6.0, chrome, 18)
        m.cyl((s*45, 118.6, 83), (s*45, 119, 83), 5.0, C(SILVER, shiny=True), 18)
        # the big door mirrors
        for z in (80, 100):
            m.tube([(s*(W-0.5), 80 if z < 90 else 77, z), (s*55.5, 82, z)], 0.9, chrome, 8)
        m.box((s*56.5, 82, 90), (3.4, 2.6, 11), chrome, bevel=2.2)
        m.box((s*56.5, 79.2, 90), (2.8, 0.3, 10), C(SILVER, shiny=True))
    nose = 130.0
    m.prism([(nose-3, 35), (nose+2, 35), (nose+2.4, 60), (nose+0.6, 65), (nose-3, 66)], -21, 21, chrome)
    grille(m, nose+2.6, 49, 17, 12.5, frame=CHROME, bars=0, depth=0.8)
    for i in range(15):
        x = -15.4 + i*2.2
        m.tube([(x, nose+3.6, 37.4), (x, nose+3.6, 60.8)], 0.55, chrome, 5)
    brand_diamond(m, nose+4.4, 63.4, 3.0)
    bumper(m, 133, 30, 49, 8.5, 5.0, chrome, wrap=12)
    m.box((0, 138.2, 27), (13, 0.5, 3.6), black, bevel=0.5)
    for s in (1, -1):
        m.box((s*27, 138.2, 27.5), (5, 0.5, 3.0), black, bevel=0.5)

    # ---- under the body: frame, fuel tank and steps, battery box, exhaust
    for s in (1, -1):
        m.box((s*20, 0, 28), (2.8, 118, 4.0), black)
        m.cyl((s*37, 33, 26), (s*37, 70, 26), 11.0, dark, 18)
        for y in (40, 63):
            m.cyl((s*37, y, 26), (s*37, y+2, 26), 11.5, black, 18)
        for z, out in ((14, 49.5), (37.5, 48.5)):
            m.box((s*(out-5), 51.5, z), (5, 20, 1.0), black, bevel=0.5)
            for k in range(8):
                m.box((s*(out-5), 34+k*5, z+1.2), (4.4, 0.9, 0.3), steel)
        m.box((s*46, 58, 40.4), (2.4, 18, 0.8), C(SILVER, shiny=True))
    m.box((-32, 6, 30), (10, 19, 8), black, bevel=1.0)
    m.tube([(-28, -13, 32), (-32, -20, 30), (-33, -22, 17), (-37, -26, 14), (-47, -44, 13)], 2.4, chrome, 10)
    m.cyl((-46.8, -43.6, 13), (-47.6, -45.2, 13), 1.6, black, 10)
    for y in (FRONT_Y, REAR_Y):
        m.cyl((-36, y, AXLE_Z), (36, y, AXLE_Z), 3.0, black, 10)

    if company:
        livery(v, company)
    plate(v, back-0.4, 34, x=-33)

    v.wheel(42.0, FRONT_Y, AXLE_Z, TYRE, 6.0, "alum", True)
    v.wheel(43.0, REAR_Y, AXLE_Z, TYRE, 5.0, "alum", False, True)
    v.head = [(29, 133, 48.4), (-29, 133, 48.4)]
    v.turnf = [(42.6, 132, 48.8), (-42.6, 132, 48.8)]
    v.tail = [(37, back-3, 63), (-37, back-3, 63)]
    v.turnr = [(37, back-3, 46), (-37, back-3, 46)]
    v.phys.append(taper_hull(VAULT_REAR, 82, 20, ROOF+3, W, W))
    v.phys.append(taper_hull(82, 137, 20, 74, W, 32, 82, 132))
    return v
