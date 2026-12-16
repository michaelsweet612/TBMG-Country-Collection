"""The buildings you can walk into: police station, hospital, bank, market, hot dog shop and hotel.

Each builder gets (vmf, random, middle x, the block's south edge, night). Buildings face south onto a
forecourt. Heights are floor to ceiling; upper floors are reached by real stairs.
"""
from vmf import sign

CURB = 8
WALL = 16
STOREY = 176            # floor to floor
DOOR_W, DOOR_H = 48, 108      # the size of the door model, so that a shut door fills its doorway

PLASTER = "tbmg/map/plaster"
WOODWALL = "wood/woodwall009a"
WOODFLOOR = "wood/woodfloor007a"
DUCT = "metal/metalwall048a"
FRONTS = {"mansion": "brick/brickwall001a", "police": "building_template/building_template007a", "white": "building_template/building_template004a",
          "stone": "building_template/building_template003a", "tan": "building_template/building_template012a",
          "brick": "brick/brickwall001a", "office": "building_template/building_template005a"}
TILE = "tbmg/map/floor_light"
STONE = "concrete/concretefloor027a"
GLASS = "glass/glasswindow007a"
METAL = "metal/metalwall026a"

# how far each model reaches below its middle, so that things stand on the floor
DROP = {"furniturecouch001a": 17, "furnituretable002a": 18, "furniturebed001a": 18, "furniture_desk01a": 20, "furniturechair001a": 20,
        "controlroom_desk001b": 17, "wood_crate001a": 20, "shelfunit01a": 0, "furniture_lamp01a": 33, "furniturefridge001a": 37,
        "furnituredrawer001a": 20, "monitor01a": 12, "breenchair": 0, "wood_board04a": 32, "concrete_chunk04a": 8}
FOLDER = {"furniture_desk01a": "props_interiors", "furniture_lamp01a": "props_interiors", "controlroom_desk001b": "props_wasteland",
          "wood_crate001a": "props_junk", "monitor01a": "props_lab", "breenchair": "props_combine",
          "wood_board04a": "props_debris", "concrete_chunk04a": "props_debris"}


def prop(v, name, x, y, z, yaw=0, pitch=0, roll=0, loose=False, lift=None):
    """a piece of furniture standing on the floor at height z (held still unless `loose`)"""
    v.ent("prop_physics", origin="%d %d %d" % (x, y, z + (DROP[name] if lift is None else lift) + 1), angles="%d %d %d" % (pitch, yaw, roll),
          model="models/%s/%s.mdl" % (FOLDER.get(name, "props_c17"), name), spawnflags=0 if loose else 8, physdamagescale="0.0")


def light(v, x, y, z, night, amount=230):
    v.ent("light", origin="%d %d %d" % (x, y, z), _light="255 240 214 %d" % int(amount * 1.5), _quadratic_attn=1,
          _fifty_percent_distance=340, _zero_percent_distance=1200)


def node(v, x, y, z):
    v.ent("info_node", origin="%d %d %d" % (x, y, z + 8))


def wall(v, x0, y0, x1, y1, z0, z1, mats, holes=()):
    """a thin wall (long along x or y) with openings [(from, to, bottom, top)] measured along it and in height"""
    along_x = (x1 - x0) >= (y1 - y0)
    a, b = (x0, x1) if along_x else (y0, y1)

    def piece(p, q, lo, hi):
        if q - p < 1 or hi - lo < 1:
            return
        r = (p, y0, lo, q, y1, hi) if along_x else (x0, p, lo, x1, q, hi)
        v.box(*r, mats, detail=True, lm=16)
    at = a
    for h0, h1, lo, hi in sorted(holes):
        piece(at, h0, z0, z1)
        piece(h0, h1, z0, lo)
        piece(h0, h1, hi, z1)
        at = h1
    piece(at, b, z0, z1)


