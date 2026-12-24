"""The rich family's house: three storeys of red brick with white trim and green shutters, a porch with
columns, two chimneys, a tall concrete wall topped with spikes all round, and two iron gates."""
import math

import interiors
import town
from interiors import PLASTER, STOREY, WOODFLOOR, WOODWALL, bed, light, shell, stair_box, switchback
from vmf import board

CURB = 8
FENCE, THICK = 240, 16                 # how tall the wall stands, and how thick
CONCRETE, IRON = "concrete/concretewall064a", "metal/metalwall048a"
BRICK = "brick/brickwall001a"
TRIM, SHUTTER = "tbmg/map/trim", "tbmg/map/shutter"
LEVER_MODEL = "models/tbmg/props/gate_lever.mdl"


def _fitted_railing(v, along_x, mid, p, q, z):
    """place iron fence sections strictly inside [p, q] so they never clip into gate pillars or openings"""
    length = q - p
    if length < 32:
        return
    half = 130                                           # models/props_c17/fence03a.mdl is ~260 units wide
    if length >= half * 2:
        n = max(1, int(math.ceil(length / 260.0)))
        lo, hi = p + half, q - half
        for i in range(n):
            t = (lo + hi) / 2.0 if n == 1 else lo + (hi - lo) * i / (n - 1)
            x, y = (t, mid) if along_x else (mid, t)
            v.ent("prop_static", origin="%d %d %d" % (round(x), round(y), z + 54),
                  angles="0 %d 0" % (90 if along_x else 0), model="models/props_c17/fence03a.mdl",
                  solid=6, skin=0, fademindist=3600, fademaxdist=4600)
    else:
        for t in range(int(p) + 12, int(q) - 8, 22):
            r = (t - 2, mid - 2, t + 2, mid + 2) if along_x else (mid - 2, t - 2, mid + 2, t + 2)
            v.box(r[0], r[1], z, r[2], r[3], z + 108, IRON, detail=True)


def fence_run(v, along_x, at, a, b, gap=None, gaps=None):
    """one side of the wall, with openings (`gap` = (from, to) gets gate pillars; `gaps` = list of openings)"""
    low = 128
    cuts = list(gaps or [])
    if gap:
        cuts.append((gap[0] - 40, gap[1] + 40))           # stop wall and railing cleanly at outer pillar faces
    cuts.sort()
    spans, cur = [], a
    for p, q in cuts:
        if p > cur:
            spans.append((cur, p))
        cur = max(cur, q)
    if cur < b:
        spans.append((cur, b))
    for p, q in spans:
        r = (p, at, q, at + THICK) if along_x else (at, p, at + THICK, q)
        v.box(r[0], r[1], CURB, r[2], r[3], CURB + low, CONCRETE, detail=True, lm=48)
        mid = at + THICK // 2
        _fitted_railing(v, along_x, mid, p, q, CURB + low)
    if gap:
        for end in (gap[0] - 40, gap[1]):                 # stout pillars either side of the gate
            r = (end, at - 12, end + 40, at + THICK + 12)
            v.box(r[0], r[1], CURB, r[2], r[3], CURB + FENCE + 24, CONCRETE, detail=True)


def leaf(v, name, hinge_x, y, width, way, reverse):
    """half a gate: iron bars hung on a hinge. `way` is +1 if it lies east of its hinge. NPCs and players
    swing it open (the trigger does that), and it shuts itself behind them."""
    x0, x1 = sorted((hinge_x + way * 1, hinge_x + way * width))
    with v.group("func_door_rotating", targetname=name, angles="0 0 0", distance=92, speed=110, wait=-1,
                 spawnflags=2 if reverse else 0, noise1="doors/door_metal_gate_move1.wav", noise2="doors/door_metal_gate_close1.wav",
                 dmg=0, forceclosed=0, disableshadows=1):
        v.box(hinge_x - 4, y - 4, CURB + 4, hinge_x + 4, y + 4, CURB + 12, "tools/toolsorigin")
        for z in (CURB + 10, CURB + 60, CURB + 190):
            v.box(x0, y - 3, z, x1, y + 3, z + 8, IRON)
        for x in range(int(x0), int(x1) - 3, 22):
            v.box(x, y - 2, CURB + 6, x + 4, y + 2, CURB + 214, IRON)


