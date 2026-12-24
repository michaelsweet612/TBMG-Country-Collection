"""Write the city map's materials (materials/tbmg/map).

The ground, roads and walls point at Half-Life 2's own textures, which every Garry's Mod has, so none of
them are copied into the addon. Only the signs and the lit windows are painted here.

The roads keep "road" or "highway" in their name: that is how the cars find them.

usage: python textures.py
"""
import math
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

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
    "earth": ("nature/dirtfloor012a", "concrete"),               # bare ground, matching the worn roads
    "lane_country": ("concrete/concretefloor037a", "concrete"),
    "stone": ("concrete/concretefloor027a", "concrete"),  # the road down into the countryside: traffic stays off it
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


SIGNS = {"authorized": ("AUTHORIZED PEOPLE ONLY", (150, 30, 30)), "square": ("TOWN SQUARE", (36, 62, 44)),
         "hood": ("THE WRONG HOOD", (34, 30, 32)), "parking": ("P   PARKING", (24, 60, 140)), "hospital": ("+ TBMG HOSPITAL", (140, 30, 34)), "bank": ("TBMG BANK", (30, 76, 52)),
         "hotdog": ("TBMG HOT DOGS", (160, 86, 24)), "market": ("TBMG MARKET", (80, 40, 100)), "hotel": ("TBMG HOTEL", (40, 40, 48)),
         "gas": ("TBMG GAS", (150, 40, 28)), "corrupted": ("CORRUPTED", (44, 16, 58)), "keepout": ("PRIVATE - KEEP OUT", (40, 44, 40)),
         "supermarket": ("SEAFOOD SUPERSTORE", (18, 72, 114)),
         "median": ("AUTHORIZED VEHICLES ONLY", (150, 30, 30))}


def police_sign():
    """MAIN CITY POLICE DEPARTMENT, with the little MCPD badge"""
    im = Image.new("RGB", (512, 128), (16, 38, 94))
    d = ImageDraw.Draw(im)
    d.rectangle((5, 5, 506, 122), outline=(214, 180, 84), width=5)
    shield = [(22, 22), (64, 12), (106, 22), (100, 82), (64, 116), (28, 82)]
    d.polygon(shield, fill=(214, 180, 84))
    d.polygon([(29, 28), (64, 20), (99, 28), (94, 80), (64, 108), (34, 80)], fill=(22, 50, 118))
    d.text((64, 48), "\u2605", font=ImageFont.truetype("C:/Windows/Fonts/seguisym.ttf", 26), fill=(214, 180, 84), anchor="mm")
    d.text((64, 76), "MCPD", font=font(21), fill=(240, 238, 230), anchor="mm")
    d.text((306, 42), "MAIN CITY", font=font(44), fill=(244, 242, 234), anchor="mm")
    d.text((306, 92), "POLICE DEPARTMENT", font=font(34), fill=(244, 242, 234), anchor="mm")
    return im


def sheriff_sign():
    """THE MAIN COUNTRY SHERIFF DEPARTMENT, with a gold 6-point sheriff star badge"""
    im = Image.new("RGB", (512, 128), (68, 42, 20))
    d = ImageDraw.Draw(im)
    d.rectangle((5, 5, 506, 122), outline=(224, 188, 86), width=5)
    star = []
    for i in range(12):
        a = math.radians(-90 + i * 30)
        r = 46 if i % 2 == 0 else 24
        star.append((64 + r * math.cos(a), 64 + r * math.sin(a)))
    d.polygon(star, fill=(224, 188, 86))
    d.ellipse((42, 42, 86, 86), fill=(76, 48, 24), outline=(224, 188, 86), width=3)
    d.text((64, 64), "MCSD", font=font(14), fill=(246, 236, 198), anchor="mm")
    d.text((308, 42), "THE MAIN COUNTRY", font=font(34), fill=(248, 242, 224), anchor="mm")
    d.text((308, 90), "SHERIFF DEPARTMENT", font=font(32), fill=(236, 204, 108), anchor="mm")
    return im


