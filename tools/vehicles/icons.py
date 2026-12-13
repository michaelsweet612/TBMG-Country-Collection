"""Spawn menu pictures for the vehicles, rendered from the same meshes that get compiled."""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw
import preview
from catalog import VEHICLES
from heavy import AMB

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "materials", "entities")
CIVIL, EMS, POLICE = (26, 74, 82), (104, 24, 30), (24, 46, 100)
DOT = (52, 58, 72)
ICONS = [   # picture name, model, background, paint skin
    ("tbmg_civilian_car", "civilian", CIVIL, 1), ("tbmg_civilian_van", "van", CIVIL, 0), ("tbmg_crown_civ", "crown_civ", CIVIL, 3),
    ("tbmg_detective_car", "detective_car", CIVIL, 0), ("ent_tbmg_detective_car", "detective_car", CIVIL, 0),
    ("tbmg_armored_truck", "armored_truck", CIVIL, 0), ("tbmg_armored_tbmg", "armored_tbmg", CIVIL, 0),
    ("tbmg_armored_blinks", "armored_blinks", CIVIL, 0), ("tbmg_armored_lumis", "armored_lumis", CIVIL, 0),
    ("tbmg_charger_civ", "charger_civ", CIVIL, 0), ("tbmg_f150", "f150", CIVIL, 0), ("tbmg_rancher", "rancher", CIVIL, 0),
    ("tbmg_truck_driver", "semi_civ", CIVIL, 0), ("tbmg_truck_driver_peaceful", "semi_civ", CIVIL, 1),
    ("tbmg_ems_ambulance", "ambulance", EMS, 0), ("tbmg_fire_truck", "fire_truck", EMS, 0),
    ("tbmg_coroner_van", "coroner_van", POLICE, 0), ("ent_tbmg_coroner_van", "coroner_van", POLICE, 0),
    ("tbmg_mcpd_patrol_cruiser", "police", POLICE, 0), ("tbmg_mcpd_crown_vic", "police", POLICE, 0),
    ("tbmg_mcpd_foot_explorer", "foot_explorer", POLICE, 0), ("tbmg_mcpd_interceptor", "interceptor", POLICE, 0),
    ("tbmg_mcpd_pink_interceptor", "pink_interceptor", POLICE, 0), ("tbmg_mcpd_parking_car", "parking_enforce", POLICE, 0),
    ("tbmg_mcpd_police_van", "police_van", POLICE, 0), ("tbmg_mcpd_swat_van", "swat_van", POLICE, 0),
    ("tbmg_mcpd_semi", "semi_police", POLICE, 0), ("tbmg_taxi", "taxi", CIVIL, 0), ("tbmg_tanker", "tanker", CIVIL, 0),
    ("tbmg_dot_tow_truck", "tow_truck", DOT, 0), ("tbmg_dot_heavy_wrecker", "heavy_wrecker", DOT, 0),
    ("tbmg_dot_flatbed_ts", "flatbed_ts", DOT, 0), ("tbmg_dot_flatbed_mv", "flatbed_mv", DOT, 0), ("tbmg_dot_closure", "dot_truck", DOT, 0),
    ("tbmg_dot_closure_right", "dot_truck", DOT, 0), ("tbmg_dot_closure_both", "dot_truck", DOT, 0), ("tbmg_dot_closure_block", "dot_truck", DOT, 0),
]


def backdrop(rgb, n):
    y, x = np.mgrid[0:n, 0:n] / n - 0.5
    f = np.clip(1.35 - 1.5*np.hypot(x, y - 0.05), 0.35, 1.25)
    return np.array(rgb, float)[None, None, :] * f[:, :, None]


SIGNS = {"tbmg_dot_closure": "left", "tbmg_dot_closure_right": "right",
         "tbmg_dot_closure_both": "both", "tbmg_dot_closure_block": "block"}


def sign(im, kind):
    """The arrow board's pattern, big, in the corner of the picture."""
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((10, 10, 138, 66), 8, fill=(18, 19, 22), outline=(230, 232, 236), width=2)
    amber = (255, 176, 34)
    d.rectangle((28 if kind != "left" else 44, 32, 120 if kind != "right" else 104, 44), fill=amber)
    if kind in ("left", "both"):
        d.polygon([(22, 38), (52, 18), (52, 58)], fill=amber)
    if kind in ("right", "both"):
        d.polygon([(126, 38), (96, 18), (96, 58)], fill=amber)


def main():
    only = sys.argv[1:]
    for name, key, bg, skin in ICONS:
        if only and name not in only:
            continue
        v = VEHICLES[key]()
        v.paint = v.paint
        if skin:
            v.skins = v.skins[skin:] + v.skins[:skin]
        mesh = None
        if key == "tanker":                              # show the whole rig: a tractor hitched in front
            cab = preview.assemble(VEHICLES["semi_civ"](), extras=False)
            cab.tris = [t for t in cab.tris if t[0] != "decal"]
            mesh = preview.assemble(v)
            mesh.extend(cab.moved(lambda p: (p[0], p[1]+201, p[2])))
        im = preview.render(v, 38, 15, 768, 768, zoom=1.02, bg=backdrop(bg, 768), mesh=mesh)
        im = im.resize((256, 256), Image.LANCZOS)
        if name in SIGNS:
            sign(im, SIGNS[name])
        im.save(os.path.join(OUT, name + ".png"))
        print(name)


if __name__ == "__main__":
    main()
