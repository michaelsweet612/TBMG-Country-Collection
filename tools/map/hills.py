"""Long hills between the city and the highway ring, so that driving round the highway you see a hill instead of the whole
city at once.

The compiler's visibility step (vvis) ignores displacements, so each hill is two things: a solid core of world brushes
with every face nodraw (that is what blocks the view and costs the engine nothing to draw), and over it a shell of
displacements that gives the hill its grass and its shape.
"""
import math

from countryside import LAND

# x0, y0, x1, y1, how high.  Gaps are left where the four roads out cross, and the canals and the corrupted forest are kept clear.
BELTS = [
    (8600, -4800, 10300, 1500, 620), (8600, 4700, 10300, 9000, 660),          # east, either side of the road out and the houses
    (-10300, -4800, -8600, -1000, 620),                                       # west (houses and the corrupted forest take the rest)
    (-9400, 9700, -1800, 10600, 600), (-400, 9700, 9800, 10600, 600),         # north
    (-9400, -7600, -1800, -6500, 600), (-400, -7600, 9800, -6500, 600),       # south
]
RECTS = [(b[0], b[1], b[2], b[3]) for b in BELTS]
PATCH = 1536                      # the shell is made of pieces this big (each is a displacement)


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def height(x, y):
    for x0, y0, x1, y1, top in BELTS:
        if x0 <= x <= x1 and y0 <= y <= y1:
            wide = (x1 - x0) >= (y1 - y0)
            across = (y - y0) / (y1 - y0) if wide else (x - x0) / (x1 - x0)
            along = (x - x0) / (x1 - x0) if wide else (y - y0) / (y1 - y0)
            shape = math.sin(math.pi * across) ** 1.3 * _smooth(min(along, 1 - along) / 0.14)
            bumps = 1 + 0.16 * math.sin(x / 410.0 + y / 530.0) + 0.1 * math.sin(x / 190.0 - y / 260.0)
            return max(0.0, top * shape * bumps)
    return 0.0


def covers(x, y, pad=0):
    return any(a - pad < x < c + pad and b - pad < y < e + pad for a, b, c, e in RECTS)


def _grass(x, y):
    h = height(x, y)
    return int(min(120, h / 4.5)) if h > 0 else 0                 # a little more rock towards the top


def build(v):
    for x0, y0, x1, y1, top in BELTS:
        cols, rows = int(math.ceil((x1 - x0) / PATCH)), int(math.ceil((y1 - y0) / PATCH))
        xs = [x0 + (x1 - x0) * i // cols for i in range(cols + 1)]
        ys = [y0 + (y1 - y0) * j // rows for j in range(rows + 1)]
        for j in range(rows):
            for i in range(cols):
                a, b, c, d = xs[i], xs[i + 1], ys[j], ys[j + 1]
                v.terrain([(a, c), (a, d), (b, d), (b, c)], 0, height, LAND, power=3, alpha=_grass)
        v.box(x0, y0, -96, x1, y1, -80, "tools/toolsnodraw", detail=True)                           # under it, out of sight
        # the core: one solid ridge a little under the shell, tall enough to hide what is behind it
        wide = (x1 - x0) >= (y1 - y0)
        lo, hi = (y0, y1) if wide else (x0, x1)
        length = (x1 - x0) if wide else (y1 - y0)
        start = (x0 if wide else y0) + int(length * 0.15)
        end = (x1 if wide else y1) - int(length * 0.15)
        mid = (lo + hi) // 2
        pad = int((hi - lo) * 0.10)
        profile = [(lo + pad, -64), (lo + pad, 0), (mid, int(top * 0.68)), (hi - pad, 0), (hi - pad, -64)]
        v.extrude(profile, start, end, "tools/toolsnodraw", along="x" if wide else "y", detail=False)
        # dynamic occluder slab inside the hill core so props/cars/NPCs behind the hill are never rendered
        occ_h = int(top * 0.62)
        with v.group("func_occluder", StartActive=1):
            if wide:
                v.box(start + 64, mid - 16, -16, end - 64, mid + 16, occ_h, "tools/toolsoccluder")
            else:
                v.box(mid - 16, start + 64, -16, mid + 16, end - 64, occ_h, "tools/toolsoccluder")
        # vertical hint curtain above the ridge splits highway-side and city-side mid-air visleaves cleanly
        if wide:
            hint_m = {"front": "tools/toolshint", "back": "tools/toolsskip", "left": "tools/toolsskip",
                      "right": "tools/toolsskip", "top": "tools/toolsskip", "bottom": "tools/toolsskip"}
            v.box(start, mid - 4, 384, end, mid + 4, 1536, hint_m, detail=False)
        else:
            hint_m = {"left": "tools/toolshint", "right": "tools/toolsskip", "front": "tools/toolsskip",
                      "back": "tools/toolsskip", "top": "tools/toolsskip", "bottom": "tools/toolsskip"}
            v.box(mid - 4, start, 384, mid + 4, end, 1536, hint_m, detail=False)