def seal():
    """a seal of our own for the President's: a gold star in a ring of lettering"""
    im = Image.new("RGB", (256, 256), (18, 30, 74))
    d = ImageDraw.Draw(im)
    d.ellipse((6, 6, 249, 249), outline=(214, 180, 84), width=10)
    d.ellipse((52, 52, 203, 203), outline=(214, 180, 84), width=4)
    star = []
    for i in range(10):
        a, r = math.radians(-90 + i * 36), 68 if i % 2 == 0 else 28
        star.append((128 + r * math.cos(a), 128 + r * math.sin(a)))
    d.polygon(star, fill=(214, 180, 84))
    for text, start, way in (("TBMG COUNTRY", -90, 1), ("PRESIDENT", 90, -1)):
        for i, ch in enumerate(text):
            a = start + way * (i - (len(text) - 1) / 2) * 11
            x, y = 128 + 90 * math.cos(math.radians(a)), 128 + 90 * math.sin(math.radians(a))
            d.text((x, y), ch, font=font(24), fill=(240, 238, 230), anchor="mm")
    return im


def screen():
    """what is on the guard's computer"""
    im = Image.new("RGB", (64, 64), (8, 22, 30))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 63, 9), fill=(40, 90, 150))
    for i, y in enumerate(range(16, 58, 7)):
        d.line((5, y, 20 + (i * 23) % 38, y), fill=(90, 230, 150), width=2)
    return im


def dead_mirror():
    im = noise(128, 128, (112, 122, 128), 5).convert("RGB")
    d = ImageDraw.Draw(im)
    for i in range(0, 128, 9):
        d.line((i, 0, i - 60, 127), fill=(128, 138, 144), width=2)
    d.rectangle((0, 0, 127, 127), outline=(70, 66, 58), width=7)
    return im.filter(ImageFilter.GaussianBlur(1.2))


def cracked_road():
    """the stretch by the bank that is already breaking up"""
    im = noise(256, 256, (112, 110, 106), 10).convert("RGB")
    d = ImageDraw.Draw(im)
    for _ in range(26):
        x, y = float(rng.integers(0, 256)), float(rng.integers(0, 256))
        a = float(rng.random()) * math.tau
        for _ in range(int(rng.integers(6, 14))):
            a += float(rng.random() - 0.5) * 1.3
            nx, ny = x + 13 * math.cos(a), y + 13 * math.sin(a)
            d.line((x, y, nx, ny), fill=(30, 29, 28), width=int(rng.integers(1, 4)))
            x, y = nx, ny
    for _ in range(9):
        x, y, r = int(rng.integers(20, 236)), int(rng.integers(20, 236)), int(rng.integers(6, 16))
        d.ellipse((x - r, y - r, x + r, y + r), fill=(66, 62, 56))
    return im


def ritual():
    """the circle painted on the floor in the back room"""
    im = noise(256, 256, (40, 30, 24), 6).convert("RGB")
    d = ImageDraw.Draw(im)
    red = (138, 16, 12)
    for r in (118, 104, 40):
        d.ellipse((128 - r, 128 - r, 128 + r, 128 + r), outline=red, width=5)
    for turn in (0, 180):
        pts = [(128 + 104 * math.cos(math.radians(turn - 90 + i * 120)), 128 + 104 * math.sin(math.radians(turn - 90 + i * 120))) for i in range(3)]
        d.line(pts + [pts[0]], fill=red, width=4)
    for i in range(12):
        a = math.radians(i * 30 + 15)
        x, y = 128 + 111 * math.cos(a), 128 + 111 * math.sin(a)
        d.line((x - 4, y - 5, x + 3, y + 5), fill=red, width=2)
        d.line((x + 4, y - 4, x - 4, y + 2), fill=red, width=2)
    return im


