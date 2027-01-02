"""Build the Echidna Wars DX Ouroboros Final Boss 3D model (COLOSSAL & SUPER LONG TAIL!):
  - Towering ~248u tall Lamia Queen (~1.72x scale!) facing +X
  - Slender pale-lavender upper torso clad in a regal SFW dark-amethyst & gold-trimmed
    queen's battle bodice with an infinity (∞) crest
  - Seamless transition into a VERY, VERY, VERY LONG (~1,020u!) coiling royal-purple
    serpent lower body winding in massive sinuous S-coils behind & around her —
    never cut off! — with wide pale-lilac belly scutes & ~24 glowing pale-gold /
    ice-blue infinity (∞) Ouroboros runes down BOTH flanks!
  - Articulated horned secondary serpent maw at the tail tip (actively tracks targets!)
  - Prominent faceted glowing Central Purple Crystal weak point (`crystal` bone!)
  - Pointed elfin ears, fierce glowing orange reptilian slit eyes (left eye veiled by bangs)
  - Long flowing 3-tone ombré hair: magenta-pink crown -> periwinkle-lavender -> blonde tips!
  - Dark-amethyst leafy Queen's Crown with twin sweeping plumes, curled antennae crests,
    and 3 glowing orange-amber forehead gems!
  - Iconic Magic Serpent Staff held in her left hand with giant glowing violet orb!

    python tools/echidna/build_ouroboros.py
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
    mix,
    noise3,
    render_sheet,
    smoothstep,
    unwrap,
)

# Paint IDs
(
    P_SKIN,
    P_HAIR,
    P_CROWN,
    P_GEM,
    P_ARMOR,
    P_GOLD,
    P_TAIL_DARK,
    P_TAIL_BELLY,
    P_TAIL_MAW,
    P_FANG,
    P_STAFF_SHAFT,
    P_STAFF_COIL,
    P_ORB,
    P_CRYSTAL,
) = range(14)

# Upper-body scale factor (makes her ~248u tall — true towering Final Boss Lamia Queen!)
U = 1.72

# Skeleton: towering ~248u Lamia Queen + VERY LONG ~1,020u 10-segment sweeping serpentine tail!
BONES = [
    ("root",         None,           (   0.0,    0.0,    0.0)),
    ("coil_base",    "root",         (   0.0,    0.0,   28.0)),
    ("waist",        "coil_base",    (   4.0 * U, 0.0,  64.0 * U)),
    ("torso",        "waist",        (   6.0 * U, 0.0,  86.0 * U)),
    ("head",         "torso",        (   7.5 * U, 0.0, 114.0 * U)),
    ("arm_R",        "torso",        (   6.0 * U, -11.5 * U, 104.0 * U)),
    ("forearm_R",    "arm_R",        (   7.0 * U, -13.5 * U,  88.0 * U)),
    ("arm_L",        "torso",        (   6.5 * U,  11.5 * U, 104.0 * U)),
    ("forearm_L",    "arm_L",        (  12.0 * U,  14.5 * U,  90.0 * U)),
    ("staff",        "forearm_L",    (  22.0 * U,  16.5 * U,  92.0 * U)),
    # Central Purple Crystal weak point hovering just in front of her coils!
    ("crystal",      "coil_base",    (  42.0,    0.0,   76.0)),
    # VERY, VERY, VERY LONG articulated serpentine tail (10 segments -> ~1,120u total sinuous S-coil length!)
    ("tail1",        "coil_base",    ( -52.0,    0.0,   26.0)),
    ("tail2",        "tail1",        (-132.0,  -56.0,   24.0)),
    ("tail3",        "tail2",        (-228.0,  -92.0,   24.0)),
    ("tail4",        "tail3",        (-332.0,  -38.0,   24.0)),
    ("tail5",        "tail4",        (-395.0,   58.0,   24.0)),
    ("tail6",        "tail5",        (-344.0,  154.0,   24.0)),
    ("tail7",        "tail6",        (-236.0,  176.0,   24.0)),
    ("tail8",        "tail7",        (-142.0,  136.0,   38.0)),
    ("tail9",        "tail8",        ( -84.0,  100.0,   76.0)),
    ("tail10",       "tail9",        ( -48.0,   84.0,  118.0)),
    ("tail_head",    "tail10",       ( -24.0,   80.0,  142.0)),
    ("tail_jaw_up",  "tail_head",    ( -24.0,   80.0,  145.0)),
    ("tail_jaw_low", "tail_head",    ( -24.0,   80.0,  139.0)),
]
BID = {n: i for i, (n, _, _) in enumerate(BONES)}

# ------------------------------------------------------------------ Palette (100% faithful to ouroboros.png!)
SKIN_LIGHT  = np.array([248.0, 240.0, 250.0])
SKIN_SHADE  = np.array([212.0, 194.0, 224.0])

HAIR_PINK   = np.array([204.0,  86.0, 186.0])
HAIR_LAV    = np.array([178.0, 156.0, 236.0])
HAIR_BLONDE = np.array([232.0, 226.0, 122.0])

CROWN_DARK  = np.array([58.0,   38.0,  86.0])
CROWN_MID   = np.array([112.0,  86.0, 152.0])

GEM_CORE    = np.array([255.0, 148.0,  22.0])
GEM_EDGE    = np.array([214.0,  68.0,   8.0])

ARMOR_DARK  = np.array([52.0,   20.0,  88.0])
ARMOR_MID   = np.array([88.0,   38.0, 142.0])
GOLD_HI     = np.array([244.0, 212.0, 126.0])
GOLD_DARK   = np.array([164.0, 126.0,  58.0])

TAIL_DEEP   = np.array([62.0,   20.0, 108.0])
TAIL_MID    = np.array([96.0,   36.0, 154.0])
RUNE_GLOW   = np.array([214.0, 228.0, 196.0])
RUNE_HALO   = np.array([144.0, 156.0, 238.0])

SCUTE_LIGHT = np.array([196.0, 168.0, 226.0])
SCUTE_MID   = np.array([154.0, 124.0, 192.0])
SCUTE_LINE  = np.array([92.0,   64.0, 136.0])

MAW_MAG     = np.array([216.0,  56.0, 144.0])
MAW_DEEP    = np.array([96.0,   14.0,  68.0])
FANG_WHITE  = np.array([250.0, 246.0, 255.0])

SHAFT_CRIM  = np.array([162.0,  64.0, 128.0])
COIL_SILVER = np.array([172.0, 160.0, 218.0])
ORB_CORE    = np.array([232.0, 132.0, 255.0])
ORB_MID     = np.array([138.0,  34.0, 246.0])
ORB_DEEP    = np.array([68.0,   12.0, 166.0])

CRYS_CORE   = np.array([246.0, 162.0, 255.0])
CRYS_MID    = np.array([162.0,  46.0, 252.0])
CRYS_DEEP   = np.array([86.0,   14.0, 178.0])


def _sample_catmull(pts, s):
    n = len(pts) - 1
    u = np.clip(s, 0.0, 1.0) * n
    i = np.minimum(np.floor(u).astype(int), n - 1)
    t = u - i
    p0 = pts[np.maximum(i - 1, 0)]
    p1 = pts[i]
    p2 = pts[np.minimum(i + 1, n)]
    p3 = pts[np.minimum(i + 2, n)]
    return 0.5 * (
        (2 * p1)
        + (-p0 + p2) * t[:, None]
        + (2 * p0 - 5 * p1 + 4 * p2 - p3) * (t * t)[:, None]
        + (-p0 + 3 * p1 - 3 * p2 + p3) * (t * t * t)[:, None]
    )


def build_serpent_body_and_tail(pb):
    """Colossal rising & VERY, VERY LONG ~1,020u sweeping serpentine body ending in horned tail maw!"""
    # Pure XZ transition from vertical column to horizontal floor (y=0 through tail1!) so parallel transport
    # locks belly scutes strictly DOWNWARD (0,0,-1) around every horizontal S-coil with ZERO roll twist!
    ctrl = np.array([
        [   4.0 * U,   0.0,  68.0 * U],  # Waist junction (z ~ 117)
        [   2.0 * U,   0.0,  46.0 * U],  # Upper rising column (z ~ 79)
        [   0.0,       0.0,  34.0],      # Coil base grounding (y=0!)
        [ -52.0,       0.0,  24.0],      # tail1: straight back first -> locks belly flat on ground!
        [-132.0,     -56.0,  24.0],      # tail2: graceful right-rear sweep
        [-228.0,     -92.0,  24.0],      # tail3: wide majestic right arc
        [-332.0,     -38.0,  24.0],      # tail4: sweeping deep behind
        [-395.0,      58.0,  24.0],      # tail5: farthest sweeping rear bend!
        [-344.0,     154.0,  24.0],      # tail6: outer left loop
        [-236.0,     176.0,  24.0],      # tail7: sweeping forward along left flank
        [-142.0,     136.0,  38.0],      # tail8: rising coil
        [ -84.0,     100.0,  76.0],      # tail9: rearing serpent neck
        [ -48.0,      84.0, 118.0],      # tail10: arching high
        [ -26.0,      80.0, 142.0],      # tail_head base
    ], float)

    # Arc-length parameterization so scutes, infinity runes, and bone weights stay evenly spaced!
    dense_u = np.linspace(0.0, 1.0, 1400)
    dense_p = _sample_catmull(ctrl, dense_u)
    seg_len = np.linalg.norm(np.diff(dense_p, axis=0), axis=1)
    cum = np.concatenate([[0.0], np.cumsum(seg_len)])
    total_len = cum[-1]
    cum_norm = cum / max(total_len, 1e-9)
    print(f"Ouroboros serpent tail arc length: {total_len:.1f} Source units")

    ns = 128
    s_vals = np.linspace(0.0, 1.0, ns)
    centers = np.stack([np.interp(s_vals, cum_norm, dense_p[:, k]) for k in range(3)], axis=1)

    # Thick voluptuous serpent torso at base (~31u radius!), sustaining full massive length and tapering cleanly into tail-head!
    waist_flare = smoothstep(0.0, 0.08, s_vals)
    mid_body = 1.0 - 0.36 * smoothstep(0.18, 0.88, s_vals)
    tip_taper = 1.0 - 0.25 * smoothstep(0.84, 1.0, s_vals)
    rx = (16.5 + 14.5 * waist_flare) * mid_body * tip_taper
    ry = (14.5 + 12.5 * waist_flare) * mid_body * tip_taper

    tail_bones = [
        "waist", "coil_base",
        "tail1", "tail2", "tail3", "tail4", "tail5",
        "tail6", "tail7", "tail8", "tail9", "tail10",
        "tail_head",
    ]
    joint_pos = {n: np.array(j, float) for n, _, j in BONES}
    bone_s = np.array([
        s_vals[int(np.argmin(np.linalg.norm(centers - joint_pos[b][None, :], axis=1)))]
        for b in tail_bones
    ], float)

    w_rings = np.zeros((ns, len(BONES)), float)
    sigma = 0.082
    for k, bname in enumerate(tail_bones):
        w_rings[:, BID[bname]] = np.exp(-0.5 * ((s_vals - bone_s[k]) / sigma) ** 2)
    w_rings /= np.maximum(w_rings.sum(axis=1, keepdims=True), 1e-9)

    n_scutes = 86.0

    def tail_profile(s_t, thetas, rad_side, rad_up):
        scute_mask = smoothstep(0.18, 0.62, np.sin(thetas))
        scute_bulge = 1.0 + scute_mask * (0.06 * (np.abs(np.sin(s_t * n_scutes * math.pi)) ** 0.5))
        return rad_side, rad_up * scute_bulge

    def tail_paint(V, S, TH):
        is_belly = np.sin(TH) > 0.28
        return np.where(is_belly, P_TAIL_BELLY, P_TAIL_DARK)

    add_tube(
        pb,
        centers,
        rx,
        ry,
        w_rings,
        tail_paint,
        extra_fn=lambda V, S, TH: S,
        nu=28,
        cap_start=True,
        cap_end=True,
        up_hint=np.array([1.0, 0.0, 0.0]),
        profile_fn=tail_profile,
    )

    # ---- Secondary Articulated Horned Serpent Maw at the Tail Tip! (Scaled ~1.65x, facing +X!)
    th = np.array([-24.0, 80.0, 142.0])
    ts = 1.65
    for is_up, bname in ((True, "tail_jaw_up"), (False, "tail_jaw_low")):
        sgn = 1.0 if is_up else -1.0
        jc = th + np.array([9.5 * ts, 0.0, sgn * 2.2 * ts])
        add_ellipsoid(
            pb,
            jc,
            (11.5 * ts, 7.8 * ts, (4.8 if is_up else 3.8) * ts),
            bname,
            P_TAIL_DARK,
            extra_fn=lambda l, V: np.full(len(V), 0.98),
            nu=16,
            nv=9,
        )
        add_ellipsoid(
            pb,
            jc + np.array([1.0 * ts, 0.0, -sgn * 2.6 * ts]),
            (9.0 * ts, 5.8 * ts, 2.2 * ts),
            bname,
            P_TAIL_MAW,
            nu=12,
            nv=7,
        )
        for sy in (-1.0, 1.0):
            add_spike(
                pb,
                jc + np.array([7.0 * ts, sy * 3.8 * ts, -sgn * 1.4 * ts]),
                np.array([0.25, 0.0, -sgn * 0.96]),
                4.2 * ts,
                1.1 * ts,
                1.0 * ts,
                bname,
                P_FANG,
                nu=7,
                ns=4,
            )
    for sy in (-1.0, 1.0):
        add_ellipsoid(pb, th + np.array([9.5 * ts, sy * 5.8 * ts, 4.2 * ts]), (2.2 * ts, 1.6 * ts, 1.4 * ts), "tail_jaw_up", P_GEM, nu=9, nv=7)
        add_spike(pb, th + np.array([1.5 * ts, sy * 5.2 * ts, 5.8 * ts]), np.array([-0.55, sy * 0.45, 0.70]), 11.0 * ts, 2.2 * ts, 1.8 * ts, "tail_jaw_up", P_CROWN, nu=8, ns=5)

    # ---- Iconic Central Purple Weak-Point Crystal floating in front of her coils (`crystal` bone!)
    cc = np.array([42.0, 0.0, 76.0])
    # Main faceted diamond-prism crystal spire (top & bottom faceted points!)
    add_spike(pb, cc + np.array([0.0, 0.0, -2.0]), np.array([0.0, 0.0,  1.0]), 26.0, 12.5, 11.0, "crystal", P_CRYSTAL, nu=6, ns=4)
    add_spike(pb, cc + np.array([0.0, 0.0,  2.0]), np.array([0.0, 0.0, -1.0]), 24.0, 12.5, 11.0, "crystal", P_CRYSTAL, nu=6, ns=4)
    # Four angled satellite crystal shards orbiting the central core!
    for sy in (-1.0, 1.0):
        add_spike(pb, cc + np.array([0.0, sy * 9.0, -4.0]), np.array([0.12, sy * 0.38,  0.92]), 18.0, 5.8, 5.0, "crystal", P_CRYSTAL, nu=6, ns=4)
        add_spike(pb, cc + np.array([0.0, sy * 9.0,  2.0]), np.array([0.12, sy * 0.38, -0.92]), 14.0, 5.2, 4.6, "crystal", P_CRYSTAL, nu=6, ns=4)
    # Golden filigree collar hugging the crystal core!
    ring_pts = []
    for k in range(13):
        ang = k * (2.0 * math.pi / 12.0)
        ring_pts.append(cc + np.array([math.cos(ang) * 14.5, math.sin(ang) * 14.5, math.sin(ang * 2.0) * 3.0]))
    wcr = np.zeros((13, len(BONES)), float)
    wcr[:, BID["crystal"]] = 1.0
    add_tube(pb, ring_pts, 1.8, 1.8, wcr, P_GOLD, nu=8, cap_start=False, cap_end=False)
    return cc


def build_upper_body_and_head(pb):
    """Colossal (~1.72x!) slender pale-lavender upper torso, SFW Amethyst Queen bodice, head, hair & staff!"""
    torso_pts = np.array([
        [ 4.2, 0.0,  65.0],
        [ 5.2, 0.0,  74.0],
        [ 6.0, 0.0,  84.0],
        [ 6.6, 0.0,  94.0],
        [ 6.8, 0.0, 102.0],
        [ 6.8, 0.0, 107.5],
    ]) * U
    t_rx = np.array([10.4, 8.2, 7.6, 10.2, 10.6, 8.2]) * U
    t_ry = np.array([ 9.2, 7.2, 6.8,  8.8,  7.8, 6.0]) * U
    w_t = np.zeros((6, len(BONES)), float)
    w_t[0, BID["waist"]] = 0.85
    w_t[0, BID["torso"]] = 0.15
    w_t[1, BID["waist"]] = 0.45
    w_t[1, BID["torso"]] = 0.55
    w_t[2:, BID["torso"]] = 1.0

    def torso_paint(V, S, TH):
        return np.where(S > 0.82, P_SKIN, np.where(S < 0.07, P_TAIL_DARK, P_ARMOR))

    add_tube(pb, torso_pts, t_rx, t_ry, w_t, torso_paint, nu=24, up_hint=np.array([1.0, 0.0, 0.0]))

    # Sculpted golden-amethyst queen collar, shoulder pauldrons & chest gem!
    add_ellipsoid(pb, (15.0 * U, 0.0, 96.5 * U), (2.2 * U, 3.0 * U, 2.8 * U), "torso", P_GEM, nu=10, nv=7)
    for sy in (-1.0, 1.0):
        add_ellipsoid(pb, (7.0 * U, sy * 10.6 * U, 105.0 * U), (4.6 * U, 4.8 * U, 3.2 * U), "torso", P_ARMOR, nu=12, nv=9)
        add_spike(pb, np.array([6.5, sy * 12.2, 106.0]) * U, np.array([-0.25, sy * 0.85, 0.45]), 7.5 * U, 2.4 * U, 1.4 * U, "torso", P_GOLD, nu=8, ns=4)

    # Graceful slender neck
    add_ellipsoid(pb, (7.2 * U, 0.0, 111.0 * U), (3.4 * U, 3.4 * U, 4.8 * U), "torso", P_SKIN, nu=14, nv=9)

    # ---- Head & Pointed Elfin Ears
    hc = np.array([8.4, 0.0, 120.5]) * U

    def head_deform(loc):
        out = loc.copy()
        chin = smoothstep(0.0, -8.2 * U, loc[:, 2])
        out[:, 1] *= (1.0 - 0.36 * chin)
        out[:, 0] += chin * (1.4 * U)
        return out

    add_ellipsoid(pb, hc, (7.6 * U, 7.3 * U, 8.2 * U), "head", P_SKIN, nu=26, nv=16, deform_fn=head_deform)
    for sy in (-1.0, 1.0):
        add_spike(pb, hc + np.array([0.2, sy * 6.4, -0.6]) * U, np.array([-0.22, sy * 0.96, 0.16]), 6.8 * U, 2.0 * U, 1.2 * U, "head", P_SKIN, nu=8, ns=4)

    # ---- Iconic 3-Tone Ombré Flowing Hair (Magenta-Pink -> Periwinkle-Lavender -> Blonde Tips!)
    add_ellipsoid(pb, hc + np.array([-0.8, 0.0, 1.4]) * U, (8.2 * U, 8.2 * U, 8.0 * U), "head", P_HAIR, nu=22, nv=14)

    bang_specs = [
        (-4.8,  7.5, 2.3),
        (-2.2,  6.2, 2.2),
        ( 0.6,  8.6, 2.6),
        ( 3.2, 11.2, 3.0),
        ( 5.4,  9.5, 2.4),
    ]
    for by, blen, bw in bang_specs:
        grid = np.zeros((6, 5, 3), float)
        for ir in range(6):
            u = ir / 5.0
            for ic in range(5):
                v = (ic / 4.0) * 2.0 - 1.0
                wh = bw * (1.0 - 0.75 * (u ** 1.4))
                ang_y = (by + v * wh) / 8.5
                grid[ir, ic] = [
                    hc[0] + math.cos(ang_y) * (8.2 + 0.6 * math.sin(u * math.pi)) * U,
                    (by + v * wh) * U,
                    hc[2] + (7.2 - u * blen) * U,
                ]
        add_thin_plate(pb, grid, 1.25 * U, "head", P_HAIR)

    for sy in (-1.0, 1.0):
        add_spike(
            pb,
            hc + np.array([2.2, sy * 7.2, 3.0]) * U,
            np.array([0.08, sy * 0.22, -0.97]),
            24.0 * U,
            2.8 * U,
            2.2 * U,
            "head",
            P_HAIR,
            curve_dir=np.array([-0.2, sy * 0.6, 0.0]),
            curve_amt=3.5 * U,
            nu=9,
        )
        for oy, ox, hlen in [(7.5, -2.5, 38.0), (4.5, -5.5, 42.0)]:
            add_spike(
                pb,
                hc + np.array([ox, sy * oy, 4.2]) * U,
                np.array([-0.22, sy * 0.28, -0.93]),
                hlen * U,
                4.2 * U,
                3.0 * U,
                "head",
                P_HAIR,
                curve_dir=np.array([-0.55, sy * 0.55, 0.0]),
                curve_amt=7.5 * U,
                nu=9,
            )
    add_spike(
        pb,
        hc + np.array([-6.4, 0.0, 4.5]) * U,
        np.array([-0.26, 0.0, -0.96]),
        44.0 * U,
        7.5 * U,
        3.8 * U,
        "head",
        P_HAIR,
        curve_dir=np.array([-0.7, 0.0, 0.0]),
        curve_amt=8.5 * U,
        nu=10,
    )

    # ---- Royal Dark-Purple Leafy Queen Crown with 3 Glowing Orange Gems & Twin Plumes!
    crown_c = hc + np.array([1.2, 0.0, 7.6]) * U
    arc_pts = []
    for k in range(13):
        ang = -math.pi * 0.62 + k * (math.pi * 1.24 / 12.0)
        arc_pts.append(crown_c + np.array([math.cos(ang) * 7.6, math.sin(ang) * 7.8, -1.2 * math.cos(ang)]) * U)
    wc = np.zeros((13, len(BONES)), float)
    wc[:, BID["head"]] = 1.0
    add_tube(pb, arc_pts, 1.1 * U, 1.3 * U, wc, P_CROWN, nu=9)

    gem_base = hc + np.array([8.8, 0.0, 6.4]) * U
    add_ellipsoid(pb, gem_base + np.array([0.4,  0.0,  1.2]) * U, (1.3 * U, 1.1 * U, 1.5 * U), "head", P_GEM, nu=9, nv=7)
    add_ellipsoid(pb, gem_base + np.array([0.1,  1.7, -0.2]) * U, (1.1 * U, 1.0 * U, 1.2 * U), "head", P_GEM, nu=9, nv=7)
    add_ellipsoid(pb, gem_base + np.array([0.1, -1.7, -0.2]) * U, (1.1 * U, 1.0 * U, 1.2 * U), "head", P_GEM, nu=9, nv=7)

    for sy in (-1.0, 1.0):
        root_p = hc + np.array([1.2, sy * 5.2, 7.8]) * U
        grid = np.zeros((6, 4, 3), float)
        for ir in range(6):
            u = ir / 5.0
            span = u * 16.5 * U
            width = 3.8 * U * math.sin(max(0.12, u) * math.pi * 0.92)
            for ic in range(4):
                v = (ic / 3.0) * 2.0 - 1.0
                grid[ir, ic] = root_p + np.array([
                    -span * 0.18 + v * width * 0.45,
                    sy * (span * 0.78),
                    span * 0.68 + v * width * 0.85,
                ])
        add_thin_plate(pb, grid, 1.1 * U, "head", P_CROWN)

        cpts = np.array([
            hc + np.array([6.5, sy * 1.2,  8.2]) * U,
            hc + np.array([6.8, sy * 2.4, 13.8]) * U,
            hc + np.array([5.5, sy * 4.2, 17.8]) * U,
        ])
        wcr = np.zeros((3, len(BONES)), float)
        wcr[:, BID["head"]] = 1.0
        add_tube(pb, cpts, [0.75 * U, 0.55 * U, 0.35 * U], [0.75 * U, 0.55 * U, 0.35 * U], wcr, P_CROWN, nu=7)

    # ---- Arms + Iconic Magic Serpent Staff in Left Hand!
    ra_pts = np.array([[6.0, -11.5, 104.0], [6.5, -13.2, 96.0], [7.0, -13.5, 88.0]]) * U
    wra = np.zeros((3, len(BONES)), float)
    wra[:, BID["arm_R"]] = 1.0
    add_tube(pb, ra_pts, [2.8 * U, 2.5 * U, 2.3 * U], [2.8 * U, 2.5 * U, 2.3 * U], wra, P_SKIN, nu=12)
    rf_pts = np.array([[7.0, -13.5, 88.0], [8.8, -12.6, 79.0], [10.4, -11.0, 72.0]]) * U
    wrf = np.zeros((3, len(BONES)), float)
    wrf[:, BID["forearm_R"]] = 1.0
    add_tube(pb, rf_pts, [2.3 * U, 2.0 * U, 1.8 * U], [2.3 * U, 2.0 * U, 1.8 * U], wrf, P_SKIN, nu=12)
    add_ellipsoid(pb, (11.0 * U, -10.5 * U, 70.2 * U), (2.2 * U, 1.8 * U, 2.5 * U), "forearm_R", P_SKIN, nu=9, nv=7)

    la_pts = np.array([[6.5, 11.5, 104.0], [9.2, 13.8, 97.0], [12.0, 14.5, 90.0]]) * U
    wla = np.zeros((3, len(BONES)), float)
    wla[:, BID["arm_L"]] = 1.0
    add_tube(pb, la_pts, [2.8 * U, 2.5 * U, 2.3 * U], [2.8 * U, 2.5 * U, 2.3 * U], wla, P_SKIN, nu=12)
    lf_pts = np.array([[12.0, 14.5, 90.0], [17.5, 15.8, 91.0], [22.0, 16.5, 92.5]]) * U
    wlf = np.zeros((3, len(BONES)), float)
    wlf[:, BID["forearm_L"]] = 1.0
    add_tube(pb, lf_pts, [2.3 * U, 2.0 * U, 1.9 * U], [2.3 * U, 2.0 * U, 1.9 * U], wlf, P_SKIN, nu=12)
    add_ellipsoid(pb, (22.6 * U, 16.6 * U, 92.6 * U), (2.4 * U, 2.2 * U, 2.2 * U), "forearm_L", P_SKIN, nu=9, nv=7)

    st_x, st_y = 22.8 * U, 16.8 * U
    sh_pts = np.array([
        [st_x, st_y,  52.0 * U],
        [st_x, st_y,  78.0 * U],
        [st_x, st_y, 106.0 * U],
    ])
    wst = np.zeros((3, len(BONES)), float)
    wst[:, BID["staff"]] = 1.0
    add_tube(pb, sh_pts, [0.9 * U, 1.45 * U, 2.0 * U], [0.9 * U, 1.45 * U, 2.0 * U], wst, P_STAFF_SHAFT, nu=10)

    orb_c = np.array([st_x, st_y, 113.5 * U])
    add_ellipsoid(pb, orb_c, (9.4 * U, 9.4 * U, 9.8 * U), "staff", P_ORB, nu=20, nv=14)

    for phase in (0.0, math.pi):
        nc = 32
        sc = np.linspace(0.0, 1.0, nc)
        z_c = (58.0 + sc * 59.0) * U
        rad_c = np.where(z_c < 103.0 * U, (3.2 + 1.1 * np.sin(sc * 9.0)) * U, (3.2 + 7.4 * smoothstep(102.0 * U, 114.0 * U, z_c)) * U)
        ang_c = phase + sc * (math.pi * 4.4)
        cpts = np.stack([
            st_x + np.cos(ang_c) * rad_c,
            st_y + np.sin(ang_c) * rad_c,
            z_c,
        ], 1)
        wco = np.zeros((nc, len(BONES)), float)
        wco[:, BID["staff"]] = 1.0
        add_tube(pb, cpts, (1.15 - 0.35 * sc) * U, (1.15 - 0.35 * sc) * U, wco, P_STAFF_COIL, nu=8)

    return hc, orb_c


def make_paint_fn(hc, orb_c, crys_c):
    def paint_and_height(kind, p, n, extra):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)

        if kind == P_SKIN:
            up_t = smoothstep(-0.35, 0.75, n[:, 2])
            col = mix(SKIN_SHADE, SKIN_LIGHT, 0.35 + 0.65 * up_t)
            h = 0.50 + noise3(p, 7.0, 7) * 0.03

            if len(p):
                front = p[:, 0] > (hc[0] + 2.5 * U)
                ez = hc[2] - 0.6 * U
                for sy in (-1.0, 1.0):
                    ey = sy * 3.1 * U
                    dy = (p[:, 1] - ey) / (1.85 * U)
                    dz = (p[:, 2] - ez) / (1.35 * U)
                    d = np.sqrt(dy * dy + dz * dz)
                    eye_m = (1.0 - smoothstep(0.84, 1.04, d)) * front
                    di = np.sqrt(((p[:, 1] - ey) / (1.15 * U)) ** 2 + ((p[:, 2] - ez) / (1.05 * U)) ** 2)
                    iris_m = (1.0 - smoothstep(0.75, 1.0, di)) * eye_m
                    slit = (np.abs(p[:, 1] - ey) < 0.28 * U) & (np.abs(p[:, 2] - ez) < 0.85 * U)
                    slit_m = slit.astype(float) * iris_m
                    col = mix(col, np.array([46.0, 18.0, 62.0]), eye_m)
                    col = mix(col, np.array([255.0, 250.0, 255.0]), eye_m * (1.0 - iris_m) * 0.82)
                    col = mix(col, np.array([255.0, 118.0, 14.0]), iris_m)
                    col = mix(col, np.array([255.0, 212.0, 56.0]), iris_m * smoothstep(-0.8 * U, 0.8 * U, (p[:, 2] - ez)) * 0.5)
                    col = mix(col, np.array([32.0, 6.0, 24.0]), slit_m)
                dm = np.sqrt((p[:, 1] / (1.8 * U)) ** 2 + ((p[:, 2] - (hc[2] - 4.4 * U)) / (0.55 * U)) ** 2)
                col = mix(col, np.array([178.0, 96.0, 146.0]), (1.0 - smoothstep(0.75, 1.0, dm)) * front * 0.8)

        elif kind == P_HAIR:
            z = p[:, 2]
            strands = np.sin((p[:, 1] * 1.4 + p[:, 0] * 0.9) / U + noise3(p, 5.2, 19) * 2.5) * 0.5 + 0.5
            t_pink = smoothstep(118.0 * U, 127.0 * U, z)
            t_blonde = 1.0 - smoothstep(88.0 * U, 104.0 * U, z)
            col = mix(HAIR_LAV, HAIR_PINK, t_pink)
            col = mix(col, HAIR_BLONDE, t_blonde)
            col *= (0.86 + 0.22 * strands)[:, None]
            h = 0.48 + strands * 0.16

        elif kind == P_CROWN:
            vein = noise3(p, 4.5, 29)
            col = mix(CROWN_DARK, CROWN_MID, 0.30 + 0.55 * smoothstep(-0.3, 0.8, n[:, 2]) + 0.15 * vein)
            h = 0.56 + vein * 0.14

        elif kind == P_GEM:
            glow = smoothstep(-0.2, 0.9, n[:, 0] * 0.6 + n[:, 2] * 0.6)
            col = mix(GEM_EDGE, GEM_CORE, 0.35 + 0.65 * glow)
            h = 0.68

        elif kind == P_ARMOR:
            up_t = smoothstep(-0.3, 0.85, n[:, 2])
            col = mix(ARMOR_DARK, ARMOR_MID, 0.35 + 0.55 * up_t)
            rim_top = smoothstep(99.5 * U, 102.0 * U, p[:, 2])
            rim_bot = 1.0 - smoothstep(69.5 * U, 72.5 * U, p[:, 2])
            trim = np.maximum(rim_top, rim_bot)
            cx_m = smoothstep(4.0 * U, 12.0 * U, p[:, 0]) * (1.0 - smoothstep(1.2 * U, 2.6 * U, np.abs(p[:, 1])))
            col = mix(col, GOLD_HI, np.clip(trim * 0.92 + cx_m * 0.55, 0.0, 1.0))
            h = 0.55 + trim * 0.15

        elif kind == P_GOLD:
            col = mix(GOLD_DARK, GOLD_HI, smoothstep(-0.3, 0.8, n[:, 2]))
            h = 0.64

        elif kind == P_TAIL_DARK:
            # Deep royal-purple serpent scales + ~24 GLOWING INFINITY (∞) RUNES all along the 1,020u tail!
            s = np.clip(extra, 0.0, 1.0)
            scales = np.sin(s * 680.0 + (p[:, 1] + p[:, 0]) * 0.36) * np.sin(s * 680.0 - (p[:, 1] - p[:, 0]) * 0.36) * 0.5 + 0.5
            up_t = smoothstep(-0.35, 0.85, n[:, 2])
            col = mix(TAIL_DEEP, TAIL_MID, 0.25 + 0.55 * up_t + 0.20 * scales)

            # Orientation-independent flank mask so runes shine cleanly centered along ALL S-coil bends!
            horiz = np.hypot(n[:, 0], n[:, 1])
            flank_mask = smoothstep(0.55, 0.90, horiz) * smoothstep(0.02, 0.06, s) * (1.0 - smoothstep(0.93, 0.97, s))
            if len(p):
                cyc = (s * 24.0) % 1.0
                v_lat = n[:, 2] - 0.16
                d1 = np.abs(np.sqrt(((cyc - 0.34) / 0.16) ** 2 + (v_lat / 0.28) ** 2) - 0.72)
                d2 = np.abs(np.sqrt(((cyc - 0.64) / 0.16) ** 2 + (v_lat / 0.28) ** 2) - 0.72)
                ring_d = np.minimum(d1, d2)
                dot_d = np.sqrt(((cyc - 0.08) / 0.08) ** 2 + (v_lat / 0.15) ** 2)
                rune_core = np.maximum(1.0 - smoothstep(0.10, 0.28, ring_d), 1.0 - smoothstep(0.55, 1.0, dot_d)) * flank_mask
                rune_halo = (1.0 - smoothstep(0.22, 0.56, ring_d)) * flank_mask
                col = mix(col, RUNE_HALO, rune_halo * 0.62)
                col = mix(col, RUNE_GLOW, rune_core * 0.96)
            h = 0.50 + scales * 0.14 + flank_mask * 0.05

        elif kind == P_TAIL_BELLY:
            s = np.clip(extra, 0.0, 1.0)
            seg = np.abs(np.sin(s * 86.0 * math.pi)) ** 0.55
            crease = 1.0 - smoothstep(0.08, 0.30, seg)
            col = mix(SCUTE_MID, SCUTE_LIGHT, smoothstep(0.25, 0.88, seg))
            col = mix(col, SCUTE_LINE, crease * 0.85)
            h = 0.58 * (1.0 - crease * 0.60)

        elif kind == P_TAIL_MAW:
            col = mix(MAW_DEEP, MAW_MAG, smoothstep(-0.3, 0.8, n[:, 0]))
            h = 0.48

        elif kind == P_FANG:
            col = FANG_WHITE
            h = 0.65

        elif kind == P_STAFF_SHAFT:
            col = mix(SHAFT_CRIM * 0.7, SHAFT_CRIM * 1.15, smoothstep(-0.3, 0.8, n[:, 0]))
            h = 0.54

        elif kind == P_STAFF_COIL:
            col = mix(COIL_SILVER * 0.72, COIL_SILVER * 1.15, smoothstep(-0.3, 0.8, n[:, 2]))
            h = 0.60

        elif kind == P_ORB:
            rel = (p - orb_c) / U
            d_hi = np.linalg.norm(rel - np.array([4.5, -2.0, 3.8]), axis=1)
            core = 1.0 - smoothstep(1.5, 6.2, d_hi)
            swirl = np.sin(rel[:, 2] * 0.55 + np.arctan2(rel[:, 1], rel[:, 0]) * 2.0) * 0.5 + 0.5
            col = mix(ORB_DEEP, ORB_MID, 0.35 + 0.65 * swirl)
            col = mix(col, ORB_CORE, np.clip(core * 0.92 + smoothstep(0.75, 0.98, swirl) * 0.45, 0.0, 1.0))
            h = 0.62 + swirl * 0.10

        elif kind == P_CRYSTAL:
            rel = p - crys_c
            facet = smoothstep(-0.3, 0.85, n[:, 0] * 0.55 + n[:, 2] * 0.65)
            core = 1.0 - smoothstep(2.0, 18.0, np.linalg.norm(rel, axis=1))
            col = mix(CRYS_DEEP, CRYS_MID, 0.30 + 0.70 * facet)
            col = mix(col, CRYS_CORE, np.clip(core * 0.75 + smoothstep(0.72, 0.98, facet) * 0.55, 0.0, 1.0))
            h = 0.72 + facet * 0.15

        return col, h

    return paint_and_height


def main():
    print("Sculpting COLOSSAL & SUPER-LONG-TAILED Echidna Wars DX Ouroboros Final Boss...")
    pb = PartBuilder(BONES)
    crys_c = build_serpent_body_and_tail(pb)
    hc, orb_c = build_upper_body_and_head(pb)
    V, T, W, P, E, N, G = pb.build()
    print(f"Ouroboros mesh: {len(V)} verts, {len(T)} tris, {len(BONES)} bones, {int(G.max()) + 1} UV groups")

    tri_paint = P[T[:, 0]]
    boost = np.ones(len(T))
    boost[np.isin(tri_paint, (P_SKIN, P_CROWN, P_GEM, P_ORB, P_ARMOR, P_CRYSTAL))] = 1.60
    UV, density = unwrap(V, T, G, boost)
    print(f"Ouroboros UV packed ({density:.2f} texels/unit)")

    paint_fn = make_paint_fn(hc, orb_c, crys_c)
    albedo_img, normal_img = bake_textures(V, N, T, P, E, UV, paint_fn, TAIL_MID, bump_strength=2.3)
    UV_norm = UV / TEX

    compile_model(
        model_name="ouroboros",
        lua_global="TBMG_OUROBOROS",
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
        phong_exp=24,
        phong_boost=0.90,
        rim_boost=0.52,
        illum_z=128.0,
    )

    pose_regal = {
        "torso":        (2, 0, 0),
        "tail_jaw_up":  (-16, 0, 0),
        "tail_jaw_low": (20, 0, 0),
    }
    pose_cast = {
        "torso":        (-6, -8, 0),
        "arm_L":        (-24, 10, 0),
        "forearm_L":    (-16, 0, 0),
        "arm_R":        (-18, -14, -12),
        "tail9":        (12, -16, 0),
        "tail10":       (16, -12, 0),
        "tail_jaw_up":  (-32, 0, 0),
        "tail_jaw_low": (36, 0, 0),
    }
    shots = [
        (pose_regal, -38, 18, 690, (-120, 40, 108)),
        (pose_regal,  35, 16, 560, ( -40, 28, 130)),
        (pose_cast,  -78, 28, 760, (-140, 56,  95)),
    ]
    out_preview = os.path.join(
        r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch",
        "preview_ouroboros.png",
    )
    render_sheet(BONES, V, N, W, T, UV_norm, albedo_img, shots, out_preview)
    print("Preview saved:", out_preview)


if __name__ == "__main__":
    main()
