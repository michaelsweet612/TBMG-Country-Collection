"""A small writer for Hammer map files (.vmf): boxes, prisms, slopes, pyramids, water and entities.

A material is a name (laid out sensibly by the way the face looks) or (name, uaxis, vaxis).
"""
import contextlib
import math


def flat(name, x0, y0, w, h, tw, th, swap=False):
    """a floor texture fitted to a rectangle: `tw` x `th` pixels spread over w x h units (swap: run it east-west)"""
    if not swap:
        su, sv = w / tw, h / th
        return (name, "[1 0 0 %g] %g" % (-x0 / su, su), "[0 -1 0 %g] %g" % ((y0 + h) / sv, sv))
    su, sv = h / tw, w / th
    return (name, "[0 1 0 %g] %g" % (-y0 / su, su), "[1 0 0 %g] %g" % (-x0 / sv, sv))


def strip(name, north, edge, width, pixels=512):
    """a road texture laid along a street, its whole width across it: `edge` is the street's west or south side"""
    s = width / pixels
    along = 512 / pixels                    # one repeat every 512 units
    if north:
        return (name, "[1 0 0 %g] %g" % (-edge / s, s), "[0 -1 0 0] %g" % along)
    return (name, "[0 1 0 %g] %g" % (-edge / s, s), "[1 0 0 0] %g" % along)


def facade(name, x0, y0, base):
    """a building front: one 512 pixel square covers 128 units, lined up with the corner and the floor at `base`"""
    v = "[0 0 -1 %g] 0.25" % ((base * 4) % 512)
    east = (name, "[1 0 0 %g] 0.25" % ((-x0 * 4) % 512), v)
    north = (name, "[0 1 0 %g] 0.25" % ((-y0 * 4) % 512), v)
    return {"front": east, "back": east, "left": north, "right": north}


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _axis_vec(axis):
    parts = axis[axis.index("[") + 1:axis.index("]")].split()
    return (float(parts[0]), float(parts[1]), float(parts[2]))


def _default_uv(n):
    if abs(n[2]) > 0.6:
        return "[1 0 0 0] 0.25", "[0 -1 0 0] 0.25"
    u = "[0 1 0 0] 0.25" if abs(n[0]) > abs(n[1]) else "[1 0 0 0] 0.25"
    return u, "[0 0 -1 0] 0.25"


