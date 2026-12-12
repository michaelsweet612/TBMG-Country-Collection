"""Spawn menu pictures for the vehicles, rendered from the same meshes that get compiled."""
import os
import sys
import numpy as np
from PIL import Image
import preview
from catalog import VEHICLES
from heavy import AMB

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "materials", "entities")
CIVIL, EMS, POLICE = (26, 74, 82), (104, 24, 30), (24, 46, 100)
ICONS = [   # picture name, model, background, paint skin
    ("tbmg_civilian_car", "civilian", CIVIL, 1), ("tbmg_civilian_van", "van", CIVIL, 0), ("tbmg_crown_civ", "crown_civ", CIVIL, 3),
    ("tbmg_charger_civ", "charger_civ", CIVIL, 0), ("tbmg_f150", "f150", CIVIL, 0), ("tbmg_rancher", "rancher", CIVIL, 0),
    ("tbmg_truck_driver", "semi_civ", CIVIL, 0), ("tbmg_truck_driver_peaceful", "semi_civ", CIVIL, 1),
    ("tbmg_ems_ambulance", "ambulance", EMS, 0), ("tbmg_fire_truck", "fire_truck", EMS, 0),
    ("tbmg_coroner_van", "coroner_van", POLICE, 0), ("ent_tbmg_coroner_van", "coroner_van", POLICE, 0),
    ("tbmg_mcpd_patrol_cruiser", "police", POLICE, 0), ("tbmg_mcpd_crown_vic", "police", POLICE, 0),
    ("tbmg_mcpd_foot_explorer", "foot_explorer", POLICE, 0), ("tbmg_mcpd_interceptor", "interceptor", POLICE, 0),
    ("tbmg_mcpd_pink_interceptor", "pink_interceptor", POLICE, 0), ("tbmg_mcpd_parking_car", "parking_enforce", POLICE, 0),
    ("tbmg_mcpd_police_van", "police_van", POLICE, 0), ("tbmg_mcpd_swat_van", "swat_van", POLICE, 0),
    ("tbmg_mcpd_semi", "semi_police", POLICE, 0),
]


def backdrop(rgb, n):
    y, x = np.mgrid[0:n, 0:n] / n - 0.5
    f = np.clip(1.35 - 1.5*np.hypot(x, y - 0.05), 0.35, 1.25)
    return np.array(rgb, float)[None, None, :] * f[:, :, None]


def main():
    only = sys.argv[1:]
    for name, key, bg, skin in ICONS:
        if only and name not in only:
            continue
        v = VEHICLES[key]()
        v.paint = v.paint
        if skin:
            v.skins = v.skins[skin:] + v.skins[:skin]
        im = preview.render(v, 38, 15, 768, 768, zoom=1.02, bg=backdrop(bg, 768))
        im.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))
        print(name)


if __name__ == "__main__":
    main()
