"""Build the Echidna Wars DX Highland Worm 3D Boss model (COLOSSAL & SUPER LONG!):
  - Towering ~295u tall arched mossy-green fuzzy burrowing worm (~2x scale!)
  - SUPER LONG ~940u continuous undulating segmented worm body & trailing tail
    stretching far behind into the earth (unfurls fully during Leap Attack & Burrow!)
  - Segmented warm beige/tan bulbous ventral belly plates all along its length
  - Massive articulated jawed snout (closed = faithful rounded pixel silhouette;
    open = wide slimy pink inner maw with ridged palate & articulated tongue!)
  - Jagged white rocky/bone spikes along the crown, dorsal ridge, flanks, and tail
  - Sculpted bright yellow wildflowers with leafy green stalks sprouting from
    the mossy back between the spikes!

    python tools/echidna/build_highland_worm.py
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (
    PartBuilder,
    TEX,
    add_ellipsoid,
    add_spike,
    add_thin_plate,
    add_tube,
    bake_textures,
    compile_model,
    make_frame,
    mix,
    noise3,
    render_sheet,
    smoothstep,
    unwrap,
)

# Paint IDs
P_MOSS, P_BELLY, P_MAW, P_TONGUE, P_SPIKE, P_FLOWER_PETAL, P_FLOWER_CENTER, P_STEM = range(8)

# Skeleton: COLOSSAL ~295u tall front arch + SUPER LONG ~580u trailing burrowing tail!
# Root is at ground emergence anchor (0, 0, 0), facing +X:
#   - Forward towering chain: root -> seg1 -> seg2 -> seg3 -> seg4 -> neck -> head -> jaws/tongue
#   - Backward super-long tail chain: root -> tail1 -> tail2 -> tail3 -> tail4 -> tail5 -> tail6
BONES = [
    ("root",    None,      (   0.0,   0.0,   0.0)),
    # Forward towering arch (~295u tall!)
    ("seg1",    "root",    (  16.0,   0.0,  94.0)),
    ("seg2",    "seg1",    (  16.0,   0.0, 158.0)),
    ("seg3",    "seg2",    (   4.0,   0.0, 218.0)),
    ("seg4",    "seg3",    (  14.0,   0.0, 262.0)),
    ("neck",    "seg4",    (  38.0,   0.0, 276.0)),
    ("head",    "neck",    (  56.0,   0.0, 278.0)),
    ("jaw_up",  "head",    (  56.0,   0.0, 280.0)),
    ("jaw_low", "head",    (  56.0,   0.0, 276.0)),
    ("tongue",  "jaw_low", (  74.0,   0.0, 268.0)),
    # Backward super-long segmented tail (~620u trailing coils!)
    ("tail1",   "root",    ( -76.0,  18.0,  44.0)),
    ("tail2",   "tail1",   (-182.0,  48.0,  50.0)),
    ("tail3",   "tail2",   (-288.0,   4.0,  44.0)),
    ("tail4",   "tail3",   (-396.0, -52.0,  42.0)),
    ("tail5",   "tail4",   (-502.0, -24.0,  30.0)),
    ("tail6",   "tail5",   (-595.0,  18.0,  18.0)),
]

BONE_ID = {n: i for i, (n, _, _) in enumerate(BONES)}

# Continuous spine centerline from tip of super-long tail (s=0) -> gentle ground sweep -> towering head (s=1)!
# Radius of curvature everywhere stays > 95u so the thick 56u tube NEVER self-intersects at the base bend!
SPINE_CTRL = np.array([
    [-620.0,  28.0,  16.0],  # Tail tip
    [-540.0,  -8.0,  26.0],  # tail5..6
    [-440.0, -52.0,  40.0],  # tail4 outer crest
    [-330.0, -34.0,  44.0],  # tail3..4 sweep
    [-220.0,  42.0,  50.0],  # tail2 high hump breaking turf!
    [-118.0,  34.0,  46.0],  # tail1..2 coil
    [ -48.0,   6.0,  42.0],  # smooth entry into root
    [  -4.0,   0.0,  54.0],  # root emergence curve (gentle obtuse bend!)
    [  18.0,   0.0, 104.0],  # seg1 rising arch
    [  16.0,   0.0, 164.0],  # seg2 vertical torso
    [   2.0,   0.0, 222.0],  # seg3 upper arch
    [  14.0,   0.0, 266.0],  # seg4 neck crest
    [  44.0,   0.0, 278.0],  # neck->head
    [  68.0,   0.0, 278.0],  # throat entry
], float)

SPINE_BONES = [
    "tail6", "tail5", "tail4", "tail3", "tail2", "tail1",
    "root", "seg1", "seg2", "seg3", "seg4", "neck", "head",
]


def _sample_catmull(pts, s):
    n = len(pts) - 1
    u = np.clip(s, 0.0, 1.0) * n
    i = np.minimum(np.floor(u).astype(int), n - 1)
    t = u - i
    p0 = pts[np.maximum(i - 1, 0)]
    p1 = pts[i]
    p2 = pts[np.minimum(i + 1, n)]
    p3 = pts[np.minimum(i + 2, n)]
    t2 = t * t
    t3 = t2 * t
    return 0.5 * (
        (2 * p1)
        + (-p0 + p2) * t[:, None]
        + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2[:, None]
        + (-p0 + 3 * p1 - 3 * p2 + p3) * t3[:, None]
    )


def _sample_arc_spine(ns):
    """Arc-length-parameterized samples along the full ~960u worm spine."""
    dense_u = np.linspace(0.0, 1.0, 1200)
    dense_p = _sample_catmull(SPINE_CTRL, dense_u)
    seg_len = np.linalg.norm(np.diff(dense_p, axis=0), axis=1)
    cum = np.concatenate([[0.0], np.cumsum(seg_len)])
    total_len = cum[-1]
    cum_norm = cum / max(total_len, 1e-9)

    s_vals = np.linspace(0.0, 1.0, ns)
    centers = np.stack([np.interp(s_vals, cum_norm, dense_p[:, k]) for k in range(3)], axis=1)
    return s_vals, centers, total_len


def _compute_frames(centers, up_hint):
    """Parallel-transport frames matching common.add_tube identically."""
    n_rings = len(centers)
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
    return tangents, sides, ups


def _spine_weights(centers, s_vals):
    """Smooth Gaussian weights along arc-length s anchored at each bone's closest spine s."""
    joint_pos = {n: np.array(j, float) for n, _, j in BONES}
    bone_s = []
    for bname in SPINE_BONES:
        d = np.linalg.norm(centers - joint_pos[bname][None, :], axis=1)
        bone_s.append(s_vals[int(np.argmin(d))])
    bone_s = np.array(bone_s, float)

    n = len(s_vals)
    W = np.zeros((n, len(BONES)), float)
    sigma = 0.088
    for k, bname in enumerate(SPINE_BONES):
        W[:, BONE_ID[bname]] = np.exp(-0.5 * ((s_vals - bone_s[k]) / sigma) ** 2)
    W /= np.maximum(W.sum(axis=1, keepdims=True), 1e-9)
    return W, bone_s


