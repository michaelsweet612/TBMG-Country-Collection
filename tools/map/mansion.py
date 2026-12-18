"""The rich family's house: three storeys of red brick with white trim and green shutters, a porch with
columns, two chimneys, a tall concrete wall topped with spikes all round, and two iron gates."""
import interiors
from interiors import PLASTER, STOREY, WOODFLOOR, WOODWALL, bed, light, shell, stair_box, switchback
from vmf import board

CURB = 8
FENCE, THICK = 240, 16                 # how tall the wall stands, and how thick
CONCRETE, IRON = "concrete/concretewall064a", "metal/metalwall048a"
BRICK = "brick/brickwall001a"
TRIM, SHUTTER = "tbmg/map/trim", "tbmg/map/shutter"


def fence_run(v, along_x, at, a, b, gap=None):
    """one side of the wall, with an opening `gap` = (from, to) for a gate: concrete below, iron on top"""
    low = 128
    for p, q in ([(a, b)] if not gap else [(a, gap[0]), (gap[1], b)]):
        r = (p, at, q, at + THICK) if along_x else (at, p, at + THICK, q)
        v.box(r[0], r[1], CURB, r[2], r[3], CURB + low, CONCRETE, detail=True, lm=48)
        mid = at + THICK // 2
        v.railing(p, mid, q, mid, CURB + low) if along_x else v.railing(mid, p, mid, q, CURB + low)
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


def gate(v, name, cx, y, width, double, inward):
    """a gate in the wall centred on y, opening towards the house (`inward` +1: northwards)"""
    half = width // 2
    leaf(v, name, cx - half, y, half if double else width, 1, inward < 0)
    if double:
        leaf(v, name, cx + half, y, half, -1, inward > 0)
    with v.group("trigger_multiple", spawnflags=3, wait=1, StartDisabled=0,
                 outputs=(("OnStartTouch", "%s,Open,,0,-1" % name), ("OnEndTouchAll", "%s,Close,,1.5,-1" % name))):
        v.box(cx - half, y - 170, CURB, cx + half, y + 170, CURB + 120, "tools/toolstrigger")
    a = v.node(cx, y - 96, CURB + 8)
    b = v.node(cx, y + 96, CURB + 8)
    v.link(a, b)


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


def build(v, rng, x0, y0, x1, y1, night):
    cx = (x0 + x1) // 2
    fx0, fy0, fx1, fy1 = x0 + 8, y0 + 8, x1 - 8, y1 - 8
    fence_run(v, True, fy0, fx0, fx1, gap=(cx - 96, cx + 96))                       # front, with the double gate
    fence_run(v, True, fy1 - THICK, fx0, fx1, gap=(cx + 300, cx + 396))             # back, with the small gate
    fence_run(v, False, fx0, fy0 + THICK, fy1 - THICK)
    fence_run(v, False, fx1 - THICK, fy0 + THICK, fy1 - THICK)
    v.walls.append((fx0, fy0, fx1, fy1))
    gate(v, "tbmg_gate_front", cx, fy0 + THICK // 2, 192, True, 1)
    gate(v, "tbmg_gate_back", cx + 348, fy1 - THICK // 2, 96, False, -1)
    hy0 = y0 + 640
    house(v, rng, cx, hy0, night)
    # the drive and the garden
    v.box(cx - 96, fy0 + THICK, CURB, cx + 96, hy0 - 96, CURB + 1, "tbmg/map/lot", detail=True)
    for side in (-1, 1):
        for y in range(fy0 + 120, hy0 - 180, 170):
            v.static("models/props_foliage/hedge_128.mdl", cx + side * 150, y, CURB, 90)
        for y in (fy0 + 140, hy0 - 40):
            v.static("models/props_foliage/tree_pine05.mdl", cx + side * 560, y, CURB, rng.randint(0, 359))
        px = cx + side * 116
        v.ent("light", origin="%d %d %d" % (px, fy0 - 28, CURB + FENCE + 50), _light="255 214 150 %d" % (220 if night else 40),
              _quadratic_attn=1, _fifty_percent_distance=200, _zero_percent_distance=700)
    board(v, "tbmg/map/sign_keepout%s" % ("_lit" if night else ""), cx - 290, fy0 - 2, CURB + 90, 96, 24, "s")
