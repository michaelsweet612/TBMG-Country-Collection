"""The countryside, south of the highway: reached over the south bridge, which comes down into it.

All of its ground is one shaped landscape (Land): the dirt roads and off-road trails are worn down INTO the
ground and painted onto it, the roadside ditch is dug out of it and the mountain rises out of it, so nothing
sits on top like a strip of carpet.  Along the roads: houses and sheds (none can be gone into yet), a farm,
a sheriff's office and an abandoned house (haunted.py)."""
import math

import mountain
import signs
from vmf import board

LAND, LAND_MUD, EARTH = "tbmg/map/land", "tbmg/map/land_mud", "tbmg/map/earth"
FIELD = "tbmg/map/field"
BARN, ROOF, TRIM = "tbmg/map/barn", "tbmg/map/slate", "tbmg/map/trim"
WOOD, PLASTER = "wood/woodwall009a", "tbmg/map/plaster"
CONCRETE = "concrete/concretewall064a"

REGION = (-11200, -14760, 9000, -10400)     # the ground that is shaped here (there is no flat ground under it)
MAIN_Y = -12400                             # the dirt road running east and west
SIDE_X = -5200                              # the potholed road north and south off it
RAMP_FOOT = -12000                          # where the road off the south bridge reaches the ground
WIDE = 384
DITCH = (-4990, -4690)                      # beside the potholed road, to the east
DITCH_Y = (-14600, -10400)                  # continues north via fake highway & hill culverts straight into the south canal
# open concrete drainage channel segments outside REGION connecting the ditch under the south highway & hill into the south canal
DITCH_SEGMENTS = [
    (DITCH[0], -10400, DITCH[1], -10000),   # countryside north edge to south highway embankment
    (DITCH[0], -8400, DITCH[1], -7600),     # north side of south highway to south perimeter hill
    (DITCH[0], -6500, DITCH[1], -6064),     # north side of south perimeter hill into south canal wall
]
DEEP = 64
DRIVES = [(-14100, 200), (-13200, 200), (MAIN_Y, WIDE), (-11600, 200), (-10900, 200)]     # what crosses the ditch: y, width
OFFSET = MAIN_Y + 8200
# the ground that buildings and yards take up, so that no tree is planted on it
TAKEN = [(-10900, -12200, -5900, -10300), (-3100, -12180, -1420, -10580), (-10900, -10500, -10200, -10000),
         (-3440, -11350, -3080, -11000), (-3200, -14600, -2700, -14200), (1200, -14300, 2500, -13300)]


def scatter(rng, x0, y0, x1, y1, n):
    return [(rng.randint(x0, x1), rng.randint(y0, y1), rng.randint(110, 170)) for _ in range(n)]


class Way:
    """a road or trail: a line along the ground, how wide, and what it does to the ground under it"""

    def __init__(self, points, half, bank, kind, spots=()):
        self.points, self.half, self.bank, self.kind, self.spots = points, half, bank, kind, spots

    def distance(self, x, y):
        best = 1e9
        for (ax, ay), (bx, by) in zip(self.points, self.points[1:]):
            dx, dy = bx - ax, by - ay
            t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
            best = min(best, math.hypot(x - ax - dx * t, y - ay - dy * t))
        return best

    def depth(self, x, y, d, w):
        """how the ground is shaped here; w = 1 on the way itself, falling to 0 at the top of its banks"""
        if self.kind == "road":                                        # a gentle dip, a little uneven
            return (-5 + 1.8 * math.sin(x / 53.0 + y / 67.0) + 1.4 * math.sin(x / 89.0 - y / 41.0)) * w
        if self.kind == "holes":                                       # ripples and shallow potholes, easy to drive
            h = -4 + 0.9 * math.sin(x / 47.0 + y / 61.0) + 0.7 * math.sin(y / 39.0 - x / 73.0)
            for px, py, r in self.spots:
                d2 = (x - px) ** 2 + (y - py) ** 2
                if d2 < r * r:
                    h -= 5 * (1 - d2 / (r * r)) ** 2
            return h * w
        if self.kind == "mud":                                         # sunk deep, with two wheel tracks
            wheel = max(0.0, 1 - abs(d - 70) / 56)
            return (-18 - 9 * wheel + 2.5 * math.sin(x / 71.0 + y / 97.0)) * w
        if self.kind == "mounds":                                      # humps to drive over
            return (-9 + 30 * max(0.0, math.sin((x + y * 0.7) / 230.0)) ** 2) * w
        return 0.0


