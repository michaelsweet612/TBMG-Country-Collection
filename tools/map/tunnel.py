"""Out west past the countryside: the dirt road runs into a long tunnel under a mountain that reaches the sky, and on
the far side, in a valley of its own, stands the Seafood Superstore.  The only way there is through the tunnel.

The mountains are the same two things as the hills: hidden solid cores (nodraw, they block the view and the way)
under shells of displacements that give them their shape.
"""
import math

from vmf import board, sign

WEST = -16256                      # the world's new western edge
ROAD_Y = -12400                    # the dirt road (countryside.MAIN_Y)
TX0, TX1 = -13600, -11400          # the tunnel: west and east mouths
HALF_W, CEIL = 192, 208            # half the width of the road inside, and the height
SOUTH, NORTH = -14800, -9800       # full-height mountain span; tapers smoothly north to NORTH_FOOT
NORTH_FOOT = -8800                 # where the outer north mountain slope meets flat grass (clear of SW highway curve)
RIDGE_Y = -10600                   # the valley's north cliff line
SOUTH_FOOT = -13950                # the valley's south mountain rim (800 units south of Seafood Superstore)
FACE = 320                         # the height of the rock walls at the foot
PEAK = 3170                        # the sky is at 3200
ROCK = "tbmg/map/crag"
CONCRETE = "concrete/concretewall064a"
NODRAW = "tools/toolsnodraw"
# the ground these take up, for whoever plants trees or lays flat ground
KEEP_OFF = [(WEST, SOUTH, TX1 + 250, NORTH_FOOT + 100)]
STORE = (-15900, -13150, -14600, -11650)        # the supermarket: its front faces east


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def _wobble(x, y):
    return 110 * math.sin(x / 263.0 + y / 311.0) + 70 * math.sin(y / 149.0 - x / 197.0) + 40 * math.sin((x + y) / 83.0)


def _north_t(y):
    """1.0 south of NORTH (-9800), falling smoothly to 0.0 at NORTH_FOOT (-8800) so the highway side slopes to flat ground."""
    return _smooth((NORTH_FOOT - y) / float(NORTH_FOOT - NORTH))


def _ridge_profile(y):
    """height of the north ridge connecting the tunnel mountain to the western rim: FACE at RIDGE_Y, crest near NORTH, 0 at NORTH_FOOT."""
    if y <= RIDGE_Y:
        return float(FACE)
    if y >= NORTH_FOOT:
        return 0.0
    if y <= NORTH:
        u = _smooth((y - RIDGE_Y) / float(NORTH - RIDGE_Y))
        return FACE + (2420.0 - FACE) * u
    return 2420.0 * (_north_t(y) ** 0.85)


def _south_profile(y):
    """height of the south mountain shoulder enclosing the Seafood Superstore valley: 0 at SOUTH_FOOT, rising toward SOUTH."""
    if y >= SOUTH_FOOT:
        return 0.0
    u = _smooth((SOUTH_FOOT - y) / float(SOUTH_FOOT - SOUTH))
    return 1360.0 * (u ** 0.9)


def peak_height(x, y):
    """unified tunnel mountain: seamlessly joins ridge_height along x = TX0, south_height along south rim,
    and slopes cleanly down to z = 0 at y = NORTH_FOOT along the highway."""
    if not (TX0 - 1 <= x <= TX1 + 1 and SOUTH - 1 <= y <= NORTH_FOOT + 1):
        return 0.0
    tx = max(0.0, min(1.0, (x - TX0) / float(TX1 - TX0)))
    nt = _north_t(y)
    if y >= RIDGE_Y:
        west_h = _ridge_profile(y)
    elif y <= SOUTH_FOOT:
        west_h = max(float(FACE), _south_profile(y))
    else:
        west_h = float(FACE)
    east_h = FACE * (nt ** 0.75)
    dome = (PEAK - FACE) * (max(0.0, math.sin(math.pi * tx)) ** 0.6) * (nt ** 0.85)
    h = (1.0 - tx) * west_h + tx * east_h + dome
    # attenuate wobble to 0 at every outer edge & shared seam so vertices stitch with zero cracks
    wob_fade = nt * _smooth(min(tx, 1.0 - tx) * 4.0)
    if y >= RIDGE_Y:
        # keep shared seam x = TX0 smooth and identical to ridge_height
        seam_wob = _smooth((y - RIDGE_Y) / 300.0) * nt
        wob_fade = max(wob_fade, (1.0 - tx) * seam_wob)
    return min(PEAK, max(0.0, h + _wobble(x, y) * wob_fade))


