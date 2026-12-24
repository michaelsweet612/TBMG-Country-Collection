"""Build the TbMg Main City maps (tbmg_main_city by day, tbmg_main_city_night) from scratch and compile them.

The city, a highway ring round it, two concrete canals with bridges (canals.py), buildings you can walk
into (interiors.py), and a gas station, a corrupted forest and the far skyline with the Citadel (extras.py).

usage: python city.py            (both)      python city.py day | night
Needs textures.py, signs.py and trafficlight.py to have been run. Uses Garry's Mod's own vbsp, vvis and vrad.
"""
import filecmp
import math
import os
import random
import shutil
import subprocess
import sys

import canals
import countryside
import hills
import extras
import haunted
import highway
import mansion
import mountain
import nodes
import scp
import secret
import signals
import signs
import town
import tunnel
import under
from vmf import Vmf, board, facade, flat, strip

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
GAME = os.path.join(GMOD, "garrysmod")
TOOLS = os.path.join(GMOD, "bin", "win64")
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_mapbuild")

HALF, SKY = 14800, 3200             # the edge of the world, and the sky's height
SIDE, CURB = 128, 8                 # pavement width and height
# the city's streets: (middle, width).  The 640 wide ones are the main avenues.
NS = [(-6400, 512), (-3700, 512), (-1100, 640), (1700, 512), (4300, 512), (6600, 512)]     # run north-south, at these x
EW = [(-3200, 512), (-500, 512), (2200, 640), (4900, 512), (7400, 512)]                    # run east-west, at these y
CITY = (NS[0][0] - 256, EW[0][0] - 256, NS[-1][0] + 256, EW[-1][0] + 256)                  # x0, y0, x1, y1
# roads from the city out to where they climb over the highway: (runs north-south?, middle, from, to)
LINKS = [(False, 2200, -highway.START, CITY[0]), (False, 2200, CITY[2], highway.START), (True, -1100, CITY[3], highway.START),
         (True, -1100, -(highway.SOUTH - 2800), CITY[1])]
INNER = highway.INNER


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
                v.carve(x0, y0, -64, x1, y1, 0, {"top": "tbmg/map/road_plain"}, detail=FLOOR_DETAIL, lm=32)
            elif ns or ew:
                north = bool(ns)
                lo, hi = (y0, y1) if north else (x0, x1)
                for a, b, kind in ((lo, lo + 128, "cross"), (lo + 128, hi - 128, "lane"), (hi - 128, hi, "cross")):
                    r = (x0, a, x1, b) if north else (a, y0, b, y1)
                    if kind == "cross":                              # a crossing at each end of a street
                        tex = flat("tbmg/map/road_cross", r[0], r[1], r[2] - r[0], r[3] - r[1], 512, 128, swap=not north)
                    else:
                        tex = strip("tbmg/map/road_lane", north, x0 if north else y0, w if north else h)
                    v.carve(r[0], r[1], -64, r[2], r[3], 0, {"top": tex}, detail=FLOOR_DETAIL, lm=32)
            else:
                blocks.append((x0, y0, x1, y1))
    return blocks


def pave(v, block, ground):
    """pavement round the four sides of a block and `ground` inside; returns the inside"""
    x0, y0, x1, y1 = block
    ix0, iy0, ix1, iy1 = x0 + SIDE, y0 + SIDE, x1 - SIDE, y1 - SIDE
    walk = {"top": "tbmg/map/sidewalk", "sides": "tbmg/map/curb"}
    v.carve(x0, y0, -64, ix0, y1, CURB, walk, detail=FLOOR_DETAIL, lm=32)
    v.carve(ix1, y0, -64, x1, y1, CURB, walk, detail=FLOOR_DETAIL, lm=32)
    v.carve(ix0, y0, -64, ix1, iy0, CURB, walk, detail=FLOOR_DETAIL, lm=32)
    v.carve(ix0, iy1, -64, ix1, y1, CURB, walk, detail=FLOOR_DETAIL, lm=32)
    v.carve(ix0, iy0, -64, ix1, iy1, CURB, {"top": ground}, detail=FLOOR_DETAIL, lm=48)
    return ix0, iy0, ix1, iy1


