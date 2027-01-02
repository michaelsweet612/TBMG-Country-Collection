"""Build Echidna Wars DX Slugs, Worms & Larvae 3D models:
  1) delta      - Cute pale butter-cream slug with peach-tan back & twin dark eye-stalks
  2) lambda     - Lime-green inverted-teardrop slug with stubby feet & curved spit spout
  3) worm       - Giant segmented terracotta-brown burrowing worm w/ 4-petal maw & tongue
  4) honey_worm - Plump pastel lilac-pink pearled hive caterpillar/larva w/ magenta head

    python tools/echidna/build_slugs_and_worms.py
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
    add_tube,
    bake_textures,
    compile_model,
    mix,
    noise3,
    render_auto_sheet as render_sheet,
    rot_axis,
    save_spawn_icon as _save_icon,
    smoothstep,
    unwrap,
)


# ===================================================================== 1. DELTA
def build_delta():
    P_BODY, P_STALK, P_TAIL = 0, 1, 2
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("body", "root", (0.0, 0.0, 10.0)),
        ("head", "body", (5.0, 0.0, 20.0)),
    ]
    pb = PartBuilder(bones)

    # Plump pear-like cute slug torso leaning slightly forward toward +X (exact match to delta.png!)
    def delta_deform(local):
        x, y, z = local[:, 0], local[:, 1], local[:, 2]
        # Flatten bottom cleanly on z = -12
        zn = z / 12.5
        taper_top = 1.0 - 0.34 * smoothstep(-0.2, 0.95, zn)
        x2 = x * taper_top + 3.2 * smoothstep(0.1, 0.9, zn)
        y2 = y * (1.0 - 0.25 * smoothstep(-0.1, 0.95, zn))
        z2 = np.where(z < -9.5, -9.5 + (z + 9.5) * 0.28, z)
        return np.stack([x2, y2, z2], 1)

    def delta_w(V):
        w = np.zeros((len(V), len(bones)), float)
        t = smoothstep(14.0, 22.0, V[:, 2])
        w[:, 1] = 1.0 - t
        w[:, 2] = t
        return w

    add_ellipsoid(
        pb,
        (0.0, 0.0, 11.2),
        (12.2, 10.8, 12.5),
        "body",
        P_BODY,
        deform_fn=delta_deform,
        weights_fn=delta_w,
        nu=32,
        nv=20,
    )

    # Rounded snout/head bump jutting gently at front-top (distinct cute neck tuck!)
    add_ellipsoid(pb, (6.4, 0.0, 20.4), (7.6, 6.8, 6.2), "head", P_BODY, nu=24, nv=16)

    # Stubby cute peach tail nub at rear-bottom (-X)
    add_ellipsoid(pb, (-11.6, 0.0, 3.6), (4.4, 4.0, 3.2), "body", P_TAIL, nu=18, nv=12)

    # Two dark-brown eye-stalk nubs on top of head (exact to delta.png!)
    for sy in (-1.0, 1.0):
        add_spike(
            pb,
            (4.8, sy * 3.8, 25.2),
            (0.15, sy * 0.14, 1.0),
            length=5.6,
            radius_x=1.45,
            radius_y=1.35,
            bone="head",
            paint=P_STALK,
            curve_dir=(0.4, 0.0, 0.0),
            curve_amt=0.9,
            nu=12,
            ns=7,
        )
        # Tiny glossy dark eye bead at stalk base-front
        add_ellipsoid(pb, (5.5, sy * 3.9, 28.0), (1.35, 1.25, 1.6), "head", P_STALK, nu=12, nv=8)

    V, T, W, P, E, N, G = pb.build()
    boost = np.ones(len(T), float)
    UV, _ = unwrap(V, T, G, boost)

    CREAM_LIGHT = np.array([255.0, 244.0, 212.0])
    CREAM_MID = np.array([248.0, 224.0, 182.0])
    PEACH_BACK = np.array([224.0, 158.0, 122.0])
    PEACH_SHADE = np.array([196.0, 124.0, 92.0])
    SPOT_BROWN = np.array([148.0, 94.0, 62.0])
    STALK_DARK = np.array([56.0, 40.0, 30.0])
    STALK_TIP = np.array([112.0, 88.0, 68.0])
    SHINE_WHITE = np.array([255.0, 253.0, 244.0])

    def paint_fn(kind, p, n, ex):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_BODY:
            # Cream belly/front, warm peach-tan back & underside rim (exact to delta.png!)
            back_t = smoothstep(2.0, -9.5, p[:, 0])
            low_t = smoothstep(5.5, 1.5, p[:, 2])
            col = mix(CREAM_LIGHT, CREAM_MID, smoothstep(0.6, -0.5, n[:, 2]) * 0.55)
            col = mix(col, PEACH_BACK, np.maximum(back_t * 0.88, low_t * 0.65))
            col = mix(col, PEACH_SHADE, back_t * smoothstep(-0.1, -0.8, n[:, 0]) * 0.5)
            # Soft caramel dorsal spots
            sp = noise3(p, 4.5, 19)
            spot_m = smoothstep(0.73, 0.83, sp) * back_t * smoothstep(5.0, 18.0, p[:, 2])
            col = mix(col, SPOT_BROWN, spot_m * 0.65)
            # Iconic glossy forehead highlight patch (delta.png!)
            hd = np.sqrt(((p[:, 0] - 6.8) / 4.2) ** 2 + ((p[:, 1]) / 3.8) ** 2 + ((p[:, 2] - 24.4) / 2.6) ** 2)
            col = mix(col, SHINE_WHITE, (1.0 - smoothstep(0.4, 1.0, hd)) * 0.72)
            h = 0.50 + noise3(p, 3.0, 7) * 0.03
        elif kind == P_TAIL:
            col = mix(PEACH_BACK, CREAM_MID, smoothstep(0.0, 0.8, n[:, 2]) * 0.5)
            h = 0.48
        else:
            col = mix(STALK_DARK, STALK_TIP, smoothstep(25.5, 30.2, p[:, 2]))
            h = 0.58
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, CREAM_MID, bump_strength=1.8)
    compile_model("delta", "TBMG_DELTA", bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=28, phong_boost=1.2, illum_z=14)
    prev = os.path.join(r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch", "preview_delta.png")
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(26, 30, 38), views=[
        ("Front 3/4", 35, 18, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 18, {}),
        ("Pounce Pose", 48, 20, {"body": (-22, 0, 0), "head": (18, 0, 0)}),
    ])
    _save_icon(prev, "delta")


# ===================================================================== 2. LAMBDA
def build_lambda():
    P_BODY, P_NOZZLE, P_FOOT = 0, 1, 2
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("body", "root", (0.0, 0.0, 11.0)),
        ("neck", "body", (0.0, 0.0, 24.0)),
        ("spout", "neck", (4.0, 0.0, 33.0)),
        ("foot_L", "root", (2.0, 5.5, 4.0)),
        ("foot_R", "root", (2.0, -5.5, 4.0)),
    ]
    pb = PartBuilder(bones)

    # Inverted teardrop lime-green body curving smoothly up into a forward trumpet nozzle (exact to lambda.png!)
    ctrl = np.array([
        [0.0, 0.0, 3.8],
        [0.0, 0.0, 9.5],
        [-0.4, 0.0, 16.5],
        [-0.8, 0.0, 23.0],
        [0.4, 0.0, 29.0],
        [4.2, 0.0, 33.2],
        [9.8, 0.0, 33.8],
        [12.8, 0.0, 33.0],
    ])
    radii_x = np.array([8.8, 11.4, 9.2, 6.0, 3.5, 2.6, 2.5, 3.3])
    radii_y = np.array([8.4, 10.6, 8.6, 5.8, 3.4, 2.6, 2.5, 3.3])
    ts = np.linspace(0.0, 1.0, 34)
    # Catmull-Rom / smooth interpolation along ctrl
    u_ctrl = np.linspace(0.0, 1.0, len(ctrl))
    centers = np.stack([np.interp(ts, u_ctrl, ctrl[:, k]) for k in range(3)], 1)
    # Smooth centers slightly
    for _ in range(3):
        centers[1:-1] = 0.25 * centers[:-2] + 0.5 * centers[1:-1] + 0.25 * centers[2:]
    rx = np.interp(ts, u_ctrl, radii_x)
    ry = np.interp(ts, u_ctrl, radii_y)

    w_rings = []
    for s in ts:
        w = np.zeros(len(bones), float)
        if s < 0.55:
            t = smoothstep(0.32, 0.55, s)
            w[1] = 1.0 - t
            w[2] = t
        else:
            t = smoothstep(0.58, 0.84, s)
            w[2] = 1.0 - t
            w[3] = t
        w_rings.append(w)

    def paint_sel(V, S, TH):
        return np.where(S > 0.94, P_NOZZLE, P_BODY)

    add_tube(pb, centers, rx, ry, w_rings, paint_sel, nu=28, cap_start=True, cap_end=True, up_hint=(0.0, 1.0, 0.0))

    # Recessed dark green spit nozzle rim & inner throat disc at front tip!
    add_ellipsoid(pb, (13.3, 0.0, 33.0), (1.3, 2.4, 2.4), "spout", P_NOZZLE, nu=16, nv=10)

    # Two cute stubby walking feet (exact to lambda.png!)
    for sy, bname in ((1.0, "foot_L"), (-1.0, "foot_R")):
        add_ellipsoid(pb, (1.5, sy * 5.6, 2.8), (4.2, 3.2, 3.4), bname, P_FOOT, nu=16, nv=10)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    LIME_BRIGHT = np.array([186.0, 246.0, 108.0])
    LIME_MID = np.array([154.0, 224.0, 74.0])
    LIME_SHADE = np.array([112.0, 178.0, 52.0])
    NOZZLE_DARK = np.array([72.0, 128.0, 34.0])
    NOZZLE_RIM = np.array([148.0, 218.0, 72.0])

    def paint_fn(kind, p, n, ex):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_BODY:
            up_t = smoothstep(-0.5, 0.75, n[:, 2])
            col = mix(LIME_SHADE, LIME_BRIGHT, 0.28 + 0.72 * up_t)
            # Subtle bottom green belly band shade (exact to lambda.png!)
            low_m = smoothstep(10.5, 4.0, p[:, 2]) * smoothstep(3.5, -5.0, p[:, 0])
            col = mix(col, LIME_SHADE, low_m * 0.55)
            h = 0.50 + noise3(p, 3.2, 11) * 0.03
        elif kind == P_FOOT:
            col = mix(LIME_SHADE, LIME_MID, smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.48
        else:
            # Recessed dark-olive spit orifice facing +X
            front_t = smoothstep(0.45, 0.92, n[:, 0])
            col = mix(NOZZLE_RIM, NOZZLE_DARK, front_t)
            h = 0.42 - 0.18 * front_t
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, LIME_MID, bump_strength=2.0)
    compile_model("lambda", "TBMG_LAMBDA", bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=32, phong_boost=1.3, illum_z=18)
    prev = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_lambda.png"
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(26, 30, 38), views=[
        ("Front 3/4", 35, 16, {}),
        ("Side Profile", 90, 6, {}),
        ("Rear 3/4", -135, 16, {}),
        ("Spit Pose", 48, 16, {"neck": (-18, 0, 0), "spout": (26, 0, 0)}),
    ])
    _save_icon(prev, "lambda")


# ===================================================================== 3. WORM
def build_worm():
    P_SKIN, P_MAW, P_FANG, P_TONGUE, P_ROCK = 0, 1, 2, 3, 4
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("seg1", "root", (-4.0, 0.0, 14.0)),
        ("seg2", "seg1", (-18.0, 0.0, 38.0)),
        ("seg3", "seg2", (-14.0, 0.0, 64.0)),
        ("head", "seg3", (12.0, 0.0, 66.0)),
        ("tongue", "head", (22.0, 0.0, 56.0)),
    ]
    pb = PartBuilder(bones)

    # Arched C-shaped giant terracotta-tan segmented worm emerging from pebble collar (exact to worm.png!)
    ctrl = np.array([
        [6.0, 0.0, 2.0],
        [-2.0, 0.0, 14.0],
        [-16.0, 0.0, 28.0],
        [-22.0, 0.0, 48.0],
        [-12.0, 0.0, 67.0],
        [6.0, 0.0, 71.0],
        [19.0, 0.0, 62.0],
        [23.0, 0.0, 52.0],
    ])
    u_c = np.linspace(0.0, 1.0, len(ctrl))
    ts = np.linspace(0.0, 1.0, 46)
    centers = np.stack([np.interp(ts, u_c, ctrl[:, k]) for k in range(3)], 1)
    for _ in range(3):
        centers[1:-1] = 0.25 * centers[:-2] + 0.5 * centers[1:-1] + 0.25 * centers[2:]

    # Bulging organic worm rings with slight pinch between segments
    base_r = np.interp(ts, [0.0, 0.18, 0.55, 0.85, 1.0], [21.0, 19.5, 15.8, 15.0, 12.6])
    ring_wave = 1.0 + 0.08 * np.sin(ts * math.pi * 12.0)
    rx = base_r * ring_wave
    ry = base_r * ring_wave * 0.96

    w_rings = []
    for s in ts:
        w = np.zeros(len(bones), float)
        if s < 0.28:
            t = smoothstep(0.05, 0.28, s)
            w[0] = 1.0 - t
            w[1] = t
        elif s < 0.56:
            t = smoothstep(0.28, 0.56, s)
            w[1] = 1.0 - t
            w[2] = t
        elif s < 0.80:
            t = smoothstep(0.56, 0.80, s)
            w[2] = 1.0 - t
            w[3] = t
        else:
            t = smoothstep(0.80, 0.96, s)
            w[3] = 1.0 - t
            w[4] = t
        w_rings.append(w)

    add_tube(
        pb,
        centers,
        rx,
        ry,
        w_rings,
        lambda V, S, TH: np.where(S > 0.955, P_MAW, P_SKIN),
        extra_fn=lambda V, S, TH: S,
        nu=28,
        cap_start=True,
        cap_end=True,
        up_hint=(0.0, 1.0, 0.0),
    )

    # 4-petal flowering mouth flaps + 4 dark curved fang-mandibles (exact to worm.png & fighting_momnus.png!)
    maw_c = np.array([23.2, 0.0, 51.8])
    maw_dir = np.array([0.45, 0.0, -0.89])
    maw_dir /= np.linalg.norm(maw_dir)
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        rad_dir = np.array([math.cos(ang) * 0.89, math.sin(ang), math.cos(ang) * 0.45])
        rad_dir /= np.linalg.norm(rad_dir)
        base = maw_c + rad_dir * 8.2 - maw_dir * 2.5
        # Fleshy petal lobe
        add_spike(pb, base, maw_dir * 0.8 + rad_dir * 0.45, 10.5, 4.6, 3.0, "head", P_SKIN, curve_dir=rad_dir, curve_amt=2.8, nu=10, ns=6)
        # Sharp dark chitinous mandible inside petal
        add_spike(pb, base + maw_dir * 1.5 - rad_dir * 1.6, maw_dir * 0.95 + rad_dir * 0.15, 9.5, 1.6, 1.3, "head", P_FANG, curve_dir=-rad_dir, curve_amt=2.4, nu=10, ns=6)

    # Long extensible glossy pink tongue emerging from dark maw!
    t_pts = np.array([
        [22.0, 0.0, 54.0],
        [26.0, 0.0, 47.0],
        [32.5, 0.0, 42.5],
        [39.5, 0.0, 42.0],
    ])
    t_w = [pb.one_bone("tongue", 1)[0]] * len(t_pts)
    add_tube(pb, t_pts, [3.2, 2.8, 2.3, 1.4], [2.4, 2.1, 1.7, 1.0], t_w, P_TONGUE, nu=14, cap_start=True, cap_end=True)

    # Mossy olive-beige pebble/rubble burrow ring around base (exact to worm.png!)
    rng = np.random.RandomState(42)
    for k in range(12):
        ang = k * (2.0 * math.pi / 12.0) + rng.uniform(-0.12, 0.12)
        dist = 23.0 + rng.uniform(-2.5, 3.0)
        rc = (4.0 + math.cos(ang) * dist, math.sin(ang) * dist, rng.uniform(3.2, 6.2))
        rr = (rng.uniform(5.2, 8.0), rng.uniform(4.6, 7.2), rng.uniform(3.8, 6.0))
        add_ellipsoid(pb, rc, rr, "root", P_ROCK, rot=rot_axis((0, 0, 1), math.degrees(ang)), nu=12, nv=8)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    SKIN_HI = np.array([224.0, 178.0, 146.0])
    SKIN_MID = np.array([196.0, 140.0, 108.0])
    SKIN_CRE = np.array([134.0, 84.0, 62.0])
    SKIN_GLOSS = np.array([242.0, 212.0, 192.0])
    MAW_DARK = np.array([48.0, 16.0, 22.0])
    FANG_DARK = np.array([38.0, 32.0, 24.0])
    TONGUE_PINK = np.array([232.0, 108.0, 132.0])
    TONGUE_DEEP = np.array([178.0, 64.0, 88.0])
    ROCK_LIGHT = np.array([192.0, 194.0, 146.0])
    ROCK_MOSS = np.array([118.0, 126.0, 86.0])
    ROCK_DARK = np.array([62.0, 64.0, 48.0])

    def paint_fn(kind, p, n, ex):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_SKIN:
            up_t = smoothstep(-0.4, 0.78, n[:, 2])
            crease = smoothstep(0.65, 0.96, np.abs(np.sin(ex * math.pi * 6.0)))
            col = mix(SKIN_MID, SKIN_HI, up_t)
            col = mix(col, SKIN_CRE, (1.0 - crease) * 0.58)
            # Wet sheen speckles along arched upper rings (worm.png!)
            wet = smoothstep(0.76, 0.86, noise3(p, 5.5, 23)) * up_t
            col = mix(col, SKIN_GLOSS, wet * 0.65)
            # Tiny dark sensory pores along lower flank
            pores = smoothstep(0.84, 0.90, noise3(p, 2.8, 31)) * smoothstep(0.4, -0.3, n[:, 2])
            col = mix(col, SKIN_CRE * 0.65, pores * 0.7)
            h = 0.52 + crease * 0.14 - pores * 0.12
        elif kind == P_MAW:
            col = mix(MAW_DARK, TONGUE_DEEP, smoothstep(0.2, 0.8, noise3(p, 3.0, 5)) * 0.35)
            h = 0.35
        elif kind == P_FANG:
            col = mix(FANG_DARK, np.array([96.0, 88.0, 72.0]), smoothstep(0.5, 1.0, ex))
            h = 0.65
        elif kind == P_TONGUE:
            col = mix(TONGUE_DEEP, TONGUE_PINK, 0.35 + 0.65 * smoothstep(-0.3, 0.7, n[:, 2]))
            h = 0.54
        else:
            ns = noise3(p, 4.0, 9)
            up_t = smoothstep(-0.2, 0.75, n[:, 2])
            col = mix(ROCK_DARK, ROCK_MOSS, 0.25 + 0.75 * up_t)
            col = mix(col, ROCK_LIGHT, smoothstep(0.45, 0.78, ns) * up_t * 0.85)
            h = 0.45 + ns * 0.25
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, SKIN_MID, bump_strength=2.6)
    compile_model("worm", "TBMG_WORM", bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=22, phong_boost=1.0, illum_z=38)
    prev = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_worm.png"
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(26, 30, 38), views=[
        ("Front 3/4", 35, 18, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 20, {}),
        ("Tongue Lash", 42, 16, {"seg2": (12, 0, 0), "head": (-14, 0, 0)}),
    ])
    _save_icon(prev, "worm")


# ===================================================================== 4. HONEY WORM
def build_honey_worm():
    P_BODY, P_PEARL, P_HEAD, P_FOOT = 0, 1, 2, 3
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("rear", "root", (-18.0, 0.0, 11.0)),
        ("mid", "root", (0.0, 0.0, 17.5)),
        ("front", "mid", (16.0, 0.0, 13.0)),
        ("head", "front", (24.0, 0.0, 9.5)),
    ]
    pb = PartBuilder(bones)

    # Plump arched pastel orchid-lavender/lilac-pink caterpillar (exact match to honey_worm_and_bee.jpg!)
    ctrl = np.array([
        [-25.0, 0.0, 7.5],
        [-19.0, 0.0, 12.5],
        [-8.0, 0.0, 17.8],
        [4.0, 0.0, 18.2],
        [15.0, 0.0, 14.5],
        [23.5, 0.0, 9.8],
    ])
    u_c = np.linspace(0.0, 1.0, len(ctrl))
    ts = np.linspace(0.0, 1.0, 42)
    centers = np.stack([np.interp(ts, u_c, ctrl[:, k]) for k in range(3)], 1)
    for _ in range(3):
        centers[1:-1] = 0.25 * centers[:-2] + 0.5 * centers[1:-1] + 0.25 * centers[2:]

    seg_bulge = 1.0 + 0.10 * np.sin(ts * math.pi * 10.0)
    base_r = np.interp(ts, [0.0, 0.15, 0.50, 0.85, 1.0], [7.2, 10.2, 11.6, 10.2, 7.4]) * seg_bulge

    w_rings = []
    for s in ts:
        w = np.zeros(len(bones), float)
        if s < 0.35:
            t = smoothstep(0.08, 0.35, s)
            w[1] = 1.0 - t
            w[2] = t
        elif s < 0.72:
            t = smoothstep(0.35, 0.72, s)
            w[2] = 1.0 - t
            w[3] = t
        else:
            t = smoothstep(0.72, 0.94, s)
            w[3] = 1.0 - t
            w[4] = t
        w_rings.append(w)

    add_tube(
        pb,
        centers,
        base_r,
        base_r * 0.94,
        w_rings,
        lambda V, S, TH: np.where(S > 0.88, P_HEAD, P_BODY),
        extra_fn=lambda V, S, TH: S,
        nu=24,
        cap_start=True,
        cap_end=True,
        up_hint=(0.0, 0.0, 1.0),
    )

    # Rounded deeper magenta-violet snout/head cap & two tiny glossy eyes
    add_ellipsoid(pb, (25.4, 0.0, 9.2), (6.4, 6.2, 5.8), "head", P_HEAD, nu=20, nv=14)

    # Glossy white/pale-pink bulbous pearls studding every segment ring (iconic honey_worm_and_bee.jpg look!)
    for idx in (4, 10, 16, 22, 28, 34):
        c = centers[idx]
        r = base_r[idx]
        s = ts[idx]
        bname = "rear" if s < 0.30 else ("mid" if s < 0.65 else "front")
        for ang_deg in (-65, -22, 22, 65):
            a = math.radians(ang_deg)
            pos = c + np.array([0.0, math.sin(a) * (r * 0.92), math.cos(a) * (r * 0.90)])
            add_ellipsoid(pb, pos, (2.6, 2.4, 2.4), bname, P_PEARL, nu=10, nv=7)

    # Tiny stubby white caterpillar prolegs underneath
    for sx, bname in ((-17.0, "rear"), (-8.0, "mid"), (3.0, "mid"), (13.0, "front")):
        for sy in (-1.0, 1.0):
            add_ellipsoid(pb, (sx, sy * 5.8, 3.8), (2.4, 2.0, 3.6), bname, P_FOOT, nu=10, nv=7)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    LILAC_HI = np.array([232.0, 184.0, 228.0])
    LILAC_MID = np.array([204.0, 134.0, 198.0])
    LILAC_CRE = np.array([154.0, 82.0, 152.0])
    PEARL_WHITE = np.array([255.0, 246.0, 252.0])
    PEARL_PINK = np.array([242.0, 210.0, 236.0])
    HEAD_MAG = np.array([182.0, 68.0, 148.0])
    HEAD_DARK = np.array([124.0, 34.0, 102.0])
    EYE_DARK = np.array([42.0, 18.0, 44.0])

    def paint_fn(kind, p, n, ex):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_BODY:
            up_t = smoothstep(-0.35, 0.78, n[:, 2])
            ring = smoothstep(0.35, 0.92, np.abs(np.sin(ex * math.pi * 5.0)))
            col = mix(LILAC_MID, LILAC_HI, up_t)
            col = mix(col, LILAC_CRE, (1.0 - ring) * 0.55)
            h = 0.50 + ring * 0.12
        elif kind == P_PEARL:
            col = mix(PEARL_PINK, PEARL_WHITE, 0.35 + 0.65 * smoothstep(-0.2, 0.75, n[:, 2]))
            h = 0.68
        elif kind == P_FOOT:
            col = mix(PEARL_PINK, PEARL_WHITE, 0.5)
            h = 0.48
        else:
            up_t = smoothstep(-0.3, 0.75, n[:, 2])
            col = mix(HEAD_DARK, HEAD_MAG, 0.3 + 0.7 * up_t)
            # Cute dark glossy eyes on snout sides
            for sy in (-1.0, 1.0):
                d = np.sqrt(((p[:, 0] - 29.0) / 1.8) ** 2 + ((p[:, 1] - sy * 3.6) / 1.5) ** 2 + ((p[:, 2] - 11.2) / 1.5) ** 2)
                col = mix(col, EYE_DARK, 1.0 - smoothstep(0.7, 1.0, d))
            h = 0.54
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, LILAC_MID, bump_strength=2.2)
    compile_model("honey_worm", "TBMG_HONEY_WORM", bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=36, phong_boost=1.4, illum_z=16)
    prev = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_honey_worm.png"
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(26, 30, 38), views=[
        ("Front 3/4", 35, 18, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 18, {}),
        ("Lunge Arch", 45, 16, {"mid": (-14, 0, 0), "front": (20, 0, 0)}),
    ])
    _save_icon(prev, "honey_worm")


if __name__ == "__main__":
    build_delta()
    build_lambda()
    build_worm()
    build_honey_worm()
