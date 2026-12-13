"""Paint the armored truck guards' uniforms onto the citizens' clothing texture, one per company.

Company shirt and trousers, black body armor with SECURITY on the back, badge, name strip, shoulder
patches, duty belt, gloves and boots, all painted so nothing sticks out or floats. The NPC models and
the seated player models share the same texture layout, so one picture does for both.
Run:  python guard.py [preview.png]
"""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw
import turnout as T

sys.path.insert(0, os.path.join(T.HERE, "..", "vehicles"))
from meshlib import text_image
from armored import COMPANIES

UNIFORMS = {   # shirt, trousers, accent (patches and trouser stripe), badge
    "tbmg": ((48, 90, 62), (38, 40, 42), (214, 172, 56), (224, 186, 74)),
    "blinks": ((44, 66, 120), (26, 34, 60), (206, 40, 42), (206, 212, 220)),
    "lumis": ((172, 184, 198), (28, 38, 66), (28, 158, 138), (206, 212, 220)),
}
VEST, WEB, BLACK, LEATHER = (34, 36, 41), (58, 61, 68), (18, 18, 20), (27, 25, 24)
WHITE, METAL = (236, 238, 242), (176, 180, 188)


def lettering(text):
    """A yes/no picture of some words, for stamping onto the body."""
    return np.asarray(text_image([text], (255, 255, 255), "black", size=120))[:, :, 3] > 110


