"""Compile Milkymilk 3D carton + all custom TBMG map doors & gates into standalone Source physics props!

Produces (inside models/tbmg/props/ and materials/models/tbmg/props/):
  1. milkymilk.mdl      - 1000%-accurate 3D Milkymilk gable-top carton (warped straight from milkymilk_ref.png!)
  2. vault_door.mdl     - TBMG Bank 18-sided giant steel round vault door w/ 4-spoke wheel & hub
  3. scp_blast_door.mdl - SCP Foundation heavy steel sliding blast door w/ yellow-black hazard stripe
  4. cell_door.mdl      - MCPD / Sheriff heavy steel holding cell door w/ armored observation glass
  5. mansion_gate.mdl   - Mansion tall wrought-iron picket gate leaf w/ crossbars & finials
  6. police_gate.mdl    - MCPD sliding iron yard gate w/ bolted "AUTHORIZED PERSONNEL ONLY - SHOT ON SIGHT" sign
  7. sheriff_gate.mdl   - Sheriff sliding iron yard gate w/ bolted "AUTHORIZED PERSONNEL ONLY - ARRESTED" sign
  8. curtain_panel.mdl  - TBMG crimson sliding window curtain panel & wrought-iron rod

Usage:
    python tools/props/build_props.py
"""
import importlib.util
import math
import os
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(REPO, "tools", "vehicles"))

import meshlib
from meshlib import Mesh, blank_smd, cuboid, vmt, write_phys_smd, write_smd

GMOD = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
STUDIOMDL = os.path.join(GMOD, "bin", "studiomdl.exe")
GAME = os.path.join(GMOD, "garrysmod")
MODEL_REL = "models/tbmg/props"
MODEL_OUT = os.path.join(REPO, *MODEL_REL.split("/"))
MAT_OUT = os.path.join(REPO, "materials", *MODEL_REL.split("/"))
WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_props_build")
EXTS = [".mdl", ".vvd", ".dx90.vtx", ".phy"]
UNUSED = [".dx80.vtx", ".sw.vtx"]


