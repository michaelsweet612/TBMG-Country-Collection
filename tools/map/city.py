"""Build the TbMg City maps (gm_tbmg_city by day, gm_tbmg_city_night) from scratch and compile them.

usage: python city.py            (both)      python city.py day | night
Needs textures.py and lamp.py to have been run. Uses Garry's Mod's own vbsp, vvis and vrad.
"""
import filecmp
import math
import os
import random
import shutil
import subprocess
import sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
GAME = os.path.join(GMOD, "garrysmod")
TOOLS = os.path.join(GMOD, "bin", "win64")
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_mapbuild")

HALF, SKY = 5120, 2400
RING = 4156                             # the outer edge of the ring road; beyond it the city is only buildings
SIDE, CURB = 128, 8                     # pavement width and height
# the streets: (middle, width).  The two 640 wide ones are the main avenues.
NS = [(-3900, 512), (-1300, 512), (1300, 640), (3900, 512)]        # run north-south, at these x
EW = [(-3900, 512), (-1000, 512), (1600, 640), (3900, 512)]        # run east-west, at these y


# ------------------------------------------------------------------ the VMF writer
class Vmf:
    def __init__(self):
        self.solids, self.ents, self.next = [], [], 10
        self.walls = []                     # building footprints (x0, y0, x1, y1)

    def uid(self):
        self.next += 1
        return self.next

    def box(self, x0, y0, z0, x1, y1, z1, mats, detail=False, lm=32):
        """mats: material name, or {"top":..,"sides":..,"bottom":..}; a material is (name, uaxis, vaxis) or a name"""
        if not isinstance(mats, dict):
            mats = {"top": mats, "sides": mats, "bottom": "tools/toolsnodraw"}
        planes = {
            "top": ((x0, y1, z1), (x1, y1, z1), (x1, y0, z1)),
            "bottom": ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0)),
            "left": ((x0, y1, z1), (x0, y0, z1), (x0, y0, z0)),
            "right": ((x1, y1, z0), (x1, y0, z0), (x1, y0, z1)),
            "back": ((x1, y1, z1), (x0, y1, z1), (x0, y1, z0)),
            "front": ((x1, y0, z0), (x0, y0, z0), (x0, y0, z1)),
        }
        sides = []
        for face, pts in planes.items():
            m = mats.get(face) or mats.get("sides" if face not in ("top", "bottom") else face) or "tools/toolsnodraw"
            if isinstance(m, str):
                if face in ("top", "bottom"):
                    u, v = "[1 0 0 0] 0.5", "[0 -1 0 0] 0.5"
                elif face in ("left", "right"):
                    u, v = "[0 1 0 0] 1", "[0 0 -1 %g] 1" % (z0 % 256)
                else:
                    u, v = "[1 0 0 0] 1", "[0 0 -1 %g] 1" % (z0 % 256)
                name = m
            else:
                name, u, v = m
            sides.append('\t\tside\n\t\t{\n\t\t\t"id" "%d"\n\t\t\t"plane" "%s"\n\t\t\t"material" "%s"\n\t\t\t"uaxis" "%s"\n\t\t\t"vaxis" "%s"\n'
                         '\t\t\t"rotation" "0"\n\t\t\t"lightmapscale" "%d"\n\t\t\t"smoothing_groups" "0"\n\t\t}\n'
                         % (self.uid(), " ".join("(%g %g %g)" % p for p in pts), name.upper(), u, v, lm))
        solid = '\tsolid\n\t{\n\t\t"id" "%d"\n%s\t}\n' % (self.uid(), "".join(sides))
        if detail:
            self.ents.append('entity\n{\n\t"id" "%d"\n\t"classname" "func_detail"\n%s}\n' % (self.uid(), solid))
        else:
            self.solids.append(solid)

    def ent(self, classname, **keys):
        body = "".join('\t"%s" "%s"\n' % (k.rstrip("_"), v) for k, v in keys.items())
        self.ents.append('entity\n{\n\t"id" "%d"\n\t"classname" "%s"\n%s}\n' % (self.uid(), classname, body))

    def text(self, sky):
        return ('versioninfo\n{\n\t"editorversion" "400"\n\t"mapversion" "1"\n\t"formatversion" "100"\n\t"prefab" "0"\n}\n'
                'world\n{\n\t"id" "1"\n\t"mapversion" "1"\n\t"classname" "worldspawn"\n\t"skyname" "%s"\n\t"maxpropscreenwidth" "-1"\n'
                % sky + "".join(self.solids) + "}\n" + "".join(self.ents))