def split(a, b, ideal):
    n = max(1, int(round((b - a) / ideal)))
    step = (b - a) / n
    return [(int(round(a + i * step)), int(round(a + (i + 1) * step))) for i in range(n)]


# Half-Life 2 building fronts: the street floors, and upper floors with where their windows are (for the night lamps)
STREET = ["010c", "010h", "017j", "002e", "001h", "003c"]
UPPER = {"001d": [], "002c": [(.12, .21, .37, .74), (.61, .21, .87, .74)], "003d": [(.13, .26, .39, .80), (.62, .26, .88, .80)],
         "004c": [(.11, .13, .37, .62), (.62, .13, .87, .62)], "005c": [(.16, .20, .42, .68), (.59, .20, .86, .68)],
         "005d": [(.15, .24, .41, .73), (.59, .24, .85, .73)], "012c": [(.16, .26, .39, .78), (.60, .26, .83, .78)],
         "019c": [(.16, .19, .40, .68), (.60, .19, .83, .68)], "019d": [(.14, .32, .37, .81), (.57, .32, .80, .81)]}
FLOOR_DETAIL = os.environ.get("TBMG_NO_DETAIL") is None          # flat ground and roads are detail: they need not split the world
MAX_LAMPS = 260                     # each is a brush, and a map may only have 8192


def lit_windows(v, rng, x0, y0, x1, y1, base, floors, rects):
    """some rooms have their lamps on: a bright pane over the painted window"""
    for face in ("s", "n", "w", "e"):
        along0, along1 = (x0, x1) if face in "sn" else (y0, y1)
        for floor in range(floors):
            for i in range((along1 - along0) // 128):
                for u0, v0, u1, v1 in rects:
                    if v.lamps >= MAX_LAMPS or rng.random() > 0.011:
                        continue
                    a, b = along0 + (i + u0) * 128, along0 + (i + u1) * 128
                    top = base + (floor + 1) * 128 - v0 * 128
                    low = base + (floor + 1) * 128 - v1 * 128
                    at = {"s": y0, "n": y1, "w": x0, "e": x1}[face]
                    out = -1 if face in "sw" else 1
                    mid = (a + b) / 2
                    x, y = (mid, at + out) if face in "sn" else (at + out, mid)
                    board(v, "tbmg/map/lit_window", round(x), round(y), round(low), round(b - a), round(top - low), face, pixels=(64, 128),
                          plain="tools/toolsnodraw")          # only the pane itself: the map is near its limit
                    v.lamps += 1


def building(v, rng, x0, y0, x1, y1, night, floors=None, style=None):
    front = style or rng.choice(list(UPPER))
    street = "building_template/building_template" + rng.choice(STREET)
    floors = floors or rng.randint(2, 8)
    top = CURB + 128 + floors * 128
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, -64, x1, y1, CURB + 128, facade(street, x0, y0, CURB), lm=64)
    upper = facade("building_template/building_template" + front, x0, y0, CURB + 128)
    upper["top"] = "tbmg/map/roof_top"
    v.box(x0, y0, CURB + 128, x1, y1, top, upper, lm=64)
    v.box(x0 - 8, y0 - 8, top, x1 + 8, y1 + 8, top + 10, {"top": "tbmg/map/roof_top", "sides": "tbmg/map/curb"}, detail=True, lm=64)   # a ledge
    if night:
        lit_windows(v, rng, x0, y0, x1, y1, CURB + 128, floors, UPPER[front])
    for _ in range(rng.randint(0, 2)):
        w, d = rng.randint(48, 128), rng.randint(48, 128)
        if x1 - x0 > w + 80 and y1 - y0 > d + 80:
            a, b = rng.randint(x0 + 40, x1 - w - 40), rng.randint(y0 + 40, y1 - d - 40)
            v.box(a, b, top, a + w, b + d, top + rng.randint(32, 72), "metal/metalwall048a", detail=True, lm=64)


