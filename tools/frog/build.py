"""Build the realistic sculpted Giant Bullfrog model: SDF sculpt, 2048px wet-skin
albedo + bump/normal map baking, bone rigging, studiomdl compile, and preview render.

    python tools/frog/build.py
Writes:
    models/tbmg/frog/giant_frog.{mdl,vvd,dx90.vtx}
    materials/models/tbmg/frog/frog_skin.{vtf,vmt}
    materials/models/tbmg/frog/frog_normal.vtf
    materials/models/tbmg/frog/frog_eye.{vtf,vmt}
    lua/autorun/sh_tbmg_frog_bones.lua
"""
import importlib.util
import math
import os
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(REPO, "tools", "dragon"))
sys.path.append(os.path.join(REPO, "tools", "vehicles"))

import sculpt as sc  # noqa: E402


def _load_write_vtf():
    spec = importlib.util.spec_from_file_location(
        "tbmg_vehbuild_tool",
        os.path.join(REPO, "tools", "vehicles", "build.py"),
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.write_vtf


write_vtf = _load_write_vtf()

GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
STUDIOMDL = os.path.join(GMOD, "bin", "studiomdl.exe")
GAME = os.path.join(GMOD, "garrysmod")
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_frogbuild")
MODEL_REL = "models/tbmg/frog"
MODEL_OUT = os.path.join(REPO, *MODEL_REL.split("/"))
MAT_OUT = os.path.join(REPO, "materials", *MODEL_REL.split("/"))
TEX = 1024  # Crisp 1024px albedo + 1024px normal map (~2 MB total, fast bake & load!)

SCALE = 1.68  # Design units -> Source units (~115u long x ~108u wide x ~78u tall sitting!)

# Paint IDs
BODY, HEAD_P, JAW_P, THROAT_P, EYEBALL, LID_P, WEB_P, TONGUE_BASE = range(8)

# Skeleton: (name, parent, joint_xyz_design)
EYE_C = (25.5, 11.4, 39.2)
HEAD_J = (14.5, 0.0, 29.0)
JAW_J = (14.0, 0.0, 26.5)

BONES = [
    ("root", None, (0.0, 0.0, 0.0)),
    ("hips", "root", (-16.0, 0.0, 15.0)),
    ("spine", "hips", (0.0, 0.0, 22.0)),
    ("belly", "spine", (0.0, 0.0, 17.0)),
    ("belly_L", "belly", (1.0, 18.0, 20.0)),
    ("belly_R", "belly", (1.0, -18.0, 20.0)),
    ("belly_top", "belly", (-3.0, 0.0, 33.0)),
    ("throat", "spine", (21.0, 0.0, 18.5)),
    ("head", "spine", HEAD_J),
    ("cheek_L", "head", (24.0, 15.0, 29.5)),
    ("cheek_R", "head", (24.0, -15.0, 29.5)),
    ("jaw", "head", JAW_J),
]
for _side, _s in (("L", 1), ("R", -1)):
    BONES += [
        ("eye_" + _side, "head", (EYE_C[0], _s * EYE_C[1], EYE_C[2])),
        ("lid_" + _side, "head", (EYE_C[0], _s * EYE_C[1], EYE_C[2])),
        ("arm_" + _side, "spine", (13.0, _s * 17.0, 23.5)),
        ("fore_" + _side, "arm_" + _side, (21.5, _s * 25.5, 13.5)),
        ("hand_" + _side, "fore_" + _side, (26.5, _s * 18.5, 4.0)),
        ("thigh_" + _side, "hips", (-16.5, _s * 13.5, 15.0)),
        ("shin_" + _side, "thigh_" + _side, (-2.5, _s * 28.5, 20.0)),
        ("foot_" + _side, "shin_" + _side, (-23.5, _s * 26.5, 7.0)),
    ]

BONE_ID = {n: i for i, (n, _, _) in enumerate(BONES)}
PARENT = {n: p for n, p, _ in BONES}
sc.BONES = BONES
sc.BONE_ID = BONE_ID


# ------------------------------------------------------------------ SDF helpers
def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    t = np.clip(t, 0.0, 1.0)[:, None]
    return a * (1.0 - t) + b * t


def noise3(p, scale, seed=0):
    q = p / scale
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3.0 - 2.0 * f)

    def h(dx, dy, dz):
        n = (
            (i[:, 0] + dx) * 374761393
            + (i[:, 1] + dy) * 668265263
            + (i[:, 2] + dz) * 1274126177
            + seed * 1442695041
        )
        n = (n ^ (n >> 13)) * 1103515245
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    x0 = h(0, 0, 0) * (1 - f[:, 0]) + h(1, 0, 0) * f[:, 0]
    x1 = h(0, 1, 0) * (1 - f[:, 0]) + h(1, 1, 0) * f[:, 0]
    x2 = h(0, 0, 1) * (1 - f[:, 0]) + h(1, 0, 1) * f[:, 0]
    x3 = h(0, 1, 1) * (1 - f[:, 0]) + h(1, 1, 1) * f[:, 0]
    y0 = x0 * (1 - f[:, 1]) + x1 * f[:, 1]
    y1 = x2 * (1 - f[:, 1]) + x3 * f[:, 1]
    return y0 * (1 - f[:, 2]) + y1 * f[:, 2]


def fbm(p, base_scale, seed=0):
    return (
        0.55 * noise3(p, base_scale, seed)
        + 0.30 * noise3(p, base_scale * 0.48, seed + 17)
        + 0.15 * noise3(p, base_scale * 0.22, seed + 37)
    )


def one_bone(bone, n):
    w = np.zeros((n, len(BONES)))
    w[:, BONE_ID[bone]] = 1.0
    return w


