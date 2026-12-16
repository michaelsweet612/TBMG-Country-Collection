"""Write the city map's materials (materials/tbmg/map).

The ground, roads and walls point at Half-Life 2's own textures, which every Garry's Mod has, so none of
them are copied into the addon. Only the signs and the lit windows are painted here.

The roads keep "road" or "highway" in their name: that is how the cars find them.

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

STOCK = {   # our name: (Half-Life 2 texture, what it is underfoot and when shot)
    "road_lane": ("concrete/concretefloor037a", "concrete"),
    "road_plain": ("concrete/concretefloor033a", "concrete"),
    "highway": ("concrete/concretefloor037a", "concrete"),      # two lanes, one way
    "sidewalk": ("concrete/concretefloor023a", "concrete"),
    "curb": ("concrete/concretewall064a", "concrete"),
    "yard": ("nature/grassfloor002a", "concrete"),          # the open ground
    "lot": ("concrete/concretefloor011a", "concrete"),
    "roof_top": ("concrete/concretefloor033a", "concrete"),
    "plaster": ("building_template/building_template007a", "plaster"),
    "floor_light": ("concrete/concretefloor001a", "tile"),
    "grass": ("nature/grassfloor002a", "concrete"),
    "sludge": ("nature/mudfloor001a", "slime"),                  # squelches underfoot
    "rot": ("nature/mudfloor004a", "slime"),                     # the corrupted forest's ground
    "dirt": ("nature/dirtroad001a", "concrete"),                 # country tracks: two wheel marks, grass between
    "mud": ("nature/mudfloor001a", "slime"),                     # the off-road trails
    "field": ("nature/mudfloor004a", "concrete"),
}


def noise(w, h, base, spread):
    a = rng.normal(0, spread, (h, w))
    rgb = np.clip(np.array(base, float)[None, None, :] + a[..., None], 0, 255)
    return Image.fromarray(rgb.astype(np.uint8), "RGB")


def font(size):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", size)
    except OSError:
        return ImageFont.load_default()


def limit(speed):
    """a speed limit sign as on the road: red ring, black number"""
    im = Image.new("RGB", (256, 256), (232, 232, 228))
    d = ImageDraw.Draw(im)
    d.ellipse((6, 6, 249, 249), fill=(196, 24, 28))
    d.ellipse((34, 34, 221, 221), fill=(246, 246, 242))
    d.text((128, 118), str(speed), font=font(96 if speed > 99 else 116), fill=(20, 20, 22), anchor="mm")
    d.text((128, 186), "km/h", font=font(30), fill=(20, 20, 22), anchor="mm")
    return im


SIGNS = {"mcpd": ("MCPD POLICE", (18, 44, 110)), "hospital": ("+ TBMG HOSPITAL", (140, 30, 34)), "bank": ("TBMG BANK", (30, 76, 52)),
         "hotdog": ("TBMG HOT DOGS", (160, 86, 24)), "market": ("TBMG MARKET", (80, 40, 100)), "hotel": ("TBMG HOTEL", (40, 40, 48)),
         "gas": ("TBMG GAS", (150, 40, 28)), "corrupted": ("CORRUPTED", (44, 16, 58)), "keepout": ("PRIVATE - KEEP OUT", (40, 44, 40)),
         "sheriff": ("TBMG SHERIFF", (96, 66, 30))}


def sign(text, back):
    im = Image.new("RGB", (512, 128), back)
    d = ImageDraw.Draw(im)
    d.rectangle((6, 6, 505, 121), outline=(226, 224, 214), width=6)
    size = 74
    while d.textlength(text, font=font(size)) > 470:
        size -= 2
    d.text((256, 66), text, font=font(size), fill=(240, 238, 230), anchor="mm")
    grime = np.asarray(im, float) * (0.86 + rng.random((128, 512))[..., None] * 0.14)          # weathered, like the rest
    return Image.fromarray(grime.clip(0, 255).astype(np.uint8), "RGB")


def lit_window():
    """a window with a lamp on behind the curtain, stuck over a painted one at night"""
    im = noise(64, 128, (232, 190, 116), 7)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 63, 127), outline=(64, 52, 40), width=5)
    d.line((32, 0, 32, 127), fill=(64, 52, 40), width=4)
    d.line((0, 44, 63, 44), fill=(64, 52, 40), width=4)
    return im


def window():
    """the same window with nobody home"""
    im = noise(64, 128, (44, 54, 66), 4)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 63, 127), outline=(220, 218, 208), width=5)
    d.line((32, 0, 32, 127), fill=(220, 218, 208), width=4)
    d.line((0, 44, 63, 44), fill=(220, 218, 208), width=4)
    return im


def slate():
    im = noise(256, 256, (58, 62, 68), 7)
    d = ImageDraw.Draw(im)
    for row in range(0, 256, 32):
        d.line((0, row, 255, row), fill=(30, 33, 38), width=3)
        for x in range((row // 32 % 2) * 24, 256, 48):
            d.line((x, row, x, row + 32), fill=(34, 37, 42), width=2)
    return im


def shutter():
    im = noise(64, 128, (36, 74, 52), 4)
    d = ImageDraw.Draw(im)
    for y in range(8, 122, 9):
        d.line((6, y, 57, y), fill=(20, 46, 32), width=3)
    return im


def planks(base):
    """upright boards, for the barn"""
    im = noise(256, 256, base, 9)
    d = ImageDraw.Draw(im)
    for x in range(0, 256, 32):
        d.line((x, 0, x, 255), fill=tuple(c // 2 for c in base), width=3)
    return im


def straw():
    im = noise(128, 128, (188, 160, 84), 14)
    d = ImageDraw.Draw(im)
    for _ in range(420):
        x, y = int(rng.integers(0, 128)), int(rng.integers(0, 128))
        d.line((x, y, x + int(rng.integers(6, 18)), y + int(rng.integers(-3, 4))), fill=(222, 196, 110) if rng.random() < 0.5 else (140, 112, 56))
    return im


def noentry():
    im = Image.new("RGB", (128, 128), (232, 232, 228))
    d = ImageDraw.Draw(im)
    d.ellipse((4, 4, 123, 123), fill=(196, 24, 28))
    d.text((64, 36), "DO NOT", font=font(20), fill=(246, 246, 242), anchor="mm")
    d.rectangle((22, 53, 105, 75), fill=(246, 246, 242))
    d.text((64, 92), "ENTER", font=font(20), fill=(246, 246, 242), anchor="mm")
    return im


# the words over the switches in the hidden room
SWITCH_WORDS = {"traffic": "TRAFFIC", "snow": "SNOW", "rain": "RAIN", "chaos": "CHAOS"}


def put(name, im, surface="concrete", glow=False):
    img = im.convert("RGBA")
    img.putalpha(255)
    build.write_vtf(os.path.join(OUT, name + ".vtf"), img)
    params = {"$basetexture": "tbmg/map/" + name, "$surfaceprop": surface}
    if glow:
        params["$selfillum"] = 1
    vmt(os.path.join(OUT, name + ".vmt"), "LightmappedGeneric", params)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in os.listdir(OUT):                      # everything here is made by this script: start clean
        if name.endswith((".vmt", ".vtf")):
            os.remove(os.path.join(OUT, name))
    for name, (base, surface) in STOCK.items():
        vmt(os.path.join(OUT, name + ".vmt"), "LightmappedGeneric", {"$basetexture": base, "$surfaceprop": surface})
    # the mountain: rock, with the trail's dirt blended in where the map paints it
    vmt(os.path.join(OUT, "mountain.vmt"), "WorldVertexTransition", {"$basetexture": "nature/rockfloor002a", "$basetexture2": "nature/dirtfloor012a",
                                                                      "$surfaceprop": "rock", "$surfaceprop2": "concrete"})
    vmt(os.path.join(OUT, "dirt_holes.vmt"), "WorldVertexTransition", {"$basetexture": "nature/dirtroad001a", "$basetexture2": "nature/mudfloor001a",
                                                                        "$surfaceprop": "concrete", "$surfaceprop2": "slime"})
    # running water: the game's canal water without reflections, so it works at any height
    with open(os.path.join(OUT, "creek.vmt"), "w", newline="\n") as f:
        f.write('"patch"\n{\n\t"include" "materials/nature/water_canals_city_murky.vmt"\n\t"insert"\n\t{\n\t\t"$forcecheap" "1"\n\t}\n}\n')
    put("barn", planks((132, 40, 34)), "wood")
    put("hay", straw(), "grass")
    put("noentry", noentry(), "metal", glow=True)
    for speed in (40, 60, 200):
        put("limit_%d" % speed, limit(speed), "metal")
    for key, (text, back) in SIGNS.items():
        put("sign_" + key, sign(text, back), "metal")
        put("sign_%s_lit" % key, sign(text, back), "metal", glow=True)
    put("lit_window", lit_window(), "glass", glow=True)
    put("window", window(), "glass")
    put("slate", slate(), "tile")
    put("shutter", shutter(), "wood")
    put("trim", noise(64, 64, (226, 222, 210), 4), "plaster")
    put("orange", noise(64, 64, (236, 124, 24), 0.1), glow=True)
    put("switch", noise(64, 64, (70, 72, 78), 5), "metal", glow=True)
    for colour, on, off in (("red", (255, 36, 28), (84, 16, 14)), ("green", (40, 255, 70), (12, 76, 24))):
        put("lamp_" + colour, noise(16, 16, on, 0.1), "glass", glow=True)
        put("lamp_%s_dim" % colour, noise(16, 16, off, 0.1), "glass", glow=True)
    for key, text in SWITCH_WORDS.items():
        put("sw_" + key, sign(text, (50, 30, 20)), "metal", glow=True)
    print("made", len([n for n in os.listdir(OUT) if n.endswith(".vmt")]), "materials")


if __name__ == "__main__":
    main()
