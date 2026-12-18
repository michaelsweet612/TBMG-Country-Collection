"""The TbMg guard rail: our own model and steel texture, used along the highway and its ramps.

Design space: the rail runs along X, 256 long and centred on the origin; z = 0 is the ground.
usage: python rail.py
"""
import math
import os
import random
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
from meshlib import Mesh, write_smd, blank_smd, write_phys_smd, cuboid, vmt, outward
import build

REPO = os.path.dirname(os.path.dirname(HERE))
MAT = os.path.join(REPO, "materials", "models", "tbmg", "props")
OUT = os.path.join(REPO, "models", "tbmg", "props")
LENGTH = 256


def steel():
    """galvanised steel: a mottled grey with faint runs of rain and a little rust; it repeats left to right"""
    rng = random.Random(7)
    im = Image.new("RGB", (256, 256), (156, 160, 164))
    d = ImageDraw.Draw(im)
    for _ in range(2600):
        x, y, r = rng.randrange(256), rng.randrange(256), rng.randint(1, 6)
        g = rng.randint(138, 182)
        for ox in (-256, 0, 256):
            d.ellipse((x + ox - r, y - r, x + ox + r, y + r), fill=(g, g + 3, g + 7))
    for _ in range(90):
        x, y = rng.randrange(256), rng.randrange(256)
        d.line((x, y, x, y + rng.randint(12, 60)), fill=(128, 130, 132), width=rng.randint(1, 2))
    for _ in range(140):
        x, y = rng.randrange(256), rng.randrange(256)
        d.point((x, y), fill=(132, 92, 62))
    return im.filter(ImageFilter.GaussianBlur(0.6))


# the beam's shape seen end on, bottom to top: (how far out towards the road, height) - two ridges and a valley
PROFILE = [(1.0, 24.0), (4.6, 27.0), (4.6, 28.8), (1.6, 32.0), (4.6, 35.2), (4.6, 37.0), (1.0, 40.0)]
THICK = 0.8
PIECE = 64                                   # the picture repeats along the beam this often


def design():
    """+Y is the road side.  The beam is a thin pressed sheet, seen (and textured) from both sides; the posts
    stand behind it with a dark spacer block between, and a yellow reflector on top of each."""
    m = Mesh()

    def block(centre, half, mat):
        """a box with every face turned outwards, so that it is lit properly"""
        one = Mesh()
        one.box(centre, half, mat)
        outward(one, lambda _: centre)
        m.extend(one)
    for x in (-64, 64):
        block((x, -5.0, 21), (2.2, 0.5, 21), "rail_steel")              # the post: an H of three plates
        block((x - 2.2, -5.0, 21), (0.5, 2.6, 21), "rail_steel")
        block((x + 2.2, -5.0, 21), (0.5, 2.6, 21), "rail_steel")
        block((x, -1.4, 32), (2.4, 1.9, 7.5), "rail_block")            # the spacer
        block((x, -5.0, 42.6), (2.8, 3.0, 0.6), "rail_reflect")         # the cap with its reflector
    for i in range(int(LENGTH / PIECE)):
        x0, x1 = -LENGTH / 2 + i * PIECE, -LENGTH / 2 + (i + 1) * PIECE
        m.new_group()
        run = 0.0
        for (ya, za), (yb, zb) in zip(PROFILE, PROFILE[1:]):
            step = math.hypot(yb - ya, zb - za) / 24.0
            uv = [(0, run), (1, run), (1, run + step), (0, run + step)]
            front = [(x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb)]
            back = [(x, y - THICK, z) for x, y, z in front]
            m.quad(front[0], front[3], front[2], front[1], "rail_steel", [uv[0], uv[3], uv[2], uv[1]])
            m.quad(back[0], back[1], back[2], back[3], "rail_steel", uv)
            run += step
        for y, z in (PROFILE[0], PROFILE[-1]):                           # its rolled edges
            m.quad((x0, y, z), (x1, y, z), (x1, y - THICK, z), (x0, y - THICK, z), "rail_steel", [(0, 0), (1, 0), (1, 0.05), (0, 0.05)])
    for x in (-96, -32, 32, 96):                                         # bolt heads
        block((x, 2.2, 32), (0.9, 0.6, 0.9), "rail_steel")
    return m


def main():
    os.makedirs(MAT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    build.write_vtf(os.path.join(MAT, "rail_steel.vtf"), steel())
    vmt(os.path.join(MAT, "rail_steel.vmt"), "VertexLitGeneric",
        {"$basetexture": "models/tbmg/props/rail_steel", "$halflambert": 1, "$nocull": 1, "$envmap": "env_cubemap", "$envmaptint": "[0.12 0.12 0.13]"})

    build.write_vtf(os.path.join(MAT, "white.vtf"), Image.new("RGBA", (8, 8), (255, 255, 255, 255)))
    for name, colour in (("rail_block", "{46 46 48}"), ("rail_reflect", "{240 190 30}")):
        vmt(os.path.join(MAT, name + ".vmt"), "VertexLitGeneric",
            {"$basetexture": "models/tbmg/props/white", "$color2": colour, "$halflambert": 1, "$nocull": 1})

    work = os.path.join(build.WORK, "guardrail")
    os.makedirs(work, exist_ok=True)
    write_smd(os.path.join(work, "body.smd"), design())
    blank_smd(os.path.join(work, "idle.smd"))
    # solid from the ground up, so that wheels cannot get under it
    write_phys_smd(os.path.join(work, "phys.smd"), [cuboid(-LENGTH / 2, LENGTH / 2, -7, 5, 0, 43)])
    qc = ['$modelname "tbmg/props/guardrail.mdl"', "$staticprop", '$cdmaterials "models/tbmg/props/"', '$surfaceprop "metal"',
          '$body "body" "body.smd"', '$sequence "idle" "idle.smd"', '$collisionmodel "phys.smd"\n{\n\t$mass 600\n}']
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")
    r = subprocess.run([build.STUDIOMDL, "-game", build.GAME, "-nop4", os.path.join(work, "model.qc")], capture_output=True, text=True, cwd=work)
    made = os.path.join(build.GAME, "models", "tbmg", "props")
    if r.returncode != 0 or not os.path.isfile(os.path.join(made, "guardrail.mdl")):
        print(r.stdout[-2000:])
        raise SystemExit("studiomdl failed")
    for ext in build.EXTS:
        src = os.path.join(made, "guardrail" + ext)
        if os.path.isfile(src):
            shutil.copyfile(src, os.path.join(OUT, "guardrail" + ext))
            os.remove(src)          # a copy left in the game folder would override the addon's
    leftover = os.path.join(made, "guardrail.dx80.vtx")
    if os.path.isfile(leftover):
        os.remove(leftover)
    print("guard rail built")


if __name__ == "__main__":
    main()
