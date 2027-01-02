"""Shared 3D sculpting, rigging, UV-packing, texture-baking, and Source MDL
compilation toolkit for the Echidna Wars DX 3D bosses & minions.

Every model built with this module produces:
  - Watertight parametric multi-part meshes with smooth multi-bone skin weights
  - Disjoint per-part UV islands (ZERO UV overlap)
  - 1024x1024 albedo + bump-derived normal map VTFs & VertexLitGeneric VMTs
  - Compiled Source .mdl / .vvd / .dx90.vtx (with temp garrysmod output cleaned)
  - Auto-generated lua/autorun/sh_tbmg_<name>_bones.lua skeleton tables
  - Multi-angle posed software preview sheet PNG for visual verification
"""
import importlib.util
import math
import os
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.append(os.path.join(REPO, "tools", "vehicles"))

GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
STUDIOMDL = os.path.join(GMOD, "bin", "studiomdl.exe")
GAME = os.path.join(GMOD, "garrysmod")
TEX = 1024


def _load_write_vtf():
    spec = importlib.util.spec_from_file_location(
        "tbmg_vehbuild_tool",
        os.path.join(REPO, "tools", "vehicles", "build.py"),
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.write_vtf


write_vtf = _load_write_vtf()


# ------------------------------------------------------------------ Math & Noise
def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    t = np.clip(t, 0.0, 1.0)
    if np.ndim(t) == 1:
        t = t[:, None]
    return a * (1.0 - t) + b * t


def noise3(p, scale, seed=0):
    q = p / scale
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3.0 - 2.0 * f)

    def h(dx, dy, dz):
        n = (
            (i[:, 0] + dx) * 374761393
            + (i[:, 1] + dy) * 668265263
            + (i[:, 2] + dz) * 1274126177
            + seed * 1442695041
        )
        n = (n ^ (n >> 13)) * 1103515245
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    x0 = h(0, 0, 0) * (1 - f[:, 0]) + h(1, 0, 0) * f[:, 0]
    x1 = h(0, 1, 0) * (1 - f[:, 0]) + h(1, 1, 0) * f[:, 0]
    x2 = h(0, 0, 1) * (1 - f[:, 0]) + h(1, 0, 1) * f[:, 0]
    x3 = h(0, 1, 1) * (1 - f[:, 0]) + h(1, 1, 1) * f[:, 0]
    y0 = x0 * (1 - f[:, 1]) + x1 * f[:, 1]
    y1 = x2 * (1 - f[:, 1]) + x3 * f[:, 1]
    return y0 * (1 - f[:, 2]) + y1 * f[:, 2]


def compute_normals(V, T):
    e1 = V[T[:, 1]] - V[T[:, 0]]
    e2 = V[T[:, 2]] - V[T[:, 0]]
    fn = np.cross(e1, e2)
    N = np.zeros_like(V)
    np.add.at(N, T[:, 0], fn)
    np.add.at(N, T[:, 1], fn)
    np.add.at(N, T[:, 2], fn)
    lens = np.linalg.norm(N, axis=1, keepdims=True)
    return N / np.maximum(lens, 1e-9)


def make_frame(tangent, up_hint=None):
    t = np.asarray(tangent, float)
    t = t / max(np.linalg.norm(t), 1e-9)
    if up_hint is None:
        up_hint = np.array([0.0, 0.0, 1.0]) if abs(t[2]) < 0.92 else np.array([1.0, 0.0, 0.0])
    else:
        up_hint = np.asarray(up_hint, float)
    side = np.cross(up_hint, t)
    if np.linalg.norm(side) < 1e-6:
        side = np.cross(np.array([0.0, 1.0, 0.0]), t)
    side = side / max(np.linalg.norm(side), 1e-9)
    up = np.cross(t, side)
    up = up / max(np.linalg.norm(up), 1e-9)
    return t, side, up


def rot_axis(axis, deg):
    ax = np.asarray(axis, float)
    ax = ax / max(np.linalg.norm(ax), 1e-9)
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    x, y, z = ax
    return np.array([
        [c + x * x * (1 - c),     x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
        [y * x * (1 - c) + z * s, c + y * y * (1 - c),     y * z * (1 - c) - x * s],
        [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)],
    ])


