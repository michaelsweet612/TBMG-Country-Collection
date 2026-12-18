"""Read the compiled files back and check they match the design: size, orientation, collision pieces."""
import os
import struct
import sys
import numpy as np
from catalog import VEHICLES, EXTRAS
import build


def vvd_bounds(path):
    d = open(path, "rb").read()
    n = struct.unpack_from("<i", d, 16)[0]
    start = struct.unpack_from("<i", d, 56)[0]
    v = np.frombuffer(d, np.float32, offset=start).reshape(-1)[:n*12].reshape(n, 12)
    return n, v[:, 4:7].min(0), v[:, 4:7].max(0)


def phy_pieces(path):
    """Bounds of every convex piece, in Source units."""
    d = open(path, "rb").read()
    hsize, _, solids, _ = struct.unpack_from("<iiii", d, 0)
    off, out = hsize, []
    for _ in range(solids):
        size = struct.unpack_from("<i", d, off)[0]
        base = off + 4
        surf = base + 28                       # collideheader_t + compactsurfaceheader_t
        root = surf + struct.unpack_from("<i", d, surf + 32)[0]
        stack = [root]
        while stack:
            node = stack.pop()
            right, ledge = struct.unpack_from("<ii", d, node)
            if right:
                stack += [node + 28, node + right]
                continue
            lg = node + ledge
            pofs = struct.unpack_from("<i", d, lg)[0]
            ntri = struct.unpack_from("<h", d, lg + 12)[0]
            idx = set()
            for t in range(ntri):
                for e in range(3):
                    idx.add(struct.unpack_from("<H", d, lg + 16 + t*16 + 4 + e*4)[0])
            pts = np.array([struct.unpack_from("<3f", d, lg + pofs + i*16) for i in idx])
            hl = np.stack([pts[:, 0], pts[:, 2], -pts[:, 1]], 1) / 0.0254   # IVP metres -> Source units
            out.append((hl.min(0), hl.max(0)))
        off += 4 + size
    return out


def stale_colours():
    """Models whose colour slots are not the ones their design uses now."""
    out = []
    for v in [fn() for fn in VEHICLES.values()] + [fn() for fn in EXTRAS.values()]:
        meshes = [v.m] + list(v.bars or []) + ([v.bull] if v.bull else []) + (list(build.wheel_meshes(v)) if v.wheels else []) + ([build.shut_doors(v)] if "doors" in v.extra else [])
        want = {(int(t[3][0][0] * 16), int(t[3][0][1] * 16)) for m in meshes for t in m.tris if t[0] in ("pal", "chrome", "glow")}
        d = open(os.path.join(build.MODEL_OUT, v.key + ".vvd"), "rb").read()
        n, start = struct.unpack_from("<i", d, 16)[0], struct.unpack_from("<i", d, 56)[0]
        uv = np.frombuffer(d, np.float32, offset=start, count=n * 12).reshape(n, 12)[:, 10:12] * 16 - 0.5
        have = {(int(round(a)), int(round(b))) for a, b in uv if abs(a - round(a)) < 0.002 and abs(b - round(b)) < 0.002}
        if want - have:
            out.append(v.key)
    return out


if __name__ == "__main__":
    bad = 0
    for key in sys.argv[1:] or VEHICLES:
        v = VEHICLES[key]()
        xf = build.to_entity(v)
        meshes = [v.m] + (v.bars or []) + ([v.bull] if v.bull else []) + (list(build.wheel_meshes(v)) if v.wheels else []) + ([build.shut_doors(v)] if "doors" in v.extra else [])
        pts = np.array([xf(p) for mm in meshes for t in mm.tris for p in t[2]])
        n, lo, hi = vvd_bounds(os.path.join(build.MODEL_OUT, key + ".dx90.vtx").replace(".dx90.vtx", ".vvd"))
        ph = phy_pieces(os.path.join(build.MODEL_OUT, key + ".phy"))
        plo = np.min([a for a, _ in ph], 0)
        phi = np.max([b for _, b in ph], 0)
        hull = np.array([xf(p) for piece in v.phys for p in piece])
        if v.wheels:                    # a model with bones is stored turned a quarter; in game it lines up
            lo, hi = np.array((-hi[1], lo[0], lo[2])), np.array((-lo[1], hi[0], hi[2]))
        mesh_ok = np.allclose(lo, pts.min(0), atol=4) and np.allclose(hi, pts.max(0), atol=4)
        phys_ok = len(ph) == len(v.phys) and np.allclose(plo, hull.min(0), atol=2) and np.allclose(phi, hull.max(0), atol=2)
        bad += not (mesh_ok and phys_ok)
        print("%-17s verts %6d  body %s  collision %s (%d pieces)" % (key, n, "ok" if mesh_ok else "BAD", "ok" if phys_ok else "BAD", len(ph)))
        if not mesh_ok:
            print("    mesh", lo, hi, "\n    design", pts.min(0), pts.max(0))
        if not phys_ok:
            print("    phys", plo, phi, "\n    design", hull.min(0), hull.max(0))
    stale = stale_colours()
    if stale:
        print("WRONG COLOURS (model built with another paint sheet, rebuild it):", ", ".join(stale))
    bad += len(stale)
    print("problems:", bad)