def build_body(pb):
    """Colossal ~960u fuzzy-green dorsal + segmented beige-belly worm body & super-long tail."""
    ns = 96
    nu = 32
    s_vals, centers, total_len = _sample_arc_spine(ns)
    print(f"Highland Worm spine arc length: {total_len:.1f} Source units")

    # Massive colossal girth (~60u radius on front arch, tapering smoothly along the super-long tail!)
    tail_grow = smoothstep(0.0, 0.22, s_vals)
    front_swell = 1.0 + 0.14 * np.exp(-0.5 * ((s_vals - 0.74) / 0.16) ** 2)
    neck_in = smoothstep(0.94, 1.0, s_vals)
    base_scale = (0.34 + 0.66 * tail_grow) * front_swell * (1.0 - 0.18 * neck_in)
    rx = 58.0 * base_scale
    ry = 52.0 * base_scale

    # Bulge every ventral belly segment along the entire colossal body!
    n_segs = 28.0

    # Parallel-transport start hint = (0, 0, -1):
    #   - On horizontal tail (tangent +X): +up = (0, 0, -1) DOWN (ventral belly!), -up = +Z UP (mossy dorsal!)
    #   - On rising arch (tangent +Z):     +up = (+1, 0, 0) FORWARD (belly!), -up = -X BACK (mossy dorsal!)
    #   - On forward neck (tangent +X):    +up = (0, 0, -1) DOWN (throat!), -up = +Z UP (crown!)
    up_hint = np.array([0.0, 0.0, -1.0])

    def profile_fn(s_t, thetas, rad_side, rad_up):
        belly_mask = smoothstep(0.05, 0.55, np.sin(thetas))
        seg_wave = np.abs(np.sin(s_t * n_segs * math.pi)) ** 0.45
        belly_bulge = 1.0 + belly_mask * (0.11 * seg_wave - 0.05)
        back_fluff = 1.0 + (1.0 - belly_mask) * 0.045 * np.sin(thetas * 5.0 + s_t * 54.0)
        return rad_side * back_fluff, rad_up * belly_bulge

    w_rings, bone_s = _spine_weights(centers, s_vals)

    def paint_fn(V, S, TH):
        jagged = 0.20 + 0.13 * np.sin(S * 95.0 + TH * 3.0) + 0.07 * np.cos(S * 145.0)
        is_belly = (np.sin(TH) > jagged) & (S < 0.94) & (S > 0.03)
        return np.where(S > 0.996, P_MAW, np.where(is_belly, P_BELLY, P_MOSS))

    def extra_fn(V, S, TH):
        return np.where(S > 0.996, 0.88, np.abs(np.sin(S * n_segs * math.pi)) ** 0.65)

    add_tube(
        pb,
        centers,
        rx,
        ry,
        w_rings,
        paint_fn,
        extra_fn=extra_fn,
        nu=nu,
        cap_start=True,
        cap_end=True,
        up_hint=up_hint,
        profile_fn=profile_fn,
    )

    tangs, sides, ups = _compute_frames(centers, up_hint)
    return s_vals, centers, tangs, sides, ups, rx, ry, bone_s


