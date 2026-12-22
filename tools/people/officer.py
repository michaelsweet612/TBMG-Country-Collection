"""Bake the dark blue MCPD patrol uniform and vested rank/role variants onto the metrocop texture.

Generates clean sub-material variants under materials/models/tbmg/people/:
  - mcpd_police    : vestless dark blue uniform (MCPD_NoGear / Civil War / fallback)
  - mcpd_officer_1 : Rank 1 Officer / Area Guard — black MCPD vest, badge, sleeve patch, 1 gold chevron
  - mcpd_officer_2 : Rank 2 Corporal            — same + 2 gold chevrons
  - mcpd_officer_3 : Rank 3 Sergeant            — same + 3 gold chevrons
  - mcpd_parking   : Rank 8 Parking Officer     — blue & hi-vis yellow MCPD/PARKING vest, badge, sleeve patch

No chest name tag is baked or rendered on any variant.

When HL2 VPKs are available, the base navy uniform is rasterized straight from models/police;
otherwise the existing materials/models/tbmg/people/mcpd_police.vtf is decoded as the base sheet
so variants can be rebuilt identically on any machine.

Run:  python officer.py [--preview <dir>]
"""
import io
import os
import struct
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
import hl2mdl
import swat
from build import write_vtf

OUT = swat.OUT
BADGE_PATH = os.path.join(REPO, "materials", "tbmg", "mcpd_badge.png")
PATCH_PATH = os.path.join(REPO, "materials", "tbmg", "mcpd_patch.png")

NAVY = np.array((19, 27, 56), float)
swat.FABRIC = NAVY
swat.GLOVE, swat.KNUCKLE = (20, 20, 24), (38, 38, 44)
swat.BOOT, swat.SOLE, swat.LACE = (18, 18, 20), (8, 8, 9), (50, 50, 58)
_swat_paint = swat.paint

YELLOW = np.array((238, 196, 40), float)
TROUSER = np.array((20, 21, 25), float)
SHOE = 5.4                                                              # how high the black shoe comes
STRIPE = 0.55                                                           # width of the yellow stripe down each leg

# how wide the leg is (half width) at a few heights, and where its middle sits; measured off the model
LEG_Z = np.array((0.0, 6.0, 15.0, 18.0, 24.0, 34.0))
LEG_HALF = np.array((2.6, 2.2, 2.6, 3.3, 3.6, 3.9))
LEG_MID, LEG_Y = 4.05, -0.5

WHITE_INK = (242, 248, 255)
GOLD = (236, 192, 54)
GOLD_OUTLINE = (14, 16, 24)

VARIANTS = {
    "mcpd_officer_1": {
        "body": (22, 23, 28),
        "trim": (46, 49, 58),
        "strap": (34, 36, 44),
        "stripe": None,
        "front": "MCPD",
        "back": "MCPD",
        "chevrons": 1,
    },
    "mcpd_officer_2": {
        "body": (22, 23, 28),
        "trim": (46, 49, 58),
        "strap": (34, 36, 44),
        "stripe": None,
        "front": "MCPD",
        "back": "MCPD",
        "chevrons": 2,
    },
    "mcpd_officer_3": {
        "body": (22, 23, 28),
        "trim": (46, 49, 58),
        "strap": (34, 36, 44),
        "stripe": None,
        "front": "MCPD",
        "back": "MCPD",
        "chevrons": 3,
    },
    "mcpd_parking": {
        "body": (24, 48, 112),
        "trim": (44, 72, 146),
        "strap": (40, 66, 134),
        "stripe": (232, 236, 58),
        "front": "MCPD",
        "back": "PARKING",
        "chevrons": 0,
    },
}


