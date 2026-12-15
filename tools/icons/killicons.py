"""The addon's kill-feed icons, drawn from scratch: white shapes on clear, so the game can
tint them its usual kill-icon orange.  Run:  python killicons.py [preview.png]
"""
import math, os, sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
from build import write_vtf

OUT = os.path.join(HERE, "..", "..", "materials", "tbmg", "killicons")
SS = 4                                          # drawn this much bigger, then scaled down
ON, OFF = 255, 0


class Art:
    """A one-channel drawing in icon pixels: ON is ink, OFF cuts it away again."""

    def __init__(self, w, h=128):
        self.w, self.h = w, h
        self.img = Image.new("L", (w * SS, h * SS), OFF)
        self.d = ImageDraw.Draw(self.img)

    def poly(self, pts, v=ON):
        self.d.polygon([(x * SS, y * SS) for x, y in pts], fill=v)

    def box(self, x0, y0, x1, y1, v=ON, r=0):
        self.d.rounded_rectangle([x0 * SS, y0 * SS, x1 * SS, y1 * SS], r * SS, fill=v)

    def dot(self, x, y, r, v=ON):
        self.d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=v)

    def line(self, pts, width, v=ON):
        """a thick line with round ends and joints"""
        self.d.line([(x * SS, y * SS) for x, y in pts], fill=v, width=int(width * SS), joint="curve")
        for x, y in (pts[0], pts[-1]):
            self.dot(x, y, width / 2.0, v)

    def done(self):
        a = self.img.resize((self.w, self.h), Image.LANCZOS)
        rgba = Image.new("RGBA", a.size, (255, 255, 255, 0))
        rgba.putalpha(a)
        return rgba


# ------------------------------------------------------------------ creatures

def bite():
    """two rows of teeth closing on somebody"""
    a = Art(256)
    # gums
    a.poly([(6, 34), (14, 14), (40, 3), (216, 3), (242, 14), (250, 34), (226, 20), (30, 20)])
    a.poly([(6, 94), (14, 114), (40, 125), (216, 125), (242, 114), (250, 94), (226, 108), (30, 108)])
    # teeth: two long fangs at the sides, shorter ones between
    for x, w, tip in ((34, 26, 58), (66, 24, 38), (96, 26, 34), (128, 24, 32), (160, 26, 34), (190, 24, 38), (222, 26, 58)):
        a.poly([(x - w / 2, 18), (x + w / 2, 18), (x, tip)])
        a.poly([(x - w / 2, 110), (x + w / 2, 110), (x, 128 - tip)])
    # the somebody, on their back between them, arms and legs going
    a.dot(72, 64, 15)
    a.line([(94, 66), (146, 66)], 21)
    a.line([(100, 62), (112, 48), (128, 45)], 10)
    a.line([(104, 70), (92, 82), (76, 84)], 10)
    a.line([(146, 62), (176, 52), (196, 66)], 13)
    a.line([(146, 71), (170, 80), (198, 82)], 13)
    return a.done()


def digest():
    """somebody shut in a rippling sac, acid rising round them"""
    a = Art(256)

    def blob(rx, ry, v):
        pts = []
        for i in range(720):
            t = i * math.pi / 360
            k = 1 + 0.065 * math.sin(11 * t)
            pts.append((128 + rx * k * math.cos(t), 64 + ry * k * math.sin(t)))
        a.poly(pts, v)

    blob(117, 58, ON)
    blob(103, 46, OFF)

    def surface(x):
        return 76 + 6 * math.sin((x - 30) * math.pi / 26)

    inside = Art(256)
    inside.poly([(x, surface(x)) for x in range(0, 257, 3)] + [(256, 128), (0, 128)])
    sac = Art(256)
    for art in (sac,):
        pts = []
        for i in range(720):
            t = i * math.pi / 360
            k = 1 + 0.065 * math.sin(11 * t)
            pts.append((128 + 106 * k * math.cos(t), 64 + 49 * k * math.sin(t)))
        art.poly(pts)

    def person(art, v):
        art.dot(128, 46, 15, v)
        art.line([(128, 66), (131, 100)], 24, v)                  # chest, going under
        art.line([(122, 66), (96, 60), (84, 38)], 11, v)          # both arms still waving
        art.line([(134, 66), (160, 60), (172, 38)], 11, v)

    # the acid fills the bottom of the sac, and what is under it shows as a hole in it
    liquid = Image.composite(inside.img, Image.new("L", inside.img.size, OFF), sac.img)
    a.img.paste(ON, mask=liquid)
    dry = Art(256)
    person(dry, ON)
    above = Image.composite(dry.img, Image.new("L", dry.img.size, OFF), Image.eval(inside.img, lambda p: 255 - p))
    below = Image.composite(dry.img, Image.new("L", dry.img.size, OFF), inside.img)
    a.img.paste(ON, mask=above)
    a.img.paste(OFF, mask=below)
    a.d = ImageDraw.Draw(a.img)
    for x, y, r in ((60, 60, 6), (196, 52, 8), (206, 70, 4), (52, 66, 3.5)):
        a.dot(x, y, r)                                            # bubbles
    return a.done()


