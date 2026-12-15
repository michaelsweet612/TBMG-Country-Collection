"""Paint the dark blue MCPD patrol uniform onto the metrocop's own texture (same method as swat.py).

Navy shirt, black trousers with a thin yellow stripe down the thick part of each outer leg, black gloves and shoes, and the head left the original grey. The shoulder patch, rank chevrons and badge are drawn
on top by cl_tbmg_vest.lua / cl_tbmg_swat_gear.lua.

Run:  python officer.py
"""
import os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hl2mdl
import swat
from build import write_vtf

OUT = swat.OUT

NAVY = np.array((19, 27, 56), float)
swat.FABRIC = NAVY
swat.GLOVE, swat.KNUCKLE = (20, 20, 24), (38, 38, 44)
swat.BOOT, swat.SOLE, swat.LACE = (18, 18, 20), (8, 8, 9), (50, 50, 58)
_paint = swat.paint


YELLOW = np.array((238, 196, 40), float)
TROUSER = np.array((20, 21, 25), float)
SHOE = 5.4                                                              # how high the black shoe comes
STRIPE = 0.55                                                           # width of the yellow stripe down each leg

_model = hl2mdl.Model("models/police")
_names = [n.replace("ValveBiped.", "") for n, _ in _model.bones]


# how wide the leg is (half width) at a few heights, and where its middle sits; measured off the model
LEG_Z    = np.array((0.0, 6.0, 15.0, 18.0, 24.0, 34.0))
LEG_HALF = np.array((2.6, 2.2, 2.6, 3.3, 3.6, 3.9))
LEG_MID, LEG_Y = 4.05, -0.5


def paint(kind, P, J, lum):
    if kind == "neck":                                                  # the head and mask: the original grey, left alone
        col = np.ones((len(P), 3))
        col *= lum[:, None] * np.array((1.0, 1.0, 1.03))
        return col
    col = _paint(kind, P, J, lum)
    if kind in ("leg", "foot"):
        # black trousers with a yellow stripe down the outside of each leg, and black shoes
        side = "L" if P[:, 0].mean() > 0 else "R"
        x, y, z = P[:, 0], P[:, 1], P[:, 2]
        shade = np.clip(col.mean(axis=1) / 30.0, 0.55, 1.7)[:, None]    # keep the folds and pockets
        col = TROUSER * shade
        col[z < SHOE] = swat.BOOT
        col[z < 1.2] = swat.SOLE
        outward = 1 if side == "L" else -1
        beyond = (x - outward * LEG_MID) * outward                      # how far out from the middle of the leg
        reach = np.interp(z, LEG_Z, LEG_HALF)
        stripe = ((z >= 15.5) & (z < 33.0) & (beyond > reach - STRIPE) & (np.abs(y - LEG_Y) < 2.0))
        col[stripe] = YELLOW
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