def gate_lever(v, gate_name, idx, x, y, z, yaw, post=False):
    """manual gate control lever: DOWN (+45 pitch) = CLOSED, UP (-45 pitch) = OPEN.
    `yaw` is the outward normal direction the lever handle protrudes toward (0=+X, 90=+Y, 180=-X, 270=-Y)."""
    face = {0: "e", 90: "n", 180: "w", 270: "s"}[yaw % 360]
    dx, dy = {0: (1, 0), 90: (0, 1), 180: (-1, 0), 270: (0, -1)}[yaw % 360]
    if post:
        # steel control pedestal bolted to the ground, backing the lever box
        bx, by = x - dx * 6, y - dy * 6
        v.box(bx - 5, by - 5, CURB, bx + 5, by + 5, z + 14, IRON, detail=True, lm=16)
    # control box housing behind the lever axle
    if dx != 0:
        a, b = sorted((x - dx * 6, x))
        v.box(a, y - 9, z - 14, b, y + 9, z + 14, IRON, detail=True, lm=16)
    else:
        a, b = sorted((y - dy * 6, y))
        v.box(x - 9, a, z - 14, x + 9, b, z + 14, IRON, detail=True, lm=16)
    # indicator plate (OPEN green top / CLOSED red bottom) right above the lever housing
    board(v, "tbmg/map/lever_plate", x + dx * 1, y + dy * 1, z + 16, 18, 22, face, pixels=(128, 256))
    # dynamic custom lever model starting in DOWN (+45 deg = CLOSED) position
    v.ent("prop_dynamic", targetname="tbmg_lever_prop_%s_%d" % (gate_name, idx),
          origin="%d %d %d" % (x + dx * 2, y + dy * 2, z), angles="45 %d 0" % (yaw % 360),
          model=LEVER_MODEL, solid=6, disableshadows=1)
    # generous invisible button volume covering the housing & lever throw so +use always fires cleanly
    hx0, hx1 = sorted((x - dx * 6, x + dx * 20))
    hy0, hy1 = sorted((y - dy * 6, y + dy * 20))
    if dx != 0:
        hy0, hy1 = y - 12, y + 12
    else:
        hx0, hx1 = x - 12, x + 12
    with v.group("func_button", targetname="tbmg_lever_btn_%s_%d" % (gate_name, idx),
                 spawnflags=1025, wait=0.5, movedir="0 0 0", health=0, sounds=0):
        v.box(hx0, hy0, z - 18, hx1, hy1, z + 20, "tools/toolsinvisible")


def gate(v, name, cx, y, width, double, inward, manual=False):
    """a gate in the wall centred on y, opening towards the house (`inward` +1: northwards).
    When `manual=True`, there is no automatic trigger: it opens only via an interior manual lever."""
    half = width // 2
    leaf(v, name, cx - half, y, half if double else width, 1, inward < 0)
    if double:
        leaf(v, name, cx + half, y, half, -1, inward > 0)
    if not manual:
        with v.group("trigger_multiple", spawnflags=3, wait=1, StartDisabled=0,
                     outputs=(("OnStartTouch", "%s,Open,,0,-1" % name), ("OnEndTouchAll", "%s,Close,,1.5,-1" % name))):
            v.box(cx - half, y - 170, CURB, cx + half, y + 170, CURB + 120, "tools/toolstrigger")
        a = v.node(cx, y - 96, CURB + 8)
        b = v.node(cx, y + 96, CURB + 8)
        v.link(a, b)
    else:
        v.barred.append(((cx - half - 16, y), (cx + half + 16, y)))


