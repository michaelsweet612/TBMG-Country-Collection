"""The countryside in the south-west: everything spread well apart.  Dirt roads (smooth, potholed and mud),
roadside ditches with running water and culverts under each drive, a farm, houses and sheds (none of them
can be gone into yet), a sheriff's office and two off-road trails."""
import math

from vmf import board

DIRT, MUD, FIELD = "tbmg/map/dirt", "tbmg/map/mud", "tbmg/map/field"
BARN, ROOF, TRIM = "tbmg/map/barn", "tbmg/map/slate", "tbmg/map/trim"
WOOD, PLASTER = "wood/woodwall009a", "tbmg/map/plaster"
CONCRETE = "concrete/concretewall064a"

MAIN_Y = -8200                              # the dirt road west from the paved road
SIDE_X = -5200                              # the potholed road north and south off it
WIDE = 384
DITCH = (-4960, -4800)                      # beside the potholed road, to the east
DITCH_Y = (-10600, -6300)
DEEP = 64
DRIVES = [(-9900, 200), (-9000, 200), (MAIN_Y, WIDE), (-7400, 200), (-6700, 200)]     # what crosses the ditch: y, width
HOLES = [(DITCH[0], DITCH_Y[0], DITCH[1], DITCH_Y[1])]
# the ground everything here takes up, so that no tree is planted on it
TAKEN = [(-11300, MAIN_Y - 320, -1300, MAIN_Y + 320), (SIDE_X - 320, -10800, -3000, -6200), (-10900, -8000, -5900, -6200),
         (-11100, -10800, -5900, -8500), (-2800, -8050, -2000, -7500), (-10900, -6300, -10200, -5900)]


