"""Spawn icons for the four armor tiers (materials/entities/ent_tbmg_armor_*.png)."""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "materials", "entities")


def font(size):
    for name in ("arialbd.ttf", "Arial Bold.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def vest(body, trim, strap, text, ink, path, plates=0, pads=False):
    S = 512
    img = Image.new("RGB", (S, S))
    px = img.load()
    for y in range(S):                                       # a soft grey studio backdrop
        for x in range(S):
            d = ((x - S / 2) ** 2 + (y - S * 0.45) ** 2) ** 0.5 / (S * 0.7)
            v = int(max(0, 1 - d) * 70 + 34)
            px[x, y] = (v, v + 2, v + 6)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(shadow)
    cx = S // 2
    # body: shoulders, straps and a squarish torso with armholes
    torso = [(cx - 112, 150), (cx - 60, 120), (cx - 40, 150), (cx + 40, 150), (cx + 60, 120), (cx + 112, 150),
             (cx + 124, 230), (cx + 104, 330), (cx + 112, 410), (cx - 112, 410), (cx - 104, 330), (cx - 124, 230)]
    d.polygon([(x + 8, y + 12) for x, y in torso], fill=(0, 0, 0, 120))
    shadow = shadow.filter(ImageFilter.GaussianBlur(10))
    img.paste(shadow, (0, 0), shadow)
    d = ImageDraw.Draw(img)
    d.polygon(torso, fill=body, outline=trim)
    d.polygon([(cx - 60, 120), (cx - 40, 150), (cx - 24, 150), (cx - 44, 112)], fill=strap)
    d.polygon([(cx + 60, 120), (cx + 40, 150), (cx + 24, 150), (cx + 44, 112)], fill=strap)
    d.rectangle([cx - 112, 372, cx + 112, 392], fill=trim)                       # hem
    d.line([(cx - 120, 250), (cx + 120, 250)], fill=trim, width=6)               # velcro seam
    for dx in (-70, 0, 70):                                                       # pouches
        d.rounded_rectangle([cx + dx - 28, 296, cx + dx + 28, 352], 8, fill=trim)
    if plates:                                                                    # armour plates over the chest
        for i in range(plates):
            y0 = 180 + i * 64
            d.rounded_rectangle([cx - 74, y0, cx + 74, y0 + 52], 10, fill=tuple(min(255, c + 22) for c in body), outline=trim, width=3)
    if pads:                                                                      # shoulder pads
        d.rounded_rectangle([cx - 150, 118, cx - 70, 168], 14, fill=trim, outline=strap, width=3)
        d.rounded_rectangle([cx + 70, 118, cx + 150, 168], 14, fill=trim, outline=strap, width=3)
    if text:
        f = font(54)
        w = d.textlength(text, font=f)
        d.text((cx - w / 2, 170), text, fill=ink, font=f)
    img.save(path)


os.makedirs(OUT, exist_ok=True)
vest((92, 98, 84), (64, 68, 58), (56, 60, 52), "", (0, 0, 0), os.path.join(OUT, "ent_tbmg_armor_light.png"))
vest((24, 25, 30), (46, 48, 56), (36, 38, 46), "MCPD", (242, 248, 255), os.path.join(OUT, "ent_tbmg_armor_medium.png"))
vest((60, 64, 68), (40, 44, 48), (44, 48, 52), "", (0, 0, 0), os.path.join(OUT, "ent_tbmg_armor_medium2.png"), plates=2)
vest((38, 42, 36), (26, 30, 26), (30, 34, 30), "HEAVY", (196, 199, 204), os.path.join(OUT, "ent_tbmg_armor_heavy.png"), plates=2, pads=True)
print("icons written to", OUT)
