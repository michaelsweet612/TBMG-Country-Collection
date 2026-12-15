"""Draw the built dragon roughly as the game lights her: skinned by her bones, textured, inked.

    python preview.py out.png      (after build.py)
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from sculpt import BONES, BONE_ID, PARENT, SCALE   # noqa: E402

WORK = os.path.join(os.environ.get("TEMP", HERE), "tbmg_dragonbuild")


class Dragon:
    def __init__(self):
        d = np.load(os.path.join(WORK, "preview.npz"))
        self.V, self.N, self.W, self.T, self.UV = d["V"] * SCALE, d["N"], d["W"], d["T"], d["UV"]
        self.OV, self.OT = d["OV"] * SCALE, d["OT"]
        self.tex = np.asarray(Image.open(os.path.join(WORK, "juniper.png")).convert("RGB"), float)

    def pose(self, bones=None):
        """bones: {name: (rotation 3x3, move xyz, scale xyz)} about each joint, parents carrying children;
        returns a 3x4 matrix per bone, in model space"""
        joint = {n: np.array(j, float) * SCALE for n, _, j in BONES}
        world = {}
        for name, parent, _ in BONES:
            R, move, scale = (bones or {}).get(name, (np.eye(3), np.zeros(3), np.ones(3)))
            j = joint[name]
            local = np.eye(4)
            local[:3, :3] = R @ np.diag(scale)
            local[:3, 3] = j + move - local[:3, :3] @ j
            world[name] = (world[parent] if parent else np.eye(4)) @ local
        return np.stack([world[n][:3] for n, _, _ in BONES])

    def skin(self, M, V, N, W):
        per = np.einsum("vb,bij->vij", W, M, optimize=True)
        v = np.einsum("vij,vj->vi", per[:, :, :3], V) + per[:, :, 3]
        n = np.einsum("vij,vj->vi", per[:, :, :3], N)
        return v, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def matrix(pitch=0, yaw=0, roll=0):
    """the game's Angle: pitch tips the nose down, yaw turns left, roll"""
    p, y, r = (math.radians(a) for a in (pitch, yaw, roll))
    Rz = np.array([[math.cos(y), -math.sin(y), 0], [math.sin(y), math.cos(y), 0], [0, 0, 1]])
    Ry = np.array([[math.cos(p), 0, math.sin(p)], [0, 1, 0], [-math.sin(p), 0, math.cos(p)]])
    Rx = np.array([[1, 0, 0], [0, math.cos(r), -math.sin(r)], [0, math.sin(r), math.cos(r)]])
    return Rz @ Ry @ Rx


