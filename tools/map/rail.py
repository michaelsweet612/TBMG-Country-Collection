"""The TbMg guard rail: our own model and steel texture, used along the highway and its ramps.

Design space: the rail runs along X, 256 long and centred on the origin; z = 0 is the ground.
usage: python rail.py
"""
import os
import random
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
from meshlib import Mesh, write_smd, blank_smd, write_phys_smd, cuboid, vmt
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


def design():
    m = Mesh()
    for x in (-64, 64):                                                        # posts
        m.box((x, 0, 22), (3, 2.5, 22), "rail_steel")
        m.box((x, 0, 44.5), (3.6, 3.2, 0.8), "rail_steel")
    for side in (-1, 1):                                                       # a corrugated beam on both faces
        for z, lean in ((24.5, 35), (29.5, -35), (34.5, 35), (39.5, -35)):
            m.box((0, side * 4.6, z), (LENGTH / 2, 0.8, 3.1), "rail_steel", pitch=lean * side)
    # lay the picture along the rail (boxes on their own only take one spot of it)
    m.tris = [(mat, group, pos, [(p[0] / 128.0, (p[2] + p[1]) / 48.0) for p in pos]) for mat, group, pos, _ in m.tris]
    return m


def main():
    os.makedirs(MAT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    build.write_vtf(os.path.join(MAT, "rail_steel.vtf"), steel())
    vmt(os.path.join(MAT, "rail_steel.vmt"), "VertexLitGeneric",
        {"$basetexture": "models/tbmg/props/rail_steel", "$halflambert": 1, "$envmap": "env_cubemap", "$envmaptint": "[0.12 0.12 0.13]"})

    work = os.path.join(build.WORK, "guardrail")
    os.makedirs(work, exist_ok=True)
    write_smd(os.path.join(work, "body.smd"), design())
    blank_smd(os.path.join(work, "idle.smd"))
    # solid from the ground up, so that wheels cannot get under it
    write_phys_smd(os.path.join(work, "phys.smd"), [cuboid(-LENGTH / 2, LENGTH / 2, -5, 5, 0, 46)])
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
