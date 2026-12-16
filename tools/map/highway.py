"""The highway: a ring of two one-way carriageways with a grass ditch between them, and four interchanges
where the roads out of the city cross over on bridges, with slip roads down and up and DO NOT ENTER signs.

Across the ring, measured outwards from its middle line:
    -800..-704  grass shoulder      -704..-192  inner carriageway, traffic going clockwise
    -192..192   the ditch            192..704   outer carriageway, going anticlockwise     704..800  shoulder
"""
import math

from vmf import board, strip

RING, BEND = 12200, 4500                # the straights are at +-RING, the corners turn this tightly
MED, EDGE, FOOT = 192, 704, 800         # half the ditch; outer edge of the road; foot of the shoulder
LANES = EDGE - MED                      # one carriageway: two lanes
INNER, OUTER = RING - FOOT, RING + FOOT
DECK = 48                               # how high the road runs
BRIDGE, THICK = 272, 32                 # the top of the bridges, and how thick they are
START = 9400                            # where the roads out start to climb, out from the middle
SLIP = 320                              # width of a slip road
REACH = 3200                            # how far along the highway a slip road goes
# the interchanges: the point on the city side, the way out, and the way the outer traffic goes
JUNCTIONS = [((0, 2200), (1, 0), (0, 1)), ((-1100, 0), (0, 1), (-1, 0)), ((0, 2200), (-1, 0), (0, -1)), ((-1100, 0), (0, -1), (1, 0))]
CONCRETE, STEEL = "concrete/concretewall064a", "metal/metalwall048a"


def busy(x, y, pad=0):
    """is this spot taken by an interchange?"""
    for (cx, cy), o, a in JUNCTIONS:
        u = (x - cx) * o[0] + (y - cy) * o[1]
        w = (x - cx) * a[0] + (y - cy) * a[1]
        if (u > START - 100 - pad and abs(w) < 340 + pad) or (u > 10750 - pad and abs(w) < REACH + 100 + pad):
            return True
    return False


def path():
    """points round the middle of the ring, going anticlockwise"""
    c = RING - BEND
    pts = []

    def line(x0, y0, x1, y1):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) // 1750))
        for i in range(n):
            pts.append((x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n))

    def arc(cx, cy, a0):
        for i in range(14):
            a = math.radians(a0 + 90 * i / 14)
            pts.append((cx + BEND * math.cos(a), cy + BEND * math.sin(a)))
    line(RING, -c, RING, 2200)
    line(RING, 2200, RING, c)
    arc(c, c, 0)
    line(c, RING, -1100, RING)
    line(-1100, RING, -c, RING)
    arc(-c, c, 90)
    line(-RING, c, -RING, 2200)
    line(-RING, 2200, -RING, -c)
    arc(-c, -c, 180)
    line(-c, -RING, -1100, -RING)
    line(-1100, -RING, c, -RING)
    arc(c, -c, 270)
    return pts


def one_way(v, x, y, z, dx, dy):
    """tells the traffic which way this bit of road goes (sv_tbmg_roadfind.lua)"""
    v.ent("info_target", targetname="tbmg_oneway", origin="%d %d %d" % (x, y, z + 8),
          angles="0 %d 0" % (round(math.degrees(math.atan2(dy, dx))) % 360))


