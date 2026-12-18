"""Geometry, texture and Source-engine export helpers for the TbMg vehicle models.

Design space: +Y = nose, +X = right, +Z = up, z = 0 is the road, units are Source units (inches).
"""
import json, math, os, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFont

# ------------------------------------------------------------------ curves
def pchip(keys):
    """Monotone cubic through (x, y) keys (no overshoot), clamped outside the range."""
    keys = sorted(keys)
    xs = [k[0] for k in keys]; ys = [k[1] for k in keys]; n = len(xs)
    if n == 1: return lambda x: ys[0]
    d = [(ys[i+1]-ys[i])/max(xs[i+1]-xs[i], 1e-9) for i in range(n-1)]
    m = [d[0]] + [0 if d[i-1]*d[i] <= 0 else 2/(1/d[i-1]+1/d[i]) for i in range(1, n-1)] + [d[-1]]
    def f(x):
        if x <= xs[0]: return ys[0]
        if x >= xs[-1]: return ys[-1]
        i = 0
        while x > xs[i+1]: i += 1
        h = xs[i+1]-xs[i]; t = (x-xs[i])/h; t2 = t*t; t3 = t2*t
        return (2*t3-3*t2+1)*ys[i] + (t3-2*t2+t)*h*m[i] + (-2*t3+3*t2)*ys[i+1] + (t3-t2)*h*m[i+1]
    return f

def lerp(a, b, t): return a + (b-a)*t

def in_poly(y, z, poly):
    c = False
    for i in range(len(poly)):
        y1, z1 = poly[i]; y2, z2 = poly[(i+1) % len(poly)]
        if (z1 > z) != (z2 > z) and y < (y2-y1)*(z-z1)/(z2-z1)+y1: c = not c
    return c

# ------------------------------------------------------------------ builder
DETAIL = 1.0            # under 1: the "optimized" models, with rounder things made of fewer sides and no chamfers


def sides(n, least):
    return n if DETAIL >= 1 else max(least, int(round(n * DETAIL)))


