"""Juniper's shape: smooth bodies from distance fields, and the thin parts built directly.

Design units (the model is scaled by SCALE when written): +x forward, +y her left, +z up,
z = 0 the ground. Every vertex gets bone weights, a paint id and a smooth normal.
"""
import math
import numpy as np

SCALE = 1.75

# ------------------------------------------------------------------ skeleton  (name, parent, joint)
HEAD = np.array([13.0, 0.0, 140.0])


def H(x, y, z):
    """a point given from the head joint"""
    return HEAD + (x, y, z)


EYE = (16.5, 9.4, 14.0)

BONES = [
    ("root", None, (0, 0, 0)), ("hips", "root", (0, 0, 52)), ("spine", "hips", (0, 0, 72)), ("belly", "spine", (8, 0, 62)),
    ("chest", "spine", (0, 0, 94)), ("neck1", "chest", (3, 0, 111)), ("neck2", "neck1", (9, 0, 125)), ("throat", "neck1", (13, 0, 122)),
    ("head", "neck2", tuple(HEAD)), ("jaw", "head", tuple(H(5, 0, 4.6))),
    ("tongue1", "jaw", tuple(H(10, 0, 3))), ("tongue2", "tongue1", tuple(H(18, 0, 3.1))), ("tongue3", "tongue2", tuple(H(26, 0, 3.2))),
]
for _side, _s in (("L", 1), ("R", -1)):
    BONES += [
        ("lid_" + _side, "head", tuple(H(EYE[0], _s * EYE[1], EYE[2]))),
        ("arm_" + _side, "chest", (3, _s * 25, 103)), ("fore_" + _side, "arm_" + _side, (12, _s * 35, 83)),
        ("hand_" + _side, "fore_" + _side, (25, _s * 30.5, 74.5)),
        ("thigh_" + _side, "hips", (0, _s * 21, 50)), ("shin_" + _side, "thigh_" + _side, (10, _s * 28, 26)),
        ("foot_" + _side, "shin_" + _side, (1, _s * 28, 12)),
        ("wing_" + _side, "chest", (-18, _s * 12, 106)), ("wing2_" + _side, "wing_" + _side, (-36, _s * 48, 170)),
    ]
BONES += [("tail1", "hips", (-22, 0, 45)), ("tail2", "tail1", (-46, 0, 26)), ("tail3", "tail2", (-70, 0, 16)), ("tail4", "tail3", (-94, 0, 14))]
HEAD_SCALE = 1.2                     # her head is made a little bigger than it is designed
HEAD_BONES = ("head", "jaw", "tongue1", "tongue2", "tongue3", "lid_L", "lid_R")
BONES = [(n, p, tuple(HEAD + (np.array(j, float) - HEAD) * HEAD_SCALE) if n in HEAD_BONES else j) for n, p, j in BONES]
BONE_ID = {n: i for i, (n, _, _) in enumerate(BONES)}
PARENT = {n: p for n, p, _ in BONES}

# ------------------------------------------------------------------ distance fields


def ball(c, r):
    c, r = np.array(c, float), np.array(r if hasattr(r, "__len__") else (r, r, r), float)

    def f(p):
        q = (p - c) / r
        k = np.sqrt((q * q).sum(1))
        k1 = np.sqrt(((q / r) ** 2).sum(1))
        return k * (k - 1.0) / np.maximum(k1, 1e-9)
    return f


def cone(a, b, ra, rb):
    """a capsule whose radius runs from ra to rb"""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    L = float(d @ d)

    def f(p):
        t = np.clip((p - a) @ d / L, 0, 1)
        return np.sqrt(((p - a - t[:, None] * d) ** 2).sum(1)) - (ra + (rb - ra) * t)
    return f


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def union(parts, k):
    def f(p):
        d = parts[0](p)
        for g in parts[1:]:
            d = smin(d, g(p), k)
        return d
    return f