def ring(v):
    pts = path()
    n = len(pts)

    def at(i, off):
        (ax, ay), (bx, by), (cx, cy) = pts[i - 1], pts[i], pts[(i + 1) % n]
        dx, dy = cx - ax, cy - ay
        l = math.hypot(dx, dy)
        return (round(bx + dy / l * off), round(by - dx / l * off))
    for i in range(n):
        j = (i + 1) % n
        (ax, ay), (bx, by) = pts[i], pts[j]
        l = math.hypot(bx - ax, by - ay)
        dx, dy = (bx - ax) / l, (by - ay) / l
        rx, ry = dy, -dx                                              # to the right of the way round
        band = lambda a, b: [at(i, a), at(j, a), at(j, b), at(i, b)]
        for a in (-EDGE, MED):                                        # the two carriageways
            u = "[%g %g 0 %g] 1" % (rx, ry, -((ax + rx * a) * rx + (ay + ry * a) * ry))
            w = "[%g %g 0 %g] 1" % (dx, dy, -(ax * dx + ay * dy))
            v.prism(band(a, a + LANES), 0, DECK, ("tbmg/map/highway", u, w), CONCRETE, lm=64)
        # grass banks: down into the ditch and up again, and down to the fields either side
        across = lambda x, y: (x - ax) * rx + (y - ay) * ry
        v.terrain(band(-MED, MED), 0, lambda x, y: DECK * min(1, abs(across(x, y)) / MED), "tbmg/map/yard", power=2)
        v.terrain(band(-FOOT, -EDGE), 0, lambda x, y: DECK * max(0, min(1, (FOOT + across(x, y)) / (FOOT - EDGE))), "tbmg/map/yard", power=2)
        v.terrain(band(EDGE, FOOT), 0, lambda x, y: DECK * max(0, min(1, (FOOT - across(x, y)) / (FOOT - EDGE))), "tbmg/map/yard", power=2)
        # a crash barrier along the outside edge
        mx, my = (ax + bx) / 2 + rx * (EDGE + 8), (ay + by) / 2 + ry * (EDGE + 8)
        if not busy(mx, my, 700):
            v.prism(band(EDGE + 6, EDGE + 10), DECK + 26, DECK + 38, STEEL, STEEL, detail=True)
            for px, py in (at(i, EDGE + 14), (mx + rx * 6, my + ry * 6)):
                v.box(round(px) - 3, round(py) - 3, 0, round(px) + 3, round(py) + 3, DECK + 34, STEEL, detail=True)
        # which way each carriageway goes
        for off, way in ((MED + LANES // 2, 1), (-MED - LANES // 2, -1)):
            for t in ([0.5] if l < 1200 else [0.25, 0.75]):
                one_way(v, ax + dx * l * t + rx * off, ay + dy * l * t + ry * off, DECK, dx * way, dy * way)
    return pts


def face_to(dx, dy):
    """which side of a sign to paint so that it looks towards (dx, dy)"""
    return ("e" if dx > 0 else "w") if abs(dx) > abs(dy) else ("n" if dy > 0 else "s")


def no_entry(v, x, y, z, dx, dy):
    v.box(x - 3, y - 3, z, x + 3, y + 3, z + 66, STEEL, detail=True)
    board(v, "tbmg/map/noentry", x + 4 * dx, y + 4 * dy, z + 62, 56, 56, face_to(dx, dy), pixels=(128, 128))


def interchange(v, centre, o, a):
    cx, cy = centre
    north = o[0] == 0                       # does the crossing road run north-south?

    def pt(u, w):
        return (cx + o[0] * u + a[0] * w, cy + o[1] * u + a[1] * w)

    def rect(u0, w0, u1, w1):
        (x0, y0), (x1, y1) = pt(u0, w0), pt(u1, w1)
        return min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)

    def top(r):
        x0, y0, x1, y1 = r
        return strip("tbmg/map/road_lane", north, x0 if north else y0, 512)

    def deck(u0, u1, z0=-8, z1=BRIDGE):
        r = rect(u0, -256, u1, 256)
        v.box(r[0], r[1], z0, r[2], r[3], z1, {"top": top(r), "sides": CONCRETE, "bottom": CONCRETE}, lm=48)

    def parapet(u0, u1):
        for w in (-264, 256):
            r = rect(u0, w, u1, w + 8)
            v.box(r[0], r[1], BRIDGE - THICK, r[2], r[3], BRIDGE + 40, CONCRETE, detail=True)

    # the road climbs, crosses the highway on a bridge and stops on the far side, where the slip roads meet it
    r = rect(START, -256, 10850, 256)
    corners = [(START, -256, 2), (10850, -256, BRIDGE), (10850, 256, BRIDGE), (START, 256, 2)]
    v.slab([pt(u, w) + (z,) for u, w, z in corners], -8, top(r), CONCRETE, detail=False)
    under0, under1 = RING - FOOT - 20, RING + FOOT + 20
    deck(10850, under0)
    deck(under0, under1, BRIDGE - THICK)
    deck(under1, 13550)
    for u in (RING - EDGE - 40, RING, RING + EDGE + 40):            # piers: in the ditch and on the shoulders
        for w in (-200, 168):
            r = rect(u - 16, w, u + 16, w + 32)
            v.box(r[0], r[1], -8, r[2], r[3], BRIDGE - THICK, CONCRETE, detail=True)
    for w in (-230, 214):                                             # steel beams under the deck
        r = rect(under0, w, under1, w + 16)
        v.box(r[0], r[1], BRIDGE - THICK - 24, r[2], r[3], BRIDGE - THICK, STEEL, detail=True)
    for u0, u1 in ((10100, 10850), (11180, 13220)):
        parapet(u0, u1)
    r = rect(13550, -264, 13566, 264)
    v.box(r[0], r[1], -8, r[2], r[3], BRIDGE + 40, CONCRETE, detail=True)

    # slip roads.  Each side of the highway has two: on the side w > 0 and on the side w < 0
    for inner in (True, False):
        road = RING - EDGE if inner else RING + EDGE                  # the edge of the carriageway
        far = road - SLIP if inner else road + SLIP                   # the slip road's other edge beside it
        near0, near1 = (10850, 11170) if inner else (13230, 13550)    # where it meets the crossing road
        way = -1 if inner else 1                                      # inner traffic goes -a, outer +a
        for side in (1, -1):
            lo, hi = sorted((far, road))
            # beside the highway, narrowing away to nothing
            merge = [(lo, side * 2200), (hi, side * 2200)] + ([(road, side * REACH), (road - 40, side * REACH)] if inner
                                                              else [(road + 40, side * REACH), (road, side * REACH)])
            v.slab([pt(u, w) + (DECK,) for u, w in merge], -8, "tbmg/map/road_plain", CONCRETE, detail=False)
            # up (or down) between the highway and the crossing road
            slope = [(lo, side * 2200, DECK), (hi, side * 2200, DECK), (near1, side * 600, BRIDGE), (near0, side * 600, BRIDGE)]
            _axis_top(v, pt, slope, near0 - lo, side, o, a)
            flat = rect(near0, side * 256, near1, side * 600)
            v.box(flat[0], flat[1], -8, flat[2], flat[3], BRIDGE, {"top": top(flat), "sides": CONCRETE}, lm=48)
            for t in (0.3, 0.75):
                u = (lo + SLIP / 2) + (near0 - lo) * t
                x, y = pt(u, side * (2200 - 1600 * t))
                one_way(v, x, y, DECK + (BRIDGE - DECK) * t, a[0] * way, a[1] * way)
            x, y = pt((lo + hi) / 2, side * 2500)
            one_way(v, x, y, DECK, a[0] * way, a[1] * way)
            # no way in here: it is the end of the slip road that comes up off the highway
            if (side == 1) == inner:
                for u in (near0 + 16, near1 - 16):
                    x, y = pt(u, side * 320)
                    no_entry(v, x, y, BRIDGE, -a[0] * side, -a[1] * side)


def _axis_top(v, pt, slope, shift, side, o, a):
    """a sloping slip road with its lines running along it"""
    (x0, y0), (x1, y1) = pt(slope[0][0], slope[0][1]), pt(slope[3][0], slope[3][1])
    dx, dy = x1 - x0, y1 - y0
    l = math.hypot(dx, dy)
    dx, dy = dx / l, dy / l
    rx, ry = dy, -dx
    qx, qy = pt(slope[0][0], slope[0][1])
    wx, wy = pt(slope[1][0], slope[1][1])
    edge = min(qx * rx + qy * ry, wx * rx + wy * ry)
    wide = abs((wx - qx) * rx + (wy - qy) * ry)
    s = wide / 512.0
    mat = ("tbmg/map/road_lane", "[%g %g 0 %g] %g" % (rx, ry, -edge / s, s), "[%g %g 0 0] 1" % (dx, dy))
    v.slab([pt(u, w) + (z,) for u, w, z in slope], -8, mat, CONCRETE, detail=False)


def build(v):
    pts = ring(v)
    for j in JUNCTIONS:
        interchange(v, *j)
    return pts
