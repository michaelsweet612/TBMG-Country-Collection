"""Paint firefighter turnout gear onto the rebels' own clothing texture.

Every group03 citizen wears one "citizen_sheet". This finds, for each pixel of that
sheet, the spot on the body it covers, and paints coat, trousers, reflective bands,
pockets, reinforcements, boots and gloves there. The folds of the original clothing
are kept. Run:  python turnout.py [preview.png]
"""
import os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import hl2mdl

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
from build import write_vtf

OUT = os.path.join(HERE, "..", "..", "materials", "models", "tbmg", "people")
MODELS = {"male": ["male_02", "male_04", "male_06", "male_08", "male_09"], "female": ["female_02", "female_04"]}
SIZE = 1024

TAN, TAN_DARK, FLAP = (178, 142, 86), (132, 102, 60), (160, 126, 75)
LIME, SILVER = (206, 232, 48), (214, 220, 226)
PATCH, BOOT, SOLE = (62, 48, 34), (26, 24, 24), (14, 13, 13)
GLOVE, GLOVE_DARK, HOOD, METAL = (66, 46, 30), (38, 28, 20), (30, 34, 46), (168, 172, 178)


def load(name):
    m = hl2mdl.Model(f"models/humans/group03/{name}")
    bind = {}
    for n, mat in m.bones:
        bind[n.replace("ValveBiped.", "")] = -mat[:, :3].T @ mat[:, 3]
    return m, bind


def bone_names(m):
    return [n.replace("ValveBiped.", "") for n, _ in m.bones]


def segment(p, a, b):
    """t along a->b and the distance in units from a, for points p."""
    d = b - a
    length = np.linalg.norm(d)
    t = (p - a) @ d / length ** 2
    return t, t * length, length


def band(col, mask, along, lo, hi):
    """A triple-trim reflective band: lime, silver, lime."""
    inside = mask & (along >= lo) & (along < hi)
    col[inside] = LIME
    mid, half = (lo + hi) / 2, (hi - lo) * 0.18
    col[inside & (np.abs(along - mid) < half)] = SILVER
    edge = mask & (((along >= lo - 0.25) & (along < lo)) | ((along >= hi) & (along < hi + 0.25)))
    col[edge] = TAN_DARK


