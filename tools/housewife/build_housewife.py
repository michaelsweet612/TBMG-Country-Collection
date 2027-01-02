"""Build 1000%-accurate 3D Source model for The Hungry Housewife (Stepford) WITH articulated legs!

Visual reference: extracted game sprites from The_Hungry_Housewife.zip
  - Tall towering snow-white feline housewife (~270u tall at scale 2.45)
  - Wide pointed white cat ears + glossy cherry-red bauble on her left ear
  - 1950s retro butter-blonde pompadour wave + twin signature spiral shoulder curls + layered back hair
  - Sultry crimson-red eyeshadow / winged eyeliner, bright sky-blue almond eyes, blonde eyebrows,
    triangular pastel-pink cat nose, beauty mark mole under her left eye, glossy ruby-red lipstick
  - Seamless articulated wide-opening jaw revealing white feline teeth/canines, pink tongue, dark rose throat
  - Sleeveless crimson-red wide-lapel 1950s dress, black-and-white polka-dot V-neck inset,
    6 prominent charcoal-black buttons in 2 vertical rows of 3, flared knee-length crimson A-line skirt
  - Sculpted articulated white feline legs (thighs, calves, ankles) + glossy crimson 1950s heels/pumps
  - Articulated white feline arms poised clear of skirt + giant 5-fingered hands w/ glossy crimson nails

Usage:
    python tools/housewife/build_housewife.py
"""
import math
import os
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(REPO, "tools", "echidna"))

from common import (
    GAME,
    STUDIOMDL,
    TEX,
    PartBuilder,
    _nodes,
    add_ellipsoid,
    add_spike,
    add_thin_plate,
    add_tube,
    bake_textures,
    mix,
    noise3,
    render_sheet,
    rot_axis,
    smoothstep,
    unwrap,
    write_vtf,
)

# Paint material IDs
(
    P_FUR,
    P_FACE,
    P_NOSE,
    P_LIP,
    P_TEETH,
    P_TONGUE,
    P_MOUTH_IN,
    P_EAR_IN,
    P_BAUBLE,
    P_HAIR,
    P_DRESS_HI,
    P_DRESS_WAIST,
    P_POLKADOT,
    P_BUTTON,
    P_PETTICOAT,
    P_HEEL,
    P_NAIL,
) = range(17)


def _spiral_curl(pb, start_pos, side_sign, bone, paint):
    """Build one iconic 1950s inward-coiled butter-blonde spiral ringlet resting on her shoulder."""
    pts = []
    rx = []
    ry = []
    for i in range(10):
        t = i / 9.0
        x = start_pos[0] + 1.8 * math.sin(t * math.pi * 0.85) + 1.2 * t
        y = start_pos[1] + side_sign * (1.8 * math.sin(t * math.pi) + 0.7 * t)
        z = start_pos[2] - 11.8 * t
        pts.append([x, y, z])
        rx.append(2.7 + 0.6 * math.sin(t * math.pi))
        ry.append(3.1 + 0.7 * math.sin(t * math.pi))
    cx = pts[-1][0] + 1.7
    cy = pts[-1][1] - side_sign * 2.1
    cz = pts[-1][2] - 0.5
    for i in range(1, 18):
        t = i / 17.0
        ang = t * math.pi * 2.45
        rad = 3.8 * (1.0 - 0.72 * t)
        x = cx + 1.5 * math.sin(t * math.pi) + 0.55 * math.cos(ang)
        y = cy + side_sign * (rad * math.cos(ang))
        z = cz - rad * math.sin(ang)
        pts.append([x, y, z])
        w_r = 2.55 * (1.0 - 0.52 * t)
        rx.append(w_r * 0.85)
        ry.append(w_r)
    w_row = pb.one_bone(bone, 1)[0]
    add_tube(pb, np.array(pts), rx, ry, [w_row] * len(pts), paint, nu=16, cap_start=True, cap_end=True)


def _add_hand(pb, side_sign, wrist_pos, bone_name):
    """Build a giant expressive white feline hand poised cleanly OUTSIDE the skirt w/ 5 crimson nails."""
    sy = side_sign  # +1 = Left (+Y), -1 = Right (-Y)
    w_row = pb.one_bone(bone_name, 1)[0]
    palm_c = np.asarray(wrist_pos, float) + np.array([1.2, sy * 0.4, -3.4])
    add_ellipsoid(
        pb,
        palm_c,
        (2.45, 1.35, 3.25),
        bone_name,
        P_FUR,
        rot=rot_axis((0, 0, 1), sy * 16.0),
        nu=18,
        nv=12,
    )
    f_specs = [
        (1.80, -0.05, -2.5, 5.1, 0.64, -sy * 0.35),   # Index
        (0.62, -0.18, -2.8, 5.6, 0.66, -sy * 0.38),   # Middle
        (-0.55, -0.15, -2.6, 5.2, 0.62, -sy * 0.36),  # Ring
        (-1.62, -0.02, -2.2, 4.2, 0.54, -sy * 0.32),  # Pinky
    ]
    for fx, fy, fz, flen, frad, cy in f_specs:
        base = palm_c + np.array([fx, sy * fy, fz])
        pts = []
        rads = []
        for i in range(6):
            s = i / 5.0
            p = base + np.array([0.45 * s, cy * (s ** 1.45) * flen * 0.50, -flen * s])
            pts.append(p)
            rads.append(frad * (1.0 - 0.28 * s))
        add_tube(pb, np.array(pts), rads, rads, [w_row] * 6, P_FUR, nu=10, cap_start=True, cap_end=True)
        tip = pts[-1]
        tan = pts[-1] - pts[-2]
        tan /= max(np.linalg.norm(tan), 1e-9)
        nail_base = tip - tan * 0.45 + np.array([0.05, sy * frad * 0.55, 0.15])
        add_spike(
            pb,
            nail_base,
            tan + np.array([0.10, -sy * 0.08, -0.25]),
            1.85,
            frad * 0.78,
            frad * 0.40,
            bone_name,
            P_NAIL,
            nu=10,
            ns=5,
        )

    # Opposable thumb on front (+X) inner edge of palm
    t_base = palm_c + np.array([2.15, -sy * 0.30, 0.45])
    t_pts = np.array([
        t_base,
        t_base + np.array([1.30, -sy * 0.75, -1.0]),
        t_base + np.array([1.85, -sy * 1.40, -2.3]),
        t_base + np.array([1.80, -sy * 1.85, -3.5]),
    ])
    add_tube(pb, t_pts, [0.78, 0.72, 0.64, 0.52], [0.78, 0.72, 0.64, 0.52], [w_row] * 4, P_FUR, nu=10)
    ttan = t_pts[-1] - t_pts[-2]
    ttan /= max(np.linalg.norm(ttan), 1e-9)
    add_spike(
        pb,
        t_pts[-1] - ttan * 0.35 + np.array([0.24, sy * 0.25, 0.1]),
        ttan,
        1.70,
        0.54,
        0.30,
        bone_name,
        P_NAIL,
        nu=10,
        ns=5,
    )


