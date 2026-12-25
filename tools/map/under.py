"""What is under the streets: the sewers with their sliding manhole covers, and the stretch of road by the
bank that can be blown open.  (The bank's vault is in interiors.py.)

The sewers are round concrete pipes with a flat walkway, meeting in square chambers; a ladder in each
chamber goes up to a manhole in the pavement.  The scripts (sv_tbmg_places.lua) slide the covers.
"""

CURB = 8
FLOOR = -240                    # the walkway
PIPE_Z = FLOOR + 64             # the middle of the pipes
INNER, OUTER = 80, 116          # outer covers the corners of the square openings
HALF = 128                      # inside a chamber, from its middle
CEIL = -64                      # the underside of the streets
CONCRETE, WET = "concrete/concretewall064a", "concrete/concretewall013a"
RUNG = "metal/metalwall048a"

# the chambers (each under a bit of pavement, with its manhole), and which are joined by a pipe
CHAMBERS = [(-5300, -180), (-1484, -180), (332, -180), (3000, -180), (5600, -180),
            (-1484, -2880), (-1484, 1816), (-1484, 4580), (-5050, 4580), (332, 4580)]
PIPES = [(0, 1), (1, 2), (2, 3), (3, 4), (5, 1), (1, 6), (6, 7), (8, 7), (7, 9)]
# the pipe that runs from a chamber up to the Haunted Mansion's cellar: (chamber, the cellar wall's y)
CELLAR = (8, 5884)

# the road that can be blown open, by the bank: the breakable part, and the cracked part round it
ROAD = (220, 2300, 520, 2520)
CRACKED = (150, 2220, 590, 2520)


def holes():
    """openings the ground and streets have to leave"""
    out = [(x - 32, y - 32, CEIL, x + 32, y + 32, CURB + 1) for x, y in CHAMBERS]
    out.append((CRACKED[0], CRACKED[1], CEIL, CRACKED[2], CRACKED[3], CURB))
    return out


def chamber(v, x, y, open_sides, night):
    a, b, c, d = x - HALF, y - HALF, x + HALF, y + HALF
    v.box(a - 16, b - 16, FLOOR - 16, c + 16, d + 16, FLOOR, {"top": "tbmg/map/sludge", "sides": WET}, detail=True, lm=32)
    for side, (p0, q0, p1, q1) in {"w": (a - 16, b - 16, a, d + 16), "e": (c, b - 16, c + 16, d + 16),
                                   "s": (a, b - 16, c, b), "n": (a, d, c, d + 16)}.items():
        if side not in open_sides:
            v.box(p0, q0, FLOOR, p1, q1, CEIL, WET, detail=True, lm=32)
        elif side in "we":
            v.box(p0, q0, FLOOR, p1, y - INNER, CEIL, WET, detail=True, lm=32)
            v.box(p0, y + INNER, FLOOR, p1, q1, CEIL, WET, detail=True, lm=32)
            v.box(p0, y - INNER, PIPE_Z + INNER, p1, y + INNER, CEIL, WET, detail=True, lm=32)
        else:
            v.box(p0, q0, FLOOR, x - INNER, q1, CEIL, WET, detail=True, lm=32)
            v.box(x + INNER, q0, FLOOR, p1, q1, CEIL, WET, detail=True, lm=32)
            v.box(x - INNER, q0, PIPE_Z + INNER, x + INNER, q1, CEIL, WET, detail=True, lm=32)


