"""Wooded grove hiding a suspiciously oversized fake outhouse in block (1, 2) that descends deep
underground into an SCP Foundation Containment Wing housing labeled habitats for the addon's creatures."""
from interiors import DOOR_H, GLASS, METAL, PLASTER, WOODFLOOR, WOODWALL, door, door_hole, frame, through, wall
from vmf import board

CURB = 8
OX, OY = -3080, 3560                            # outhouse & shaft center inside block (1, 2)
SHAFT = (OX - 52, OY - 40, OX + 52, OY + 40)   # 104 x 80 vertical elevator & ladder shaft
FLOOR, CEIL = -740, -560                        # 740 units deep underground (well below sewers at -240)
CONCRETE = "concrete/concretewall064a"
DARK = "concrete/concretewall008a"
STEEL = "metal/metalwall048a"
TILE = "tbmg/map/floor_light"
ROOF = "tbmg/map/slate"


def holes():
    """vertical shaft opening carved through block (1, 2) grass slab, street seal, and SCP wing ceiling"""
    x0, y0, x1, y1 = SHAFT
    return [(x0, y0, CEIL - 2, x1, y1, CURB + 3)]


def underground_keep():
    """underground volumes excluded from city.py's nodraw underground_seal"""
    x0, y0, x1, y1 = SHAFT
    return [
        (x0 - 16, y0 - 16, FLOOR - 16, x1 + 16, y1 + 16, -64),     # deep elevator shaft
        (-3196, 2988, FLOOR - 16, -1684, 4132, CEIL + 16),          # SCP Foundation containment wing
    ]


def _outhouse(v, night):
    """suspiciously slightly-too-big weathered wooden outhouse concealing the deep elevator shaft"""
    x0, y0, x1, y1 = OX - 64, OY - 64, OX + 64, OY + 64            # 128 x 128 footprint
    top = CURB + 136
    wmats = {"sides": WOODWALL, "top": WOODWALL, "bottom": WOODWALL}
    # front (south) wall with swinging wooden outhouse door
    wall(v, x0, y0, x1, y0 + 10, CURB, top, wmats, [door_hole(OX, CURB)])
    door(v, OX, y0 + 5, CURB)
    frame(v, OX - 24, OX + 24, y0 + 5, CURB)
    through(v, OX, y0 + 5, CURB)
    # crescent-moon / small upper vent slit above the door for classic outhouse look
    v.box(OX - 8, y0 - 1, CURB + 112, OX + 8, y0 + 11, CURB + 124, "tools/toolsblack", detail=True)
    # solid back, west, and east timber walls + pitched roof
    v.box(x0, y1 - 10, CURB, x1, y1, top, WOODWALL, detail=True, lm=32)
    v.box(x0, y0 + 10, CURB, x0 + 10, y1 - 10, top, WOODWALL, detail=True, lm=32)
    v.box(x1 - 10, y0 + 10, CURB, x1, y1 - 10, top, WOODWALL, detail=True, lm=32)
    v.extrude([(y0 - 14, top), (y1 + 14, top), (OY, top + 44)], x0 - 14, x1 + 14, ROOF, along="x")
    # front gravel/dirt doorstep
    v.box(OX - 44, y0 - 44, CURB, OX + 44, y0, CURB + 1, "tbmg/map/earth", detail=True, lm=32)
    # elevator call & ride buttons inside the outhouse (reachable from threshold AND while standing on the lift)
    with v.group("func_button", outputs=[("OnPressed", "tbmg_scp_elev,Toggle,,0,-1")],
                 targetname="tbmg_scp_elev_top", spawnflags=1025, wait=1.5, movedir="0 0 0", sounds=3):
        v.box(x1 - 16, y0 + 16, CURB + 46, x1 - 10, y0 + 28, CURB + 60, "tbmg/map/lamp_red")
    with v.group("func_button", outputs=[("OnPressed", "tbmg_scp_elev,Toggle,,0,-1")],
                 targetname="tbmg_scp_elev_ride_top", spawnflags=1025, wait=1.5, movedir="0 0 0", sounds=3):
        v.box(x1 - 16, OY - 8, CURB + 46, x1 - 10, OY + 8, CURB + 60, "tbmg/map/lamp_green")
    v.ent("light", origin="%d %d %d" % (OX, OY, top - 16), _light="255 232 180 %d" % (140 if night else 70),
          _quadratic_attn=1, _fifty_percent_distance=100, _zero_percent_distance=320)


