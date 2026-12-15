"""Paint the $50 Grenade's label onto the grenade's own texture (world model and first-person model),
and draw its spawn-menu icon.

The label wraps around the grenade body: the front says TBMG COMPANY PRODUCT / $50 GRENADE /
THROW AND THEN RUN in red, the back has the warning. It is small print on a small object, on purpose.

Run:  python grenade50.py
"""
import io, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "people"))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
import hl2mdl
import turnout
from build import write_vtf

ROOT = os.path.join(HERE, "..", "..")
MAT = os.path.join(ROOT, "materials", "models", "tbmg", "grenade50")
ICON = os.path.join(ROOT, "materials", "entities", "weapon_tbmg_grenade50.png")
S = 512

BACK = ["WARNING: we are not responsible for",
        "anyone who gets injured with this",
        "product. Because you automatically",
        "agreed to the terms of service when",
        "it explodes. Enjoy your product.",
        "Before this one blows up, go to",
        "tbmgcompany.com to buy a new one.",
        "Only $536."]


def font(size):
    for name in ("arialbd.ttf", "Arial Bold.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def vtf_image(name):
    b = hl2mdl.read(name)
    w, h = struct.unpack_from("<HH", b, 16)
    assert struct.unpack_from("<i", b, 52)[0] == 15
    size = max(1, w // 4) * max(1, h // 4) * 16
    dds = bytearray(128)
    dds[:4] = b"DDS "
    struct.pack_into("<IIIII", dds, 4, 124, 0x1007, h, w, size)
    struct.pack_into("<II4s", dds, 76, 32, 4, b"DXT5")
    return Image.open(io.BytesIO(bytes(dds) + b[len(b) - size:])).convert("RGB")


def label():
    """the label as one flat strip: the left half is the front, the right half is the back (wraps once round)"""
    W, H = 1024, 512
    img = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, H], fill=(226, 222, 204))                      # paper
    d.rectangle([0, 0, W, 54], fill=(20, 20, 20))
    d.rectangle([0, H - 54, W, H], fill=(20, 20, 20))
    c = W // 4

    def centred(text, y, size, col, cx):
        f = font(size)
        w = d.textlength(text, font=f)
        d.text((cx - w / 2, y), text, font=f, fill=col)

    centred("TBMG COMPANY PRODUCT", 4, 34, (240, 240, 240), c)
    centred("$50", 90, 150, (200, 24, 20), c)
    centred("GRENADE", 245, 84, (200, 24, 20), c)
    centred("THROW AND THEN RUN", 360, 50, (214, 18, 18), c)
    centred("TBMG COMPANY", 4, 34, (240, 240, 240), 3 * c)
    y = 76
    for line in BACK:
        centred(line, y, 31, (30, 30, 30), 3 * c)
        y += 46
    return img


def paint_model(name, material, base_name, out_name):
    """Wrap the label around the part of the model that uses `material`, in the model's own texture space."""
    m = hl2mdl.Model(name)
    base = vtf_image(base_name)
    size = base.width
    turnout.SIZE = size
    lab = np.asarray(label(), float)
    img = np.asarray(base, float).copy()
    sel = m.tri_mat == m.materials.index(material)
    tris = m.tris[sel]
    pts = m.pos[np.unique(tris.ravel())]
    ctr = pts.mean(0)
    u, s, vt = np.linalg.svd(pts - ctr)
    axis = vt[0]                                                         # the long way of the body
    e1 = vt[1]
    e2 = np.cross(axis, e1)
    h = (pts - ctr) @ axis
    lo, hi = np.percentile(h, 12), np.percentile(h, 88)                  # the middle of the body only
    for tri in tris:
        got = turnout.raster(m.uv[tri])
        if got is None:
            continue
        q, w = got
        if not len(q):
            continue
        P = w @ m.pos[tri] - ctr
        z = P @ axis
        ang = np.arctan2(P @ e2, P @ e1)                                 # -pi..pi around the body
        a = (ang + np.pi) / (2 * np.pi)
        v = (z - lo) / (hi - lo)
        ok = (v >= 0) & (v <= 1)
        sx = np.clip((a * lab.shape[1]).astype(int), 0, lab.shape[1] - 1)
        sy = np.clip(((1 - v) * (lab.shape[0] - 1)).astype(int), 0, lab.shape[0] - 1)
        px = lab[sy, sx]
        cur = img[q[:, 1], q[:, 0]]
        shade = (cur.mean(axis=1) / max(1.0, cur.mean()))[:, None]
        img[q[ok, 1], q[ok, 0]] = np.clip(px[ok] * np.clip(shade[ok], 0.7, 1.2), 0, 255)
    out = Image.fromarray(img.astype(np.uint8), "RGB")
    write_vtf(os.path.join(MAT, out_name + ".vtf"), out)
    return out


