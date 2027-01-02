"""Build Echidna Wars DX Lamia, Lamia Mage, & Arachne 3D models:
  1) lamia      - ~88u upright + 260u long rose-pink ringed snake tail, orange hair, pink eyes
  2) lamia_mage - ~94u upright + 290u long cobalt-blue ringed tail, lilac hair, gold crown/sash, arcane staff
  3) arachne    - ~78u tall spider-girl (silver-grey bob, 4 black spider eyes, huge obsidian abdomen w/ 5 hot-pink rear stripes, 6 articulated slate spider legs)

    python tools/echidna/build_lamias_and_arachne.py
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


# ===================================================================== SHARED LAMIA BUILDER
def _build_lamia_unit(model_name, lua_global, scale_u, is_mage):
    P_SKIN, P_HAIR, P_BODICE, P_GOLD, P_TAIL_TOP, P_TAIL_BELLY, P_STAFF, P_ORB = range(8)
    U = scale_u
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("coil_base", "root", (0.0, 0.0, 15.0 * U)),
        ("waist", "coil_base", (4.0 * U, 0.0, 42.0 * U)),
        ("torso", "waist", (5.0 * U, 0.0, 56.0 * U)),
        ("head", "torso", (5.5 * U, 0.0, 74.0 * U)),
        ("arm_R", "torso", (4.0 * U, -7.8 * U, 67.0 * U)),
        ("arm_L", "torso", (4.5 * U, 7.8 * U, 67.0 * U)),
        # Keep coil_base -> tail1 strictly in y=0 XZ plane so parallel-transport belly scutes NEVER roll-twist!
        ("tail1", "coil_base", (-32.0 * U, 0.0, 14.0 * U)),
        ("tail2", "tail1", (-78.0 * U, -28.0 * U, 12.5 * U)),
        ("tail3", "tail2", (-128.0 * U, -32.0 * U, 11.5 * U)),
        ("tail4", "tail3", (-166.0 * U, 14.0 * U, 10.0 * U)),
        ("tail5", "tail4", (-205.0 * U, 44.0 * U, 8.0 * U)),
    ]
    if is_mage:
        bones.append(("staff", "arm_L", (16.0 * U, 12.0 * U, 62.0 * U)))
    pb = PartBuilder(bones)

    # Long sweeping serpentine lower body (260u–290u sinuous tail, never cut off!)
    # Starts vertical at waist, curves cleanly in XZ plane onto the floor, then sweeps in graceful S-coils behind!
    ctrl = np.array([
        [4.0, 0.0, 44.0],
        [7.5, 0.0, 29.0],
        [4.5, 0.0, 16.0],
        [-14.0, 0.0, 14.5],
        [-40.0, 0.0, 13.8],
        [-76.0, -26.0, 12.5],
        [-126.0, -34.0, 11.5],
        [-164.0, 12.0, 10.0],
        [-202.0, 42.0, 8.2],
        [-242.0, 22.0, 5.2],
    ]) * U
    r_ctrl = np.array([8.8, 12.2, 14.2, 14.6, 13.8, 12.4, 10.6, 8.6, 6.0, 1.8]) * U
    u_c = np.linspace(0.0, 1.0, len(ctrl))
    ts = np.linspace(0.0, 1.0, 64)
    centers = np.stack([np.interp(ts, u_c, ctrl[:, k]) for k in range(3)], 1)
    for _ in range(3):
        centers[1:-1] = 0.25 * centers[:-2] + 0.5 * centers[1:-1] + 0.25 * centers[2:]
    rad = np.interp(ts, u_c, r_ctrl)

    tail_b = [2, 1, 7, 8, 9, 10, 11]  # waist -> coil_base -> tail1..5
    w_rings = []
    for s in ts:
        w = np.zeros(len(bones), float)
        pos_b = s * (len(tail_b) - 1)
        i0 = min(int(pos_b), len(tail_b) - 2)
        frac = pos_b - i0
        w[tail_b[i0]] = 1.0 - frac
        w[tail_b[i0 + 1]] = frac
        w_rings.append(w)

    # Front/underside is scute belly (`cos/sin` theta aligned cleanly by up_hint=(1,0,0) on vertical start -> (0,0,-1) on floor!)
    def tail_paint(V, S, TH):
        # At s=0 tangent is (0,0,-1); with up_hint=(1,0,0), `up` points +X at waist and smoothly transports to -Z on floor!
        return np.where(np.sin(TH) > 0.42, P_TAIL_BELLY, P_TAIL_TOP)

    add_tube(pb, centers, rad, rad * 0.92, w_rings, tail_paint, extra_fn=lambda V, S, TH: S, nu=26, cap_start=True, cap_end=True, up_hint=(1.0, 0.0, 0.0))

    # Humanoid upper body + tasteful SFW bodice & hip sash
    add_ellipsoid(pb, (4.8 * U, 0.0, 50.5 * U), (5.8 * U, 6.4 * U, 8.2 * U), "waist", P_SKIN, nu=22, nv=14)
    add_ellipsoid(pb, (5.5 * U, 0.0, 62.0 * U), (6.0 * U, 7.2 * U, 8.6 * U), "torso", P_SKIN, nu=24, nv=16)
    # SFW scale/mage bodice covering upper chest cleanly
    add_ellipsoid(pb, (6.4 * U, 0.0, 63.4 * U), (6.6 * U, 7.6 * U, 5.2 * U), "torso", P_BODICE, nu=24, nv=14)
    # Waist trim / gold hip sash & front mage drape (exact to lamia_mage.png & mage.png!)
    add_ellipsoid(pb, (5.0 * U, 0.0, 44.5 * U), (8.6 * U, 9.4 * U, 3.6 * U), "waist", P_GOLD if is_mage else P_BODICE, nu=24, nv=12)
    if is_mage:
        # Violet front loin-drape hanging cleanly over front white scutes
        nr, nc = 6, 5
        grid = np.zeros((nr, nc, 3), float)
        for i in range(nr):
            u = i / (nr - 1)
            for j in range(nc):
                v = (j / (nc - 1) - 0.5) * 2.0
                grid[i, j] = [(12.2 + 2.5 * math.sin(u * 2.2)) * U, v * 4.5 * U, (44.0 - u * 18.0) * U]
        add_thin_plate(pb, grid, 1.0 * U, "waist", P_BODICE)

    # Head + face + pointed ears (Lamia Mage has elfin ears & hoop earrings!)
    hc = (5.8 * U, 0.0, 77.5 * U)
    add_ellipsoid(pb, hc, (6.4 * U, 6.2 * U, 6.8 * U), "head", P_SKIN, nu=26, nv=16)
    # Long flowing loose hair (fiery orange for Lamia / lilac-purple for Lamia Mage!)
    add_ellipsoid(pb, (4.0 * U, 0.0, 79.4 * U), (7.4 * U, 7.6 * U, 6.6 * U), "head", P_HAIR, nu=24, nv=14)
    # Cascading hair curtain down back & shoulders
    for sy in (-1.0, 1.0):
        add_spike(pb, (3.2 * U, sy * 5.2 * U, 78.8 * U), (-0.18, sy * 0.25, -0.95), 21.0 * U, 3.2 * U, 2.2 * U, "head", P_HAIR, nu=10, ns=7)
        add_spike(pb, (0.2 * U, sy * 4.2 * U, 78.0 * U), (-0.34, sy * 0.16, -0.92), 29.0 * U, 4.2 * U, 2.8 * U, "head", P_HAIR, nu=10, ns=8)
    add_spike(pb, (-0.5 * U, 0.0, 78.2 * U), (-0.38, 0.0, -0.92), 32.0 * U, 5.8 * U, 3.0 * U, "head", P_HAIR, nu=12, ns=8)

    if is_mage:
        # Forehead gold circlet with pink gem + platinum hoop earrings!
        add_ellipsoid(pb, (11.6 * U, 0.0, 81.4 * U), (1.8 * U, 2.6 * U, 2.0 * U), "head", P_GOLD, nu=14, nv=10)
        add_ellipsoid(pb, (12.8 * U, 0.0, 81.4 * U), (0.9 * U, 1.1 * U, 1.2 * U), "head", P_ORB, nu=10, nv=8)
        for sy in (-1.0, 1.0):
            add_spike(pb, (5.5 * U, sy * 5.8 * U, 77.2 * U), (-0.15, sy * 0.95, 0.25), 4.6 * U, 1.3 * U, 0.9 * U, "head", P_SKIN, nu=8, ns=5)
            add_ellipsoid(pb, (5.2 * U, sy * 7.2 * U, 73.2 * U), (1.0 * U, 1.5 * U, 2.2 * U), "head", P_GOLD, nu=12, nv=8)

    # Arms (Lamia: hands poised at hips/ready; Lamia Mage: left hand holding arcane wand/staff!)
    for sy, bname in ((1.0, "arm_L"), (-1.0, "arm_R")):
        if is_mage and sy > 0:
            apts = np.array([[4.5 * U, 7.8 * U, 67.0 * U], [10.0 * U, 11.5 * U, 63.0 * U], [16.0 * U, 12.0 * U, 62.0 * U]])
        else:
            apts = np.array([[4.5 * U, sy * 7.8 * U, 67.0 * U], [5.8 * U, sy * 11.2 * U, 57.5 * U], [7.2 * U, sy * 8.2 * U, 48.5 * U]])
        add_tube(pb, apts, [2.2 * U, 1.8 * U, 1.6 * U], [2.2 * U, 1.8 * U, 1.6 * U], [pb.one_bone(bname, 1)[0]] * 3, P_SKIN, nu=12)
        if is_mage:
            # Gold armlet & wristband
            add_ellipsoid(pb, apts[1], (2.5 * U, 2.5 * U, 1.8 * U), bname, P_GOLD, nu=12, nv=8)
            add_ellipsoid(pb, apts[2], (2.3 * U, 2.3 * U, 1.6 * U), bname, P_GOLD, nu=12, nv=8)

    if is_mage:
        # Ornate Arcane Casting Staff/Wand held in left hand with glowing violet orb!
        spts = np.array([[14.0 * U, 12.0 * U, 36.0 * U], [16.0 * U, 12.0 * U, 62.0 * U], [18.5 * U, 12.0 * U, 86.0 * U]])
        add_tube(pb, spts, [1.2 * U, 1.3 * U, 1.5 * U], [1.2 * U, 1.3 * U, 1.5 * U], [pb.one_bone("staff", 1)[0]] * 3, P_STAFF, nu=12)
        # Crescent golden staff prongs framing a glowing pink-violet crystal orb
        for sy in (-1.0, 1.0):
            add_spike(pb, (18.5 * U, 12.0 * U, 85.0 * U), (0.0, sy * 0.72, 0.70), 9.5 * U, 1.3 * U, 1.1 * U, "staff", P_GOLD, curve_dir=(0.0, -sy, 0.4), curve_amt=3.5 * U, nu=8, ns=6)
        add_ellipsoid(pb, (18.5 * U, 12.0 * U, 92.5 * U), (4.6 * U, 4.6 * U, 4.6 * U), "staff", P_ORB, nu=18, nv=12)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    if is_mage:
        SKIN_HI = np.array([248.0, 224.0, 232.0])
        SKIN_LO = np.array([216.0, 184.0, 204.0])
        HAIR_HI = np.array([212.0, 146.0, 248.0])
        HAIR_LO = np.array([154.0, 88.0, 214.0])
        BODICE_HI = np.array([232.0, 218.0, 96.0])
        BODICE_LO = np.array([144.0, 92.0, 206.0])
        TAIL_BASE = np.array([56.0, 94.0, 228.0])
        TAIL_RING = np.array([124.0, 168.0, 252.0])
        TAIL_DARK = np.array([34.0, 56.0, 158.0])
        BELLY_HI = np.array([248.0, 248.0, 255.0])
        BELLY_LINE = np.array([186.0, 192.0, 222.0])
        EYE_COL = np.array([38.0, 142.0, 244.0])
    else:
        SKIN_HI = np.array([252.0, 218.0, 198.0])
        SKIN_LO = np.array([222.0, 174.0, 154.0])
        HAIR_HI = np.array([255.0, 174.0, 56.0])
        HAIR_LO = np.array([228.0, 114.0, 26.0])
        BODICE_HI = np.array([248.0, 128.0, 174.0])
        BODICE_LO = np.array([196.0, 68.0, 122.0])
        TAIL_BASE = np.array([246.0, 112.0, 164.0])
        TAIL_RING = np.array([255.0, 184.0, 216.0])
        TAIL_DARK = np.array([194.0, 64.0, 114.0])
        BELLY_HI = np.array([254.0, 244.0, 248.0])
        BELLY_LINE = np.array([218.0, 176.0, 194.0])
        EYE_COL = np.array([224.0, 42.0, 128.0])

    GOLD_HI = np.array([248.0, 224.0, 112.0])
    GOLD_LO = np.array([178.0, 144.0, 52.0])
    STAFF_COL = np.array([104.0, 74.0, 148.0])
    ORB_BRIGHT = np.array([255.0, 148.0, 255.0])
    ORB_CORE = np.array([216.0, 76.0, 248.0])

    ey, ez = 2.5 * U, hc[2] - 0.3 * U

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_SKIN:
            col = mix(SKIN_LO, SKIN_HI, 0.35 + 0.65 * smoothstep(-0.35, 0.75, n[:, 2]))
            front = p[:, 0] > (hc[0] + 1.5 * U)
            for sy in (-1.0, 1.0):
                d = np.sqrt(((p[:, 1] - sy * ey) / (1.55 * U)) ** 2 + ((p[:, 2] - ez) / (1.9 * U)) ** 2)
                eye_m = (1.0 - smoothstep(0.78, 1.0, d)) * front
                dp = np.sqrt(((p[:, 1] - sy * (ey - 0.25 * U)) / (0.62 * U)) ** 2 + ((p[:, 2] - (ez + 0.25 * U)) / (0.72 * U)) ** 2)
                pup_m = (1.0 - smoothstep(0.65, 1.0, dp)) * eye_m
                col = mix(col, EYE_COL, eye_m)
                col = mix(col, np.array([255.0, 252.0, 255.0]), pup_m * 0.85)
            h = 0.50
        elif kind == P_HAIR:
            col = mix(HAIR_LO, HAIR_HI, 0.3 + 0.7 * smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.56
        elif kind == P_BODICE:
            col = mix(BODICE_LO, BODICE_HI, 0.35 + 0.65 * smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.58
        elif kind == P_GOLD:
            col = mix(GOLD_LO, GOLD_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.8, n[:, 2]))
            h = 0.66
        elif kind == P_TAIL_TOP:
            up_t = smoothstep(-0.35, 0.75, n[:, 2])
            col = mix(TAIL_DARK, TAIL_BASE, 0.3 + 0.7 * up_t)
            # Iconic pale oval rings/ocelli along the snake tail (exact to lamia.png & lamia_mage.png!)
            u_r = np.sin(ex_v * math.pi * 16.0)
            v_r = np.sin(p[:, 2] * (0.35 / U) + p[:, 1] * (0.22 / U))
            ring_d = np.sqrt(u_r * u_r + v_r * v_r)
            ring_m = smoothstep(0.50, 0.64, ring_d) * (1.0 - smoothstep(0.76, 0.90, ring_d))
            col = mix(col, TAIL_RING, ring_m * 0.88)
            h = 0.52 + ring_m * 0.08
        elif kind == P_TAIL_BELLY:
            scute = smoothstep(0.80, 0.96, np.abs(np.sin(ex_v * math.pi * 34.0)))
            col = mix(BELLY_HI, BELLY_LINE, scute * 0.68)
            h = 0.54 - scute * 0.14
        elif kind == P_STAFF:
            col = mix(STAFF_COL * 0.7, STAFF_COL * 1.2, smoothstep(-0.3, 0.7, n[:, 2]))
            h = 0.62
        else:
            col = mix(ORB_CORE, ORB_BRIGHT, 0.35 + 0.65 * smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.75
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, TAIL_DARK, bump_strength=2.3)
    compile_model(model_name, lua_global, bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=26, phong_boost=1.0, illum_z=45 * U)
    prev = rf"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_{model_name}.png"
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(22, 20, 34), views=[
        ("Front 3/4", 35, 22, {}),
        ("Side Profile", 90, 14, {}),
        ("Rear 3/4", -135, 24, {}),
        ("Tail Coil", 50, 22, {"torso": (12, 0, 0), "tail2": (0, 18, 0), "tail4": (0, -24, 0)}),
    ])
    _save_icon(prev, model_name)


# ===================================================================== 3. ARACHNE
def build_arachne():
    P_SKIN, P_HAIR, P_CHITIN, P_ABDOMEN, P_LEG, P_SPIDER_EYE = range(6)
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("thorax", "root", (0.0, 0.0, 28.0)),
        ("abdomen", "thorax", (-18.0, 0.0, 36.0)),
        ("torso", "thorax", (14.0, 0.0, 44.0)),
        ("head", "torso", (15.0, 0.0, 66.0)),
        ("arm_L", "torso", (13.0, 8.2, 59.0)),
        ("arm_R", "torso", (13.0, -8.2, 59.0)),
        ("leg_FL", "thorax", (14.0, 11.0, 30.0)),
        ("leg_FR", "thorax", (14.0, -11.0, 30.0)),
        ("leg_ML", "thorax", (0.0, 13.0, 30.0)),
        ("leg_MR", "thorax", (0.0, -13.0, 30.0)),
        ("leg_BL", "thorax", (-12.0, 12.0, 30.0)),
        ("leg_BR", "thorax", (-12.0, -12.0, 30.0)),
    ]
    pb = PartBuilder(bones)

    # Dark slate-grey cephalothorax connecting human waist to colossal spider abdomen (exact to arachne.png!)
    add_ellipsoid(pb, (6.0, 0.0, 32.0), (16.5, 13.5, 12.5), "thorax", P_CHITIN, nu=24, nv=16)

    # HUGE glossy obsidian-black spider abdomen with 5 vertical hot-pink stripes at rear (exact to arachne.png!)
    add_ellipsoid(pb, (-24.0, 0.0, 37.5), (27.5, 22.5, 21.5), "abdomen", P_ABDOMEN, nu=32, nv=20)

    # Pale peach upper humanoid body rising cleanly from front of cephalothorax + SFW charcoal/pink spider corset
    add_ellipsoid(pb, (14.5, 0.0, 46.5), (6.0, 6.6, 8.5), "torso", P_SKIN, nu=22, nv=14)
    add_ellipsoid(pb, (15.0, 0.0, 56.5), (6.4, 7.6, 8.4), "torso", P_CHITIN, nu=22, nv=14)

    # Head + face + silver-grey bob hair + 2 BIG glossy black spider-eyes perched on forehead (exact to arachne.png!)
    hc = (15.5, 0.0, 70.0)
    add_ellipsoid(pb, hc, (6.6, 6.4, 6.8), "head", P_SKIN, nu=26, nv=16)
    add_ellipsoid(pb, (13.6, 0.0, 71.8), (7.6, 7.6, 6.6), "head", P_HAIR, nu=24, nv=14)
    for sy in (-1.0, 1.0):
        add_spike(pb, (12.0, sy * 5.6, 71.0), (-0.42, sy * 0.45, -0.78), 11.5, 3.2, 2.2, "head", P_HAIR, nu=10, ns=6)
        # Upper outer large glossy black spider eyes on brow/crown (4 total spider eyes with the 2 face eyes!)
        add_ellipsoid(pb, (16.8, sy * 5.6, 75.8), (2.7, 2.6, 2.6), "head", P_SPIDER_EYE, nu=14, nv=10)
        add_ellipsoid(pb, (20.4, sy * 2.8, 74.6), (1.9, 1.8, 1.8), "head", P_SPIDER_EYE, nu=12, nv=8)

    # Crossed/poised human arms (8 limbs total with the 6 spider legs — exact wiki trivia!)
    for sy, bname in ((1.0, "arm_L"), (-1.0, "arm_R")):
        apts = np.array([[13.5, sy * 8.0, 59.0], [18.5, sy * 9.5, 51.5], [22.2, sy * 4.2, 52.0]])
        add_tube(pb, apts, [2.2, 1.85, 1.65], [2.2, 1.85, 1.65], [pb.one_bone(bname, 1)[0]] * 3, P_SKIN, nu=12)

    # 6 ARTICULATED HIGH-ARCHED SLATE-GREY CHITIN SPIDER LEGS (exact to arachne.png!)
    leg_defs = [
        ("leg_FL", (14.0, 11.0, 30.0), (26.0, 22.0, 42.0), (36.0, 28.0, 20.0), (40.0, 30.0, 0.5)),
        ("leg_FR", (14.0, -11.0, 30.0), (26.0, -22.0, 42.0), (36.0, -28.0, 20.0), (40.0, -30.0, 0.5)),
        ("leg_ML", (0.0, 13.0, 30.0), (4.0, 28.0, 46.0), (8.0, 36.0, 22.0), (10.0, 38.0, 0.5)),
        ("leg_MR", (0.0, -13.0, 30.0), (4.0, -28.0, 46.0), (8.0, -36.0, 22.0), (10.0, -38.0, 0.5)),
        ("leg_BL", (-12.0, 12.0, 30.0), (-20.0, 27.0, 45.0), (-26.0, 34.0, 21.0), (-30.0, 36.0, 0.5)),
        ("leg_BR", (-12.0, -12.0, 30.0), (-20.0, -27.0, 45.0), (-26.0, -34.0, 21.0), (-30.0, -36.0, 0.5)),
    ]
    for bname, p0, p1, p2, p3 in leg_defs:
        lpts = np.array([p0, p1, p2, p3], float)
        add_tube(pb, lpts, [4.6, 5.2, 3.6, 1.5], [4.2, 4.6, 3.2, 1.4], [pb.one_bone(bname, 1)[0]] * 4, P_LEG, extra_fn=lambda V, S, TH: S, nu=12)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    SKIN_HI = np.array([252.0, 214.0, 192.0])
    SKIN_LO = np.array([220.0, 170.0, 148.0])
    HAIR_HI = np.array([178.0, 176.0, 184.0])
    HAIR_LO = np.array([118.0, 114.0, 124.0])
    CHITIN_HI = np.array([94.0, 88.0, 96.0])
    CHITIN_LO = np.array([48.0, 44.0, 50.0])
    ABD_BLACK = np.array([38.0, 32.0, 36.0])
    ABD_SHEEN = np.array([72.0, 64.0, 70.0])
    HOT_PINK = np.array([252.0, 92.0, 146.0])
    LEG_HI = np.array([142.0, 134.0, 138.0])
    LEG_LO = np.array([78.0, 72.0, 78.0])
    EYE_BLACK = np.array([24.0, 16.0, 22.0])
    EYE_GLINT = np.array([255.0, 248.0, 252.0])

    ey, ez = 2.6, hc[2] - 0.5

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_SKIN:
            col = mix(SKIN_LO, SKIN_HI, 0.35 + 0.65 * smoothstep(-0.35, 0.75, n[:, 2]))
            front = p[:, 0] > (hc[0] + 1.5)
            for sy in (-1.0, 1.0):
                d = np.sqrt(((p[:, 1] - sy * ey) / 1.5) ** 2 + ((p[:, 2] - ez) / 1.7) ** 2)
                eye_m = (1.0 - smoothstep(0.78, 1.0, d)) * front
                dp = np.sqrt(((p[:, 1] - sy * (ey - 0.3)) / 0.55) ** 2 + ((p[:, 2] - (ez + 0.35)) / 0.6) ** 2)
                col = mix(col, EYE_BLACK, eye_m)
                col = mix(col, EYE_GLINT, (1.0 - smoothstep(0.6, 1.0, dp)) * eye_m)
            h = 0.50
        elif kind == P_HAIR:
            col = mix(HAIR_LO, HAIR_HI, 0.3 + 0.7 * smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.55
        elif kind == P_CHITIN:
            col = mix(CHITIN_LO, CHITIN_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.8, n[:, 2]))
            # Hot-pink accent stripe across spider corset trim
            trim = smoothstep(57.5, 59.5, p[:, 2]) * (1.0 - smoothstep(61.5, 63.0, p[:, 2]))
            col = mix(col, HOT_PINK, trim * 0.85)
            h = 0.60
        elif kind == P_ABDOMEN:
            col = mix(ABD_BLACK, ABD_SHEEN, smoothstep(-0.2, 0.85, n[:, 2]) * 0.65)
            # 5 VERTICAL HOT-PINK STRIPES on rear of abdomen — widest middle stripe! (exact to arachne.png!)
            rear = smoothstep(-35.0, -45.5, p[:, 0]) * smoothstep(21.0, 26.0, p[:, 2]) * (1.0 - smoothstep(50.0, 56.0, p[:, 2]))
            ay = np.abs(p[:, 1])
            s_mid = 1.0 - smoothstep(3.2, 4.4, ay)
            s_in = smoothstep(6.2, 7.2, ay) * (1.0 - smoothstep(9.8, 10.8, ay))
            s_out = smoothstep(12.6, 13.6, ay) * (1.0 - smoothstep(15.6, 16.6, ay))
            stripe = np.maximum(s_mid, np.maximum(s_in, s_out)) * rear
            col = mix(col, HOT_PINK, stripe)
            h = 0.58 + stripe * 0.06
        elif kind == P_LEG:
            joint = smoothstep(0.75, 0.94, np.abs(np.sin(ex_v * math.pi * 3.0)))
            col = mix(LEG_LO, LEG_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.8, n[:, 2]))
            col = mix(col, CHITIN_LO, joint * 0.45)
            h = 0.62 - joint * 0.12
        else:
            col = mix(EYE_BLACK, EYE_GLINT, smoothstep(0.72, 0.94, n[:, 2]) * 0.75)
            h = 0.74
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, ABD_BLACK, bump_strength=2.2)
    compile_model("arachne", "TBMG_ARACHNE", bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=32, phong_boost=1.2, illum_z=42)
    prev = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_arachne.png"
    render_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(26, 22, 32), views=[
        ("Front 3/4", 35, 18, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 22, {}),
        ("Web Shoot", 42, 18, {"torso": (12, 0, 0), "leg_FL": (-18, 0, -14), "leg_FR": (-18, 0, 14)}),
    ])
    _save_icon(prev, "arachne")


if __name__ == "__main__":
    _build_lamia_unit("lamia", "TBMG_LAMIA", 1.0, is_mage=False)
    _build_lamia_unit("lamia_mage", "TBMG_LAMIA_MAGE", 1.08, is_mage=True)
    build_arachne()