def ridge_height(x, y):
    """the valley's north mountain wall: fuses seamlessly with peak_height along x = TX0 and slopes to z = 0 at NORTH_FOOT."""
    if not (WEST - 1 <= x <= TX0 + 1 and RIDGE_Y - 1 <= y <= NORTH_FOOT + 1):
        return 0.0
    nt = _north_t(y)
    base = _ridge_profile(y)
    # natural gentle peak variation along the ridge, vanishing cleanly at x = TX0, y = RIDGE_Y, and y = NORTH_FOOT
    u_r = _smooth((y - RIDGE_Y) / 300.0)
    u_x = _smooth((TX0 - x) / 600.0)
    undul = (220.0 * math.sin((x - WEST) / 520.0) + 120.0 * math.cos((x - WEST) / 290.0)) * u_x * u_r * nt
    return min(PEAK, max(0.0, base + undul + _wobble(x, y) * u_r * nt))


def south_height(x, y):
    """south valley mountain shoulder framing the Seafood Superstore and fusing seamlessly into the tunnel mountain at x = TX0."""
    if not (WEST - 1 <= x <= TX0 + 1 and SOUTH - 1 <= y <= SOUTH_FOOT + 1):
        return 0.0
    u_y = _smooth((SOUTH_FOOT - y) / float(SOUTH_FOOT - SOUTH))
    base = _south_profile(y)
    # rise cleanly into FACE at x = TX0 where it meets the tunnel mountain's west flank
    t_east = _smooth((x - (TX0 - 520)) / 520.0)
    h = max(base, FACE * t_east)
    undul = 160.0 * math.sin((x - WEST) / 480.0) * u_y * (1.0 - t_east)
    return min(PEAK, max(0.0, h + undul + _wobble(x, y) * 0.6 * u_y * (1.0 - t_east)))


def covers(x, y, pad=0):
    return any(a - pad < x < c + pad and b - pad < y < e + pad for a, b, c, e in KEEP_OFF)


