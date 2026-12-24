"""Render crisp aerial 3D map thumbnails (maps/thumb/<map>.png) directly from compiled Source BSPs.

Reads world brush faces, displacements (with grass/earth/rock alpha blending), and static prop trees
directly from each .bsp file so the Garry's Mod map-select icons always match the actual compiled map.

usage: python tools/map/thumbs.py
"""
import math
import os
import re
import struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
MAPS = os.path.join(REPO, "maps")
THUMBS = os.path.join(MAPS, "thumb")


def _read_bsp(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, ver = struct.unpack_from("<4si", data, 0)
    assert magic == b"VBSP", f"Not a VBSP file: {path}"
    lumps = [struct.unpack_from("<iiii", data, 8 + i * 16) for i in range(64)]

    # Entities: detect skyname (day vs night)
    e_off, e_len = lumps[0][0], lumps[0][1]
    ents = data[e_off:e_off + e_len].decode("latin1", errors="replace")
    m_sky = re.search(r'"skyname"\s+"([^"]+)"', ents)
    sky = m_sky.group(1).lower() if m_sky else "sky_day01_01"
    night = "borealis" in sky or "night" in sky

    # Vertices (lump 3)
    v_off, v_len = lumps[3][0], lumps[3][1]
    verts = np.frombuffer(data, dtype="<f4", count=v_len // 4, offset=v_off).reshape(-1, 3)

    # Edges (lump 12) & Surfedges (lump 13)
    ed_off, ed_len = lumps[12][0], lumps[12][1]
    edges = np.frombuffer(data, dtype="<u2", count=ed_len // 2, offset=ed_off).reshape(-1, 2)
    se_off, se_len = lumps[13][0], lumps[13][1]
    surfedges = np.frombuffer(data, dtype="<i4", count=se_len // 4, offset=se_off)

    # Planes (lump 1): 20 bytes each (3f normal, 1f dist, 1i type)
    pl_off, pl_len = lumps[1][0], lumps[1][1]
    n_planes = pl_len // 20
    plane_normals = np.zeros((n_planes, 3), dtype=np.float32)
    for i in range(n_planes):
        plane_normals[i] = struct.unpack_from("<3f", data, pl_off + i * 20)

    # Texdata strings (lump 43 & 44)
    ts_off, ts_len = lumps[43][0], lumps[43][1]
    tt_off, tt_len = lumps[44][0], lumps[44][1]
    sdata = data[ts_off:ts_off + ts_len]
    str_table = struct.unpack_from(f"<{tt_len // 4}i", data, tt_off)
    str_names = []
    for o in str_table:
        end = sdata.find(b"\x00", o)
        str_names.append(sdata[o:end].decode("latin1").lower())

    # Texdata (lump 2): 32 bytes each (3f reflectivity, 1i nameStringTableID, 4i dims)
    td_off, td_len = lumps[2][0], lumps[2][1]
    n_td = td_len // 32
    texdata = []
    for i in range(n_td):
        rx, ry, rz, sid = struct.unpack_from("<3fi", data, td_off + i * 32)
        name = str_names[sid] if 0 <= sid < len(str_names) else ""
        texdata.append((name, (rx, ry, rz)))

    # Texinfo (lump 6): 72 bytes each (8f textureVecs, 8f lightmapVecs, 1i flags, 1i texdata)
    ti_off, ti_len = lumps[6][0], lumps[6][1]
    n_ti = ti_len // 72
    texinfo = []
    for i in range(n_ti):
        vals = struct.unpack_from("<8f32xii", data, ti_off + i * 72)
        texinfo.append((vals[:4], vals[4:8], vals[8], vals[9]))

    # DispVerts (lump 33): 20 bytes each (3f vec, 1f dist, 1f alpha)
    dv_off, dv_len = lumps[33][0], lumps[33][1]
    n_dv = dv_len // 20
    disp_verts = np.frombuffer(data, dtype="<f4", count=n_dv * 5, offset=dv_off).reshape(-1, 5) if n_dv else np.zeros((0, 5), dtype=np.float32)

    # DispInfo (lump 26): 176 bytes each: 3f startPos, 1i dispVertStart, 1i dispTriStart, 1i power, ...
    di_off, di_len = lumps[26][0], lumps[26][1]
    n_di = di_len // 176
    dispinfos = []
    for i in range(n_di):
        sx, sy, sz, dv_start, dt_start, power = struct.unpack_from("<3fiii", data, di_off + i * 176)
        dispinfos.append(((sx, sy, sz), dv_start, power))

    # Faces (lump 7): 56 bytes each
    f_off, f_len = lumps[7][0], lumps[7][1]
    n_faces = f_len // 56
    faces = []
    for i in range(n_faces):
        planenum, side, onNode, firstedge, numedges, ti_idx, di_idx = struct.unpack_from("<HBBihhh", data, f_off + i * 56)
        faces.append((planenum, side, firstedge, numedges, ti_idx, di_idx))

    # Static props (lump 35 = game lump -> 'sprp') for tree/hedge placement
    trees = []
    gl_off, gl_len = lumps[35][0], lumps[35][1]
    if gl_len >= 4:
        gl_count = struct.unpack_from("<i", data, gl_off)[0]
        for g in range(gl_count):
            gid, gflags, gver, goff, glen = struct.unpack_from("<IHHii", data, gl_off + 4 + g * 16)
            if gid == 0x73707270:  # 'sprp'
                p = goff
                dict_n = struct.unpack_from("<i", data, p)[0]
                p += 4
                models = []
                for _ in range(dict_n):
                    raw = data[p:p + 128].split(b"\x00", 1)[0].decode("latin1").lower()
                    models.append(raw)
                    p += 128
                leaf_n = struct.unpack_from("<i", data, p)[0]
                p += 4 + leaf_n * 2
                prop_n = struct.unpack_from("<i", data, p)[0]
                p += 4
                if prop_n > 0:
                    stride = (goff + glen - p) // prop_n
                    for _ in range(prop_n):
                        ox, oy, oz = struct.unpack_from("<3f", data, p)
                        ptype = struct.unpack_from("<H", data, p + 24)[0]
                        if 0 <= ptype < len(models) and oz > -500:
                            mname = models[ptype]
                            if "tree" in mname or "hedge" in mname:
                                kind = "pine" if "pine" in mname else ("dead" if "dead" in mname else ("hedge" if "hedge" in mname else "decid"))
                                trees.append((ox, oy, oz, kind))
                        p += stride
                break

    return {
        "night": night,
        "verts": verts,
        "edges": edges,
        "surfedges": surfedges,
        "planes": plane_normals,
        "texdata": texdata,
        "texinfo": texinfo,
        "disp_verts": disp_verts,
        "dispinfos": dispinfos,
        "faces": faces,
        "trees": trees,
    }


def _mat_color(name, refl, night):
    """Map BSP material name + reflectivity to a rich RGB base color (0..1) and emissive flag."""
    if not name or name.startswith("tools/"):
        return None
    n = name.lower()
    if "skybox" in n or "nodraw" in n or "hint" in n or "skip" in n or "trigger" in n or "clip" in n or "occluder" in n or "invisible" in n:
        return None
    if "water" in n or "creek" in n:
        if night:
            return ((0.06, 0.13, 0.15), 0.0)
        return ((0.16, 0.34, 0.36), 0.0) if "murky" in n else ((0.18, 0.48, 0.68), 0.0)
    if "yard" in n or "grass" in n or "land_mud" in n or "land" in n:
        return ((0.14, 0.23, 0.12), 0.0) if night else ((0.33, 0.52, 0.22), 0.0)
    if "field" in n:
        return ((0.22, 0.20, 0.11), 0.0) if night else ((0.64, 0.56, 0.28), 0.0)
    if "earth" in n:
        return ((0.20, 0.16, 0.12), 0.0) if night else ((0.52, 0.41, 0.29), 0.0)
    if "crag" in n:
        return ((0.18, 0.18, 0.20), 0.0) if night else ((0.44, 0.43, 0.40), 0.0)
    if "sludge" in n:
        return ((0.17, 0.20, 0.14), 0.0) if night else ((0.50, 0.46, 0.34), 0.0)
    if "rot" in n:
        return ((0.15, 0.13, 0.18), 0.0) if night else ((0.30, 0.27, 0.32), 0.0)
    if "highway" in n or "road_" in n or "lot" in n or "lane_country" in n:
        return ((0.11, 0.12, 0.14), 0.0) if night else ((0.22, 0.23, 0.25), 0.0)
    if "sidewalk" in n or "curb" in n or "stone" in n or "floor_light" in n:
        return ((0.22, 0.23, 0.25), 0.0) if night else ((0.66, 0.65, 0.62), 0.0)
    if "roof_top" in n:
        return ((0.14, 0.15, 0.18), 0.0) if night else ((0.34, 0.36, 0.39), 0.0)
    if "slate" in n:
        return ((0.13, 0.15, 0.19), 0.0) if night else ((0.28, 0.31, 0.37), 0.0)
    if "barn" in n:
        return ((0.30, 0.11, 0.10), 0.0) if night else ((0.64, 0.20, 0.16), 0.0)
    if "brick" in n:
        return ((0.28, 0.15, 0.12), 0.0) if night else ((0.58, 0.31, 0.24), 0.0)
    if "plaster" in n or "trim" in n:
        return ((0.30, 0.29, 0.27), 0.0) if night else ((0.82, 0.80, 0.74), 0.0)
    if "concrete" in n:
        return ((0.22, 0.22, 0.23), 0.0) if night else ((0.56, 0.55, 0.52), 0.0)
    if "metal" in n:
        return ((0.18, 0.20, 0.22), 0.0) if night else ((0.42, 0.45, 0.48), 0.0)
    if "wood" in n:
        return ((0.22, 0.16, 0.11), 0.0) if night else ((0.52, 0.38, 0.25), 0.0)
    if "glass" in n or "window" in n:
        if night and "lit" in n:
            return ((0.98, 0.84, 0.46), 0.95)
        return ((0.22, 0.30, 0.38), 0.0) if night else ((0.48, 0.64, 0.76), 0.0)
    if "sign_" in n:
        if "supermarket" in n:
            return ((0.12, 0.42, 0.72), 0.5 if night else 0.1)
        if "sheriff" in n:
            return ((0.42, 0.30, 0.16), 0.4 if night else 0.0)
        if "police" in n:
            return ((0.15, 0.28, 0.56), 0.5 if night else 0.0)
        if "hospital" in n:
            return ((0.85, 0.18, 0.18), 0.5 if night else 0.0)
        return ((0.72, 0.62, 0.36), 0.4 if night else 0.0)
    if "wall_" in n and "_lit" in n:
        # Nighttime lit city facade blocks (tbmg_main_city_optimized)
        if "brick" in n:
            return ((0.16, 0.09, 0.08), 1.0)
        if "tan" in n:
            return ((0.17, 0.14, 0.10), 1.0)
        if "office" in n:
            return ((0.10, 0.13, 0.19), 1.0)
        if "police" in n:
            return ((0.11, 0.15, 0.24), 1.0)
        return ((0.14, 0.14, 0.16), 1.0)
    if "building_template" in n:
        # Vary tone nicely across building template variants using reflectivity + hash
        h = sum(ord(c) * (i + 1) for i, c in enumerate(n)) % 5
        palettes = [
            (0.62, 0.36, 0.27),  # warm brick apartment
            (0.36, 0.49, 0.62),  # steel-blue office
            (0.70, 0.60, 0.46),  # sandstone tan
            (0.56, 0.56, 0.54),  # light concrete
            (0.47, 0.40, 0.35),  # slate brown
        ]
        c = palettes[h]
        if night:
            c = (c[0] * 0.26, c[1] * 0.26, c[2] * 0.32)
        return (c, 1.0 if night else 0.6)
    # Fallback to real BSP reflectivity boosted from linear to sRGB
    c = tuple(min(0.88, max(0.14, (max(0.0, ch) ** 0.48) * (0.45 if night else 0.95))) for ch in refl)
    return (c, 0.0)


def _extract_triangles(bsp):
    """Extract arrays of triangles: p0, p1, p2 (N, 3), colors (N, 3), normals (N, 3), flags (N,)"""
    verts = bsp["verts"]
    edges = bsp["edges"]
    surfedges = bsp["surfedges"]
    planes = bsp["planes"]
    texdata = bsp["texdata"]
    texinfo = bsp["texinfo"]
    disp_verts = bsp["disp_verts"]
    dispinfos = bsp["dispinfos"]
    night = bsp["night"]

    p0_list, p1_list, p2_list = [], [], []
    col_list, nrm_list, emit_list = [], [], []

    grass_col = np.array([0.14, 0.23, 0.12] if night else [0.33, 0.52, 0.22], dtype=np.float32)
    dirt_col = np.array([0.22, 0.18, 0.14] if night else [0.54, 0.44, 0.31], dtype=np.float32)
    rock_col = np.array([0.20, 0.20, 0.22] if night else [0.47, 0.46, 0.43], dtype=np.float32)

    for planenum, side, firstedge, numedges, ti_idx, di_idx in bsp["faces"]:
        if numedges < 3 or ti_idx < 0 or ti_idx >= len(texinfo):
            continue
        tvec_u, tvec_v, tflags, td_idx = texinfo[ti_idx]
        if td_idx < 0 or td_idx >= len(texdata):
            continue
        mname, refl = texdata[td_idx]
        mc = _mat_color(mname, refl, night)
        if mc is None:
            continue
        base_col, emit = mc

        # Gather polygon vertices
        poly = []
        for k in range(numedges):
            se = int(surfedges[firstedge + k])
            vidx = int(edges[se][0]) if se >= 0 else int(edges[-se][1])
            poly.append(verts[vidx])
        poly = np.asarray(poly, dtype=np.float32)
        if poly[:, 2].max() < -1800.0:
            continue  # Skip 3D skybox room below the map

        if di_idx >= 0 and di_idx < len(dispinfos) and len(poly) == 4:
            # Build displacement mesh
            start_pos, dv_start, power = dispinfos[di_idx]
            n = (1 << power) + 1
            # Rotate quad corners so corner 0 matches start_pos
            dists = np.sum((poly - np.array(start_pos, dtype=np.float32)) ** 2, axis=1)
            c0 = int(np.argmin(dists))
            c = [poly[(c0 + k) % 4] for k in range(4)]

            grid = np.zeros((n, n, 3), dtype=np.float32)
            alpha = np.zeros((n, n), dtype=np.float32)
            dv = disp_verts[dv_start:dv_start + n * n]
            for i in range(n):
                u = i / float(n - 1)
                e0 = c[0] * (1.0 - u) + c[1] * u
                e1 = c[3] * (1.0 - u) + c[2] * u
                for j in range(n):
                    v = j / float(n - 1)
                    idx = i * n + j
                    base_p = e0 * (1.0 - v) + e1 * v
                    grid[i, j] = base_p + dv[idx, :3] * dv[idx, 3]
                    alpha[i, j] = dv[idx, 4] / 255.0

            # Emit 2 triangles per displacement cell
            is_land = "land" in mname
            for i in range(n - 1):
                for j in range(n - 1):
                    a00, a10, a11, a01 = grid[i, j], grid[i + 1, j], grid[i + 1, j + 1], grid[i, j + 1]
                    al = float(0.25 * (alpha[i, j] + alpha[i + 1, j] + alpha[i + 1, j + 1] + alpha[i, j + 1]))
                    al = max(0.0, min(1.0, al))
                    z_avg = float(0.25 * (a00[2] + a10[2] + a11[2] + a01[2]))
                    if is_land:
                        # High slopes blend gently toward earthy rock; low roads blend toward warm dirt
                        blend_target = rock_col if z_avg > 850.0 else dirt_col
                        col = grass_col * (1.0 - al) + blend_target * al
                    else:
                        col = np.array(base_col, dtype=np.float32)
                    for q0, q1, q2 in ((a00, a10, a11), (a00, a11, a01)):
                        nrm = np.cross(q1 - q0, q2 - q0)
                        ln = float(np.linalg.norm(nrm))
                        if ln < 1e-4:
                            continue
                        nrm /= ln
                        if nrm[2] < 0:
                            nrm = -nrm
                        p0_list.append(q0)
                        p1_list.append(q1)
                        p2_list.append(q2)
                        col_list.append(col)
                        nrm_list.append(nrm)
                        emit_list.append(emit)
        else:
            nrm = planes[planenum].copy()
            if side:
                nrm = -nrm
            # Subtle warm building accent & road stripe variation
            col = np.array(base_col, dtype=np.float32)
            # Triangulate convex face fan
            for k in range(1, len(poly) - 1):
                p0_list.append(poly[0])
                p1_list.append(poly[k])
                p2_list.append(poly[k + 1])
                col_list.append(col)
                nrm_list.append(nrm)
                emit_list.append(emit)

    # Add stylized 3D tree canopies from static props so woods & countryside look lush
    for ox, oy, oz, kind in bsp["trees"]:
        if kind == "hedge":
            r, h = 42.0, 58.0
            c_top = np.array([0.11, 0.24, 0.10] if night else [0.22, 0.44, 0.18], dtype=np.float32)
        elif kind == "dead":
            r, h = 55.0, 190.0
            c_top = np.array([0.16, 0.14, 0.12] if night else [0.34, 0.29, 0.24], dtype=np.float32)
        elif kind == "pine":
            r, h = 95.0, 340.0
            c_top = np.array([0.08, 0.17, 0.09] if night else [0.16, 0.34, 0.16], dtype=np.float32)
        else:
            r, h = 115.0, 290.0
            c_top = np.array([0.11, 0.21, 0.10] if night else [0.24, 0.45, 0.18], dtype=np.float32)
        base_z = oz + (12.0 if kind == "hedge" else 70.0)
        apex = np.array([ox, oy, oz + h], dtype=np.float32)
        ring = [
            np.array([ox + r * math.cos(a), oy + r * math.sin(a), base_z], dtype=np.float32)
            for a in (0.0, math.pi * 0.5, math.pi, math.pi * 1.5)
        ]
        for k in range(4):
            q0, q1, q2 = ring[k], ring[(k + 1) % 4], apex
            nrm = np.cross(q1 - q0, q2 - q0)
            ln = float(np.linalg.norm(nrm))
            if ln > 1e-4:
                nrm /= ln
                if nrm[2] < 0:
                    nrm = -nrm
                p0_list.append(q0)
                p1_list.append(q1)
                p2_list.append(q2)
                col_list.append(c_top)
                nrm_list.append(nrm)
                emit_list.append(0.0)

    return (
        np.asarray(p0_list, dtype=np.float32),
        np.asarray(p1_list, dtype=np.float32),
        np.asarray(p2_list, dtype=np.float32),
        np.asarray(col_list, dtype=np.float32),
        np.asarray(nrm_list, dtype=np.float32),
        np.asarray(emit_list, dtype=np.float32),
    )


def render_bsp(bsp_path, out_path, cam_pos, look_at, fov_deg=44.0, size=512, ssaa=2):
    bsp = _read_bsp(bsp_path)
    night = bsp["night"]
    p0, p1, p2, col, nrm, emit = _extract_triangles(bsp)

    W = H = size * ssaa
    cam = np.array(cam_pos, dtype=np.float32)
    target = np.array(look_at, dtype=np.float32)
    fwd = target - cam
    fwd /= np.linalg.norm(fwd)
    up_w = np.array([0.0, 0.0, 1.0], dtype=np.float32)
    right = np.cross(fwd, up_w)
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)

    # Transform vertices to camera space (cx = right, cy = up, cz = forward depth)
    def to_cam(pts):
        d = pts - cam
        return np.stack([d @ right, d @ up, d @ fwd], axis=1)

    c0, c1, c2 = to_cam(p0), to_cam(p1), to_cam(p2)
    # Keep triangles completely in front of near plane
    valid = (c0[:, 2] > 200.0) & (c1[:, 2] > 200.0) & (c2[:, 2] > 200.0)
    c0, c1, c2 = c0[valid], c1[valid], c2[valid]
    p0, p1, p2 = p0[valid], p1[valid], p2[valid]
    col, nrm, emit = col[valid], nrm[valid], emit[valid]

    # Perspective projection
    f = (0.5 * W) / math.tan(math.radians(fov_deg * 0.5))
    sx0, sy0 = (c0[:, 0] / c0[:, 2]) * f + W * 0.5, H * 0.5 - (c0[:, 1] / c0[:, 2]) * f
    sx1, sy1 = (c1[:, 0] / c1[:, 2]) * f + W * 0.5, H * 0.5 - (c1[:, 1] / c1[:, 2]) * f
    sx2, sy2 = (c2[:, 0] / c2[:, 2]) * f + W * 0.5, H * 0.5 - (c2[:, 1] / c2[:, 2]) * f

    # Directional lighting + sky hemisphere fill + subtle fog
    sun = np.array([-0.48, -0.52, 0.71] if not night else [-0.35, 0.45, 0.82], dtype=np.float32)
    sun /= np.linalg.norm(sun)
    ndotl = np.clip(nrm @ sun, 0.0, 1.0)
    hemi = np.clip(nrm[:, 2] * 0.5 + 0.5, 0.0, 1.0)

    if night:
        sun_col = np.array([0.36, 0.46, 0.70], dtype=np.float32)
        amb_col = np.array([0.22, 0.26, 0.38], dtype=np.float32)
        sky_top = np.array([0.04, 0.06, 0.13], dtype=np.float32)
        sky_bot = np.array([0.09, 0.12, 0.21], dtype=np.float32)
        fog_col = np.array([0.08, 0.11, 0.18], dtype=np.float32)
        fog_start, fog_end = 18000.0, 56000.0
    else:
        sun_col = np.array([1.14, 1.05, 0.90], dtype=np.float32)
        amb_col = np.array([0.46, 0.54, 0.66], dtype=np.float32)
        sky_top = np.array([0.38, 0.62, 0.92], dtype=np.float32)
        sky_bot = np.array([0.76, 0.84, 0.93], dtype=np.float32)
        fog_col = np.array([0.70, 0.78, 0.86], dtype=np.float32)
        fog_start, fog_end = 22000.0, 68000.0

    lit = col * (amb_col * (0.65 + 0.35 * hemi[:, None]) + sun_col * (0.76 * ndotl[:, None]))
    lit = np.clip(lit, 0.0, 1.0)
    is_win_wall = (np.abs(nrm[:, 2]) < 0.25) & (emit >= 0.55)
    win_glow = np.array([0.98, 0.84, 0.40] if night else [0.24, 0.32, 0.42], dtype=np.float32)

    # Atmospheric sky background gradient
    y_grad = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None, None]
    fb = sky_top[None, None, :] * (1.0 - y_grad) + sky_bot[None, None, :] * y_grad
    fb = np.broadcast_to(fb, (H, W, 3)).copy()
    zbuf = np.full((H, W), 1e9, dtype=np.float32)

    # Pre-filter triangles outside viewport or degenerate
    minx = np.maximum(0, np.floor(np.minimum(np.minimum(sx0, sx1), sx2)).astype(np.int32))
    maxx = np.minimum(W - 1, np.ceil(np.maximum(np.maximum(sx0, sx1), sx2)).astype(np.int32))
    miny = np.maximum(0, np.floor(np.minimum(np.minimum(sy0, sy1), sy2)).astype(np.int32))
    maxy = np.minimum(H - 1, np.ceil(np.maximum(np.maximum(sy0, sy1), sy2)).astype(np.int32))
    area = (sx1 - sx0) * (sy2 - sy0) - (sx2 - sx0) * (sy1 - sy0)

    keep = (minx <= maxx) & (miny <= maxy) & (np.abs(area) > 0.25)
    idxs = np.nonzero(keep)[0]

    # Rasterize with barycentric Z-buffer + crisp architectural window grids on facades
    z0_arr, z1_arr, z2_arr = c0[:, 2], c1[:, 2], c2[:, 2]
    for i in idxs:
        x0, x1, y0, y1 = int(minx[i]), int(maxx[i]), int(miny[i]), int(maxy[i])
        ax, ay = float(sx0[i]), float(sy0[i])
        bx, by = float(sx1[i]), float(sy1[i])
        cx_, cy_ = float(sx2[i]), float(sy2[i])
        inv_a = 1.0 / float(area[i])

        xs = np.arange(x0, x1 + 1, dtype=np.float32)[None, :] + 0.5
        ys = np.arange(y0, y1 + 1, dtype=np.float32)[:, None] + 0.5
        w0 = ((bx - xs) * (cy_ - ys) - (cx_ - xs) * (by - ys)) * inv_a
        w1 = ((cx_ - xs) * (ay - ys) - (ax - xs) * (cy_ - ys)) * inv_a
        w2 = 1.0 - w0 - w1
        mask = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not np.any(mask):
            continue
        depth = w0 * float(z0_arr[i]) + w1 * float(z1_arr[i]) + w2 * float(z2_arr[i])
        zb_slice = zbuf[y0:y1 + 1, x0:x1 + 1]
        closer = mask & (depth < zb_slice)
        if not np.any(closer):
            continue
        zb_slice[closer] = depth[closer]
        fog_t = np.clip((depth[closer] - fog_start) / (fog_end - fog_start), 0.0, 0.70)
        fb_slice = fb[y0:y1 + 1, x0:x1 + 1]
        if is_win_wall[i]:
            # World-space architectural window grid on building facades
            cw0, cw1, cw2 = w0[closer], w1[closer], w2[closer]
            wx = cw0 * float(p0[i, 0]) + cw1 * float(p1[i, 0]) + cw2 * float(p2[i, 0])
            wy = cw0 * float(p0[i, 1]) + cw1 * float(p1[i, 1]) + cw2 * float(p2[i, 1])
            wz = cw0 * float(p0[i, 2]) + cw1 * float(p1[i, 2]) + cw2 * float(p2[i, 2])
            horiz = wx if abs(float(nrm[i, 1])) > abs(float(nrm[i, 0])) else wy
            u_cell = np.mod(horiz, 96.0)
            v_cell = np.mod(wz - 24.0, 128.0)
            in_win = (wz > 40.0) & (u_cell > 20.0) & (u_cell < 72.0) & (v_cell > 26.0) & (v_cell < 96.0)
            if night:
                # Deterministic pseudo-random lit windows (about 58% lit at night)
                cell_h = np.mod(np.floor(horiz / 96.0) * 19.0 + np.floor(wz / 128.0) * 37.0 + float(i % 13) * 7.0, 11.0)
                in_win = in_win & (cell_h < 6.5)
            pix = np.broadcast_to(lit[i], (len(cw0), 3)).copy()
            pix[in_win] = win_glow
            fb_slice[closer] = pix * (1.0 - fog_t[:, None]) + fog_col * fog_t[:, None]
        else:
            c_tri = lit[i]
            fb_slice[closer] = c_tri * (1.0 - fog_t[:, None]) + fog_col * fog_t[:, None]

    # Subtle contrast & saturation polish + 2x SSAA downsample
    img = Image.fromarray(np.clip(fb * 255.0, 0, 255).astype(np.uint8), mode="RGB")
    if ssaa > 1:
        img = img.resize((size, size), Image.LANCZOS)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, optimize=True)
    print(f"Rendered {out_path} ({size}x{size}, {len(idxs)} visible tris, night={night})")


def main():
    # 1. tbmg_main_city (v1.3.9 day): tightly framed SSW panoramic aerial showing the connected SW mountain,
    #    countryside + Sheriff Dept + ditch-to-canal, south canal, highway ring, city skyline, Rich Mansion, & east mountain
    render_bsp(
        os.path.join(MAPS, "tbmg_main_city.bsp"),
        os.path.join(THUMBS, "tbmg_main_city.png"),
        cam_pos=(-10200, -19600, 9800),
        look_at=(-1800, -1200, 100),
        fov_deg=47.0,
        size=512,
        ssaa=2,
    )
    # 2. tbmg_main_city_optimized (night): elevated SW aerial over the lit night city & canal
    render_bsp(
        os.path.join(MAPS, "tbmg_main_city_optimized.bsp"),
        os.path.join(THUMBS, "tbmg_main_city_optimized.png"),
        cam_pos=(-9200, -13200, 8200),
        look_at=(0, 800, 120),
        fov_deg=45.0,
        size=512,
        ssaa=2,
    )


if __name__ == "__main__":
    main()