def window(v, x, y, z, face, lit):
    """a tall sash window with white frame, sill and a green shutter each side; `face` the way the wall looks"""
    along_x = face in "sn"
    out = -1 if face in "sw" else 1

    def slab(a, b, lo, hi, deep, mat):
        p, q = sorted((0, out * deep))
        r = (x + a, y + p, x + b, y + q) if along_x else (x + p, y + a, x + q, y + b)
        v.box(r[0], r[1], lo, r[2], r[3], hi, mat, detail=True, lm=16)
    for a, b in ((-58, -36), (36, 58)):                    # the shutters; the frame is painted on the window
        slab(a, b, z, z + 88, 3, SHUTTER)
    board(v, "tbmg/map/lit_window" if lit else "tbmg/map/window", x + (0 if along_x else out * 2), y + (out * 2 if along_x else 0),
          z, 66, 90, face, pixels=(64, 128), plain="tools/toolsnodraw")


def house(v, rng, cx, hy0, night):
    x0, x1, y0, y1 = cx - 400, cx + 400, hy0, hy0 + 500
    up_at = (x0 + 330, y1 - 192, -1)                           # the stairs, one flight right above the other
    g, one, two = shell(v, x0, y0, x1, y1, 3, "mansion", night, inner=PLASTER, floor_mat=WOODFLOOR, doors=2,
                        stairs=stair_box(*up_at), awning=False)
    switchback(v, up_at[0], up_at[1], up_at[2], g)
    switchback(v, up_at[0], up_at[1], up_at[2], one)
    roof = two + STOREY

    # white bands between the storeys, and corner stones
    for z in (one - 16, two - 16, roof - 14):
        for r in ((x0 - 4, y0 - 4, x1 + 4, y0), (x0 - 4, y1, x1 + 4, y1 + 4), (x0 - 4, y0, x0, y1), (x1, y0, x1 + 4, y1)):
            v.box(r[0], r[1], z, r[2], r[3], z + 14, TRIM, detail=True)
    for px in (x0 - 6, x1 - 18):
        for py in (y0 - 6, y1 - 18):
            v.box(px, py, CURB, px + 24, py + 24, roof - 14, TRIM, detail=True)
    # windows all round (the ones at the front sit over the openings you can see through)
    front = interiors.window_holes(x0, x1, g, skip=[(cx - 90, cx + 90)])
    for i, floor in enumerate((g, one, two)):
        for a, b, lo, hi in (front if i == 0 else interiors.window_holes(x0, x1, floor)):
            window(v, (a + b) // 2, y0, floor + 34, "s", night and rng.random() < 0.3)
        for x in (x0 + 130, cx, x1 - 130):
            window(v, x, y1, floor + 34, "n", night and rng.random() < 0.4)
        for y in (y0 + 120, y0 + 330):
            if i:
                window(v, x0, y, floor + 34, "w", night and rng.random() < 0.4)
            window(v, x1, y, floor + 34, "e", night and rng.random() < 0.4)
    # the porch: steps, four white columns and a gable over the door
    v.box(cx - 140, y0 - 96, CURB, cx + 140, y0, CURB + 2, "concrete/concretefloor001a", detail=True)
    for px in (cx - 124, cx - 68, cx + 56, cx + 112):
        v.box(px, y0 - 84, CURB + 2, px + 12, y0 - 72, g + 140, TRIM, detail=True)
        v.box(px - 4, y0 - 88, g + 132, px + 16, y0 - 68, g + 140, TRIM, detail=True)
    v.box(cx - 140, y0 - 96, g + 140, cx + 140, y0, g + 154, TRIM, detail=True)
    v.extrude([(cx - 140, g + 154), (cx + 140, g + 154), (cx, g + 224)], y0 - 92, y0, TRIM, along="y")
    for px in (cx - 86, cx + 86):
        v.ent("light", origin="%d %d %d" % (px, y0 - 40, g + 110), _light="255 214 150 %d" % (140 if night else 40), _quadratic_attn=1,
              _fifty_percent_distance=120, _zero_percent_distance=420)
    # a slate roof with two chimneys and three little dormers
    top = roof + 16
    mid = (y0 + y1) // 2
    v.extrude([(y0 - 24, top), (y1 + 24, top), (mid, top + 190)], x0 - 20, x1 + 20, "tbmg/map/slate", along="x")
    for px in (x0 + 70, x1 - 120):
        v.box(px, mid - 40, top, px + 50, mid + 40, top + 250, BRICK, detail=True)
        v.box(px - 6, mid - 46, top + 250, px + 56, mid + 46, top + 264, TRIM, detail=True)
    for px in (cx - 220, cx, cx + 220):
        v.box(px - 38, y0 + 40, top, px + 38, y0 + 150, top + 100, TRIM, detail=True)
        v.extrude([(px - 48, top + 100), (px + 48, top + 100), (px, top + 140)], y0 + 36, y0 + 150, "tbmg/map/slate", along="y")
        board(v, "tbmg/map/lit_window" if night else "tbmg/map/window", px, y0 + 38, top + 36, 40, 58, "s", pixels=(64, 128))

    # ---- inside.  Ground floor: a sitting room with a fireplace, and the dining table
    v.box(x1 - 48, y0 + 190, g, x1 - 16, y0 + 310, g + 70, BRICK, detail=True)
    v.box(x1 - 56, y0 + 180, g + 70, x1 - 16, y0 + 320, g + 80, TRIM, detail=True)
    v.box(x1 - 52, y0 + 215, g + 4, x1 - 48, y0 + 285, g + 50, "tools/toolsblack", detail=True)
    v.ent("light", origin="%d %d %d" % (x1 - 80, y0 + 250, g + 30), _light="255 130 40 120", _quadratic_attn=1,
          _fifty_percent_distance=120, _zero_percent_distance=380)
    v.box(x1 - 260, y0 + 220, g, x1 - 170, y0 + 280, g + 30, "tbmg/map/curtain", detail=True, lm=16)       # a sofa by the fire
    v.box(x1 - 260, y0 + 220, g + 30, x1 - 244, y0 + 280, g + 56, "tbmg/map/curtain", detail=True, lm=16)
    v.box(x0 + 150, y0 + 130, g, x0 + 310, y0 + 190, g + 34, WOODWALL, detail=True, lm=16)                  # the dining table
    # bedrooms above
    for floor in (one, two):
        for x, y in ((x1 - 90, y0 + 90), (x1 - 90, y0 + 250), (x1 - 250, y0 + 90)):
            bed(v, x, y, floor, along_x=True)
    for floor in (g, one, two):
        for px in (cx - 200, cx + 200):
            light(v, px, y0 + 190, floor + STOREY - 40, night, 260)
        light(v, x0 + 120, y1 - 90, floor + STOREY - 40, night, 180)
        spare = (cx + 60, y0 + 250) if floor == g else (cx + 200, y0 + 180)       # clear of the furniture
        ids = [v.node(px, py, floor + 8) for px, py in ((cx, y0 + 100), (cx - 200, y0 + 140), spare, (cx + 200, y1 - 90), (x1 - 100, y1 - 90))]
        for other in ids[1:]:
            v.link(ids[0], other)


def build(v, rng, x0, y0, x1, y1, night, drive_from_y=None):
    cx = (x0 + x1) // 2
    fx0, fy0, fx1, fy1 = x0 + 8, y0 + 8, x1 - 8, y1 - 8
    # solid lawn slab sealing the estate plot down to -64
    v.box(x0, y0, -64, x1, y1, CURB, {"top": "tbmg/map/grass", "sides": "tbmg/map/curb"}, detail=False, lm=64)
    # reused security office right beside the front gate (bulletproof front window, working back door, fake computer)
    gx = cx + 224                                                      # spans cx + 136 .. cx + 312, flush with gate pillar
    town.guard_house(v, gx, fy0, night, show_seal=False, add_door=True)
    # perimeter walls with openings for the front gate, security office, and back gate
    fence_run(v, True, fy0, fx0, fx1, gap=(cx - 96, cx + 96), gaps=[(gx - 88, gx + 88)])
    fence_run(v, True, fy1 - THICK, fx0, fx1, gap=(cx + 300, cx + 396))
    fence_run(v, False, fx0, fy0 + THICK, fy1 - THICK)
    fence_run(v, False, fx1 - THICK, fy0 + THICK, fy1 - THICK)
    v.walls.append((fx0, fy0, fx1, fy1))
    # manual-only gates: NO automatic trigger; operated strictly from inside via gate levers
    gate(v, "tbmg_gate_front", cx, fy0 + THICK // 2, 192, True, 1, manual=True)
    gate(v, "tbmg_gate_back", cx + 348, fy1 - THICK // 2, 96, False, -1, manual=True)
    # manual gate levers (DOWN = CLOSED, UP = OPEN):
    # 1. inside the security office on its west wall (operating the front gate)
    gate_lever(v, "tbmg_gate_front", 1, gx - 78, fy0 + 108, CURB + 50, 0, post=False)
    # 2. on a steel pedestal just inside the front gate (west side of driveway)
    gate_lever(v, "tbmg_gate_front", 2, cx - 122, fy0 + 76, CURB + 46, 90, post=True)
    # 3. on a steel pedestal just inside the back gate
    gate_lever(v, "tbmg_gate_back", 1, cx + 276, fy1 - 72, CURB + 46, 270, post=True)

    # approach driveway connecting from the west link road (y = 2456) up to the front gate
    if drive_from_y is not None and drive_from_y < fy0:
        v.box(cx - 110, drive_from_y, 0, cx + 110, y0 - 24, 2, {"top": "tbmg/map/lot", "sides": "tbmg/map/curb"}, detail=True, lm=64)
        v.wedge(cx - 110, cx + 110, y0, y0 - 24, 0, CURB + 1, "tbmg/map/lot")
        v.box(cx - 110, y0, CURB, cx + 110, fy0 + THICK, CURB + 1, "tbmg/map/lot", detail=True, lm=64)

    hy0 = y0 + min(960, max(640, (y1 - y0) // 4))
    house(v, rng, cx, hy0, night)
    # the drive, rear walkway, and estate grounds
    v.box(cx - 96, fy0 + THICK, CURB, cx + 96, hy0 - 96, CURB + 1, "tbmg/map/lot", detail=True)
    v.box(cx + 300, hy0 + 500, CURB, cx + 396, fy1 - THICK, CURB + 1, "tbmg/map/lot", detail=True)
    for side in (-1, 1):
        for y in range(fy0 + 210, hy0 - 140, 170):
            v.static("models/props_foliage/hedge_128.mdl", cx + side * 150, y, CURB, 90)
        for y in range(fy0 + 280, fy1 - 240, 620):
            v.static("models/props_foliage/tree_pine05.mdl", cx + side * 660, y, CURB, rng.randint(0, 359))
        if x1 - x0 > 2200:
            for y in range(fy0 + 420, fy1 - 360, 760):
                v.static("models/props_foliage/tree_pine06.mdl", cx + side * 1060, y, CURB, rng.randint(0, 359))
        px = cx + side * 116
        v.ent("light", origin="%d %d %d" % (px, fy0 - 28, CURB + FENCE + 50), _light="255 214 150 %d" % (220 if night else 40),
              _quadratic_attn=1, _fifty_percent_distance=200, _zero_percent_distance=700)
    board(v, "tbmg/map/sign_keepout%s" % ("_lit" if night else ""), cx - 290, fy0 - 2, CURB + 90, 96, 24, "s")
    # ground navigation nodes around the estate courtyard and security office
    v.node(gx, fy0 + 210, CURB + 8)
    v.node(cx, fy0 + 220, CURB + 8)
    v.node(cx, hy0 - 160, CURB + 8)
