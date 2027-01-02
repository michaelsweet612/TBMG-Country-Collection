"""Build Echidna Wars DX Bees & Harpies 3D models (leaves Queen Bee untouched!):
  1) honey_bee   - Small ~44u hovering hive minion (orange hair, charcoal wings, white fur cuffs, NO spear)
  2) killer_bee  - UPGRADED ~68u royal hive guard wielding her iconic Golden Honey-Spear / Lance!
  3) harpy       - ~62u agile bird-girl (spiky hot-pink hair, huge lime-green/yellow wings, pink talons)
  4) queen_harpy - ~82u regal aerial commander (beige-gold hair, purple/gold feather crown, emerald-violet wings)

    python tools/echidna/build_bees_and_harpies.py
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (
    PartBuilder,
    REPO,
    TEX,
    add_ellipsoid,
    add_spike,
    add_thin_plate,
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


# ===================================================================== SHARED BEE BUILDER
def _build_bee_unit(model_name, lua_global, scale_u, with_spear):
    (
        P_SKIN,
        P_HAIR,
        P_PLUM,
        P_FUR,
        P_ABD,
        P_WING,
        P_SPEAR_SHAFT,
        P_SPEAR_BLADE,
    ) = range(8)

    S = scale_u
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("body", "root", (0.0, 0.0, 24.0 * S)),
        ("head", "body", (1.5 * S, 0.0, 35.0 * S)),
        ("wing_L", "body", (-4.5 * S, 4.5 * S, 30.0 * S)),
        ("wing_R", "body", (-4.5 * S, -4.5 * S, 30.0 * S)),
        ("abdomen", "body", (-6.0 * S, 0.0, 20.0 * S)),
        ("arm_R", "body", (1.0 * S, -6.2 * S, 29.0 * S)),
        ("arm_L", "body", (1.0 * S, 6.2 * S, 29.0 * S)),
    ]
    if with_spear:
        bones.append(("spear", "arm_R", (10.0 * S, -8.0 * S, 27.0 * S)))

    pb = PartBuilder(bones)

    # Torso & SFW dark-plum & gold-trimmed hive tunic/corset
    add_ellipsoid(pb, (0.5 * S, 0.0, 26.2 * S), (4.6 * S, 5.2 * S, 6.6 * S), "body", P_PLUM, nu=22, nv=14)
    # Fluffy cream-white wool neck collar & waist ruff (exact to honey_bee.png & boss_stage2.webp!)
    add_ellipsoid(pb, (1.2 * S, 0.0, 31.4 * S), (5.0 * S, 5.8 * S, 2.3 * S), "body", P_FUR, nu=20, nv=10)
    add_ellipsoid(pb, (-0.2 * S, 0.0, 20.2 * S), (5.6 * S, 6.0 * S, 2.8 * S), "body", P_FUR, nu=20, nv=10)

    # Head + rosy anime face
    hc = (1.8 * S, 0.0, 37.8 * S)
    add_ellipsoid(pb, hc, (6.0 * S, 6.0 * S, 6.2 * S), "head", P_SKIN, nu=26, nv=16)
    # Bright orange fluffy spiky hair dome + side bangs + back tufts
    add_ellipsoid(pb, (0.4 * S, 0.0, 39.6 * S), (6.8 * S, 6.8 * S, 5.8 * S), "head", P_HAIR, nu=24, nv=14)
    for sy in (-1.0, 1.0):
        add_spike(pb, (3.2 * S, sy * 4.2 * S, 41.2 * S), (0.35, sy * 0.45, -0.82), 7.8 * S, 2.4 * S, 1.8 * S, "head", P_HAIR, nu=10, ns=6)
        add_spike(pb, (-1.8 * S, sy * 4.8 * S, 39.2 * S), (-0.55, sy * 0.55, -0.55), 8.2 * S, 2.6 * S, 2.0 * S, "head", P_HAIR, nu=10, ns=6)
        # Twin dark-plum top hair buns + long bent segmented antennae (exact to honey_bee.png!)
        add_ellipsoid(pb, (0.6 * S, sy * 4.4 * S, 44.2 * S), (2.7 * S, 2.4 * S, 2.2 * S), "head", P_PLUM, nu=14, nv=10)
        ant_pts = np.array([
            [1.0 * S, sy * 4.2 * S, 45.2 * S],
            [2.4 * S, sy * 5.0 * S, 51.2 * S],
            [6.4 * S, sy * 6.0 * S, 53.0 * S],
            [9.8 * S, sy * 6.6 * S, 51.6 * S],
        ])
        add_tube(pb, ant_pts, [1.05 * S, 0.85 * S, 0.95 * S, 1.2 * S], [1.05 * S, 0.85 * S, 0.95 * S, 1.2 * S], [pb.one_bone("head", 1)[0]] * 4, P_PLUM, nu=10)

    # Arms with fluffy white wristbands + dark gloves/skin
    for sy, bname in ((1.0, "arm_L"), (-1.0, "arm_R")):
        if with_spear and sy < 0:
            arm_pts = np.array([[0.5 * S, -5.6 * S, 29.0 * S], [5.5 * S, -7.8 * S, 28.0 * S], [10.5 * S, -8.2 * S, 27.2 * S]])
        else:
            arm_pts = np.array([[0.5 * S, sy * 5.6 * S, 29.0 * S], [3.6 * S, sy * 6.4 * S, 23.8 * S], [6.6 * S, sy * 5.8 * S, 21.0 * S]])
        add_tube(pb, arm_pts, [1.7 * S, 1.45 * S, 1.35 * S], [1.7 * S, 1.45 * S, 1.35 * S], [pb.one_bone(bname, 1)[0]] * 3, P_SKIN, nu=12)
        add_ellipsoid(pb, arm_pts[-1] * 0.85 + arm_pts[-2] * 0.15, (2.2 * S, 2.2 * S, 1.8 * S), bname, P_FUR, nu=12, nv=8)
        add_ellipsoid(pb, arm_pts[-1], (1.8 * S, 1.7 * S, 1.7 * S), bname, P_SKIN, nu=12, nv=8)

    # Slender legs in dark-plum tights + white wool boot cuffs + pointed dark boots
    for sy in (-1.0, 1.0):
        leg_pts = np.array([
            [0.4 * S, sy * 2.8 * S, 19.6 * S],
            [2.4 * S, sy * 3.2 * S, 12.6 * S],
            [-1.6 * S, sy * 3.4 * S, 6.2 * S],
            [-0.4 * S, sy * 3.4 * S, 2.0 * S],
        ])
        add_tube(pb, leg_pts, [2.3 * S, 1.85 * S, 1.55 * S, 1.15 * S], [2.2 * S, 1.8 * S, 1.5 * S, 1.1 * S], [pb.one_bone("body", 1)[0]] * 4, P_PLUM, nu=12)
        add_ellipsoid(pb, (-0.8 * S, sy * 3.4 * S, 7.2 * S), (2.5 * S, 2.5 * S, 1.9 * S), "body", P_FUR, nu=12, nv=8)

    # Striped orange-amber bee abdomen (compact for Honey Bee, larger curved guard abdomen for Killer Bee!)
    abd_scale = 1.32 if with_spear else 0.92
    abd_pts = np.array([
        [-4.5 * S, 0.0, 20.5 * S],
        [-10.8 * S * abd_scale, 0.0, 19.5 * S],
        [-17.2 * S * abd_scale, 0.0, 17.2 * S],
        [-22.0 * S * abd_scale, 0.0, 13.8 * S],
    ])
    abd_r = np.array([4.8, 7.6, 7.0, 3.2]) * S * abd_scale
    add_tube(pb, abd_pts, abd_r, abd_r * 0.92, [pb.one_bone("abdomen", 1)[0]] * 4, P_ABD, extra_fn=lambda V, S2, TH: S2, nu=20)
    # Sharp dark stinger tip on Killer Bee
    if with_spear:
        add_spike(pb, abd_pts[-1], (-0.75, 0.0, -0.66), 6.2 * S, 1.5 * S, 1.4 * S, "abdomen", P_PLUM, nu=10, ns=5)

    # Charcoal-slate translucent-looking sculpted bee wing pairs
    for sy, bname in ((1.0, "wing_L"), (-1.0, "wing_R")):
        nr, nc = 7, 6
        grid = np.zeros((nr, nc, 3), float)
        for i in range(nr):
            u = i / (nr - 1)
            for j in range(nc):
                v = j / (nc - 1)
                span = (17.0 if with_spear else 14.5) * S * u
                chord = (7.2 if with_spear else 6.0) * S * math.sin(u * math.pi * 0.85 + 0.15) * (v - 0.35)
                grid[i, j] = [
                    (-4.8 * S - span * 0.82 + chord * 0.25),
                    sy * (4.6 * S + span * 0.56),
                    (30.5 * S + span * 0.44 + chord * 0.95),
                ]
        add_thin_plate(pb, grid, 0.9 * S, bname, P_WING)

    # ICONIC KILLER BEE GOLDEN HONEY-SPEAR / LANCE (exact match to boss_stage2.webp!)
    if with_spear:
        shaft_pts = np.array([
            [-14.0 * S, -8.2 * S, 27.0 * S],
            [10.0 * S, -8.2 * S, 27.2 * S],
            [31.0 * S, -8.2 * S, 27.4 * S],
        ])
        add_tube(pb, shaft_pts, [1.0 * S, 1.05 * S, 1.15 * S], [1.0 * S, 1.05 * S, 1.15 * S], [pb.one_bone("spear", 1)[0]] * 3, P_SPEAR_SHAFT, nu=12)
        # Decorative pommel orb at rear
        add_ellipsoid(pb, (-15.0 * S, -8.2 * S, 27.0 * S), (2.2 * S, 2.2 * S, 2.2 * S), "spear", P_SPEAR_SHAFT, nu=12, nv=8)
        # Flared golden honeycomb crossguard collar
        add_ellipsoid(pb, (31.5 * S, -8.2 * S, 27.4 * S), (2.8 * S, 3.6 * S, 3.6 * S), "spear", P_SPEAR_BLADE, nu=14, nv=10)
        # Long faceted golden stinger spearhead!
        add_spike(pb, (32.2 * S, -8.2 * S, 27.4 * S), (1.0, 0.0, 0.0), 18.5 * S, 3.2 * S, 2.4 * S, "spear", P_SPEAR_BLADE, nu=8, ns=6)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    SKIN_BASE = np.array([248.0, 206.0, 188.0])
    SKIN_SHADE = np.array([218.0, 162.0, 146.0])
    BLUSH = np.array([244.0, 142.0, 148.0])
    HAIR_HI = np.array([255.0, 186.0, 62.0])
    HAIR_MID = np.array([240.0, 142.0, 34.0])
    PLUM_HI = np.array([104.0, 44.0, 78.0])
    PLUM_DARK = np.array([48.0, 18.0, 36.0])
    GOLD_TRIM = np.array([246.0, 182.0, 56.0])
    FUR_WHITE = np.array([254.0, 246.0, 242.0])
    FUR_CREAM = np.array([232.0, 212.0, 204.0])
    ABD_GOLD = np.array([252.0, 164.0, 52.0])
    ABD_STRIPE = np.array([154.0, 56.0, 22.0])
    WING_LIGHT = np.array([142.0, 146.0, 154.0])
    WING_DARK = np.array([82.0, 86.0, 94.0])
    EYE_DARK = np.array([42.0, 14.0, 32.0])
    EYE_WHITE = np.array([255.0, 250.0, 252.0])
    SHAFT_WHITE = np.array([244.0, 240.0, 232.0])
    SHAFT_GOLD = np.array([224.0, 178.0, 72.0])
    BLADE_BRIGHT = np.array([255.0, 218.0, 78.0])
    BLADE_AMBER = np.array([226.0, 134.0, 24.0])

    ex, ey, ez = hc[0] + 5.6 * S, 2.5 * S, hc[2] - 0.5 * S

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_SKIN:
            col = mix(SKIN_SHADE, SKIN_BASE, 0.35 + 0.65 * smoothstep(-0.35, 0.75, n[:, 2]))
            front = p[:, 0] > (hc[0] + 1.5 * S)
            for sy in (-1.0, 1.0):
                d = np.sqrt(((p[:, 1] - sy * ey) / (1.45 * S)) ** 2 + ((p[:, 2] - ez) / (1.75 * S)) ** 2)
                eye_m = (1.0 - smoothstep(0.80, 1.0, d)) * front
                dp = np.sqrt(((p[:, 1] - sy * (ey - 0.3 * S)) / (0.55 * S)) ** 2 + ((p[:, 2] - (ez + 0.35 * S)) / (0.65 * S)) ** 2)
                pup_m = (1.0 - smoothstep(0.7, 1.0, dp)) * eye_m
                db = np.sqrt(((p[:, 1] - sy * (ey * 1.35)) / (1.4 * S)) ** 2 + ((p[:, 2] - (ez - 1.9 * S)) / (0.9 * S)) ** 2)
                col = mix(col, BLUSH, (1.0 - smoothstep(0.2, 1.0, db)) * front * 0.52)
                col = mix(col, EYE_DARK, eye_m)
                col = mix(col, EYE_WHITE, pup_m)
            h = 0.50
        elif kind == P_HAIR:
            col = mix(HAIR_MID, HAIR_HI, smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.56 + noise3(p, 2.5, 4) * 0.08
        elif kind == P_PLUM:
            col = mix(PLUM_DARK, PLUM_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.8, n[:, 2]))
            stripe = smoothstep(0.7, 0.9, np.sin(p[:, 2] * (1.2 / S))) * smoothstep(21.0 * S, 24.0 * S, p[:, 2]) * smoothstep(31.0 * S, 28.0 * S, p[:, 2])
            col = mix(col, GOLD_TRIM, stripe * 0.78)
            h = 0.55
        elif kind == P_FUR:
            ns = noise3(p, 1.6, 17)
            col = mix(FUR_CREAM, FUR_WHITE, 0.35 + 0.65 * smoothstep(-0.2, 0.7, n[:, 2]))
            h = 0.58 + ns * 0.16
        elif kind == P_ABD:
            st = smoothstep(0.42, 0.68, np.sin(ex_v * math.pi * 7.0))
            col = mix(ABD_STRIPE, ABD_GOLD, st)
            col = mix(col * 0.82, col * 1.08, smoothstep(-0.4, 0.75, n[:, 2]))
            h = 0.52 + st * 0.12
        elif kind == P_WING:
            vein = smoothstep(0.75, 0.92, np.abs(np.sin(p[:, 2] * (1.5 / S) + p[:, 0] * (0.9 / S))))
            col = mix(WING_DARK, WING_LIGHT, 0.35 + 0.65 * smoothstep(-0.3, 0.7, n[:, 2]))
            col = mix(col, WING_DARK * 0.7, vein * 0.45)
            h = 0.48 + vein * 0.1
        elif kind == P_SPEAR_SHAFT:
            band = smoothstep(0.75, 0.92, np.abs(np.sin(p[:, 0] * 0.45)))
            col = mix(SHAFT_WHITE, SHAFT_GOLD, band * 0.55)
            h = 0.60
        else:
            col = mix(BLADE_AMBER, BLADE_BRIGHT, 0.3 + 0.7 * smoothstep(0.0, 1.0, ex_v))
            h = 0.72
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, PLUM_DARK, bump_strength=2.2)
    compile_model(model_name, lua_global, bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=26, phong_boost=1.05, illum_z=28 * S)
    prev = rf"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_{model_name}.png"
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(26, 22, 34), views=[
        ("Front 3/4", 35, 16, {"wing_L": (0, -16, 22), "wing_R": (0, 16, -22)}),
        ("Side Profile", 90, 8, {"wing_L": (0, -24, 28), "wing_R": (0, 24, -28)}),
        ("Rear 3/4", -135, 18, {"wing_L": (0, -12, 18), "wing_R": (0, 12, -18)}),
        ("Attack Pose", 45, 18, {"body": (24, 0, 0), "arm_R": (-16, 0, 0), "wing_L": (0, -28, 36), "wing_R": (0, 28, -36)}),
    ])
    _save_icon(prev, model_name)


# ===================================================================== SHARED HARPY BUILDER
def _build_harpy_unit(model_name, lua_global, scale_u, is_queen):
    P_SKIN, P_HAIR, P_FEATH_MAIN, P_FEATH_TIP, P_TALON, P_CROWN = range(6)
    S = scale_u
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("body", "root", (0.0, 0.0, 32.0 * S)),
        ("head", "body", (1.2 * S, 0.0, 47.0 * S)),
        ("wing_L", "body", (0.0, 6.2 * S, 41.0 * S)),
        ("wing_R", "body", (0.0, -6.2 * S, 41.0 * S)),
        ("leg_L", "body", (0.5 * S, 3.8 * S, 24.0 * S)),
        ("leg_R", "body", (0.5 * S, -3.8 * S, 24.0 * S)),
        ("tail_plume", "body", (-6.2 * S, 0.0, 26.0 * S)),
    ]
    pb = PartBuilder(bones)

    # Slender waist & upper torso + tasteful SFW feathered bodice halter & lush plumage skirt (exact to harpy.png!)
    add_ellipsoid(pb, (0.6 * S, 0.0, 36.2 * S), (4.6 * S, 5.4 * S, 7.6 * S), "body", P_SKIN, nu=22, nv=14)
    # Feathered halter bodice wrapping chest cleanly
    add_ellipsoid(pb, (1.4 * S, 0.0, 39.2 * S), (5.2 * S, 5.8 * S, 4.0 * S), "body", P_FEATH_MAIN, nu=22, nv=12)
    # Lush fluffy feathered lower skirt/pelvis plumage (exact bright lime plumage of harpy.png!)
    add_ellipsoid(pb, (-0.4 * S, 0.0, 26.6 * S), (8.2 * S, 9.2 * S, 7.4 * S), "body", P_FEATH_MAIN, nu=24, nv=14)

    # Sweeping tail feather fan
    for ang_deg in (-36, -18, 0, 18, 36):
        a = math.radians(ang_deg)
        flen = (22.0 if is_queen else 14.0) * S * (1.0 - 0.18 * abs(ang_deg) / 36.0)
        add_spike(
            pb,
            (-6.5 * S, math.sin(a) * 3.5 * S, 26.5 * S),
            (-math.cos(a) * 0.85, math.sin(a) * 0.52, -0.35),
            flen,
            2.6 * S,
            1.1 * S,
            "tail_plume",
            P_FEATH_TIP if (is_queen and abs(ang_deg) == 0) else P_FEATH_MAIN,
            nu=8,
            ns=6,
        )

    # Head + face
    hc = (1.5 * S, 0.0, 49.8 * S)
    add_ellipsoid(pb, hc, (6.0 * S, 5.8 * S, 6.2 * S), "head", P_SKIN, nu=26, nv=16)

    # Hair: spiky short hot-pink bob for Harpy / flowing warm beige-gold royal locks for Queen Harpy!
    add_ellipsoid(pb, (0.2 * S, 0.0, 51.6 * S), (6.9 * S, 6.8 * S, 5.9 * S), "head", P_HAIR, nu=24, nv=14)
    hair_spikes = [
        ((-2.4, 0.0, 55.2), (-0.85, 0.0, 0.45), 9.5),
        ((-3.5, 3.2, 53.6), (-0.82, 0.45, 0.25), 9.0),
        ((-3.5, -3.2, 53.6), (-0.82, -0.45, 0.25), 9.0),
        ((2.2, 4.4, 51.6), (0.25, 0.42, -0.86), 9.2 if not is_queen else 16.0),
        ((2.2, -4.4, 51.6), (0.25, -0.42, -0.86), 9.2 if not is_queen else 16.0),
        ((-3.2, 0.0, 50.0), (-0.42, 0.0, -0.90), 8.5 if not is_queen else 19.5),
    ]
    for bp, dr, ln in hair_spikes:
        add_spike(pb, tuple(v * S for v in bp), dr, ln * S, 2.5 * S, 1.9 * S, "head", P_HAIR, nu=10, ns=6)

    # Queen Harpy ornate purple-leaf & gold feather crown!
    if is_queen:
        for k in range(7):
            ang = math.radians(-80 + k * (160 / 6))
            base = (hc[0] + math.cos(ang) * 5.2 * S, math.sin(ang) * 5.2 * S, hc[2] + 5.2 * S)
            h_len = (9.5 if k == 3 else (7.6 if k in (2, 4) else 5.8)) * S
            add_spike(pb, base, (math.cos(ang) * 0.35, math.sin(ang) * 0.35, 0.94), h_len, 1.8 * S, 1.0 * S, "head", P_CROWN, nu=8, ns=5)

    # ENORMOUS FEATHERED ARM-WINGS (no separate human hands — wings ARE her arms, exact to harpy.png!)
    wing_span = (39.0 if is_queen else 32.0) * S
    for sy, bname in ((1.0, "wing_L"), (-1.0, "wing_R")):
        # Thick feathered wing-arm leading edge
        arm_pts = np.array([
            [0.2 * S, sy * 5.5 * S, 41.2 * S],
            [-1.2 * S, sy * (5.5 * S + wing_span * 0.38), 35.5 * S],
            [-3.0 * S, sy * (5.5 * S + wing_span * 0.72), 27.0 * S],
            [-4.2 * S, sy * (5.5 * S + wing_span * 0.96), 19.5 * S],
        ])
        add_tube(pb, arm_pts, [3.6 * S, 3.8 * S, 3.2 * S, 2.0 * S], [2.6 * S, 2.8 * S, 2.2 * S, 1.4 * S], [pb.one_bone(bname, 1)[0]] * 4, P_FEATH_MAIN, nu=14)
        # Sculpted fan of 7 dramatic pointed primary & secondary flight feathers (lime -> yellow tip for Harpy, emerald -> gold/violet for Queen!)
        for f in range(7):
            ft = f / 6.0
            root_pt = arm_pts[1] * (1.0 - ft) + arm_pts[3] * ft
            f_dir = np.array([-0.15 - 0.12 * ft, sy * (0.42 + 0.45 * ft), -0.88 + 0.25 * ft])
            f_len = (19.0 + 9.0 * math.sin(ft * math.pi)) * S * (1.18 if is_queen else 1.0)
            add_spike(pb, root_pt, f_dir, f_len, 3.1 * S, 1.0 * S, bname, P_FEATH_TIP, curve_dir=(0.0, sy * 0.5, -0.5), curve_amt=2.5 * S, nu=8, ns=6)

    # Slender bird legs + 3-toed sharp curved talons (coral-pink for Harpy, gilded crimson-rose for Queen!)
    for sy, bname in ((1.0, "leg_L"), (-1.0, "leg_R")):
        lpts = np.array([
            [0.4 * S, sy * 3.8 * S, 24.0 * S],
            [2.4 * S, sy * 4.2 * S, 16.2 * S],
            [-1.2 * S, sy * 4.2 * S, 9.6 * S],
            [1.6 * S, sy * 4.2 * S, 4.2 * S],
        ])
        add_tube(pb, lpts, [2.1 * S, 1.5 * S, 1.25 * S, 1.15 * S], [2.1 * S, 1.5 * S, 1.25 * S, 1.15 * S], [pb.one_bone(bname, 1)[0]] * 4, P_TALON, nu=12)
        foot = lpts[-1]
        for td in ((0.85, 0.0, -0.55), (0.72, 0.48, -0.52), (0.72, -0.48, -0.52), (-0.75, 0.0, -0.62)):
            add_spike(pb, foot, td, 5.2 * S, 0.9 * S, 0.85 * S, bname, P_TALON, curve_dir=(0.0, 0.0, -1.0), curve_amt=1.6 * S, nu=8, ns=5)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    SKIN_BASE = np.array([250.0, 214.0, 194.0])
    SKIN_SHADE = np.array([218.0, 172.0, 154.0])
    if is_queen:
        HAIR_HI = np.array([242.0, 224.0, 176.0])
        HAIR_MID = np.array([204.0, 180.0, 128.0])
        F_MAIN_HI = np.array([56.0, 194.0, 148.0])
        F_MAIN_LO = np.array([28.0, 124.0, 96.0])
        F_TIP_HI = np.array([250.0, 216.0, 98.0])
        F_TIP_LO = np.array([154.0, 74.0, 196.0])
        TALON_HI = np.array([228.0, 82.0, 124.0])
        TALON_LO = np.array([152.0, 42.0, 78.0])
        EYE_COL = np.array([36.0, 188.0, 114.0])
        CROWN_PURP = np.array([142.0, 56.0, 192.0])
        CROWN_GOLD = np.array([248.0, 212.0, 96.0])
    else:
        HAIR_HI = np.array([255.0, 126.0, 178.0])
        HAIR_MID = np.array([228.0, 76.0, 132.0])
        F_MAIN_HI = np.array([186.0, 232.0, 24.0])
        F_MAIN_LO = np.array([134.0, 184.0, 14.0])
        F_TIP_HI = np.array([255.0, 246.0, 142.0])
        F_TIP_LO = np.array([184.0, 226.0, 32.0])
        TALON_HI = np.array([244.0, 112.0, 146.0])
        TALON_LO = np.array([196.0, 62.0, 96.0])
        EYE_COL = np.array([218.0, 34.0, 112.0])
        CROWN_PURP = F_MAIN_HI
        CROWN_GOLD = F_TIP_HI

    ey, ez = 2.4 * S, hc[2] - 0.4 * S

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_SKIN:
            col = mix(SKIN_SHADE, SKIN_BASE, 0.35 + 0.65 * smoothstep(-0.35, 0.75, n[:, 2]))
            front = p[:, 0] > (hc[0] + 1.5 * S)
            for sy in (-1.0, 1.0):
                d = np.sqrt(((p[:, 1] - sy * ey) / (1.5 * S)) ** 2 + ((p[:, 2] - ez) / (1.85 * S)) ** 2)
                eye_m = (1.0 - smoothstep(0.78, 1.0, d)) * front
                dp = np.sqrt(((p[:, 1] - sy * (ey - 0.25 * S)) / (0.65 * S)) ** 2 + ((p[:, 2] - (ez + 0.2 * S)) / (0.75 * S)) ** 2)
                pup_m = (1.0 - smoothstep(0.65, 1.0, dp)) * eye_m
                col = mix(col, EYE_COL, eye_m)
                col = mix(col, np.array([255.0, 250.0, 252.0]), pup_m * 0.75)
            h = 0.50
        elif kind == P_HAIR:
            col = mix(HAIR_MID, HAIR_HI, 0.3 + 0.7 * smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.56
        elif kind == P_FEATH_MAIN:
            barb = smoothstep(0.3, 0.85, np.abs(np.sin(p[:, 1] * (1.1 / S) + p[:, 2] * (0.9 / S))))
            col = mix(F_MAIN_LO, F_MAIN_HI, 0.28 + 0.72 * smoothstep(-0.3, 0.75, n[:, 2]))
            col = mix(col * 0.86, col * 1.06, barb)
            h = 0.54 + barb * 0.12
        elif kind == P_FEATH_TIP:
            col = mix(F_TIP_LO, F_TIP_HI, smoothstep(0.15, 0.85, ex_v))
            h = 0.58
        elif kind == P_TALON:
            col = mix(TALON_LO, TALON_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.75, n[:, 2]))
            h = 0.62
        else:
            col = mix(CROWN_PURP, CROWN_GOLD, smoothstep(0.45, 0.95, ex_v))
            h = 0.66
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, F_MAIN_LO, bump_strength=2.4)
    compile_model(model_name, lua_global, bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=20, phong_boost=0.85, illum_z=34 * S)
    prev = rf"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_{model_name}.png"
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(24, 28, 38), views=[
        ("Front 3/4", 35, 16, {"wing_L": (0, -8, 12), "wing_R": (0, 8, -12)}),
        ("Side Profile", 90, 8, {"wing_L": (0, -14, 18), "wing_R": (0, 14, -18)}),
        ("Rear 3/4", -135, 18, {}),
        ("Dive Talon", 42, 18, {"body": (22, 0, 0), "wing_L": (0, -28, 38), "wing_R": (0, 28, -38), "leg_L": (-32, 0, 0), "leg_R": (-32, 0, 0)}),
    ])
    _save_icon(prev, model_name)


if __name__ == "__main__":
    _build_bee_unit("honey_bee", "TBMG_HONEY_BEE", 0.92, with_spear=False)
    _build_bee_unit("killer_bee", "TBMG_KILLER_BEE", 1.32, with_spear=True)
    _build_harpy_unit("harpy", "TBMG_HARPY", 1.05, is_queen=False)
    _build_harpy_unit("queen_harpy", "TBMG_QUEEN_HARPY", 1.36, is_queen=True)
