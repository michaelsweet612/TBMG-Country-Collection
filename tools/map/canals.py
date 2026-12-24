"""The concrete canal south of the city: sludge ledges, murky water, ditch inflow spillway, drain mouths, ramps and bridges."""

# the inside of the canal: x0, y0, x1, y1.  Only the south canal (next to the countryside) is kept.
CANALS = [(-8000, -6000, 8000, -5232)]
INFLOW = (-4990, -4690)                         # where the countryside ditch flows straight into the south canal
DEPTH, LEDGE, WALL = 320, 192, 64
RAMP = 112                              # how wide a ramp is; the rest of the ledge stays walkable beside it
ROAD_X = -1100                                  # the road out crosses the canal here
FOOT_X = [-5200, 2600, 6000]                    # footbridges
RAMPS = [(-3900, -3000, "north"), (4200, 3300, "south")]      # (top x, bottom x, which ledge)

CONCRETE, DARK, WETWALL = "concrete/concretewall064a", "concrete/concretewall008a", "concrete/concretewall013a"
METAL, RUST = "metal/metalwall026a", "metal/metalwall048a"
WATER = "nature/water_canals_city_murky"


def outside(canal):
    """the ground the canal takes up, walls and all"""
    x0, y0, x1, y1 = canal
    return (x0 - WALL, y0 - WALL, x1 + WALL, y1 + WALL)


def railing(v, x0, x1, y, gaps):
    spans, at = [], x0
    for a, b in sorted(gaps):
        if a > at:
            spans.append((at, a))
        at = max(at, b)
    if x1 > at:
        spans.append((at, x1))
    for a, b in spans:
        v.box(a, y - 2, 46, b, y + 2, 50, RUST, detail=True)
        for x in range(int(a), int(b), 144):
            v.box(x, y - 2, 8, x + 4, y + 2, 46, RUST, detail=True)


def footbridge(v, x, y0, y1):
    """a narrow deck on a shallow steel arch, like the ones over the City 17 canals"""
    with v.group("func_brush", Solidity=2, StartDisabled=0):
        v.box(x - 56, y0 - WALL, -10, x + 56, y1 + WALL, 9, {"top": "tbmg/map/lot", "sides": CONCRETE, "bottom": DARK}, detail=True)
        mid, half = (y0 + y1) / 2, (y1 - y0) / 2
        arch = [(y0 + (y1 - y0) * i / 8, -40 - 110 * ((y0 + (y1 - y0) * i / 8 - mid) / half) ** 2) for i in range(9)]
        for side in (-52, 44):
            for p, q in zip(arch, arch[1:]):
                v.beam(x + side, x + side + 8, p, q, 10, RUST)
            for i, (y, z) in enumerate(arch):
                v.box(x + side + 2, y - 3, z, x + side + 6, y + 3, -10, RUST, detail=True)
                if i < 8:                                                  # a brace to the next post
                    ny, nz = arch[i + 1]
                    v.beam(x + side + 2, x + side + 6, (y, z) if i % 2 else (y, -12), (ny, -12) if i % 2 else (ny, nz), 5, RUST)
        for side in (-54, 50):
            v.box(x + side, y0 - WALL, 46, x + side + 4, y1 + WALL, 50, RUST, detail=True)
            for y in range(int(y0 - WALL), int(y1 + WALL), 80):
                v.box(x + side, y, 9, x + side + 4, y + 4, 46, RUST, detail=True)


def road_bridge(v, y0, y1, road):
    """the road out carried over the canal: a slab, parapets and a deep arch"""
    x = ROAD_X
    v.box(x - 256, y0 - WALL, -40, x + 256, y1 + WALL, 2, {"top": road, "sides": CONCRETE, "bottom": DARK}, detail=True, lm=32)
    with v.group("func_brush", Solidity=2, StartDisabled=0):
        for side in (-272, 256):
            v.box(x + side, y0 - WALL, -40, x + side + 16, y1 + WALL, 44, CONCRETE, detail=True)
        mid, half = (y0 + y1) / 2, (y1 - y0) / 2
        arch = [(y0 + (y1 - y0) * i / 10, -70 - 190 * ((y0 + (y1 - y0) * i / 10 - mid) / half) ** 2) for i in range(11)]
        for cx in (-240, -8, 224):
            for p, q in zip(arch, arch[1:]):
                v.beam(x + cx, x + cx + 16, p, q, 22, RUST)
            for y, z in arch:
                v.box(x + cx + 4, y - 6, z, x + cx + 12, y + 6, -40, RUST, detail=True)


def drain(v, x, wall_y, out, lit):
    """a drain mouth with a grate, on the wall at wall_y; `out` is which way is into the canal (+1 north)"""
    z = -DEPTH + 108
    a, b = sorted((wall_y, wall_y + out * 44))
    v.pipe(x, a, b, z, 72, 94, CONCRETE)
    a, b = sorted((wall_y, wall_y + out * 3))
    v.box(x - 70, a, z - 70, x + 70, b, z + 70, "tools/toolsblack", detail=True)
    a, b = sorted((wall_y + out * 26, wall_y + out * 30))
    v.grate(x - 66, a, z - 66, x + 66, b, z + 66)
    if lit:                                                            # something red glows inside one or two
        v.ent("light", origin="%d %d %d" % (x, wall_y + out * 16, z), _light="255 40 30 120", _quadratic_attn=1,
              _fifty_percent_distance=80, _zero_percent_distance=260)


