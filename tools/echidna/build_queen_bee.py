"""Build the Echidna Wars DX Queen Bee 3D Boss AND her Killer Bee Minion models:
  1) models/tbmg/echidna/queen_bee.mdl (~118u tall hovering Hive Queen):
     - Colossal sweeping scalloped orange-amber bee abdomen (two-tone bright
       golden-orange scalloped dorsal carapace plates + burnt-orange segmented belly!)
     - Fluffy cream-white fur shoulder collar, waist ruff, and boot cuffs
     - SFW dark-plum & golden-honey striped royal hive bodice/corset
     - Bright orange-gold wavy hair with bangs, twin dark-plum top buns,
       long bent segmented dark-plum antennae, and pearl-white mini royal crown
     - Dark plum-violet eyes with crisp white pupils
     - Articulated charcoal-slate forewing + hindwing pairs (rapid buzz!)
     - Dark-plum chitin gloves and segmented thigh-high boots with pointed heels
  2) models/tbmg/echidna/killer_bee.mdl (~48u hovering hive minion):
     - Matching orange-gold hair, dark-plum antennae, charcoal buzzing wings,
       plum/gold tunic, and striped amber bee abdomen + stinger!

    python tools/echidna/build_queen_bee.py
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
    rot_axis,
    smoothstep,
    unwrap,
)

# Paint IDs
(
    P_SKIN,
    P_HAIR,
    P_PLUM,
    P_BODICE,
    P_FUR,
    P_ABD_TOP,
    P_ABD_LOW,
    P_WING,
    P_CROWN,
    P_EYE,
    P_GOLD,
) = range(11)

# ------------------------------------------------------------------ Palette (100% faithful to queen_bee.webp!)
SKIN_BASE   = np.array([248.0, 206.0, 188.0])
SKIN_SHADE  = np.array([218.0, 162.0, 146.0])
BLUSH_PINK  = np.array([242.0, 154.0, 158.0])

HAIR_BRIGHT = np.array([255.0, 184.0,  58.0])
HAIR_MID    = np.array([240.0, 146.0,  36.0])
HAIR_DARK   = np.array([196.0,  94.0,  22.0])

PLUM_HI     = np.array([116.0,  46.0,  86.0])
PLUM_MID    = np.array([82.0,   28.0,  58.0])
PLUM_DARK   = np.array([48.0,   14.0,  34.0])

GOLD_STRIPE = np.array([246.0, 174.0,  48.0])
GOLD_DARK   = np.array([178.0, 104.0,  24.0])

FUR_WHITE   = np.array([254.0, 246.0, 242.0])
FUR_CREAM   = np.array([236.0, 214.0, 206.0])

ABD_TOP_HI  = np.array([255.0, 186.0,  92.0])
ABD_TOP_MID = np.array([246.0, 144.0,  56.0])
ABD_TOP_RIM = np.array([186.0,  82.0,  26.0])

ABD_LOW_HI  = np.array([234.0, 106.0,  42.0])
ABD_LOW_MID = np.array([208.0,  76.0,  28.0])
ABD_LOW_CRE = np.array([138.0,  40.0,  14.0])

WING_LIGHT  = np.array([132.0, 138.0, 146.0])
WING_DARK   = np.array([78.0,   84.0,  90.0])

CROWN_WHITE = np.array([252.0, 248.0, 244.0])
CROWN_TRIM  = np.array([232.0, 198.0, 142.0])

EYE_DARK    = np.array([46.0,   14.0,  36.0])
EYE_WHITE   = np.array([255.0, 250.0, 252.0])


def paint_bee(kind, p, n, extra, eye_centers=None):
    col = np.zeros((len(p), 3), float)
    h = np.full(len(p), 0.5, float)

    if kind == P_SKIN:
        up_t = smoothstep(-0.4, 0.75, n[:, 2])
        col = mix(SKIN_SHADE, SKIN_BASE, 0.35 + 0.65 * up_t)
        h = 0.50 + noise3(p, 4.0, 7) * 0.03

        # Paint crisp dark-plum bee eyes with bright white pupils & mouth on the head!
        if eye_centers is not None and len(p):
            ex, ey_off, ez, erx, erz, mz = eye_centers
            front = p[:, 0] > (ex - 4.0)
            for sy in (-1.0, 1.0):
                dy = (p[:, 1] - sy * ey_off) / erx
                dz = (p[:, 2] - ez) / erz
                d = np.sqrt(dy * dy + dz * dz)
                # Almond dark-plum eye silhouette
                eye_m = (1.0 - smoothstep(0.82, 1.02, d)) * front
                # Bright white queen-bee pupil slightly centered-up
                dp = np.sqrt(((p[:, 1] - sy * (ey_off - 0.15)) / (erx * 0.42)) ** 2 + ((p[:, 2] - (ez + 0.1)) / (erz * 0.46)) ** 2)
                pup_m = (1.0 - smoothstep(0.75, 1.0, dp)) * eye_m
                # Soft rosy blush below outer eye
                db = np.sqrt(((p[:, 1] - sy * (ey_off * 1.15)) / (erx * 1.1)) ** 2 + ((p[:, 2] - (ez - erz * 1.35)) / (erz * 0.75)) ** 2)
                blush_m = (1.0 - smoothstep(0.2, 1.0, db)) * front * 0.45
                col = mix(col, BLUSH_PINK, blush_m)
                col = mix(col, EYE_DARK, eye_m)
                col = mix(col, EYE_WHITE, pup_m)
                h = np.where(eye_m > 0.5, 0.54, h)
            # Confident smirk mouth
            dm = np.sqrt((p[:, 1] / (erx * 0.85)) ** 2 + ((p[:, 2] - mz) / (erz * 0.42)) ** 2)
            mouth_m = (1.0 - smoothstep(0.75, 1.0, dm)) * front
            col = mix(col, np.array([196.0, 74.0, 106.0]), mouth_m * 0.85)

    elif kind == P_HAIR:
        t = np.clip(extra, 0.0, 1.0)
        strands = np.sin(p[:, 1] * 1.6 + p[:, 2] * 0.75 + noise3(p, 3.0, 17) * 2.5) * 0.5 + 0.5
        col = mix(HAIR_DARK, HAIR_MID, 0.25 + 0.55 * smoothstep(-0.3, 0.8, n[:, 2]))
        col = mix(col, HAIR_BRIGHT, smoothstep(0.3, 0.9, strands) * (0.45 + 0.55 * (1.0 - t)))
        h = 0.48 + strands * 0.16

    elif kind == P_PLUM:
        seg = np.clip(extra, 0.0, 1.0)
        up_t = smoothstep(-0.3, 0.8, n[:, 2])
        col = mix(PLUM_DARK, PLUM_MID, 0.30 + 0.55 * up_t)
        col = mix(col, PLUM_HI, smoothstep(0.55, 0.95, seg) * 0.65)
        h = 0.54 + seg * 0.10

    elif kind == P_BODICE:
        # SFW royal dark-plum & golden-honey striped hive corset/bodice!
        stripe = np.sin(p[:, 2] * 1.35) * 0.5 + 0.5
        is_gold = smoothstep(0.56, 0.74, stripe)
        base = mix(PLUM_DARK, PLUM_MID, smoothstep(-0.2, 0.8, n[:, 0]))
        gold = mix(GOLD_DARK, GOLD_STRIPE, smoothstep(-0.2, 0.8, n[:, 0]))
        col = mix(base, gold, is_gold * 0.88)
        h = 0.52 + is_gold * 0.12

    elif kind == P_FUR:
        fluff = noise3(p, 2.5, 31) * 0.6 + noise3(p, 1.2, 43) * 0.4
        up_t = smoothstep(-0.4, 0.75, n[:, 2])
        col = mix(FUR_CREAM, FUR_WHITE, 0.35 + 0.50 * up_t + 0.15 * fluff)
        h = 0.46 + fluff * 0.28

    elif kind == P_ABD_TOP:
        # Golden-orange dorsal scalloped shell plates with subtle warm speckles & dark rim seams
        seg = np.clip(extra, 0.0, 1.0)
        rim = 1.0 - smoothstep(0.05, 0.24, seg)
        speck = noise3(p, 3.6, 53)
        up_t = smoothstep(-0.2, 0.85, n[:, 2])
        col = mix(ABD_TOP_MID, ABD_TOP_HI, 0.30 + 0.55 * up_t + 0.15 * speck)
        col = mix(col, ABD_TOP_RIM, rim * 0.78)
        h = 0.60 * (1.0 - rim * 0.55) + speck * 0.08

    elif kind == P_ABD_LOW:
        # Deep burnt-orange segmented bee belly with distinct dark-amber segment creases
        seg = np.clip(extra, 0.0, 1.0)
        crease = 1.0 - smoothstep(0.06, 0.26, seg)
        grain = noise3(p, 4.5, 67)
        col = mix(ABD_LOW_MID, ABD_LOW_HI, 0.35 + 0.45 * smoothstep(0.2, 0.85, seg) + 0.20 * grain)
        col = mix(col, ABD_LOW_CRE, crease * 0.85)
        h = 0.56 * (1.0 - crease * 0.60) + grain * 0.06

    elif kind == P_WING:
        t = np.clip(extra, 0.0, 1.0)
        vein = np.abs(np.sin(p[:, 0] * 0.7 + p[:, 2] * 0.55))
        col = mix(WING_DARK, WING_LIGHT, 0.25 + 0.55 * (1.0 - t) + 0.20 * smoothstep(0.82, 0.98, vein))
        h = 0.50 + smoothstep(0.85, 0.98, vein) * 0.18

    elif kind == P_CROWN:
        t = np.clip(extra, 0.0, 1.0)
        col = mix(CROWN_TRIM, CROWN_WHITE, smoothstep(0.15, 0.75, t))
        h = 0.62

    elif kind == P_GOLD:
        col = mix(GOLD_DARK, GOLD_STRIPE, smoothstep(-0.3, 0.8, n[:, 2]))
        h = 0.62

    return col, h


# ==============================================================================
# 1. QUEEN BEE BOSS MODEL
# ==============================================================================
QB_BONES = [
    ("root",      None,        (0.0,   0.0,   0.0)),
    ("pelvis",    "root",      (10.0,  0.0,  58.0)),
    ("torso",     "pelvis",    (11.0,  0.0,  72.0)),
    ("head",      "torso",     (12.0,  0.0,  94.0)),
    ("antenna_L", "head",      (13.0,  5.0, 108.0)),
    ("antenna_R", "head",      (13.0, -5.0, 108.0)),
    ("wing_L",    "torso",     (4.0,   5.5,  84.0)),
    ("wing_R",    "torso",     (4.0,  -5.5,  84.0)),
    ("arm_L",     "torso",     (11.0,  11.0, 86.0)),
    ("forearm_L", "arm_L",     (12.0,  14.5, 73.0)),
    ("arm_R",     "torso",     (11.0, -11.0, 86.0)),
    ("forearm_R", "arm_R",     (12.0, -14.5, 73.0)),
    ("leg_L",     "pelvis",    (14.0,   6.0, 54.0)),
    ("shin_L",    "leg_L",     (22.0,   6.5, 38.0)),
    ("leg_R",     "pelvis",    (14.0,  -6.0, 54.0)),
    ("shin_R",    "leg_R",     (22.0,  -6.5, 38.0)),
    ("abd1",      "pelvis",    (-2.0,   0.0, 56.0)),
    ("abd2",      "abd1",      (-22.0,  0.0, 44.0)),
    ("abd3",      "abd2",      (-38.0,  0.0, 26.0)),
    ("abd4",      "abd3",      (-48.0,  0.0, 10.0)),
]
QB_BID = {n: i for i, (n, _, _) in enumerate(QB_BONES)}


def build_queen_bee():
    print("Sculpting Echidna Wars DX Queen Bee 3D Boss...")
    pb = PartBuilder(QB_BONES)

    # ---- 1. Giant Sweeping Scalloped Orange-Amber Abdomen (ICONIC centerpiece!)
    abd_ctrl = np.array([
        [ -1.0, 0.0, 58.0],
        [-11.0, 0.0, 59.0],
        [-23.0, 0.0, 52.0],
        [-35.0, 0.0, 40.0],
        [-45.0, 0.0, 26.0],
        [-51.0, 0.0, 12.0],
        [-53.0, 0.0,  3.5],
    ], float)
    ns = 38
    s_vals = np.linspace(0.0, 1.0, ns)
    # Catmull-Rom along abd_ctrl
    n_seg = len(abd_ctrl) - 1
    u = s_vals * n_seg
    idx = np.minimum(np.floor(u).astype(int), n_seg - 1)
    t = u - idx
    p0 = abd_ctrl[np.maximum(idx - 1, 0)]
    p1 = abd_ctrl[idx]
    p2 = abd_ctrl[np.minimum(idx + 1, n_seg)]
    p3 = abd_ctrl[np.minimum(idx + 2, n_seg)]
    centers = 0.5 * ((2 * p1) + (-p0 + p2) * t[:, None] + (2 * p0 - 5 * p1 + 4 * p2 - p3) * (t * t)[:, None] + (-p0 + 3 * p1 - 3 * p2 + p3) * (t * t * t)[:, None])

    # Plump, massive teardrop profile!
    girth = np.sin(np.clip(s_vals * 0.92 + 0.08, 0.0, 1.0) * math.pi) ** 0.72
    rx = 24.5 * girth + 2.2 * (1.0 - s_vals)   # half-width Y
    ry = 22.5 * girth + 2.0 * (1.0 - s_vals)   # half-height dorsal/ventral
    n_rings_vis = 6.0

    abd_bones = ["abd1", "abd2", "abd3", "abd4"]
    bone_s = np.linspace(0.0, 1.0, len(abd_bones))
    w_rings = np.zeros((ns, len(QB_BONES)), float)
    for k, bname in enumerate(abd_bones):
        w_rings[:, QB_BID[bname]] = np.exp(-0.5 * ((s_vals - bone_s[k]) / 0.24) ** 2)
    w_rings /= np.maximum(w_rings.sum(axis=1, keepdims=True), 1e-9)

    def abd_profile(s_t, thetas, rad_side, rad_up):
        # up_hint=(0,0,1) -> sin(theta)>0 is DORSAL (+Z), sin(theta)<0 is VENTRAL (-Z)
        seg_wave = np.abs(np.sin(s_t * n_rings_vis * math.pi)) ** 0.45
        # Scalloped upper dorsal plates arch slightly thicker over the sides!
        dorsal_mask = smoothstep(-0.18, 0.35, np.sin(thetas))
        scallop = 1.0 + dorsal_mask * (0.08 * seg_wave) + (1.0 - dorsal_mask) * (0.05 * seg_wave)
        return rad_side * scallop, rad_up * scallop

    def abd_paint(V, S, TH):
        # Exact scalloped upper golden-orange dorsal shell curving halfway down the sides,
        # meeting the deeper burnt-orange segmented belly underneath!
        scallop_edge = -0.10 - 0.16 * np.abs(np.sin(S * n_rings_vis * math.pi))
        return np.where(np.sin(TH) > scallop_edge, P_ABD_TOP, P_ABD_LOW)

    def abd_extra(V, S, TH):
        return np.abs(np.sin(S * n_rings_vis * math.pi)) ** 0.65

    add_tube(
        pb,
        centers,
        rx,
        ry,
        w_rings,
        abd_paint,
        extra_fn=abd_extra,
        nu=34,
        cap_start=True,
        cap_end=True,
        up_hint=np.array([0.0, 0.0, 1.0]),
        profile_fn=abd_profile,
    )

    # Raised sculpted golden-orange dorsal saddle plates for extra 3D silhouette pop!
    for k in range(5):
        sk = 0.16 + k * 0.17
        ci = int(sk * (ns - 1))
        c = centers[ci]
        r_here = rx[ci]
        bname = abd_bones[min(3, int(sk * 3.5))]
        add_ellipsoid(
            pb,
            c + np.array([-r_here * 0.08, 0.0, r_here * 0.22]),
            (r_here * 0.56, r_here * 0.92, r_here * 0.68),
            bname,
            P_ABD_TOP,
            extra_fn=lambda loc, V: smoothstep(-10.0, 12.0, loc[:, 2]),
            nu=20,
            nv=12,
        )

    # ---- 2. SFW Royal Hive Torso, Pelvis, & Corset Bodice
    # Pelvis / waist base
    add_ellipsoid(pb, (10.5, 0.0, 60.0), (8.2, 10.2, 8.8), "pelvis", P_BODICE, nu=22, nv=14)
    # Tapered royal torso (SFW dark-plum & golden-honey striped hive bodice!)
    torso_pts = np.array([
        [10.5, 0.0, 62.0],
        [11.0, 0.0, 69.0],
        [11.5, 0.0, 76.0],
        [11.8, 0.0, 83.0],
        [11.5, 0.0, 88.5],
    ])
    t_rx = np.array([9.2, 7.6, 9.6, 10.8, 9.0])
    t_ry = np.array([7.6, 6.8, 8.6,  8.2, 6.6])
    w_t = np.zeros((5, len(QB_BONES)), float)
    w_t[0, QB_BID["pelvis"]] = 0.7
    w_t[0, QB_BID["torso"]] = 0.3
    w_t[1:, QB_BID["torso"]] = 1.0
    add_tube(pb, torso_pts, t_rx, t_ry, w_t, P_BODICE, nu=24, up_hint=np.array([1.0, 0.0, 0.0]))

    # Regal golden chest crest & trim brooch on the SFW bodice
    add_ellipsoid(pb, (19.6, 0.0, 80.5), (2.2, 3.8, 3.2), "torso", P_GOLD, nu=14, nv=10)
    # Neck
    add_ellipsoid(pb, (11.5, 0.0, 91.5), (3.4, 3.4, 4.5), "torso", P_SKIN, nu=16, nv=10)

    # ---- 3. Iconic Fluffy Cream-White Fur Collar (shoulders) & Fur Waist Ruff!
    # Shoulder fur boa ring (14 overlapping fluffy puffs around shoulders/neck)
    for k in range(14):
        ang = k * (2.0 * math.pi / 14.0)
        fx = 11.2 + math.cos(ang) * 9.8
        fy = math.sin(ang) * 11.8
        fz = 88.0 - 1.2 * math.cos(ang) + (k % 2) * 0.9
        add_ellipsoid(pb, (fx, fy, fz), (4.2, 4.4, 4.0), "torso", P_FUR, nu=12, nv=8)

    # Waist / abdomen-base fluffy cream-white fur ruff (16 generous puffs ringing the hip!)
    for k in range(16):
        ang = k * (2.0 * math.pi / 16.0)
        fx = 7.5 + math.cos(ang) * 12.2
        fy = math.sin(ang) * 13.8
        fz = 61.5 - 2.6 * math.cos(ang) + (k % 2) * 1.1
        add_ellipsoid(pb, (fx, fy, fz), (4.8, 4.6, 4.4), "pelvis", P_FUR, nu=12, nv=8)

    # ---- 4. Head, Face, Orange-Gold Wavy Hair, Dark-Plum Buns, Bent Antennae & White Crown!
    head_c = np.array([12.4, 0.0, 99.5])
    # Sculpted anime-styled head with gentle chin taper
    def head_deform(loc):
        out = loc.copy()
        chin = smoothstep(0.0, -7.8, loc[:, 2])
        out[:, 1] *= (1.0 - 0.34 * chin)
        out[:, 0] += chin * 1.2
        return out

    add_ellipsoid(pb, head_c, (7.4, 7.2, 7.8), "head", P_SKIN, nu=28, nv=18, deform_fn=head_deform)

    # Orange-gold hair cap + thick wavy cascading back hair + bangs + cheek locks!
    add_ellipsoid(pb, head_c + np.array([-0.8, 0.0, 1.3]), (7.9, 8.0, 7.6), "head", P_HAIR, nu=24, nv=16)

    # Front bangs (5 sculpted tapered locks arching over forehead)
    for k, (by, blen, bw) in enumerate([(-4.6, 6.2, 2.2), (-2.3, 6.8, 2.4), (0.0, 6.5, 2.4), (2.3, 6.8, 2.4), (4.6, 6.2, 2.2)]):
        grid = np.zeros((6, 5, 3), float)
        for ir in range(6):
            u = ir / 5.0
            for ic in range(5):
                v = (ic / 4.0) * 2.0 - 1.0
                w_here = bw * (1.0 - 0.72 * (u ** 1.4))
                ang_y = (by + v * w_here) / 8.0
                grid[ir, ic] = [
                    head_c[0] + math.cos(ang_y) * (7.8 + 0.6 * math.sin(u * math.pi)),
                    by + v * w_here,
                    head_c[2] + 6.8 - u * blen,
                ]
        add_thin_plate(pb, grid, 1.35, "head", P_HAIR)

    # Long wavy orange-gold side locks & sweeping back mane
    for sy in (-1.0, 1.0):
        # Cheek-framing front locks
        add_spike(
            pb,
            head_c + np.array([2.5, sy * 6.8, 3.0]),
            np.array([0.12, sy * 0.22, -0.96]),
            14.5,
            2.6,
            2.1,
            "head",
            P_HAIR,
            curve_dir=np.array([0.4, -sy * 0.6, 0.0]),
            curve_amt=2.4,
            nu=10,
        )
        # Flowing outer hair waves cascading over shoulders
        for off_y, off_x, length in [(6.5, -2.8, 21.0), (3.5, -5.8, 24.0)]:
            add_spike(
                pb,
                head_c + np.array([off_x, sy * off_y, 3.5]),
                np.array([-0.28, sy * 0.25, -0.92]),
                length,
                3.6,
                2.8,
                "head",
                P_HAIR,
                curve_dir=np.array([-0.5, sy * 0.5, 0.0]),
                curve_amt=4.2,
                nu=10,
            )
    # Center back flowing mane
    add_spike(
        pb,
        head_c + np.array([-6.2, 0.0, 3.8]),
        np.array([-0.34, 0.0, -0.94]),
        25.0,
        5.5,
        3.4,
        "head",
        P_HAIR,
        curve_dir=np.array([-0.7, 0.0, 0.0]),
        curve_amt=5.0,
        nu=12,
    )

    # Twin dark-plum hair buns + bent segmented bee antennae (EXACT match to queen_bee.webp!)
    for sy, bname in ((1.0, "antenna_L"), (-1.0, "antenna_R")):
        bun_c = head_c + np.array([0.5, sy * 5.6, 7.2])
        add_ellipsoid(pb, bun_c, (3.1, 3.0, 3.4), "head", P_PLUM, nu=14, nv=10)
        ant_pts = np.array([
            bun_c + np.array([0.2, sy * 0.4, 2.2]),
            bun_c + np.array([1.2, sy * 1.4, 8.2]),
            bun_c + np.array([5.5, sy * 4.5, 11.4]),
            bun_c + np.array([10.5, sy * 7.8, 12.6]),
        ])
        w_a = np.zeros((4, len(QB_BONES)), float)
        w_a[:, QB_BID[bname]] = 1.0
        add_tube(pb, ant_pts, [1.05, 0.9, 0.78, 1.15], [1.05, 0.9, 0.78, 1.15], w_a, P_PLUM, nu=10)

    # Small pearl-white royal crown centered between the buns!
    crown_c = head_c + np.array([0.8, 0.0, 8.2])
    add_ellipsoid(pb, crown_c, (3.6, 3.8, 1.8), "head", P_CROWN, extra_fn=lambda loc, V: np.full(len(V), 0.2), nu=16, nv=8)
    for k in range(5):
        ang = -math.pi * 0.65 + k * (math.pi * 1.30 / 4.0)
        pb_pos = crown_c + np.array([math.cos(ang) * 2.8, math.sin(ang) * 3.0, 0.8])
        add_spike(pb, pb_pos, np.array([math.cos(ang) * 0.2, math.sin(ang) * 0.2, 0.96]), 4.4 if k == 2 else 3.4, 1.25, 1.1, "head", P_CROWN, nu=8, ns=4)

    # ---- 5. Articulated Charcoal-Slate Forewings + Hindwings!
    for sy, bname in ((1.0, "wing_L"), (-1.0, "wing_R")):
        root_w = np.array([4.0, sy * 5.5, 84.5])
        # Upper large jagged forewing sweeping up-and-back
        grid_u = np.zeros((7, 6, 3), float)
        for ir in range(7):
            u = ir / 6.0
            span_len = u * 31.0
            chord = (4.5 + 10.5 * math.sin(max(0.08, u) * math.pi * 0.88)) * (1.0 - 0.12 * (ir % 2))
            for ic in range(6):
                v = ic / 5.0
                # Sweep backward (-X), outward (±Y), and upward (+Z)
                grid_u[ir, ic] = root_w + np.array([
                    -span_len * 0.72 - v * chord * 0.35,
                    sy * (span_len * 0.62 + v * 1.6),
                    span_len * 0.56 - v * chord * 0.92,
                ])
        add_thin_plate(pb, grid_u, 0.95, bname, P_WING)

        # Lower smaller hindwing lobe
        grid_l = np.zeros((6, 5, 3), float)
        for ir in range(6):
            u = ir / 5.0
            span_len = u * 18.0
            chord = 3.5 + 6.5 * math.sin(max(0.1, u) * math.pi * 0.88)
            for ic in range(5):
                v = ic / 4.0
                grid_l[ir, ic] = root_w + np.array([
                    -span_len * 0.80 - v * chord * 0.3,
                    sy * (span_len * 0.52 + 1.5),
                    -2.5 + span_len * 0.12 - v * chord * 0.85,
                ])
        add_thin_plate(pb, grid_l, 0.85, bname, P_WING)

    # ---- 6. Arms with Dark-Plum Chitin Elbow-Length Gloves!
    for sy, ba, bf in ((1.0, "arm_L", "forearm_L"), (-1.0, "arm_R", "forearm_R")):
        # Upper arm (skin)
        u_pts = np.array([
            [11.0, sy * 10.8, 86.0],
            [11.8, sy * 13.5, 79.5],
            [12.2, sy * 14.5, 73.0],
        ])
        w_u = np.zeros((3, len(QB_BONES)), float)
        w_u[:, QB_BID[ba]] = 1.0
        add_tube(pb, u_pts, [3.0, 2.7, 2.5], [3.0, 2.7, 2.5], w_u, P_SKIN, nu=14)
        # Forearm & clawed dark-plum chitin glove
        f_pts = np.array([
            [12.2, sy * 14.5, 73.0],
            [15.8, sy * 13.2, 67.0],
            [18.2, sy * 10.4, 62.0],
        ])
        w_f = np.zeros((3, len(QB_BONES)), float)
        w_f[:, QB_BID[bf]] = 1.0
        add_tube(pb, f_pts, [2.7, 2.4, 2.2], [2.7, 2.4, 2.2], w_f, P_PLUM, nu=14)
        add_ellipsoid(pb, (19.0, sy * 9.8, 60.8), (2.6, 2.2, 2.4), bf, P_PLUM, nu=12, nv=8)

    # ---- 7. Bent Hovering Legs with Segmented Dark-Plum Boots, White Fur Cuffs & Heels!
    for sy, bl, bs in ((1.0, "leg_L", "shin_L"), (-1.0, "leg_R", "shin_R")):
        # Upper thigh (poised bent forward like hovering queen_bee.webp!)
        th_pts = np.array([
            [12.5, sy * 5.8, 56.0],
            [18.5, sy * 6.5, 47.0],
            [22.5, sy * 6.6, 38.0],
        ])
        w_l = np.zeros((3, len(QB_BONES)), float)
        w_l[:, QB_BID[bl]] = 1.0
        add_tube(pb, th_pts, [4.6, 4.2, 3.6], [4.8, 4.3, 3.6], w_l, P_PLUM, nu=16)
        # Knee armor cap
        add_ellipsoid(pb, (23.2, sy * 6.6, 38.0), (3.8, 3.8, 3.8), bl, P_PLUM, extra_fn=lambda l, V: np.full(len(V), 0.8), nu=14, nv=10)
        # Lower shin angling gracefully back-down into heel
        sh_pts = np.array([
            [22.0, sy * 6.5, 37.5],
            [17.5, sy * 6.0, 27.0],
            [14.0, sy * 5.4, 17.5],
        ])
        w_s = np.zeros((3, len(QB_BONES)), float)
        w_s[:, QB_BID[bs]] = 1.0
        add_tube(pb, sh_pts, [3.3, 2.7, 2.2], [3.3, 2.7, 2.2], w_s, P_PLUM, nu=14)
        # Fluffy cream-white ankle cuff!
        for k in range(8):
            ang = k * (2.0 * math.pi / 8.0)
            add_ellipsoid(pb, (14.4 + math.cos(ang) * 2.5, sy * 5.4 + math.sin(ang) * 2.5, 19.2), (1.8, 1.8, 1.7), bs, P_FUR, nu=8, nv=6)
        # Pointed dark-plum high-heel boot
        add_spike(pb, np.array([14.2, sy * 5.4, 17.5]), np.array([0.48, 0.0, -0.88]), 7.8, 2.2, 1.8, bs, P_PLUM, nu=10, ns=5)
        add_spike(pb, np.array([12.6, sy * 5.4, 16.5]), np.array([-0.25, 0.0, -0.96]), 5.4, 0.9, 0.9, bs, P_PLUM, nu=8, ns=4)

    V, T, W, P, E, N, G = pb.build()
    print(f"Queen Bee mesh: {len(V)} verts, {len(T)} tris, {len(QB_BONES)} bones, {int(G.max()) + 1} UV groups")

    tri_paint = P[T[:, 0]]
    boost = np.ones(len(T))
    boost[np.isin(tri_paint, (P_SKIN, P_CROWN, P_BODICE, P_GOLD))] = 1.65
    UV, density = unwrap(V, T, G, boost)
    print(f"Queen Bee UV packed ({density:.2f} texels/unit)")

    eye_spec = (head_c[0] + 5.8, 3.0, head_c[2] - 0.6, 1.75, 1.45, head_c[2] - 4.2)
    albedo_img, normal_img = bake_textures(
        V, N, T, P, E, UV,
        lambda k, p, n, ex: paint_bee(k, p, n, ex, eye_spec),
        ABD_TOP_MID,
        bump_strength=2.2,
    )
    UV_norm = UV / TEX

    compile_model(
        model_name="queen_bee",
        lua_global="TBMG_QUEEN_BEE",
        bones=QB_BONES,
        V=V,
        N=N,
        W=W,
        T=T,
        UV_norm=UV_norm,
        albedo_img=albedo_img,
        normal_img=normal_img,
        surfaceprop="flesh",
        scale=1.0,
        phong_exp=22,
        phong_boost=0.80,
        rim_boost=0.45,
        illum_z=68.0,
    )

    pose_hover = {
        "wing_L": (0, -14, 10),
        "wing_R": (0,  14, -10),
        "abd2":   (6, 0, 0),
        "abd3":   (8, 0, 0),
        "arm_L":  (8, 0, 8),
        "arm_R":  (8, 0, -8),
    }
    pose_slam = {
        "torso":  (14, 0, 0),
        "wing_L": (0, -34, 24),
        "wing_R": (0,  34, -24),
        "arm_L":  (-35, 12, 16),
        "arm_R":  (-35, -12, -16),
        "abd2":   (-12, 0, 0),
    }
    shots = [
        (pose_hover, -75, 6,  245, (-8, 0, 62)),
        (pose_hover, -28, 10, 225, (2,  0, 66)),
        (pose_slam,   32, 14, 240, (-4, 0, 62)),
    ]
    out_preview = os.path.join(
        r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch",
        "preview_queen_bee.png",
    )
    render_sheet(QB_BONES, V, N, W, T, UV_norm, albedo_img, shots, out_preview)
    print("Preview saved:", out_preview)


# ==============================================================================
# 2. KILLER BEE / HONEY BEE MINION MODEL (Summoned by Queen Bee!)
# ==============================================================================
KB_BONES = [
    ("root",    None,     (0.0,   0.0,  0.0)),
    ("body",    "root",   (0.0,   0.0, 24.0)),
    ("head",    "body",   (3.0,   0.0, 36.0)),
    ("wing_L",  "body",   (-2.0,  3.5, 30.0)),
    ("wing_R",  "body",   (-2.0, -3.5, 30.0)),
    ("abdomen", "body",   (-5.0,  0.0, 21.0)),
]
KB_BID = {n: i for i, (n, _, _) in enumerate(KB_BONES)}


def build_killer_bee():
    print("Sculpting Echidna Wars DX Killer Bee Minion...")
    pb = PartBuilder(KB_BONES)

    # Compact SFW bee warrior torso
    add_ellipsoid(pb, (1.5, 0.0, 25.0), (5.5, 5.8, 7.6), "body", P_BODICE, nu=18, nv=12)
    # White fur neck collar
    for k in range(10):
        ang = k * (2.0 * math.pi / 10.0)
        add_ellipsoid(pb, (1.8 + math.cos(ang) * 5.2, math.sin(ang) * 5.6, 31.2), (2.3, 2.3, 2.1), "body", P_FUR, nu=8, nv=6)

    # Head + short orange bob hair + bent dark-plum antennae
    hc = np.array([3.2, 0.0, 37.5])
    add_ellipsoid(pb, hc, (5.2, 5.2, 5.4), "head", P_SKIN, nu=20, nv=14)
    add_ellipsoid(pb, hc + np.array([-0.8, 0.0, 1.0]), (5.6, 5.7, 5.3), "head", P_HAIR, nu=18, nv=12)
    for sy in (-1.0, 1.0):
        add_spike(pb, hc + np.array([0.8, sy * 4.4, 2.0]), np.array([0.05, sy * 0.25, -0.96]), 8.5, 2.2, 1.8, "head", P_HAIR, nu=8)
        # Bent dark-plum antennae
        apts = np.array([
            hc + np.array([0.6, sy * 3.0, 4.8]),
            hc + np.array([2.2, sy * 4.0, 9.2]),
            hc + np.array([6.0, sy * 5.8, 10.5]),
        ])
        wa = np.zeros((3, len(KB_BONES)), float)
        wa[:, KB_BID["head"]] = 1.0
        add_tube(pb, apts, [0.7, 0.6, 0.85], [0.7, 0.6, 0.85], wa, P_PLUM, nu=8)

    # Striped orange-amber bee abdomen + sharp dark-plum stinger!
    ns = 18
    s = np.linspace(0.0, 1.0, ns)
    ac = np.stack([-4.5 - s * 17.5, np.zeros(ns), 21.5 - s * 7.5 - np.sin(s * math.pi) * 2.5], 1)
    g = np.sin(np.clip(s * 0.9 + 0.1, 0.0, 1.0) * math.pi) ** 0.72
    wa = np.zeros((ns, len(KB_BONES)), float)
    wa[:, KB_BID["abdomen"]] = 1.0
    add_tube(
        pb,
        ac,
        8.6 * g + 0.8,
        8.0 * g + 0.8,
        wa,
        lambda V, S, TH: np.where(np.sin(TH) > -0.05, P_ABD_TOP, P_ABD_LOW),
        extra_fn=lambda V, S, TH: np.abs(np.sin(S * 4.5 * math.pi)) ** 0.6,
        nu=20,
        up_hint=np.array([0.0, 0.0, 1.0]),
    )
    add_spike(pb, ac[-1], np.array([-0.85, 0.0, -0.52]), 5.5, 1.4, 1.4, "abdomen", P_PLUM, nu=8, ns=4)

    # Buzzing charcoal-slate insect wings
    for sy, bname in ((1.0, "wing_L"), (-1.0, "wing_R")):
        rw = np.array([-2.0, sy * 3.5, 30.5])
        grid = np.zeros((6, 5, 3), float)
        for ir in range(6):
            u = ir / 5.0
            sl = u * 18.0
            ch = 2.6 + 5.8 * math.sin(max(0.1, u) * math.pi * 0.88)
            for ic in range(5):
                v = ic / 4.0
                grid[ir, ic] = rw + np.array([-sl * 0.68 - v * ch * 0.3, sy * (sl * 0.65), sl * 0.58 - v * ch * 0.88])
        add_thin_plate(pb, grid, 0.65, bname, P_WING)

    # Little plum armored arms & hovering feet
    for sy in (-1.0, 1.0):
        add_spike(pb, np.array([2.5, sy * 5.2, 28.0]), np.array([0.65, sy * 0.35, -0.68]), 9.5, 1.6, 1.5, "body", P_PLUM, nu=8, ns=4)
        add_spike(pb, np.array([2.8, sy * 3.2, 19.0]), np.array([0.35, sy * 0.15, -0.92]), 11.0, 2.0, 1.8, "body", P_PLUM, nu=8, ns=4)

    V, T, W, P, E, N, G = pb.build()
    tri_paint = P[T[:, 0]]
    boost = np.ones(len(T))
    boost[np.isin(tri_paint, (P_SKIN, P_BODICE))] = 1.6
    UV, _ = unwrap(V, T, G, boost)
    eye_spec = (hc[0] + 4.1, 2.1, hc[2] - 0.4, 1.25, 1.05, hc[2] - 2.8)
    albedo_img, normal_img = bake_textures(
        V, N, T, P, E, UV,
        lambda k, p, n, ex: paint_bee(k, p, n, ex, eye_spec),
        ABD_TOP_MID,
        bump_strength=2.0,
    )
    UV_norm = UV / TEX
    compile_model(
        model_name="killer_bee",
        lua_global="TBMG_KILLER_BEE",
        bones=KB_BONES,
        V=V,
        N=N,
        W=W,
        T=T,
        UV_norm=UV_norm,
        albedo_img=albedo_img,
        normal_img=normal_img,
        surfaceprop="flesh",
        scale=1.0,
        phong_exp=20,
        phong_boost=0.80,
        rim_boost=0.45,
        illum_z=26.0,
    )


if __name__ == "__main__":
    build_queen_bee()
    build_killer_bee()
