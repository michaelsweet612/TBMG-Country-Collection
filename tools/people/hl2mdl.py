"""Read HL2 person models straight out of the game's archives, with vertices in Spine2 bone space."""
import struct, numpy as np

GAME = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod"
VPKS = [GAME + r"\sourceengine\hl2_misc_dir.vpk", GAME + r"\garrysmod\garrysmod_dir.vpk",
        GAME + r"\sourceengine\content_hl2_dir.vpk",
        GAME + r"\sourceengine\hl2_textures_dir.vpk"]


def vpk_index(path):
    f = open(path, "rb")
    sig, ver, tree = struct.unpack("<III", f.read(12))
    head = 28 if ver == 2 else 12
    f.seek(head)
    buf = f.read(tree)
    f.close()
    i, out = 0, {}

    def cstr():
        nonlocal i
        j = buf.index(b"\0", i)
        s = buf[i:j].decode("latin1")
        i = j + 1
        return s

    while True:
        ext = cstr()
        if not ext:
            break
        while True:
            d = cstr()
            if not d:
                break
            while True:
                name = cstr()
                if not name:
                    break
                _, pre, arch, off, ln, _ = struct.unpack("<IHHIIH", buf[i:i + 18])
                i += 18
                preload = buf[i:i + pre]
                i += pre
                out[f"{d}/{name}.{ext}"] = (path, head + tree, arch, off, ln, preload)
    return out


INDEX = {}
for p in VPKS:
    try:
        for k, v in vpk_index(p).items():
            INDEX.setdefault(k, v)
    except FileNotFoundError:
        pass


def read(name):
    path, data0, arch, off, ln, preload = INDEX[name]
    if arch == 0x7FFF:
        f, at = open(path, "rb"), data0 + off
    else:
        f, at = open(path.replace("_dir.vpk", f"_{arch:03d}.vpk"), "rb"), off
    f.seek(at)
    b = preload + f.read(ln)
    f.close()
    return b


def i32(b, o):
    return struct.unpack_from("<i", b, o)[0]


class Model:
    def __init__(self, name):
        mdl = read(name + ".mdl")
        vvd = read(name + ".vvd")
        vtx = read(name + ".dx90.vtx")
        nb, bi = i32(mdl, 156), i32(mdl, 160)
        self.bones = []
        for b in range(nb):
            o = bi + b * 216
            n = o + i32(mdl, o)
            nm = mdl[n:mdl.index(b"\0", n)].decode("latin1")
            self.bones.append((nm, np.array(struct.unpack_from("<12f", mdl, o + 96)).reshape(3, 4)))
        start = i32(vvd, 56)
        fix, fixo = i32(vvd, 48), i32(vvd, 52)
        nv = i32(vvd, 16)
        raw = [vvd[start + k * 48: start + k * 48 + 48] for k in range((i32(vvd, 60) - start) // 48)]
        if fix:
            vs = []
            for k in range(fix):
                lod, src, num = struct.unpack_from("<iii", vvd, fixo + k * 12)
                vs.extend(raw[src:src + num])
            raw = vs
        self.pos, self.bone, self.weight, self.uv = [], [], [], []
        for r in raw:
            w = struct.unpack_from("<3f", r, 0)
            bn = struct.unpack_from("<3B", r, 12)
            num = r[15]
            k = max(range(max(num, 1)), key=lambda j: w[j])
            self.pos.append(struct.unpack_from("<3f", r, 16))
            self.uv.append(struct.unpack_from("<2f", r, 40))
            self.bone.append(bn[k])
        self.pos = np.array(self.pos)
        self.uv = np.array(self.uv)
        self.bone = np.array(self.bone)
        ntex, tex = i32(mdl, 204), i32(mdl, 208)
        self.materials = []
        for i in range(ntex):
            n = tex + i * 64 + i32(mdl, tex + i * 64)
            self.materials.append(mdl[n:mdl.index(b"\0", n)].decode("latin1").lower())
        self.tris = self._tris(mdl, vtx)

    def _tris(self, mdl, vtx):
        tris, mats = [], []
        nbp, bpi = i32(mdl, 232), i32(mdl, 236)
        vbpo = i32(vtx, 32)
        for bp in range(nbp):
            mbp = bpi + bp * 16
            nm, modelindex = i32(mdl, mbp + 4), i32(mdl, mbp + 12)
            vbp = vbpo + bp * 8
            vmodels = vbp + i32(vtx, vbp + 4)
            m = 0  # the first choice of each body part, as a spawned NPC wears it
            mm = mbp + modelindex + m * 148
            nmesh, meshindex, vindex = i32(mdl, mm + 72), i32(mdl, mm + 76), i32(mdl, mm + 84)
            vm = vmodels + m * 8
            vlod = vm + i32(vtx, vm + 4)
            vmeshes = vlod + i32(vtx, vlod + 4)
            for k in range(nmesh):
                voff = i32(mdl, mm + meshindex + k * 116 + 12) + vindex // 48
                vme = vmeshes + k * 9
                ngroups, gofs = i32(vtx, vme), i32(vtx, vme + 4)
                for g in range(ngroups):
                    sg = vme + gofs + g * 25
                    nverts, vofs, nidx, iofs = struct.unpack_from("<iiii", vtx, sg)
                    ids = [struct.unpack_from("<H", vtx, sg + vofs + q * 9 + 4)[0] + voff for q in range(nverts)]
                    idx = struct.unpack_from(f"<{nidx}H", vtx, sg + iofs)
                    for t in range(0, nidx - 2, 3):
                        tris.append((ids[idx[t]], ids[idx[t + 1]], ids[idx[t + 2]]))
                        mats.append(i32(mdl, mm + meshindex + k * 116))
        self.tri_mat = np.array(mats)
        return np.array(tris)

    def in_bone(self, bone="ValveBiped.Bip01_Spine2"):
        m = next(m for n, m in self.bones if n == bone)
        return self.pos @ m[:, :3].T + m[:, 3]

    def names(self):
        return np.array([self.bones[b][0].replace("ValveBiped.", "") for b in self.bone])


PEOPLE = {
    "police": "models/police", "male_02": "models/humans/group01/male_02",
    "male_05": "models/humans/group01/male_05", "male_08": "models/humans/group01/male_08",
    "female_02": "models/humans/group01/female_02",
    "male_g2": "models/humans/group02/male_02",
    "rebel_male": "models/humans/group03/male_07", "medic_male": "models/humans/group03m/male_07",
    "rebel_female": "models/humans/group03/female_02", "medic_female": "models/humans/group03m/female_02",
}
