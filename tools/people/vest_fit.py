"""Measure HL2 people and write the shapes their gear is fitted to (lua/autorun/client/cl_tbmg_vest_fit.lua).

Vest space, same as Angel's: x = out of the chest, y = the wearer's left, z = up.
The Spine2 bone has x up, y forward, z left, so vest (x, y, z) is bone (y, z, x).
"""
import math, os
import numpy as np
import hl2mdl
import pose

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "lua", "autorun", "client", "cl_tbmg_vest_fit.lua")
TORSO = ["Bip01_" + n for n in ("Pelvis", "Spine", "Spine1", "Spine2", "Spine4", "L_Clavicle", "R_Clavicle")]
FITS = {"police": ["police"], "male": ["male_02", "male_05", "male_08", "male_g2"], "female": ["female_02"],
        "rebel_male": ["rebel_male", "medic_male"], "rebel_female": ["rebel_female", "medic_female"]}
HEIGHTS = [-8, -6, -4, -2, 0, 2, 4, 6, 7.8, 9]
# how they stand around in game (the arms-out pose in the model file sits the shoulders wrong)
IDLES = {"police": ["batonidle1", "pistolidle1", "smg1idle1"], "people": ["idle_subtle", "LineIdle01", "idle_angry"]}
SIDES, GAP = 32, 0.55
STRAP = 0.9                                                       # half the width of a shoulder strap


def surface(key):
    """Many points spread over the standing person's chest, in vest space."""
    m = hl2mdl.Model(hl2mdl.PEOPLE[key])
    torso = np.isin(m.names(), TORSO)
    tris = m.tris[torso[m.tris].sum(1) >= 2]
    n = 8
    bary = np.array([(a / n, b / n, 1 - a / n - b / n) for a in range(n + 1) for b in range(n + 1 - a)])
    clouds = []
    for idle in IDLES["police" if key == "police" else "people"]:
        p = pose.Posed(key, [idle])
        s2 = p.world["ValveBiped.Bip01_Spine2"]
        P = ((p.verts - s2[:, 3]) @ s2[:, :3])[:, [1, 2, 0]]
        clouds.append(np.einsum("kj,tjc->tkc", bary, P[tris]).reshape(-1, 3))
    return np.concatenate(clouds)