# ------------------------------------------------------------------ PartBuilder
class PartBuilder:
    """Collects parametric sub-meshes with explicit per-part UV group IDs."""

    def __init__(self, bones):
        self.bones = bones
        self.bone_id = {n: i for i, (n, _, _) in enumerate(bones)}
        self.V = []
        self.T = []
        self.W = []
        self.P = []
        self.E = []
        self.N = []
        self.G = []
        self.voff = 0
        self.next_group = 0

    def one_bone(self, name, n):
        w = np.zeros((n, len(self.bones)), float)
        w[:, self.bone_id[name]] = 1.0
        return w

    def blend_bones(self, pairs, n):
        w = np.zeros((n, len(self.bones)), float)
        for name, wt in pairs:
            w[:, self.bone_id[name]] += wt
        s = np.maximum(w.sum(axis=1, keepdims=True), 1e-9)
        return w / s

    def add(self, V, T, W, paint, extra=None, normals=None, tri_groups=None):
        V = np.asarray(V, float)
        T = np.asarray(T, int)
        W = np.asarray(W, float)
        P = np.full(len(V), int(paint), int) if np.ndim(paint) == 0 else np.asarray(paint, int)
        if extra is None:
            E = np.zeros(len(V), float)
        elif np.ndim(extra) == 0:
            E = np.full(len(V), float(extra), float)
        else:
            E = np.asarray(extra, float)
        N = compute_normals(V, T) if normals is None else np.asarray(normals, float)
        if tri_groups is None:
            G = np.full(len(T), self.next_group, int)
            self.next_group += 1
        else:
            tg = np.asarray(tri_groups, int)
            G = tg + self.next_group
            self.next_group += int(tg.max()) + 1
        self.V.append(V)
        self.T.append(T + self.voff)
        self.W.append(W)
        self.P.append(P)
        self.E.append(E)
        self.N.append(N)
        self.G.append(G)
        self.voff += len(V)

    def build(self):
        return (
            np.concatenate(self.V, 0),
            np.concatenate(self.T, 0),
            np.concatenate(self.W, 0),
            np.concatenate(self.P, 0),
            np.concatenate(self.E, 0),
            np.concatenate(self.N, 0),
            np.concatenate(self.G, 0),
        )


# ------------------------------------------------------------------ Parametric Primitives
def add_ellipsoid(
    pb,
    center,
    radii,
    bone,
    paint,
    extra_fn=None,
    rot=None,
    nu=28,
    nv=18,
    deform_fn=None,
    weights_fn=None,
):
    """Watertight pole-capped ellipsoid (no degenerate zero-radius pole pinholes!)."""
    c = np.asarray(center, float)
    rx, ry, rz = radii
    thetas = np.linspace(-math.pi, math.pi, nu, endpoint=False)
    # Rings strictly between -pi/2+eps and +pi/2-eps, with explicit pole vertices!
    phis = np.linspace(-math.pi * 0.5 + 0.04, math.pi * 0.5 - 0.04, nv)

    pts = []
    # Bottom pole
    pts.append(np.array([0.0, 0.0, -rz]))
    for phi in phis:
        cp, sp = math.cos(phi), math.sin(phi)
        ring = np.stack([np.cos(thetas) * cp * rx, np.sin(thetas) * cp * ry, np.full(nu, sp * rz)], 1)
        pts.append(ring)
    # Top pole
    pts.append(np.array([[0.0, 0.0, rz]]))
    pts[0] = pts[0].reshape(1, 3)
    local = np.concatenate(pts, 0)

    if deform_fn is not None:
        local = deform_fn(local)
    if rot is not None:
        local = local @ np.asarray(rot, float).T
    V = local + c

    tris = []
    # Bottom fan (outward facing)
    for j in range(nu):
        jn = (j + 1) % nu
        tris.append([0, 1 + jn, 1 + j])
    # Middle bands
    for i in range(nv - 1):
        r0 = 1 + i * nu
        r1 = 1 + (i + 1) * nu
        for j in range(nu):
            jn = (j + 1) % nu
            tris.append([r0 + j, r0 + jn, r1 + jn])
            tris.append([r0 + j, r1 + jn, r1 + j])
    # Top fan
    top_id = 1 + nv * nu
    r_last = 1 + (nv - 1) * nu
    for j in range(nu):
        jn = (j + 1) % nu
        tris.append([top_id, r_last + j, r_last + jn])
    T = np.array(tris, int)

    W = weights_fn(V) if weights_fn is not None else pb.one_bone(bone, len(V))
    E = extra_fn(local, V) if extra_fn is not None else np.zeros(len(V), float)
    pb.add(V, T, W, paint, extra=E)
    return V


