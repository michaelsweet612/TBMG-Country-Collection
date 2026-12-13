"""Paint the detective's gear onto ordinary civilians' own clothes.

The clothes stay exactly as the game has them. On top go a plain bulletproof vest (no words), a duty
belt, a holstered pistol on the right hip and a gold badge clipped to the belt beside it. Painted, so
nothing sticks out or floats. The NPC and the seated player model share the layout.
Run:  python detective.py [preview.png]
"""
import io
import os
import struct
import sys
import numpy as np
from PIL import Image, ImageFilter
import hl2mdl
import turnout as T

MODELS = ["male_02", "male_04", "male_07", "female_02"]

VEST, WEB = (32, 34, 39), (60, 63, 70)
BLACK, LEATHER = (16, 16, 18), (30, 26, 24)
METAL, GRIP = (176, 180, 188), (104, 108, 118)
HOLSTER, STITCH = (104, 66, 38), (176, 132, 86)
GOLD, GOLD_DARK = (232, 188, 66), (150, 112, 34)


def load(name):
    m = hl2mdl.Model(f"models/humans/group01/{name}")
    bind = {}
    for n, mat in m.bones:
        bind[n.replace("ValveBiped.", "")] = -mat[:, :3].T @ mat[:, 3]
    return m, bind


def original(sex):
    """The civilians' clothing texture as the game has it, in colour."""
    b = hl2mdl.read(f"materials/models/humans/{sex}/group01/citizen_sheet.vtf")
    w, h = struct.unpack_from("<HH", b, 16)
    fmt = struct.unpack_from("<i", b, 52)[0]
    assert fmt in (13, 15), fmt
    size = max(1, w // 4) * max(1, h // 4) * (8 if fmt == 13 else 16)
    dds = bytearray(128)
    dds[:4] = b"DDS "
    struct.pack_into("<IIIII", dds, 4, 124, 0x1007, h, w, size)
    struct.pack_into("<II4s", dds, 76, 32, 4, b"DXT1" if fmt == 13 else b"DXT5")
    img = Image.open(io.BytesIO(bytes(dds) + b[len(b) - size:])).convert("RGB")
    return img.resize((T.SIZE, T.SIZE), Image.LANCZOS)


def paint(part, P, J):
    """(colour, painted) for every point P (n,3). The person faces -Y, +X is their left, Z is up."""
    col = np.zeros((len(P), 3))
    on = np.zeros(len(P), bool)
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    kind = part.split("_")[0]
    if kind not in ("torso", "leg"):
        return col, on

    def put(where, colour):
        col[where] = colour
        on[where] = True

    hip = J["Bip01_Pelvis"][2]
    shoulder = J["Bip01_L_UpperArm"][2]
    front = y < J["Bip01_Spine2"][1]

    if kind == "torso":
        low, top = hip + 3.6, shoulder - 1.4
        plates = (z >= low) & (z < top) & (np.abs(x) < 6.2)
        straps = (z >= top) & (z < shoulder + 1.4) & (np.abs(np.abs(x) - 3.8) < 1.2)
        vest = plates | straps
        put(vest, VEST)
        put((plates & (np.abs(z - low) < 0.35)) | (plates & (np.abs(np.abs(x) - 6.2) < 0.35)), WEB)
        put(plates & (np.abs(z - (top - 0.2)) < 0.3), WEB)
        put(plates & front & (z < low + 4.4) & (np.abs((z - low) % 1.5 - 0.75) < 0.16), WEB)    # webbing
        for k in (-1, 0, 1):                                                                    # pouches
            pouch = front & (np.abs(x - k * 2.6) < 1.1) & (z >= low + 0.5) & (z < low + 4.0)
            put(pouch, BLACK)
            put(pouch & (z > low + 2.9), WEB)
        put(straps & (np.abs(z - (shoulder - 0.6)) < 0.35), WEB)                                # buckles

    # duty belt, buckle and a pouch on the left
    belt = (z >= hip + 0.6) & (z < hip + 3.0)
    put(belt, LEATHER)
    put(front & belt & (np.abs(x) < 1.1) & (np.abs(z - (hip + 1.8)) < 0.8), METAL)
    put(front & (np.abs(x - 4.2) < 1.0) & (z >= hip + 0.2) & (z < hip + 3.4), BLACK)

    # holstered pistol on the right hip: brown leather holster, the grip standing up out of it
    side = x < -4.6
    depth = z - (hip - 3.4)                                     # up from the bottom of the holster
    wide = 1.3 + depth * 0.22
    holster = side & (depth >= 0) & (z < hip + 2.6) & (np.abs(y) < wide)
    put(holster, HOLSTER)
    put(holster & (np.abs(np.abs(y) - wide + 0.35) < 0.18), STITCH)
    up = z - (hip + 2.6)
    grip = side & (up >= 0) & (up < 2.6) & (y > -0.4 + up * 0.55) & (y < 1.9 + up * 0.55)
    put(grip, GRIP)
    put(grip & (np.abs(np.abs(y - up * 0.55 - 0.75) - 0.55) < 0.14), BLACK)       # grip texture
    put(side & (up >= -0.5) & (up < 0) & (np.abs(y) < wide), METAL)               # slide at the mouth
    put(side & (np.abs(z - (hip + 1.8)) < 0.3) & (np.abs(y) < wide), BLACK)       # belt loop strap

    # the badge, clipped to the belt beside the gun
    bx, bz = -3.0, hip + 1.5
    plate = front & (np.abs(x - bx) < 1.55) & (z >= bz - 2.1) & (z < bz + 1.8)
    put(plate, BLACK)                                                                          # leather backing
    tall = np.clip((z - bz + 1.9) / 1.9, 0, 1)
    shield = front & (np.abs(x - bx) < 1.25 * tall) & (z < bz + 1.5) & (z >= bz - 1.9)
    put(shield, GOLD)
    put(shield & (z > bz + 1.1), GOLD_DARK)
    put(front & (np.hypot(x - bx, z - bz) < 0.45), GOLD_DARK)
    return col, on


def bake(name):
    sex = "female" if name.startswith("female") else "male"
    base = original(sex)
    rgb = np.asarray(base, float)
    lum = base.convert("L")
    soft = np.asarray(lum.filter(ImageFilter.GaussianBlur(9)), float)
    detail = np.clip((np.asarray(lum, float) + 14) / (soft + 14), 0.8, 1.16)
    img = rgb.copy()
    m, J = load(name)
    names = T.bone_names(m)
    sheet = m.materials.index("citizen_sheet")
    for tri, mat in zip(m.tris, m.tri_mat):
        if mat != sheet:
            continue
        got = T.raster(m.uv[tri])
        if got is None:
            continue
        q, w = got
        parts = [T.part_of(names[m.bone[i]]) for i in tri]
        part = max(set(parts), key=parts.count)
        col, on = paint(part, w @ m.pos[tri], J)
        q = q[on]
        img[q[:, 1], q[:, 0]] = col[on] * detail[q[:, 1], q[:, 0]][:, None]
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


def main():
    os.makedirs(T.OUT, exist_ok=True)
    for name in MODELS:
        tex = bake(name)
        out = "detective_" + name
        T.write_vtf(os.path.join(T.OUT, out + ".vtf"), tex)
        with open(os.path.join(T.OUT, out + ".vmt"), "w", newline="\n") as f:
            f.write('"VertexLitGeneric"\n{\n\t"$basetexture" "models/tbmg/people/%s"\n\t"$halflambert" "1"\n}\n' % out)
        print("painted", out)


if __name__ == "__main__":
    main()