def door_hole(centre, floor):
    return (centre - DOOR_W // 2, centre + DOOR_W // 2, floor, floor + DOOR_H)


def door(v, x, y, floor, yaw=0, right=False, name="", partner=""):
    """a door that opens with E, shut in a doorway whose middle is (x, y); yaw 0: the wall runs east-west.
    The model lies along its own left (north at angle 0), so in an east-west wall it has to be turned."""
    if yaw == 0:
        hx, hy, turn = (x + 24, y, 90) if right else (x - 24, y, 270)
    else:
        hx, hy, turn = (x, y - 24, 0)
    v.ent("prop_door_rotating", origin="%d %d %d" % (hx, hy, floor + 54), angles="0 %d 0" % turn, model="models/props_c17/door01_left.mdl",
          distance=90, speed=110, returndelay=5, hardware=1, spawnflags=8192, targetname=name, slavename=partner)


def through(v, x, y, floor, along_x=True):
    """a node each side of a doorway, and the word that NPCs may walk between them"""
    a = v.node(x, y - 56, floor + 8) if along_x else v.node(x - 56, y, floor + 8)
    b = v.node(x, y + 56, floor + 8) if along_x else v.node(x + 56, y, floor + 8)
    v.link(a, b)


def frame(v, a, b, y, floor, along_x=True):
    """the timber frame round a doorway from a to b in the wall centred on y"""
    d = WALL // 2 + 2
    for p, q, lo, hi in ((a - 6, a, floor, floor + DOOR_H + 6), (b, b + 6, floor, floor + DOOR_H + 6), (a, b, floor + DOOR_H, floor + DOOR_H + 6)):
        r = (p, y - d, lo, q, y + d, hi) if along_x else (y - d, p, lo, y + d, q, hi)
        v.box(*r, WOODWALL, detail=True, lm=16)


def duct(v, wall_x, inward, y, floor):
    """A way in for whoever breaks the grate in the side wall: a crawl space that goes in, turns north and
    comes out further along. `wall_x` is the wall's outside face, `inward` is +1 (west wall) or -1."""
    def box(a, b, y0, y1, z0, z1):
        p, q = wall_x + inward * a, wall_x + inward * b
        v.box(min(p, q), y0, z0, max(p, q), y1, z1, DUCT, detail=True, lm=16)
    far, turn0 = WALL + 96, WALL + 48
    box(WALL, far, y - 24, y - 20, floor, floor + 44)                # the way in
    box(WALL, turn0, y + 20, y + 24, floor, floor + 44)
    box(WALL, turn0, y - 24, y + 24, floor + 44, floor + 48)
    box(turn0, far, y - 24, y + 224, floor + 44, floor + 48)
    box(far, far + 4, y - 24, y + 224, floor, floor + 44)           # the long stretch: its two sides
    box(turn0 - 4, turn0, y + 24, y + 164, floor, floor + 44)
    box(turn0, far, y + 220, y + 224, floor, floor + 44)
    for at, depth in ((wall_x + inward * 5, 0), (wall_x + inward * (turn0 - 2), 190)):          # a grate at each end
        v.ent("prop_physics", origin="%d %d %d" % (at, y + depth, floor + 21), angles="0 0 0", model="models/props_junk/vent001.mdl",
              spawnflags=8, health=25)
    out = wall_x - inward * 10                                                                    # the pipe up the outside wall
    v.box(min(out, wall_x), y - 18, floor + 46, max(out, wall_x), y + 18, floor + 150, DUCT, detail=True, lm=16)
    v.box(min(out, wall_x), y - 24, floor + 40, max(out, wall_x), y + 24, floor + 48, "tbmg/map/curb", detail=True, lm=16)


def window_holes(x0, x1, floor, skip=(), size=128, gap=96):
    """openings along a front, clear of the doors"""
    out = []
    x = x0 + 80
    while x + size <= x1 - 80:
        if not any(x < s1 and x + size > s0 for s0, s1 in skip):
            out.append((x, x + size, floor + 40, floor + 120))
        x += size + gap
    return out


def glaze(v, holes, y):
    for x0, x1, lo, hi in holes:
        v.box(x0, y + 6, lo, x1, y + 10, hi, GLASS, detail=True, lm=16)


def shell(v, x0, y0, x1, y1, floors, style, night, inner=PLASTER, floor_mat=TILE, doors=1, stairs=None, vent=None, awning=True):
    """outer walls, floors and roof; glass along the front; `doors` front doors in the middle.
    stairs = (x0, y0, x1, y1) opening in every upper floor. Returns the floor heights."""
    v.walls.append((x0, y0, x1, y1))
    ext = FRONTS[style]
    cx = (x0 + x1) // 2
    levels = [CURB + 2 + i * STOREY for i in range(floors)]
    v.box(x0 + WALL, y0 + WALL, CURB, x1 - WALL, y1 - WALL, CURB + 2, {"top": floor_mat}, detail=True, lm=16)
    for i, floor in enumerate(levels):
        base = CURB if i == 0 else floor - 16
        top = floor + STOREY - 16
        front_doors = [door_hole(cx + (k - (doors - 1) / 2) * DOOR_W, floor) for k in range(doors)] if i == 0 else []
        front_doors = [(int(a), int(b), c, d) for a, b, c, d in front_doors]
        windows = window_holes(x0, x1, floor, skip=[(a - 40, b + 40) for a, b, _, _ in front_doors])
        wall(v, x0, y0, x1, y0 + WALL, base, top, {"front": ext, "back": inner, "left": ext, "right": ext, "top": inner, "bottom": inner},
             front_doors + windows)
        glaze(v, windows, y0)
        wall(v, x0, y1 - WALL, x1, y1, base, top, {"back": ext, "front": inner, "left": ext, "right": ext, "top": inner, "bottom": inner})
        west, east = [], []
        if i == 0 and vent:
            (west if vent[0] == "w" else east).append((vent[1] - 20, vent[1] + 20, floor, floor + 40))
        wall(v, x0, y0 + WALL, x0 + WALL, y1 - WALL, base, top, {"left": ext, "right": inner, "front": inner, "back": inner, "top": inner, "bottom": inner}, west)
        wall(v, x1 - WALL, y0 + WALL, x1, y1 - WALL, base, top, {"right": ext, "left": inner, "front": inner, "back": inner, "top": inner, "bottom": inner}, east)
        if i == 0 and vent:
            duct(v, x0 if vent[0] == "w" else x1, 1 if vent[0] == "w" else -1, vent[1], floor)
        if front_doors:
            names = ["door_%d_%d_%d" % (cx, y0, k) for k in range(len(front_doors))]
            for k, (a, b, _, _) in enumerate(front_doors):
                door(v, (a + b) // 2, y0 + WALL // 2, floor, right=k == 1,
                     name=names[k] if len(names) > 1 else "", partner=names[1 - k] if len(names) > 1 else "")
            frame(v, front_doors[0][0], front_doors[-1][1], y0 + WALL // 2, floor)
            through(v, (front_doors[0][0] + front_doors[-1][1]) // 2, y0 + WALL // 2, floor)
        if i:                                                       # this storey's floor, with the stair opening
            slab = {"top": floor_mat, "bottom": inner, "sides": inner}
            r = (x0 + WALL, y0 + WALL, x1 - WALL, y1 - WALL)
            hole = stairs[i - 1] if isinstance(stairs, list) else stairs
            parts = [r] if not hole else [(r[0], r[1], r[2], hole[1]), (r[0], hole[3], r[2], r[3]),
                                          (r[0], hole[1], hole[0], hole[3]), (hole[2], hole[1], r[2], hole[3])]
            for p0, q0, p1, q1 in parts:
                if p1 - p0 > 0 and q1 - q0 > 0:
                    v.box(p0, q0, floor - 16, p1, q1, floor, slab, detail=True, lm=16)
    roof = levels[-1] + STOREY - 16
    v.box(x0, y0, roof, x1, y1, roof + 16, {"top": "tbmg/map/roof_top", "bottom": inner, "sides": ext}, lm=32)
    if awning:
        v.box(x0 - 12, y0 - 40, levels[0] + 124, x1 + 12, y0, levels[0] + 136, "tbmg/map/curb", detail=True)        # an awning over the front
    return levels


def stairs(v, x0, x1, y0, y1, floor, rise=STOREY):
    """solid steps up from floor at x0 to floor + rise at x1 (x1 may be west of x0)"""
    mid, step = (y0 + y1) // 2, 56 if x1 > x0 else -56
    last = v.node(x0 - step, mid, floor + 8)                      # a chain of nodes up the flight
    for i in range(1, 4):
        here = v.node(x0 + (x1 - x0) * i // 4, mid, floor + rise * i // 4 + 12)
        v.link(last, here)
        last = here
    v.link(last, v.node(x1 + step, mid, floor + rise + 8))
    n = rise // 11 + 1
    for i in range(n):
        a = x0 + (x1 - x0) * i // n
        b = x0 + (x1 - x0) * (i + 1) // n
        v.box(min(a, b), y0, floor, max(a, b), y1, floor + rise * (i + 1) // n, {"top": WOODFLOOR, "sides": WOODWALL}, detail=True, lm=16)


def sign_front(v, key, night, x, y, z):
    sign(v, key, night, x, y, z, "s", width=256)


# ------------------------------------------------------------------ police station: lobby, cells, offices upstairs
def mcpd(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 560, cx + 560, iy0 + 420
    y1 = y0 + 860
    hole = (x0 + 110, y1 - 200, x0 + 520, y1 - 40)
    g, up = shell(v, x0, y0, x1, y1, 2, "police", night, stairs=hole, vent=("w", y0 + 300))
    sign_front(v, "mcpd", night, cx, y0 - 8, g + 180)
    stairs(v, hole[0], hole[2], hole[1], hole[3], g)
    # front desk
    v.box(cx - 120, y0 + 250, g, cx + 120, y0 + 286, g + 40, WOODWALL, detail=True, lm=16)
    prop(v, "breenchair", cx, y0 + 330, g, 270)
    prop(v, "monitor01a", cx - 60, y0 + 268, g + 40, 90)
    v.ent("ent_mcpd_terminal", origin="%d %d %d" % (cx + 200, y0 + 300, g + 2), angles="0 270 0")
    for i in range(3):
        prop(v, "furniturechair001a", x0 + 90, y0 + 90 + i * 40, g, 0)
    # cells along the back right: bars with a gap to walk through
    cy0 = y1 - 280
    for i in range(3):
        a = cx - 20 + i * 180
        wall(v, a, cy0, a + 4, y1 - WALL, g, g + STOREY - 16, "metal/metalbar001a")
        for bx in range(a + 24, a + 110, 14):
            v.box(bx, cy0, g, bx + 4, cy0 + 4, g + STOREY - 16, METAL, detail=True, lm=16)
        v.box(a + 4, y1 - 80, g, a + 110, y1 - WALL, g + 20, "concrete/concretefloor027a", detail=True, lm=16)       # bunk
    wall(v, cx - 20 + 540, cy0, cx - 16 + 540, y1 - WALL, g, g + STOREY - 16, "metal/metalbar001a")
    v.ent("ent_mcpd_food", origin="%d %d %d" % (cx - 80, y1 - 120, g + 12), angles="0 0 0")
    # upstairs: the offices and an evidence store
    for i in range(3):
        px = x0 + 180 + i * 300
        prop(v, "furniture_desk01a", px, y0 + 220, up, 90)
        prop(v, "furniturechair001a", px, y0 + 280, up, 270)
        prop(v, "monitor01a", px, y0 + 214, up + 40, 90)
    for i in range(4):
        prop(v, "wood_crate001a", x1 - 70, y0 + 500 + i * 46, up)
    prop(v, "furnituredrawer001a", x0 + 40, y0 + 400, up, 0)
    for px, py, pz in ((cx - 250, y0 + 200, g), (cx + 250, y0 + 200, g), (cx + 200, y1 - 150, g), (x0 + 250, y1 - 120, g),
                       (cx - 250, y0 + 250, up), (cx + 250, y0 + 500, up)):
        light(v, px, py, pz + STOREY - 40, night)
    for px, py in ((cx, y0 + 120), (cx - 300, y0 + 400), (cx + 300, y0 + 400)):
        node(v, px, py, g)
        node(v, px, py, up)


# ------------------------------------------------------------------ hospital: reception, ward downstairs and up
def hospital(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 560, cx + 560, iy0 + 420
    y1 = y0 + 860
    hole = (x0 + 110, y1 - 200, x0 + 520, y1 - 40)
    g, up = shell(v, x0, y0, x1, y1, 2, "white", night, doors=2, stairs=hole)
    sign_front(v, "hospital", night, cx, y0 - 8, g + 180)
    stairs(v, hole[0], hole[2], hole[1], hole[3], g)
    v.box(x0 + 80, y0 + 220, g, x0 + 320, y0 + 256, g + 40, "tbmg/map/curb", detail=True, lm=16)
    prop(v, "breenchair", x0 + 200, y0 + 300, g, 270)
    for i in range(3):
        v.ent("item_healthcharger", origin="%d %d %d" % (x1 - WALL - 1, y0 + 200 + i * 120, g + 52), angles="0 180 0")
    v.ent("item_suitcharger", origin="%d %d %d" % (x1 - WALL - 1, y0 + 620, g + 52), angles="0 180 0")
    for floor in (g, up):
        for i in range(4):
            px = cx + 20 + i * 140                                  # east of the stairs
            prop(v, "furniturebed001a", px, y1 - 70, floor, 90)
            prop(v, "furnituredrawer001a", px + 60, y1 - 40, floor, 270)
        for px in (cx - 200, cx + 250):
            light(v, px, y0 + 250, floor + STOREY - 40, night, 300)
            light(v, px, y1 - 200, floor + STOREY - 40, night, 260)
        for px, py in ((cx, y0 + 140), (cx - 250, y0 + 450), (cx + 250, y0 + 450)):
            node(v, px, py, floor)
    for i in range(3):
        prop(v, "furniturechair001a", cx - 40 + i * 44, y0 + 60, g, 90)
    for i in range(2):
        v.ent("item_healthkit", origin="%d %d %d" % (x0 + 120 + i * 40, y0 + 238, g + 44), angles="0 0 0")


# ------------------------------------------------------------------ bank: counter, cash machines, vault
def bank(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 480, cx + 480, iy0 + 420
    y1 = y0 + 800
    g, = shell(v, x0, y0, x1, y1, 1, "stone", night, floor_mat=STONE, doors=2, vent=("e", y0 + 520))
    sign_front(v, "bank", night, cx, y0 - 8, g + 180)
    cy = y0 + 430
    wall(v, x0 + WALL, cy, x1 - WALL, cy + 24, g, g + STOREY - 16, {"sides": WOODWALL, "top": WOODWALL, "bottom": WOODWALL},
         [(cx - 240, cx - 120, g + 44, g + 100), (cx - 60, cx + 60, g + 44, g + 100), (cx + 120, cx + 240, g + 44, g + 100),
          (x1 - 138, x1 - 90, g, g + DOOR_H)])
    door(v, x1 - 114, cy + 12, g)
    frame(v, x1 - 138, x1 - 90, cy + 12, g)
    through(v, x1 - 114, cy + 12, g)
    for i in range(3):
        v.ent("ent_tbmg_atm", origin="%d %d %d" % (x0 + 40, y0 + 90 + i * 100, g + 2), angles="0 0 0")
    # the vault at the back left
    vx = x0 + 330
    wall(v, vx, cy + 24, vx + WALL, y1 - WALL, g, g + STOREY - 16, METAL, [door_hole(y1 - 120, g)])
    door(v, vx + 8, y1 - 120, g, 90)
    frame(v, y1 - 144, y1 - 96, vx + 8, g, along_x=False)
    through(v, vx + 8, y1 - 120, g, along_x=False)
    for i in range(3):
        v.ent("ent_tbmg_cash_drop", origin="%d %d %d" % (x0 + 90 + i * 70, y1 - 90, g + 10), angles="0 0 0")
    for i in range(3):
        prop(v, "furniture_desk01a", cx - 60 + i * 150, y1 - 90, g, 90)
    for i in range(4):
        prop(v, "furniturechair001a", x1 - 60, y0 + 80 + i * 50, g, 180)
    for px, py in ((cx - 200, y0 + 200), (cx + 200, y0 + 200), (cx, y1 - 180), (x0 + 160, y1 - 160)):
        light(v, px, py, g + STOREY - 40, night)
    for px in (cx - 200, cx + 200):
        node(v, px, y0 + 200, g)


# ------------------------------------------------------------------ market: aisles of shelves and a till
def market(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 460, cx + 460, iy0 + 420
    y1 = y0 + 700
    g, = shell(v, x0, y0, x1, y1, 1, "tan", night, doors=2, vent=("e", y0 + 260))
    sign_front(v, "market", night, cx, y0 - 8, g + 180)
    for row in range(3):
        for i in range(5):
            px, py = x0 + 180 + i * 140, y0 + 300 + row * 130
            prop(v, "shelfunit01a", px, py, g, 0, lift=0)
    v.box(x0 + 60, y0 + 100, g, x0 + 240, y0 + 136, g + 40, WOODWALL, detail=True, lm=16)
    prop(v, "monitor01a", x0 + 100, y0 + 118, g + 40, 270)
    prop(v, "furniturefridge001a", x1 - 50, y0 + 100, g, 180)
    prop(v, "furniturefridge001a", x1 - 50, y0 + 140, g, 180)
    for i in range(5):
        prop(v, "wood_crate001a", x1 - 60 - (i % 2) * 44, y1 - 60 - i // 2 * 46, g)
    for i in range(4):
        v.ent("item_healthvial", origin="%d %d %d" % (x0 + 200 + i * 30, y0 + 118, g + 44), angles="0 0 0")
    for px in (cx - 220, cx + 220):
        light(v, px, y0 + 160, g + STOREY - 40, night, 300)
        light(v, px, y1 - 140, g + STOREY - 40, night, 300)
        node(v, px, y0 + 180, g)


# ------------------------------------------------------------------ hot dog shop: counter, stools and tables
def hotdog(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 360, cx + 360, iy0 + 420
    y1 = y0 + 520
    g, = shell(v, x0, y0, x1, y1, 1, "brick", night, floor_mat=TILE)
    sign_front(v, "hotdog", night, cx, y0 - 8, g + 180)
    v.box(x0 + 120, y1 - 190, g, x1 - 120, y1 - 154, g + 40, WOODWALL, detail=True, lm=16)
    v.ent("ent_tbmg_hotdog_stand", origin="%d %d %d" % (cx, y1 - 90, g + 2), angles="0 270 0")
    for i in range(5):
        prop(v, "furniturechair001a", x0 + 170 + i * 90, y1 - 230, g, 90)
    for px in (x0 + 140, x1 - 140):
        prop(v, "furnituretable002a", px, y0 + 160, g, 90)
        prop(v, "furniturechair001a", px - 60, y0 + 160, g, 0)
        prop(v, "furniturechair001a", px + 60, y0 + 160, g, 180)
        light(v, px, y0 + 200, g + STOREY - 40, night)
        light(v, px, y1 - 90, g + STOREY - 40, night)
    node(v, cx, y0 + 120, g)


# ------------------------------------------------------------------ hotel: lobby, back room with the stairs, rooms upstairs
def hotel(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 640, cx + 640, iy0 + 420
    y1 = y0 + 960
    back = y1 - 300                                  # the wall behind the reception desk
    hole = (x0 + 300, y1 - 200, x0 + 760, y1 - 40)
    g, up = shell(v, x0, y0, x1, y1, 2, "office", night, inner=WOODWALL, floor_mat=WOODFLOOR, doors=2, stairs=hole, vent=("w", y0 + 330))
    top = g + STOREY - 16
    sign_front(v, "hotel", night, cx, y0 - 8, g + 180)
    # ---- the lobby
    v.box(cx - 150, back - 120, g, cx + 150, back - 84, g + 42, WOODWALL, detail=True, lm=16)
    prop(v, "breenchair", cx, back - 46, g, 270)
    prop(v, "monitor01a", cx + 80, back - 102, g + 42, 90)
    for side in (-1, 1):
        px = cx + side * 420
        prop(v, "furniturecouch001a", px, y0 + 200, g, 0 if side < 0 else 180)
        prop(v, "furnituretable002a", px - side * 90, y0 + 200, g, 0)
        prop(v, "furniture_lamp01a", cx + side * 590, y0 + 70, g)
        light(v, cx + side * 300, y0 + 220, top - 24, night, 300)
        node(v, cx + side * 250, y0 + 200, g)
    light(v, cx, back - 140, top - 24, night, 260)
    node(v, cx, y0 + 120, g)
    # ---- behind the lobby: a wooden wall with a door, and the stairs
    wall(v, x0 + WALL, back, x1 - WALL, back + WALL, g, top, {"sides": WOODWALL, "top": WOODWALL, "bottom": WOODWALL}, [door_hole(cx + 250, g)])
    door(v, cx + 250, back + 8, g)
    frame(v, cx + 226, cx + 274, back + 8, g)
    through(v, cx + 250, back + 8, g)
    stairs(v, hole[2], hole[0], hole[1], hole[3], g)          # climb westwards from just inside the door
    light(v, cx + 100, back + 100, top - 24, night)
    light(v, x0 + 150, y1 - 110, top - 24, night)
    node(v, cx + 250, back + 80, g)
    # ---- upstairs: a long hallway down the middle, three rooms each side
    utop = up + STOREY - 16
    hall0, hall1 = y0 + 390, y0 + 530
    inner_x0, inner_x1 = x0 + WALL, x1 - WALL
    step = (inner_x1 - inner_x0 - 180) // 3                  # the last 180 units on the west are the landing
    rooms = [(inner_x0 + 180 + i * step, inner_x0 + 180 + (i + 1) * step) for i in range(3)]
    mats = {"sides": WOODWALL, "top": WOODWALL, "bottom": WOODWALL}
    for south in (True, False):
        hy = hall0 if south else hall1
        wall(v, rooms[0][0], hy - 8, inner_x1, hy + 8, up, utop, mats, [door_hole((a + b) // 2, up) for a, b in rooms])
        for a, b in rooms:
            door(v, (a + b) // 2, hy, up)
            frame(v, (a + b) // 2 - 24, (a + b) // 2 + 24, hy, up)
            through(v, (a + b) // 2, hy, up)
        ya, yb = (y0 + WALL, hall0 - 8) if south else (hall1 + 8, y1 - 232)
        for a, _ in rooms:
            wall(v, a - 8, ya, a + 8, yb, up, utop, mats)
    wall(v, rooms[0][0] - 8, y1 - 248, inner_x1, y1 - 232, up, utop, mats)       # closes the north rooms off from the stairs
    node(v, x0 + 100, y1 - 120, up)
    node(v, x0 + 100, (hall0 + hall1) // 2 + 180, up)
    for i, (a, b) in enumerate(rooms):
        for south in (True, False):
            mid = (a + b) // 2
            ya, yb = (y0 + WALL, hall0 - 8) if south else (hall1 + 8, y1 - 248)
            trashed = i == 2 and not south
            far = ya + 50 if south else yb - 50
            if not trashed:
                prop(v, "furniturebed001a", a + 70, far, up, 0)
                prop(v, "furnituredrawer001a", b - 40, far, up, 180)
                prop(v, "furniture_lamp01a", b - 40, (ya + yb) // 2, up)
                light(v, mid, (ya + yb) // 2, utop - 24, night, 200)
            else:
                trash(v, rng, a, b, ya, yb, up)
                light(v, mid, (ya + yb) // 2, utop - 24, night, 60)          # one bad bulb
            node(v, mid, (ya + yb) // 2, up)
    for px in (x0 + 100, cx - 200, cx + 200, x1 - 100):
        light(v, px, (hall0 + hall1) // 2, utop - 24, night, 180)
        node(v, px, (hall0 + hall1) // 2, up)


def trash(v, rng, a, b, ya, yb, floor):
    """a room somebody has wrecked: the bed tipped, drawers thrown down, boards and rubble everywhere"""
    w, d = b - a, yb - ya
    prop(v, "furniturebed001a", a + w // 3, ya + d // 2, floor, 35, roll=90, lift=22)
    prop(v, "furnituredrawer001a", b - 60, yb - 60, floor, 200, pitch=90, lift=14)
    prop(v, "furniturechair001a", a + 60, ya + 60, floor, 70, roll=90, lift=10)
    prop(v, "furniture_lamp01a", a + w // 2, yb - 70, floor, 130, pitch=90, lift=9)
    prop(v, "monitor01a", b - 90, ya + 70, floor, 40, roll=60, lift=12, loose=True)
    for _ in range(7):
        prop(v, "wood_board04a", rng.randint(a + 40, b - 40), rng.randint(ya + 40, yb - 40), floor, rng.randint(0, 359), pitch=90, lift=2, loose=True)
    for _ in range(4):
        prop(v, "concrete_chunk04a", rng.randint(a + 40, b - 40), rng.randint(ya + 40, yb - 40), floor, rng.randint(0, 359), loose=True)
    for _ in range(5):                                       # stains on the floor and walls
        v.ent("infodecal", origin="%d %d %d" % (rng.randint(a + 30, b - 30), rng.randint(ya + 30, yb - 30), floor + 1),
              texture="decals/decalstain0%02da" % rng.randint(1, 3))


BUILDERS = {"mcpd": mcpd, "hospital": hospital, "bank": bank, "market": market, "hotdog": hotdog, "hotel": hotel}