def weigh_frog(verts, parts, sigma=4.2):
    """Smooth multi-bone skinning with anatomical neighbor constraints."""
    dist = np.full((len(verts), len(BONES)), 1e9)
    for f, bone in parts:
        i = BONE_ID[bone]
        dist[:, i] = np.minimum(dist[:, i], f(verts))
    main = dist.argmin(1)
    near = np.zeros((len(BONES), len(BONES)), bool)
    for n, p, _ in BONES:
        i = BONE_ID[n]
        near[i, i] = True
        if p:
            near[i, BONE_ID[p]] = near[BONE_ID[p], i] = True
    # Allow organic blending between torso, belly bulge zones, hips, throat, and limb roots
    extra_pairs = [
        ("spine", "belly"), ("hips", "belly"), ("spine", "throat"), ("belly", "throat"),
        ("belly", "belly_L"), ("belly", "belly_R"), ("belly", "belly_top"),
        ("spine", "belly_L"), ("spine", "belly_R"), ("spine", "belly_top"),
        ("hips", "belly_L"), ("hips", "belly_R"), ("hips", "belly_top"),
        ("hips", "thigh_L"), ("hips", "thigh_R"), ("spine", "thigh_L"), ("spine", "thigh_R"),
        ("spine", "arm_L"), ("spine", "arm_R"), ("throat", "arm_L"), ("throat", "arm_R"),
        ("head", "spine"), ("head", "throat"), ("head", "cheek_L"), ("head", "cheek_R"),
        ("cheek_L", "spine"), ("cheek_R", "spine"),
    ]
    for a, b in extra_pairs:
        near[BONE_ID[a], BONE_ID[b]] = near[BONE_ID[b], BONE_ID[a]] = True

    best = dist.min(1, keepdims=True)
    w = np.exp(-(dist - best) / sigma)
    w[~near[main]] = 0.0
    order = np.argsort(-w, axis=1)[:, :3]
    out = np.zeros_like(w)
    rows = np.arange(len(verts))[:, None]
    out[rows, order] = w[rows, order]
    s = out.sum(1, keepdims=True)
    return np.where(s > 1e-9, out / np.maximum(s, 1e-9), one_bone("spine", len(verts)))


# ------------------------------------------------------------------ Anatomical SDFs
def torso_parts():
    """Plump arched bullfrog torso, sacral hump, dorsolateral folds, throat sac, and belly bulge zones."""
    P = [
        # Pelvis / rump low near ground + iconic frog sacral hump
        (sc.ball((-19.0, 0.0, 14.5), (16.5, 19.5, 13.0)), "hips"),
        (sc.ball((-12.0, 0.0, 24.5), (12.0, 14.5, 9.5)), "hips"),
        # Main plump belly & arched back
        (sc.ball((0.0, 0.0, 19.0), (22.0, 23.0, 16.5)), "belly"),
        (sc.ball((2.0, 14.0, 19.5), (15.0, 11.5, 12.5)), "belly_L"),
        (sc.ball((2.0, -14.0, 19.5), (15.0, 11.5, 12.5)), "belly_R"),
        (sc.ball((-1.5, 0.0, 29.0), (18.0, 16.0, 10.5)), "belly_top"),
        # Upper chest / neck slope into head
        (sc.ball((11.5, 0.0, 26.5), (14.5, 18.5, 13.0)), "spine"),
        (sc.cone((-16.0, 0.0, 19.0), (14.0, 0.0, 30.0), 12.5, 13.5), "spine"),
        # Inflatable bullfrog vocal sac under chin/chest
        (sc.ball((21.5, 0.0, 18.0), (11.5, 14.5, 10.5)), "throat"),
    ]
    # Subtle raised dorsolateral skin ridges running down both sides of the back (real bullfrog hallmark!)
    for s in (1, -1):
        P.append((sc.cone((12.0, s * 11.5, 34.5), (-14.0, s * 10.0, 24.5), 2.8, 2.2), "belly_top"))
    return P


def leg_parts(side, s):
    """Muscular Z-folded bullfrog hind leg + 4 splayed toes with rounded toe pads."""
    P = [
        # Bulky folded thigh
        (sc.ball((-11.0, s * 22.0, 18.0), (13.0, 11.0, 11.0)), "thigh_" + side),
        (sc.cone((-16.5, s * 14.0, 15.0), (-2.5, s * 29.0, 20.0), 11.0, 8.8), "thigh_" + side),
        # Muscular tucked calf (shin)
        (sc.cone((-2.5, s * 29.0, 20.0), (-23.5, s * 26.5, 7.2), 8.2, 5.2), "shin_" + side),
        (sc.ball((-13.0, s * 28.5, 14.2), (8.8, 6.2, 6.5)), "shin_" + side),
        # Long amphibian tarsus + flat webbed foot arch
        (sc.cone((-23.5, s * 26.5, 7.0), (-4.0, s * 32.0, 3.2), 4.6, 4.2), "foot_" + side),
        (sc.ball((-3.5, s * 32.5, 3.0), (6.5, 6.2, 2.8)), "foot_" + side),
    ]
    # 4 splayed frog hind toes with bulbous sticky amphibian toe pads!
    toes = [
        ((1.5, s * 27.5, 2.5), (14.5, s * 23.0, 1.9), 2.3, 1.5),
        ((2.5, s * 31.0, 2.5), (19.0, s * 30.5, 1.9), 2.5, 1.6),
        ((1.0, s * 34.5, 2.5), (16.5, s * 39.5, 1.9), 2.4, 1.5),
        ((-2.5, s * 36.5, 2.5), (8.5, s * 45.0, 1.9), 2.1, 1.4),
    ]
    for a, b, ra, rb in toes:
        P.append((sc.cone(a, b, ra, rb), "foot_" + side))
        P.append((sc.ball(b, (rb * 1.45, rb * 1.45, rb * 1.05)), "foot_" + side))
    return P, toes


def arm_parts(side, s):
    """Sturdy bowed bullfrog front arm + planted 4-fingered webbed hand."""
    P = [
        (sc.ball((13.0, s * 17.5, 23.5), (7.5, 7.2, 7.2)), "arm_" + side),
        (sc.cone((13.0, s * 17.5, 23.5), (21.5, s * 25.5, 13.5), 6.5, 5.2), "arm_" + side),
        (sc.cone((21.5, s * 25.5, 13.5), (26.5, s * 18.5, 4.0), 5.0, 4.0), "fore_" + side),
        (sc.ball((27.5, s * 18.0, 3.2), (5.0, 5.0, 2.5)), "hand_" + side),
    ]
    fingers = [
        ((29.0, s * 14.5, 2.4), (37.5, s * 10.5, 1.8), 1.9, 1.25),
        ((30.5, s * 17.5, 2.4), (41.5, s * 16.5, 1.8), 2.0, 1.3),
        ((29.5, s * 20.5, 2.4), (39.0, s * 23.5, 1.8), 1.9, 1.25),
        ((27.0, s * 22.0, 2.4), (33.5, s * 28.0, 1.8), 1.7, 1.15),
    ]
    for a, b, ra, rb in fingers:
        P.append((sc.cone(a, b, ra, rb), "hand_" + side))
        P.append((sc.ball(b, (rb * 1.4, rb * 1.4, rb * 1.0)), "hand_" + side))
    return P, fingers