def cloth(base):
    """a curtain's folds"""
    im = noise(128, 128, base, 3).convert("RGB")
    a = np.asarray(im, float) * (0.72 + 0.28 * (0.5 + 0.5 * np.sin(np.arange(128) / 128 * math.tau * 6))[None, :, None])
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGB")


def flag():
    im = Image.new("RGB", (128, 64), (170, 28, 32))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 22, 127, 42), fill=(236, 234, 226))
    d.rectangle((0, 0, 56, 63), fill=(20, 36, 96))
    d.text((28, 32), "\u2605", font=ImageFont.truetype("C:/Windows/Fonts/seguisym.ttf", 34), fill=(236, 234, 226), anchor="mm")
    return im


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
SWITCH_WORDS = {"traffic": "TRAFFIC", "snow": "SNOW", "rain": "RAIN", "chaos": "CHAOS", "night": "NIGHT"}


def blood_splat():
    """one splash, see-through round the edges (cl_tbmg_places.lua draws them in the bedroom)"""
    size = 256
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def blob(x, y, r, tone):
        d.ellipse((x - r, y - r, x + r, y + r), fill=(tone, 4, 4, 240))
    for _ in range(46):
        a, r = float(rng.random()) * math.tau, float(rng.random()) ** 1.6 * 62
        blob(128 + r * math.cos(a), 128 + r * math.sin(a), int(rng.integers(8, 30)), int(rng.integers(60, 116)))
    for _ in range(90):
        a, r = float(rng.random()) * math.tau, 40 + float(rng.random()) * 80
        blob(128 + r * math.cos(a), 128 + r * math.sin(a), int(rng.integers(1, 6)), int(rng.integers(70, 120)))
    for _ in range(9):
        x = int(rng.integers(70, 186))
        d.line((x, 140, x, int(rng.integers(180, 250))), fill=(92, 4, 4, 235), width=int(rng.integers(2, 7)))
    return im.filter(ImageFilter.GaussianBlur(0.8))


def turn_stripes():
    """the barrier on a bend: blocks of red and white"""
    im = noise(128, 128, (222, 220, 214), 6).convert("RGB")
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 63, 127), fill=(178, 30, 28))
    worn = np.asarray(im, float) * (0.86 + rng.random((128, 128))[..., None] * 0.14)
    return Image.fromarray(worn.clip(0, 255).astype(np.uint8), "RGB")


def chevrons():
    """two white arrows on red, pointing left"""
    im = Image.new("RGB", (128, 64), (178, 30, 28))
    d = ImageDraw.Draw(im)
    for x in (14, 66):
        d.polygon([(x, 32), (x + 30, 6), (x + 48, 6), (x + 18, 32), (x + 48, 58), (x + 30, 58)], fill=(244, 242, 236))
    return im


def crosswalk():
    """the end of a street: the road's own grey with white crossing bars along the way you drive"""
    im = noise(512, 128, (116, 113, 108), 9)
    d = ImageDraw.Draw(im)
    for x in range(22, 500, 44):
        d.rectangle((x, 16, x + 22, 108), fill=(214, 212, 204))
    worn = np.asarray(im, float) * (0.84 + rng.random((128, 512))[..., None] * 0.16)
    return Image.fromarray(worn.clip(0, 255).astype(np.uint8), "RGB")


def put(name, im, surface="concrete", glow=False):
    img = im.convert("RGBA")
    img.putalpha(255)
    build.write_vtf(os.path.join(OUT, name + ".vtf"), img)
    params = {"$basetexture": "tbmg/map/" + name, "$surfaceprop": surface}
    if glow:
        params["$selfillum"] = 1
    vmt(os.path.join(OUT, name + ".vmt"), "LightmappedGeneric", params)


