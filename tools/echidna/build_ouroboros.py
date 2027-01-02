"""Build the Echidna Wars DX Ouroboros Final Boss 3D model (~142u tall Lamia Queen):
  - Slender pale-lavender upper torso clad in a regal SFW dark-amethyst & gold-trimmed
    queen's battle bodice with an infinity (∞) crest
  - Seamless transition into a MASSIVE coiling royal-purple serpent lower body
    featuring wide pale-lilac segmented ventral belly scutes AND glowing pale-gold /
    ice-blue infinity (∞) figure-8 Ouroboros runes + celestial dots down BOTH flanks!
  - Articulated secondary horned serpent maw at the tail tip (opens wide on tail lunge!)
  - Pointed elfin ears, fierce glowing orange reptilian slit eyes (left eye veiled by bangs)
  - Long flowing 3-tone ombré hair: magenta-pink crown -> periwinkle-lavender -> blonde tips!
  - Dark-amethyst leafy Queen's Crown with twin sweeping dark-purple plumes, curled
    antennae crests, and 3 glowing orange-amber forehead gems!
  - Iconic Magic Serpent Staff held in her left hand: giant glowing violet crystal orb
    cradled by twin pale-lavender spiraling serpent tendrils around a magenta shaft!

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
) = range(13)

# Skeleton: towering ~142u Serpentine Queen facing +X!
BONES = [
    ("root",         None,           (0.0,   0.0,   0.0)),
    ("coil_base",    "root",         (0.0,   0.0,  14.0)),
    ("waist",        "coil_base",    (4.0,   0.0,  64.0)),
    ("torso",        "waist",        (6.0,   0.0,  86.0)),
    ("head",         "torso",        (7.5,   0.0, 114.0)),
    ("arm_R",        "torso",        (6.0, -11.5, 104.0)),
    ("forearm_R",    "arm_R",        (7.0, -13.5,  88.0)),
    ("arm_L",        "torso",        (6.5,  11.5, 104.0)),
    ("forearm_L",    "arm_L",        (12.0, 14.5,  90.0)),
    ("staff",        "forearm_L",    (22.0, 16.5,  92.0)),
    ("tail1",        "coil_base",    (-18.0, -8.0, 14.0)),
    ("tail2",        "tail1",        (-46.0,-16.0, 12.0)),
    ("tail3",        "tail2",        (-72.0,  2.0, 14.0)),
    ("tail4",        "tail3",        (-82.0, 28.0, 24.0)),
    ("tail5",        "tail4",        (-66.0, 44.0, 48.0)),
    ("tail_head",    "tail5",        (-46.0, 46.0, 68.0)),
    ("tail_jaw_up",  "tail_head",    (-46.0, 46.0, 70.0)),
    ("tail_jaw_low", "tail_head",    (-46.0, 46.0, 66.0)),
]
BID = {n: i for i, (n, _, _) in enumerate(BONES)}

# ------------------------------------------------------------------ Palette (100% faithful to ouroboros.png!)
SKIN_LIGHT  = np.array([248.0, 240.0, 250.0])
SKIN_SHADE  = np.array([212.0, 194.0, 224.0])

HAIR_PINK   = np.array([204.0,  86.0, 186.0])  # Vibrant magenta-pink crown!
HAIR_LAV    = np.array([178.0, 156.0, 236.0])  # Soft periwinkle-lavender mid-lengths!
HAIR_BLONDE = np.array([232.0, 226.0, 122.0])  # Pale golden-blonde tips!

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
RUNE_GLOW   = np.array([214.0, 228.0, 196.0])  # Pale luminous gold-ice infinity (∞) runes!
RUNE_HALO   = np.array([144.0, 156.0, 238.0])  # Cool periwinkle rune aura!

SCUTE_LIGHT = np.array([196.0, 168.0, 226.0])  # Wide pale-lilac belly scutes!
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


def build_serpent_body_and_tail(pb):
    """Massive rising-and-coiling purple serpent body from waist down to floor and arching up into the tail maw!"""
    ctrl = np.array([
        [  4.0,   0.0,  68.0],  # Waist junction
        [  2.0,   0.0,  46.0],  # Upper serpent column
        [  0.0,   0.0,  22.0],  # Lower sweeping base
        [-14.0,  -6.0,  14.0],  # Sweeping backward on floor
        [-42.0, -16.0,  12.0],  # Wide outer loop
        [-70.0,  -2.0,  14.0],  # Back bend
        [-82.0,  24.0,  22.0],  # Coiling up behind left shoulder!
        [-68.0,  43.0,  46.0],  # Rearing tail-neck!
        [-48.0,  46.0,  68.0],  # Tail-head base!
    ], float)

    ns = 66
    s_vals = np.linspace(0.0, 1.0, ns)
    n_seg = len(ctrl) - 1
    u = s_vals * n_seg
    idx = np.minimum(np.floor(u).astype(int), n_seg - 1)
    t = u - idx
    p0 = ctrl[np.maximum(idx - 1, 0)]
    p1 = ctrl[idx]
    p2 = ctrl[np.minimum(idx + 1, n_seg)]
    p3 = ctrl[np.minimum(idx + 2, n_seg)]
    centers = 0.5 * (
        (2 * p1)
        + (-p0 + p2) * t[:, None]
        + (2 * p0 - 5 * p1 + 4 * p2 - p3) * (t * t)[:, None]
        + (-p0 + 3 * p1 - 3 * p2 + p3) * (t * t * t)[:, None]
    )

    # Smooth waist-to-hip flare into thick voluptuous lower serpent girth, tapering gracefully to the tail-head!
    waist_taper = smoothstep(0.0, 0.12, s_vals)
    rx = (9.6 + 4.4 * waist_taper) + 6.8 * np.sin(np.clip(s_vals * 1.15, 0.0, 1.0) * math.pi) - 7.5 * smoothstep(0.55, 1.0, s_vals)
    ry = (8.4 + 3.8 * waist_taper) + 6.0 * np.sin(np.clip(s_vals * 1.15, 0.0, 1.0) * math.pi) - 6.8 * smoothstep(0.55, 1.0, s_vals)

    tail_bones = ["waist", "coil_base", "tail1", "tail2", "tail3", "tail4", "tail5", "tail_head"]
    bone_s = np.array([0.0, 0.25, 0.38, 0.52, 0.66, 0.78, 0.90, 1.0])
    w_rings = np.zeros((ns, len(BONES)), float)
    for k, bname in enumerate(tail_bones):
        w_rings[:, BID[bname]] = np.exp(-0.5 * ((s_vals - bone_s[k]) / 0.145) ** 2)
    w_rings /= np.maximum(w_rings.sum(axis=1, keepdims=True), 1e-9)

    n_scutes = 26.0

    def tail_profile(s_t, thetas, rad_side, rad_up):
        # up_hint=(1,0,0) -> sin(theta)>0 faces FORWARD (+X / belly scutes!) on the rising torso column!
        scute_mask = smoothstep(0.18, 0.62, np.sin(thetas))
        scute_bulge = 1.0 + scute_mask * (0.06 * (np.abs(np.sin(s_t * n_scutes * math.pi)) ** 0.5))
        return rad_side, rad_up * scute_bulge

    def tail_paint(V, S, TH):
        is_belly = np.sin(TH) > 0.28
        return np.where(is_belly, P_TAIL_BELLY, P_TAIL_DARK)

    def tail_extra(V, S, TH):
        # Encode S cleanly in [0,1] for infinity runes + belly scute ripples!
        return S

    add_tube(
        pb,
        centers,
        rx,
        ry,
        w_rings,
        tail_paint,
        extra_fn=tail_extra,
        nu=34,
        cap_start=True,
        cap_end=True,
        up_hint=np.array([1.0, 0.0, 0.0]),
        profile_fn=tail_profile,
    )

    # ---- Secondary Articulated Horned Serpent Maw at the Tail Tip! (facing +X!)
    th = np.array([-46.0, 46.0, 68.0])
    for is_up, bname in ((True, "tail_jaw_up"), (False, "tail_jaw_low")):
        sgn = 1.0 if is_up else -1.0
        # Snout shell pointing forward (+X) from tail_head
        jc = th + np.array([9.5, 0.0, sgn * 2.2])
        add_ellipsoid(
            pb,
            jc,
            (11.5, 7.8, 4.8 if is_up else 3.8),
            bname,
            P_TAIL_DARK,
            extra_fn=lambda l, V: np.full(len(V), 0.95),
            nu=18,
            nv=10,
        )
        # Glowing magenta inner mouth pad
        add_ellipsoid(
            pb,
            jc + np.array([1.0, 0.0, -sgn * 2.6]),
            (9.0, 5.8, 2.2),
            bname,
            P_TAIL_MAW,
            nu=14,
            nv=8,
        )
        # Twin razor fangs!
        for sy in (-1.0, 1.0):
            add_spike(
                pb,
                jc + np.array([7.0, sy * 3.8, -sgn * 1.4]),
                np.array([0.25, 0.0, -sgn * 0.96]),
                4.2,
                1.1,
                1.0,
                bname,
                P_FANG,
                nu=8,
                ns=4,
            )
    # Glowing orange serpent eyes & twin dark horns on the tail-head!
    for sy in (-1.0, 1.0):
        add_ellipsoid(pb, th + np.array([9.5, sy * 5.8, 4.2]), (2.2, 1.6, 1.4), "tail_jaw_up", P_GEM, nu=10, nv=8)
        add_spike(pb, th + np.array([1.5, sy * 5.2, 5.8]), np.array([-0.55, sy * 0.45, 0.70]), 10.5, 2.1, 1.8, "tail_jaw_up", P_CROWN, nu=8, ns=5)


def build_upper_body_and_head(pb):
    """Slender pale-lavender humanoid upper torso, SFW Amethyst Queen battle bodice, head, ombré hair & crown!"""
    # Waist-to-chest torso tube (sleek SFW dark-amethyst & gold battle bodice!)
    torso_pts = np.array([
        [ 4.2, 0.0,  65.0],
        [ 5.2, 0.0,  74.0],
        [ 6.0, 0.0,  84.0],
        [ 6.6, 0.0,  94.0],
        [ 6.8, 0.0, 102.0],
        [ 6.8, 0.0, 107.5],
    ])
    t_rx = np.array([10.4, 8.2, 7.6, 10.2, 10.6, 8.2])
    t_ry = np.array([ 9.2, 7.2, 6.8,  8.8,  7.8, 6.0])
    w_t = np.zeros((6, len(BONES)), float)
    w_t[0, BID["waist"]] = 0.85
    w_t[0, BID["torso"]] = 0.15
    w_t[1, BID["waist"]] = 0.45
    w_t[1, BID["torso"]] = 0.55
    w_t[2:, BID["torso"]] = 1.0

    def torso_paint(V, S, TH):
        # Upper collar/neck skin above S>0.82, SFW regal amethyst bodice on S in [0.06, 0.82], scale trim below
        return np.where(S > 0.82, P_SKIN, np.where(S < 0.07, P_TAIL_DARK, P_ARMOR))

    add_tube(pb, torso_pts, t_rx, t_ry, w_t, torso_paint, nu=26, up_hint=np.array([1.0, 0.0, 0.0]))

    # Sculpted golden-amethyst queen collar & shoulder pauldrons + infinity chest gem!
    add_ellipsoid(pb, (15.0, 0.0, 96.5), (2.2, 3.0, 2.8), "torso", P_GEM, nu=12, nv=8)
    for sy in (-1.0, 1.0):
        add_ellipsoid(pb, (7.0, sy * 10.6, 105.0), (4.6, 4.8, 3.2), "torso", P_ARMOR, nu=14, nv=10)
        add_spike(pb, np.array([6.5, sy * 12.2, 106.0]), np.array([-0.25, sy * 0.85, 0.45]), 7.5, 2.4, 1.4, "torso", P_GOLD, nu=8, ns=4)

    # Graceful slender neck
    add_ellipsoid(pb, (7.2, 0.0, 111.0), (3.4, 3.4, 4.8), "torso", P_SKIN, nu=16, nv=10)

    # ---- Head & Pointed Elfin/Draconic Ears
    hc = np.array([8.4, 0.0, 120.5])

    def head_deform(loc):
        out = loc.copy()
        chin = smoothstep(0.0, -8.2, loc[:, 2])
        out[:, 1] *= (1.0 - 0.36 * chin)
        out[:, 0] += chin * 1.4
        return out

    add_ellipsoid(pb, hc, (7.6, 7.3, 8.2), "head", P_SKIN, nu=28, nv=18, deform_fn=head_deform)
    # Pointed elfin ears poking sideways!
    for sy in (-1.0, 1.0):
        add_spike(pb, hc + np.array([0.2, sy * 6.4, -0.6]), np.array([-0.22, sy * 0.96, 0.16]), 6.8, 2.0, 1.2, "head", P_SKIN, nu=8, ns=4)

    # ---- Iconic 3-Tone Ombré Flowing Hair (Magenta-Pink Crown -> Periwinkle-Lavender -> Blonde Tips!)
    # Hair cap
    add_ellipsoid(pb, hc + np.array([-0.8, 0.0, 1.4]), (8.2, 8.2, 8.0), "head", P_HAIR, nu=24, nv=16)

    # Sweeping asymmetrical bangs (veiling her left eye +Y just like ouroboros.png!)
    bang_specs = [
        (-4.8,  7.5, 2.3),
        (-2.2,  6.2, 2.2),
        ( 0.6,  8.6, 2.6),
        ( 3.2, 11.2, 3.0),  # Long sweeping fringe veiling left eye!
        ( 5.4,  9.5, 2.4),
    ]
    for by, blen, bw in bang_specs:
        grid = np.zeros((7, 5, 3), float)
        for ir in range(7):
            u = ir / 6.0
            for ic in range(5):
                v = (ic / 4.0) * 2.0 - 1.0
                wh = bw * (1.0 - 0.75 * (u ** 1.4))
                ang_y = (by + v * wh) / 8.5
                grid[ir, ic] = [
                    hc[0] + math.cos(ang_y) * (8.2 + 0.6 * math.sin(u * math.pi)),
                    by + v * wh,
                    hc[2] + 7.2 - u * blen,
                ]
        add_thin_plate(pb, grid, 1.25, "head", P_HAIR)

    # Long flowing ombré hair locks cascading down past her shoulders to Z ~ 84 (blonde tips!)
    for sy in (-1.0, 1.0):
        # Front cheek locks
        add_spike(
            pb,
            hc + np.array([2.2, sy * 7.2, 3.0]),
            np.array([0.08, sy * 0.22, -0.97]),
            24.0,
            2.8,
            2.2,
            "head",
            P_HAIR,
            curve_dir=np.array([-0.2, sy * 0.6, 0.0]),
            curve_amt=3.5,
            nu=10,
        )
        # Lush cascading side-back waves
        for oy, ox, hlen in [(7.5, -2.5, 38.0), (4.5, -5.5, 42.0)]:
            add_spike(
                pb,
                hc + np.array([ox, sy * oy, 4.2]),
                np.array([-0.22, sy * 0.28, -0.93]),
                hlen,
                4.2,
                3.0,
                "head",
                P_HAIR,
                curve_dir=np.array([-0.55, sy * 0.55, 0.0]),
                curve_amt=7.5,
                nu=10,
            )
    # Full center back flowing mane
    add_spike(
        pb,
        hc + np.array([-6.4, 0.0, 4.5]),
        np.array([-0.26, 0.0, -0.96]),
        44.0,
        7.5,
        3.8,
        "head",
        P_HAIR,
        curve_dir=np.array([-0.7, 0.0, 0.0]),
        curve_amt=8.5,
        nu=12,
    )

    # ---- Royal Dark-Purple Leafy Queen Crown with 3 Glowing Orange Gems & Twin Plumes!
    crown_c = hc + np.array([1.2, 0.0, 7.6])
    # Dark amethyst brow circlet arc
    arc_pts = []
    for k in range(13):
        ang = -math.pi * 0.62 + k * (math.pi * 1.24 / 12.0)
        arc_pts.append(crown_c + np.array([math.cos(ang) * 7.6, math.sin(ang) * 7.8, -1.2 * math.cos(ang)]))
    wc = np.zeros((13, len(BONES)), float)
    wc[:, BID["head"]] = 1.0
    add_tube(pb, arc_pts, 1.1, 1.3, wc, P_CROWN, nu=10)

    # Center diamond cluster of 3 glowing orange-amber gems (exact match to ouroboros.png!)
    gem_base = hc + np.array([8.8, 0.0, 6.4])
    add_ellipsoid(pb, gem_base + np.array([0.4,  0.0,  1.2]), (1.3, 1.1, 1.5), "head", P_GEM, nu=10, nv=8)
    add_ellipsoid(pb, gem_base + np.array([0.1,  1.7, -0.2]), (1.1, 1.0, 1.2), "head", P_GEM, nu=10, nv=8)
    add_ellipsoid(pb, gem_base + np.array([0.1, -1.7, -0.2]), (1.1, 1.0, 1.2), "head", P_GEM, nu=10, nv=8)

    # Twin sweeping dark-purple leafy/feathered plumes angling up-and-out left & right!
    for sy in (-1.0, 1.0):
        root_p = hc + np.array([1.2, sy * 5.2, 7.8])
        grid = np.zeros((7, 5, 3), float)
        for ir in range(7):
            u = ir / 6.0
            span = u * 16.5
            width = 3.8 * math.sin(max(0.12, u) * math.pi * 0.92)
            for ic in range(5):
                v = (ic / 4.0) * 2.0 - 1.0
                grid[ir, ic] = root_p + np.array([
                    -span * 0.18 + v * width * 0.45,
                    sy * (span * 0.78),
                    span * 0.68 + v * width * 0.85,
                ])
        add_thin_plate(pb, grid, 1.1, "head", P_CROWN)

        # Slender curled central dark antennae/crests rising from center tiara!
        cpts = np.array([
            hc + np.array([6.5, sy * 1.2, 8.2]),
            hc + np.array([6.8, sy * 2.4, 13.8]),
            hc + np.array([5.5, sy * 4.2, 17.8]),
        ])
        wcr = np.zeros((3, len(BONES)), float)
        wcr[:, BID["head"]] = 1.0
        add_tube(pb, cpts, [0.75, 0.55, 0.35], [0.75, 0.55, 0.35], wcr, P_CROWN, nu=8)

    # ---- Arms + Magic Serpent Staff in Left Hand!
    # Right arm (poised gracefully at her side, ready to cast/slash)
    ra_pts = np.array([[6.0, -11.5, 104.0], [6.5, -13.2, 96.0], [7.0, -13.5, 88.0]])
    wra = np.zeros((3, len(BONES)), float)
    wra[:, BID["arm_R"]] = 1.0
    add_tube(pb, ra_pts, [2.8, 2.5, 2.3], [2.8, 2.5, 2.3], wra, P_SKIN, nu=14)
    rf_pts = np.array([[7.0, -13.5, 88.0], [8.8, -12.6, 79.0], [10.4, -11.0, 72.0]])
    wrf = np.zeros((3, len(BONES)), float)
    wrf[:, BID["forearm_R"]] = 1.0
    add_tube(pb, rf_pts, [2.3, 2.0, 1.8], [2.3, 2.0, 1.8], wrf, P_SKIN, nu=14)
    add_ellipsoid(pb, (11.0, -10.5, 70.2), (2.2, 1.8, 2.5), "forearm_R", P_SKIN, nu=10, nv=8)

    # Left arm (raised forward-out holding the iconic Magic Serpent Staff!)
    la_pts = np.array([[6.5, 11.5, 104.0], [9.2, 13.8, 97.0], [12.0, 14.5, 90.0]])
    wla = np.zeros((3, len(BONES)), float)
    wla[:, BID["arm_L"]] = 1.0
    add_tube(pb, la_pts, [2.8, 2.5, 2.3], [2.8, 2.5, 2.3], wla, P_SKIN, nu=14)
    lf_pts = np.array([[12.0, 14.5, 90.0], [17.5, 15.8, 91.0], [22.0, 16.5, 92.5]])
    wlf = np.zeros((3, len(BONES)), float)
    wlf[:, BID["forearm_L"]] = 1.0
    add_tube(pb, lf_pts, [2.3, 2.0, 1.9], [2.3, 2.0, 1.9], wlf, P_SKIN, nu=14)
    add_ellipsoid(pb, (22.6, 16.6, 92.6), (2.4, 2.2, 2.2), "forearm_L", P_SKIN, nu=10, nv=8)

    # ---- Iconic Magic Serpent Staff (attached to "staff" bone!)
    st_x, st_y = 22.8, 16.8
    # Central magenta-crimson shaft
    sh_pts = np.array([
        [st_x, st_y,  52.0],
        [st_x, st_y,  78.0],
        [st_x, st_y, 106.0],
    ])
    wst = np.zeros((3, len(BONES)), float)
    wst[:, BID["staff"]] = 1.0
    add_tube(pb, sh_pts, [0.9, 1.45, 2.0], [0.9, 1.45, 2.0], wst, P_STAFF_SHAFT, nu=12)

    # Giant glowing violet-purple crystal orb at top of staff!
    orb_c = np.array([st_x, st_y, 113.5])
    add_ellipsoid(pb, orb_c, (9.4, 9.4, 9.8), "staff", P_ORB, nu=24, nv=16)

    # Twin spiraling pale-lavender serpent tendrils coiling around shaft & cradling orb!
    for phase in (0.0, math.pi):
        nc = 36
        sc = np.linspace(0.0, 1.0, nc)
        z_c = 58.0 + sc * 59.0
        # Spiral hugs shaft below Z=102, then flares out to cradle the giant orb!
        rad_c = np.where(z_c < 103.0, 3.2 + 1.1 * np.sin(sc * 9.0), 3.2 + 7.4 * smoothstep(102.0, 114.0, z_c))
        ang_c = phase + sc * (math.pi * 4.4)
        cpts = np.stack([
            st_x + np.cos(ang_c) * rad_c,
            st_y + np.sin(ang_c) * rad_c,
            z_c,
        ], 1)
        wco = np.zeros((nc, len(BONES)), float)
        wco[:, BID["staff"]] = 1.0
        add_tube(pb, cpts, 1.15 - 0.35 * sc, 1.15 - 0.35 * sc, wco, P_STAFF_COIL, nu=10)

    return hc, orb_c


def make_paint_fn(hc, orb_c):
    def paint_and_height(kind, p, n, extra):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)

        if kind == P_SKIN:
            up_t = smoothstep(-0.35, 0.75, n[:, 2])
            col = mix(SKIN_SHADE, SKIN_LIGHT, 0.35 + 0.65 * up_t)
            h = 0.50 + noise3(p, 4.0, 7) * 0.03

            # Paint intense glowing fiery-orange reptilian eyes & regal smirk!
            if len(p):
                front = p[:, 0] > (hc[0] + 2.5)
                ez = hc[2] - 0.6
                for sy in (-1.0, 1.0):
                    ey = sy * 3.1
                    dy = (p[:, 1] - ey) / 1.85
                    dz = (p[:, 2] - ez) / 1.35
                    d = np.sqrt(dy * dy + dz * dz)
                    eye_m = (1.0 - smoothstep(0.84, 1.04, d)) * front
                    # Fiery orange iris ring
                    di = np.sqrt(((p[:, 1] - ey) / 1.15) ** 2 + ((p[:, 2] - ez) / 1.05) ** 2)
                    iris_m = (1.0 - smoothstep(0.75, 1.0, di)) * eye_m
                    # Vertical reptilian slit pupil
                    slit = (np.abs(p[:, 1] - ey) < 0.28) & (np.abs(p[:, 2] - ez) < 0.85)
                    slit_m = slit.astype(float) * iris_m
                    col = mix(col, np.array([46.0, 18.0, 62.0]), eye_m)
                    col = mix(col, np.array([255.0, 250.0, 255.0]), eye_m * (1.0 - iris_m) * 0.82)
                    col = mix(col, np.array([255.0, 118.0, 14.0]), iris_m)
                    col = mix(col, np.array([255.0, 212.0, 56.0]), iris_m * smoothstep(-0.8, 0.8, (p[:, 2] - ez)) * 0.5)
                    col = mix(col, np.array([32.0, 6.0, 24.0]), slit_m)
                # Subtle queen smirk
                dm = np.sqrt((p[:, 1] / 1.8) ** 2 + ((p[:, 2] - (hc[2] - 4.4)) / 0.55) ** 2)
                col = mix(col, np.array([178.0, 96.0, 146.0]), (1.0 - smoothstep(0.75, 1.0, dm)) * front * 0.8)

        elif kind == P_HAIR:
            # ICONIC 3-TONE OMBRÉ HAIR: magenta-pink crown -> periwinkle-lavender -> blonde tips!
            z = p[:, 2]
            strands = np.sin(p[:, 1] * 1.4 + p[:, 0] * 0.9 + noise3(p, 3.0, 19) * 2.5) * 0.5 + 0.5
            # Top crown (Z >= 122) = magenta-pink, Mid (103..122) = lavender, Lower tips (<= 101) = blonde!
            t_pink = smoothstep(118.0, 127.0, z)
            t_blonde = 1.0 - smoothstep(88.0, 104.0, z)
            col = mix(HAIR_LAV, HAIR_PINK, t_pink)
            col = mix(col, HAIR_BLONDE, t_blonde)
            col *= (0.86 + 0.22 * strands)[:, None]
            h = 0.48 + strands * 0.16

        elif kind == P_CROWN:
            vein = noise3(p, 2.5, 29)
            col = mix(CROWN_DARK, CROWN_MID, 0.30 + 0.55 * smoothstep(-0.3, 0.8, n[:, 2]) + 0.15 * vein)
            h = 0.56 + vein * 0.14

        elif kind == P_GEM:
            glow = smoothstep(-0.2, 0.9, n[:, 0] * 0.6 + n[:, 2] * 0.6)
            col = mix(GEM_EDGE, GEM_CORE, 0.35 + 0.65 * glow)
            h = 0.68

        elif kind == P_ARMOR:
            # SFW Royal Amethyst Queen Battle Bodice with gold trim & infinity crest!
            up_t = smoothstep(-0.3, 0.85, n[:, 2])
            col = mix(ARMOR_DARK, ARMOR_MID, 0.35 + 0.55 * up_t)
            # Gold trim edges at waist & neckline + luminous infinity rune on chest!
            rim_top = smoothstep(99.5, 102.0, p[:, 2])
            rim_bot = 1.0 - smoothstep(69.5, 72.5, p[:, 2])
            trim = np.maximum(rim_top, rim_bot)
            # Subtle center gold infinity sash
            cx_m = smoothstep(4.0, 12.0, p[:, 0]) * (1.0 - smoothstep(1.2, 2.6, np.abs(p[:, 1])))
            col = mix(col, GOLD_HI, np.clip(trim * 0.92 + cx_m * 0.55, 0.0, 1.0))
            h = 0.55 + trim * 0.15

        elif kind == P_GOLD:
            col = mix(GOLD_DARK, GOLD_HI, smoothstep(-0.3, 0.8, n[:, 2]))
            h = 0.64

        elif kind == P_TAIL_DARK:
            # Deep royal-purple serpent scales + GLOWING INFINITY (∞ / FIGURE-8) RUNES along flanks!
            s = np.clip(extra, 0.0, 1.0)
            scales = np.sin(s * 240.0 + p[:, 1] * 0.75) * np.sin(s * 240.0 - p[:, 1] * 0.75) * 0.5 + 0.5
            up_t = smoothstep(-0.35, 0.85, n[:, 2])
            col = mix(TAIL_DEEP, TAIL_MID, 0.25 + 0.55 * up_t + 0.20 * scales)

            # Paint repeating glowing figure-8 (∞) Ouroboros rune medallions along BOTH flanks!
            flank_mask = smoothstep(0.35, 0.78, np.abs(n[:, 1])) * smoothstep(0.04, 0.12, s) * (1.0 - smoothstep(0.86, 0.94, s))
            if len(p):
                # Repeat 7 figure-8 runes along tail length s!
                cyc = (s * 7.5) % 1.0
                # Center-of-flank local coordinate using vertical/lateral variation
                v_lat = (n[:, 2] * 0.85 + n[:, 0] * 0.35)
                # Two linked loops forming an "8" / "∞" rune!
                d1 = np.abs(np.sqrt(((cyc - 0.34) / 0.16) ** 2 + (v_lat / 0.26) ** 2) - 0.72)
                d2 = np.abs(np.sqrt(((cyc - 0.64) / 0.16) ** 2 + (v_lat / 0.26) ** 2) - 0.72)
                ring_d = np.minimum(d1, d2)
                # Celestial dots between runes!
                dot_d = np.sqrt(((cyc - 0.08) / 0.08) ** 2 + (v_lat / 0.14) ** 2)
                rune_core = np.maximum(1.0 - smoothstep(0.10, 0.28, ring_d), 1.0 - smoothstep(0.55, 1.0, dot_d)) * flank_mask
                rune_halo = (1.0 - smoothstep(0.22, 0.58, ring_d)) * flank_mask
                col = mix(col, RUNE_HALO, rune_halo * 0.58)
                col = mix(col, RUNE_GLOW, rune_core * 0.95)
            h = 0.50 + scales * 0.14 + flank_mask * 0.05

        elif kind == P_TAIL_BELLY:
            s = np.clip(extra, 0.0, 1.0)
            seg = np.abs(np.sin(s * 26.0 * math.pi)) ** 0.55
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
            # Radiant purple crystal orb with bright magenta/lavender arcane energy highlights!
            rel = p - orb_c
            d_hi = np.linalg.norm(rel - np.array([4.5, -2.0, 3.8]), axis=1)
            core = 1.0 - smoothstep(1.5, 6.2, d_hi)
            swirl = np.sin(rel[:, 2] * 0.55 + np.arctan2(rel[:, 1], rel[:, 0]) * 2.0) * 0.5 + 0.5
            col = mix(ORB_DEEP, ORB_MID, 0.35 + 0.65 * swirl)
            col = mix(col, ORB_CORE, np.clip(core * 0.92 + smoothstep(0.75, 0.98, swirl) * 0.45, 0.0, 1.0))
            h = 0.62 + swirl * 0.10

        return col, h

    return paint_and_height


def main():
    print("Sculpting Echidna Wars DX Ouroboros Final Boss...")
    pb = PartBuilder(BONES)
    build_serpent_body_and_tail(pb)
    hc, orb_c = build_upper_body_and_head(pb)
    V, T, W, P, E, N, G = pb.build()
    print(f"Ouroboros mesh: {len(V)} verts, {len(T)} tris, {len(BONES)} bones, {int(G.max()) + 1} UV groups")

    tri_paint = P[T[:, 0]]
    boost = np.ones(len(T))
    boost[np.isin(tri_paint, (P_SKIN, P_CROWN, P_GEM, P_ORB, P_ARMOR))] = 1.65
    UV, density = unwrap(V, T, G, boost)
    print(f"Ouroboros UV packed ({density:.2f} texels/unit)")

    paint_fn = make_paint_fn(hc, orb_c)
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
        illum_z=84.0,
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
        "tail4":        (12, -16, 0),
        "tail5":        (16, -12, 0),
        "tail_jaw_up":  (-32, 0, 0),
        "tail_jaw_low": (36, 0, 0),
    }
    shots = [
        (pose_regal, -34, 8,  270, (-8, 6, 76)),
        (pose_regal,  30, 10, 265, (-6, 8, 76)),
        (pose_cast,  -68, 12, 285, (-16, 12, 74)),
    ]
    out_preview = os.path.join(
        r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch",
        "preview_ouroboros.png",
    )
    render_sheet(BONES, V, N, W, T, UV_norm, albedo_img, shots, out_preview)
    print("Preview saved:", out_preview)


if __name__ == "__main__":
    main()
