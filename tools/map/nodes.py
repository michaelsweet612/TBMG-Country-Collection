"""Where NPCs can walk: nodes over the whole map, only where a person has room to stand.

The game joins two ground nodes that are less than 720 apart and can walk to one another.
"""
import hills
import re

import canals
import countryside
import extras
import highway
import mountain

CURB = 8
HULL, TALL, STEP = 22, 72, 18           # half a person's width, their height, and what they can step over


class Room:
    """answers "is there room to stand here?" without looking at every brush each time"""
    CELL = 512

    def __init__(self, v):
        self.cells = {}
        for b in v.boxes:
            self.add(b)
        # furniture, trees, pumps and doors are not brushes: keep clear of where they stand
        for text in v.ents:
            m = re.search(r'"classname" "prop_(static|physics|physics_multiplayer)"', text)
            if not m:
                continue
            x, y, z = map(float, re.search(r'"origin" "([^"]+)"', text).group(1).split())
            model = re.search(r'"model" "([^"]+)"', text).group(1)
            r = 56 if "tree_" in model and "fallen" not in model else 90 if ("fallen" in model or "hedge" in model) else 26
            if "buildings/" not in model:
                self.add((x - r, y - r, z - 40, x + r, y + r, z + 80))

    def add(self, b):
        x0, y0, _, x1, y1, _ = b
        if (x1 - x0) * (y1 - y0) > 4e7:                  # the whole-map slabs of sky: never in the way
            return
        for i in range(int(x0 // self.CELL), int(x1 // self.CELL) + 1):
            for j in range(int(y0 // self.CELL), int(y1 // self.CELL) + 1):
                self.cells.setdefault((i, j), []).append(b)

    def free(self, x, y, z):
        for x0, y0, z0, x1, y1, z1 in self.cells.get((int(x // self.CELL), int(y // self.CELL)), ()):
            if x0 < x + HULL and x1 > x - HULL and y0 < y + HULL and y1 > y - HULL and z0 < z + TALL and z1 > z + STEP:
                return False
        return True


def build(v, city, streets, blocks, cuts_ns, cuts_ew):
    """city = the city's rectangle; blocks = the building blocks; cuts = where the streets' edges are"""
    room = Room(v)
    seen = set()
    for text in v.ents:                                                     # the ones placed by hand
        if '"info_node"' in text:
            x, y, z = map(float, re.search(r'"origin" "([^"]+)"', text).group(1).split())
            seen.add((int(x // 130), int(y // 130), int(z // 100)))

    def put(x, y, z, force=False):
        key = (int(x // 130), int(y // 130), int(z // 100))
        if key in seen or hills.height(x, y) > 30 or (not force and not room.free(x, y, z)):
            return 0
        seen.add(key)
        v.ent("info_node", origin="%d %d %d" % (x, y, z + 8))
        return 1

    def span(a, b, step):
        n = max(1, int(round((b - a) / step)))
        return [a + (b - a) * i / n for i in range(n + 1)]

    made = 0
    # every block: a ring along its pavement, and a grid across its yards, park, plaza or parking
    for x0, y0, x1, y1 in blocks:
        for x in span(x0 + 56, x1 - 56, 280):
            made += put(x, y0 + 56, CURB) + put(x, y1 - 56, CURB)
        for y in span(y0 + 56, y1 - 56, 280):
            made += put(x0 + 56, y, CURB) + put(x1 - 56, y, CURB)
        for x in span(x0 + 190, x1 - 190, 300):
            for y in span(y0 + 190, y1 - 190, 300):
                made += put(x, y, CURB)
    # crossing places: the four corners of every junction, on the road
    for xa, xb in zip(cuts_ns[0::2], cuts_ns[1::2]):
        for ya, yb in zip(cuts_ew[0::2], cuts_ew[1::2]):
            for x in (xa + 60, (xa + xb) // 2, xb - 60):
                for y in (ya + 60, (ya + yb) // 2, yb - 60):
                    made += put(x, y, 0)
    # the pavement round the outside of the city
    x0, y0, x1, y1 = city
    for x in span(x0 - 64, x1 + 64, 300):
        made += put(x, y0 - 64, CURB) + put(x, y1 + 64, CURB)
    for y in span(y0, y1, 300):
        made += put(x0 - 64, y, CURB) + put(x1 + 64, y, CURB)
    # the canals: both ledges, the ramps, and across every bridge
    for cx0, cy0, cx1, cy1 in canals.CANALS:
        ledges = (cy0 + 152, cy1 - 152)          # the water side: clear of ramps and rubbish
        for x in span(cx0 + 100, cx1 - 100, 240):
            for y in ledges:
                made += put(x, y, -canals.DEPTH)
        for top, bottom, side in canals.RAMPS:
            y = cy1 - canals.RAMP // 2 if side == "north" else cy0 + canals.RAMP // 2
            lip = cy1 + 110 if side == "north" else cy0 - 110
            way = 1 if top > bottom else -1                                    # which way is back from the top
            chain = [v.node(top + way * 130, lip, 8), v.node(top + way * 100, y, 8), v.node(top, y, 8)]
            chain += [v.node(top + (bottom - top) * i // 4, y, -canals.DEPTH * i // 4 + 12) for i in (1, 2, 3)]
            chain += [v.node(bottom - way * 80, y, -canals.DEPTH + 8)]
            for a, b in zip(chain, chain[1:]):
                v.link(a, b)
        for x, deck in [(fx, 9) for fx in canals.FOOT_X] + [(canals.ROAD_X - 220, 2), (canals.ROAD_X + 220, 2)]:
            chain = [v.node(x, y, deck + 8) for y in span(cy0 - 160, cy1 + 160, 240)]
            for a, b in zip(chain, chain[1:]):
                v.link(a, b)
    # the open country, the woods, the corrupted forest and along the roads out
    # the crossing roads over the highway
    for (cx, cy), o, a, out in highway.JUNCTIONS:
        chain = []
        start, end = out - 2800, out + (2800 if out == highway.SOUTH else 1200)
        for u in range(start - 200, end + 1, 300):
            rise = min(1.0, (u - start) / 1450.0, (out + 2800 - u) / 1450.0) if out == highway.SOUTH else min(1.0, (u - start) / 1450.0)
            z = 8 if rise <= 0 else int(2 + (highway.BRIDGE - 2) * rise) + 8
            chain.append(v.node(cx + o[0] * u, cy + o[1] * u, z))
        for p, q in zip(chain, chain[1:]):
            v.link(p, q)
    edge = highway.INNER - 240
    for x in span(-edge, edge, 700):
        for y in span(-(highway.SOUTH - highway.FOOT - 240), edge, 700):
            inside_city = city[0] - 128 < x < city[2] + 128 and city[1] - 128 < y < city[3] + 128
            in_canal = any(c[0] - 120 < x < c[2] + 120 and c[1] - 180 < y < c[3] + 180 for c in canals.CANALS)
            in_ditch = any(d[0] - 80 < x < d[2] + 80 and d[1] - 80 < y < d[3] + 80 for d in countryside.DITCH_SEGMENTS)
            if not inside_city and not in_canal and not in_ditch and not highway.busy(x, y, 100):
                made += put(x, y, 0)
    # the open countryside, away from its roads (those have their own)
    for x in span(countryside.REGION[0] + 300, countryside.REGION[2] - 300, 600):
        for y in span(countryside.REGION[1] + 300, countryside.REGION[3] - 200, 600):
            ditched = countryside.DITCH[0] - 80 < x < countryside.DITCH[1] + 80
            hill = mountain.FOOT[0] - 80 < x < mountain.FOOT[2] + 80 and mountain.FOOT[1] - 80 < y < mountain.FOOT[3] + 80
            if not ditched and not hill and not highway.busy(x, y, 100):
                made += put(x, y, 0)
    rx0, ry0, rx1, ry1 = extras.ROT
    for x in span(rx0 + 160, rx1 - 120, 380):
        for y in span(ry0 + 160, ry1 - 160, 380):
            made += put(x, y, CURB)
    return made