def ways(rng):
    half = WIDE // 2
    holes = []
    for a, b in ((MAIN_Y + half, -10800), (-14600, MAIN_Y - half)):
        holes += scatter(rng, SIDE_X - 120, a + 80, SIDE_X + 120, b - 80, (b - a) // 260)

    def moved(points):                                                 # the trails, laid out below the main road
        return [(x, MAIN_Y + round((y + 8200) * 0.85)) for x, y in points]
    loop = [(-6600, -8200), (-6900, -9100), (-7700, -9500), (-7600, -10400), (-9000, -10600), (-10600, -10100), (-10900, -9100),
            (-9900, -8700), (-9700, -8200)]
    out = [Way([(-1100, RAMP_FOOT), (-1100, MAIN_Y)], 256, 96, "road"),
           Way([(-11200, MAIN_Y), (3400, MAIN_Y), (3900, mountain.TRAIL), (4200, mountain.TRAIL)], half, 80, "road"),
           Way([(SIDE_X, -10800), (SIDE_X, -14600)], half, 80, "holes", holes),
           Way(moved(loop), 160, 110, "mud"),
           Way(moved([(-7700, -9500), (-8600, -9400), (-9500, -9800), (-10600, -10100)]), 160, 110, "mounds"),
           Way([(-8950, MAIN_Y), (-8950, MAIN_Y + 450)], 112, 64, "road")]
    for cy, width in DRIVES:
        if cy != MAIN_Y:
            far = -3900 if cy in (-14100, -11600) else -3450
            out.append(Way([(SIDE_X, cy), (far - 60, cy)], 100, 64, "road"))
    return out


class Land:
    PATCH = 512

    def __init__(self, rng):
        self.ways = ways(rng)

    def nearest(self, x, y):
        best = None
        for w in self.ways:
            d = w.distance(x, y)
            if d < w.half + w.bank:
                t = 1.0 if d <= w.half else 1 - (d - w.half) / w.bank
                if best is None or t > best[0]:
                    best = (t, d, w)
        return best

    def height(self, x, y):
        h = mountain.height(x, y)
        near = self.nearest(x, y)
        if near and h < 60:
            # smoothly flatten to z = 0 along the west edge (x = REGION[0]) where the tunnel approach meets flat ground
            west_fade = max(0.0, min(1.0, (x - REGION[0]) / 240.0))
            h += near[2].depth(x, y, near[1], near[0]) * west_fade
        x0, x1 = DITCH
        if x0 < x < x1 and DITCH_Y[0] <= y <= DITCH_Y[1]:
            h = min(h, -DEEP * (1 - abs(x - (x0 + x1) / 2) / ((x1 - x0) / 2)))
        return h

    def paint(self, x, y):
        """0 = grass, 255 = bare earth"""
        a = 0.0
        for w in self.ways:
            a = max(a, min(1.0, (w.half + 34 - w.distance(x, y)) / 68.0))
        a = max(a, mountain.paint(x, y))
        return int(255 * max(0.0, min(1.0, a)))

    def muddy(self, x, y):
        return any(w.kind == "mud" and w.distance(x, y) < w.half + 34 for w in self.ways)

    def build(self, v):
        x0, y0, x1, y1 = REGION
        cols, rows = int(math.ceil((x1 - x0) / self.PATCH)), int(math.ceil((y1 - y0) / self.PATCH))
        xs = [x0 + (x1 - x0) * i // cols for i in range(cols + 1)]
        ys = [y0 + (y1 - y0) * j // rows for j in range(rows + 1)]
        grass = {"top": "tbmg/map/yard"}

        def flat(a, c, b, d):
            v.box(a, c, -96, b, d, 0, grass, detail=True, lm=96)
        for j in range(rows):
            c, d = ys[j], ys[j + 1]
            start = None
            under_start = None
            for i in range(cols):
                a, b = xs[i], xs[i + 1]
                pts = [(a + (b - a) * p / 8, c + (d - c) * q / 8) for p in range(9) for q in range(9)]
                if any(abs(self.height(x, y)) > 0.05 or self.paint(x, y) for x, y in pts):
                    if start is not None:
                        flat(start, c, a, d)
                        start = None
                    if under_start is None:
                        under_start = a
                    mat = LAND_MUD if any(self.muddy(x, y) for x, y in pts[::4]) else LAND
                    v.terrain([(a, c), (a, d), (b, d), (b, c)], 0, self.height, mat, power=3, alpha=self.paint)
                else:
                    if under_start is not None:
                        v.box(under_start, c, -96, a, d, -80, {"top": "tbmg/map/yard"}, detail=True, lm=96)   # under it, out of sight
                        under_start = None
                    if start is None:
                        start = a
            if start is not None:
                flat(start, c, x1, d)
            if under_start is not None:
                v.box(under_start, c, -96, x1, d, -80, {"top": "tbmg/map/yard"}, detail=True, lm=96)

    def clear(self, x, y, room):
        """is there room here for a tree: off every road, trail and yard, on level ground?"""
        if any(a - room < x < c + room and b - room < y < e + room for a, b, c, e in TAKEN):
            return False
        if DITCH[0] - room < x < DITCH[1] + room and DITCH_Y[0] < y < DITCH_Y[1]:
            return False
        fx0, fy0, fx1, fy1 = mountain.FOOT
        if fx0 - room < x < fx1 + room and fy0 - room < y < fy1 + room:
            return False
        return all(w.distance(x, y) > w.half + w.bank + room for w in self.ways)


def culvert_portal(v, x0, x1, edge_y, into_dir):
    """a concrete culvert headwall & dark fake water tunnel mouth entering an embankment or hill at `edge_y`
    (`into_dir` = +1 heading north into the bank, -1 heading south into the bank)"""
    ta, tb = sorted((edge_y - into_dir * 84, edge_y + into_dir * 16))
    # airtight concrete end-cap below ground behind the black backing so there are zero VVIS leaks
    ea, eb = sorted((edge_y, edge_y + into_dir * 16))
    v.box(x0, ea, -DEEP - 16, x1, eb, 0, CONCRETE, detail=False, lm=64)
    # concrete tunnel roof and flanking side walls
    v.box(x0 - 20, ta, 32, x1 + 20, tb, 52, CONCRETE, detail=True, lm=32)
    v.box(x0 - 20, ta, 0, x0 + 24, tb, 32, CONCRETE, detail=True, lm=32)
    v.box(x1 - 24, ta, 0, x1 + 20, tb, 32, CONCRETE, detail=True, lm=32)
    # headwall parapet & wing walls at the tunnel mouth
    ha, hb = sorted((edge_y - into_dir * 84, edge_y - into_dir * 68))
    v.box(x0 - 52, ha, -DEEP, x0 + 24, hb, 64, CONCRETE, detail=True, lm=32)
    v.box(x1 - 24, ha, -DEEP, x1 + 52, hb, 64, CONCRETE, detail=True, lm=32)
    v.box(x0 - 52, ha, 52, x1 + 52, hb, 64, CONCRETE, detail=True, lm=32)
    # pitch-black recessed backing inside the tunnel so it reads as a deep water culvert
    ba, bb = sorted((edge_y - into_dir * 4, edge_y + into_dir * 8))
    v.box(x0 + 22, ba, -DEEP, x1 - 22, bb, 34, "tools/toolsblack", detail=True)
    # iron culvert grate recessed inside the tunnel mouth
    ga, gb = sorted((edge_y - into_dir * 48, edge_y - into_dir * 44))
    v.grate(x0 + 24, ga, -16, x1 - 24, gb, 32)


def ditch(v):
    x0, x1 = DITCH
    mid = (x0 + x1) / 2
    y0, y1 = DITCH_Y
    # the water, running along the bottom (the ditch itself is dug into the land)
    v.box(mid - 116, y0, -DEEP - 8, mid + 116, y1, -16, {"top": ("tbmg/map/creek", "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5")}, lm=64)
    # a pipe under every road and drive, so the water carries on
    for cy, width in DRIVES:
        a, b = cy - width // 2, cy + width // 2
        v.pipe(mid, a, b, -36, 28, 36, CONCRETE, parts=10)
        for p, q in ((x0, mid - 36), (mid + 36, x1)):
            v.box(p, a, -DEEP - 8, q, b, -10, {"sides": CONCRETE, "top": CONCRETE}, detail=True)
        v.box(x0, a, -8, x1, b, -3, {"top": EARTH, "sides": CONCRETE, "bottom": CONCRETE}, detail=True)
    # concrete transition wing collar where the earthen countryside ditch meets the concrete channel at y = -10400
    v.box(x0 - 16, -10424, -DEEP - 16, x0 + 24, -10400, 8, CONCRETE, detail=False, lm=48)
    v.box(x1 - 24, -10424, -DEEP - 16, x1 + 16, -10400, 8, CONCRETE, detail=False, lm=48)
    # concrete-lined open ditch segments carrying the water north under the highway & south hill right into the south canal
    for sx0, sy0, sx1, sy1 in DITCH_SEGMENTS:
        v.box(sx0, sy0, -DEEP - 16, sx1, sy1, -DEEP, {"top": CONCRETE, "sides": CONCRETE, "bottom": "tools/toolsnodraw"},
              detail=False, lm=64)
        v.box(sx0, sy0, -DEEP, sx0 + 24, sy1, 0, CONCRETE, detail=False, lm=48)
        v.box(sx1 - 24, sy0, -DEEP, sx1, sy1, 0, CONCRETE, detail=False, lm=48)
        v.box(sx0 - 8, sy0, 0, sx0 + 24, sy1, 8, CONCRETE, detail=True, lm=48)
        v.box(sx1 - 24, sy0, 0, sx1 + 8, sy1, 8, CONCRETE, detail=True, lm=48)
        v.box(sx0 + 24, sy0, -DEEP, sx1 - 24, sy1, -16,
              {"top": ("tbmg/map/creek", "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5")}, lm=64)
    # fake water tunnels under the south highway and the south perimeter hill
    culvert_portal(v, x0, x1, -10000, +1)
    culvert_portal(v, x0, x1, -8400, -1)
    culvert_portal(v, x0, x1, -7600, +1)
    culvert_portal(v, x0, x1, -6500, -1)


def gable(v, x0, y0, x1, y1, z, rise, mat, along="x", over=24):
    """a pitched roof with its ridge running along `along`"""
    if along == "x":
        v.extrude([(y0 - over, z), (y1 + over, z), ((y0 + y1) // 2, z + rise)], x0 - over, x1 + over, mat, along="x")
    else:
        v.extrude([(x0 - over, z), (x1 + over, z), ((x0 + x1) // 2, z + rise)], y0 - over, y1 + over, mat, along="y")


def shut_house(v, x0, y0, x1, y1, night, rng, floors=1, wall=PLASTER, face="w"):
    """a house seen from outside only: its door does not open yet.  `face` is the side with the door."""
    top = 8 + floors * 128
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, -8, x1, y1, top, wall, lm=48)
    gable(v, x0, y0, x1, y1, top, 110, ROOF, along="y" if face in "we" else "x")
    mx, my = (x0 + x1) // 2, (y0 + y1) // 2
    front = {"w": x0, "e": x1, "s": y0, "n": y1}[face]
    out = -1 if face in "ws" else 1

    def on_front(along, off0, off1, z0, z1, mat):
        a, b = sorted((front + out * off0, front + out * off1))
        if face in "we":
            v.box(a, my - along, z0, b, my + along, z1, mat, detail=True)
        else:
            v.box(mx - along, a, z0, mx + along, b, z1, mat, detail=True)
    on_front(28, 0, 4, 0, 110, TRIM)
    on_front(22, 4, 6, 0, 104, WOOD)
    on_front(48, 0, 48, -8, 6, CONCRETE)
    for floor in range(floors):
        z = 44 + floor * 128
        for side in "nswe":
            at = {"w": x0 - 1, "e": x1 + 1, "s": y0 - 1, "n": y1 + 1}[side]
            lo, hi = (y0, y1) if side in "we" else (x0, x1)
            for t in (lo + 60, hi - 60):
                lit = night and side == face and rng.random() < 0.6
                x, y = (at, t) if side in "we" else (t, at)
                board(v, "tbmg/map/lit_window" if lit else "tbmg/map/window", x, y, z, 56, 64, side, pixels=(64, 128))
    v.box(x1 - 70, y0 + 40, top, x1 - 34, y0 + 76, top + 130, "brick/brickwall001a", detail=True)
    if night:
        lx, ly = (front + out * 40, my) if face in "we" else (mx, front + out * 40)
        v.ent("light", origin="%d %d 130" % (lx, ly), _light="255 200 130 200", _quadratic_attn=1, _fifty_percent_distance=140,
              _zero_percent_distance=500)


def shed(v, x0, y0, x1, y1):
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, -8, x1, y1, 104, WOOD)
    gable(v, x0, y0, x1, y1, 104, 56, "metal/metalwall048a", along="x", over=12)
    mid = (x0 + x1) // 2
    v.box(mid - 30, y0 - 3, 0, mid + 30, y0, 88, BARN, detail=True)


def fence(v, points, gap=None):
    """posts and two rails along a path of straight, square-on stretches"""
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        along_x = ay == by
        a, b = sorted((ax, bx) if along_x else (ay, by))
        pieces = [(a, b)]
        if gap and along_x and ay == gap[0]:
            pieces = [(a, gap[1]), (gap[2], b)]
        for p, q in pieces:
            for z in (26, 48):
                r = (p, ay - 2, q, ay + 2) if along_x else (ax - 2, p, ax + 2, q)
                v.box(r[0], r[1], z, r[2], r[3], z + 7, WOOD, detail=True, lm=48)
            for t in range(int(p), int(q) + 1, 200):
                r = (t - 4, ay - 4, t + 4, ay + 4) if along_x else (ax - 4, t - 4, ax + 4, t + 4)
                v.box(r[0], r[1], 0, r[2], r[3], 62, WOOD, detail=True, lm=48)


def field(v, rng, x0, y0, x1, y1, crop):
    """ploughed ridges, some with something growing in them"""
    ridge = lambda x, y: 2 + 9 * (0.5 + 0.5 * math.cos((x - x0) * math.pi / 50.0)) * min(1.0, (y - y0) / 60.0, (y1 - y) / 60.0, (x - x0) / 60.0, (x1 - x) / 60.0)
    nx, ny = int(math.ceil((x1 - x0) / 400)), int(math.ceil((y1 - y0) / 500))
    for i in range(nx):
        for j in range(ny):
            a, b = x0 + (x1 - x0) * i // nx, x0 + (x1 - x0) * (i + 1) // nx
            c, d = y0 + (y1 - y0) * j // ny, y0 + (y1 - y0) * (j + 1) // ny
            v.terrain([(a, c), (a, d), (b, d), (b, c)], 0, ridge, FIELD, power=3)
    if crop:
        for x in range(x0 + 100, x1 - 60, 200):
            for y in range(y0 + 100, y1 - 60, 150):
                v.static("models/props_foliage/bush2.mdl", x, y, 4, rng.randint(0, 359), solid=0, fade=4000)


def farm(v, rng, night):
    o = OFFSET
    # the yard: farmhouse, red barn, silo, hay
    shut_house(v, -9300, -7500 + o, -8940, -7140 + o, night, rng, floors=2)
    x0, y0, x1, y1 = -8640, -7360 + o, -8040, -6900 + o
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, -8, x1, y1, 260, BARN, lm=48)
    mid = (x0 + x1) // 2
    v.extrude([(x0 - 24, 260), (x1 + 24, 260), (x1 - 100, 390), (mid, 430), (x0 + 100, 390)], y0 - 24, y1 + 24, ROOF, along="y")
    for r in ((mid - 140, mid - 2), (mid + 2, mid + 140)):            # the big doors: shut for now
        v.box(r[0], y0 - 4, 0, r[1], y0, 190, TRIM, detail=True)
        v.box(r[0] + 10, y0 - 6, 10, r[1] - 10, y0 - 4, 180, BARN, detail=True)
    v.box(mid - 50, y0 - 4, 236, mid + 50, y0, 256, TRIM, detail=True)
    v.column(-7860, -6980 + o, 120, -8, 520, "metal/metalwall048a", sides=12, detail=True)
    v.peak(-7860, -6980 + o, 520, 124, 110, ROOF)
    for hx, hy, z in ((-7950, -7500, 0), (-7874, -7500, 0), (-7950, -7456, 0), (-7912, -7488, 40), (-8760, -7240, 0)):
        v.box(hx, hy + o, z, hx + 72, hy + 40 + o, z + 40, "tbmg/map/hay", detail=True)
    fence(v, [(-9500, -7800 + o), (-7700, -7800 + o), (-7700, -6700 + o), (-9500, -6700 + o), (-9500, -7800 + o)], gap=(-7800 + o, -9100, -8800))
    field(v, rng, -10800, -7900 + o, -9700, -6500 + o, True)
    field(v, rng, -7500, -7800 + o, -6000, -6500 + o, False)
    fence(v, [(-10850, -7950 + o), (-9650, -7950 + o), (-9650, -6450 + o), (-10850, -6450 + o), (-10850, -7950 + o)])
    v.node(-8950, -7680 + o, 12)
    for x, y in ((-9200, -7640), (-8700, -7640), (-8300, -7600), (-7900, -7300), (-8800, -6820), (-9400, -6900)):
        v.node(x, y + o, 12)


def sheriff(v, rng, night):
    """The Main Country Sheriff Department: one-storey explorable station with lobby, sheriff office,
    holding cells, and a much larger countryside walled backyard with an officers' gate and patrol carport."""
    import interiors
    import town
    curb = interiors.CURB
    iron = "metal/metalwall048a"
    x0, y0, x1, y1 = -3040, -12120, -1480, -10660                         # huge countryside compound (1560 x 1460)
    bx0, by0, bx1, by1 = -2640, -11920, -1620, -11400                     # 1-storey explorable station (1020 x 520)
    cx = (bx0 + bx1) // 2
    v.box(x0, y0, -8, x1, y1, curb, {"top": "tbmg/map/lot", "sides": "tbmg/map/curb"}, detail=True, lm=48)
    g, = interiors.shell(v, bx0, by0, bx1, by1, 1, "brick", night, inner=PLASTER, floor_mat=interiors.TILE,
                         doors=2, vent=("e", by0 + 240))
    from vmf import sign as wall_sign
    wall_sign(v, "sheriff", night, cx, by0 - 8, g + 168, "s", width=512)
    # lobby desk, dispatch terminal, sheriff's desk, coffee/food counter, and 3 holding cells
    v.box(cx - 140, by0 + 180, g, cx + 100, by0 + 216, g + 40, WOOD, detail=True, lm=16)
    v.ent("ent_mcpd_terminal", origin="%d %d %d" % (cx + 180, by0 + 210, g + 2), angles="0 270 0")
    v.ent("ent_mcpd_food", origin="%d %d %d" % (bx0 + 120, by1 - 80, g + 12), angles="0 0 0")
    # sheriff's corner office desk + locker cabinet on the west side
    v.box(bx0 + 60, by0 + 240, g, bx0 + 180, by0 + 286, g + 34, WOOD, detail=True, lm=16)
    v.box(bx0 + 24, by1 - 220, g, bx0 + 54, by1 - 120, g + 96, iron, detail=True, lm=16)
    interiors.cells(v, night, cx - 20, bx1 - interiors.WALL, by1 - 210, by1 - interiors.WALL, g, prefix="tbmg_sheriff_cell")
    for px, py in ((bx0 + 220, by0 + 140), (cx + 180, by0 + 140), (bx0 + 220, by1 - 140), (cx, by0 + 290)):
        interiors.light(v, px, py, g + interiors.STOREY - 36, night)
    for px, py in ((cx, by0 + 110), (bx0 + 220, by0 + 200), (cx + 180, by0 + 240), (bx0 + 220, by1 - 140), (cx + 160, by1 - 260)):
        v.node(px, py, g + 8)

    # big walled backyard behind the station (1560 x 740) with officers' sliding vehicle gate + side door
    back = by1
    top = curb + 150

    def yard_wall(a, b, c, d):
        v.box(a, b, curb, c, d, top, CONCRETE, detail=True)
        v.box(a, b, top, c, d, top + 6, iron, detail=True)

    yard_wall(x0, back, x0 + 16, y1)
    yard_wall(x0, y1 - 16, x1, y1)
    yard_wall(x1 - 16, back, x1, y1)
    yard_wall(bx1, back - 16, x1, back)
    yard_wall(x0, back - 16, x0 + 24, back)
    yard_wall(x0 + 256, back - 16, x0 + 272, back)                        # between vehicle gate and pedestrian door
    yard_wall(x0 + 320, back - 16, bx0, back)
    v.box(x0 + 272, back - 16, curb + 108, x0 + 320, back, top, CONCRETE, detail=True)
    # officers' sliding gate (opens for on-duty officers & patrol vehicles via sv_tbmg_places.lua)
    with v.group("func_door", targetname="tbmg_sheriff_gate", movedir="0 180 0", speed=90, wait=-1, lip=4,
                 spawnflags=0, dmg=0, forceclosed=0):
        for z in (curb + 6, curb + 60, curb + 120):
            v.box(x0 + 22, back - 24, z, x0 + 258, back - 18, z + 8, iron)
        for x in range(x0 + 22, x0 + 256, 18):
            v.box(x, back - 23, curb + 6, x + 6, back - 19, top, iron)
        board(v, "tbmg/map/sign_auth_sheriff%s" % ("_lit" if night else ""), x0 + 140, back - 25, curb + 64, 46, 34, "s", pixels=(256, 192))
    town.target(v, "tbmg_sheriff_gate_at", x0 + 140, back - 20, curb + 40)
    v.barred.append(((x0 + 14, back - 20), (x0 + 264, back - 20)))
    interiors.door(v, x0 + 296, back - 8, curb)
    interiors.through(v, x0 + 296, back - 8, curb)

    # covered countryside patrol carport at the north-east corner of the big backyard
    cp_x0, cp_y0, cp_x1, cp_y1 = x1 - 660, y1 - 300, x1 - 40, y1 - 32
    for px in (cp_x0, (cp_x0 + cp_x1) // 2, cp_x1 - 12):
        for py in (cp_y0, cp_y1 - 12):
            v.box(px, py, curb, px + 12, py + 12, curb + 128, iron, detail=True)
    v.box(cp_x0 - 8, cp_y0 - 8, curb + 128, cp_x1 + 8, cp_y1 + 8, curb + 140,
          {"top": ROOF, "sides": iron, "bottom": PLASTER}, detail=True)

    # 6 cruiser parking bays along the north wall + front visitor bays
    for i in range(6):
        px = x0 + 240 + i * 200
        v.box(px, y1 - 260, curb, px + 4, y1 - 40, curb + 1, TRIM, detail=True, lm=64)
    for px in range(bx0 + 80, bx1 - 60, 220):
        v.box(px, y0 + 16, curb, px + 4, y0 + 140, curb + 1, TRIM, detail=True, lm=64)

    for px, py in ((x0 + 140, y0 + 260), (x0 + 140, back - 180), (x0 + 140, back + 180), (x0 + 140, y1 - 340),
                   (cx - 260, y1 - 340), (cx + 260, y1 - 340), (x1 - 200, y1 - 340), (cx - 260, y0 + 120), (cx + 260, y0 + 120)):
        v.node(px, py, curb + 8)
    v.link(v.node(x0 + 296, back - 70, curb + 8), v.node(x0 + 296, back + 60, curb + 8))
    if night:
        for px in (x0 + 240, cx, x1 - 260):
            v.ent("light", origin="%d %d %d" % (px, y1 - 340, 220), _light="255 232 190 260", _quadratic_attn=1,
                  _fifty_percent_distance=300, _zero_percent_distance=950)
        v.ent("light", origin="%d %d 140" % (cx, by0 - 70), _light="255 214 150 220", _quadratic_attn=1,
              _fifty_percent_distance=180, _zero_percent_distance=650)


def _place_signs(v, land):
    """STOP signs in the countryside:
    - Streets entering the main road (MAIN_Y): 2-way STOP with 'CROSS TRAFFIC DOES NOT STOP' (cross=True)
    - Off-road mud loop exits entering the dirt road (MAIN_Y): regular STOP without plaque (cross=False)
    (House driveways do NOT get stop signs.)"""
    half = WIDE // 2
    # Two neighborhood street approaches (north and south SIDE_X) entering the main road (MAIN_Y)
    for x, y, hx, hy in (
        (SIDE_X - half - 24, MAIN_Y + half + 24, 0, -1),              # north neighborhood street -> main road
        (SIDE_X + half + 10, MAIN_Y - half - 24, 0, 1),               # south neighborhood street -> main road (west of ditch)
        (-8950 - 112 - 24, MAIN_Y + half + 24, 0, -1),                # farm lane -> main road
        (-1100 - 256 - 24, MAIN_Y + half + 24, 0, -1),                # south bridge approach -> main road
    ):
        signs.stop(v, x, y, int(round(land.height(x, y))), hx, hy, traffic=True, cross=True)

    # Off-road mud loop exits entering the dirt road MAIN_Y from the south: regular STOP (no bottom plaque)
    for mx in (-6600, -9700):
        x, y = mx + 160 + 24, MAIN_Y - half - 24
        signs.stop(v, x, y, int(round(land.height(x, y))), 0, 1, traffic=False, cross=False)


def _offroad_trees(v, rng, land):
    """Dense forest around the mud loop and mounds off-roading trails south of MAIN_Y."""
    models = ["tree_pine05", "tree_pine06", "tree_deciduous_02a", "tree_deciduous_03a", "tree_poplar_01", "oak_tree01"]
    weights = [30, 30, 16, 12, 8, 4]
    placed = []
    tries = 0
    while len(placed) < 90 and tries < 4000:
        tries += 1
        x = rng.randint(-11120, -5600)
        y = rng.randint(-14680, MAIN_Y - WIDE // 2 - 90)
        model = rng.choices(models, weights=weights, k=1)[0]
        room = 130 if model == "oak_tree01" else 55
        if not land.clear(x, y, room):
            continue
        min_gap = 240 if model == "oak_tree01" else 175
        if any((x - px) ** 2 + (y - py) ** 2 < min_gap * min_gap for px, py in placed):
            continue
        z = int(round(land.height(x, y))) - 10
        v.static("models/props_foliage/%s.mdl" % model, x, y, z, rng.randint(0, 359), fade=4600)
        placed.append((x, y))


def build(v, rng, night):
    land = Land(rng)
    land.build(v)
    ditch(v)
    # nodes along every road and trail, at the height the ground is there
    for w in land.ways:
        for (ax, ay), (bx, by) in zip(w.points, w.points[1:]):
            length = math.hypot(bx - ax, by - ay)
            for i in range(int(length // 340) + 1):
                x, y = ax + (bx - ax) * i * 340 / length, ay + (by - ay) * i * 340 / length
                if not (DITCH[0] - 30 < x < DITCH[1] + 30):
                    v.node(x, y, max(0, land.height(x, y)) + 12)
    # houses, each a good way back, up a drive over the ditch
    for cy, size in ((-14100, 1), (-13200, 2), (-11600, 1), (-10900, 2)):
        v.link(v.node(DITCH[0] - 60, cy, 16), v.node(DITCH[1] + 60, cy, 16))
        far = -3900 if cy in (-14100, -11600) else -3450
        shut_house(v, far, cy - 180, far + 360, cy + 180, night, rng, floors=size)
    farm(v, rng, night)
    sheriff(v, rng, night)
    for x0, y0 in ((-3100, -14500), (-6900, -10640), (-10800, -10450), (-3340, -11260)):
        shed(v, x0, y0, x0 + 200, y0 + 150)
    _place_signs(v, land)
    _offroad_trees(v, rng, land)
    return land
