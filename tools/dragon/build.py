"""Build Juniper the dragon: sculpt, paint, skin, and compile her model with studiomdl.

    python build.py            writes models/tbmg/dragon and materials/models/tbmg/dragon
"""
import math, os, shutil, subprocess, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.append(os.path.join(HERE, "..", "vehicles"))
from sculpt import *                      # noqa: E402,F401,F403
import importlib.util                      # noqa: E402


def _vehicle_tool():
    """the vehicle build tool has the texture writer (it shares this file's name)"""
    spec = importlib.util.spec_from_file_location("tbmg_vehbuild_tool", os.path.join(HERE, "..", "vehicles", "build.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


write_vtf = _vehicle_tool().write_vtf

GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
STUDIOMDL = os.path.join(GMOD, "bin", "studiomdl.exe")
GAME = os.path.join(GMOD, "garrysmod")
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_dragonbuild")
MODEL_REL = "models/tbmg/dragon"
MODEL_OUT = os.path.join(REPO, *MODEL_REL.split("/"))
MAT_OUT = os.path.join(REPO, "materials", *MODEL_REL.split("/"))
TEX = 2048

# paint ids
(BODY, FACE, JAW, TONGUE, TOOTH, CLAW, HORN, FIN, WING, BONE, SCARF, FLOWER, CENTRE, LEATHER, EYEBALL, LID, LASH, SPIKE) = range(18)

TEAL, DEEP = np.array([52, 160, 150]), np.array([30, 104, 112])
CREAM, SEAM = np.array([246, 224, 178]), np.array([208, 170, 122])
ROSE, PINK, DARKPINK = np.array([226, 98, 128]), np.array([206, 86, 108]), np.array([92, 18, 38])
CORAL, VEIN = np.array([240, 138, 110]), np.array([190, 78, 78])
COPPER, COPPERDARK = np.array([204, 130, 66]), np.array([110, 62, 34])
LAVENDER = np.array([158, 122, 204])


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.clip(t, 0, 1)[:, None]
    return a * (1 - t) + b * t


def noise(p, scale, seed=0):
    """smooth value noise, 0..1"""
    q = p / scale
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)

    def h(dx, dy, dz):
        n = (i[:, 0] + dx) * 374761393 + (i[:, 1] + dy) * 668265263 + (i[:, 2] + dz) * 1274126177 + seed * 1442695041
        n = (n ^ (n >> 13)) * 1103515245
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0
    x0 = h(0, 0, 0) * (1 - f[:, 0]) + h(1, 0, 0) * f[:, 0]
    x1 = h(0, 1, 0) * (1 - f[:, 0]) + h(1, 1, 0) * f[:, 0]
    x2 = h(0, 0, 1) * (1 - f[:, 0]) + h(1, 0, 1) * f[:, 0]
    x3 = h(0, 1, 1) * (1 - f[:, 0]) + h(1, 1, 1) * f[:, 0]
    y0 = x0 * (1 - f[:, 1]) + x1 * f[:, 1]
    y1 = x2 * (1 - f[:, 1]) + x3 * f[:, 1]
    return y0 * (1 - f[:, 2]) + y1 * f[:, 2]


def scales(p, size):
    """overlapping-scale cells: returns how near each point is to a cell's edge (0 edge .. 1 middle)"""
    q = p / size
    i = np.floor(q).astype(np.int64)
    f1 = np.full(len(p), 9.0)
    f2 = np.full(len(p), 9.0)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = i + (dx, dy, dz)
                n = c[:, 0] * 73856093 ^ c[:, 1] * 19349663 ^ c[:, 2] * 83492791
                j = np.stack([(n >> s & 1023) / 1023.0 for s in (0, 10, 20)], 1)
                d = np.sqrt(((c + j - q) ** 2).sum(1))
                nearer = d < f1
                f2 = np.where(nearer, f1, np.minimum(f2, d))
                f1 = np.minimum(f1, d)
    return smoothstep(0.0, 0.22, f2 - f1)


# ------------------------------------------------------------------ painting
def paint_body(p, n, extra):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    col = mix(TEAL[None].repeat(len(p), 0), DEEP, smoothstep(-0.1, -0.9, n[:, 0]) * 0.9 + smoothstep(0.5, 1.0, n[:, 2]) * 0.3)
    cells = scales(p, 4.4)
    col = col * (0.84 + 0.20 * cells)[:, None]
    col = col * (0.93 + 0.14 * noise(p, 14.0, 3))[:, None]
    spots = smoothstep(0.73, 0.80, noise(p, 4.2, 9)) * smoothstep(-0.25, -0.7, n[:, 0]) * smoothstep(40, 60, z)
    col = mix(col, DEEP * 0.72, spots)

    # the cream front: throat, chest, belly, under the tail
    width = np.interp(z, [20, 34, 55, 75, 96, 112, 126, 145], [8, 20, 30, 27, 17, 9.5, 7.0, 7.0])
    front = smoothstep(width + 1.0, width - 1.0, np.abs(y)) * smoothstep(0.22, 0.42, n[:, 0]) * smoothstep(17, 24, z)
    front *= smoothstep(-6, 6, x)
    under = smoothstep(-0.30, -0.55, n[:, 2]) * smoothstep(-14, -24, x) * smoothstep(17, 11, np.abs(y))
    cream = np.clip(front + under, 0, 1)
    along = np.where(under > front, x, z) / 8.4
    k = along - np.floor(along)
    plate = mix(CREAM[None].repeat(len(p), 0), SEAM, smoothstep(0.16, 0.02, k) + smoothstep(0.93, 1.0, k))
    plate = plate * (0.93 + 0.10 * np.sin(k * math.pi))[:, None]
    edge = smoothstep(0.05, 0.45, cream) * smoothstep(0.95, 0.55, cream)
    col = mix(col, plate, smoothstep(0.35, 0.65, cream))
    col = mix(col, DEEP * 0.62, edge * 0.8)
    soles = smoothstep(-0.5, -0.8, n[:, 2]) * smoothstep(8, 3, z)
    return mix(col, CREAM * 0.9, soles)


def paint_face(p, n, extra, jaw=False):
    q = p - HEAD
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    col = mix(TEAL[None].repeat(len(p), 0), DEEP, smoothstep(0.55, 0.95, n[:, 2]) * 0.55 + smoothstep(-0.2, -0.9, n[:, 0]) * 0.5)
    col = col * (0.88 + 0.15 * scales(p, 2.6))[:, None]
    # soft cream under the chin and along the lower cheeks
    col = mix(col, CREAM, smoothstep(-0.1, -0.55, n[:, 2]) * (1.0 if jaw else smoothstep(12, 6, z)) * smoothstep(2, 9, x))
    if jaw:
        col = mix(col, CREAM, smoothstep(1.4, -0.2, z))
    # lips
    line = 5.4 if jaw else 5.0
    curve = lip_curve(p[:, 0])
    lips = smoothstep(1.5, 0.7, np.abs(z - ((line - 0.4 if jaw else line + 0.6) + curve))) * smoothstep(3, 9, x)
    col = mix(col, ROSE, lips * 0.95)
    if not jaw:
        for s in (1, -1):
            blush = np.sqrt((x - 19) ** 2 + (y - s * 10.5) ** 2 + (z - 7.6) ** 2)
            col = mix(col, ROSE * 1.08, smoothstep(4.6, 1.8, blush) * 0.7)
            d = np.sqrt((x - EYE[0]) ** 2 + (y - s * EYE[1]) ** 2 + (z - EYE[2]) ** 2)
            col = mix(col, LAVENDER, smoothstep(6.0, 5.0, d) * smoothstep(1.0, 3.5, z - EYE[2]) * 0.45)
            col = mix(col, DEEP * 0.45, smoothstep(5.2, 4.6, d))
            col = mix(col, np.array([20, 40, 46]), smoothstep(1.9, 1.3, np.sqrt((x - 42.4) ** 2 + (y - s * 2.8) ** 2 + (z - 11.6) ** 2)))
    # the inside of the mouth
    if jaw:
        cavity = np.sqrt(((x - 23.5) / 16.5) ** 2 + (y / 4.6) ** 2 + ((z - 5.2) / 3.0) ** 2)
        inside = np.clip(smoothstep(1.16, 1.05, cavity) + smoothstep(0.7, 0.9, n[:, 2]) * smoothstep(3.3, 3.9, z) * smoothstep(6.0, 4.8, np.abs(y)), 0, 1)
    else:
        cavity = np.sqrt(((x - 23.5) / 19.5) ** 2 + (y / 5.9) ** 2 + ((z - 5.4) / 3.8) ** 2)
        inside = np.clip(smoothstep(1.16, 1.05, cavity) + smoothstep(-0.6, -0.85, n[:, 2]) * smoothstep(6.0, 5.4, z) * smoothstep(5, 8, x), 0, 1)
    flesh = mix(DARKPINK[None].repeat(len(p), 0), PINK, smoothstep(9, 25, x))
    flesh = flesh * (0.9 + 0.16 * noise(p, 1.4, 5))[:, None]
    ridges = 0.5 + 0.5 * np.sin(x * 2.1)
    if not jaw:
        flesh = flesh * (0.90 + 0.14 * ridges * smoothstep(10, 16, x))[:, None]
    # pink gums where the teeth grow, a deeper red toward the throat
    top = (5.7 if jaw else 5.0) + curve
    gum = smoothstep(2.6, 0.6, np.abs(z - top)) * smoothstep(6, 12, x)
    flesh = mix(flesh, np.array([236, 112, 138.0])[None].repeat(len(p), 0), gum * 0.8)
    flesh = mix(flesh, DARKPINK[None].repeat(len(p), 0) * 0.55, smoothstep(14, 3, x) * 0.8)
    return mix(col, flesh, inside)


def paint_tongue(p, n, extra):
    q = p - HEAD
    col = mix(np.array([150, 40, 66])[None].repeat(len(p), 0), np.array([240, 120, 140]), smoothstep(10, 24, q[:, 0]))
    col = col * (0.88 + 0.24 * noise(p, 0.55, 11))[:, None]
    col = mix(col, np.array([168, 52, 80]), smoothstep(0.9, 0.2, np.abs(q[:, 1])) * smoothstep(0.3, 0.8, n[:, 2]))
    return mix(col, np.array([190, 76, 96]), smoothstep(-0.2, -0.8, n[:, 2]))


def paint(kind, p, n, extra):
    m = len(p)
    flat = lambda c: np.asarray(c, float)[None].repeat(m, 0)
    if kind == BODY:
        return paint_body(p, n, extra)
    if kind == FACE:
        return paint_face(p, n, extra)
    if kind == JAW:
        return paint_face(p, n, extra, jaw=True)
    if kind == TONGUE:
        return paint_tongue(p, n, extra)
    if kind == TOOTH:
        return mix(flat((226, 210, 176)), np.array([255, 253, 244]), smoothstep(0.0, 0.6, extra))
    if kind == CLAW:
        return mix(flat((244, 238, 220)), np.array([150, 128, 110]), smoothstep(0.55, 1.0, extra))
    if kind in (HORN, SPIKE):
        col = mix(flat(COPPER), COPPERDARK, smoothstep(0.55, 1.0, extra))
        rings = 0.5 + 0.5 * np.sin(extra * (46 if kind == HORN else 14))
        return col * (0.80 + 0.28 * rings)[:, None] * (0.94 + 0.12 * noise(p, 1.6, 21))[:, None]
    if kind == FIN or kind == WING:
        col = mix(flat(CORAL), np.array([255, 196, 150]), smoothstep(0.55, 0.0, extra))
        if kind == WING:
            dy, dz, turns = np.abs(p[:, 1]) - 48.0, p[:, 2] - 170.0, 11.0
        else:
            dy, dz, turns = np.abs(p[:, 1]) - HEAD[2] * 0 - 12.6, p[:, 2] - (HEAD[2] + 10), 9.0
        angle = np.arctan2(dz, dy) + (noise(p, 26.0, 31) - 0.5) * 0.10
        far = np.sqrt(dy * dy + dz * dz)
        main = smoothstep(0.13, 0.02, np.abs(np.sin(angle * turns * 0.75)))
        fine = smoothstep(0.10, 0.02, np.abs(np.sin(angle * turns * 2.2))) * smoothstep(25, 55, far)
        col = mix(col, VEIN, np.clip(main * 0.42 + fine * 0.18, 0, 1) * smoothstep(1.0, 0.2, extra * 0.6))
        return col * (0.9 + 0.18 * noise(p, 2.4, 35))[:, None]
    if kind == BONE:
        return mix(flat(TEAL), DEEP, noise(p, 6.0, 41)) * (0.84 + 0.2 * scales(p, 3.2))[:, None]
    if kind == SCARF:
        weave = 0.94 + 0.12 * (0.5 + 0.5 * np.sin(p[:, 0] * 3.2) * np.sin(p[:, 2] * 3.2))
        return flat((196, 42, 58)) * (weave * (0.82 + 0.3 * noise(p, 5.0, 51)))[:, None]
    if kind == FLOWER:
        return mix(flat((255, 186, 206)), np.array([232, 92, 140]), noise(p, 2.2, 61))
    if kind == CENTRE:
        return flat((255, 212, 74)) * (0.8 + 0.4 * noise(p, 0.5, 63))[:, None]
    if kind == LEATHER:
        col = flat((130, 86, 52)) * (0.82 + 0.34 * noise(p, 1.5, 71))[:, None]
        return mix(col, np.array([220, 190, 140]), smoothstep(0.93, 0.98, np.sin((p[:, 0] + p[:, 2]) * 3.0)) * 0.5)
    if kind == EYEBALL:
        side = np.sign(p[:, 1])
        c = HEAD + np.stack([np.full(m, EYE[0]), side * EYE[1], np.full(m, EYE[2])], 1)
        d = p - c
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        gaze = np.stack([np.full(m, 0.80), side * 0.60, np.full(m, -0.04)], 1)
        gaze /= np.linalg.norm(gaze, axis=1, keepdims=True)
        right = np.cross(gaze, (0, 0, 1.0))
        right /= np.linalg.norm(right, axis=1, keepdims=True)
        up = np.cross(right, gaze)
        u, v, w = (d * right).sum(1), (d * up).sum(1), (d * gaze).sum(1)
        r = np.where(w > 0, np.sqrt(u * u + v * v), 9.0)
        col = mix(flat((250, 248, 244)), np.array([196, 180, 196]), smoothstep(0.75, 1.3, r))
        iris = mix(flat((196, 120, 232)), np.array([86, 34, 128]), smoothstep(0.1, -0.5, v / 0.6) * 0.3 + smoothstep(0.30, 0.56, r))
        iris = iris * (0.86 + 0.28 * noise(np.stack([np.arctan2(v, u) * 9, r * 3, side * 5], 1), 1.0, 81))[:, None]
        col = mix(col, iris, smoothstep(0.60, 0.555, r))
        col = mix(col, np.array([34, 12, 46]), smoothstep(0.58, 0.54, r) * smoothstep(0.50, 0.56, r))
        pupil = np.sqrt((u / 0.13) ** 2 + (v / 0.40) ** 2)
        col = mix(col, np.array([16, 6, 22]), smoothstep(1.08, 0.92, pupil) * (w > 0))
        for hu, hv, hr in ((-0.20, 0.26, 0.15), (0.19, -0.20, 0.07)):
            col = mix(col, np.array([255, 255, 255]), smoothstep(hr, hr * 0.7, np.sqrt((u - hu) ** 2 + (v - hv) ** 2)) * (w > 0))
        return col
    if kind == LID:
        return mix(flat(TEAL), LAVENDER, smoothstep(0.9, 0.6, extra) * 0.6)
    if kind == LASH:
        return flat((34, 18, 40))
    return flat((255, 0, 255))


# ------------------------------------------------------------------ the whole dragon
def assemble():
    parts = body_parts()
    # her arms are their own skins: her resting hands touch her belly and must not grow into it
    arms = {side: [(f, b) for f, b in parts if b in ("arm_" + side, "fore_" + side, "hand_" + side)] for side in ("L", "R")}
    parts = [(f, b) for f, b in parts if not b.startswith(("arm_", "fore_", "hand_"))]
    parts += [(ball((2, s * 22, 101), (12, 12, 12)), "chest") for s in (1, -1)]           # rounded shoulders
    body_f = union([f for f, _ in parts], 5.0)
    head_f, jaw_f, tongue_f = head_field(), jaw_field(), tongue_field()
    skin = Mesh()

    V, T, N = mesh_field(body_f, (-122, -62, -2), (46, 62, 152), 2.3, smooth=3)
    skin.add(V, N, weigh(V, parts), BODY, T)
    arm_fields = []
    for side, s in (("L", 1), ("R", -1)):
        arm_f = union([f for f, _ in arms[side]], 3.0)
        arm_fields.append(arm_f)
        V, T, N = mesh_field(arm_f, (-12, min(s * 8, s * 48), 60), (48, max(s * 8, s * 48), 120), 1.6, smooth=2)
        skin.add(V, N, weigh(V, arms[side] + [(ball((2, s * 22, 101), 12), "chest")]), BODY, T)
    V, T, N = mesh_field(head_f, HEAD + (-14, -20, -5), HEAD + (49, 20, 29), 0.85, smooth=2)
    skin.add(V, N, one_bone("head", len(V)), FACE, T)
    V, T, N = mesh_field(jaw_f, HEAD + (0, -12, -7), HEAD + (44, 12, 11), 0.8, smooth=2)
    skin.add(V, N, one_bone("jaw", len(V)), JAW, T)
    V, T, N = mesh_field(tongue_f, HEAD + (5, -7, 0), HEAD + (43, 7, 7), 0.55, smooth=2)
    tongue_parts = [(cone(H(10, 0, 3), H(18, 0, 3), 1, 1), "tongue1"), (cone(H(18, 0, 3), H(25, 0, 3), 1, 1), "tongue2"),
                    (cone(H(26, 0, 3), H(40, 0, 3), 1, 1), "tongue3")]
    skin.add(V, N, weigh(V, tongue_parts, 1.6), TONGUE, T)

    # a dragon's teeth: a row hanging from the upper lip, a row rising inside it from the lower jaw, and a long fang each side
    def edge(x):
        return 5.0 + float(lip_curve(HEAD[0] + x))

    def lip_y(field, x, z):
        ys = np.linspace(20, 0, 400)
        pts = np.stack([np.full_like(ys, HEAD[0] + x), ys, np.full_like(ys, HEAD[2] + z)], 1)
        inside = np.nonzero(field(pts) < 0)[0]
        return float(ys[inside[0]]) if len(inside) else 4.0

    for s in (1, -1):
        for x in np.arange(9.0, 38.0, 2.2):
            if abs(x - 31.2) < 1.9:
                continue
            size = 1.0 + 1.0 * math.sin(math.pi * np.clip((x - 6) / 36, 0, 1)) ** 0.8
            y = lip_y(head_f, x, edge(x) + 0.9) - 1.0
            tube(skin, [H(x, s * y, edge(x) + 0.8), H(x + 0.15, s * (y - 0.1), edge(x) - size * 0.5), H(x + 0.5, s * (y - 0.15), edge(x) - size)],
                 [0.62, 0.45, 0.05], "head", TOOTH, sides=7, steps=3)
        for x in np.arange(10.2, 38.0, 2.2):
            if abs(x - 33.2) < 1.9:
                continue
            top = 5.7 + float(lip_curve(HEAD[0] + x))
            size = 0.9 + 0.9 * math.sin(math.pi * np.clip((x - 6) / 36, 0, 1)) ** 0.8
            y = lip_y(jaw_f, x, top - 1.4) - 1.6
            tube(skin, [H(x, s * y, top - 0.9), H(x + 0.1, s * (y + 0.05), top + size * 0.5), H(x - 0.3, s * (y + 0.1), top + size)],
                 [0.55, 0.4, 0.05], "jaw", TOOTH, sides=7, steps=3)
        # the long fangs: the upper one just in front of the corner of her lip, the lower one meeting it
        y = lip_y(head_f, 31.2, edge(31.2) + 0.9) - 1.0
        tube(skin, [H(31.2, s * y, edge(31.2) + 1.0), H(31.6, s * (y + 0.15), edge(31.2) - 1.8), H(32.4, s * (y + 0.25), edge(31.2) - 4.0)],
             [1.15, 0.8, 0.06], "head", TOOTH, sides=9, steps=5)
        y = lip_y(jaw_f, 33.2, 4.4) - 1.7
        tube(skin, [H(33.2, s * y, 4.8), H(33.0, s * (y + 0.1), 7.8), H(32.4, s * (y + 0.2), 10.3)],
             [0.95, 0.65, 0.05], "jaw", TOOTH, sides=8, steps=5)

    # claws
    for side, s in (("L", 1), ("R", -1)):
        for k in (-1, 0, 1):
            tube(skin, [(27.8, s * 29 + k * 7.6, 4.3), (31, s * 29 + k * 8.0, 3.8), (33.6, s * 29 + k * 8.3, 1.6)], [2.3, 1.5, 0.1],
                 "foot_" + side, CLAW, sides=8, steps=4)
            tube(skin, [(39, s * 29.5 + k * 4.75, 69.8), (41, s * 29.5 + k * 5.05, 68.9), (42.2, s * 29.5 + k * 5.2, 66.9)], [1.45, 0.9, 0.08],
                 "hand_" + side, CLAW, sides=8, steps=4)
        tube(skin, [(34, s * 20.7, 72.7), (37, s * 19.6, 71.2), (38, s * 19.2, 68.8)], [1.5, 0.9, 0.08], "hand_" + side, CLAW, sides=8, steps=4)

    # horns, cheek fins
    for s in (1, -1):
        tube(skin, [H(3, s * 7, 21), H(-8, s * 10.5, 29), H(-20, s * 13.5, 31.5), H(-31, s * 14, 28), H(-36, s * 13, 21.5)],
             [3.9, 3.3, 2.4, 1.4, 0.15], "head", HORN, sides=12, steps=7)
        tube(skin, [H(-1, s * 11, 18), H(-9, s * 16, 22), H(-17, s * 18.5, 22.5)], [2.1, 1.4, 0.1], "head", HORN, sides=9, steps=6)
        root = H(1, s * 12.6, 10)
        tips = [H(-17, s * 25, 20), H(-19.5, s * 23, 9), H(-12, s * 18.5, -0.5)]
        for t in tips:
            tube(skin, [root, (root + t) / 2 + (0, s * 1.2, 1.0), t], [1.3, 0.8, 0.1], "head", BONE, sides=7, steps=4)
        fan(skin, root, scallop(tips, 0.3, root), lambda P: one_bone("head", len(P)), FIN, rings=6)

    # eyes, lids, lashes
    for side, s in (("L", 1), ("R", -1)):
        c = H(EYE[0], s * EYE[1], EYE[2])
        ellipsoid(skin, c, 4.3, "head", EYEBALL, seg=30, ring=22)
        gaze = np.array([0.80, s * 0.60, 0.0])
        ellipsoid(skin, c, 4.75, "lid_" + side, LID, seg=30, ring=20, keep=lambda d: d @ gaze > -0.25 and d[2] > 0.52, double=True)
        ellipsoid(skin, c, 4.6, "head", BODY, seg=26, ring=18, keep=lambda d: d @ gaze > -0.1 and d[2] < -0.68, double=True)

        def rim(a, r=4.85, z=0.52):
            base = math.atan2(s * 0.60, 0.80)
            flat = math.sqrt(1 - z * z)
            ang = base + s * a
            return c + r * np.array([flat * math.cos(ang), flat * math.sin(ang), z])
        tube(skin, [rim(a) for a in (-1.25, -0.6, 0.0, 0.6, 1.25)], [0.3, 0.55, 0.65, 0.6, 0.35], "lid_" + side, LASH, sides=7, steps=5)
        for a, reach in ((0.55, 3.6), (0.95, 4.6), (1.30, 4.2)):
            a0 = rim(a, 4.9, 0.54)
            out = a0 - c
            out /= np.linalg.norm(out)
            tube(skin, [a0, a0 + out * reach * 0.55 + (-0.6, 0, 0.6), a0 + out * reach * 0.8 + (-2.2, 0, 2.6)], [0.55, 0.36, 0.04],
                 "lid_" + side, LASH, sides=6, steps=4)

    # a flower by her horn
    heart = H(3.5, 13.8, 24)
    for k in range(5):
        t = k / 5 * 2 * math.pi
        ellipsoid(skin, heart + (math.cos(t) * 4.2, 0, math.sin(t) * 4.2), (3.3, 1.5, 3.3), "head", FLOWER, seg=14, ring=10)
    ellipsoid(skin, heart + (0, 1.2, 0), (2.4, 1.6, 2.4), "head", CENTRE, seg=14, ring=10)

    # spikes down her back and tail
    spikes = [((-80, 0, z), (1, 0, 0), bone, size) for z, bone, size in ((112, "chest", 6.5), (99, "chest", 8), (84, "spine", 9), (68, "spine", 9))]
    spikes += [((x, 0, 90), (0, 0, -1), bone, size) for x, bone, size in ((-36, "tail1", 9), (-52, "tail2", 8), (-68, "tail2", 7), (-84, "tail3", 5.5), (-98, "tail4", 4.2))]
    for start, direction, bone, size in spikes:
        at = surface_point(body_f, start, direction)
        normal = gradient(body_f, at[None])[0]
        lean = normal + np.array([-0.55, 0, 0.35])
        lean /= np.linalg.norm(lean)
        tube(skin, [at - normal * 2.0, at + lean * size * 0.55, at + lean * size + (-size * 0.45, 0, size * 0.1)], [size * 0.38, size * 0.22, 0.08],
             bone, SPIKE, sides=9, steps=4)

    # scarf, knot and tails
    ring = []
    for k in range(17):
        t = k / 16 * 2 * math.pi
        ring.append((6.2 + math.cos(t) * 13.2, math.sin(t) * 13.0, 116.5 - math.cos(t) * 2.6))
    tube(skin, ring, [3.3] * len(ring), "neck1", SCARF, sides=10, steps=4)
    ellipsoid(skin, (20.5, 0, 112), (4.2, 4.6, 4), "neck1", SCARF, seg=14, ring=10)
    for a, b, c in (((21, 2, 111), (29, 14, 95), (27, 2, 93)), ((21, -2, 111), (27, -12, 99), (24, -3, 98))):
        sheet(skin, a, b, c, lambda P: one_bone("chest", len(P)), SCARF, n=6)

    # wings
    for side, s in (("L", 1), ("R", -1)):
        P = lambda x, y, z: np.array([x, s * y, z], float)
        root, mid, wrist = P(-18, 12, 106), P(-30, 30, 143), P(-36, 48, 170)
        tip, lead = P(-52, 104, 146), P(-45, 78, 167)
        f1, f2, f3, low = P(-50, 92, 104), P(-41, 66, 78), P(-27, 34, 80), P(-18, 11, 88)

        def weights(V, side=side):
            t = np.clip((np.abs(V[:, 1]) - 32) / 32, 0, 1)
            w = np.zeros((len(V), len(BONES)))
            w[:, BONE_ID["wing_" + side]] = 1 - t
            w[:, BONE_ID["wing2_" + side]] = t
            return w
        tube(skin, [root, mid, wrist], [6.2, 4.8, 3.9], "wing_" + side, BONE, sides=12, steps=8)
        tube(skin, [wrist, lead, tip], [3.6, 2.2, 0.35], "wing2_" + side, BONE, sides=10, steps=8)
        for end in (f1, f2):
            tube(skin, [wrist, (wrist + end) / 2 + (-3, s * 2, 0), end], [2.4, 1.4, 0.25], "wing2_" + side, BONE, sides=8, steps=8)
        tube(skin, [wrist, wrist + (5, -s * 1, 9), wrist + (10, -s * 2, 9)], [3.0, 1.8, 0.1], "wing2_" + side, HORN, sides=8, steps=5)
        fan(skin, wrist, scallop([tip, f1, f2, f3, low, root], 0.18, wrist), weights, WING, rings=14)
        fan(skin, wrist, [root, (root + mid) / 2, mid], weights, WING, rings=8)
    skin.done()

    occluder = union([body_f, head_f] + arm_fields, 1.0)
    return skin, occluder


# ------------------------------------------------------------------ unwrap and bake
def charts(V, T):
    """group neighbouring triangles that face much the same way, each flattened on its own"""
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
                if chart[j] < 0 and f[j][0] * sx + f[j][1] * sy + f[j][2] * sz > 0.55:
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
        u = np.cross(n, (0, 0, 1.0) if abs(n[2]) < 0.9 else (1.0, 0, 0))
        u /= np.linalg.norm(u)
        v = np.cross(n, u)
        uv = np.stack([V[T[tris]] @ u, V[T[tris]] @ v], 2) * boost[tris][:, None, None]
        uv -= uv.reshape(-1, 2).min(0)
        size = uv.reshape(-1, 2).max(0)
        boxes.append((tris, uv, size))

    pad = 3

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
    for _ in range(30):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if pack(mid) else (lo, mid)
    at = pack(lo)
    UV = np.zeros((len(T), 3, 2))
    for (tris, uv, _), o in zip(boxes, at):
        UV[tris] = uv * lo + o
    return UV, lo


def bake(skin, UV, occluder):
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
        l2 = 1 - l0 - l1
        # a little over the edges, so seams have colour
        m = 1.2 / max(math.sqrt(abs(d)), 1.0)
        keep = (l0 > -m) & (l1 > -m) & (l2 > -m)
        if not keep.any():
            continue
        px.append((Y[keep] - 0.5).astype(int) * TEX + (X[keep] - 0.5).astype(int))
        tri.append(np.full(keep.sum(), i))
        bary.append(np.stack([l0[keep], l1[keep], l2[keep]], 1))
    px, tri, bary = np.concatenate(px), np.concatenate(tri), np.concatenate(bary)
    inner = bary.min(1)
    order = np.argsort(inner, kind="stable")              # truly inside wins over spill
    px, tri, bary = px[order], tri[order], bary[order]
    bary = np.clip(bary, 0, 1)
    bary /= bary.sum(1, keepdims=True)

    image = np.zeros((TEX * TEX, 3))
    filled = np.zeros(TEX * TEX, bool)
    CHUNK = 200000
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
        for k in np.unique(kinds):
            m = kinds == k
            col[m] = paint(int(k), p[m], n[m], extra[m])
        # soft shadow where surfaces crowd together
        soft = np.isin(kinds, (BODY, FACE, JAW, SPIKE, SCARF, LEATHER, BONE))
        if soft.any():
            q, nq = p[soft], n[soft]
            occ = sum(np.clip(d - occluder(q + nq * d), 0, d) / d for d in (1.5, 4.0, 9.0)) / 3
            col[soft] *= (1 - 0.55 * np.clip(occ, 0, 1))[:, None]
        image[px[s]] = col
        filled[px[s]] = True
    image = image.reshape(TEX, TEX, 3)
    filled = filled.reshape(TEX, TEX)
    for _ in range(6):                                     # bleed outward so mip maps stay clean
        acc = np.zeros_like(image)
        num = np.zeros((TEX, TEX))
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            f = np.roll(filled, (dy, dx), (0, 1))
            acc += np.roll(image, (dy, dx), (0, 1)) * f[:, :, None]
            num += f
        grow = (~filled) & (num > 0)
        image[grow] = acc[grow] / num[grow][:, None]
        filled |= grow
    image[~filled] = TEAL
    return Image.fromarray(np.clip(image, 0, 255).astype(np.uint8), "RGB")


# ------------------------------------------------------------------ writing and compiling
def nodes():
    out = ["version 1", "nodes"]
    for i, (name, parent, _) in enumerate(BONES):
        out.append('%d "%s" %d' % (i, name, BONE_ID[parent] if parent else -1))
    out += ["end", "skeleton", "time 0"]
    joint = {n: np.array(j, float) for n, _, j in BONES}
    for i, (name, parent, j) in enumerate(BONES):
        rel = (joint[name] - (joint[parent] if parent else 0)) * SCALE
        out.append("%d %.4f %.4f %.4f 0 0 0" % (i, *rel))
    out.append("end")
    return out


def write_smd(path, V, N, W, T, UV, materials):
    """V, N, W per vertex; UV per triangle corner; materials per triangle"""
    out = nodes() + ["triangles"]
    V = V * SCALE
    links = []
    for w in W:
        ids = np.nonzero(w > 0.01)[0]
        ids = ids[np.argsort(-w[ids])][:3]
        tot = w[ids].sum()
        links.append("%d %d %s" % (ids[0], len(ids), " ".join("%d %.4f" % (i, w[i] / tot) for i in ids)))
    head = ["%.4f %.4f %.4f %.4f %.4f %.4f" % (*v, *n) for v, n in zip(V, N)]
    for t, uv, mat in zip(T.tolist(), UV, materials):
        out.append(mat)
        for k in range(3):
            i = t[k]
            bone, rest = links[i].split(" ", 1)
            out.append("%s %s %.5f %.5f %s" % (bone, head[i], uv[k][0], 1.0 - uv[k][1], rest))
    out.append("end")
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def vmt(name, shader, params):
    with open(os.path.join(MAT_OUT, name + ".vmt"), "w", newline="\n") as f:
        f.write('"%s"\n{\n' % shader)
        for k, v in params.items():
            f.write('\t"%s" "%s"\n' % (k, v))
        f.write("}\n")


def write_bones():
    """joints in the model's own units, parents before children, for autorun/sh_tbmg_juniper_rig.lua"""
    out = ["-- Written by tools/dragon/build.py: Juniper's joints. Do not edit by hand.", "if SERVER then AddCSLuaFile() end", "",
           "TBMG_JUNIPER_BONES = {"]
    for name, parent, j in BONES:
        out.append('    { "%s", "%s", %.2f, %.2f, %.2f },' % ((name, parent or "") + tuple(np.array(j, float) * SCALE)))
    out.append("}")
    mouth = (HEAD + (H(44, 0, 5.4) - HEAD) * HEAD_SCALE) * SCALE
    out.append("TBMG_JUNIPER_MOUTH_TIP = { %.2f, %.2f, %.2f }" % tuple(mouth))
    with open(os.path.join(REPO, "lua", "autorun", "sh_tbmg_juniper_bones.lua"), "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def main():
    for d in (WORK, MODEL_OUT, MAT_OUT):
        os.makedirs(d, exist_ok=True)
    skin, occluder = assemble()
    V, T = skin.v, skin.t
    kinds = skin.paint[T[:, 0]]
    print("vertices", len(V), "triangles", len(T))

    boost = np.ones(len(T))
    boost[np.isin(kinds, (FACE, JAW, TONGUE))] = 1.9          # the face gets the sharpest paint
    boost[np.isin(kinds, (EYEBALL, LID, LASH))] = 3.2
    boost[np.isin(kinds, (WING,))] = 0.7
    UV, density = unwrap(V, T, boost)
    print("texels per unit %.1f" % density)
    image = bake(skin, UV, occluder)
    image.save(os.path.join(WORK, "juniper.png"))
    UV = UV / TEX

    material = np.full(len(T), "juniper", dtype=object)
    material[np.isin(kinds, (EYEBALL,))] = "juniper_eye"

    # her head a touch bigger (painted at design size first)
    on_head = skin.w[:, [BONE_ID[b] for b in HEAD_BONES]].sum(1) > 0.5
    V = V.copy()
    V[on_head] = HEAD + (V[on_head] - HEAD) * HEAD_SCALE

    write_vtf(os.path.join(MAT_OUT, "juniper.vtf"), image.convert("RGBA"), compress=True)
    write_vtf(os.path.join(MAT_OUT, "flat_normal.vtf"), Image.new("RGBA", (8, 8), (128, 128, 255, 90)), compress=False)
    write_vtf(os.path.join(MAT_OUT, "outline.vtf"), Image.new("RGBA", (8, 8), (16, 30, 36, 255)), compress=False)
    base = {"$basetexture": MODEL_REL.replace("models/", "models/") + "/juniper", "$bumpmap": MODEL_REL + "/flat_normal", "$halflambert": 1, "$phong": 1}
    vmt("juniper", "VertexLitGeneric", dict(base, **{"$phongexponent": 12, "$phongboost": 0.55, "$phongfresnelranges": "[0.3 0.7 1]",
                                                      "$rimlight": 1, "$rimlightexponent": 4, "$rimlightboost": 0.3}))
    vmt("juniper_eye", "VertexLitGeneric", dict(base, **{"$phongexponent": 80, "$phongboost": 3.0, "$phongfresnelranges": "[0.6 0.8 1]",
                                                          "$selfillum": 0}))
    vmt("juniper_outline", "UnlitGeneric", {"$basetexture": MODEL_REL + "/outline", "$model": 1})

    write_smd(os.path.join(WORK, "body.smd"), V, skin.n, skin.w, T, UV, material)

    # the ink line round her: a slightly larger shell, inside out
    shell = ~np.isin(kinds, (TOOTH, TONGUE, EYEBALL, LASH, LID, WING, FIN))
    OT = T[shell][:, ::-1]
    grow = np.where(np.isin(skin.paint, (FACE, JAW, CLAW)), 0.42, 0.72)
    OV = V + skin.n * grow[:, None]
    used = np.unique(OT)
    remap = np.full(len(V), -1)
    remap[used] = np.arange(len(used))
    mouth = np.zeros(len(V), bool)
    q = skin.v - HEAD
    mouth[(np.isin(skin.paint, (FACE, JAW))) & (q[:, 0] > 7) & (np.abs(q[:, 1]) < 8) & (q[:, 2] > 1.5) & (q[:, 2] < 8.5)] = True
    keep = ~mouth[OT].any(1)                                   # no ink inside her mouth
    OT = remap[OT[keep]]
    write_smd(os.path.join(WORK, "outline.smd"), OV[used], -skin.n[used], skin.w[used], OT, np.zeros((len(OT), 3, 2)),
              ["juniper_outline"] * len(OT))

    with open(os.path.join(WORK, "ref.smd"), "w", newline="\n") as f:
        f.write("\n".join(nodes()) + "\n")
    lo, hi = (V.min(0) - 20) * SCALE, (V.max(0) + 20) * SCALE
    qc = ['$modelname "tbmg/dragon/juniper.mdl"', '$cdmaterials "%s/"' % MODEL_REL, '$surfaceprop "flesh"',
          '$body "body" "body.smd"', '$body "outline" "outline.smd"',
          "$bbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi), "$cbox %.0f %.0f %.0f %.0f %.0f %.0f" % (*lo, *hi),
          "$illumposition 0 0 %.0f" % (90 * SCALE), '$sequence "idle" "ref.smd" fps 1']
    with open(os.path.join(WORK, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")
    r = subprocess.run([STUDIOMDL, "-game", GAME, "-nop4", os.path.join(WORK, "model.qc")], capture_output=True, text=True, cwd=WORK)
    built = os.path.join(GAME, *MODEL_REL.split("/"))
    if r.returncode != 0 or not os.path.isfile(os.path.join(built, "juniper.mdl")):
        print(r.stdout[-4000:], r.stderr[-1000:])
        raise SystemExit("studiomdl failed")
    for line in r.stdout.splitlines():
        if "WARNING" in line.upper() and "material" not in line.lower():
            print("   ", line.strip())
    for ext in (".mdl", ".vvd", ".dx90.vtx"):
        shutil.copyfile(os.path.join(built, "juniper" + ext), os.path.join(MODEL_OUT, "juniper" + ext))
    shutil.rmtree(built)                                       # a copy left in the game folder would override the addon's
    np.savez_compressed(os.path.join(WORK, "preview.npz"), V=V, N=skin.n, W=skin.w, T=T, UV=UV, OV=OV, OT=T[shell][:, ::-1][keep], kinds=kinds)
    write_bones()
    print("built", os.path.join(MODEL_OUT, "juniper.mdl"))


if __name__ == "__main__":
    main()
