"""The gas station, the corrupted forest, and what stands far off in the 3D skybox."""
import math

from vmf import board

CURB = 8
ROT = (-10600, 3400, -7900, 7800)          # where the corrupted forest is: x0, y0, x1, y1


def gas_station(v, rng, x0, y0, x1, y1, night):
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    roof = CURB + 180
    for px in (cx - 300, cx + 276):
        for py in (cy - 140, cy + 116):
            v.box(px, py, CURB, px + 24, py + 24, roof, "metal/metalwall026a", detail=True)
    v.box(cx - 340, cy - 180, roof, cx + 340, cy + 180, roof + 28, {"sides": "metal/metalwall048a", "top": "tbmg/map/roof_top", "bottom": "tbmg/map/plaster"}, detail=True)
    name = "tbmg/map/sign_gas%s" % ("_lit" if night else "")
    board(v, name, cx, cy - 183, roof + 1, 104, 26, "s")
    board(v, name, cx, cy + 183, roof + 1, 104, 26, "n")
    for row in (-70, 70):
        v.box(cx - 180, cy + row - 28, CURB, cx + 180, cy + row + 28, CURB + 6, "tbmg/map/curb", detail=True)
        for px in (cx - 110, cx + 110):
            v.static("models/props_wasteland/gaspump001a.mdl", px, cy + row, CURB + 6, 0)
    # the way a driver sometimes pulls in, waits by the pumps and goes again (sv_tbmg_places.lua)
    for i, (px, py) in enumerate(((1900, -3330), (2350, -3300), (2540, -2900), (2580, -2350), (2740, -2100), (3000, -2085),
                                  (3380, -2100), (3580, -2420), (3640, -2980), (3850, -3300), (4300, -3330))):
        v.ent("info_target", targetname="tbmg_gas_%02d" % (i + 1), origin="%d %d %d" % (px, py, CURB), angles="0 0 0", spawnflags=1)
    # the kiosk
    kx, ky = x0 + 170, y1 - 200
    v.walls.append((kx - 120, ky - 90, kx + 120, ky + 90))
    v.box(kx - 120, ky - 90, CURB, kx + 120, ky + 90, CURB + 128,
          {"sides": "building_template/building_template010c", "top": "tbmg/map/roof_top"}, detail=True)
    v.ent("prop_dynamic", origin="%d %d %d" % (kx + 200, ky + 20, CURB + 26), angles="0 0 0", model="models/props_junk/trashdumpster01a.mdl", solid=6,
          fademindist=2200, fademaxdist=3000)
    for i in range(3):
        v.ent("prop_dynamic", origin="%d %d %d" % (x1 - 120 - i * 34, y1 - 110, CURB + 2), angles="0 %d 0" % rng.randint(0, 359),
              model="models/props_c17/oildrum001.mdl", solid=6, fademindist=1800, fademaxdist=2600)
    if night:
        v.ent("light", origin="%d %d %d" % (cx, cy, roof - 24), _light="255 232 190 300", _quadratic_attn=1,
              _fifty_percent_distance=300, _zero_percent_distance=900)


def corrupted_forest(v, rng, night):
    x0, y0, x1, y1 = ROT
    v.box(x0, y0, -64, x1, y1, 0, {"top": "tbmg/map/rot"}, lm=64)
    for _ in range(80):
        x, y = rng.randint(x0 + 180, x1 - 260), rng.randint(y0 + 180, y1 - 180)
        v.static("models/props_foliage/tree_dead0%d.mdl" % rng.randint(1, 4), x, y, 0, rng.randint(0, 359))
    for _ in range(14):
        v.static("models/props_foliage/fallentree_dry0%d.mdl" % rng.randint(1, 2), rng.randint(x0 + 300, x1 - 300),
                 rng.randint(y0 + 300, y1 - 300), 4, rng.randint(0, 359))
    for x in range(x0 + 500, x1, 900):                                  # a sick purple glow among the trunks
        for y in range(y0 + 500, y1, 900):
            v.ent("light", origin="%d %d 70" % (x, y), _light="170 40 255 220", _quadratic_attn=1,
                  _fifty_percent_distance=220, _zero_percent_distance=800)
    # the little sign, at the side nearest the city
    sx, sy = x1 + 24, (y0 + y1) // 2
    for side in (-36, 32):
        v.box(sx - 2, sy + side, 0, sx + 2, sy + side + 4, 46, "wood/woodwall009a", detail=True)
    board(v, "tbmg/map/sign_corrupted%s" % ("_lit" if night else ""), sx + 2, sy, 46, 96, 24, "e")