def auth_gate_sign(consequence):
    """compact realistic warning sign bolted to the physical police/sheriff vehicle gates"""
    im = Image.new("RGB", (256, 192), (242, 240, 232))
    d = ImageDraw.Draw(im)
    d.rectangle((4, 4, 251, 187), outline=(28, 28, 30), width=5)
    d.rectangle((10, 10, 245, 50), fill=(182, 22, 24))
    d.text((128, 30), "RESTRICTED AREA", font=font(21), fill=(248, 246, 240), anchor="mm")
    d.text((128, 76), "AUTHORIZED", font=font(24), fill=(20, 20, 22), anchor="mm")
    d.text((128, 104), "VEHICLES ONLY", font=font(24), fill=(20, 20, 22), anchor="mm")
    d.line((22, 124, 234, 124), fill=(182, 22, 24), width=3)
    d.text((128, 144), "TRESPASSERS WILL BE", font=font(17), fill=(168, 20, 22), anchor="mm")
    d.text((128, 168), consequence, font=font(22), fill=(168, 20, 22), anchor="mm")
    grime = np.asarray(im, float) * (0.90 + rng.random((192, 256))[..., None] * 0.10)
    return Image.fromarray(grime.clip(0, 255).astype(np.uint8), "RGB")


def donotenter_sign():
    """small ominous door warning sign for the secret basement lab door"""
    im = Image.new("RGB", (256, 128), (190, 22, 24))
    d = ImageDraw.Draw(im)
    d.rectangle((5, 5, 250, 122), outline=(244, 242, 234), width=5)
    d.text((128, 42), "DO NOT", font=font(44), fill=(248, 246, 240), anchor="mm")
    d.text((128, 92), "ENTER", font=font(44), fill=(248, 246, 240), anchor="mm")
    grime = np.asarray(im, float) * (0.86 + rng.random((128, 256))[..., None] * 0.14)
    return Image.fromarray(grime.clip(0, 255).astype(np.uint8), "RGB")


def keypad_face():
    """realistic wall-mounted 0-9 security keypad for the Rich Mansion front gate"""
    im = Image.new("RGB", (128, 192), (34, 38, 44))
    d = ImageDraw.Draw(im)
    d.rectangle((4, 4, 123, 187), outline=(120, 126, 134), width=4)
    d.rectangle((14, 14, 114, 48), fill=(12, 34, 22), outline=(74, 88, 80), width=2)
    d.text((64, 31), "----", font=font(24), fill=(90, 245, 130), anchor="mm")
    labels = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
    for idx, ch in enumerate(labels):
        col, row = idx % 3, idx // 3
        bx0, by0 = 16 + col * 34, 60 + row * 30
        d.rectangle((bx0, by0, bx0 + 28, by0 + 24), fill=(72, 78, 86), outline=(156, 162, 170), width=2)
        d.text((bx0 + 14, by0 + 12), ch, font=font(17), fill=(240, 242, 244), anchor="mm")
    return im


def note_mansion_pass():
    """aged paper note hidden behind a crate in the Haunted Mansion attic"""
    im = noise(256, 192, (226, 214, 180), 8).convert("RGB")
    d = ImageDraw.Draw(im)
    d.rectangle((3, 3, 252, 188), outline=(126, 108, 78), width=4)
    d.ellipse((120, 10, 136, 26), fill=(176, 28, 28), outline=(80, 14, 14), width=2)      # red pin
    d.text((128, 66), "Password to", font=font(30), fill=(36, 28, 22), anchor="mm")
    d.text((128, 104), "the mansion", font=font(30), fill=(36, 28, 22), anchor="mm")
    d.text((128, 148), "is 2007", font=font(36), fill=(120, 20, 20), anchor="mm")
    return im


def scp_hazard():
    """yellow-black industrial diagonal hazard stripe for the SCP Foundation facility"""
    im = Image.new("RGB", (128, 128), (222, 178, 22))
    d = ImageDraw.Draw(im)
    for k in range(-128, 256, 32):
        d.polygon([(k, 0), (k + 16, 0), (k + 144, 128), (k + 128, 128)], fill=(24, 24, 26))
    grime = np.asarray(im, float) * (0.88 + rng.random((128, 128))[..., None] * 0.12)
    return Image.fromarray(grime.clip(0, 255).astype(np.uint8), "RGB")


