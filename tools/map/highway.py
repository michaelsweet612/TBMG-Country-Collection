"""The highway: a ring of two one-way carriageways with a grass ditch between them, and four interchanges
where the roads out of the city cross over on bridges, with slip roads down and up and DO NOT ENTER signs.

Across the ring, measured outwards from its middle line:
    -800..-704  grass shoulder      -704..-192  inner carriageway, traffic going clockwise
    -192..192   the ditch            192..704   outer carriageway, going anticlockwise     704..800  shoulder
"""
import math

import signs
from vmf import board, strip

RING, BEND = 12200, 4500                # the straights are at +-RING, the corners turn this tightly
SOUTH = 9200                            # except the south one, at -SOUTH: the countryside lies beyond it
MED, EDGE, FOOT = 192, 704, 800         # half the ditch; outer edge of the road; foot of the shoulder
LANES = EDGE - MED                      # one carriageway: two lanes
INNER, OUTER = RING - FOOT, RING + FOOT
DECK = 48                               # how high the road runs
BRIDGE, THICK = 272, 32                 # the top of the bridges, and how thick they are
START = RING - 2800                     # where the roads out start to climb, out from the middle
SLIP = 320                              # width of a slip road
REACH = 3200                            # how far along the highway a slip road goes
# the interchanges: the point on the city side, the way out, and the way the outer traffic goes
JUNCTIONS = [((0, 2200), (1, 0), (0, 1), RING), ((-1100, 0), (0, 1), (-1, 0), RING), ((0, 2200), (-1, 0), (0, -1), RING),
             ((-1100, 0), (0, -1), (1, 0), SOUTH)]
CONCRETE, STEEL = "concrete/concretewall064a", "metal/metalwall048a"


def busy(x, y, pad=0):
    """is this spot taken by an interchange?"""
    for (cx, cy), o, a, out in JUNCTIONS:
        u = (x - cx) * o[0] + (y - cy) * o[1]
        w = (x - cx) * a[0] + (y - cy) * a[1]
        far = out + 2800 if out == SOUTH else out + 1400
        if (out - 2900 - pad < u < far + pad and abs(w) < 340 + pad) or (out - 1450 - pad < u < out + 1450 + pad and abs(w) < REACH + 100 + pad):
            return True
    return False


def rails(v, p, q, road):
    """guard rail from p to q = (x, y, z): the rail model laid end to end, tilted to follow a slope.  `road` is a point on
    the side the traffic is: the beam faces it and the posts stand behind."""
    if (q[0] - p[0]) * (road[1] - p[1]) - (q[1] - p[1]) * (road[0] - p[0]) < 0:
        p, q = q, p                                        # the model's beam is on the left of the way it is laid
    dx, dy, dz = q[0] - p[0], q[1] - p[1], q[2] - p[2]
    flat = math.hypot(dx, dy)
    if flat < 40:
        return
    n = max(1, int(math.ceil(flat / 256.0 - 0.05)))
    yaw, pitch = math.degrees(math.atan2(dy, dx)), -math.degrees(math.atan2(dz, flat))
    for i in range(n):
        t = (i + 0.5) / n
        v.ent("prop_static", origin="%.1f %.1f %.1f" % (p[0] + dx * t, p[1] + dy * t, p[2] + dz * t), angles="%.2f %.2f 0" % (pitch, yaw),
              model="models/tbmg/props/guardrail.mdl", solid=6, skin=0, fademindist=4500, fademaxdist=5700)


def path():
    """points round the middle of the ring, going anticlockwise"""
    c, s = RING - BEND, SOUTH - BEND
    pts = []

    def line(x0, y0, x1, y1):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) // 1750))
        for i in range(n):
            pts.append((x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n))

    def arc(cx, cy, a0):
        for i in range(14):
            a = math.radians(a0 + 90 * i / 14)
            pts.append((cx + BEND * math.cos(a), cy + BEND * math.sin(a)))
    line(RING, -s, RING, 2200)
    line(RING, 2200, RING, c)
    arc(c, c, 0)
    line(c, RING, -1100, RING)
    line(-1100, RING, -c, RING)
    arc(-c, c, 90)
    line(-RING, c, -RING, 2200)
    line(-RING, 2200, -RING, -s)
    arc(-c, -s, 180)
    line(-c, -SOUTH, -1100, -SOUTH)
    line(-1100, -SOUTH, c, -SOUTH)
    arc(c, -s, 270)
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
        # a guard rail along the outside edge, broken where the slip roads leave and join
        mx, my = (ax + bx) / 2 + rx * (EDGE + 8), (ay + by) / 2 + ry * (EDGE + 8)
        if not busy(mx, my, 60):
            rails(v, at(i, EDGE + 10) + (DECK,), at(j, EDGE + 10) + (DECK,), at(i, EDGE - 200))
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