def road(v, points, width, height, mat, power=3, step=384, nodes=True, alpha=None):
    """a track along `points`, its shape given by height(x, y, across) where across is the distance from the middle"""
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        length = math.hypot(bx - ax, by - ay)
        dx, dy = (bx - ax) / length, (by - ay) / length
        rx, ry = dy, -dx
        parts = max(1, int(math.ceil(length / step)))
        half = width / 2
        s = width / 512.0
        tex = (mat, "[%g %g 0 %g] %g" % (rx, ry, -((ax - rx * half) * rx + (ay - ry * half) * ry) / s, s), "[%g %g 0 0] 1" % (dx, dy))
        for i in range(parts):
            a, b = i / parts, (i + 1) / parts
            px, py, qx, qy = ax + (bx - ax) * a, ay + (by - ay) * a, ax + (bx - ax) * b, ay + (by - ay) * b
            quad = [(round(px - rx * half), round(py - ry * half)), (round(qx - rx * half), round(qy - ry * half)),
                    (round(qx + rx * half), round(qy + ry * half)), (round(px + rx * half), round(py + ry * half))]
            v.terrain(quad, 0, lambda x, y: height(x, y, (x - ax) * rx + (y - ay) * ry), tex, power=power, alpha=alpha)
        if nodes:
            for i in range(int(length // 320) + 1):
                v.node(ax + dx * i * 320, ay + dy * i * 320, 20)
    # round off the corners so no gap shows where two stretches meet
    for x, y in points[1:-1]:
        h = width // 2
        v.terrain([(x - h, y - h), (x - h, y + h), (x + h, y + h), (x + h, y - h)], 0,
                  lambda a, b: max(1.0, height(a, b, 0) - 1.5) if math.hypot(a - x, b - y) < h else -3.0, mat, power=power)


def smooth(x, y, across):
    return 3.0


def bumps(rng, spots):
    """ripples everywhere, and potholes where they were scattered"""
    def height(x, y, across):
        h = 19 + 4 * math.sin(x / 37.0 + y / 61.0) + 3 * math.sin(y / 29.0 - x / 83.0)
        for px, py, r in spots:
            d2 = (x - px) ** 2 + (y - py) ** 2
            if d2 < r * r:
                h = min(h, 1 + (h - 1) * (d2 / (r * r)) ** 2)
        return h
    return height


def holes_in(spots):
    """where the mud picture shows: in the bottom of each pothole"""
    def alpha(x, y):
        return 255 if any((x - px) ** 2 + (y - py) ** 2 < (r * 0.8) ** 2 for px, py, r in spots) else 0
    return alpha


def ruts(x, y, across):
    """two deep wheel tracks and lumps between them"""
    wheel = max(0.0, 1 - abs(abs(across) - 70) / 56)
    return max(2.0, 14 - 12 * wheel + 5 * math.sin(x / 43.0 + y / 67.0) + 4 * math.sin(y / 31.0 - x / 59.0))


def mounds(x, y, across):
    """big lumps to drive over"""
    big = max(0.0, math.sin((x + y * 0.7) / 190.0)) ** 2 * 62
    return 4 + big + 4 * math.sin(x / 41.0 - y / 53.0)


def scatter(rng, x0, y0, x1, y1, n):
    return [(rng.randint(x0, x1), rng.randint(y0, y1), rng.randint(72, 130)) for _ in range(n)]


def ditch(v):
    x0, x1 = DITCH
    mid = (x0 + x1) / 2
    y0, y1 = DITCH_Y
    shape = lambda x, y: -DEEP * max(0.0, 1 - abs(x - mid) / ((x1 - x0) / 2))
    n = int(math.ceil((y1 - y0) / 512))
    for i in range(n):
        a, b = y0 + (y1 - y0) * i // n, y0 + (y1 - y0) * (i + 1) // n
        v.terrain([(x0, a), (x0, b), (x1, b), (x1, a)], 0, shape, "tbmg/map/yard", power=3)
    v.box(x0, y0 - 8, -DEEP - 8, x1, y0, 0, {"sides": CONCRETE, "top": CONCRETE})
    v.box(x0, y1, -DEEP - 8, x1, y1 + 8, 0, {"sides": CONCRETE, "top": CONCRETE})
    # the water, running along the bottom
    v.box(mid - 44, y0, -DEEP, mid + 44, y1, -30, {"top": ("tbmg/map/creek", "[1 0 0 0] 0.25", "[0 -1 0 0] 0.25")}, lm=64)
    # a pipe under every road and drive, so the water carries on
    for cy, width in DRIVES:
        a, b = cy - width // 2, cy + width // 2
        v.pipe(mid, a, b, -36, 28, 36, CONCRETE, parts=10)
        for p, q in ((x0, mid - 36), (mid + 36, x1)):
            v.box(p, a, -DEEP - 8, q, b, -4, {"sides": CONCRETE, "top": CONCRETE}, detail=True)
        v.box(x0, a, -6, x1, b, 2, {"top": DIRT, "sides": CONCRETE, "bottom": CONCRETE}, detail=True)


def gable(v, x0, y0, x1, y1, z, rise, mat, along="x", over=24):
    """a pitched roof with its ridge running along `along`"""
    if along == "x":
        v.extrude([(y0 - over, z), (y1 + over, z), ((y0 + y1) // 2, z + rise)], x0 - over, x1 + over, mat, along="x")
    else:
        v.extrude([(x0 - over, z), (x1 + over, z), ((x0 + x1) // 2, z + rise)], y0 - over, y1 + over, mat, along="y")


def shut_house(v, x0, y0, x1, y1, night, rng, floors=1, wall=PLASTER):
    """a house seen from outside only: its door does not open yet.  The door faces west."""
    top = 8 + floors * 128
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, -8, x1, y1, top, wall, lm=48)
    gable(v, x0, y0, x1, y1, top, 110, ROOF, along="y")
    mid = (y0 + y1) // 2
    v.box(x0 - 4, mid - 28, 0, x0, mid + 28, 110, TRIM, detail=True)
    v.box(x0 - 6, mid - 22, 0, x0 - 4, mid + 22, 104, WOOD, detail=True)
    v.box(x0 - 48, mid - 48, -8, x0, mid + 48, 6, CONCRETE, detail=True)
    for floor in range(floors):
        for y in (y0 + 56, y1 - 56):
            board(v, "tbmg/map/lit_window" if night and rng.random() < 0.6 else "tbmg/map/window", x0 - 1, y, 44 + floor * 128, 56, 64, "w", pixels=(64, 128))
        for x in (x0 + 70, x1 - 70):
            for y, face in ((y0 - 1, "s"), (y1 + 1, "n")):
                board(v, "tbmg/map/window", x, y, 44 + floor * 128, 56, 64, face, pixels=(64, 128))
    v.box(x1 - 70, y0 + 40, top, x1 - 34, y0 + 76, top + 130, "brick/brickwall001a", detail=True)
    if night:
        v.ent("light", origin="%d %d 130" % (x0 - 40, mid), _light="255 200 130 200", _quadratic_attn=1, _fifty_percent_distance=140,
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
            v.terrain([(a, c), (a, d), (b, d), (b, c)], 0, ridge, FIELD, power=4)
    if crop:
        for x in range(x0 + 100, x1 - 60, 200):
            for y in range(y0 + 100, y1 - 60, 150):
                v.static("models/props_foliage/bush2.mdl", x, y, 4, rng.randint(0, 359), solid=0, fade=4000)


def farm(v, rng, night):
    # the yard: farmhouse, red barn, silo, hay
    shut_house(v, -9300, -7500, -8940, -7140, night, rng, floors=2)
    x0, y0, x1, y1 = -8640, -7360, -8040, -6900
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, -8, x1, y1, 260, BARN, lm=48)
    mid = (x0 + x1) // 2
    v.extrude([(x0 - 24, 260), (x1 + 24, 260), (x1 - 100, 390), (mid, 430), (x0 + 100, 390)], y0 - 24, y1 + 24, ROOF, along="y")
    for r in ((mid - 140, mid - 2), (mid + 2, mid + 140)):            # the big doors: shut for now
        v.box(r[0], y0 - 4, 0, r[1], y0, 190, TRIM, detail=True)
        v.box(r[0] + 10, y0 - 6, 10, r[1] - 10, y0 - 4, 180, BARN, detail=True)
    v.box(mid - 50, y0 - 4, 236, mid + 50, y0, 256, TRIM, detail=True)
    v.column(-7860, -6980, 120, -8, 520, "metal/metalwall048a", sides=12, detail=False)
    v.peak(-7860, -6980, 520, 124, 110, ROOF)
    for i, (hx, hy, z) in enumerate(((-7950, -7500, 0), (-7874, -7500, 0), (-7950, -7456, 0), (-7912, -7488, 40), (-8760, -7240, 0))):
        v.box(hx, hy, z, hx + 72, hy + 40, z + 40, "tbmg/map/hay", detail=True)
    fence(v, [(-9500, -7800), (-7700, -7800), (-7700, -6700), (-9500, -6700), (-9500, -7800)], gap=(-7800, -9100, -8800))
    field(v, rng, -10800, -7900, -9700, -6500, True)
    field(v, rng, -7500, -7800, -6000, -6500, False)
    fence(v, [(-10850, -7950), (-9650, -7950), (-9650, -6450), (-10850, -6450), (-10850, -7950)])
    road(v, [(-8950, MAIN_Y + WIDE // 2), (-8950, -7750)], 224, smooth, DIRT, power=2, nodes=True)
    v.node(-8950, -7680, 12)
    for x, y in ((-9200, -7640), (-8700, -7640), (-8300, -7600), (-7900, -7300), (-8800, -6820), (-9400, -6900)):
        v.node(x, y, 12)


def sheriff(v, night):
    x0, y0, x1, y1 = -2680, -7940, -2180, -7620
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, -8, x1, y1, 144, "brick/brickwall001a", lm=48)
    v.box(x0 - 8, y0 - 8, 144, x1 + 8, y1 + 8, 164, TRIM, detail=True)
    mid = (x0 + x1) // 2
    v.box(mid - 30, y0 - 4, 0, mid + 30, y0, 112, TRIM, detail=True)
    v.box(mid - 24, y0 - 6, 0, mid + 24, y0 - 4, 106, WOOD, detail=True)
    for x in (x0 + 100, x1 - 100):
        board(v, "tbmg/map/lit_window" if night else "tbmg/map/window", x, y0 - 1, 40, 80, 64, "s", pixels=(64, 128))
    board(v, "tbmg/map/sign_sheriff%s" % ("_lit" if night else ""), mid, y0 - 10, 114, 208, 52, "s")
    if night:
        v.ent("light", origin="%d %d 120" % (mid, y0 - 70), _light="255 210 140 220", _quadratic_attn=1, _fifty_percent_distance=150,
              _zero_percent_distance=600)


def build(v, rng, night):
    half = WIDE // 2
    # the roads: the main one is graded smooth, the one off it is full of holes
    road(v, [(-1356, MAIN_Y), (SIDE_X + half, MAIN_Y)], WIDE, smooth, DIRT, power=2)
    road(v, [(SIDE_X - half, MAIN_Y), (-10400, MAIN_Y)], WIDE, smooth, DIRT, power=2)
    road(v, [(SIDE_X + half, MAIN_Y), (SIDE_X - half, MAIN_Y)], WIDE, smooth, DIRT, power=2, nodes=False)
    for a, b in ((MAIN_Y + half, -6300), (-10700, MAIN_Y - half)):
        spots = scatter(rng, SIDE_X - 140, min(a, b) + 80, SIDE_X + 140, max(a, b) - 80, abs(b - a) // 130)
        road(v, [(SIDE_X, a), (SIDE_X, b)], WIDE, bumps(rng, spots), "tbmg/map/dirt_holes", alpha=holes_in(spots))
    ditch(v)
    # houses, each a good way back, up a drive over the ditch
    for cy, size in ((-9900, 1), (-9000, 2), (-7400, 1), (-6700, 2)):
        road(v, [(SIDE_X + half, cy), (DITCH[0], cy)], 200, smooth, DIRT, power=2, nodes=False)
        far = -3900 if cy in (-9900, -7400) else -3450
        road(v, [(DITCH[1], cy), (far - 60, cy)], 200, smooth, DIRT, power=2)
        v.link(v.node(DITCH[0] - 60, cy, 16), v.node(DITCH[1] + 60, cy, 16))
        shut_house(v, far, cy - 180, far + 360, cy + 180, night, rng, floors=size)
    farm(v, rng, night)
    sheriff(v, night)
    for x0, y0 in ((-3100, -10500), (-6900, -6100 - 340), (-10800, -6250), (-3000, -7060)):
        shed(v, x0, y0, x0 + 200, y0 + 150)
    # off the road: a mud trail round a loop, and a lumpy one across it
    loop = [(-6600, MAIN_Y - half), (-6900, -9100), (-7700, -9500), (-7600, -10400), (-9000, -10600), (-10600, -10100), (-10900, -9100), (-9900, -8700), (-9700, MAIN_Y - half)]
    road(v, loop, 320, ruts, MUD)
    road(v, [(-7700, -9500), (-8600, -9400), (-9500, -9800), (-10600, -10100)], 320, mounds, DIRT)