def render(dragon, bones=None, az=-35, el=10, dist=900, target=(0, 0, 140), W=600, H=700, fov=28, extra=None,
           background=(188, 204, 220)):
    """az 0 looks at her from the front; negative az from her right"""
    M = dragon.pose(bones)
    V, N = dragon.skin(M, dragon.V, dragon.N, dragon.W)
    OV, _ = dragon.skin(M, dragon.OV, dragon.N, dragon.W)
    a, e = math.radians(az), math.radians(el)
    target = np.array(target, float)
    eye = target + dist * np.array([math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)])
    fwd = (target - eye) / np.linalg.norm(target - eye)
    right = np.cross(fwd, (0, 0, 1.0))
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    f = (H / 2) / math.tan(math.radians(fov) / 2)

    def project(P):
        q = P - eye
        z = q @ fwd
        return np.stack([W / 2 + f * (q @ right) / z, H / 2 - f * (q @ up) / z], 1), z

    color = np.full((H, W, 3), background, float)
    depth = np.full((H, W), 1e18)

    def fill(S, Z, tris, shade):
        for i, (a_, b_, c_) in enumerate(tris.tolist()):
            p0, p1, p2 = S[a_], S[b_], S[c_]
            area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0])
            if area >= -1e-9:                      # seen from behind (screen y runs down)
                continue
            x0, x1 = max(int(min(p0[0], p1[0], p2[0])), 0), min(int(max(p0[0], p1[0], p2[0])) + 1, W - 1)
            y0, y1 = max(int(min(p0[1], p1[1], p2[1])), 0), min(int(max(p0[1], p1[1], p2[1])) + 1, H - 1)
            if x1 < x0 or y1 < y0:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            l0 = ((p1[0] - X) * (p2[1] - Y) - (p1[1] - Y) * (p2[0] - X)) / area
            l1 = ((p2[0] - X) * (p0[1] - Y) - (p2[1] - Y) * (p0[0] - X)) / area
            l2 = 1 - l0 - l1
            inside = (l0 >= -1e-4) & (l1 >= -1e-4) & (l2 >= -1e-4)
            if not inside.any():
                continue
            yy, xx = (Y[inside] - 0.5).astype(int), (X[inside] - 0.5).astype(int)
            w = np.stack([l0[inside], l1[inside], l2[inside]], 1)
            z = 1.0 / (w @ (1.0 / Z[[a_, b_, c_]]))
            win = z < depth[yy, xx]
            if not win.any():
                continue
            yy, xx, w, z = yy[win], xx[win], w[win], z[win]
            depth[yy, xx] = z
            color[yy, xx] = shade(i, (a_, b_, c_), w)

    key = np.array([0.55, -0.45, 0.70])
    key /= np.linalg.norm(key)

    def lit(i, ids, w):
        uv = w @ dragon.UV[i]
        tx = np.clip((uv[:, 0] * dragon.tex.shape[1]).astype(int), 0, dragon.tex.shape[1] - 1)
        ty = np.clip((uv[:, 1] * dragon.tex.shape[0]).astype(int), 0, dragon.tex.shape[0] - 1)
        base = dragon.tex[ty, tx]
        n = w @ N[list(ids)]
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        v = eye - w @ V[list(ids)]
        v /= np.linalg.norm(v, axis=1, keepdims=True)
        half = (n @ key) * 0.5 + 0.5
        light = 0.38 + 0.80 * half ** 2 + 0.10 * n[:, 2]
        r = 2 * (n @ key)[:, None] * n - key
        spec = np.clip((r * v).sum(1), 0, 1) ** 14 * 40
        rim = np.clip(1 - (n * v).sum(1), 0, 1) ** 4 * 55
        return np.clip(base * light[:, None] + (spec + rim)[:, None], 0, 255)

    S, Z = project(V)
    fill(S, Z, dragon.T, lit)
    OS, OZ = project(OV)
    fill(OS, OZ, dragon.OT, lambda i, ids, w: (16, 30, 36))
    if extra is not None:
        extra(project, depth, color, eye)
    return Image.fromarray(np.clip(color, 0, 255).astype(np.uint8))


def label(img, text):
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, img.width, 22], fill=(20, 20, 26))
    d.text((8, 3), text, fill=(255, 232, 110), font=ImageFont.truetype("arialbd.ttf", 15))
    return img


def sheet(images, cols, path):
    W, H = images[0].size
    out = Image.new("RGB", (W * cols, H * ((len(images) + cols - 1) // cols)), (255, 255, 255))
    for i, im in enumerate(images):
        out.paste(im, ((i % cols) * W, (i // cols) * H))
    out.save(path)


if __name__ == "__main__":
    dragon = Dragon()
    imgs = [label(render(dragon, az=az, el=el, W=520, H=620, dist=1020, target=(-20, 0, 150)), name) for name, az, el in
            (("front", 0, 6), ("three quarters", -35, 10), ("side", -90, 6), ("back", 150, 14))]
    head = (48, 0, 258)
    for name, az, el in (("face", -30, 4), ("face, side", -90, 0), ("face, front", 0, 2), ("face from above", -20, 35)):
        imgs.append(label(render(dragon, az=az, el=el, W=520, H=520, dist=300, target=head, fov=30), name))
    sheet(imgs, 4, sys.argv[1] if len(sys.argv) > 1 else "juniper.png")
    print("done")