def scp_banner():
    """SCP Foundation Site-TBMG main containment corridor banner"""
    im = Image.new("RGB", (512, 128), (26, 28, 32))
    d = ImageDraw.Draw(im)
    d.rectangle((4, 4, 507, 123), outline=(212, 174, 34), width=5)
    d.ellipse((18, 20, 106, 108), outline=(232, 234, 238), width=6)
    d.ellipse((38, 40, 86, 88), outline=(212, 174, 34), width=4)
    d.text((62, 64), "SCP", font=font(20), fill=(242, 244, 246), anchor="mm")
    d.text((310, 44), "SCP FOUNDATION", font=font(38), fill=(244, 246, 248), anchor="mm")
    d.text((310, 90), "SITE-TBMG  |  CONTAINMENT WING", font=font(21), fill=(224, 184, 44), anchor="mm")
    return im


def scp_placard(code, obj_class, name, habitat):
    """crisp SCP Foundation containment chamber door & observation window label"""
    im = Image.new("RGB", (512, 128), (236, 238, 240))
    d = ImageDraw.Draw(im)
    class_col = {"KETER": (182, 24, 26), "EUCLID": (196, 126, 18), "SAFE": (28, 126, 54)}.get(obj_class, (60, 64, 70))
    d.rectangle((4, 4, 507, 123), outline=(28, 30, 34), width=5)
    d.rectangle((8, 8, 503, 44), fill=(26, 30, 36))
    d.text((18, 26), code, font=font(22), fill=(244, 246, 248), anchor="lm")
    d.rectangle((370, 12, 496, 40), fill=class_col)
    d.text((433, 26), "CLASS: " + obj_class, font=font(16), fill=(248, 248, 246), anchor="mm")
    size = 30
    while d.textlength(name, font=font(size)) > 480 and size > 14:
        size -= 2
    d.text((256, 70), name, font=font(size), fill=(18, 20, 24), anchor="mm")
    d.text((256, 104), "HABITAT: " + habitat, font=font(18), fill=(72, 76, 84), anchor="mm")
    return im