def pipe(v, a, b, along_x, at, night):
    """a round pipe from a to b along x (or y), its middle at y (or x) = at"""
    v.pipe(at, a, b, PIPE_Z, INNER, OUTER, CONCRETE, parts=10, along="x" if along_x else "y")
    r = (a, at - 48, b, at + 48) if along_x else (at - 48, a, at + 48, b)
    v.box(r[0], r[1], FLOOR - 16, r[2], r[3], FLOOR, {"top": "tbmg/map/sludge", "sides": WET}, detail=True, lm=32)
    n = max(1, int((b - a) // 380))
    first = None
    last = None
    for i in range(n + 1):
        t = int(a + 40 + (b - a - 80) * i / n)
        x, y = (t, at) if along_x else (at, t)
        here = v.node(x, y, FLOOR + 10)
        if last:
            v.link(last, here)
        first = here if i == 0 else first
        last = here
        if i % 2 == 0 and n > 1:
            v.ent("light", origin="%d %d %d" % (x, y, PIPE_Z + 56), _light="200 224 170 %d" % (70 if night else 60), _quadratic_attn=1,
                  _fifty_percent_distance=170, _zero_percent_distance=520)
    return first, last


def manhole(v, n, x, y):
    """the ladder up and the cover over it, which slides up a little and then across"""
    z = FLOOR
    v.box(x - 32, y - 20, z, x - 28, y + 20, CURB, "tools/toolsinvisibleladder", detail=False)
    for side in (-20, 16):
        v.box(x - 34, y + side, z, x - 32, y + side + 4, CURB - 2, RUNG, detail=True, lm=64)
    for rung in range(z + 16, CURB - 8, 18):
        v.box(x - 34, y - 16, rung, x - 32, y + 16, rung + 3, RUNG, detail=True, lm=64)
    with v.group("func_button", targetname="tbmg_manhole_%d" % n, spawnflags=1025, wait=1, movedir="0 0 0", health=0, sounds=0):
        v.column(x, y, 47, CURB, CURB + 2, "metal/metalfloor005a", sides=14, detail=False)


def target(v, name, x, y, z):
    v.ent("info_target", targetname=name, origin="%d %d %d" % (x, y, z), angles="0 0 0", spawnflags=1)


def breaking_road(v, rng):
    x0, y0, x1, y1 = ROAD
    a, b, c, d = CRACKED
    top = {"top": "tbmg/map/road_cracked", "sides": CONCRETE, "bottom": CONCRETE}
    for r in ((a, b, c, y0), (a, y1, c, d), (a, y0, x0, y1), (x1, y0, c, y1)):          # cracked road round the weak part
        if r[2] > r[0] and r[3] > r[1]:
            v.box(r[0], r[1], CEIL, r[2], r[3], 0, top, lm=32)
    # the hollow under it, and what was down there
    v.box(x0 - 16, y0 - 16, -152, x1 + 16, y1 + 16, -136, "concrete/concretefloor028a", detail=True)
    for r in ((x0 - 16, y0 - 16, x0, y1 + 16), (x1, y0 - 16, x1 + 16, y1 + 16), (x0, y0 - 16, x1, y0)):
        v.box(r[0], r[1], -136, r[2], r[3], CEIL, "concrete/concretefloor028a", detail=True)
    # Ditch north wall: split around the 56x52 Ventilation Shaft leading straight into the Bank Vault!
    vx0, vx1, vz0, vz1 = 308, 364, -136, -84
    v.box(x0, y1, -136, vx0, y1 + 16, CEIL, "concrete/concretefloor028a", detail=True)
    v.box(vx1, y1, -136, x1, y1 + 16, CEIL, "concrete/concretefloor028a", detail=True)
    v.box(vx0, y1, vz1, vx1, y1 + 16, CEIL, "concrete/concretefloor028a", detail=True)
    # Escape ladder inside the ditch (west wall) climbing all the way out to street level (z = +4)!
    v.box(x0 + 1, y0 + 80, -136, x0 + 5, y0 + 120, 4, "tools/toolsinvisibleladder", detail=False)
    for ly in (y0 + 80, y0 + 116):
        v.box(x0, ly, -136, x0 + 3, ly + 4, 2, RUNG, detail=True, lm=64)
    for rung in range(-124, -4, 16):
        v.box(x0, y0 + 84, rung, x0 + 3, y0 + 116, rung + 3, RUNG, detail=True, lm=64)
    # Connected Corrugated Sheet-Metal Ventilation Shaft Tunnel from Ditch (y=2536) into Bank Vault (y=3052)!
    duct_mat = "tbmg/map/duct"
    sy0, sy1 = y1 + 16, 3052
    v.box(vx0 - 8, sy0, vz0 - 8, vx1 + 8, sy1, vz0, duct_mat, detail=True, lm=16)       # shaft floor
    v.box(vx0 - 8, sy0, vz1, vx1 + 8, sy1, vz1 + 8, duct_mat, detail=True, lm=16)       # shaft ceiling
    v.box(vx0 - 8, sy0, vz0, vx0, sy1, vz1, duct_mat, detail=True, lm=16)               # shaft west wall
    v.box(vx1, sy0, vz0, vx1 + 8, sy1, vz1, duct_mat, detail=True, lm=16)               # shaft east wall
    for ry in range(sy0 + 72, sy1 - 40, 96):                                            # metallic duct joint ribs
        v.box(vx0, ry, vz1 - 3, vx1, ry + 6, vz1, RUNG, detail=True, lm=32)
    for ly in (2660, 2830, 2990):
        v.ent("light", origin="%d %d %d" % ((vx0 + vx1) // 2, ly, vz1 - 8), _light="220 236 185 85",
              _quadratic_attn=1, _fifty_percent_distance=120, _zero_percent_distance=320)
    v.ent("prop_physics", origin="%d %d %d" % ((vx0 + vx1) // 2, y1 + 8, (vz0 + vz1) // 2), angles="0 90 0",
          model="models/props_junk/vent001.mdl", spawnflags=8, health=25)
    v.pipe(y0 + 70, x0, x1, -120, 18, 26, "metal/metalwall048a", parts=8, along="x")
    for _ in range(8):
        px, py, s = rng.randint(x0 + 40, x1 - 40), rng.randint(y0 + 40, y1 - 40), rng.randint(16, 40)
        v.extrude([(px - s, -136), (px + s, -136), (px + s // 4, -136 + s), (px - s // 2, -136 + s // 2)], py - s // 2, py + s // 2,
                  "concrete/concretefloor028a", along="y")
    # the weak part: six slabs that only a blast will break
    w = (x1 - x0) // 3
    for i in range(3):
        for j in range(2):
            p, q = x0 + i * w, y0 + j * (y1 - y0) // 2
            with v.group("func_breakable", targetname="tbmg_road_chunk", material=4, health=120, minhealthdmg=65, propdata=0,
                         spawnflags=0, explodemagnitude=0, gibdir="0 0 0"):
                v.box(p, q, -14, p + w, q + (y1 - y0) // 2, 0, top)
    target(v, "tbmg_roadfill_a", x0, y0, 0)
    target(v, "tbmg_roadfill_b", x1, y1, 0)
    # while it is broken, cars in this stretch keep to the other side of the road
    target(v, "tbmg_detour_a", x0 - 360, y0 - 60, 0)
    target(v, "tbmg_detour_b", x1 + 360, y1, 0)
    target(v, "tbmg_detour_to", (x0 + x1) // 2, 2185, 0)


def build(v, rng, night):
    joins = [set() for _ in CHAMBERS]
    mouths = [[] for _ in CHAMBERS]                           # the nodes at the pipe ends that open into each
    for i, j in PIPES:
        (ax, ay), (bx, by) = CHAMBERS[i], CHAMBERS[j]
        if abs(ay - by) < 1:                                  # east-west
            if bx < ax:
                i, j, ax, bx = j, i, bx, ax
            joins[i].add("e")
            joins[j].add("w")
            ends = pipe(v, ax + HALF + 16, bx - HALF - 16, True, ay, night)
        else:
            if by < ay:
                i, j, ay, by = j, i, by, ay
            joins[i].add("n")
            joins[j].add("s")
            ends = pipe(v, ay + HALF + 16, by - HALF - 16, False, ax, night)
        mouths[i].append(ends[0])
        mouths[j].append(ends[1])
    n, wall = CELLAR
    x, y = CHAMBERS[n]
    joins[n].add("n")
    mouths[n].append(pipe(v, y + HALF + 16, wall, False, x, night)[0])
    for n, ((x, y), sides) in enumerate(zip(CHAMBERS, joins)):
        chamber(v, x, y, sides, night)
        manhole(v, n, x, y)
        middle = v.node(x + 12, y + 56, FLOOR + 10)          # clear of the ladder
        for mouth in mouths[n]:
            v.link(mouth, middle)
        v.ent("light", origin="%d %d %d" % (x, y, CEIL - 24), _light="214 226 180 %d" % (120 if night else 100), _quadratic_attn=1,
              _fifty_percent_distance=200, _zero_percent_distance=640)
    breaking_road(v, rng)