def hull(pts):
    pts = sorted(set(map(tuple, np.round(pts, 3))))
    def half(seq):
        h = []
        for p in seq:
            while len(h) > 1 and (h[-1][0] - h[-2][0]) * (p[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (p[0] - h[-2][0]) <= 0:
                h.pop()
            h.append(p)
        return h[:-1]
    return half(pts) + half(pts[::-1])


def reach(poly, cx, a):
    """How far from (cx, 0) the outline is in direction a."""
    dx, dy, best = math.cos(a), math.sin(a), 0.0
    for i, p in enumerate(poly):
        q = poly[(i + 1) % len(poly)]
        ex, ey = q[0] - p[0], q[1] - p[1]
        den = dx * ey - dy * ex
        if abs(den) < 1e-9:
            continue
        t = ((p[0] - cx) * ey - p[1] * ex) / den
        u = ((p[0] - cx) * dy - p[1] * dx) / den
        if t > 0 and -1e-6 <= u <= 1 + 1e-6:
            best = max(best, t)
    return best


def fit(keys):
    S = np.concatenate([surface(k) for k in keys])
    wide = np.abs(S[np.abs(S[:, 2] - 2) < 2][:, 1]).max()          # chest half-width
    limit = {7.8: wide * 0.90, 9: wide * 0.80}  # stay clear of the arms higher up
    rings = []
    for h in HEIGHTS:
        band = S[np.abs(S[:, 2] - h) < 1.3][:, :2].copy()
        lim = limit.get(h, wide)
        band[:, 1] = np.clip(band[:, 1], -lim, lim)
        band = np.concatenate([band, band * (1, -1)])              # same on both sides
        cx = (band[:, 0].max() + band[:, 0].min()) / 2
        poly = hull(band)
        rings.append((h, cx, [reach(poly, cx, i / SIDES * 2 * math.pi) + GAP for i in range(SIDES)]))
    # the strap: up the front, over the shoulder and down the back, touching all the way
    y = wide * 0.52
    top = rings[-1]
    front, back = top[1] + top[2][0], top[1] - top[2][SIDES // 2]
    low = HEIGHTS[-1] - 1.0
    edges = []
    for dy in (-STRAP, 0, STRAP):                                  # inner, middle, outer
        near = S[(np.abs(np.abs(S[:, 1]) - (y + dy)) < 0.35) & (S[:, 2] > low - 1)]
        line = []
        for x in np.linspace(front - 0.9, back + 0.9, 13):
            col = near[np.abs(near[:, 0] - x) < 0.45]
            line.append((float(x), max(low, col[:, 2].max() + 0.2) if len(col) else low))
        edges.append(line)
    strap = [(front - 0.6, low, low, low)]
    strap += [(a[0], a[1], b[1], c[1]) for a, b, c in zip(*edges)]
    strap.append((back + 0.6, low, low, low))
    return rings, y, strap


def frame(m, bone, up=None):
    """Forward and up of the person, in one bone's own coordinates."""
    mats = dict(m.bones)
    spine = mats["ValveBiped.Bip01_Spine2"][:, :3]
    fwd = spine.T @ (0, 1, 0)                                    # out of the chest, in model space
    fwd[2] = 0
    fwd /= np.linalg.norm(fwd)
    R = mats["ValveBiped.Bip01_" + bone][:, :3]
    f = R @ fwd
    u = np.array(up, float) if up is not None else R @ (0, 0, 1)
    u /= np.linalg.norm(u)
    f -= u * (f @ u)
    f /= np.linalg.norm(f)
    return f, u


def part(m, bone, bones, f, u):
    """Points over the surface belonging to some bones, in a part's own space (x forward, y left, z up)."""
    P = m.in_bone("ValveBiped.Bip01_" + bone) @ np.stack([f, np.cross(u, f), u]).T
    mine = np.isin(m.names(), ["Bip01_" + b for b in bones])
    tris = m.tris[mine[m.tris].sum(1) >= 2]
    n = 6
    bary = np.array([(a / n, b / n, 1 - a / n - b / n) for a in range(n + 1) for b in range(n + 1 - a)])
    return np.einsum("kj,tjc->tkc", bary, P[tris]).reshape(-1, 3)


def head_fit(keys):
    """The top of the head, for a hard hat."""
    clouds = []
    for k in keys:
        m = hl2mdl.Model(hl2mdl.PEOPLE[k])
        f, u = frame(m, "Head1")
        clouds.append(part(m, "Head1", ["Head1"], f, u))
    S = np.concatenate(clouds)
    top = max(c[:, 2].max() for c in clouds)
    base = top - 3.9                                              # just above the brows
    cap = S[S[:, 2] > base]
    lo, hi = cap.min(0), cap.max(0)
    return dict(fwd=f, up=u, cx=(lo[0] + hi[0]) / 2, rx=(hi[0] - lo[0]) / 2 + 0.45,
                ry=max(abs(lo[1]), abs(hi[1])) + 0.45, base=base, top=top)


def tube(S, heights, gap):
    rings = []
    for h in heights:
        band = S[np.abs(S[:, 2] - h) < 1.2][:, :2]
        cx, cy = (band.max(0) + band.min(0)) / 2
        poly = hull(band - (0, cy))
        rings.append((h, cx, cy, [reach(poly, cx, i / 16 * 2 * math.pi) + gap for i in range(16)]))
    return rings


def arm_fit(side):
    """Rings round the top of an upper arm, for a shoulder pad (z runs up toward the shoulder)."""
    m = hl2mdl.Model(hl2mdl.PEOPLE["police"])
    bone = side + "_UpperArm"
    f, u = frame(m, bone, up=(-1, 0, 0))
    S = part(m, bone, [bone], f, u)
    return dict(fwd=f, up=u, rings=tube(S, [-5.6, -4.4, -2.6, -0.8], 0.5))


def limb_fit(bone, bones, heights, gap):
    """Rings round part of an arm or leg, for pads and the holster (z runs back up toward the body)."""
    m = hl2mdl.Model(hl2mdl.PEOPLE["police"])
    f, u = frame(m, bone, up=(-1, 0, 0))
    S = part(m, bone, bones, f, u)
    return dict(fwd=f, up=u, rings=tube(S, heights, gap))


# the SWAT kit: (name, bone it rides on, bones whose surface it wraps, heights along the limb, gap)
LIMBS = [("thighR", "R_Thigh", ["R_Thigh"], [-12.5, -10, -7.5, -5, -3], 0.4)]
for s in "LR":
    LIMBS.append(("knee" + s, s + "_Calf", [s + "_Calf", s + "_Thigh"], [-3.4, -1.8, -0.2, 1.4], 0.45))
    LIMBS.append(("elbow" + s, s + "_Forearm", [s + "_Forearm", s + "_UpperArm"], [-3.4, -1.8, -0.2, 1.4], 0.35))


def jaw_fit():
    """Rings round the lower head, so a chin strap lies on the face and not in the air."""
    m = hl2mdl.Model(hl2mdl.PEOPLE["police"])
    f, u = frame(m, "Head1")
    S = part(m, "Head1", ["Head1"], f, u)
    base = S[:, 2].max() - 3.9
    heights = [h for h in (base - 5.0, base - 3.8, base - 2.6, base - 1.4, base - 0.2) if (np.abs(S[:, 2] - h) < 1.2).sum() > 40]
    return dict(fwd=f, up=u, rings=tube(S, heights, 0.14))


def hip_fit():
    """Where belt pouches go."""
    m = hl2mdl.Model(hl2mdl.PEOPLE["police"])
    f, u = frame(m, "Pelvis")
    S = part(m, "Pelvis", ["Pelvis", "Spine"], f, u)
    z = 1.5
    band = S[np.abs(S[:, 2] - z) < 1.2]
    return dict(fwd=f, up=u, z=z, back=band[:, 0].min(), side=np.abs(band[:, 1]).max())


def vec(v):
    return "{ " + ", ".join(num(float(x)) for x in v) + " }"


def num(v):
    return f"{v:.2f}".rstrip("0").rstrip(".")


if __name__ == "__main__":
    out = ["-- Made by tools/people/vest_fit.py from the real HL2 people models. Don't edit by hand.",
           "TBMG_VEST_FIT = {"]
    for name, keys in FITS.items():
        rings, y, strap = fit(keys)
        out.append(f"    {name} = {{")
        out.append(f"        strapY = {num(y)},")
        out.append(f"        strapWidth = {num(STRAP)},")
        out.append("        strap = { " + ", ".join(vec(point) for point in strap) + " },")
        if name == "police":
            hips = hip_fit()
            out.append(f"        hips = {{ fwd = {vec(hips['fwd'])}, up = {vec(hips['up'])}, z = {num(hips['z'])}, back = {num(hips['back'])}, side = {num(hips['side'])} }},")
            for side in "LR":
                arm = arm_fit(side)
                out.append(f"        arm{side} = {{ fwd = {vec(arm['fwd'])}, up = {vec(arm['up'])}, rings = {{")
                for h, cx, cy, rs in arm["rings"]:
                    out.append(f"            {{ z = {num(h)}, cx = {num(cx)}, cy = {num(cy)}, r = {vec(rs)} }},")
                out.append("        } },")
            for limb, bone, bones, heights, gap in LIMBS:
                got = limb_fit(bone, bones, heights, gap)
                out.append(f"        {limb} = {{ fwd = {vec(got['fwd'])}, up = {vec(got['up'])}, rings = {{")
                for h, cx, cy, rs in got["rings"]:
                    out.append(f"            {{ z = {num(h)}, cx = {num(cx)}, cy = {num(cy)}, r = {vec(rs)} }},")
                out.append("        } },")
            jaw = jaw_fit()
            out.append(f"        jaw = {{ fwd = {vec(jaw['fwd'])}, up = {vec(jaw['up'])}, rings = {{")
            for h, cx, cy, rs in jaw["rings"]:
                out.append(f"            {{ z = {num(h)}, cx = {num(cx)}, cy = {num(cy)}, r = {vec(rs)} }},")
            out.append("        } },")
            hd = head_fit(keys)
            out.append(f"        head = {{ fwd = {vec(hd['fwd'])}, up = {vec(hd['up'])}, " + ", ".join(f"{k} = {num(hd[k])}" for k in ("cx", "rx", "ry", "base", "top")) + " },")
        else:
            hd = head_fit(keys)
            out.append(f"        head = {{ fwd = {vec(hd['fwd'])}, up = {vec(hd['up'])}, " + ", ".join(f"{k} = {num(hd[k])}" for k in ("cx", "rx", "ry", "base", "top")) + " },")
        out.append("        rings = {")
        for h, cx, rs in rings:
            out.append(f"            {{ z = {num(h)}, cx = {num(cx)}, r = {{ {', '.join(map(num, rs))} }} }},")
        out.append("        },")
        out.append("    },")
    out.append("}")
    open(OUT, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
    print("wrote", os.path.normpath(OUT))