def build_jaw_shell(pb, is_upper):
    """Colossal articulated upper & lower massive snout jaws with hollow slimy pink maw."""
    sign = 1.0 if is_upper else -1.0
    bone = "jaw_up" if is_upper else "jaw_low"
    # Seamless closed snout at colossal ~2x scale (cz=278)!
    cx, cz = (82.0, 278.4) if is_upper else (80.0, 277.6)
    rx = 78.0 if is_upper else 72.0
    ry = 58.0 if is_upper else 54.0
    rz = 44.0 if is_upper else 34.0
    wall = 8.5

    nu = 40
    n_out = 11
    n_lip = 4
    n_in = 9
    nv = n_out + n_lip + n_in
    thetas = np.linspace(-math.pi, math.pi, nu, endpoint=False)

    verts = np.zeros((nv + 1, nu, 3), float)
    paint = np.full((nv + 1, nu), P_MOSS, int)
    extra = np.zeros((nv + 1, nu), float)

    for iv in range(nv + 1):
        if iv <= n_out:
            t = iv / n_out
            phi = (1.0 - t) * (math.pi * 0.5 - 0.025)
            cp, sp = math.cos(phi), math.sin(phi)
            snout_full = 1.0 + 0.08 * smoothstep(0.0, 1.0, np.cos(thetas)) * cp
            x = cx + np.cos(thetas) * cp * rx * snout_full
            y = np.sin(thetas) * cp * ry
            lip_wave = np.sin(thetas * 6.0) * 1.6 * (t ** 3) * smoothstep(-0.2, 0.7, np.cos(thetas))
            z = cz + sign * sp * rz + lip_wave
            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            if not is_upper:
                is_tan = (np.cos(thetas) < -0.15) & (t < 0.75)
                paint[iv] = np.where(is_tan, P_BELLY, P_MOSS)
            else:
                paint[iv] = P_MOSS
            extra[iv] = t
        elif iv <= n_out + n_lip:
            lt = (iv - n_out) / n_lip
            ang = lt * math.pi
            inset = (1.0 - math.cos(ang)) * 0.5 * wall
            drop = math.sin(ang) * 4.2 * (-sign)
            x = cx + np.cos(thetas) * (rx - inset)
            y = np.sin(thetas) * (ry - inset)
            z = cz + drop
            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            paint[iv] = P_MOSS if iv <= n_out + 1 else P_MAW
            extra[iv] = 0.08
        else:
            t = (iv - (n_out + n_lip)) / n_in
            phi = t * (math.pi * 0.5 - 0.025)
            cp, sp = math.cos(phi), math.sin(phi)
            x = cx + np.cos(thetas) * cp * (rx - wall)
            y = np.sin(thetas) * cp * (ry - wall)
            ridges = 1.3 * np.sin(x * 0.24) * (1.0 - t)
            z = cz + sign * sp * (rz - wall * 1.1) + ridges
            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            paint[iv] = P_MAW
            extra[iv] = 0.15 + 0.85 * t

    V_grid = verts.reshape(-1, 3)
    P_grid = paint.reshape(-1)
    E_grid = extra.reshape(-1)

    p_out = np.array([cx, 0.0, cz + sign * rz])
    p_in = np.array([cx, 0.0, cz + sign * (rz - wall * 1.1)])
    V = np.vstack([V_grid, p_out[None, :], p_in[None, :]])
    P = np.concatenate([P_grid, [P_MOSS, P_MAW]])
    E = np.concatenate([E_grid, [0.0, 1.0]])

    out_pole_id = len(V_grid)
    in_pole_id = len(V_grid) + 1

    tris = []
    tg = []
    for iv in range(nv):
        grp = 0 if iv < n_out + 2 else 1
        r0 = iv * nu
        r1 = (iv + 1) * nu
        for j in range(nu):
            jn = (j + 1) % nu
            if is_upper:
                tris.append([r0 + j, r1 + j, r1 + jn])
                tris.append([r0 + j, r1 + jn, r0 + jn])
            else:
                tris.append([r0 + j, r1 + jn, r1 + j])
                tris.append([r0 + j, r0 + jn, r1 + jn])
            tg.extend([grp, grp])

    for j in range(nu):
        jn = (j + 1) % nu
        if is_upper:
            tris.append([out_pole_id, j, jn])
        else:
            tris.append([out_pole_id, jn, j])
        tg.append(0)
    rl = nv * nu
    for j in range(nu):
        jn = (j + 1) % nu
        if is_upper:
            tris.append([in_pole_id, rl + jn, rl + j])
        else:
            tris.append([in_pole_id, rl + j, rl + jn])
        tg.append(1)

    T = np.array(tris, int)
    W = pb.one_bone(bone, len(V))
    pb.add(V, T, W, P, extra=E, tri_groups=np.array(tg, int))

    # Rounded fleshy gum-nubs inside the massive lip rim
    for k in range(-3, 4):
        ang = k * 0.28
        tx = cx + math.cos(ang) * (rx - 9.0)
        ty = math.sin(ang) * (ry - 8.5)
        tz = cz + sign * 4.8
        add_ellipsoid(pb, (tx, ty, tz), (6.0, 5.6, 4.8), bone, P_MAW, nu=10, nv=7)