def add_tube(
    pb,
    centers,
    rx_arr,
    ry_arr,
    weights_per_ring,
    paint_fn,
    extra_fn=None,
    nu=28,
    cap_start=True,
    cap_end=True,
    up_hint=None,
    profile_fn=None,
):
    """Smooth watertight lofted tube along a 3D centerline with parallel-transport frames."""
    centers = np.asarray(centers, float)
    n_rings = len(centers)
    rx_arr = np.broadcast_to(np.asarray(rx_arr, float), (n_rings,))
    ry_arr = np.broadcast_to(np.asarray(ry_arr, float), (n_rings,))
    thetas = np.linspace(-math.pi, math.pi, nu, endpoint=False)

    # Parallel-transport frames so the tube NEVER twists discontinuously!
    tangents = np.zeros_like(centers)
    tangents[0] = centers[1] - centers[0]
    tangents[-1] = centers[-1] - centers[-2]
    for i in range(1, n_rings - 1):
        tangents[i] = centers[i + 1] - centers[i - 1]
    tangents /= np.maximum(np.linalg.norm(tangents, axis=1, keepdims=True), 1e-9)

    sides = np.zeros_like(centers)
    ups = np.zeros_like(centers)
    _, sides[0], ups[0] = make_frame(tangents[0], up_hint)
    for i in range(1, n_rings):
        t = tangents[i]
        u = ups[i - 1] - np.dot(ups[i - 1], t) * t
        if np.linalg.norm(u) < 1e-6:
            _, sides[i], ups[i] = make_frame(t, up_hint)
        else:
            u /= np.linalg.norm(u)
            s = np.cross(u, t)
            s /= max(np.linalg.norm(s), 1e-9)
            u = np.cross(t, s)
            u /= max(np.linalg.norm(u), 1e-9)
            sides[i] = s
            ups[i] = u

    verts = []
    weights = []
    ring_s = []
    ring_th = []
    for i in range(n_rings):
        s_t = i / max(n_rings - 1, 1)
        ct = np.cos(thetas)
        st = np.sin(thetas)
        rad_side = rx_arr[i] * ct
        rad_up = ry_arr[i] * st
        if profile_fn is not None:
            rad_side, rad_up = profile_fn(s_t, thetas, rad_side, rad_up)
        pts = centers[i][None, :] + rad_side[:, None] * sides[i][None, :] + rad_up[:, None] * ups[i][None, :]
        verts.append(pts)
        w = np.broadcast_to(weights_per_ring[i], (nu, len(pb.bones))).copy()
        weights.append(w)
        ring_s.append(np.full(nu, s_t))
        ring_th.append(thetas)

    V = np.concatenate(verts, 0)
    W = np.concatenate(weights, 0)
    S_all = np.concatenate(ring_s, 0)
    TH_all = np.concatenate(ring_th, 0)

    tris = []
    for i in range(n_rings - 1):
        r0 = i * nu
        r1 = (i + 1) * nu
        for j in range(nu):
            jn = (j + 1) % nu
            # Outward winding: (dp/dtheta) x (dp/ds) = +outward normal!
            tris.append([r0 + j, r0 + jn, r1 + jn])
            tris.append([r0 + j, r1 + jn, r1 + j])

    extra_pts = []
    extra_w = []
    extra_s = []
    extra_th = []
    if cap_start:
        cid = len(V) + len(extra_pts)
        extra_pts.append(centers[0] - tangents[0] * (0.22 * min(rx_arr[0], ry_arr[0])))
        extra_w.append(weights_per_ring[0])
        extra_s.append(0.0)
        extra_th.append(0.0)
        for j in range(nu):
            jn = (j + 1) % nu
            tris.append([cid, jn, j])
    if cap_end:
        cid = len(V) + len(extra_pts)
        extra_pts.append(centers[-1] + tangents[-1] * (0.22 * min(rx_arr[-1], ry_arr[-1])))
        extra_w.append(weights_per_ring[-1])
        extra_s.append(1.0)
        extra_th.append(0.0)
        rl = (n_rings - 1) * nu
        for j in range(nu):
            jn = (j + 1) % nu
            tris.append([cid, rl + j, rl + jn])

    if extra_pts:
        V = np.concatenate([V, np.array(extra_pts, float)], 0)
        W = np.concatenate([W, np.array(extra_w, float)], 0)
        S_all = np.concatenate([S_all, np.array(extra_s, float)], 0)
        TH_all = np.concatenate([TH_all, np.array(extra_th, float)], 0)

    T = np.array(tris, int)
    P = paint_fn(V, S_all, TH_all) if callable(paint_fn) else paint_fn
    E = extra_fn(V, S_all, TH_all) if extra_fn is not None else S_all
    pb.add(V, T, W, P, extra=E)
    return V


def add_spike(pb, base_pos, tip_dir, length, radius_x, radius_y, bone, paint, curve_dir=None, curve_amt=0.0, nu=12, ns=7):
    """Sculpted slightly curved horn/spike/claw/tooth."""
    t, side, up = make_frame(tip_dir)
    cdir = np.zeros(3) if curve_dir is None else (np.asarray(curve_dir, float) / max(np.linalg.norm(curve_dir), 1e-9))
    centers = []
    rx = []
    ry = []
    w_row = np.zeros(len(pb.bones), float)
    w_row[pb.bone_id[bone]] = 1.0
    for i in range(ns):
        s = i / (ns - 1)
        pos = np.asarray(base_pos, float) + t * (length * s) + cdir * (curve_amt * (s ** 1.7))
        taper = max(0.04, (1.0 - s) ** 0.85)
        centers.append(pos)
        rx.append(radius_x * taper)
        ry.append(radius_y * taper)
    add_tube(
        pb,
        centers,
        rx,
        ry,
        [w_row] * ns,
        paint,
        extra_fn=lambda V, S, TH: S,
        nu=nu,
        cap_start=True,
        cap_end=True,
    )