# ------------------------------------------------------------------ guns (muzzle to the right)

SHAPES = os.path.join(HERE, "shapes")


def shape(a, name, x0, y0, x1, y1, cut=True):
    """Put a gun's real outline (taken from the 3D model the game draws, tools/icons/shapes) into a box of the icon."""
    pic = Image.open(os.path.join(SHAPES, name + ".png")).convert("RGBA")
    k = min((x1 - x0) * SS / pic.width, (y1 - y0) * SS / pic.height)
    pic = pic.resize((max(1, round(pic.width * k)), max(1, round(pic.height * k))), Image.LANCZOS)
    ox = int(x0 * SS + ((x1 - x0) * SS - pic.width) / 2)
    oy = int(y0 * SS + ((y1 - y0) * SS - pic.height) / 2)
    ink = pic.getchannel("A")
    a.img.paste(ON, (ox, oy), ink)
    if cut:                                                              # the lines where its parts meet
        lines = pic.getchannel("R").point(lambda v: 255 if v > 100 else 0)
        a.img.paste(OFF, (ox, oy), lines)
    return ox / SS, oy / SS, pic.width / SS, pic.height / SS


def person(a, x, y, s=1.0, pose="stand"):
    """a little person; (x, y) is the middle of the body"""
    a.dot(x, y - 22 * s, 8 * s)
    a.line([(x, y - 12 * s), (x, y + 10 * s)], 9 * s)
    if pose == "stand":                                                  # arms up, startled
        a.line([(x - 3 * s, y - 8 * s), (x - 17 * s, y - 20 * s)], 5 * s)
        a.line([(x + 3 * s, y - 8 * s), (x + 17 * s, y - 20 * s)], 5 * s)
        a.line([(x - 3 * s, y + 8 * s), (x - 11 * s, y + 30 * s)], 6 * s)
        a.line([(x + 3 * s, y + 8 * s), (x + 11 * s, y + 30 * s)], 6 * s)
    else:                                                                # thrown, limbs flailing
        a.line([(x - 3 * s, y - 8 * s), (x - 20 * s, y + 2 * s)], 5 * s)
        a.line([(x + 3 * s, y - 8 * s), (x + 18 * s, y - 20 * s)], 5 * s)
        a.line([(x - 3 * s, y + 8 * s), (x - 18 * s, y + 24 * s)], 6 * s)
        a.line([(x + 3 * s, y + 8 * s), (x + 20 * s, y + 18 * s)], 6 * s)


def bolt(a, x0, y0, x1, y1, n=5, amp=7, w=3):
    """a jagged electric spark between two points"""
    pts = [(x0, y0)]
    for i in range(1, n):
        t = i / n
        off = amp if i % 2 else -amp
        nx, ny = -(y1 - y0), (x1 - x0)
        ln = math.hypot(nx, ny) or 1
        pts.append((x0 + (x1 - x0) * t + nx / ln * off, y0 + (y1 - y0) * t + ny / ln * off))
    pts.append((x1, y1))
    a.line(pts, w)


def glock():
    """the pistol, as the game draws it"""
    a = Art(256)
    shape(a, "glock", 14, 6, 242, 122)
    return a.done()


