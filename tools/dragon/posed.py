"""Run the game's own pose code (autorun/sh_tbmg_juniper_rig.lua) and draw her in each act.

    python posed.py out.png [act ...]
"""
import os, sys
import numpy as np
from lupa.luajit21 import LuaRuntime
import preview
from sculpt import BONES, SCALE

REPO = os.path.dirname(os.path.dirname(preview.HERE))
ACTS = {"IDLE": 0, "CHASE": 1, "HOLD": 2, "GULP": 3, "STOMP": 4, "PIN": 5, "SIT": 6, "THROAT": 7, "SPIT": 8, "POTION": 9,
        "TALK": 10, "DOWN": 11, "REGULP": 12}


def rig():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("SERVER = false function AddCSLuaFile() end")
    for name, value in ACTS.items():
        lua.execute(f"JUNIPER_{name} = {value}")
    for f in ("sh_tbmg_juniper_bones.lua", "sh_tbmg_juniper_rig.lua"):
        lua.execute(open(os.path.join(REPO, "lua", "autorun", f), encoding="utf-8").read())
    lua.execute('''function POSE(act, t, now, walking, lick, bump)
        local turns, reach, extra = TBMG_JUNIPER_RIG.Pose(act, t, { now = now, walking = walking, lick = lick, bump = bump })
        return TBMG_JUNIPER_RIG.Solve(turns, reach), extra
    end''')
    return lua


def matrices(lua, act, t, now=10.0, walking=False, lick=None, bump=0.0):
    world, extra = lua.globals().POSE(ACTS[act], t, now, walking, lick, bump)
    return np.stack([np.array([world[n][i] for i in range(1, 13)]).reshape(3, 4) for n, _, _ in BONES])


class Posed(preview.Dragon):
    M = None

    def pose(self, bones=None):
        return self.M


def shot(dragon, lua, label, act, t, az=-40, el=8, dist=1000, target=(10, 0, 150), W=480, H=520, **kw):
    dragon.M = matrices(lua, act, t, **kw)
    extra = None
    if act in ("HOLD", "PIN", "POTION", "GULP") and not (act == "GULP" and t > 0.85):
        extra = victim(lua, act)
    return preview.label(preview.render(dragon, az=az, el=el, dist=dist, target=target, W=W, H=H, extra=extra), label)


def victim(lua, act):
    """a person-sized stand in where the game puts a held player"""
    R = lua.globals().TBMG_JUNIPER_RIG
    if act == "PIN":
        c, lying = np.array([R.PINNED[1] - 4, R.PINNED[2], 6.0]), True
    else:
        c, lying = np.array([R.HAND[1], R.HAND[2], R.HAND[3]], float), False

    def draw(project, depth, color, eye):
        parts = [((0, 0, -19), (6, 9, 17)), ((0, 0, 9), (6, 11, 13)), ((0, 0, 29), (7, 7, 8))]
        for off, (dx, dy, dz) in parts:
            o, h = np.array(off, float), np.array((dx, dy, dz), float)
            if lying:
                o, h = np.array((o[2], o[1], o[0])), np.array((h[2], h[1], h[0]))
            P = np.array([c + o + h * (sx, sy, sz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)])
            S, Z = project(P)
            H, W = depth.shape
            for face, shade in (((0, 1, 3, 2), .7), ((4, 6, 7, 5), 1.0), ((0, 4, 5, 1), .8), ((2, 3, 7, 6), .8), ((1, 5, 7, 3), 1.15), ((0, 2, 6, 4), .5)):
                for tri in ((face[0], face[1], face[2]), (face[0], face[2], face[3])):
                    p = S[list(tri)]
                    area = (p[1, 0] - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[1, 1] - p[0, 1]) * (p[2, 0] - p[0, 0])
                    if abs(area) < 1e-9:
                        continue
                    x0, x1 = max(int(p[:, 0].min()), 0), min(int(p[:, 0].max()) + 1, W - 1)
                    y0, y1 = max(int(p[:, 1].min()), 0), min(int(p[:, 1].max()) + 1, H - 1)
                    if x1 < x0 or y1 < y0:
                        continue
                    X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                    l0 = ((p[1, 0] - X) * (p[2, 1] - Y) - (p[1, 1] - Y) * (p[2, 0] - X)) / area
                    l1 = ((p[2, 0] - X) * (p[0, 1] - Y) - (p[2, 1] - Y) * (p[0, 0] - X)) / area
                    l2 = 1 - l0 - l1
                    inside = (l0 >= 0) & (l1 >= 0) & (l2 >= 0)
                    yy, xx = (Y[inside] - .5).astype(int), (X[inside] - .5).astype(int)
                    z = 1 / (l0[inside] / Z[tri[0]] + l1[inside] / Z[tri[1]] + l2[inside] / Z[tri[2]])
                    win = z < depth[yy, xx]
                    depth[yy[win], xx[win]] = z[win]
                    color[yy[win], xx[win]] = np.array((140, 136, 160)) * shade
    return draw


if __name__ == "__main__":
    lua, dragon = rig(), Posed()
    close = dict(dist=430, target=(70, -10, 190), W=480, H=520)
    imgs = [
        shot(dragon, lua, "idle", "IDLE", 1),
        shot(dragon, lua, "walking", "IDLE", 1, walking=True, az=-75),
        shot(dragon, lua, "chasing", "CHASE", 1, walking=True),
        shot(dragon, lua, "holding", "HOLD", 2, az=-55),
        shot(dragon, lua, "lick: reaching down", "HOLD", 2, az=-70, lick=0.25, **close),
        shot(dragon, lua, "lick: dragging up", "HOLD", 2, az=-70, lick=0.62, **close),
        shot(dragon, lua, "lick: front", "HOLD", 2, az=-20, lick=0.5, **close),
        shot(dragon, lua, "gulp", "GULP", 0.6, az=-60, **close),
        shot(dragon, lua, "gulp: going down", "GULP", 1.15, az=-60, **close),
        shot(dragon, lua, "throat: stuck", "THROAT", 1, az=-40, bump=1.0),
        shot(dragon, lua, "swallowing back", "REGULP", 0.75, az=-60),
        shot(dragon, lua, "spit out", "SPIT", 0.4, az=-60),
        shot(dragon, lua, "stomp", "STOMP", 0.38),
        shot(dragon, lua, "pinned", "PIN", 1, az=-55),
        shot(dragon, lua, "sitting", "SIT", 2),
        shot(dragon, lua, "talking", "TALK", 1.2),
        shot(dragon, lua, "potion", "POTION", 2.0, az=-35),
        shot(dragon, lua, "knocked out", "DOWN", 2, az=0),
    ]
    preview.sheet(imgs, 6, sys.argv[1])
    print("done")
