"""Measure HL2 people and write the chest shapes the vests are fitted to (lua/autorun/client/cl_tbmg_vest_fit.lua).

Vest space, same as Angel's: x = out of the chest, y = the wearer's left, z = up.
The Spine2 bone has x up, y forward, z left, so vest (x, y, z) is bone (y, z, x).
"""
import math, os
import numpy as np
import hl2mdl

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "lua", "autorun", "client", "cl_tbmg_vest_fit.lua")
TORSO = ["Bip01_" + n for n in ("Pelvis", "Spine", "Spine1", "Spine2", "Spine4", "L_Clavicle", "R_Clavicle")]
FITS = {"police": ["police"], "male": ["male_02", "male_05", "male_08"], "female": ["female_02"]}
HEIGHTS = [-8, -6, -4, -2, 0, 2, 4, 6, 8, 9.5, 10.8]
SIDES, GAP = 32, 0.55


def surface(key):
    """Many points spread over the person's chest, in vest space."""
    m = hl2mdl.Model(hl2mdl.PEOPLE[key])
    P = m.in_bone()[:, [1, 2, 0]]
    torso = np.isin(m.names(), TORSO)
    tris = m.tris[torso[m.tris].sum(1) >= 2]
    n = 8
    bary = np.array([(a / n, b / n, 1 - a / n - b / n) for a in range(n + 1) for b in range(n + 1 - a)])
    return np.einsum("kj,tjc->tkc", bary, P[tris]).reshape(-1, 3)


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
    limit = {8: wide * 0.94, 9.5: wide * 0.82, 10.8: wide * 0.70}  # stay clear of the arms higher up
    rings = []
    for h in HEIGHTS:
        band = S[np.abs(S[:, 2] - h) < 1.3][:, :2].copy()
        lim = limit.get(h, wide)
        band[:, 1] = np.clip(band[:, 1], -lim, lim)
        band = np.concatenate([band, band * (1, -1)])              # same on both sides
        cx = (band[:, 0].max() + band[:, 0].min()) / 2
        poly = hull(band)
        rings.append((h, cx, [reach(poly, cx, i / SIDES * 2 * math.pi) + GAP for i in range(SIDES)]))
    # the strap: over the top of the shoulder, front to back
    y = wide * 0.56
    near = S[(np.abs(np.abs(S[:, 1]) - y) < 0.9) & (S[:, 2] > 7)]
    top = rings[-2]
    front, back = top[1] + top[2][0], top[1] - top[2][SIDES // 2]
    strap = [(front - 0.1, 8.6)]
    for x in np.linspace(front - 1.2, back + 1.2, 9):
        col = near[np.abs(near[:, 0] - x) < 1.0]
        strap.append((float(x), (col[:, 2].max() if len(col) else 10.8) + 0.45))
    strap.append((back + 0.1, 8.6))
    return rings, y, strap


def num(v):
    return f"{v:.2f}".rstrip("0").rstrip(".")


if __name__ == "__main__":
    out = ["-- Made by tools/people/vest_fit.py from the real HL2 people models. Don't edit by hand.",
           "TBMG_VEST_FIT = {"]
    for name, keys in FITS.items():
        rings, y, strap = fit(keys)
        out.append(f"    {name} = {{")
        out.append(f"        strapY = {num(y)},")
        out.append("        strap = { " + ", ".join(f"{{ {num(a)}, {num(b)} }}" for a, b in strap) + " },")
        out.append("        rings = {")
        for h, cx, rs in rings:
            out.append(f"            {{ z = {num(h)}, cx = {num(cx)}, r = {{ {', '.join(map(num, rs))} }} }},")
        out.append("        },")
        out.append("    },")
    out.append("}")
    open(OUT, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
    print("wrote", os.path.normpath(OUT))
