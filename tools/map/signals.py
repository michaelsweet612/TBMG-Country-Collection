"""Traffic lights built into the map: Half-Life 2's own signal head on a plain square pole, at the junctions of the two
main avenues only.  They are part of the map (no entities); which lamp is lit is drawn by the game's scripts, which
read where the lamps are from lua/autorun/sh_tbmg_mapdata.lua (written here by write_lua)."""
import os

CURB = 8
POLE = "metal/metalwall048a"
HEAD = "models/props_c17/traffic_light001a.mdl"     # 22 x 22 x 40, its middle is its origin
HEAD_UP = 128                                       # the middle of the head above the pavement


def junctions(ns, ew, avenue_x, avenue_y):
    """(x, y, half width of the north-south road, of the east-west road) for every junction on the two avenues"""
    out = []
    for x, w in ns:
        for y, h in ew:
            if x == avenue_x or y == avenue_y:
                out.append((x, y, w // 2, h // 2))
    return out


def build(v, spots):
    """puts the poles and heads in and returns [(x, y, [(lamp x, y, z, the way it faces, 1 east-west | 2 north-south)])]"""
    table = []
    for x, y, wx, wy in spots:
        posts = []
        # each approach: the post on the pavement to the driver's right, just short of the junction, facing back at them
        for px, py, face, phase in ((x - wx - 28, y - wy - 28, 180, 1), (x + wx + 28, y + wy + 28, 0, 1),
                                    (x + wx + 28, y - wy - 28, 270, 2), (x - wx - 28, y + wy + 28, 90, 2)):
            v.box(px - 3, py - 3, CURB, px + 3, py + 3, CURB + HEAD_UP - 20, POLE, detail=True, lm=64)
            v.ent("prop_static", origin="%d %d %d" % (px, py, CURB + HEAD_UP), angles="0 %d 0" % face, model=HEAD, solid=6, skin=0,
                  fademindist=3200, fademaxdist=4200)
            posts.append((px, py, CURB + HEAD_UP, face, phase))
        table.append((x, y, posts))
    return table


def write_lua(path, table, lamps, stops):
    lines = ["-- Written by tools/map/city.py when it builds tbmg_main_city.  Do not edit by hand.",
             "if SERVER then AddCSLuaFile() end", "", "TBMG_MAPDATA = {", "    signals = {"]
    for x, y, posts in table:
        lines.append("        { x = %d, y = %d, posts = {" % (x, y))
        lines += ["            { pos = Vector(%d, %d, %d), yaw = %d, phase = %d }," % p for p in posts]
        lines.append("        } },")
    lines += ["    },", "    stops = {"]
    lines += ["        { x = %d, y = %d, phase = %d }," % s for s in stops]
    lines += ["    },", "    lamps = {"]
    lines += ["        Vector(%d, %d, %d)," % p for p in lamps]
    lines += ["    },", "}", ""]
    text = "\n".join(lines)
    if not os.path.exists(path) or open(path, encoding="utf-8").read() != text:
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
