"""Build the TbMg City maps (tbmg_city by day, tbmg_city_night) from scratch and compile them.

The city, a highway ring round it, a canyon of wastewater with a bridge over it, a far skyline in the
3D skybox, and buildings you can walk into (interiors.py).

usage: python city.py            (both)      python city.py day | night
Needs textures.py and lamp.py to have been run. Uses Garry's Mod's own vbsp, vvis and vrad.
"""
import filecmp
import math
import os
import random
import shutil
import subprocess
import sys

from vmf import Vmf, flat, strip

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
GAME = os.path.join(GMOD, "garrysmod")
TOOLS = os.path.join(GMOD, "bin", "win64")
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_mapbuild")

HALF, SKY = 14000, 3200             # the edge of the world, and the sky's height
SIDE, CURB = 128, 8                 # pavement width and height
# the city's streets: (middle, width).  The 640 wide ones are the main avenues.
NS = [(-6400, 512), (-3700, 512), (-1100, 640), (1700, 512), (4300, 512), (6600, 512)]     # run north-south, at these x
EW = [(-3200, 512), (-500, 512), (2200, 640), (4900, 512), (7400, 512)]                    # run east-west, at these y
CITY = (NS[0][0] - 256, EW[0][0] - 256, NS[-1][0] + 256, EW[-1][0] + 256)                  # x0, y0, x1, y1
CANYON = (-8000, -9600, 8000, -5200)
DEPTH = 896
# the highway: a ring with round corners; where the straights are and how tight the corners turn
RING, BEND, HWIDTH = 11500, 4500, 768
INNER, OUTER = RING - HWIDTH // 2, RING + HWIDTH // 2
# roads from the city out to the highway: (runs north-south?, middle, from, to)
LINKS = [(False, 2200, -INNER, CITY[0]), (False, 2200, CITY[2], INNER), (True, -1100, CITY[3], INNER), (True, -1100, -INNER, CITY[1])]


def inside(rect, x, y):
    return rect[0] < x < rect[2] and rect[1] < y < rect[3]


# ------------------------------------------------------------------ the city streets and blocks
def road_at(roads, a, b):
    mid = (a + b) / 2
    for c, w in roads:
        if abs(mid - c) < w / 2:
            return c, w
    return None


