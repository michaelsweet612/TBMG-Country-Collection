"""Build the Echidna Wars DX Highland Worm 3D Boss model:
  - Colossal arched mossy-green fuzzy burrowing worm (~160u tall!)
  - Segmented warm beige/tan bulbous ventral belly plates
  - Massive articulated jawed snout (closed = faithful rounded pixel silhouette;
    open = wide slimy pink inner maw with ridged palate & articulated tongue!)
  - Jagged white rocky/bone spikes along the crown, dorsal ridge, and flanks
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
    rot_axis,
    smoothstep,
    unwrap,
)

# Paint IDs
P_MOSS, P_BELLY, P_MAW, P_TONGUE, P_SPIKE, P_FLOWER_PETAL, P_FLOWER_CENTER, P_STEM = range(8)

# Skeleton: upright/gently-arched towering worm (facing +X!)
# In bind pose, spine curves slightly up then forward at the neck so idle/lunge/burrow are natural!
BONES = [
    ("root",    None,     (0.0,   0.0,   0.0)),
    ("seg1",    "root",   (-14.0, 0.0,  22.0)),
    ("seg2",    "seg1",   (-20.0, 0.0,  56.0)),
    ("seg3",    "seg2",   (-18.0, 0.0,  92.0)),
    ("seg4",    "seg3",   (-6.0,  0.0, 124.0)),
    ("neck",    "seg4",   (10.0,  0.0, 138.0)),
    ("head",    "neck",   (22.0,  0.0, 140.0)),
    ("jaw_up",  "head",   (22.0,  0.0, 141.0)),
    ("jaw_low", "head",   (22.0,  0.0, 139.0)),
    ("tongue",  "jaw_low",(32.0,  0.0, 135.0)),
]

BONE_ID = {n: i for i, (n, _, _) in enumerate(BONES)}

# Spine centerline matching the exact iconic arched C-curve in highland_worm.png!
SPINE_CTRL = np.array([
    [-2.0,  0.0,  -4.0],
    [-12.0, 0.0,  18.0],
    [-21.0, 0.0,  46.0],
    [-23.0, 0.0,  78.0],
    [-16.0, 0.0, 108.0],
    [ -2.0, 0.0, 131.0],
    [ 16.0, 0.0, 141.0],
    [ 30.0, 0.0, 142.0],
], float)

SPINE_BONES = ["root", "seg1", "seg2", "seg3", "seg4", "neck", "head"]
SPINE_Z = np.array([0.0, 22.0, 56.0, 92.0, 124.0, 140.0, 142.0])


def _sample_spine(s):
    """Smooth Catmull-Rom-like interpolation along SPINE_CTRL for s in [0, 1]."""
    pts = SPINE_CTRL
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


def _spine_weights(s_arr):
    """Smooth Gaussian weights over the 7 spine bones so the worm bends organically."""
    n = len(s_arr)
    W = np.zeros((n, len(BONES)), float)
    bone_s = np.linspace(0.0, 1.0, len(SPINE_BONES))
    sigma = 0.165
    for k, bname in enumerate(SPINE_BONES):
        W[:, BONE_ID[bname]] = np.exp(-0.5 * ((s_arr - bone_s[k]) / sigma) ** 2)
    W /= np.maximum(W.sum(axis=1, keepdims=True), 1e-9)
    return W


def build_body(pb):
    """Massive arched fuzzy-green dorsal + segmented beige-belly worm body."""
    ns = 44
    nu = 36
    s_vals = np.linspace(0.0, 1.0, ns)
    centers = _sample_spine(s_vals)
    # Thick bus-sized girth tapering slightly at ground root and smoothly into the throat at S>0.92
    neck_in = smoothstep(0.88, 1.0, s_vals)
    rx = 31.0 * (0.95 + 0.14 * np.sin(s_vals * math.pi)) * (1.0 - 0.18 * neck_in)
    ry = 28.0 * (0.95 + 0.16 * np.sin(s_vals * math.pi)) * (1.0 - 0.22 * neck_in)
    # Bulge each ventral belly segment cleanly!
    n_segs = 8.5

    def profile_fn(s_t, thetas, rad_side, rad_up):
        # up_hint=(1,0,0) -> frame 'up' points forward (+X / belly!), 'side' points ±Y!
        # Wait: let's verify orientation:
        # tangent points mostly +Z -> up_hint=(1,0,0) => side = up_hint x tangent ~ (0,-1,0), up = tangent x side ~ (+1,0,0)
        # So sin(theta) > 0 is the INNER/FRONT BELLY (+X), sin(theta) < 0 is the OUTER/DORSAL BACK (-X / +Z)!
        belly_mask = smoothstep(0.05, 0.55, np.sin(thetas))
        seg_wave = np.abs(np.sin(s_t * n_segs * math.pi)) ** 0.45
        belly_bulge = 1.0 + belly_mask * (0.11 * seg_wave - 0.05)
        # Mossy back slightly fluffier and broader
        back_fluff = 1.0 + (1.0 - belly_mask) * 0.04 * np.sin(thetas * 5.0 + s_t * 22.0)
        return rad_side * back_fluff, rad_up * belly_bulge

    w_rings = _spine_weights(s_vals)

    def paint_fn(V, S, TH):
        # Paint the throat-end cap deep slimy pink so the open maw looks straight down the gullet!
        jagged = 0.22 + 0.14 * np.sin(S * 44.0 + TH * 3.0) + 0.08 * np.cos(S * 71.0)
        is_belly = (np.sin(TH) > jagged) & (S < 0.90)
        return np.where(S > 0.965, P_MAW, np.where(is_belly, P_BELLY, P_MOSS))

    def extra_fn(V, S, TH):
        # Store belly segment crease wave in extra (and deep dark-pink depth on throat cap S>0.965!)
        return np.where(S > 0.965, 0.88, np.abs(np.sin(S * n_segs * math.pi)) ** 0.65)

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
        up_hint=np.array([1.0, 0.0, 0.0]),
        profile_fn=profile_fn,
    )

    # Compute spine tangent/up/side for accurate dorsal spike & flower attachment!
    tangs = np.gradient(centers, axis=0)
    tangs /= np.maximum(np.linalg.norm(tangs, axis=1, keepdims=True), 1e-9)
    return s_vals, centers, tangs, rx, ry


def build_jaw_shell(pb, is_upper):
    """Articulated upper & lower massive snout jaws with hollow slimy pink maw."""
    sign = 1.0 if is_upper else -1.0
    bone = "jaw_up" if is_upper else "jaw_low"
    # Seamless closed snout: both jaws meet cleanly at cz=140 and extend back to wrap the neck!
    cx, cz = (37.0, 140.2) if is_upper else (36.0, 139.8)
    rx = 41.0 if is_upper else 38.0
    ry = 30.0 if is_upper else 28.0
    rz = 23.0 if is_upper else 18.0
    wall = 4.5

    nu = 44
    n_out = 12
    n_lip = 4
    n_in = 10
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
            # Round boxy highland-worm snout!
            snout_full = 1.0 + 0.08 * smoothstep(0.0, 1.0, np.cos(thetas)) * cp
            x = cx + np.cos(thetas) * cp * rx * snout_full
            y = np.sin(thetas) * cp * ry
            # Gentle fleshy wave along lip edge
            lip_wave = np.sin(thetas * 6.0) * 0.9 * (t ** 3) * smoothstep(-0.2, 0.7, np.cos(thetas))
            z = cz + sign * sp * rz + lip_wave
            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            # Lower jaw underside blends to beige near throat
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
            drop = math.sin(ang) * 2.2 * (-sign)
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
            # Soft ridged slimy pink palate!
            ridges = 0.7 * np.sin(x * 0.45) * (1.0 - t)
            z = cz + sign * sp * (rz - wall * 1.1) + ridges
            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            paint[iv] = P_MAW
            extra[iv] = 0.15 + 0.85 * t

    # Explicit pole caps so there are ZERO zero-radius pole pinholes!
    V_grid = verts.reshape(-1, 3)
    P_grid = paint.reshape(-1)
    E_grid = extra.reshape(-1)

    p_out = np.array([cx, 0.0, cz + sign * rz])
    p_in = np.array([cx, 0.0, cz + sign * (rz - wall * 1.1)])
    V = np.vstack([V_grid, p_out[None, :], p_in[None, :]])
    P = np.concatenate([P_grid, [P_MOSS if is_upper else P_MOSS, P_MAW]])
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

    # Outer pole fan
    for j in range(nu):
        jn = (j + 1) % nu
        if is_upper:
            tris.append([out_pole_id, j, jn])
        else:
            tris.append([out_pole_id, jn, j])
        tg.append(0)
    # Inner pole fan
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

    # Add subtle rounded fleshy pink gum-cushion / tooth-nubs inside lip rim
    for k in range(-3, 4):
        ang = k * 0.28
        tx = cx + math.cos(ang) * (rx - 4.8)
        ty = math.sin(ang) * (ry - 4.5)
        tz = cz + sign * 2.5
        add_ellipsoid(
            pb,
            (tx, ty, tz),
            (3.2, 3.0, 2.6),
            bone,
            P_MAW,
            nu=12,
            nv=8,
        )


def build_tongue_and_throat(pb):
    """Deep recessed pink gullet + fleshy curved pink tongue inside the lower jaw."""
    # Recessed deep inside the neck-mouth junction so it NEVER pokes out of the cheeks!
    add_ellipsoid(pb, (15.0, 0.0, 139.0), (11.0, 17.5, 13.5), "head", P_MAW, extra_fn=lambda l, V: np.full(len(V), 0.92), nu=16, nv=10)

    ns = 12
    s = np.linspace(0.0, 1.0, ns)
    centers = np.stack([
        24.0 + s * 36.0,
        np.zeros(ns),
        133.0 + np.sin(s * math.pi) * 2.5 - s * 1.5,
    ], 1)
    rx = 12.0 * (1.0 - 0.52 * (s ** 1.4))
    ry = 4.2 * (1.0 - 0.45 * (s ** 1.3))
    w_row = np.zeros(len(BONES), float)
    w_row[BONE_ID["tongue"]] = 1.0
    add_tube(pb, centers, rx, ry, [w_row] * ns, P_TONGUE, nu=16, up_hint=np.array([0.0, 0.0, 1.0]))


def build_rock_spikes_and_flowers(pb, s_vals, centers, tangs, rx, ry):
    """Exact jagged white rocky spikes + yellow wildflowers along the mossy green back!"""
    def eval_spine_frame(s_target):
        idx = int(np.clip(round(s_target * (len(s_vals) - 1)), 0, len(s_vals) - 1))
        c = centers[idx]
        t = tangs[idx]
        _, side, belly_dir = make_frame(t, np.array([1.0, 0.0, 0.0]))
        dorsal_dir = -belly_dir  # points outward from mossy green back!
        # Nearest spine bone
        bi = int(np.clip(round(s_target * (len(SPINE_BONES) - 1)), 0, len(SPINE_BONES) - 1))
        return c, t, side, dorsal_dir, SPINE_BONES[bi], rx[idx], ry[idx]

    # 1. Iconic LARGE jagged twin-peaked white horn on the crown of the upper jaw/head!
    add_spike(
        pb,
        base_pos=np.array([38.0, 0.0, 152.0]),
        tip_dir=np.array([-0.18, 0.0, 0.98]),
        length=35.0,
        radius_x=11.5,
        radius_y=10.0,
        bone="jaw_up",
        paint=P_SPIKE,
        curve_dir=np.array([-0.4, 0.0, 0.2]),
        curve_amt=5.5,
        nu=12,
    )
    # Secondary jagged sub-peak on the crown horn (exact silhouette of highland_worm.png!)
    add_spike(
        pb,
        base_pos=np.array([30.0, 0.0, 151.0]),
        tip_dir=np.array([-0.42, 0.0, 0.90]),
        length=22.5,
        radius_x=7.2,
        radius_y=6.4,
        bone="jaw_up",
        paint=P_SPIKE,
        nu=10,
    )

    # 2. Prominent dorsal white spikes descending down the mossy green spine!
    dorsal_spikes = [
        # (s, lateral_y_deg, length, rx, ry, tilt_along_t)
        (0.86,   0.0, 21.0, 7.6, 6.2, -0.25),
        (0.75,   0.0, 23.0, 8.2, 6.6, -0.35),
        (0.60,   0.0, 22.0, 8.0, 6.4, -0.40),
        (0.45,   0.0, 24.0, 8.6, 7.0, -0.45),
        (0.28,   0.0, 21.0, 7.8, 6.2, -0.40),
        (0.14,   0.0, 18.0, 6.8, 5.5, -0.35),
        # Flank/shoulder spikes on BOTH sides (matches the prominent side spikes in highland_worm.png!)
        (0.84,  52.0, 18.5, 6.5, 5.4, -0.20),
        (0.84, -52.0, 18.5, 6.5, 5.4, -0.20),
        (0.66,  45.0, 17.0, 6.2, 5.0, -0.30),
        (0.66, -45.0, 17.0, 6.2, 5.0, -0.30),
        (0.40,  48.0, 17.5, 6.4, 5.2, -0.35),
        (0.40, -48.0, 17.5, 6.4, 5.2, -0.35),
        (0.20,  50.0, 15.5, 5.8, 4.8, -0.30),
        (0.20, -50.0, 15.5, 5.8, 4.8, -0.30),
        # Cheek/throat-edge small white spikes right where green meets beige!
        (0.78,  88.0, 14.0, 5.4, 4.6,  0.15),
        (0.78, -88.0, 14.0, 5.4, 4.6,  0.15),
    ]
    for s_pos, lat_deg, length, srx, sry, tilt_t in dorsal_spikes:
        c, t, side, dorsal, bname, brx, bry = eval_spine_frame(s_pos)
        rad = math.radians(lat_deg)
        out_dir = dorsal * math.cos(rad) + side * math.sin(rad)
        surf_r = math.sqrt((bry * math.cos(rad)) ** 2 + (brx * math.sin(rad)) ** 2)
        base = c + out_dir * (surf_r - 10.5)
        tip_dir = out_dir + t * tilt_t
        add_spike(pb, base, tip_dir, length + 7.5, srx, sry, bname, P_SPIKE, curve_dir=-t, curve_amt=2.5, nu=10)

    # 3. Iconic BRIGHT YELLOW WILDFLOWERS sprouting on leafy green stalks from the mossy back!
    flower_spots = [
        (0.92,  14.0, 1.05),
        (0.92, -16.0, 0.95),
        (0.80,   6.0, 1.15),
        (0.66, -12.0, 1.05),
        (0.52,  18.0, 0.95),
        (0.35, -14.0, 0.90),
    ]
    for s_pos, lat_deg, fscale in flower_spots:
        c, t, side, dorsal, bname, brx, bry = eval_spine_frame(s_pos)
        rad = math.radians(lat_deg)
        out_dir = dorsal * math.cos(rad) + side * math.sin(rad)
        surf_r = math.sqrt((bry * math.cos(rad)) ** 2 + (brx * math.sin(rad)) ** 2)
        base = c + out_dir * (surf_r - 2.0)
        # Stalk bends gently upward toward world +Z
        stalk_dir = out_dir * 0.65 + np.array([0.0, 0.0, 0.75])
        stalk_dir /= np.linalg.norm(stalk_dir)
        ft, fside, fup = make_frame(stalk_dir)
        top = base + ft * (11.5 * fscale)

        w_row = np.zeros(len(BONES), float)
        w_row[BONE_ID[bname]] = 1.0
        # Green flower stem
        stalk_pts = np.stack([base, base + ft * (5.5 * fscale), top], 0)
        add_tube(pb, stalk_pts, 1.45 * fscale, 1.45 * fscale, [w_row] * 3, P_STEM, nu=8)

        # Two little basal green calyx leaves
        for lsign in (-1.0, 1.0):
            leaf_dir = ft * 0.35 + fside * (lsign * 0.90) + fup * 0.25
            add_spike(pb, base + ft * (3.5 * fscale), leaf_dir, 7.5 * fscale, 2.4 * fscale, 0.9 * fscale, bname, P_STEM, nu=6, ns=4)

        # Yellow blossom center disc
        add_ellipsoid(pb, top, (3.2 * fscale, 3.2 * fscale, 2.2 * fscale), bname, P_FLOWER_CENTER, nu=12, nv=8)

        # 7 vibrant yellow petals radiating around the center!
        n_petals = 7
        for pk in range(n_petals):
            pang = pk * (2.0 * math.pi / n_petals)
            pdir = fside * math.cos(pang) + fup * math.sin(pang)
            pperp = -fside * math.sin(pang) + fup * math.cos(pang)
            grid = np.zeros((5, 5, 3), float)
            for ir in range(5):
                u = ir / 4.0
                r_dist = (1.6 + u * 6.8) * fscale
                w_pet = math.sin(max(0.12, u) * math.pi) * 2.5 * fscale
                cup = (u * u) * 1.4 * fscale
                for ic in range(5):
                    v = (ic / 4.0) * 2.0 - 1.0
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
        fuzz1 = noise3(p, 5.5, 11)
        fuzz2 = noise3(p, 2.2, 29)
        fuzz3 = noise3(p, 1.1, 47)
        up_t = smoothstep(-0.35, 0.85, n[:, 2])
        col = mix(MOSS_DARK, MOSS_MID, 0.30 + 0.55 * up_t)
        # Lighter grassy moss patches on snout & top of head (exact match to highland_worm.png!)
        snout_glow = smoothstep(45.0, 74.0, p[:, 0]) * smoothstep(138.0, 160.0, p[:, 2])
        col = mix(col, MOSS_LIGHT, smoothstep(0.45, 0.82, fuzz1) * 0.58)
        col = mix(col, MOSS_SNOUT, snout_glow * (0.45 + 0.55 * fuzz2))
        col *= (0.86 + 0.24 * fuzz3)[:, None]
        h = 0.45 + fuzz1 * 0.22 + fuzz2 * 0.20 + fuzz3 * 0.14

    elif kind == P_BELLY:
        seg = np.clip(extra, 0.0, 1.0)
        crease = 1.0 - smoothstep(0.08, 0.34, seg)
        grain = noise3(p, 6.0, 61)
        col = mix(BELLY_SHADE, BELLY_CREAM, smoothstep(0.25, 0.85, seg) * 0.8 + grain * 0.2)
        col = mix(col, BELLY_LINE, crease * 0.82)
        h = 0.58 * (1.0 - crease * 0.65) + grain * 0.08

    elif kind == P_MAW:
        depth = np.clip(extra, 0.0, 1.0)
        wet = noise3(p, 3.8, 73)
        col = mix(MAW_PINK, MAW_DEEP, smoothstep(0.25, 0.95, depth))
        col *= (0.92 + 0.14 * wet)[:, None]
        h = 0.48 + wet * 0.16

    elif kind == P_TONGUE:
        t = np.clip(extra, 0.0, 1.0)
        wet = noise3(p, 3.0, 89)
        col = mix(TONGUE_LOW, TONGUE_HI, 0.35 + 0.45 * smoothstep(-0.2, 0.8, n[:, 2]) + 0.2 * t)
        h = 0.52 + wet * 0.14

    elif kind == P_SPIKE:
        t = np.clip(extra, 0.0, 1.0)
        rock = noise3(p, 3.2, 101)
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
    print("Sculpting Echidna Wars DX Highland Worm 3D Boss...")
    pb = PartBuilder(BONES)
    s_vals, centers, tangs, rx, ry = build_body(pb)
    build_jaw_shell(pb, is_upper=True)
    build_jaw_shell(pb, is_upper=False)
    build_tongue_and_throat(pb)
    build_rock_spikes_and_flowers(pb, s_vals, centers, tangs, rx, ry)
    V, T, W, P, E, N, G = pb.build()
    print(f"Highland Worm mesh: {len(V)} verts, {len(T)} tris, {len(BONES)} bones, {int(G.max()) + 1} UV groups")

    tri_paint = P[T[:, 0]]
    boost = np.ones(len(T))
    boost[np.isin(tri_paint, (P_FLOWER_PETAL, P_FLOWER_CENTER, P_SPIKE, P_MAW))] = 1.45
    UV, density = unwrap(V, T, G, boost)
    print(f"UV packed ({density:.2f} texels/unit)")

    albedo_img, normal_img = bake_textures(V, N, T, P, E, UV, paint_and_height, MOSS_MID, bump_strength=2.8)
    UV_norm = UV / TEX

    work = compile_model(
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
        illum_z=86.0,
    )

    # Render 3-panel verification sheet: (1) Classic closed-mouth side profile matching sprite,
    # (2) 3/4 roaring open-maw Canyon Crunch lunge, (3) Rear/dorsal view showing white spikes & yellow flowers!
    pose_closed = {
        "seg2": (4, 0, 0),
        "seg4": (6, 0, 0),
        "jaw_up": (0, 0, 0),
        "jaw_low": (0, 0, 0),
    }
    pose_roar = {
        "seg2": (-10, 0, 0),
        "seg3": (-8, 0, 0),
        "neck": (10, 0, 0),
        "jaw_up": (-34, 0, 0),
        "jaw_low": (42, 0, 0),
        "tongue": (14, 0, 0),
    }
    shots = [
        (pose_closed, -88, 6,  330, (12, 0, 86)),
        (pose_roar,   -38, 12, 340, (22, 0, 92)),
        (pose_closed, 145, 22, 330, (4,  0, 86)),
    ]
    out_preview = os.path.join(
        r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch",
        "preview_highland_worm.png",
    )
    render_sheet(BONES, V, N, W, T, UV_norm, albedo_img, shots, out_preview)
    print("Preview saved:", out_preview)


if __name__ == "__main__":
    main()
