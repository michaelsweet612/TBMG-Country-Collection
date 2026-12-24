"""The places added to town: the square with its fountain, the parking lot, the police department out by the
highway, the President's house, the Wrong Hood, the abandoned building, and curtains that draw."""
import math

import signs
from vmf import board

CURB = 8
STONE = "concrete/concretefloor027a"
CONCRETE, DARK = "concrete/concretewall064a", "concrete/concretewall008a"
IRON, STEEL = "metal/metalwall048a", "metal/metalwall026a"
WOOD, WHITE, TRIM, LINE = "wood/woodwall009a", "tbmg/map/trim", "tbmg/map/trim", "tbmg/map/trim"
ROOF, PLASTER = "tbmg/map/slate", "tbmg/map/plaster"
GLASS = "glass/glasswindow007a"

# where these stand
POLICE = (7700, 2456, 9300, 4500)               # the department's lot, north of the road out east
POLICE_CX = 8560
HOOD = (-8500, 300)                             # the middle of the Wrong Hood's roundabout
ABANDONED = (1500, -13900, 2060, -13480)
KEEP_OFF = [(POLICE[0] - 200, POLICE[1] - 200, POLICE[2] + 100, POLICE[3] + 100), (-9900, -1200, -7400, 1944)]


def ring(cx, cy, r0, r1, parts=16, skip=()):
    """four-cornered pieces of a flat ring, anticlockwise from east"""
    for i in range(parts):
        if i in skip:
            continue
        a, b = 2 * math.pi * i / parts, 2 * math.pi * (i + 1) / parts
        yield [(round(cx + r * math.cos(t)), round(cy + r * math.sin(t))) for r, t in ((r0, a), (r1, a), (r1, b), (r0, b))]


def disc(v, x, y, r, z0, z1, mat, sides=10):
    v.column(x, y, r, z0, z1, mat, sides=sides)


def target(v, name, x, y, z, yaw=0):
    """a marker the game's scripts look for"""
    v.ent("info_target", targetname=name, origin="%d %d %d" % (x, y, z), angles="0 %d 0" % yaw, spawnflags=1)


def button(v, name, x0, y0, z0, x1, y1, z1, mat, outputs=()):
    """a thing to press: it does not move, and pressing Use on it fires it"""
    with v.group("func_button", outputs=outputs, targetname=name, spawnflags=1025, wait=1, movedir="0 0 0", health=0, sounds=0):
        v.box(x0, y0, z0, x1, y1, z1, mat)


def curtains(v, name, x0, x1, y, z0, z1, deep=1):
    """two cloth panels inside a window (its wall's inner face at y, `deep` = which way is into the room),
    drawn open and shut by a red button on the wall beside it"""
    mid = (x0 + x1) // 2
    a, b = sorted((y + deep, y + 4 * deep))
    for side, (p, q, way) in enumerate(((x0 - 6, mid, "0 180 0"), (mid, x1 + 6, "0 0 0"))):
        with v.group("func_door", targetname=name, movedir=way, speed=80, wait=-1, lip=14, spawnflags=4, forceclosed=0, dmg=0):
            v.box(p, a, z0 - 6, q, b, z1 + 8, "tbmg/map/curtain")
    v.box(x0 - 16, a, z1 + 8, x1 + 16, b, z1 + 13, IRON, detail=True)
    a, b = sorted((y, y + 4 * deep))
    button(v, name + "_button", x1 + 26, a, z0 + 8, x1 + 38, b, z0 + 20, "tbmg/map/lamp_red", [("OnPressed", "%s,Toggle,,0,-1" % name)])