def flat(name, x0, y0, w, h, tw, th, swap=False):
    """a floor texture fitted to a rectangle: `tw` x `th` pixels spread over w x h units (swap: run it east-west)"""
    if not swap:
        su, sv = w / tw, h / th
        return (name, "[1 0 0 %g] %g" % (-x0 / su, su), "[0 -1 0 %g] %g" % ((y0 + h) / sv, sv))
    su, sv = h / tw, w / th
    return (name, "[0 1 0 %g] %g" % (-y0 / su, su), "[1 0 0 %g] %g" % (-x0 / sv, sv))


# ------------------------------------------------------------------ the city
def cuts(roads):
    edges = {-HALF, HALF}
    for c, w in roads:
        edges |= {c - w // 2, c + w // 2}
    return sorted(edges)


def road_at(roads, a, b):
    mid = (a + b) / 2
    for c, w in roads:
        if abs(mid - c) < w / 2:
            return c, w
    return None


def streets(v):
    xs, ys = [c for c in cuts(NS) if abs(c) <= RING], [c for c in cuts(EW) if abs(c) <= RING]
    # the city carries on beyond the ring road (no streets run off into dead ends)
    blocks = [(-HALF, -HALF, -RING, HALF), (RING, -HALF, HALF, HALF), (-RING, -HALF, RING, -RING), (-RING, RING, RING, HALF)]
    for x0, x1 in zip(xs, xs[1:]):
        for y0, y1 in zip(ys, ys[1:]):
            ns, ew = road_at(NS, x0, x1), road_at(EW, y0, y1)
            w, h = x1 - x0, y1 - y0
            if ns and ew:                                            # a junction
                v.box(x0, y0, -64, x1, y1, 0, {"top": flat("tbmg/map/road_plain", x0, y0, 512, 512, 512, 512), "sides": "tools/toolsnodraw"}, lm=16)
            elif ns or ew:
                v_road = bool(ns)                                    # runs north-south
                lo, hi = (y0, y1) if v_road else (x0, x1)
                ends = []
                first, last = lo + 128, hi - 128                     # crosswalks where it meets a junction
                for a, b, kind in ((lo, first, "cross"), (first, last, "lane"), (last, hi, "cross")):
                    if b - a < 1:
                        continue
                    r = (x0, a, x1, b) if v_road else (a, y0, b, y1)
                    rw, rh = r[2] - r[0], r[3] - r[1]
                    if kind == "cross":
                        tex = flat("tbmg/map/road_cross", r[0], r[1], rw, rh, 512, 128, swap=not v_road)
                    elif v_road:
                        tex = ("tbmg/map/road_lane", "[1 0 0 %g] %g" % (-x0 / (w / 512), w / 512), "[0 -1 0 0] 1")
                    else:
                        tex = ("tbmg/map/road_lane", "[0 1 0 %g] %g" % (-y0 / (h / 512), h / 512), "[1 0 0 0] 1")
                    v.box(r[0], r[1], -64, r[2], r[3], 0, {"top": tex, "sides": "tools/toolsnodraw"}, lm=16)
            else:
                blocks.append((x0, y0, x1, y1))
    return blocks


def pave(v, x0, y0, x1, y1, ground):
    """a block: pavement round the edges that face a street, and `ground` inside.  Returns the inside."""
    ix0 = x0 + SIDE if x0 > -HALF else x0
    iy0 = y0 + SIDE if y0 > -HALF else y0
    ix1 = x1 - SIDE if x1 < HALF else x1
    iy1 = y1 - SIDE if y1 < HALF else y1
    walk = {"top": "tbmg/map/sidewalk", "sides": "tbmg/map/curb"}
    if ix0 > x0:
        v.box(x0, y0, -64, ix0, y1, CURB, walk, lm=16)
    if ix1 < x1:
        v.box(ix1, y0, -64, x1, y1, CURB, walk, lm=16)
    if iy0 > y0:
        v.box(ix0, y0, -64, ix1, iy0, CURB, walk, lm=16)
    if iy1 < y1:
        v.box(ix0, iy1, -64, ix1, y1, CURB, walk, lm=16)
    v.box(ix0, iy0, -64, ix1, iy1, CURB, {"top": ground, "sides": "tools/toolsnodraw"})
    return ix0, iy0, ix1, iy1


def split(rng, a, b, ideal):
    n = max(1, int(round((b - a) / ideal)))
    step = (b - a) / n
    return [(int(round(a + i * step)), int(round(a + (i + 1) * step))) for i in range(n)]


def sign(v, key, lit, x, y, z, face, width=256):
    """a sign board on a wall; `face` is the way it looks: n, s, e or w"""
    name = "tbmg/map/sign_%s%s" % (key, "_lit" if lit else "")
    h = width // 4
    hw = width // 2
    if face in ("n", "s"):
        y0, y1 = (y, y + 8) if face == "n" else (y - 8, y)
        u = ("[%d 0 0 %g] %g" % (-1 if face == "n" else 1, ((x + hw) if face == "n" else -(x - hw)) / (width / 512), width / 512))
        tex = (name, u, "[0 0 -1 %g] %g" % ((z + h) / (h / 128), h / 128))
        v.box(x - hw, y0, z, x + hw, y1, z + h, {"back" if face == "n" else "front": tex, "sides": "tbmg/map/curb", "top": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, detail=True)
    else:
        x0, x1 = (x, x + 8) if face == "e" else (x - 8, x)
        u = ("[0 %d 0 %g] %g" % (1 if face == "e" else -1, (-(y - hw) if face == "e" else (y + hw)) / (width / 512), width / 512))
        tex = (name, u, "[0 0 -1 %g] %g" % ((z + h) / (h / 128), h / 128))
        v.box(x0, y - hw, z, x1, y + hw, z + h, {"right" if face == "e" else "left": tex, "sides": "tbmg/map/curb", "top": "tbmg/map/curb", "bottom": "tbmg/map/curb"}, detail=True)


def building(v, rng, x0, y0, x1, y1, night, style=None, floors=None):
    style = style or rng.choice(["brick", "office", "stone", "white", "tan", "office", "brick"])
    floors = floors or rng.randint(2, 8)
    lit = "_lit" if night else ""
    top = CURB + 128 + floors * 128
    v.walls.append((x0, y0, x1, y1))
    v.box(x0, y0, CURB, x1, y1, CURB + 128, {"sides": "tbmg/map/wall_shop" + lit, "top": "tools/toolsnodraw"})
    v.box(x0, y0, CURB + 128, x1, y1, top, {"sides": "tbmg/map/wall_%s%s" % (style, lit), "top": "tbmg/map/roof_top"})
    for _ in range(rng.randint(0, 3)):                                # plant on the roof
        w, d = rng.randint(48, 128), rng.randint(48, 128)
        if x1 - x0 > w + 80 and y1 - y0 > d + 80:
            a, b = rng.randint(x0 + 40, x1 - w - 40), rng.randint(y0 + 40, y1 - d - 40)
            v.box(a, b, top, a + w, b + d, top + rng.randint(32, 72), "tbmg/map/curb", detail=True)


def blocks_and_buildings(v, rng, blocks, night):
    special = {}
    inner = [b for b in blocks if abs(b[0]) < RING and abs(b[1]) < RING and abs(b[2]) < RING and abs(b[3]) < RING]
    inner.sort(key=lambda b: (-b[1], b[0]))                           # top row first
    kinds = ["hotel", "mcpd", "market", "hospital", "park", "bank", "lot", "plaza", "hotdog"]
    for b, k in zip(inner, kinds):
        special[b] = k
    for b in blocks:
        x0, y0, x1, y1 = b
        kind = special.get(b, "houses")
        outer = b not in inner
        ground = {"park": "tbmg/map/grass", "lot": "tbmg/map/lot"}.get(kind, "tbmg/map/sidewalk")
        ix0, iy0, ix1, iy1 = pave(v, x0, y0, x1, y1, ground)
        if outer:                                                     # the city carries on: tall blocks round the edge
            for a, c in split(rng, ix0, ix1, 760):
                for e, f in split(rng, iy0, iy1, 760):
                    building(v, rng, a, e, c, f, night, floors=rng.randint(4, 10))
            continue
        cx, cy = (ix0 + ix1) // 2, (iy0 + iy1) // 2
        if kind == "park":
            for _ in range(26):
                px, py = rng.randint(ix0 + 160, ix1 - 160), rng.randint(iy0 + 160, iy1 - 160)
                v.ent("prop_static", origin="%d %d %d" % (px, py, CURB), angles="0 %d 0" % rng.randint(0, 359),
                      model="models/props_foliage/tree_deciduous_01a.mdl", solid=6, skin=0)
            continue
        if kind == "lot":
            continue
        if kind == "plaza":
            for dx in (-520, 520):
                for dy in (-520, 520):
                    v.ent("prop_static", origin="%d %d %d" % (cx + dx, cy + dy, CURB), angles="0 %d 0" % rng.randint(0, 359),
                          model="models/props_foliage/tree_deciduous_01a.mdl", solid=6, skin=0)
            v.box(cx - 96, cy - 96, CURB, cx + 96, cy + 96, CURB + 40, {"sides": "tbmg/map/curb", "top": "tbmg/map/grass"}, detail=True)
            continue
        if kind in ("mcpd", "hospital", "bank", "market", "hotdog", "hotel"):
            style = {"mcpd": "police", "hospital": "white", "bank": "stone", "market": "tan", "hotdog": "brick", "hotel": "office"}[kind]
            floors = {"mcpd": 3, "hospital": 6, "bank": 3, "market": 1, "hotdog": 1, "hotel": 8}[kind]
            # set back from the street to the south, with a forecourt
            bx0, bx1, by0, by1 = ix0 + 200, ix1 - 200, iy0 + 560, iy1 - 120
            building(v, rng, bx0, by0, bx1, by1, night, style=style, floors=floors)
            sign(v, kind, night, (bx0 + bx1) // 2, by0, CURB + 150, "s", width=512)
            continue
        for a, c in split(rng, ix0, ix1, 620):                        # ordinary blocks: a ring of buildings, a yard inside
            for e, f in split(rng, iy0, iy1, 620):
                building(v, rng, a, e, c, f, night)


def lamps(v, night):
    """street lights down both pavements of every street, arms over the road"""
    spots = []

    def along(roads, others, vertical):
        for c, w in roads:
            for side in (-1, 1):
                off = c + side * (w // 2 + 26)
                t = -RING + 360
                while t < RING - 200:
                    if not any(abs(t - oc) < ow / 2 + 200 for oc, ow in others) and abs(off) < HALF - 40:
                        x, y = (off, t) if vertical else (t, off)
                        yaw = (180 if side > 0 else 0) if vertical else (270 if side > 0 else 90)
                        spots.append((x, y, yaw))
                    t += 640

    along(NS, EW, True)
    along(EW, NS, False)
    for x, y, yaw in spots:
        v.ent("prop_static", origin="%d %d %d" % (x, y, CURB), angles="0 %d 0" % yaw, model="models/tbmg/props/street_lamp.mdl",
              solid=6, skin=1 if night else 0, fademindist=-1)
        if night:
            a = math.radians(yaw)
            hx, hy, hz = x + 98 * math.cos(a), y + 98 * math.sin(a), CURB + 306
            v.ent("light_spot", origin="%.1f %.1f %.1f" % (hx, hy, hz), angles="-90 0 0", pitch=-90, _cone=72, _inner_cone=34,
                  _exponent=1, _light="255 210 140 520", _constant_attn=0, _linear_attn=0, _quadratic_attn=1, _fifty_percent_distance=300,
                  _zero_percent_distance=760)
            v.ent("env_sprite", origin="%.1f %.1f %.1f" % (hx, hy, hz + 2), model="sprites/light_glow02.vmt", rendermode=9,
                  rendercolor="255 222 160", renderamt=170, scale="0.55", GlowProxySize="6.0", framerate="10.0", spawnflags=1)
    return len(spots)


def places(v, night):
    spawns = [(120, -2300), (-2500, -400), (2600, -400), (-2500, -2300), (2600, -3300), (500, -3300)]
    for x, y in spawns:
        inside = [b for b in v.walls if b[0] - 24 < x < b[2] + 24 and b[1] - 24 < y < b[3] + 24]
        assert not inside, "a spawn point is inside a building at %d, %d" % (x, y)
    for i, (x, y) in enumerate(spawns):
        v.ent("info_player_start", origin="%d %d %d" % (x, y, CURB + 8), angles="0 %d 0" % (90 * i % 360))
    # walking points for people, along the middle of every pavement
    seen = set()
    for c, w in NS + EW:
        vertical = (c, w) in NS
        others = EW if vertical else NS
        for side in (-1, 1):
            off = c + side * (w // 2 + 72)
            t = -RING + 200
            while t < RING - 150:
                x, y = (off, t) if vertical else (t, off)
                if not any(abs(t - oc) < ow / 2 for oc, ow in others) and abs(off) < HALF - 40 and (x // 200, y // 200) not in seen:
                    seen.add((x // 200, y // 200))
                    v.ent("info_node", origin="%d %d %d" % (x, y, CURB + 12))
                t += 340


def shell(v):
    sky = {"top": "tools/toolsskybox", "sides": "tools/toolsskybox", "bottom": "tools/toolsskybox"}      # every face: the city sees the underside of the lid
    t = 64
    v.box(-HALF - t, -HALF - t, -64 - t, HALF + t, HALF + t, -64, sky)
    v.box(-HALF - t, -HALF - t, SKY, HALF + t, HALF + t, SKY + t, sky)
    v.box(-HALF - t, -HALF - t, -64, -HALF, HALF + t, SKY, sky)
    v.box(HALF, -HALF - t, -64, HALF + t, HALF + t, SKY, sky)
    v.box(-HALF, -HALF - t, -64, HALF, -HALF, SKY, sky)
    v.box(-HALF, HALF, -64, HALF, HALF + t, SKY, sky)


def make(night):
    v, rng = Vmf(), random.Random(20261215)
    shell(v)
    blocks = streets(v)
    blocks_and_buildings(v, rng, blocks, night)
    count = lamps(v, night)
    places(v, night)
    if night:
        v.ent("light_environment", origin="0 0 1200", angles="0 130 0", pitch=-48, _light="92 116 170 42", _ambient="50 64 100 24",
              _lightHDR="-1 -1 -1 1", _ambientHDR="-1 -1 -1 1", SunSpreadAngle=4)
    else:
        v.ent("light_environment", origin="0 0 1200", angles="0 130 0", pitch=-52, _light="255 240 214 420", _ambient="160 184 220 110",
              _lightHDR="-1 -1 -1 1", _ambientHDR="-1 -1 -1 1", SunSpreadAngle=4)
    return v.text("sky_borealis01" if night else "sky_day01_01"), count


# ------------------------------------------------------------------ compiling
def lend(folder):
    """the compilers only look in the game folder: lend it our materials and lamp, and remember what to take back"""
    lent = []
    for rel in ("materials/tbmg/map", "materials/models/tbmg/props", "models/tbmg/props"):
        src, dst = os.path.join(REPO, *rel.split("/")), os.path.join(GAME, *rel.split("/"))
        os.makedirs(dst, exist_ok=True)
        for name in os.listdir(src):
            to = os.path.join(dst, name)
            if not os.path.exists(to):
                shutil.copyfile(os.path.join(src, name), to)
                lent.append(to)
            elif filecmp.cmp(os.path.join(src, name), to, shallow=False):
                lent.append(to)                  # left behind by a run that was cut off: take it back this time
    return lent


def give_back(lent):
    for path in lent:
        os.remove(path)


def compile_map(name, night):
    os.makedirs(WORK, exist_ok=True)
    text, lamps_made = make(night)
    base = os.path.join(WORK, name)
    with open(base + ".vmf", "w", newline="\n") as f:
        f.write(text)
    shutil.copyfile(base + ".vmf", os.path.join(HERE, name + ".vmf"))          # open this one in Hammer
    # Gently: one processor thread at idle priority. A full speed compile loads every core at once, which some
    # computers cannot take (set TBMG_MAP_THREADS to use more).
    threads = ["-threads", os.environ.get("TBMG_MAP_THREADS", "1")]
    for exe, args in (("vbsp.exe", ["-low"]), ("vvis.exe", ["-low", *threads]),
                      ("vrad.exe", ["-low", *threads, "-StaticPropLighting", "-bounce", "24"])):
        r = subprocess.run([os.path.join(TOOLS, exe), *args, "-game", GAME, base], capture_output=True, text=True, errors="replace", cwd=WORK)
        out = r.stdout + r.stderr
        with open(base + "_" + exe[:-4] + ".log", "w", errors="replace") as f:
            f.write(out)
        bad = [l for l in out.splitlines() if any(k in l for k in ("**** leaked", "Error", "error", "not found", "Can't"))]
        print(exe, "exit", r.returncode, "|", "; ".join(bad[:6]))
        if r.returncode != 0 or "leaked" in out:
            raise SystemExit(exe + " failed, see " + base + "_" + exe[:-4] + ".log")
    os.makedirs(os.path.join(REPO, "maps"), exist_ok=True)
    shutil.copyfile(base + ".bsp", os.path.join(REPO, "maps", name + ".bsp"))
    print(name, "compiled,", lamps_made, "street lights,", os.path.getsize(base + ".bsp") // 1024, "KB")


def main():
    which = sys.argv[1:] or ["day", "night"]
    lent = lend(WORK)
    try:
        for w in which:
            compile_map("gm_tbmg_city_night" if w == "night" else "gm_tbmg_city", w == "night")
    finally:
        give_back(lent)
        print("took back", len(lent), "lent files")


if __name__ == "__main__":
    main()
