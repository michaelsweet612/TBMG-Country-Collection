"""The TbMg street light: a model of its own, used by the city map and the spawnable entity.

Design space: +X = the way the arm reaches, z = 0 is the pavement. Skin 0 = lamp off, skin 1 = lit.
usage: python lamp.py
"""
import os
import shutil
import subprocess
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
from meshlib import Mesh, write_smd, blank_smd, write_phys_smd, cuboid, vmt
import build

REPO = os.path.dirname(os.path.dirname(HERE))
MODEL_REL = "models/tbmg/props"
MAT = os.path.join(REPO, "materials", "models", "tbmg", "props")
OUT = os.path.join(REPO, "models", "tbmg", "props")
HEIGHT = 300
HEAD = (96.0, 0.0, 316.0)          # middle of the lamp head; the light comes from just under it


def design():
    m = Mesh()
    metal, lens = "lamp_metal", "lamp_lens"
    m.cyl((0, 0, 0), (0, 0, 5), 13, metal, n=12)                       # base plate
    m.cyl((0, 0, 5), (0, 0, 40), 9, metal, n=12, r1=8)                 # the hatch section
    m.cyl((0, 0, 40), (0, 0, HEIGHT), 7, metal, n=10, r1=4.2)          # tapering pole
    m.cyl((0, 0, 40), (0, 0, 43), 9.6, metal, n=12)
    m.cyl((0, 0, HEIGHT - 4), (0, 0, HEIGHT + 4), 5.4, metal, n=10)
    arm = [(0, 0, HEIGHT), (10, 0, HEIGHT + 16), (30, 0, HEIGHT + 23), (56, 0, HEIGHT + 22), (82, 0, HEIGHT + 18)]
    m.tube(arm, 3.3, metal, 8)
    m.tube([(0, 0, HEIGHT - 34), (20, 0, HEIGHT + 4), (40, 0, HEIGHT + 21)], 1.6, metal, 6)   # brace
    x, y, z = HEAD
    m.box((x, y, z), (20, 10.5, 3.6), metal, bevel=2.6)                 # flat modern head
    m.box((x - 16, y, z + 1.4), (6, 6, 2.8), metal, bevel=1.6)
    m.box((x + 2, y, z - 3.9), (14, 7.6, 0.9), lens, bevel=0.5)         # the glass underneath
    return m


def main():
    os.makedirs(MAT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    white = Image.new("RGBA", (8, 8), (255, 255, 255, 255))
    build.write_vtf(os.path.join(MAT, "white.vtf"), white)
    base = "models/tbmg/props/white"
    vmt(os.path.join(MAT, "lamp_metal.vmt"), "VertexLitGeneric",
        {"$basetexture": base, "$color2": "{52 56 62}", "$halflambert": 1, "$envmap": "env_cubemap", "$envmaptint": "[0.08 0.08 0.09]"})
    vmt(os.path.join(MAT, "lamp_lens.vmt"), "VertexLitGeneric", {"$basetexture": base, "$color2": "{170 176 184}", "$halflambert": 1})
    vmt(os.path.join(MAT, "lamp_lit.vmt"), "UnlitGeneric", {"$basetexture": base, "$color2": "{255 232 178}"})

    work = os.path.join(build.WORK, "street_lamp")
    os.makedirs(work, exist_ok=True)
    write_smd(os.path.join(work, "body.smd"), design())
    blank_smd(os.path.join(work, "idle.smd"))
    write_phys_smd(os.path.join(work, "phys.smd"), [cuboid(-6, 6, -6, 6, 0, HEIGHT)])
    qc = ['$modelname "tbmg/props/street_lamp.mdl"', "$staticprop", '$cdmaterials "models/tbmg/props/"',
          '$surfaceprop "metal"', '$body "body" "body.smd"',
          '$texturegroup "skinfamilies"\n{\n\t{ "lamp_lens" }\n\t{ "lamp_lit" }\n}',
          '$sequence "idle" "idle.smd"', '$collisionmodel "phys.smd"\n{\n\t$mass 800\n}']
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")
    r = subprocess.run([build.STUDIOMDL, "-game", build.GAME, "-nop4", os.path.join(work, "model.qc")], capture_output=True, text=True, cwd=work)
    made = os.path.join(build.GAME, "models", "tbmg", "props")
    if r.returncode != 0 or not os.path.isfile(os.path.join(made, "street_lamp.mdl")):
        print(r.stdout[-2000:])
        raise SystemExit("studiomdl failed")
    for ext in build.EXTS:
        src = os.path.join(made, "street_lamp" + ext)
        if os.path.isfile(src):
            shutil.copyfile(src, os.path.join(OUT, "street_lamp" + ext))
            os.remove(src)          # a copy left in the game folder would override the addon's
    leftover = os.path.join(made, "street_lamp.dx80.vtx")
    if os.path.isfile(leftover):
        os.remove(leftover)
    print("street lamp built")


if __name__ == "__main__":
    main()
