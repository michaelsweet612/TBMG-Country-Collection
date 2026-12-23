"""STOP signs, with the little yellow plate under them: CROSS TRAFFIC DOES NOT STOP.

Our own model (nothing taken from the map's budget): a steel post, an eight sided red plate and the yellow one.
Design space: +X = the way the stopping driver is going, z = 0 is the ground; the faces look back at the driver.

usage: python signs.py        (builds the model)
stop(v, ...) puts one in the map and remembers it, for the traffic scripts.
"""
import math
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
REPO = os.path.dirname(os.path.dirname(HERE))
MAT = os.path.join(REPO, "materials", "models", "tbmg", "props")
OUT = os.path.join(REPO, "models", "tbmg", "props")
MODEL = "models/tbmg/props/stopsign.mdl"


def stop(v, x, y, z, hx, hy, traffic=True):
    """a sign at (x, y, z) for drivers heading (hx, hy); traffic: the lane cars stand a moment at it too"""
    yaw = int(round(math.degrees(math.atan2(hy, hx)))) % 360
    v.ent("prop_static", origin="%d %d %d" % (x, y, z), angles="0 %d 0" % yaw, model=MODEL, solid=6, skin=0,
          fademindist=3200, fademaxdist=4200)
    if traffic:
        v.stops.append((round(x), round(y), 1 if abs(hx) > abs(hy) else 2))


def junction_stops(v, ns, ew, avenue_x, avenue_y, curb):
    """the small junctions (neither road an avenue): the north-south street stops, the east-west one carries on"""
    lo, hi = min(c for c, _ in ew), max(c for c, _ in ew)
    for x, w in ns:
        for y, h in ew:
            if x == avenue_x or y == avenue_y:
                continue
            if y < hi:                                                 # somebody can come down from the north
                stop(v, x - w // 2 - 24, y + h // 2 + 24, curb, 0, -1)
            if y > lo:                                                 # and up from the south
                stop(v, x + w // 2 + 24, y - h // 2 - 24, curb, 0, 1)


def _font(size):
    for path in ("C:/Windows/Fonts/arialbd.ttf", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        if os.path.isfile(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def _faces():
    """one sheet: the STOP plate on top (256 x 256), the yellow plate under it (256 x 128), plain steel at the bottom"""
    im = Image.new("RGB", (256, 512), (128, 132, 136))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 255, 255), fill=(236, 234, 228))
    ring = [(128 + 118 * math.cos(math.radians(22.5 + 45 * i)), 128 + 118 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
    d.polygon(ring, fill=(178, 20, 24))
    d.text((128, 130), "STOP", font=_font(72), fill=(244, 242, 236), anchor="mm")
    d.rectangle((0, 256, 255, 383), fill=(246, 196, 20))
    d.rectangle((5, 261, 250, 378), outline=(24, 22, 20), width=5)
    d.text((128, 296), "CROSS TRAFFIC", font=_font(28), fill=(24, 22, 20), anchor="mm")
    d.text((128, 342), "DOES NOT STOP", font=_font(28), fill=(24, 22, 20), anchor="mm")
    return im


def main(vtf_only=False):
    from meshlib import Mesh, write_smd, blank_smd, write_phys_smd, cuboid, vmt, outward
    import build
    os.makedirs(MAT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    build.write_vtf(os.path.join(MAT, "stopsign.vtf"), _faces().transpose(Image.FLIP_TOP_BOTTOM))   # the model reads the sheet bottom-up
    vmt(os.path.join(MAT, "stopsign.vmt"), "VertexLitGeneric", {"$basetexture": "models/tbmg/props/stopsign", "$halflambert": 1, "$nocull": 1})

    if vtf_only:
        print("stop sign texture rebuilt")
        return
    m = Mesh()
    plain = [(0.5, 0.9)] * 3

    def steel(a, b, c):
        m.tri(a, b, c, "stopsign", plain)
    post = Mesh()
    post.box((0.9, 0, 55), (0.9, 1.4, 55), ("stopsign", (0.5, 0.9)))              # the post
    outward(post, lambda _: (0.9, 0, 55))
    m.extend(post)

    def plate(points, uvs, x):
        """a flat plate: `points` = (y, z) going round, faces the driver (-X) with `uvs`, plain steel behind"""
        for i in range(1, len(points) - 1):
            for k, at in (("front", x), ("back", x + 0.6)):
                tri = [(at, points[j][0], points[j][1]) for j in (0, i, i + 1)]
                m.new_group()
                if k == "front":                                  # facing -X, back at the driver
                    m.tri(tri[0], tri[2], tri[1], "stopsign", [uvs[j] for j in (0, i + 1, i)])
                else:
                    steel(tri[0], tri[1], tri[2])
    # seen from the driver, -Y is to the right: u grows that way.  v grows upwards in the sheet's terms (flipped on write)
    def at(y, z, cy, cz, half_w, half_h, v0, v1):
        u = 0.5 - (y - cy) / (2 * half_w)
        t = (cz + half_h - z) / (2 * half_h)
        return (u, 1.0 - (v0 + (v1 - v0) * t))
    ring = [(25 * math.cos(math.radians(22.5 + 45 * i)), 104 + 25 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
    plate(ring, [at(y, z, 0, 104, 25.5, 25.5, 0.0, 0.5) for y, z in ring], -1.6)
    low = [(-22, 58), (22, 58), (22, 80), (-22, 80)]
    plate(low, [at(y, z, 0, 69, 22, 11, 0.5, 0.75) for y, z in low], -1.6)

    work = os.path.join(build.WORK, "stopsign")
    os.makedirs(work, exist_ok=True)
    write_smd(os.path.join(work, "body.smd"), m)
    blank_smd(os.path.join(work, "idle.smd"))
    write_phys_smd(os.path.join(work, "phys.smd"), [cuboid(-1.5, 2, -2, 2, 0, 110)])
    qc = ['$modelname "tbmg/props/stopsign.mdl"', "$staticprop", '$cdmaterials "models/tbmg/props/"', '$surfaceprop "metal"',
          '$body "body" "body.smd"', '$sequence "idle" "idle.smd"', '$collisionmodel "phys.smd"\n{\n\t$mass 80\n}']
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")
    r = subprocess.run([build.STUDIOMDL, "-game", build.GAME, "-nop4", os.path.join(work, "model.qc")], capture_output=True, text=True, cwd=work)
    made = os.path.join(build.GAME, "models", "tbmg", "props")
    if r.returncode != 0 or not os.path.isfile(os.path.join(made, "stopsign.mdl")):
        print(r.stdout[-2000:])
        raise SystemExit("studiomdl failed")
    for ext in build.EXTS + [".dx80.vtx"]:
        src = os.path.join(made, "stopsign" + ext)
        if os.path.isfile(src):
            if ext != ".dx80.vtx":
                shutil.copyfile(src, os.path.join(OUT, "stopsign" + ext))
            os.remove(src)
    print("stop sign built")


if __name__ == "__main__":
    main(vtf_only="--texture" in sys.argv)
