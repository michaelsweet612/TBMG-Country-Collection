"""Manual gate control lever model (models/tbmg/props/gate_lever.mdl).

Origin (0, 0, 0) sits right on the pivot axle; the handle extends along +X so rotating pitch in Source
tilts it cleanly between DOWN (+45 deg = CLOSED) and UP (-45 deg = OPEN).

usage: python lever.py
"""
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
REPO = os.path.dirname(os.path.dirname(HERE))
MAT = os.path.join(REPO, "materials", "models", "tbmg", "props")
OUT = os.path.join(REPO, "models", "tbmg", "props")
MODEL = "models/tbmg/props/gate_lever.mdl"


def _sheet():
    """256 x 256 sheet: left half = brushed dark steel, right half = bright industrial red grip."""
    im = Image.new("RGB", (256, 256), (76, 80, 86))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 127, 255), fill=(76, 80, 86))
    d.rectangle((48, 0, 127, 255), fill=(112, 116, 124))
    d.rectangle((128, 0, 255, 255), fill=(208, 28, 28))
    d.rectangle((196, 0, 255, 255), fill=(238, 62, 52))
    return im


def main():
    from meshlib import Mesh, outward, write_smd, blank_smd, write_phys_smd, cuboid, vmt
    import build

    os.makedirs(MAT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    build.write_vtf(os.path.join(MAT, "gate_lever.vtf"), _sheet().transpose(Image.FLIP_TOP_BOTTOM))
    vmt(os.path.join(MAT, "gate_lever.vmt"), "VertexLitGeneric", {"$basetexture": "models/tbmg/props/gate_lever", "$halflambert": 1})

    m = Mesh()
    # pivot axle collar at origin
    hub = Mesh()
    hub.box((0.0, 0.0, 0.0), (2.4, 3.6, 2.4), ("gate_lever", (0.12, 0.5)))
    outward(hub, lambda _: (0.0, 0.0, 0.0))
    m.extend(hub)
    # steel lever arm along +X
    arm = Mesh()
    arm.box((8.5, 0.0, 0.0), (7.5, 1.1, 1.1), ("gate_lever", (0.35, 0.5)))
    outward(arm, lambda _: (8.5, 0.0, 0.0))
    m.extend(arm)
    # bright red T-grip handle at tip (+X = 16.5)
    grip = Mesh()
    grip.box((16.8, 0.0, 0.0), (2.2, 4.4, 2.2), ("gate_lever", (0.75, 0.5)))
    outward(grip, lambda _: (16.8, 0.0, 0.0))
    m.extend(grip)

    work = os.path.join(build.WORK, "gate_lever")
    os.makedirs(work, exist_ok=True)
    write_smd(os.path.join(work, "body.smd"), m)
    blank_smd(os.path.join(work, "idle.smd"))
    write_phys_smd(os.path.join(work, "phys.smd"), [cuboid(-2.5, 19.5, -4.5, 4.5, -3.0, 3.0)])
    qc = [
        '$modelname "tbmg/props/gate_lever.mdl"',
        '$cdmaterials "models/tbmg/props/"',
        '$surfaceprop "metal"',
        '$body "body" "body.smd"',
        '$sequence "idle" "idle.smd"',
        '$collisionmodel "phys.smd"\n{\n\t$mass 12\n}',
    ]
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")
    r = subprocess.run([build.STUDIOMDL, "-game", build.GAME, "-nop4", os.path.join(work, "model.qc")],
                       capture_output=True, text=True, cwd=work)
    made = os.path.join(build.GAME, "models", "tbmg", "props")
    if r.returncode != 0 or not os.path.isfile(os.path.join(made, "gate_lever.mdl")):
        print(r.stdout[-2000:])
        raise SystemExit("studiomdl failed for gate_lever")
    for ext in build.EXTS + [".dx80.vtx", ".sw.vtx"]:
        src = os.path.join(made, "gate_lever" + ext)
        if os.path.isfile(src):
            if ext in build.EXTS:
                shutil.copyfile(src, os.path.join(OUT, "gate_lever" + ext))
            os.remove(src)
    print("gate_lever built")


if __name__ == "__main__":
    main()
