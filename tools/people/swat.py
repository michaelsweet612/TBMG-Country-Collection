"""Paint the all-black SWAT uniform onto the metrocop's own texture, and make the MCPD shoulder patch.

The folds and straps of the original are kept (so it still reads as clothing), everything is
dyed black, with black gloves and laced boots. The patch is a separate picture because both
sleeves share one piece of the texture (painted on, one side would read backwards).

Run:  python swat.py [path to the patch artwork]
"""
import io, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import hl2mdl
import turnout

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
from build import write_vtf

OUT = os.path.join(HERE, "..", "..", "materials", "models", "tbmg", "people")
PATCH_OUT = os.path.join(HERE, "..", "..", "materials", "tbmg", "mcpd_patch.png")
SIZE = 2048

FABRIC = np.array((31, 32, 35), float)
GLOVE, KNUCKLE = (21, 21, 23), (40, 41, 45)
BOOT, SOLE, LACE = (20, 19, 19), (9, 9, 9), (48, 48, 52)


def original():
    b = hl2mdl.read("materials/models/police/metrocop_sheet.vtf")
    w, h = struct.unpack_from("<HH", b, 16)
    assert struct.unpack_from("<i", b, 52)[0] == 15                    # DXT5
    size = max(1, w // 4) * max(1, h // 4) * 16
    dds = bytearray(128)
    dds[:4] = b"DDS "
    struct.pack_into("<IIIII", dds, 4, 124, 0x1007, h, w, size)
    struct.pack_into("<II4s", dds, 76, 32, 4, b"DXT5")
    im = Image.open(io.BytesIO(bytes(dds) + b[len(b) - size:])).convert("RGB")
    return im.convert("L").resize((SIZE, SIZE), Image.LANCZOS)


def paint(kind, P, J, lum):
    """Colour for points P (n,3) of one body part; lum is the original brightness there."""
    n = len(P)
    col = np.empty((n, 3))
    col[:] = FABRIC
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    side = "L" if P[:, 0].mean() > 0 else "R"

    if kind == "neck":                                                  # the mask and hood: black, shapes kept
        col[:] = 1
        col *= (12 + lum * 0.24)[:, None] * np.array((1.0, 1.02, 1.08))
        return col
    if kind == "torso":
        hip = J["Bip01_Pelvis"][2]
        col[np.abs(z - (hip + 1.6)) < 1.1] = (17, 17, 19)               # duty belt
    elif kind == "hand":
        col[:] = GLOVE
        w = J[f"Bip01_{side}_Hand"]
        far = np.linalg.norm(P - w, axis=1)
        col[(far > 2.6) & (far < 3.8)] = KNUCKLE
    elif kind in ("leg", "foot"):
        knee, thigh = J[f"Bip01_{side}_Calf"], J[f"Bip01_{side}_Thigh"]
        out = (x - thigh[0]) * (1 if side == "L" else -1) > 1.0
        pocket = out & (z > knee[2] + 4.0) & (z < knee[2] + 11.0)       # cargo pockets
        col[pocket] = FABRIC * 1.12
        col[pocket & (z > knee[2] + 9.4)] = FABRIC * 0.72
        col[z < 14.6] = FABRIC * 0.8                                    # trouser bloused into the boot
        col[z < 13.6] = BOOT
        laces = (y < -1.0) & (z < 12.6) & (z > 4.0) & (np.abs(np.abs(x) - 4.0) < 1.1) & ((z % 1.5) < 0.45)
        col[laces] = LACE
        col[z < 1.5] = SOLE
    return col


def bake():
    lum = original()
    soft = np.asarray(lum.filter(ImageFilter.GaussianBlur(16)), float)
    sharp = np.asarray(lum, float)
    detail = np.clip((sharp + 22) / (soft + 22), 0.62, 1.55)
    m = hl2mdl.Model("models/police")
    J = {n.replace("ValveBiped.", ""): -mat[:, :3].T @ mat[:, 3] for n, mat in m.bones}
    names = [n.replace("ValveBiped.", "") for n, _ in m.bones]
    sheet = m.materials.index("metrocop_sheet")
    turnout.SIZE = SIZE
    img = np.zeros((SIZE, SIZE, 3))
    done = np.zeros((SIZE, SIZE), bool)
    head = np.zeros((SIZE, SIZE), bool)
    for tri, mat in zip(m.tris, m.tri_mat):
        if mat != sheet:
            continue
        got = turnout.raster(m.uv[tri])
        if got is None:
            continue
        q, w = got
        kinds = [turnout.part_of(names[m.bone[i]]).split("_")[0] for i in tri]
        kind = max(set(kinds), key=kinds.count)
        if not len(q):
            continue
        img[q[:, 1], q[:, 0]] = paint(kind, w @ m.pos[tri], J, sharp[q[:, 1], q[:, 0]])
        done[q[:, 1], q[:, 0]] = True
        head[q[:, 1], q[:, 0]] = kind == "neck"
    for _ in range(8):                                                 # bleed past the seams
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            take = ~done & np.roll(done, (dy, dx), (0, 1))
            img[take] = np.roll(img, (dy, dx), (0, 1))[take]
            done |= take
    img[~done] = FABRIC
    detail[head] = 1.0                                                  # the mask already has its shapes
    grain = np.random.default_rng(3).normal(1.0, 0.045, (SIZE, SIZE))   # woven cloth
    out = np.clip(img * (detail * grain)[..., None], 0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGB").resize((SIZE, SIZE // 2), Image.LANCZOS)


def patch(art):
    """The artwork with its off-white surround cut away."""
    im = Image.open(art).convert("RGB")
    mark = (255, 0, 255)
    work = im.copy()
    w, h = work.size
    for seed in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (0, h // 2), (w - 1, h // 2)):
        if work.getpixel(seed) != mark:
            ImageDraw.floodfill(work, seed, mark, thresh=42)
    out = np.asarray(work)
    alpha = Image.fromarray(np.where((out == mark).all(-1), 0, 255).astype(np.uint8))
    alpha = alpha.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.GaussianBlur(1.2))
    rgba = im.convert("RGBA")
    rgba.putalpha(alpha)
    rgba = rgba.crop(alpha.point(lambda a: 255 if a > 128 else 0).getbbox())
    rgba.resize((512, 512), Image.LANCZOS).save(PATCH_OUT)


def main():
    os.makedirs(OUT, exist_ok=True)
    write_vtf(os.path.join(OUT, "swat_police.vtf"), bake())
    with open(os.path.join(OUT, "swat_police.vmt"), "w", newline="\n") as f:
        f.write('"VertexLitGeneric"\n{\n\t"$basetexture" "models/tbmg/people/swat_police"\n'
                '\t"$bumpmap" "models/police/metrocop_sheet_normal"\n\t"$halflambert" "1"\n}\n')
    if len(sys.argv) > 1:
        patch(sys.argv[1])
    print("painted")


if __name__ == "__main__":
    main()
