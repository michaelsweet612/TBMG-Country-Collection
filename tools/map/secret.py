"""The orange room nobody is meant to find: a plain box buried under the city, with no way in but flying
through the ground. Five switches, each with a red lamp (off) and a green one (on).
What they do is in lua/autorun/server/sv_tbmg_secretroom.lua."""
from vmf import board

X0, Y0, X1, Y1 = 1760, 760, 2240, 1180          # inside of the room
Z0, Z1, WALL = -860, -660, 16
ORANGE = "tbmg/map/orange"
SWITCHES = ("traffic", "snow", "rain", "chaos", "night")


def build(v):
    for r in ((X0 - WALL, Y0 - WALL, Z0 - WALL, X1 + WALL, Y1 + WALL, Z0), (X0 - WALL, Y0 - WALL, Z1, X1 + WALL, Y1 + WALL, Z1 + WALL),
              (X0 - WALL, Y0 - WALL, Z0, X0, Y1 + WALL, Z1), (X1, Y0 - WALL, Z0, X1 + WALL, Y1 + WALL, Z1),
              (X0, Y0 - WALL, Z0, X1, Y0, Z1), (X0, Y1, Z0, X1, Y1 + WALL, Z1)):
        v.box(*r, ORANGE, lm=64)
    for i, name in enumerate(SWITCHES):
        x = X0 + 56 + i * 92
        with v.group("func_button", targetname="tbmg_sw_" + name, spawnflags=1025, wait=0.5, movedir="0 0 0"):
            v.box(x - 18, Y1 - 10, Z0 + 46, x + 18, Y1, Z0 + 82, "tbmg/map/switch")
        board(v, "tbmg/map/sw_" + name, x, Y1 - 2, Z0 + 122, 84, 21, "s")
        for colour, dx, off in (("red", -14, False), ("green", 14, True)):
            v.box(x + dx - 9, Y1 - 4, Z0 + 92, x + dx + 9, Y1, Z0 + 110, "tbmg/map/lamp_%s_dim" % colour, detail=True)
            with v.group("func_brush", targetname="tbmg_lamp_%s_%s" % (name, colour), Solidity=1, StartDisabled=int(off),
                         disableshadows=1):
                v.box(x + dx - 7, Y1 - 7, Z0 + 94, x + dx + 7, Y1 - 4, Z0 + 108, "tbmg/map/lamp_%s" % colour)
    v.ent("light", origin="%d %d %d" % ((X0 + X1) // 2, (Y0 + Y1) // 2, Z1 - 30), _light="255 240 220 140", _quadratic_attn=1,
          _fifty_percent_distance=200, _zero_percent_distance=600)