def paint(part, P, J):
    """Colour for every point P (n,3) of one body part. The person faces -Y, +X is their left, Z is up."""
    n = len(P)
    col = np.empty((n, 3))
    col[:] = TAN
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    side = "L" if part.endswith("_L") else "R"
    kind = part.split("_")[0]

    if kind == "torso":
        mid = J["Bip01_Spine2"][1]
        front, back = y < mid, y >= mid
        hip = J["Bip01_Pelvis"][2]
        shoulder = J["Bip01_L_UpperArm"][2]
        hem = hip - 3.0
        col[z < hem] = TAN
        col[(z >= hem - 0.6) & (z < hem)] = TAN_DARK                       # shadow under the coat tail
        band(col, z >= hem, z, hem + 0.6, hem + 3.4)                   # round the hem
        chest = shoulder - 7.0
        band(col, z >= hem, z, chest - 1.5, chest + 1.5)               # round the chest
        for s in (-1, 1):                                              # two up the back
            strip = back & (z > hem + 3.4) & (z < chest - 1.5) & (np.abs(x - s * 3.6) < 0.8)
            col[strip] = LIME
        flap = front & (z >= hem) & (np.abs(x) < 1.4) & (z < shoulder + 1)
        col[flap] = FLAP
        col[front & (z >= hem) & (np.abs(np.abs(x) - 1.4) < 0.18) & (z < shoulder + 1)] = TAN_DARK
        for k in range(5):                                             # snap hooks down the storm flap
            zz = hem + 5.0 + k * 3.6
            col[front & (np.abs(x) < 0.9) & (np.abs(z - zz) < 0.45)] = METAL
        for s in (-1, 1):                                              # bellows pockets with flaps
            inx = front & (np.abs(x - s * 4.6) < 2.2)
            col[inx & (z > hem + 3.8) & (z < hem + 8.4)] = FLAP
            col[inx & (z > hem + 7.2) & (z < hem + 8.4)] = TAN_DARK
            col[front & (np.abs(np.abs(x - s * 4.6) - 2.2) < 0.2) & (z > hem + 3.8) & (z < hem + 8.4)] = TAN_DARK
        col[z > shoulder + 1.6] = TAN_DARK                             # stand-up collar

    elif kind == "neck":
        col[:] = HOOD

    elif kind == "arm":
        a, e, w = J[f"Bip01_{side}_UpperArm"], J[f"Bip01_{side}_Forearm"], J[f"Bip01_{side}_Hand"]
        ta, da, la = segment(P, a, e)
        tf, df, lf = segment(P, e, w)
        lower = ta > 1.0
        near = np.where(lower, df, da - la)                            # units past the elbow
        col[(np.abs(near) < 2.6) & (y > e[1] - 0.2)] = PATCH           # elbow reinforcement
        band(col, lower, df, lf - 4.6, lf - 2.0)                       # cuff
        col[lower & (df > lf - 0.9)] = PATCH

    elif kind == "hand":
        col[:] = GLOVE
        w = J[f"Bip01_{side}_Hand"]
        col[np.linalg.norm(P - w, axis=1) < 1.4] = GLOVE_DARK

    elif kind in ("leg", "foot"):
        knee = J[f"Bip01_{side}_Calf"]
        col[(np.abs(z - knee[2]) < 3.0) & (y < knee[1])] = PATCH       # knee reinforcement
        thigh = J[f"Bip01_{side}_Thigh"]
        out = (x - thigh[0]) * (1 if side == "L" else -1) > 1.2
        pz = (z > knee[2] + 4.5) & (z < knee[2] + 11.5) & out
        col[pz] = FLAP
        col[pz & (z > knee[2] + 10.0)] = TAN_DARK
        band(col, z > 0, z, 12.6, 15.6)                                # above the boots
        col[z < 11.0] = BOOT
        col[(z >= 10.4) & (z < 11.0)] = TAN_DARK
        col[z < 1.3] = SOLE
    return col


def part_of(bone):
    side = "_L" if "_L_" in bone else "_R"
    for key, kind in (("Finger", "hand"), ("Hand", "hand"), ("Forearm", "arm"), ("Wrist", "arm"), ("Ulna", "arm"),
                      ("Elbow", "arm"), ("UpperArm", "arm"), ("Bicep", "arm"), ("Thigh", "leg"), ("Calf", "leg"),
                      ("Knee", "leg"), ("Foot", "foot"), ("Toe", "foot")):
        if key in bone:
            return kind + side
    if "Neck" in bone or "Head" in bone:
        return "neck_L"
    return "torso_L"


def raster(uv):
    """Pixels inside one UV triangle and their barycentric weights (wrapping like the texture does)."""
    uv = uv - np.floor(uv.mean(0))
    pts = uv * SIZE
    lo, hi = np.floor(pts.min(0) - 1).astype(int), np.ceil(pts.max(0) + 1).astype(int)
    xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
    q = np.stack([xs.ravel() + 0.5, ys.ravel() + 0.5], 1)
    a, b, c = pts
    den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(den) < 1e-9:
        return None
    w0 = ((b[1] - c[1]) * (q[:, 0] - c[0]) + (c[0] - b[0]) * (q[:, 1] - c[1])) / den
    w1 = ((c[1] - a[1]) * (q[:, 0] - c[0]) + (a[0] - c[0]) * (q[:, 1] - c[1])) / den
    w = np.stack([w0, w1, 1 - w0 - w1], 1)
    keep = w.min(1) > -0.02
    return q[keep].astype(int) % SIZE, w[keep]


