"""Textures for the inside of Juniper (lua/autorun/sh_tbmg_flesh.lua), made from noise.

    python flesh.py

All tile without seams. mucosa is a light detail map (the meshes' vertex colours give the
hue); gloss is added on top for the wet shine; acid is the pool; slime the hanging strands.
"""
import importlib.util
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(REPO, "materials", "tbmg", "dragon")

sys.path.insert(1, os.path.join(REPO, "tools", "vehicles"))
_spec = importlib.util.spec_from_file_location("tbmg_vehbuild_tool", os.path.join(REPO, "tools", "vehicles", "build.py"))
_veh = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_veh)
write_vtf = _veh.write_vtf

RNG = np.random.default_rng(7)


def noise(size, scale, power=2.2):
    """periodic noise, features about `scale` pixels across, spread to 0..1"""
    f = np.fft.fftfreq(size)
    r = np.sqrt(f[None, :] ** 2 + f[:, None] ** 2)
    amp = np.exp(-((r * scale) ** power))
    amp[0, 0] = 0
    n = np.real(np.fft.ifft2(np.fft.fft2(RNG.standard_normal((size, size))) * amp))
    n = (n - n.mean()) / (n.std() + 1e-9)
    return np.clip(n / 5 + 0.5, 0, 1)


def cells(size, count, warp=None):
    """periodic Worley noise: distance to the nearest and second nearest of count x count points"""
    step = size / count
    pts = (np.stack(np.meshgrid(np.arange(count), np.arange(count), indexing="ij"), -1)
           + RNG.uniform(0.12, 0.88, (count, count, 2))) * step
    y, x = np.mgrid[0:size, 0:size].astype(float)
    if warp is not None:
        x, y = x + warp[0], y + warp[1]
    ci, cj = np.floor(y / step).astype(int), np.floor(x / step).astype(int)
    d1 = np.full((size, size), 1e9)
    d2 = d1.copy()
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            i, j = (ci + di) % count, (cj + dj) % count
            py = pts[i, j, 0] + ((ci + di) - i) * step
            px = pts[i, j, 1] + ((cj + dj) - j) * step
            d = np.hypot(y - py, x - px)
            closer = d < d1
            d2 = np.where(closer, d1, np.minimum(d2, d))
            d1 = np.where(closer, d, d1)
    return d1 / step, d2 / step


def mix(base, color, t):
    t = np.clip(t, 0, 1)[..., None]
    return base * (1 - t) + np.array(color, float) * t


def warp(size, scale, strength):
    return ((noise(size, scale) - 0.5) * strength, (noise(size, scale) - 0.5) * strength)


def mucosa(size=1024):
    img = np.zeros((size, size, 3)) + (232, 204, 204)
    img = mix(img, (214, 160, 168), (noise(size, 240) - 0.42) * 3.2)            # blotches
    img = mix(img, (250, 228, 222), (noise(size, 110) - 0.55) * 3.0)
    # veins: the thin zero lines of wandering noise, thick trunks then fine twigs
    for scale, width, strength, colour in ((170, 0.020, 0.85, (150, 62, 104)), (80, 0.018, 0.60, (168, 66, 98)),
                                           (36, 0.022, 0.42, (182, 78, 100))):
        n = noise(size, scale)
        line = np.clip(1 - np.abs(n - 0.5) / width, 0, 1)
        fade = np.clip((noise(size, scale * 1.5) - 0.34) * 3.5, 0, 1)
        img = mix(img, colour, line * fade * strength)
    # the little raised patches a stomach lining is made of, grooves between them
    d1, d2 = cells(size, 26, warp(size, 40, 26))
    groove = np.clip(1 - (d2 - d1) / 0.16, 0, 1)
    img = mix(img, (176, 112, 128), groove * 0.55)
    img = mix(img, (255, 236, 232), np.clip(0.55 - d1, 0, 1) * 0.75)
    pit1, _ = cells(size, 82, warp(size, 14, 8))
    img = mix(img, (156, 92, 112), np.clip(1 - pit1 / 0.17, 0, 1) * 0.6)          # glands
    img += ((noise(size, 3) - 0.5) * 34)[..., None]
    wet, _ = cells(size, 46)
    img = mix(img, (255, 255, 255), np.clip(1 - wet / 0.09, 0, 1) * np.clip((noise(size, 60) - 0.55) * 6, 0, 1))
    return np.clip(img, 0, 255)


def gloss(size=512):
    """black, with the broken bright glints of something wet"""
    d1, d2 = cells(size, 15, warp(size, 46, 46))
    streak = np.clip(1 - (d2 - d1) / 0.07, 0, 1) * np.clip((noise(size, 70) - 0.50) * 5, 0, 1)
    dots, _ = cells(size, 36, warp(size, 20, 12))
    spark = np.clip(1 - dots / 0.20, 0, 1) ** 1.5 * np.clip((noise(size, 40) - 0.48) * 5, 0, 1)
    v = np.clip(streak * 0.8 + spark + np.clip(noise(size, 120) - 0.55, 0, 1) * 0.5, 0, 1)
    return np.clip(np.stack([v * 255, v * 238, v * 232], -1), 0, 255)