def mouth_lip_z(x):
    """Subtle curved frog smile line sloping gently up toward the rear jaw corners."""
    t = np.clip((x - 14.0) / 29.0, 0.0, 1.0)
    return 27.6 - 2.2 * t + 0.85 * np.sin(t * math.pi)


def head_parts_and_field():
    """Broad parabolic bullfrog skull with raised brow/eye domes, snout nostrils, tympanic eardrums & deep palate."""
    parts = [
        # Broad cranium + wide parabolic upper snout
        (sc.ball((17.0, 0.0, 31.0), (14.5, 18.5, 9.5)), "head"),
        (sc.ball((28.0, 0.0, 29.5), (15.5, 16.5, 7.2)), "head"),
        (sc.ball((37.5, 0.0, 28.6), (7.8, 11.2, 4.6)), "head"),
        # Cheek/jaw-corner pouches (softly driven by cheek_L / cheek_R for mouth-punch bulges!)
        (sc.ball((22.5, 14.0, 29.5), (11.0, 7.5, 6.2)), "cheek_L"),
        (sc.ball((22.5, -14.0, 29.5), (11.0, 7.5, 6.2)), "cheek_R"),
    ]
    for s in (1, -1):
        # High prominent supra-orbital frog eye ridges perched on top of the head!
        parts.append((sc.ball((EYE_C[0] - 1.4, s * (EYE_C[1] - 0.8), EYE_C[2] - 1.0), (6.6, 5.8, 6.2)), "head"))
        parts.append((sc.cone((17.0, s * 11.0, 35.5), (33.0, s * 8.5, 34.5), 3.8, 2.4), "head"))
        # Subtle nostril ridges near snout tip
        parts.append((sc.ball((38.2, s * 3.8, 32.8), (2.2, 2.0, 1.6)), "head"))
        # Sculpted bullfrog tympanic membrane (eardrum) pad behind each eye!
        parts.append((sc.ball((16.8, s * 15.8, 33.0), (4.6, 2.2, 4.2)), "head"))

    base = sc.union([f for f, _ in parts], 3.2)
    # Deeply hollowed upper palate & rear gullet cavity
    palate = sc.ball((26.5, 0.0, 24.5), (15.0, 12.6, 5.2))
    throat_hole = sc.ball((15.0, 0.0, 25.5), (8.5, 10.5, 5.5))
    # Wide clean eye socket cutouts so the bulging golden frog eyeballs sit 100% unobstructed!
    eye_sockets = [sc.ball((EYE_C[0] + 1.8, s * (EYE_C[1] + 1.4), EYE_C[2] + 0.5), 5.6) for s in (1, -1)]
    nostrils = [sc.ball((39.5, s * 3.8, 33.4), 1.05) for s in (1, -1)]

    def f(p):
        d = base(p)
        # Clean mouth-line cut below upper lip ahead of jaw hinge
        lip = mouth_lip_z(p[:, 0])
        qx = 14.5 - p[:, 0]
        qz = p[:, 2] - (lip + 0.1)
        cut = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qz, 0) ** 2) + np.minimum(np.maximum(qx, qz), 0) - 2.0
        d = np.maximum(d, -cut)
        for g in [palate, throat_hole] + eye_sockets + nostrils:
            d = np.maximum(d, -g(p))
        return d

    return parts, f


def jaw_field():
    """Broad curved fleshy lower bullfrog jaw with deep wet pink mouth floor."""
    base = sc.union(
        [
            sc.ball((18.0, 0.0, 24.5), (12.5, 16.5, 5.8)),
            sc.ball((29.0, 0.0, 24.2), (13.8, 14.8, 4.8)),
            sc.ball((37.5, 0.0, 24.6), (6.8, 10.2, 3.4)),
            sc.ball((23.0, 12.0, 24.8), (11.0, 5.5, 4.4)),
            sc.ball((23.0, -12.0, 24.8), (11.0, 5.5, 4.4)),
        ],
        2.6,
    )
    trough = sc.ball((26.5, 0.0, 26.8), (14.2, 12.0, 4.2))

    def f(p):
        d = base(p)
        lip = mouth_lip_z(p[:, 0])
        d = np.maximum(d, p[:, 2] - (lip + 0.35))
        return np.maximum(d, -trough(p))

    return f


# ------------------------------------------------------------------ Realistic Amphibian Painting + Bump Height
MOSS = np.array([46.0, 84.0, 36.0])
OLIVE = np.array([78.0, 106.0, 44.0])
DARK_SPOT = np.array([22.0, 42.0, 18.0])
RIDGE_GOLD = np.array([112.0, 134.0, 58.0])
BELLY_CREAM = np.array([216.0, 212.0, 162.0])
BELLY_MOTTLE = np.array([156.0, 162.0, 110.0])
THROAT_YEL = np.array([228.0, 222.0, 148.0])
MOUTH_PINK = np.array([208.0, 74.0, 88.0])
MOUTH_DEEP = np.array([82.0, 18.0, 28.0])
TYMP_BRONZE = np.array([72.0, 68.0, 34.0])