class Mesh:
    """Triangle soup: (material, smoothing group, [3 positions], [3 uvs])."""
    def __init__(self):
        self.tris = []
        self.group = 0

    def new_group(self):
        self.group += 1
        return self.group

    def tri(self, a, b, c, mat, uv=None, group=None):
        a, b, c = (tuple(float(v) for v in p) for p in (a, b, c))
        u = np.subtract(b, a); v = np.subtract(c, a)
        if np.linalg.norm(np.cross(u, v)) < 1e-4: return
        if not isinstance(mat, str):          # (material name, fixed uv) swatch
            uv = uv or [mat[1]]*3; mat = mat[0]
        self.tris.append((mat, self.group if group is None else group, [a, b, c], uv or [(0.5, 0.5)]*3))

    def quad(self, a, b, c, d, mat, uv=None):
        self.tri(a, b, c, mat, uv and [uv[0], uv[1], uv[2]])
        self.tri(a, c, d, mat, uv and [uv[0], uv[2], uv[3]])

    def extend(self, other):
        off = self.group + 1
        self.tris += [(m, g+off, p, uv) for m, g, p, uv in other.tris]
        self.group = off + other.group

    # ---- primitives
    def box(self, c, half, mat, bevel=0.0, yaw=0.0, pitch=0.0, roll=0.0):
        """Chamfered box. yaw about Z, pitch about X, roll about Y (degrees)."""
        self.new_group()
        hx, hy, hz = half
        b = min(bevel, hx*0.9, hy*0.9, hz*0.9) if DETAIL >= 1 else 0
        R = rot(yaw, pitch, roll)
        def T(x, y, z):
            v = R @ np.array((x, y, z)); return (c[0]+v[0], c[1]+v[1], c[2]+v[2])
        if b <= 0:
            P = {(i, j, k): T(i*hx, j*hy, k*hz) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)}
            for ax in range(3):
                for s in (-1, 1):
                    self.new_group()
                    o = [i for i in range(3) if i != ax]
                    pts = []
                    for u, v in ((-1,-1), (1,-1), (1,1), (-1,1)):
                        k = [0, 0, 0]; k[ax] = s; k[o[0]] = u; k[o[1]] = v; pts.append(P[tuple(k)])
                    self.quad(*pts, mat)
            return
        def V(i, j, k, ax):   # corner (i,j,k) on the face normal to axis ax
            x = i*(hx if ax == 0 else hx-b); y = j*(hy if ax == 1 else hy-b); z = k*(hz if ax == 2 else hz-b)
            return T(x, y, z)
        S = (-1, 1)
        for s in S:
            self.quad(V(s,-1,-1,0), V(s,1,-1,0), V(s,1,1,0), V(s,-1,1,0), mat)
            self.quad(V(-1,s,-1,1), V(1,s,-1,1), V(1,s,1,1), V(-1,s,1,1), mat)
            self.quad(V(-1,-1,s,2), V(1,-1,s,2), V(1,1,s,2), V(-1,1,s,2), mat)
        for i in S:
            for j in S: self.quad(V(i,j,-1,0), V(i,j,1,0), V(i,j,1,1), V(i,j,-1,1), mat)
            for k in S: self.quad(V(i,-1,k,0), V(i,1,k,0), V(i,1,k,2), V(i,-1,k,2), mat)
        for j in S:
            for k in S: self.quad(V(-1,j,k,1), V(1,j,k,1), V(1,j,k,2), V(-1,j,k,2), mat)
        for i in S:
            for j in S:
                for k in S: self.tri(V(i,j,k,0), V(i,j,k,1), V(i,j,k,2), mat)

    def cyl(self, p0, p1, r, mat, n=14, caps=True, r1=None):
        n = sides(n, 6)
        self.new_group()
        p0 = np.array(p0, float); p1 = np.array(p1, float); r1 = r if r1 is None else r1
        d = p1-p0; d /= np.linalg.norm(d)
        a = np.cross(d, (0, 0, 1) if abs(d[2]) < 0.9 else (1, 0, 0)); a /= np.linalg.norm(a); b = np.cross(d, a)
        ring = lambda p, rr: [p + rr*(math.cos(t)*a + math.sin(t)*b) for t in np.linspace(0, 2*math.pi, n+1)]
        R0, R1 = ring(p0, r), ring(p1, r1)
        for i in range(n): self.quad(R0[i], R0[i+1], R1[i+1], R1[i], mat)
        if caps:
            self.new_group()
            for i in range(n):
                self.tri(p0, R0[i+1], R0[i], mat); self.tri(p1, R1[i], R1[i+1], mat)

    def tube(self, pts, r, mat, n=8, closed=False):
        n = sides(n, 3)
        self.new_group()
        P = [np.array(p, float) for p in pts]
        if closed: P = P + [P[0]]
        rings = []; prev = None
        for i, p in enumerate(P):
            d = P[min(i+1, len(P)-1)] - P[max(i-1, 0)]
            d /= (np.linalg.norm(d) or 1)
            if prev is None:
                a = np.cross(d, (0, 0, 1) if abs(d[2]) < 0.9 else (1, 0, 0))
            else:
                a = prev - d*np.dot(prev, d)
            a /= (np.linalg.norm(a) or 1); prev = a; b = np.cross(d, a)
            rings.append([p + r*(math.cos(t)*a + math.sin(t)*b) for t in np.linspace(0, 2*math.pi, n+1)])
        for i in range(len(rings)-1):
            for k in range(n): self.quad(rings[i][k], rings[i][k+1], rings[i+1][k+1], rings[i+1][k], mat)
        if not closed:
            for ring, p in ((rings[0], P[0]), (rings[-1], P[-1])):
                for k in range(n): self.tri(p, ring[k], ring[k+1], mat)

    def prism(self, poly_yz, x0, x1, mat):
        """Extrude a convex side-view polygon [(y, z), ...] across x0..x1."""
        self.new_group()
        a = [(x0, y, z) for y, z in poly_yz]; b = [(x1, y, z) for y, z in poly_yz]
        for i in range(len(a)):
            j = (i+1) % len(a)
            self.new_group(); self.quad(a[i], a[j], b[j], b[i], mat)
        self.new_group()
        for i in range(1, len(a)-1):
            self.tri(a[0], a[i+1], a[i], mat); self.tri(b[0], b[i], b[i+1], mat)

    def mirrored(self):
        m = Mesh(); m.group = self.group
        for mat, g, p, uv in self.tris:
            q = [(-x, y, z) for x, y, z in p]
            m.tris.append((mat, g, [q[0], q[2], q[1]], [uv[0], uv[2], uv[1]]))
        return m

    def moved(self, fn):
        m = Mesh(); m.group = self.group
        m.tris = [(mat, g, [fn(p) for p in pts], uv) for mat, g, pts, uv in self.tris]
        return m

    def normals(self, crease=48.0):
        """Per-corner normals: faces sharing a vertex are smoothed when within `crease` degrees of each other."""
        fn = []
        for _, _, p, _ in self.tris:
            n = np.cross(np.subtract(p[1], p[0]), np.subtract(p[2], p[0])); l = np.linalg.norm(n)
            fn.append((n/l if l else n, l))
        at = {}
        for i, (_, g, p, _) in enumerate(self.tris):
            for v in p: at.setdefault((g, round(v[0], 2), round(v[1], 2), round(v[2], 2)), []).append(i)
        cosc = math.cos(math.radians(crease)); out = []
        for i, (_, g, p, _) in enumerate(self.tris):
            ni = []
            for v in p:
                s = np.zeros(3)
                for j in at[(g, round(v[0], 2), round(v[1], 2), round(v[2], 2))]:
                    d = float(np.dot(fn[i][0], fn[j][0]))
                    if abs(d) >= cosc: s += fn[j][0]*fn[j][1]*(1 if d >= 0 else -1)
                l = np.linalg.norm(s)
                ni.append(tuple(s/l) if l else tuple(fn[i][0]))
            out.append(ni)
        return out