# ------------------------------------------------------------------ the body
def body_parts():
    """(distance field, bone that carries it)"""
    P = [
        (ball((2, 0, 60), (35, 42, 38)), "spine"), (ball((-6, 0, 46), (30, 39, 28)), "hips"), (ball((0, 0, 94), (23, 26, 29)), "chest"),
        (cone((0, 0, 70), (0, 0, 94), 29, 22), "spine"),
        (cone((2, 0, 107), (9, 0, 121), 14, 9.6), "neck1"), (cone((9, 0, 121), (11, 0, 133), 9.6, 8.2), "neck2"),
        (cone((11, 0, 133), (14, 0, 143), 8.2, 8.6), "neck2"),
        (cone((-20, 0, 46), (-46, 0, 26), 20, 12.5), "tail1"), (cone((-46, 0, 26), (-70, 0, 16), 12.5, 8.2), "tail2"),
        (cone((-70, 0, 16), (-94, 0, 14), 8.2, 5.2), "tail3"), (cone((-94, 0, 14), (-116, 0, 23), 5.2, 0.9), "tail4"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        P += [
            (ball((1, s * 24, 41), (22, 18, 27)), "thigh_" + side), (cone((0, s * 20, 50), (10, s * 28, 26), 18, 12), "thigh_" + side),
            (cone((10, s * 28, 26), (0, s * 28, 12), 10.5, 8), "shin_" + side),
            (ball((9, s * 29, 6.5), (15, 11, 6.5)), "foot_" + side),
            (cone((3, s * 25, 103), (12, s * 35, 83), 10.5, 8), "arm_" + side),
            (cone((12, s * 35, 83), (25, s * 30.5, 74.5), 8, 5.8), "fore_" + side),
            (ball((29, s * 29.5, 73.5), (7.2, 6.4, 5.2)), "hand_" + side),
        ]
        for k in (-1, 0, 1):
            P.append((cone((17, s * 29 + k * 6.2, 5), (28, s * 29 + k * 7.6, 3.6), 4.3, 2.9), "foot_" + side))
            P.append((cone((31, s * 29.5 + k * 3.7, 73.6), (39.5, s * 29.5 + k * 4.8, 69.5), 2.5, 1.8), "hand_" + side))
        P.append((cone((28, s * 24, 75), (34.5, s * 20.5, 72.5), 2.5, 1.7), "hand_" + side))
    return P


# ------------------------------------------------------------------ the head, mouth and tongue
def lip_curve(x):
    """how far the mouth line rises toward the back corner"""
    return 2.2 * np.clip((HEAD[0] + 14.0 - x) / 10.0, 0, 1) ** 2


def head_field():
    base = union([
        ball(H(5, 0, 11), (15, 14.5, 13.5)), ball(H(10, 7.6, 8), (8, 6, 6)), ball(H(10, -7.6, 8), (8, 6, 6)),
        cone(H(12, 0, 10.4), H(38, 0, 8.8), 9.2, 4.9), ball(H(39.6, 0, 9.4), (5.2, 5.6, 4.4)),
        cone(H(11, 5, 22), H(17.5, 10.5, 20.8), 1.5, 0.9), cone(H(11, -5, 22), H(17.5, -10.5, 20.8), 1.5, 0.9),
    ], 3.5)
    palate = ball(H(23.5, 0, 5.4), (19.5, 5.9, 3.8))
    eyes = [ball(H(EYE[0], s * EYE[1], EYE[2]), 4.5) for s in (1, -1)]
    nostrils = [ball(H(42.4, s * 2.8, 11.6), 1.25) for s in (1, -1)]

    def f(p):
        d = base(p)
        # below the mouth line and ahead of the hinge, with a wide round corner between the two
        qx, qz = (HEAD[0] + 11.0) - p[:, 0], p[:, 2] - (HEAD[2] - 1.0 + lip_curve(p[:, 0]))
        cut = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qz, 0) ** 2) + np.minimum(np.maximum(qx, qz), 0) - 6.0
        d = np.maximum(d, -cut)
        for g in [palate] + eyes + nostrils:
            d = np.maximum(d, -g(p))
        return d
    return f