def paint_and_height(kind, p, n, extra):
    """Returns (RGB 0..255, micro_bump_height 0..1) for realistic wet amphibian skin."""
    m = len(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    flat = lambda c: np.asarray(c, float)[None].repeat(m, 0)

    # Multi-scale organic frog skin pores & warts!
    n_large = fbm(p, 11.0, 11)
    n_med = noise3(p, 4.2, 23)
    n_warts = smoothstep(0.66, 0.84, noise3(p, 2.3, 41))
    n_pores = noise3(p, 0.95, 59)

    if kind == EYEBALL:
        side = np.sign(y)
        c = np.stack([np.full(m, EYE_C[0] + 1.6), side * (EYE_C[1] + 1.2), np.full(m, EYE_C[2] + 0.4)], 1)
        d = p - c
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        # Forward-outward frog gaze
        gaze = np.stack([np.full(m, 0.72), side * 0.66, np.full(m, 0.14)], 1)
        gaze /= np.linalg.norm(gaze, axis=1, keepdims=True)
        right = np.cross(gaze, (0.0, 0.0, 1.0))
        right /= np.linalg.norm(right, axis=1, keepdims=True)
        up = np.cross(right, gaze)
        u, v, w = (d * right).sum(1), (d * up).sum(1), (d * gaze).sum(1)
        r = np.where(w > 0, np.sqrt(u * u + v * v), 9.0)

        # Rich copper-gold marbled bullfrog iris with dark horizontal oval pupil & specular glint!
        iris_ang = np.arctan2(v, u)
        fleck = noise3(np.stack([iris_ang * 7.5, r * 14.0, side * 3.0], 1), 1.0, 83)
        gold_hi = np.array([248.0, 196.0, 54.0])
        copper_lo = np.array([152.0, 82.0, 18.0])
        iris = mix(flat(copper_lo), gold_hi, smoothstep(0.18, 0.78, fleck) * 0.75 + smoothstep(0.8, 0.2, r) * 0.35)
        # Dark bronze limbal outer ring
        col = mix(iris, np.array([28.0, 22.0, 12.0]), smoothstep(0.68, 0.86, r))
        # Iconic horizontal bullfrog pupil (wider than tall!)
        pupil = np.sqrt((u / 0.42) ** 2 + (v / 0.22) ** 2)
        col = mix(col, np.array([8.0, 8.0, 10.0]), smoothstep(1.06, 0.88, pupil) * (w > 0))
        # Subtle golden inner pupil rim
        rim = smoothstep(1.22, 1.04, pupil) * smoothstep(0.92, 1.04, pupil) * (w > 0)
        col = mix(col, np.array([255.0, 224.0, 96.0]), rim * 0.65)
        # Crisp glossy catchlights
        for hu, hv, hr in ((-0.18, 0.16, 0.12), (0.20, -0.13, 0.06)):
            col = mix(col, np.array([255.0, 255.0, 250.0]), smoothstep(hr, hr * 0.55, np.sqrt((u - hu) ** 2 + (v - hv) ** 2)) * (w > 0))
        return col, np.full(m, 0.5)

    if kind == LID_P:
        col = mix(flat(MOSS), OLIVE, n_med)
        col = mix(col, DARK_SPOT, smoothstep(0.68, 0.82, n_warts) * 0.6)
        return col, 0.45 + 0.35 * n_warts + 0.15 * n_pores

    if kind == WEB_P:
        # Thin olive-brown amphibian foot webbing
        col = mix(flat(np.array([62.0, 74.0, 34.0])), np.array([108.0, 114.0, 62.0]), extra * 0.55 + n_med * 0.35)
        return col, 0.45 + 0.20 * n_pores

    if kind == TONGUE_BASE:
        col = mix(flat(np.array([172.0, 28.0, 42.0])), np.array([232.0, 56.0, 68.0]), n_med)
        return col, 0.45 + 0.25 * n_pores

    # Base dorsal mottled bullfrog green -> olive flanks -> cream-yellow underbelly
    belly_mask = smoothstep(0.08, -0.45, n[:, 2]) * smoothstep(30.0, 12.0, z)
    if kind == JAW_P:
        belly_mask = np.maximum(belly_mask, smoothstep(26.0, 21.5, z) * smoothstep(0.15, -0.30, n[:, 2]))
    if kind == THROAT_P:
        belly_mask = np.maximum(belly_mask, smoothstep(0.35, -0.25, n[:, 2]))

    dorsal = mix(flat(MOSS), OLIVE, smoothstep(0.25, 0.78, n_large))

    # Organic leopard/bullfrog dark spots across back & flanks
    spot_field = noise3(p, 4.8, 71) * 0.65 + noise3(p, 2.6, 79) * 0.35
    spots = smoothstep(0.60, 0.72, spot_field) * (1.0 - belly_mask)
    dorsal = mix(dorsal, DARK_SPOT, spots * 0.82)

    # Classic dark transverse bullfrog bands across hind thighs & calves (|y| > 18, x < 12)
    on_leg = smoothstep(16.0, 22.0, np.abs(y)) * smoothstep(14.0, 2.0, x) * smoothstep(0.2, 0.6, 1.0 - belly_mask)
    bars = smoothstep(0.42, 0.75, np.sin(x * 0.58 + z * 0.35 + n_med * 1.4))
    dorsal = mix(dorsal, DARK_SPOT * 0.9, on_leg * bars * 0.68)

    # Subtle golden-olive dorsolateral ridge highlight
    dl_dist = np.abs(np.abs(y) - 10.8)
    dl_mask = smoothstep(3.2, 0.6, dl_dist) * smoothstep(-16.0, -6.0, x) * smoothstep(16.0, 8.0, x) * smoothstep(0.3, 0.75, n[:, 2])
    dorsal = mix(dorsal, RIDGE_GOLD, dl_mask * 0.52)

    # Subtle wart/tubercle tips on dorsal skin
    dorsal = mix(dorsal, DARK_SPOT * 1.15, n_warts * (1.0 - belly_mask) * 0.45)

    # Warm cream belly with faint olive mottling (and richer yellow tint on vocal sac)
    belly_col = mix(flat(BELLY_CREAM), BELLY_MOTTLE, smoothstep(0.50, 0.76, n_large) * 0.65)
    vocal_mask = smoothstep(12.0, 21.0, x) * smoothstep(26.0, 15.0, z) * smoothstep(16.0, 8.0, np.abs(y))
    belly_col = mix(belly_col, THROAT_YEL, vocal_mask * 0.68)

    col = mix(dorsal, belly_col, belly_mask)

    # Head-specific details: nostrils, bronze tympanic eardrums, & wet pink-crimson inner mouth!
    if kind in (HEAD_P, JAW_P):
        lip = mouth_lip_z(x)
        if kind == HEAD_P:
            # Tympanic membranes (circular bronze eardrums behind eyes)
            for s in (1, -1):
                td = np.sqrt((x - 16.8) ** 2 + (y - s * 16.2) ** 2 + (z - 33.0) ** 2)
                ring = smoothstep(4.6, 3.7, td)
                inner_t = smoothstep(3.3, 2.2, td)
                col = mix(col, DARK_SPOT * 0.85, ring * 0.75)
                col = mix(col, TYMP_BRONZE, inner_t * 0.88)
                # Dark nostril openings
                nd = np.sqrt((x - 39.2) ** 2 + (y - s * 3.8) ** 2 + (z - 33.2) ** 2)
                col = mix(col, np.array([12.0, 16.0, 10.0]), smoothstep(1.8, 0.9, nd))
            # Wet pink palate strictly recessed inside upper mouth (keeps outer green lip clean!)
            in_cav = smoothstep(1.02, 0.84, np.sqrt(((x - 25.0) / 14.0) ** 2 + (y / 11.6) ** 2 + ((z - 25.0) / 5.0) ** 2)) * smoothstep(-0.15, -0.60, n[:, 2])
        else:
            in_cav = smoothstep(1.02, 0.84, np.sqrt(((x - 25.0) / 13.2) ** 2 + (y / 10.8) ** 2 + ((z - 26.8) / 4.4) ** 2)) * smoothstep(0.25, 0.68, n[:, 2])

        mouth_flesh = mix(flat(MOUTH_DEEP), MOUTH_PINK, smoothstep(14.0, 32.0, x))
        mouth_flesh = mouth_flesh * (0.90 + 0.18 * n_pores)[:, None]
        col = mix(col, mouth_flesh, np.clip(in_cav, 0.0, 1.0))

    # Micro-height for normal map: prominent dorsal warts + fine bumpy amphibian skin pores!
    h = 0.35 + 0.45 * n_warts * (1.0 - belly_mask * 0.75) + 0.20 * n_pores
    return col, np.clip(h, 0.0, 1.0)


# ------------------------------------------------------------------ Assemble full frog mesh
def assemble():
    skin = sc.Mesh()

    # 1. Torso + throat sac + belly bulge regions
    t_parts = torso_parts()
    body_f = sc.union([f for f, _ in t_parts], 4.2)
    V, T, N = sc.mesh_field(body_f, (-40, -34, -2), (38, 34, 46), 1.55, smooth=3)
    skin.add(V, N, weigh_frog(V, t_parts, sigma=4.5), BODY, T)

    # 2. Folded hind legs (separate watertight meshes so folded thigh/calf never fuse into flank!)
    leg_fields = []
    for side, s in (("L", 1), ("R", -1)):
        l_parts, toes = leg_parts(side, s)
        leg_f = sc.union([f for f, _ in l_parts], 2.2)
        leg_fields.append(leg_f)
        y0, y1 = min(s * 6, s * 52), max(s * 6, s * 52)
        V, T, N = sc.mesh_field(leg_f, (-34, y0, -2), (26, y1, 34), 1.35, smooth=2)
        skin.add(V, N, weigh_frog(V, l_parts + [(sc.ball((-16.5, s * 13.5, 15.0), 10.0), "hips")], sigma=3.5), BODY, T)
        # Webbing membranes stretched cleanly between the 4 hind toes!
        for k in range(3):
            a0, b0 = np.array(toes[k][0]), np.array(toes[k][1])
            a1, b1 = np.array(toes[k + 1][0]), np.array(toes[k + 1][1])
            mid = (a0 + a1) * 0.5
            tip0 = a0 + (b0 - a0) * 0.80
            tip1 = a1 + (b1 - a1) * 0.80
            sc.sheet(skin, mid, tip0, tip1, lambda P, side=side: one_bone("foot_" + side, len(P)), WEB_P, n=5)

    # 3. Front arms + planted 4-fingered webbed hands
    arm_fields = []
    for side, s in (("L", 1), ("R", -1)):
        a_parts, fingers = arm_parts(side, s)
        arm_f = sc.union([f for f, _ in a_parts], 1.8)
        arm_fields.append(arm_f)
        y0, y1 = min(s * 6, s * 36), max(s * 6, s * 36)
        V, T, N = sc.mesh_field(arm_f, (4, y0, -2), (46, y1, 34), 1.25, smooth=2)
        skin.add(V, N, weigh_frog(V, a_parts + [(sc.ball((13.0, s * 17.0, 23.5), 8.0), "spine")], sigma=3.2), BODY, T)
        for k in range(3):
            a0, b0 = np.array(fingers[k][0]), np.array(fingers[k][1])
            a1, b1 = np.array(fingers[k + 1][0]), np.array(fingers[k + 1][1])
            mid = (a0 + a1) * 0.5
            tip0 = a0 + (b0 - a0) * 0.62
            tip1 = a1 + (b1 - a1) * 0.62
            sc.sheet(skin, mid, tip0, tip1, lambda P, side=side: one_bone("hand_" + side, len(P)), WEB_P, n=4)

    # 4. Sculpted broad bullfrog upper skull + cheeks + eye ridges + eardrums
    h_parts, head_f = head_parts_and_field()
    V, T, N = sc.mesh_field(head_f, (2, -26, 20), (48, 26, 48), 1.25, smooth=2)
    skin.add(V, N, weigh_frog(V, h_parts, sigma=4.0), HEAD_P, T)

    # 5. Articulated lower jaw (moves cleanly on "jaw" bone!)
    jaw_f = jaw_field()
    V, T, N = sc.mesh_field(jaw_f, (4, -22, 16), (46, 22, 31), 1.25, smooth=2)
    skin.add(V, N, one_bone("jaw", len(V)), JAW_P, T)

    # 6. Resting fleshy red tongue pad tucked inside lower jaw floor
    ell = sc.ellipsoid
    ell(skin, (25.0, 0.0, 24.1), (8.8, 7.6, 1.9), "jaw", TONGUE_BASE, seg=16, ring=10)

    # 7. Prominent glossy golden-copper frog eyeballs + blinking upper eyelids!
    for side, s in (("L", 1), ("R", -1)):
        ec = (EYE_C[0] + 1.6, s * (EYE_C[1] + 1.2), EYE_C[2] + 0.4)
        ell(skin, ec, 4.65, "eye_" + side, EYEBALL, seg=26, ring=20)
        gaze = np.array([0.72, s * 0.66, 0.14])
        gaze /= np.linalg.norm(gaze)
        ell(
            skin,
            ec,
            5.05,
            "lid_" + side,
            LID_P,
            seg=24,
            ring=16,
            keep=lambda d, gaze=gaze: d @ gaze > -0.25 and d[2] > 0.56,
            double=True,
        )

    skin.done()
    occluder = sc.union([body_f, head_f] + leg_fields + arm_fields, 1.0)
    return skin, occluder


# ------------------------------------------------------------------ UV unwrap, albedo + normal map bake
def charts(V, T):
    face = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-12)
    edges = {}
    for i, (a, b, c) in enumerate(T.tolist()):
        for e in ((a, b), (b, c), (c, a)):
            edges.setdefault((min(e), max(e)), []).append(i)
    near = [[] for _ in range(len(T))]
    for tris in edges.values():
        for i in tris:
            near[i].extend(j for j in tris if j != i)
    f = face.tolist()
    chart = [-1] * len(T)
    seeds = []
    for start in range(len(T)):
        if chart[start] >= 0:
            continue
        k = len(seeds)
        sx, sy, sz = f[start]
        seeds.append(f[start])
        chart[start] = k
        stack = [start]
        while stack:
            i = stack.pop()
            for j in near[i]:
                if chart[j] < 0 and f[j][0] * sx + f[j][1] * sy + f[j][2] * sz > 0.52:
                    chart[j] = k
                    stack.append(j)
    return np.array(chart), np.array(seeds)


