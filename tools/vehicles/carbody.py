"""Lofted car shell with wheel arches, greenhouse, windows and surface-hugging decals."""
import math
import numpy as np
from meshlib import *

PAL = Palette()
def C(rgb, **kw): return PAL.mat(rgb, **kw)

BLACK, DARK, RUBBER = (14, 15, 17), (38, 40, 46), (22, 22, 24)
CHROME, SILVER, STEEL = (222, 226, 232), (170, 175, 184), (112, 116, 126)
WHITE, RED, AMBER, BLUE = (244, 246, 250), (196, 24, 28), (250, 160, 22), (20, 82, 200)
LAMP_W, LAMP_R, LAMP_A = (250, 250, 240), (255, 36, 30), (255, 170, 30)
GLASS = ("glass", (0.5, 0.5))

class Body:
    def __init__(self, m, paint, y0, y1, w, zb, zs, zm=28, crown=1.4, wt=2.0, arches=(), wz=16.5, gh=None,
                 clad=None, rocker=None, bed=None, flare=None, open_rear=False):
        self.m, self.paint = m, paint
        self.y0, self.y1, self.arches, self.wz, self.gh, self.clad, self.bed = y0, y1, arches, wz, gh, clad, bed
        self.rocker, self.crown, self.wt, self.flare = rocker, crown, wt, flare
        f = lambda v: pchip(v) if isinstance(v, list) else (lambda x, v=v: v)
        self.w, self.zb, self.zs, self.zm = f(w), f(zb), f(zs), f(zm)
        if gh:
            self.zr = f(gh["zr"])
            mid = (gh["rt"]+gh["ft"])/2
            self.hmax = max(self.zr(mid)-self.zs(mid), 1)
            self.xbmid = self.w(mid)-wt-1.8

    # ---- cross sections
    def arch(self, y):
        z = -1e9
        for ay, r in self.arches:
            if abs(y-ay) < r: z = max(z, self.wz + math.sqrt(r*r-(y-ay)**2))
        return z

    def lower(self, y):
        w, zb, zs, zm, wt = self.w(y), self.zb(y), self.zs(y), self.zm(y), self.wt
        zm = min(zm, zs-4)
        pts = [(0, zb), (w-5, zb), (w-1.2, zb+3.5), (w, zm), (w-wt*0.35, (zm+zs)/2+1), (w-wt, zs-1.3), (w-wt-1.8, zs),
               ((w-wt)*0.6, zs+self.crown*0.75), (0, zs+self.crown)]
        a = self.arch(y)
        if a > -1e8:
            for i in (1, 2, 3, 4, 5):
                x, z = pts[i]
                if z < a: pts[i] = (w if i > 1 else w-5, min(a, zs-1.3))
        return pts

    def top(self, y):
        g = self.gh
        if not g or not (g["rb"] <= y <= g["fb"]): return None
        if y > g["ft"]: return lerp(self.zr(g["ft"]), self.zs(g["fb"]), (y-g["ft"])/max(g["fb"]-g["ft"], 1e-6))
        if y < g["rt"]: return lerp(self.zs(g["rb"]), self.zr(g["rt"]), (y-g["rb"])/max(g["rt"]-g["rb"], 1e-6))
        u = (y-g["rt"])/max(g["ft"]-g["rt"], 1e-6)
        return self.zr(y) + 0.9*math.sin(math.pi*u)

    def gx(self, y, t):
        """Greenhouse side wall: half width at height fraction t (0 = belt, 1 = roof edge)."""
        xb = self.w(y)-self.wt-1.8
        h = max((self.top(y) or self.zs(y)) - self.zs(y), 0)
        xt = xb + (self.gh["wr"]-self.xbmid)*min(h/self.hmax, 1.0)
        return lerp(xb, xt, t)

    def side_x(self, y, z):
        y = min(max(y, self.y0), self.y1)
        top = self.top(y)
        if top is not None and z > self.zs(y) and top - self.zs(y) > 2:
            t = min((z-self.zs(y))/max(top-1.4-self.zs(y), 0.1), 1.0)
            return self.gx(y, t)
        pts = self.lower(y)[1:7]
        if z <= pts[0][1]: return pts[2][0] if self.arch(y) > -1e8 else pts[0][0]
        for (x1, z1), (x2, z2) in zip(pts, pts[1:]):
            if z1 <= z <= z2 and z2 > z1: return lerp(x1, x2, (z-z1)/(z2-z1))
        return pts[-1][0]

    def edge_z(self, y):
        """Highest point of the side of the body at y: the roof edge in the cabin, else the hood / deck line.
        Anything drawn above this would hang in mid air."""
        y = min(max(y, self.y0), self.y1)
        top = self.top(y)
        if top is not None and top - self.zs(y) > 2: return top - 1.4
        return self.zs(y)

    def hug_z(self, y, z):
        """Move a trim height onto real bodywork: below the hood line, and above any wheel opening."""
        z = min(z, self.edge_z(y))
        a = self.arch(y)
        if a > -1e8: z = max(z, min(a+0.3, self.zs(y)-1.3))
        return z

    def top_z(self, y, x):
        """Height of the upper surface (roof if there is a greenhouse, else hood / deck)."""
        x = abs(x); t = self.top(y)
        if t is not None and t - self.zs(y) > 2 and x <= self.gx(y, 1): return t + 0.8*(1-x/max(self.gx(y, 1), 1))
        pts = self.lower(y)[6:]
        for (x1, z1), (x2, z2) in zip(pts, pts[1:]):
            if x2 <= x <= x1 and x1 > x2: return lerp(z2, z1, (x-x2)/(x1-x2))
        return pts[-1][1]

    def stations(self, a, b, step, extra=()):
        ys = set(np.round(np.arange(a, b, step), 3)) | {a, b}
        ys |= {e for e in extra if a <= e <= b}
        return sorted(float(v) for v in ys)

    # ---- build
    def build(self):
        m = self.m
        extra = []
        for ay, r in self.arches: extra += [ay-r, ay-r+0.6, ay-r*0.92, ay-r*0.75, ay, ay+r*0.75, ay+r*0.92, ay+r-0.6, ay+r]
        if self.gh: extra += [self.gh[k] for k in ("rb", "rt", "ft", "fb")]
        if self.bed: extra += [self.bed[0], self.bed[1]]
        ys = self.stations(self.y0, self.y1, 2.6, extra)
        half = Mesh()
        gsmooth = half.new_group(); under = half.new_group(); shoulder = half.new_group(); deck = half.new_group()
        black = C(BLACK)
        rings = [self.lower(y) for y in ys]
        for i in range(len(ys)-1):
            y_a, y_b = ys[i], ys[i+1]; A, B = rings[i], rings[i+1]; ym = (y_a+y_b)/2
            for s in range(8):
                p = [(A[s][0], y_a, A[s][1]), (B[s][0], y_b, B[s][1]), (B[s+1][0], y_b, B[s+1][1]), (A[s+1][0], y_a, A[s+1][1])]
                zc = sum(q[2] for q in p)/4
                mat = self.paint
                if s == 0: mat = black
                elif s == 1 and self.rocker: mat = self.rocker
                if self.clad and zc < self.clad(ym) and s < 5: mat = C(DARK)
                if self.bed and self.bed[0] <= ym <= self.bed[1] and s >= 6: continue
                half.group = under if s == 0 else (gsmooth if s < 5 else (shoulder if s == 5 else deck))
                half.quad(p[0], p[1], p[2], p[3], mat)
        for y, ring, flip in ((self.y0, rings[0], False), (self.y1, rings[-1], True)):
            half.new_group()
            cz = (ring[0][1]+ring[-1][1])/2
            for s in range(8):
                a = (ring[s][0], y, ring[s][1]); b = (ring[s+1][0], y, ring[s+1][1])
                if self.bed and y == self.y0 and s >= 6: continue
                if flip: half.tri((0, y, cz), b, a, self.paint)
                else: half.tri((0, y, cz), a, b, self.paint)
            if self.bed and y == self.y0:
                half.tri((0, y, cz), (ring[6][0], y, ring[6][1]), (0, y, ring[6][1]), self.paint)
        if self.gh: self._greenhouse(half)
        if self.bed: self._bed(half)
        for ay, r in self.arches: self._well(half, ay, r)
        m.extend(half); m.extend(half.mirrored())
        if self.gh:
            for poly in self.gh.get("windows", []): self.window_frame(poly)
        return self

    def _greenhouse(self, half):
        g = self.gh
        ys = self.stations(g["rb"], g["fb"], 1.5, [g["rt"], g["ft"]])
        ts = [i/14 for i in range(15)]
        def ring(y):
            zs = self.zs(y); top = self.top(y); h = top-zs
            zt = zs + max(h-1.4, 0)
            pts = [(self.gx(y, t), lerp(zs-0.05, zt, t)) for t in ts]
            xt = self.gx(y, 1); k = min(h/6, 1)
            pts += [(xt-2.4*k, top-0.25*k), (xt*0.55, top+0.45*k), (0, top+0.8*k)]
            return pts
        R = [ring(y) for y in ys]
        gside = half.new_group(); gtop = half.new_group()
        pillars = g.get("black", [])
        for i in range(len(ys)-1):
            ya, yb = ys[i], ys[i+1]; ym = (ya+yb)/2; A, B = R[i], R[i+1]
            for s in range(len(A)-1):
                p = [(A[s][0], ya, A[s][1]), (B[s][0], yb, B[s][1]), (B[s+1][0], yb, B[s+1][1]), (A[s+1][0], ya, A[s+1][1])]
                zc = sum(q[2] for q in p)/4
                if s < len(ts)-1:
                    mat = self.paint
                    if any(in_poly(ym, zc, w) for w in g.get("windows", [])): mat = GLASS
                    elif any(a <= ym <= b for a, b in pillars) and zc > self.zs(ym)+1.5: mat = C(BLACK)
                    half.group = gside
                else:
                    front = g["ft"] < ym < g["fb"]-1.5
                    rear = g["rb"]+1.5 < ym < g["rt"] and not g.get("solid_rear")
                    mat = GLASS if (front or rear) and s >= len(ts) else self.paint
                    half.group = gtop
                half.quad(*p, mat)

    def _bed(self, half):
        a, b, zf = self.bed
        half.new_group()
        inner = C((32, 33, 36))
        ys = self.stations(a, b, 4)
        for i in range(len(ys)-1):
            y1, y2 = ys[i], ys[i+1]
            e1, e2 = self.lower(y1)[6], self.lower(y2)[6]
            half.quad((e1[0]-1.5, y1, e1[1]), (e2[0]-1.5, y2, e2[1]), (e2[0]-2.5, y2, zf), (e1[0]-2.5, y1, zf), inner)
            half.quad((e1[0], y1, e1[1]), (e2[0], y2, e2[1]), (e2[0]-1.5, y2, e2[1]+0.6), (e1[0]-1.5, y1, e1[1]+0.6), C(BLACK))
            half.quad((0, y1, zf), (e1[0]-2.5, y1, zf), (e2[0]-2.5, y2, zf), (0, y2, zf), inner)
        for y in (a, b):
            e = self.lower(y)[6]
            half.new_group(); half.quad((0, y, zf), (e[0]-2, y, zf), (e[0]-1.5, y, e[1]), (0, y, e[1]+1), inner if y == b else self.paint)

    def _well(self, half, ay, r):
        half.new_group()
        black = C((8, 8, 10))
        w = self.w(ay)
        pts = [(ay + r*0.985*math.cos(t), self.wz + r*0.985*math.sin(t)) for t in np.linspace(0, math.pi, 15)]
        for (y1, z1), (y2, z2) in zip(pts, pts[1:]):
            half.quad((w-15, y1, z1), (w-0.6, y1, z1), (w-0.6, y2, z2), (w-15, y2, z2), black)
            half.tri((w-15, ay, self.wz), (w-15, y1, z1), (w-15, y2, z2), black)
        if self.flare:
            mat, rad = self.flare
            half.tube([(self.w(ay + (r+0.6)*math.cos(t))+0.1, ay + (r+0.6)*math.cos(t), self.wz + (r+0.6)*math.sin(t))
                       for t in np.linspace(0.02, math.pi-0.02, 18)], rad, mat, 6)

    # ---- surface-attached details (both sides unless sides says otherwise)
    def line(self, pts_yz, mat=None, r=0.35, off=0.1, sides=(1, -1), closed=False, roof=False):
        mat = mat or C(BLACK)
        fine = []
        seq = pts_yz + ([pts_yz[0]] if closed else [])
        for (y1, z1), (y2, z2) in zip(seq, seq[1:]):
            n = max(int(math.hypot(y2-y1, z2-z1)/2.5), 1)
            fine += [(lerp(y1, y2, i/n), lerp(z1, z2, i/n)) for i in range(n)]
        fine.append(seq[-1])
        fine = [(y, self.hug_z(y, z)) for y, z in fine]
        fine = [p for i, p in enumerate(fine) if i == 0 or math.dist(p, fine[i-1]) > 0.05]
        if len(fine) < 2: return
        for s in sides: self.m.tube([(s*(self.side_x(y, z)+off), y, z) for y, z in fine], r, mat, 5)

    def window_frame(self, poly):
        self.line(list(poly), r=0.75, off=0.05, closed=True)

    def band(self, mat, ya, yb, zlo, zhi, off=0.28, sides=(1, -1), top=None):
        """A stripe along the side. Where the body drops away (hood, deck) the stripe bends down with it.
        top: upper edge of the whole stripe set, so stripes stacked together bend together."""
        f = lambda v: v if callable(v) else (lambda y, v=v: v)
        zlo, zhi = f(zlo), f(zhi)
        ref = f(top) if top is not None else zhi
        drop = lambda y: max(0.0, ref(y) - (self.edge_z(y) - 0.15))
        zlo, zhi = (lambda y, g=zlo: g(y) - drop(y)), (lambda y, g=zhi: g(y) - drop(y))
        self.m.new_group()
        ys = self.stations(ya, yb, 2.2)
        for s in sides:
            for y1, y2 in zip(ys, ys[1:]):
                low = lambda y: min(max(zlo(y), self.arch(y)+0.3), zhi(y))     # stripes stop at the wheel openings
                if low(y1) >= zhi(y1) and low(y2) >= zhi(y2): continue
                for k in range(3):
                    def P(y, k):
                        z = lerp(low(y), zhi(y), k/3)
                        if self.arch(y) > -1e8: z = max(z, min(self.arch(y)+0.3, self.zs(y)-1.3))
                        return (s*(self.side_x(y, z)+off), y, z)
                    self.m.quad(P(y1, k), P(y2, k), P(y2, k+1), P(y1, k+1), mat)

    def decal(self, rect, y, z, h, sides=(1, -1), off=0.45, maxw=None):
        """Put atlas art on the side of the body, reading correctly from outside."""
        u0, v0, u1, v1, asp = rect
        wdt = h*asp
        if maxw and wdt > maxw: wdt, h = maxw, maxw/asp
        nu, nv = max(int(wdt/2), 1), max(int(h/2.5), 1)
        for s in sides:
            self.m.new_group()
            def P(i, j):
                yy = y + s*(i/nu-0.5)*wdt; zz = z + (0.5-j/nv)*h
                return (s*(self.side_x(yy, zz)+off), yy, zz)
            uv = lambda i, j: (lerp(u0, u1, i/nu), lerp(v0, v1, j/nv))
            for i in range(nu):
                for j in range(nv):
                    self.m.quad(P(i, j), P(i+1, j), P(i+1, j+1), P(i, j+1), ("decal", (0, 0)),
                                [uv(i, j), uv(i+1, j), uv(i+1, j+1), uv(i, j+1)])

    def top_decal(self, rect, y, width, off=0.5):
        """Lettering lying on the hood / deck, readable from in front of the car."""
        u0, v0, u1, v1, asp = rect
        h = width/asp; nu, nv = max(int(width/3), 1), max(int(h/2), 1)
        self.m.new_group()
        def P(i, j):
            x = (0.5-i/nu)*width; yy = y + (j/nv-0.5)*h
            return (x, yy, self.top_z(yy, x)+off)
        uv = lambda i, j: (lerp(u0, u1, i/nu), lerp(v0, v1, j/nv))
        for i in range(nu):
            for j in range(nv):
                self.m.quad(P(i, j), P(i+1, j), P(i+1, j+1), P(i, j+1), ("decal", (0, 0)),
                            [uv(i, j), uv(i+1, j), uv(i+1, j+1), uv(i, j+1)])