def jaw_field():
    base = union([cone(H(6, 0, 4.0), H(17, 0, 3.3), 4.4, 5.3), cone(H(17, 0, 3.3), H(36, 0, 3.4), 5.3, 3.8), ball(H(37, 0, 3.3), (4.6, 4.8, 2.6)),
                  ball(H(9, 5.0, 5.0), (6.5, 4.0, 5.0)), ball(H(9, -5.0, 5.0), (6.5, 4.0, 5.0)),
                  ball(H(22, 5.4, 3.4), (11, 2.4, 3.0)), ball(H(22, -5.4, 3.4), (11, 2.4, 3.0))], 2.5)
    trough = ball(H(23.5, 0, 5.9), (16.5, 4.6, 3.3))

    def f(p):
        d = base(p)
        d = np.maximum(d, p[:, 2] - (HEAD[2] + 5.7 + lip_curve(p[:, 0])))        # tucked up under the top lip
        return np.maximum(d, -trough(p))
    return f


def tongue_field():
    """broad and flat, with a soft middle groove"""
    base = union([cone(H(10, 0, 3), H(18, 0, 3.1), 2.9, 3.2), cone(H(18, 0, 3.1), H(28, 0, 3.2), 3.2, 2.7),
                  cone(H(28, 0, 3.2), H(36, 0, 3.2), 2.7, 1.5)], 1.0)
    groove = cone(H(11, 0, 4.75), H(30, 0, 4.75), 0.55, 0.55)
    fork = cone(H(32.5, 0, 3.2), H(41, 0, 3.2), 0.12, 1.7)

    def f(p):
        q = p.copy()
        q[:, 1] *= 0.78
        q[:, 2] = HEAD[2] + 3.1 + (q[:, 2] - HEAD[2] - 3.1) * 2.4
        d = base(q) * 0.45
        return np.maximum(np.maximum(d, -groove(p)), -fork(p))
    return f