# ------------------------------------------------------------------ town square
def fountain(v, x, y, night):
    for quad in ring(x, y, 176, 204, parts=16):                       # the basin wall
        v.prism(quad, CURB, CURB + 30, "tbmg/map/curb", "tbmg/map/curb", detail=True)
    for quad in ring(x, y, 40, 176, parts=8):                         # the water in it
        v.prism(quad, CURB, CURB + 4, DARK, DARK, detail=True)
    v.box(x - 124, y - 124, CURB + 4, x + 124, y + 124, CURB + 22, {"top": ("tbmg/map/creek", "[1 0 0 0] 0.25", "[0 -1 0 0] 0.25")}, lm=64)
    disc(v, x, y, 62, CURB, CURB + 44, "tbmg/map/curb", sides=12)
    v.static("models/props_c17/fountain_01.mdl", x, y, CURB + 44, 0)
    target(v, "tbmg_fountain", x, y, CURB + 250)


def red_button(v, x, y):
    """a slightly waisted stone pillar with a big red button on top"""
    z = CURB
    for r, h in ((17, 6), (13, 8), (10, 10), (11, 8), (14, 6), (18, 6)):
        disc(v, x, y, r, z, z + h, "tbmg/map/curb", sides=12)
        z += h
    with v.group("func_button", targetname="tbmg_fountain_button", spawnflags=1025, wait=1, movedir="0 0 0", health=0, sounds=0):
        v.column(x, y, 12, z, z + 7, "tbmg/map/lamp_red", sides=14, detail=False)


def square(v, rng, x0, y0, x1, y1, night, tree, lamp):
    """the paved middle of town, where everyone starts"""
    cx = (x0 + x1) // 2
    fountain(v, cx, 760, night)
    red_button(v, cx, 390)
    for dx in (-700, 700):
        for y in (240, 1180):
            v.box(cx + dx - 80, y - 80, CURB, cx + dx + 80, y + 80, CURB + 18, {"sides": "tbmg/map/curb", "top": "tbmg/map/grass"}, detail=True)
            tree(v, rng, cx + dx, y, CURB + 18, "tree_deciduous_02a")
    for bx, by in ((cx - 420, 760), (cx + 420, 760)):                  # benches facing the water
        for side in (-70, 70):
            v.box(bx - 14, by + side - 8, CURB, bx + 14, by + side + 8, CURB + 16, IRON, detail=True)
        v.box(bx - 18, by - 90, CURB + 16, bx + 18, by + 90, CURB + 22, WOOD, detail=True)
        back = bx - 18 if bx < cx else bx + 14
        v.box(back, by - 90, CURB + 22, back + 4, by + 90, CURB + 48, WOOD, detail=True)
    board(v, "tbmg/map/sign_square%s" % ("_lit" if night else ""), cx, y0 + 40, CURB + 60, 160, 40, "s")
    for px in (cx - 72, cx + 68):
        v.box(px, y0 + 38, CURB, px + 4, y0 + 42, CURB + 60, IRON, detail=True)
    for px, py, yaw in ((x0 + 80, 500, 0), (x1 - 80, 500, 180), (x0 + 80, 1100, 0), (x1 - 80, 1100, 180)):
        lamp(v, night, px, py, CURB, yaw)


def square_spawns(cx=332):
    return [(cx - 200, 250), (cx - 80, 200), (cx + 80, 200), (cx + 200, 250), (cx - 320, 380), (cx + 320, 380)]