def rifle():
    """the assault rifle, as the game draws it"""
    a = Art(256)
    shape(a, "rifle", 2, 24, 254, 104)
    return a.done()


def beanbag():
    a = Art(512)
    a.poly([(8, 50), (58, 44), (142, 46), (156, 74), (118, 78), (20, 104), (8, 100)])    # stock
    a.box(140, 42, 254, 76, r=6)                                                         # receiver
    a.box(172, 50, 214, 60, OFF, r=3)                                                    # ejection port
    a.line([(176, 76), (180, 92), (210, 92), (216, 76)], 7)                              # trigger guard
    a.line([(194, 78), (190, 88)], 6)
    a.box(250, 42, 504, 56, r=3)                                                         # barrel
    a.box(250, 62, 446, 74, r=4)                                                         # shell tube
    a.box(296, 58, 394, 90, r=9)                                                         # pump
    for x in (312, 330, 348, 366):
        a.line([(x, 66), (x, 84)], 6, OFF)
    a.box(488, 32, 498, 44)                                                              # bead sight
    a.box(436, 54, 450, 66)                                                              # barrel clamp
    for x in (158, 182, 206):
        a.box(x, 24, x + 16, 40, r=4)                                                    # spare shells
    return a.done()


def taser():
    """the taser with its two prongs flying out at somebody, and electricity all through them"""
    a = Art(256)
    shape(a, "taser", 4, 30, 100, 100)
    person(a, 212, 64, 1.1)
    for dy, tip in ((-6, 56), (10, 70)):                                 # the two wires
        a.line([(98, 58 + dy), (140, 52 + dy * 1.6), (176, tip)], 2.5)
        a.dot(180, tip, 4)                                               # the barbs
    bolt(a, 190, 44, 232, 40, 4, 6, 3)
    bolt(a, 190, 82, 236, 88, 4, 6, 3)
    bolt(a, 206, 28, 206, 52, 3, 5, 3)
    bolt(a, 218, 78, 214, 108, 4, 5, 3)
    for k in range(5):                                                   # sparks at the gun's front
        ang = -0.9 + k * 0.45
        a.line([(104 + math.cos(ang) * 6, 60 + math.sin(ang) * 6), (104 + math.cos(ang) * 18, 60 + math.sin(ang) * 18)], 3)
    return a.done()


def car():
    """somebody being hit by a car"""
    a = Art(256)
    # the car, nose to the right
    a.box(18, 74, 168, 100, r=7)                                         # body
    a.poly([(48, 76), (66, 52), (124, 52), (148, 76)])                   # cabin
    a.poly([(72, 58), (84, 58), (84, 74), (64, 74)], OFF)                # windows
    a.poly([(92, 58), (120, 58), (134, 74), (92, 74)], OFF)
    for wx in (50, 140):
        a.dot(wx, 102, 15)
        a.dot(wx, 102, 7, OFF)
        a.dot(wx, 102, 3)
    a.box(160, 82, 172, 90, OFF, r=2)                                    # headlight
    # speed lines behind it
    for i, y in enumerate((64, 82, 98)):
        a.line([(2, y), (14 + i * 3, y)], 3)
    # the person, thrown up off the front
    person(a, 214, 52, 1.05, "fly")
    # the impact
    for k in range(9):
        ang = -1.1 + k * 0.4
        r0, r1 = 16, 26 if k % 2 else 32
        a.line([(176 + math.cos(ang) * r0, 80 + math.sin(ang) * r0), (176 + math.cos(ang) * r1, 80 + math.sin(ang) * r1)], 3)
    return a.done()


def fireworks():
    """a person in the middle of a big firework burst"""
    a = Art(256)
    person(a, 128, 78, 1.0)
    for cx, cy, r in ((52, 40, 30), (204, 36, 34), (128, 22, 20)):
        a.dot(cx, cy, 5)
        for k in range(12):
            ang = k * math.pi / 6
            r0, r1 = 9, r if k % 2 else r * 0.7
            a.line([(cx + math.cos(ang) * r0, cy + math.sin(ang) * r0), (cx + math.cos(ang) * r1, cy + math.sin(ang) * r1)], 3)
            a.dot(cx + math.cos(ang) * (r1 + 5), cy + math.sin(ang) * (r1 + 5), 3)
    for x in (60, 196):                                                  # rockets coming up
        a.line([(x, 118), (x, 92)], 4)
        a.poly([(x - 5, 92), (x + 5, 92), (x, 80)])
    return a.done()