def build_tongue_and_throat(pb):
    """Deep recessed pink gullet + fleshy curved pink tongue inside the lower jaw."""
    add_ellipsoid(
        pb,
        (32.0, 0.0, 274.0),
        (22.0, 34.0, 26.0),
        "head",
        P_MAW,
        extra_fn=lambda l, V: np.full(len(V), 0.92),
        nu=14,
        nv=9,
    )

    ns = 12
    s = np.linspace(0.0, 1.0, ns)
    centers = np.stack([
        52.0 + s * 72.0,
        np.zeros(ns),
        262.0 + np.sin(s * math.pi) * 5.0 - s * 3.0,
    ], 1)
    rx = 23.0 * (1.0 - 0.52 * (s ** 1.4))
    ry = 8.2 * (1.0 - 0.45 * (s ** 1.3))
    w_row = np.zeros(len(BONES), float)
    w_row[BONE_ID["tongue"]] = 1.0
    add_tube(pb, centers, rx, ry, [w_row] * ns, P_TONGUE, nu=14, up_hint=np.array([0.0, 0.0, 1.0]))


def build_rock_spikes_and_flowers(pb, s_vals, centers, tangs, sides, ups, rx, ry, bone_s):
    """Jagged white rocky spikes + bright yellow wildflowers along the ENTIRE colossal arch & tail!"""
    def eval_spine_frame(s_target):
        idx = int(np.clip(round(s_target * (len(s_vals) - 1)), 0, len(s_vals) - 1))
        c = centers[idx]
        t = tangs[idx]
        side = sides[idx]
        dorsal_dir = -ups[idx]  # -up points outward from the mossy green dorsal back everywhere!
        bi = int(np.argmin(np.abs(bone_s - s_target)))
        return c, t, side, dorsal_dir, SPINE_BONES[bi], rx[idx], ry[idx]

    # 1. Iconic GIANT jagged twin-peaked white horn on the crown of the upper jaw!
    # Seated strictly inside the outer mossy shell (z=316) so it NEVER pokes through the inner pink palate!
    add_spike(
        pb,
        base_pos=np.array([84.0, 0.0, 316.0]),
        tip_dir=np.array([-0.18, 0.0, 0.98]),
        length=64.0,
        radius_x=21.0,
        radius_y=18.0,
        bone="jaw_up",
        paint=P_SPIKE,
        curve_dir=np.array([-0.4, 0.0, 0.2]),
        curve_amt=10.0,
        nu=12,
    )
    add_spike(
        pb,
        base_pos=np.array([68.0, 0.0, 314.0]),
        tip_dir=np.array([-0.42, 0.0, 0.90]),
        length=42.0,
        radius_x=13.0,
        radius_y=11.5,
        bone="jaw_up",
        paint=P_SPIKE,
        nu=10,
    )

    # 2. Prominent dorsal & flank white rocky spikes from neck all the way down the 600u tail!
    dorsal_spikes = [
        # Towering front arch (s = 0.62 .. 0.95)
        (0.94,   0.0, 40.0, 14.2, 11.8, -0.25),
        (0.88,   0.0, 44.0, 15.2, 12.6, -0.35),
        (0.81,   0.0, 42.0, 14.8, 12.0, -0.40),
        (0.74,   0.0, 45.0, 16.0, 13.0, -0.42),
        (0.66,   0.0, 40.0, 14.5, 11.6, -0.35),
        # Flank spikes on front arch
        (0.92,  52.0, 35.0, 12.2, 10.2, -0.20),
        (0.92, -52.0, 35.0, 12.2, 10.2, -0.20),
        (0.83,  46.0, 33.0, 11.8,  9.6, -0.30),
        (0.83, -46.0, 33.0, 11.8,  9.6, -0.30),
        (0.72,  48.0, 34.0, 12.0,  9.8, -0.35),
        (0.72, -48.0, 34.0, 12.0,  9.8, -0.35),
        (0.89,  86.0, 26.0, 10.0,  8.5,  0.15),
        (0.89, -86.0, 26.0, 10.0,  8.5,  0.15),
        # Super-long trailing tail dorsal & flank rocky spikes (s = 0.08 .. 0.58)!
        (0.56,   0.0, 38.0, 13.8, 11.2, -0.30),
        (0.47,   0.0, 36.0, 13.2, 10.8, -0.30),
        (0.38,   0.0, 34.0, 12.4, 10.0, -0.30),
        (0.29,   0.0, 30.0, 11.2,  9.0, -0.28),
        (0.20,   0.0, 25.0,  9.4,  7.6, -0.25),
        (0.11,   0.0, 19.0,  7.4,  6.0, -0.22),
        # Tail side spikes
        (0.50,  50.0, 28.0, 10.4,  8.6, -0.25),
        (0.50, -50.0, 28.0, 10.4,  8.6, -0.25),
        (0.34,  48.0, 25.0,  9.2,  7.6, -0.25),
        (0.34, -48.0, 25.0,  9.2,  7.6, -0.25),
        (0.18,  46.0, 19.0,  7.4,  6.0, -0.22),
        (0.18, -46.0, 19.0,  7.4,  6.0, -0.22),
    ]
    for s_pos, lat_deg, length, srx, sry, tilt_t in dorsal_spikes:
        c, t, side, dorsal, bname, brx, bry = eval_spine_frame(s_pos)
        rad = math.radians(lat_deg)
        out_dir = dorsal * math.cos(rad) + side * math.sin(rad)
        surf_r = math.sqrt((bry * math.cos(rad)) ** 2 + (brx * math.sin(rad)) ** 2)
        base = c + out_dir * max(4.0, surf_r - 16.0)
        tip_dir = out_dir + t * tilt_t
        add_spike(pb, base, tip_dir, length + 12.0, srx, sry, bname, P_SPIKE, curve_dir=-t, curve_amt=4.2, nu=9, ns=6)

    # 3. Bright YELLOW WILDFLOWERS sprouting along BOTH the towering back AND trailing mossy tail!
    flower_spots = [
        (0.96,  14.0, 1.85),
        (0.95, -16.0, 1.75),
        (0.89,   7.0, 2.00),
        (0.82, -12.0, 1.85),
        (0.76,  18.0, 1.70),
        (0.69, -14.0, 1.65),
        (0.52,  16.0, 1.65),
        (0.42, -14.0, 1.55),
        (0.32,  15.0, 1.45),
        (0.22, -12.0, 1.30),
    ]
    for s_pos, lat_deg, fscale in flower_spots:
        c, t, side, dorsal, bname, brx, bry = eval_spine_frame(s_pos)
        rad = math.radians(lat_deg)
        out_dir = dorsal * math.cos(rad) + side * math.sin(rad)
        surf_r = math.sqrt((bry * math.cos(rad)) ** 2 + (brx * math.sin(rad)) ** 2)
        base = c + out_dir * max(4.0, surf_r - 3.5)
        stalk_dir = out_dir * 0.60 + np.array([0.0, 0.0, 0.80])
        stalk_dir /= np.linalg.norm(stalk_dir)
        ft, fside, fup = make_frame(stalk_dir)
        top = base + ft * (11.5 * fscale)

        w_row = np.zeros(len(BONES), float)
        w_row[BONE_ID[bname]] = 1.0
        stalk_pts = np.stack([base, base + ft * (5.5 * fscale), top], 0)
        add_tube(pb, stalk_pts, 1.45 * fscale, 1.45 * fscale, [w_row] * 3, P_STEM, nu=7)

        for lsign in (-1.0, 1.0):
            leaf_dir = ft * 0.35 + fside * (lsign * 0.90) + fup * 0.25
            add_spike(pb, base + ft * (3.5 * fscale), leaf_dir, 7.5 * fscale, 2.4 * fscale, 0.9 * fscale, bname, P_STEM, nu=6, ns=4)

        add_ellipsoid(pb, top, (3.2 * fscale, 3.2 * fscale, 2.2 * fscale), bname, P_FLOWER_CENTER, nu=10, nv=6)

        n_petals = 6
        for pk in range(n_petals):
            pang = pk * (2.0 * math.pi / n_petals)
            pdir = fside * math.cos(pang) + fup * math.sin(pang)
            pperp = -fside * math.sin(pang) + fup * math.cos(pang)
            grid = np.zeros((4, 4, 3), float)
            for ir in range(4):
                u = ir / 3.0
                r_dist = (1.6 + u * 6.8) * fscale
                w_pet = math.sin(max(0.14, u) * math.pi) * 2.7 * fscale
                cup = (u * u) * 1.4 * fscale
                for ic in range(4):
                    v = (ic / 3.0) * 2.0 - 1.0
                    grid[ir, ic] = top + pdir * r_dist + pperp * (v * w_pet) + ft * (cup - 0.5 * v * v * fscale)
            add_thin_plate(pb, grid, 0.85 * fscale, bname, P_FLOWER_PETAL)


