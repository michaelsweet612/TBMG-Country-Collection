"""Vehicle container, shared furniture and the wheel / steering-wheel models."""
import math
import os
import numpy as np
from PIL import Image
from meshlib import *
from carbody import *

HERE = os.path.dirname(os.path.abspath(__file__))
NAVY, ROYAL, GOLD, PINK = (16, 34, 74), (14, 78, 196), (232, 188, 52), (244, 150, 196)
GLASS_DARK = (30, 40, 52)
BLUE_LAMP, RED_LAMP, AMBER_LAMP = (30, 110, 255), (255, 40, 40), (255, 176, 24)
WHEELS = ["cop", "steel", "alloy", "sport", "lambo", "offroad", "pickup", "truck", "alum"]


def paint(rgb):
    return ("paint_%02x%02x%02x" % tuple(rgb), (0.5, 0.5))


class Vehicle:
    def __init__(self, key, skins=None):
        self.key = key
        self.m = Mesh()
        self.bars = None          # [off, left lit, right lit] light bar meshes
        self.bull = None          # optional ram bar bodygroup
        self.phys = []
        self.atlas = Atlas()
        self.skins = skins or [WHITE]
        self.paint = paint(self.skins[0])
        self.wheels = []
        self.head, self.tail, self.turnf, self.turnr, self.rev = [], [], [], [], []
        self.strobes = []
        self.seat = (-15, -12, 19)
        self.steer = None
        self.extra = {}
        self.xnose = False        # semi cab / trailer entities point their nose down +X

    def txt(self, key, lines, color, fnt="impact", **kw):
        return self.atlas.add(key, text_image(lines, color, fnt, **kw))

    def badge(self):
        return self.atlas.add("badge", Image.open(os.path.join(HERE, "mcpd_badge.png")).convert("RGBA"))

    def wheel(self, x, y, z, r, w, style, front=False, dual=False):
        for s in (1, -1):
            self.wheels.append(dict(x=s*x, y=y, z=z, r=r, w=w, style=style, front=front))
            if dual:
                self.wheels.append(dict(x=s*(x-w*2-0.8), y=y, z=z, r=r, w=w, style=style, front=front))

    def lights(self, bar_y, bar_z, hw, left, right, **kw):
        """bar_z is only a hint: the bar is seated on whatever roof is under it."""
        under, skirt = roof_mount(self.m, bar_y, bar_z, hw+0.6, 5.0)
        bar_z = under + 1.1
        self.bars = [Mesh(), Mesh(), Mesh()]
        lightbar(self.bars, bar_y, bar_z, hw, left, right, skirt=skirt, **kw)
        self.strobes += [dict(p=(-hw*0.6, bar_y, bar_z+2.5), c=left, ph=1), dict(p=(hw*0.6, bar_y, bar_z+2.5), c=right, ph=2)]

    def grille_strobes(self, y, z, x, left, right):
        self.strobes += [dict(p=(x, y, z), c=right, ph=2), dict(p=(-x, y, z), c=left, ph=1)]


def steering(v, x, y, z):
    v.steer = (x, y, z)


# Number plates (rear only). The two designs are pictures in plates/; each model gets its number
# stamped into the empty space. True = the government design.
PLATE_W = 17.0
PLATES = {
    "police": ("MCPD-01", True), "pink_interceptor": ("MCPD-07", True), "interceptor": ("MCPD-51", True),
    "foot_explorer": ("MCPD-22", True), "parking_enforce": ("MCPD-P4", True), "police_van": ("MCPD-30", True),
    "swat_van": ("SWAT-01", True), "semi_police": ("MCPD-18", True), "coroner_van": ("ME-013", True),
    "ambulance": ("EMS-911", True), "fire_truck": ("FD-01", True), "tow_truck": ("DOT-511", True),
    "flatbed_ts": ("DOT-512", True), "flatbed_mv": ("DOT-513", True), "heavy_wrecker": ("DOT-900", True),
    "dot_truck": ("DOT-150", True),
    "crown_civ": ("187-7CST", False), "charger_civ": ("GMD-404", False), "suspect": ("RUN-4IT", False),
    "civilian": ("LOL-1337", False), "f150": ("TBMG-150", False), "rancher": ("YEE-HAW", False),
    "van": ("VAN-072", False), "armored_truck": ("PVT-4417", False), "armored_tbmg": ("BANK-01", False), "armored_blinks": ("BNK-118", False),
    "armored_lumis": ("LMS-337", False), "taxi": ("TAXI-07", False), "detective_car": ("7KXR-214", False), "semi_civ": ("TRK-018", False),
    "trailer": ("TRL-018", False), "tanker": ("FUEL-09", False), "tanker_wreck": ("FUEL-09", False),
}
# where the number goes on each design, in pixels of the 1024 wide picture
PLATE_SPACE = {False: (500, 108, 960, 232), True: (410, 103, 964, 226)}