def rot(yaw=0, pitch=0, roll=0):
    y, p, r = map(math.radians, (yaw, pitch, roll))
    Z = np.array([[math.cos(y), -math.sin(y), 0], [math.sin(y), math.cos(y), 0], [0, 0, 1]])
    X = np.array([[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]])
    Y = np.array([[math.cos(r), 0, math.sin(r)], [0, 1, 0], [-math.sin(r), 0, math.cos(r)]])
    return Z @ X @ Y

def outward(mesh, center):
    """Flip triangles so their normals point away from `center` (for tidy lighting on open shells)."""
    out = []
    for mat, g, p, uv in mesh.tris:
        n = np.cross(np.subtract(p[1], p[0]), np.subtract(p[2], p[0]))
        c = np.mean(p, axis=0)
        if np.dot(n, c - center(c)) < 0: p = [p[0], p[2], p[1]]; uv = [uv[0], uv[2], uv[1]]
        out.append((mat, g, p, uv))
    mesh.tris = out

# ------------------------------------------------------------------ materials
MATDIR = "models/tbmg/vehicles"

class Palette:
    CELL, N = 16, 16
    # Compiled models point at a color by its slot on the sheet, so a color must never change slot:
    # the order is kept in palette.json, and new colors are only ever added at the end.
    FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "palette.json")
    def __init__(self):
        self.colors = []
        if os.path.isfile(self.FILE):
            with open(self.FILE) as f:
                self.colors = [tuple(c) for c in json.load(f)]
    def save(self):
        with open(self.FILE, "w", newline="\n") as f:
            f.write(json.dumps([list(c) for c in self.colors]) + "\n")
    def mat(self, rgb, glow=False, shiny=False):
        rgb = tuple(int(v) for v in rgb)
        if rgb not in self.colors: self.colors.append(rgb)
        i = self.colors.index(rgb)
        assert i < self.N*self.N
        uv = ((i % self.N + 0.5)/self.N, (i // self.N + 0.5)/self.N)   # v measured from the image top
        return ("glow" if glow else ("chrome" if shiny else "pal"), uv)
    def image(self):
        im = Image.new("RGBA", (self.N*self.CELL,)*2, (255, 0, 255, 255)); d = ImageDraw.Draw(im)
        for i, c in enumerate(self.colors):
            x, y = (i % self.N)*self.CELL, (i // self.N)*self.CELL
            d.rectangle((x, y, x+self.CELL-1, y+self.CELL-1), fill=c+(255,))
        return im

def font(name, size):
    for f in ({"impact": ["impact.ttf"], "black": ["ariblk.ttf", "arialbd.ttf"], "bold": ["arialbd.ttf"], "serif": ["georgiab.ttf", "timesbd.ttf"]}[name]):
        try: return ImageFont.truetype("C:/Windows/Fonts/" + f, size)
        except OSError: pass
    return ImageFont.load_default()

def text_image(lines, color, fnt="impact", size=150, outline=None, spacing=0.08, align="center"):
    f = font(fnt, size)
    boxes = [f.getbbox(t) for t in lines]
    w = max(b[2]-b[0] for b in boxes) + 16
    lh = int(size*(1.0+spacing))
    im = Image.new("RGBA", (w, lh*len(lines)+16), color+(0,))
    d = ImageDraw.Draw(im)
    for i, (t, b) in enumerate(zip(lines, boxes)):
        x = (w-(b[2]-b[0]))/2 - b[0] if align == "center" else 8 - b[0]
        d.text((x, 8+i*lh), t, font=f, fill=color+(255,), stroke_width=(6 if outline else 0), stroke_fill=(outline+(255,)) if outline else None)
    return im.crop(im.getbbox())

class Atlas:
    """Shelf-packed decal atlas. add() returns (u0, v0, u1, v1, aspect)."""
    def __init__(self, size=1024):
        self.size = size; self.im = Image.new("RGBA", (size, size), (0, 0, 0, 0)); self.x = self.y = self.h = 4; self.cache = {}
    def add(self, key, img):
        if key in self.cache: return self.cache[key]
        img = img.copy()
        img.thumbnail((self.size-8, 384), Image.LANCZOS)
        w, h = img.size
        if self.x + w + 4 > self.size: self.x = 4; self.y += self.h + 8; self.h = 0
        assert self.y + h < self.size, "decal atlas full"
        self.im.paste(img, (self.x, self.y))
        r = (self.x/self.size, self.y/self.size, (self.x+w)/self.size, (self.y+h)/self.size, w/h)
        self.x += w + 8; self.h = max(self.h, h); self.cache[key] = r
        return r

def write_vtf(path, img, alpha=True):
    img = img.convert("RGBA")
    mips = [img]
    while mips[-1].width > 1 or mips[-1].height > 1:
        a = mips[-1]; mips.append(a.resize((max(1, a.width//2), max(1, a.height//2)), Image.BOX))
    flags = 0x2000 if alpha else 0   # EIGHTBITALPHA
    hdr = struct.pack("<4sIIIHHIHH4x3f4xfiBiBBH", b"VTF\0", 7, 2, 80, img.width, img.height, flags, 1, 0,
                      0.3, 0.3, 0.3, 1.0, 0, len(mips), -1, 0, 0, 1)
    hdr += b"\0"*(80-len(hdr))
    with open(path, "wb") as f:
        f.write(hdr)
        for m in reversed(mips): f.write(m.tobytes())

def vmt(path, shader, params):
    with open(path, "w", newline="\n") as f:
        f.write('"%s"\n{\n' % shader)
        for k, v in params.items(): f.write('\t"%s" "%s"\n' % (k, v))
        f.write("}\n")

# ------------------------------------------------------------------ SMD / QC
def studio(p):
    """studiomdl turns meshes 90 degrees; feed it the inverse so the model matches design space."""
    return (p[1], -p[0], p[2])

def skeleton(bones=()):
    """the node and skeleton blocks: a root, and under it one bone at each (name, position) in `bones`"""
    out = ["version 1", "nodes", '0 "root" -1']
    out += ['%d "%s" 0' % (i + 1, name) for i, (name, _) in enumerate(bones)]
    out += ["end", "skeleton", "time 0", "0 0 0 0 0 0 0"]
    out += ["%d %.4f %.4f %.4f 0 0 0" % ((i + 1,) + tuple(at)) for i, (_, at) in enumerate(bones)]
    return out + ["end"]


def write_smd(path, mesh, xform=None, bones=(), owner=None):
    """bones = [(name, position)] turning on their own; owner[i] = which bone triangle i belongs to (0 = the body)"""
    ns = mesh.normals()
    placed = [(name, studio(xform(at) if xform else at)) for name, at in bones]
    out = skeleton(placed) + ["triangles"]
    for index, ((mat, _, p, uv), n) in enumerate(zip(mesh.tris, ns)):
        bone = owner[index] if owner else 0
        out.append(mat)
        for i in range(3):
            q, m = p[i], n[i]
            if xform: q, m = xform(q), xform(m)
            q, m = studio(q), studio(m)
            out.append("0 %.4f %.4f %.4f %.4f %.4f %.4f %.5f %.5f 1 %d 1.0" % (q[0], q[1], q[2], m[0], m[1], m[2], uv[i][0], 1.0-uv[i][1], bone))
    out.append("end")
    with open(path, "w", newline="\n") as f: f.write("\n".join(out)+"\n")

def blank_smd(path, bones=(), xform=None):
    placed = [(name, studio(xform(at) if xform else at)) for name, at in bones]
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(skeleton(placed)) + "\n")

def write_phys_smd(path, pieces, xform=None):
    """pieces: list of 8-corner convex hulls, each [(x,y,z)]*8 ordered by bit pattern x|y<<1|z<<2."""
    faces = [(0,2,3,1), (4,5,7,6), (0,1,5,4), (2,6,7,3), (0,4,6,2), (1,3,7,5)]
    out = ["version 1", "nodes", '0 "root" -1', "end", "skeleton", "time 0", "0 0 0 0 0 0 0", "end", "triangles"]
    for pts in pieces:
        pts = [xform(p) if xform else p for p in pts]
        cen = np.mean(pts, axis=0)
        for f in faces:
            for tri in ((f[0], f[1], f[2]), (f[0], f[2], f[3])):
                a, b, c = (np.array(pts[i], float) for i in tri)
                n = np.cross(b-a, c-a); n /= (np.linalg.norm(n) or 1)
                out.append("phys")
                for i in tri:
                    q = studio(pts[i]); d = np.array(pts[i])-cen; d /= (np.linalg.norm(d) or 1); d = studio(d)   # shared normal per corner = one piece
                    out.append("0 %.4f %.4f %.4f %.4f %.4f %.4f 0 0 1 0 1.0" % (q[0], q[1], q[2], d[0], d[1], d[2]))
    out.append("end")
    with open(path, "w", newline="\n") as f: f.write("\n".join(out)+"\n")

def cuboid(x0, x1, y0, y1, z0, z1):
    return [(x1 if i & 1 else x0, y1 if i & 2 else y0, z1 if i & 4 else z0) for i in range(8)]

def taper_hull(y0, y1, z0, z1, w0, w1, ya=None, yb=None):
    """Convex piece: bottom rectangle (y0..y1, +-w0), top rectangle (ya..yb, +-w1)."""
    ya = y0 if ya is None else ya; yb = y1 if yb is None else yb
    pts = []
    for i in range(8):
        top = i & 4; w = w1 if top else w0
        pts.append((w if i & 1 else -w, (yb if top else y1) if i & 2 else (ya if top else y0), z1 if top else z0))
    return pts
