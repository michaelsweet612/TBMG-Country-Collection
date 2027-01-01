"""Build the Luigi's Mansion 2 HD-style Sculpted Venus Flytrap model:
high-res parametric clam-pod head with curved interlocking scalloped green
teeth, twin burnt-orange snout spots, terracotta-red-to-chartreuse interior
mouth & uvula, 5-petal angular curled calyx collar, articulated faceted thorny
zig-zag stem, and cupped angular spider-leaf base.

    python tools/venus/build.py

Writes:
    models/tbmg/venus/venus_flytrap.{mdl,vvd,dx90.vtx}
    materials/models/tbmg/venus/venus_skin.{vtf,vmt}
    materials/models/tbmg/venus/venus_normal.vtf
    lua/autorun/sh_tbmg_venus_bones.lua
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
sys.path.append(os.path.join(REPO, "tools", "vehicles"))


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
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_venusbuild")
MODEL_REL = "models/tbmg/venus"
MODEL_OUT = os.path.join(REPO, *MODEL_REL.split("/"))
MAT_OUT = os.path.join(REPO, "materials", *MODEL_REL.split("/"))
TEX = 1024
SCALE = 1.0  # Direct Source units!

# Paint IDs
P_POD_OUT, P_POD_IN, P_TEETH, P_EYE, P_UVULA, P_LEAF, P_STEM, P_THORN, P_BASE = range(9)

# Skeleton joints (direct Source units; straight upright stem in bind pose so Lua
# can bend the 4 articulated zig-zag segments cleanly into idle, coil, huge lunge,
# laid-down chewing, or dead droop!)
# Total rigid articulated reach: 54 + 60 + 62 + 36 + 32 = 244u (+ front teeth ~275u)!
HEAD_Z = 224.0
POD_CX = 30.0  # Plump head pod center X relative to rear hinge at X=0

BONES = [
    ("root",     None,     (0.0,   0.0,   0.0)),
    ("stem1",    "root",   (0.0,   0.0,  12.0)),
    ("stem2",    "stem1",  (0.0,   0.0,  66.0)),
    ("stem3",    "stem2",  (0.0,   0.0, 126.0)),
    ("neck",     "stem3",  (0.0,   0.0, 188.0)),
    ("head",     "neck",   (0.0,   0.0, HEAD_Z)),
    # 5-petal curled angular leaf collar parented directly to HEAD so it frames the pod at every angle!
    ("leaf_top", "head",   (-4.0,  0.0, HEAD_Z + 2.0)),
    ("leaf_UL",  "head",   (-4.0,  5.0, HEAD_Z + 2.0)),
    ("leaf_UR",  "head",   (-4.0, -5.0, HEAD_Z + 2.0)),
    ("leaf_LL",  "head",   (-4.0,  5.0, HEAD_Z - 3.0)),
    ("leaf_LR",  "head",   (-4.0, -5.0, HEAD_Z - 3.0)),
    ("jaw_up",   "head",   (0.0,   0.0, HEAD_Z)),
    ("pod_top",  "jaw_up", (POD_CX,  0.0, HEAD_Z + 22.0)),
    ("pod_L",    "jaw_up", (POD_CX,  36.0, HEAD_Z + 9.0)),
    ("pod_R",    "jaw_up", (POD_CX, -36.0, HEAD_Z + 9.0)),
    ("jaw_low",  "head",   (0.0,   0.0, HEAD_Z)),
    ("jaw_bot",  "jaw_low",(POD_CX,  0.0, HEAD_Z - 17.0)),
    ("jaw_L",    "jaw_low",(POD_CX,  35.0, HEAD_Z - 7.0)),
    ("jaw_R",    "jaw_low",(POD_CX, -35.0, HEAD_Z - 7.0)),
]

BONE_ID = {n: i for i, (n, _, _) in enumerate(BONES)}
PARENT = {n: p for n, p, _ in BONES}


# ------------------------------------------------------------------ Math / Noise helpers
def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    t = np.clip(t, 0.0, 1.0)
    if np.ndim(t) == 1:
        t = t[:, None]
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


def one_bone(name, n):
    w = np.zeros((n, len(BONES)), float)
    w[:, BONE_ID[name]] = 1.0
    return w


def compute_normals(V, T):
    e1 = V[T[:, 1]] - V[T[:, 0]]
    e2 = V[T[:, 2]] - V[T[:, 0]]
    fn = np.cross(e1, e2)
    N = np.zeros_like(V)
    np.add.at(N, T[:, 0], fn)
    np.add.at(N, T[:, 1], fn)
    np.add.at(N, T[:, 2], fn)
    lens = np.linalg.norm(N, axis=1, keepdims=True)
    return N / np.maximum(lens, 1e-9)


class PartBuilder:
    """Collects parametric sub-meshes with explicit per-part UV group IDs (ZERO UV overlap!)."""

    def __init__(self):
        self.V = []
        self.T = []
        self.W = []
        self.P = []
        self.E = []
        self.N = []
        self.G = []  # UV island group per triangle so outer/inner shells & leaves NEVER overlap in UV space!
        self.voff = 0
        self.next_group = 0

    def add(self, V, T, W, paint, extra=None, normals=None, tri_groups=None):
        V = np.asarray(V, float)
        T = np.asarray(T, int)
        W = np.asarray(W, float)
        P = np.full(len(V), int(paint), int) if np.ndim(paint) == 0 else np.asarray(paint, int)
        if extra is None:
            E = np.zeros(len(V), float)
        elif np.ndim(extra) == 0:
            E = np.full(len(V), float(extra), float)
        else:
            E = np.asarray(extra, float)
        N = compute_normals(V, T) if normals is None else np.asarray(normals, float)
        if tri_groups is None:
            G = np.full(len(T), self.next_group, int)
            self.next_group += 1
        else:
            tg = np.asarray(tri_groups, int)
            G = tg + self.next_group
            self.next_group += int(tg.max()) + 1
        self.V.append(V)
        self.T.append(T + self.voff)
        self.W.append(W)
        self.P.append(P)
        self.E.append(E)
        self.N.append(N)
        self.G.append(G)
        self.voff += len(V)

    def build(self):
        return (
            np.concatenate(self.V, 0),
            np.concatenate(self.T, 0),
            np.concatenate(self.W, 0),
            np.concatenate(self.P, 0),
            np.concatenate(self.E, 0),
            np.concatenate(self.N, 0),
            np.concatenate(self.G, 0),
        )


# ------------------------------------------------------------------ Interlocking Scalloped Tooth Wave
# Exact LM2 zipper interlock:
#   - 8 upper fangs at theta = (±0.5, ±1.5, ±2.5, ±3.5) * STEP
#   - 9 lower fangs at theta = (0, ±1, ±2, ±3, ±4) * STEP
TOOTH_STEP = 0.305


def tooth_wave_at(theta):
    front_env = 1.0 - smoothstep(1.12, 1.56, np.abs(theta))
    size_prof = 0.88 + 0.22 * np.sin(np.clip(np.abs(theta) / 1.15, 0.0, 1.0) * math.pi)
    c = np.cos(2.0 * math.pi * (theta / TOOTH_STEP))
    pos = np.maximum(c, 0.0) ** 1.85   # lower fangs (+Z)
    neg = np.maximum(-c, 0.0) ** 1.85  # upper fangs (-Z)
    amp = 8.8 * front_env * size_prof
    z_lip = amp * (pos - neg)
    return z_lip, neg * front_env, pos * front_env


# ------------------------------------------------------------------ 1. Upper & Lower Clam Pod Shells
POD_RX_UP, POD_RY_UP, POD_RZ_UP = 31.8, 42.0, 25.0
POD_RX_LO, POD_RY_LO, POD_RZ_LO = 31.0, 41.0, 17.8


def build_jaw_shell(pb, is_upper):
    """Continuous watertight clam shell: outer mint pod -> curved scalloped green fangs -> deep hollow inner mouth."""
    sign = 1.0 if is_upper else -1.0
    rx = POD_RX_UP if is_upper else POD_RX_LO
    ry = POD_RY_UP if is_upper else POD_RY_LO
    rz = POD_RZ_UP if is_upper else POD_RZ_LO
    wall = 3.5

    nu = 128
    n_out = 18
    n_lip = 4
    n_in = 14
    nv = n_out + n_lip + n_in

    thetas = np.linspace(-math.pi, math.pi, nu, endpoint=False)
    z_lip_arr, up_fang_arr, lo_fang_arr = tooth_wave_at(thetas)
    my_fang = up_fang_arr if is_upper else lo_fang_arr

    verts = np.zeros((nv + 1, nu, 3), float)
    paint = np.full((nv + 1, nu), P_POD_OUT, int)
    extra = np.zeros((nv + 1, nu), float)

    for iv in range(nv + 1):
        if iv <= n_out:
            t = iv / n_out
            # Keep tiny non-zero pole angle at iv=0 so pole normals never degenerate into a black pinhole!
            phi = (1.0 - t) * (math.pi * 0.5 - 0.025) + 0.025 * (1.0 - t)
            if iv == 0:
                phi = math.pi * 0.5 - 0.018
            cp, sp = math.cos(phi), math.sin(phi)
            rear_taper = 1.0 - 0.14 * smoothstep(0.15, 0.95, -np.cos(thetas)) * cp
            x = POD_CX + np.cos(thetas) * cp * rx
            y = np.sin(thetas) * cp * ry * rear_taper
            lip_blend = t ** 4.2
            rear_seal = smoothstep(0.15, 0.72, -np.cos(thetas)) * (t ** 2) * (-sign * 3.4)
            z = HEAD_Z + sign * sp * rz + z_lip_arr * lip_blend + rear_seal
            inward = my_fang * (t ** 6.0) * 3.6
            x -= np.cos(thetas) * inward * 0.85
            y -= np.sin(thetas) * inward * 0.85

            # Raised smooth twin burnt-orange snout pads prominently visible from BOTH front and 3/4 angles!
            if is_upper:
                eye_bump = np.zeros(nu)
                for sy in (-1.0, 1.0):
                    dt = (thetas - sy * 0.215) / 0.150
                    dp = (phi - 0.52) / 0.245
                    dt_rot = dt * 0.95 - sy * dp * 0.22
                    dp_rot = sy * dt * 0.22 + dp * 0.95
                    d2 = dt_rot * dt_rot + dp_rot * dp_rot
                    eye_bump = np.maximum(eye_bump, np.clip(1.0 - d2, 0.0, 1.0))
                raise_amt = smoothstep(0.0, 0.55, eye_bump) * 1.65 - smoothstep(0.0, 0.14, eye_bump) * (1.0 - smoothstep(0.14, 0.30, eye_bump)) * 0.48
                x += np.cos(thetas) * cp * raise_amt
                y += np.sin(thetas) * cp * raise_amt
                z += sp * raise_amt

            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            is_tooth = (t > 0.76) & (my_fang > 0.16)
            paint[iv] = np.where(is_tooth, P_TEETH, P_POD_OUT)
            extra[iv] = np.where(is_tooth, my_fang * smoothstep(0.72, 1.0, t), 0.0)

        elif iv <= n_out + n_lip:
            lt = (iv - n_out) / n_lip
            ang = lt * math.pi
            thick = wall * (1.0 - 0.68 * my_fang)
            inset = (1.0 - math.cos(ang)) * 0.5 * thick
            lip_drop = math.sin(ang) * (0.95 * (1.0 - 0.55 * my_fang)) * (-sign)
            rear_taper = 1.0 - 0.14 * smoothstep(0.15, 0.95, -np.cos(thetas))
            inward = my_fang * 3.6
            x = POD_CX + np.cos(thetas) * (rx - inset - inward * 0.85)
            y = np.sin(thetas) * (ry * rear_taper - inset - inward * 0.85)
            rear_seal = smoothstep(0.15, 0.72, -np.cos(thetas)) * (-sign * 3.4)
            z = HEAD_Z + z_lip_arr + lip_drop + rear_seal
            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            # Keep ALL outer bevel & tooth tip vertices strictly green/tooth (ZERO red bleed on outer fangs!)
            if iv <= n_out + 2:
                paint[iv] = np.where(my_fang > 0.14, P_TEETH, P_POD_OUT)
                extra[iv] = np.where(my_fang > 0.14, my_fang, 0.0)
            else:
                paint[iv] = P_POD_IN
                extra[iv] = 0.04

        else:
            t = (iv - (n_out + n_lip)) / n_in
            phi = t * (math.pi * 0.5 - 0.020)
            cp, sp = math.cos(phi), math.sin(phi)
            rx_in = rx - wall
            ry_in = ry - wall
            rz_in = rz - wall * 1.15
            rear_taper = 1.0 - 0.14 * smoothstep(0.15, 0.95, -np.cos(thetas))
            lip_blend = (1.0 - t) ** 3.6
            inward = my_fang * ((1.0 - t) ** 5.0) * 2.5
            x = POD_CX + np.cos(thetas) * (rx_in * cp - inward * 0.85)
            y = np.sin(thetas) * (ry_in * rear_taper * cp - inward * 0.85)
            rear_seal = smoothstep(0.15, 0.72, -np.cos(thetas)) * ((1.0 - t) ** 2) * (-sign * 2.6)
            z = HEAD_Z + sign * sp * rz_in + z_lip_arr * lip_blend + rear_seal
            verts[iv, :, 0] = x
            verts[iv, :, 1] = y
            verts[iv, :, 2] = z
            paint[iv] = P_POD_IN
            backness = smoothstep(0.62, -0.78, np.cos(thetas))
            extra[iv] = np.clip(t * 0.62 + backness * 0.58, 0.0, 1.0)

    # Add 2 clean center pole cap vertices (index nv+1 -> outer pole, nv+2 -> inner pole) so poles are 100% seamless!
    V_grid = verts.reshape(-1, 3)
    P_grid = paint.reshape(-1)
    E_grid = extra.reshape(-1)
    outer_pole = np.array([[POD_CX, 0.0, HEAD_Z + sign * rz]])
    inner_pole = np.array([[POD_CX - 1.5, 0.0, HEAD_Z + sign * (rz - wall * 1.15)]])
    V = np.concatenate([V_grid, outer_pole, inner_pole], 0)
    P = np.concatenate([P_grid, [P_POD_OUT, P_POD_IN]], 0)
    E = np.concatenate([E_grid, [0.0, 0.85]], 0)
    idx_out_pole = len(V_grid)
    idx_in_pole = len(V_grid) + 1

    tris = []
    tgroups = []
    for iv in range(nv):
        r0 = iv * nu
        r1 = (iv + 1) * nu
        grp = 0 if iv < (n_out + 2) else 1
        for iu in range(nu):
            iu2 = (iu + 1) % nu
            a, b, c, d = r0 + iu, r0 + iu2, r1 + iu2, r1 + iu
            if is_upper:
                tris.append((a, d, c))
                tris.append((a, c, b))
            else:
                tris.append((a, c, d))
                tris.append((a, b, c))
            tgroups.append(grp)
            tgroups.append(grp)
    # Cap top outer pole & inner pole cleanly (zero pinhole!)
    for iu in range(nu):
        iu2 = (iu + 1) % nu
        if is_upper:
            tris.append((idx_out_pole, iu, iu2))
            tris.append((idx_in_pole, nv * nu + iu2, nv * nu + iu))
        else:
            tris.append((idx_out_pole, iu2, iu))
            tris.append((idx_in_pole, nv * nu + iu, nv * nu + iu2))
        tgroups.append(0)
        tgroups.append(1)
    T = np.array(tris, int)
    TG = np.array(tgroups, int)

    W = np.zeros((len(V), len(BONES)), float)
    main_b = BONE_ID["jaw_up" if is_upper else "jaw_low"]
    if is_upper:
        b_cen, b_l, b_r = BONE_ID["pod_top"], BONE_ID["pod_L"], BONE_ID["pod_R"]
    else:
        b_cen, b_l, b_r = BONE_ID["jaw_bot"], BONE_ID["jaw_L"], BONE_ID["jaw_R"]

    dx = (V[:, 0] - POD_CX) / rx
    dy = V[:, 1] / ry
    dz = (V[:, 2] - HEAD_Z) / rz * sign
    hinge_mask = smoothstep(-0.65, -0.15, dx) * smoothstep(0.05, 0.35, dz)
    w_cen = np.exp(-((dx * 1.1) ** 2 + (dy * 1.5) ** 2 + ((dz - 0.95) * 1.5) ** 2) * 1.6) * hinge_mask
    w_l = np.exp(-((dx * 1.1) ** 2 + ((dy - 0.85) * 1.4) ** 2 + ((dz - 0.38) * 1.6) ** 2) * 1.8) * hinge_mask
    w_r = np.exp(-((dx * 1.1) ** 2 + ((dy + 0.85) * 1.4) ** 2 + ((dz - 0.38) * 1.6) ** 2) * 1.8) * hinge_mask

    bulge_sum = w_cen + w_l + w_r
    scale_b = np.minimum(1.0, 0.82 / np.maximum(bulge_sum, 1e-6))
    w_cen *= scale_b
    w_l *= scale_b
    w_r *= scale_b
    W[:, main_b] = np.maximum(0.0, 1.0 - (w_cen + w_l + w_r))
    W[:, b_cen] = w_cen
    W[:, b_l] = w_l
    W[:, b_r] = w_r

    pb.add(V, T, W, P, E, tri_groups=TG)


# ------------------------------------------------------------------ 2. Concave Rear Throat Seal & Uvula
def build_throat_and_uvula(pb):
    """Sleek concave back-of-throat pocket strictly at the rear hinge (ZERO protruding ball!) + dangling uvula."""
    # A. Concave dark rear-hinge bowl tucked strictly INSIDE the green pod (NEVER pokes outside!)
    nu, nv = 28, 12
    angs = np.linspace(0, 2 * math.pi, nu, endpoint=False)
    verts = np.zeros((nv + 1, nu, 3), float)
    for iv in range(nv + 1):
        t = iv / nv
        phi = t * (math.pi * 0.5)
        cp, sp = math.cos(phi), math.sin(phi)
        verts[iv, :, 0] = 11.5 - sp * 9.0  # Stays cleanly inside x = +2.5 .. +11.5!
        verts[iv, :, 1] = np.cos(angs) * cp * 20.5
        verts[iv, :, 2] = HEAD_Z + np.sin(angs) * cp * 12.0
    V = verts.reshape(-1, 3)
    tris = []
    for iv in range(nv):
        r0, r1 = iv * nu, (iv + 1) * nu
        for iu in range(nu):
            iu2 = (iu + 1) % nu
            # Face inward toward +X so open mouth sees a smooth dark-crimson rear throat!
            tris.append((r0 + iu, r1 + iu2, r0 + iu2))
            if iv < nv - 1:
                tris.append((r0 + iu, r1 + iu, r1 + iu2))
    T = np.array(tris, int)
    pb.add(V, T, one_bone("head", len(V)), P_POD_IN, extra=0.96)

    # B. Cute plump uvula dangling down from upper-back palate (clearly visible in Screenshot 1!)
    nu, nv = 18, 12
    thetas = np.linspace(0, 2 * math.pi, nu, endpoint=False)
    verts = np.zeros((nv + 1, nu, 3), float)
    for iv in range(nv + 1):
        t = iv / nv
        r = 1.8 + 2.8 * (math.sin(t * math.pi) ** 0.75) * (0.45 + 0.70 * t)
        if iv == nv:
            r = 0.0
        x_curve = 18.0 + math.sin(t * math.pi * 0.7) * 2.5
        z_pos = HEAD_Z + 19.5 - t * 12.5
        verts[iv, :, 0] = x_curve + np.cos(thetas) * r
        verts[iv, :, 1] = np.sin(thetas) * r
        verts[iv, :, 2] = z_pos
    V = verts.reshape(-1, 3)
    tris = []
    for iv in range(nv):
        r0, r1 = iv * nu, (iv + 1) * nu
        for iu in range(nu):
            iu2 = (iu + 1) % nu
            tris.append((r0 + iu, r1 + iu, r1 + iu2))
            if iv < nv - 1:
                tris.append((r0 + iu, r1 + iu2, r0 + iu2))
    T = np.array(tris, int)
    pb.add(V, T, one_bone("jaw_up", len(V)), P_UVULA, extra=0.5)


# ------------------------------------------------------------------ 3. Stylized Creased Angular Leaf Helper
def build_creased_leaf(pb, spine_pts, widths, up_ref, bone_name, paint_id=P_LEAF, v_fold=0.34, thick=1.05):
    """Builds a clean, watertight 2-sided stylized LM2 leaf with crisp V-creased midrib
    and separate top/bottom UV groups so foliage shading never bleeds."""
    pts = np.asarray(spine_pts, float)
    n = len(pts)
    widths = np.asarray(widths, float)

    ring_u = np.array([-1.0, -0.5, 0.0, 0.5, 1.0, 0.5, 0.0, -0.5])
    top_z = np.array([v_fold, v_fold * 0.45, 0.0, v_fold * 0.45, v_fold])
    bot_z = np.array([v_fold - 0.05, v_fold * 0.35 - 0.09, -0.20, v_fold * 0.35 - 0.09, v_fold - 0.05])
    ring_v = np.array([top_z[0], top_z[1], top_z[2], top_z[3], top_z[4], bot_z[3], bot_z[2], bot_z[1]])
    ring_e = np.array([0.88, 0.58, 0.16, 0.58, 0.88, 0.06, 0.0, 0.06])
    nr = len(ring_u)

    verts = np.zeros((n, nr, 3), float)
    extra = np.zeros((n, nr), float)

    up_ref = np.asarray(up_ref, float)
    up_ref /= np.linalg.norm(up_ref)

    for i in range(n):
        if i == 0:
            tang = pts[1] - pts[0]
        elif i == n - 1:
            tang = pts[-1] - pts[-2]
        else:
            t1 = pts[i] - pts[i - 1]
            t2 = pts[i + 1] - pts[i]
            t1 /= max(np.linalg.norm(t1), 1e-6)
            t2 /= max(np.linalg.norm(t2), 1e-6)
            tang = t1 + t2
        tang /= max(np.linalg.norm(tang), 1e-6)
        side = np.cross(up_ref, tang)
        if np.linalg.norm(side) < 1e-4:
            side = np.cross(np.array([1.0, 0.0, 0.0]), tang)
        side /= np.linalg.norm(side)
        up = np.cross(tang, side)
        up /= np.linalg.norm(up)

        w = widths[i]
        th = thick * (0.35 + 0.65 * min(w / max(widths.max(), 1e-3), 1.0))
        for k in range(nr):
            off_s = ring_u[k] * w
            off_u = ring_v[k] * (w * 0.50 + th)
            verts[i, k] = pts[i] + side * off_s + up * off_u
            extra[i, k] = ring_e[k] * (0.72 + 0.28 * (i / max(n - 1, 1)))

    V = verts.reshape(-1, 3)
    E = extra.reshape(-1)
    tris = []
    tgroups = []  # Top face vs bottom face separate UV islands!
    for i in range(n - 1):
        r0 = i * nr
        r1 = (i + 1) * nr
        for k in range(nr):
            k2 = (k + 1) % nr
            grp = 0 if k < 4 else 1
            tris.append((r0 + k, r1 + k, r1 + k2))
            tris.append((r0 + k, r1 + k2, r0 + k2))
            tgroups.append(grp)
            tgroups.append(grp)
    T = np.array(tris, int)
    pb.add(V, T, one_bone(bone_name, len(V)), paint_id, E, tri_groups=np.array(tgroups, int))


# ------------------------------------------------------------------ 4. Bold 5-Petal Curled Back Leaf Collar
def build_back_leaf_collar(pb):
    """5 bold stylized curled angular leaves fanning directly behind the head pod (exact LM2 silhouette!)."""
    origin = np.array([-3.0, 0.0, HEAD_Z + 1.0])

    # 1. Tall crest leaf curling dramatically up and forward over the top of the head!
    build_creased_leaf(
        pb,
        spine_pts=[
            origin + [0, 0, 2],
            origin + [-8, 0, 18],
            origin + [-15, 0, 36],
            origin + [-4, 0, 49],
            origin + [11, 0, 52],
            origin + [20, 0, 47],
        ],
        widths=[4.2, 12.0, 14.5, 11.2, 6.2, 0.5],
        up_ref=[1.0, 0.0, 0.25],
        bone_name="leaf_top",
        v_fold=0.38,
    )

    # 2. Upper-left & Upper-right dramatic sweeping curled hood leaves (prominent in BOTH screenshots!)
    for side_name, sy in (("leaf_UL", 1.0), ("leaf_UR", -1.0)):
        build_creased_leaf(
            pb,
            spine_pts=[
                origin + [0, sy * 3, 1],
                origin + [-8, sy * 18, 14],
                origin + [-14, sy * 36, 26],
                origin + [-4, sy * 48, 16],
                origin + [8, sy * 51, 3],
                origin + [15, sy * 45, -6],
            ],
            widths=[4.2, 11.5, 13.5, 10.5, 5.5, 0.5],
            up_ref=[0.78, -sy * 0.42, 0.45],
            bone_name=side_name,
            v_fold=0.40,
        )

    # 3. Lower-left & Lower-right wide framing calyx leaves sweeping outward below the jaw!
    for side_name, sy in (("leaf_LL", 1.0), ("leaf_LR", -1.0)):
        build_creased_leaf(
            pb,
            spine_pts=[
                origin + [0, sy * 3, -3],
                origin + [-6, sy * 16, -14],
                origin + [-8, sy * 32, -24],
                origin + [5, sy * 41, -27],
                origin + [16, sy * 36, -22],
            ],
            widths=[3.6, 10.0, 11.8, 7.6, 0.5],
            up_ref=[0.62, sy * 0.35, 0.70],
            bone_name=side_name,
            v_fold=0.36,
        )


# ------------------------------------------------------------------ 5. Articulated Angular Thorny Stem
def build_thorn(pb, base_pos, tip_dir, length, radius, bone_name):
    d = np.asarray(tip_dir, float)
    d /= np.linalg.norm(d)
    ref = np.array([0.0, 0.0, 1.0]) if abs(d[2]) < 0.85 else np.array([1.0, 0.0, 0.0])
    u = np.cross(d, ref)
    u /= np.linalg.norm(u)
    v = np.cross(d, u)
    hook = np.array([0.0, 0.0, 1.0]) - d * d[2]
    if np.linalg.norm(hook) > 1e-4:
        hook /= np.linalg.norm(hook)

    ns = 6
    rings = 4
    angs = np.linspace(0, 2 * math.pi, ns, endpoint=False)
    verts = np.zeros((rings + 1, ns, 3), float)
    extra = np.zeros((rings + 1, ns), float)
    for ir in range(rings + 1):
        t = ir / rings
        r = radius * ((1.0 - t) ** 1.15)
        c = base_pos + d * (length * t) + hook * (length * 0.14 * t * t)
        for k, a in enumerate(angs):
            verts[ir, k] = c + (u * math.cos(a) + v * math.sin(a)) * r
            extra[ir, k] = t

    V = verts.reshape(-1, 3)
    E = extra.reshape(-1)
    tris = []
    for ir in range(rings):
        r0, r1 = ir * ns, (ir + 1) * ns
        for k in range(ns):
            k2 = (k + 1) % ns
            tris.append((r0 + k, r0 + k2, r1 + k2))
            if ir < rings - 1:
                tris.append((r0 + k, r1 + k2, r1 + k))
    T = np.array(tris, int)
    pb.add(V, T, one_bone(bone_name, len(V)), P_THORN, E)


def build_articulated_stem(pb):
    """Faceted 8-sided slender organic vine rising across 4 articulated bones with angular elbow knuckles & pale thorns."""
    ns = 8
    z_stops = np.linspace(6.0, HEAD_Z + 2.0, 58)
    nz = len(z_stops)
    angs = np.linspace(0, 2 * math.pi, ns, endpoint=False) + math.pi / 8.0

    verts = np.zeros((nz, ns, 3), float)
    extra = np.zeros((nz, ns), float)
    W = np.zeros((nz, ns, len(BONES)), float)

    for iz, z in enumerate(z_stops):
        t_all = (z - 6.0) / (HEAD_Z - 4.0)
        r_base = 5.6 * (1.0 - 0.30 * t_all) + 2.8 * smoothstep(208.0, HEAD_Z + 2.0, z)
        knuckle = 0.0
        for jz in (66.0, 126.0, 188.0):
            knuckle += 1.05 * math.exp(-((z - jz) / 5.2) ** 2)
        for k, a in enumerate(angs):
            flute = 1.0 + 0.06 * ((k % 2) * 2 - 1)
            r = (r_base + knuckle) * flute
            verts[iz, k] = (math.cos(a) * r, math.sin(a) * r, z)
            extra[iz, k] = 0.35 + 0.45 * (k % 2)

        if z < 12.0:
            W[iz, :, BONE_ID["root"]] = 1.0
        elif z < 66.0:
            b = smoothstep(60.5, 66.0, z)
            W[iz, :, BONE_ID["stem1"]] = 1.0 - b * 0.5
            W[iz, :, BONE_ID["stem2"]] = b * 0.5
        elif z < 126.0:
            if z < 71.5:
                b = smoothstep(66.0, 71.5, z)
                W[iz, :, BONE_ID["stem1"]] = 0.5 * (1.0 - b)
                W[iz, :, BONE_ID["stem2"]] = 0.5 + 0.5 * b
            elif z > 120.5:
                b = smoothstep(120.5, 126.0, z)
                W[iz, :, BONE_ID["stem2"]] = 1.0 - b * 0.5
                W[iz, :, BONE_ID["stem3"]] = b * 0.5
            else:
                W[iz, :, BONE_ID["stem2"]] = 1.0
        elif z < 188.0:
            if z < 131.5:
                b = smoothstep(126.0, 131.5, z)
                W[iz, :, BONE_ID["stem2"]] = 0.5 * (1.0 - b)
                W[iz, :, BONE_ID["stem3"]] = 0.5 + 0.5 * b
            elif z > 182.5:
                b = smoothstep(182.5, 188.0, z)
                W[iz, :, BONE_ID["stem3"]] = 1.0 - b * 0.5
                W[iz, :, BONE_ID["neck"]] = b * 0.5
            else:
                W[iz, :, BONE_ID["stem3"]] = 1.0
        else:
            if z < 193.5:
                b = smoothstep(188.0, 193.5, z)
                W[iz, :, BONE_ID["stem3"]] = 0.5 * (1.0 - b)
                W[iz, :, BONE_ID["neck"]] = 0.5 + 0.5 * b
            else:
                W[iz, :, BONE_ID["neck"]] = 1.0

    V = verts.reshape(-1, 3)
    E = extra.reshape(-1)
    W_flat = W.reshape(-1, len(BONES))
    tris = []
    for iz in range(nz - 1):
        r0, r1 = iz * ns, (iz + 1) * ns
        for k in range(ns):
            k2 = (k + 1) % ns
            tris.append((r0 + k, r0 + k2, r1 + k2))
            tris.append((r0 + k, r1 + k2, r1 + k))
    T = np.array(tris, int)
    pb.add(V, T, W_flat, P_STEM, E)

    thorns = [
        ("stem1", (4.0,  1.2, 34.0), ( 0.88,  0.28,  0.38), 11.2, 2.6),
        ("stem1", (-3.5, -2.5, 52.0), (-0.75, -0.58, 0.32), 10.2, 2.4),
        ("stem1", (2.6, -3.4, 64.0), ( 0.65, -0.70,  0.30), 12.0, 2.7),
        ("stem2", (-3.6,  2.2, 78.0), (-0.82,  0.48,  0.30), 10.6, 2.5),
        ("stem2", (3.8,  1.6, 98.0), ( 0.86,  0.36,  0.35), 10.0, 2.3),
        ("stem2", (-2.8, -3.1, 122.0),(-0.62, -0.72, 0.32), 11.8, 2.6),
        ("stem3", (3.4, -1.8, 140.0), ( 0.84, -0.45,  0.30),  9.8, 2.3),
        ("stem3", (-3.4,  1.6, 162.0),(-0.84,  0.42,  0.34), 10.4, 2.4),
        ("stem3", (2.9,  2.2, 184.0), ( 0.72,  0.58,  0.38), 11.0, 2.5),
        ("neck",  (-3.0, -1.4, 202.0),(-0.85, -0.42,  0.30),  8.8, 2.1),
    ]
    for bname, pos, dvec, length, rad in thorns:
        build_thorn(pb, np.array(pos, float), np.array(dvec, float), length, rad, bname)


# ------------------------------------------------------------------ 6. Cupped Base Sheath & Angular Spider-Leg Ground Leaves
def build_base_leaves(pb):
    """Clean cupped 4-petal tulip sheath around stem base + 4 sharply kinked spider-like ground leaves."""
    # A. Clean non-overlapping 4-petal flared base calyx cup around z = 0..27u
    for k in range(4):
        ang = k * (math.pi * 0.5) + 0.12
        ca, sa = math.cos(ang), math.sin(ang)
        build_creased_leaf(
            pb,
            spine_pts=[
                [ca * 7.5,  sa * 7.5,  0.5],
                [ca * 12.0, sa * 12.0, 10.5],
                [ca * 16.5, sa * 16.5, 20.5],
                [ca * 21.0, sa * 21.0, 27.5],
            ],
            widths=[4.6, 8.2, 7.0, 0.5],
            up_ref=[-ca, -sa, 0.30],
            bone_name="root",
            paint_id=P_BASE,
            v_fold=0.30,
            thick=1.0,
        )

    # B. 4 dramatically kinked angular spider-leg ground leaves (shoot UP & OUT, sharp knee bend, plant on floor!)
    specs = [
        (0.62,  34.0, 31.0, 52.0),   # Front-left
        (-0.68, 32.0, 29.0, 50.0),   # Front-right
        (2.42,  36.0, 33.0, 54.0),   # Back-left
        (-2.36, 33.0, 30.0, 51.0),   # Back-right
    ]
    for ang, r_knee, z_knee, r_tip in specs:
        ca, sa = math.cos(ang), math.sin(ang)
        build_creased_leaf(
            pb,
            spine_pts=[
                [ca * 8.0,            sa * 8.0,            1.5],
                [ca * (r_knee*0.58),  sa * (r_knee*0.58),  z_knee * 0.62],
                [ca * r_knee,         sa * r_knee,         z_knee],
                [ca * (r_knee*1.26),  sa * (r_knee*1.26),  z_knee * 0.52],
                [ca * r_tip,          sa * r_tip,          0.8],
            ],
            widths=[4.8, 8.4, 9.4, 6.4, 0.5],
            up_ref=[-ca * 0.4, -sa * 0.4, 0.92],
            bone_name="root",
            paint_id=P_LEAF,
            v_fold=0.40,
            thick=1.0,
        )


# ------------------------------------------------------------------ Color & Normal Map Painting
MINT_TOP    = np.array([104.0, 178.0, 128.0])  # Soft sage/mint-jade upper pod
MINT_MID    = np.array([86.0,  156.0, 112.0])  # Mid jade green
MINT_SHADOW = np.array([58.0,  114.0,  86.0])  # Cooler sea-green lower/back shadow
SPOT_DARK   = np.array([62.0,  124.0,  88.0])  # Subtle darker teal-green spots on top dome
LIP_CHART   = np.array([164.0, 208.0, 136.0])  # Subtle warm lime-mint edge near teeth
TOOTH_TIP   = np.array([208.0, 232.0, 190.0])  # Pale mint-ivory razor fang tips

EYE_CORE    = np.array([244.0, 128.0,  22.0])  # Vibrant burnt-orange / amber snout spots!
EYE_HI      = np.array([254.0, 174.0,  44.0])  # Warm golden-orange center highlight
EYE_RIM     = np.array([138.0,  48.0,  12.0])  # Deep russet-orange recessed rim

MOUTH_RED   = np.array([186.0,  52.0,  34.0])  # Warm terracotta / crimson-red mouth interior
MOUTH_DEEP  = np.array([96.0,   18.0,  16.0])  # Deep throat shadow
MOUTH_YEL   = np.array([208.0, 200.0,  84.0])  # Chartreuse/yellow-green hinge-corner glow (Screenshot 1!)
UVULA_COL   = np.array([188.0, 178.0,  94.0])  # Soft yellowish-olive uvula nub

LEAF_BRIGHT = np.array([124.0, 188.0,  82.0])
LEAF_MID    = np.array([80.0,  144.0,  64.0])
LEAF_DARK   = np.array([38.0,   78.0,  42.0])

STEM_LIGHT  = np.array([150.0, 198.0,  96.0])
STEM_DARK   = np.array([76.0,  128.0,  64.0])
THORN_BASE  = np.array([154.0, 198.0, 114.0])
THORN_TIP   = np.array([246.0, 248.0, 230.0])


def paint_and_height(kind, p, n, extra):
    col = np.zeros((len(p), 3), float)
    h = np.full(len(p), 0.5, float)

    if kind == P_POD_OUT:
        rel = p - np.array([POD_CX, 0.0, HEAD_Z])
        up_t = smoothstep(-18.0, 24.0, rel[:, 2])
        col = mix(MINT_SHADOW, MINT_TOP, up_t)
        col = mix(col, MINT_MID, 0.22)

        if len(p):
            spots = np.zeros(len(p), float)
            spot_centers = [
                (2.5,    0.0, 24.0, 7.4),
                (-8.5,  11.5, 21.5, 6.4),
                (-8.5, -11.5, 21.5, 6.4),
                (10.0,  16.0, 18.2, 5.8),
                (10.0, -16.0, 18.2, 5.8),
                (-16.5,  0.0, 19.5, 6.6),
                (-2.5,  24.5, 14.5, 5.6),
                (-2.5, -24.5, 14.5, 5.6),
                (16.5,  23.0, 11.2, 5.2),
                (16.5, -23.0, 11.2, 5.2),
            ]
            for sx, sy, sz, sr in spot_centers:
                d = np.sqrt((rel[:, 0] - sx) ** 2 + (rel[:, 1] - sy) ** 2 + (rel[:, 2] - sz) ** 2)
                spots = np.maximum(spots, 1.0 - smoothstep(sr * 0.45, sr, d))
            col = mix(col, SPOT_DARK, spots * 0.56 * smoothstep(2.0, 11.0, rel[:, 2]))

            # Twin burnt-orange oval snout spots painted cleanly onto the upper-front pads!
            rx, ry, rz = POD_RX_UP, POD_RY_UP, POD_RZ_UP
            theta = np.arctan2(rel[:, 1] / ry, rel[:, 0] / rx)
            horiz = np.sqrt((rel[:, 0] / rx) ** 2 + (rel[:, 1] / ry) ** 2)
            phi = np.arctan2(rel[:, 2] / rz, np.maximum(horiz, 1e-6))
            upper_mask = rel[:, 2] > 2.5
            eye_mask = np.zeros(len(p), float)
            eye_rim_m = np.zeros(len(p), float)
            eye_core_m = np.zeros(len(p), float)
            for sy in (-1.0, 1.0):
                dt = (theta - sy * 0.215) / 0.148
                dp = (phi - 0.52) / 0.240
                dt_rot = dt * 0.95 - sy * dp * 0.22
                dp_rot = sy * dt * 0.22 + dp * 0.95
                d = np.sqrt(dt_rot * dt_rot + dp_rot * dp_rot)
                m = (1.0 - smoothstep(0.86, 1.04, d)) * upper_mask
                rim = smoothstep(0.68, 0.96, d) * m
                core = (1.0 - smoothstep(0.0, 0.65, np.sqrt((dt_rot) ** 2 + (dp_rot - 0.22) ** 2))) * m
                eye_mask = np.maximum(eye_mask, m)
                eye_rim_m = np.maximum(eye_rim_m, rim)
                eye_core_m = np.maximum(eye_core_m, core)
            col = mix(col, MINT_SHADOW * 0.78, smoothstep(0.0, 0.3, eye_mask) * (1.0 - eye_mask) * 0.6)
            ecol = mix(EYE_CORE, EYE_HI, eye_core_m * 0.68)
            ecol = mix(ecol, EYE_RIM, eye_rim_m * 0.85)
            col = mix(col, ecol, eye_mask)

            grain = noise3(p, 6.0, 11) * 0.13 + noise3(p, 2.4, 23) * 0.07
            h = 0.52 + grain - spots * 0.06 + eye_mask * 0.18

    elif kind == P_TEETH:
        tip = smoothstep(0.14, 0.94, extra)
        col = mix(MINT_TOP, LIP_CHART, smoothstep(0.05, 0.55, extra) * 0.62)
        col = mix(col, TOOTH_TIP, tip * 0.84)
        h = 0.58 + tip * 0.12

    elif kind == P_POD_IN:
        rel = p - np.array([POD_CX, 0.0, HEAD_Z])
        corner_y = smoothstep(16.0, 35.0, np.abs(rel[:, 1]))
        near_front_side = smoothstep(-12.0, 14.0, rel[:, 0]) * (1.0 - smoothstep(0.35, 0.85, extra))
        corner_glow = np.clip(corner_y * 0.88 + (1.0 - smoothstep(0.02, 0.22, extra)) * 0.62, 0.0, 1.0) * (0.45 + 0.55 * near_front_side)
        col = mix(MOUTH_RED, MOUTH_DEEP, smoothstep(0.42, 0.98, extra))
        col = mix(col, MOUTH_YEL, corner_glow * 0.92)
        h = 0.45 + noise3(p, 4.0, 41) * 0.14

    elif kind == P_UVULA:
        col = mix(UVULA_COL * 0.82, UVULA_COL * 1.12, smoothstep(-0.3, 0.8, n[:, 0]))
        h = 0.55

    elif kind in (P_LEAF, P_BASE):
        edge = np.clip(extra, 0.0, 1.0)
        up_lit = smoothstep(-0.4, 0.7, n[:, 2])
        col = mix(LEAF_DARK, LEAF_MID, smoothstep(0.05, 0.55, edge))
        col = mix(col, LEAF_BRIGHT, smoothstep(0.45, 0.95, edge) * (0.55 + 0.45 * up_lit))
        veins = np.sin(p[:, 0] * 0.42 + p[:, 1] * 0.42 + p[:, 2] * 0.32) * 0.5 + 0.5
        col *= (0.94 + 0.10 * veins)[:, None]
        h = 0.48 + edge * 0.14 + veins * 0.08

    elif kind == P_STEM:
        facet = np.clip(extra, 0.0, 1.0)
        col = mix(STEM_DARK, STEM_LIGHT, 0.35 + 0.55 * facet)
        h = 0.50 + noise3(p, 4.5, 61) * 0.12

    elif kind == P_THORN:
        tip = smoothstep(0.18, 0.85, extra)
        col = mix(THORN_BASE, THORN_TIP, tip)
        h = 0.62 + tip * 0.10

    return col, h


# ------------------------------------------------------------------ Non-Overlapping Per-Part UV Unwrap
def unwrap(V, T, G, boost):
    """Unwraps each part group + normal direction into its OWN disjoint UV island (ZERO UV overlap!)."""
    N = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    axes = np.eye(3)
    dirs = np.concatenate([axes, -axes], 0)
    bucket = (N @ dirs.T).argmax(1)

    boxes = []
    for g in np.unique(G):
        gm = G == g
        for b in range(6):
            tris = np.nonzero(gm & (bucket == b))[0]
            if not len(tris):
                continue
            n = dirs[b]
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

    lo, hi = 0.1, 20.0
    for _ in range(28):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if pack(mid) else (lo, mid)
    at = pack(lo)
    UV = np.zeros((len(T), 3, 2))
    for (tris, uv, _), o in zip(boxes, at):
        UV[tris] = uv * lo + o
    return UV, lo


def bake_textures(V, N, T, P, E, UV):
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
        m = 1.15 / max(math.sqrt(abs(d)), 1.0)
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
        n = (N[ids] * w).sum(1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        ex = (E[ids] * w[:, :, 0]).sum(1)
        best_k = np.argmax(bary[s], axis=1)
        kinds = P[ids[np.arange(len(ids)), best_k]]
        col = np.zeros((len(p), 3))
        h = np.full(len(p), 0.5)
        for k in np.unique(kinds):
            mask = kinds == k
            col[mask], h[mask] = paint_and_height(int(k), p[mask], n[mask], ex[mask])
        image[px[s]] = col
        height[px[s]] = h
        filled[px[s]] = True

    image = image.reshape(TEX, TEX, 3)
    height = height.reshape(TEX, TEX)
    filled = filled.reshape(TEX, TEX)
    for _ in range(5):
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
    image[~filled] = MINT_MID

    gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 2.8
    gy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 2.8
    nz = np.ones_like(gx)
    inv_l = 1.0 / np.sqrt(gx * gx + gy * gy + nz * nz)
    nx, ny, nz = -gx * inv_l, -gy * inv_l, nz * inv_l
    norm_rgba = np.stack(
        [
            np.clip((nx * 0.5 + 0.5) * 255, 0, 255),
            np.clip((ny * 0.5 + 0.5) * 255, 0, 255),
            np.clip((nz * 0.5 + 0.5) * 255, 0, 255),
            np.clip((0.45 + 0.35 * height) * 255, 0, 255),
        ],
        axis=2,
    ).astype(np.uint8)

    return Image.fromarray(np.clip(image, 0, 255).astype(np.uint8), "RGB"), Image.fromarray(norm_rgba, "RGBA")


# ------------------------------------------------------------------ SMD / QC / Lua Bones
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


def write_smd(path, V, N, W, T, UV, mat_name="venus_skin"):
    out = nodes() + ["triangles"]
    Vs = V * SCALE
    links = []
    for w in W:
        ids = np.nonzero(w > 0.005)[0]
        if len(ids) == 0:
            ids = np.array([BONE_ID["root"]])
            links.append("%d 1 %d 1.0000" % (ids[0], ids[0]))
            continue
        ids = ids[np.argsort(-w[ids])][:3]
        tot = w[ids].sum()
        links.append("%d %d %s" % (ids[0], len(ids), " ".join("%d %.4f" % (i, w[i] / tot) for i in ids)))
    head = ["%.4f %.4f %.4f %.4f %.4f %.4f" % (*v, *n) for v, n in zip(Vs, N)]
    for t, uv in zip(T.tolist(), UV):
        out.append(mat_name)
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
        "-- Generated by tools/venus/build.py: Luigi's Mansion 2-style Venus Flytrap skeleton joints.",
        "if SERVER then AddCSLuaFile() end",
        "",
        "TBMG_VENUS_BONES = {",
    ]
    for name, parent, j in BONES:
        out.append('    { "%s", "%s", %.2f, %.2f, %.2f },' % ((name, parent or "") + tuple(np.array(j, float) * SCALE)))
    out.append("}")
    out.append("TBMG_VENUS_SCALE = %.3f" % SCALE)
    with open(os.path.join(REPO, "lua", "autorun", "sh_tbmg_venus_bones.lua"), "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


# ------------------------------------------------------------------ Posed Software Preview Renderer
def _turn_mat(p, y, r):
    cp, sp = math.cos(math.radians(p)), math.sin(math.radians(p))
    cy, sy = math.cos(math.radians(y)), math.sin(math.radians(y))
    cr, sr = math.cos(math.radians(r)), math.sin(math.radians(r))
    return np.array([
        [cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr, 0.0],
        [sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr, 0.0],
        [-sp,     cp * sr,                cp * cr,                0.0],
        [0.0,     0.0,                    0.0,                    1.0],
    ])


def pose_mesh(V, N, W, turns):
    joint = {n: np.array(j, float) for n, _, j in BONES}
    world = {}

    def solve(name):
        if name in world:
            return world[name]
        p = PARENT[name]
        above = solve(p) if p else np.eye(4)
        t = turns.get(name)
        if t is None:
            m = above
        else:
            R = _turn_mat(t[0], t[1], t[2])
            j = joint[name]
            loc = R.copy()
            loc[:3, 3] = j - R[:3, :3] @ j
            m = above @ loc
        world[name] = m
        return m

    mats = np.stack([solve(n) for n, _, _ in BONES], 0)
    Vh = np.concatenate([V, np.ones((len(V), 1))], 1)
    Vp = np.zeros_like(V)
    Np = np.zeros_like(N)
    for b in range(len(BONES)):
        wb = W[:, b]
        if not np.any(wb > 1e-6):
            continue
        Vp += wb[:, None] * (Vh @ mats[b].T)[:, :3]
        Np += wb[:, None] * (N @ mats[b, :3, :3].T)
    Np /= np.maximum(np.linalg.norm(Np, axis=1, keepdims=True), 1e-9)
    head_pos = (world["head"] @ np.array([0.0, 0.0, HEAD_Z, 1.0]))[:3]
    return Vp, Np, head_pos


def render_preview(V, N, W, T, UV, albedo_img, out_path):
    tex = np.asarray(albedo_img.convert("RGB"), float)

    def render_panel(Vp, Np, az, el, dist, target, W_px=380, H_px=420):
        a, e = math.radians(az), math.radians(el)
        tgt = np.array(target, float)
        eye = tgt + dist * np.array([math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)])
        fwd = (tgt - eye) / np.linalg.norm(tgt - eye)
        right = np.cross(fwd, (0.0, 0.0, 1.0))
        right /= np.linalg.norm(right)
        up = np.cross(right, fwd)
        f = (H_px / 2) / math.tan(math.radians(34) / 2)

        q = Vp - eye
        Z = q @ fwd
        S = np.stack([W_px / 2 + f * (q @ right) / Z, H_px / 2 - f * (q @ up) / Z], 1)

        color = np.full((H_px, W_px, 3), (32.0, 36.0, 40.0))
        depth = np.full((H_px, W_px), 1e18)
        key = np.array([0.48, -0.35, 0.80])
        key /= np.linalg.norm(key)

        for i, (a_, b_, c_) in enumerate(T.tolist()):
            if Z[a_] <= 1 or Z[b_] <= 1 or Z[c_] <= 1:
                continue
            p0, p1, p2 = S[a_], S[b_], S[c_]
            area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0])
            if area >= -1e-9:
                continue
            x0, x1 = max(int(min(p0[0], p1[0], p2[0])), 0), min(int(max(p0[0], p1[0], p2[0])) + 1, W_px - 1)
            y0, y1 = max(int(min(p0[1], p1[1], p2[1])), 0), min(int(max(p0[1], p1[1], p2[1])) + 1, H_px - 1)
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
            n = w @ Np[[a_, b_, c_]]
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            v = eye - w @ Vp[[a_, b_, c_]]
            v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)
            half = (n @ key) * 0.5 + 0.5
            light = 0.34 + 0.80 * half ** 2 + 0.10 * n[:, 2]
            r = 2.0 * (n @ key)[:, None] * n - key
            spec = np.clip((r * v).sum(1), 0, 1) ** 18 * 48
            rim = np.clip(1.0 - np.abs((n * v).sum(1)), 0, 1) ** 3.0 * 44
            color[yy, xx] = np.clip(base * light[:, None] + (spec + rim)[:, None], 0, 255)
        return Image.fromarray(color.astype(np.uint8), "RGB")

    # Compact authentic LM2 zig-zag resting pose (open mouth, matches Screenshot 1!)
    pose_open = {
        "stem1":   (-66, 0,  14),
        "stem2":   (134, 0, -26),
        "stem3":   (-118,0,  16),
        "neck":    ( 54, 0,  -4),
        "head":    ( -2, 0,   0),
        "jaw_up":  (-22, 0,   0),
        "jaw_low": ( 26, 0,   0),
    }
    # Laid-down eating closed-mouth pose (matches Screenshot 2!)
    pose_closed = {
        "stem1":   (-72, 0, -14),
        "stem2":   (144, 0,  24),
        "stem3":   (-122,0, -14),
        "neck":    ( 76, 0,   4),
        "head":    (  0, 0,   0),
        "jaw_up":  ( -1, 0,   0),
        "jaw_low": (  1, 0,   0),
    }

    V1, N1, h1 = pose_mesh(V, N, W, pose_open)
    V2, N2, h2 = pose_mesh(V, N, W, pose_closed)

    # Panel 1: Full Screenshot 1 front-3/4 open mouth + zig-zag stem + base
    p1 = render_panel(V1, N1, -34, 8,  340, (h1[0] + 14, 0, h1[2] * 0.56))
    # Panel 2: Head close-up open mouth (inspect teeth, orange eyes, red-to-yellow interior, uvula, curled leaves!)
    p2 = render_panel(V1, N1, -32, 6,  180, (h1[0] + 24, 0, h1[2] + 4))
    # Panel 3: Screenshot 2 front-3/4 closed/laid-down chewing pose!
    p3 = render_panel(V2, N2,  28, 18, 320, (h2[0] + 14, 0, h2[2] * 0.58))
    sheet = Image.new("RGB", (1140, 420))
    sheet.paste(p1, (0, 0))
    sheet.paste(p2, (380, 0))
    sheet.paste(p3, (760, 0))
    sheet.save(out_path)


def main():
    for d in (WORK, MODEL_OUT, MAT_OUT):
        os.makedirs(d, exist_ok=True)

    print("Building Luigi's Mansion 2-style sculpted Venus Flytrap...")
    pb = PartBuilder()
    build_jaw_shell(pb, is_upper=True)
    build_jaw_shell(pb, is_upper=False)
    build_throat_and_uvula(pb)
    build_back_leaf_collar(pb)
    build_articulated_stem(pb)
    build_base_leaves(pb)
    V, T, W, P, E, N, G = pb.build()
    print(f"Built {len(V)} vertices, {len(T)} triangles, {len(BONES)} bones, {int(G.max()) + 1} UV groups")

    tri_paint = P[T[:, 0]]
    boost = np.ones(len(T))
    boost[np.isin(tri_paint, (P_POD_OUT, P_POD_IN, P_TEETH, P_EYE))] = 1.65
    UV, density = unwrap(V, T, G, boost)
    print(f"UV unwrapped ({density:.2f} texels/unit)")

    albedo_img, normal_img = bake_textures(V, N, T, P, E, UV)
    albedo_img.save(os.path.join(WORK, "venus_skin.png"))
    UV_norm = UV / TEX

    write_vtf(os.path.join(MAT_OUT, "venus_skin.vtf"), albedo_img.convert("RGBA"), compress=True)
    write_vtf(os.path.join(MAT_OUT, "venus_normal.vtf"), normal_img, compress=False)
    write_vmt(
        "venus_skin",
        "VertexLitGeneric",
        {
            "$basetexture": MODEL_REL + "/venus_skin",
            "$bumpmap": MODEL_REL + "/venus_normal",
            "$halflambert": 1,
            "$phong": 1,
            "$phongexponent": 18,
            "$phongboost": 0.95,
            "$phongfresnelranges": "[0.18 0.55 1.0]",
            "$rimlight": 1,
            "$rimlightexponent": 4,
            "$rimlightboost": 0.42,
        },
    )

    write_smd(os.path.join(WORK, "body.smd"), V, N, W, T, UV_norm, "venus_skin")
    with open(os.path.join(WORK, "ref.smd"), "w", newline="\n") as f:
        f.write("\n".join(nodes()) + "\n")

    lo, hi = (V.min(0) - 24) * SCALE, (V.max(0) + 24) * SCALE
    qc = [
        '$modelname "tbmg/venus/venus_flytrap.mdl"',
        '$cdmaterials "%s/"' % MODEL_REL,
        '$surfaceprop "foliage"',
        '$body "body" "body.smd"',
        "$bbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$cbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
        "$illumposition 0 0 96",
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
    if r.returncode != 0 or not os.path.isfile(os.path.join(built, "venus_flytrap.mdl")):
        print(r.stdout[-4000:], r.stderr[-1000:])
        raise SystemExit("studiomdl failed!")

    for ext in (".mdl", ".vvd", ".dx90.vtx"):
        shutil.copyfile(os.path.join(built, "venus_flytrap" + ext), os.path.join(MODEL_OUT, "venus_flytrap" + ext))
    shutil.rmtree(built)

    write_bones_lua()
    preview_path = os.path.join(WORK, "preview_venus.png")
    render_preview(V, N, W, T, UV_norm, albedo_img, preview_path)
    print("SUCCESS! Built:", os.path.join(MODEL_OUT, "venus_flytrap.mdl"))
    print("Preview saved:", preview_path)


if __name__ == "__main__":
    main()