# ------------------------------------------------------------------ far away, at a sixteenth of the size
BLOCKS = [  # skybox apartment block: model, how long and how deep it is
    ("models/props_buildings/project_building01_skybox.mdl", 80, 58),
    ("models/props_buildings/project_building02_skybox.mdl", 240, 98),
    ("models/props_buildings/project_building03_skybox.mdl", 78, 78),
]


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def skyline(v, rng, night, world_half, west_half=None):
    """apartment blocks standing shoulder to shoulder round the city sides, a continuous mountain range wrapping
    the southwest Seafood Superstore corner, and the Citadel a long way off"""
    cz, half, top = -13000, 3600, 2400
    sky = {"top": "tools/toolsskybox", "sides": "tools/toolsskybox", "bottom": "tools/toolsskybox"}
    t = 32
    for a, b, c, d, e, f in ((-half - t, -half - t, cz - 400 - t, half + t, half + t, cz - 400), (-half - t, -half - t, cz + top, half + t, half + t, cz + top + t),
                             (-half - t, -half - t, cz - 400, -half, half + t, cz + top), (half, -half - t, cz - 400, half + t, half + t, cz + top),
                             (-half, -half - t, cz - 400, half, -half, cz + top), (-half, half, cz - 400, half, half + t, cz + top)):
        v.box(a, b, c, d, e, f, sky)
    # Match env_fog_controller color & max density so the Seafood Superstore valley blends smoothly into the skybox
    v.ent("sky_camera", origin="0 0 %d" % cz, angles="0 0 0", scale=16, fogenable=1, fogcolor="26 32 48" if night else "164 172 180",
          fogstart=3000, fogend=18000, fogmaxdensity="0.90")
    edge = world_half // 16 + 2
    west_edge = (west_half or world_half) // 16 + 2
    ground = ("tbmg/map/yard", "[1 0 0 0] 0.05", "[0 -1 0 0] 0.05")
    for a, b, c, d in ((-half, -half, half, -edge), (-half, edge, half, half), (-half, -edge, -west_edge, edge), (edge, -edge, half, edge)):
        v.box(a, b, cz - 8, c, d, cz - 2, {"top": ground}, detail=True, lm=64)
    # Distant 3D skybox mountain range wrapping the southwest corner behind the Seafood Superstore & SW highway
    mtn_out, mtn_end = -2500, -280

    def sw_sky_mtn(x, y):
        # Taper cleanly to 0 at the outer skybox perimeter (-2500) and where the range meets the city horizon (-280)
        fx = _smooth((x - mtn_out) / 480.0) * _smooth((mtn_end - x) / 380.0)
        fy = _smooth((y - mtn_out) / 480.0) * _smooth((mtn_end - y) / 380.0)
        # Keep the mountain range tall behind the SW corner (x < -west_edge or y < -edge), rising gently off the playable valley border
        d_west = max(0.0, -west_edge - x)
        d_south = max(0.0, -edge - y)
        border = _smooth(max(d_west, d_south) / 160.0)
        # Keep higher crest right behind the south Superstore ridge (y ~ -edge, x in [-west_edge..-712]) so it continues seamlessly
        south_join = _smooth((-660 - x) / 220.0) * _smooth((-edge + 60 - y) / 140.0) * _smooth((y - (-1500)) / 320.0)
        ridge = 225.0 * border + 70.0 * south_join
        peaks = (75.0 * math.sin(x / 230.0 + y / 290.0) + 52.0 * math.cos(y / 170.0 - x / 210.0)
                 + 28.0 * math.sin((x - y) / 120.0)) * border
        return max(0.0, (ridge + peaks) * fx * fy)

    def mtn_alpha(x, y):
        return int(max(0, min(230, (sw_sky_mtn(x, y) - 70.0) * 1.4 + 45.0 * math.sin(x / 110.0 + y / 130.0))))

    for rx0, ry0, rx1, ry1 in ((mtn_out, mtn_out, -west_edge, mtn_end), (-west_edge, mtn_out, mtn_end, -edge)):
        cols = max(1, int(math.ceil((rx1 - rx0) / 560.0)))
        rows = max(1, int(math.ceil((ry1 - ry0) / 560.0)))
        xs = [rx0 + (rx1 - rx0) * i // cols for i in range(cols + 1)]
        ys = [ry0 + (ry1 - ry0) * j // rows for j in range(rows + 1)]
        for j in range(rows):
            for i in range(cols):
                a, b, c, d = xs[i], xs[i + 1], ys[j], ys[j + 1]
                v.terrain([(a, c), (a, d), (b, d), (b, c)], cz - 2, sw_sky_mtn, "tbmg/map/land", power=3, lm=64, alpha=mtn_alpha)

    for step_out, skip in ((110, 0.08), (300, 0.2), (560, 0.3)):          # three rows deep
        for side in range(4):
            base_edge = west_edge if side == 1 else edge
            far = base_edge + step_out
            lo = -(west_edge + step_out) if side in (0, 2) else -(edge + step_out)
            hi = (edge + step_out) if side in (0, 2) else (edge + step_out)
            at = lo
            while at < hi:
                model, long, deep = BLOCKS[rng.choice((0, 0, 1, 2, 2))]
                mid = at + long / 2
                at += long + rng.randint(6, 30)
                if rng.random() < skip:
                    continue
                off = far + rng.randint(-24, 24)
                x, y, yaw = ((mid, off, 0), (-off, mid, 90), (-mid, -off, 180), (off, -mid, 270))[side]
                if x < -260 and y < -260:                              # keep SW mountain corner clear of apartment blocks
                    continue
                v.static(model, x, y, cz - 2, yaw, solid=0)
    # the Citadel: north north-east, over the roofs
    a, far, scale = math.radians(68), 2900, 0.15
    v.ent("prop_dynamic", origin="%d %d %d" % (far * math.cos(a), far * math.sin(a), cz - 2 + 4230 * scale - 10), angles="0 0 0",
          model="models/props_combine/combine_citadel001.mdl", modelscale=scale, solid=0, disableshadows=1, DefaultAnim="")