def icon():
    img = Image.new("RGB", (S, S))
    px = img.load()
    for y in range(S):
        for x in range(S):
            d = ((x - S / 2) ** 2 + (y - S * 0.45) ** 2) ** 0.5 / (S * 0.7)
            v = int(max(0, 1 - d) * 70 + 34)
            px[x, y] = (v, v + 2, v + 6)
    d = ImageDraw.Draw(img)
    cx = S // 2
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([cx - 110, 440, cx + 110, 470], fill=(0, 0, 0, 150))
    sh = sh.filter(ImageFilter.GaussianBlur(8))
    img.paste(sh, (0, 0), sh)
    d = ImageDraw.Draw(img)
    # the grenade: olive body, top cap, lever and ring
    d.rounded_rectangle([cx - 36, 40, cx + 36, 92], 10, fill=(64, 70, 52))
    d.rectangle([cx - 14, 92, cx + 14, 112], fill=(50, 54, 44))
    d.ellipse([cx - 120, 96, cx + 120, 450], fill=(84, 92, 66), outline=(48, 54, 40), width=3)
    d.ellipse([cx - 96, 112, cx - 30, 250], fill=(110, 120, 88))             # a highlight
    d.rectangle([cx + 20, 40, cx + 92, 58], fill=(150, 150, 150))            # lever
    d.arc([cx + 52, 22, cx + 112, 82], 0, 360, fill=(190, 190, 190), width=5)  # pin ring
    # the label on the front
    lab = Image.new("RGB", (200, 190), (226, 222, 204))
    ld = ImageDraw.Draw(lab)
    ld.rectangle([0, 0, 200, 22], fill=(20, 20, 20))
    ld.rectangle([0, 168, 200, 190], fill=(20, 20, 20))

    def cen(text, y, size, col):
        f = font(size)
        ld.text((100 - ld.textlength(text, font=f) / 2, y), text, font=f, fill=col)
    cen("TBMG COMPANY PRODUCT", 5, 13, (240, 240, 240))
    cen("$50", 26, 60, (200, 24, 20))
    cen("GRENADE", 92, 34, (200, 24, 20))
    cen("THROW AND THEN RUN", 144, 15, (214, 18, 18))
    mask = Image.new("L", (200, 190), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 199, 189], 18, fill=255)
    img.paste(lab, (cx - 100, 205), mask)
    d = ImageDraw.Draw(img)
    f = font(17)
    t = "back: warning, terms of service, only $536"
    d.text((cx - d.textlength(t, font=f) / 2, 470), t, font=f, fill=(190, 190, 190))
    return img


def fireworks_icon():
    img = Image.new("RGB", (S, S))
    px = img.load()
    for y in range(S):
        for x in range(S):
            d = ((x - S / 2) ** 2 + (y - S * 0.45) ** 2) ** 0.5 / (S * 0.7)
            v = int(max(0, 1 - d) * 70 + 34)
            px[x, y] = (v, v + 2, v + 6)
    d = ImageDraw.Draw(img)
    # a big burst behind it
    import math
    for cx, cy, r, col in ((150, 120, 110, (255, 80, 220)), (360, 150, 80, (80, 200, 255)), (270, 60, 60, (255, 210, 60))):
        for k in range(16):
            a = k * math.pi / 8
            d.line([(cx + math.cos(a) * r * 0.3, cy + math.sin(a) * r * 0.3), (cx + math.cos(a) * r, cy + math.sin(a) * r)], fill=col, width=5)
            d.ellipse([cx + math.cos(a) * r - 6, cy + math.sin(a) * r - 6, cx + math.cos(a) * r + 6, cy + math.sin(a) * r + 6], fill=col)
    # the launcher, pointing up and to the right
    L = Image.new("RGBA", (420, 130), (0, 0, 0, 0))
    ld = ImageDraw.Draw(L)
    ld.rounded_rectangle([10, 30, 400, 88], 18, fill=(72, 78, 64), outline=(40, 44, 36), width=3)    # tube
    ld.rounded_rectangle([360, 22, 414, 96], 10, fill=(150, 40, 40))                                    # muzzle
    ld.rectangle([120, 88, 170, 128], fill=(50, 54, 46))                                                # grip
    ld.rectangle([240, 8, 252, 30], fill=(30, 30, 30))                                                  # sight post
    ld.ellipse([226, -2, 266, 18], outline=(255, 90, 210), width=4)                                     # sight ring
    L = L.rotate(28, expand=True, resample=Image.BICUBIC)
    img.paste(L, (40, 250), L)
    return img


def vmt(path, base, extra=""):
    open(path, "w").write('"VertexLitGeneric"\n{\n\t"$baseTexture" "models/tbmg/grenade50/%s"\n\t"$model" 1\n%s}\n' % (base, extra))


def main():
    os.makedirs(MAT, exist_ok=True)
    w = paint_model("models/weapons/w_grenade", "w_grenadesheet", "materials/models/items/w_grenadesheet.vtf", "world")
    v = paint_model("models/weapons/c_grenade", "grenade body", "materials/models/weapons/v_grenade/grenade body.vtf", "view")
    vmt(os.path.join(MAT, "world.vmt"), "world", '\t"$selfillum" 1\n')
    vmt(os.path.join(MAT, "view.vmt"), "view", '\t"$halflambert" 1\n')
    os.makedirs(os.path.dirname(ICON), exist_ok=True)
    icon().save(ICON)
    fireworks_icon().save(os.path.join(os.path.dirname(ICON), 'weapon_tbmg_fireworks.png'))
    w.save(os.path.join(HERE, "world_preview.png"))
    v.save(os.path.join(HERE, "view_preview.png"))
    print("ok")


if __name__ == "__main__":
    main()