def unwrap(V, T, boost):
    chart, seeds = charts(V, T)
    order = np.argsort(chart, kind="stable")
    starts = np.r_[0, np.nonzero(np.diff(chart[order]))[0] + 1, len(T)]
    boxes = []
    for a, b in zip(starts, starts[1:]):
        tris = order[a:b]
        n = seeds[chart[tris[0]]]
        u = np.cross(n, (0.0, 0.0, 1.0) if abs(n[2]) < 0.9 else (1.0, 0.0, 0.0))
        u /= np.linalg.norm(u)
        v = np.cross(n, u)
        uv = np.stack([V[T[tris]] @ u, V[T[tris]] @ v], 2) * boost[tris][:, None, None]
        uv -= uv.reshape(-1, 2).min(0)
        size = uv.reshape(-1, 2).max(0)
        boxes.append((tris, uv, size))

    pad = 2

    def pack(density):
        out = [None] * len(boxes)
        x = y = row = 0
        for k in sorted(range(len(boxes)), key=lambda k: -boxes[k][2][1]):
            w, h = boxes[k][2] * density + pad * 2 + 1
            if w > TEX:
                return None
            if x + w > TEX:
                x, y, row = 0, y + row, 0
            out[k] = (x + pad, y + pad)
            x += w
            row = max(row, h)
        return out if y + row <= TEX else None

    lo, hi = 0.5, 40.0
    for _ in range(28):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if pack(mid) else (lo, mid)
    at = pack(lo)
    UV = np.zeros((len(T), 3, 2))
    for (tris, uv, _), o in zip(boxes, at):
        UV[tris] = uv * lo + o
    return UV, lo