# trees with their leaves on: model, and how much room its branches want
TREES = [("oak_tree01", 650), ("tree_poplar_01", 200), ("tree_pine05", 200), ("tree_pine06", 200), ("tree_deciduous_02a", 300)]
SMALL_TREES = ["tree_deciduous_02a", "tree_deciduous_03a"]


def tree(v, rng, x, y, z, model=None):
    model = model or rng.choice(SMALL_TREES)
    v.static("models/props_foliage/%s.mdl" % model, x, y, z, rng.randint(0, 359), fade=5200)


def column_row(block):
    xs, ys = [c for c, _ in NS], [c for c, _ in EW]
    cx, cy = (block[0] + block[2]) / 2, (block[1] + block[3]) / 2
    return sum(1 for c in xs if c < cx) - 1, sum(1 for c in ys if c < cy) - 1


# which block (column from the west, row from the south) holds what
SPECIAL = {(1, 1): "hotel", (2, 1): "square", (3, 1): "market", (3, 2): "hospital", (2, 2): "bank",
           (1, 2): "scp_woods", (1, 0): "plaza", (2, 0): "park", (3, 0): "lot", (0, 3): "haunted",
           (4, 1): "parking"}


def city_blocks(v, rng, blocks, night, interiors):
    for block in blocks:
        kind = SPECIAL.get(column_row(block), "houses")
        ground = {"park": "tbmg/map/grass", "lot": "tbmg/map/lot", "mansion": "tbmg/map/grass", "haunted": "tbmg/map/rot",
                  "president": "tbmg/map/grass", "parking": "tbmg/map/lot", "square": "tbmg/map/stone",
                  "scp_woods": "tbmg/map/grass"}.get(kind, "tbmg/map/sidewalk")
        ix0, iy0, ix1, iy1 = pave(v, block, ground)
        cx, cy = (ix0 + ix1) // 2, (iy0 + iy1) // 2
        if kind == "park":
            for _ in range(24):
                tree(v, rng, rng.randint(ix0 + 160, ix1 - 160), rng.randint(iy0 + 160, iy1 - 160), CURB)
        elif kind == "scp_woods":
            scp.build(v, rng, ix0, iy0, ix1, iy1, night, tree)
        elif kind == "plaza":
            for dx in (-520, 520):
                for dy in (-520, 520):
                    tree(v, rng, cx + dx, cy + dy, CURB)
            v.box(cx - 96, cy - 96, CURB, cx + 96, cy + 96, CURB + 40, {"sides": "tbmg/map/curb", "top": "tbmg/map/grass"}, detail=True)
        elif kind == "mansion":
            mansion.build(v, rng, ix0, iy0, ix1, iy1, night)
        elif kind == "lot":
            extras.gas_station(v, rng, ix0, iy0, ix1, iy1, night)
        elif kind == "haunted":
            haunted.build(v, rng, night)
        elif kind == "president":
            town.president(v, rng, ix0, iy0, ix1, iy1, night, tree, street_lamp)
        elif kind == "parking":
            town.parking(v, rng, ix0, iy0, ix1, iy1, night, street_lamp)
        elif kind == "square":
            town.square(v, rng, ix0, iy0, ix1, iy1, night, tree, street_lamp)
            interiors.hotdog(v, rng, cx + 420, iy0, night, y=420)         # hot dog stand right at spawn
            for a, b in split(ix0 + 100, ix1 - 100, 560):                 # shops along the north side
                building(v, rng, a, iy1 - 420, b - 60, iy1 - 40, night, floors=rng.randint(1, 2))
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
        v.box(a, y1, 0, b, y1 + SIDE, CURB, walk, detail=FLOOR_DETAIL, lm=32)
        v.box(a, y0 - SIDE, 0, b, y0, CURB, walk, detail=FLOOR_DETAIL, lm=32)
    for a, b in pieces(y0, y1, gaps_y):
        v.box(x0 - SIDE, a, 0, x0, b, CURB, walk, detail=FLOOR_DETAIL, lm=32)
        v.box(x1, a, 0, x1 + SIDE, b, CURB, walk, detail=FLOOR_DETAIL, lm=32)
    deep = 640
    for a, b in pieces(x0 - SIDE - deep, x1 + SIDE + deep, gaps_x):              # north
        for c, d in split(a, b, 900):
            building(v, rng, c, y1 + SIDE, d, y1 + SIDE + deep, night, floors=rng.randint(4, 10))
    for a, b in pieces(y0, y1 + SIDE, gaps_y):                                     # west and east
        for c, d in split(a, b, 900):
            building(v, rng, x0 - SIDE - deep, c, x0 - SIDE, d, night, floors=rng.randint(4, 10))
            building(v, rng, x1 + SIDE, c, x1 + SIDE + deep, d, night, floors=rng.randint(4, 10))