def lever_plate():
    """wall switch plate behind the manual gate lever: UP = OPEN (green), DOWN = CLOSED (red)"""
    im = Image.new("RGB", (128, 256), (48, 52, 58))
    d = ImageDraw.Draw(im)
    d.rectangle((4, 4, 123, 251), outline=(170, 174, 180), width=4)
    d.rectangle((14, 16, 114, 72), fill=(26, 128, 48))
    d.text((64, 44), "OPEN", font=font(24), fill=(244, 246, 240), anchor="mm")
    d.text((64, 128), "GATE", font=font(22), fill=(224, 226, 228), anchor="mm")
    d.rectangle((14, 184, 114, 240), fill=(178, 26, 26))
    d.text((64, 212), "CLOSED", font=font(20), fill=(244, 246, 240), anchor="mm")
    return im


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in os.listdir(OUT):                      # everything here is made by this script: start clean
        if name.endswith((".vmt", ".vtf")):
            os.remove(os.path.join(OUT, name))
    for name, (base, surface) in STOCK.items():
        vmt(os.path.join(OUT, name + ".vmt"), "LightmappedGeneric", {"$basetexture": base, "$surfaceprop": surface})
    # the shaped land: grass, with bare earth (or mud) blended in where the map paints it
    for name, second, surface in (("land", "nature/dirtfloor012a", "concrete"), ("land_mud", "nature/mudfloor001a", "slime")):
        vmt(os.path.join(OUT, name + ".vmt"), "WorldVertexTransition", {"$basetexture": "nature/grassfloor002a", "$basetexture2": second,
                                                                        "$surfaceprop": "concrete", "$surfaceprop2": surface})
    vmt(os.path.join(OUT, "crag.vmt"), "LightmappedGeneric", {"$basetexture": "nature/cliffface001a", "$surfaceprop": "rock"})
    # running water: clean canal water
    with open(os.path.join(OUT, "creek.vmt"), "w", newline="\n") as f:
        f.write('"patch"\n{\n\t"include" "materials/nature/water_canals_water2.vmt"\n\t"insert"\n\t{\n\t\t"$reflectentities" "0"\n\t\t"$fogenable" "1"\n\t\t"$fogcolor" "{26 74 86}"\n\t\t"$fogstart" "-20"\n\t\t"$fogend" "36"\n\t}\n}\n')
    fx = os.path.join(REPO, "materials", "tbmg", "fx")
    os.makedirs(fx, exist_ok=True)
    build.write_vtf(os.path.join(fx, "blood.vtf"), blood_splat())
    vmt(os.path.join(fx, "blood.vmt"), "UnlitGeneric", {"$basetexture": "tbmg/fx/blood", "$translucent": 1, "$vertexcolor": 1, "$vertexalpha": 1})
    put("barn", planks((132, 40, 34)), "wood")
    put("road_cross", crosswalk())
    put("barrier_turn", turn_stripes())
    put("chevron", chevrons(), "metal", glow=True)
    put("sign_police", police_sign(), "metal")
    put("sign_police_lit", police_sign(), "metal", glow=True)
    put("sign_sheriff", sheriff_sign(), "metal")
    put("sign_sheriff_lit", sheriff_sign(), "metal", glow=True)
    put("sign_auth_police", auth_gate_sign("SHOT ON SIGHT"), "metal")
    put("sign_auth_police_lit", auth_gate_sign("SHOT ON SIGHT"), "metal", glow=True)
    put("sign_auth_sheriff", auth_gate_sign("ARRESTED"), "metal")
    put("sign_auth_sheriff_lit", auth_gate_sign("ARRESTED"), "metal", glow=True)
    put("lever_plate", lever_plate(), "metal", glow=True)
    put("keypad_face", keypad_face(), "metal", glow=True)
    put("note_mansion_pass", note_mansion_pass(), "paper")
    put("sign_donotenter", donotenter_sign(), "metal")
    put("scp_hazard", scp_hazard(), "metal")
    put("scp_banner", scp_banner(), "metal", glow=True)
    for key, code, cls, name, hab in (
        ("scp_01", "SCP-TBMG-01", "KETER", "JUNIPER THE DRAGON", "VOLCANIC BASALT LAIR"),
        ("scp_02", "SCP-TBMG-02", "EUCLID", "HYDRA & PLANT BARNACLES", "HUMID OVERGROWN SWAMP"),
        ("scp_03", "SCP-TBMG-03", "EUCLID", "SAND BARNACLE", "ARID DESERT SAND PIT"),
        ("scp_04", "SCP-TBMG-04", "EUCLID", "VENUS FLYTRAP & CARNIVOROUS FLORA", "BOTANICAL BIO-DOME"),
        ("scp_05", "SCP-TBMG-05", "KETER", "THE BLACK & MISSING FIGURES", "DARK VOID ANOMALY CELL"),
        ("scp_06", "SCP-TBMG-06", "EUCLID", "ANGEL, HEADCRABS & LIKE-LIKE", "STERILE BIO-CONTAINMENT"),
    ):
        put(key, scp_placard(code, cls, name, hab), "metal", glow=True)
    for pname, rgb in (("red", (235, 36, 54)), ("green", (54, 240, 88)), ("purple", (176, 56, 245)), ("cyan", (44, 224, 245))):
        put("potion_" + pname, noise(16, 16, rgb, 4), "glass", glow=True)
    put("seal", seal(), "metal", glow=True)
    put("screen", screen(), "glass", glow=True)
    put("deadmirror", dead_mirror(), "glass")
    put("road_cracked", cracked_road())
    put("ritual", ritual(), "wood")
    put("curtain", cloth((132, 26, 34)), "carpet")
    put("flag", flag(), "carpet")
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
