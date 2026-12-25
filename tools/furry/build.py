"""Build the VRChat-avatar-style Giant Furry ('The Big Furry') model:
SDF sculpt, 1024px stylized fur + anime-eye + cyber-collar albedo & fur-strand
normal map baking, full digitigrade + throat/belly/ear/tail bone rigging,
studiomdl compile, and software preview render.

    python tools/furry/build.py
Writes:
    models/tbmg/furry/big_furry.{mdl,vvd,dx90.vtx}
    materials/models/tbmg/furry/furry_fur.{vtf,vmt}
    materials/models/tbmg/furry/furry_normal.vtf
    materials/models/tbmg/furry/furry_eye.{vtf,vmt}
    materials/models/tbmg/furry/furry_glow.{vtf,vmt}
    lua/autorun/sh_tbmg_big_furry_bones.lua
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
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_furrybuild")
MODEL_REL = "models/tbmg/furry"
MODEL_OUT = os.path.join(REPO, *MODEL_REL.split("/"))
MAT_OUT = os.path.join(REPO, "materials", *MODEL_REL.split("/"))
TEX = 1024

# Giant scale: ~100 design units tall (including ears) -> ~240 Source units (~3.3x player height!)
SCALE = 2.40

# Paint IDs
FUR_BODY, FUR_HEAD, JAW_P, TONGUE_P, FANG_P, EYEBALL, LID_P, HAIR_P, COLLAR_P, GLOW_P, PAW_PAD = range(11)

EYE_C = (9.8, 4.6, 80.8)
HEAD_J = (2.0, 0.0, 74.5)
JAW_J = (5.8, 0.0, 74.2)

BONES = [
    ("root", None, (0.0, 0.0, 0.0)),
    ("hips", "root", (0.0, 0.0, 41.0)),
    ("spine", "hips", (0.0, 0.0, 47.5)),
    ("belly", "spine", (3.5, 0.0, 47.0)),
    ("belly_L", "belly", (3.5, 8.0, 47.0)),
    ("belly_R", "belly", (3.5, -8.0, 47.0)),
    ("belly_front", "belly", (9.5, 0.0, 46.5)),
    ("chest", "spine", (0.5, 0.0, 57.5)),
    ("neck_low", "chest", (1.2, 0.0, 66.0)),
    ("neck_mid", "neck_low", (1.8, 0.0, 70.5)),
    ("head", "neck_mid", HEAD_J),
    ("cheek_L", "head", (8.0, 8.2, 76.2)),
    ("cheek_R", "head", (8.0, -8.2, 76.2)),
    ("jaw", "head", JAW_J),
    ("tail_1", "hips", (-7.5, 0.0, 40.5)),
    ("tail_2", "tail_1", (-21.0, 0.0, 38.5)),
    ("tail_3", "tail_2", (-35.0, 0.0, 44.0)),
]
for _side, _s in (("L", 1), ("R", -1)):
    BONES += [
        ("eye_" + _side, "head", (EYE_C[0], _s * EYE_C[1], EYE_C[2])),
        ("lid_" + _side, "head", (EYE_C[0], _s * EYE_C[1], EYE_C[2])),
        ("ear_" + _side, "head", (0.8, _s * 6.4, 85.8)),
        ("arm_" + _side, "chest", (-0.5, _s * 11.8, 62.5)),
        ("fore_" + _side, "arm_" + _side, (-1.2, _s * 16.0, 50.0)),
        ("hand_" + _side, "fore_" + _side, (3.2, _s * 15.5, 38.8)),
        ("thigh_" + _side, "hips", (0.0, _s * 6.8, 40.5)),
        ("shin_" + _side, "thigh_" + _side, (5.2, _s * 8.0, 24.5)),
        ("ankle_" + _side, "shin_" + _side, (-3.6, _s * 7.6, 12.2)),
        ("foot_" + _side, "ankle_" + _side, (3.2, _s * 7.8, 3.0)),
    ]

BONE_ID = {n: i for i, (n, _, _) in enumerate(BONES)}
sc.BONES = BONES
sc.BONE_ID = BONE_ID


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


def one_bone(bone, n):
    w = np.zeros((n, len(BONES)))
    w[:, BONE_ID[bone]] = 1.0
    return w


def weigh_furry(verts, parts, sigma=3.4):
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
    extra_pairs = [
        ("spine", "belly"), ("hips", "belly"), ("chest", "belly"),
        ("belly", "belly_L"), ("belly", "belly_R"), ("belly", "belly_front"),
        ("spine", "belly_L"), ("spine", "belly_R"), ("spine", "belly_front"),
        ("hips", "belly_L"), ("hips", "belly_R"), ("hips", "belly_front"),
        ("hips", "thigh_L"), ("hips", "thigh_R"),
        ("chest", "arm_L"), ("chest", "arm_R"),
        ("chest", "neck_low"), ("neck_low", "neck_mid"), ("neck_mid", "head"),
        ("head", "cheek_L"), ("head", "cheek_R"),
        ("head", "ear_L"), ("head", "ear_R"),
        ("hips", "tail_1"), ("tail_1", "tail_2"), ("tail_2", "tail_3"),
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


# ------------------------------------------------------------------ Sculpted VRChat Anthro Body Parts
def torso_and_tail_parts():
    P = [
        # Athletic hips & plush pelvis (great silhouette for sitting too!)
        (sc.ball((0.0, 0.0, 41.2), (8.2, 10.2, 6.8)), "hips"),
        (sc.ball((-3.2, 0.0, 40.2), (6.5, 9.2, 6.0)), "hips"),
        # Tapered waist + belly deformation zones
        (sc.cone((0.0, 0.0, 41.5), (0.5, 0.0, 56.5), 7.4, 8.6), "spine"),
        (sc.ball((3.2, 0.0, 47.2), (6.2, 7.6, 6.8)), "belly"),
        (sc.ball((3.0, 6.2, 47.2), (4.8, 4.2, 5.4)), "belly_L"),
        (sc.ball((3.0, -6.2, 47.2), (4.8, 4.2, 5.4)), "belly_R"),
        (sc.ball((7.0, 0.0, 46.8), (4.4, 5.8, 5.6)), "belly_front"),
        # Broad athletic furry chest + smooth lush V-shaped chest ruff!
        (sc.ball((0.4, 0.0, 58.2), (8.4, 11.6, 8.0)), "chest"),
        (sc.ball((5.2, 0.0, 59.6), (5.8, 8.2, 6.2)), "chest"),
        (sc.cone((6.2, 0.0, 63.2), (9.0, 0.0, 53.8), 5.2, 1.8), "chest"),
        # Sleek sculpted neck (two segments so swallowed bulge travels cleanly down!)
        (sc.cone((1.0, 0.0, 63.5), (1.6, 0.0, 69.5), 5.4, 4.5), "neck_low"),
        (sc.cone((1.6, 0.0, 69.0), (2.2, 0.0, 75.0), 4.5, 4.3), "neck_mid"),
        # Lush massive VRChat fox/wolf tail!
        (sc.cone((-6.5, 0.0, 40.5), (-21.0, 0.0, 38.5), 4.6, 8.8), "tail_1"),
        (sc.ball((-19.5, 0.0, 38.8), (8.5, 8.5, 8.2)), "tail_2"),
        (sc.cone((-21.0, 0.0, 38.5), (-35.5, 0.0, 44.2), 8.6, 6.8), "tail_2"),
        (sc.cone((-35.0, 0.0, 44.0), (-47.5, 0.0, 52.5), 6.8, 1.5), "tail_3"),
        # Side fluff tufts on the tail for silhouette richness
        (sc.cone((-24.0, 4.0, 39.5), (-33.0, 8.2, 43.0), 3.4, 1.1), "tail_2"),
        (sc.cone((-24.0, -4.0, 39.5), (-33.0, -8.2, 43.0), 3.4, 1.1), "tail_2"),
    ]
    return P


def leg_parts(side, s):
    """Sleek digitigrade VRChat canine/fox legs + plush 3-toed paws."""
    P = [
        # Muscular curved digitigrade thigh
        (sc.ball((0.2, s * 6.8, 39.0), (6.4, 5.8, 7.6)), "thigh_" + side),
        (sc.cone((0.0, s * 6.8, 40.0), (5.2, s * 8.0, 24.5), 6.2, 4.7), "thigh_" + side),
        # Thigh fluff tuft on outer hip
        (sc.cone((-1.5, s * 10.5, 36.0), (-4.5, s * 13.5, 32.5), 2.8, 0.9), "thigh_" + side),
        # Sleek angled digitigrade shin to hock
        (sc.cone((5.2, s * 8.0, 24.5), (-3.6, s * 7.6, 12.2), 4.5, 3.2), "shin_" + side),
        (sc.ball((-3.8, s * 7.6, 12.2), (3.4, 3.2, 3.2)), "ankle_" + side),
        # Slender lower metatarsal to paw
        (sc.cone((-3.6, s * 7.6, 12.2), (3.0, s * 7.8, 3.2), 3.0, 3.3), "ankle_" + side),
        # Plush canine paw base
        (sc.ball((3.8, s * 7.8, 2.8), (5.6, 4.8, 2.7)), "foot_" + side),
    ]
    # 3 plump sculpted canine toes
    for dy, dx, r in ((-2.6, 0.8, 1.9), (0.0, 2.0, 2.05), (2.6, 0.8, 1.9)):
        P.append((sc.cone((5.0, s * 7.8 + dy, 2.6), (9.8 + dx, s * 7.8 + dy * 1.15, 1.9), r, r * 0.78), "foot_" + side))
        P.append((sc.ball((10.2 + dx, s * 7.8 + dy * 1.15, 1.9), (r * 0.9, r * 0.82, r * 0.72)), "foot_" + side))
    return P


def arm_parts(side, s):
    """Athletic anthro arms with fluffy forearm cuffs & expressive 4-fingered paw hands."""
    P = [
        (sc.ball((-0.5, s * 10.2, 61.5), (5.2, 5.0, 5.0)), "arm_" + side),
        (sc.cone((-0.5, s * 11.2, 62.0), (-1.2, s * 15.6, 50.0), 4.2, 3.3), "arm_" + side),
        (sc.cone((-1.2, s * 16.0, 50.0), (3.2, s * 15.5, 38.8), 3.3, 3.0), "fore_" + side),
        # Fluffy elbow fur tuft!
        (sc.cone((-2.2, s * 17.0, 50.5), (-5.5, s * 19.5, 47.5), 2.3, 0.8), "fore_" + side),
        # Paw palm
        (sc.ball((3.8, s * 15.4, 37.5), (3.4, 2.6, 3.4)), "hand_" + side),
    ]
    # 3 expressive fingers + opposable thumb!
    fingers = [
        ((4.5, s * 14.4, 35.5), (6.5, s * 13.8, 31.2), 1.15, 0.85),
        ((5.0, s * 15.5, 35.2), (7.2, s * 15.2, 30.6), 1.20, 0.88),
        ((4.2, s * 16.6, 35.5), (6.0, s * 16.6, 31.4), 1.12, 0.82),
        ((5.6, s * 13.6, 37.4), (8.2, s * 12.2, 34.8), 1.18, 0.85),  # thumb
    ]
    for a, b, ra, rb in fingers:
        P.append((sc.cone(a, b, ra, rb), "hand_" + side))
        P.append((sc.ball(b, rb * 0.95), "hand_" + side))
    return P


def mouth_lip_z(x):
    t = np.clip((x - 6.0) / 14.0, 0.0, 1.0)
    return 74.8 + 0.8 * t + 0.55 * np.sin(t * math.pi)


def head_parts_and_field():
    """Stylized VRChat canine/fox head: sleek muzzle, expressive brows, cheek fluff, tall fox ears!"""
    parts = [
        # Smooth stylized cranium
        (sc.ball((2.2, 0.0, 80.5), (8.8, 8.6, 8.2)), "head"),
        (sc.ball((6.2, 0.0, 81.2), (6.8, 7.6, 6.6)), "head"),
        # Sleek tapered fox/wolf upper muzzle
        (sc.cone((7.5, 0.0, 77.6), (17.8, 0.0, 77.4), 5.2, 2.7), "head"),
        (sc.ball((17.8, 0.0, 77.6), (3.0, 3.1, 2.2)), "head"),
        # Cute sculpted dark canine nose tip
        (sc.ball((19.8, 0.0, 78.8), (1.45, 1.85, 1.25)), "head"),
        # Plush VRChat cheek fluff tufts sweeping cleanly outward!
        (sc.ball((5.5, 7.8, 76.2), (4.8, 3.6, 3.4)), "cheek_L"),
        (sc.ball((5.5, -7.8, 76.2), (4.8, 3.6, 3.4)), "cheek_R"),
        (sc.cone((4.5, 8.2, 76.4), (1.0, 13.6, 74.2), 3.0, 0.85), "cheek_L"),
        (sc.cone((4.5, -8.2, 76.4), (1.0, -13.6, 74.2), 3.0, 0.85), "cheek_R"),
        (sc.cone((3.5, 8.0, 78.2), (0.2, 12.8, 77.4), 2.3, 0.75), "cheek_L"),
        (sc.cone((3.5, -8.0, 78.2), (0.2, -12.8, 77.4), 2.3, 0.75), "cheek_R"),
    ]
    # Expressive arched brows + tall, graceful VRChat fox/wolf ears!
    for side, s in (("L", 1), ("R", -1)):
        parts.append((sc.cone((7.0, s * 3.0, 84.8), (10.5, s * 6.5, 83.2), 1.6, 1.1), "head"))
        # Tall outer ear blade
        parts.append((sc.cone((0.8, s * 6.0, 85.8), (-2.2, s * 12.2, 102.5), 4.2, 0.9), "ear_" + side))
        parts.append((sc.cone((1.6, s * 5.2, 86.2), (-0.8, s * 10.6, 100.0), 3.4, 0.85), "ear_" + side))
        # Outer ear fluff tuft
        parts.append((sc.cone((-0.2, s * 8.2, 89.0), (-2.4, s * 12.6, 89.8), 2.0, 0.65), "ear_" + side))

    base = sc.union([f for f, _ in parts], 1.65)
    # Hollowed mouth palate + clean eye sockets + hollowed inner ears!
    palate = sc.ball((11.5, 0.0, 74.4), (7.0, 4.4, 2.4))
    eye_sockets = [sc.ball((EYE_C[0] + 0.6, s * (EYE_C[1] + 0.3), EYE_C[2]), 2.95) for s in (1, -1)]
    ear_hollows = [sc.cone((2.4, s * 6.4, 87.2), (0.2, s * 11.4, 98.8), 2.5, 0.55) for s in (1, -1)]

    def f(p):
        d = base(p)
        lip = mouth_lip_z(p[:, 0])
        qx = 6.2 - p[:, 0]
        qz = p[:, 2] - (lip + 0.05)
        cut = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qz, 0) ** 2) + np.minimum(np.maximum(qx, qz), 0) - 1.2
        d = np.maximum(d, -cut)
        for g in [palate] + eye_sockets + ear_hollows:
            d = np.maximum(d, -g(p))
        return d

    return parts, f


def jaw_field():
    """Clean articulated lower canine jaw tucked snugly against upper muzzle in rest pose."""
    base = sc.union(
        [
            sc.cone((6.5, 0.0, 74.6), (16.8, 0.0, 75.3), 4.2, 2.3),
            sc.ball((16.8, 0.0, 75.4), (2.5, 2.6, 1.6)),
        ],
        1.2,
    )
    trough = sc.ball((11.5, 0.0, 76.2), (6.0, 3.5, 1.8))

    def f(p):
        d = base(p)
        lip = mouth_lip_z(p[:, 0])
        d = np.maximum(d, p[:, 2] - (lip + 0.55))
        return np.maximum(d, -trough(p))

    return f


def hair_field():
    """Lush swept stylized VRChat anime hair locks across the forehead and crown!"""
    locks = [
        # Sweeping layered front bangs across forehead
        sc.cone((4.0, -2.0, 89.2), (12.6, 3.5, 83.2), 4.0, 0.85),
        sc.cone((4.8, 1.5, 89.0), (13.0, 6.8, 82.8), 3.3, 0.78),
        sc.cone((4.2, -4.2, 88.2), (11.8, -6.2, 82.8), 3.0, 0.72),
        # Swept-back voluminous anime crown spikes
        sc.cone((2.5, 0.0, 89.5), (-8.5, 1.0, 93.2), 4.4, 0.95),
        sc.cone((2.2, 3.0, 88.8), (-7.2, 5.2, 90.8), 3.4, 0.80),
        sc.cone((2.2, -3.0, 88.8), (-7.2, -5.2, 90.8), 3.4, 0.80),
        # Side hair strands framing the face
        sc.cone((3.5, 6.8, 85.2), (5.8, 10.2, 78.6), 2.3, 0.65),
        sc.cone((3.5, -6.8, 85.2), (5.8, -10.2, 78.6), 2.3, 0.65),
    ]
    return sc.union(locks, 1.25)


def collar_field():
    """Sleek VRChat cyber-streetwear neck collar + chest medallion."""
    cx, cy, cz = 1.6, 0.0, 67.2
    R, r = 5.3, 1.35

    def ring(p):
        dx = p[:, 0] - cx
        dy = p[:, 1] - cy
        dz = p[:, 2] - cz
        q = np.sqrt(dx * dx + dy * dy) - R
        return np.sqrt(q * q + dz * dz) - r

    tag = sc.ball((7.2, 0.0, 65.0), (1.3, 2.1, 2.1))
    return sc.union([ring, tag], 0.45)


# ------------------------------------------------------------------ VRChat Fur & Anime Eye Painting
FUR_MAIN   = np.array([34.0, 44.0, 84.0])    # Rich royal-indigo / midnight wolf fur
FUR_LIGHT  = np.array([62.0, 86.0, 148.0])   # Soft periwinkle-blue highlight fur
FUR_CREAM  = np.array([242.0, 245.0, 252.0]) # Crisp snow-white chest, belly, muzzle & tail tip
FUR_DARK   = np.array([18.0, 22.0, 44.0])    # Deep midnight navy paws, ear tips & markings
EAR_PINK   = np.array([244.0, 152.0, 184.0]) # Plush pastel-rose inner ears & paw pads
MOUTH_PINK = np.array([224.0, 92.0, 118.0])  # Glossy warm pink mouth & tongue
MOUTH_DEEP = np.array([98.0, 24.0, 42.0])
NOSE_DARK  = np.array([22.0, 20.0, 28.0])
HAIR_BASE  = np.array([28.0, 32.0, 64.0])
HAIR_CYAN  = np.array([48.0, 232.0, 255.0])  # Electric VRChat cyan tips & collar trim
COLLAR_BLK = np.array([26.0, 28.0, 36.0])
FANG_WHT   = np.array([250.0, 248.0, 244.0])


def paint_and_height(kind, p, n, extra):
    m = len(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    flat = lambda c: np.asarray(c, float)[None].repeat(m, 0)

    # Fine directional fur-strand micro-texture!
    fur_strand = noise3(np.stack([x * 2.4, y * 2.4, z * 0.75], 1), 1.4, 7)
    fur_soft = noise3(p, 5.5, 19)

    if kind == EYEBALL:
        side = np.sign(y)
        c = np.stack([np.full(m, EYE_C[0] + 0.6), side * (EYE_C[1] + 0.3), np.full(m, EYE_C[2])], 1)
        d = p - c
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        gaze = np.stack([np.full(m, 0.88), side * 0.44, np.full(m, 0.04)], 1)
        gaze /= np.linalg.norm(gaze, axis=1, keepdims=True)
        # Local eye coordinates for crisp anime iris + pupil + dual catchlights!
        fwd = (d * gaze).sum(1)
        up = d[:, 2]
        right = (d[:, 1] * (-side)) * 0.88 + d[:, 0] * 0.44
        r_ang = np.sqrt(np.maximum(0.0, 1.0 - np.clip(fwd, -1.0, 1.0) ** 2))
        # Anime vertical gradient iris (deep sapphire top -> electric cyan bottom)
        sclera = flat([246.0, 248.0, 255.0])
        iris_t = smoothstep(-0.35, 0.35, up)
        iris_col = mix(np.array([42.0, 242.0, 255.0]), np.array([32.0, 74.0, 220.0]), iris_t)
        # Dark limbal ring around iris edge
        limbal = smoothstep(0.46, 0.56, r_ang) * (1.0 - smoothstep(0.58, 0.64, r_ang))
        iris_col = mix(iris_col, np.array([14.0, 24.0, 68.0]), limbal * 0.85)
        col = mix(iris_col, sclera, smoothstep(0.56, 0.62, r_ang))
        # Crisp dark anime pupil
        pupil = 1.0 - smoothstep(0.24, 0.30, r_ang)
        col = mix(col, np.array([10.0, 12.0, 24.0]), pupil)
        # Twin bright white VRChat anime catchlights!
        spec1 = 1.0 - smoothstep(0.09, 0.14, np.sqrt((right - 0.18) ** 2 + (up - 0.22) ** 2))
        spec2 = 1.0 - smoothstep(0.04, 0.08, np.sqrt((right + 0.16) ** 2 + (up + 0.18) ** 2))
        col = mix(col, np.array([255.0, 255.0, 255.0]), np.clip(spec1 + spec2 * 0.85, 0.0, 1.0))
        return col, np.full(m, 0.92)

    if kind == LID_P:
        # Dark anime upper eyelash rim + soft indigo eyelid
        lash = 1.0 - smoothstep(EYE_C[2] - 0.8, EYE_C[2] + 0.8, z)
        col = mix(FUR_MAIN, np.array([14.0, 16.0, 28.0]), lash * 0.9)
        return col, np.full(m, 0.55)

    if kind == TONGUE_P:
        col = mix(MOUTH_PINK, np.array([248.0, 132.0, 154.0]), smoothstep(0.2, 0.9, n[:, 2]))
        return col, np.full(m, 0.72)

    if kind == FANG_P:
        return flat(FANG_WHT), np.full(m, 0.95)

    if kind == PAW_PAD:
        return flat(EAR_PINK), np.full(m, 0.62)

    if kind == COLLAR_P:
        # Sleek dark collar with glowing cyan center stripe!
        stripe = 1.0 - smoothstep(0.22, 0.45, np.abs(z - 67.2))
        col = mix(COLLAR_BLK, HAIR_CYAN, stripe * 0.92)
        return col, np.full(m, 0.82)

    if kind == GLOW_P:
        return flat(HAIR_CYAN), np.full(m, 0.95)

    if kind == HAIR_P:
        # Midnight-indigo hair fading into electric cyan VRChat tips!
        tip = smoothstep(82.5, 86.0, z) * smoothstep(7.5, 11.5, x)
        tip2 = smoothstep(-2.0, -6.2, x) * smoothstep(88.5, 91.0, z)
        t = np.clip(tip + tip2 + (1.0 - smoothstep(78.5, 83.0, z)) * 0.85, 0.0, 1.0)
        col = mix(HAIR_BASE, HAIR_CYAN, t * 0.88)
        col += (fur_strand[:, None] - 0.5) * 18.0
        return col, 0.42 + 0.34 * fur_strand

    if kind == JAW_P:
        inside = smoothstep(0.25, 0.75, n[:, 2]) * smoothstep(7.5, 13.0, x)
        col = mix(FUR_CREAM, MOUTH_PINK, inside)
        return col, 0.45 + 0.22 * fur_strand

    if kind == FUR_HEAD:
        # Base royal-indigo fur with soft light-blue top highlights
        col = mix(FUR_MAIN, FUR_LIGHT, smoothstep(0.2, 0.9, n[:, 2]) * 0.48 + fur_soft * 0.16)
        # Snow-white lower muzzle, cheeks & cheek fluff tips!
        muzzle_wht = smoothstep(8.5, 13.5, x) * (1.0 - smoothstep(77.5, 80.2, z))
        cheek_wht = smoothstep(7.2, 11.2, np.abs(y)) * (1.0 - smoothstep(76.5, 80.0, z))
        col = mix(col, FUR_CREAM, np.clip(muzzle_wht + cheek_wht, 0.0, 1.0))
        # Cute dark nose tip
        nose = smoothstep(18.2, 19.3, x) * smoothstep(77.6, 78.6, z) * (1.0 - smoothstep(1.4, 2.2, np.abs(y)))
        col = mix(col, NOSE_DARK, nose)
        # Tall fox ears: pastel-pink inner ear hollow + midnight-dark ear tips!
        in_ear = smoothstep(86.2, 88.5, z) * smoothstep(0.15, 0.65, n[:, 0]) * smoothstep(4.5, 7.0, np.abs(y))
        col = mix(col, EAR_PINK, in_ear * 0.95)
        ear_tip = smoothstep(97.0, 101.2, z)
        col = mix(col, FUR_DARK, ear_tip * 0.92)
        # Inside mouth palate -> deep wet pink
        palate = smoothstep(-0.35, -0.78, n[:, 2]) * smoothstep(7.0, 12.5, x) * (1.0 - smoothstep(75.5, 77.2, z))
        col = mix(col, MOUTH_DEEP, palate)
        col += (fur_strand[:, None] - 0.5) * 14.0
        return col, 0.35 + 0.32 * fur_strand

    # FUR_BODY: royal-indigo coat, crisp snow-white front chest/belly/neck & tail tip, midnight paws!
    col = mix(FUR_MAIN, FUR_LIGHT, smoothstep(0.15, 0.85, n[:, 2]) * 0.42 + fur_soft * 0.14)
    # Snow-white front chest ruff, belly, and inner neck!
    front_strip = (
        smoothstep(1.5, 5.2, x)
        * (1.0 - smoothstep(5.5, 9.2, np.abs(y)))
        * smoothstep(40.0, 44.5, z)
        * (1.0 - smoothstep(71.5, 74.5, z))
    )
    col = mix(col, FUR_CREAM, front_strip)
    # Glowing cyan cyber-accent stripes on outer forearms & thighs!
    arm_ring = (1.0 - smoothstep(0.4, 1.2, np.abs(z - 43.0))) * smoothstep(12.5, 15.0, np.abs(y))
    leg_ring = (1.0 - smoothstep(0.4, 1.2, np.abs(z - 16.5))) * smoothstep(4.5, 6.5, np.abs(y))
    col = mix(col, HAIR_CYAN, np.clip(arm_ring + leg_ring, 0.0, 1.0) * 0.90)
    # Dark midnight lower paws & hands with crisp snow-white toe tips!
    dark_paw = (1.0 - smoothstep(3.5, 11.5, z)) * smoothstep(-5.0, 1.0, x)
    dark_hand = (1.0 - smoothstep(33.0, 40.5, z)) * smoothstep(11.5, 14.5, np.abs(y))
    col = mix(col, FUR_DARK, np.clip(dark_paw + dark_hand, 0.0, 1.0) * 0.85)
    white_toes = (1.0 - smoothstep(2.6, 4.2, z)) * smoothstep(7.8, 10.2, x)
    col = mix(col, FUR_CREAM, white_toes * 0.90)
    # Giant fluffy snow-white tail tip!
    tail_tip = smoothstep(-29.0, -37.5, x)
    col = mix(col, FUR_CREAM, tail_tip)
    col += (fur_strand[:, None] - 0.5) * 14.0
    return col, 0.32 + 0.34 * fur_strand


# ------------------------------------------------------------------ Assemble All Meshes
def assemble():
    skin = sc.Mesh()

    # 1. Torso, neck, belly & giant fox tail
    t_parts = torso_and_tail_parts()
    body_f = sc.union([f for f, _ in t_parts], 2.2)
    V, T, N = sc.mesh_field(body_f, (-52, -18, 32), (16, 18, 77), 1.45, smooth=3)
    skin.add(V, N, weigh_furry(V, t_parts, sigma=3.5), FUR_BODY, T)

    # 2. Digitigrade legs & plush paws
    leg_fields = []
    for side, s in (("L", 1), ("R", -1)):
        lp = leg_parts(side, s)
        lf = sc.union([f for f, _ in lp], 1.6)
        leg_fields.append(lf)
        y0, y1 = (1.0, 17.5) if s > 0 else (-17.5, -1.0)
        V, T, N = sc.mesh_field(lf, (-10, y0, -1), (16, y1, 46), 1.30, smooth=3)
        skin.add(V, N, weigh_furry(V, lp, sigma=3.0), FUR_BODY, T)

    # 3. Expressive arms & 4-fingered paw hands
    arm_fields = []
    for side, s in (("L", 1), ("R", -1)):
        ap = arm_parts(side, s)
        af = sc.union([f for f, _ in ap], 1.35)
        arm_fields.append(af)
        y0, y1 = (7.5, 23.0) if s > 0 else (-23.0, -7.5)
        V, T, N = sc.mesh_field(af, (-9, y0, 27), (13, y1, 69), 1.20, smooth=3)
        skin.add(V, N, weigh_furry(V, ap, sigma=2.8), FUR_BODY, T)

    # 4. Stylized VRChat head + ears + cheek fluff
    h_parts, head_f = head_parts_and_field()
    V, T, N = sc.mesh_field(head_f, (-11, -17, 70), (24, 17, 106), 1.05, smooth=3)
    skin.add(V, N, weigh_furry(V, h_parts, sigma=2.6), FUR_HEAD, T)

    # 5. Articulated lower jaw
    jf = jaw_field()
    V, T, N = sc.mesh_field(jf, (3, -7, 70), (21, 7, 77), 0.90, smooth=2)
    skin.add(V, N, one_bone("jaw", len(V)), JAW_P, T)

    # 6. Swept VRChat anime hair bangs & crown locks
    hf = hair_field()
    V, T, N = sc.mesh_field(hf, (-10, -12, 77), (15, 12, 95), 1.00, smooth=2)
    skin.add(V, N, one_bone("head", len(V)), HAIR_P, T)

    # 7. Sleek cyber-collar & chest medallion
    cf = collar_field()
    V, T, N = sc.mesh_field(cf, (-7, -9, 61), (11, 9, 71), 0.85, smooth=2)
    skin.add(V, N, one_bone("neck_low", len(V)), COLLAR_P, T)

    # 8. Sculpted glossy pink tongue, upper/lower canine fangs, glowing collar gem, & pink paw pads
    ell = sc.ellipsoid
    ell(skin, (11.5, 0.0, 74.4), (4.6, 2.8, 0.85), "jaw", TONGUE_P, seg=14, ring=10)
    ell(skin, (8.2, 0.0, 65.0), (0.85, 1.35, 1.35), "neck_low", GLOW_P, seg=14, ring=10)
    for s in (1, -1):
        # Upper & lower sharp canine fangs
        ell(skin, (15.4, s * 2.1, 75.4), (0.55, 0.45, 1.15), "head", FANG_P, seg=10, ring=8)
        ell(skin, (14.4, s * 1.8, 75.1), (0.45, 0.40, 0.90), "jaw", FANG_P, seg=10, ring=8)
        # Soft pink palm pad on each hand
        ell(skin, (5.2, s * 14.5, 37.3), (1.4, 0.85, 1.5), "hand_" + ("L" if s > 0 else "R"), PAW_PAD, seg=12, ring=8)

    # 9. Big luminous VRChat anime eyeballs + blinking upper eyelids!
    for side, s in (("L", 1), ("R", -1)):
        ec = (EYE_C[0] + 0.6, s * (EYE_C[1] + 0.3), EYE_C[2])
        ell(skin, ec, 2.55, "eye_" + side, EYEBALL, seg=24, ring=18)
        gaze = np.array([0.88, s * 0.44, 0.04])
        gaze /= np.linalg.norm(gaze)
        ell(
            skin,
            ec,
            2.78,
            "lid_" + side,
            LID_P,
            seg=22,
            ring=14,
            keep=lambda d, gaze=gaze: d @ gaze > -0.20 and d[2] > 0.52,
            double=True,
        )

    skin.done()
    occluder = sc.union([body_f, head_f] + leg_fields + arm_fields, 1.0)
    return skin, occluder


# ------------------------------------------------------------------ UV unwrap, albedo + normal bake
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
                if chart[j] < 0 and f[j][0] * sx + f[j][1] * sy + f[j][2] * sz > 0.50:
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
        soft = np.isin(kinds, (FUR_BODY, FUR_HEAD, JAW_P, HAIR_P, COLLAR_P))
        if soft.any():
            q, nq = p[soft], n[soft]
            occ = sum(np.clip(d - occluder(q + nq * d), 0, d) / d for d in (1.2, 3.4, 7.0)) / 3.0
            col[soft] *= (1.0 - 0.42 * np.clip(occ, 0.0, 1.0))[:, None]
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
    image[~filled] = FUR_MAIN

    gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 3.2
    gy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 3.2
    nz = np.ones_like(gx)
    inv_l = 1.0 / np.sqrt(gx * gx + gy * gy + nz * nz)
    nx, ny, nz = -gx * inv_l, -gy * inv_l, nz * inv_l
    norm_rgba = np.stack(
        [
            np.clip((nx * 0.5 + 0.5) * 255, 0, 255),
            np.clip((ny * 0.5 + 0.5) * 255, 0, 255),
            np.clip((nz * 0.5 + 0.5) * 255, 0, 255),
            np.clip((0.40 + 0.35 * height) * 255, 0, 255),
        ],
        axis=2,
    ).astype(np.uint8)

    return (
        Image.fromarray(np.clip(image, 0, 255).astype(np.uint8), "RGB"),
        Image.fromarray(norm_rgba, "RGBA"),
    )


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
        "-- Generated by tools/furry/build.py: Giant VRChat-style Furry skeleton joints.",
        "if SERVER then AddCSLuaFile() end",
        "",
        "TBMG_BIG_FURRY_BONES = {",
    ]
    for name, parent, j in BONES:
        out.append('    { "%s", "%s", %.2f, %.2f, %.2f },' % ((name, parent or "") + tuple(np.array(j, float) * SCALE)))
    out.append("}")
    out.append("TBMG_BIG_FURRY_SCALE = %.3f" % SCALE)
    with open(os.path.join(REPO, "lua", "autorun", "sh_tbmg_big_furry_bones.lua"), "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def render_preview(V, N, T, UV, albedo_img, out_path):
    tex = np.asarray(albedo_img.convert("RGB"), float)
    Vs = V * SCALE

    def render_view(az, el, dist, target, W=420, H=480):
        a, e = math.radians(az), math.radians(el)
        tgt = np.array(target, float)
        eye = tgt + dist * np.array([math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)])
        fwd = (tgt - eye) / np.linalg.norm(tgt - eye)
        right = np.cross(fwd, (0.0, 0.0, 1.0))
        right /= np.linalg.norm(right)
        up = np.cross(right, fwd)
        f = (H / 2) / math.tan(math.radians(32) / 2)

        q = Vs - eye
        Z = q @ fwd
        S = np.stack([W / 2 + f * (q @ right) / Z, H / 2 - f * (q @ up) / Z], 1)

        color = np.full((H, W, 3), (22.0, 26.0, 38.0))
        depth = np.full((H, W), 1e18)
        key = np.array([0.48, -0.38, 0.78])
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
            light = 0.38 + 0.78 * half ** 2 + 0.14 * n[:, 2]
            rim = np.clip(1.0 - (n * v).sum(1), 0, 1) ** 3.0 * 65
            color[yy, xx] = np.clip(base * light[:, None] + rim[:, None], 0, 255)
        return Image.fromarray(color.astype(np.uint8), "RGB")

    v1 = render_view(-30, 10, 470, (0, 0, 122))
    v2 = render_view(78, 8, 490, (-18, 0, 118))
    sheet = Image.new("RGB", (840, 480))
    sheet.paste(v1, (0, 0))
    sheet.paste(v2, (420, 0))
    sheet.save(out_path)


def main():
    for d in (WORK, MODEL_OUT, MAT_OUT):
        os.makedirs(d, exist_ok=True)

    print("Sculpting VRChat-style Giant Furry SDF meshes...")
    skin, occluder = assemble()
    V, T = skin.v, skin.t
    kinds = skin.paint[T[:, 0]]
    print(f"Sculpted {len(V)} vertices, {len(T)} triangles")

    boost = np.ones(len(T))
    boost[np.isin(kinds, (FUR_HEAD, JAW_P, HAIR_P))] = 1.75
    boost[np.isin(kinds, (EYEBALL, LID_P))] = 3.2
    UV, density = unwrap(V, T, boost)
    print(f"UV unwrapped ({density:.1f} texels/unit)")

    albedo_img, normal_img = bake_albedo_and_normal(skin, UV, occluder)
    albedo_img.save(os.path.join(WORK, "furry_fur.png"))
    UV_norm = UV / TEX

    material = np.full(len(T), "furry_fur", dtype=object)
    material[np.isin(kinds, (EYEBALL,))] = "furry_eye"
    material[np.isin(kinds, (GLOW_P,))] = "furry_glow"

    write_vtf(os.path.join(MAT_OUT, "furry_fur.vtf"), albedo_img.convert("RGBA"), compress=True)
    write_vtf(os.path.join(MAT_OUT, "furry_normal.vtf"), normal_img, compress=False)
    write_vtf(os.path.join(MAT_OUT, "furry_eye_normal.vtf"), Image.new("RGBA", (8, 8), (128, 128, 255, 255)), compress=False)

    write_vmt(
        "furry_fur",
        "VertexLitGeneric",
        {
            "$basetexture": MODEL_REL + "/furry_fur",
            "$bumpmap": MODEL_REL + "/furry_normal",
            "$halflambert": 1,
            "$phong": 1,
            "$phongexponent": 14,
            "$phongboost": 0.95,
            "$phongfresnelranges": "[0.18 0.55 1.0]",
            "$rimlight": 1,
            "$rimlightexponent": 3.5,
            "$rimlightboost": 0.85,
        },
    )
    write_vmt(
        "furry_eye",
        "VertexLitGeneric",
        {
            "$basetexture": MODEL_REL + "/furry_fur",
            "$bumpmap": MODEL_REL + "/furry_eye_normal",
            "$halflambert": 1,
            "$selfillum": 1,
            "$phong": 1,
            "$phongexponent": 120,
            "$phongboost": 3.8,
            "$phongfresnelranges": "[0.50 0.85 1.0]",
        },
    )
    write_vmt(
        "furry_glow",
        "UnlitGeneric",
        {
            "$basetexture": MODEL_REL + "/furry_fur",
            "$model": 1,
        },
    )

    write_smd(os.path.join(WORK, "body.smd"), V, skin.n, skin.w, T, UV_norm, material)
    with open(os.path.join(WORK, "ref.smd"), "w", newline="\n") as f:
        f.write("\n".join(nodes()) + "\n")

    lo, hi = (V.min(0) - 18) * SCALE, (V.max(0) + 18) * SCALE
    qc = [
        '$modelname "tbmg/furry/big_furry.mdl"',
        '$cdmaterials "%s/"' % MODEL_REL,
        '$surfaceprop "flesh"',
        '$body "body" "body.smd"',
        "$bbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$cbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$illumposition 0 0 %.0f" % (52 * SCALE),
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
    if r.returncode != 0 or not os.path.isfile(os.path.join(built, "big_furry.mdl")):
        print(r.stdout[-4000:], r.stderr[-1000:])
        raise SystemExit("studiomdl failed!")

    for ext in (".mdl", ".vvd", ".dx90.vtx"):
        shutil.copyfile(os.path.join(built, "big_furry" + ext), os.path.join(MODEL_OUT, "big_furry" + ext))
    shutil.rmtree(built)

    write_bones_lua()
    preview_path = os.path.join(WORK, "preview_big_furry.png")
    render_preview(V, skin.n, T, UV_norm, albedo_img, preview_path)
    print("SUCCESS! Built:", os.path.join(MODEL_OUT, "big_furry.mdl"))
    print("Preview saved:", preview_path)


if __name__ == "__main__":
    main()
