"""Paint each gang's color onto the citizens' own clothing sheet.

Every group01 and group02 citizen wears a "citizen_sheet" with the same layout, hands
included. This finds which part of the body each pixel covers, dyes the jacket in the
gang's color and the trousers a darker shade of it, and leaves skin and shoes as they
are. The folds of the original clothing are kept.  Run:  python gang.py
"""
import io, os, struct, sys
import numpy as np
from PIL import Image, ImageFilter
import hl2mdl
import turnout

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
from build import write_vtf

OUT = os.path.join(HERE, "..", "..", "materials", "models", "tbmg", "people")
SIZE = turnout.SIZE

# jacket color; the trousers are the same color, darker
COLOURS = {"red": (136, 30, 34), "green": (42, 94, 54), "blue": (38, 68, 136)}
TROUSERS = 0.5

MODELS = {
    "male": [f"group01/male_{n:02d}" for n in range(1, 10)] + [f"group02/male_{n:02d}" for n in (2, 4, 6, 8)],
    "female": [f"group01/female_{n:02d}" for n in (1, 2, 3, 4, 6, 7)] + [f"group02/female_{n:02d}" for n in (1, 3, 6)],
}

JACKET, LEGS = 1, 2
# the sheet's layout (same for every model): the trousers' own panel, and the panel of bare hands
TROUSER_PANEL = (0.465, 1.0, 0.0, 0.445)                               # u0, u1, v0, v1
HAND_PANEL = (0.822, 1.0, 0.445, 1.0)


def original(sex):
    """The game's blue-denim sheet."""
    b = hl2mdl.read(f"materials/models/humans/{sex}/group01/citizen_sheet.vtf")
    w, h = struct.unpack_from("<HH", b, 16)
    fmt = struct.unpack_from("<i", b, 52)[0]
    assert fmt in (13, 15), fmt                                        # DXT1 / DXT5
    size = max(1, w // 4) * max(1, h // 4) * (8 if fmt == 13 else 16)
    dds = bytearray(128)
    dds[:4] = b"DDS "
    struct.pack_into("<IIIII", dds, 4, 124, 0x1007, h, w, size)
    struct.pack_into("<II4s", dds, 76, 32, 4, b"DXT1" if fmt == 13 else b"DXT5")
    return Image.open(io.BytesIO(bytes(dds) + b[len(b) - size:])).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)


def panel(u0, u1, v0, v1):
    out = np.zeros((SIZE, SIZE), bool)
    out[int(v0 * SIZE):int(v1 * SIZE), int(u0 * SIZE):int(u1 * SIZE)] = True
    return out


def regions(sex):
    """For every pixel of the sheet: jacket, trousers, or 0 for what stays as it is (skin, shoes)."""
    cloth = np.zeros((SIZE, SIZE), bool)
    used = np.zeros((SIZE, SIZE), bool)
    boots = np.zeros((SIZE, SIZE), bool)
    for name in MODELS[sex]:
        m = hl2mdl.Model("models/humans/" + name)
        names = turnout.bone_names(m)
        sheet = m.materials.index("citizen_sheet")
        for tri, mat in zip(m.tris, m.tri_mat):
            if mat != sheet:
                continue
            got = turnout.raster(m.uv[tri])
            if got is None:
                continue
            q = got[0]
            parts = [turnout.part_of(names[m.bone[i]]) for i in tri]
            kind = max(set(parts), key=parts.count).split("_")[0]
            cloth[q[:, 1], q[:, 0]] |= kind in ("torso", "arm", "leg")
            used[q[:, 1], q[:, 0]] = True
            boots[q[:, 1], q[:, 0]] |= kind == "foot"
    for _ in range(6):                                                 # bleed past the seams
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            take = ~used & np.roll(used, (dy, dx), (0, 1))
            cloth[take] = np.roll(cloth, (dy, dx), (0, 1))[take]
            boots[take] = np.roll(boots, (dy, dx), (0, 1))[take]
            used |= take
    rgb = np.asarray(original(sex), int)
    denim = rgb[..., 2] > rgb[..., 0] + 6                              # cuffs, hems and collar too
    boots &= ~panel(*TROUSER_PANEL)                                    # trouser ends stay cloth
    cloth = (cloth | (denim & used & ~boots)) & ~panel(*HAND_PANEL)
    what = np.zeros((SIZE, SIZE), np.uint8)
    what[cloth] = JACKET
    what[cloth & panel(*TROUSER_PANEL)] = LEGS
    return what


def bake(sex, what, rgb):
    base = original(sex)
    lum = base.convert("L")
    a = np.asarray(lum, float)
    soft = np.asarray(lum.filter(ImageFilter.GaussianBlur(9)), float)
    wide = np.asarray(lum.filter(ImageFilter.GaussianBlur(28)), float)
    detail = np.clip((a + 14) / (soft + 14), 0.62, 1.22)               # stitching and creases
    shade = np.clip((wide + 30) / (np.median(wide[what > 0]) + 30), 0.72, 1.12)   # the big folds
    img = np.asarray(base, float).copy()
    for part, depth in ((JACKET, 1.0), (LEGS, TROUSERS)):
        at = what == part
        img[at] = np.array(rgb, float) * depth * (detail * shade)[at][:, None]
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    for sex in MODELS:
        what = regions(sex)
        for colour, rgb in COLOURS.items():
            name = f"gang_{colour}_{sex}"
            write_vtf(os.path.join(OUT, name + ".vtf"), bake(sex, what, rgb))
            with open(os.path.join(OUT, name + ".vmt"), "w", newline="\n") as f:
                f.write('"VertexLitGeneric"\n{\n\t"$basetexture" "models/tbmg/people/%s"\n\t"$halflambert" "1"\n}\n' % name)
            print("painted", name)


if __name__ == "__main__":
    main()
