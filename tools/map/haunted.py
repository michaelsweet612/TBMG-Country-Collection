"""The Haunted Mansion: a broken-down copy of a rich house behind a broken-down fence, with an attic, a cellar
that can be broken through to from the sewers, two working mirrors and a room that was never bloody at all.

The frights themselves are in sv_tbmg_places.lua and cl_tbmg_places.lua; this places the markers they read.
"""
import mansion
import under
from interiors import DOOR_H, PLASTER, STOREY, door, door_hole, frame, light, prop, shell, stairs, through, wall

CURB = 8
BRICK, CONCRETE = "brick/brickwall001a", "concrete/concretewall064a"
WOODWALL, WOODFLOOR = "wood/woodwall009a", "wood/woodfloor007a"
DARKWOOD = "wood/woodwall009a"
IRON, ROOF = "metal/metalwall048a", "tbmg/map/slate"
GLASS = "glass/glasswindow007a"

CX = -5050
HOUSE = (CX - 550, 5900, CX + 550, 6640)           # the house
CELLAR_STAIR = (CX - 460, 6490, CX - 60, 6610)     # down from the hall
GROUNDS = (-5980, 5320, -4120, 6980)               # inside the fence
CELLAR_FLOOR = under.FLOOR


def holes():
    """the cellar stairs need the ground (and the house floor) left open"""
    x0, y0, x1, y1 = CELLAR_STAIR
    return [(x0, y0, under.CEIL, x1, y1, CURB + 3)]


def target(v, name, x, y, z, yaw=0):
    v.ent("info_target", targetname=name, origin="%d %d %d" % (x, y, z), angles="0 %d 0" % yaw, spawnflags=1)


def mirror(v, name, x, y, z, yaw):
    """a looking glass on a wall; `yaw` is the way it faces.  Dead until a script brings it to life."""
    target(v, name, x, y, z, yaw)
    back = {0: (-3, -26, 0, 26), 180: (0, -26, 3, 26), 90: (-26, -3, 26, 0), 270: (-26, 0, 26, 3)}[yaw]
    v.box(x + back[0], y + back[1], z - 38, x + back[2], y + back[3], z + 38, "tbmg/map/deadmirror", detail=True, lm=8)
    frame_ = {0: (-3, -30, 1, 30), 180: (-1, -30, 3, 30), 90: (-30, -3, 30, 1), 270: (-30, -1, 30, 3)}[yaw]
    for lo, hi in ((z + 38, z + 43), (z - 43, z - 38)):
        v.box(x + frame_[0], y + frame_[1], lo, x + frame_[2], y + frame_[3], hi, DARKWOOD, detail=True, lm=8)


