"""The buildings you can walk into: police station, hospital, bank, market, hot dog shop and hotel.

Each builder gets (vmf, random, middle x, the block's south edge, night). Buildings face south onto a
forecourt. Heights are floor to ceiling; upper floors are reached by real stairs.
"""
import math

import town
from vmf import sign

CURB = 8
WALL = 16
STOREY = 176            # floor to floor
DOOR_W, DOOR_H = 48, 108      # the size of the door model, so that a shut door fills its doorway

PLASTER = "tbmg/map/plaster"
WOODWALL = "wood/woodwall009a"
WOODFLOOR = "wood/woodfloor007a"
DUCT = "metal/metalwall048a"
FRONTS = {"haunted": "brick/brickwall003a", "mansion": "brick/brickwall001a", "police": "building_template/building_template007a", "white": "building_template/building_template004a",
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
    """a piece of furniture standing on the floor at height z.  The compiler will not take these models as part of the map, so
    they are props that stay put and are solid but do no physics (much lighter than a loose prop), and fade at a distance.
    `loose` ones can be pushed about."""
    at = "%d %d %d" % (x, y, z + (DROP[name] if lift is None else lift) + 1)
    model = "models/%s/%s.mdl" % (FOLDER.get(name, "props_c17"), name)
    if loose:
        v.ent("prop_physics", origin=at, angles="%d %d %d" % (pitch, yaw, roll), model=model, spawnflags=0, physdamagescale="0.0")
    else:
        v.ent("prop_dynamic", origin=at, angles="%d %d %d" % (pitch, yaw, roll), model=model, solid=6, fademindist=1800, fademaxdist=2400)


def light(v, x, y, z, night, amount=230):
    v.ent("light", origin="%d %d %d" % (x, y, z), _light="255 240 214 %d" % int(amount * 1.5), _quadratic_attn=1,
          _fifty_percent_distance=340, _zero_percent_distance=1200)


def node(v, x, y, z):
    v.ent("info_node", origin="%d %d %d" % (x, y, z + 8))


def wall(v, x0, y0, x1, y1, z0, z1, mats, holes=(), detail=True):
    """a thin wall (long along x or y) with openings [(from, to, bottom, top)] measured along it and in height"""
    along_x = (x1 - x0) >= (y1 - y0)
    a, b = (x0, x1) if along_x else (y0, y1)

    def piece(p, q, lo, hi):
        if q - p < 1 or hi - lo < 1:
            return
        r = (p, y0, lo, q, y1, hi) if along_x else (x0, p, lo, x1, q, hi)
        v.box(*r, mats, detail=detail, lm=16)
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
    return a, b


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


# where the stairs go down from the bank floor (the bank is at the middle of its block)
def bank_well(cx, iy0):
    y1 = iy0 + 420 + 800
    return (cx - 352, y1 - 168, cx + 48, y1 - 32)


def vault(v, night, x0, x1, y0, y1, g):
    """stairs down behind the counter to the vault, with a great round door that rolls aside"""
    hx0, hy0, hx1, hy1 = bank_well((x0 + x1) // 2, y0 - 420)
    floor, ceil = -240, -64
    concrete = "concrete/concretewall064a"
    n = 16
    for i in range(n):                                               # down westwards
        a, b = hx1 - (i + 1) * (hx1 - hx0) // n, hx1 - i * (hx1 - hx0) // n
        v.box(a, hy0, floor - 16, b, hy1, g - (i + 1) * (g - floor) // n, {"top": STONE, "sides": concrete}, detail=True, lm=16)
    v.box(hx0 - 4, hy0 - 4, g, hx1, hy0, g + 40, METAL, detail=True, lm=16)           # rails round the opening
    v.box(hx0 - 4, hy0, g, hx0, hy1, g + 40, METAL, detail=True, lm=16)
    v.box(x0, y0, floor - 16, x1, y1, floor, {"top": STONE, "sides": concrete}, detail=True, lm=32)
    for r in ((x0 - 16, y0, x0, y1), (x1, y0, x1 + 16, y1), (x0 - 16, y1, x1 + 16, y1 + 16)):
        v.box(r[0], r[1], floor - 16, r[2], r[3], ceil, concrete, detail=True, lm=32)
    # South wall of vault: split cleanly around the 56x52 Ventilation Shaft connecting to the bank road ditch!
    vx0, vx1, vz0, vz1 = 308, 364, -136, -84
    v.box(x0 - 16, y0 - 16, floor - 16, vx0, y0, ceil, concrete, detail=True, lm=32)
    v.box(vx1, y0 - 16, floor - 16, x1 + 16, y0, ceil, concrete, detail=True, lm=32)
    v.box(vx0, y0 - 16, floor - 16, vx1, y0, vz0, concrete, detail=True, lm=16)
    v.box(vx0, y0 - 16, vz1, vx1, y0, ceil, concrete, detail=True, lm=16)
    # Vent frame trim, steel service landing & climbable ladder down to the vault floor so players climb both ways!
    v.box(vx0, y0, vz0 - 6, vx1, y0 + 28, vz0, METAL, detail=True, lm=16)
    v.box(vx0 + 8, y0 + 28, floor, vx1 - 8, y0 + 32, vz0 + 4, "tools/toolsinvisibleladder", detail=False)
    for lx in (vx0 + 8, vx1 - 12):
        v.box(lx, y0 + 26, floor, lx + 4, y0 + 29, vz0 + 2, "metal/metalwall048a", detail=True, lm=32)
    for rz in range(floor + 14, vz0 - 4, 16):
        v.box(vx0 + 10, y0 + 26, rz, vx1 - 10, y0 + 29, rz + 3, "metal/metalwall048a", detail=True, lm=32)
    v.ent("prop_physics", origin="%d %d %d" % ((vx0 + vx1) // 2, y0 - 4, (vz0 + vz1) // 2), angles="0 90 0",
          model="models/props_junk/vent001.mdl", spawnflags=8, health=25)
    mid, wy, cz = x0 + 508, y0 + 350, floor + 84                      # the vault wall and its door
    for a, b, lo, hi in ((x0, mid - 76, floor, ceil), (mid + 76, x1, floor, ceil), (mid - 76, mid + 76, floor + 152, ceil)):
        v.box(a, wy, lo, b, wy + 32, hi, {"sides": METAL, "top": METAL, "bottom": METAL}, detail=True, lm=16)
    with v.group("func_door", targetname="tbmg_vault_door", movedir="0 0 0", speed=40, wait=-1, lip=0, spawnflags=0, dmg=0, forceclosed=1):
        ring = [(round(mid + 112 * math.cos(math.tau * i / 18)), round(cz + 112 * math.sin(math.tau * i / 18))) for i in range(18)]
        v.extrude(ring, wy + 33, wy + 57, METAL, along="y")
        for dx, dz in ((56, 4), (4, 56)):                              # the wheel
            v.box(mid - dx, wy + 57, cz - dz, mid + dx, wy + 63, cz + dz, "metal/metalwall048a")
        v.box(mid - 14, wy + 57, cz - 14, mid + 14, wy + 70, cz + 14, "metal/metalwall048a")
    with v.group("func_button", outputs=[("OnPressed", "tbmg_vault_door,Toggle,,0,-1")], targetname="tbmg_vault_button",
                 spawnflags=1025, wait=3, movedir="0 0 0", sounds=14):
        v.box(mid - 164, wy + 32, floor + 44, mid - 146, wy + 36, floor + 68, "tbmg/map/lamp_red")
    v.ent("info_target", targetname="tbmg_vault", origin="%d %d %d" % (mid, wy + 120, floor + 100), angles="0 0 0", spawnflags=1)
    for i in range(3):
        v.ent("ent_tbmg_cash_drop", origin="%d %d %d" % (mid - 120 + i * 100, y0 + 70, floor + 10), angles="0 0 0")
    for i in range(4):                                                # deposit boxes along the walls
        for x in (x0 + 4, x1 - 34):
            v.box(x, y0 + 30 + i * 76, floor, x + 30, y0 + 96 + i * 76, floor + 96, "metal/metalwall026a", detail=True, lm=16)
    for px, py in ((mid, y0 + 180), (mid, wy + 200), (x0 + 200, wy + 160), (x1 - 160, wy + 160)):
        light(v, px, py, ceil - 20, night, 170)
    chain = [v.node(hx1 + 50, (hy0 + hy1) // 2, g + 8)]
    chain += [v.node(hx1 - (hx1 - hx0) * i // 4, (hy0 + hy1) // 2, g - (g - floor) * i // 4 + 14) for i in (1, 2, 3)]
    chain += [v.node(hx0 - 60, (hy0 + hy1) // 2, floor + 8), v.node(hx0 - 60, hy0 - 90, floor + 8), v.node(mid, wy + 140, floor + 8),
              v.node(mid, y0 + 160, floor + 8)]
    for p, q in zip(chain, chain[1:]):
        v.link(p, q)
    return chain[0]


def shell(v, x0, y0, x1, y1, floors, style, night, inner=PLASTER, floor_mat=TILE, doors=1, stairs=None, vent=None, awning=True,
          glass=True, back_door=None):
    """outer walls, floors and roof; glass along the front; `doors` front doors in the middle.
    stairs = (x0, y0, x1, y1) opening in every upper floor. Returns the floor heights."""
    v.walls.append((x0, y0, x1, y1))
    ext = FRONTS[style]
    cx = (x0 + x1) // 2
    levels = [CURB + 2 + i * STOREY for i in range(floors)]
    v.carve(x0 + WALL, y0 + WALL, CURB, x1 - WALL, y1 - WALL, CURB + 2, {"top": floor_mat}, detail=True, lm=16)
    for i, floor in enumerate(levels):
        base = CURB if i == 0 else floor - 16
        top = floor + STOREY - 16
        front_doors = [door_hole(cx + (k - (doors - 1) / 2) * DOOR_W, floor) for k in range(doors)] if i == 0 else []
        front_doors = [(int(a), int(b), c, d) for a, b, c, d in front_doors]
        windows = window_holes(x0, x1, floor, skip=[(a - 40, b + 40) for a, b, _, _ in front_doors])
        wall(v, x0, y0, x1, y0 + WALL, base, top, {"front": ext, "back": inner, "left": ext, "right": ext, "top": inner, "bottom": inner},
             front_doors + windows)
        if glass:
            glaze(v, windows, y0)
        back_holes = []
        if i == 0 and back_door:
            bx, bname = back_door
            back_holes = [(int(bx - DOOR_W // 2), int(bx + DOOR_W // 2), floor, floor + DOOR_H)]
        wall(v, x0, y1 - WALL, x1, y1, (-40 if (i == 0 and not back_holes) else base), top, {"back": ext, "front": inner, "left": ext, "right": ext, "top": inner, "bottom": inner}, back_holes, detail=bool(back_holes))
        if back_holes:
            bx, bname = back_door
            door(v, bx, y1 - WALL // 2, floor, name=bname)
            frame(v, bx - DOOR_W // 2, bx + DOOR_W // 2, y1 - WALL // 2, floor)
            through(v, bx, y1 - WALL // 2, floor)
        west, east = [], []
        if i == 0 and vent:
            (west if vent[0] == "w" else east).append((vent[1] - 20, vent[1] + 20, floor, floor + 40))
        wall(v, x0, y0 + WALL, x0 + WALL, y1 - WALL, (-40 if (i == 0 and not west) else base), top, {"left": ext, "right": inner, "front": inner, "back": inner, "top": inner, "bottom": inner}, west, detail=bool(west))
        wall(v, x1 - WALL, y0 + WALL, x1, y1 - WALL, (-40 if (i == 0 and not east) else base), top, {"right": ext, "left": inner, "front": inner, "back": inner, "top": inner, "bottom": inner}, east, detail=bool(east))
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
    # dynamic occluders inside solid outer walls (back wall + any side wall without a vent)
    with v.group("func_occluder", StartActive=1):
        if not back_door:
            v.box(x0 + 4, y1 - WALL + 2, CURB + 2, x1 - 4, y1 - 2, roof - 4, "tools/toolsoccluder")
        if not vent or vent[0] != "w":
            v.box(x0 + 2, y0 + WALL + 4, CURB + 2, x0 + WALL - 2, y1 - WALL - 4, roof - 4, "tools/toolsoccluder")
        if not vent or vent[0] != "e":
            v.box(x1 - WALL + 2, y0 + WALL + 4, CURB + 2, x1 - 2, y1 - WALL - 4, roof - 4, "tools/toolsoccluder")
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
    end = v.node(x1 + step, mid, floor + rise + 8)
    v.link(last, end)
    first = end - 4
    n = rise // 11 + 1
    for i in range(n):
        a = x0 + (x1 - x0) * i // n
        b = x0 + (x1 - x0) * (i + 1) // n
        v.box(min(a, b), y0, floor, max(a, b), y1, floor + rise * (i + 1) // n, {"top": WOODFLOOR, "sides": WOODWALL}, detail=True, lm=16)
    return first, end


STAIR_LONG, STAIR_WIDE = 200, 152          # the floor space a doubling-back staircase takes


def stair_box(x_open, y0, way):
    """the opening in the floor above: x_open = the open end, way = +1 if the stairs go east from it, -1 west"""
    a, b = sorted((x_open, x_open + way * STAIR_LONG))
    return (a, y0, b, y0 + STAIR_WIDE)


def switchback(v, x_open, y0, way, floor, rise=STOREY):
    """up half way along one side, round on a landing and back along the other.  Thin steps, so the next
    storey's stairs can stand right above and the space underneath is free.  Returns (bottom node, top node)."""
    run, lane, half = 128, 72, rise // 2
    wood = {"top": WOODFLOOR, "sides": WOODWALL, "bottom": WOODWALL}
    back = y0 + STAIR_WIDE - lane
    for i in range(8):
        a, b = sorted((x_open + way * run * i // 8, x_open + way * run * (i + 1) // 8))
        z = floor + half * (i + 1) // 8
        v.box(a, y0, z - 16, b, y0 + lane, z, wood, detail=True, lm=16)
        a, b = sorted((x_open + way * (run - run * i // 8), x_open + way * (run - run * (i + 1) // 8)))
        z = floor + half + (rise - half) * (i + 1) // 8
        v.box(a, back, z - 16, b, back + lane, z, wood, detail=True, lm=16)
    a, b = sorted((x_open + way * run, x_open + way * STAIR_LONG))
    v.box(a, y0, floor + half - 16, b, y0 + STAIR_WIDE, floor + half, wood, detail=True, lm=16)
    ya, yb = y0 + lane // 2, back + lane // 2
    points = [(x_open - way * 44, ya, floor), (x_open + way * 64, ya, floor + half // 2 + 4), (x_open + way * 164, ya, floor + half),
              (x_open + way * 164, yb, floor + half), (x_open + way * 64, yb, floor + half + half // 2 + 4), (x_open - way * 44, yb, floor + rise)]
    chain = [v.node(x, y, z + 8) for x, y, z in points]
    for p, q in zip(chain, chain[1:]):
        v.link(p, q)
    return chain[0], chain[-1]


def bed(v, x, y, floor, along_x=False):
    """a bed that is part of the map: the mattress and the pillow"""
    w, d = (84, 40) if along_x else (40, 84)
    v.box(x - w // 2, y - d // 2, floor, x + w // 2, y + d // 2, floor + 20, "tbmg/map/curtain", detail=True, lm=16)
    px, py = (x - w // 2 + 4, y - d // 2 + 6) if along_x else (x - w // 2 + 6, y + d // 2 - 24)
    v.box(px, py, floor + 20, px + (18 if along_x else w - 12), py + (d - 12 if along_x else 18), floor + 26, "tbmg/map/trim", detail=True, lm=16)


def shelves(v, x0, y0, x1, y1, floor, levels=3):
    """shop shelving that is part of the map: a back board and shelves out both sides of it"""
    mid = (y0 + y1) // 2
    v.box(x0, mid - 3, floor, x1, mid + 3, floor + 26 * levels, "tbmg/map/trim", detail=True, lm=16)
    for i in range(levels):
        z = floor + 6 + 26 * i
        v.box(x0, y0, z, x1, y1, z + 4, "metal/metalwall048a", detail=True, lm=16)
        v.box(x0 + 8, y0 + 3, z + 4, x1 - 8, y1 - 3, z + 14, "tbmg/map/hay" if i % 2 else "tbmg/map/curb", detail=True, lm=32)


def hang(v, name, x0, x1, y0, floor):
    """curtains on every front window of a storey"""
    for i, (a, b, lo, hi) in enumerate(window_holes(x0, x1, floor)):
        town.curtains(v, "%s_%d" % (name, i), a, b, y0 + WALL, lo, hi)


def sign_front(v, key, night, x, y, z):
    sign(v, key, night, x, y, z, "s", width=256)


def cells(v, night, x0, x1, y0, y1, floor, prefix="tbmg_cell"):
    """solid holding cells: a heavy door that slides sideways, worked only by the button outside it,
    with a little window; inside a bunk, a toilet and a mirror that shows nothing"""
    top = floor + STOREY - 16
    wide = (x1 - x0) // 3
    solid = {"sides": "concrete/concretewall064a", "top": "concrete/concretewall064a", "bottom": "concrete/concretewall064a"}
    for i in range(3):
        a, b = x0 + i * wide, x0 + (i + 1) * wide
        mid = a + 62
        v.box(a, y0, floor, a + 12, y1, top, solid, detail=True, lm=16)                                  # the wall beside it
        for p, q, lo, hi in ((a + 12, mid - 32, floor, top), (mid + 32, b, floor, top), (mid - 32, mid + 32, floor + 112, top)):
            if q > p:
                v.box(p, y0, lo, q, y0 + 12, hi, solid, detail=True, lm=16)
        name = "%s_%d" % (prefix, i)
        with v.group("func_door", targetname=name, movedir="0 0 0", speed=70, wait=-1, lip=4, spawnflags=0, dmg=0, forceclosed=0):
            y = y0 - 8
            for p, q, lo, hi in ((mid - 36, mid + 36, floor, floor + 72), (mid - 36, mid + 36, floor + 92, floor + 116),
                                 (mid - 36, mid - 16, floor + 72, floor + 92), (mid + 16, mid + 36, floor + 72, floor + 92)):
                v.box(p, y, lo, q, y + 8, hi, METAL)
            v.box(mid - 16, y + 3, floor + 72, mid + 16, y + 5, floor + 92, GLASS)
        with v.group("func_button", outputs=[("OnPressed", "%s,Toggle,,0,-1" % name)], targetname=name + "_button", spawnflags=1025,
                     wait=1, movedir="0 0 0", sounds=3):
            v.box(mid - 56, y0 - 4, floor + 50, mid - 46, y0, floor + 64, "tbmg/map/lamp_red")
        v.box(b - 72, y1 - 44, floor, b - 4, y1, floor + 20, "concrete/concretefloor027a", detail=True, lm=16)     # bunk
        # the toilet, part of the map: its foot, bowl and tank against the back wall
        tx = a + 40
        v.box(tx - 6, y1 - 24, floor, tx + 6, y1 - 10, floor + 12, "tbmg/map/trim", detail=True, lm=8)
        for r in ((tx - 10, y1 - 32, tx + 10, y1 - 28), (tx - 10, y1 - 14, tx + 10, y1 - 10), (tx - 10, y1 - 28, tx - 6, y1 - 14),
                  (tx + 6, y1 - 28, tx + 10, y1 - 14)):
            v.box(r[0], r[1], floor + 12, r[2], r[3], floor + 18, "tbmg/map/trim", detail=True, lm=8)
        v.box(tx - 11, y1 - 10, floor + 12, tx + 11, y1, floor + 34, "tbmg/map/trim", detail=True, lm=8)
        v.box(tx - 14, y1 - 2, floor + 46, tx + 14, y1, floor + 82, "tbmg/map/deadmirror", detail=True, lm=8)    # a mirror, dead
        light(v, a + wide // 2, (y0 + y1) // 2, top - 24, night, 130)
    v.box(x1 - 4, y0, floor, x1, y1, top, solid, detail=True, lm=16)


# ------------------------------------------------------------------ police station: lobby, cells, offices upstairs
def mcpd(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 560, cx + 560, iy0 + 420
    y1 = y0 + 860
    up_at = (x0 + 330, y1 - 192, -1)
    g, up = shell(v, x0, y0, x1, y1, 2, "police", night, stairs=stair_box(*up_at), vent=("w", y0 + 300))
    sign(v, "police", night, cx, y0 - 8, g + 180, "s", width=448)
    switchback(v, up_at[0], up_at[1], up_at[2], g)
    # front desk
    v.box(cx - 120, y0 + 250, g, cx + 120, y0 + 286, g + 40, WOODWALL, detail=True, lm=16)
    v.ent("ent_mcpd_terminal", origin="%d %d %d" % (cx + 200, y0 + 300, g + 2), angles="0 270 0")
    cells(v, night, cx + 20, x1 - WALL, y1 - 250, y1 - WALL, g)
    v.ent("ent_mcpd_food", origin="%d %d %d" % (cx - 80, y1 - 120, g + 12), angles="0 0 0")
    # upstairs: the offices
    for i in range(3):
        px = x0 + 180 + i * 300
        v.box(px - 40, y0 + 200, up, px + 40, y0 + 236, up + 34, WOODWALL, detail=True, lm=16)
    for px, py, pz in ((cx - 250, y0 + 200, g), (cx + 250, y0 + 200, g), (cx + 200, y1 - 360, g), (x0 + 250, y1 - 260, g),
                       (cx - 250, y0 + 250, up), (cx + 250, y0 + 500, up)):
        light(v, px, py, pz + STOREY - 40, night)
    for px, py in ((cx, y0 + 120), (cx - 300, y0 + 400), (cx + 300, y0 + 400), (cx + 180, y1 - 340)):
        node(v, px, py, g)
        node(v, px + 56, py + 56, up)


def hospital_bed(v, x, y, floor, along_x=False):
    """a realistic hospital bed: steel frame, white mattress, headrest/pillow, and side rails"""
    w, d = (88, 42) if along_x else (42, 88)
    v.box(x - w // 2, y - d // 2, floor, x + w // 2, y + d // 2, floor + 14, METAL, detail=True, lm=16)
    v.box(x - w // 2 + 2, y - d // 2 + 2, floor + 14, x + w // 2 - 2, y + d // 2 - 2, floor + 24, "tbmg/map/trim", detail=True, lm=16)
    # headboard and white pillow
    if along_x:
        v.box(x - w // 2, y - d // 2, floor + 14, x - w // 2 + 4, y + d // 2, floor + 42, METAL, detail=True, lm=16)
        v.box(x - w // 2 + 6, y - d // 2 + 6, floor + 24, x - w // 2 + 22, y + d // 2 - 6, floor + 30, "tbmg/map/floor_light", detail=True, lm=16)
        v.box(x - w // 2 + 18, y - d // 2, floor + 24, x + w // 2 - 14, y - d // 2 + 2, floor + 34, METAL, detail=True, lm=16)
        v.box(x - w // 2 + 18, y + d // 2 - 2, floor + 24, x + w // 2 - 14, y + d // 2, floor + 34, METAL, detail=True, lm=16)
    else:
        v.box(x - w // 2, y + d // 2 - 4, floor + 14, x + w // 2, y + d // 2, floor + 42, METAL, detail=True, lm=16)
        v.box(x - w // 2 + 6, y + d // 2 - 22, floor + 24, x + w // 2 - 6, y + d // 2 - 6, floor + 30, "tbmg/map/floor_light", detail=True, lm=16)
        v.box(x - w // 2, y - d // 2 + 14, floor + 24, x - w // 2 + 2, y + d // 2 - 18, floor + 34, METAL, detail=True, lm=16)
        v.box(x + w // 2 - 2, y - d // 2 + 14, floor + 24, x + w // 2, y + d // 2 - 18, floor + 34, METAL, detail=True, lm=16)


# ------------------------------------------------------------------ hospital: reception, exam & surgery room, private patient rooms upstairs
def hospital(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 560, cx + 560, iy0 + 420
    y1 = y0 + 860
    up_at = (x0 + 330, y1 - 192, -1)
    g, up = shell(v, x0, y0, x1, y1, 2, "white", night, doors=2, stairs=stair_box(*up_at))
    gtop, utop = g + STOREY - 16, up + STOREY - 16
    sign_front(v, "hospital", night, cx, y0 - 8, g + 180)
    hang(v, "tbmg_curtain_hospital", x0, x1, y0, up)
    switchback(v, up_at[0], up_at[1], up_at[2], g)
    pmats = {"sides": PLASTER, "top": PLASTER, "bottom": PLASTER}

    # ---- ground floor lobby: reception desk with computer, waiting bench, health/suit chargers
    v.box(x0 + 80, y0 + 210, g, x0 + 320, y0 + 246, g + 40, "tbmg/map/curb", detail=True, lm=16)
    v.box(x0 + 180, y0 + 218, g + 40, x0 + 210, y0 + 224, g + 60, METAL, detail=True, lm=8)
    v.box(x0 + 182, y0 + 224, g + 42, x0 + 208, y0 + 226, g + 58, "tbmg/map/screen", detail=True, lm=8)
    v.box(x1 - 68, y0 + 140, g, x1 - 32, y0 + 320, g + 18, "tbmg/map/curtain", detail=True, lm=16)    # waiting bench
    for i in range(2):
        v.ent("item_healthcharger", origin="%d %d %d" % (x1 - WALL - 1, y0 + 190 + i * 100, g + 52), angles="0 180 0")
    v.ent("item_suitcharger", origin="%d %d %d" % (x1 - WALL - 1, y0 + 390, g + 52), angles="0 180 0")
    v.ent("ent_tbmg_stretcher", origin="%d %d %d" % (cx - 40, y0 + 340, g + 2), angles="0 0 0")

    # ---- ground floor: private Exam Room (north-center) & dedicated Surgery / Operating Room (north-east)
    split_y = y0 + 440
    exam_x0, surg_x0 = cx - 200, cx + 80
    # wall dividing lobby from exam + surgery rooms (with observation glass into surgery)
    wall(v, exam_x0, split_y - 8, surg_x0, split_y + 8, g, gtop, pmats, [door_hole(cx - 60, g)])
    door(v, cx - 60, split_y, g)
    frame(v, cx - 84, cx - 36, split_y, g)
    through(v, cx - 60, split_y, g)
    wall(v, surg_x0, split_y - 8, x1 - WALL, split_y + 8, g, gtop, pmats,
         [door_hole(surg_x0 + 96, g), (surg_x0 + 190, x1 - WALL - 44, g + 44, g + 108)])
    v.box(surg_x0 + 190, split_y - 2, g + 44, x1 - WALL - 44, split_y + 2, g + 108, GLASS, detail=True, lm=16)
    door(v, surg_x0 + 96, split_y, g)
    frame(v, surg_x0 + 72, surg_x0 + 120, split_y, g)
    through(v, surg_x0 + 96, split_y, g)
    wall(v, exam_x0 - 8, split_y, exam_x0 + 8, y1 - WALL, g, gtop, pmats)
    wall(v, surg_x0 - 8, split_y, surg_x0 + 8, y1 - WALL, g, gtop, pmats)

    # Exam Room furnishing
    hospital_bed(v, cx - 60, y1 - 84, g, along_x=False)
    v.box(exam_x0 + 24, y1 - 80, g, exam_x0 + 56, y1 - 44, g + 30, "tbmg/map/trim", detail=True, lm=16)
    light(v, cx - 60, (split_y + y1) // 2, gtop - 24, night, 240)
    node(v, cx - 60, (split_y + y1) // 2, g)

    # Surgery / Operating Room: sterile tile, operating table, overhead surgical lamp rig, heart monitor, instrument cart
    sx, sy = (surg_x0 + x1 - WALL) // 2, (split_y + y1 - WALL) // 2
    v.box(sx - 20, sy - 14, g, sx + 20, sy + 14, g + 26, METAL, detail=True, lm=16)                   # hydraulic pedestal
    v.box(sx - 50, sy - 20, g + 26, sx + 50, sy + 20, g + 34, "tbmg/map/curb", detail=True, lm=16)    # operating table pad
    v.box(sx - 44, sy - 16, g + 34, sx + 44, sy + 16, g + 37, "tbmg/map/trim", detail=True, lm=16)    # sterile surgical drape
    # overhead circular surgical light fixture + bright white surgical spotlight
    v.column(sx, sy, 4, gtop - 42, gtop, METAL, sides=8, detail=True)
    v.column(sx, sy, 28, gtop - 50, gtop - 42, METAL, sides=10, detail=True)
    v.column(sx, sy, 22, gtop - 53, gtop - 50, "tbmg/map/trim", sides=10, detail=True)
    v.ent("light_spot", origin="%d %d %d" % (sx, sy, gtop - 56), angles="-90 0 0", pitch=-90, _cone=60, _inner_cone=32,
          _exponent=1, _light="236 248 255 560", _quadratic_attn=1, _fifty_percent_distance=160, _zero_percent_distance=520)
    v.ent("light", origin="%d %d %d" % (sx, sy, gtop - 24), _light="226 242 255 240", _quadratic_attn=1,
          _fifty_percent_distance=200, _zero_percent_distance=600)
    # stainless instrument tray + wall supply cabinet + heart monitor
    v.box(sx - 44, sy + 52, g, sx + 12, sy + 76, g + 34, METAL, detail=True, lm=16)
    v.box(x1 - WALL - 28, sy - 70, g, x1 - WALL, sy + 70, g + 78, "tbmg/map/trim", detail=True, lm=16)
    v.ent("ent_tbmg_heartmonitor", origin="%d %d %d" % (sx + 74, sy + 30, g + 2), angles="0 220 0")
    node(v, sx, sy - 64, g)

    # ground floor lobby lights & nodes
    for px in (cx - 260, cx + 220):
        light(v, px, y0 + 220, gtop - 32, night, 280)
    for px, py in ((cx, y0 + 130), (cx - 260, y0 + 360), (cx + 180, y0 + 360)):
        node(v, px, py, g)

    # ---- upstairs: central hallway with 6 walled private patient rooms (3 south, 3 north)
    hall0, hall1 = y0 + 360, y0 + 490
    rx0, rx1 = x0 + 360, x1 - WALL
    step = (rx1 - rx0) // 3
    rooms = [(rx0 + i * step, rx0 + (i + 1) * step) for i in range(3)]
    for south in (True, False):
        hy = hall0 if south else hall1
        wall(v, rx0, hy - 8, rx1, hy + 8, up, utop, pmats, [door_hole((a + b) // 2, up) for a, b in rooms])
        for a, b in rooms:
            mid = (a + b) // 2
            door(v, mid, hy, up)
            frame(v, mid - 24, mid + 24, hy, up)
            through(v, mid, hy, up)
        ya, yb = (y0 + WALL, hall0 - 8) if south else (hall1 + 8, y1 - WALL)
        for a, _ in rooms:
            wall(v, a - 8, ya, a + 8, yb, up, utop, pmats)
    for i, (a, b) in enumerate(rooms):
        for south in (True, False):
            mid = (a + b) // 2
            ya, yb = (y0 + WALL, hall0 - 8) if south else (hall1 + 8, y1 - WALL)
            by = ya + 62 if south else yb - 62
            hospital_bed(v, mid - 24, by, up, along_x=True)
            v.box(b - 48, by - 18, up, b - 18, by + 18, up + 28, "tbmg/map/trim", detail=True, lm=16)    # bedside table
            if i == 0 and not south:
                v.ent("ent_tbmg_heartmonitor", origin="%d %d %d" % (b - 46, by - 46, up + 2), angles="0 180 0")
            light(v, mid, (ya + yb) // 2, utop - 24, night, 220)
            node(v, mid, (ya + yb) // 2, up)
    for px in (x0 + 180, cx - 80, cx + 220, x1 - 120):
        light(v, px, (hall0 + hall1) // 2, utop - 24, night, 200)
        node(v, px, (hall0 + hall1) // 2, up)
    node(v, x0 + 120, y0 + 240, up)


# ------------------------------------------------------------------ bank: counter, cash machines, vault
def bank(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 480, cx + 480, iy0 + 420
    y1 = y0 + 800
    g, = shell(v, x0, y0, x1, y1, 1, "stone", night, floor_mat=STONE, doors=2, vent=("e", y0 + 520), back_door=(cx, "tbmg_bank_back_door"))
    sign_front(v, "bank", night, cx, y0 - 8, g + 180)
    # Keycard reader wall markers on outside & inside of the locked Bank Back Door
    v.ent("info_target", targetname="tbmg_bank_back_reader_out", origin="%d %d %d" % (cx + 38, y1 + 1, g + 50), angles="0 90 0", spawnflags=1)
    v.ent("info_target", targetname="tbmg_bank_back_reader_in",  origin="%d %d %d" % (cx + 38, y1 - WALL - 1, g + 50), angles="0 270 0", spawnflags=1)
    cy = y0 + 430
    wall(v, x0 + WALL, cy, x1 - WALL, cy + 24, g, g + STOREY - 16, {"sides": WOODWALL, "top": WOODWALL, "bottom": WOODWALL},
         [(cx - 240, cx - 120, g + 44, g + 100), (cx - 60, cx + 60, g + 44, g + 100), (cx + 120, cx + 240, g + 44, g + 100),
          (x1 - 138, x1 - 90, g, g + DOOR_H)])
    door(v, x1 - 114, cy + 12, g, name="tbmg_bank_staff_door")
    v.ent("info_target", targetname="tbmg_bank_staff_reader", origin="%d %d %d" % (x1 - 150, cy - 1, g + 50), angles="0 270 0", spawnflags=1)
    frame(v, x1 - 138, x1 - 90, cy + 12, g)
    far = through(v, x1 - 114, cy + 12, g)[1]
    for i in range(3):
        v.ent("ent_tbmg_atm", origin="%d %d %d" % (x0 + 40, y0 + 90 + i * 100, g + 2), angles="0 0 0")
    # the way down to the vault, and the cash machines
    down = vault(v, night, x0, x1, y0, y1, g)
    behind = v.node(cx + 100, cy + 110, g + 8)                   # join the counter door to the stairs down
    v.link(far, behind)
    v.link(behind, down)
    for x in (x0 + 90, x1 - 90):
        v.ent("ent_tbmg_atm", origin="%d %d %d" % (x, y0 - 22, CURB + 2), angles="0 270 0")
    for px, py in ((cx - 200, y0 + 200), (cx + 200, y0 + 200), (cx, y1 - 300), (x0 + 160, y1 - 240)):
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
        for a in (x0 + 140, cx + 80):
            shelves(v, a, y0 + 278 + row * 130, a + 240, y0 + 322 + row * 130, g)
    v.box(x0 + 60, y0 + 100, g, x0 + 240, y0 + 136, g + 40, WOODWALL, detail=True, lm=16)
    for px in (cx - 220, cx + 220):
        light(v, px, y0 + 160, g + STOREY - 40, night, 300)
        light(v, px, y1 - 140, g + STOREY - 40, night, 300)
        node(v, px, y0 + 180, g)


# ------------------------------------------------------------------ hot dog stand: moved into Town Square at spawn
def hotdog(v, rng, cx, iy0, night, y=None):
    y = iy0 + 520 if y is None else y
    red, white = "tbmg/map/barn", "tbmg/map/trim"
    v.box(cx - 40, y, CURB, cx + 40, y + 36, CURB + 96, red, detail=True, lm=16)                        # the machine
    v.box(cx - 46, y - 14, CURB + 96, cx + 46, y + 40, CURB + 104, white, detail=True, lm=16)           # its little roof
    v.box(cx - 30, y - 16, CURB + 36, cx + 30, y, CURB + 40, "metal/metalwall048a", detail=True, lm=16)  # the tray
    sign(v, "hotdog", night, cx, y - 14, CURB + 104, "s", width=128)
    with v.group("func_button", targetname="tbmg_hotdog_button", spawnflags=1025, wait=1, movedir="0 0 0", health=0, sounds=0):
        v.box(cx + 14, y - 4, CURB + 58, cx + 30, y, CURB + 74, "tbmg/map/lamp_red")
    v.ent("info_target", targetname="tbmg_hotdog_tray", origin="%d %d %d" % (cx - 6, y - 8, CURB + 46), angles="0 0 0", spawnflags=1)
    if night:
        light(v, cx, y - 60, CURB + 130, night, 160)
    node(v, cx, y - 90, CURB)


# ------------------------------------------------------------------ hotel: lobby, back room with the stairs, rooms upstairs
def hotel(v, rng, cx, iy0, night):
    x0, x1, y0 = cx - 640, cx + 640, iy0 + 420
    y1 = y0 + 960
    back = y1 - 300                                  # the wall behind the reception desk
    up_at = (x0 + 560, y1 - 192, 1)                      # up from the west end of the stairs, out again westwards upstairs
    g, up = shell(v, x0, y0, x1, y1, 2, "office", night, inner=WOODWALL, floor_mat=WOODFLOOR, doors=2, stairs=stair_box(*up_at), vent=("w", y0 + 330))
    top = g + STOREY - 16
    sign_front(v, "hotel", night, cx, y0 - 8, g + 180)
    hang(v, "tbmg_curtain_hotel", x0, x1, y0, up)
    # ---- the lobby
    v.box(cx - 150, back - 120, g, cx + 150, back - 84, g + 42, WOODWALL, detail=True, lm=16)
    for side in (-1, 1):
        light(v, cx + side * 300, y0 + 220, top - 24, night, 300)
        node(v, cx + side * 250, y0 + 200, g)
    light(v, cx, back - 140, top - 24, night, 260)
    node(v, cx, y0 + 120, g)
    # ---- behind the lobby: a wooden wall with a door, and the stairs
    wall(v, x0 + WALL, back, x1 - WALL, back + WALL, g, top, {"sides": WOODWALL, "top": WOODWALL, "bottom": WOODWALL}, [door_hole(cx + 250, g)])
    door(v, cx + 250, back + 8, g)
    frame(v, cx + 226, cx + 274, back + 8, g)
    through(v, cx + 250, back + 8, g)
    foot = switchback(v, up_at[0], up_at[1], up_at[2], g)[0]
    lane = up_at[1] - 40                                     # walk past in front of the stairs to their open end
    by_door, at_end = v.node(cx + 250, lane, g + 8), v.node(up_at[0] - 50, lane, g + 8)
    v.link(by_door, at_end)
    v.link(at_end, foot)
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
                bed(v, a + 70, far, up, along_x=True)
                light(v, mid, (ya + yb) // 2, utop - 24, night, 200)
            else:
                trash(v, rng, a, b, ya, yb, up)
                light(v, mid, (ya + yb) // 2, utop - 24, night, 60)          # one bad bulb
            node(v, mid, (ya + yb) // 2, up)
    for px in (x0 + 100, cx - 200, cx + 200, x1 - 100):
        light(v, px, (hall0 + hall1) // 2, utop - 24, night, 180)
        node(v, px, (hall0 + hall1) // 2, up)


def trash(v, rng, a, b, ya, yb, floor):
    """a room somebody has wrecked: the bed shoved across the middle, boards down and stains everywhere"""
    w, d = b - a, yb - ya
    bed(v, a + w // 3, ya + d // 2, floor, along_x=True)
    for _ in range(4):
        x, y = rng.randint(a + 50, b - 90), rng.randint(ya + 40, yb - 50)
        v.box(x, y, floor, x + rng.randint(40, 70), y + 10, floor + 3, WOODWALL, detail=True, lm=32)
    for _ in range(5):                                       # stains on the floor and walls
        v.ent("infodecal", origin="%d %d %d" % (rng.randint(a + 30, b - 30), rng.randint(ya + 30, yb - 30), floor + 1),
              texture="decals/decalstain0%02da" % rng.randint(1, 3))


BUILDERS = {"hospital": hospital, "bank": bank, "market": market, "hotdog": hotdog, "hotel": hotel}
