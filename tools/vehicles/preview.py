"""Offline textured preview of the designs (software rasterizer). usage: python preview.py key[,key...] out.png [az,el]"""
import math
import sys
import numpy as np
from PIL import Image, ImageDraw
from meshlib import *
from carbody import PAL
import cars
import heavy
import parts
from catalog import VEHICLES, EXTRAS

SKY = (150, 170, 190)


def textures(v, skin):
    pal = np.asarray(PAL.image()).astype(float)
    atlas = np.asarray(v.atlas.im).astype(float)
    ad = np.asarray(heavy.ad_image(skin)).astype(float)
    return pal, atlas, ad


def assemble(v, skin=0, wheels=True, bar=1, extras=True):
    """One mesh with everything in place, as it looks in game."""
    m = Mesh()
    m.extend(v.m)
    if v.bars:
        m.extend(v.bars[bar])
    if v.bull:
        m.extend(v.bull)
    if wheels:
        for wh in v.wheels:
            wm = parts.wheel_model(wh["style"]).m
            sr, sw, s = wh["r"]/16.0, wh["w"]/5.0, (1 if wh["x"] > 0 else -1)
            def place(p, wh=wh, sr=sr, sw=sw, s=s):
                x, y, z = p[0]*sw*s, p[1]*sr*s, p[2]*sr
                return (wh["x"]+x, wh["y"]+y, wh["z"]+z)
            m.extend(wm.moved(place))
    if extras and v.steer:
        sm = parts.steering_model().m
        m.extend(sm.moved(lambda p: (p[0]+v.steer[0], p[1]+v.steer[1], p[2]+v.steer[2])))
    if extras and "board" in v.extra:
        h = v.extra["board"]
        m.extend(EXTRAS["dot_board"]().m.moved(lambda p: (p[0]+h[0], p[1]+h[1], p[2]+h[2])))
    if extras and "doors" in v.extra:
        d = v.extra["doors"]
        for name, hinge, swing in zip(d["models"], d["hinge"], d["swing"]):
            dm = EXTRAS[name]().m
            a = math.radians(swing*d.get("show", 0.0))
            def place(p, h=hinge, a=a):
                return (h[0]+p[0]*math.cos(a)-p[1]*math.sin(a), h[1]+p[0]*math.sin(a)+p[1]*math.cos(a), h[2]+p[2])
            m.extend(dm.moved(place))
    return m