def flat_decal(m, rect, c, width, face):
    """Upright decal on a flat wall: face = 'front', 'back', 'right' or 'left'."""
    u0, v0, u1, v1, asp = rect
    h = width/asp
    right = {"front": (-1, 0, 0), "back": (1, 0, 0), "right": (0, 1, 0), "left": (0, -1, 0)}[face]
    def P(a, b): return tuple(c[k] + right[k]*(a-0.5)*width + (0, 0, 1)[k]*(0.5-b)*h for k in range(3))
    m.new_group()
    m.quad(P(0, 0), P(1, 0), P(1, 1), P(0, 1), ("decal", (0, 0)), [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

# ------------------------------------------------------------------ common car furniture
def mirrors(m, x, y, z, mat, big=False):
    for s in (1, -1):
        m.tube([(s*(x-1), y, z-1), (s*(x+4.5), y-1.2, z+0.6)], 0.9 if not big else 1.2, C(BLACK), 6)
        hx, hz = (2.6, 2.5) if not big else (2.6, 6)
        m.box((s*(x+6.6), y-1.6, z+1.4), (hx, 1.7, hz), mat, bevel=1.3)
        m.box((s*(x+6.6), y-3.4, z+1.4), (hx*0.82, 0.3, hz*0.82), C(SILVER, shiny=True))

def pushbar(m, y, w=17, z0=13, z1=38, wrap=34):
    black = C((18, 19, 22))
    for s in (1, -1):
        m.tube([(s*w, y-6, z0+2), (s*w, y+3.5, z0+5), (s*w, y+4, z1-4), (s*w, y+1, z1)], 1.7, black)
        m.box((s*(w-4.5), y+4.2, (z0+z1)/2), (1.1, 1.3, (z1-z0)*0.34), black, bevel=0.6)
        m.tube([(s*w, y+3.6, z1-9), (s*wrap, y-1, z1-9), (s*(wrap+3), y-7, z1-11)], 1.4, black)
    for z in (z0+7, z1-9, z1-2):
        m.tube([(-w, y+4.2, z), (w, y+4.2, z)], 1.4, black)

def roof_height(mesh, x, y, below):
    """Highest surface of mesh straight under (x, y), ignoring anything above `below`."""
    tri = np.array([t[2] for t in mesh.tris])
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    d = (b[:, 1]-c[:, 1])*(a[:, 0]-c[:, 0]) + (c[:, 0]-b[:, 0])*(a[:, 1]-c[:, 1])
    ok = np.abs(d) > 1e-6
    d = np.where(ok, d, 1)
    u = ((b[:, 1]-c[:, 1])*(x-c[:, 0]) + (c[:, 0]-b[:, 0])*(y-c[:, 1]))/d
    w = ((c[:, 1]-a[:, 1])*(x-c[:, 0]) + (a[:, 0]-c[:, 0])*(y-c[:, 1]))/d
    z = u*a[:, 2] + w*b[:, 2] + (1-u-w)*c[:, 2]
    hit = ok & (u >= -1e-6) & (w >= -1e-6) & (u+w <= 1+1e-6) & (z <= below)
    return float(z[hit].max()) if hit.any() else None

def face_y(mesh, x, z, front=True):
    """Where a line running nose to tail at (x, z) meets the outermost surface, or None."""
    tri = np.array([t[2] for t in mesh.tris])
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    d = (b[:, 2]-c[:, 2])*(a[:, 0]-c[:, 0]) + (c[:, 0]-b[:, 0])*(a[:, 2]-c[:, 2])
    ok = np.abs(d) > 1e-6
    d = np.where(ok, d, 1)
    u = ((b[:, 2]-c[:, 2])*(x-c[:, 0]) + (c[:, 0]-b[:, 0])*(z-c[:, 2]))/d
    w = ((c[:, 2]-a[:, 2])*(x-c[:, 0]) + (a[:, 0]-c[:, 0])*(z-c[:, 2]))/d
    y = u*a[:, 1] + w*b[:, 1] + (1-u-w)*c[:, 1]
    hit = ok & (u >= -1e-6) & (w >= -1e-6) & (u+w <= 1+1e-6)
    if not hit.any(): return None
    return float(y[hit].max() if front else y[hit].min())

def roof_mount(body, y, hint, half_w, half_d):
    """Where something sits on a roof: its underside height, and a skirt closing the gap down to the roof."""
    xs = np.linspace(-half_w, half_w, 17)
    ys = np.linspace(y-half_d, y+half_d, 5)
    grid = {(i, j): roof_height(body, x, yy, hint+4) for i, x in enumerate(xs) for j, yy in enumerate(ys)}
    top = max(h for h in grid.values() if h is not None)
    z = top - 0.25
    def skirt(m, mat):
        edge = [(i, 0) for i in range(len(xs))] + [(len(xs)-1, j) for j in range(1, len(ys))]
        edge += [(i, len(ys)-1) for i in range(len(xs)-2, -1, -1)] + [(0, j) for j in range(len(ys)-2, -1, -1)]
        pts = [(float(xs[i]), float(ys[j]), (grid[(i, j)] if grid[(i, j)] is not None else top) - 0.6) for i, j in edge]
        m.new_group()
        for p, q in zip(pts, pts[1:]):
            m.quad(p, q, (q[0], q[1], z+0.2), (p[0], p[1], z+0.2), mat)
    return z, skirt

def lightbar(bars, y, z, hw, left, right, mid=(232, 238, 248), skirt=None):
    """bars = [off, phaseA, phaseB] meshes: left modules flash in A, right modules in B."""
    dim = lambda c: tuple(int(v*0.34) for v in c)
    for k, m in enumerate(bars):
        if skirt: skirt(m, C(BLACK))
        m.box((0, y, z-0.3), (hw+0.6, 5.0, 0.8), C(BLACK), bevel=0.5)
        for s, col, on in ((-1, left, k == 1), (1, right, k == 2)):
            for i in range(3):
                x = s*(hw*0.22 + hw*0.26*i + hw*0.13)
                m.box((x, y, z+2.0), (hw*0.12, 4.4, 1.7), C(col, glow=True) if on else C(dim(col)), bevel=1.0)
        m.box((0, y, z+2.0), (hw*0.19, 4.4, 1.7), C(mid, glow=True) if k else C((176, 182, 196)), bevel=1.0)

def lamps(m, pts, half, col, bezel=True):
    for x, y, z in pts:
        if bezel: m.box((x, y-0.5*(1 if y > 0 else -1), z), (half[0]+0.8, half[1], half[2]+0.8), C(BLACK), bevel=0.6)
        m.box((x, y, z), half, C(col, glow=True), bevel=min(half)*0.6)

def antenna(m, x, y, z, h):
    m.cyl((x, y, z-0.6), (x, y, z+1.4), 1.1, C(BLACK), 8)
    m.tube([(x, y, z), (x, y-h*0.12, z+h)], 0.32, C(BLACK), 5)

def interior(m, dashy, belt, hw, seat_y, rear=True, floor=14, van=False):
    dark, seat = C((30, 31, 36)), C((52, 50, 54))
    m.box((0, (dashy+seat_y)/2-12, floor), ((hw-6), (dashy-seat_y)/2+22, 0.8), dark)
    m.box((0, dashy, belt-4.5), (hw-4.5, 4.0, 4.0), dark, bevel=2.5)
    m.box((-15, dashy-4.6, belt-2.4), (6.5, 0.6, 1.7), C((70, 150, 200), glow=True))
    m.box((0, dashy-4.4, belt-6), (4.5, 0.6, 2.6), C((24, 90, 70), glow=True))
    rows = [seat_y] + ([seat_y-28] if rear else [])
    for i, yy in enumerate(rows):
        for x in ((-15, 15) if i == 0 else (0,)):
            wdt = 9.5 if i == 0 else hw-9
            m.box((x, yy, floor+6), (wdt, 8, 3.2), seat, bevel=2.2)
            m.box((x, yy-9, floor+18), (wdt, 2.8, 11), seat, bevel=2.2, pitch=12)
            if i == 0: m.box((x, yy-12.5, floor+32), (4.2, 1.8, 3.4), seat, bevel=1.5)
