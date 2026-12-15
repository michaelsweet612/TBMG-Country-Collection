"""Draw the game's own stomach shape (autorun/sh_tbmg_flesh.lua) from the inside.

    python preview_flesh.py out.png
"""
import os
import sys

import numpy as np
from lupa.luajit21 import LuaRuntime
from PIL import Image, ImageDraw

import flesh

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))


def chamber():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("SERVER = false CLIENT = false function AddCSLuaFile() end")
    lua.execute(open(os.path.join(REPO, "lua", "autorun", "sh_tbmg_flesh.lua"), encoding="utf-8").read())
    tris = lua.eval("TBMG_FLESH.Chamber(TBMG_FLESH.COMBAT)")
    n = len(tris)
    keys = ("x", "y", "z", "u", "v", "r", "g", "b", "shine")
    cache, out = {}, np.zeros((n, len(keys)))
    for i in range(n):
        v = tris[i + 1]
        key = (v.x, v.y, v.z, v.u, v.v)
        if key not in cache:
            cache[key] = [v[k] for k in keys]
        out[i] = cache[key]
    return out.reshape(-1, 3, len(keys))


def sample(tex, u, v):
    h, w = tex.shape[:2]
    x, y = (u % 1) * w - 0.5, (v % 1) * h - 0.5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    a, b = tex[y0 % h, x0 % w], tex[y0 % h, (x0 + 1) % w]
    c, d = tex[(y0 + 1) % h, x0 % w], tex[(y0 + 1) % h, (x0 + 1) % w]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def clip(poly, near=2.0):
    out = []
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        if a[2] >= near:
            out.append(a)
        if (a[2] >= near) != (b[2] >= near):
            t = (near - a[2]) / (b[2] - a[2])
            out.append(a + (b - a) * t)
    return out


def render_parts(parts, textures, eye, target, fov=95, W=960, H=600):
    """parts = [(triangles (n,3,9), "wall" | "add" | "alpha", texture name)], drawn in that order of kind"""
    eye, target = np.array(eye, float), np.array(target, float)
    f = target - eye
    f /= np.linalg.norm(f)
    r = np.cross(f, (0, 0, 1))
    r /= np.linalg.norm(r)
    up = np.cross(r, f)
    focal = W / 2 / np.tan(np.radians(fov) / 2)
    depth = np.full((H, W), np.inf)
    color = np.zeros((H, W, 3))

    def draw(tri, mode, tex, alpha=1.0, write=True):
        # camera space: x right, y up, z forward; then the rest of the attributes
        P = tri[:, :3] - eye
        V = np.concatenate([np.stack([P @ r, P @ up, P @ f], 1), tri[:, 3:]], 1)
        poly = clip(list(V))
        for k in range(1, len(poly) - 1):
            q = np.array([poly[0], poly[k], poly[k + 1]])
            z = q[:, 2]
            sx, sy = W / 2 + q[:, 0] / z * focal, H / 2 - q[:, 1] / z * focal
            area = (sx[1] - sx[0]) * (sy[2] - sy[0]) - (sy[1] - sy[0]) * (sx[2] - sx[0])
            if abs(area) < 1e-9:
                continue
            x0, x1 = max(int(sx.min()), 0), min(int(sx.max()) + 1, W - 1)
            y0, y1 = max(int(sy.min()), 0), min(int(sy.max()) + 1, H - 1)
            if x1 < x0 or y1 < y0:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            l0 = ((sx[1] - X) * (sy[2] - Y) - (sy[1] - Y) * (sx[2] - X)) / area
            l1 = ((sx[2] - X) * (sy[0] - Y) - (sy[2] - Y) * (sx[0] - X)) / area
            l2 = 1 - l0 - l1
            inside = (l0 >= -1e-6) & (l1 >= -1e-6) & (l2 >= -1e-6)
            if not inside.any():
                continue
            yy, xx = (Y[inside] - .5).astype(int), (X[inside] - .5).astype(int)
            w = np.stack([l0[inside] / z[0], l1[inside] / z[1], l2[inside] / z[2]], 1)
            zz = 1 / w.sum(1)
            win = zz < depth[yy, xx] + (0.05 if mode == "add" else 0)
            if not win.any():
                continue
            yy, xx, w, zz = yy[win], xx[win], w[win] * zz[win][:, None], zz[win]
            at = w @ q[:, 3:]                                       # u v r g b shine
            t = sample(tex, at[:, 0], at[:, 1])
            if mode == "wall":
                color[yy, xx] = t[:, :3] * at[:, 2:5] / 255
                depth[yy, xx] = zz
            elif mode == "add":
                color[yy, xx] += t[:, :3] * at[:, 5:6]
            else:
                a = t[:, 3:4] / 255 * at[:, 5:6]
                color[yy, xx] = color[yy, xx] * (1 - a) + t[:, :3] * at[:, 2:5] / 255 * a

    for kind in ("wall", "add", "alpha"):
        for tris, mode, tex in parts:
            if mode == kind:
                for tri in tris:
                    draw(tri, mode, textures[tex])
    return np.clip(color, 0, 255).astype(np.uint8)


def combat_parts(tris):
    gl = tris.copy()
    gl[:, :, 3], gl[:, :, 4] = gl[:, :, 3] * 1.7 + 0.31, gl[:, :, 4] * 1.7 + 0.53
    pool = []
    for layer, lift, alpha, scale in ((0, 5.0, 205 / 255, 90), (1, 5.7, 110 / 255, 58)):
        NA, NR = 36, 6
        for i in range(NA):
            for k in range(NR):
                quad = []
                for a, b in ((i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1)):
                    ang, frac = a / NA * 2 * np.pi, b / NR
                    x, y = np.cos(ang) * 112 * frac, np.sin(ang) * 88 * frac
                    c = 255 - 70 * frac
                    quad.append((x, y, lift, x / scale + layer * 0.3, y / scale, c, c, c, alpha))
                quad = np.array(quad)
                pool += [quad[[0, 1, 2]], quad[[0, 2, 3]]]
    return [(tris, "wall", "mucosa"), (gl, "add", "gloss"), (np.array(pool), "alpha", "acid")]


if __name__ == "__main__":
    textures = {"mucosa": flesh.mucosa(), "gloss": flesh.gloss(), "acid": flesh.acid()}
    tris = chamber()
    print("triangles", len(tris))
    parts = combat_parts(tris)
    views = [("as you land", (-40, -30, 62), (70, 30, 30)), ("looking back up where you came from", (40, 10, 60), (-90, 20, 100)),
             ("along the wall", (30, 30, 62), (-30, -80, 45)), ("third person", (-84, -52, 100), (30, 20, 20))]
    W, H = 960, 600
    sheet = Image.new("RGB", (W * 2, (H + 22) * 2), (16, 14, 18))
    for i, (label, eye, target) in enumerate(views):
        img = Image.fromarray(render_parts(parts, textures, eye, target, W=W, H=H))
        x, y = (i % 2) * W, (i // 2) * (H + 22)
        sheet.paste(img, (x, y + 22))
        ImageDraw.Draw(sheet).text((x + 8, y + 5), label, fill=(255, 225, 120))
    sheet.save(sys.argv[1])
    print("done")
