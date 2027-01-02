"""Build Echidna Wars DX Reptilian Warrior 3D models:
  1) lizardman         - ~76u muscular forest-green scaly warrior w/ curved steel axe & breakable round shield
  2) lizardman_general - ~96u towering crimson-scarlet 'Red Lizard' warlord w/ horned war-helm, spiked pauldrons, battle-axe & war-shield

    python tools/echidna/build_lizards.py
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
    render_auto_sheet,
    rot_axis,
    save_spawn_icon,
    smoothstep,
    unwrap,
)


def _build_lizard_unit(model_name, lua_global, scale_u, is_general):
    (
        P_SCALE,
        P_BELLY,
        P_MAW,
        P_TOOTH,
        P_LEATHER,
        P_STEEL,
        P_WOOD,
        P_BRONZE,
        P_EYE,
    ) = range(9)

    U = scale_u
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("pelvis", "root", (0.0, 0.0, 34.0 * U)),
        ("torso", "pelvis", (2.0 * U, 0.0, 48.0 * U)),
        ("head", "torso", (8.0 * U, 0.0, 64.0 * U)),
        ("jaw", "head", (11.0 * U, 0.0, 61.5 * U)),
        ("tail1", "pelvis", (-10.0 * U, 0.0, 30.0 * U)),
        ("tail2", "tail1", (-34.0 * U, 0.0, 18.0 * U)),
        ("arm_R", "torso", (3.0 * U, -13.5 * U, 57.0 * U)),
        ("axe", "arm_R", (18.0 * U, -16.5 * U, 45.0 * U)),
        ("arm_L", "torso", (3.5 * U, 13.5 * U, 57.0 * U)),
        ("shield", "arm_L", (16.5 * U, 16.5 * U, 47.0 * U)),
        ("leg_L", "pelvis", (0.0, 7.8 * U, 31.0 * U)),
        ("leg_R", "pelvis", (0.0, -7.8 * U, 31.0 * U)),
    ]
    pb = PartBuilder(bones)

    # Muscular hunched reptilian torso + segmented belly plate
    add_ellipsoid(pb, (0.5 * U, 0.0, 35.5 * U), (9.5 * U, 10.5 * U, 8.5 * U), "pelvis", P_SCALE, nu=22, nv=14)
    add_ellipsoid(pb, (3.2 * U, 0.0, 50.5 * U), (11.2 * U, 13.2 * U, 12.8 * U), "torso", P_SCALE, nu=26, nv=16)
    # Armored tan/gold belly scute chest-plate
    add_ellipsoid(pb, (9.4 * U, 0.0, 48.0 * U), (6.5 * U, 9.2 * U, 11.4 * U), "torso", P_BELLY, nu=20, nv=14)
    # Heavy leather warrior loincloth & belt with bronze buckle
    add_ellipsoid(pb, (1.2 * U, 0.0, 35.0 * U), (10.6 * U, 11.4 * U, 4.0 * U), "pelvis", P_LEATHER, nu=22, nv=10)
    add_ellipsoid(pb, (11.4 * U, 0.0, 35.0 * U), (1.8 * U, 3.2 * U, 3.0 * U), "pelvis", P_BRONZE, nu=12, nv=8)
    # Front leather kilt flap
    nr, nc = 5, 5
    kilt = np.zeros((nr, nc, 3), float)
    for i in range(nr):
        u = i / (nr - 1)
        for j in range(nc):
            v = (j / (nc - 1) - 0.5) * 2.0
            kilt[i, j] = [(10.8 + 1.2 * u) * U, v * 5.6 * U, (34.0 - u * 13.5) * U]
    add_thin_plate(pb, kilt, 1.3 * U, "pelvis", P_LEATHER)

    # Thick muscular tapering lizard tail sweeping back for counterbalance!
    t_pts = np.array([
        [-5.0, 0.0, 32.0],
        [-18.0, 0.0, 26.0],
        [-34.0, 0.0, 17.5],
        [-52.0, 0.0, 11.0],
        [-68.0, 0.0, 8.5],
    ]) * U
    t_r = np.array([7.8, 6.6, 5.2, 3.4, 1.2]) * U
    tw = []
    for s in np.linspace(0.0, 1.0, len(t_pts)):
        w = np.zeros(len(bones), float)
        if s < 0.45:
            t = smoothstep(0.0, 0.45, s)
            w[1] = 1.0 - t
            w[5] = t
        else:
            t = smoothstep(0.45, 0.9, s)
            w[5] = 1.0 - t
            w[6] = t
        tw.append(w)
    add_tube(pb, t_pts, t_r, t_r * 0.9, tw, lambda V, S, TH: np.where(np.sin(TH) < -0.45, P_BELLY, P_SCALE), extra_fn=lambda V, S, TH: S, nu=18, up_hint=(0.0, 0.0, 1.0))

    # Fierce reptilian head, armored brow ridge, upper snout, hinged lower jaw & white fangs!
    add_ellipsoid(pb, (8.8 * U, 0.0, 65.5 * U), (8.2 * U, 6.8 * U, 6.4 * U), "head", P_SCALE, nu=22, nv=14)
    add_ellipsoid(pb, (16.8 * U, 0.0, 65.2 * U), (7.6 * U, 5.0 * U, 4.2 * U), "head", P_SCALE, nu=18, nv=12)
    # Hinged lower jaw + dark inner mouth
    add_ellipsoid(pb, (15.4 * U, 0.0, 60.4 * U), (6.6 * U, 4.2 * U, 2.5 * U), "jaw", P_BELLY, nu=16, nv=10)
    add_ellipsoid(pb, (14.8 * U, 0.0, 62.6 * U), (5.5 * U, 3.6 * U, 2.0 * U), "head", P_MAW, nu=12, nv=8)
    # Upper & lower sharp conical fangs
    for sy in (-1.0, 1.0):
        for fx in (17.5, 20.5, 22.8):
            add_spike(pb, (fx * U, sy * 3.4 * U, 63.4 * U), (0.12, 0.0, -0.99), 2.8 * U, 0.75 * U, 0.75 * U, "head", P_TOOTH, nu=6, ns=4)
        for fx in (17.2, 20.0):
            add_spike(pb, (fx * U, sy * 2.8 * U, 61.6 * U), (0.12, 0.0, 0.99), 2.2 * U, 0.65 * U, 0.65 * U, "jaw", P_TOOTH, nu=6, ns=4)
        # Fierce amber/gold reptilian eye spheres under sculpted brow ridge
        add_ellipsoid(pb, (13.4 * U, sy * 4.8 * U, 67.6 * U), (1.8 * U, 1.6 * U, 1.7 * U), "head", P_EYE, nu=12, nv=8)

    # Dorsal neck/back reptile spines (or General's horned steel war-helm & spiked shoulder pauldrons!)
    if is_general:
        # Forged dark steel war-helm crowning head with twin curved ivory/iron bull-horns
        add_ellipsoid(pb, (7.6 * U, 0.0, 68.5 * U), (9.2 * U, 8.0 * U, 6.2 * U), "head", P_STEEL, nu=20, nv=12)
        add_spike(pb, (9.0 * U, 0.0, 73.5 * U), (-0.45, 0.0, 0.89), 9.5 * U, 1.8 * U, 1.2 * U, "head", P_BRONZE, nu=8, ns=5)
        for sy in (-1.0, 1.0):
            add_spike(pb, (8.2 * U, sy * 7.2 * U, 71.2 * U), (0.35, sy * 0.72, 0.60), 12.5 * U, 2.2 * U, 2.0 * U, "head", P_TOOTH, curve_dir=(0.4, -sy * 0.2, 0.8), curve_amt=4.2 * U, nu=10, ns=6)
            # Spiked steel war-pauldrons over both shoulders
            add_ellipsoid(pb, (3.2 * U, sy * 15.2 * U, 59.5 * U), (7.6 * U, 6.4 * U, 6.0 * U), "torso", P_STEEL, nu=16, nv=10)
            add_spike(pb, (3.2 * U, sy * 19.8 * U, 63.0 * U), (0.0, sy * 0.65, 0.76), 7.5 * U, 1.8 * U, 1.8 * U, "torso", P_BRONZE, nu=8, ns=5)
    else:
        for k, (sx, sz) in enumerate(((5.5, 71.5), (1.0, 68.5), (-3.0, 63.0), (-5.5, 56.0))):
            add_spike(pb, (sx * U, 0.0, sz * U), (-0.62, 0.0, 0.78), (5.8 - k * 0.6) * U, 1.6 * U, 0.9 * U, "head" if k < 2 else "torso", P_BELLY, nu=8, ns=5)

    # Muscular clawed legs (digitigrade warrior stance)
    for sy, bname in ((1.0, "leg_L"), (-1.0, "leg_R")):
        lpts = np.array([
            [0.0, sy * 7.8, 31.0],
            [4.5, sy * 9.5, 20.0],
            [-2.5, sy * 9.8, 10.0],
            [4.5, sy * 9.8, 2.2],
        ]) * U
        add_tube(pb, lpts, [5.8 * U, 4.6 * U, 3.6 * U, 4.2 * U], [5.4 * U, 4.2 * U, 3.2 * U, 3.2 * U], [pb.one_bone(bname, 1)[0]] * 4, P_SCALE, nu=14)
        for toe_y in (-2.2, 0.0, 2.2):
            add_spike(pb, (7.5 * U, (sy * 9.8 + toe_y) * U, 2.0 * U), (0.94, toe_y * 0.06, -0.34), 4.8 * U, 1.1 * U, 0.9 * U, bname, P_TOOTH, nu=6, ns=4)

    # Muscular arms + leather/bronze bracers
    for sy, bname in ((1.0, "arm_L"), (-1.0, "arm_R")):
        apts = np.array([
            [3.0, sy * 13.5, 57.0],
            [9.5, sy * 17.5, 49.5],
            [17.2, sy * 16.5, 45.8],
        ]) * U
        add_tube(pb, apts, [4.6 * U, 3.8 * U, 3.4 * U], [4.4 * U, 3.6 * U, 3.2 * U], [pb.one_bone(bname, 1)[0]] * 3, P_SCALE, nu=14)
        add_ellipsoid(pb, (13.8 * U, sy * 16.8 * U, 47.4 * U), (3.8 * U, 4.2 * U, 4.0 * U), bname, P_BRONZE if is_general else P_LEATHER, nu=14, nv=10)

    # RIGHT HAND: Heavy Battle Axe / Cleaver (on `axe` bone!)
    h_len = 40.0 if is_general else 31.0
    hpts = np.array([
        [16.0, -16.5, 29.0],
        [18.0, -16.5, 45.0],
        [20.5, -16.5, 45.0 + h_len * 0.68],
    ]) * U
    add_tube(pb, hpts, [1.5 * U, 1.6 * U, 1.8 * U], [1.5 * U, 1.6 * U, 1.8 * U], [pb.one_bone("axe", 1)[0]] * 3, P_WOOD, nu=12)
    # Sculpted curved steel axe blade (double-edged for General, wide curved cleaver for Lizardman!)
    blade_sides = (1.0, -0.82) if is_general else (1.0,)
    for bs in blade_sides:
        nr, nc = 6, 7
        bgrid = np.zeros((nr, nc, 3), float)
        for i in range(nr):
            u = i / (nr - 1)  # 0=shaft -> 1=cutting edge
            for j in range(nc):
                v = (j / (nc - 1) - 0.5) * 2.0
                reach = (15.5 if is_general else 13.0) * U * u * bs
                height_span = (5.0 + 7.5 * (u ** 0.7)) * U * (1.2 if is_general else 1.0)
                bgrid[i, j] = [
                    20.2 * U + reach,
                    -16.5 * U,
                    (45.0 + h_len * 0.54) * U + v * height_span,
                ]
        add_thin_plate(pb, bgrid, (1.8 if is_general else 1.5) * U, "axe", P_STEEL)
    add_spike(pb, (20.5 * U, -16.5 * U, (45.0 + h_len * 0.68) * U), (0.08, 0.0, 0.99), 7.5 * U, 1.8 * U, 1.5 * U, "axe", P_STEEL, nu=8, ns=5)

    # LEFT HAND: Iconic Breakable Round Shield (on `shield` bone so shattering scales it cleanly to 0!)
    sh_r = 21.5 if is_general else 17.0
    sh_c = np.array([21.5 * U, 18.0 * U, 47.0 * U])
    # Slightly domed wooden/crimson war-shield disc facing forward-left (+X/+Y)
    sh_rot = rot_axis((0, 0, 1), 22)
    add_ellipsoid(pb, sh_c, (3.2 * U, sh_r * U, sh_r * 1.06 * U), "shield", P_WOOD, rot=sh_rot, nu=26, nv=14)
    # Bronze reinforced outer shield rim + raised central metal boss spike!
    for k in range(14):
        ang = k * (2.0 * math.pi / 14.0)
        lp = np.array([1.2 * U, math.cos(ang) * (sh_r * 0.92) * U, math.sin(ang) * (sh_r * 0.98) * U]) @ sh_rot.T
        add_ellipsoid(pb, sh_c + lp, (2.2 * U, 3.0 * U, 3.0 * U), "shield", P_BRONZE, nu=10, nv=7)
    boss_off = np.array([3.6 * U, 0.0, 0.0]) @ sh_rot.T
    add_ellipsoid(pb, sh_c + boss_off, (3.2 * U, 5.2 * U, 5.2 * U), "shield", P_STEEL if is_general else P_BRONZE, rot=sh_rot, nu=14, nv=10)
    if is_general:
        add_spike(pb, sh_c + boss_off, tuple(np.array([1.0, 0.0, 0.0]) @ sh_rot.T), 7.2 * U, 2.2 * U, 2.2 * U, "shield", P_BRONZE, nu=8, ns=5)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    if is_general:
        SCALE_HI = np.array([218.0, 52.0, 48.0])
        SCALE_LO = np.array([124.0, 22.0, 24.0])
        BELLY_HI = np.array([242.0, 206.0, 128.0])
        BELLY_LO = np.array([186.0, 142.0, 68.0])
        WOOD_HI = np.array([154.0, 32.0, 34.0])
        WOOD_LO = np.array([92.0, 18.0, 22.0])
        BRONZE_HI = np.array([248.0, 208.0, 88.0])
        BRONZE_LO = np.array([168.0, 124.0, 36.0])
        EYE_COL = np.array([255.0, 232.0, 52.0])
    else:
        SCALE_HI = np.array([96.0, 168.0, 74.0])
        SCALE_LO = np.array([44.0, 96.0, 38.0])
        BELLY_HI = np.array([216.0, 202.0, 134.0])
        BELLY_LO = np.array([164.0, 148.0, 88.0])
        WOOD_HI = np.array([138.0, 118.0, 72.0])
        WOOD_LO = np.array([86.0, 70.0, 40.0])
        BRONZE_HI = np.array([204.0, 166.0, 84.0])
        BRONZE_LO = np.array([122.0, 94.0, 44.0])
        EYE_COL = np.array([255.0, 188.0, 34.0])

    MAW_RED = np.array([154.0, 42.0, 56.0])
    TOOTH_IVORY = np.array([248.0, 240.0, 218.0])
    LEATHER_HI = np.array([108.0, 68.0, 42.0])
    LEATHER_LO = np.array([58.0, 34.0, 20.0])
    STEEL_HI = np.array([212.0, 220.0, 228.0])
    STEEL_LO = np.array([94.0, 102.0, 114.0])

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_SCALE:
            sc = smoothstep(0.32, 0.72, noise3(p, 2.8 * U, 17))
            up_t = smoothstep(-0.35, 0.78, n[:, 2])
            col = mix(SCALE_LO, SCALE_HI, 0.25 + 0.75 * up_t)
            col = mix(col * 0.80, col * 1.12, sc)
            h = 0.52 + sc * 0.22
        elif kind == P_BELLY:
            band = smoothstep(0.74, 0.94, np.abs(np.sin(p[:, 2] * (0.72 / U))))
            col = mix(BELLY_LO, BELLY_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.75, n[:, 2]))
            col = mix(col, BELLY_LO * 0.78, band * 0.55)
            h = 0.56 - band * 0.14
        elif kind == P_MAW:
            col = MAW_RED
            h = 0.38
        elif kind == P_TOOTH:
            col = mix(TOOTH_IVORY * 0.82, TOOTH_IVORY, smoothstep(-0.2, 0.8, n[:, 2]))
            h = 0.68
        elif kind == P_LEATHER:
            ns = noise3(p, 3.0 * U, 9)
            col = mix(LEATHER_LO, LEATHER_HI, 0.3 + 0.7 * smoothstep(-0.2, 0.8, n[:, 2])) * (0.9 + 0.2 * ns[:, None])
            h = 0.52 + ns * 0.12
        elif kind == P_STEEL:
            edge = smoothstep(0.72, 0.96, ex_v)
            col = mix(STEEL_LO, STEEL_HI, 0.35 + 0.65 * smoothstep(-0.25, 0.8, n[:, 2]))
            col = mix(col, np.array([248.0, 250.0, 255.0]), edge * 0.55)
            h = 0.68
        elif kind == P_WOOD:
            plank = smoothstep(0.84, 0.96, np.abs(np.sin(p[:, 1] * (0.65 / U))))
            col = mix(WOOD_LO, WOOD_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.75, n[:, 2]))
            col = mix(col, WOOD_LO * 0.65, plank * 0.6)
            h = 0.55 - plank * 0.15
        elif kind == P_BRONZE:
            col = mix(BRONZE_LO, BRONZE_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.8, n[:, 2]))
            h = 0.70
        else:
            slit = 1.0 - smoothstep(0.15, 0.38, np.abs(n[:, 1]))
            col = mix(EYE_COL, np.array([18.0, 14.0, 10.0]), slit * smoothstep(0.4, 0.8, n[:, 0]))
            h = 0.76
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, SCALE_LO, bump_strength=2.6)
    compile_model(model_name, lua_global, bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=24, phong_boost=1.05, illum_z=45 * U)
    prev = rf"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_{model_name}.png"
    render_auto_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(26, 28, 34), views=[
        ("Front 3/4", 35, 16, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 18, {}),
        ("Axe Cleave", 42, 16, {"torso": (14, -18, 0), "arm_R": (-54, 14, 0), "jaw": (24, 0, 0)}),
    ])
    save_spawn_icon(prev, model_name)


if __name__ == "__main__":
    _build_lizard_unit("lizardman", "TBMG_LIZARDMAN", 1.0, is_general=False)
    _build_lizard_unit("lizardman_general", "TBMG_LIZARDMAN_GENERAL", 1.24, is_general=True)