# ------------------------------------------------------------------ open country, roads out and the highway
def country(v, rng, land):
    """flat ground everywhere outside the city, the canals and the corrupted forest (which make their own)"""
    holes = [CITY, extras.ROT, countryside.REGION] + list(countryside.DITCH_SEGMENTS) \
        + [canals.outside(c) for c in canals.CANALS] + hills.RECTS
    xs = sorted({-HALF, HALF} | {h[0] for h in holes} | {h[2] for h in holes})
    ys = sorted({-HALF, HALF} | {h[1] for h in holes} | {h[3] for h in holes})
    for y0, y1 in zip(ys, ys[1:]):                                       # long strips, not a box for every square
        start = None
        for x0, x1 in zip(xs, xs[1:]):
            mx, my = (x0 + x1) / 2, (y0 + y1) / 2
            if any(inside(h, mx, my) for h in holes):
                if start is not None:
                    v.box(start, y0, -64, x0, y1, 0, {"top": "tbmg/map/yard", "sides": "tbmg/map/earth"}, detail=FLOOR_DETAIL, lm=96)
                    start = None
            elif start is None:
                start = x0
        if start is not None:
            v.box(start, y0, -64, xs[-1], y1, 0, {"top": "tbmg/map/yard", "sides": "tbmg/map/earth"}, detail=FLOOR_DETAIL, lm=96)
    keep_off = [(CITY[0] - 900, CITY[1] - 500, CITY[2] + 900, CITY[3] + 900), extras.ROT, (-9500, 2400, -9000, 3420), mountain.FOOT] + town.KEEP_OFF \
        + list(countryside.DITCH_SEGMENTS) + [canals.outside(c) for c in canals.CANALS] + hills.RECTS
    placed = 0
    while placed < 220:                                                # woods between the city and the highway
        x, y = rng.randint(-INNER + 200, INNER - 200), rng.randint(-INNER + 200, INNER - 200)
        model, room = rng.choice(TREES)
        if any(inside((a - room, b - room, c + room, d + room), x, y) for a, b, c, d in keep_off):
            continue
        if highway.busy(x, y, room) or abs(y - 2200) < 260 + room or abs(x + 1100) < 260 + room or max(abs(x), y) > INNER - room \
                or y < -(highway.SOUTH - highway.FOOT - room) or (abs(x) > 8000 and (y > 8000 or y < -5000)):
            continue
        tree(v, rng, x, y, 0, model)
        placed += 1
    placed = 0
    while placed < 240:                                                # pine woods beyond the highway, and in the countryside
        x, y = rng.randint(-HALF + 200, HALF - 200), rng.randint(-HALF + 100, HALF - 200)
        beyond = abs(x) > highway.OUTER + 200 or y > highway.OUTER + 200 or y < -(highway.SOUTH + highway.FOOT + 300)
        if not beyond or highway.busy(x, y, 300) or tunnel.covers(x, y, 200) or not land.clear(x, y, 180):
            continue
        tree(v, rng, x, y, 0, rng.choice(["tree_pine05", "tree_pine06"]))
        placed += 1