# ------------------------------------------------------------------ surface nets
def gradient(f, p, e=0.15):
    g = np.stack([f(p + np.array(o) * e) - f(p - np.array(o) * e) for o in ((1, 0, 0), (0, 1, 0), (0, 0, 1))], 1)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def mesh_field(f, lo, hi, voxel, smooth=2):
    """triangles (counter clockwise from outside) on the surface f = 0"""
    lo, hi = np.array(lo, float), np.array(hi, float)
    n = np.ceil((hi - lo) / voxel).astype(int) + 1
    xs, ys, zs = (lo[i] + np.arange(n[i]) * voxel for i in range(3))
    F = np.empty(n, np.float32)
    Y, Z = np.meshgrid(ys, zs, indexing="ij")
    for i, x in enumerate(xs):
        F[i] = f(np.stack([np.full(Y.size, x), Y.ravel(), Z.ravel()], 1)).reshape(Y.shape)
    inside = F < 0

    cells = tuple(n - 1)
    total = np.zeros(cells + (3,), np.float64)
    count = np.zeros(cells, np.int32)
    corners = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
    for a in corners:
        for axis in range(3):
            if a[axis]:
                continue
            b = list(a)
            b[axis] = 1
            sa = tuple(slice(a[i], a[i] + cells[i]) for i in range(3))
            sb = tuple(slice(b[i], b[i] + cells[i]) for i in range(3))
            cross = inside[sa] != inside[sb]
            idx = np.nonzero(cross)
            fa, fb = F[sa][idx], F[sb][idx]
            t = fa / (fa - fb)
            pos = np.stack([(idx[i] + a[i]).astype(np.float64) for i in range(3)], 1)
            pos[:, axis] += t
            total[idx] += pos
            count[idx] += 1
    used = count > 0
    vid = np.full(cells, -1, np.int64)
    vid[used] = np.arange(used.sum())
    verts = lo + total[used] / count[used][:, None] * voxel

    tris = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        s0 = [slice(None)] * 3
        s1 = [slice(None)] * 3
        s0[axis], s1[axis] = slice(0, -1), slice(1, None)
        cross = inside[tuple(s0)] != inside[tuple(s1)]
        idx = np.array(np.nonzero(cross)).T
        keep = (idx[:, u] > 0) & (idx[:, v] > 0) & (idx[:, u] < n[u] - 1) & (idx[:, v] < n[v] - 1)
        idx = idx[keep]
        quad = []
        for du, dv in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
            c = idx.copy()
            c[:, u] += du
            c[:, v] += dv
            quad.append(vid[c[:, 0], c[:, 1], c[:, 2]])
        q = np.stack(quad, 1)
        flip = ~inside[tuple(idx.T)]
        q[flip] = q[flip][:, ::-1]
        tris.append(q[:, [0, 1, 2]])
        tris.append(q[:, [0, 2, 3]])
    T = np.concatenate(tris)
    T = T[(T >= 0).all(1)]

    # relax the steps out of it, staying on the surface
    for _ in range(smooth):
        acc = np.zeros_like(verts)
        num = np.zeros(len(verts))
        for a, b in ((0, 1), (1, 2), (2, 0)):
            np.add.at(acc, T[:, a], verts[T[:, b]])
            np.add.at(num, T[:, a], 1)
            np.add.at(acc, T[:, b], verts[T[:, a]])
            np.add.at(num, T[:, b], 1)
        verts = np.where(num[:, None] > 0, acc / np.maximum(num, 1)[:, None], verts)
        verts = verts - f(verts)[:, None] * gradient(f, verts)
    normals = gradient(f, verts)
    face = np.cross(verts[T[:, 1]] - verts[T[:, 0]], verts[T[:, 2]] - verts[T[:, 0]])
    wrong = np.einsum("ij,ij->i", face, normals[T].sum(1)) < 0
    T[wrong] = T[wrong][:, ::-1]
    return verts, T, normals


# ------------------------------------------------------------------ parts built directly
class Mesh:
    """vertices with normals, bone weights and a paint id; triangles counter clockwise from outside"""

    def __init__(self):
        self.v, self.n, self.w, self.paint, self.extra, self.t = [], [], [], [], [], []
        self.count = 0

    def add(self, v, n, weights, paint, tris, extra=None):
        v = np.asarray(v, float)
        self.v.append(v)
        self.n.append(np.asarray(n, float))
        self.w.append(np.asarray(weights, float))
        self.paint.append(np.full(len(v), paint))
        self.extra.append(np.zeros(len(v)) if extra is None else np.asarray(extra, float))
        self.t.append(np.asarray(tris, np.int64) + self.count)
        self.count += len(v)

    def done(self):
        for k in ("v", "n", "w", "paint", "extra", "t"):
            setattr(self, k, np.concatenate(getattr(self, k)))
        return self


def one_bone(bone, n):
    w = np.zeros((n, len(BONES)))
    w[:, BONE_ID[bone]] = 1
    return w


def spline(pts, radii, steps):
    """a smooth curve through pts with radii, `steps` samples per span"""
    P = np.array(pts, float)
    P = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out, rad, along = [], [], []
    for i in range(1, len(P) - 2):
        last = i == len(P) - 3
        for k in range(steps + (1 if last else 0)):
            t = k / steps
            a, b, c, d = P[i - 1], P[i], P[i + 1], P[i + 2]
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
            rad.append(radii[i - 1] + (radii[i] - radii[i - 1]) * t)
            along.append(i - 1 + t)
    return np.array(out), np.array(rad), np.array(along) / (len(pts) - 1)