def add_thin_plate(pb, grid_pts, thickness, bone, paint, extra_grid=None, weights_grid=None):
    """Thickened solid double-sided sheet (wings, hair locks, cape/armor plates, petals) with sealed rim."""
    pts = np.asarray(grid_pts, float)  # (nr, nc, 3)
    nr, nc, _ = pts.shape
    # Compute smooth surface normal per grid vertex
    du = np.zeros_like(pts)
    dv = np.zeros_like(pts)
    du[1:-1] = pts[2:] - pts[:-2]
    du[0] = pts[1] - pts[0]
    du[-1] = pts[-1] - pts[-2]
    dv[:, 1:-1] = pts[:, 2:] - pts[:, :-2]
    dv[:, 0] = pts[:, 1] - pts[:, 0]
    dv[:, -1] = pts[:, -1] - pts[:, -2]
    nrm = np.cross(du, dv)
    nrm /= np.maximum(np.linalg.norm(nrm, axis=2, keepdims=True), 1e-9)

    half = thickness * 0.5
    front = pts + nrm * half
    back = pts - nrm * half
    V = np.concatenate([front.reshape(-1, 3), back.reshape(-1, 3)], 0)
    N_per = nr * nc

    tris = []
    tg = []
    # Front surface (group 0)
    for i in range(nr - 1):
        for j in range(nc - 1):
            a = i * nc + j
            b = a + 1
            c = a + nc
            d = c + 1
            tris.append([a, c, d])
            tris.append([a, d, b])
            tg.extend([0, 0])
    # Back surface (group 1, reversed winding)
    for i in range(nr - 1):
        for j in range(nc - 1):
            a = N_per + i * nc + j
            b = a + 1
            c = a + nc
            d = c + 1
            tris.append([a, d, c])
            tris.append([a, b, d])
            tg.extend([1, 1])
    # Perimeter seal (group 0)
    def seam(edge_indices):
        for k in range(len(edge_indices) - 1):
            a0, b0 = edge_indices[k], edge_indices[k + 1]
            a1, b1 = a0 + N_per, b0 + N_per
            tris.append([a0, b0, b1])
            tris.append([a0, b1, a1])
            tg.extend([0, 0])

    seam([j for j in range(nc)])
    seam([(nr - 1) * nc + j for j in range(nc - 1, -1, -1)])
    seam([i * nc + (nc - 1) for i in range(nr)])
    seam([i * nc for i in range(nr - 1, -1, -1)])

    T = np.array(tris, int)
    if weights_grid is not None:
        w1 = np.asarray(weights_grid, float).reshape(N_per, len(pb.bones))
        W = np.concatenate([w1, w1], 0)
    else:
        W = pb.one_bone(bone, len(V))

    if extra_grid is not None:
        e1 = np.asarray(extra_grid, float).reshape(-1)
        E = np.concatenate([e1, e1], 0)
    else:
        uu = np.linspace(0.0, 1.0, nr)[:, None]
        e1 = np.broadcast_to(uu, (nr, nc)).reshape(-1)
        E = np.concatenate([e1, e1], 0)

    pb.add(V, T, W, paint, extra=E, tri_groups=np.array(tg, int))
    return V


# ------------------------------------------------------------------ UV Unwrap & Bake
def unwrap(V, T, G, boost):
    N = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    axes = np.eye(3)
    dirs = np.concatenate([axes, -axes], 0)
    bucket = (N @ dirs.T).argmax(1)

    boxes = []
    for g in np.unique(G):
        gm = G == g
        for b in range(6):
            tris = np.nonzero(gm & (bucket == b))[0]
            if not len(tris):
                continue
            n = dirs[b]
            u = np.cross(n, (0.0, 0.0, 1.0) if abs(n[2]) < 0.9 else (1.0, 0.0, 0.0))
            u /= np.linalg.norm(u)
            v = np.cross(n, u)
            uv = np.stack([V[T[tris]] @ u, V[T[tris]] @ v], 2) * boost[tris][:, None, None]
            uv -= uv.reshape(-1, 2).min(0)
            size = uv.reshape(-1, 2).max(0)
            boxes.append((tris, uv, size))

    pad = 2

    def pack(density):
        out = [None] * len(boxes)
        x = y = row = 0
        for k in sorted(range(len(boxes)), key=lambda k: -boxes[k][2][1]):
            w, h = boxes[k][2] * density + pad * 2 + 1
            if w > TEX:
                return None
            if x + w > TEX:
                x, y, row = 0, y + row, 0
            out[k] = (x + pad, y + pad)
            x += w
            row = max(row, h)
        return out if y + row <= TEX else None

    lo, hi = 0.05, 25.0
    for _ in range(30):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if pack(mid) else (lo, mid)
    at = pack(lo)
    UV = np.zeros((len(T), 3, 2))
    for (tris, uv, _), o in zip(boxes, at):
        UV[tris] = uv * lo + o
    return UV, lo