def turnarounds(v, night):
    """on each long side of the highway, a packed gravel crossing over the middle for authorized vehicles"""
    for side, at in ((1, -2800), (-1, -2800)):
        cx = side * highway.RING
        for y0, y1, w0, w1 in ((-220, -110, highway.MED - 70, highway.MED), (-110, 110, highway.MED, highway.MED), (110, 220, highway.MED, highway.MED - 70)):
            v.prism([(cx - w0, at + y0), (cx + w0, at + y0), (cx + w1, at + y1), (cx - w1, at + y1)], -8, highway.DECK + 1,
                    "tbmg/map/earth", "tbmg/map/curb", detail=True, lm=48)
        for dy, face in ((-250, "s"), (250, "n")):
            v.box(cx - 3, at + dy - 3, 0, cx + 3, at + dy + 3, highway.DECK + 70, "metal/metalwall026a", detail=True)
            board(v, "tbmg/map/sign_median%s" % ("_lit" if night else ""), cx, at + dy + (-4 if face == "s" else 4), highway.DECK + 70,
                  128, 32, face)


def occluders(v, most=96):
    """a hidden box inside each solid building from ground level to roof: anything behind the wall is not drawn at all"""
    solid = []
    for x0, y0, x1, y1 in v.walls:
        parts = [b for b in v.boxes if b[0] == x0 and b[1] == y0 and b[3] == x1 and b[4] == y1]
        if parts and x1 - x0 >= 320 and y1 - y0 >= 320:
            z0 = max(min(b[2] for b in parts), -8)
            z1 = max(b[5] for b in parts)
            if z1 - z0 >= 240:
                solid.append(((x1 - x0 + y1 - y0) * (z1 - z0), x0, y0, z0, x1, y1, z1))
    for _, x0, y0, z0, x1, y1, z1 in sorted(solid, reverse=True)[:most]:
        with v.group("func_occluder", StartActive=1):
            v.box(x0 + 24, y0 + 24, z0 + 8, x1 - 24, y1 - 24, z1 - 8, "tools/toolsoccluder")