def paint(kind, P, J, lum):
    if kind == "neck":                                                  # the head and mask: the original grey, left alone
        col = np.ones((len(P), 3))
        col *= lum[:, None] * np.array((1.0, 1.0, 1.03))
        return col
    col = _swat_paint(kind, P, J, lum)
    if kind in ("leg", "foot"):
        # black trousers with a yellow stripe down the outside of each leg, and black shoes
        side = "L" if P[:, 0].mean() > 0 else "R"
        x, y, z = P[:, 0], P[:, 1], P[:, 2]
        shade = np.clip(col.mean(axis=1) / 30.0, 0.55, 1.7)[:, None]    # keep the folds and pockets
        col = TROUSER * shade
        col[z < SHOE] = swat.BOOT
        col[z < 1.2] = swat.SOLE
        outward = 1 if side == "L" else -1
        beyond = (x - outward * LEG_MID) * outward                      # how far out from the middle of the leg
        reach = np.interp(z, LEG_Z, LEG_HALF)
        stripe = (z >= 15.5) & (z < 33.0) & (beyond > reach - STRIPE) & (np.abs(y - LEG_Y) < 2.0)
        col[stripe] = YELLOW
    return col


swat.paint = paint


def has_hl2_vpks():
    return ("models/police.mdl" in hl2mdl.INDEX
            and "materials/models/police/metrocop_sheet.vtf" in hl2mdl.INDEX)


