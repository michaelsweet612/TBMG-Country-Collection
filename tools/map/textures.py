"""Paint the city map's textures (materials/tbmg/map). All of them are made here from scratch.

usage: python textures.py
"""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
import build
from meshlib import vmt

REPO = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(REPO, "materials", "tbmg", "map")
rng = np.random.default_rng(11)


def noise(w, h, base, spread, coarse=0.5):
    a = rng.normal(0, spread, (h, w))
    b = rng.normal(0, spread, (h // 8 + 1, w // 8 + 1))
    b = np.asarray(Image.fromarray((b * 8 + 128).clip(0, 255).astype(np.uint8)).resize((w, h), Image.BILINEAR), float)
    a = a + (b - 128) / 8 * coarse
    rgb = np.clip(np.array(base, float)[None, None, :] + a[..., None], 0, 255)
    return Image.fromarray(rgb.astype(np.uint8), "RGB")


def font(size):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", size)
    except OSError:
        return ImageFont.load_default()


def asphalt(w=512, h=512, base=(54, 55, 58)):
    return noise(w, h, base, 7, 1.4)


def road():
    im = asphalt()
    d = ImageDraw.Draw(im)
    yellow, white = (214, 170, 36), (206, 208, 204)
    for x in (248, 259):
        d.rectangle((x, 0, x + 5, 511), fill=yellow)
    for x in (16, 489):
        d.rectangle((x, 0, x + 6, 511), fill=white)
    return im


def highway():
    """a wide carriageway: a double line down the middle, dashed lanes either side, solid edges"""
    im = asphalt(512, 512, (48, 49, 52))
    d = ImageDraw.Draw(im)
    for x in (249, 259):
        d.rectangle((x, 0, x + 4, 511), fill=(214, 170, 36))
    for x in (8, 499):
        d.rectangle((x, 0, x + 5, 511), fill=(212, 214, 210))
    for x in (128, 381):
        for y in range(0, 512, 128):
            d.rectangle((x, y, x + 4, y + 62), fill=(212, 214, 210))
    return im


def sludge():
    """bright green wastewater with darker swirls and a scum of foam"""
    rng2 = np.random.default_rng(5)
    a = np.zeros((512, 512))
    for cells, weight in ((6, 1.0), (14, 0.6), (40, 0.35), (120, 0.2)):
        small = rng2.random((cells, cells))
        small = np.pad(small, ((0, 1), (0, 1)), mode="wrap")                 # so that it tiles
        big = Image.fromarray((small * 255).astype(np.uint8)).resize((512 + 512 // cells, 512 + 512 // cells), Image.BICUBIC)
        a += np.asarray(big, float)[:512, :512] / 255 * weight
    a = (a - a.min()) / (a.max() - a.min())
    dark, mid, pale = np.array((26, 62, 14.)), np.array((94, 184, 30.)), np.array((214, 246, 110.))
    t = a[..., None]
    rgb = np.where(t < 0.62, dark + (mid - dark) * (t / 0.62), mid + (pale - mid) * ((t - 0.62) / 0.38))
    return Image.fromarray(rgb.clip(0, 255).astype(np.uint8), "RGB"), Image.fromarray((60 + a * 120).astype(np.uint8), "L")


def floor_light():
    im = noise(256, 256, (168, 164, 154), 4)
    d = ImageDraw.Draw(im)
    for k in range(0, 256, 64):
        d.line((k, 0, k, 255), fill=(128, 124, 116), width=2)
        d.line((0, k, 255, k), fill=(128, 124, 116), width=2)
    return im


def limit(speed):
    """a speed limit sign as on the road: red ring, black number"""
    im = Image.new("RGB", (256, 256), (232, 232, 228))
    d = ImageDraw.Draw(im)
    d.ellipse((6, 6, 249, 249), fill=(196, 24, 28))
    d.ellipse((34, 34, 221, 221), fill=(246, 246, 242))
    d.text((128, 118), str(speed), font=font(96 if speed > 99 else 116), fill=(20, 20, 22), anchor="mm")
    d.text((128, 186), "km/h", font=font(30), fill=(20, 20, 22), anchor="mm")
    return im


def crosswalk():
    im = asphalt(512, 128)
    d = ImageDraw.Draw(im)
    for x in range(26, 490, 56):
        d.rectangle((x, 16, x + 30, 112), fill=(210, 212, 208))
    return im


def sidewalk():
    im = noise(256, 256, (150, 148, 142), 6)
    d = ImageDraw.Draw(im)
    for k in (0, 128):
        d.line((k, 0, k, 255), fill=(108, 106, 102), width=3)
        d.line((0, k, 255, k), fill=(108, 106, 102), width=3)
    return im


def lot():
    im = asphalt(512, 512, (66, 66, 70))
    d = ImageDraw.Draw(im)
    for x in range(0, 512, 128):
        d.line((x, 40, x, 230), fill=(196, 196, 190), width=6)
        d.line((x, 282, x, 472), fill=(196, 196, 190), width=6)
    d.line((0, 256, 511, 256), fill=(196, 196, 190), width=4)
    return im


WALLS = {   # wall colour, window frame, glass, columns per 256, window size
    "brick": ((132, 72, 54), (214, 206, 192), (40, 54, 70), 4, (32, 62)),
    "office": ((70, 82, 96), (150, 160, 170), (58, 96, 128), 4, (54, 96)),
    "stone": ((166, 154, 134), (110, 100, 86), (42, 52, 64), 3, (40, 66)),
    "white": ((206, 208, 210), (120, 132, 146), (64, 98, 126), 4, (42, 60)),
    "police": ((92, 104, 122), (210, 214, 220), (36, 50, 72), 4, (40, 62)),
    "tan": ((180, 142, 98), (232, 224, 204), (38, 50, 62), 3, (44, 66)),
}


def wall(name, night):
    base, frame, glass, cols, (ww, wh) = WALLS[name]
    im = noise(256, 256, base, 6)
    d = ImageDraw.Draw(im)
    if name == "brick":
        for row in range(0, 256, 12):
            d.line((0, row, 255, row), fill=(104, 58, 46))
            for x in range((row // 12 % 2) * 16, 256, 32):
                d.line((x, row, x, row + 12), fill=(104, 58, 46))
    mask = Image.new("L", (256, 256), 0)
    m = ImageDraw.Draw(mask)
    lit_rng = np.random.default_rng(sum(map(ord, name)))
    for floor in (0, 128):
        d.rectangle((0, floor, 255, floor + 5), fill=tuple(int(c * 0.72) for c in base))     # the floor line
        for i in range(cols):
            x = int((i + 0.5) * 256 / cols - ww / 2)
            y = floor + (128 - wh) // 2
            on = night and lit_rng.random() < 0.38
            d.rectangle((x - 4, y - 4, x + ww + 4, y + wh + 4), fill=frame)
            d.rectangle((x, y, x + ww, y + wh), fill=(255, 214, 136) if on else glass)
            d.line((x + ww // 2, y, x + ww // 2, y + wh), fill=frame, width=3)
            if on:
                m.rectangle((x, y, x + ww, y + wh), fill=255)
    if name == "police":
        d.rectangle((0, 116, 255, 128), fill=(20, 70, 190))
    return im, mask


def shop(night):
    """the street floor of a building: big windows and a door, 256 wide by 128 high"""
    im = noise(256, 128, (78, 66, 58), 5)
    d = ImageDraw.Draw(im)
    mask = Image.new("L", (256, 128), 0)
    m = ImageDraw.Draw(mask)
    d.rectangle((0, 0, 255, 22), fill=(40, 44, 52))
    for x0, x1 in ((10, 100), (156, 246)):
        d.rectangle((x0, 34, x1, 112), fill=(236, 206, 150) if night else (70, 108, 132), outline=(200, 200, 196), width=4)
        m.rectangle((x0 + 4, 38, x1 - 4, 108), fill=255 if night else 0)
    d.rectangle((110, 34, 146, 127), fill=(34, 40, 48), outline=(190, 190, 184), width=4)
    return im, mask


SIGNS = {"mcpd": ("MCPD POLICE", (18, 44, 110)), "hospital": ("+ TBMG HOSPITAL", (170, 26, 30)), "bank": ("TBMG BANK", (30, 92, 60)),
         "hotdog": ("TBMG HOT DOGS", (190, 96, 20)), "market": ("TBMG MARKET", (94, 40, 120)), "hotel": ("TBMG HOTEL", (40, 40, 48))}


def sign(text, back):
    im = Image.new("RGB", (512, 128), back)
    d = ImageDraw.Draw(im)
    d.rectangle((6, 6, 505, 121), outline=(236, 236, 230), width=6)
    size = 74
    while d.textlength(text, font=font(size)) > 470:
        size -= 2
    d.text((256, 66), text, font=font(size), fill=(246, 246, 240), anchor="mm")
    return im


def put(name, im, surface="concrete", lit=None, extra=None):
    img = im.convert("RGBA")
    if lit is not None:
        img.putalpha(lit)                                # the alpha channel says which parts shine at night
    else:
        img.putalpha(255)
    build.write_vtf(os.path.join(OUT, name + ".vtf"), img)
    params = {"$basetexture": "tbmg/map/" + name, "$surfaceprop": surface}
    if lit is not None and lit.getbbox():
        params["$selfillum"] = 1
    params.update(extra or {})
    vmt(os.path.join(OUT, name + ".vmt"), "LightmappedGeneric", params)


def wastewater():
    """Looks like radioactive sludge (the game's own slime picture) but is plain water: it hurts nobody."""
    with open(os.path.join(OUT, "wastewater.vmt"), "w", newline="\n") as f:
        f.write('''"LightmappedGeneric"
{
	"$basetexture" "tbmg/map/sludge"
	"$selfillum" 1
	"$surfaceprop" "water"
	"%compilewater" 1
	"$abovewater" 1
	"$bottommaterial" "tbmg/map/wastewater"
	"$fogenable" 1
	"$fogcolor" "{46 118 30}"
	"$fogstart" 1
	"$fogend" 140
	"$bumpmap" "dev/waterB_normal"
	"Proxies"
	{
		"TextureScroll"
		{
			"texturescrollvar" "$basetexturetransform"
			"texturescrollrate" 0.025
			"texturescrollangle" 8
		}
		"TextureScroll"
		{
			"texturescrollvar" "$bumptransform"
			"texturescrollrate" 0.07
			"texturescrollangle" 100
		}
	}
}
''')


def main():
    os.makedirs(OUT, exist_ok=True)
    put("road_lane", road())
    put("road_plain", asphalt())
    put("road_cross", crosswalk())
    put("highway", highway())
    put("plaster", noise(256, 256, (206, 200, 188), 3), "plaster")
    put("floor_light", floor_light(), "tile")
    scum, shine = sludge()
    put("sludge", scum, "water", lit=shine)
    for speed in (40, 60, 200):
        put("limit_%d" % speed, limit(speed))
    put("sidewalk", sidewalk())
    put("curb", noise(64, 64, (178, 176, 170), 6))
    put("lot", lot())
    put("grass", noise(256, 256, (76, 112, 48), 11, 2.0), "grass")
    put("roof_top", noise(256, 256, (66, 62, 60), 10))
    for name in WALLS:
        im, mask = wall(name, False)
        put("wall_" + name, im)
        im, mask = wall(name, True)
        put("wall_%s_lit" % name, im, lit=mask)
    im, mask = shop(False)
    put("wall_shop", im)
    im, mask = shop(True)
    put("wall_shop_lit", im, lit=mask)
    for key, (text, back) in SIGNS.items():
        put("sign_" + key, sign(text, back), lit=None)
        glow = Image.new("L", (512, 128), 200)
        put("sign_%s_lit" % key, sign(text, back), lit=glow)
    wastewater()
    print("painted", len(os.listdir(OUT)) // 2, "materials")


if __name__ == "__main__":
    main()