def _add_leg_and_heel(pb, side_sign):
    """Build one sculpted articulated snow-white feline leg + glossy crimson 1950s heel pump."""
    sy = side_sign
    b_th = "thigh_L" if sy > 0 else "thigh_R"
    b_sh = "shin_L" if sy > 0 else "shin_R"
    b_ft = "foot_L" if sy > 0 else "foot_R"

    leg_z = np.linspace(46.0, 4.4, 24)
    centers, rx, ry, w_rings = [], [], [], []
    for z in leg_z:
        if z >= 27.0:
            u = (z - 27.0) / (46.0 - 27.0)
            cx = 0.3 * math.sin(u * math.pi)
            cy = sy * (4.6 + 0.1 * u)
            rad_x = 2.95 + 1.45 * (u ** 0.85)
            rad_y = 2.80 + 1.35 * (u ** 0.85)
        else:
            u = (z - 4.4) / (27.0 - 4.4)
            calf_peak = math.exp(-((u - 0.64) / 0.28) ** 2)
            cx = -0.75 * calf_peak + 0.45 * (1.0 - u)
            cy = sy * (5.2 + 0.35 * calf_peak)
            rad_x = 1.95 + 1.15 * u + 1.25 * calf_peak
            rad_y = 1.85 + 1.05 * u + 1.10 * calf_peak

        centers.append([cx, cy, z])
        rx.append(rad_x)
        ry.append(rad_y)

        w = np.zeros(len(pb.bones), float)
        if z >= 45.0:
            t = (z - 45.0) / 4.5
            w[pb.bone_id["pelvis"]] = 0.55 * t
            w[pb.bone_id[b_th]] = 1.0 - 0.55 * t
        elif z >= 29.5:
            w[pb.bone_id[b_th]] = 1.0
        elif z >= 24.5:
            t = (z - 24.5) / 5.0
            w[pb.bone_id[b_th]] = t
            w[pb.bone_id[b_sh]] = 1.0 - t
        elif z >= 6.5:
            w[pb.bone_id[b_sh]] = 1.0
        else:
            t = (z - 4.4) / 2.1
            w[pb.bone_id[b_sh]] = t
            w[pb.bone_id[b_ft]] = 1.0 - t
        w_rings.append(w)

    add_tube(pb, np.array(centers), rx, ry, w_rings, P_FUR, nu=20, cap_start=True, cap_end=True)

    w_ft = pb.one_bone(b_ft, 1)[0]
    add_ellipsoid(pb, (2.2, sy * 5.2, 3.6), (3.1, 1.95, 1.65), b_ft, P_FUR, rot=rot_axis((0, 1, 0), 22.0), nu=16, nv=10)

    shoe_pts = np.array([
        [-2.4, sy * 5.2, 3.6],
        [-0.4, sy * 5.2, 2.7],
        [2.6,  sy * 5.2, 1.45],
        [5.6,  sy * 5.2, 1.15],
        [7.7,  sy * 5.2, 0.95],
    ])
    add_tube(pb, shoe_pts, [2.15, 2.05, 2.35, 1.85, 0.72], [1.85, 1.40, 1.25, 0.95, 0.45], [w_ft] * 5, P_HEEL, nu=16, cap_start=True, cap_end=True)
    add_ellipsoid(pb, (4.3, sy * 5.2, 0.55), (3.1, 2.15, 0.55), b_ft, P_HEEL, nu=16, nv=10)
    heel_pts = np.array([[-1.8, sy * 5.2, 3.4], [-2.1, sy * 5.2, 1.7], [-2.2, sy * 5.2, 0.05]])
    add_tube(pb, heel_pts, [1.05, 0.65, 0.52], [1.05, 0.65, 0.52], [w_ft] * 3, P_HEEL, nu=12, cap_start=True, cap_end=True)


