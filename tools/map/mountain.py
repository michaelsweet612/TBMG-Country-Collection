"""One big hill in the south-east: a long gentle trail up its west side, cliffs on the others, and on top a
tiny one-room house with a path to a wooden lookout tower."""
import math

from interiors import PLASTER, WOODFLOOR, WOODWALL, bed, door, light
from vmf import board

X0, Y0, X1, Y1 = 6200, -13300, 7300, -12500        # the flat top
HIGH = 900
WEST, SIDES = 2300, 850                          # how far the slopes reach: the trail side and the others
FOOT = (X0 - WEST, Y0 - SIDES, X1 + SIDES, Y1 + SIDES)
TRAIL = (Y0 + Y1) // 2
ROOF = "tbmg/map/slate"


def height(x, y):
    dx = X0 - x if x < X0 else (x - X1 if x > X1 else 0)
    dy = Y0 - y if y < Y0 else (y - Y1 if y > Y1 else 0)
    d = math.hypot(dx, dy)
    if d == 0:
        return HIGH
    west = max(0.0, (X0 - x) / d) if x < X0 else 0.0
    reach = SIDES + (WEST - SIDES) * west ** 3
    h = HIGH * max(0.0, 1 - d / reach)
    # two rocky peaks behind the house make it a mountain, not a heap
    for px, py, tall, wide in ((7650, -12150, 420, 330), (7750, -13500, 260, 300)):
        h += tall * math.exp(-((x - px) ** 2 + (y - py) ** 2) / (wide * wide)) * min(1.0, h / 200.0)
    # lumps in the rock, but not on the trail nor right beside the house
    on_trail = x < X0 and abs(y - TRAIL) < 190
    if not on_trail and h > 0:
        rough = 34 * math.sin(x / 97.0 + y / 213.0) + 26 * math.sin(y / 71.0 - x / 151.0) + 18 * math.sin((x + y) / 53.0)
        h += rough * min(1.0, d / 260.0) * min(1.0, h / 140.0)
    return max(0.0, h)


def paint(x, y):
    """how much bare earth shows here: the trail up, and wherever it is too steep for grass (0..1)"""
    if not (FOOT[0] - 100 < x < FOOT[2] + 100 and FOOT[1] - 100 < y < FOOT[3] + 100):
        return 0.0
    wiggle = 34 * math.sin(x / 230.0)
    if x < X0 + 500 and abs(y - TRAIL - (wiggle if x < X0 else 0)) < 100 and height(x, y) > 8:
        return 1.0
    slope = math.hypot(height(x + 24, y) - height(x - 24, y), height(x, y + 24) - height(x, y - 24)) / 48.0
    patchy = 0.16 * math.sin(x / 130.0 + y / 90.0) + 0.1 * math.sin(y / 57.0 - x / 71.0)
    return max(0.0, min(0.9, (slope - 0.34) * 1.7 + (patchy if slope > 0.1 else 0)))