def _shaft_and_elevator(v):
    """748-unit airtight concrete & steel vertical shaft with both a working elevator and backup ladder"""
    sx0, sy0, sx1, sy1 = SHAFT
    # airtight shaft walls from CEIL (-560) up to -64 (and east side open at bottom FLOOR..-560 into lobby!)
    v.box(sx0 - 16, sy0 - 16, FLOOR - 16, sx0, sy1 + 16, -64, DARK, detail=False, lm=64)
    v.box(sx1, sy0 - 16, CEIL, sx1 + 16, sy1 + 16, -64, DARK, detail=False, lm=64)
    v.box(sx0, sy0 - 16, FLOOR - 16, sx1, sy0, -64, DARK, detail=False, lm=64)
    v.box(sx0, sy1, FLOOR - 16, sx1, sy1 + 16, -64, DARK, detail=False, lm=64)
    # bottom shaft floor pad flush with SCP lobby FLOOR
    v.box(sx0 - 16, sy0 - 16, FLOOR - 16, sx1 + 16, sy1 + 16, FLOOR, CONCRETE, detail=False, lm=32)

    # full-height backup maintenance ladder tucked along the west wall of the shaft (never softlocks!)
    v.box(sx0, OY - 16, FLOOR, sx0 + 6, OY + 16, CURB + 6, "tools/toolsinvisibleladder", detail=False)
    for dy in (-16, 14):
        v.box(sx0, OY + dy, FLOOR, sx0 + 3, OY + dy + 2, CURB, STEEL, detail=True, lm=64)
    for rz in range(FLOOR + 16, CURB, 24):
        v.box(sx0, OY - 14, rz, sx0 + 3, OY + 14, rz + 3, STEEL, detail=True, lm=64)

    # working vertical industrial elevator car (starts at top z = CURB, descends 748 units to FLOOR = -740)
    # car spans z = 0..100 (height = 100); movedir = "90 0 0" (down); travel = 100 - lip = 748 => lip = -648
    ex0, ey0, ex1, ey1 = sx0 + 20, sy0 + 4, sx1 - 4, sy1 - 4
    with v.group("func_door", targetname="tbmg_scp_elev", movedir="90 0 0", speed=190, wait=-1, lip=-648,
                 spawnflags=0, noise1="plats/elevbell1.wav", noise2="plats/elevator_stop1.wav", dmg=0, forceclosed=0):
        v.box(ex0, ey0, 0, ex1, ey1, CURB, STEEL)                                        # floor deck
        v.box(ex0, ey0, CURB + 94, ex1, ey1, CURB + 100, STEEL)                          # ceiling frame
        for px, py in ((ex0, ey0), (ex0, ey1 - 4), (ex1 - 4, ey0), (ex1 - 4, ey1 - 4)):  # 4 corner posts
            v.box(px, py, CURB, px + 4, py + 4, CURB + 94, STEEL)
        v.box(ex0, ey1 - 3, CURB + 32, ex1, ey1, CURB + 38, "tbmg/map/scp_hazard")       # back rail
    # elevator call button in the bottom lobby + ride-up button reachable while standing on the lift at the bottom
    with v.group("func_button", outputs=[("OnPressed", "tbmg_scp_elev,Toggle,,0,-1")],
                 targetname="tbmg_scp_elev_bot", spawnflags=1025, wait=1.5, movedir="0 0 0", sounds=3):
        v.box(sx1 + 2, sy0 - 16, FLOOR + 46, sx1 + 14, sy0 - 10, FLOOR + 60, "tbmg/map/lamp_green")
    with v.group("func_button", outputs=[("OnPressed", "tbmg_scp_elev,Toggle,,0,-1")],
                 targetname="tbmg_scp_elev_ride_bot", spawnflags=1025, wait=1.5, movedir="0 0 0", sounds=3):
        v.box(sx1 - 24, sy0, FLOOR + 46, sx1 - 12, sy0 + 4, FLOOR + 60, "tbmg/map/lamp_green")
    for lz in (-160, -340, -520):
        v.ent("light", origin="%d %d %d" % (OX + 10, OY, lz), _light="190 225 255 110",
              _quadratic_attn=1, _fifty_percent_distance=140, _zero_percent_distance=420)