def build_hungry_housewife():
    bones = [
        ("root",      None,        (0.0,   0.0,   0.0)),
        ("pelvis",    "root",      (0.0,   0.0,  49.0)),
        ("waist",     "pelvis",    (0.0,   0.0,  57.0)),
        ("chest",     "waist",     (0.4,   0.0,  69.0)),
        ("neck",      "chest",     (0.6,   0.0,  81.5)),
        ("head",      "neck",      (1.0,   0.0,  87.5)),
        ("jaw",       "head",      (0.4,   0.0,  90.8)),
        ("ear_L",     "head",      (0.4,   5.0, 100.8)),
        ("ear_R",     "head",      (0.4,  -5.0, 100.8)),
        ("hair_back", "head",      (-5.2,  0.0,  91.0)),
        ("arm_L",     "chest",     (0.2,  11.0,  77.6)),
        ("forearm_L", "arm_L",     (0.2,  15.8,  63.4)),
        ("hand_L",    "forearm_L", (4.0,  18.0,  50.5)),
        ("arm_R",     "chest",     (0.2, -11.0,  77.6)),
        ("forearm_R", "arm_R",     (0.2, -15.8,  63.4)),
        ("hand_R",    "forearm_R", (4.0, -18.0,  50.5)),
        ("thigh_L",   "pelvis",    (0.0,   5.8,  48.5)),
        ("shin_L",    "thigh_L",   (0.2,   5.2,  26.5)),
        ("foot_L",    "shin_L",    (0.4,   5.2,   4.6)),
        ("thigh_R",   "pelvis",    (0.0,  -5.8,  48.5)),
        ("shin_R",    "thigh_R",   (0.2,  -5.2,  26.5)),
        ("foot_R",    "shin_R",    (0.4,  -5.2,   4.6)),
    ]
    pb = PartBuilder(bones)

    # ------------------------------------------------------------------ 1. LEGS & RETRO HEELS
    _add_leg_and_heel(pb, +1.0)
    _add_leg_and_heel(pb, -1.0)

    # ------------------------------------------------------------------ 2. FLARED 1950s SKIRT + CLEAN PETTICOAT TRIM
    sk_z = np.linspace(55.5, 30.2, 16)
    sk_centers = np.stack([np.full_like(sk_z, -0.1), np.zeros_like(sk_z), sk_z], 1)
    sk_rx, sk_ry, sk_w = [], [], []
    for z in sk_z:
        u = (55.5 - z) / (55.5 - 30.2)
        sk_rx.append(6.0 + 7.8 * (u ** 0.68))
        sk_ry.append(7.8 + 9.4 * (u ** 0.68))
        w = np.zeros(len(pb.bones), float)
        if u < 0.25:
            t = u / 0.25
            w[pb.bone_id["waist"]] = 1.0 - t
            w[pb.bone_id["pelvis"]] = t
        else:
            w[pb.bone_id["pelvis"]] = 1.0
        sk_w.append(w)

    def skirt_pleats(s_t, th, r_side, r_up):
        pleat = 1.0 + 0.045 * (s_t ** 1.3) * np.cos(8.0 * th)
        return r_side * pleat, r_up * pleat

    add_tube(
        pb, sk_centers, sk_rx, sk_ry, sk_w, P_DRESS_WAIST,
        extra_fn=lambda V, S, TH: S, nu=36, cap_start=True, cap_end=True,
        up_hint=(1.0, 0.0, 0.0), profile_fn=skirt_pleats,
    )
    # Clean smooth cream petticoat lace border sitting cleanly just below skirt hem (zero z-fighting!)
    w_pel = pb.one_bone("pelvis", 1)[0]
    pet_c = np.array([[-0.1, 0.0, 30.8], [-0.1, 0.0, 29.5], [-0.1, 0.0, 28.6]])
    add_tube(
        pb, pet_c, [12.0, 13.0, 12.6], [15.0, 16.2, 15.8], [w_pel] * 3,
        P_PETTICOAT, nu=36, cap_start=False, cap_end=True, up_hint=(1.0, 0.0, 0.0),
    )

    # ------------------------------------------------------------------ 3. HOURGLASS CORSET WAIST & 6 PROMINENT BUTTONS
    wz = np.linspace(53.5, 67.8, 12)
    wc = np.stack([np.linspace(0.0, 0.6, 12), np.zeros(12), wz], 1)
    wrx, wry, ww = [], [], []
    for i, z in enumerate(wz):
        u = i / 11.0
        cinch = 1.0 - 0.14 * math.sin(u * math.pi)
        wrx.append((6.0 + 1.4 * u) * cinch)
        wry.append((7.8 + 2.0 * u) * cinch)
        w = np.zeros(len(pb.bones), float)
        w[pb.bone_id["waist"]] = 1.0 - 0.65 * (u ** 1.5)
        w[pb.bone_id["chest"]] = 0.65 * (u ** 1.5)
        ww.append(w)
    add_tube(pb, wc, wrx, wry, ww, P_DRESS_WAIST, nu=28, cap_start=True, cap_end=True, up_hint=(1.0, 0.0, 0.0))

    # 6 crisp, prominent round charcoal-black buttons in 2 vertical columns of 3!
    for bz in (55.2, 59.1, 63.0):
        u = (bz - 53.5) / (67.8 - 53.5)
        cinch = 1.0 - 0.14 * math.sin(u * math.pi)
        # Compute exact front surface X at y = +/-3.15 on ellipse (rx, ry)
        rx_b = (6.0 + 1.4 * u) * cinch
        ry_b = (7.8 + 2.0 * u) * cinch
        cx_b = 0.6 * u
        y_btn = 3.15
        surf_x = cx_b + rx_b * math.sqrt(max(0.05, 1.0 - (y_btn / ry_b) ** 2))
        for sy in (-1.0, 1.0):
            add_ellipsoid(pb, (surf_x + 0.35, sy * y_btn, bz), (0.65, 1.18, 1.18), "waist", P_BUTTON, nu=16, nv=10)

    # ------------------------------------------------------------------ 4. UPPER CHEST, POLKA-DOT INSET & WIDE CRIMSON LAPELS
    add_ellipsoid(pb, (0.0, 0.0, 73.2), (6.8, 9.8, 8.2), "chest", P_DRESS_HI, nu=28, nv=16)
    # Snow-white upper chest/collarbone cleanly visible inside V-neck
    add_ellipsoid(pb, (2.2, 0.0, 75.8), (5.8, 7.6, 6.2), "chest", P_FUR, nu=26, nv=16)
    # Contoured 1950s crimson bodice bust
    for sy in (-1.0, 1.0):
        add_ellipsoid(
            pb, (4.8, sy * 4.4, 70.4), (4.7, 4.9, 4.7),
            "chest", P_DRESS_HI, rot=rot_axis((0, 0, 1), -sy * 14.0), nu=24, nv=14,
        )
    # Black-and-white polka-dot sweetheart inset tucked inside V-neck
    add_ellipsoid(pb, (5.6, 0.0, 69.6), (3.4, 4.2, 3.6), "chest", P_POLKADOT, nu=20, nv=12)

    # Iconic wide pointed sleeveless 1950s crimson dress lapels & shoulder straps (proud & crisp!)
    for sy in (-1.0, 1.0):
        s_pts = np.array([
            [-3.8, sy * 8.2, 79.0],
            [-0.2, sy * 9.0, 81.4],
            [3.8,  sy * 7.6, 79.8],
            [6.8,  sy * 5.4, 74.4],
            [8.2,  sy * 1.4, 66.8],
        ])
        add_tube(pb, s_pts, [2.3, 2.6, 2.5, 2.7, 1.7], [1.1, 1.0, 1.1, 1.2, 0.9], [pb.one_bone("chest", 1)[0]] * 5, P_DRESS_HI, nu=14)
        # Wide dramatic pointed outer lapel wing framing chest (matches clean_idle.png!)
        nr, nc = 6, 5
        grid = np.zeros((nr, nc, 3), float)
        for i in range(nr):
            u = i / (nr - 1)
            for j in range(nc):
                v = j / (nc - 1)
                flare = math.sin(u * math.pi)
                x = 5.8 + 3.4 * u - 1.2 * v * flare + 1.5 * flare
                y = sy * ((6.4 - 5.2 * u) + v * (4.6 * flare + 2.0))
                z = 80.6 - 13.4 * u - 1.4 * v * (1.0 - u)
                grid[i, j] = [x, y, z]
        add_thin_plate(pb, grid, 0.85, "chest", P_DRESS_HI)

    # ------------------------------------------------------------------ 5. SLENDER WHITE NECK
    nk_pts = np.array([[0.6, 0.0, 79.5], [0.9, 0.0, 84.5], [1.1, 0.0, 89.2]])
    w_nk = [
        pb.blend_bones([("chest", 0.5), ("neck", 0.5)], 1)[0],
        pb.one_bone("neck", 1)[0],
        pb.blend_bones([("neck", 0.4), ("head", 0.6)], 1)[0],
    ]
    add_tube(pb, nk_pts, [3.6, 3.15, 3.25], [3.8, 3.25, 3.35], w_nk, P_FUR, nu=20, up_hint=(1.0, 0.0, 0.0))

    # ------------------------------------------------------------------ 6. SEAMLESS HEAD + ARTICULATED JAW & OPEN MOUTH!
    hc = np.array([1.4, 0.0, 94.6])

    # Upper head + cheeks (sculpted cleanly so front lower section terminates at the upper lip/palate — ZERO chin bar!)
    def upper_head_deform(local):
        out = local.copy()
        # Sleek feminine feline cheeks (slightly wider across cheekbones, gently tapering toward chin)
        cheek = np.exp(-((out[:, 2] + 1.0) / 3.0) ** 2) * smoothstep(-1.5, 3.5, out[:, 0])
        out[:, 1] *= (1.0 + 0.14 * cheek)
        # Taper/tuck the front-bottom of upper cranium UP into the upper palate (x > 1.5, z < -3.0)
        # so the articulated `jaw` forms the ENTIRE lower chin & mouth cleanly!
        front_bot = smoothstep(0.6, 3.2, out[:, 0]) * (1.0 - smoothstep(-3.6, -2.1, out[:, 2]))
        out[:, 2] = out[:, 2] * (1.0 - 0.55 * front_bot) + (-2.9) * (0.55 * front_bot)
        # Carve recessed dark mouth opening pocket right under upper lip!
        mouth_cut = (
            smoothstep(2.4, 5.4, out[:, 0])
            * (1.0 - smoothstep(2.8, 4.4, np.abs(out[:, 1])))
            * (1.0 - smoothstep(-3.8, -2.4, out[:, 2]))
        )
        out[:, 0] -= 3.8 * mouth_cut
        return out

    add_ellipsoid(pb, hc, (7.4, 7.6, 7.9), "head", P_FACE, nu=38, nv=26, deform_fn=upper_head_deform)

    # Dark rose-mauve deep inner mouth/throat cavity behind teeth
    add_ellipsoid(pb, (hc[0] + 1.9, 0.0, hc[2] - 3.9), (3.4, 3.6, 2.7), "head", P_MOUTH_IN, nu=18, nv=12)

    # Sculpted Triangular Pastel-Pink Cat Nose (flat top, tapered bottom V!)
    def nose_deform(local):
        out = local.copy()
        # Narrow bottom of triangle, slightly widen upper bridge
        taper = 0.55 + 0.55 * smoothstep(-0.85, 0.75, out[:, 2])
        out[:, 1] *= taper
        return out

    add_ellipsoid(pb, (hc[0] + 7.55, 0.0, hc[2] - 0.75), (0.95, 1.38, 0.85), "head", P_NOSE, nu=18, nv=12, deform_fn=nose_deform)

    # Sculpted Glossy Ruby-Red UPPER LIP (attached to `head`, arched feline Cupid's bow!)
    ul_pts, ul_rx, ul_ry = [], [], []
    for i in range(15):
        t = (i / 14.0) * 2.0 - 1.0
        x = hc[0] + 7.25 - 1.75 * (t * t)
        y = 3.75 * t
        bow = 0.25 * math.cos(t * math.pi * 2.0) * (1.0 - abs(t))
        z = hc[2] - 2.95 + 0.55 * (t * t) - bow
        ul_pts.append([x, y, z])
        thick = 0.74 * (1.0 - 0.62 * (t * t))
        ul_rx.append(thick)
        ul_ry.append(thick * 0.85)
    w_hd = pb.one_bone("head", 1)[0]
    add_tube(pb, np.array(ul_pts), ul_rx, ul_ry, [w_hd] * 15, P_LIP, nu=12, cap_start=True, cap_end=True)

    # Upper row of crisp white feline teeth + cute pointy canines
    for ty, tz_len in ((-2.4, 1.05), (-1.5, 0.62), (-0.65, 0.58), (0.65, 0.58), (1.5, 0.62), (2.4, 1.05)):
        tx = hc[0] + 6.45 - 0.14 * (ty * ty)
        add_spike(pb, (tx, ty, hc[2] - 3.20), (0.10, 0.0, -1.0), tz_len, 0.36, 0.28, "head", P_TEETH, nu=8, ns=4)

    # SEAMLESS ARTICULATED LOWER JAW (`jaw` bone hinged cleanly at cheeks (0.4, 0, 90.8))!
    # Wide smooth feline jaw/chin that merges seamlessly into the cheeks at jaw=0 and hinges smoothly down!
    def jaw_deform(local):
        out = local.copy()
        # Slightly flatten top of jaw behind lower lip to cradle tongue cleanly
        top_cut = smoothstep(0.5, 2.2, out[:, 2]) * smoothstep(-0.5, 3.0, out[:, 0]) * (1.0 - smoothstep(2.4, 4.2, np.abs(out[:, 1])))
        out[:, 2] -= 1.5 * top_cut
        # Smooth V-taper toward graceful feminine chin tip at front
        chin_t = smoothstep(1.0, 5.8, out[:, 0])
        out[:, 1] *= (1.0 - 0.36 * chin_t)
        return out

    add_ellipsoid(pb, (hc[0] + 1.35, 0.0, hc[2] - 4.78), (5.65, 5.95, 2.45), "jaw", P_FUR, nu=28, nv=16, deform_fn=jaw_deform)
    # Dark inner mouth floor inside lower jaw
    add_ellipsoid(pb, (hc[0] + 2.8, 0.0, hc[2] - 4.35), (3.4, 3.3, 1.25), "jaw", P_MOUTH_IN, nu=16, nv=10)

    # Glossy ruby-red LOWER LIP seated flush on top front edge of lower jaw!
    w_jw = pb.one_bone("jaw", 1)[0]
    ll_pts, ll_rx, ll_ry = [], [], []
    for i in range(15):
        t = (i / 14.0) * 2.0 - 1.0
        x = hc[0] + 7.15 - 1.75 * (t * t)
        y = 3.65 * t
        z = hc[2] - 3.68 + 0.78 * (t * t)
        ll_pts.append([x, y, z])
        thick = 0.86 * (1.0 - 0.65 * (t * t))
        ll_rx.append(thick)
        ll_ry.append(thick * 0.88)
    add_tube(pb, np.array(ll_pts), ll_rx, ll_ry, [w_jw] * 15, P_LIP, nu=12, cap_start=True, cap_end=True)

    # Lower feline teeth & canines
    for ty, tz_len in ((-2.0, 0.84), (-1.15, 0.50), (-0.38, 0.46), (0.38, 0.46), (1.15, 0.50), (2.0, 0.84)):
        tx = hc[0] + 6.25 - 0.14 * (ty * ty)
        add_spike(pb, (tx, ty, hc[2] - 3.85), (0.10, 0.0, 1.0), tz_len, 0.32, 0.26, "jaw", P_TEETH, nu=8, ns=4)

    # Sculpted lush pink feline tongue arching visibly inside open mouth (exact to clean_mouth.png!)
    add_ellipsoid(pb, (hc[0] + 4.2, 0.0, hc[2] - 4.05), (3.0, 2.55, 1.25), "jaw", P_TONGUE, rot=rot_axis((0, 1, 0), 16.0), nu=18, nv=12)

    # ------------------------------------------------------------------ 7. WIDE POINTED CAT EARS + CHERRY-RED BAUBLE!
    for sy, ebone in ((+1.0, "ear_L"), (-1.0, "ear_R")):
        base = np.array([0.8, sy * 4.8, 99.6])
        add_spike(
            pb, base, (0.04, sy * 0.24, 0.96), 14.0, 4.15, 2.10,
            ebone, P_FUR, curve_dir=(0.0, -sy * 0.25, 0.0), curve_amt=0.85, nu=16, ns=8,
        )
        add_spike(
            pb, base + np.array([1.45, sy * 0.15, 0.8]), (0.08, sy * 0.24, 0.96), 10.2, 2.35, 0.85,
            ebone, P_EAR_IN, curve_dir=(0.0, -sy * 0.25, 0.0), curve_amt=0.6, nu=12, ns=6,
        )
    # Glossy cherry-red spherical ear-bauble/clip on her LEFT ear (`+Y`, viewer's right!)
    add_ellipsoid(pb, (2.4, +8.3, 102.2), (1.65, 1.65, 1.65), "ear_L", P_BAUBLE, nu=18, nv=12)

    # ------------------------------------------------------------------ 8. 1950s RETRO BUTTER-BLONDE HAIR
    pomp_pts = np.array([
        [3.4,   5.6, 99.8],
        [5.6,   2.8, 102.8],
        [6.4,  -1.4, 104.5],
        [4.8,  -5.8, 102.6],
        [2.6,  -8.2, 97.8],
    ])
    add_tube(pb, pomp_pts, [2.7, 3.4, 3.9, 3.6, 3.1], [2.4, 3.1, 3.5, 3.3, 2.9], [w_hd] * 5, P_HAIR, nu=18)
    add_ellipsoid(pb, (2.4, -1.6, 103.2), (4.6, 5.0, 3.6), "head", P_HAIR, rot=rot_axis((1, 0, 0), 16.0), nu=22, nv=14)
    add_ellipsoid(pb, (-1.2, 0.0, 97.8), (7.8, 8.6, 7.6), "head", P_HAIR, nu=24, nv=16)

    # Twin iconic big spiral shoulder curls
    _spiral_curl(pb, (2.6, -7.8, 96.5), -1.0, "head", P_HAIR)
    _spiral_curl(pb, (2.4, +7.6, 96.0), +1.0, "head", P_HAIR)

    # Lush layered back hair cascading behind her shoulders
    w_hb = pb.one_bone("hair_back", 1)[0]
    for sy in (-1.0, -0.45, 0.0, 0.45, 1.0):
        pts = np.array([
            [-3.8 + abs(sy) * 1.4, sy * 7.2, 96.0],
            [-6.4 + abs(sy) * 1.6, sy * 9.2, 88.5],
            [-6.8 + abs(sy) * 1.2, sy * 10.6, 81.5],
            [-4.6 + abs(sy) * 1.0, sy * 9.6, 76.5],
        ])
        add_tube(pb, pts, [3.2, 3.6, 3.4, 2.2], [3.0, 3.4, 3.2, 2.0], [w_hb] * 4, P_HAIR, nu=14)

    # ------------------------------------------------------------------ 9. ARMS & GIANT MANICURED HANDS (CLEAR OF SKIRT!)
    for sy, ba, bf, bh in (
        (+1.0, "arm_L", "forearm_L", "hand_L"),
        (-1.0, "arm_R", "forearm_R", "hand_R"),
    ):
        wrist = np.array([4.0, sy * 18.0, 50.5])
        arm_pts = np.array([
            [0.2,  sy * 10.6, 77.6],
            [0.1,  sy * 12.8, 72.8],
            [0.1,  sy * 14.6, 68.0],
            [0.2,  sy * 15.8, 63.4],  # Elbow cleanly clear of waist
            [1.4,  sy * 16.8, 58.8],
            [2.8,  sy * 17.5, 54.5],
            wrist,                    # Wrist cleanly outside flared skirt!
        ])
        arm_r = [3.15, 2.80, 2.50, 2.28, 2.15, 1.88, 1.68]
        arm_w = []
        for i in range(len(arm_pts)):
            w = np.zeros(len(pb.bones), float)
            if i == 0:
                w[pb.bone_id["chest"]] = 0.45
                w[pb.bone_id[ba]] = 0.55
            elif i <= 2:
                w[pb.bone_id[ba]] = 1.0
            elif i == 3:
                w[pb.bone_id[ba]] = 0.5
                w[pb.bone_id[bf]] = 0.5
            elif i <= 5:
                w[pb.bone_id[bf]] = 1.0
            else:
                w[pb.bone_id[bf]] = 0.45
                w[pb.bone_id[bh]] = 0.55
            arm_w.append(w)
        add_tube(pb, arm_pts, arm_r, arm_r, arm_w, P_FUR, nu=16, cap_start=True, cap_end=True)
        _add_hand(pb, sy, wrist, bh)

    # Build mesh & UV unwrap
    V, T, W, P, E, N, G = pb.build()
    face_tri = np.any(P[T] == P_FACE, axis=1)
    polka_tri = np.any(P[T] == P_POLKADOT, axis=1)
    boost = np.ones(len(T), float)
    boost[face_tri] = 2.4
    boost[polka_tri] = 1.8
    UV, _ = unwrap(V, T, G, boost)

    # ------------------------------------------------------------------ 10. 1000%-ACCURATE PROCEDURAL TEXTURE PAINT!
    FUR_HI    = np.array([244.0, 246.0, 250.0])
    FUR_LO    = np.array([186.0, 190.0, 198.0])
    HAIR_HI   = np.array([252.0, 229.0, 152.0])
    HAIR_MID  = np.array([232.0, 204.0, 124.0])
    HAIR_LO   = np.array([174.0, 157.0, 101.0])
    DRESS_HI  = np.array([192.0,   8.0,  14.0])
    DRESS_LO  = np.array([118.0,   2.0,   8.0])
    WAIST_HI  = np.array([148.0,   4.0,  10.0])
    WAIST_LO  = np.array([ 88.0,   2.0,   6.0])
    LIP_HI    = np.array([222.0,  12.0,  22.0])
    LIP_LO    = np.array([140.0,   2.0,   8.0])
    EYESHADOW = np.array([204.0,   8.0,  14.0])
    EYE_BLUE  = np.array([  0.0, 153.0, 255.0])
    EYE_DARK  = np.array([ 14.0,  16.0,  22.0])
    BROW_COL  = np.array([224.0, 192.0, 104.0])
    NOSE_HI   = np.array([248.0, 148.0, 168.0])
    NOSE_LO   = np.array([206.0,  96.0, 120.0])
    TONGUE_HI = np.array([224.0, 118.0, 134.0])
    TONGUE_LO = np.array([168.0,  74.0,  90.0])
    MOUTH_DK  = np.array([ 76.0,  34.0,  42.0])
    TEETH_COL = np.array([250.0, 250.0, 254.0])
    EAR_DK    = np.array([138.0, 140.0, 148.0])
    BAUBLE_HI = np.array([214.0,  10.0,  14.0])
    BAUBLE_LO = np.array([116.0,   2.0,   6.0])
    BUTTON_HI = np.array([ 64.0,  64.0,  72.0])
    BUTTON_LO = np.array([ 22.0,  22.0,  26.0])
    PETTI_HI  = np.array([248.0, 244.0, 238.0])
    PETTI_LO  = np.array([210.0, 202.0, 196.0])
    HEEL_HI   = np.array([196.0,  10.0,  18.0])
    HEEL_LO   = np.array([104.0,   2.0,   8.0])
    NAIL_HI   = np.array([218.0,  10.0,  18.0])
    NAIL_LO   = np.array([132.0,   2.0,   8.0])

    ey = 3.15
    ez = hc[2] + 1.05

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.50, float)

        if kind == P_FUR or kind == P_FACE:
            up_t = smoothstep(-0.45, 0.72, n[:, 2])
            fur_grain = noise3(p, 1.4, seed=11) * 0.05
            col = mix(FUR_LO, FUR_HI, 0.45 + 0.55 * up_t - fur_grain)
            h = 0.50 + fur_grain * 0.35

            if kind == P_FACE:
                front = smoothstep(hc[0] + 1.8, hc[0] + 3.4, p[:, 0])
                for sy in (-1.0, 1.0):
                    # Sleek sultry half-lidded feline almond eye (exact to clean_idle.png!)
                    dy = (p[:, 1] - sy * ey) / 2.25
                    dz_raw = p[:, 2] - ez
                    # Slight feline cat-eye tilt upward at outer corners
                    dz_s = dz_raw - 0.14 * (p[:, 1] - sy * ey) * sy
                    # Lower curve & flat sultry half-closed upper lid!
                    d_low = np.sqrt(dy * dy + (dz_s / 1.02) ** 2)
                    under_top_lid = 1.0 - smoothstep(0.18, 0.34, dz_s)
                    sclera = (1.0 - smoothstep(0.76, 0.90, d_low)) * under_top_lid * front
                    # Crisp winged dark eyeliner outlining bottom & outer wing
                    liner_ring = (1.0 - smoothstep(0.88, 1.08, d_low)) * (1.0 - smoothstep(0.32, 0.50, dz_s)) * front

                    # Vivid sky-blue iris peeking cleanly from under sultry red upper lid
                    di = np.sqrt(((p[:, 1] - sy * (ey - 0.10)) / 1.15) ** 2 + ((p[:, 2] - (ez - 0.25)) / 0.92) ** 2)
                    iris = (1.0 - smoothstep(0.78, 0.94, di)) * sclera
                    dp = np.sqrt(((p[:, 1] - sy * (ey - 0.08)) / 0.50) ** 2 + ((p[:, 2] - (ez - 0.28)) / 0.48) ** 2)
                    pupil = (1.0 - smoothstep(0.68, 0.90, dp)) * iris
                    dc = np.sqrt(((p[:, 1] - sy * (ey - 0.42)) / 0.28) ** 2 + ((p[:, 2] - (ez - 0.02)) / 0.25) ** 2)
                    catch = (1.0 - smoothstep(0.65, 1.0, dc)) * iris

                    # Bold crimson-red sultry eyeshadow band resting right across top of eye!
                    lid_band = smoothstep(0.18, 0.34, dz_s) * (1.0 - smoothstep(0.82, 1.02, dz_s))
                    lid_x = 1.0 - smoothstep(0.88, 1.12, np.abs(dy))
                    lid = lid_band * lid_x * front
                    # Thin dark lash line right between red lid and blue eye
                    lash = smoothstep(0.12, 0.22, dz_s) * (1.0 - smoothstep(0.28, 0.38, dz_s)) * lid_x * front

                    # Warm butter-blonde arched eyebrow cleanly above eyeshadow
                    dz_br = (p[:, 2] - (ez + 1.85)) / 0.34 - 0.10 * (dy * sy)
                    dy_br = (p[:, 1] - sy * (ey + 0.02)) / 2.05
                    brow = (1.0 - smoothstep(0.75, 1.0, np.sqrt(dy_br * dy_br + dz_br * dz_br))) * front

                    col = mix(col, EYE_DARK, liner_ring)
                    col = mix(col, np.array([252.0, 253.0, 255.0]), sclera)
                    col = mix(col, EYE_BLUE, iris)
                    col = mix(col, EYE_DARK, pupil)
                    col = mix(col, np.array([255.0, 255.0, 255.0]), catch * 0.92)
                    col = mix(col, EYESHADOW, lid)
                    col = mix(col, EYE_DARK, lash)
                    col = mix(col, BROW_COL, brow)

                # Iconic tiny dark beauty mark mole under her LEFT eye (`+Y`, viewer's right!)
                dm = np.sqrt(((p[:, 1] - (+4.35)) / 0.27) ** 2 + ((p[:, 2] - (ez - 1.55)) / 0.27) ** 2)
                mole = (1.0 - smoothstep(0.65, 1.0, dm)) * front
                col = mix(col, EYE_DARK, mole)

                # Dark shading inside the carved upper mouth pocket
                mouth_sh = (
                    smoothstep(hc[0] + 1.6, hc[0] + 4.2, p[:, 0])
                    * (1.0 - smoothstep(2.6, 4.1, np.abs(p[:, 1])))
                    * (1.0 - smoothstep(hc[2] - 3.3, hc[2] - 2.3, p[:, 2]))
                )
                col = mix(col, MOUTH_DK, mouth_sh * 0.92)

        elif kind == P_NOSE:
            col = mix(NOSE_LO, NOSE_HI, 0.35 + 0.65 * smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.56
        elif kind == P_LIP:
            col = mix(LIP_LO, LIP_HI, 0.35 + 0.65 * smoothstep(-0.3, 0.75, n[:, 2] + 0.35 * n[:, 0]))
            h = 0.64
        elif kind == P_TEETH:
            col = mix(np.array([224.0, 224.0, 232.0]), TEETH_COL, 0.5 + 0.5 * smoothstep(-0.3, 0.6, n[:, 0]))
            h = 0.60
        elif kind == P_TONGUE:
            col = mix(TONGUE_LO, TONGUE_HI, 0.35 + 0.65 * smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.52
        elif kind == P_MOUTH_IN:
            col = np.broadcast_to(MOUTH_DK, (len(p), 3)).copy()
            h = 0.42
        elif kind == P_EAR_IN:
            col = mix(EAR_DK, FUR_LO, 0.3 + 0.5 * smoothstep(-0.2, 0.7, n[:, 2]))
            h = 0.46
        elif kind == P_BAUBLE:
            col = mix(BAUBLE_LO, BAUBLE_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.8, n[:, 2] + 0.3 * n[:, 0]))
            h = 0.74
        elif kind == P_HAIR:
            strand = np.sin(p[:, 0] * 2.1 + p[:, 1] * 2.6 + noise3(p, 2.5, seed=29) * 3.0) * 0.5 + 0.5
            up_t = smoothstep(-0.4, 0.75, n[:, 2])
            base_h = mix(HAIR_LO, HAIR_MID, up_t)
            col = mix(base_h, HAIR_HI, 0.48 + 0.42 * strand * (0.4 + 0.6 * up_t))
            h = 0.52 + 0.14 * strand
        elif kind == P_DRESS_HI:
            weave = noise3(p, 1.2, seed=41) * 0.07
            col = mix(DRESS_LO, DRESS_HI, 0.42 + 0.58 * smoothstep(-0.35, 0.78, n[:, 2]) - weave)
            h = 0.55 + weave * 0.5
        elif kind == P_DRESS_WAIST:
            weave = noise3(p, 1.2, seed=43) * 0.07
            col = mix(WAIST_LO, WAIST_HI, 0.36 + 0.64 * smoothstep(-0.35, 0.78, n[:, 2]) - weave)
            h = 0.54 + weave * 0.5
        elif kind == P_POLKADOT:
            cell = 1.45
            row = np.floor(p[:, 2] / cell)
            gy_s = ((p[:, 1] + 0.5 * cell * (row % 2)) / cell) - np.floor((p[:, 1] + 0.5 * cell * (row % 2)) / cell) - 0.5
            gz = (p[:, 2] / cell) - np.floor(p[:, 2] / cell) - 0.5
            dot_m = 1.0 - smoothstep(0.21, 0.27, np.sqrt(gy_s * gy_s + gz * gz))
            col = mix(np.array([26.0, 26.0, 32.0]), np.array([248.0, 248.0, 252.0]), dot_m)
            h = 0.52 + 0.06 * dot_m
        elif kind == P_BUTTON:
            col = mix(BUTTON_LO, BUTTON_HI, 0.35 + 0.65 * smoothstep(-0.2, 0.8, n[:, 2] + 0.35 * n[:, 0]))
            h = 0.70
        elif kind == P_PETTICOAT:
            col = mix(PETTI_LO, PETTI_HI, 0.35 + 0.65 * smoothstep(-0.3, 0.7, n[:, 2]))
            h = 0.52
        elif kind == P_HEEL:
            col = mix(HEEL_LO, HEEL_HI, 0.30 + 0.70 * smoothstep(-0.3, 0.8, n[:, 2] + 0.35 * n[:, 0]))
            h = 0.74
        elif kind == P_NAIL:
            col = mix(NAIL_LO, NAIL_HI, 0.35 + 0.65 * smoothstep(-0.2, 0.8, n[:, 2] + 0.3 * n[:, 0]))
            h = 0.75

        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, bg_col=(244, 246, 250), bump_strength=2.2)

    # ------------------------------------------------------------------ 11. COMPILE TO models/tbmg/housewife/hungry_housewife.mdl
    scale = 2.45
    model_name = "hungry_housewife"
    model_rel = "models/tbmg/housewife"
    model_out = os.path.join(REPO, *model_rel.split("/"))
    mat_out = os.path.join(REPO, "materials", *model_rel.split("/"))
    work = os.path.join(os.environ.get("TEMP", HERE), "tbmg_housewife_build")
    for d in (work, model_out, mat_out):
        os.makedirs(d, exist_ok=True)

    mat_name = f"{model_name}_skin"
    norm_name = f"{model_name}_normal"
    albedo.save(os.path.join(work, f"{mat_name}.png"))
    write_vtf(os.path.join(mat_out, f"{mat_name}.vtf"), albedo.convert("RGBA"), compress=True)
    write_vtf(os.path.join(mat_out, f"{norm_name}.vtf"), normal, compress=False)

    vmt_params = {
        "$basetexture": f"{model_rel}/{mat_name}",
        "$bumpmap": f"{model_rel}/{norm_name}",
        "$halflambert": 1,
        "$phong": 1,
        "$phongexponent": 22,
        "$phongboost": 0.90,
        "$phongfresnelranges": "[0.18 0.55 1.0]",
        "$rimlight": 1,
        "$rimlightexponent": 4,
        "$rimlightboost": 0.42,
    }
    with open(os.path.join(mat_out, f"{mat_name}.vmt"), "w", newline="\n") as f:
        f.write('"VertexLitGeneric"\n{\n')
        for k, v in vmt_params.items():
            f.write(f'\t"{k}" "{v}"\n')
        f.write("}\n")

    out = _nodes(bones, scale) + ["triangles"]
    Vs = V * scale
    UV_norm = UV / TEX
    links = []
    for w in W:
        ids = np.nonzero(w > 0.005)[0]
        if len(ids) == 0:
            links.append("0 1 0 1.0000")
            continue
        ids = ids[np.argsort(-w[ids])][:3]
        tot = w[ids].sum()
        links.append("%d %d %s" % (ids[0], len(ids), " ".join("%d %.4f" % (i, w[i] / tot) for i in ids)))
    head_s = ["%.4f %.4f %.4f %.4f %.4f %.4f" % (*v, *n) for v, n in zip(Vs, N)]
    for t, uv in zip(T.tolist(), UV_norm):
        out.append(mat_name)
        for k in range(3):
            i = t[k]
            bone, rest = links[i].split(" ", 1)
            out.append("%s %s %.5f %.5f %s" % (bone, head_s[i], uv[k][0], 1.0 - uv[k][1], rest))
    out.append("end")
    with open(os.path.join(work, "body.smd"), "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")
    with open(os.path.join(work, "ref.smd"), "w", newline="\n") as f:
        f.write("\n".join(_nodes(bones, scale)) + "\n")

    lo, hi = (V.min(0) - 24) * scale, (V.max(0) + 24) * scale
    qc = [
        f'$modelname "tbmg/housewife/{model_name}.mdl"',
        f'$cdmaterials "{model_rel}/"',
        '$surfaceprop "flesh"',
        '$body "body" "body.smd"',
        "$bbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$cbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        f"$illumposition 0 0 {55.0 * scale:.0f}",
        '$sequence "idle" "ref.smd" fps 1',
    ]
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")

    r = subprocess.run([STUDIOMDL, "-game", GAME, "-nop4", os.path.join(work, "model.qc")], capture_output=True, text=True, cwd=work)
    built_dir = os.path.join(GAME, *model_rel.split("/"))
    mdl_src = os.path.join(built_dir, f"{model_name}.mdl")
    if r.returncode != 0 or not os.path.isfile(mdl_src):
        print(r.stdout[-4000:], r.stderr[-1000:])
        raise SystemExit("studiomdl failed for hungry_housewife!")

    for ext in (".mdl", ".vvd", ".dx90.vtx"):
        src = os.path.join(built_dir, model_name + ext)
        dst = os.path.join(model_out, model_name + ext)
        shutil.copyfile(src, dst)
        if os.path.exists(src):
            os.remove(src)
    try:
        if os.path.isdir(built_dir) and not os.listdir(built_dir):
            os.rmdir(built_dir)
    except OSError:
        pass

    lua_out = [
        "-- Generated by tools/housewife/build_housewife.py",
        "if SERVER then AddCSLuaFile() end",
        "",
        "TBMG_HUNGRY_HOUSEWIFE_BONES = {",
    ]
    for name, parent, j in bones:
        lua_out.append('    { "%s", "%s", %.2f, %.2f, %.2f },' % ((name, parent or "") + tuple(np.array(j, float) * scale)))
    lua_out.append("}")
    lua_out.append(f"TBMG_HUNGRY_HOUSEWIFE_SCALE = {scale:.3f}")
    lua_path = os.path.join(REPO, "lua", "autorun", "sh_tbmg_hungry_housewife_bones.lua")
    with open(lua_path, "w", newline="\n") as f:
        f.write("\n".join(lua_out) + "\n")

    print(f"SUCCESS! Compiled {os.path.join(model_out, model_name + '.mdl')} ({len(V)} verts, {len(T)} tris, {len(bones)} bones, height={((V[:,2].max() - V[:,2].min()) * scale):.1f}u)")

    # ------------------------------------------------------------------ 12. RENDER MULTI-ANGLE VERIFICATION SHEET
    shots = [
        ({}, 0.0, 5.0, 210.0, (0.0, 0.0, 56.0)),
        ({
            "jaw": (38.0, 0.0, 0.0),
            "arm_R": (-58.0, 14.0, -10.0),
            "forearm_R": (-28.0, 0.0, 0.0),
            "arm_L": (12.0, -12.0, 8.0),
            "thigh_L": (-16.0, 0.0, 0.0),
            "shin_L": (18.0, 0.0, 0.0),
            "thigh_R": (12.0, 0.0, 0.0),
        }, 32.0, 10.0, 210.0, (0.0, 0.0, 56.0)),
        ({}, 6.0, 2.0, 62.0, (1.0, 0.0, 86.0)),
        ({"jaw": (38.0, 0.0, 0.0), "head": (-5.0, 0.0, 0.0)}, -8.0, -3.0, 56.0, (2.0, 0.0, 91.0)),
        ({}, 145.0, 8.0, 210.0, (0.0, 0.0, 56.0)),
    ]
    preview_out = os.path.join(work, "hungry_housewife_preview.png")
    render_sheet(bones, V, N, W, T, UV_norm, albedo, shots, preview_out, panel_w=340, panel_h=440)
    art_dir = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e"
    art_preview = os.path.join(art_dir, "hungry_housewife_preview.png")
    shutil.copyfile(preview_out, art_preview)
    strip = Image.open(preview_out).convert("RGBA")
    portrait = strip.crop((2 * 340, 20, 3 * 340, 360)).resize((256, 256), Image.LANCZOS)
    ent_icon_dir = os.path.join(REPO, "materials", "entities")
    os.makedirs(ent_icon_dir, exist_ok=True)
    portrait.save(os.path.join(ent_icon_dir, "ent_tbmg_hungry_housewife.png"))
    portrait.save(os.path.join(ent_icon_dir, "tbmg_hungry_housewife.png"))
    print(f"Preview saved: {art_preview}")


if __name__ == "__main__":
    build_hungry_housewife()
