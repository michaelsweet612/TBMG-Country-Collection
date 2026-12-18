"""Compile every vehicle into real Source models with studiomdl and write the materials + Lua data table.

usage: python build.py [key ...]     (no keys = everything)
"""
import os
import shutil
import struct
import subprocess
import sys
import numpy as np
from PIL import Image
import meshlib
from meshlib import *
from carbody import PAL
import heavy
import parts
from catalog import VEHICLES, EXTRAS

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
STUDIOMDL = os.path.join(GMOD, "bin", "studiomdl.exe")
GAME = os.path.join(GMOD, "garrysmod")
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_vehbuild")
MODEL_REL = "models/tbmg/vehicles"
MODEL_OUT = os.path.join(REPO, *MODEL_REL.split("/"))
MAT_OUT = os.path.join(REPO, "materials", *MODEL_REL.split("/"))
EXTS = [".mdl", ".vvd", ".dx90.vtx", ".phy"]
UNUSED = [".dx80.vtx", ".sw.vtx"]     # old renderers; GMod only needs dx90


# ------------------------------------------------------------------ textures
def dxt5(img):
    a = np.asarray(img.convert("RGBA"), np.uint8)
    h, w = a.shape[:2]
    a = np.pad(a, ((0, -h % 4), (0, -w % 4), (0, 0)), mode="edge")
    H, W = a.shape[:2]
    t = a.reshape(H//4, 4, W//4, 4, 4).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 4).astype(np.int32)
    al, rgb = t[:, :, 3], t[:, :, :3]
    a0, a1 = al.max(1), al.min(1)
    apal = np.stack([a0, a1] + [((7-i)*a0 + i*a1)//7 for i in range(1, 7)], 1)
    ai = np.abs(al[:, :, None]-apal[:, None, :]).argmin(2)
    abits = np.zeros(len(t), np.uint64)
    for i in range(16):
        abits |= ai[:, i].astype(np.uint64) << np.uint64(3*i)
    seen = al > 8
    hi = np.where(seen[..., None], rgb, -1).max(1)
    lo = np.where(seen[..., None], rgb, 256).min(1)
    hi[~seen.any(1)] = 0
    lo[~seen.any(1)] = 0
    to565 = lambda c: ((c[:, 0] >> 3) << 11) | ((c[:, 1] >> 2) << 5) | (c[:, 2] >> 3)

    def from565(v):
        r, g, b = (v >> 11) & 31, (v >> 5) & 63, v & 31
        return np.stack([(r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2)], 1)

    c0, c1 = to565(hi), to565(lo)
    p0, p1 = from565(c0), from565(c1)
    cpal = np.stack([p0, p1, (2*p0+p1)//3, (p0+2*p1)//3], 1)
    ci = ((rgb[:, :, None, :]-cpal[:, None, :, :])**2).sum(3).argmin(2)
    cbits = np.zeros(len(t), np.uint32)
    for i in range(16):
        cbits |= ci[:, i].astype(np.uint32) << np.uint32(2*i)
    out = np.zeros(len(t), dtype=[("a", "<u8"), ("c0", "<u2"), ("c1", "<u2"), ("ci", "<u4")])
    out["a"] = a0.astype(np.uint64) | (a1.astype(np.uint64) << np.uint64(8)) | (abits << np.uint64(16))
    out["c0"], out["c1"], out["ci"] = c0, c1, cbits
    return out.tobytes()


def write_vtf(path, img, compress=True, mipmaps=True):
    img = img.convert("RGBA")
    mips = [img]
    while mipmaps and (mips[-1].width > 1 or mips[-1].height > 1):
        m = mips[-1]
        mips.append(m.resize((max(1, m.width//2), max(1, m.height//2)), Image.BOX))
    fmt = 15 if compress else 0
    flags = 0x2000 | (0 if mipmaps else 0x0100 | 0x0200)
    hdr = struct.pack("<4sIIIHHIHH4x3f4xfIBiBBH", b"VTF\0", 7, 2, 80, img.width, img.height, flags, 1, 0,
                      0.3, 0.3, 0.3, 1.0, fmt, len(mips), -1, 0, 0, 1)
    with open(path, "wb") as f:
        f.write(hdr + b"\0"*(80-len(hdr)))
        for m in reversed(mips):
            f.write(dxt5(m) if compress else m.tobytes())


def base_vmt(name, extra, shader="VertexLitGeneric"):
    p = {"$basetexture": MODEL_REL + "/" + name, "$nocull": 1}
    if shader == "VertexLitGeneric":
        p["$halflambert"] = 1
    p.update(extra)
    return p


def put_vmt(name, shader, params):
    vmt(os.path.join(MAT_OUT, name + ".vmt"), shader, params)


def write_shared_materials(paints):
    os.makedirs(MAT_OUT, exist_ok=True)
    write_vtf(os.path.join(MAT_OUT, "tbmg_pal.vtf"), PAL.image(), compress=False, mipmaps=False)
    pal = MODEL_REL + "/tbmg_pal"
    put_vmt("tbmg_pal", "VertexLitGeneric", {"$basetexture": pal, "$nocull": 1, "$halflambert": 1})
    put_vmt("tbmg_chrome", "VertexLitGeneric", {"$basetexture": pal, "$nocull": 1, "$halflambert": 1,
                                                "$envmap": "env_cubemap", "$envmaptint": "[0.35 0.35 0.38]"})
    put_vmt("tbmg_glow", "UnlitGeneric", {"$basetexture": pal, "$nocull": 1})
    write_vtf(os.path.join(MAT_OUT, "tbmg_glass.vtf"), Image.new("RGBA", (8, 8), (7, 8, 11, 255)))
    put_vmt("tbmg_glass", "VertexLitGeneric", base_vmt("tbmg_glass", {"$halflambert": 1,            # solid black windows: nothing to see inside
                                                                     "$envmap": "env_cubemap", "$envmaptint": "[0.06 0.07 0.09]"}))
    write_vtf(os.path.join(MAT_OUT, "tbmg_white.vtf"), Image.new("RGBA", (8, 8), (255, 255, 255, 255)))
    for name, rgb in paints.items():
        put_vmt(name, "VertexLitGeneric", base_vmt("tbmg_white", {"$color2": "{%d %d %d}" % rgb,
                                                                 "$envmap": "env_cubemap", "$envmaptint": "[0.05 0.05 0.06]"}))
    for i in range(len(heavy.ADS)):
        write_vtf(os.path.join(MAT_OUT, "trailer_ad%d.vtf" % (i+1)), heavy.ad_image(i))
        put_vmt("trailer_ad%d" % (i+1), "VertexLitGeneric", base_vmt("trailer_ad%d" % (i+1), {}))


# ------------------------------------------------------------------ models
def sheet_height(v):
    used = v.atlas.y + v.atlas.h + 4
    h = 64
    while h < used:
        h *= 2
    return min(h, v.atlas.size)


def rename(mesh, key, vscale=1.0):
    names = {"pal": "tbmg_pal", "chrome": "tbmg_chrome", "glow": "tbmg_glow", "glass": "tbmg_glass", "decal": "decal_" + key, "plate": "plate_" + key}
    m = Mesh()
    m.group = mesh.group
    m.tris = [(names.get(t[0], t[0]), t[1], t[2], [(u, w*vscale) for u, w in t[3]] if t[0] == "decal" else t[3])
              for t in mesh.tris]
    return m


def to_entity(v):
    """Semi cab and trailer entities point their nose down +X."""
    return (lambda p: (p[1], -p[0], p[2])) if v.xnose else (lambda p: (p[0], p[1], p[2]))


def wheel_meshes(v):
    for wh in v.wheels:
        meshlib.DETAIL = getattr(v, "detail", 1.0)
        wm = parts.wheel_model(wh["style"]).m
        meshlib.DETAIL = 1.0
        sr, sw, s = wh["r"]/16.0, wh["w"]/5.0, (1 if wh["x"] > 0 else -1)
        yield wm.moved(lambda p, wh=wh, sr=sr, sw=sw, s=s: (wh["x"] + p[0]*sw*s, wh["y"] + p[1]*sr*s, wh["z"] + p[2]*sr))


def wheel_bones(v):
    """each wheel turns on a bone of its own at its middle"""
    return [("wheel%d" % i, (wh["x"], wh["y"], wh["z"])) for i, wh in enumerate(v.wheels)]


def shut_doors(v):
    m = Mesh()
    d = v.extra["doors"]
    for side, hinge in zip((-1, 1), d["hinge"]):
        door = heavy.amb_door(side, v.atlas)          # drawn with the ambulance's own sticker sheet
        m.extend(door.m.moved(lambda p, h=hinge: (h[0] + p[0], h[1] + p[1], h[2] + p[2])))
    return m


def compile_model(v):
    key = v.key
    d = os.path.join(WORK, key)
    os.makedirs(d, exist_ok=True)
    xf = to_entity(v)
    vs = v.atlas.size / sheet_height(v)
    body_mesh, owner, bones = v.m, None, ()
    if v.wheels:                       # the wheels are part of the model (one piece, one draw), each on its own bone so it can turn
        body_mesh = Mesh()
        body_mesh.extend(v.m)
        owner = [0] * len(body_mesh.tris)
        for i, wm in enumerate(wheel_meshes(v)):
            body_mesh.extend(wm)
            owner += [i + 1] * len(wm.tris)
        bones = wheel_bones(v)
    write_smd(os.path.join(d, "body.smd"), rename(body_mesh, key, vs), xf, bones, owner)
    blank_smd(os.path.join(d, "idle.smd"), bones, xf)
    qc = ['$modelname "tbmg/vehicles/%s.mdl"' % key, "" if bones else "$staticprop", '$cdmaterials "models/tbmg/vehicles/"',
          '$surfaceprop "metalvehicle"', '$body "body" "body.smd"']
    if "doors" in v.extra:             # shut doors are part of the body; hidden while the swinging ones are out
        write_smd(os.path.join(d, "doors.smd"), rename(shut_doors(v), key, vs), xf, bones)
        qc.append('$bodygroup "doors"\n{\n\tstudio "doors.smd"\n\tblank\n}')
    if v.bars:
        for i, bm in enumerate(v.bars):
            write_smd(os.path.join(d, "bar%d.smd" % i), rename(bm, key, vs), xf, bones)
        qc.append('$bodygroup "lightbar"\n{\n\tstudio "bar0.smd"\n\tstudio "bar1.smd"\n\tstudio "bar2.smd"\n}')
    if v.bull:
        write_smd(os.path.join(d, "bull.smd"), rename(v.bull, key, vs), xf, bones)
        qc.append('$bodygroup "bull"\n{\n\tblank\n\tstudio "bull.smd"\n}')
    # skins
    rows = []
    if key == "trailer":
        rows = [['"trailer_ad%d"' % (i+1)] for i in range(len(heavy.ADS))]
    elif len(v.skins) > 1:
        rows = [['"%s"' % parts.paint(c)[0]] for c in v.skins]
        body = rename(v.m, key)
        assert any(t[0] == parts.paint(v.skins[0])[0] for t in body.tris), key
    if rows:
        qc.append('$texturegroup "skinfamilies"\n{\n' + "".join("\t{ %s }\n" % " ".join(r) for r in rows) + "}")
    qc.append('$sequence "idle" "idle.smd"')
    if v.phys:
        write_phys_smd(os.path.join(d, "phys.smd"), v.phys, xf)
        qc.append('$collisionmodel "phys.smd"\n{\n\t$concave\n\t$maxconvexpieces 16\n\t$mass 1500\n\t$masscenter 0 0 26\n}')
    with open(os.path.join(d, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(q for q in qc if q) + "\n")
    r = subprocess.run([STUDIOMDL, "-game", GAME, "-nop4", os.path.join(d, "model.qc")], capture_output=True, text=True, cwd=d)
    built = os.path.join(GAME, *MODEL_REL.split("/"), key + ".mdl")
    if r.returncode != 0 or not os.path.isfile(built):
        print(r.stdout[-3000:], r.stderr[-1000:])
        raise SystemExit("studiomdl failed for " + key)
    os.makedirs(MODEL_OUT, exist_ok=True)
    for ext in EXTS:
        src = os.path.join(GAME, *MODEL_REL.split("/"), key + ext)
        dst = os.path.join(MODEL_OUT, key + ext)
        if os.path.isfile(src):
            shutil.copyfile(src, dst)
            os.remove(src)          # a copy left in the game folder would override the addon's
        elif os.path.isfile(dst):
            os.remove(dst)
    for ext in UNUSED:
        for folder in (os.path.join(GAME, *MODEL_REL.split("/")), MODEL_OUT):
            if os.path.isfile(os.path.join(folder, key + ext)):
                os.remove(os.path.join(folder, key + ext))
    for line in r.stdout.splitlines():
        if "WARNING" in line.upper() and "material" not in line.lower():
            print("   ", key, line.strip())


# ------------------------------------------------------------------ Lua data table
def num(x):
    return ("%.2f" % x).rstrip("0").rstrip(".") if x % 1 else "%d" % x


def vec(p):
    return "Vector(%s, %s, %s)" % tuple(num(float(c)) for c in p)


def col(c):
    return "Color(%d, %d, %d)" % tuple(c)


def lua_entry(v):
    xf = to_entity(v)
    L = ['    ["%s"] = {' % v.key, '        model = "%s/%s.mdl",' % (MODEL_REL, v.key)]
    if v.xnose:
        L.append("        xnose = true,")
    L.append("        skins = { %s }," % ", ".join(col(c) for c in v.skins))
    if v.wheels:
        L.append("        wheels = {")
        for wh in v.wheels:
            L.append('            { pos = %s, r = %s, w = %s, style = "%s", left = %s, front = %s },' % (
                vec(xf((wh["x"], wh["y"], wh["z"]))), num(wh["r"]), num(wh["w"]), wh["style"],
                "true" if wh["x"] < 0 else "false", "true" if wh["front"] else "false"))
        L.append("        },")
    for name in ("head", "tail", "turnf", "turnr", "rev"):
        L.append("        %s = { %s }," % (name, ", ".join(vec(xf(p)) for p in getattr(v, name))))
    if v.strobes:
        L.append("        strobes = { %s }," % ", ".join(
            "{ pos = %s, col = %s, phase = %d }" % (vec(xf(s["p"])), col(s["c"]), s["ph"]) for s in v.strobes))
    L.append("        seat = %s," % vec(xf(v.seat)))
    if v.bars:
        L.append("        hasBar = true,")
    if v.bull:
        L.append("        hasBull = true,")
    if "doors" in v.extra:
        d = v.extra["doors"]
        L.append("        doors = { %s }," % ", ".join(
            '{ model = "%s/%s.mdl", hinge = %s, swing = %s }' % (MODEL_REL, n, vec(xf(h)), num(s))
            for n, h, s in zip(d["models"], d["hinge"], d["swing"])))
    if "stacks" in v.extra:
        L.append("        stacks = { %s }," % ", ".join(vec(xf(p)) for p in v.extra["stacks"]))
    L.append("    },")
    return "\n".join(L)


def write_lua(vehicles):
    files = []
    for base in (MODEL_OUT, MAT_OUT):
        for n in sorted(os.listdir(base)):
            files.append(os.path.relpath(os.path.join(base, n), REPO).replace("\\", "/"))
    L = ["-- Generated by tools/vehicles/build.py. Do not edit by hand; change the designs and rebuild.",
         "if SERVER then AddCSLuaFile() end", "", "TBMG_VEHMODELS = {"]
    L += [lua_entry(v) for v in vehicles]
    L += ["}", "", "if SERVER then", "    for _, path in ipairs({"]
    L += ['        "%s",' % f for f in files]
    L += ["    }) do", "        resource.AddSingleFile(path)", "    end", "end", ""]
    with open(os.path.join(REPO, "lua", "autorun", "sh_tbmg_vehmodels.lua"), "w", newline="\n") as f:
        f.write("\n".join(L))


def main():
    only = sys.argv[1:]
    for d in (MODEL_OUT, MAT_OUT, WORK):
        os.makedirs(d, exist_ok=True)
    vehicles = [fn() for fn in VEHICLES.values()]
    extras = [fn() for fn in EXTRAS.values()]
    paints = {}
    for v in vehicles + extras:
        for c in v.skins:
            paints[parts.paint(c)[0]] = tuple(c)
    for c in heavy.TRUCK_PAINTS:
        paints[parts.paint(c)[0]] = tuple(c)
    paints["trailer_stripe"] = tuple(heavy.TRUCK_PAINTS[0])
    write_shared_materials(paints)
    for v in vehicles + extras:
        if v.atlas.cache:
            sheet = v.atlas.im.crop((0, 0, v.atlas.size, sheet_height(v)))
            write_vtf(os.path.join(MAT_OUT, "decal_%s.vtf" % v.key), sheet)
            put_vmt("decal_" + v.key, "VertexLitGeneric", base_vmt("decal_" + v.key, {"$alphatest": 1, "$alphatestreference": 0.45}))
        if getattr(v, "plate_img", None) is not None:
            write_vtf(os.path.join(MAT_OUT, "plate_%s.vtf" % v.key), v.plate_img)
            put_vmt("plate_" + v.key, "VertexLitGeneric", base_vmt("plate_" + v.key, {"$alphatest": 1, "$alphatestreference": 0.45}))
        if only and v.key not in only:
            continue
        compile_model(v)
        print("built", v.key)
    for root in (os.path.join(GAME, *MODEL_REL.split("/")), os.path.join(GAME, "models", "tbmg")):
        if os.path.isdir(root) and not os.listdir(root):
            os.rmdir(root)
    write_lua(vehicles)
    PAL.save()
    print("palette colours:", len(PAL.colors))


if __name__ == "__main__":
    main()