def tube(mesh, pts, radii, bone, paint, sides=10, steps=6, closed=False):
    P, R, A = spline(pts, radii, steps)
    V, N, E = [], [], []
    prev = None
    for i in range(len(P)):
        d = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
        d /= np.linalg.norm(d)
        side = np.cross(d, (0, 0, 1.0) if prev is None else prev)
        if np.linalg.norm(side) < 1e-3:
            side = np.cross(d, (0, 1.0, 0))
        side /= np.linalg.norm(side)
        up = np.cross(side, d)
        prev = up
        for k in range(sides):
            a = k / sides * 2 * math.pi
            nr = side * math.cos(a) + up * math.sin(a)
            V.append(P[i] + nr * R[i])
            N.append(nr)
            E.append(A[i])
    T = []
    for i in range(len(P) - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            c, d = a + sides, b + sides
            T += [(a, c, d), (a, d, b)]
    V, N = np.array(V), np.array(N)
    T = np.array(T)
    face = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    wrong = np.einsum("ij,ij->i", face, N[T].sum(1)) < 0
    T[wrong] = T[wrong][:, ::-1]
    # close the fat end
    base = len(V)
    V = np.vstack([V, P[0]])
    N = np.vstack([N, -(P[1] - P[0]) / np.linalg.norm(P[1] - P[0])])
    E = np.array(E + [0.0])
    cap = np.array([(base, (k + 1) % sides, k) for k in range(sides)])
    face = np.cross(V[cap[:, 1]] - V[cap[:, 0]], V[cap[:, 2]] - V[cap[:, 0]])
    wrong = face @ N[base] < 0
    cap[wrong] = cap[wrong][:, ::-1]
    mesh.add(V, N, one_bone(bone, len(V)), paint, np.vstack([T, cap]), E)


def ellipsoid(mesh, c, r, bone, paint, seg=20, ring=14, keep=None, double=False):
    """keep(direction) limits it to part of the sphere (an eyelid)"""
    c, r = np.array(c, float), np.array(r if hasattr(r, "__len__") else (r, r, r), float)
    D = []
    for j in range(ring + 1):
        b = -math.pi / 2 + j / ring * math.pi
        for i in range(seg + 1):
            a = i / seg * 2 * math.pi
            D.append((math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b)))
    D = np.array(D)
    V = c + D * r
    N = D / r
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    T = []
    for j in range(ring):
        for i in range(seg):
            a, b = j * (seg + 1) + i, j * (seg + 1) + i + 1
            d, e = a + seg + 1, b + seg + 1
            for tri in ((a, b, e), (a, e, d)):
                p = V[list(tri)]
                face = np.cross(p[1] - p[0], p[2] - p[0])
                if np.linalg.norm(face) < 1e-7:
                    continue
                if keep is not None and not keep(D[list(tri)].mean(0)):
                    continue
                T.append(tri if face @ (p.mean(0) - c) > 0 else tri[::-1])
    T = np.array(T)
    used = np.unique(T)
    remap = np.full(len(V), -1)
    remap[used] = np.arange(len(used))
    V, N, D, T = V[used], N[used], D[used], remap[T]
    mesh.add(V, N, one_bone(bone, len(V)), paint, T, D[:, 2])
    if double:
        mesh.add(V - N * 0.25, -N, one_bone(bone, len(V)), paint, T[:, ::-1], D[:, 2])


def sheet(mesh, a, b, c, weights_of, paint, n=8, extra_of=None):
    """a triangle of thin skin, seen from both sides"""
    a, b, c = (np.array(p, float) for p in (a, b, c))
    nr = np.cross(b - a, c - a)
    nr /= np.linalg.norm(nr)
    V, E, T, index = [], [], [], {}
    for i in range(n + 1):
        for j in range(n + 1 - i):
            index[i, j] = len(V)
            u, v = i / n, j / n
            V.append(a + (b - a) * u + (c - a) * v)
            E.append(1 - u - v)
    for i in range(n):
        for j in range(n - i):
            T.append((index[i, j], index[i + 1, j], index[i, j + 1]))
            if i + j < n - 1:
                T.append((index[i + 1, j], index[i + 1, j + 1], index[i, j + 1]))
    V, T = np.array(V), np.array(T)
    for side, tris in ((1, T), (-1, T[:, ::-1])):
        P = V + nr * 0.3 * side
        mesh.add(P, np.tile(nr * side, (len(P), 1)), weights_of(P), paint, tris, E)