def bake_albedo_and_normal(skin, UV, occluder):
    V, T = skin.v, skin.t
    px, tri, bary = [], [], []
    for i in range(len(T)):
        a, b, c = UV[i]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c) - 1).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c) + 1).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, TEX - 1), min(y1, TEX - 1)
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9 or x1 < x0 or y1 < y0:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        X, Y = X.ravel(), Y.ravel()
        l0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / d
        l1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / d
        l2 = 1.0 - l0 - l1
        m = 1.2 / max(math.sqrt(abs(d)), 1.0)
        keep = (l0 > -m) & (l1 > -m) & (l2 > -m)
        if not keep.any():
            continue
        px.append((Y[keep] - 0.5).astype(int) * TEX + (X[keep] - 0.5).astype(int))
        tri.append(np.full(keep.sum(), i))
        bary.append(np.stack([l0[keep], l1[keep], l2[keep]], 1))

    px, tri, bary = np.concatenate(px), np.concatenate(tri), np.concatenate(bary)
    order = np.argsort(bary.min(1), kind="stable")
    px, tri, bary = px[order], tri[order], bary[order]
    bary = np.clip(bary, 0.0, 1.0)
    bary /= bary.sum(1, keepdims=True)

    image = np.zeros((TEX * TEX, 3))
    height = np.full(TEX * TEX, 0.5)
    filled = np.zeros(TEX * TEX, bool)

    CHUNK = 180000
    for a in range(0, len(px), CHUNK):
        s = slice(a, a + CHUNK)
        ids = T[tri[s]]
        w = bary[s][:, :, None]
        p = (V[ids] * w).sum(1)
        n = (skin.n[ids] * w).sum(1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        extra = (skin.extra[ids] * w[:, :, 0]).sum(1)
        kinds = skin.paint[ids[:, 0]]
        col = np.zeros((len(p), 3))
        h = np.full(len(p), 0.5)
        for k in np.unique(kinds):
            mask = kinds == k
            col[mask], h[mask] = paint_and_height(int(k), p[mask], n[mask], extra[mask])
        # Soft ambient occlusion in leg/jaw/belly crevices!
        soft = np.isin(kinds, (BODY, HEAD_P, JAW_P, THROAT_P, LID_P))
        if soft.any():
            q, nq = p[soft], n[soft]
            occ = sum(np.clip(d - occluder(q + nq * d), 0, d) / d for d in (1.5, 4.2, 8.5)) / 3.0
            col[soft] *= (1.0 - 0.52 * np.clip(occ, 0.0, 1.0))[:, None]
        image[px[s]] = col
        height[px[s]] = h
        filled[px[s]] = True

    image = image.reshape(TEX, TEX, 3)
    height = height.reshape(TEX, TEX)
    filled = filled.reshape(TEX, TEX)
    for _ in range(6):
        acc = np.zeros_like(image)
        hacc = np.zeros_like(height)
        num = np.zeros((TEX, TEX))
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            f = np.roll(filled, (dy, dx), (0, 1))
            acc += np.roll(image, (dy, dx), (0, 1)) * f[:, :, None]
            hacc += np.roll(height, (dy, dx), (0, 1)) * f
            num += f
        grow = (~filled) & (num > 0)
        image[grow] = acc[grow] / num[grow][:, None]
        height[grow] = hacc[grow] / num[grow]
        filled |= grow
    image[~filled] = MOSS

    # Derive genuine tangent-space wet-wart normal map from baked height field!
    gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 4.2
    gy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 4.2
    nz = np.ones_like(gx)
    inv_l = 1.0 / np.sqrt(gx * gx + gy * gy + nz * nz)
    nx, ny, nz = -gx * inv_l, -gy * inv_l, nz * inv_l
    # Alpha channel encodes Phong exponent/wetness mask (glossy moist frog skin!)
    norm_rgba = np.stack(
        [
            np.clip((nx * 0.5 + 0.5) * 255, 0, 255),
            np.clip((ny * 0.5 + 0.5) * 255, 0, 255),
            np.clip((nz * 0.5 + 0.5) * 255, 0, 255),
            np.clip((0.55 + 0.40 * height) * 255, 0, 255),
        ],
        axis=2,
    ).astype(np.uint8)

    albedo_img = Image.fromarray(np.clip(image, 0, 255).astype(np.uint8), "RGB")
    normal_img = Image.fromarray(norm_rgba, "RGBA")
    return albedo_img, normal_img


# ------------------------------------------------------------------ SMD / QC / Lua bones
def nodes():
    out = ["version 1", "nodes"]
    for i, (name, parent, _) in enumerate(BONES):
        out.append('%d "%s" %d' % (i, name, BONE_ID[parent] if parent else -1))
    out += ["end", "skeleton", "time 0"]
    joint = {n: np.array(j, float) for n, _, j in BONES}
    for i, (name, parent, j) in enumerate(BONES):
        rel = (joint[name] - (joint[parent] if parent else 0.0)) * SCALE
        out.append("%d %.4f %.4f %.4f 0 0 0" % (i, *rel))
    out.append("end")
    return out


def write_smd(path, V, N, W, T, UV, materials):
    out = nodes() + ["triangles"]
    Vs = V * SCALE
    links = []
    for w in W:
        ids = np.nonzero(w > 0.01)[0]
        if len(ids) == 0:
            ids = np.array([BONE_ID["spine"]])
            tot = 1.0
            links.append("%d 1 %d 1.0000" % (ids[0], ids[0]))
            continue
        ids = ids[np.argsort(-w[ids])][:3]
        tot = w[ids].sum()
        links.append("%d %d %s" % (ids[0], len(ids), " ".join("%d %.4f" % (i, w[i] / tot) for i in ids)))
    head = ["%.4f %.4f %.4f %.4f %.4f %.4f" % (*v, *n) for v, n in zip(Vs, N)]
    for t, uv, mat in zip(T.tolist(), UV, materials):
        out.append(mat)
        for k in range(3):
            i = t[k]
            bone, rest = links[i].split(" ", 1)
            out.append("%s %s %.5f %.5f %s" % (bone, head[i], uv[k][0], 1.0 - uv[k][1], rest))
    out.append("end")
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def write_vmt(name, shader, params):
    with open(os.path.join(MAT_OUT, name + ".vmt"), "w", newline="\n") as f:
        f.write('"%s"\n{\n' % shader)
        for k, v in params.items():
            f.write('\t"%s" "%s"\n' % (k, v))
        f.write("}\n")


def write_bones_lua():
    out = [
        "-- Generated by tools/frog/build.py: Giant Bullfrog skeleton joints.",
        "if SERVER then AddCSLuaFile() end",
        "",
        "TBMG_FROG_BONES = {",
    ]
    for name, parent, j in BONES:
        out.append('    { "%s", "%s", %.2f, %.2f, %.2f },' % ((name, parent or "") + tuple(np.array(j, float) * SCALE)))
    out.append("}")
    out.append("TBMG_FROG_SCALE = %.3f" % SCALE)
    with open(os.path.join(REPO, "lua", "autorun", "sh_tbmg_frog_bones.lua"), "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


# ------------------------------------------------------------------ Software Preview Renderer
def render_preview(V, N, T, UV, albedo_img, out_path):
    tex = np.asarray(albedo_img.convert("RGB"), float)
    Vs = V * SCALE

    def render_view(az, el, dist, target, W=440, H=380):
        a, e = math.radians(az), math.radians(el)
        tgt = np.array(target, float)
        eye = tgt + dist * np.array([math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)])
        fwd = (tgt - eye) / np.linalg.norm(tgt - eye)
        right = np.cross(fwd, (0.0, 0.0, 1.0))
        right /= np.linalg.norm(right)
        up = np.cross(right, fwd)
        f = (H / 2) / math.tan(math.radians(30) / 2)

        q = Vs - eye
        Z = q @ fwd
        S = np.stack([W / 2 + f * (q @ right) / Z, H / 2 - f * (q @ up) / Z], 1)

        color = np.full((H, W, 3), (28.0, 34.0, 42.0))
        depth = np.full((H, W), 1e18)
        key = np.array([0.50, -0.40, 0.76])
        key /= np.linalg.norm(key)

        for i, (a_, b_, c_) in enumerate(T.tolist()):
            p0, p1, p2 = S[a_], S[b_], S[c_]
            area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0])
            if area >= -1e-9:
                continue
            x0, x1 = max(int(min(p0[0], p1[0], p2[0])), 0), min(int(max(p0[0], p1[0], p2[0])) + 1, W - 1)
            y0, y1 = max(int(min(p0[1], p1[1], p2[1])), 0), min(int(max(p0[1], p1[1], p2[1])) + 1, H - 1)
            if x1 < x0 or y1 < y0:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            l0 = ((p1[0] - X) * (p2[1] - Y) - (p1[1] - Y) * (p2[0] - X)) / area
            l1 = ((p2[0] - X) * (p0[1] - Y) - (p2[1] - Y) * (p0[0] - X)) / area
            l2 = 1.0 - l0 - l1
            inside = (l0 >= -1e-4) & (l1 >= -1e-4) & (l2 >= -1e-4)
            if not inside.any():
                continue
            yy, xx = (Y[inside] - 0.5).astype(int), (X[inside] - 0.5).astype(int)
            w = np.stack([l0[inside], l1[inside], l2[inside]], 1)
            z = 1.0 / (w @ (1.0 / Z[[a_, b_, c_]]))
            win = z < depth[yy, xx]
            if not win.any():
                continue
            yy, xx, w, z = yy[win], xx[win], w[win], z[win]
            depth[yy, xx] = z
            uv = w @ UV[i]
            tx = np.clip((uv[:, 0] * tex.shape[1]).astype(int), 0, tex.shape[1] - 1)
            ty = np.clip((uv[:, 1] * tex.shape[0]).astype(int), 0, tex.shape[0] - 1)
            base = tex[ty, tx]
            n = w @ N[[a_, b_, c_]]
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            v = eye - w @ Vs[[a_, b_, c_]]
            v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)
            half = (n @ key) * 0.5 + 0.5
            light = 0.32 + 0.85 * half ** 2 + 0.12 * n[:, 2]
            r = 2.0 * (n @ key)[:, None] * n - key
            spec = np.clip((r * v).sum(1), 0, 1) ** 22 * 85
            rim = np.clip(1.0 - (n * v).sum(1), 0, 1) ** 3.5 * 50
            color[yy, xx] = np.clip(base * light[:, None] + (spec + rim)[:, None], 0, 255)
        return Image.fromarray(color.astype(np.uint8), "RGB")

    v1 = render_view(-34, 16, 250, (10, 0, 36))
    v2 = render_view(82, 12, 260, (4, 0, 34))
    sheet = Image.new("RGB", (880, 380))
    sheet.paste(v1, (0, 0))
    sheet.paste(v2, (440, 0))
    sheet.save(out_path)


