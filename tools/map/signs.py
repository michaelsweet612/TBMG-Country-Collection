"""STOP signs (two versions: regular 4-way STOP without a bottom plaque, and 2-way STOP with the yellow
CROSS TRAFFIC DOES NOT STOP plaque) plus YIELD signs for highway on-ramps.

Our own models (nothing taken from the map's brush budget): steel post + sign plates.
Design space: +X = the way the approaching driver is going, z = 0 is the ground; the faces look back at the driver.

usage: python signs.py        (builds all three models)
stop(v, ...) and yield_sign(v, ...) place signs in the map and record STOP signs for the traffic scripts.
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
MODEL = "models/tbmg/props/stopsign.mdl"                  # 2-way STOP with "CROSS TRAFFIC DOES NOT STOP"
MODEL_4WAY = "models/tbmg/props/stopsign_4way.mdl"        # regular / 4-way STOP (no bottom plaque)
MODEL_YIELD = "models/tbmg/props/yieldsign.mdl"           # YIELD sign (highway on-ramps)


def stop(v, x, y, z, hx, hy, traffic=True, cross=True):
    """a STOP sign at (x, y, z) for drivers heading (hx, hy).
    cross=True: 2-way stop with CROSS TRAFFIC DOES NOT STOP plaque; cross=False: regular/4-way stop (no plaque)."""
    yaw = int(round(math.degrees(math.atan2(hy, hx)))) % 360
    v.ent("prop_static", origin="%d %d %d" % (x, y, z), angles="0 %d 0" % yaw, model=MODEL if cross else MODEL_4WAY,
          solid=6, skin=0, fademindist=3200, fademaxdist=4200)
    if traffic:
        v.stops.append((round(x), round(y), 1 if abs(hx) > abs(hy) else 2))


def yield_sign(v, x, y, z, hx, hy):
    """a YIELD sign at (x, y, z) for drivers heading (hx, hy) (used on highway on-ramps)"""
    yaw = int(round(math.degrees(math.atan2(hy, hx)))) % 360
    v.ent("prop_static", origin="%d %d %d" % (x, y, z), angles="0 %d 0" % yaw, model=MODEL_YIELD,
          solid=6, skin=0, fademindist=3200, fademaxdist=4200)


def junction_stops(v, ns, ew, avenue_x, avenue_y, curb):
    """Place STOP signs cleanly on every non-signalized city junction:
    - Outer L-corners: no misleading stop signs (no cross traffic)
    - Outer T-junctions: only the ending side street stops (2-way: CROSS TRAFFIC DOES NOT STOP)
    - Interior y=-500 (crosstown through street): 2-way stop on N/S approaches (CROSS TRAFFIC DOES NOT STOP)
    - Interior y=4900 (residential/mansion street): 4-way stop on all 4 approaches (regular STOP, no plaque)"""
    min_x, max_x = min(c for c, _ in ns), max(c for c, _ in ns)
    min_y, max_y = min(c for c, _ in ew), max(c for c, _ in ew)
    for x, w in ns:
        for y, h in ew:
            if x == avenue_x or y == avenue_y:
                continue
            on_x_edge = x in (min_x, max_x)
            on_y_edge = y in (min_y, max_y)
            if on_x_edge and on_y_edge:
                continue                                               # outer 90-degree corner: no cross traffic
            if on_x_edge:                                              # T-junction: EW street ends at outer NS road
                if x == min_x:                                         # arriving westbound from east
                    stop(v, x + w // 2 + 24, y + h // 2 + 24, curb, -1, 0, cross=True)
                else:                                                  # arriving eastbound from west
                    stop(v, x - w // 2 - 24, y - h // 2 - 24, curb, 1, 0, cross=True)
            elif on_y_edge:                                            # T-junction: NS street ends at outer EW road
                if y == min_y:                                         # arriving southbound from north
                    stop(v, x - w // 2 - 24, y + h // 2 + 24, curb, 0, -1, cross=True)
                else:                                                  # arriving northbound from south
                    stop(v, x + w // 2 + 24, y - h // 2 - 24, curb, 0, 1, cross=True)
            elif y == 4900:                                            # interior 4-way stop (all approaches stop)
                stop(v, x - w // 2 - 24, y + h // 2 + 24, curb, 0, -1, cross=False)
                stop(v, x + w // 2 + 24, y - h // 2 - 24, curb, 0, 1, cross=False)
                stop(v, x - w // 2 - 24, y - h // 2 - 24, curb, 1, 0, cross=False)
                stop(v, x + w // 2 + 24, y + h // 2 + 24, curb, -1, 0, cross=False)
            else:                                                      # interior 2-way stop (NS stops, EW carries on)
                stop(v, x - w // 2 - 24, y + h // 2 + 24, curb, 0, -1, cross=True)
                stop(v, x + w // 2 + 24, y - h // 2 - 24, curb, 0, 1, cross=True)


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


def _yield_faces():
    """256 x 512 sheet: top half (0..255) is the red-and-white inverted YIELD triangle; bottom half is plain steel"""
    im = Image.new("RGB", (256, 512), (128, 132, 136))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 255, 255), fill=(186, 22, 26))
    # outer white margin + inner red border + white center triangle pointing down
    d.polygon([(12, 12), (244, 12), (128, 244)], fill=(186, 22, 26))
    d.polygon([(48, 36), (208, 36), (128, 196)], fill=(244, 242, 236))
    d.text((128, 86), "YIELD", font=_font(38), fill=(186, 22, 26), anchor="mm")
    return im


def _compile_sign(name, mesh_obj):
    from meshlib import write_smd, blank_smd, write_phys_smd, cuboid
    import build
    work = os.path.join(build.WORK, name)
    os.makedirs(work, exist_ok=True)
    write_smd(os.path.join(work, "body.smd"), mesh_obj)
    blank_smd(os.path.join(work, "idle.smd"))
    write_phys_smd(os.path.join(work, "phys.smd"), [cuboid(-1.5, 2, -2, 2, 0, 110)])
    qc = ['$modelname "tbmg/props/%s.mdl"' % name, "$staticprop", '$cdmaterials "models/tbmg/props/"', '$surfaceprop "metal"',
          '$body "body" "body.smd"', '$sequence "idle" "idle.smd"', '$collisionmodel "phys.smd"\n{\n\t$mass 80\n}']
    with open(os.path.join(work, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")
    r = subprocess.run([build.STUDIOMDL, "-game", build.GAME, "-nop4", os.path.join(work, "model.qc")], capture_output=True, text=True, cwd=work)
    made = os.path.join(build.GAME, "models", "tbmg", "props")
    if r.returncode != 0 or not os.path.isfile(os.path.join(made, name + ".mdl")):
        print(r.stdout[-2000:])
        raise SystemExit("studiomdl failed for " + name)
    for ext in build.EXTS + [".dx80.vtx", ".sw.vtx"]:
        src = os.path.join(made, name + ext)
        if os.path.isfile(src):
            if ext in build.EXTS:
                shutil.copyfile(src, os.path.join(OUT, name + ext))
            os.remove(src)
    print(name, "built")


def _build_mesh(mat_name, plates):
    """Build a steel sign post with one or more front/back plates: [(points_yz, uvs)]"""
    from meshlib import Mesh, outward
    m = Mesh()
    plain = [(0.5, 0.1)] * 3
    post = Mesh()
    post.box((0.9, 0, 55), (0.9, 1.4, 55), (mat_name, (0.5, 0.1)))              # the post
    outward(post, lambda _: (0.9, 0, 55))
    m.extend(post)
    for points, uvs in plates:
        for i in range(1, len(points) - 1):
            for k, at_x in (("front", -1.6), ("back", -1.0)):
                tri = [(at_x, points[j][0], points[j][1]) for j in (0, i, i + 1)]
                m.new_group()
                if k == "front":                                               # facing -X, back at the driver
                    m.tri(tri[0], tri[2], tri[1], mat_name, [uvs[j] for j in (0, i + 1, i)])
                else:
                    m.tri(tri[0], tri[1], tri[2], mat_name, plain)
    return m


def main(vtf_only=False):
    from meshlib import vmt
    import build
    os.makedirs(MAT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    build.write_vtf(os.path.join(MAT, "stopsign.vtf"), _faces().transpose(Image.FLIP_TOP_BOTTOM))   # the model reads the sheet bottom-up
    vmt(os.path.join(MAT, "stopsign.vmt"), "VertexLitGeneric", {"$basetexture": "models/tbmg/props/stopsign", "$halflambert": 1, "$nocull": 1})
    build.write_vtf(os.path.join(MAT, "yieldsign.vtf"), _yield_faces().transpose(Image.FLIP_TOP_BOTTOM))
    vmt(os.path.join(MAT, "yieldsign.vmt"), "VertexLitGeneric", {"$basetexture": "models/tbmg/props/yieldsign", "$halflambert": 1, "$nocull": 1})

    if vtf_only:
        print("sign textures rebuilt")
        return

    # seen from the driver, -Y is to the right: u grows that way.  v grows upwards in the sheet's terms (flipped on write)
    def at(y, z, cy, cz, half_w, half_h, v0, v1):
        u = 0.5 - (y - cy) / (2 * half_w)
        t = (cz + half_h - z) / (2 * half_h)
        return (u, 1.0 - (v0 + (v1 - v0) * t))

    ring = [(25 * math.cos(math.radians(22.5 + 45 * i)), 104 + 25 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
    ring_uv = [at(y, z, 0, 104, 25.5, 25.5, 0.0, 0.5) for y, z in ring]
    low = [(-22, 58), (22, 58), (22, 80), (-22, 80)]
    low_uv = [at(y, z, 0, 69, 22, 11, 0.5, 0.75) for y, z in low]

    # 1. 2-way STOP sign with "CROSS TRAFFIC DOES NOT STOP" plate
    _compile_sign("stopsign", _build_mesh("stopsign", [(ring, ring_uv), (low, low_uv)]))
    # 2. Regular / 4-way STOP sign (octagon only, no bottom plaque)
    _compile_sign("stopsign_4way", _build_mesh("stopsign", [(ring, ring_uv)]))
    # 3. YIELD sign (inverted red-and-white triangle pointing down)
    tri_pts = [(27, 122), (-27, 122), (0, 74)]
    tri_uv = [at(y, z, 0, 98, 27, 24, 0.0, 0.5) for y, z in tri_pts]
    _compile_sign("yieldsign", _build_mesh("yieldsign", [(tri_pts, tri_uv)]))


if __name__ == "__main__":
    main(vtf_only="--texture" in sys.argv)