# ------------------------------------------------------------------ Palette & Surface Shader
MOSS_DARK   = np.array([42.0,  112.0,  48.0])
MOSS_MID    = np.array([66.0,  158.0,  66.0])
MOSS_LIGHT  = np.array([116.0, 206.0,  82.0])
MOSS_SNOUT  = np.array([138.0, 222.0,  94.0])

BELLY_CREAM = np.array([218.0, 202.0, 168.0])
BELLY_SHADE = np.array([176.0, 158.0, 126.0])
BELLY_LINE  = np.array([112.0,  96.0,  72.0])

MAW_PINK    = np.array([232.0, 122.0, 146.0])
MAW_DEEP    = np.array([148.0,  48.0,  74.0])
TONGUE_HI   = np.array([248.0, 148.0, 168.0])
TONGUE_LOW  = np.array([196.0,  86.0, 114.0])

SPIKE_WHITE = np.array([245.0, 248.0, 252.0])
SPIKE_GREY  = np.array([178.0, 186.0, 198.0])
SPIKE_BASE  = np.array([134.0, 142.0, 156.0])

PETAL_YEL   = np.array([252.0, 222.0,  34.0])
PETAL_GOLD  = np.array([230.0, 174.0,  18.0])
FLOWER_CORE = np.array([198.0, 120.0,  16.0])
STEM_GREEN  = np.array([104.0, 174.0,  72.0])
STEM_DARK   = np.array([64.0,  118.0,  46.0])