def interchange(v, centre, o, a, out):
    cx, cy = centre
    start = out - 2800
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
    r = rect(start, -256, out - 1350, 256)
    corners = [(start, -256, 2), (out - 1350, -256, BRIDGE), (out - 1350, 256, BRIDGE), (start, 256, 2)]
    v.slab([pt(u, w) + (z,) for u, w, z in corners], -8, top(r), CONCRETE, detail=False)
    under0, under1 = out - FOOT - 20, out + FOOT + 20
    deck(out - 1350, under0)
    deck(under0, under1, BRIDGE - THICK)
    deck(under1, out + 1350)
    for u in (out - EDGE - 40, out, out + EDGE + 40):            # piers: in the ditch and on the shoulders
        for w in (-200, 168):
            r = rect(u - 16, w, u + 16, w + 32)
            v.box(r[0], r[1], -8, r[2], r[3], BRIDGE - THICK, CONCRETE, detail=True)
    for w in (-230, 214):                                             # steel beams under the deck
        r = rect(under0, w, under1, w + 16)
        v.box(r[0], r[1], BRIDGE - THICK - 24, r[2], r[3], BRIDGE - THICK, STEEL, detail=True)
    for u0, u1 in ((out - 2100, out - 1350), (out - 1020, out + 1020)):
        parapet(u0, u1)
    for w in (-248, 248):                               # guard rails up the climb (and down the far side)
        rails(v, pt(start + 60, w) + (10,), pt(out - 1360, w) + (BRIDGE,), pt(start + 700, 0))
        rails(v, pt(out - 1360, w) + (BRIDGE,), pt(out - 1350, w) + (BRIDGE,), pt(out - 1355, 0))
        if out == SOUTH:
            rails(v, pt(out + 1350, w) + (BRIDGE,), pt(out + 2740, w) + (10,), pt(out + 2000, 0))
    if out == SOUTH:                                    # it carries on down into the countryside
        down = [(out + 1350, -256, BRIDGE), (out + 2800, -256, 2), (out + 2800, 256, 2), (out + 1350, 256, BRIDGE)]
        v.slab([pt(u, w) + (z,) for u, w, z in down], -8, strip("tbmg/map/lane_country", north, cx - 256 if north else cy - 256, 512), CONCRETE, detail=False)
    else:
        rails(v, pt(out + 1342, -256) + (BRIDGE,), pt(out + 1342, 256) + (BRIDGE,), pt(out + 1100, 0))      # the road ends here

    # slip roads.  Each side of the highway has two: on the side w > 0 and on the side w < 0
    for inner in (True, False):
        road = out - EDGE if inner else out + EDGE                    # the edge of the carriageway
        far = road - SLIP if inner else road + SLIP                   # the slip road's other edge beside it
        near0, near1 = (out - 1350, out - 1030) if inner else (out + 1030, out + 1350)     # where it meets the crossing road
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
            # rails: along the outer edge of the merge lane, both sides of the slope and of the flat piece at the top
            edge_in, edge_out = (road - 16, far + 16) if inner else (road + 16, far - 16)
            rails(v, pt(road, side * REACH) + (DECK,), pt(edge_out, side * 2200) + (DECK,), pt(road + (road - far), side * 2200))
            high0, high1 = (near0 + 8, near1 - 8)
            top_out, top_in = (high0, high1) if inner else (high1, high0)
            middle = pt(((lo + SLIP / 2) + (near0 + near1) / 2) / 2, side * 1400)           # the middle of the slip road
            rails(v, pt(edge_out, side * 2200) + (DECK,), pt(top_out, side * 600) + (BRIDGE,), middle)
            rails(v, pt(edge_in, side * 2150) + (DECK,), pt(top_in, side * 600) + (BRIDGE,), middle)
            for u in (high0, high1):
                rails(v, pt(u, side * 600) + (BRIDGE,), pt(u, side * 264) + (BRIDGE,), pt((near0 + near1) / 2, side * 432))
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
                # ... and whoever comes up it stops before joining; the road across does not
                hx, hy = -a[0] * side, -a[1] * side                       # the way they drive on the flat piece
                sx, sy = pt((near0 + near1) / 2, side * 300)
                signs.stop(v, sx + hy * 138, sy - hx * 138, BRIDGE, hx, hy)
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