def _chamber_front(v, idx, x0, x1, wall_y, south_side, placard_key):
    """builds the corridor-facing observation glass, blast door, access button, and SCP placard for one chamber"""
    # `south_side=True` means the chamber is SOUTH of the corridor (corridor is at y > wall_y)
    # `south_side=False` means the chamber is NORTH of the corridor (corridor is at y < wall_y)
    hy0, hy1 = wall_y - 8, wall_y + 8
    dx = x0 + 78                                        # blast door center
    gx0, gx1 = x0 + 148, x1 - 32                        # wide reinforced observation window
    cmats = {"sides": CONCRETE, "top": CONCRETE, "bottom": CONCRETE}
    holes = [(dx - 32, dx + 32, FLOOR, FLOOR + 112), (gx0, gx1, FLOOR + 38, FLOOR + 130)]
    wall(v, x0, hy0, x1, hy1, FLOOR, CEIL, cmats, holes)
    # observation glass pane + steel sill
    v.box(gx0, wall_y - 2, FLOOR + 38, gx1, wall_y + 2, FLOOR + 130, GLASS, detail=True, lm=16)
    v.box(gx0, hy0 - 2, FLOOR + 34, gx1, hy1 + 2, FLOOR + 38, STEEL, detail=True, lm=16)
    # heavy sliding steel SCP blast door + toggle button on the corridor side
    out = 1 if south_side else -1
    door_name = "tbmg_scp_door_%d" % idx
    dy0, dy1 = sorted((wall_y + out * 8, wall_y + out * 14))
    with v.group("func_door", targetname=door_name, movedir="0 0 0", speed=72, wait=-1, lip=4,
                 spawnflags=0, noise1="doors/doormove3.wav", noise2="doors/doorstop1.wav", dmg=0, forceclosed=0):
        v.box(dx - 34, dy0, FLOOR, dx + 34, dy1, FLOOR + 114, STEEL)
        v.box(dx - 34, dy0, FLOOR + 44, dx + 34, dy1, FLOOR + 54, "tbmg/map/scp_hazard")
    by0, by1 = sorted((wall_y + out * 8, wall_y + out * 12))
    with v.group("func_button", outputs=[("OnPressed", "%s,Toggle,,0,-1" % door_name)],
                 targetname=door_name + "_btn", spawnflags=1025, wait=1, movedir="0 0 0", sounds=3):
        v.box(dx - 52, by0, FLOOR + 52, dx - 40, by1, FLOOR + 66, "tbmg/map/lamp_red")
    # crisp readable SCP containment placard mounted prominently above the viewing window facing the corridor
    face = "n" if south_side else "s"
    board(v, "tbmg/map/" + placard_key, (gx0 + gx1) // 2, wall_y + out * 10, FLOOR + 134, 152, 42, face, pixels=(512, 128))
    # also a smaller eye-level placard right beside the blast door
    board(v, "tbmg/map/" + placard_key, dx + 74, wall_y + out * 10, FLOOR + 62, 68, 28, face, pixels=(512, 128))


def _facility(v, rng, night):
    """Deep underground SCP Foundation Sector-TBMG: security lobby, main industrial corridor,
    and 6 labeled containment chambers with creature-specific habitats."""
    wx0, wx1 = -3180, -1700
    cy0, cy1 = 3460, 3660                              # main E-W corridor (200 wide)
    ny0, ny1 = 3676, 4116                              # north row of 3 chambers (440 deep)
    sy0, sy1 = 3004, 3444                              # south row of 3 chambers (440 deep)
    sx0, sy_lo, sx1, sy_hi = SHAFT

    # ---- airtight outer shell of the entire SCP wing (solid world brushes)
    v.box(wx0 - 16, sy0 - 16, FLOOR - 16, wx1 + 16, ny1 + 16, FLOOR, {"top": CONCRETE, "sides": DARK}, detail=False, lm=48)
    v.carve(wx0 - 16, sy0 - 16, CEIL, wx1 + 16, ny1 + 16, CEIL + 16, DARK, detail=False, lm=48)
    # outer perimeter walls (west lobby wall, east dead-end wall, north wall, south wall)
    v.box(wx0 - 16, sy0 - 16, FLOOR, wx0, ny1 + 16, CEIL, DARK, detail=False, lm=48)
    v.box(wx1, sy0 - 16, FLOOR, wx1 + 16, ny1 + 16, CEIL, DARK, detail=False, lm=48)
    v.box(wx0, ny1, FLOOR, wx1, ny1 + 16, CEIL, DARK, detail=False, lm=48)
    v.box(wx0, sy0 - 16, FLOOR, wx1, sy0, CEIL, DARK, detail=False, lm=48)
    # close off empty west corners next to the elevator lobby so the lobby is neat and clean
    v.box(wx0, ny0 - 16, FLOOR, -2960, ny1, CEIL, DARK, detail=False, lm=48)
    v.box(wx0, sy0, FLOOR, -2960, sy1 + 16, CEIL, DARK, detail=False, lm=48)

    # ---- SCP Lobby & Main Industrial Hallway details
    # SCP Foundation site banner on the east end wall & lobby wall facing the elevator
    board(v, "tbmg/map/scp_banner", wx1 - 2, (cy0 + cy1) // 2, FLOOR + 68, 172, 44, "w", pixels=(512, 128))
    board(v, "tbmg/map/scp_banner", -2962, cy1 - 2, FLOOR + 116, 160, 40, "s", pixels=(512, 128))
    # yellow-black hazard floor trim strips along both corridor edges + steel rib arches + overhead fluorescent lights
    v.box(-2960, cy0 + 2, FLOOR, wx1, cy0 + 12, FLOOR + 1, "tbmg/map/scp_hazard", detail=True, lm=32)
    v.box(-2960, cy1 - 12, FLOOR, wx1, cy1 - 2, FLOOR + 1, "tbmg/map/scp_hazard", detail=True, lm=32)
    for rx in range(-2960, wx1 + 1, 210):
        v.box(rx - 6, cy0, FLOOR, rx + 6, cy0 + 10, CEIL, STEEL, detail=True, lm=32)
        v.box(rx - 6, cy1 - 10, FLOOR, rx + 6, cy1, CEIL, STEEL, detail=True, lm=32)
        v.box(rx - 6, cy0, CEIL - 12, rx + 6, cy1, CEIL, STEEL, detail=True, lm=32)
    for lx in (-3040, -2840, -2540, -2240, -1940, -1760):
        v.box(lx - 24, (cy0 + cy1) // 2 - 8, CEIL - 4, lx + 24, (cy0 + cy1) // 2 + 8, CEIL, "tbmg/map/trim", detail=True, lm=8)
        v.ent("light", origin="%d %d %d" % (lx, (cy0 + cy1) // 2, CEIL - 22), _light="220 236 255 210",
              _quadratic_attn=1, _fifty_percent_distance=200, _zero_percent_distance=600)
        v.node(lx, (cy0 + cy1) // 2, FLOOR + 8)

    # ---- 6 CONTAINMENT CHAMBERS (3 north, 3 south), each 420 wide x 440 deep
    cols = [(-2960, -2540), (-2540, -2120), (-2120, -1700)]
    # dividing walls between chambers
    for dx in (-2540, -2120):
        v.box(dx - 8, ny0, FLOOR, dx + 8, ny1, CEIL, CONCRETE, detail=False, lm=48)
        v.box(dx - 8, sy0, FLOOR, dx + 8, sy1, CEIL, CONCRETE, detail=False, lm=48)

    # 1. NORTH-WEST — SCP-TBMG-01: JUNIPER THE DRAGON (Volcanic Rocky Lair)
    a, b = cols[0]
    _chamber_front(v, 1, a, b, cy1 + 8, False, "scp_01")
    v.box(a + 8, ny0, FLOOR, b - 8, ny1, FLOOR + 4, "tbmg/map/crag", detail=True, lm=32)
    # volcanic basalt rock ledges + glowing lava fissures
    v.box(a + 40, ny1 - 150, FLOOR + 4, a + 190, ny1 - 16, FLOOR + 44, "tbmg/map/crag", detail=True, lm=32)
    v.box(b - 170, ny1 - 120, FLOOR + 4, b - 24, ny1 - 16, FLOOR + 28, "tbmg/map/crag", detail=True, lm=32)
    v.box(a + 120, ny0 + 140, FLOOR + 4, b - 90, ny0 + 186, FLOOR + 7, "tbmg/map/orange", detail=True, lm=16)
    v.box(a + 210, ny0 + 90, FLOOR + 4, a + 246, ny1 - 80, FLOOR + 7, "tbmg/map/potion_red", detail=True, lm=16)
    v.static("models/props_wasteland/rockgranite03b.mdl", a + 90, ny0 + 230, FLOOR + 8, 40)
    v.ent("light", origin="%d %d %d" % ((a + b) // 2, (ny0 + ny1) // 2, CEIL - 28), _light="255 110 38 280",
          _quadratic_attn=1, _fifty_percent_distance=200, _zero_percent_distance=580)
    v.node((a + b) // 2, (ny0 + ny1) // 2, FLOOR + 12)

    # 2. NORTH-CENTER — SCP-TBMG-02: HYDRA & PLANT BARNACLES (Humid Swamp Biome)
    a, b = cols[1]
    _chamber_front(v, 2, a, b, cy1 + 8, False, "scp_02")
    v.box(a + 8, ny0, FLOOR, b - 8, ny1, FLOOR + 4, "tbmg/map/sludge", detail=True, lm=32)
    # shallow swamp water pool + mossy ceiling rock overhang for barnacles + swamp foliage
    v.box(a + 60, ny0 + 100, FLOOR + 4, b - 60, ny1 - 60, FLOOR + 14,
          {"top": ("tbmg/map/creek", "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5")}, lm=48)
    v.box(a + 90, ny0 + 130, CEIL - 26, b - 90, ny1 - 90, CEIL, "concrete/concretewall013a", detail=True, lm=32)
    for bx, by in ((a + 50, ny1 - 50), (b - 50, ny1 - 70), (a + 180, ny1 - 36)):
        v.static("models/props_foliage/bush2.mdl", bx, by, FLOOR + 6, rng.randint(0, 359), solid=0)
    v.ent("light", origin="%d %d %d" % ((a + b) // 2, (ny0 + ny1) // 2, CEIL - 36), _light="105 228 132 230",
          _quadratic_attn=1, _fifty_percent_distance=200, _zero_percent_distance=560)
    v.node((a + b) // 2, ny0 + 60, FLOOR + 12)

    # 3. NORTH-EAST — SCP-TBMG-03: SAND BARNACLE (Arid Desert Sand Pit)
    a, b = cols[2]
    _chamber_front(v, 3, a, b, cy1 + 8, False, "scp_03")
    v.box(a + 8, ny0, FLOOR, b - 8, ny1, FLOOR + 8, "tbmg/map/hay", detail=True, lm=32)
    # sloped sand dune mounds + desert rocks + overhead heat lamps
    v.box(a + 60, ny1 - 150, FLOOR + 8, b - 80, ny1 - 20, FLOOR + 22, "tbmg/map/hay", detail=True, lm=32)
    v.box(a + 140, ny0 + 140, FLOOR + 8, b - 110, ny0 + 250, FLOOR + 16, "tbmg/map/earth", detail=True, lm=32)
    v.static("models/props_wasteland/rockgranite03b.mdl", b - 80, ny1 - 80, FLOOR + 20, 120)
    v.box((a + b) // 2 - 48, (ny0 + ny1) // 2 - 14, CEIL - 12, (a + b) // 2 + 48, (ny0 + ny1) // 2 + 14, CEIL, "tbmg/map/orange", detail=True)
    v.ent("light", origin="%d %d %d" % ((a + b) // 2, (ny0 + ny1) // 2, CEIL - 24), _light="255 210 120 290",
          _quadratic_attn=1, _fifty_percent_distance=220, _zero_percent_distance=600)
    v.node((a + b) // 2, (ny0 + ny1) // 2, FLOOR + 16)

    # 4. SOUTH-WEST — SCP-TBMG-04: VENUS FLYTRAP & CARNIVOROUS FLORA (Botanical Bio-Dome)
    a, b = cols[0]
    _chamber_front(v, 4, a, b, cy0 - 8, True, "scp_04")
    v.box(a + 8, sy0, FLOOR, b - 8, sy1, FLOOR + 4, "tbmg/map/grass", detail=True, lm=32)
    # raised botanical soil planter beds + dense greenery + UV grow-light bars
    v.box(a + 44, sy0 + 40, FLOOR + 4, a + 190, sy0 + 200, FLOOR + 18, {"top": "tbmg/map/field", "sides": WOODWALL}, detail=True, lm=32)
    v.box(b - 190, sy0 + 40, FLOOR + 4, b - 44, sy0 + 200, FLOOR + 18, {"top": "tbmg/map/field", "sides": WOODWALL}, detail=True, lm=32)
    for bx, by in ((a + 110, sy0 + 120), (b - 110, sy0 + 120), ((a + b) // 2, sy0 + 250), (a + 70, sy0 + 290)):
        v.static("models/props_foliage/bush2.mdl", bx, by, FLOOR + 16, rng.randint(0, 359), solid=0)
    v.box((a + b) // 2 - 80, (sy0 + sy1) // 2 - 8, CEIL - 8, (a + b) // 2 + 80, (sy0 + sy1) // 2 + 8, CEIL, "tbmg/map/potion_green", detail=True)
    v.ent("light", origin="%d %d %d" % ((a + b) // 2, (sy0 + sy1) // 2, CEIL - 22), _light="195 255 180 260",
          _quadratic_attn=1, _fifty_percent_distance=220, _zero_percent_distance=600)
    v.node((a + b) // 2, sy1 - 70, FLOOR + 12)

    # 5. SOUTH-CENTER — SCP-TBMG-05: THE BLACK & MISSING FIGURES (Void Anomaly Cell)
    a, b = cols[1]
    _chamber_front(v, 5, a, b, cy0 - 8, True, "scp_05")
    # pitch-black void lining on interior walls & floor with stark hazard boundary square
    v.box(a + 8, sy0, FLOOR, b - 8, sy1, FLOOR + 3, "tools/toolsblack", detail=True, lm=32)
    v.box(a + 8, sy0, FLOOR + 3, b - 8, sy0 + 4, CEIL, "tools/toolsblack", detail=True, lm=32)
    v.box(a + 8, sy0 + 4, FLOOR + 3, a + 12, sy1, CEIL, "tools/toolsblack", detail=True, lm=32)
    v.box(b - 12, sy0 + 4, FLOOR + 3, b - 8, sy1, CEIL, "tools/toolsblack", detail=True, lm=32)
    v.box(a + 110, sy0 + 110, FLOOR + 3, b - 110, sy1 - 110, FLOOR + 4, "tbmg/map/scp_hazard", detail=True, lm=32)
    v.box(a + 122, sy0 + 122, FLOOR + 4, b - 122, sy1 - 122, FLOOR + 5, "tools/toolsblack", detail=True, lm=32)
    v.ent("light_spot", origin="%d %d %d" % ((a + b) // 2, (sy0 + sy1) // 2, CEIL - 16), angles="-90 0 0", pitch=-90,
          _cone=48, _inner_cone=24, _exponent=1, _light="145 180 255 240", _quadratic_attn=1,
          _fifty_percent_distance=160, _zero_percent_distance=460)
    v.node((a + b) // 2, (sy0 + sy1) // 2, FLOOR + 12)

    # 6. SOUTH-EAST — SCP-TBMG-06: ANGEL & ANOMALOUS HEADCRABS / LIKE-LIKE (Sterile Bio-Containment)
    a, b = cols[2]
    _chamber_front(v, 6, a, b, cy0 - 8, True, "scp_06")
    v.box(a + 8, sy0, FLOOR, b - 8, sy1, FLOOR + 4, TILE, detail=True, lm=32)
    # sterile white observation plinth, containment specimen table, and clean clinical illumination
    v.box((a + b) // 2 - 48, sy0 + 150, FLOOR + 4, (a + b) // 2 + 48, sy0 + 246, FLOOR + 14, "tbmg/map/trim", detail=True, lm=16)
    v.box(a + 40, sy0 + 40, FLOOR + 4, a + 150, sy0 + 84, FLOOR + 36, STEEL, detail=True, lm=16)
    v.box(b - 130, sy0 + 40, FLOOR + 4, b - 40, sy0 + 84, FLOOR + 36, STEEL, detail=True, lm=16)
    v.box(a + 8, sy0, FLOOR + 4, b - 8, sy0 + 16, FLOOR + 5, "tbmg/map/scp_hazard", detail=True, lm=32)
    v.ent("light", origin="%d %d %d" % ((a + b) // 2, (sy0 + sy1) // 2, CEIL - 20), _light="236 246 255 260",
          _quadratic_attn=1, _fifty_percent_distance=220, _zero_percent_distance=600)
    v.node((a + b) // 2, (sy0 + sy1) // 2, FLOOR + 16)


def build(v, rng, ix0, iy0, ix1, iy1, night, tree):
    """Wooded grove with a hidden oversized fake outhouse and deep underground SCP Foundation facility"""
    # winding dirt trail from the south sidewalk into the grove clearing around the outhouse
    v.box(OX - 40, iy0, CURB, OX + 40, OY - 64, CURB + 1, "tbmg/map/earth", detail=True, lm=64)
    # dense grove of pine & deciduous trees + undergrowth bushes hiding the outhouse from the street
    models = ["tree_pine05", "tree_pine06", "tree_deciduous_02a", "tree_deciduous_03a", "tree_poplar_01"]
    placed = 0
    tries = 0
    while placed < 34 and tries < 400:
        tries += 1
        x = rng.randint(ix0 + 120, ix1 - 120)
        y = rng.randint(iy0 + 120, iy1 - 120)
        # keep clear of the outhouse footprint and the narrow dirt trail approaching its door
        if abs(x - OX) < 170 and abs(y - OY) < 170:
            continue
        if abs(x - OX) < 110 and iy0 <= y <= OY:
            continue
        tree(v, rng, x, y, CURB, rng.choice(models))
        placed += 1
    for _ in range(18):
        x = rng.randint(ix0 + 100, ix1 - 100)
        y = rng.randint(iy0 + 100, iy1 - 100)
        if abs(x - OX) < 120 and abs(y - OY) < 120:
            continue
        v.static("models/props_foliage/bush2.mdl", x, y, CURB, rng.randint(0, 359), solid=0)
    # surface nav nodes leading to the outhouse door
    v.node(OX, iy0 + 120, CURB + 8)
    v.node(OX, OY - 110, CURB + 8)
    _outhouse(v, night)
    _shaft_and_elevator(v)
    _facility(v, rng, night)
