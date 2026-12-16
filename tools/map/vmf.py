"""A small writer for Hammer map files (.vmf): boxes, prisms, slopes, pyramids, water and entities.

A material is a name (laid out sensibly by the way the face looks) or (name, uaxis, vaxis).
"""
import math


def flat(name, x0, y0, w, h, tw, th, swap=False):
    """a floor texture fitted to a rectangle: `tw` x `th` pixels spread over w x h units (swap: run it east-west)"""
    if not swap:
        su, sv = w / tw, h / th
        return (name, "[1 0 0 %g] %g" % (-x0 / su, su), "[0 -1 0 %g] %g" % ((y0 + h) / sv, sv))
    su, sv = h / tw, w / th
    return (name, "[0 1 0 %g] %g" % (-y0 / su, su), "[1 0 0 %g] %g" % (-x0 / sv, sv))


def strip(name, north, edge, width):
    """a road texture 512 pixels wide laid along a street: `edge` is the street's west or south side"""
    s = width / 512
    if north:
        return (name, "[1 0 0 %g] %g" % (-edge / s, s), "[0 -1 0 0] 1")
    return (name, "[0 1 0 %g] %g" % (-edge / s, s), "[1 0 0 0] 1")


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


class Vmf:
    def __init__(self):
        self.solids, self.ents, self.next = [], [], 10
        self.walls = []                     # building footprints (x0, y0, x1, y1)
        self.brushes = 0

    def uid(self):
        self.next += 1
        return self.next

    # ---- the one that makes every solid
    def solid(self, faces, detail=False, lm=32):
        """faces: [(corner points of the face (3 or more), material)] of a convex solid"""
        pts = [p for f, _ in faces for p in f]
        mid = tuple(sum(p[i] for p in pts) / len(pts) for i in range(3))
        sides = []
        for f, mat in faces:
            a, b, c = f[0], f[1], f[2]
            n = _cross(_sub(c, a), _sub(b, a))                 # outward when the corners go clockwise seen from outside
            if sum(n[i] * (a[i] - mid[i]) for i in range(3)) < 0:
                a, c = c, a
                n = (-n[0], -n[1], -n[2])
            l = math.sqrt(sum(k * k for k in n)) or 1
            n = (n[0] / l, n[1] / l, n[2] / l)
            if isinstance(mat, str):
                ours = mat.startswith("tbmg/") or mat.startswith("tools/")
                low = min(p[2] for p in f)
                if abs(n[2]) > 0.6:
                    s = 0.5 if ours else 0.25
                    u, v = "[1 0 0 0] %g" % s, "[0 -1 0 0] %g" % s
                else:
                    s = 1 if ours else 0.25
                    u = "[0 1 0 0] %g" % s if abs(n[0]) > abs(n[1]) else "[1 0 0 0] %g" % s
                    v = "[0 0 -1 %g] %g" % ((low % 256) if ours else 0, s)
                name = mat
            else:
                name, u, v = mat
            sides.append('\t\tside\n\t\t{\n\t\t\t"id" "%d"\n\t\t\t"plane" "%s"\n\t\t\t"material" "%s"\n\t\t\t"uaxis" "%s"\n\t\t\t"vaxis" "%s"\n'
                         '\t\t\t"rotation" "0"\n\t\t\t"lightmapscale" "%d"\n\t\t\t"smoothing_groups" "0"\n\t\t}\n'
                         % (self.uid(), " ".join("(%g %g %g)" % p for p in (a, b, c)), name.upper(), u, v, lm))
        text = '\tsolid\n\t{\n\t\t"id" "%d"\n%s\t}\n' % (self.uid(), "".join(sides))
        self.brushes += 1
        if detail:
            self.ents.append('entity\n{\n\t"id" "%d"\n\t"classname" "func_detail"\n%s}\n' % (self.uid(), text))
        else:
            self.solids.append(text)

    # ---- shapes
    def box(self, x0, y0, z0, x1, y1, z1, mats, detail=False, lm=32):
        """mats: a material for every face, or {"top":..,"sides":..,"bottom":..,"left"/"right"/"front"/"back":..}"""
        if not isinstance(mats, dict):
            mats = {"top": mats, "sides": mats}
        quads = {
            "top": ((x0, y1, z1), (x1, y1, z1), (x1, y0, z1)),
            "bottom": ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0)),
            "left": ((x0, y1, z1), (x0, y0, z1), (x0, y0, z0)),
            "right": ((x1, y1, z0), (x1, y0, z0), (x1, y0, z1)),
            "back": ((x1, y1, z1), (x0, y1, z1), (x0, y1, z0)),
            "front": ((x1, y0, z0), (x0, y0, z0), (x0, y0, z1)),
        }
        faces = []
        for face, pts in quads.items():
            m = mats.get(face) or (mats.get("sides") if face not in ("top", "bottom") else None) or "tools/toolsnodraw"
            faces.append((pts, m))
        self.solid(faces, detail, lm)

    def prism(self, quad, z0, z1, top, side, detail=False, lm=32):
        """a flat slab with a four cornered outline [(x, y)] * 4"""
        lo = [(x, y, z0) for x, y in quad]
        hi = [(x, y, z1) for x, y in quad]
        faces = [(hi[:3], top), (lo[:3], "tools/toolsnodraw")]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(((lo[i], lo[j], hi[j]), side))
        self.solid(faces, detail, lm)

    def wedge(self, x0, x1, ywall, yout, z0, z1, mat, detail=True, lm=64):
        """a slope of rock against a wall that faces along y: high at the wall, down to z0 at `yout`"""
        a, b, c = (ywall, z0), (yout, z0), (ywall, z1)
        P = lambda x, p: (x, p[0], p[1])
        faces = [((P(x0, a), P(x1, a), P(x1, b)), "tools/toolsnodraw"), ((P(x0, a), P(x1, a), P(x1, c)), "tools/toolsnodraw"),
                 ((P(x0, b), P(x1, b), P(x1, c)), mat), ((P(x0, a), P(x0, b), P(x0, c)), mat), ((P(x1, a), P(x1, b), P(x1, c)), mat)]
        self.solid(faces, detail, lm)

    def ramp(self, x0, x1, y0, y1, zhigh, zlow, top, side, detail=True, lm=32):
        """solid ramp from height zhigh at x0 down to zlow at x1"""
        A, B, C = (x0, zlow), (x1, zlow), (x0, zhigh)
        P = lambda p, y: (p[0], y, p[1])
        faces = [((P(A, y0), P(B, y0), P(B, y1)), "tools/toolsnodraw"), ((P(A, y0), P(C, y0), P(C, y1)), side),
                 ((P(C, y0), P(B, y0), P(B, y1)), top), ((P(A, y0), P(B, y0), P(C, y0)), side), ((P(A, y1), P(B, y1), P(C, y1)), side)]
        self.solid(faces, detail, lm)

    def peak(self, x, y, z, w, h, mat, detail=True, lm=32):
        """a square pyramid: the shape of a far mountain"""
        base = [(x - w, y - w, z), (x + w, y - w, z), (x + w, y + w, z), (x - w, y + w, z)]
        tip = (x, y, z + h)
        faces = [(base[:3], "tools/toolsnodraw")]
        for i in range(4):
            faces.append(((base[i], base[(i + 1) % 4], tip), mat))
        self.solid(faces, detail, lm)

    def water(self, x0, y0, z0, x1, y1, z1, mat):
        self.box(x0, y0, z0, x1, y1, z1, {"top": (mat, "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5")}, lm=64)

    def grate(self, x0, y0, z0, x1, y1, z1):
        self.box(x0, y0, z0, x1, y1, z1, {"top": "metal/metalgrate013a", "sides": "metal/metalgrate013a", "bottom": "metal/metalgrate013a"},
                 detail=True)

    # ---- entities
    def ent(self, classname, **keys):
        body = "".join('\t"%s" "%s"\n' % (k.rstrip("_"), v) for k, v in keys.items())
        self.ents.append('entity\n{\n\t"id" "%d"\n\t"classname" "%s"\n%s}\n' % (self.uid(), classname, body))

    def text(self, sky):
        return ('versioninfo\n{\n\t"editorversion" "400"\n\t"mapversion" "1"\n\t"formatversion" "100"\n\t"prefab" "0"\n}\n'
                'world\n{\n\t"id" "1"\n\t"mapversion" "1"\n\t"classname" "worldspawn"\n\t"skyname" "%s"\n\t"maxpropscreenwidth" "-1"\n'
                % sky + "".join(self.solids) + "}\n" + "".join(self.ents))


def sign(v, key, lit, x, y, z, face="s", width=512):
    """a name board on a wall facing south (or "n")"""
    name = "tbmg/map/sign_%s%s" % (key, "_lit" if lit else "")
    h, hw, s = width // 4, width // 2, width / 512
    south = face == "s"
    tex = (name, "[%d 0 0 %g] %g" % (1 if south else -1, (-(x - hw) if south else (x + hw)) / s, s), "[0 0 -1 %g] %g" % ((z + h) / (h / 128), h / 128))
    y0, y1 = (y - 8, y) if south else (y, y + 8)
    v.box(x - hw, y0, z, x + hw, y1, z + h, {"front" if south else "back": tex, "sides": "tbmg/map/curb", "top": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, detail=True)