def _shell(v, x0, y0, x1, y1, height, piece=1100):
    cols, rows = int(math.ceil((x1 - x0) / piece)), int(math.ceil((y1 - y0) / piece))
    xs = [x0 + (x1 - x0) * i // cols for i in range(cols + 1)]
    ys = [y0 + (y1 - y0) * j // rows for j in range(rows + 1)]
    for j in range(rows):
        for i in range(cols):
            a, b, c, d = xs[i], xs[i + 1], ys[j], ys[j + 1]
            # grass going over to bare earth higher up, in patches
            v.terrain([(a, c), (a, d), (b, d), (b, c)], 0, height, "tbmg/map/land", power=3, lm=64,
                      alpha=lambda x, y: int(max(0, min(235, (height(x, y) - 900) / 7.0 + 60 * math.sin(x / 190.0 + y / 260.0)))))


def _lowest(height, a, b, c, d):
    return min(height(a + (b - a) * p / 6.0, c + (d - c) * q / 6.0) for p in range(7) for q in range(7))


def mountain(v):
    # Split displacement rows cleanly along SOUTH_FOOT and RIDGE_Y so vertices stitch with south_rim() & ridge() with zero cracks
    _shell(v, TX0, SOUTH, TX1, SOUTH_FOOT, peak_height, piece=900)
    _shell(v, TX0, SOUTH_FOOT, TX1, RIDGE_Y, peak_height)
    _shell(v, TX0, RIDGE_Y, TX1, NORTH_FOOT, peak_height)
    # the solid nodraw core, in slabs from west to east, with the tunnel left open through it
    step = 220
    for a in range(TX0, TX1, step):
        b = min(a + step, TX1)
        for c, d in ((SOUTH, ROAD_Y - HALF_W - 32), (ROAD_Y - HALF_W - 32, ROAD_Y + HALF_W + 32),
                     (ROAD_Y + HALF_W + 32, NORTH), (NORTH, NORTH_FOOT - 200)):
            top = int(_lowest(peak_height, a, b, c, d) - 48) // 16 * 16
            over = (c == ROAD_Y - HALF_W - 32)                     # the strip the tunnel is in
            low = CEIL + 32 if over else -64
            if top > low:
                v.box(a, c, low, b, d, top, NODRAW)
    # the rock walls at its feet: east face (with tunnel mouth) and west valley face (with tunnel mouth)
    # tucked 24 units back behind the displacement seam so zero void slits can ever peek between rock and slope
    for x, out in ((TX1, 1), (TX0, -1)):
        a, b = sorted((x - out * 24, x + out * 24))
        v.box(a, SOUTH, -64, b, ROAD_Y - HALF_W - 32, FACE, ROCK, lm=64)
        v.box(a, ROAD_Y + HALF_W + 32, -64, b, NORTH if out > 0 else RIDGE_Y, FACE, ROCK, lm=64)
        v.box(a, ROAD_Y - HALF_W - 32, CEIL + 32, b, ROAD_Y + HALF_W + 32, FACE, ROCK, lm=64)
        # inner collar rising slightly behind the displacement edge to seal any curved-slope hairline
        ia, ib = sorted((x - out * 24, x))
        v.box(ia, SOUTH, FACE, ib, ROAD_Y - HALF_W - 32, FACE + 24, ROCK, lm=64)
        v.box(ia, ROAD_Y + HALF_W + 32, FACE, ib, NORTH if out > 0 else RIDGE_Y, FACE + 24, ROCK, lm=64)
        v.box(ia, ROAD_Y - HALF_W - 32, FACE, ib, ROAD_Y + HALF_W + 32, FACE + 24, ROCK, lm=64)
    # curved rock buttress along the east foot from NORTH (-9800) down to NORTH_FOOT (-8800), matching peak_height closely
    ys_butt = [NORTH + (NORTH_FOOT - NORTH) * k // 6 for k in range(7)]
    for ya, yb in zip(ys_butt, ys_butt[1:]):
        ha = max(2, int(peak_height(TX1, ya)) + 8)
        hb = max(0, int(peak_height(TX1, yb)) + (8 if yb < NORTH_FOOT else 0))
        pts = [(ya, -64), (yb, -64)]
        if hb > 0:
            pts.append((yb, hb))
        pts.append((ya, ha))
        v.extrude(pts, TX1 - 16, TX1 + 24, ROCK, along="x", detail=False, lm=64)


def ridge(v):
    _shell(v, WEST, RIDGE_Y, TX0, NORTH_FOOT, ridge_height)
    step = 300
    for c in range(RIDGE_Y, NORTH_FOOT - 200, step):
        d = min(c + step, NORTH_FOOT - 200)
        top = int(_lowest(ridge_height, WEST, TX0, c, d) - 48) // 16 * 16
        if top > 0:
            v.box(WEST, c, -64, TX0, d, top, NODRAW)
    # rock cliff along the north edge of the Seafood Superstore valley (the north side slopes smoothly to z = 0)
    v.box(WEST, RIDGE_Y - 24, -64, TX0 - 24, RIDGE_Y, FACE, ROCK, lm=64)


def south_rim(v):
    """south mountain rim enclosing the Seafood Superstore valley and blending into the south 3D skybox mountains"""
    _shell(v, WEST, SOUTH, TX0, SOUTH_FOOT, south_height, piece=900)
    step = 280
    for c in range(SOUTH, SOUTH_FOOT - 220, step):
        d = min(c + step, SOUTH_FOOT - 220)
        top = int(_lowest(south_height, WEST, TX0, c, d) - 48) // 16 * 16
        if top > 0:
            v.box(WEST, c, -64, TX0, d, top, NODRAW)
    # rock talus wall sealing the short ramp where the south rim meets the east valley cliff at y = SOUTH_FOOT
    v.extrude([(TX0 - 520, -64), (TX0, -64), (TX0, FACE), (TX0 - 520, 0)], SOUTH_FOOT - 24, SOUTH_FOOT, ROCK, along="y")


def tunnel(v, night):
    y0, y1 = ROAD_Y - HALF_W, ROAD_Y + HALF_W
    wall = "concrete/concretewall008a"
    v.box(TX0 - 24, y0 - 32, -64, TX1 + 24, y0, CEIL, wall, lm=32)
    v.box(TX0 - 24, y1, -64, TX1 + 24, y1 + 32, CEIL, wall, lm=32)
    v.box(TX0 - 24, y0 - 32, CEIL, TX1 + 24, y1 + 32, CEIL + 32, wall, lm=32)
    for x in (TX0 - 36, TX1 + 24):                                  # a concrete frame round each mouth
        for a, b in ((y0 - 48, y0), (y1, y1 + 48)):
            v.box(x, a, 0, x + 12, b, CEIL + 48, CONCRETE, detail=True)
        v.box(x, y0, CEIL, x + 12, y1, CEIL + 48, CONCRETE, detail=True)
    for x in range(TX0 + 200, TX1 - 100, 450):                      # lamps along the roof
        v.box(x - 24, ROAD_Y - 8, CEIL - 4, x + 24, ROAD_Y + 8, CEIL, "tbmg/map/orange", detail=True)
        v.ent("light", origin="%d %d %d" % (x, ROAD_Y, CEIL - 30), _light="255 176 80 230", _quadratic_attn=1,
              _fifty_percent_distance=200, _zero_percent_distance=700)


def shelf_row(v, x0, y, x1, floor):
    mid_lo, mid_hi = y - 3, y + 3
    v.box(x0, mid_lo, floor, x1, mid_hi, floor + 78, "tbmg/map/trim", detail=True, lm=16)
    for i in range(3):
        z = floor + 6 + 26 * i
        v.box(x0, y - 22, z, x1, y + 22, z + 4, "metal/metalwall048a", detail=True, lm=32)
        v.box(x0 + 8, y - 19, z + 4, x1 - 8, y + 19, z + 14, "tbmg/map/hay" if i % 2 else "tbmg/map/curb", detail=True, lm=32)


def supermarket(v, night):
    x0, y0, x1, y1 = STORE
    g, top = 4, 236
    wall = "building_template/building_template012a"
    mid = ROAD_Y
    v.walls.append(STORE)
    v.box(x0, y0, -8, x1, y1, g, {"top": "tbmg/map/floor_light", "sides": CONCRETE}, detail=True, lm=32)
    for r in ((x0, y0, x1, y0 + 16), (x0, y1 - 16, x1, y1), (x0, y0 + 16, x0 + 16, y1 - 16)):
        v.box(r[0], r[1], -64, r[2], r[3], top, wall, lm=32)
    # occluders inside the solid outer walls so standing behind the Seafood Superstore culls everything on the far side
    with v.group("func_occluder", StartActive=1):
        v.box(x0 + 2, y0 + 2, g, x0 + 14, y1 - 2, top - 4, "tools/toolsoccluder")
        v.box(x0 + 16, y0 + 2, g, x1 - 16, y0 + 14, top - 4, "tools/toolsoccluder")
        v.box(x0 + 16, y1 - 14, g, x1 - 16, y1 - 2, top - 4, "tools/toolsoccluder")
    # the front: two wide ways in, with windows between and beside them
    openings = [(mid - 260, mid - 132), (mid + 132, mid + 260)]
    at = y0 + 16
    for a, b in openings:
        v.box(x1 - 16, at, g, x1, a, g + 32, wall, detail=True)
        v.box(x1 - 10, at, g + 32, x1 - 6, a, g + 128, "glass/glasswindow007a", detail=True)
        v.box(x1 - 16, a, g + 128, x1, b, top, wall, detail=True)
        v.box(x1 - 16, at, g + 128, x1, a, top, wall, detail=True)
        at = b
    v.box(x1 - 16, at, g, x1, y1 - 16, g + 32, wall, detail=True)
    v.box(x1 - 10, at, g + 32, x1 - 6, y1 - 16, g + 128, "glass/glasswindow007a", detail=True)
    v.box(x1 - 16, at, g + 128, x1, y1 - 16, top, wall, detail=True)
    v.box(x0, y0, top, x1, y1, top + 16, {"top": "tbmg/map/roof_top", "bottom": "tbmg/map/plaster", "sides": CONCRETE}, lm=48)
    sign_text = "tbmg/map/sign_supermarket%s" % ("_lit" if night else "")
    board(v, sign_text, x1 + 4, mid, top - 40, 512, 128, "e")
    # fresh seafood counter along the back wall (chilled ice bed + glass display)
    v.box(x0 + 16, y0 + 220, g, x0 + 76, y1 - 220, g + 38, {"top": "tbmg/map/floor_light", "sides": "tbmg/map/trim"}, detail=True, lm=32)
    v.box(x0 + 72, y0 + 220, g + 38, x0 + 76, y1 - 220, g + 68, "glass/glasswindow007a", detail=True, lm=32)
    v.box(x0 + 16, y0 + 220, g + 68, x0 + 76, y1 - 220, g + 72, "metal/metalwall048a", detail=True, lm=32)
    # aisles
    for row in range(6):
        y = y0 + 180 + row * 228
        if abs(y - mid) > 40:
            shelf_row(v, x0 + 140, y, x0 + 640, g)
            shelf_row(v, x0 + 760, y, x1 - 320, g)
    for y in (mid - 330, mid + 330):                                 # checkouts
        v.box(x1 - 200, y - 24, g, x1 - 90, y + 24, g + 40, "wood/woodwall009a", detail=True, lm=16)
    for x in (x0 + 300, x0 + 700, x1 - 200):
        for y in (y0 + 300, mid, y1 - 300):
            v.ent("light", origin="%d %d %d" % (x, y, top - 36), _light="240 244 255 260", _quadratic_attn=1,
                  _fifty_percent_distance=300, _zero_percent_distance=900)
    inside = v.node(x1 - 130, mid, g + 8)
    for x in (x0 + 700, x0 + 100):
        for y in (mid, y0 + 100, y1 - 100):
            v.node(x, y, g + 8)
    doors = []
    for a, b in openings:
        y = (a + b) // 2
        out, back = v.node(x1 + 70, y, g + 8), v.node(x1 - 70, y, g + 8)
        v.link(out, back)
        v.link(back, inside)
        doors.append(out)
    return doors, inside


def build(v, night):
    mountain(v)
    ridge(v)
    south_rim(v)
    tunnel(v, night)
    # the ground past the old edge of the world, and the road: dirt all the way to the shop's lot
    v.box(WEST, -14800, -64, -14800, 14800, 0, {"top": "tbmg/map/yard", "sides": "tbmg/map/earth"}, lm=128)
    v.box(STORE[2] + 260, ROAD_Y - 150, -2, -11196, ROAD_Y + 150, 1,
          {"top": "tbmg/map/earth", "sides": "tbmg/map/earth"}, detail=True, lm=64)
    lot = (STORE[2], ROAD_Y - 700, STORE[2] + 700, ROAD_Y + 700)
    v.box(lot[0], lot[1], 0, lot[2], lot[3], 2, {"top": "tbmg/map/lot"}, detail=True, lm=64)
    for y in range(ROAD_Y - 600, ROAD_Y + 601, 150):                  # parking bays
        if abs(y - ROAD_Y) > 160:
            v.box(lot[0] + 140, y - 2, 2, lot[0] + 320, y + 2, 3, "tbmg/map/trim", detail=True, lm=64)
    doors, inside = supermarket(v, night)
    chain = [v.node(x, ROAD_Y, 16) for x in range(STORE[2] + 250, -10900, 320)]
    for a, b in zip(chain, chain[1:]):
        v.link(a, b)
    for door in doors:
        v.link(chain[0], door)