# ------------------------------------------------------------------ the parking lot
def parking(v, rng, x0, y0, x1, y1, night, lamp):
    def line(a, b, c, d):
        v.box(a, b, CURB, c, d, CURB + 1, LINE, detail=True, lm=64)
    left, right = x0 + 330, x1 - 330
    for row in (240, 960):                                             # two double rows of bays
        line(left, row + 218, right, row + 222)
        for x in range(left, right + 1, 112):
            line(x - 2, row, x + 2, row + 440)
    for x in (x0 + 40, x1 - 170):                                      # parallel bays down both sides
        for y in range(y0 + 140, y1 - 300, 300):
            line(x, y, x + 130, y + 4)
            line(x, y + 296, x + 130, y + 300)
        line(x + (130 if x < x0 + 200 else -4), y0 + 140, x + (134 if x < x0 + 200 else 0), y1 - 340)
    board(v, "tbmg/map/sign_parking%s" % ("_lit" if night else ""), (x0 + x1) // 2, y0 + 30, CURB + 70, 144, 36, "s")
    for px in ((x0 + x1) // 2 - 62, (x0 + x1) // 2 + 58):
        v.box(px, y0 + 28, CURB, px + 4, y0 + 32, CURB + 70, IRON, detail=True)
    for px, py, yaw in ((x0 + 230, 700, 0), (x1 - 230, 700, 180), (x0 + 230, 1500, 0), (x1 - 230, 1500, 180)):
        lamp(v, night, px, py, CURB, yaw)


# ------------------------------------------------------------------ the police department
def police(v, rng, night):
    """its own lot by the road to the highway, with a walled yard behind that only officers can open"""
    import interiors
    x0, y0, x1, y1 = POLICE
    back = 3560                                                        # the building's back wall
    v.box(x0, y0, -8, x1, y1, CURB, {"top": "tbmg/map/lot", "sides": "tbmg/map/curb"}, detail=True, lm=48)
    interiors.mcpd(v, rng, POLICE_CX, 2280, night)
    top = CURB + 150

    def wall(a, b, c, d):
        v.box(a, b, CURB, c, d, top, CONCRETE, detail=True)
        v.box(a, b, top, c, d, top + 6, IRON, detail=True)
    bx0, bx1 = POLICE_CX - 560, POLICE_CX + 560
    wall(x0, back, x0 + 16, y1)
    wall(x0, y1 - 16, x1, y1)
    wall(x1 - 16, back, x1, y1)
    wall(bx1, back - 16, x1, back)
    wall(x0, back - 16, x0 + 20, back)
    wall(x0 + 232, back - 16, x0 + 244, back)                          # between the big gate and the little one
    wall(x0 + 292, back - 16, bx0, back)
    v.box(x0 + 244, back - 16, CURB + 108, x0 + 292, back, top, CONCRETE, detail=True)
    # the officers' gate slides west, in front of the wall, with a compact warning sign bolted onto the gate
    with v.group("func_door", targetname="tbmg_police_gate", movedir="0 180 0", speed=90, wait=-1, lip=4, spawnflags=0, dmg=0, forceclosed=0):
        for z in (CURB + 6, CURB + 60, CURB + 120):
            v.box(x0 + 18, back - 24, z, x0 + 234, back - 18, z + 8, IRON)
        for x in range(x0 + 18, x0 + 232, 18):
            v.box(x, back - 23, CURB + 6, x + 6, back - 19, top, IRON)
        board(v, "tbmg/map/sign_auth_police%s" % ("_lit" if night else ""), x0 + 126, back - 25, CURB + 64, 46, 34, "s", pixels=(256, 192))
    target(v, "tbmg_police_gate_at", x0 + 126, back - 20, CURB + 40)
    v.barred.append(((x0 + 10, back - 20), (x0 + 240, back - 20)))     # people on foot use the little gate
    interiors.door(v, x0 + 268, back - 8, CURB)                         # and a gate door anyone can use
    interiors.through(v, x0 + 268, back - 8, CURB)
    for i in range(4):                                                 # bays in the yard, and parallel ones out front
        x = x0 + 420 + i * 200
        v.box(x, y1 - 260, CURB, x + 4, y1 - 40, CURB + 1, LINE, detail=True, lm=64)
    for x in range(x0 + 620, x1 - 80, 300):
        v.box(x, y0 + 10, CURB, x + 4, y0 + 140, CURB + 1, LINE, detail=True, lm=64)
    for x, y in ((x0 + 130, y0 + 500), (x0 + 130, back - 200), (x0 + 130, back + 160), (x0 + 130, y1 - 300), (POLICE_CX, y1 - 300),
                 (x1 - 130, y1 - 300), (POLICE_CX - 280, y0 + 120), (POLICE_CX + 280, y0 + 120)):
        v.node(x, y, CURB + 8)
    v.link(v.node(x0 + 268, back - 70, CURB + 8), v.node(x0 + 268, back + 60, CURB + 8))
    if night:
        for x in (x0 + 140, POLICE_CX):
            v.ent("light", origin="%d %d %d" % (x, y1 - 400, 220), _light="255 232 190 260", _quadratic_attn=1,
                  _fifty_percent_distance=300, _zero_percent_distance=900)


# ------------------------------------------------------------------ the President's house
def computer_desk(v, x, y, z):
    """a wooden desk with a computer on it, all of it part of the map"""
    v.box(x - 34, y - 16, z + 28, x + 34, y + 16, z + 32, WOOD, detail=True, lm=8)
    for px in (x - 32, x + 28):
        for py in (y - 14, y + 10):
            v.box(px, py, z, px + 4, py + 4, z + 28, WOOD, detail=True, lm=8)
    v.box(x - 4, y - 10, z + 32, x + 4, y - 4, z + 36, IRON, detail=True, lm=8)          # the screen on its foot, facing north
    v.box(x - 15, y - 10, z + 36, x + 15, y - 6, z + 58, {"sides": IRON, "top": IRON, "bottom": IRON,
                                                          "back": ("tbmg/map/screen", "[-1 0 0 %g] %g" % ((x + 15) / (30 / 64), 30 / 64),
                                                                   "[0 0 -1 %g] %g" % ((z + 58) / (22 / 64), 22 / 64))}, detail=True, lm=8)
    v.box(x - 14, y + 1, z + 32, x + 14, y + 11, z + 34, DARK, detail=True, lm=8)          # keyboard
    v.box(x + 20, y - 10, z + 32, x + 30, y + 8, z + 54, IRON, detail=True, lm=8)          # the tower


def guard_house(v, gx, y0, night, show_seal=True, add_door=False):
    """a little security office in the fence line: bulletproof window with a slot under it, a desk with a fake
    computer behind, and its door at the back"""
    x0, x1, y1, z1 = gx - 88, gx + 88, y0 + 176, CURB + 136

    def wall(a, b, c, d, lo=CURB, hi=z1, mat=WHITE):
        v.box(a, b, lo, c, d, hi, mat, detail=True, lm=16)
    wall(x0, y0, gx - 50, y0 + 10)                                       # the front, round the window
    wall(gx + 50, y0, x1, y0 + 10)
    wall(gx - 50, y0, gx + 50, y0 + 10, CURB, CURB + 40)
    wall(gx - 50, y0, gx + 50, y0 + 10, CURB + 104, z1)
    wall(gx - 50, y0, gx - 20, y0 + 10, CURB + 40, CURB + 48)           # the slot to pass papers through
    wall(gx + 20, y0, gx + 50, y0 + 10, CURB + 40, CURB + 48)
    v.box(gx - 50, y0 + 2, CURB + 48, gx + 50, y0 + 8, CURB + 104, GLASS, detail=True, lm=16)
    v.box(gx - 24, y0 - 8, CURB + 36, gx + 24, y0 + 16, CURB + 40, STEEL, detail=True)     # the ledge at the slot
    wall(x0, y0 + 10, x0 + 10, y1)
    wall(x1 - 10, y0 + 10, x1, y1)
    wall(x0 + 10, y1 - 10, gx - 24, y1)
    wall(gx + 24, y1 - 10, x1 - 10, y1)
    wall(gx - 24, y1 - 10, gx + 24, y1, CURB + 108, z1)
    v.box(x0 - 10, y0 - 10, z1, x1 + 10, y1 + 10, z1 + 14, {"top": ROOF, "sides": IRON, "bottom": PLASTER}, detail=True)
    if show_seal:
        board(v, "tbmg/map/seal", gx, y0 - 3, CURB + 108, 26, 26, "s", pixels=(256, 256))
    computer_desk(v, gx, y0 + 38, CURB)
    if add_door:
        import interiors
        interiors.door(v, gx, y1 - 5, CURB)
        interiors.through(v, gx, y1 - 5, CURB)
    v.ent("light", origin="%d %d %d" % (gx, y0 + 90, z1 - 20), _light="255 240 214 %d" % (170 if night else 90), _quadratic_attn=1,
          _fifty_percent_distance=120, _zero_percent_distance=420)
    return (x0, y0, x1, y1)


def president(v, rng, x0, y0, x1, y1, night, tree, lamp):
    """a big white house (not open) behind a far more serious fence, with a guard house either side of the gate"""
    cx = (x0 + x1) // 2
    fx0, fy0, fx1, fy1 = x0 + 48, y0 + 48, x1 - 48, y1 - 40
    high = CURB + 220

    def run(ax, ay, bx, by):
        """a stretch of fence: a concrete wall with iron on top and stone piers"""
        along_x = ay == by
        length = (bx - ax) if along_x else (by - ay)
        if length <= 0:
            return
        v.box(ax - 8, ay - 8, CURB, bx + 8, by + 8, CURB + 112, CONCRETE, detail=True)
        v.railing(ax, ay, bx, by, CURB + 112)
        for t in (0, length):
            px, py = (ax + t, ay) if along_x else (ax, ay + t)
            v.box(px - 16, py - 16, CURB, px + 16, py + 16, high + 24, CONCRETE, detail=True)
    gap = 130                                                        # half the gate
    left, right = cx - 330, cx + 330                                  # the guard houses' middles
    run(fx0, fy0, left - 88, fy0)
    run(left + 88, fy0, cx - gap, fy0)
    run(cx + gap, fy0, right - 88, fy0)
    run(right + 88, fy0, fx1, fy0)
    run(fx0, fy1, fx1, fy1)
    run(fx0, fy0, fx0, fy1)
    run(fx1, fy0, fx1, fy1)
    for side in (-1, 1):                                              # the gates, shut for good
        for z in (CURB + 64, CURB + 170):
            v.ent("prop_static", origin="%d %d %d" % (cx + side * 65, fy0, z), angles="0 90 0", model="models/props_c17/gate_door02a.mdl",
                  solid=6, skin=0)
    for gx in (left, right):
        guard_house(v, gx, fy0 - 8, night)
    board(v, "tbmg/map/seal", cx - gap, fy0 - 20, CURB + 150, 56, 56, "s", pixels=(256, 256))
    board(v, "tbmg/map/seal", cx + gap, fy0 - 20, CURB + 150, 56, 56, "s", pixels=(256, 256))
    # the house
    hx0, hy0, hx1, hy1 = cx - 520, fy1 - 620, cx + 520, fy1 - 120
    top = CURB + 320
    v.walls.append((hx0, hy0, hx1, hy1))
    v.box(hx0, hy0, CURB, hx1, hy1, top, WHITE, lm=48)
    v.box(hx0 - 20, hy0 - 20, top, hx1 + 20, hy1 + 20, top + 20, TRIM, detail=True)
    v.extrude([(hx0 + 40, top + 20), (hx1 - 40, top + 20), (cx, top + 150)], hy0 + 20, hy1 - 20, ROOF, along="y")
    for floor in (0, 1):
        for x in range(hx0 + 90, hx1 - 60, 140):
            if abs(x - cx) > 90:
                board(v, "tbmg/map/lit_window" if night and rng.random() < 0.5 else "tbmg/map/window", x, hy0 - 1,
                      CURB + 44 + floor * 150, 56, 88, "s", pixels=(64, 128))
    v.box(cx - 180, hy0 - 110, CURB, cx + 180, hy0, CURB + 14, STONE, detail=True)             # the porch
    for x in (cx - 160, cx - 60, cx + 60, cx + 160):
        v.column(x, hy0 - 80, 16, CURB + 14, top - 40, WHITE, sides=12)
    v.box(cx - 190, hy0 - 110, top - 40, cx + 190, hy0, top - 16, TRIM, detail=True)
    v.extrude([(cx - 190, top - 16), (cx + 190, top - 16), (cx, top + 70)], hy0 - 110, hy0, WHITE, along="y")
    v.box(cx - 34, hy0 - 4, CURB + 14, cx + 34, hy0, CURB + 150, WOOD, detail=True)
    v.column(cx, hy0 - 20, 5, top + 150, top + 330, IRON, sides=6)                              # a flag
    v.box(cx + 4, hy0 - 22, top + 250, cx + 110, hy0 - 18, top + 320, "tbmg/map/flag", detail=True)
    v.box(cx - 80, fy0 + 10, CURB, cx + 80, hy0 - 110, CURB + 2, "tbmg/map/lot", detail=True, lm=48)
    for x in (cx - 260, cx + 260):
        for y in (fy0 + 420, fy0 + 700):
            tree(v, rng, x, y, CURB, "tree_deciduous_03a")
        v.static("models/props_foliage/tree_pine05.mdl", x + (-300 if x < cx else 300), fy1 - 200, CURB, rng.randint(0, 359))
    for x, y in ((cx, fy0 + 140), (cx - 330, fy0 + 280), (cx + 330, fy0 + 280), (cx, fy0 + 600), (cx - 700, fy0 + 600), (cx + 700, fy0 + 600)):
        v.node(x, y, CURB + 8)


# ------------------------------------------------------------------ the Wrong Hood
def hood(v, rng, night, house, lamp):
    """a run-down roundabout ringed with houses, down a short road off the way out west"""
    cx, cy = HOOD
    for quad in ring(cx, cy, 260, 600, parts=16):
        v.prism(quad, 0, 2, "tbmg/map/road_plain", "tbmg/map/curb", detail=True, lm=48)
    for quad in ring(cx, cy, 236, 260, parts=16):
        v.prism(quad, 0, 12, "tbmg/map/curb", "tbmg/map/curb", detail=True)
    v.static("models/props_foliage/tree_dead02.mdl", cx, cy, 0, 40)
    v.box(cx - 256, cy + 590, 0, cx + 256, 1944, 2, {"top": ("tbmg/map/road_lane", "[1 0 0 %g] 1" % (-(cx - 256)), "[0 -1 0 0] 1"),
                                                     "sides": "tbmg/map/curb"}, detail=True, lm=48)
    signs.stop(v, cx + 280, 1900, 0, 0, 1, cross=True)               # leaving the roundabout: the road across carries on
    board(v, "tbmg/map/sign_hood%s" % ("_lit" if night else ""), cx + 360, 1860, 50, 160, 40, "n")
    for px in (cx + 292, cx + 424):
        v.box(px, 1858, 0, px + 4, 1862, 50, IRON, detail=True)
    for (x, y, face), floors in zip(((cx - 900, cy, "e"), (cx - 620, cy - 760, "n"), (cx, cy - 900, "n"), (cx + 620, cy - 760, "n"),
                                     (cx + 850, cy + 40, "w"), (cx - 760, cy + 700, "e")), (1, 2, 1, 2, 1, 1)):
        house(v, x - 160, y - 160, x + 160, y + 160, night, rng, floors=floors, face=face, wall=rng.choice(["brick/brickwall001a", PLASTER, WOOD]))
        fx, fy = {"e": (1, 0), "w": (-1, 0), "n": (0, 1), "s": (0, -1)}[face]
        v.node(x + fx * 230, y + fy * 230, 12)
    for x, y in ((cx - 430, cy), (cx + 430, cy), (cx, cy - 430), (cx, cy + 430), (cx - 310, cy - 310), (cx + 310, cy - 310),
                 (cx - 310, cy + 310), (cx + 310, cy + 310), (cx, cy + 800), (cx, cy + 1100), (cx, cy + 1400)):
        v.node(x, y, 10)
    lamp(v, night, cx - 300, cy + 900, 0, 0)
    lamp(v, night, cx + 300, cy - 560, 0, 120)
    for x, y in ((cx - 520, cy + 420), (cx + 560, cy - 300), (cx + 200, cy + 1200)):
        v.ent("prop_dynamic", origin="%d %d %d" % (x, y, 24), angles="0 %d 0" % rng.randint(0, 359), model="models/props_c17/oildrum001.mdl",
              solid=6, fademindist=1800, fademaxdist=2600)


# ------------------------------------------------------------------ the abandoned building out in the country
def abandoned(v, rng):
    """two floors, every window out, the roof half gone, one corner fallen in.  Nothing loose in it."""
    x0, y0, x1, y1 = ABANDONED
    v.walls.append(ABANDONED)
    brick = "brick/brickwall001a"
    v.box(x0, y0, -8, x1, y1, 4, STONE, detail=True)

    def front(y, door=False):
        """a south or north wall with empty window holes, in pieces"""
        holes = [(x0 + 60, x0 + 140), (x0 + 240, x0 + 320), (x0 + 420, x0 + 500)]
        at = x0
        for i, (a, b) in enumerate(holes):
            v.box(at, y, 4, a, y + 16, 300, brick, detail=True)
            if door and i == 1:
                v.box(a, y, 124, b, y + 16, 180, brick, detail=True)
                v.box(a, y, 260, b, y + 16, 300, brick, detail=True)
            else:
                for lo, hi in ((4, 52), (124, 180), (260, 300)):
                    v.box(a, y, lo, b, y + 16, hi, brick, detail=True)
                for z in (52, 180):                                    # what is left of the glass
                    v.extrude([(a, z), (a + 22, z), (a, z + 30)], y + 7, y + 9, GLASS, along="y")
                    v.extrude([(b, z + 80), (b - 30, z + 80), (b, z + 46)], y + 7, y + 9, GLASS, along="y")
            at = b
        v.box(at, y, 4, x1, y + 16, 300, brick, detail=True)
    front(y0, door=True)
    front(y1 - 16)
    v.box(x0, y0 + 16, 4, x0 + 16, y1 - 16, 300, brick, detail=True)
    # the east wall has mostly come down: built of upright strips, each with a sloping broken top
    top = [(y0 + 16, 300), (y0 + 90, 170), (y0 + 200, 40), (y1 - 140, 96), (y1 - 90, 250), (y1 - 16, 290)]
    for (ya, ha), (yb, hb) in zip(top, top[1:]):
        v.extrude([(ya, 4), (yb, 4), (yb, hb), (ya, ha)], x1 - 16, x1, brick, along="x")
    v.box(x0 + 16, y0 + 16, 152, x0 + 300, y1 - 16, 164, {"top": "wood/woodfloor007a", "bottom": PLASTER, "sides": WOOD}, detail=True)
    v.box(x0 + 300, y0 + 250, 152, x1 - 120, y1 - 16, 164, {"top": "wood/woodfloor007a", "bottom": PLASTER, "sides": WOOD}, detail=True)
    for a, b in ((x0, x0 + 190), (x0 + 250, x0 + 330)):                   # roof beams and what is left on them
        v.extrude([(y0, 300), ((y0 + y1) // 2, 400), ((y0 + y1) // 2, 388), (y0 + 20, 300)], a, b, ROOF, along="x")
        v.extrude([(y1, 300), ((y0 + y1) // 2, 400), ((y0 + y1) // 2, 388), (y1 - 20, 300)], a, b, ROOF, along="x")
    for x in (x0 + 380, x0 + 460, x1 - 20):
        v.box(x, y0, 296, x + 10, y1, 306, WOOD, detail=True)
    v.beam(x0 + 420, x0 + 432, (y0 + 30, 300), (y0 + 250, 8), 12, WOOD)        # a fallen rafter
    for x, z in ((x0 + 60, 84), (x0 + 420, 96), (x0 + 240, 210)):              # boards over a few windows
        v.box(x - 8, y0 - 3, z, x + 90, y0, z + 10, WOOD, detail=True)
    for _ in range(14):                                                        # rubble, fixed where it fell
        a, b, s = rng.randint(x1 - 60, x1 + 90), rng.randint(y0 + 40, y1 - 60), rng.randint(14, 34)
        v.extrude([(a - s, 0), (a + s, 0), (a + s // 3, s), (a - s // 2, s * 2 // 3)], b - s, b + s, "concrete/concretefloor028a", along="y")
    for x, y in ((x0 + 180, y0 - 90), (x0 + 180, y0 + 120), (x0 + 120, y0 + 260)):
        v.node(x, y, 12)