class Vmf:
    def __init__(self):
        self.solids, self.ents, self.next = [], [], 10
        self.details = []
        self.holes = []                     # spaces to leave empty in anything made with carve()
        self.spots, self.barred = [], []
        self.walls = []                     # building footprints (x0, y0, x1, y1)
        self.stops = []                     # STOP signs (x, y, the way that stops: 1 east-west | 2 north-south)
        self.brushes = 0
        self.boxes = []                     # the space every solid takes: (x0, y0, z0, x1, y1, z1)
        self.into = None                    # solids go here while a brush entity is being made
        self.nodes = 0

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
                u, v = _default_uv(n)
                name = mat
            else:
                name, u, v = mat
                # Guard against UV vectors parallel to the face normal (causes bad vrad lighting)
                cuv = _cross(_axis_vec(u), _axis_vec(v))
                cl = math.sqrt(sum(k * k for k in cuv)) or 1
                if abs(sum(cuv[i] * n[i] for i in range(3))) / cl < 0.05:
                    u, v = _default_uv(n)
            sides.append('\t\tside\n\t\t{\n\t\t\t"id" "%d"\n\t\t\t"plane" "%s"\n\t\t\t"material" "%s"\n\t\t\t"uaxis" "%s"\n\t\t\t"vaxis" "%s"\n'
                         '\t\t\t"rotation" "0"\n\t\t\t"lightmapscale" "%d"\n\t\t\t"smoothing_groups" "0"\n\t\t}\n'
                         % (self.uid(), " ".join("(%g %g %g)" % p for p in (a, b, c)), name.upper(), u, v, lm))
        text = '\tsolid\n\t{\n\t\t"id" "%d"\n%s\t}\n' % (self.uid(), "".join(sides))
        self.brushes += 1
        if self.into is not None:
            self.into.append(text)
            return
        self.boxes.append(tuple(min(p[i] for p in pts) for i in range(3)) + tuple(max(p[i] for p in pts) for i in range(3)))
        if detail:
            self.details.append(text)
        else:
            self.solids.append(text)

    # ---- shapes
    def box(self, x0, y0, z0, x1, y1, z1, mats, detail=False, lm=32):
        """mats: a material for every face, or {"top":..,"sides":..,"bottom":..,"left"/"right"/"front"/"back":..}"""
        if not isinstance(mats, dict):
            mats = {"top": mats, "sides": mats, "bottom": mats}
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
        """a square spike"""
        base = [(x - w, y - w, z), (x + w, y - w, z), (x + w, y + w, z), (x - w, y + w, z)]
        faces = [(base[:3], mat)]
        for i in range(4):
            faces.append(((base[i], base[(i + 1) % 4], (x, y, z + h)), mat))
        self.solid(faces, detail, lm)

    def terrain(self, quad, z, height, mat, power=3, alpha=None, lm=32):
        """A piece of ground with a shape of its own (a displacement).  quad = four (x, y) corners;
        height(x, y) is measured from z; alpha(x, y) 0..255 mixes in a blend material's second picture."""
        p = [(float(x), float(y)) for x, y in quad]
        area = sum(p[i][0] * p[(i + 1) % 4][1] - p[(i + 1) % 4][0] * p[i][1] for i in range(4))
        if area > 0:                                                  # the compiler walks them clockwise
            p = [p[0], p[3], p[2], p[1]]
        n = 2 ** power
        rows = []
        for i in range(n + 1):
            a = [p[0][k] + (p[1][k] - p[0][k]) * i / n for k in (0, 1)]
            b = [p[3][k] + (p[2][k] - p[3][k]) * i / n for k in (0, 1)]
            rows.append([(a[0] + (b[0] - a[0]) * j / n, a[1] + (b[1] - a[1]) * j / n) for j in range(n + 1)])

        def block(name, values):
            return '\t\t\t\t%s\n\t\t\t\t{\n%s\t\t\t\t}\n' % (name, "".join('\t\t\t\t\t"row%d" "%s"\n' % (i, " ".join(r)) for i, r in enumerate(values)))
        heights = [[height(x, y) for x, y in row] for row in rows]
        info = ('\t\t\tdispinfo\n\t\t\t{\n\t\t\t\t"power" "%d"\n\t\t\t\t"startposition" "[%g %g %g]"\n\t\t\t\t"flags" "0"\n'
                '\t\t\t\t"elevation" "0"\n\t\t\t\t"subdiv" "0"\n' % (power, p[0][0], p[0][1], z))
        info += block("normals", [["0 0 1"] * (n + 1)] * (n + 1))
        info += block("distances", [["%.2f" % h for h in row] for row in heights])
        info += block("offsets", [["0 0 0"] * (n + 1)] * (n + 1))
        info += block("offset_normals", [["0 0 1"] * (n + 1)] * (n + 1))
        info += block("alphas", [["%d" % (alpha(x, y) if alpha else 0) for x, y in row] for row in rows])
        info += block("triangle_tags", [["9"] * (2 * n)] * n)
        info += '\t\t\t\tallowed_verts\n\t\t\t\t{\n\t\t\t\t\t"10" "%s"\n\t\t\t\t}\n\t\t\t}\n' % " ".join(["-1"] * 10)
        hi = [(x, y, z) for x, y in p]
        lo = [(x, y, z - 8) for x, y in p]
        faces = [(hi[:3], mat), (lo[:3], "tools/toolsnodraw")]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(((lo[i], lo[j], hi[j]), "tools/toolsnodraw"))
        self.into = []
        self.solid(faces, False, lm)
        text, self.into = self.into[0], None
        first = text.index('"smoothing_groups" "0"\n') + len('"smoothing_groups" "0"\n')     # the top face is first
        self.solids.append(text[:first] + info + text[first:])
        xs, ys = [q[0] for q in p], [q[1] for q in p]
        self.boxes.append((min(xs), min(ys), z - 8, max(xs), max(ys), z))

    def column(self, x, y, r, z0, z1, mat, sides=10, detail=True, lm=32):
        """an upright round thing (a silo, a post)"""
        ring = [(x + r * math.cos(2 * math.pi * i / sides), y + r * math.sin(2 * math.pi * i / sides)) for i in range(sides)]
        faces = [([(a, b, z1) for a, b in ring[:3]], mat), ([(a, b, z0) for a, b in ring[:3]], mat)]
        for i in range(sides):
            (a, b), (c, d) = ring[i], ring[(i + 1) % sides]
            faces.append((((a, b, z0), (c, d, z0), (c, d, z1)), mat))
        self.solid(faces, detail, lm)

    def slab(self, top, bottom, mat, side, detail=True, lm=32):
        """a solid under a flat (possibly sloping) top: top = [(x, y, z)] * 4 going round, down to `bottom`"""
        lo = [(x, y, bottom) for x, y, _ in top]
        faces = [(top[:3], mat), (lo[:3], "tools/toolsnodraw")]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(((lo[i], lo[j], top[j]), side))
        self.solid(faces, detail, lm)

    def carve(self, x0, y0, z0, x1, y1, z1, mats, detail=False, lm=32):
        """a box with every hole in self.holes cut out of it (ground, roads and walls that have openings)"""
        if isinstance(mats, dict):                                    # seen from the sewers and cellars below
            mats = dict({"bottom": "concrete/concretewall008a"}, **mats)
            if any(all(h[i] < (x1, y1, z1)[i] and h[i + 3] > (x0, y0, z0)[i] for i in range(3)) for h in self.holes):
                mats = dict({"sides": "concrete/concretewall008a"}, **mats)          # cut open here: give the cut sides a face
        pieces = [(x0, y0, z0, x1, y1, z1)]
        for h in self.holes:
            out = []
            for p in pieces:
                if not all(h[i] < p[i + 3] and h[i + 3] > p[i] for i in range(3)):
                    out.append(p)
                    continue
                p = list(p)
                for i in range(3):                                    # slice off what sticks out on each side
                    if p[i] < h[i]:
                        q = list(p)
                        q[i + 3] = h[i]
                        out.append(tuple(q))
                        p[i] = h[i]
                    if p[i + 3] > h[i + 3]:
                        q = list(p)
                        q[i] = h[i + 3]
                        out.append(tuple(q))
                        p[i + 3] = h[i + 3]
            pieces = out
        for p in pieces:
            if p[3] - p[0] >= 1 and p[4] - p[1] >= 1 and p[5] - p[2] >= 1:
                self.box(*p, mats, detail=detail, lm=lm)

    def extrude(self, outline, a0, a1, mat, along="y", detail=True, lm=32):
        """a flat shape standing upright, given thickness: outline is [(x or y, z)], stretched from a0 to a1 along `along`"""
        P = (lambda a, p: (p[0], a, p[1])) if along == "y" else (lambda a, p: (a, p[0], p[1]))
        k = len(outline)
        faces = [([P(a0, p) for p in outline[:3]], mat), ([P(a1, p) for p in outline[:3]], mat)]
        for i in range(k):
            p, q = outline[i], outline[(i + 1) % k]
            faces.append(((P(a0, p), P(a0, q), P(a1, q)), mat))
        self.solid(faces, detail, lm)

    def beam(self, x0, x1, p, q, thick, mat):
        """a straight girder from p to q, both (y, z), x0 to x1 thick"""
        (ay, az), (by, bz) = p, q
        l = math.hypot(by - ay, bz - az) or 1
        ny, nz = -(bz - az) / l * thick / 2, (by - ay) / l * thick / 2
        self.extrude([(ay + ny, az + nz), (by + ny, bz + nz), (by - ny, bz - nz), (ay - ny, az - nz)], x0, x1, mat, along="x")

    def pipe(self, x, y0, y1, z, inner, outer, mat, parts=12, along="y"):
        """a round drain mouth or culvert: its middle is at x, z and it runs from y0 to y1
        (with along="x" the other way round: middle at y = x, running from x = y0 to y1)"""
        for i in range(parts):
            a, b = 2 * math.pi * i / parts, 2 * math.pi * (i + 1) / parts
            ring = [(x + r * math.cos(t), z + r * math.sin(t)) for r, t in ((inner, a), (outer, a), (outer, b), (inner, b))]
            self.extrude(ring, y0, y1, mat, along=along)

    def static(self, model, x, y, z, yaw=0, solid=6, fade=0, **keys):
        v = dict(origin="%d %d %d" % (x, y, z), angles="0 %d 0" % yaw, model=model, solid=solid, skin=0)
        if not fade and "_skybox" not in model:
            if "props_interiors/" in model or "props_junk/" in model or "furniture" in model:
                fade = 1800                               # small things fade away at a distance
            elif "gravestone" in model or "gaspump" in model or "hedge_" in model:
                fade = 2800
            elif "stopsign" in model or "yieldsign" in model or "traffic_light" in model:
                fade = 4200
            elif "tree_" in model or "fallentree" in model or "rockgranite" in model:
                fade = 5200
        if fade:
            v.update(fademindist=fade, fademaxdist=fade + 1200)
        v.update(keys)
        self.ent("prop_static", **v)

    def railing(self, x0, y0, x1, y1, z):
        """a run of Half-Life 2 iron fence (260 long, 108 tall) from (x0, y0) to (x1, y1), standing on height z"""
        along_x = abs(x1 - x0) >= abs(y1 - y0)
        length = abs(x1 - x0) if along_x else abs(y1 - y0)
        if length < 40:
            return
        n = max(1, int(round(length / 260.0)))
        for i in range(n):
            t = (i + 0.5) / n
            self.ent("prop_static", origin="%d %d %d" % (x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z + 54),
                     angles="0 %d 0" % (90 if along_x else 0), model="models/props_c17/fence03a.mdl", solid=6, skin=0,
                     fademindist=3600, fademaxdist=4600)

    def water(self, x0, y0, z0, x1, y1, z1, mat):
        self.box(x0, y0, z0, x1, y1, z1, {"top": (mat, "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5")}, lm=64)

    def grate(self, x0, y0, z0, x1, y1, z1):
        self.box(x0, y0, z0, x1, y1, z1, {"top": "metal/metalgrate013a", "sides": "metal/metalgrate013a", "bottom": "metal/metalgrate013a"},
                 detail=True)

    # ---- entities
    @contextlib.contextmanager
    def group(self, classname, outputs=(), **keys):
        """the solids made inside become one brush entity (a gate, a button, a trigger)"""
        self.into = []
        yield
        solids, self.into = "".join(self.into), None
        body = "".join('\t"%s" "%s"\n' % (k.rstrip("_"), v) for k, v in keys.items())
        if outputs:
            body += "\tconnections\n\t{\n" + "".join('\t\t"%s" "%s"\n' % o for o in outputs) + "\t}\n"
        self.ents.append('entity\n{\n\t"id" "%d"\n\t"classname" "%s"\n%s%s}\n' % (self.uid(), classname, body, solids))

    def node(self, x, y, z):
        """a point NPCs can walk to; returns its number, for forced links"""
        self.ent("info_node", origin="%d %d %d" % (x, y, z))
        return self.nodes

    def bar_links(self):
        """NPCs may not plan a way across any of the lines in self.barred (a gate that stays shut for them)"""
        def side(p, q, r):
            return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
        for p, q in self.barred:
            near = [s for s in self.spots if abs(s[1] - p[0]) < 1000 and abs(s[2] - p[1]) < 1000 and s[3] < 150]
            for i, a in enumerate(near):
                for b in near[i + 1:]:
                    u, w = a[1:3], b[1:3]
                    if side(p, q, u) * side(p, q, w) < 0 and side(u, w, p) * side(u, w, q) < 0:
                        self.ent("info_node_link", origin="0 0 0", startnode=a[0], endnode=b[0], initialstate=0, linktype=1)

    def link(self, a, b):
        """make sure NPCs know they can walk from one node to the other (through a door or a gate)"""
        self.ent("info_node_link", origin="0 0 0", startnode=a, endnode=b, initialstate=1, linktype=1)

    def ent(self, classname, **keys):
        if classname in ("info_node", "info_node_air"):
            self.nodes += 1
            keys["nodeid"] = self.nodes
            if classname == "info_node":
                self.spots.append((self.nodes,) + tuple(float(k) for k in keys["origin"].split()))
        body = "".join('\t"%s" "%s"\n' % (k.rstrip("_"), v) for k, v in keys.items())
        self.ents.append('entity\n{\n\t"id" "%d"\n\t"classname" "%s"\n%s}\n' % (self.uid(), classname, body))

    def text(self, sky):
        return ('versioninfo\n{\n\t"editorversion" "400"\n\t"mapversion" "1"\n\t"formatversion" "100"\n\t"prefab" "0"\n}\n'
                'world\n{\n\t"id" "1"\n\t"mapversion" "1"\n\t"classname" "worldspawn"\n\t"skyname" "%s"\n\t"maxpropscreenwidth" "-1"\n'
                % sky + "".join(self.solids) + "}\n" + "".join(self.ents) + ('entity\n{\n\t"id" "%d"\n\t"classname" "func_detail"\n%s}\n' % (self.uid(), "".join(self.details))))


