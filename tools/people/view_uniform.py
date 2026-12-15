"""Draw the metrocop with the uniform texture from the front, side and back (a quick check, no lighting)."""
import sys
import numpy as np
from PIL import Image
import hl2mdl, swat
import officer  # noqa: F401  (sets the officer colours on swat)


def render(m, tex, view, W=380, H=760):
    img = np.full((H, W, 3), 60, np.uint8)
    depth = np.full((H, W), -1e9)
    P = m.pos
    if view == "front":
        sx, depth_axis, flip = P[:, 1], 0, 1          # looking from +x
        d = P[:, 0]
        X = W / 2 - sx * 5.0
    elif view == "back":
        d = -P[:, 0]
        X = W / 2 + P[:, 1] * 5.0
    else:
        d = P[:, 1]
        X = W / 2 + P[:, 0] * 5.0
    Y = H - 30 - P[:, 2] * 9.8
    th, tw = tex.shape[:2]
    for tri in m.tris:
        a, b, c = tri
        if m.materials[m.tri_mat[list(map(tuple, m.tris)).index(tuple(tri))]] != "metrocop_sheet" if False else False:
            continue
        pts = np.array([[X[i], Y[i]] for i in tri])
        x0, x1 = int(max(pts[:, 0].min(), 0)), int(min(pts[:, 0].max() + 1, W - 1))
        y0, y1 = int(max(pts[:, 1].min(), 0)), int(min(pts[:, 1].max() + 1, H - 1))
        if x1 <= x0 or y1 <= y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        det = (pts[1, 1] - pts[2, 1]) * (pts[0, 0] - pts[2, 0]) + (pts[2, 0] - pts[1, 0]) * (pts[0, 1] - pts[2, 1])
        if abs(det) < 1e-9:
            continue
        l0 = ((pts[1, 1] - pts[2, 1]) * (gx - pts[2, 0]) + (pts[2, 0] - pts[1, 0]) * (gy - pts[2, 1])) / det
        l1 = ((pts[2, 1] - pts[0, 1]) * (gx - pts[2, 0]) + (pts[0, 0] - pts[2, 0]) * (gy - pts[2, 1])) / det
        l2 = 1 - l0 - l1
        inside = (l0 >= 0) & (l1 >= 0) & (l2 >= 0)
        if not inside.any():
            continue
        z = l0 * d[tri[0]] + l1 * d[tri[1]] + l2 * d[tri[2]]
        uv = l0[..., None] * m.uv[tri[0]] + l1[..., None] * m.uv[tri[1]] + l2[..., None] * m.uv[tri[2]]
        yy, xx = np.nonzero(inside)
        ok = z[yy, xx] > depth[gy[yy, xx].astype(int), gx[yy, xx].astype(int)]
        yy, xx = yy[ok], xx[ok]
        py, px = gy[yy, xx].astype(int), gx[yy, xx].astype(int)
        depth[py, px] = z[yy, xx]
        u = (uv[yy, xx, 0] % 1) * (tw - 1)
        v = (uv[yy, xx, 1] % 1) * (th - 1)
        img[py, px] = tex[v.astype(int), u.astype(int)]
    return img


if __name__ == "__main__":
    m = hl2mdl.Model("models/police")
    tex = np.asarray(swat.bake().convert("RGB"))
    shots = [render(m, tex, v) for v in ("front", "side", "back")]
    Image.fromarray(np.concatenate(shots, 1)).save(sys.argv[1])
    print("done")
