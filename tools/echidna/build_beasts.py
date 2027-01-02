"""Build Echidna Wars DX Heavy Beast & Alien Predator 3D models:
  1) salamander - ~86u tall / ~145u long giant slippery cerulean-blue & cream axolotl/salamander w/ rosy-pink feathery external gills & paddle tail
  2) cybele     - ~78u crouched / ~115u arched snow-white winged alien predator w/ glowing magenta-violet crests & giant bulbous scorpion-suction tail (cybele.png!)

    python tools/echidna/build_beasts.py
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


# ===================================================================== 1. SALAMANDER
def build_salamander():
    P_BLUE, P_CREAM, P_GILL, P_MAW, P_FIN, P_EYE = range(6)
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("body", "root", (0.0, 0.0, 26.0)),
        ("chest", "body", (26.0, 0.0, 32.0)),
        ("head", "chest", (46.0, 0.0, 40.0)),
        ("jaw", "head", (50.0, 0.0, 32.0)),
        ("gill_L", "head", (44.0, 14.0, 42.0)),
        ("gill_R", "head", (44.0, -14.0, 42.0)),
        ("tail1", "body", (-28.0, 0.0, 22.0)),
        ("tail2", "tail1", (-58.0, 0.0, 18.0)),
        ("tail3", "tail2", (-86.0, 0.0, 16.0)),
        ("leg_FL", "chest", (26.0, 18.0, 20.0)),
        ("leg_FR", "chest", (26.0, -18.0, 20.0)),
        ("leg_BL", "body", (-18.0, 18.0, 19.0)),
        ("leg_BR", "body", (-18.0, -18.0, 19.0)),
    ]
    pb = PartBuilder(bones)

    # Heavy glossy amphibian torso tapering into long thick slime paddle-tail!
    ctrl = np.array([
        [44.0, 0.0, 38.0],
        [24.0, 0.0, 31.0],
        [0.0, 0.0, 26.5],
        [-26.0, 0.0, 22.0],
        [-54.0, 0.0, 18.0],
        [-80.0, 0.0, 16.5],
        [-104.0, 0.0, 17.5],
    ])
    rx = np.array([15.0, 20.5, 22.0, 17.5, 11.5, 6.2, 1.8])
    ry = np.array([13.5, 18.0, 18.8, 15.0, 11.0, 8.2, 3.6])
    u_c = np.linspace(0.0, 1.0, len(ctrl))
    ts = np.linspace(0.0, 1.0, 42)
    centers = np.stack([np.interp(ts, u_c, ctrl[:, k]) for k in range(3)], 1)
    for _ in range(3):
        centers[1:-1] = 0.25 * centers[:-2] + 0.5 * centers[1:-1] + 0.25 * centers[2:]
    rxs = np.interp(ts, u_c, rx)
    rys = np.interp(ts, u_c, ry)

    chain = [3, 2, 1, 7, 8, 9]
    w_rings = []
    for s in ts:
        w = np.zeros(len(bones), float)
        pos_b = s * (len(chain) - 1)
        i0 = min(int(pos_b), len(chain) - 2)
        frac = pos_b - i0
        w[chain[i0]] = 1.0 - frac
        w[chain[i0 + 1]] = frac
        w_rings.append(w)

    def body_paint(V, S, TH):
        # Smooth cream underbelly along bottom (`sin(TH) < -0.32` with up_hint=+Z)
        return np.where(np.sin(TH) < -0.30, P_CREAM, P_BLUE)

    add_tube(pb, centers, rxs, rys, w_rings, body_paint, extra_fn=lambda V, S, TH: S, nu=28, up_hint=(0.0, 0.0, 1.0))

    # Tall wavy dorsal mucus fin running down back & tail!
    nr, nc = 16, 4
    fgrid = np.zeros((nr, nc, 3), float)
    fw = np.zeros((nr, nc, len(bones)), float)
    for i in range(nr):
        u = i / (nr - 1)
        c_idx = int(round(u * (len(centers) - 1)))
        c = centers[c_idx]
        fin_h = (6.0 + 11.5 * math.sin(u * math.pi * 0.92)) * (1.0 if u > 0.15 else u / 0.15)
        for j in range(nc):
            v = j / (nc - 1)
            fgrid[i, j] = [c[0], 0.0, c[2] + rys[c_idx] * 0.78 + v * fin_h]
            fw[i, j] = w_rings[c_idx]
    add_thin_plate(pb, fgrid, 1.8, "body", P_FIN, weights_grid=fw)

    # Wide rounded axolotl/salamander upper skull + huge wide devouring lower jaw!
    add_ellipsoid(pb, (57.0, 0.0, 42.5), (18.5, 19.5, 12.2), "head", P_BLUE, nu=26, nv=16)
    add_ellipsoid(pb, (57.5, 0.0, 31.0), (17.2, 17.6, 6.2), "jaw", P_CREAM, nu=22, nv=12)
    add_ellipsoid(pb, (56.0, 0.0, 35.5), (14.5, 15.0, 5.2), "head", P_MAW, nu=16, nv=10)
    # Large wide-set glossy dark amphibian eyes!
    for sy in (-1.0, 1.0):
        add_ellipsoid(pb, (66.5, sy * 12.8, 46.8), (3.8, 3.6, 3.6), "head", P_EYE, nu=14, nv=10)

    # 3 PAIRS OF BRIGHT ROSY-PINK FEATHERY EXTERNAL GILLS / ANTENNAE (signature Salamander look!)
    for sy, bname in ((1.0, "gill_L"), (-1.0, "gill_R")):
        for k, (ang_z, ang_x, gl) in enumerate(((0.52, -0.25, 22.0), (0.14, -0.32, 24.5), (-0.22, -0.25, 20.5))):
            base = (45.0, sy * 15.5, 43.0 + (1 - k) * 4.2)
            gdir = (ang_x, sy * 0.88, ang_z)
            add_spike(pb, base, gdir, gl, 2.3, 1.9, bname, P_GILL, curve_dir=(-0.3, 0.0, 0.4), curve_amt=4.2, nu=10, ns=6)
            # Feathery gill frill spikes along each stalk
            gd = np.array(gdir, float)
            gd /= np.linalg.norm(gd)
            for f in (0.35, 0.58, 0.78):
                fp = np.array(base) + gd * (gl * f)
                add_spike(pb, fp, (-0.4, sy * 0.35, 0.85), 5.6, 1.2, 0.8, bname, P_GILL, nu=6, ns=4)
                add_spike(pb, fp, (-0.4, sy * 0.35, -0.85), 4.8, 1.1, 0.8, bname, P_GILL, nu=6, ns=4)

    # 4 Stocky sprawled muscular amphibian legs with webbed toes
    legs = [
        ("leg_FL", (26.0, 17.5, 21.0), (32.0, 29.0, 13.0), (38.0, 31.0, 2.8), 1.0),
        ("leg_FR", (26.0, -17.5, 21.0), (32.0, -29.0, 13.0), (38.0, -31.0, 2.8), -1.0),
        ("leg_BL", (-18.0, 17.5, 19.0), (-22.0, 28.5, 12.0), (-18.0, 30.5, 2.8), 1.0),
        ("leg_BR", (-18.0, -17.5, 19.0), (-22.0, -28.5, 12.0), (-18.0, -30.5, 2.8), -1.0),
    ]
    for bname, p0, p1, p2, sy in legs:
        add_tube(pb, np.array([p0, p1, p2]), [7.2, 5.8, 5.4], [6.8, 5.4, 4.2], [pb.one_bone(bname, 1)[0]] * 3, P_BLUE, nu=14)
        for ty in (-3.2, 0.0, 3.2):
            add_spike(pb, (p2[0] + 3.0, p2[1] + ty, 2.6), (0.92, ty * 0.12, -0.25), 6.2, 1.8, 1.2, bname, P_CREAM, nu=8, ns=4)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    BLUE_HI = np.array([86.0, 184.0, 242.0])
    BLUE_MID = np.array([44.0, 132.0, 206.0])
    BLUE_SPOT = np.array([24.0, 74.0, 148.0])
    CREAM_HI = np.array([244.0, 248.0, 250.0])
    CREAM_LO = np.array([196.0, 214.0, 224.0])
    GILL_HI = np.array([255.0, 112.0, 168.0])
    GILL_LO = np.array([204.0, 56.0, 118.0])
    MAW_COL = np.array([218.0, 78.0, 108.0])
    FIN_HI = np.array([144.0, 224.0, 255.0])
    FIN_LO = np.array([62.0, 152.0, 224.0])

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_BLUE:
            up_t = smoothstep(-0.35, 0.78, n[:, 2])
            col = mix(BLUE_MID, BLUE_HI, up_t)
            sp = smoothstep(0.68, 0.78, noise3(p, 7.5, 41))
            col = mix(col, BLUE_SPOT, sp * 0.78)
            h = 0.52 + noise3(p, 4.0, 13) * 0.04
        elif kind == P_CREAM:
            col = mix(CREAM_LO, CREAM_HI, 0.35 + 0.65 * smoothstep(-0.4, 0.6, n[:, 2]))
            h = 0.48
        elif kind == P_GILL:
            col = mix(GILL_LO, GILL_HI, 0.3 + 0.7 * smoothstep(0.0, 1.0, ex_v))
            h = 0.62
        elif kind == P_MAW:
            col = MAW_COL
            h = 0.40
        elif kind == P_FIN:
            col = mix(FIN_LO, FIN_HI, smoothstep(0.1, 0.9, ex_v))
            h = 0.56
        else:
            glint = smoothstep(0.75, 0.95, n[:, 2])
            col = mix(np.array([20.0, 28.0, 44.0]), np.array([250.0, 252.0, 255.0]), glint * 0.85)
            h = 0.76
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, BLUE_MID, bump_strength=1.8)
    compile_model("salamander", "TBMG_SALAMANDER", bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=42, phong_boost=1.6, rim_boost=0.8, illum_z=34)
    prev = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_salamander.png"
    render_auto_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(20, 28, 38), views=[
        ("Front 3/4", 35, 18, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 20, {}),
        ("Chomp Pose", 40, 16, {"head": (-14, 0, 0), "jaw": (38, 0, 0), "tail2": (0, 24, 0)}),
    ])
    save_spawn_icon(prev, "salamander")


# ===================================================================== 2. CYBELE
def build_cybele():
    P_WHITE, P_SHADE, P_CREST, P_WING_MEM, P_TAIL_MAW, P_PAW = range(6)
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("body", "root", (0.0, 0.0, 24.0)),
        ("chest", "body", (12.0, 0.0, 36.0)),
        ("head", "chest", (19.0, 0.0, 48.0)),
        ("wing_L", "chest", (6.0, 8.0, 42.0)),
        ("wing_R", "chest", (6.0, -8.0, 42.0)),
        ("arm_L", "chest", (13.0, 8.5, 34.0)),
        ("arm_R", "chest", (13.0, -8.5, 34.0)),
        ("leg_L", "body", (-6.0, 9.5, 22.0)),
        ("leg_R", "body", (-6.0, -9.5, 22.0)),
        ("tail1", "body", (-14.0, 0.0, 28.0)),
        ("tail2", "tail1", (-30.0, 0.0, 62.0)),
        ("tail3", "tail2", (-14.0, 0.0, 96.0)),
        ("tail_bulb", "tail3", (16.0, 0.0, 100.0)),
    ]
    pb = PartBuilder(bones)

    # Agile crouched snow-white alien predator silhouette (EXACT visual match to cybele.png!)
    add_ellipsoid(pb, (-2.0, 0.0, 24.5), (12.5, 10.5, 9.2), "body", P_WHITE, nu=24, nv=14)
    add_ellipsoid(pb, (11.5, 0.0, 36.5), (9.8, 9.6, 10.5), "chest", P_WHITE, nu=24, nv=16)
    # Glowing vivid magenta-violet alien chest core tube-crest!
    add_ellipsoid(pb, (19.5, 0.0, 37.0), (3.8, 4.6, 5.2), "chest", P_CREST, nu=16, nv=12)

    # Head with snow-white hair bangs veiling face + iconic twin glowing magenta-violet tube crests on brow (cybele.png!)
    add_ellipsoid(pb, (20.5, 0.0, 51.0), (7.6, 7.4, 7.8), "head", P_WHITE, nu=26, nv=16)
    add_ellipsoid(pb, (19.0, 0.0, 53.5), (8.6, 8.6, 7.2), "head", P_WHITE, nu=24, nv=14)
    # Cascading snow-white hair bangs veiling upper face & swept back
    for sy in (-1.0, 0.0, 1.0):
        add_spike(pb, (25.5, sy * 3.0, 55.2), (0.38, sy * 0.2, -0.90), 10.5, 2.6, 1.8, "head", P_WHITE, nu=10, ns=6)
        add_spike(pb, (13.5, sy * 4.2, 54.0), (-0.75, sy * 0.35, -0.55), 14.5, 3.0, 2.0, "head", P_WHITE, nu=10, ns=6)
    # Iconic glowing magenta-violet alien forehead twin horn/tube crests!
    for sy in (-1.0, 1.0):
        add_spike(pb, (24.0, sy * 3.8, 57.5), (0.32, sy * 0.48, 0.82), 11.5, 2.4, 2.0, "head", P_CREST, curve_dir=(-0.4, sy * 0.2, 0.5), curve_amt=3.2, nu=12, ns=6)

    # Broad snow-white bat-like gliding wings (exact to cybele.png!)
    for sy, bname in ((1.0, "wing_L"), (-1.0, "wing_R")):
        # Wing arm bone
        wpts = np.array([
            [6.0, sy * 8.0, 42.0],
            [-4.0, sy * 24.0, 58.0],
            [-14.0, sy * 44.0, 62.0],
            [-22.0, sy * 56.0, 48.0],
        ])
        add_tube(pb, wpts, [2.6, 2.2, 1.8, 1.1], [2.4, 2.0, 1.6, 1.0], [pb.one_bone(bname, 1)[0]] * 4, P_WHITE, nu=10)
        # Wing membrane sheet spanning down from wing arm
        nr, nc = 9, 6
        grid = np.zeros((nr, nc, 3), float)
        for i in range(nr):
            u = i / (nr - 1)
            # Interpolate along wpts
            top = np.array([np.interp(u, [0.0, 0.33, 0.66, 1.0], wpts[:, k]) for k in range(3)])
            drop = (22.0 + 14.0 * math.sin(u * math.pi * 0.85)) * (1.0 - 0.35 * u)
            scallop = 4.5 * abs(math.sin(u * math.pi * 3.0))
            for j in range(nc):
                v = j / (nc - 1)
                grid[i, j] = [
                    top[0] - v * 6.5,
                    top[1] * (1.0 - 0.14 * v),
                    top[2] - v * (drop - scallop),
                ]
        add_thin_plate(pb, grid, 1.1, bname, P_WING_MEM)

    # Crouched feline/alien forepaws & haunched hind legs with soft pink pads
    for sy, bname in ((1.0, "arm_L"), (-1.0, "arm_R")):
        apts = np.array([[13.0, sy * 8.5, 34.0], [18.0, sy * 12.5, 18.0], [22.0, sy * 11.0, 3.2]])
        add_tube(pb, apts, [3.2, 2.6, 2.8], [3.2, 2.6, 2.4], [pb.one_bone(bname, 1)[0]] * 3, P_WHITE, nu=12)
        add_ellipsoid(pb, (23.5, sy * 11.0, 2.4), (4.2, 3.4, 2.2), bname, P_PAW, nu=12, nv=8)
    for sy, bname in ((1.0, "leg_L"), (-1.0, "leg_R")):
        lpts = np.array([[-6.0, sy * 9.5, 22.0], [3.0, sy * 14.0, 14.0], [-9.0, sy * 13.5, 7.0], [-1.0, sy * 13.5, 2.8]])
        add_tube(pb, lpts, [4.8, 3.8, 2.8, 3.2], [4.4, 3.6, 2.6, 2.4], [pb.one_bone(bname, 1)[0]] * 4, P_WHITE, nu=12)
        add_ellipsoid(pb, (1.5, sy * 13.5, 2.4), (4.6, 3.6, 2.2), bname, P_PAW, nu=12, nv=8)

    # ICONIC GIGANTIC SCORPION-ARCHED TAIL ENDING IN BULBOUS VIOLET-RIMMED VENOM/SUCTION MAW! (exact to cybele.png!)
    tctrl = np.array([
        [-10.0, 0.0, 26.0],
        [-25.0, 0.0, 38.0],
        [-33.0, 0.0, 62.0],
        [-28.0, 0.0, 88.0],
        [-10.0, 0.0, 103.0],
        [10.0, 0.0, 102.0],
        [23.0, 0.0, 94.0],
    ])
    tr = np.array([6.8, 7.6, 8.2, 8.8, 9.6, 12.2, 16.5])
    u_c = np.linspace(0.0, 1.0, len(tctrl))
    ts = np.linspace(0.0, 1.0, 38)
    t_pts = np.stack([np.interp(ts, u_c, tctrl[:, k]) for k in range(3)], 1)
    for _ in range(3):
        t_pts[1:-1] = 0.25 * t_pts[:-2] + 0.5 * t_pts[1:-1] + 0.25 * t_pts[2:]
    t_r = np.interp(ts, u_c, tr)

    tchain = [10, 11, 12, 13]
    tw = []
    for s in ts:
        w = np.zeros(len(bones), float)
        pos_b = s * (len(tchain) - 1)
        i0 = min(int(pos_b), len(tchain) - 2)
        frac = pos_b - i0
        w[tchain[i0]] = 1.0 - frac
        w[tchain[i0 + 1]] = frac
        tw.append(w)

    add_tube(pb, t_pts, t_r, t_r * 0.96, tw, lambda V, S, TH: np.where(S > 0.86, P_TAIL_MAW, P_WHITE), extra_fn=lambda V, S, TH: S, nu=24, up_hint=(0.0, 1.0, 0.0))

    # Vivid violet-magenta fleshy lip collar & recessed venom orifice at bulb tip!
    add_ellipsoid(pb, (25.5, 0.0, 91.5), (12.0, 16.5, 16.0), "tail_bulb", P_TAIL_MAW, rot=rot_axis((0, 1, 0), 32), nu=24, nv=14)
    # 6 petal-like glowing magenta-violet rim ridges crowning the suction bulb
    for k in range(6):
        ang = k * (2.0 * math.pi / 6.0)
        p_off = np.array([6.5, math.cos(ang) * 12.2, math.sin(ang) * 12.2]) @ rot_axis((0, 1, 0), 32).T
        add_ellipsoid(pb, np.array([25.5, 0.0, 91.5]) + p_off, (4.8, 5.2, 5.2), "tail_bulb", P_CREST, nu=12, nv=8)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    SNOW_HI = np.array([252.0, 250.0, 255.0])
    SNOW_LO = np.array([216.0, 212.0, 232.0])
    WING_HI = np.array([248.0, 236.0, 248.0])
    WING_LO = np.array([212.0, 190.0, 224.0])
    CREST_HI = np.array([246.0, 82.0, 228.0])
    CREST_LO = np.array([154.0, 32.0, 174.0])
    MAW_OUT = np.array([218.0, 128.0, 236.0])
    MAW_IN = np.array([86.0, 18.0, 104.0])
    PAW_PINK = np.array([244.0, 178.0, 206.0])

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        if kind == P_WHITE or kind == P_SHADE:
            col = mix(SNOW_LO, SNOW_HI, 0.35 + 0.65 * smoothstep(-0.35, 0.78, n[:, 2]))
            h = 0.52
        elif kind == P_WING_MEM:
            vein = smoothstep(0.72, 0.94, np.abs(np.sin(p[:, 1] * 0.25 + p[:, 2] * 0.18)))
            col = mix(WING_LO, WING_HI, 0.3 + 0.7 * smoothstep(-0.3, 0.8, n[:, 2]))
            col = mix(col, CREST_LO, vein * 0.22)
            h = 0.48 + vein * 0.1
        elif kind == P_CREST:
            col = mix(CREST_LO, CREST_HI, 0.3 + 0.7 * smoothstep(-0.2, 0.85, n[:, 2]))
            h = 0.66
        elif kind == P_TAIL_MAW:
            front = smoothstep(0.35, 0.88, n[:, 0] * 0.8 - n[:, 2] * 0.6)
            col = mix(MAW_OUT, MAW_IN, front)
            h = 0.56 - front * 0.22
        else:
            col = mix(SNOW_HI, PAW_PINK, smoothstep(0.2, -0.6, n[:, 2]) * 0.8)
            h = 0.50
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, SNOW_LO, bump_strength=2.1)
    compile_model("cybele", "TBMG_CYBELE", bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="flesh", phong_exp=34, phong_boost=1.35, rim_boost=0.9, illum_z=46)
    prev = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_cybele.png"
    render_auto_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(22, 18, 32), views=[
        ("Front 3/4", 35, 18, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 20, {}),
        ("Venom Strike", 42, 18, {"tail2": (18, 0, 0), "tail_bulb": (26, 0, 0), "wing_L": (0, -20, 24), "wing_R": (0, 20, -24)}),
    ])
    save_spawn_icon(prev, "cybele")


if __name__ == "__main__":
    build_salamander()
    build_cybele()