def fan(mesh, hub, rim, weights_of, paint, rings=10):
    """thin skin from `hub` out to the points along `rim`, seen from both sides"""
    hub = np.array(hub, float)
    rim = np.array(rim, float)
    n = len(rim)
    V = [hub + (rim[k] - hub) * (r / rings) for r in range(rings + 1) for k in range(n)]
    E = [1 - r / rings for r in range(rings + 1) for k in range(n)]
    V = np.array(V)
    T = []
    for r in range(rings):
        for k in range(n - 1):
            a, b = r * n + k, r * n + k + 1
            c, d = a + n, b + n
            if r:
                T.append((a, c, b))
            T.append((b, c, d))
    T = np.array(T)
    nr = np.cross(rim[0] - hub, rim[-1] - hub)
    nr /= np.linalg.norm(nr)
    for side, tris in ((1, T), (-1, T[:, ::-1])):
        P = V + nr * 0.3 * side
        face = np.cross(P[tris[:, 1]] - P[tris[:, 0]], P[tris[:, 2]] - P[tris[:, 0]])
        flip = (face @ (nr * side)) < 0
        tris = tris.copy()
        tris[flip] = tris[flip][:, ::-1]
        mesh.add(P, np.tile(nr * side, (len(P), 1)), weights_of(P), paint, tris, E)


def scallop(points, pull, towards, steps=12):
    """a rim through `points`, dipping toward `towards` between each pair"""
    out = []
    for i, (a, b) in enumerate(zip(points, points[1:])):
        a, b = np.array(a, float), np.array(b, float)
        mid = (a + b) / 2 * (1 - pull) + np.array(towards, float) * pull
        for k in range(steps + (1 if i == len(points) - 2 else 0)):
            t = k / steps
            out.append((1 - t) ** 2 * a + 2 * t * (1 - t) * mid + t * t * b)
    return out


def surface_point(f, start, direction, far=120.0):
    """march from `start` along `direction` until inside; the point on the surface"""
    p = np.array(start, float)[None]
    d = np.array(direction, float)
    d /= np.linalg.norm(d)
    for _ in range(400):
        dist = float(f(p)[0])
        if dist < 0.05:
            break
        p = p + d * max(dist * 0.7, 0.05)
        far -= dist
    return p[0]


# ------------------------------------------------------------------ skin weights
def weigh(verts, parts, sigma=3.2):
    """blend between the bones whose parts are nearest; never across unrelated limbs"""
    dist = np.full((len(verts), len(BONES)), 1e9)
    for f, bone in parts:
        i = BONE_ID[bone]
        dist[:, i] = np.minimum(dist[:, i], f(verts))
    main = dist.argmin(1)
    near = np.zeros((len(BONES), len(BONES)), bool)
    for n, p, _ in BONES:
        i = BONE_ID[n]
        near[i, i] = True
        if p:
            near[i, BONE_ID[p]] = near[BONE_ID[p], i] = True
    # limbs hang from the torso: let the joints there bend softly
    for a, b in (("thigh_L", "spine"), ("thigh_R", "spine"), ("tail1", "spine"), ("arm_L", "spine"), ("arm_R", "spine"), ("chest", "hips")):
        near[BONE_ID[a], BONE_ID[b]] = near[BONE_ID[b], BONE_ID[a]] = True
    best = dist.min(1, keepdims=True)
    w = np.exp(-(dist - best) / sigma)
    w[~near[main]] = 0
    order = np.argsort(-w, axis=1)[:, :3]
    out = np.zeros_like(w)
    rows = np.arange(len(verts))[:, None]
    out[rows, order] = w[rows, order]
    return out / out.sum(1, keepdims=True)