def _load_dxt_vtf():
    spec = importlib.util.spec_from_file_location(
        "tbmg_vehbuild_vtf", os.path.join(REPO, "tools", "vehicles", "build.py")
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.write_vtf


write_vtf = _load_dxt_vtf()


def _font(size, bold=True):
    names = ["arialbd.ttf", "impact.ttf"] if bold else ["arial.ttf"]
    for fn in names:
        try:
            return ImageFont.truetype("C:/Windows/Fonts/" + fn, size)
        except OSError:
            pass
    return ImageFont.load_default()


def _persp_coeffs(dst_pts, src_pts):
    """Solve 8-DOF homography mapping dst (x,y) -> src (X,Y) for PIL Image.transform(PERSPECTIVE)."""
    A = []
    B = []
    for (dx, dy), (sx, sy) in zip(dst_pts, src_pts):
        A.append([dx, dy, 1, 0, 0, 0, -sx * dx, -sx * dy])
        B.append(sx)
        A.append([0, 0, 0, dx, dy, 1, -sy * dx, -sy * dy])
        B.append(sy)
    res = np.linalg.solve(np.array(A, float), np.array(B, float))
    return tuple(res.tolist())


def save_mat(name, img, extra=None, compress=True, shader="VertexLitGeneric"):
    os.makedirs(MAT_OUT, exist_ok=True)
    write_vtf(os.path.join(MAT_OUT, f"{name}.vtf"), img.convert("RGBA"), compress=compress)
    params = {
        "$basetexture": f"{MODEL_REL}/{name}",
        "$halflambert": 1,
        "$nocull": 1,
    }
    if extra:
        params.update(extra)
    vmt(os.path.join(MAT_OUT, f"{name}.vmt"), shader, params)


# ===================================================================== TEXTURE GENERATORS
def build_prop_textures():
    os.makedirs(MAT_OUT, exist_ok=True)
    textures = {}

    # ------------------------------------------------------------------ 1. MILKYMILK ATLAS (1024x1024)
    # Quadrant layout:
    #   Left half  (0..512, 0..1024)    = Front Panel (warped pixel-perfect from milkymilk_ref.png!)
    #   Top-Right  (512..1024, 0..640)  = Side Panel (warped pixel-perfect from milkymilk_ref.png!)
    #   Bot-Right  (512..1024, 640..1024) = Roof Slope / Gable Blue / White Cap / Black Comic Outline swatches
    ref_path = os.path.join(HERE, "milkymilk_ref.png")
    ref = Image.open(ref_path).convert("RGBA")

    # Crisp perspective-rectified Front Panel (512 x 1024)
    front_src = [(36, 194), (334, 198), (334, 808), (36, 798)]
    front_dst = [(12, 12), (500, 12), (500, 1012), (12, 1012)]
    front_warp = ref.transform(
        (512, 1024),
        Image.Transform.PERSPECTIVE,
        _persp_coeffs(front_dst, front_src),
        Image.Resampling.BICUBIC,
    )
    # Composite onto exact Milkymilk pale ice-blue background + bold black comic frame border!
    front_panel = Image.new("RGBA", (512, 1024), (222, 240, 255, 255))
    front_panel.alpha_composite(front_warp)
    fd = ImageDraw.Draw(front_panel)
    fd.rectangle((0, 0, 511, 1023), outline=(12, 12, 14, 255), width=14)

    # Crisp perspective-rectified Side Panel (512 x 640 -> full aspect matches 1:2 side face cleanly!)
    side_src = [(339, 200), (463, 152), (463, 745), (339, 805)]
    side_dst = [(12, 12), (500, 12), (500, 628), (12, 628)]
    side_warp = ref.transform(
        (512, 640),
        Image.Transform.PERSPECTIVE,
        _persp_coeffs(side_dst, side_src),
        Image.Resampling.BICUBIC,
    )
    side_panel = Image.new("RGBA", (512, 640), (222, 240, 255, 255))
    side_panel.alpha_composite(side_warp)
    sd = ImageDraw.Draw(side_panel)
    sd.rectangle((0, 0, 511, 639), outline=(12, 12, 14, 255), width=14)

    # Combine into crisp 1024x1024 Milkymilk atlas!
    mm = Image.new("RGBA", (1024, 1024), (222, 240, 255, 255))
    mm.paste(front_panel, (0, 0))
    mm.paste(side_panel, (512, 0))
    md = ImageDraw.Draw(mm)
    # Swatch tiles in (512..1024, 640..1024):
    #   (512..768, 640..832) = Roof Slope (pale ice-blue w/ bold black border + subtle white upper band)
    md.rectangle((512, 640, 767, 831), fill=(216, 236, 252, 255), outline=(12, 12, 14, 255), width=12)
    md.rectangle((524, 652, 755, 696), fill=(248, 252, 255, 255))
    #   (768..1024, 640..832) = Gable Side Blue Triangle (exact Milkymilk blue #358CCF w/ black outline)
    md.rectangle((768, 640, 1023, 831), fill=(53, 140, 207, 255), outline=(12, 12, 14, 255), width=12)
    #   (512..768, 832..1024) = White Top Fin & Screw Cap (crisp white w/ bold black rim)
    md.rectangle((512, 832, 767, 1023), fill=(250, 252, 255, 255), outline=(12, 12, 14, 255), width=12)
    #   (768..1024, 832..1024) = Bold Comic Black Outline & Cap Ridges
    md.rectangle((768, 832, 1023, 1023), fill=(16, 16, 20, 255))
    # Inner white cap top circle for crisp cap UV!
    md.ellipse((792, 856, 998, 998), fill=(250, 252, 255, 255), outline=(14, 14, 18, 255), width=14)
    save_mat("milkymilk_atlas", mm, extra={"$phong": 1, "$phongexponent": 24, "$phongboost": 0.45})
    textures["milkymilk_atlas"] = mm

    # ------------------------------------------------------------------ 2. INDUSTRIAL BRUSHED STEEL (VAULT / SCP / CELL)
    rng = np.random.default_rng(101)
    steel = np.full((512, 512, 3), 116.0)
    # Fine horizontal brushed steel grain + subtle panel seam border & bolts
    streak = rng.normal(0, 5.5, (512, 1, 1)) + rng.normal(0, 3.0, (512, 512, 1))
    steel = np.clip(steel + streak, 45, 190).astype(np.uint8)
    steel_im = Image.fromarray(steel, "RGB").convert("RGBA")
    st_d = ImageDraw.Draw(steel_im)
    st_d.rectangle((0, 0, 511, 511), outline=(52, 56, 64, 255), width=10)
    st_d.rectangle((14, 14, 497, 497), outline=(148, 154, 164, 255), width=3)
    for bx in (32, 256, 480):
        for by in (32, 256, 480):
            if bx == 256 and by == 256:
                continue
            st_d.ellipse((bx - 8, by - 8, bx + 8, by + 8), fill=(72, 76, 84, 255), outline=(165, 170, 180, 255), width=2)
    save_mat("prop_steel", steel_im, extra={"$envmap": "env_cubemap", "$envmaptint": "[0.18 0.19 0.22]"})
    textures["prop_steel"] = steel_im

    # Dark gunmetal steel (vault wheel, spokes, door frames)
    dk_steel = np.clip(steel.astype(float) * 0.62, 24, 130).astype(np.uint8)
    dk_im = Image.fromarray(dk_steel, "RGB").convert("RGBA")
    save_mat("prop_steel_dark", dk_im, extra={"$envmap": "env_cubemap", "$envmaptint": "[0.22 0.23 0.26]"})
    textures["prop_steel_dark"] = dk_im

    # ------------------------------------------------------------------ 3. SCP YELLOW-BLACK HAZARD STRIPE
    haz = Image.new("RGBA", (512, 128), (235, 192, 24, 255))
    hd = ImageDraw.Draw(haz)
    for x in range(-256, 768, 64):
        hd.polygon([(x, 0), (x + 32, 0), (x + 96, 128), (x + 64, 128)], fill=(22, 22, 24, 255))
    hd.rectangle((0, 0, 511, 127), outline=(18, 18, 20, 255), width=5)
    save_mat("prop_scp_hazard", haz)
    textures["prop_scp_hazard"] = haz

    # ------------------------------------------------------------------ 4. ARMORED OBSERVATION GLASS (CELL DOOR)
    gl = Image.new("RGBA", (256, 256), (48, 72, 86, 210))
    gd = ImageDraw.Draw(gl)
    gd.line((18, 238, 238, 18), fill=(165, 205, 225, 140), width=18)
    gd.line((68, 238, 238, 68), fill=(165, 205, 225, 90), width=8)
    gd.rectangle((0, 0, 255, 255), outline=(28, 34, 40, 255), width=10)
    save_mat("prop_cell_glass", gl, extra={"$translucent": 1, "$envmap": "env_cubemap", "$envmaptint": "[0.35 0.42 0.48]"})
    textures["prop_cell_glass"] = gl

    # ------------------------------------------------------------------ 5. WROUGHT IRON (GATES)
    iron_arr = np.clip(46.0 + rng.normal(0, 4.0, (256, 256, 3)), 26, 72).astype(np.uint8)
    iron_im = Image.fromarray(iron_arr, "RGB").convert("RGBA")
    save_mat("prop_iron", iron_im, extra={"$envmap": "env_cubemap", "$envmaptint": "[0.10 0.10 0.12]"})
    textures["prop_iron"] = iron_im

    # ------------------------------------------------------------------ 6. AUTHORIZED PERSONNEL GATE SIGNS (MCPD & SHERIFF)
    def make_auth_sign(consequence, dept):
        im = Image.new("RGBA", (512, 384), (244, 242, 236, 255))
        d = ImageDraw.Draw(im)
        d.rectangle((8, 8, 503, 375), outline=(22, 22, 24, 255), width=10)
        d.rectangle((18, 18, 493, 108), fill=(182, 24, 24, 255))
        d.text((256, 63), "WARNING", font=_font(56), fill=(252, 250, 246, 255), anchor="mm")
        d.text((256, 152), "AUTHORIZED", font=_font(44), fill=(20, 20, 22, 255), anchor="mm")
        d.text((256, 202), "PERSONNEL ONLY", font=_font(38), fill=(20, 20, 22, 255), anchor="mm")
        d.line((44, 238, 468, 238), fill=(182, 24, 24, 255), width=6)
        d.text((256, 276), "TRESPASSERS WILL BE", font=_font(28), fill=(40, 40, 44, 255), anchor="mm")
        d.text((256, 326), f"{consequence} — {dept}", font=_font(34), fill=(176, 18, 18, 255), anchor="mm")
        return im

    sig_p = make_auth_sign("SHOT ON SIGHT", "MCPD")
    save_mat("prop_sign_police", sig_p)
    textures["prop_sign_police"] = sig_p

    sig_s = make_auth_sign("ARRESTED", "SHERIFF")
    save_mat("prop_sign_sheriff", sig_s)
    textures["prop_sign_sheriff"] = sig_s

    # ------------------------------------------------------------------ 7. CRIMSON PLEATED CURTAIN
    curt = np.zeros((256, 256, 3), float)
    xs = np.linspace(0, 1, 256)[None, :]
    fold = 0.68 + 0.32 * np.sin(xs * math.tau * 5.0)
    curt[:, :, 0] = 158.0 * fold
    curt[:, :, 1] = 22.0 * fold
    curt[:, :, 2] = 28.0 * fold
    curt_im = Image.fromarray(np.clip(curt, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    save_mat("prop_curtain", curt_im)
    textures["prop_curtain"] = curt_im

    return textures


# ===================================================================== PROP MESH BUILDERS
def _quad_uv(u0, v0, u1, v1):
    return [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]


def build_milkymilk():
    """1000%-accurate 3D Milkymilk gable-top milk carton (`11 x 11 x 26u`) with screw cap!"""
    m = Mesh()
    mat = "milkymilk_atlas"
    w = 5.5       # half width X (-5.5 .. +5.5 -> 11u wide)
    d = 5.5       # half depth Y (-5.5 .. +5.5 -> 11u deep)
    h_body = 19.5 # main rectangular carton body height
    h_roof = 24.0 # gable roof top height
    h_fin  = 26.0 # sealed top ridge fin height
    fin_t  = 0.72 # half thickness of top sealed fin along Y

    uv_front = _quad_uv(0.0, 0.0, 0.5, 1.0)
    uv_side  = _quad_uv(0.5, 0.0, 1.0, 640.0 / 1024.0)
    uv_roof  = _quad_uv(0.52, 650.0 / 1024.0, 0.73, 822.0 / 1024.0)
    uv_gable = _quad_uv(0.77, 650.0 / 1024.0, 0.98, 822.0 / 1024.0)
    uv_white = _quad_uv(0.53, 845.0 / 1024.0, 0.73, 1010.0 / 1024.0)
    uv_cap_t = _quad_uv(0.76, 842.0 / 1024.0, 0.99, 1012.0 / 1024.0)
    uv_black = (mat, (0.765, 0.825))

    # 1. Front face (-Y facing outward so front faces viewer cleanly when spawned!)
    m.new_group()
    m.quad((-w, -d, 0), (w, -d, 0), (w, -d, h_body), (-w, -d, h_body), mat, uv_front)
    # 2. Back face (+Y) — matching full MILKYMILK front graphic!
    m.new_group()
    m.quad((w, d, 0), (-w, d, 0), (-w, d, h_body), (w, d, h_body), mat, uv_front)
    # 3. Right side face (+X) — exact perspective-rectified side panel!
    m.new_group()
    m.quad((w, -d, 0), (w, d, 0), (w, d, h_body), (w, -d, h_body), mat, uv_side)
    # 4. Left side face (-X) — matching side panel!
    m.new_group()
    m.quad((-w, d, 0), (-w, -d, 0), (-w, -d, h_body), (-w, d, h_body), mat, uv_side)
    # 5. Bottom face (Z = 0)
    m.new_group()
    m.quad((-w, d, 0), (w, d, 0), (w, -d, 0), (-w, -d, 0), mat, uv_white)

    # 6. Gable Roof Slopes (front -Y slope & back +Y slope)
    m.new_group()
    m.quad((-w, -d, h_body), (w, -d, h_body), (w, -fin_t, h_roof), (-w, -fin_t, h_roof), mat, uv_roof)
    m.new_group()
    m.quad((w, d, h_body), (-w, d, h_body), (-w, fin_t, h_roof), (w, fin_t, h_roof), mat, uv_roof)

    # 7. Recessed Milkymilk-Blue Gable Side Triangles (authentic folded milk-carton gable recess!)
    for sx in (-1.0, 1.0):
        m.new_group()
        x = sx * w
        p0 = (x, -d, h_body)
        p1 = (x,  d, h_body)
        p2 = (x,  fin_t, h_roof)
        p3 = (x, -fin_t, h_roof)
        if sx > 0:
            m.quad(p0, p1, p2, p3, mat, uv_gable)
        else:
            m.quad(p1, p0, p3, p2, mat, uv_gable)

    # 8. Sealed Top Fin Ridge (crisp white with comic black outline!)
    m.new_group()
    m.quad((-w, -fin_t, h_roof), (w, -fin_t, h_roof), (w, -fin_t, h_fin), (-w, -fin_t, h_fin), mat, uv_white)
    m.new_group()
    m.quad((w, fin_t, h_roof), (-w, fin_t, h_roof), (-w, fin_t, h_fin), (w, fin_t, h_fin), mat, uv_white)
    m.new_group()
    m.quad((w, -fin_t, h_roof), (w, fin_t, h_roof), (w, fin_t, h_fin), (w, -fin_t, h_fin), mat, uv_white)
    m.new_group()
    m.quad((-w, fin_t, h_roof), (-w, -fin_t, h_roof), (-w, -fin_t, h_fin), (-w, fin_t, h_fin), mat, uv_white)
    m.new_group()
    m.quad((-w, -fin_t, h_fin), (w, -fin_t, h_fin), (w, fin_t, h_fin), (-w, fin_t, h_fin), mat, uv_white)

    # 9. Bold 3D Comic Black Edge Trim along roof & gable creases (matches bold lineart in user's PNG!)
    for p0, p1 in (
        ((-w, -d, h_body), (w, -d, h_body)),
        ((-w,  d, h_body), (w,  d, h_body)),
        ((-w, -fin_t, h_roof), (w, -fin_t, h_roof)),
        ((-w,  fin_t, h_roof), (w,  fin_t, h_roof)),
        ((-w, -fin_t, h_fin), (w, -fin_t, h_fin)),
        ((-w,  fin_t, h_fin), (w,  fin_t, h_fin)),
        ((-w, -d, h_body), (-w, -fin_t, h_roof)),
        (( w, -d, h_body), ( w, -fin_t, h_roof)),
        ((-w,  d, h_body), (-w,  fin_t, h_roof)),
        (( w,  d, h_body), ( w,  fin_t, h_roof)),
    ):
        m.cyl(p0, p1, 0.24, uv_black, n=6, caps=False)

    # 10. Real 3D White Screw Cap perpendicular to front roof slope (offset slightly left like the PNG!)
    slope_v = np.array([0.0, d - fin_t, h_roof - h_body])
    slope_n = np.array([0.0, -(h_roof - h_body), d - fin_t])
    slope_n /= np.linalg.norm(slope_n)
    cap_base = np.array([-1.05, -3.15, 21.72])
    cap_top  = cap_base + slope_n * 1.45
    cap_rim  = cap_base + slope_n * 1.52
    # Outer black comic cap ring + crisp white screw cap cylinder!
    m.cyl(cap_base - slope_n * 0.25, cap_top, 2.38, uv_black, n=20, caps=True)
    m.cyl(cap_base - slope_n * 0.10, cap_rim, 2.08, (mat, (0.63, 0.90)), n=20, caps=True)

    phys = [
        cuboid(-w, w, -d, d, 0.0, h_body),
        cuboid(-w, w, -d * 0.72, d * 0.72, h_body, h_fin),
    ]
    return m, phys, "paper", 3.0


def build_vault_door():
    """TBMG Bank 18-sided giant steel round vault door w/ 4-spoke wheel & hub (radius 112u!)."""
    m = Mesh()
    R = 112.0
    cz = R  # rests cleanly on Z = 0!
    thick = 24.0
    y0, y1 = -thick * 0.5, thick * 0.5

    # Main 18-sided heavy steel vault drum (`along Y`, front face at +Y)
    pts = [(R * math.cos(math.tau * i / 18), R * math.sin(math.tau * i / 18) + cz) for i in range(18)]
    # Rim cylinder faces
    for i in range(18):
        j = (i + 1) % 18
        m.new_group()
        m.quad((pts[i][0], y0, pts[i][1]), (pts[j][0], y0, pts[j][1]),
               (pts[j][0], y1, pts[j][1]), (pts[i][0], y1, pts[i][1]),
               "prop_steel", _quad_uv(0.0, 0.0, 1.0, 1.0))
    # Front & Back circular disc faces
    m.new_group()
    for i in range(18):
        j = (i + 1) % 18
        u0, v0 = 0.5 + 0.48 * pts[i][0] / R, 0.5 - 0.48 * (pts[i][1] - cz) / R
        u1, v1 = 0.5 + 0.48 * pts[j][0] / R, 0.5 - 0.48 * (pts[j][1] - cz) / R
        m.tri((0, y1, cz), (pts[i][0], y1, pts[i][1]), (pts[j][0], y1, pts[j][1]),
              "prop_steel", [(0.5, 0.5), (u0, v0), (u1, v1)])
        m.tri((0, y0, cz), (pts[j][0], y0, pts[j][1]), (pts[i][0], y0, pts[i][1]),
              "prop_steel", [(0.5, 0.5), (u1, v1), (u0, v0)])

    # Heavy outer locking ring bevel + 12 perimeter locking bolts
    for i in range(12):
        ang = math.tau * i / 12.0
        bx, bz = 96.0 * math.cos(ang), cz + 96.0 * math.sin(ang)
        m.cyl((bx, y1, bz), (bx, y1 + 3.5, bz), 4.5, "prop_steel_dark", n=8)
        # Side locking lugs protruding from rim
        lx0, lz0 = (R - 2.0) * math.cos(ang), cz + (R - 2.0) * math.sin(ang)
        lx1, lz1 = (R + 6.0) * math.cos(ang), cz + (R + 6.0) * math.sin(ang)
        if abs(math.cos(ang)) > 0.6:
            m.cyl((lx0, 0.0, lz0), (lx1, 0.0, lz1), 4.2, "prop_steel_dark", n=8)

    # Raised 4-spoke vault locking wheel + circular outer wheel rim + heavy center hub!
    m.box((0, y1 + 3.0, cz), (56.0, 3.0, 4.0), "prop_steel_dark", bevel=0.8)
    m.box((0, y1 + 3.0, cz), (4.0, 3.0, 56.0), "prop_steel_dark", bevel=0.8)
    m.box((0, y1 + 6.5, cz), (14.0, 6.5, 14.0), "prop_steel_dark", bevel=1.5)
    wheel_pts = [(54.0 * math.cos(math.tau * i / 20), y1 + 4.5, cz + 54.0 * math.sin(math.tau * i / 20)) for i in range(20)]
    m.tube(wheel_pts, 3.8, "prop_steel_dark", n=8, closed=True)

    phys = [
        cuboid(-R * 0.88, R * 0.88, y0, y1 + 12.0, 0.0, 2.0 * R),
    ]
    return m, phys, "metal", 850.0


def build_scp_blast_door():
    """SCP Foundation heavy steel sliding containment blast door (68 x 8 x 114u) w/ hazard stripe!"""
    m = Mesh()
    hw, hd, h = 34.0, 4.0, 114.0
    # Upper & lower main steel slabs
    m.box((0, 0, 22.0), (hw, hd, 22.0), "prop_steel", bevel=0.8)
    m.box((0, 0, 84.0), (hw, hd, 30.0), "prop_steel", bevel=0.8)
    # Recessed yellow-black SCP hazard stripe band (`Z = 44..54`, crisp UV on both sides!)
    hz0, hz1 = 44.0, 54.0
    for sy in (-1.0, 1.0):
        m.new_group()
        y = sy * (hd + 0.15)
        if sy > 0:
            m.quad((-hw, y, hz0), (hw, y, hz0), (hw, y, hz1), (-hw, y, hz1), "prop_scp_hazard", _quad_uv(0, 0, 1, 1))
        else:
            m.quad((hw, y, hz0), (-hw, y, hz0), (-hw, y, hz1), (hw, y, hz1), "prop_scp_hazard", _quad_uv(0, 0, 1, 1))
    m.box((0, 0, 49.0), (hw, hd, 5.0), "prop_steel_dark")
    # Heavy vertical reinforced steel blast ribs & recessed handle slots
    for sx in (-1.0, 1.0):
        m.box((sx * (hw - 3.0), 0, h * 0.5), (3.0, hd + 1.0, h * 0.5), "prop_steel_dark", bevel=0.6)
    m.box((0, 0, 4.0), (hw, hd + 0.8, 4.0), "prop_steel_dark", bevel=0.5)
    m.box((0, 0, h - 4.0), (hw, hd + 0.8, 4.0), "prop_steel_dark", bevel=0.5)
    m.box((0, 0, 84.0), (20.0, hd + 0.8, 2.5), "prop_steel_dark", bevel=0.4)

    phys = [cuboid(-hw, hw, -hd - 1.0, hd + 1.0, 0.0, h)]
    return m, phys, "metal", 320.0


def build_cell_door():
    """MCPD / Sheriff heavy steel holding cell door (72 x 8 x 116u) w/ armored observation glass!"""
    m = Mesh()
    hw, hd, h = 36.0, 4.0, 116.0
    # 4 solid steel door panels framing the 32x20 observation window (`X = -16..16, Z = 72..92`)
    m.box((0, 0, 36.0), (hw, hd, 36.0), "prop_steel", bevel=0.7)           # Bottom solid panel (0..72)
    m.box((0, 0, 104.0), (hw, hd, 12.0), "prop_steel", bevel=0.7)          # Top header (92..116)
    m.box((-26.0, 0, 82.0), (10.0, hd, 10.0), "prop_steel", bevel=0.5)     # Left mullion (-36..-16)
    m.box(( 26.0, 0, 82.0), (10.0, hd, 10.0), "prop_steel", bevel=0.5)     # Right mullion (+16..+36)
    # Dark steel window frame trim + 3 vertical security bars inside the window
    for x in (-8.0, 0.0, 8.0):
        m.cyl((x, 0, 72.0), (x, 0, 92.0), 0.75, "prop_steel_dark", n=8)
    # Armored glass pane in the middle of the opening (`Y = -1..+1`)
    for sy in (-1.0, 1.0):
        m.new_group()
        y = sy * 1.0
        if sy > 0:
            m.quad((-16, y, 72), (16, y, 72), (16, y, 92), (-16, y, 92), "prop_cell_glass", _quad_uv(0, 0, 1, 1))
        else:
            m.quad((16, y, 72), (-16, y, 72), (-16, y, 92), (16, y, 92), "prop_cell_glass", _quad_uv(0, 0, 1, 1))
    # Heavy sliding handle on outside face
    m.box((24.0, hd + 1.5, 52.0), (2.0, 1.5, 7.5), "prop_steel_dark", bevel=0.4)

    # Concave 4-piece collision hull so bullets/objects can look/pass cleanly around the frame!
    phys = [
        cuboid(-hw, hw, -hd, hd, 0.0, 72.0),
        cuboid(-hw, hw, -hd, hd, 92.0, h),
        cuboid(-hw, -16.0, -hd, hd, 72.0, 92.0),
        cuboid(16.0, hw, -hd, hd, 72.0, 92.0),
    ]
    return m, phys, "metal", 260.0


def build_mansion_gate():
    """Mansion tall wrought-iron picket gate leaf (112 x 6 x 208u) w/ 3 crossbars & spear tips!"""
    m = Mesh()
    hw = 56.0
    h = 208.0
    # 3 stout horizontal wrought-iron crossbars (exact to tools/map/mansion.py!)
    for z in (10.0, 60.0, 190.0):
        m.box((0, 0, z + 4.0), (hw, 3.0, 4.0), "prop_iron", bevel=0.4)
    # Left & right end posts + vertical wrought-iron pickets with spear finials!
    xs = list(np.linspace(-hw + 2.5, hw - 2.5, 7))
    for x in xs:
        m.box((x, 0, h * 0.5), (2.2, 2.2, h * 0.5), "prop_iron", bevel=0.3)
        # Ornate wrought-iron spear finial on top of every picket
        m.cyl((x, 0, h), (x, 0, h + 10.0), 2.8, "prop_iron", n=6, caps=True, r1=0.2)
    phys = [cuboid(-hw, hw, -3.5, 3.5, 0.0, h + 8.0)]
    return m, phys, "metal", 180.0


def _build_yard_gate(width, sign_mat):
    """MCPD / Sheriff sliding iron vehicle gate w/ bolted AUTHORIZED PERSONNEL ONLY sign!"""
    m = Mesh()
    hw = width * 0.5
    h = 144.0
    # 3 horizontal rails (exact to tools/map/town.py & countryside.py!)
    for z in (6.0, 60.0, 120.0):
        m.box((0, 0, z + 4.0), (hw, 3.0, 4.0), "prop_iron", bevel=0.4)
    # Vertical iron bars spaced every 18u
    n_bars = max(4, int(round(width / 18.0)) + 1)
    for x in np.linspace(-hw + 3.0, hw - 3.0, n_bars):
        m.box((x, 0, h * 0.5), (2.8, 2.2, h * 0.5), "prop_iron", bevel=0.3)
    # Compact bolted steel warning sign right in the center (46 x 34u at Z = 64..98, both sides!)
    sw, sh, sz = 24.0, 18.0, 82.0
    m.box((0, 0, sz), (sw + 1.0, 3.6, sh + 1.0), "prop_steel_dark", bevel=0.3)
    for sy in (-1.0, 1.0):
        m.new_group()
        y = sy * 3.85
        if sy > 0:
            # Looking from +Y toward origin: +X is left, -X is right!
            m.quad((sw, y, sz - sh), (-sw, y, sz - sh), (-sw, y, sz + sh), (sw, y, sz + sh), sign_mat, _quad_uv(0, 0, 1, 1))
        else:
            # Looking from -Y toward origin: -X is left, +X is right!
            m.quad((-sw, y, sz - sh), (sw, y, sz - sh), (sw, y, sz + sh), (-sw, y, sz + sh), sign_mat, _quad_uv(0, 0, 1, 1))
    phys = [cuboid(-hw, hw, -4.0, 4.0, 0.0, h)]
    return m, phys, "metal", 290.0


def build_curtain_panel():
    """TBMG crimson pleated sliding window curtain panel + wrought-iron rail!"""
    m = Mesh()
    hw, h = 28.0, 78.0
    # Sculpted wavy pleated curtain panel (`Z = 0..78`)
    n = 16
    xs = np.linspace(-hw, hw, n + 1)
    for i in range(n):
        x0, x1 = xs[i], xs[i + 1]
        y0 = 1.8 * math.sin(i / n * math.tau * 3.0)
        y1 = 1.8 * math.sin((i + 1) / n * math.tau * 3.0)
        u0, u1 = i / n, (i + 1) / n
        m.new_group()
        m.quad((x0, y0 - 0.8, 0), (x1, y1 - 0.8, 0), (x1, y1 - 0.8, h), (x0, y0 - 0.8, h), "prop_curtain", _quad_uv(u0, 0, u1, 1))
        m.new_group()
        m.quad((x1, y1 + 0.8, 0), (x0, y0 + 0.8, 0), (x0, y0 + 0.8, h), (x1, y1 + 0.8, h), "prop_curtain", _quad_uv(u0, 0, u1, 1))
    # Wrought-iron curtain rod along top (`Z = 78..83`)
    m.cyl((-hw - 5.0, 0, h + 2.5), (hw + 5.0, 0, h + 2.5), 1.8, "prop_iron", n=10)
    phys = [cuboid(-hw, hw, -3.0, 3.0, 0.0, h + 4.0)]
    return m, phys, "carpet", 15.0


# ===================================================================== COMPILE & PREVIEW
def compile_prop(key, mesh, phys, surfaceprop, mass):
    d = os.path.join(WORK, key)
    os.makedirs(d, exist_ok=True)
    write_smd(os.path.join(d, "body.smd"), mesh)
    blank_smd(os.path.join(d, "idle.smd"))
    write_phys_smd(os.path.join(d, "phys.smd"), phys)

    qc = [
        f'$modelname "tbmg/props/{key}.mdl"',
        f'$cdmaterials "{MODEL_REL}/"',
        f'$surfaceprop "{surfaceprop}"',
        '$body "body" "body.smd"',
        '$sequence "idle" "idle.smd"',
        '$collisionmodel "phys.smd"',
        "{",
        f"\t$mass {mass:.1f}",
        "\t$concave",
        "\t$maxconvexpieces 12",
        "}",
    ]
    with open(os.path.join(d, "model.qc"), "w", newline="\n") as f:
        f.write("\n".join(qc) + "\n")

    r = subprocess.run([STUDIOMDL, "-game", GAME, "-nop4", os.path.join(d, "model.qc")], capture_output=True, text=True, cwd=d)
    built_dir = os.path.join(GAME, *MODEL_REL.split("/"))
    mdl_src = os.path.join(built_dir, f"{key}.mdl")
    if r.returncode != 0 or not os.path.isfile(mdl_src):
        print(r.stdout[-3500:], r.stderr[-1000:])
        raise SystemExit(f"studiomdl failed for prop {key}!")

    os.makedirs(MODEL_OUT, exist_ok=True)
    for ext in EXTS:
        src = os.path.join(built_dir, key + ext)
        dst = os.path.join(MODEL_OUT, key + ext)
        if os.path.isfile(src):
            shutil.copyfile(src, dst)
            os.remove(src)
    for ext in UNUSED:
        for folder in (built_dir, MODEL_OUT):
            fp = os.path.join(folder, key + ext)
            if os.path.isfile(fp):
                os.remove(fp)
    print(f"SUCCESS! Compiled {os.path.join(MODEL_OUT, key + '.mdl')} ({len(mesh.tris)} tris, mass={mass}kg)")


def render_prop_panel(mesh, textures, title, az_deg, el_deg, pw=340, ph=360):
    """Simple crisp textured software renderer for verifying Mesh props."""
    pts = np.array([v for _, _, tri, _ in mesh.tris for v in tri], float)
    lo, hi = pts.min(0), pts.max(0)
    tgt = 0.5 * (lo + hi)
    span = max(np.linalg.norm(hi - lo), 1.0)
    dist = span * 1.42

    a, e = math.radians(az_deg), math.radians(el_deg)
    eye = tgt + dist * np.array([math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)])
    fwd = (tgt - eye) / np.linalg.norm(tgt - eye)
    right = np.cross(fwd, (0.0, 0.0, 1.0))
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    f = (ph / 2.0) / math.tan(math.radians(34.0) / 2.0)

    col = np.full((ph, pw, 3), (30.0, 34.0, 42.0))
    depth = np.full((ph, pw), 1e18)
    key_l = np.array([0.45, -0.55, 0.72])
    key_l /= np.linalg.norm(key_l)

    tex_arr = {k: np.asarray(im.convert("RGBA"), float) for k, im in textures.items()}

    for mat, _g, p3, uv3 in mesh.tris:
        P = np.array(p3, float)
        Q = P - eye
        Z = Q @ fwd
        if np.any(Z <= 0.5):
            continue
        S = np.stack([pw / 2.0 + f * (Q @ right) / Z, ph / 2.0 - f * (Q @ up) / Z], 1)
        p0, p1, p2 = S[0], S[1], S[2]
        area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0])
        if abs(area) < 1e-6:
            continue
        n = np.cross(P[1] - P[0], P[2] - P[0])
        nl = np.linalg.norm(n)
        if nl < 1e-6:
            continue
        n /= nl
        if np.dot(n, eye - P[0]) < 0:
            n = -n  # $nocull double-sided lighting
        x0, x1 = max(int(min(p0[0], p1[0], p2[0])), 0), min(int(max(p0[0], p1[0], p2[0])) + 1, pw - 1)
        y0, y1 = max(int(min(p0[1], p1[1], p2[1])), 0), min(int(max(p0[1], p1[1], p2[1])) + 1, ph - 1)
        if x1 < x0 or y1 < y0:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        l0 = ((p1[0] - X) * (p2[1] - Y) - (p1[1] - Y) * (p2[0] - X)) / area
        l1 = ((p2[0] - X) * (p0[1] - Y) - (p2[1] - Y) * (p0[0] - X)) / area
        l2 = 1.0 - l0 - l1
        inside = (l0 >= -1e-4) & (l1 >= -1e-4) & (l2 >= -1e-4)
        if not inside.any():
            continue
        yy, xx = (Y[inside] - 0.5).astype(int), (X[inside] - 0.5).astype(int)
        w = np.stack([l0[inside], l1[inside], l2[inside]], 1)
        z = 1.0 / (w @ (1.0 / Z))
        win = z < depth[yy, xx]
        if not win.any():
            continue
        yy, xx, w, z = yy[win], xx[win], w[win], z[win]
        uv = w @ np.array(uv3, float)
        ta = tex_arr.get(mat)
        if ta is None:
            continue
        tx = np.clip((uv[:, 0] * ta.shape[1]).astype(int), 0, ta.shape[1] - 1)
        ty = np.clip((uv[:, 1] * ta.shape[0]).astype(int), 0, ta.shape[0] - 1)
        rgba = ta[ty, tx]
        alpha = rgba[:, 3:4] / 255.0
        half = float(np.dot(n, key_l)) * 0.5 + 0.5
        shade = 0.45 + 0.65 * (half ** 1.5)
        lit = np.clip(rgba[:, :3] * shade, 0, 255)
        depth[yy, xx] = z
        col[yy, xx] = col[yy, xx] * (1.0 - alpha) + lit * alpha

    im = Image.fromarray(col.astype(np.uint8), "RGB")
    d = ImageDraw.Draw(im)
    d.rectangle((6, 6, 12 + len(title) * 7, 26), fill=(12, 14, 20))
    d.text((10, 10), title, fill=(242, 246, 252))
    return im


