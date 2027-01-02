"""Build Echidna Wars DX Liquid Elemental Sister 3D models:
  1) dryad  - ~82u graceful earth/mud liquid elemental twin of Undine (terracotta-ochre swirling mud pillar & waterfall mud hair)
  2) undine - ~86u shimmering sky-blue/aqua living water elemental (exact to undine.png: waterfall hair veiling face, foamy ear splashes, swirling wave pillar)

    python tools/echidna/build_elementals.py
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


def _build_elemental_unit(model_name, lua_global, scale_u, is_water):
    P_BODY, P_HAIR, P_PILLAR, P_CREST, P_RIBBON = range(5)
    U = scale_u
    bones = [
        ("root", None, (0.0, 0.0, 0.0)),
        ("pillar", "root", (0.0, 0.0, 22.0 * U)),
        ("waist", "pillar", (0.0, 0.0, 44.0 * U)),
        ("torso", "waist", (0.5 * U, 0.0, 56.0 * U)),
        ("head", "torso", (1.2 * U, 0.0, 72.0 * U)),
        ("arm_L", "torso", (0.5 * U, 7.6 * U, 64.0 * U)),
        ("arm_R", "torso", (0.5 * U, -7.6 * U, 64.0 * U)),
        ("hair_back", "head", (-4.5 * U, 0.0, 72.0 * U)),
        ("wave_ring", "root", (0.0, 0.0, 6.0 * U)),
    ]
    pb = PartBuilder(bones)

    # Tall swirling liquid dress-pillar (wide rippling base tapering cleanly up into waist, exact to undine.png!)
    ts = np.linspace(0.0, 1.0, 36)
    p_centers = np.stack([
        np.sin(ts * math.pi * 1.4) * 2.5 * U,
        np.cos(ts * math.pi * 1.2) * 1.4 * U * (1.0 - ts),
        (1.0 + ts * 46.0) * U,
    ], 1)
    p_rad = np.interp(ts, [0.0, 0.16, 0.45, 0.78, 1.0], [23.5, 19.5, 14.2, 10.4, 7.2]) * U

    w_rings = []
    for s in ts:
        w = np.zeros(len(bones), float)
        if s < 0.25:
            t = smoothstep(0.0, 0.25, s)
            w[0] = 1.0 - t
            w[1] = t
        elif s < 0.72:
            t = smoothstep(0.25, 0.72, s)
            w[1] = 1.0 - t
            w[2] = t
        else:
            w[2] = 1.0
        w_rings.append(w)

    def swirl_profile(s, th, rs, ru):
        ripple = 1.0 + (0.14 * (1.0 - s * 0.6)) * np.sin(th * 5.0 + s * 7.5)
        return rs * ripple, ru * ripple

    add_tube(
        pb,
        p_centers,
        p_rad,
        p_rad * 0.94,
        w_rings,
        P_PILLAR,
        extra_fn=lambda V, S, TH: S,
        nu=32,
        cap_start=True,
        cap_end=True,
        up_hint=(1.0, 0.0, 0.0),
        profile_fn=swirl_profile,
    )

    # Curling splash/wave crests ringing the base of the liquid pillar (`wave_ring` bone spins/pulses in combat!)
    for k in range(8):
        ang = k * (2.0 * math.pi / 8.0)
        bx = math.cos(ang) * 21.5 * U
        by = math.sin(ang) * 21.5 * U
        wdir = (math.cos(ang + 0.55) * 0.7, math.sin(ang + 0.55) * 0.7, 0.72)
        add_spike(pb, (bx, by, 3.0 * U), wdir, (14.5 if is_water else 12.5) * U, 4.6 * U, 2.2 * U, "wave_ring", P_CREST, curve_dir=(-math.cos(ang), -math.sin(ang), 0.35), curve_amt=4.5 * U, nu=10, ns=6)

    # Graceful translucent/semi-liquid upper torso wrapped in swirling foaming ribbon bodice (SFW!)
    add_ellipsoid(pb, (0.6 * U, 0.0, 52.0 * U), (5.8 * U, 6.6 * U, 8.6 * U), "waist", P_BODY, nu=22, nv=14)
    add_ellipsoid(pb, (1.0 * U, 0.0, 61.5 * U), (6.0 * U, 7.2 * U, 8.2 * U), "torso", P_BODY, nu=24, nv=16)
    # Swirling liquid drape/ribbon wrapping bust & shoulders tastefully
    add_ellipsoid(pb, (1.6 * U, 0.0, 62.5 * U), (6.6 * U, 7.8 * U, 4.8 * U), "torso", P_RIBBON, nu=24, nv=12)
    add_ellipsoid(pb, (0.8 * U, 0.0, 47.0 * U), (8.2 * U, 9.0 * U, 4.0 * U), "waist", P_RIBBON, nu=22, nv=12)

    # Head with graceful fluid chin & cascading waterfall hair veiling upper face/eyes (exact to undine.png!)
    hc = (1.5 * U, 0.0, 75.5 * U)
    add_ellipsoid(pb, hc, (6.0 * U, 5.8 * U, 6.6 * U), "head", P_BODY, nu=24, nv=16)
    # Thick dome of cascading waterfall hair + front veil curtain over eyes!
    add_ellipsoid(pb, (0.4 * U, 0.0, 77.6 * U), (7.2 * U, 7.2 * U, 6.4 * U), "head", P_HAIR, nu=24, nv=14)
    for sy in (-1.0, -0.45, 0.0, 0.45, 1.0):
        add_spike(pb, (5.8 * U, sy * 3.8 * U, 79.2 * U), (0.34, sy * 0.16, -0.92), 11.5 * U, 2.4 * U, 1.4 * U, "head", P_HAIR, nu=8, ns=6)
    # Iconic twin foamy splash-fins flaring behind ears (exact to undine.png!)
    for sy in (-1.0, 1.0):
        add_spike(pb, (0.5 * U, sy * 6.2 * U, 76.2 * U), (-0.42, sy * 0.85, 0.32), 13.5 * U, 3.2 * U, 1.3 * U, "head", P_CREST, curve_dir=(-0.5, sy * 0.3, 0.5), curve_amt=3.8 * U, nu=10, ns=6)
        add_spike(pb, (-1.0 * U, sy * 5.8 * U, 73.5 * U), (-0.52, sy * 0.72, -0.45), 11.0 * U, 2.6 * U, 1.2 * U, "head", P_CREST, nu=8, ns=5)

    # Long sweeping waterfall hair curtain down back (`hair_back` bone flows smoothly!)
    for sy in (-1.0, -0.5, 0.0, 0.5, 1.0):
        hlen = (38.0 - abs(sy) * 6.0) * U
        add_spike(pb, (-4.2 * U, sy * 4.5 * U, 76.0 * U), (-0.36, sy * 0.14, -0.92), hlen, 3.8 * U, 2.2 * U, "hair_back", P_HAIR, curve_dir=(-0.6, sy * 0.2, 0.1), curve_amt=5.2 * U, nu=10, ns=8)

    # Fluid outstretched elemental arms with splashing liquid cuffs!
    for sy, bname in ((1.0, "arm_L"), (-1.0, "arm_R")):
        apts = np.array([
            [0.8, sy * 7.6, 64.0],
            [5.5, sy * 15.0, 58.0],
            [11.5, sy * 19.0, 53.5],
        ]) * U
        add_tube(pb, apts, [2.4 * U, 2.1 * U, 1.8 * U], [2.4 * U, 2.1 * U, 1.8 * U], [pb.one_bone(bname, 1)[0]] * 3, P_BODY, nu=12)
        # Splash droplets / water-hand tendrils streaming off fingertips
        add_spike(pb, apts[-1], (0.68, sy * 0.52, -0.52), 8.8 * U, 2.2 * U, 1.2 * U, bname, P_CREST, nu=8, ns=5)

    V, T, W, P, E, N, G = pb.build()
    UV, _ = unwrap(V, T, G, np.ones(len(T), float))

    if is_water:
        BODY_HI = np.array([154.0, 224.0, 255.0])
        BODY_LO = np.array([62.0, 154.0, 236.0])
        HAIR_HI = np.array([112.0, 198.0, 255.0])
        HAIR_LO = np.array([34.0, 114.0, 212.0])
        PILLAR_HI = np.array([124.0, 212.0, 255.0])
        PILLAR_LO = np.array([32.0, 108.0, 206.0])
        CREST_HI = np.array([236.0, 250.0, 255.0])
        CREST_LO = np.array([148.0, 222.0, 255.0])
        RIBBON_HI = np.array([218.0, 244.0, 255.0])
        RIBBON_LO = np.array([86.0, 178.0, 248.0])
        phong_exp, phong_boost, rim_boost = 48, 1.85, 1.15
    else:
        # Dryad: Earth/Mud liquid elemental sister (rich wet ochre-terracotta clay & sunlit mud swirls!)
        BODY_HI = np.array([212.0, 162.0, 112.0])
        BODY_LO = np.array([138.0, 92.0, 56.0])
        HAIR_HI = np.array([164.0, 108.0, 62.0])
        HAIR_LO = np.array([88.0, 54.0, 32.0])
        PILLAR_HI = np.array([178.0, 124.0, 74.0])
        PILLAR_LO = np.array([92.0, 58.0, 34.0])
        CREST_HI = np.array([228.0, 188.0, 134.0])
        CREST_LO = np.array([132.0, 88.0, 48.0])
        RIBBON_HI = np.array([222.0, 178.0, 122.0])
        RIBBON_LO = np.array([116.0, 74.0, 44.0])
        phong_exp, phong_boost, rim_boost = 32, 1.35, 0.75

    def paint_fn(kind, p, n, ex_v):
        col = np.zeros((len(p), 3), float)
        h = np.full(len(p), 0.5, float)
        up_t = smoothstep(-0.35, 0.80, n[:, 2])
        streak = smoothstep(0.55, 0.92, np.abs(np.sin(p[:, 0] * (0.28 / U) + p[:, 1] * (0.28 / U) + p[:, 2] * (0.14 / U))))
        if kind == P_BODY:
            col = mix(BODY_LO, BODY_HI, 0.30 + 0.70 * up_t)
            col = mix(col, CREST_HI, streak * 0.25)
            h = 0.52 + streak * 0.06
        elif kind == P_HAIR:
            flow = smoothstep(0.45, 0.90, np.abs(np.sin(p[:, 1] * (0.65 / U) + p[:, 0] * (0.45 / U))))
            col = mix(HAIR_LO, HAIR_HI, 0.28 + 0.72 * up_t)
            col = mix(col, CREST_HI, flow * 0.30)
            h = 0.56 + flow * 0.14
        elif kind == P_PILLAR:
            swirl = smoothstep(0.55, 0.92, np.abs(np.sin(ex_v * math.pi * 6.0 + np.arctan2(p[:, 1], p[:, 0]) * 3.0)))
            col = mix(PILLAR_LO, PILLAR_HI, 0.25 + 0.75 * up_t)
            col = mix(col, CREST_HI, swirl * 0.42)
            h = 0.54 + swirl * 0.18
        elif kind == P_CREST:
            col = mix(CREST_LO, CREST_HI, 0.35 + 0.65 * smoothstep(0.15, 0.9, ex_v))
            h = 0.64
        else:
            col = mix(RIBBON_LO, RIBBON_HI, 0.32 + 0.68 * up_t)
            h = 0.58
        return col, h

    albedo, normal = bake_textures(V, N, T, P, E, UV, paint_fn, PILLAR_LO, bump_strength=2.2)
    compile_model(model_name, lua_global, bones, V, N, W, T, UV / TEX, albedo, normal, surfaceprop="water" if is_water else "mud", phong_exp=phong_exp, phong_boost=phong_boost, rim_boost=rim_boost, illum_z=44 * U)
    prev = rf"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\scratch\preview_{model_name}.png"
    render_auto_sheet(prev, bones, V, N, W, T, UV, albedo, bg=(18, 26, 38) if is_water else (28, 24, 20), views=[
        ("Front 3/4", 35, 16, {}),
        ("Side Profile", 90, 8, {}),
        ("Rear 3/4", -135, 18, {}),
        ("Wave Surge", 42, 18, {"arm_L": (-36, 0, -18), "arm_R": (-36, 0, 18), "wave_ring": (0, 28, 0)}),
    ])
    save_spawn_icon(prev, model_name)


if __name__ == "__main__":
    _build_elemental_unit("dryad", "TBMG_DRYAD", 1.0, is_water=False)
    _build_elemental_unit("undine", "TBMG_UNDINE", 1.05, is_water=True)