def cuts(roads):
    return sorted({c - w // 2 for c, w in roads} | {c + w // 2 for c, w in roads})


def streets(v):
    xs, ys = cuts(NS), cuts(EW)
    blocks = []
    for x0, x1 in zip(xs, xs[1:]):
        for y0, y1 in zip(ys, ys[1:]):
            ns, ew = road_at(NS, x0, x1), road_at(EW, y0, y1)
            w, h = x1 - x0, y1 - y0
            if ns and ew:                                            # a junction
                v.box(x0, y0, -64, x1, y1, 0, {"top": flat("tbmg/map/road_plain", x0, y0, 512, 512, 512, 512)}, lm=32)
            elif ns or ew:
                north = bool(ns)
                lo, hi = (y0, y1) if north else (x0, x1)
                for a, b, kind in ((lo, lo + 128, "cross"), (lo + 128, hi - 128, "lane"), (hi - 128, hi, "cross")):
                    r = (x0, a, x1, b) if north else (a, y0, b, y1)
                    rw, rh = r[2] - r[0], r[3] - r[1]
                    if kind == "cross":
                        tex = flat("tbmg/map/road_cross", r[0], r[1], rw, rh, 512, 128, swap=not north)
                    else:
                        tex = strip("tbmg/map/road_lane", north, x0 if north else y0, w if north else h)
                    v.box(r[0], r[1], -64, r[2], r[3], 0, {"top": tex}, lm=32)
            else:
                blocks.append((x0, y0, x1, y1))
    return blocks


def pave(v, block, ground):
    """pavement round the four sides of a block and `ground` inside; returns the inside"""
    x0, y0, x1, y1 = block
    ix0, iy0, ix1, iy1 = x0 + SIDE, y0 + SIDE, x1 - SIDE, y1 - SIDE
    walk = {"top": "tbmg/map/sidewalk", "sides": "tbmg/map/curb"}
    v.box(x0, y0, -64, ix0, y1, CURB, walk, lm=32)
    v.box(ix1, y0, -64, x1, y1, CURB, walk, lm=32)
    v.box(ix0, y0, -64, ix1, iy0, CURB, walk, lm=32)
    v.box(ix0, iy1, -64, ix1, y1, CURB, walk, lm=32)
    v.box(ix0, iy0, -64, ix1, iy1, CURB, {"top": ground}, lm=48)
    return ix0, iy0, ix1, iy1


def split(a, b, ideal):
    n = max(1, int(round((b - a) / ideal)))
    step = (b - a) / n
    return [(int(round(a + i * step)), int(round(a + (i + 1) * step))) for i in range(n)]


def building(v, rng, x0, y0, x1, y1, night, floors=None, style=None):
    style = style or rng.choice(["brick", "office", "stone", "white", "tan", "office", "brick"])
    floors = floors or rng.randint(2, 8)
    lit = "_lit" if night else ""
    top = CURB + 128 + floors * 128
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, CURB, x1, y1, CURB + 128, {"sides": "tbmg/map/wall_shop" + lit}, lm=64)
    v.box(x0, y0, CURB + 128, x1, y1, top, {"sides": "tbmg/map/wall_%s%s" % (style, lit), "top": "tbmg/map/roof_top"}, lm=64)
    for _ in range(rng.randint(0, 2)):
        w, d = rng.randint(48, 128), rng.randint(48, 128)
        if x1 - x0 > w + 80 and y1 - y0 > d + 80:
            a, b = rng.randint(x0 + 40, x1 - w - 40), rng.randint(y0 + 40, y1 - d - 40)
            v.box(a, b, top, a + w, b + d, top + rng.randint(32, 72), "tbmg/map/curb", detail=True, lm=64)


def tree(v, rng, x, y, z):
    v.ent("prop_static", origin="%d %d %d" % (x, y, z), angles="0 %d 0" % rng.randint(0, 359),
          model="models/props_foliage/tree_deciduous_01a.mdl", solid=6, skin=0, fademindist=3000, fademaxdist=4200)


def column_row(block):
    xs, ys = [c for c, _ in NS], [c for c, _ in EW]
    cx, cy = (block[0] + block[2]) / 2, (block[1] + block[3]) / 2
    return sum(1 for c in xs if c < cx) - 1, sum(1 for c in ys if c < cy) - 1


# which block (column from the west, row from the south) holds what
SPECIAL = {(1, 1): "hotel", (2, 1): "mcpd", (3, 1): "market", (1, 2): "hospital", (2, 2): "bank", (3, 2): "hotdog",
           (1, 0): "plaza", (2, 0): "park", (3, 0): "lot"}


def city_blocks(v, rng, blocks, night, interiors):
    for block in blocks:
        kind = SPECIAL.get(column_row(block), "houses")
        ground = {"park": "tbmg/map/grass", "lot": "tbmg/map/lot"}.get(kind, "tbmg/map/sidewalk")
        ix0, iy0, ix1, iy1 = pave(v, block, ground)
        cx, cy = (ix0 + ix1) // 2, (iy0 + iy1) // 2
        if kind == "park":
            for _ in range(24):
                tree(v, rng, rng.randint(ix0 + 160, ix1 - 160), rng.randint(iy0 + 160, iy1 - 160), CURB)
        elif kind == "plaza":
            for dx in (-520, 520):
                for dy in (-520, 520):
                    tree(v, rng, cx + dx, cy + dy, CURB)
            v.box(cx - 96, cy - 96, CURB, cx + 96, cy + 96, CURB + 40, {"sides": "tbmg/map/curb", "top": "tbmg/map/grass"}, detail=True)
        elif kind == "lot":
            pass
        elif kind in interiors.BUILDERS:
            interiors.BUILDERS[kind](v, rng, cx, iy0, night)
        else:                                                         # ordinary blocks: buildings round a yard
            xs, ys = split(ix0, ix1, 640), split(iy0, iy1, 640)
            for i, (a, c) in enumerate(xs):
                for j, (e, f) in enumerate(ys):
                    if 0 < i < len(xs) - 1 and 0 < j < len(ys) - 1:
                        continue
                    building(v, rng, a, e, c, f, night)


def outskirts(v, rng, night):
    """a pavement round the city, and a row of taller buildings on three sides, with gaps for the roads out"""
    x0, y0, x1, y1 = CITY
    walk = {"top": "tbmg/map/sidewalk", "sides": "tbmg/map/curb"}
    gaps_x, gaps_y = [-1100], [2200]

    def pieces(a, b, gaps):
        at = a
        for g in sorted(gaps):
            if a < g < b:
                yield at, g - 256
                at = g + 256
        yield at, b
    for a, b in pieces(x0 - SIDE, x1 + SIDE, gaps_x):
        v.box(a, y1, 0, b, y1 + SIDE, CURB, walk, lm=32)
        v.box(a, y0 - SIDE, 0, b, y0, CURB, walk, lm=32)
    for a, b in pieces(y0, y1, gaps_y):
        v.box(x0 - SIDE, a, 0, x0, b, CURB, walk, lm=32)
        v.box(x1, a, 0, x1 + SIDE, b, CURB, walk, lm=32)
    deep = 640
    for a, b in pieces(x0 - SIDE - deep, x1 + SIDE + deep, gaps_x):              # north
        for c, d in split(a, b, 900):
            building(v, rng, c, y1 + SIDE, d, y1 + SIDE + deep, night, floors=rng.randint(4, 10))
    for a, b in pieces(y0, y1 + SIDE, gaps_y):                                     # west and east
        for c, d in split(a, b, 900):
            building(v, rng, x0 - SIDE - deep, c, x0 - SIDE, d, night, floors=rng.randint(4, 10))
            building(v, rng, x1 + SIDE, c, x1 + SIDE + deep, d, night, floors=rng.randint(4, 10))


# ------------------------------------------------------------------ open country, roads out and the highway
def country(v, rng):
    """flat ground everywhere outside the city and the canyon"""
    xs = sorted({-HALF, CANYON[0], CITY[0], CITY[2], CANYON[2], HALF})
    ys = sorted({-HALF, CANYON[1], CANYON[3], CITY[1], CITY[3], HALF})
    for x0, x1 in zip(xs, xs[1:]):
        for y0, y1 in zip(ys, ys[1:]):
            mx, my = (x0 + x1) / 2, (y0 + y1) / 2
            if inside(CITY, mx, my) or inside(CANYON, mx, my):
                continue
            # its edges are rock where the canyon drops away (an edge with nothing on it would be see-through)
            rim = x0 <= CANYON[2] and x1 >= CANYON[0] and y0 <= CANYON[3] and y1 >= CANYON[1]
            v.box(x0, y0, -64, x1, y1, 0, {"top": ("tbmg/map/grass", "[1 0 0 0] 2", "[0 -1 0 0] 2"),
                                          "sides": "nature/cliffface002a" if rim else "tools/toolsnodraw"}, lm=96)
    placed = 0
    while placed < 260:                                                # trees and rocks between city and highway
        x, y = rng.randint(-INNER + 200, INNER - 200), rng.randint(-INNER + 200, INNER - 200)
        if inside((CITY[0] - 1100, CITY[1] - 500, CITY[2] + 1100, CITY[3] + 1100), x, y) or inside((-8600, -10100, 8600, -4700), x, y):
            continue
        if abs(y - 2200) < 500 or abs(x + 1100) < 500 or (abs(x) > 8000 and abs(y) > 8000):
            continue
        tree(v, rng, x, y, 0)
        placed += 1


def link_roads(v):
    """the four roads from the city out to the highway (the southern one crosses the canyon on a bridge)"""
    for north, mid, a, b in LINKS:
        spans = [(a, b, False)]
        if north and a < CANYON[1] < b:
            spans = [(a, CANYON[1], False), (CANYON[1], CANYON[3], True), (CANYON[3], b, False)]
        for c, d, bridge in spans:
            z0 = -40 if bridge else 0
            r = (mid - 256, c, mid + 256, d) if north else (c, mid - 256, d, mid + 256)
            tex = strip("tbmg/map/road_lane", north, mid - 256, 512)
            v.box(r[0], r[1], z0, r[2], r[3], 2, {"top": tex, "sides": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, lm=32)
            if bridge:
                for side in (-1, 1):                                   # rails and piers
                    x = mid + side * 264
                    v.box(x - 8, c, -40, x + 8, d, 44, "metal/metalwall026a", detail=True)
                for y in range(int(c) + 700, int(d) - 300, 900):
                    v.box(mid - 90, y - 60, -DEPTH - 192, mid + 90, y + 60, -40, "concrete/concretewall064a", detail=True)   # to the bed of the channel


def highway_path():
    """points (and the way of travel) round the middle of the highway ring"""
    c = RING - BEND
    pts = []

    def line(x0, y0, x1, y1):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) // 1750))
        for i in range(n):
            pts.append((x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n))

    def arc(cx, cy, a0):
        for i in range(14):
            a = math.radians(a0 + 90 * i / 14)
            pts.append((cx + BEND * math.cos(a), cy + BEND * math.sin(a)))
    # anticlockwise from the bottom of the east side; the straights are split where the roads out join them
    line(RING, -c, RING, 2200)
    line(RING, 2200, RING, c)
    arc(c, c, 0)
    line(c, RING, -1100, RING)
    line(-1100, RING, -c, RING)
    arc(-c, c, 90)
    line(-RING, c, -RING, 2200)
    line(-RING, 2200, -RING, -c)
    arc(-c, -c, 180)
    line(-c, -RING, -1100, -RING)
    line(-1100, -RING, c, -RING)
    arc(c, -c, 270)
    return pts


def highway(v):
    pts = highway_path()
    n = len(pts)
    half = HWIDTH / 2

    def side(i, s):
        (ax, ay), (bx, by), (cx, cy) = pts[i - 1], pts[i], pts[(i + 1) % n]
        dx, dy = cx - ax, cy - ay
        l = math.hypot(dx, dy)
        return (round(bx + dy / l * half * s), round(by - dx / l * half * s))
    for i in range(n):
        j = (i + 1) % n
        quad = [side(i, 1), side(j, 1), side(j, -1), side(i, -1)]
        (ax, ay), (bx, by) = pts[i], pts[j]
        l = math.hypot(bx - ax, by - ay)
        dx, dy = (bx - ax) / l, (by - ay) / l
        rx, ry = dy, -dx                                               # to the right of the way we go
        s = HWIDTH / 512
        u = "[%g %g 0 %g] %g" % (rx, ry, -((ax - rx * half) * rx + (ay - ry * half) * ry) / s, s)
        w = "[%g %g 0 %g] 4" % (dx, dy, -(ax * dx + ay * dy) / 4)
        v.prism(quad, 0, 2, ("tbmg/map/highway", u, w), "tbmg/map/curb", lm=64)
    return pts


def speed_sign(v, limit, x, y, north, z=0):
    """a post at the road side with a limit board facing the traffic that goes along the axis"""
    v.box(x - 4, y - 4, z, x + 4, y + 4, z + 112, "metal/metalwall026a", detail=True)
    name = "tbmg/map/limit_%d" % limit
    if north:        # read from the south and the north
        front = (name, "[1 0 0 %g] 0.375" % (-(x - 48) / 0.375), "[0 0 -1 %g] 0.375" % ((z + 208) / 0.375))
        back = (name, "[-1 0 0 %g] 0.375" % ((x + 48) / 0.375), "[0 0 -1 %g] 0.375" % ((z + 208) / 0.375))
        v.box(x - 48, y - 3, z + 112, x + 48, y + 3, z + 208, {"front": front, "back": back, "sides": "tbmg/map/curb", "top": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, detail=True)
    else:
        right = (name, "[0 1 0 %g] 0.375" % (-(y - 48) / 0.375), "[0 0 -1 %g] 0.375" % ((z + 208) / 0.375))
        left = (name, "[0 -1 0 %g] 0.375" % ((y + 48) / 0.375), "[0 0 -1 %g] 0.375" % ((z + 208) / 0.375))
        v.box(x - 3, y - 48, z + 112, x + 3, y + 48, z + 208, {"left": left, "right": right, "sides": "tbmg/map/curb", "top": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, detail=True)


def speed_signs(v):
    for c, w in NS:                                                    # city streets: 40
        for y in (-1500, 3500, 6100):
            speed_sign(v, 40, c + w // 2 + 56, y, True, CURB)
    for c, w in EW:
        for x in (-5100, 300, 5400):
            speed_sign(v, 40, x, c - w // 2 - 56, False, CURB)
    for north, mid, a, b in LINKS:                                     # the roads out: 60
        near = b - 500 if (b == CITY[0] or b == CITY[1]) else a + 500
        far = a + 500 if near == b - 500 else b - 500
        for at in (near, far):
            if north:
                speed_sign(v, 60, mid + 320, at, True)
            else:
                speed_sign(v, 60, at, mid - 320, False)
    edge = INNER - 90
    for at in (-5600, -2000, 4600, 6500):                              # the highway: 200
        speed_sign(v, 200, edge, at, True)
        speed_sign(v, 200, -edge, at, True)
        speed_sign(v, 200, at, edge, False)
        speed_sign(v, 200, at, -edge, False)


# ------------------------------------------------------------------ the canyon
def canyon(v, rng, night):
    x0, y0, x1, y1 = CANYON
    floor = -DEPTH
    rock, cliff = "nature/rockfloor006a", "nature/cliffface002a"
    creek0, creek1 = -7900, -6900                                      # the wastewater channel (y)
    big = lambda name: (name, "[1 0 0 0] 1", "[0 -1 0 0] 1")
    v.box(x0 - 64, y0 - 64, floor - 256, x1 + 64, creek0, floor, {"top": big(rock), "sides": "concrete/concretewall064a"}, lm=64)
    v.box(x0 - 64, creek1, floor - 256, x1 + 64, y1 + 64, floor, {"top": big(rock), "sides": "concrete/concretewall064a"}, lm=64)
    v.box(x0 - 64, creek0, floor - 320, x1 + 64, creek1, floor - 192, {"top": big(rock)}, lm=64)
    v.water(x0, creek0, floor - 192, x1, creek1, floor - 24, "tbmg/map/wastewater")
    for a, b in ((x0 - 64, x0), (x1, x1 + 64)):                        # ends of the channel and the canyon
        v.box(a, y0 - 64, floor - 320, b, y1 + 64, -64, {"sides": cliff, "top": big(rock)}, lm=64)
    for a, b in ((y0 - 64, y0), (y1, y1 + 64)):                        # long sides
        v.box(x0, a, floor, x1, b, -64, {"sides": cliff, "top": big(rock)}, lm=64)
    # sloping rock at the foot of both walls, in uneven lumps
    for x in range(x0, x1, 1000):
        for near, away in ((y0, 1), (y1, -1)):
            if near == y1 and x < -2600 and x + 1000 > -5900:
                continue                                              # the ramp goes here
            out = rng.randint(220, 520)
            high = rng.randint(260, 620)
            v.wedge(x, x + 1000, near, near + away * out, floor, floor + high, cliff)
    # a long ramp down from the north rim
    v.ramp(-5400, -2600, y1 - 340, y1, 0, floor, "concrete/concretefloor027a", "concrete/concretewall064a")
    v.box(-5900, y1 - 340, -64, -5400, y1, 0, {"top": "concrete/concretefloor027a", "sides": "concrete/concretewall064a", "bottom": "concrete/concretewall064a"}, detail=True)
    # grates: two footbridges over the channel and walkways beside it
    for x in (-5000, 2600):
        v.grate(x - 90, creek0 - 120, floor, x + 90, creek1 + 120, floor + 8)
    v.grate(x0 + 200, creek1 + 20, floor, x1 - 200, creek1 + 140, floor + 8)
    # drain outlets in the walls, barred with grates, dribbling into the channel
    for x in (-6200, -3400, 400, 3800, 6400):
        v.box(x - 110, y0, floor, x + 110, y0 + 90, floor + 200, "concrete/concretewall064a", detail=True)
        v.grate(x - 80, y0 + 90, floor + 24, x + 80, y0 + 96, floor + 172)
        v.box(x - 60, y0 + 90, floor - 24, x + 60, creek0, floor + 2, {"top": "tbmg/map/wastewater", "sides": "concrete/concretewall064a"}, detail=True)
    for _ in range(70):
        x, y = rng.randint(x0 + 200, x1 - 200), rng.choice([rng.randint(y0 + 500, creek0 - 120), rng.randint(creek1 + 220, y1 - 450)])
        v.ent("prop_static", origin="%d %d %d" % (x, y, floor + rng.randint(2, 12)), angles="0 %d %d" % (rng.randint(0, 359), rng.randint(-8, 8)),
              model="models/props_wasteland/rockgranite03b.mdl", solid=6, skin=0)
    if night:                                                          # the sickly glow off the water
        for x in range(x0 + 600, x1, 1400):
            v.ent("light", origin="%d %d %d" % (x, (creek0 + creek1) // 2, floor + 40), _light="90 255 70 260", _quadratic_attn=1,
                  _fifty_percent_distance=350, _zero_percent_distance=900)


# ------------------------------------------------------------------ the far skyline, in the 3D skybox
def skyline(v, rng):
    """a model of the land beyond the edge, at a sixteenth of the size, in a room of its own under the map"""
    cz, half = -13000, 2300
    sky = {"top": "tools/toolsskybox", "sides": "tools/toolsskybox", "bottom": "tools/toolsskybox"}
    t = 32
    for a, b, c, d, e, f in ((-half - t, -half - t, cz - 400 - t, half + t, half + t, cz - 400), (-half - t, -half - t, cz + 1200, half + t, half + t, cz + 1200 + t),
                             (-half - t, -half - t, cz - 400, -half, half + t, cz + 1200), (half, -half - t, cz - 400, half + t, half + t, cz + 1200),
                             (-half, -half - t, cz - 400, half, -half, cz + 1200), (-half, half, cz - 400, half, half + t, cz + 1200)):
        v.box(a, b, c, d, e, f, sky)
    v.ent("sky_camera", origin="0 0 %d" % cz, angles="0 0 0", scale=16, fogenable=1, fogcolor="150 170 196", fogstart=6000, fogend=60000, fogmaxdensity="0.6")
    edge = HALF // 16 + 2
    green = ("tbmg/map/grass", "[1 0 0 0] 0.25", "[0 -1 0 0] 0.25")
    for a, b, c, d in ((-half, -half, half, -edge), (-half, edge, half, half), (-half, -edge, -edge, edge), (edge, -edge, half, edge)):
        v.box(a, b, cz - 8, c, d, cz - 2, {"top": green}, detail=True, lm=32)
    for i in range(46):                                                # mountains all round
        a = math.radians(i * 360 / 46 + rng.uniform(-3, 3))
        r = rng.uniform(1550, 1900)
        w, h = rng.uniform(140, 300), rng.uniform(140, 430)
        v.peak(r * math.cos(a), r * math.sin(a), cz - 2, w, h, "nature/cliffface002a")
    styles = ["brick", "office", "stone", "white", "tan"]
    for cluster in range(9):                                           # towns and towers in the distance
        a = math.radians(cluster * 40 + rng.uniform(-10, 10))
        r = rng.uniform(1060, 1450)
        cx, cy = r * math.cos(a), r * math.sin(a)
        for _ in range(rng.randint(10, 18)):
            x, y = int(cx + rng.uniform(-130, 130)), int(cy + rng.uniform(-130, 130))
            if max(abs(x), abs(y)) < edge + 40:
                continue
            w, h = rng.randint(16, 36), rng.randint(30, 150)
            name = "tbmg/map/wall_" + rng.choice(styles)
            face = lambda u: (name, u, "[0 0 -1 %g] 0.0625" % ((cz - 2) * 16 % 256))
            v.box(x, y, cz - 2, x + w, y + w, cz - 2 + h, {"left": face("[0 1 0 0] 0.0625"), "right": face("[0 1 0 0] 0.0625"),
                                                          "front": face("[1 0 0 0] 0.0625"), "back": face("[1 0 0 0] 0.0625"), "top": "tbmg/map/roof_top"}, detail=True, lm=32)


# ------------------------------------------------------------------ lights, signs of life, edges
def street_lamp(v, night, x, y, z, yaw):
    v.ent("prop_static", origin="%d %d %d" % (x, y, z), angles="0 %d 0" % yaw, model="models/tbmg/props/street_lamp.mdl",
          solid=6, skin=1 if night else 0, fademindist=-1)
    if night:
        a = math.radians(yaw)
        hx, hy, hz = x + 98 * math.cos(a), y + 98 * math.sin(a), z + 306
        v.ent("light_spot", origin="%.1f %.1f %.1f" % (hx, hy, hz), angles="-90 0 0", pitch=-90, _cone=72, _inner_cone=34,
              _exponent=1, _light="255 210 140 520", _constant_attn=0, _linear_attn=0, _quadratic_attn=1, _fifty_percent_distance=300,
              _zero_percent_distance=760)


def lamps(v, night, ring):
    spots = []
    for roads, others, north in ((NS, EW, True), (EW, NS, False)):
        for c, w in roads:
            lo, hi = (CITY[1], CITY[3]) if north else (CITY[0], CITY[2])
            for side in (-1, 1):
                off = c + side * (w // 2 + 26)
                t = lo + 700 if side > 0 else lo + 1150
                while t < hi - 300:
                    if not any(abs(t - oc) < ow / 2 + 200 for oc, ow in others):
                        x, y = (off, t) if north else (t, off)
                        yaw = (180 if side > 0 else 0) if north else (270 if side > 0 else 90)
                        spots.append((x, y, CURB, yaw))
                    t += 900
    for north, mid, a, b in LINKS:
        t = a + 600
        side = 1
        while t < b - 300:
            off = mid + side * 300
            x, y = (off, t) if north else (t, off)
            yaw = (180 if side > 0 else 0) if north else (270 if side > 0 else 90)
            if not (north and CANYON[1] - 100 < t < CANYON[3] + 100):
                spots.append((x, y, 0, yaw))
            t, side = t + 700, -side
    n = len(ring)
    for i in range(n):                                                 # the highway, along its outer edge
        (ax, ay), (bx, by) = ring[i], ring[(i + 1) % n]
        length = math.hypot(bx - ax, by - ay)
        if i % max(1, int(1800 // max(length, 1))):
            continue
        dx, dy = (bx - ax) / length, (by - ay) / length
        x, y = ax + dy * (HWIDTH / 2 + 60), ay - dx * (HWIDTH / 2 + 60)           # anticlockwise: right is outwards
        spots.append((round(x), round(y), 0, round(math.degrees(math.atan2(dx, -dy))) % 360))
    for s in spots:
        street_lamp(v, night, *s)
    return len(spots)


def places(v, night):
    spawns = [(-2400, -2400), (-2600, 150), (300, -2100), (3000, -1850), (300, 1420), (-5050, 850)]
    for x, y in spawns:
        hit = [b for b in v.walls if b[0] - 24 < x < b[2] + 24 and b[1] - 24 < y < b[3] + 24]
        assert not hit, "a spawn point is inside a building at %d, %d" % (x, y)
    for i, (x, y) in enumerate(spawns):
        v.ent("info_player_start", origin="%d %d %d" % (x, y, CURB + 8), angles="0 %d 0" % (90 * i % 360))
    seen = set()                                                       # walking points along the pavements
    for c, w in NS + EW:
        north = (c, w) in NS
        others = EW if north else NS
        lo, hi = (CITY[1], CITY[3]) if north else (CITY[0], CITY[2])
        for side in (-1, 1):
            off = c + side * (w // 2 + 72)
            t = lo + 150
            while t < hi - 100:
                x, y = (off, t) if north else (t, off)
                if not any(abs(t - oc) < ow / 2 for oc, ow in others) and (x // 250, y // 250) not in seen:
                    seen.add((x // 250, y // 250))
                    v.ent("info_node", origin="%d %d %d" % (x, y, CURB + 12))
                t += 560
    for x in range(-12000, 12001, 2000):                               # flying points for helicopters and gunships
        for y in range(-12000, 12001, 2000):
            v.ent("info_node_air", origin="%d %d %d" % (x, y, 1900), nodeheight=0)


def shell(v):
    sky = {"top": "tools/toolsskybox", "sides": "tools/toolsskybox", "bottom": "tools/toolsskybox"}
    t, low = 64, -DEPTH - 640
    v.box(-HALF - t, -HALF - t, low - t, HALF + t, HALF + t, low, sky)
    v.box(-HALF - t, -HALF - t, SKY, HALF + t, HALF + t, SKY + t, sky)
    v.box(-HALF - t, -HALF - t, low, -HALF, HALF + t, SKY, sky)
    v.box(HALF, -HALF - t, low, HALF + t, HALF + t, SKY, sky)
    v.box(-HALF, -HALF - t, low, HALF, -HALF, SKY, sky)
    v.box(-HALF, HALF, low, HALF, HALF + t, SKY, sky)


def make(night):
    import interiors
    v, rng = Vmf(), random.Random(20261215)
    shell(v)
    blocks = streets(v)
    city_blocks(v, rng, blocks, night, interiors)
    outskirts(v, rng, night)
    country(v, rng)
    link_roads(v)
    ring = highway(v)
    canyon(v, rng, night)
    skyline(v, rng)
    speed_signs(v)
    count = lamps(v, night, ring)
    places(v, night)
    if night:
        v.ent("light_environment", origin="0 0 1500", angles="0 130 0", pitch=-48, _light="92 116 170 42", _ambient="50 64 100 24",
              _lightHDR="-1 -1 -1 1", _ambientHDR="-1 -1 -1 1", SunSpreadAngle=4)
    else:
        v.ent("light_environment", origin="0 0 1500", angles="0 130 0", pitch=-52, _light="255 240 214 420", _ambient="160 184 220 110",
              _lightHDR="-1 -1 -1 1", _ambientHDR="-1 -1 -1 1", SunSpreadAngle=4)
    return v.text("sky_borealis01" if night else "sky_day01_01"), count


# ------------------------------------------------------------------ compiling
def lend(folder):
    """the compilers only look in the game folder: lend it our materials and lamp, and remember what to take back"""
    lent = []
    for rel in ("materials/tbmg/map", "materials/models/tbmg/props", "models/tbmg/props"):
        src, dst = os.path.join(REPO, *rel.split("/")), os.path.join(GAME, *rel.split("/"))
        os.makedirs(dst, exist_ok=True)
        for name in os.listdir(src):
            to = os.path.join(dst, name)
            if not os.path.exists(to):
                shutil.copyfile(os.path.join(src, name), to)
                lent.append(to)
            elif filecmp.cmp(os.path.join(src, name), to, shallow=False):
                lent.append(to)                  # left behind by a run that was cut off: take it back this time
            else:
                raise SystemExit("in the way, and not ours as it is now: " + to)
    return lent


def give_back(lent):
    for path in lent:
        os.remove(path)


def compile_map(name, night):
    os.makedirs(WORK, exist_ok=True)
    text, lamps_made = make(night)
    base = os.path.join(WORK, name)
    with open(base + ".vmf", "w", newline="\n") as f:
        f.write(text)
    shutil.copyfile(base + ".vmf", os.path.join(HERE, name + ".vmf"))          # open this one in Hammer
    # Gently: one processor thread at idle priority. A full speed compile loads every core at once, which some
    # computers cannot take (set TBMG_MAP_THREADS to use more).
    threads = ["-threads", os.environ.get("TBMG_MAP_THREADS", "1")]
    for exe, args in (("vbsp.exe", ["-low"]), ("vvis.exe", ["-low", "-fast", *threads]),
                      ("vrad.exe", ["-low", *threads, "-StaticPropLighting", "-bounce", "12"])):
        r = subprocess.run([os.path.join(TOOLS, exe), *args, "-game", GAME, base], capture_output=True, text=True, errors="replace", cwd=WORK)
        out = r.stdout + r.stderr
        with open(base + "_" + exe[:-4] + ".log", "w", errors="replace") as f:
            f.write(out)
        bad = [l for l in out.splitlines() if any(k in l for k in ("**** leaked", "Error", "error", "not found", "Can't"))]
        print(exe, "exit", r.returncode, "|", "; ".join(dict.fromkeys(bad[:6])), flush=True)
        if r.returncode != 0 or "leaked" in out:
            raise SystemExit(exe + " failed, see " + base + "_" + exe[:-4] + ".log")
    os.makedirs(os.path.join(REPO, "maps"), exist_ok=True)
    shutil.copyfile(base + ".bsp", os.path.join(REPO, "maps", name + ".bsp"))
    print(name, "compiled,", lamps_made, "street lights,", os.path.getsize(base + ".bsp") // 1024, "KB", flush=True)


def main():
    which = sys.argv[1:] or ["day", "night"]
    lent = lend(WORK)
    try:
        for w in which:
            compile_map("tbmg_city_night" if w == "night" else "tbmg_city", w == "night")
    finally:
        give_back(lent)
        print("took back", len(lent), "lent files")


if __name__ == "__main__":
    main()