def acid(size=512):
    """cloudy bile with froth; alpha thinner where it is clear"""
    a = noise(size, 90)
    img = np.zeros((size, size, 3)) + (178, 176, 74)
    img = mix(img, (132, 124, 42), (a - 0.45) * 3)
    img = mix(img, (214, 208, 108), (noise(size, 44) - 0.52) * 3)
    alpha = 0.55 + (a - 0.5) * 0.5
    froth = np.clip((noise(size, 76) - 0.54) * 5, 0, 1)                           # rafts of bubbles
    for count, gain in ((24, 1.0), (52, 0.9)):
        d1, _ = cells(size, count, warp(size, 18, 8))
        rim = np.clip(1 - np.abs(d1 - 0.34) / 0.10, 0, 1) * froth * gain
        img = mix(img, (246, 244, 196), rim)
        img = mix(img, (255, 255, 244), np.clip(1 - d1 / 0.12, 0, 1) * froth * gain)
        alpha = alpha + rim * 0.45
    return np.dstack([np.clip(img, 0, 255), np.clip(alpha * 255, 60, 245)])


def slime(size=128):
    """one strand: clear in the middle, bright at both edges, along the v direction"""
    u = (np.arange(size) + 0.5) / size * 2 - 1
    v = noise(size, 18)
    edge = np.clip(1 - np.abs(u), 0, 1)
    alpha = np.clip(edge * 3, 0, 1) * (0.34 + 0.45 * np.abs(u)[None, :] ** 2 + (v - 0.5) * 0.4)
    shine = np.clip(1 - np.abs(u + 0.35) / 0.18, 0, 1)
    rgb = np.zeros((size, size, 3)) + (232, 206, 196)
    rgb = mix(rgb, (255, 255, 255), np.broadcast_to(shine, (size, size)))
    return np.dstack([rgb, np.clip(alpha * 255 + shine * 90, 0, 255)])


def ileum(size=512):
    """small intestine: velvet of tiny villi, and a ring fold every third of the way along (u runs across the picture)"""
    img = np.zeros((size, size, 3)) + (236, 214, 210)
    img = mix(img, (214, 170, 172), (noise(size, 120) - 0.45) * 3)
    d1, d2 = cells(size, 44, warp(size, 18, 10))
    img = mix(img, (255, 238, 232), np.clip(0.50 - d1, 0, 1) * 1.1)                 # each villus catches the light
    img = mix(img, (150, 88, 108), np.clip(1 - (d2 - d1) / 0.20, 0, 1) * 0.6)       # and has a shadow between
    n = noise(size, 60)
    img = mix(img, (170, 70, 100), np.clip(1 - np.abs(n - 0.5) / 0.018, 0, 1) * 0.6)   # a few fine vessels
    x = np.arange(size)[None, :] / size
    ring = 0.5 - 0.5 * np.cos(x * 2 * np.pi * 3)
    img = img * (0.55 + 0.45 * ring ** 0.6)[..., None]
    return np.clip(img, 0, 255)


def colon(size=512):
    """large intestine: smoother and duller, with one deep fold across each repeat and long bands between"""
    img = np.zeros((size, size, 3)) + (228, 214, 196)
    img = mix(img, (196, 176, 150), (noise(size, 150) - 0.45) * 3)
    img = mix(img, (250, 240, 222), (noise(size, 60) - 0.55) * 2.5)
    d1, d2 = cells(size, 22, warp(size, 30, 20))
    img = mix(img, (168, 140, 120), np.clip(1 - (d2 - d1) / 0.12, 0, 1) * 0.45)
    img += ((noise(size, 3) - 0.5) * 26)[..., None]
    x = np.arange(size)[None, :] / size
    fold = np.sin(x * np.pi) ** 1.5                                                    # one pouch per repeat, pinched between
    img = img * (0.42 + 0.58 * fold)[..., None]
    y = np.arange(size)[:, None] / size
    band = np.clip(1 - np.abs(((y * 3) % 1) - 0.5) / 0.05, 0, 1) * 0.0 + np.clip(1 - np.abs(((y * 3) % 1) - 0.0) / 0.04, 0, 1)
    img = mix(img, (150, 120, 96), band * 0.4 * np.ones((size, size)))
    return np.clip(img, 0, 255)


def save(name, arr):
    arr = arr.astype(np.uint8)
    img = Image.fromarray(arr, "RGBA" if arr.shape[2] == 4 else "RGB")
    write_vtf(os.path.join(OUT, name + ".vtf"), img)
    return img


def build(preview_dir=None):
    os.makedirs(OUT, exist_ok=True)
    made = {"mucosa": save("mucosa", mucosa()), "gloss": save("gloss", gloss()), "acid": save("acid", acid()),
            "slime": save("slime", slime()), "ileum": save("ileum", ileum()),
            "colon": save("colon", colon())}
    if preview_dir:
        os.makedirs(preview_dir, exist_ok=True)
        for k, v in made.items():
            v.save(os.path.join(preview_dir, k + ".png"))
    return made


if __name__ == "__main__":
    import tempfile
    build(os.path.join(tempfile.gettempdir(), "tbmg_dragonbuild"))
    print("textures written to", OUT)
