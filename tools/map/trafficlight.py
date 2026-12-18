"""The traffic light: a pole on the pavement with its head held out over the lane.

Design space: +X = the way the traffic goes, +Y = out over the lane, z = 0 is the pavement.
usage: python trafficlight.py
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
MAT = os.path.join(REPO, "materials", "models", "tbmg", "props")
OUT = os.path.join(REPO, "models", "tbmg", "props")


def design():
    m = Mesh()
    metal, lens, yellow = "signal_metal", "signal_off", "signal_case"
    m.cyl((0, 0, 0), (0, 0, 5), 12, metal, n=12)
    m.cyl((0, 0, 5), (0, 0, 262), 5.5, metal, n=10, r1=4.4)
    m.cyl((0, 0, 256), (0, 184, 262), 3.6, metal, n=8)                    # the arm out over the lane
    m.tube([(0, 0, 222), (0, 34, 250), (0, 70, 258)], 1.8, metal, 6)
    m.box((0, 170, 232), (7, 10, 24), yellow, bevel=2)                    # the head
    for z in (246, 232, 218):
        m.box((-7.6, 170, z), (0.9, 5.6, 5.6), lens, bevel=0.8)            # lenses facing the driver
        m.box((-10.6, 170, z + 6.6), (3.4, 6.6, 0.7), metal)               # their hoods
    return m


def main():
    os.makedirs(MAT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    build.write_vtf(os.path.join(MAT, "white.vtf"), Image.new("RGBA", (8, 8), (255, 255, 255, 255)))
    base = "models/tbmg/props/white"
    vmt(os.path.join(MAT, "signal_metal.vmt"), "VertexLitGeneric",
        {"$basetexture": base, "$color2": "{52 56 62}", "$halflambert": 1, "$envmap": "env_cubemap", "$envmaptint": "[0.08 0.08 0.09]"})
    vmt(os.path.join(MAT, "signal_off.vmt"), "VertexLitGeneric", {"$basetexture": base, "$color2": "{20 20 22}"})
    vmt(os.path.join(MAT, "signal_case.vmt"), "VertexLitGeneric", {"$basetexture": base, "$color2": "{190 150 22}", "$halflambert": 1})
    work = os.path.join(build.WORK, "signal")
    os.makedirs(work, exist_ok=True)
    write_smd(os.path.join(work, "body.smd"), design())
    blank_smd(os.path.join(work, "idle.smd"))
    write_phys_smd(os.path.join(work, "phys.smd"), [cuboid(-6, 6, -6, 6, 0, 262)])
    qc = ['$modelname "tbmg/props/signal.mdl"', "$staticprop", '$cdmaterials "models/tbmg/props/"', '$surfaceprop "metal"',
          '$body "body" "body.smd"', '$sequence "idle" "idle.smd"', '$collisionmodel "phys.smd"\n{\n\t$mass 500\n}']
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")
    r = subprocess.run([build.STUDIOMDL, "-game", build.GAME, "-nop4", os.path.join(work, "model.qc")], capture_output=True, text=True, cwd=work)
    made = os.path.join(build.GAME, "models", "tbmg", "props")
    if r.returncode != 0 or not os.path.isfile(os.path.join(made, "signal.mdl")):
        print(r.stdout[-2000:])
        raise SystemExit("studiomdl failed")
    for ext in build.EXTS + [".dx80.vtx"]:
        src = os.path.join(made, "signal" + ext)
        if os.path.isfile(src):
            if ext != ".dx80.vtx":
                shutil.copyfile(src, os.path.join(OUT, "signal" + ext))
            os.remove(src)
    print("traffic light built")


if __name__ == "__main__":
    main()