def board(v, name, x, y, z, w, h, facing, pixels=(512, 128), plain="tbmg/map/curb"):
    """a painted board `w` x `h` standing at (x, y, z = its bottom), readable from `facing` (n, s, e or w)"""
    su, sv = w / pixels[0], h / pixels[1]
    down = "[0 0 -1 %g] %g" % ((z + h) / sv, sv)
    half = w / 2
    mats = {"sides": plain, "top": plain, "bottom": plain}
    if facing in "ns":
        u = "[1 0 0 %g] %g" % (-(x - half) / su, su) if facing == "s" else "[-1 0 0 %g] %g" % ((x + half) / su, su)
        mats["front" if facing == "s" else "back"] = (name, u, down)
        v.box(x - half, y - 2, z, x + half, y + 2, z + h, mats, detail=True)
    else:
        u = "[0 1 0 %g] %g" % (-(y - half) / su, su) if facing == "e" else "[0 -1 0 %g] %g" % ((y + half) / su, su)
        mats["right" if facing == "e" else "left"] = (name, u, down)
        v.box(x - 2, y - half, z, x + 2, y + half, z + h, mats, detail=True)


def sign(v, key, lit, x, y, z, face="s", width=512):
    """a name board on a wall facing south (or "n")"""
    name = "tbmg/map/sign_%s%s" % (key, "_lit" if lit else "")
    h, hw, s = width // 4, width // 2, width / 512
    south = face == "s"
    tex = (name, "[%d 0 0 %g] %g" % (1 if south else -1, (-(x - hw) if south else (x + hw)) / s, s), "[0 0 -1 %g] %g" % ((z + h) / (h / 128), h / 128))
    y0, y1 = (y - 8, y) if south else (y, y + 8)
    v.box(x - hw, y0, z, x + hw, y1, z + h, {"front" if south else "back": tex, "sides": "tbmg/map/curb", "top": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, detail=True)