def grenade50():
    """a little person with a ring of the little grenades going off all around them"""
    a = Art(256)
    cx = 128
    a.dot(cx, 36, 11)                                                    # head
    a.box(cx - 13, 50, cx + 13, 92, r=5)                                 # body
    a.line([(cx - 11, 56), (cx - 30, 80)], 7)                            # arms thrown up
    a.line([(cx + 11, 56), (cx + 30, 80)], 7)
    a.line([(cx - 6, 90), (cx - 12, 120)], 8)                            # legs
    a.line([(cx + 6, 90), (cx + 12, 120)], 8)
    spots = [(48, 40), (208, 40), (30, 92), (226, 92), (74, 112), (182, 112), (60, 66), (196, 66)]
    for x, y in spots:
        a.dot(x, y, 10)                                                  # a grenade
        a.box(x - 3, y - 15, x + 3, y - 9)                               # its top
        a.line([(x + 2, y - 15), (x + 9, y - 12)], 2.5)                  # lever
        a.dot(x - 3, y - 3, 3, OFF)                                      # a glint
        for k in range(8):                                               # the little explosion round it
            ang = k * math.pi / 4 + 0.4
            r0, r1 = 15, 21 if k % 2 else 25
            a.line([(x + math.cos(ang) * r0, y + math.sin(ang) * r0), (x + math.cos(ang) * r1, y + math.sin(ang) * r1)], 3)
    return a.done()


ICONS = {"car": car, "fireworks": fireworks, "grenade50": grenade50, "bite": bite, "digest": digest, "glock": glock, "rifle": rifle, "beanbag": beanbag, "taser": taser}


def main():
    os.makedirs(OUT, exist_ok=True)
    made = {}
    for name, draw in ICONS.items():
        img = draw()
        if name != "rifle":                                              # kill icons are about half this size in the feed
            img = img.resize((img.width // 2, img.height // 2), Image.LANCZOS)
        made[name] = img
        write_vtf(os.path.join(OUT, name + ".vtf"), img, compress=False, mipmaps=True)
        with open(os.path.join(OUT, name + ".vmt"), "w", newline="\n") as f:
            f.write('"UnlitGeneric"\n{\n\t"$basetexture" "tbmg/killicons/%s"\n\t"$translucent" "1"\n'
                    '\t"$vertexcolor" "1"\n\t"$vertexalpha" "1"\n\t"$ignorez" "1"\n}\n' % name)
    if len(sys.argv) > 1:
        preview(made, sys.argv[1])
    print("wrote", ", ".join(made), "to", os.path.normpath(OUT))


def preview(made, path):
    """big, then at about the size the kill feed draws them"""
    from PIL import ImageFont
    font = ImageFont.load_default(18)
    orange = (235, 25, 25)
    sheet = Image.new("RGB", (600, 20 + 150 * 4 + 40 + 40 * len(made) + 20), (38, 40, 44))
    d = ImageDraw.Draw(sheet)

    def put(img, x, y):
        sheet.paste(Image.new("RGB", img.size, orange), (x, y), img.getchannel("A"))

    y = 20
    for row in (("bite", "digest"), ("glock", "taser"), ("rifle",), ("beanbag",)):
        x = 20
        for n in row:
            img = made[n]
            d.text((x, y), n, fill=(235, 235, 235), font=font)
            put(img, x, y + 18)
            x += img.width + 40
        y += 150
    y += 10
    d.text((20, y), "size in the kill feed:", fill=(235, 235, 235), font=font)
    y += 30
    for n, img in made.items():
        small = img.resize((round(img.width * 32 / img.height), 32), Image.LANCZOS)
        d.text((20, y + 6), "Red Gang Member", fill=(255, 90, 60), font=font)
        put(small, 190, y)
        d.text((200 + small.width, y + 6), "michael", fill=(110, 190, 255), font=font)
        y += 40
    sheet.save(path)


if __name__ == "__main__":
    main()