def render(v, az=35, el=16, W=900, H=560, skin=0, zoom=1.0, target=None, bar=1, mesh=None, bg=None):
    m = mesh or assemble(v, skin, bar=bar)
    pal, atlas, ad = textures(v, skin)
    paintc = np.array(v.skins[skin % len(v.skins)], float)
    pts = np.array([p for _, _, t, _ in m.tris for p in t])
    lo, hi = pts.min(0), pts.max(0)
    tg = np.array(target if target is not None else (lo+hi)/2, float)
    size = float(np.linalg.norm(hi-lo))
    a, e = math.radians(az), math.radians(el)
    fwd = -np.array((math.sin(a)*math.cos(e), math.cos(a)*math.cos(e), math.sin(e)))
    right = np.cross(fwd, (0, 0, 1)); right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    fov = 24.0
    f = (W/2)/math.tan(math.radians(fov)/2)
    dist = size*0.5/math.tan(math.radians(fov)/2)*0.92/zoom
    cam = tg - fwd*dist
    sun = np.array((0.45, 0.55, 0.70)); sun /= np.linalg.norm(sun)
    img = np.zeros((H, W, 3)); img[:] = SKY
    img[int(H*0.62):] = (118, 122, 126)
    if bg is not None:
        img = bg.copy()
    zbuf = np.full((H, W), 1e18)
    ns = m.normals()
    order = sorted(range(len(m.tris)), key=lambda i: m.tris[i][0] == "glass")
    for i in order:
        mat, _, tri, uv = m.tris[i]
        P = np.array(tri) - cam
        cz = P @ fwd
        if cz.min() < 1:
            continue
        sx = W/2 + f*(P @ right)/cz
        sy = H/2 - f*(P @ up)/cz
        x0, x1 = max(int(math.floor(sx.min())), 0), min(int(math.ceil(sx.max())), W-1)
        y0, y1 = max(int(math.floor(sy.min())), 0), min(int(math.ceil(sy.max())), H-1)
        if x0 > x1 or y0 > y1:
            continue
        d = (sy[1]-sy[2])*(sx[0]-sx[2]) + (sx[2]-sx[1])*(sy[0]-sy[2])
        if abs(d) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1+1)+0.5, np.arange(y0, y1+1)+0.5)
        w0 = ((sy[1]-sy[2])*(X-sx[2]) + (sx[2]-sx[1])*(Y-sy[2]))/d
        w1 = ((sy[2]-sy[0])*(X-sx[2]) + (sx[0]-sx[2])*(Y-sy[2]))/d
        w2 = 1-w0-w1
        inside = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not inside.any():
            continue
        iz = w0/cz[0] + w1/cz[1] + w2/cz[2]
        Z = 1/iz
        sub = zbuf[y0:y1+1, x0:x1+1]
        ok = inside & (Z < sub)
        if not ok.any():
            continue
        b0, b1, b2 = w0[ok]/cz[0]*Z[ok], w1[ok]/cz[1]*Z[ok], w2[ok]/cz[2]*Z[ok]
        N = np.outer(b0, ns[i][0]) + np.outer(b1, ns[i][1]) + np.outer(b2, ns[i][2])
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        view = -(np.outer(b0, P[0]) + np.outer(b1, P[1]) + np.outer(b2, P[2]))
        view /= np.linalg.norm(view, axis=1, keepdims=True)
        N = np.where((np.sum(N*view, axis=1) < 0)[:, None], -N, N)
        lam = 0.52 + 0.55*np.clip(N @ sun, 0, 1) + 0.10*np.clip(N[:, 2], -1, 1)
        u = b0*uv[0][0] + b1*uv[1][0] + b2*uv[2][0]
        vv = b0*uv[0][1] + b1*uv[1][1] + b2*uv[2][1]
        alpha = np.ones(len(u))
        half = sun + view; half /= np.linalg.norm(half, axis=1, keepdims=True)
        spec = np.clip(np.sum(N*half, axis=1), 0, 1)
        def sample(tex):
            th, tw = tex.shape[:2]
            return tex[np.clip((vv*th).astype(int), 0, th-1), np.clip((u*tw).astype(int), 0, tw-1)]
        if mat in ("pal", "chrome", "glow"):
            col = sample(pal)[:, :3]
            if mat != "glow":
                col = col*lam[:, None] + (170*spec**18)[:, None]*(mat == "chrome")
        elif mat.startswith("paint") or mat == "trailer_stripe":
            col = paintc*lam[:, None] + (120*spec**40)[:, None]
        elif mat == "plate":
            sheet = np.asarray(v.plate_img).astype(float)
            s = sample(sheet); col = s[:, :3]*np.minimum(lam, 1.05)[:, None]; alpha = (s[:, 3] > 110).astype(float)
        elif mat == "decal":
            s = sample(atlas); col = s[:, :3]*np.minimum(lam, 1.05)[:, None]; alpha = (s[:, 3] > 110).astype(float)
        elif mat.startswith("trailer_ad"):
            col = sample(ad)[:, :3]*np.minimum(lam, 1.05)[:, None]
        else:   # glass
            col = np.array((46, 62, 84)) + (190*spec**30)[:, None] + 40*np.clip(N[:, 2], 0, 1)[:, None]
            alpha = np.full(len(u), 0.45)
        region = img[y0:y1+1, x0:x1+1]
        cur = region[ok]
        region[ok] = cur*(1-alpha[:, None]) + np.clip(col, 0, 255)*alpha[:, None]
        if mat != "glass":
            zs = sub[ok]
            sub[ok] = np.where(alpha > 0.5, Z[ok], zs)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


def sheet(keys, out, views, W=760, H=470):
    cells = []
    for key in keys:
        v = (VEHICLES.get(key) or EXTRAS[key])()
        m = assemble(v)
        for az, el in views:
            im = render(v, az, el, W*2, H*2, mesh=m).resize((W, H), Image.LANCZOS)
            ImageDraw.Draw(im).text((8, 8), "%s  (%d tris)" % (key, len(m.tris)), fill=(0, 0, 0))
            cells.append(im)
    cols = len(views) if len(views) > 1 else 2
    rows = (len(cells)+cols-1)//cols
    out_im = Image.new("RGB", (cols*W, rows*H), (40, 40, 40))
    for i, c in enumerate(cells):
        out_im.paste(c, ((i % cols)*W, (i//cols)*H))
    out_im.save(out)


if __name__ == "__main__":
    keys = sys.argv[1].split(",")
    views = [tuple(float(x) for x in a.split(",")) for a in sys.argv[3:]] or [(35, 14), (90, 4), (215, 16)]
    sheet(keys, sys.argv[2], views)