def bake_textures(V, N, T, P, E, UV, paint_fn, bg_col, bump_strength=2.6):
    px, tri, bary = [], [], []
    for i in range(len(T)):
        a, b, c = UV[i]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c) - 1).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c) + 1).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, TEX - 1), min(y1, TEX - 1)
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9 or x1 < x0 or y1 < y0:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        X, Y = X.ravel(), Y.ravel()
        l0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / d
        l1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / d
        l2 = 1.0 - l0 - l1
        m = 1.15 / max(math.sqrt(abs(d)), 1.0)
        keep = (l0 > -m) & (l1 > -m) & (l2 > -m)
        if not keep.any():
            continue
        px.append((Y[keep] - 0.5).astype(int) * TEX + (X[keep] - 0.5).astype(int))
        tri.append(np.full(keep.sum(), i))
        bary.append(np.stack([l0[keep], l1[keep], l2[keep]], 1))

    px, tri, bary = np.concatenate(px), np.concatenate(tri), np.concatenate(bary)
    order = np.argsort(bary.min(1), kind="stable")
    px, tri, bary = px[order], tri[order], bary[order]
    bary = np.clip(bary, 0.0, 1.0)
    bary /= bary.sum(1, keepdims=True)

    image = np.zeros((TEX * TEX, 3))
    height = np.full(TEX * TEX, 0.5)
    filled = np.zeros(TEX * TEX, bool)

    CHUNK = 180000
    for a in range(0, len(px), CHUNK):
        s = slice(a, a + CHUNK)
        ids = T[tri[s]]
        w = bary[s][:, :, None]
        p = (V[ids] * w).sum(1)
        n = (N[ids] * w).sum(1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        ex = (E[ids] * w[:, :, 0]).sum(1)
        best_k = np.argmax(bary[s], axis=1)
        kinds = P[ids[np.arange(len(ids)), best_k]]
        col = np.zeros((len(p), 3))
        h = np.full(len(p), 0.5)
        for k in np.unique(kinds):
            mask = kinds == k
            col[mask], h[mask] = paint_fn(int(k), p[mask], n[mask], ex[mask])
        image[px[s]] = col
        height[px[s]] = h
        filled[px[s]] = True

    image = image.reshape(TEX, TEX, 3)
    height = height.reshape(TEX, TEX)
    filled = filled.reshape(TEX, TEX)
    for _ in range(5):
        acc = np.zeros_like(image)
        hacc = np.zeros_like(height)
        num = np.zeros((TEX, TEX))
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            f = np.roll(filled, (dy, dx), (0, 1))
            acc += np.roll(image, (dy, dx), (0, 1)) * f[:, :, None]
            hacc += np.roll(height, (dy, dx), (0, 1)) * f
            num += f
        grow = (~filled) & (num > 0)
        image[grow] = acc[grow] / num[grow][:, None]
        height[grow] = hacc[grow] / num[grow]
        filled |= grow
    image[~filled] = bg_col

    gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * bump_strength
    gy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * bump_strength
    nz = np.ones_like(gx)
    inv_l = 1.0 / np.sqrt(gx * gx + gy * gy + nz * nz)
    nx, ny, nz = -gx * inv_l, -gy * inv_l, nz * inv_l
    norm_rgba = np.stack(
        [
            np.clip((nx * 0.5 + 0.5) * 255, 0, 255),
            np.clip((ny * 0.5 + 0.5) * 255, 0, 255),
            np.clip((nz * 0.5 + 0.5) * 255, 0, 255),
            np.clip((0.45 + 0.35 * height) * 255, 0, 255),
        ],
        axis=2,
    ).astype(np.uint8)

    return Image.fromarray(np.clip(image, 0, 255).astype(np.uint8), "RGB"), Image.fromarray(norm_rgba, "RGBA")


# ------------------------------------------------------------------ SMD / QC / Compile / Lua Bones
def _nodes(bones, scale):
    bone_id = {n: i for i, (n, _, _) in enumerate(bones)}
    out = ["version 1", "nodes"]
    for i, (name, parent, _) in enumerate(bones):
        out.append('%d "%s" %d' % (i, name, bone_id[parent] if parent else -1))
    out += ["end", "skeleton", "time 0"]
    joint = {n: np.array(j, float) for n, _, j in bones}
    for i, (name, parent, j) in enumerate(bones):
        rel = (joint[name] - (joint[parent] if parent else 0.0)) * scale
        out.append("%d %.4f %.4f %.4f 0 0 0" % (i, *rel))
    out.append("end")
    return out


def compile_model(
    model_name,
    lua_global,
    bones,
    V,
    N,
    W,
    T,
    UV_norm,
    albedo_img,
    normal_img,
    surfaceprop="flesh",
    scale=1.0,
    phong_exp=18,
    phong_boost=0.85,
    rim_boost=0.45,
    illum_z=64.0,
):
    model_rel = "models/tbmg/echidna"
    model_out = os.path.join(REPO, *model_rel.split("/"))
    mat_out = os.path.join(REPO, "materials", *model_rel.split("/"))
    work = os.path.join(os.environ.get("TEMP", HERE), f"tbmg_echidna_{model_name}")
    for d in (work, model_out, mat_out):
        os.makedirs(d, exist_ok=True)

    mat_name = f"{model_name}_skin"
    norm_name = f"{model_name}_normal"

    albedo_img.save(os.path.join(work, f"{mat_name}.png"))
    write_vtf(os.path.join(mat_out, f"{mat_name}.vtf"), albedo_img.convert("RGBA"), compress=True)
    write_vtf(os.path.join(mat_out, f"{norm_name}.vtf"), normal_img, compress=False)

    vmt_params = {
        "$basetexture": f"{model_rel}/{mat_name}",
        "$bumpmap": f"{model_rel}/{norm_name}",
        "$halflambert": 1,
        "$phong": 1,
        "$phongexponent": phong_exp,
        "$phongboost": phong_boost,
        "$phongfresnelranges": "[0.18 0.55 1.0]",
        "$rimlight": 1,
        "$rimlightexponent": 4,
        "$rimlightboost": rim_boost,
    }
    with open(os.path.join(mat_out, f"{mat_name}.vmt"), "w", newline="\n") as f:
        f.write('"VertexLitGeneric"\n{\n')
        for k, v in vmt_params.items():
            f.write(f'\t"{k}" "{v}"\n')
        f.write("}\n")

    # Write SMD
    bone_id = {n: i for i, (n, _, _) in enumerate(bones)}
    out = _nodes(bones, scale) + ["triangles"]
    Vs = V * scale
    links = []
    for w in W:
        ids = np.nonzero(w > 0.005)[0]
        if len(ids) == 0:
            ids = np.array([bone_id[bones[0][0]]])
            links.append("%d 1 %d 1.0000" % (ids[0], ids[0]))
            continue
        ids = ids[np.argsort(-w[ids])][:3]
        tot = w[ids].sum()
        links.append("%d %d %s" % (ids[0], len(ids), " ".join("%d %.4f" % (i, w[i] / tot) for i in ids)))
    head = ["%.4f %.4f %.4f %.4f %.4f %.4f" % (*v, *n) for v, n in zip(Vs, N)]
    for t, uv in zip(T.tolist(), UV_norm):
        out.append(mat_name)
        for k in range(3):
            i = t[k]
            bone, rest = links[i].split(" ", 1)
            out.append("%s %s %.5f %.5f %s" % (bone, head[i], uv[k][0], 1.0 - uv[k][1], rest))
    out.append("end")
    with open(os.path.join(work, "body.smd"), "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")
    with open(os.path.join(work, "ref.smd"), "w", newline="\n") as f:
        f.write("\n".join(_nodes(bones, scale)) + "\n")

    lo, hi = (V.min(0) - 24) * scale, (V.max(0) + 24) * scale
    qc = [
        f'$modelname "tbmg/echidna/{model_name}.mdl"',
        f'$cdmaterials "{model_rel}/"',
        f'$surfaceprop "{surfaceprop}"',
        '$body "body" "body.smd"',
        "$bbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$cbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        f"$illumposition 0 0 {illum_z:.0f}",
        '$sequence "idle" "ref.smd" fps 1',
    ]
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")

    r = subprocess.run(
        [STUDIOMDL, "-game", GAME, "-nop4", os.path.join(work, "model.qc")],
        capture_output=True,
        text=True,
        cwd=work,
    )
    built_dir = os.path.join(GAME, *model_rel.split("/"))
    mdl_src = os.path.join(built_dir, f"{model_name}.mdl")
    if r.returncode != 0 or not os.path.isfile(mdl_src):
        print(r.stdout[-4000:], r.stderr[-1000:])
        raise SystemExit(f"studiomdl failed for {model_name}!")

    for ext in (".mdl", ".vvd", ".dx90.vtx"):
        src = os.path.join(built_dir, model_name + ext)
        dst = os.path.join(model_out, model_name + ext)
        shutil.copyfile(src, dst)
        if os.path.exists(src):
            os.remove(src)
    # Remove temp garrysmod/models/tbmg/echidna dir if empty so it never shadows the addon!
    try:
        if os.path.isdir(built_dir) and not os.listdir(built_dir):
            os.rmdir(built_dir)
    except OSError:
        pass

    # Write Lua skeleton table
    lua_out = [
        f"-- Generated by tools/echidna/build_{model_name}.py",
        "if SERVER then AddCSLuaFile() end",
        "",
        f"{lua_global}_BONES = {{",
    ]
    for name, parent, j in bones:
        lua_out.append('    { "%s", "%s", %.2f, %.2f, %.2f },' % ((name, parent or "") + tuple(np.array(j, float) * scale)))
    lua_out.append("}")
    lua_out.append(f"{lua_global}_SCALE = {scale:.3f}")
    lua_path = os.path.join(REPO, "lua", "autorun", f"sh_tbmg_{model_name}_bones.lua")
    with open(lua_path, "w", newline="\n") as f:
        f.write("\n".join(lua_out) + "\n")

    print(f"SUCCESS! Compiled {os.path.join(model_out, model_name + '.mdl')} ({len(V)} verts, {len(T)} tris, {len(bones)} bones)")
    return work


# ------------------------------------------------------------------ Multi-Angle Preview Renderer
def _turn_mat(p, y, r):
    cp, sp = math.cos(math.radians(p)), math.sin(math.radians(p))
    cy, sy = math.cos(math.radians(y)), math.sin(math.radians(y))
    cr, sr = math.cos(math.radians(r)), math.sin(math.radians(r))
    return np.array([
        [cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr, 0.0],
        [sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr, 0.0],
        [-sp,     cp * sr,                cp * cr,                0.0],
        [0.0,     0.0,                    0.0,                    1.0],
    ])


def pose_mesh(bones, V, N, W, turns):
    parent_map = {n: p for n, p, _ in bones}
    joint = {n: np.array(j, float) for n, _, j in bones}
    world = {}

    def solve(name):
        if name in world:
            return world[name]
        p = parent_map[name]
        above = solve(p) if p else np.eye(4)
        t = turns.get(name)
        if t is None:
            m = above
        else:
            R = _turn_mat(t[0], t[1], t[2])
            j = joint[name]
            loc = R.copy()
            loc[:3, 3] = j - R[:3, :3] @ j
            m = above @ loc
        world[name] = m
        return m

    mats = np.stack([solve(n) for n, _, _ in bones], 0)
    Vh = np.concatenate([V, np.ones((len(V), 1))], 1)
    Vp = np.zeros_like(V)
    Np = np.zeros_like(N)
    for b in range(len(bones)):
        wb = W[:, b]
        if not np.any(wb > 1e-6):
            continue
        Vp += wb[:, None] * (Vh @ mats[b].T)[:, :3]
        Np += wb[:, None] * (N @ mats[b, :3, :3].T)
    Np /= np.maximum(np.linalg.norm(Np, axis=1, keepdims=True), 1e-9)
    return Vp, Np, world


def render_sheet(bones, V, N, W, T, UV_norm, albedo_img, shots, out_path, panel_w=380, panel_h=420):
    """shots = list of (turns_dict, az_deg, el_deg, dist, target_xyz)."""
    tex = np.asarray(albedo_img.convert("RGB"), float)

    def render_panel(Vp, Np, az, el, dist, target):
        a, e = math.radians(az), math.radians(el)
        tgt = np.array(target, float)
        eye = tgt + dist * np.array([math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)])
        fwd = (tgt - eye) / np.linalg.norm(tgt - eye)
        right = np.cross(fwd, (0.0, 0.0, 1.0))
        right /= np.linalg.norm(right)
        up = np.cross(right, fwd)
        f = (panel_h / 2) / math.tan(math.radians(34) / 2)

        q = Vp - eye
        Z = q @ fwd
        S = np.stack([panel_w / 2 + f * (q @ right) / Z, panel_h / 2 - f * (q @ up) / Z], 1)

        color = np.full((panel_h, panel_w, 3), (30.0, 32.0, 38.0))
        depth = np.full((panel_h, panel_w), 1e18)
        key = np.array([0.48, -0.35, 0.80])
        key /= np.linalg.norm(key)

        for i, (a_, b_, c_) in enumerate(T.tolist()):
            if Z[a_] <= 1 or Z[b_] <= 1 or Z[c_] <= 1:
                continue
            p0, p1, p2 = S[a_], S[b_], S[c_]
            area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0])
            if area >= -1e-9:
                continue
            x0, x1 = max(int(min(p0[0], p1[0], p2[0])), 0), min(int(max(p0[0], p1[0], p2[0])) + 1, panel_w - 1)
            y0, y1 = max(int(min(p0[1], p1[1], p2[1])), 0), min(int(max(p0[1], p1[1], p2[1])) + 1, panel_h - 1)
            if x1 < x0 or y1 < y0:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            l0 = ((p1[0] - X) * (p2[1] - Y) - (p1[1] - Y) * (p2[0] - X)) / area
            l1 = ((p2[0] - X) * (p0[1] - Y) - (p2[1] - Y) * (p0[0] - X)) / area
            l2 = 1.0 - l0 - l1
            inside = (l0 >= -1e-4) & (l1 >= -1e-4) & (l2 >= -1e-4)
            if not inside.any():
                continue
            yy, xx = (Y[inside] - 0.5).astype(int), (X[inside] - 0.5).astype(int)
            w = np.stack([l0[inside], l1[inside], l2[inside]], 1)
            z = 1.0 / (w @ (1.0 / Z[[a_, b_, c_]]))
            win = z < depth[yy, xx]
            if not win.any():
                continue
            yy, xx, w, z = yy[win], xx[win], w[win], z[win]
            depth[yy, xx] = z
            uv = w @ UV_norm[i]
            tx = np.clip((uv[:, 0] * tex.shape[1]).astype(int), 0, tex.shape[1] - 1)
            ty = np.clip((uv[:, 1] * tex.shape[0]).astype(int), 0, tex.shape[0] - 1)
            base = tex[ty, tx]
            n = w @ Np[[a_, b_, c_]]
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            v = eye - w @ Vp[[a_, b_, c_]]
            v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)
            half = (n @ key) * 0.5 + 0.5
            light = 0.36 + 0.78 * half ** 2 + 0.10 * n[:, 2]
            r = 2.0 * (n @ key)[:, None] * n - key
            spec = np.clip((r * v).sum(1), 0, 1) ** 18 * 42
            rim = np.clip(1.0 - np.abs((n * v).sum(1)), 0, 1) ** 3.0 * 38
            color[yy, xx] = np.clip(base * light[:, None] + (spec + rim)[:, None], 0, 255)
        return Image.fromarray(color.astype(np.uint8), "RGB")

    sheet = Image.new("RGB", (panel_w * len(shots), panel_h))
    for idx, (turns, az, el, dist, tgt) in enumerate(shots):
        Vp, Np, _ = pose_mesh(bones, V, N, W, turns)
        p = render_panel(Vp, Np, az, el, dist, tgt)
        sheet.paste(p, (idx * panel_w, 0))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    sheet.save(out_path)
    return out_path


