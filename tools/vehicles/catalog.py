"""Every model the generator builds."""
from cars import *
from heavy import *
from armored import armored
import meshlib

CIV_CROWN = [(20, 22, 26), (232, 234, 236), (150, 156, 166), (92, 18, 28), (30, 48, 86)]
CIV_CHARGER = [(18, 19, 22), (244, 150, 196), (168, 24, 30), (30, 80, 170), (110, 116, 124)]

GETAWAY = [(195, 36, 36), (215, 110, 28), (200, 175, 34), (42, 148, 72), (150, 44, 170), (185, 185, 195)]

def optimized(make, key):
    """the same vehicle built lighter, for the optimized map's own traffic"""
    meshlib.DETAIL = 0.45
    try:
        v = make()
    finally:
        meshlib.DETAIL = 1.0
    v.key, v.detail = key, 0.45
    return v


VEHICLES = {
    "police": lambda: crown("police"),
    "parking_enforce": lambda: crown("parking_enforce", parking=True),
    "crown_civ": lambda: crown("crown_civ", police=False, skins=CIV_CROWN),
    "pink_interceptor": lambda: charger("pink_interceptor"),
    "charger_civ": lambda: charger("charger_civ", police=False, skins=CIV_CHARGER),
    "suspect": lambda: charger("suspect", police=False, skins=GETAWAY),
    "interceptor": lambo,
    "foot_explorer": explorer,
    "civilian": sedan,
    "f150": lambda: pickup("f150"),
    "rancher": lambda: pickup("rancher", True),
    "van": lambda: express("van"),
    "police_van": lambda: express("police_van", police=True),
    "coroner_van": lambda: express("coroner_van", coroner=True),
    "swat_van": bearcat,
    "armored_truck": armored,
    "armored_tbmg": lambda: armored("armored_tbmg", "tbmg"),
    "armored_blinks": lambda: armored("armored_blinks", "blinks"),
    "armored_lumis": lambda: armored("armored_lumis", "lumis"),
    "ambulance": ambulance,
    "fire_truck": firetruck,
    "semi_police": lambda: semi("semi_police", True),
    "semi_civ": lambda: semi("semi_civ"),
    "trailer": trailer,
    "tanker": tanker,
    "tanker_wreck": lambda: tanker(True),
    "tow_truck": towtruck,
    "flatbed_ts": lambda: rollback("flatbed_ts"),
    "flatbed_mv": lambda: rollback("flatbed_mv"),
    "heavy_wrecker": heavywrecker,
    "dot_truck": lambda: pickup("dot_truck", dot=True),
    "taxi": lambda: crown("taxi", police=False, taxi=True, skins=[(245, 186, 14)]),
    "detective_car": lambda: crown("detective_car", police=False, detective=True),
    "opt_sedan": lambda: optimized(sedan, "opt_sedan"),
    "opt_crown": lambda: optimized(lambda: crown("crown_civ", police=False, skins=CIV_CROWN), "opt_crown"),
    "opt_pickup": lambda: optimized(lambda: pickup("f150"), "opt_pickup"),
    "opt_van": lambda: optimized(lambda: express("van"), "opt_van"),
}
EXTRAS = {"dot_board": dot_board, "stretcher": stretcher, "stretcher_low": lambda: stretcher(True), "heart_monitor": heart_monitor, "amb_inside": amb_inside, "amb_door_l": lambda: amb_door(-1), "amb_door_r": lambda: amb_door(1), "body_bag": body_bag}