def build(v, rng, night, road):
    for n, (x0, y0, x1, y1) in enumerate(CANALS):
        floor, bed = -DEPTH, -DEPTH - 48
        ledge = {"top": "tbmg/map/sludge", "sides": WETWALL}
        v.box(x0, y0, bed - 64, x1, y0 + LEDGE, floor, ledge, lm=48)
        v.box(x0, y1 - LEDGE, bed - 64, x1, y1, floor, ledge, lm=48)
        v.box(x0, y0 + LEDGE, bed - 64, x1, y1 - LEDGE, bed, {"top": "tbmg/map/sludge"}, lm=64)
        v.box(x0, y0 + LEDGE, bed, x1, y1 - LEDGE, floor - 10, {"top": (WATER, "[1 0 0 0] 0.25", "[0 -1 0 0] 0.25")}, lm=64)
        walls = {"sides": CONCRETE, "top": CONCRETE}
        # south wall: split around the countryside ditch inflow spillway at INFLOW
        ix0, ix1 = INFLOW
        v.box(x0 - WALL, y0 - WALL, bed - 64, ix0 + 24, y0, 0, walls, lm=48)
        v.box(ix1 - 24, y0 - WALL, bed - 64, x1 + WALL, y0, 0, walls, lm=48)
        v.box(ix0 + 24, y0 - WALL, bed - 64, ix1 - 24, y0, -64, walls, lm=48)
        # water flowing through the spillway notch and cascading down into the south canal
        v.box(ix0 + 24, y0 - WALL, -64, ix1 - 24, y0 + 10, -16,
              {"top": ("tbmg/map/creek", "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5")}, lm=64)
        for sx in (ix0, ix1 - 24):
            v.box(sx, y0 - WALL, 0, sx + 24, y0, 44, CONCRETE, detail=True, lm=32)
            v.box(sx, y0, floor, sx + 24, y0 + 20, 0, DARK, detail=True, lm=32)
        v.box(ix0 + 28, y0, floor, ix1 - 28, y0 + 14, -16, "tbmg/map/creek", detail=True, lm=64)
        v.box(ix0 + 28, y0 + 14, floor, ix1 - 28, y0 + LEDGE, floor + 4,
              {"top": ("tbmg/map/creek", "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5")}, detail=True, lm=64)
        v.box(x0 - WALL, y1, bed - 64, x1 + WALL, y1 + WALL, 0, walls, lm=48)
        v.box(x0 - WALL, y0, bed - 64, x0, y1, 0, walls, lm=48)
        v.box(x1, y0, bed - 64, x1 + WALL, y1, 0, walls, lm=48)
        for y in (y0, y1 - 6):                                         # a dark tide line along both walls
            v.box(x0, y, floor, x1, y + 6, floor + 56, DARK, detail=True)
        # the lip along the top, and railings with gaps where you can get down or across
        gaps = {"north": [], "south": [(ix0 - 8, ix1 + 8)]}
        for top, bottom, side in RAMPS:
            gaps[side].append(tuple(sorted((top - 200 if top < bottom else top + 200, top))))
        for x in FOOT_X:
            for side in gaps:
                gaps[side].append((x - 60, x + 60))
        for side in gaps:
            gaps[side].append((ROAD_X - 272, ROAD_X + 272))
        with v.group("func_brush", Solidity=2, StartDisabled=0):
            for side, y in (("south", y0 - 40), ("north", y1 + 40)):
                railing(v, x0 - WALL, x1 + WALL, y, gaps[side])
        for side, y in (("south", y0 - 40), ("north", y1 + 40)):
            lip = (y0 - WALL, y0) if side == "south" else (y1, y1 + WALL)
            spans = ((x0 - WALL, ix0), (ix1, ROAD_X - 256), (ROAD_X + 256, x1 + WALL)) if side == "south" \
                else ((x0 - WALL, ROAD_X - 256), (ROAD_X + 256, x1 + WALL))
            for a, b in spans:
                v.box(a, lip[0], 0, b, lip[1], 8, CONCRETE, detail=True)
        for top, bottom, side in RAMPS:                                # ramps down to the ledges
            a, b = (y1 - RAMP, y1) if side == "north" else (y0, y0 + RAMP)
            if top < bottom:
                v.ramp(top, bottom, a, b, 0, floor, "tbmg/map/lot", CONCRETE)
                v.box(top - 200, a, -24, top, b, 0, {"top": "tbmg/map/lot", "sides": CONCRETE, "bottom": CONCRETE}, detail=True)
            else:                                                      # the same, going down westwards
                v.extrude([(top, floor), (top, 0), (bottom, floor)], a, b, "tbmg/map/lot", along="y")
                v.box(top, a, -24, top + 200, b, 0, {"top": "tbmg/map/lot", "sides": CONCRETE, "bottom": CONCRETE}, detail=True)
        for x in FOOT_X:
            footbridge(v, x, y0, y1)
        road_bridge(v, y0, y1, road)
        with v.group("func_brush", Solidity=2, StartDisabled=0):
            for i, x in enumerate((-6600, -4500, -2200, 700, 3600, 6800)):
                south = i % 2 == n % 2
                drain(v, x, y0 if south else y1, 1 if south else -1, lit=i in (1, 3))
        v.ent("env_cubemap", origin="%d %d %d" % (ROAD_X - 500, (y0 + y1) // 2, floor + 96))
        if night:
            for x in range(x0 + 500, x1, 1500):
                v.ent("light", origin="%d %d %d" % (x, (y0 + y1) // 2, floor + 150), _light="255 200 130 160", _quadratic_attn=1,
                      _fifty_percent_distance=250, _zero_percent_distance=800)