def link_roads(v):
    """the four roads from the city out to the highway (the two that run north-south cross a canal)"""
    for north, mid, a, b in LINKS:
        spans = [(a, b)]
        if north:
            for x0, y0, x1, y1 in canals.CANALS:                       # the canal carries its own bridge
                spans = [p for c, d in spans for p in (((c, y0 - canals.WALL), (y1 + canals.WALL, d)) if c < y0 < d else ((c, d),))]
        for c, d in spans:
            r = (mid - 256, c, mid + 256, d) if north else (c, mid - 256, d, mid + 256)
            tex = strip("tbmg/map/road_lane", north, mid - 256, 512)
            v.box(r[0], r[1], 0, r[2], r[3], 2, {"top": tex, "sides": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, detail=FLOOR_DETAIL, lm=32)


def speed_sign(v, limit, x, y, north, z=0):
    """a thin post at the road side with a small limit board facing the traffic both ways"""
    v.box(x - 2, y - 2, z, x + 2, y + 2, z + 80, "metal/metalwall026a", detail=True)
    name = "tbmg/map/limit_%d" % limit
    if north:
        board(v, name, x, y - 3, z + 78, 34, 34, "s", pixels=(256, 256))
        board(v, name, x, y + 3, z + 78, 34, 34, "n", pixels=(256, 256))
    else:
        board(v, name, x + 3, y, z + 78, 34, 34, "e", pixels=(256, 256))
        board(v, name, x - 3, y, z + 78, 34, 34, "w", pixels=(256, 256))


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
    off = highway.EDGE + 40                                            # just off the inner carriageway's edge, on its bank
    z = int(highway.DECK * (highway.FOOT - off) / (highway.FOOT - highway.EDGE))
    edge, south = highway.RING - off, -(highway.SOUTH - off)
    for at in (-4200, -2600, 4600, 6500):                              # the highway: 200
        for x, y, north in ((edge, at, True), (-edge, at, True), (at, edge, False), (at, south, False)):
            if not highway.busy(x, y, 100):
                speed_sign(v, 200, x, y, north, z)


# ------------------------------------------------------------------ lights, signs of life, edges
def street_lamp(v, night, x, y, z, yaw):
    """the Half-Life 2 lamp post, its arm reaching `yaw` (the model's own arm points along +Y)"""
    v.ent("prop_static", origin="%d %d %d" % (x, y, z), angles="0 %d 0" % ((yaw - 90) % 360),
          model="models/props_c17/lamppost03a_%s.mdl" % ("on" if night else "off"), solid=6, fademindist=4200, fademaxdist=5400)
    if night:
        a = math.radians(yaw)
        hx, hy, hz = x + 88 * math.cos(a), y + 88 * math.sin(a), z + 432
        v.ent("light_spot", origin="%.1f %.1f %.1f" % (hx, hy, hz), angles="-90 0 0", pitch=-90, _cone=70, _inner_cone=34,
              _exponent=1, _light="255 210 140 900", _constant_attn=0, _linear_attn=0, _quadratic_attn=1, _fifty_percent_distance=420,
              _zero_percent_distance=1100)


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
            if not (north and any(c[1] - 160 < t < c[3] + 160 for c in canals.CANALS)):
                spots.append((x, y, 0, yaw))
            t, side = t + 700, -side
    n = len(ring)
    for i in range(n):                                                 # the highway, along its outer edge
        (ax, ay), (bx, by) = ring[i], ring[(i + 1) % n]
        length = math.hypot(bx - ax, by - ay)
        if i % max(1, int(1800 // max(length, 1))):
            continue
        dx, dy = (bx - ax) / length, (by - ay) / length
        x, y = ax + dy * (highway.FOOT + 60), ay - dx * (highway.FOOT + 60)          # anticlockwise: right is outwards
        if not highway.busy(x, y, 200):
            spots.append((round(x), round(y), 0, round(math.degrees(math.atan2(dx, -dy))) % 360))
    spots = [s for s in spots if not any(abs(s[0] - x) < 130 and abs(s[1] - y) < 130 for x, y in under.CHAMBERS)]      # not down a manhole
    heads = []
    for s in spots:
        street_lamp(v, night, *s)
        x, y, z, yaw = s
        heads.append((round(x + 88 * math.cos(math.radians(yaw))), round(y + 88 * math.sin(math.radians(yaw))), z + 428))
    return heads


def places(v, night):
    spawns = town.square_spawns()                                      # everyone starts in the town square
    for x, y in spawns:
        hit = [b for b in v.walls if b[0] - 24 < x < b[2] + 24 and b[1] - 24 < y < b[3] + 24]
        assert not hit, "a spawn point is inside a building at %d, %d" % (x, y)
    for i, (x, y) in enumerate(spawns):
        v.ent("info_player_start", origin="%d %d %d" % (x, y, CURB + 8), angles="0 90 0")
    # flying points for helicopters and gunships.  The game only joins two of them when they are less than
    # 1440 apart, so they are laid 1250 apart, high enough to clear the tallest roof.
    for x in range(-12500, 12501, 1250):
        for y in range(-12500, 12501, 1250):
            v.ent("info_node_air", origin="%d %d %d" % (x, y, 1900), nodeheight=0)


def shell(v):
    sky = {"top": "tools/toolsskybox", "sides": "tools/toolsskybox", "bottom": "tools/toolsskybox"}
    t, low = 64, -canals.DEPTH - 640
    west = tunnel.WEST
    v.box(west - t, -HALF - t, low - t, HALF + t, HALF + t, low, sky)
    v.box(west - t, -HALF - t, SKY, HALF + t, HALF + t, SKY + t, sky)
    v.box(west - t, -HALF - t, low, west, HALF + t, SKY, sky)
    v.box(HALF, -HALF - t, low, HALF + t, HALF + t, SKY, sky)
    v.box(west, -HALF - t, low, HALF, -HALF, SKY, sky)
    v.box(west, HALF, low, HALF, HALF + t, SKY, sky)


def underground_seal(v):
    """Fill the empty underground void (z = -960..-64) with solid nodraw world brushes so VVIS
    cannot peek beneath hills/buildings or waste thousands of vis portals underground."""
    low = -canals.DEPTH - 640
    keep = [
        (-5700, -3100, -264, 5800, 6700, -64),                                         # sewers, bank vault, haunted cellar, breaking road
        (countryside.DITCH[0] - 30, countryside.DITCH_Y[0] - 20, -80,
         countryside.DITCH[1] + 30, countryside.DITCH_Y[1] + 20, -64),                 # countryside ditch
        (secret.X0 - secret.WALL, secret.Y0 - secret.WALL, secret.Z0 - secret.WALL,
         secret.X1 + secret.WALL, secret.Y1 + secret.WALL, secret.Z1 + secret.WALL),   # secret room
    ]
    for sx0, sy0, sx1, sy1 in countryside.DITCH_SEGMENTS:
        keep.append((sx0 - 16, sy0 - 16, -80, sx1 + 16, sy1 + 16, -64))
    for cx0, cy0, cx1, cy1 in canals.CANALS:
        keep.append((cx0 - canals.WALL, cy0 - canals.WALL, -canals.DEPTH - 128, cx1 + canals.WALL, cy1 + canals.WALL, -64))
    keep.extend(mansion.underground_keep())
    keep.extend(scp.underground_keep())
    pieces = [(tunnel.WEST, -HALF, low, HALF, HALF, -64)]
    for h in keep:
        out = []
        for p in pieces:
            if not all(h[i] < p[i + 3] and h[i + 3] > p[i] for i in range(3)):
                out.append(p)
                continue
            p = list(p)
            for i in range(3):
                if p[i] < h[i]:
                    q = list(p)
                    q[i + 3] = h[i]
                    out.append(tuple(q))
                    p[i] = h[i]
                if p[i + 3] > h[i + 3]:
                    q = list(p)
                    q[i] = h[i + 3]
                    out.append(tuple(q))
                    p[i + 3] = h[i + 3]
        pieces = out
    for p in pieces:
        if p[3] - p[0] >= 1 and p[4] - p[1] >= 1 and p[5] - p[2] >= 1:
            v.box(*p, "tools/toolsnodraw", detail=False, lm=128)
    # Thin nodraw seal inside the city street/sidewalk thickness (-64..-40), carved around every manhole/stair hole
    v.carve(-5700, -3100, -64, 5800, 6700, -40, "tools/toolsnodraw", detail=False, lm=128)


def vis_hints(v):
    """Horizontal hint planes cap ground-level visleaves below hill/building height so VVIS cannot peek
    over perimeter hills, and a high-sky func_viscluster collapses empty upper-sky leaves into one cluster."""
    hint = {"top": "tools/toolshint", "sides": "tools/toolsskip", "bottom": "tools/toolsskip"}
    v.box(tunnel.WEST, -HALF, 376, HALF, HALF, 384, hint, detail=False)
    v.box(tunnel.WEST, -HALF, 1528, HALF, HALF, 1536, hint, detail=False)
    with v.group("func_viscluster"):
        v.box(-11000, -HALF + 64, 1544, HALF - 64, HALF - 64, SKY - 8, "tools/toolstrigger")


def make(night):
    import interiors
    v, rng = Vmf(), random.Random(20261215)
    v.lamps = 0
    iy_bank = EW[2][0] + EW[2][1] // 2 + SIDE
    wx0, wy0, wx1, wy1 = interiors.bank_well(332, iy_bank)
    v.holes = under.holes() + haunted.holes() + mansion.holes() + scp.holes() + [(wx0, wy0, under.CEIL, wx1, wy1, CURB + 3)]
    shell(v)
    underground_seal(v)
    vis_hints(v)
    blocks = streets(v)
    lights = signals.build(v, signals.junctions(NS, EW, -1100, 2200))
    signs.junction_stops(v, NS, EW, -1100, 2200, CURB)
    v.blocks = blocks
    city_blocks(v, rng, blocks, night, interiors)
    under.build(v, rng, night)
    outskirts(v, rng, night)
    link_roads(v)
    ring = highway.build(v)
    land = countryside.build(v, rng, night)
    town.police(v, rng, night)
    town.hood(v, rng, night, countryside.shut_house, street_lamp)
    town.abandoned(v, rng)
    country(v, rng, land)
    hills.build(v)
    mountain.build(v, rng, night)
    tunnel.build(v, night)
    turnarounds(v, night)
    canals.build(v, rng, night, strip("tbmg/map/road_lane", True, canals.ROAD_X - 256, 512))
    # Rich Mansion now occupies the old corrupted woods plot (President's House & Corrupted Woods removed)
    mansion.build(v, rng, *extras.ROT, night, drive_from_y=2456)
    extras.skyline(v, rng, night, HALF, west_half=-tunnel.WEST)
    v.ent("env_fog_controller", origin="0 0 1000", fogenable=1, fogcolor="26 32 48" if night else "164 172 180",
          fogcolor2="0 0 0", fogdir="1 0 0", fogstart=3000, fogend=13000, fogmaxdensity="0.90", farz=14000)
    v.ent("water_lod_control", origin="0 0 500", cheapwaterstartdistance=2000, cheapwaterenddistance=3000)
    speed_signs(v)
    heads = lamps(v, night, ring)
    count = len(heads)
    if not night:                                                    # where the scripts draw the lit lamps
        signals.write_lua(os.path.join(REPO, "lua", "autorun", "sh_tbmg_mapdata.lua"), lights, heads, v.stops)
    occluders(v)
    places(v, night)
    secret.build(v)
    nodes.build(v, CITY, NS + EW, v.blocks, cuts(NS), cuts(EW))
    v.bar_links()
    if night:
        v.ent("light_environment", origin="0 0 1500", angles="0 130 0", pitch=-48, _light="92 116 170 42", _ambient="50 64 100 24",
              _lightHDR="-1 -1 -1 1", _ambientHDR="-1 -1 -1 1", SunSpreadAngle=4)
    else:
        v.ent("light_environment", origin="0 0 1500", angles="0 130 0", pitch=-52, _light="255 240 214 420", _ambient="160 184 220 110",
              _lightHDR="-1 -1 -1 1", _ambientHDR="-1 -1 -1 1", SunSpreadAngle=4)
    air = sum(1 for e in v.ents if '"info_node_air"' in e)
    assert v.brushes < 8150, "too many brushes: %d" % v.brushes
    assert v.nodes + air < 4096, "too many nodes: %d" % (v.nodes + air)
    print("brushes %d, ground nodes %d, air nodes %d" % (v.brushes, v.nodes, air))
    return v.text("sky_borealis01" if night else "sky_day01_01"), count


# ------------------------------------------------------------------ compiling
def lend(folder):
    """the compilers only look in the game folder: lend it our materials and models, and remember what to take back"""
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
    # TBMG_MAP_FAST=1 gives rough lighting in a couple of minutes, for looking at while working on the map
    light = ["-fast", "-bounce", "1"] if os.environ.get("TBMG_MAP_FAST") else ["-StaticPropLighting", "-bounce", "8"]
    # the full visibility pass is what keeps the game from drawing the whole city at once; only the rough lighting builds skip it
    # (the full pass can take many hours on one thread; TBMG_FAST_VIS=1 gives the quick one with full lighting)
    vis = ["-low", "-fast", *threads] if os.environ.get("TBMG_MAP_FAST") or os.environ.get("TBMG_FAST_VIS") else ["-low", *threads]
    for exe, args in (("vbsp.exe", ["-low", "-blocksize", "2048"]), ("vvis.exe", vis),
                      ("vrad.exe", ["-low", *threads, *light])):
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
            compile_map("tbmg_main_city_night" if w == "night" else "tbmg_main_city", w == "night")
    finally:
        give_back(lent)
        print("took back", len(lent), "lent files")


if __name__ == "__main__":
    main()
