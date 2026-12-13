"""The spawn menu picture for the security guard. Run:  python guard_icon.py"""
import io, os, struct
import numpy as np
from PIL import Image
import turnout as T

sheet_path = os.path.join(T.OUT, "guard_tbmg_male.vtf")
b = open(sheet_path, "rb").read()
w, h = struct.unpack_from("<HH", b, 16)
dds = bytearray(128); dds[:4] = b"DDS "
struct.pack_into("<IIIII", dds, 4, 124, 0x1007, h, w, w*h)
struct.pack_into("<II4s", dds, 76, 32, 4, b"DXT5")
tex = np.asarray(Image.open(io.BytesIO(bytes(dds) + b[-w*h:])).convert("RGB"), float)

N, SC = 512, 14.0
m, _ = T.load("male_02")
c, s = np.cos(np.radians(25)), np.sin(np.radians(25))
P = m.pos @ np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]]).T
top = P[:, 2].max()
yy, xx = np.mgrid[0:N, 0:N] / N - 0.5
img = np.array((26, 74, 82), float)[None, None, :] * np.clip(1.35 - 1.5*np.hypot(xx, yy - 0.05), 0.35, 1.25)[:, :, None]
zb = np.full((N, N), 1e9)
skin = m.materials.index("citizen_sheet")
for i, tri in enumerate(m.tris):
    a = P[tri]
    px = np.stack([N/2 + a[:, 0]*SC, 34 + (top - a[:, 2])*SC], 1)
    lo = np.maximum(np.floor(px.min(0)).astype(int), 0)
    hi = np.minimum(np.ceil(px.max(0)).astype(int), N-1)
    if (hi < lo).any():
        continue
    gx, gy = np.meshgrid(np.arange(lo[0], hi[0]+1), np.arange(lo[1], hi[1]+1))
    q = np.stack([gx.ravel()+0.5, gy.ravel()+0.5], 1)
    A, B, C = px
    den = (B[1]-C[1])*(A[0]-C[0]) + (C[0]-B[0])*(A[1]-C[1])
    if abs(den) < 1e-9:
        continue
    w0 = ((B[1]-C[1])*(q[:, 0]-C[0]) + (C[0]-B[0])*(q[:, 1]-C[1]))/den
    w1 = ((C[1]-A[1])*(q[:, 0]-C[0]) + (A[0]-C[0])*(q[:, 1]-C[1]))/den
    wt = np.stack([w0, w1, 1-w0-w1], 1)
    keep = wt.min(1) >= -0.001
    wt, q = wt[keep], q[keep].astype(int)
    depth = wt @ a[:, 1]
    near = depth < zb[q[:, 1], q[:, 0]]
    wt, q, depth = wt[near], q[near], depth[near]
    n = np.cross(a[1]-a[0], a[2]-a[0])
    n /= max(np.linalg.norm(n), 1e-9)
    light = 0.65 + 0.35*abs(n @ np.array((0.3, -0.8, 0.5)))
    if m.tri_mat[i] == skin:
        uv = m.uv[tri] - np.floor(m.uv[tri].mean(0))
        t = wt @ uv
        col = tex[(t[:, 1] % 1*h).astype(int) % h, (t[:, 0] % 1*w).astype(int) % w]
    else:
        col = np.array((196.0, 150, 120))
    img[q[:, 1], q[:, 0]] = np.clip(col*light, 0, 255)
    zb[q[:, 1], q[:, 0]] = depth
out = os.path.join(T.HERE, "..", "..", "materials", "entities", "tbmg_security_guard.png")
Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(out)
print("saved")