def plate_image(number, government):
    im = Image.open(os.path.join(HERE, "plates", "government.png" if government else "civilian.png")).convert("RGBA")
    x0, y0, x1, y1 = PLATE_SPACE[government]
    txt = text_image([number], (244, 245, 248), "bold", size=160)
    k = min((x1-x0)/txt.width, (y1-y0)*0.86/txt.height)
    txt = txt.resize((round(txt.width*k), round(txt.height*k)), Image.LANCZOS)
    at = ((x0+x1-txt.width)//2, (y0+y1-txt.height)//2)
    shadow = Image.new("RGBA", txt.size, (8, 6, 40, 255))
    shadow.putalpha(txt.getchannel("A"))
    im.alpha_composite(shadow, (at[0]+4, at[1]+5))
    im.alpha_composite(txt, at)
    return im.resize((512, 256), Image.LANCZOS), im.width/im.height


def plate(v, y, z, x=0.0):
    """The rear plate, seated on whatever is behind it."""
    img, asp = plate_image(*PLATES[v.key])
    hw, hh = PLATE_W/2, PLATE_W/asp/2
    hits = [face_y(v.m, x+dx, z+dz, False) for dx in (-7.5, 0.0, 7.5) for dz in (-hh+1, 0.0, hh-1)]
    hits = [h for h in hits if h is not None and abs(h-y) < 6]      # not something far inside
    if hits: y = min(hits) - 0.25
    v.plate_img = img
    v.m.box((x, y, z), (hw-0.3, 0.3, hh-0.3), C((18, 19, 22)), bevel=0.25)
    v.m.new_group()
    yy = y - 0.4
    v.m.quad((x-hw, yy, z+hh), (x+hw, yy, z+hh), (x+hw, yy, z-hh), (x-hw, yy, z-hh),
             ("plate", (0, 0)), [(0, 0), (1, 0), (1, 1), (0, 1)])


def grille(m, y, z, hw, hh, frame=CHROME, bars=4, depth=0.9, vertical=False):
    m.box((0, y, z), (hw, depth, hh), C(BLACK), bevel=0.6)
    if frame:
        for sz in (z+hh, z-hh):
            m.tube([(-hw, y+depth, sz), (hw, y+depth, sz)], 0.55, C(frame, shiny=True), 6)
        for sx in (-hw, hw):
            m.tube([(sx, y+depth, z-hh), (sx, y+depth, z+hh)], 0.55, C(frame, shiny=True), 6)
    for i in range(bars):
        if vertical:
            x = -hw + 2*hw*(i+1)/(bars+1)
            m.tube([(x, y+depth+0.15, z-hh), (x, y+depth+0.15, z+hh)], 0.3, C(STEEL, shiny=True), 4)
        else:
            zz = z - hh + 2*hh*(i+1)/(bars+1)
            m.tube([(-hw, y+depth+0.15, zz), (hw, y+depth+0.15, zz)], 0.3, C(STEEL, shiny=True), 4)


def police_text(v, b, mcpd_y, stack_y, shield_y, z, motto=("CONTAINMENT", "PROSECUTION", "RESISTING"), sh=17, mh=10.5):
    b.decal(v.txt("mcpd", ["MCPD"], ROYAL, size=190), mcpd_y, z, mh)
    b.decal(v.txt("motto", list(motto), ROYAL, "bold", size=72), stack_y, z, mh*0.95)
    if shield_y is not None:
        b.decal(v.badge(), shield_y, z-0.5, sh, off=0.55)


def seams(b, spec, mat=None):
    for y, top in spec:
        b.line([(y, b.zb(y)+5), (y, top)], mat or C((24, 26, 30)), r=0.28)


def handles(b, ys, z, col=CHROME):
    for y in ys:
        for s in (1, -1):
            b.m.box((s*(b.side_x(y, z)+0.6), y, z), (0.6, 2.6, 0.65), C(col, shiny=True), bevel=0.45)


def bumper(m, y, z, hw, hh, depth, mat, wrap=8):
    m.box((0, y, z), (hw-wrap, depth, hh), mat, bevel=2.4)
    s0 = 1 if y > 0 else -1
    for s in (1, -1):
        m.box((s*(hw-wrap+1), y-s0*2.0, z), (wrap*0.75, depth, hh*0.96), mat, bevel=2.4, yaw=-s*s0*18)


def car_phys(v, y0, y1, hw, belt, cab=None, roof=None, roof_hw=28, floor=12):
    v.phys.append(taper_hull(y0+4, y1-4, floor, belt-1, hw-3, hw-4, y0+2, y1-3))
    if cab:
        rb, rt, ft, fb = cab
        v.phys.append(taper_hull(rb+2, fb-2, belt-1.5, roof, hw-6, roof_hw, rt, ft))


# ---------------------------------------------------------------- wheels and steering wheel
def wheel_model(style):
    """Axis along X, outer face +X, radius 16, half width 5."""
    v = Vehicle("wheel_" + style)
    m = v.m
    rubber, black = C(RUBBER), C((16, 17, 20))
    R, W = 16.0, 5.0

    def revolve(profile, mat, n=28):
        m.new_group()
        for (x1, r1), (x2, r2) in zip(profile, profile[1:]):
            for i in range(n):
                a, b = 2*math.pi*i/n, 2*math.pi*(i+1)/n
                P = lambda x, r, t: (x, r*math.cos(t), r*math.sin(t))
                m.quad(P(x1, r1, a), P(x1, r1, b), P(x2, r2, b), P(x2, r2, a), mat)

    rim = {"cop": 10.6, "steel": 10.4, "alloy": 11.4, "sport": 12.2, "lambo": 12.4, "offroad": 9.4, "pickup": 10.6, "truck": 10.0, "alum": 11.0}[style]
    revolve([(-W, rim), (-W, R-2.2), (-W+1.6, R), (W-1.6, R), (W, R-2.2), (W, rim)], rubber)
    revolve([(W, rim), (W-0.4, rim-0.7), (W-3.0, rim-1.0), (W-3.6, 2.0), (W-3.6, 0.1)], C(CHROME, shiny=True) if style in ("truck", "alum") else black)
    revolve([(-W, rim), (-W+1.0, 0.1)], black)
    lip = {"cop": black, "steel": black, "alloy": C(SILVER, shiny=True), "sport": black, "lambo": C((26, 34, 60)),
           "offroad": black, "pickup": C(SILVER, shiny=True), "truck": C(CHROME, shiny=True), "alum": C(CHROME, shiny=True)}[style]
    m.tube([(W-0.2, (rim-0.2)*math.cos(t), (rim-0.2)*math.sin(t)) for t in np.linspace(0, 2*math.pi, 29)[:-1]], 0.75, lip, 6, closed=True)
    spokes, sw, col = {"cop": (0, 0, black), "steel": (0, 0, black), "alloy": (5, 2.2, C(SILVER, shiny=True)), "sport": (10, 1.0, black),
                       "lambo": (5, 1.4, C((30, 44, 82))), "offroad": (8, 1.8, black),
                       "pickup": (6, 2.0, C(SILVER, shiny=True)), "truck": (10, 1.4, C(CHROME, shiny=True)),
                       "alum": (0, 0, black)}[style]
    for i in range(spokes):
        a = 2*math.pi*i/spokes
        for off in ((-0.14, 0.14) if style in ("sport", "lambo") else (0.0,)):
            m.tube([(W-1.6, 2.6*math.cos(a), 2.6*math.sin(a)), (W-0.9, (rim-0.8)*math.cos(a+off), (rim-0.8)*math.sin(a+off))], sw*0.75, col, 6)
    if style == "cop":       # classic police / taxi steelie: black stamped dish, small bare-metal centre cap
        dish, ring = C((8, 8, 10)), C((40, 42, 48))
        silver, shade = C((168, 172, 180), shiny=True), C((96, 100, 108))
        for i in range(10):                                    # vent slots round the dish
            a = 2*math.pi*i/10
            m.cyl((W-3.5, 7.7*math.cos(a), 7.7*math.sin(a)), (W-2.9, 7.7*math.cos(a), 7.7*math.sin(a)), 1.25, dish, n=10)
        m.tube([(W-2.9, 5.6*math.cos(t), 5.6*math.sin(t)) for t in np.linspace(0, 2*math.pi, 25)[:-1]], 0.55, ring, 6, closed=True)
        m.cyl((W-3.6, 0, 0), (W-2.2, 0, 0), 3.9, silver, n=20)
        m.cyl((W-2.2, 0, 0), (W-1.0, 0, 0), 2.5, shade, n=16)
        m.cyl((W-1.0, 0, 0), (W-0.2, 0, 0), 1.3, silver, n=12, r1=0.8)
        for i in range(5):                                     # wheel nuts poking through the cap
            a = 2*math.pi*i/5 + 0.3
            m.cyl((W-2.2, 3.0*math.cos(a), 3.0*math.sin(a)), (W-1.3, 3.0*math.cos(a), 3.0*math.sin(a)), 0.6, silver, n=6)
    elif style == "alum":    # polished ten-hole truck wheel with a chrome hub and lug nuts
        silver, hole = C(CHROME, shiny=True), C((10, 10, 12))
        for i in range(10):
            a = 2*math.pi*i/10
            m.cyl((W-3.5, 7.9*math.cos(a), 7.9*math.sin(a)), (W-2.9, 7.9*math.cos(a), 7.9*math.sin(a)), 1.5, hole, n=10)
            m.cyl((W-2.6, 4.6*math.cos(a+0.31), 4.6*math.sin(a+0.31)), (W-1.0, 4.6*math.cos(a+0.31), 4.6*math.sin(a+0.31)), 0.6, silver, n=6)
        m.cyl((W-3.6, 0, 0), (W-2.2, 0, 0), 6.0, silver, n=24)
        m.cyl((W-2.2, 0, 0), (W+0.6, 0, 0), 3.2, silver, n=18, r1=2.4)
        m.cyl((W+0.6, 0, 0), (W+1.2, 0, 0), 1.6, C(STEEL, shiny=True), n=12)
    elif style == "steel":
        m.cyl((W-3.6, 0, 0), (W-1.4, 0, 0), 5.4, C(CHROME, shiny=True), n=20)
        m.cyl((W-1.4, 0, 0), (W-0.4, 0, 0), 5.0, C(CHROME, shiny=True), n=20, r1=2.6)
        for i in range(8):
            a = 2*math.pi*i/8
            m.cyl((W-3.4, 7.6*math.cos(a), 7.6*math.sin(a)), (W-2.6, 7.6*math.cos(a), 7.6*math.sin(a)), 1.2, C((60, 62, 68)), n=8)
    else:
        m.cyl((W-2.4, 0, 0), (W-0.3, 0, 0), 3.2, col, n=16)
        for i in range(5):
            a = 2*math.pi*i/5
            m.cyl((W-0.6, 1.9*math.cos(a), 1.9*math.sin(a)), (W+0.2, 1.9*math.cos(a), 1.9*math.sin(a)), 0.45, C(STEEL, shiny=True), n=6)
    if style == "lambo":
        m.box((W-2.4, 7.4, 3.2), (0.6, 2.2, 4.2), C((240, 190, 30)), bevel=0.6)
    if style == "offroad":
        for i in range(22):
            a = 2*math.pi*i/22
            m.box((0, (R+0.2)*math.cos(a), (R+0.2)*math.sin(a)), (W-0.9, 1.4, 0.7), black, pitch=math.degrees(a)-90)
    return v


def steering_model():
    v = Vehicle("steer")
    m = v.m
    black = C((20, 21, 24))
    m.tube([(7*math.cos(t), 0, 7*math.sin(t)) for t in np.linspace(0, 2*math.pi, 25)[:-1]], 0.9, black, 8, closed=True)
    for a in (math.pi*0.5+2.1, math.pi*0.5-2.1, math.pi*1.5):
        m.tube([(0, 0, 0), (6.6*math.cos(a), 0, 6.6*math.sin(a))], 0.7, black, 6)
    m.cyl((0, -0.8, 0), (0, 1.0, 0), 2.2, C(STEEL, shiny=True))
    m.tube([(0, 0, 0), (0, 8, 0)], 1.0, black, 6)
    return v