def house(v, night):
    x0, y0, x1, y1, g = 6500, -12780, 6820, -12540, HIGH + 2
    top = g + 140
    v.box(x0 + 16, y0 + 16, HIGH - 8, x1 - 16, y1 - 16, g, {"top": WOODFLOOR, "sides": WOODFLOOR}, detail=True, lm=16)
    out = {"sides": WOODWALL, "top": WOODWALL, "bottom": WOODWALL}
    mid = (x0 + x1) // 2
    for r in ((x0, y0, mid - 24, y0 + 16), (mid + 24, y0, x1, y0 + 16), (x0, y1 - 16, x1, y1), (x0, y0 + 16, x0 + 16, y1 - 16), (x1 - 16, y0 + 16, x1, y1 - 16)):
        v.box(r[0], r[1], HIGH - 8, r[2], r[3], top, out, detail=True)
    v.box(mid - 24, y0, g + 108, mid + 24, y0 + 16, top, out, detail=True)
    door(v, mid, y0 + 8, g)
    v.box(x0 + 16, y0 + 16, top - 8, x1 - 16, y1 - 16, top, PLASTER, detail=True)
    v.extrude([(y0 - 24, top), (y1 + 24, top), ((y0 + y1) // 2, top + 90)], x0 - 16, x1 + 16, ROOF, along="x")
    v.box(x1 - 70, (y0 + y1) // 2 - 20, top + 30, x1 - 34, (y0 + y1) // 2 + 20, top + 140, "brick/brickwall001a", detail=True)
    for x in (x0 + 70, x1 - 70):
        board(v, "tbmg/map/lit_window" if night else "tbmg/map/window", x, y0 - 1, g + 36, 48, 56, "s", pixels=(64, 128))
    bed(v, x0 + 70, y1 - 70, g, along_x=True)
    light(v, mid, (y0 + y1) // 2, g + 100, night, 140)
    v.node(mid, y0 - 60, g + 8)
    v.link(v.node(mid, y0 - 44, g + 8), v.node(mid, y0 + 60, g + 8))


def tower(v, night):
    """the lookout: climbable ladder up to a little platform with a rail, a roof and a lamp"""
    x0, y0, x1, y1 = 7090, -13270, 7280, -13080
    deck = HIGH + 256
    ly = (y0 + y1) // 2
    # climbable ladder on the west side facing the cabin/trail
    v.box(x0 - 8, ly - 20, HIGH, x0 - 2, ly + 20, deck + 8, "tools/toolsinvisibleladder", detail=False)
    for side in (-20, 16):
        v.box(x0 - 6, ly + side, HIGH - 8, x0, ly + side + 4, deck + 32, WOODWALL, detail=True)
    for rung in range(HIGH + 12, deck, 16):
        v.box(x0 - 6, ly - 16, rung, x0 - 1, ly + 16, rung + 3, "metal/metalwall048a", detail=True)
    for px in (x0, x1 - 16):
        for py in (y0, y1 - 16):
            v.box(px, py, HIGH - 8, px + 16, py + 16, deck + 120, WOODWALL, detail=True)
    v.box(x0, y0, deck - 12, x1, y1, deck, {"top": WOODFLOOR, "sides": WOODWALL, "bottom": WOODWALL}, detail=True)
    for r in ((x0, y0, x1, y0 + 6), (x0, y1 - 6, x1, y1), (x1 - 6, y0, x1, y1),
              (x0, y0, x0 + 6, ly - 26), (x0, ly + 26, x0 + 6, y1)):
        v.box(r[0], r[1], deck + 36, r[2], r[3], deck + 44, WOODWALL, detail=True)
    v.peak((x0 + x1) // 2, (y0 + y1) // 2, deck + 120, 120, 90, ROOF)
    v.ent("light", origin="%d %d %d" % ((x0 + x1) // 2, (y0 + y1) // 2, deck + 96), _light="255 214 140 %d" % (320 if night else 60),
          _quadratic_attn=1, _fifty_percent_distance=200, _zero_percent_distance=900)
    v.node((x0 + x1) // 2, (y0 + y1) // 2, deck + 8)


def build(v, rng, night):
    """the house, the tower, the way up and the trees: the hill itself is part of the land (countryside.py)"""
    x0, y0, x1, y1 = FOOT
    house(v, night)
    tower(v, night)
    # the way up for those on foot
    chain = [v.node(x, TRAIL, height(x, TRAIL) + 10) for x in range(X0 - WEST - 150, X0 + 201, 220)]
    for p, q in zip(chain, chain[1:]):
        v.link(p, q)
    for x, y in ((6400, TRAIL), (6660, -12860), (6660, -13000), (7000, -12900), (6500, -13200), (7150, -12700)):
        v.node(x, y, HIGH + 10)
    # pines clinging to the slopes
    planted = 0
    while planted < 26:
        x, y = rng.randint(x0 + 200, x1 - 100), rng.randint(y0 + 100, y1 - 100)
        h = height(x, y)
        if 40 < h < HIGH - 60 and not (x < X0 and abs(y - TRAIL) < 320):
            v.static("models/props_foliage/tree_pine0%d.mdl" % rng.choice((5, 6)), x, y, int(h) - 24, rng.randint(0, 359))
            planted += 1
    # loose boulders round the foot
    for _ in range(40):
        x, y = rng.randint(x0, x1), rng.randint(y0, y1)
        h = height(x, y)
        if h < HIGH - 120 and not (x < X0 and abs(y - TRAIL) < 260):
            v.static("models/props_wasteland/rockgranite03b.mdl", x, y, int(h) + 4, rng.randint(0, 359))