def render_auto_sheet(out_path, bones, V, N, W, T, UV, albedo_img, views, bg=(26, 30, 38), panel_w=360, panel_h=380):
    """Auto-framed 2x2 preview sheet from views=[(title, az_deg, el_deg, turns_dict), ...]."""
    from PIL import ImageDraw

    lo, hi = V.min(0), V.max(0)
    tgt = 0.5 * (lo + hi)
    span = np.linalg.norm(hi - lo)
    dist = max(span * 1.48, 48.0)

    shots = [(turns, az, el, dist, tgt) for (_title, az, el, turns) in views]
    tmp_strip = out_path + ".strip.png"
    render_sheet(bones, V, N, W, T, UV / TEX, albedo_img, shots, tmp_strip, panel_w=panel_w, panel_h=panel_h)
    strip = Image.open(tmp_strip).convert("RGB")
    cols = 2
    rows = (len(views) + 1) // 2
    grid = Image.new("RGB", (panel_w * cols, panel_h * rows), bg)
    draw = ImageDraw.Draw(grid)
    for idx, (title, _az, _el, _turns) in enumerate(views):
        panel = strip.crop((idx * panel_w, 0, (idx + 1) * panel_w, panel_h))
        gx = (idx % cols) * panel_w
        gy = (idx // cols) * panel_h
        grid.paste(panel, (gx, gy))
        draw.rectangle([gx + 6, gy + 6, gx + 10 + len(title) * 7, gy + 24], fill=(12, 14, 20))
        draw.text((gx + 10, gy + 9), title, fill=(240, 244, 250))
    grid.save(out_path)
    if os.path.exists(tmp_strip):
        os.remove(tmp_strip)
    return out_path


def save_spawn_icon(preview_path, icon_name):
    """Save 256x256 square crop of top-left hero panel as materials/entities/tbmg_<icon_name>.png."""
    img = Image.open(preview_path).convert("RGBA")
    w, h = img.size
    crop = img.crop((0, 0, w // 2, h // 2))
    side = min(crop.size)
    cx, cy = crop.size[0] // 2, crop.size[1] // 2
    sq = crop.crop((cx - side // 2, cy - side // 2, cx + side // 2, cy + side // 2)).resize((256, 256), Image.LANCZOS)
    out_dir = os.path.join(REPO, "materials", "entities")
    os.makedirs(out_dir, exist_ok=True)
    sq.save(os.path.join(out_dir, f"tbmg_{icon_name}.png"))