def paint_and_height(kind, p, n, extra):
    col = np.zeros((len(p), 3), float)
    h = np.full(len(p), 0.5, float)

    if kind == P_MOSS:
        fuzz1 = noise3(p, 10.0, 11)
        fuzz2 = noise3(p, 4.2, 29)
        fuzz3 = noise3(p, 2.0, 47)
        up_t = smoothstep(-0.35, 0.85, n[:, 2])
        col = mix(MOSS_DARK, MOSS_MID, 0.30 + 0.55 * up_t)
        snout_glow = smoothstep(88.0, 148.0, p[:, 0]) * smoothstep(268.0, 318.0, p[:, 2])
        col = mix(col, MOSS_LIGHT, smoothstep(0.45, 0.82, fuzz1) * 0.58)
        col = mix(col, MOSS_SNOUT, snout_glow * (0.45 + 0.55 * fuzz2))
        col *= (0.86 + 0.24 * fuzz3)[:, None]
        h = 0.45 + fuzz1 * 0.22 + fuzz2 * 0.20 + fuzz3 * 0.14

    elif kind == P_BELLY:
        seg = np.clip(extra, 0.0, 1.0)
        crease = 1.0 - smoothstep(0.08, 0.34, seg)
        grain = noise3(p, 11.0, 61)
        col = mix(BELLY_SHADE, BELLY_CREAM, smoothstep(0.25, 0.85, seg) * 0.8 + grain * 0.2)
        col = mix(col, BELLY_LINE, crease * 0.82)
        h = 0.58 * (1.0 - crease * 0.65) + grain * 0.08

    elif kind == P_MAW:
        depth = np.clip(extra, 0.0, 1.0)
        wet = noise3(p, 7.0, 73)
        col = mix(MAW_PINK, MAW_DEEP, smoothstep(0.25, 0.95, depth))
        col *= (0.92 + 0.14 * wet)[:, None]
        h = 0.48 + wet * 0.16

    elif kind == P_TONGUE:
        t = np.clip(extra, 0.0, 1.0)
        wet = noise3(p, 5.5, 89)
        col = mix(TONGUE_LOW, TONGUE_HI, 0.35 + 0.45 * smoothstep(-0.2, 0.8, n[:, 2]) + 0.2 * t)
        h = 0.52 + wet * 0.14

    elif kind == P_SPIKE:
        t = np.clip(extra, 0.0, 1.0)
        rock = noise3(p, 6.0, 101)
        col = mix(SPIKE_BASE, SPIKE_GREY, smoothstep(0.0, 0.35, t))
        col = mix(col, SPIKE_WHITE, smoothstep(0.22, 0.78, t) * (0.75 + 0.25 * rock))
        h = 0.55 + t * 0.20 + rock * 0.16

    elif kind == P_FLOWER_PETAL:
        t = np.clip(extra, 0.0, 1.0)
        col = mix(PETAL_GOLD, PETAL_YEL, smoothstep(0.15, 0.85, t))
        h = 0.56 + t * 0.10

    elif kind == P_FLOWER_CENTER:
        col = mix(FLOWER_CORE * 0.82, FLOWER_CORE * 1.18, smoothstep(-0.2, 0.8, n[:, 2]))
        h = 0.62

    elif kind == P_STEM:
        col = mix(STEM_DARK, STEM_GREEN, smoothstep(-0.3, 0.7, n[:, 2]))
        h = 0.50

    return col, h


