"""Read the compiled files back and check they match the design: size, orientation, collision pieces."""
import os
import struct
import sys
import numpy as np
from catalog import VEHICLES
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


if __name__ == "__main__":
    bad = 0
    for key in sys.argv[1:] or VEHICLES:
        v = VEHICLES[key]()
        xf = build.to_entity(v)
        meshes = [v.m] + (v.bars or []) + ([v.bull] if v.bull else []) + ([build.static_wheels(v)] if v.wheels else [])
        pts = np.array([xf(p) for mm in meshes for t in mm.tris for p in t[2]])
        n, lo, hi = vvd_bounds(os.path.join(build.MODEL_OUT, key + ".dx90.vtx").replace(".dx90.vtx", ".vvd"))
        ph = phy_pieces(os.path.join(build.MODEL_OUT, key + ".phy"))
        plo = np.min([a for a, _ in ph], 0)
        phi = np.max([b for _, b in ph], 0)
        hull = np.array([xf(p) for piece in v.phys for p in piece])
        mesh_ok = np.allclose(lo, pts.min(0), atol=4) and np.allclose(hi, pts.max(0), atol=4)
        phys_ok = len(ph) == len(v.phys) and np.allclose(plo, hull.min(0), atol=2) and np.allclose(phi, hull.max(0), atol=2)
        bad += not (mesh_ok and phys_ok)
        print("%-17s verts %6d  body %s  collision %s (%d pieces)" % (key, n, "ok" if mesh_ok else "BAD", "ok" if phys_ok else "BAD", len(ph)))
        if not mesh_ok:
            print("    mesh", lo, hi, "\n    design", pts.min(0), pts.max(0))
        if not phys_ok:
            print("    phys", plo, phi, "\n    design", hull.min(0), hull.max(0))
    print("problems:", bad)
