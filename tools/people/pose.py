"""Stand an HL2 person the way they stand in game: frame 0 of their idle animation, read from the VPKs."""
import struct
import numpy as np

import hl2mdl
from hl2mdl import i32, read


def cstr(d, o):
    return d[o:d.index(b"\0", o)].decode("latin1")


def bones_of(mdl):
    nb, bi = i32(mdl, 156), i32(mdl, 160)
    out = []
    for b in range(nb):
        o = bi + b * 216
        out.append(dict(name=cstr(mdl, o + i32(mdl, o)), parent=i32(mdl, o + 4),
                        pos=np.array(struct.unpack_from("<3f", mdl, o + 32)), quat=np.array(struct.unpack_from("<4f", mdl, o + 44)),
                        rot=np.array(struct.unpack_from("<3f", mdl, o + 60)), posscale=np.array(struct.unpack_from("<3f", mdl, o + 72)),
                        rotscale=np.array(struct.unpack_from("<3f", mdl, o + 84))))
    return out


def files(name, seen=None):
    """A model and every model whose animations it borrows."""
    seen = seen if seen is not None else []
    mdl = read(name)
    seen.append((name, mdl))
    n, at = i32(mdl, 336), i32(mdl, 340)
    for k in range(n):
        o = at + k * 8
        files(cstr(mdl, o + i32(mdl, o + 4)).replace("\\", "/").lower(), seen)
    return seen


def sequences(mdl):
    n, at = i32(mdl, 188), i32(mdl, 192)
    for k in range(n):
        o = at + k * 212
        anim = struct.unpack_from("<h", mdl, o + i32(mdl, o + 60))[0]
        yield cstr(mdl, o + i32(mdl, o + 4)), anim


def euler_quat(r):
    sx, sy, sz = np.sin(r * 0.5)
    cx, cy, cz = np.cos(r * 0.5)
    return np.array([sx * cy * cz - cx * sy * sz, cx * sy * cz + sx * cy * sz,
                     cx * cy * sz - sx * sy * cz, cx * cy * cz + sx * sy * sz])


def quat48(d, o):
    x, y, z = struct.unpack_from("<3H", d, o)
    neg = z >> 15
    q = np.array([(x - 32768) / 32768, (y - 32768) / 32768, ((z & 0x7fff) - 16384) / 16384, 0.0])
    q[3] = np.sqrt(max(0, 1 - (q[:3] ** 2).sum())) * (-1 if neg else 1)
    return q


def quat64(d, o):
    v = struct.unpack_from("<Q", d, o)[0]
    q = np.array([((v & 0x1fffff) - 1048576) / 1048576.5, (((v >> 21) & 0x1fffff) - 1048576) / 1048576.5,
                  (((v >> 42) & 0x1fffff) - 1048576) / 1048576.5, 0.0])
    q[3] = np.sqrt(max(0, 1 - (q[:3] ** 2).sum())) * (-1 if v >> 63 else 1)
    return q


def vec48(d, o):
    return np.array(struct.unpack_from("<3e", d, o))


def first_frame(name, mdl, index, bones):
    """{bone name: (position, quaternion)} for frame 0 of one animation."""
    o = i32(mdl, 184) + index * 100
    flags, block, animindex = i32(mdl, o + 12), i32(mdl, o + 52), i32(mdl, o + 56)
    sectionindex, sectionframes = i32(mdl, o + 80), i32(mdl, o + 84)
    if sectionframes:
        block, animindex = struct.unpack_from("<ii", mdl, o + sectionindex)
    if block == 0:
        data, p = mdl, o + animindex
    else:
        data = read(name.replace(".mdl", ".ani"))
        p = i32(mdl, i32(mdl, 356) + block * 8) + animindex
    delta = bool(flags & 0x4)
    out = {}
    while True:
        b, f, nxt = data[p], data[p + 1], struct.unpack_from("<h", data, p + 2)[0]
        if b == 255:
            break
        bone, d = bones[b], p + 4
        quat = None
        if f & 0x02:
            quat, d = quat48(data, d), d + 6
        elif f & 0x20:
            quat, d = quat64(data, d), d + 8
        pos = None
        if f & 0x01:
            pos, d = vec48(data, d), d + 6
        if f & 0x08:                                   # compressed rotation
            ang = np.zeros(3)
            for j in range(3):
                off = struct.unpack_from("<h", data, d + j * 2)[0]
                if off:
                    ang[j] = struct.unpack_from("<h", data, d + off + 2)[0] * bone["rotscale"][j]
            quat = euler_quat(ang + (0 if delta else bone["rot"]))
            d += 6
        if f & 0x04:                                   # compressed position
            v = np.zeros(3)
            for j in range(3):
                off = struct.unpack_from("<h", data, d + j * 2)[0]
                if off:
                    v[j] = struct.unpack_from("<h", data, d + off + 2)[0] * bone["posscale"][j]
            pos = v + (0 if delta else bone["pos"])
        out[bone["name"]] = (pos if pos is not None else bone["pos"], quat if quat is not None else bone["quat"])
        if not nxt:
            break
        p += nxt
    return out


def matrix(pos, q):
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), pos[0]],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), pos[1]],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), pos[2]],
                     [0, 0, 0, 1.0]])


class Posed:
    """world: bone name -> 3x4 bone-to-world in the standing pose; verts: skinned positions."""

    def __init__(self, key, wanted):
        path = hl2mdl.PEOPLE[key] + ".mdl"
        mdl = read(path)
        anim = {}
        for want in wanted:
            for name, data in files(path):
                hit = next((a for label, a in sequences(data) if label.lower() == want.lower()), None)
                if hit is not None:
                    anim = first_frame(name, data, hit, bones_of(data))
                    self.sequence = (want, name)
                    break
            if anim:
                break
        assert anim, "no idle found: " + str([l for n, d in files(path) for l, _ in sequences(d) if "idle" in l.lower()][:40])
        bones = bones_of(mdl)
        world, ref = [], []
        for b in bones:
            pos, quat = anim.get(b["name"], (b["pos"], b["quat"]))
            if b["parent"] < 0:
                pos, quat = b["pos"], b["quat"]        # keep the person where the reference stands
            local, rest = matrix(pos, quat), matrix(b["pos"], b["quat"])
            world.append(local if b["parent"] < 0 else world[b["parent"]] @ local)
            ref.append(rest if b["parent"] < 0 else ref[b["parent"]] @ rest)
        self.world = {b["name"]: w[:3] for b, w in zip(bones, world)}
        skin = [w @ np.linalg.inv(r) for w, r in zip(world, ref)]

        vvd = read(hl2mdl.PEOPLE[key] + ".vvd")
        start = i32(vvd, 56)
        raw = [vvd[start + k * 48: start + k * 48 + 48] for k in range((i32(vvd, 60) - start) // 48)]
        if i32(vvd, 48):
            vs = []
            for k in range(i32(vvd, 48)):
                _, src, num = struct.unpack_from("<iii", vvd, i32(vvd, 52) + k * 12)
                vs.extend(raw[src:src + num])
            raw = vs
        out = []
        for r in raw:
            w = struct.unpack_from("<3f", r, 0)
            bn = struct.unpack_from("<3B", r, 12)
            p = np.array([*struct.unpack_from("<3f", r, 16), 1.0])
            total = sum(w[:max(r[15], 1)]) or 1
            out.append(sum(w[j] / total * (skin[bn[j]] @ p) for j in range(max(r[15], 1)))[:3])
        self.verts = np.array(out)