def main():
    print("Sculpting COLOSSAL & SUPER-LONG Echidna Wars DX Highland Worm 3D Boss...")
    pb = PartBuilder(BONES)
    s_vals, centers, tangs, sides, ups, rx, ry, bone_s = build_body(pb)
    build_jaw_shell(pb, is_upper=True)
    build_jaw_shell(pb, is_upper=False)
    build_tongue_and_throat(pb)
    build_rock_spikes_and_flowers(pb, s_vals, centers, tangs, sides, ups, rx, ry, bone_s)
    V, T, W, P, E, N, G = pb.build()
    print(f"Highland Worm mesh: {len(V)} verts, {len(T)} tris, {len(BONES)} bones, {int(G.max()) + 1} UV groups")

    tri_paint = P[T[:, 0]]
    boost = np.ones(len(T))
    boost[np.isin(tri_paint, (P_FLOWER_PETAL, P_FLOWER_CENTER, P_SPIKE, P_MAW))] = 1.45
    UV, density = unwrap(V, T, G, boost)
    print(f"UV packed ({density:.2f} texels/unit)")

    albedo_img, normal_img = bake_textures(V, N, T, P, E, UV, paint_and_height, MOSS_MID, bump_strength=2.8)
    UV_norm = UV / TEX

    compile_model(
        model_name="highland_worm",
        lua_global="TBMG_HIGHLAND_WORM",
        bones=BONES,
        V=V,
        N=N,
        W=W,
        T=T,
        UV_norm=UV_norm,
        albedo_img=albedo_img,
        normal_img=normal_img,
        surfaceprop="flesh",
        scale=1.0,
        phong_exp=14,
        phong_boost=0.55,
        rim_boost=0.38,
        illum_z=155.0,
    )

    pose_closed = {
        "seg2": (4, 0, 0),
        "seg4": (6, 0, 0),
    }
    pose_roar = {
        "seg2": (-10, 0, 0),
        "seg3": (-8, 0, 0),
        "neck": (10, 0, 0),
        "jaw_up": (-36, 0, 0),
        "jaw_low": (44, 0, 0),
        "tongue": (16, 0, 0),
        "tail2": (8, 12, 0),
        "tail4": (-8, -14, 0),
    }
    shots = [
        (pose_closed, -84, 15, 1180, (-190, 0, 155)),
        (pose_roar,   -38, 14,  700, (  35, 0, 185)),
        (pose_closed, 142, 24, 1080, (-210, 0, 145)),
    ]
    out_preview = os.path.join(
        r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch",
        "preview_highland_worm.png",
    )
    render_sheet(BONES, V, N, W, T, UV_norm, albedo_img, shots, out_preview)
    print("Preview saved:", out_preview)


if __name__ == "__main__":
    main()