def read_vtf_rgb(path):
    """Decode the largest mip of a VTF (DXT5/DXT1/RGBA/RGB) into a PIL RGB Image."""
    with open(path, "rb") as f:
        b = f.read()
    w, h = struct.unpack_from("<HH", b, 16)
    fmt = struct.unpack_from("<i", b, 52)[0]
    if fmt in (13, 15):
        block = 8 if fmt == 13 else 16
        size = max(1, w // 4) * max(1, h // 4) * block
        dds = bytearray(128)
        dds[:4] = b"DDS "
        struct.pack_into("<IIIII", dds, 4, 124, 0x1007, h, w, size)
        struct.pack_into("<II4s", dds, 76, 32, 4, b"DXT1" if fmt == 13 else b"DXT5")
        return Image.open(io.BytesIO(bytes(dds) + b[len(b) - size:])).convert("RGB")
    if fmt == 0:
        return Image.frombytes("RGBA", (w, h), b[len(b) - w * h * 4:]).convert("RGB")
    if fmt == 12:
        return Image.frombytes("RGBA", (w, h), b[len(b) - w * h * 4:], "raw", "BGRA").convert("RGB")
    if fmt == 2:
        return Image.frombytes("RGB", (w, h), b[len(b) - w * h * 3:])
    raise ValueError(f"Unsupported VTF format {fmt} in {path}")


def load_font(size):
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
        r"C:\Windows\Fonts\seguisb.ttf",
        r"C:\Windows\Fonts\calibrib.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def draw_centered_text(draw, cx, cy, text, font, fill, stroke_fill=(10, 12, 18), stroke_width=3):
    bbox = draw.textbbox((0, 0), text, font=font, stroke_width=stroke_width)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    x = cx - tw / 2 - bbox[0]
    y = cy - th / 2 - bbox[1]
    draw.text((x, y), text, font=font, fill=fill, stroke_width=stroke_width, stroke_fill=stroke_fill)


def draw_chevrons(canvas, cx, top_y, count):
    """Draw `count` symmetric gold rank chevrons pointing upward onto an RGBA canvas."""
    if count <= 0:
        return
    draw = ImageDraw.Draw(canvas)
    half_w = 48
    rise = 20
    thick = 11
    step = 22
    pad = 3
    for i in range(count):
        apex = top_y + i * step
        # Dark outline backing so the gold bars stay crisp against navy cloth
        outer = [
            (cx - half_w - pad, apex + rise - pad),
            (cx, apex - pad),
            (cx + half_w + pad, apex + rise - pad),
            (cx + half_w + pad, apex + rise + thick + pad),
            (cx, apex + thick + pad),
            (cx - half_w - pad, apex + rise + thick + pad),
        ]
        draw.polygon(outer, fill=GOLD_OUTLINE + (255,))
        inner = [
            (cx - half_w, apex + rise),
            (cx, apex),
            (cx + half_w, apex + rise),
            (cx + half_w, apex + rise + thick),
            (cx, apex + thick),
            (cx - half_w, apex + rise + thick),
        ]
        draw.polygon(inner, fill=GOLD + (255,))
        # Subtle top highlight along the upper edge of each chevron
        draw.line([(cx - half_w + 2, apex + rise + 2), (cx, apex + 2), (cx + half_w - 2, apex + rise + 2)],
                  fill=(252, 224, 118, 220), width=2)


def make_protected_mask(base_arr):
    """Pixels on the torso sheet that belong to neck collar or boot sole must never be painted over."""
    r, g, b = base_arr[:, :, 0], base_arr[:, :, 1], base_arr[:, :, 2]
    lum = (r + g + b) / 3.0
    # Neutral grey neck/collar triangles (navy cloth always has b >> r)
    neck = (np.abs(r - b) < 18.0) & (lum > 48.0)
    # Boot sole tucked into the V-neck cutout at top-center of bottom-right torso island
    yy, xx = np.mgrid[0:base_arr.shape[0], 0:base_arr.shape[1]]
    boot_cutout = (xx >= 1390) & (xx <= 1680) & (yy >= 512) & (yy <= 618) & (lum < 16.0)
    return neck | boot_cutout


def composite_layer(base_arr, overlay_rgba, shade_map, protected, shade_strength=0.45):
    """Alpha-blend an RGBA layer onto base_arr with natural cloth fold shading, respecting protected pixels."""
    ov = np.asarray(overlay_rgba, float)
    alpha = (ov[:, :, 3] / 255.0) * (~protected)
    shade = 1.0 + (shade_map - 1.0) * shade_strength
    lit = np.clip(ov[:, :, :3] * shade[:, :, None], 0, 255)
    return base_arr * (1.0 - alpha[:, :, None]) + lit * alpha[:, :, None]


def build_variant(base_img, spec, badge_img, patch_img):
    """Composite vest, badge, front/back MCPD lettering, sleeve patches, and chevrons onto the base sheet."""
    W, H = base_img.size
    assert (W, H) == (2048, 1024), f"Expected 2048x1024 metrocop sheet, got {W}x{H}"

    base_arr = np.asarray(base_img, float)
    protected = make_protected_mask(base_arr)

    # Local cloth fold shading extracted from the base sheet (keeps folds, creases, and fabric weave)
    lum = np.asarray(base_img.convert("L"), float)
    soft = np.asarray(base_img.convert("L").filter(ImageFilter.GaussianBlur(14)), float)
    shade_map = np.clip((lum + 18.0) / (soft + 18.0), 0.72, 1.32)

    body = spec["body"] + (255,)
    trim = spec["trim"] + (255,)
    strap = spec["strap"] + (255,)
    stripe = (spec["stripe"] + (255,)) if spec["stripe"] else None

    # 1. Clean faint HL2 "C17:I4" stencil on the upper-arm armband (1536..2048, 0..116)
    armband_clean = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ad = ImageDraw.Draw(armband_clean)
    ad.rectangle([1835, 14, 1965, 96], fill=(22, 31, 64, 215))
    armband_clean = armband_clean.filter(ImageFilter.GaussianBlur(4))
    work = composite_layer(base_arr, armband_clean, shade_map, protected, shade_strength=0.65)

    # 2. Vest cloth layer (torso front + sides + wrapped back panel)
    vest = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    vd = ImageDraw.Draw(vest)

    # Front chest panel centered at x = 1536 (y: 622..958)
    # Shoulder straps extending up over collar shoulders (y: 556..642)
    vd.rectangle([1342, 562, 1424, 650], fill=strap)
    vd.rectangle([1648, 562, 1730, 650], fill=strap)
    vd.rectangle([1342, 562, 1350, 650], fill=trim)
    vd.rectangle([1416, 562, 1424, 650], fill=trim)
    vd.rectangle([1648, 562, 1656, 650], fill=trim)
    vd.rectangle([1722, 562, 1730, 650], fill=trim)

    # Front torso vest shell (shaped with neck scoop and armhole curves)
    front_poly = [
        (1342, 624), (1430, 624), (1476, 666), (1596, 666), (1642, 624), (1730, 624),
        (1748, 668), (1764, 756), (1772, 948), (1732, 962),
        (1340, 962), (1300, 948), (1308, 756), (1324, 668),
    ]
    vd.polygon(front_poly, fill=body)

    # Side cummerbund panels connecting front and back below the armholes
    vd.rectangle([1212, 760, 1308, 944], fill=body)
    vd.rectangle([1764, 760, 1860, 944], fill=body)
    # Side trim borders
    vd.rectangle([1212, 760, 1308, 770], fill=trim)
    vd.rectangle([1212, 932, 1308, 944], fill=trim)
    vd.rectangle([1764, 760, 1860, 770], fill=trim)
    vd.rectangle([1764, 932, 1860, 944], fill=trim)

    # Front hem & collar trim piping
    vd.line([(1340, 956), (1732, 956)], fill=trim, width=10)
    vd.line([(1428, 628), (1476, 670), (1596, 670), (1644, 628)], fill=trim, width=8)
    # Subtle armored plate carrier panel seams on front chest
    if stripe is None:
        vd.rectangle([1366, 864, 1706, 876], fill=strap)
        vd.rectangle([1366, 898, 1706, 910], fill=strap)
        vd.line([(1382, 680), (1382, 948)], fill=trim, width=3)
        vd.line([(1690, 680), (1690, 948)], fill=trim, width=3)
    else:
        # Hi-vis horizontal reflective bands on front & sides (Parking Officer vest)
        vd.rectangle([1212, 846, 1860, 874], fill=stripe)
        vd.rectangle([1212, 898, 1860, 926], fill=stripe)
        # Vertical hi-vis shoulder strip accents
        vd.rectangle([1366, 626, 1396, 846], fill=stripe)
        vd.rectangle([1676, 626, 1706, 846], fill=stripe)

    # Back vest panel rendered in seamless 384px wrap space (bx=192 is back spine seam x=2048|1024)
    back_w = 384
    back_panel = Image.new("RGBA", (back_w, 512), (0, 0, 0, 0))
    bd = ImageDraw.Draw(back_panel)
    # Clean faint HL2 "C17" stencil near top back seam (y_local: 6..74)
    bd.rectangle([136, 4, 248, 80], fill=(20, 29, 60, 235))
    # Back vest shape (y_local = y - 512)
    back_poly = [
        (30, 100), (354, 100),
        (376, 190), (384, 248), (384, 432),
        (0, 432), (0, 248), (8, 190),
    ]
    bd.polygon(back_poly, fill=body)
    # Upper back shoulder straps & trim
    bd.rectangle([42, 66, 114, 110], fill=strap)
    bd.rectangle([270, 66, 342, 110], fill=strap)
    bd.line([(30, 104), (354, 104)], fill=trim, width=9)
    bd.line([(0, 426), (384, 426)], fill=trim, width=10)
    if stripe is None:
        bd.rectangle([46, 338, 338, 350], fill=strap)
        bd.rectangle([46, 372, 338, 384], fill=strap)
        bd.line([(62, 112), (62, 418)], fill=trim, width=3)
        bd.line([(322, 112), (322, 418)], fill=trim, width=3)
    else:
        bd.rectangle([0, 334, 384, 362], fill=stripe)
        bd.rectangle([0, 386, 384, 414], fill=stripe)
        bd.rectangle([42, 106, 68, 334], fill=stripe)
        bd.rectangle([316, 106, 342, 334], fill=stripe)

    # Paste wrapped back vest onto torso island: left half -> x=1856..2048, right half -> x=1024..1216
    vest.alpha_composite(back_panel.crop((0, 0, 192, 512)), (1856, 512))
    vest.alpha_composite(back_panel.crop((192, 0, 384, 512)), (1024, 512))

    work = composite_layer(work, vest, shade_map, protected, shade_strength=0.52)

    # 3. Crisp insignia & lettering layer (badge, MCPD front/back text, sleeve patches, rank chevrons)
    #    No chest name tag on any variant.
    insignia = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    idraw = ImageDraw.Draw(insignia)

    # Front chest "MCPD" lettering centered at x=1536, y=804 (below sternum pocket top, well above waist)
    front_font = load_font(62 if len(spec["front"]) <= 4 else 44)
    draw_centered_text(idraw, 1536, 804, spec["front"], front_font, WHITE_INK + (255,), stroke_width=4)

    # Gold MCPD badge on wearer's LEFT chest (viewer's right when facing officer: x > 1536)
    if badge_img is not None:
        bw, bh = 68, 78
        b_small = badge_img.resize((bw, bh), Image.LANCZOS)
        insignia.alpha_composite(b_small, (1624 - bw // 2, 718 - bh // 2))

    # Back lettering rendered in seamless 384px wrap space so it crosses the spine seam cleanly
    back_text_layer = Image.new("RGBA", (back_w, 512), (0, 0, 0, 0))
    btd = ImageDraw.Draw(back_text_layer)
    back_font = load_font(64 if len(spec["back"]) <= 4 else 40)
    draw_centered_text(btd, back_w // 2, 224, spec["back"], back_font, WHITE_INK + (255,), stroke_width=4)
    insignia.alpha_composite(back_text_layer.crop((0, 0, 192, 512)), (1856, 512))
    insignia.alpha_composite(back_text_layer.crop((192, 0, 384, 512)), (1024, 512))

    # Sleeves (shared UV island 512..1024, 512..1024; outer arm centerline at x = 768)
    # MCPD shoulder patch on upper outer arm
    if patch_img is not None:
        pw, ph = 104, 104
        p_small = patch_img.resize((pw, ph), Image.LANCZOS)
        insignia.alpha_composite(p_small, (768 - pw // 2, 606 - ph // 2))

    # Gold rank chevrons (1, 2, or 3) directly below the shoulder patch — horizontally symmetric on both arms
    if spec["chevrons"] > 0:
        draw_chevrons(insignia, 768, 672, spec["chevrons"])

    # Blend insignia with lighter cloth shading so badge/patch/lettering stay sharp and vibrant
    work = composite_layer(work, insignia, shade_map, protected, shade_strength=0.18)

    return Image.fromarray(np.clip(work, 0, 255).astype(np.uint8), "RGB")


def write_vmt(name):
    with open(os.path.join(OUT, f"{name}.vmt"), "w", newline="\n") as f:
        f.write(
            '"VertexLitGeneric"\n{\n'
            f'\t"$basetexture" "models/tbmg/people/{name}"\n'
            '\t"$bumpmap" "models/police/metrocop_sheet_normal"\n'
            '\t"$halflambert" "1"\n}\n'
        )


def main():
    preview_dir = None
    if "--preview" in sys.argv:
        idx = sys.argv.index("--preview")
        if idx + 1 < len(sys.argv):
            preview_dir = sys.argv[idx + 1]
            os.makedirs(preview_dir, exist_ok=True)

    os.makedirs(OUT, exist_ok=True)
    base_vtf = os.path.join(OUT, "mcpd_police.vtf")

    if has_hl2_vpks():
        base_img = swat.bake().convert("RGB")
        write_vtf(base_vtf, base_img)
        write_vmt("mcpd_police")
        print("baked base uniform from HL2 VPKs: mcpd_police")
    elif os.path.exists(base_vtf):
        base_img = read_vtf_rgb(base_vtf)
        write_vmt("mcpd_police")
        print("loaded existing base uniform: mcpd_police.vtf")
    else:
        raise SystemExit("Neither HL2 VPKs nor existing mcpd_police.vtf found.")

    if preview_dir:
        base_img.save(os.path.join(preview_dir, "mcpd_police.png"))

    badge_img = Image.open(BADGE_PATH).convert("RGBA") if os.path.exists(BADGE_PATH) else None
    patch_img = Image.open(PATCH_PATH).convert("RGBA") if os.path.exists(PATCH_PATH) else None

    for name, spec in VARIANTS.items():
        img = build_variant(base_img, spec, badge_img, patch_img)
        write_vtf(os.path.join(OUT, f"{name}.vtf"), img)
        write_vmt(name)
        if preview_dir:
            img.save(os.path.join(preview_dir, f"{name}.png"))
        print(f"baked {name} (chevrons={spec['chevrons']}, front={spec['front']}, back={spec['back']})")


if __name__ == "__main__":
    main()