def fence(v, rng):
    x0, y0, x1, y1 = GROUNDS
    top = CURB + 210

    def run(ax, ay, bx, by):
        """broken railings on a low crumbling wall: bars missing, snapped and leaning"""
        along_x = ay == by
        length = (bx - ax) if along_x else (by - ay)
        for t in range(0, length + 1, 320):
            px, py = (ax + t, ay) if along_x else (ax, ay + t)
            h = top + rng.choice((24, 24, -40, -90))
            v.box(px - 18, py - 18, CURB, px + 18, py + 18, h, BRICK, detail=True)
        r = (ax, ay - 10, bx, ay + 10) if along_x else (ax - 10, ay, ax + 10, by)
        v.box(r[0], r[1], CURB, r[2], r[3], CURB + 30, CONCRETE, detail=True)
        for t in range(30, length - 10, 40):
            px, py = (ax + t, ay) if along_x else (ax, ay + t)
            kind = rng.random()
            if kind < 0.14:
                continue                                                # a gap
            h = top if kind > 0.34 else CURB + rng.randint(70, 140)
            v.box(px - 3, py - 3, CURB + 30, px + 3, py + 3, h, IRON, detail=True, lm=64)
            if h == top:
                v.peak(px, py, h, 5, 18, IRON, lm=64)
        rail = (ax, ay - 2, ax + length * 3 // 5, ay + 2) if along_x else (ax - 2, ay + length * 2 // 5, ax + 2, by)
        v.box(rail[0], rail[1], top - 36, rail[2], rail[3], top - 28, IRON, detail=True)

    run(x0, y0, CX - 140, y0)
    run(CX + 140, y0, x1, y0)
    run(x0, y1, x1, y1)
    run(x0, y0, x0, y1)
    # the east side: railings, except for one stretch of old wall that can be knocked through
    run(x1, y0, x1, 6000)
    run(x1, 6256, x1, y1)
    with v.group("func_breakable", targetname="tbmg_break_fence", material=4, health=160, minhealthdmg=0, propdata=0, spawnflags=0,
                 explodemagnitude=0, gibdir="0 0 0"):
        v.box(x1 - 12, 6000, CURB, x1 + 12, 6256, CURB + 180, "brick/brickwall003a")
    mansion.gate(v, "tbmg_haunt_gate", CX, y0, 224, True, 1)


def build(v, rng, night):
    x0, y0, x1, y1 = HOUSE
    fence(v, rng)
    v.node(CX + 700, 6128, CURB + 8)
    v.link(v.node(x1 + 540, 6128, CURB + 8), v.node(x1 + 330, 6128, CURB + 8))
    v.box(CX - 60, GROUNDS[1], CURB, CX + 60, y0, CURB + 1, "concrete/concretefloor028a", detail=True, lm=32)      # the path
    for x, y in ((CX - 640, 5500), (CX + 640, 5520), (CX - 720, 6700), (CX + 720, 6800), (CX + 260, 6860)):
        v.static("models/props_foliage/tree_dead0%d.mdl" % rng.randint(1, 4), x, y, CURB, rng.randint(0, 359))
    for x, y in ((CX - 340, 5560), (CX - 420, 5640), (CX - 300, 5720), (CX + 380, 5600)):
        v.static("models/props_c17/gravestone002a.mdl", x, y, CURB + 30, 270 + rng.randint(-12, 12))
    for x, y in ((CX, 5460), (CX, 5680), (CX - 260, 5480), (CX + 260, 5480), (CX - 700, 5900), (CX + 700, 5800), (CX - 700, 6700),
                 (CX, 6800), (CX + 700, 6600)):
        v.node(x, y, CURB + 8)

    hole_up = (x0 + 120, y0 + 440, x0 + 540, y0 + 570)
    hole_attic = (x0 + 120, y0 + 590, x0 + 540, y0 + 710)
    g, up, attic = shell(v, x0, y0, x1, y1, 3, "haunted", night, inner=DARKWOOD, floor_mat=WOODFLOOR, stairs=[hole_up, hole_attic],
                         awning=False, glass=False)
    top = g + STOREY - 16
    mats = {"sides": DARKWOOD, "top": DARKWOOD, "bottom": DARKWOOD}
    # the roof, the porch and what is left of the windows
    v.extrude([(y0 - 40, attic + STOREY), (y1 + 40, attic + STOREY), ((y0 + y1) // 2, attic + STOREY + 240)], x0 - 30, x1 + 30, ROOF, along="x")
    v.box(CX - 150, y0 - 110, CURB, CX + 150, y0, CURB + 3, CONCRETE, detail=True)
    for x in (CX - 140, CX + 122):
        v.box(x, y0 - 104, CURB, x + 18, y0 - 86, top, DARKWOOD, detail=True)
    v.extrude([(CX - 170, top), (CX + 170, top), (CX + 20, top + 70)], y0 - 120, y0, ROOF, along="y")
    for x in (x0 + 90, x0 + 320, x1 - 420, x1 - 190):
        for floor in (g, up):
            if rng.random() < 0.55:
                z = floor + rng.randint(50, 100)
                v.box(x, y0 - 3, z, x + 120, y0, z + 10, WOODWALL, detail=True)                      # nailed-up board
            v.extrude([(x + 4, floor + 40), (x + 36, floor + 40), (x + 4, floor + 80)], y0 + 7, y0 + 9, GLASS, along="y")

    # ---- the cellar, under the whole house, and the way through from the sewers
    f, ceil = CELLAR_FLOOR, under.CEIL
    v.box(x0 - 16, y0 - 16, f - 16, x1 + 16, y1 + 16, f, {"top": "concrete/concretefloor028a", "sides": CONCRETE}, detail=True, lm=32)
    for r in ((x0 - 16, y0, x0, y1), (x1, y0, x1 + 16, y1), (x0 - 16, y1, x1 + 16, y1 + 16)):
        v.box(r[0], r[1], f, r[2], r[3], ceil, "concrete/concretewall008a", detail=True, lm=32)
    for r in ((x0 - 16, CX - 80), (CX + 80, x1 + 16)):
        v.box(r[0], y0 - 16, f, r[1], y0, ceil, "concrete/concretewall008a", detail=True, lm=32)
    v.box(CX - 80, y0 - 16, under.PIPE_Z + 80, CX + 80, y0, ceil, "concrete/concretewall008a", detail=True, lm=32)
    with v.group("func_breakable", targetname="tbmg_break_cellar", material=4, health=160, minhealthdmg=0, propdata=0, spawnflags=0,
                 explodemagnitude=0, gibdir="0 0 0"):
        v.box(CX - 80, y0 - 16, f, CX + 80, y0, under.PIPE_Z + 80, "brick/brickwall003a")
    hx0, hy0, hx1, hy1 = CELLAR_STAIR
    n = 16
    for i in range(n):                                              # stairs going down westwards
        a, b = hx1 - (i + 1) * (hx1 - hx0) // n, hx1 - i * (hx1 - hx0) // n
        v.box(a, hy0, f - 16, b, hy1, g - (i + 1) * (g - f) // n, {"top": WOODFLOOR, "sides": DARKWOOD}, detail=True, lm=16)
    for px in range(x0 + 260, x1 - 100, 280):                        # posts holding the house up
        v.box(px, y0 + 300, f, px + 24, y0 + 324, ceil, DARKWOOD, detail=True)
    for x, y in ((x1 - 120, y1 - 120), (x1 - 190, y1 - 110), (x1 - 140, y0 + 90), (x0 + 90, y0 + 90)):
        prop(v, "wood_crate001a", x, y, f, rng.randint(0, 359))
    v.ent("light", origin="%d %d %d" % (CX + 250, y0 + 300, ceil - 30), _light="255 40 26 90", _quadratic_attn=1,
          _fifty_percent_distance=150, _zero_percent_distance=520)
    v.ent("light", origin="%d %d %d" % (CX - 100, y0 + 120, ceil - 30), _light="190 200 170 50", _quadratic_attn=1,
          _fifty_percent_distance=140, _zero_percent_distance=440)
    chain = [v.node(hx1 + 50, (hy0 + hy1) // 2, g + 8)]
    chain += [v.node(hx1 - (hx1 - hx0) * i // 4, (hy0 + hy1) // 2, g - (g - f) * i // 4 + 14) for i in (1, 2, 3)]
    chain += [v.node(hx0 - 46, (hy0 + hy1) // 2, f + 8), v.node(hx0 - 46, y0 + 380, f + 8), v.node(CX, y0 + 380, f + 8), v.node(CX, y0 + 60, f + 8)]
    for a, b in zip(chain, chain[1:]):
        v.link(a, b)

    # ---- ground floor: the hall, the living room to the west, the back room with the circle to the east
    hall_w, hall_e = CX - 220, CX + 220
    wall(v, hall_w - 8, y0 + 16, hall_w + 8, y0 + 420, g, top, mats, [door_hole(y0 + 200, g)])
    door(v, hall_w, y0 + 200, g, 90)
    through(v, hall_w, y0 + 200, g, along_x=False)
    wall(v, hall_e - 8, y0 + 16, hall_e + 8, y1 - 16, g, top, mats, [door_hole(y0 + 300, g)])
    door(v, hall_e, y0 + 300, g, 90)
    through(v, hall_e, y0 + 300, g, along_x=False)
    top_of_first = stairs(v, x0 + 540, x0 + 120, y0 + 440, y0 + 570, g)[1]
    cx_back = (hall_e + x1) // 2
    v.box(cx_back - 120, y0 + 130, g, cx_back + 120, y0 + 370, g + 1, "tbmg/map/ritual", detail=True, lm=16)
    for dx, dy in ((0, -104), (90, 52), (-90, 52), (0, 104), (90, -52), (-90, -52)):
        px, py = cx_back + dx, y0 + 250 + dy
        v.box(px - 3, py - 3, g, px + 3, py + 3, g + 14, "tbmg/map/trim", detail=True, lm=16)
        v.box(px - 1, py - 1, g + 14, px + 1, py + 1, g + 18, "tbmg/map/orange", detail=True, lm=16)
    v.ent("light", origin="%d %d %d" % (cx_back, y0 + 250, g + 40), _light="255 90 20 90", _quadratic_attn=1,
          _fifty_percent_distance=110, _zero_percent_distance=380)
    mirror(v, "tbmg_mirror_ritual", x1 - 17, y0 + 560, g + 58, 180)
    target(v, "tbmg_ritual_spot", cx_back, y0 + 250, g + 30)
    target(v, "tbmg_ritual_a", hall_e + 8, y0 + 16, g - 4)
    target(v, "tbmg_ritual_b", x1 - 16, y1 - 16, g + 150)
    mirror(v, "tbmg_mirror_hall", hall_e - 9, y0 + 480, g + 58, 180)
    light(v, CX, y0 + 220, top - 30, night, 90)
    light(v, x0 + 200, y0 + 200, top - 30, night, 50)
    for x, y in ((CX, y0 + 90), (CX, y0 + 300), (CX + 40, y0 + 540), (x0 + 180, y0 + 200), (cx_back, y0 + 300), (cx_back, y0 + 540)):
        v.node(x, y, g + 8)
    prop(v, "furniturecouch001a", x0 + 110, y0 + 150, g, 0)
    target(v, "tbmg_haunt_door", CX, y0 + 80, g + 40)
    target(v, "tbmg_haunt_peek", hall_w + 30, y0 + 428, g, 270)     # just past the end of the hall wall

    # ---- upstairs: the bathroom to the south east, the bedroom to the north east
    utop = up + STOREY - 16
    foot_of_next = stairs(v, x0 + 120, x0 + 540, y0 + 590, y0 + 710, up)[0]
    landing = v.node(x0 + 60, y0 + 300, up + 8)                  # the two flights and the rooms, joined up
    v.link(top_of_first, foot_of_next)
    v.link(top_of_first, landing)
    bx, bed_w, split = hall_e, CX + 50, y0 + 342
    wall(v, bx - 8, y0 + 16, bx + 8, split, up, utop, mats, [door_hole(y0 + 250, up)])
    door(v, bx, y0 + 250, up, 90)
    through(v, bx, y0 + 250, up, along_x=False)
    wall(v, bed_w, split, x1 - 16, split + 16, up, utop, mats)
    wall(v, bed_w - 8, split, bed_w + 8, y1 - 16, up, utop, mats, [door_hole(y0 + 400, up)])
    door(v, bed_w, y0 + 400, up, 90)
    through(v, bed_w, y0 + 400, up, along_x=False)
    # the bathroom
    v.box(bx + 8, y0 + 16, up, x1 - 16, split, up + 1, "tbmg/map/floor_light", detail=True, lm=16)
    v.static("models/props_interiors/bathtub01a.mdl", x1 - 130, y0 + 52, up + 12, 0)
    v.static("models/props_c17/furnituretoilet001a.mdl", bx + 80, split - 24, up + 48, 270)
    v.static("models/props_c17/furnituresink001a.mdl", x1 - 30, y0 + 210, up + 34, 180)
    mirror(v, "tbmg_mirror_bath", x1 - 17, y0 + 210, up + 80, 180)
    target(v, "tbmg_bath_a", bx + 8, y0 + 16, up - 4)
    target(v, "tbmg_bath_b", x1 - 16, split, up + 150)
    light(v, (bx + x1) // 2, y0 + 170, utop - 30, night, 70)
    # the bedroom
    prop(v, "furniturebed001a", x1 - 90, y1 - 110, up, 180)
    prop(v, "furnituredrawer001a", x1 - 40, split + 70, up, 180)
    target(v, "tbmg_blood_a", bed_w + 8, split + 16, up)
    target(v, "tbmg_blood_b", x1 - 16, y1 - 16, utop)
    light(v, (bed_w + x1) // 2, (split + y1) // 2, utop - 30, night, 80)
    light(v, CX - 250, y0 + 250, utop - 30, night, 50)
    west = v.node(x0 + 240, y0 + 200, up + 8)
    v.link(landing, west)
    for x, y in ((CX - 100, y0 + 200), (CX - 40, y0 + 340), ((bed_w + x1) // 2, (split + y1) // 2), ((bx + x1) // 2, y0 + 250)):
        v.node(x, y, up + 8)

    # ---- the attic
    for _ in range(9):
        x, y = rng.randint(x0 + 620, x1 - 70), rng.randint(y0 + 70, y1 - 70)
        prop(v, "wood_crate001a", x, y, attic, rng.randint(0, 359))
    prop(v, "furnituredrawer001a", x0 + 40, y0 + 200, attic, 0)
    for x in range(x0 + 200, x1 - 100, 260):
        v.box(x, y0 + 16, attic + 130, x + 12, y1 - 16, attic + 142, DARKWOOD, detail=True)
    light(v, CX, (y0 + y1) // 2, attic + 120, night, 45)
    for x, y in ((CX, y0 + 300), (CX + 250, y0 + 500), (x0 + 560, y0 + 650)):
        v.node(x, y, attic + 8)

    target(v, "tbmg_haunt_a", GROUNDS[0], GROUNDS[1] - 60, under.FLOOR - 20)
    target(v, "tbmg_haunt_b", GROUNDS[2] + 40, GROUNDS[3], attic + STOREY)
    if night:
        v.ent("light", origin="%d %d %d" % (CX, 5600, 220), _light="120 150 255 90", _quadratic_attn=1, _fifty_percent_distance=250,
              _zero_percent_distance=900)