def main():
    textures = build_prop_textures()

    specs = [
        ("milkymilk",      build_milkymilk(),                                  -58.0, 16.0, "Milkymilk Carton (Front+Side)"),
        ("vault_door",     build_vault_door(),                                  62.0, 14.0, "TBMG Bank Vault Door"),
        ("scp_blast_door", build_scp_blast_door(),                              62.0, 12.0, "SCP Blast Door"),
        ("cell_door",      build_cell_door(),                                   64.0, 12.0, "MCPD Holding Cell Door"),
        ("mansion_gate",   build_mansion_gate(),                                62.0, 12.0, "Mansion Iron Gate Leaf"),
        ("police_gate",    _build_yard_gate(216.0, "prop_sign_police"),         68.0, 10.0, "MCPD Police Yard Gate"),
        ("sheriff_gate",   _build_yard_gate(236.0, "prop_sign_sheriff"),        68.0, 10.0, "Sheriff Yard Gate"),
        ("curtain_panel",  build_curtain_panel(),                              -64.0, 12.0, "Sliding Window Curtain"),
    ]

    panels = []
    for key, (mesh, phys, surf, mass), az, el, label in specs:
        compile_prop(key, mesh, phys, surf, mass)
        panels.append(render_prop_panel(mesh, textures, label, az, el))

    # Clean up empty temp garrysmod/models/tbmg/props dir
    built_dir = os.path.join(GAME, *MODEL_REL.split("/"))
    try:
        if os.path.isdir(built_dir) and not os.listdir(built_dir):
            os.rmdir(built_dir)
    except OSError:
        pass

    # Assemble 4x2 verification contact sheet
    pw, ph = 340, 360
    sheet = Image.new("RGB", (pw * 4, ph * 2), (20, 22, 28))
    for i, p in enumerate(panels):
        sheet.paste(p, ((i % 4) * pw, (i // 4) * ph))
    art_preview = r"C:\Users\Michael\.gemini\antigravity\brain\32674dba-badc-4958-8053-5fb12c53482e\props_preview.png"
    sheet.save(art_preview)
    print(f"Props verification sheet saved: {art_preview}")


if __name__ == "__main__":
    main()
