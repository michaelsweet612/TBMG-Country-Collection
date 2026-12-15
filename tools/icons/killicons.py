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

def glock():
    a = Art(256)
    a.box(44, 18, 222, 52, r=5)                                                  # slide
    a.box(58, 8, 72, 20)                                                         # rear sight
    a.box(204, 8, 214, 20)                                                       # front sight
    a.box(214, 28, 228, 42)                                                      # muzzle
    for x in (62, 72, 82):
        a.line([(x, 24), (x - 4, 46)], 4, OFF)                                   # slide serrations
    a.box(124, 24, 158, 34, OFF, r=2)                                            # ejection port
    a.poly([(52, 55), (210, 55), (210, 70), (148, 72), (116, 72), (52, 66)])     # frame and rail
    a.poly([(104, 70), (156, 70), (150, 94), (138, 100), (100, 100)])            # trigger guard
    a.poly([(112, 72), (144, 72), (140, 88), (132, 91), (106, 91)], OFF)
    a.line([(126, 70), (122, 84)], 6)                                            # trigger
    a.poly([(54, 62), (108, 62), (90, 118), (38, 118), (44, 92), (38, 70)])      # grip
    a.poly([(36, 114), (92, 114), (89, 124), (33, 124)])                         # magazine floor
    return a.done()


def rifle():
    a = Art(512)
    a.poly([(8, 44), (30, 40), (112, 44), (112, 68), (78, 70), (30, 96), (8, 96)])   # stock
    a.poly([(42, 62), (84, 54), (84, 60), (42, 80)], OFF)
    a.box(108, 48, 150, 62)                                                          # buffer tube
    a.box(144, 40, 262, 72, r=4)                                                     # receiver
    a.poly([(166, 70), (192, 70), (178, 116), (150, 112)])                           # pistol grip
    a.line([(194, 72), (196, 88), (218, 88), (222, 72)], 6)                          # trigger guard
    a.poly([(226, 70), (262, 70), (272, 96), (286, 122), (254, 126), (238, 98)])     # curved magazine
    a.box(260, 42, 392, 68, r=3)                                                     # handguard
    for x in (278, 308, 338, 368):
        a.box(x, 50, x + 16, 58, OFF, r=3)
    a.box(154, 30, 388, 40)                                                          # top rail
    a.box(168, 8, 210, 30, r=6)                                                      # magnifier
    a.box(228, 4, 274, 30, r=5)                                                      # red dot
    a.box(236, 11, 266, 22, OFF, r=3)
    a.box(390, 48, 452, 60)                                                          # barrel
    a.box(378, 30, 388, 44)                                                          # front sight
    a.box(448, 42, 506, 66, r=8)                                                     # suppressor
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
    a = Art(256)
    a.poly([(30, 30), (54, 18), (196, 18), (206, 26), (206, 64), (138, 68), (40, 66), (30, 56)])   # body
    a.box(204, 20, 232, 66, r=5)                                                  # cartridge block
    a.box(216, 28, 226, 38, OFF, r=2)                                             # two barbs
    a.box(216, 48, 226, 58, OFF, r=2)
    a.box(64, 8, 84, 20)                                                          # safety
    a.line([(76, 34), (170, 34)], 7, OFF)                                         # side stripe
    a.line([(128, 66), (134, 92), (112, 98), (94, 96)], 8)                        # trigger guard
    a.line([(114, 68), (110, 82)], 7)
    a.poly([(42, 62), (100, 62), (82, 118), (28, 118), (36, 90)])                 # grip
    a.poly([(26, 112), (86, 112), (83, 124), (24, 124)])                          # battery
    # the arc it throws
    a.line([(234, 32), (246, 26), (240, 40), (254, 36)], 5)
    a.line([(234, 56), (248, 52), (242, 66), (254, 70)], 5)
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


ICONS = {"grenade50": grenade50, "bite": bite, "digest": digest, "glock": glock, "rifle": rifle, "beanbag": beanbag, "taser": taser}


def main():
    os.makedirs(OUT, exist_ok=True)
    made = {}
    for name, draw in ICONS.items():
        made[name] = img = draw()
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
    orange = (255, 80, 0)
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