def stamp(col, where, x, z, mask, x0, x1, z0, z1, colour, from_behind):
    u = ((x1 - x) if from_behind else (x - x0)) / (x1 - x0)
    v = (z1 - z) / (z1 - z0)
    inside = where & (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    h, w = mask.shape
    hit = inside.copy()
    hit[inside] = mask[(v[inside] * h).astype(int), (u[inside] * w).astype(int)]
    col[hit] = colour


def paint(part, P, J, company):
    """Colour for every point P (n,3). The person faces -Y, +X is their left, Z is up."""
    shirt, pants, accent, badge = (np.array(c, float) for c in UNIFORMS[company])
    col = np.empty((len(P), 3))
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    side = "L" if part.endswith("_L") else "R"
    out = 1 if side == "L" else -1
    kind = part.split("_")[0]
    hip = J["Bip01_Pelvis"][2]
    shoulder = J["Bip01_L_UpperArm"][2]

    if kind == "torso":
        mid = J["Bip01_Spine2"][1]
        front = y < mid
        col[:] = shirt
        col[front & (np.abs(x) < 0.22)] = shirt * 0.62                         # button placket
        for k in range(8):
            col[front & (np.abs(x) < 0.22) & (np.abs(z - (hip + 4 + k * 2.6)) < 0.25)] = WHITE
        col[z > shoulder + 1.5] = shirt * 0.72                                 # collar
        col[z < hip + 0.6] = pants
        # body armor: front and back plates with straps over the shoulders
        low, top = hip + 3.6, shoulder - 1.4
        plates = (z >= low) & (z < top) & (np.abs(x) < 6.4)
        straps = (z >= top) & (z < shoulder + 1.4) & (np.abs(np.abs(x) - 3.9) < 1.3)
        vest = plates | straps
        col[vest] = VEST
        col[(plates & (np.abs(z - low) < 0.3)) | (plates & (np.abs(np.abs(x) - 6.4) < 0.3))] = WEB
        col[plates & front & (z < low + 4.6) & (np.abs((z - low) % 1.5 - 0.75) < 0.16)] = WEB   # webbing rows
        for k in (-1, 0, 1):                                                   # magazine pouches
            pouch = front & (np.abs(x - k * 2.7) < 1.15) & (z >= low + 0.5) & (z < low + 4.4)
            col[pouch] = BLACK
            col[pouch & (z > low + 3.3)] = WEB
        # badge over the heart, a name strip opposite
        bz = shoulder - 4.4
        shield = front & (np.abs(x - 3.4) < 1.35 * np.clip((z - bz + 1.9) / 1.9, 0, 1)) & (z < bz + 1.5)
        col[shield] = badge
        col[front & (np.hypot(x - 3.4, z - bz) < 0.5)] = accent
        strip = front & (np.abs(x + 3.4) < 1.9) & (np.abs(z - bz) < 0.75)
        col[strip] = accent
        col[front & (np.abs(x + 3.4) < 1.4) & (np.abs(z - bz) < 0.18)] = WHITE
        name = COMPANIES[company]["name"].replace(" BANK", "")
        stamp(col, ~front & vest, x, z, lettering("SECURITY"), -5.8, 5.8, shoulder - 6.6, shoulder - 3.9, WHITE, True)
        stamp(col, ~front & vest, x, z, lettering(name), -4.2, 4.2, shoulder - 9.4, shoulder - 7.4, accent, True)
        # duty belt: buckle, holster on the right hip, pouches
        belt = (z >= hip + 0.6) & (z < hip + 3.0)
        col[belt] = LEATHER
        col[front & belt & (np.abs(x) < 1.1) & (np.abs(z - (hip + 1.8)) < 0.8)] = METAL
        col[(x < -4.4) & (z >= hip - 2.4) & (z < hip + 3.4)] = BLACK
        for c in (3.4, 5.6):
            col[front & (np.abs(x - c) < 0.95) & (z >= hip + 0.2) & (z < hip + 3.4)] = BLACK
            col[front & (np.abs(x - c) < 0.95) & (np.abs(z - (hip + 2.4)) < 0.18)] = WEB

    elif kind == "neck":
        col[:] = shirt * 0.72

    elif kind == "arm":
        a, e, w = J[f"Bip01_{side}_UpperArm"], J[f"Bip01_{side}_Forearm"], J[f"Bip01_{side}_Hand"]
        ta, da, la = T.segment(P, a, e)
        tf, df, lf = T.segment(P, e, w)
        col[:] = shirt
        axis = a[0] + (e[0] - a[0]) * np.clip(ta, 0, 1)
        outer = (x - axis) * out > 0.4
        patch = outer & (ta > 0.16) & (ta < 0.52) & (np.abs(y - a[1]) < 1.9)
        col[patch] = WHITE
        col[patch & (ta > 0.19) & (ta < 0.49) & (np.abs(y - a[1]) < 1.55)] = accent
        col[(ta > 1.0) & (df > lf - 1.6)] = shirt * 0.68                        # cuff

    elif kind == "hand":
        col[:] = LEATHER

    else:                                                                      # legs and feet
        thigh, knee = J[f"Bip01_{side}_Thigh"], J[f"Bip01_{side}_Calf"]
        col[:] = pants
        centre = np.where(z > knee[2], thigh[0], knee[0])
        col[((x - centre) * out > 2.3) & (np.abs(y - knee[1]) < 0.75)] = accent     # trouser stripe
        col[(x * out > 3.0) & (x < 0) & (z > thigh[2] - 5.0)] = BLACK               # holster strapped down
        col[z < 10.0] = BLACK
        col[(z >= 9.4) & (z < 10.0)] = LEATHER
        col[z < 1.3] = (10, 10, 10)
    return col


def bake(sex, company):
    T.paint = lambda part, P, J: paint(part, P, J, company)
    T.TAN = UNIFORMS[company][1]                                               # fills anything no model covers
    return T.bake(sex)


def main():
    os.makedirs(T.OUT, exist_ok=True)
    sheets = []
    for company in UNIFORMS:
        for sex in T.MODELS:
            tex = bake(sex, company)
            name = f"guard_{company}_{sex}"
            T.write_vtf(os.path.join(T.OUT, name + ".vtf"), tex)
            with open(os.path.join(T.OUT, name + ".vmt"), "w", newline="\n") as f:
                f.write('"VertexLitGeneric"\n{\n\t"$basetexture" "models/tbmg/people/%s"\n\t"$halflambert" "1"\n}\n' % name)
            sheets.append((T.MODELS[sex][0], tex))
            print("painted", name)
    if len(sys.argv) > 1:
        T.preview(sheets, sys.argv[1])


if __name__ == "__main__":
    main()