def original(sex):
    """The clothing texture as the game has it, as a luminance picture (for the folds)."""
    b = hl2mdl.read(f"materials/models/humans/{sex}/group03/citizen_sheet.vtf")
    w, h = struct.unpack_from("<HH", b, 16)
    fmt = struct.unpack_from("<i", b, 52)[0]
    assert fmt in (13, 15), fmt                                        # DXT1 / DXT5
    size = max(1, w // 4) * max(1, h // 4) * (8 if fmt == 13 else 16)
    data = b[len(b) - size:]                                           # the biggest mip is stored last
    dds = bytearray(128)
    dds[:4] = b"DDS "
    struct.pack_into("<IIIII", dds, 4, 124, 0x1007, h, w, size)
    struct.pack_into("<II4s", dds, 76, 32, 4, b"DXT1" if fmt == 13 else b"DXT5")
    import io
    return Image.open(io.BytesIO(bytes(dds) + data)).convert("L").resize((SIZE, SIZE), Image.LANCZOS)


def bake(sex):
    lum = original(sex)
    soft = np.asarray(lum.filter(ImageFilter.GaussianBlur(9)), float)
    detail = np.clip((np.asarray(lum, float) + 14) / (soft + 14), 0.72, 1.22)
    img = np.zeros((SIZE, SIZE, 3))
    done = np.zeros((SIZE, SIZE), bool)
    for name in reversed(MODELS[sex]):                                 # the first one listed has the last word
        m, J = load(name)
        names = bone_names(m)
        sheet = m.materials.index("citizen_sheet")
        for tri, mat in zip(m.tris, m.tri_mat):
            if mat != sheet:
                continue
            got = raster(m.uv[tri])
            if got is None:
                continue
            q, w = got
            parts = [part_of(names[m.bone[i]]) for i in tri]
            part = max(set(parts), key=parts.count)
            P = w @ m.pos[tri]
            img[q[:, 1], q[:, 0]] = paint(part, P, J)
            done[q[:, 1], q[:, 0]] = True
    for _ in range(6):                                                 # bleed past the seams
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            take = ~done & np.roll(done, (dy, dx), (0, 1))
            img[take] = np.roll(img, (dy, dx), (0, 1))[take]
            done |= take
    img[~done] = TAN
    return Image.fromarray(np.clip(img * detail[..., None], 0, 255).astype(np.uint8), "RGB")


def preview(sheets, path):
    """Front, side and back of the painted people (reference pose)."""
    W, H = 420, 640
    out = Image.new("RGB", (W * 3, H * len(sheets)), (120, 136, 150))
    for row, (name, tex) in enumerate(sheets):
        m, _ = load(name)
        T = np.asarray(tex, float)
        sheet = m.materials.index("citizen_sheet")
        for col, az in enumerate((0, 90, 180)):
            c, s = np.cos(np.radians(az)), np.sin(np.radians(az))
            P = m.pos @ np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]]).T        # camera looks along +Y
            im = out.crop((col * W, row * H, (col + 1) * W, (row + 1) * H))
            d = ImageDraw.Draw(im)
            order = np.argsort(-P[m.tris][:, :, 1].mean(1))
            for i in order:
                tri = m.tris[i]
                a, b, cc = P[tri]
                nrm = np.cross(b - a, cc - a)
                nrm /= max(np.linalg.norm(nrm), 1e-9)
                light = 0.55 + 0.45 * abs(nrm @ np.array((0.3, -0.8, 0.5)))
                if m.tri_mat[i] == sheet:
                    u = m.uv[tri].mean(0) % 1
                    base = T[int(u[1] * (SIZE - 1)), int(u[0] * (SIZE - 1))]
                else:
                    base = np.array((196, 150, 120))
                pts = [(W / 2 + p[0] * 8.4, H - 20 - p[2] * 8.4) for p in (a, b, cc)]
                d.polygon(pts, fill=tuple(int(v) for v in np.clip(base * light, 0, 255)))
            out.paste(im, (col * W, row * H))
    out.save(path)


def main():
    os.makedirs(OUT, exist_ok=True)
    sheets = []
    for sex in MODELS:
        tex = bake(sex)
        write_vtf(os.path.join(OUT, f"turnout_{sex}.vtf"), tex)
        with open(os.path.join(OUT, f"turnout_{sex}.vmt"), "w", newline="\n") as f:
            f.write('"VertexLitGeneric"\n{\n\t"$basetexture" "models/tbmg/people/turnout_%s"\n\t"$halflambert" "1"\n}\n' % sex)
        sheets.append((MODELS[sex][0], tex))
        print("painted", sex)
    if len(sys.argv) > 1:
        preview(sheets, sys.argv[1])


if __name__ == "__main__":
    main()