def main():
    for d in (WORK, MODEL_OUT, MAT_OUT):
        os.makedirs(d, exist_ok=True)

    print("Sculpting Giant Bullfrog SDF meshes...")
    skin, occluder = assemble()
    V, T = skin.v, skin.t
    kinds = skin.paint[T[:, 0]]
    print(f"Sculpted {len(V)} vertices, {len(T)} triangles")

    boost = np.ones(len(T))
    boost[np.isin(kinds, (HEAD_P, JAW_P))] = 1.65
    boost[np.isin(kinds, (EYEBALL, LID_P))] = 2.8
    UV, density = unwrap(V, T, boost)
    print(f"UV unwrapped ({density:.1f} texels/unit)")

    albedo_img, normal_img = bake_albedo_and_normal(skin, UV, occluder)
    albedo_img.save(os.path.join(WORK, "frog_skin.png"))
    UV_norm = UV / TEX

    material = np.full(len(T), "frog_skin", dtype=object)
    material[np.isin(kinds, (EYEBALL,))] = "frog_eye"

    write_vtf(os.path.join(MAT_OUT, "frog_skin.vtf"), albedo_img.convert("RGBA"), compress=True)
    write_vtf(os.path.join(MAT_OUT, "frog_normal.vtf"), normal_img, compress=False)
    write_vtf(os.path.join(MAT_OUT, "frog_eye_normal.vtf"), Image.new("RGBA", (8, 8), (128, 128, 255, 255)), compress=False)

    write_vmt(
        "frog_skin",
        "VertexLitGeneric",
        {
            "$basetexture": MODEL_REL + "/frog_skin",
            "$bumpmap": MODEL_REL + "/frog_normal",
            "$halflambert": 1,
            "$phong": 1,
            "$phongexponent": 28,
            "$phongboost": 1.65,
            "$phongfresnelranges": "[0.22 0.62 1.0]",
            "$rimlight": 1,
            "$rimlightexponent": 5,
            "$rimlightboost": 0.45,
        },
    )
    write_vmt(
        "frog_eye",
        "VertexLitGeneric",
        {
            "$basetexture": MODEL_REL + "/frog_skin",
            "$bumpmap": MODEL_REL + "/frog_eye_normal",
            "$halflambert": 1,
            "$phong": 1,
            "$phongexponent": 110,
            "$phongboost": 4.0,
            "$phongfresnelranges": "[0.55 0.85 1.0]",
            "$rimlight": 1,
            "$rimlightexponent": 8,
            "$rimlightboost": 0.65,
        },
    )

    write_smd(os.path.join(WORK, "body.smd"), V, skin.n, skin.w, T, UV_norm, material)
    with open(os.path.join(WORK, "ref.smd"), "w", newline="\n") as f:
        f.write("\n".join(nodes()) + "\n")

    lo, hi = (V.min(0) - 16) * SCALE, (V.max(0) + 16) * SCALE
    qc = [
        '$modelname "tbmg/frog/giant_frog.mdl"',
        '$cdmaterials "%s/"' % MODEL_REL,
        '$surfaceprop "flesh"',
        '$body "body" "body.smd"',
        "$bbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$cbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$illumposition 0 0 %.0f" % (36 * SCALE),
        '$sequence "idle" "ref.smd" fps 1',
    ]
    with open(os.path.join(WORK, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")

    r = subprocess.run(
        [STUDIOMDL, "-game", GAME, "-nop4", os.path.join(WORK, "model.qc")],
        capture_output=True,
        text=True,
        cwd=WORK,
    )
    built = os.path.join(GAME, *MODEL_REL.split("/"))
    if r.returncode != 0 or not os.path.isfile(os.path.join(built, "giant_frog.mdl")):
        print(r.stdout[-4000:], r.stderr[-1000:])
        raise SystemExit("studiomdl failed!")

    for ext in (".mdl", ".vvd", ".dx90.vtx"):
        shutil.copyfile(os.path.join(built, "giant_frog" + ext), os.path.join(MODEL_OUT, "giant_frog" + ext))
    shutil.rmtree(built)

    write_bones_lua()
    preview_path = os.path.join(WORK, "preview_frog.png")
    render_preview(V, skin.n, T, UV_norm, albedo_img, preview_path)
    print("SUCCESS! Built:", os.path.join(MODEL_OUT, "giant_frog.mdl"))
    print("Preview saved:", preview_path)


if __name__ == "__main__":
    main()
