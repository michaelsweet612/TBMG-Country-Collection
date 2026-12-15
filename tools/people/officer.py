"""Paint the dark blue MCPD patrol uniform onto the metrocop's own texture (same method as swat.py).

Navy shirt and trousers, black gloves, belt and boots (with a yellow line along the side), and the head left the original grey. The shoulder patch, rank chevrons and badge are drawn
on top by cl_tbmg_vest.lua / cl_tbmg_swat_gear.lua.

Run:  python officer.py
"""
import os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import swat
from build import write_vtf

OUT = swat.OUT

NAVY = np.array((19, 27, 56), float)
swat.FABRIC = NAVY
swat.GLOVE, swat.KNUCKLE = (20, 20, 24), (38, 38, 44)
swat.BOOT, swat.SOLE, swat.LACE = (18, 18, 20), (8, 8, 9), (50, 50, 58)
_paint = swat.paint


YELLOW = np.array((238, 196, 40), float)
SHOE = 5.4                                                              # how high the black shoe comes


def paint(kind, P, J, lum):
    if kind == "neck":                                                  # the head and mask: the original grey, left alone
        col = np.ones((len(P), 3))
        col *= lum[:, None] * np.array((1.0, 1.0, 1.03))
        return col
    col = _paint(kind, P, J, lum)
    if kind in ("leg", "foot"):
        # navy trousers all the way down to the ankle, then low black shoes with a yellow line along each side
        side = "L" if P[:, 0].mean() > 0 else "R"
        thigh = J[f"Bip01_{side}_Thigh"]
        x, z = P[:, 0], P[:, 2]
        cuff = (z >= SHOE) & (z < 14.6)
        col[cuff] = NAVY * 0.8
        col[z < SHOE] = swat.BOOT
        col[z < 1.2] = swat.SOLE
        wide = np.abs(x - thigh[0])
        col[(z < SHOE - 0.6) & (z > 1.3) & (np.abs(z - 2.9) < 0.4) & (wide > 1.3)] = YELLOW
    return col


swat.paint = paint


def main():
    os.makedirs(OUT, exist_ok=True)
    write_vtf(os.path.join(OUT, "mcpd_police.vtf"), swat.bake())
    with open(os.path.join(OUT, "mcpd_police.vmt"), "w", newline="\n") as f:
        f.write('"VertexLitGeneric"\n{\n\t"$basetexture" "models/tbmg/people/mcpd_police"\n'
                '\t"$bumpmap" "models/police/metrocop_sheet_normal"\n\t"$halflambert" "1"\n}\n')
    print("painted the blue uniform")


if __name__ == "__main__":
    main()
