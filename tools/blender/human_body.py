"""Human body builder for the SEGFAULT '96 cast (v3: PS1-style textured characters).

The look of late-90s console characters comes from TEXTURES, not geometry: chunky, faceted
low-poly bodies (8-sided torso, 6-sided limbs, angular head) wrapped in one small painted
texture atlas per character that carries all the detail - cloth folds, plaid, denim seams,
leather sheen, skin shading and a painted face. Here that atlas is:
  1. painted procedurally (numpy) from the character's outfit spec, then
  2. finished IN BLENDER: Cycles bakes ambient occlusion from the actual mesh onto the atlas
     UVs and it's multiplied in, so armpits, collars, the gap between the legs etc. get the
     pre-shaded look of PS1-era character art.
One continuous mesh per character, smooth-skinned at shoulders/elbows/hips/knees/waist, on the
same 11-bone skeleton as before (all animations still apply). ~600-900 triangles.

Atlas layout (128x128 px):
  torso 0,0 64x64 | arm 64,0 32x64 | leg 96,0 32x64
  face 0,64 64x64 | hair 64,64 32x32 | shoe 96,64 32x32 | skin 64,96 32x32 | misc 96,96 32x32
"""
import os, math, random
import numpy as np
from mathutils import Vector
import bpy
import ps1kit as K
import palette as PAL

ATLAS = 128
REG = {"torso": (0, 0, 64, 64), "arm": (64, 0, 32, 64), "leg": (96, 0, 32, 64), "face": (0, 64, 64, 64),
       "hair": (64, 64, 32, 32), "shoe": (96, 64, 32, 32), "skin": (64, 96, 32, 32), "misc": (96, 96, 32, 32)}
_atlases = {}


def ruv(reg, u, v):
    x, y, w, h = REG[reg]
    u = min(max(u, 0.0), 1.0)
    v = min(max(v, 0.0), 1.0)
    return ((x + 0.5 + u * (w - 1)) / ATLAS, (y + 0.5 + v * (h - 1)) / ATLAS)


def rect_uv(reg, inset=1.0):
    x, y, w, h = REG[reg]
    return ((x + inset) / ATLAS, (y + inset) / ATLAS, (x + w - inset) / ATLAS, (y + h - inset) / ATLAS)


def ang_u(a):
    return ((a + math.pi) / (2 * math.pi)) % 1.0   # front (a=0) -> 0.5, seam at the back


# --------------------------------------------------------------------------- skeleton
def skeleton(h, sx=0.21, lx=0.1):
    y = lambda v: v * h  # noqa: E731
    return {
        "hips": ((0, y(0.95), 0), (0, y(1.08), 0), None),
        "spine": ((0, y(1.08), 0), (0, y(1.45), 0), "hips"),
        "head": ((0, y(1.47), 0), (0, y(1.75), 0), "spine"),
        "arm_u.L": ((sx, y(1.41), 0), (sx + 0.03, y(1.13), 0), "spine"),
        "arm_l.L": ((sx + 0.03, y(1.13), 0), (sx + 0.05, y(0.86), 0), "arm_u.L"),
        "arm_u.R": ((-sx, y(1.41), 0), (-sx - 0.03, y(1.13), 0), "spine"),
        "arm_l.R": ((-sx - 0.03, y(1.13), 0), (-sx - 0.05, y(0.86), 0), "arm_u.R"),
        "leg_u.L": ((lx, y(0.93), 0), (lx, y(0.5), 0), "hips"),
        "leg_l.L": ((lx, y(0.5), 0), (lx, y(0.07), 0), "leg_u.L"),
        "leg_u.R": ((-lx, y(0.93), 0), (-lx, y(0.5), 0), "hips"),
        "leg_l.R": ((-lx, y(0.5), 0), (-lx, y(0.07), 0), "leg_u.R"),
    }


# --------------------------------------------------------------------------- geometry
def loft(m, rings, mat, reg, cap_bottom=None, cap_top=None):
    """rings: [{pts, angs, c, w, v}] -> textured band strips (u around, v along)."""
    seg = len(rings[0]["pts"])
    for b in range(len(rings) - 1):
        r0, r1 = rings[b], rings[b + 1]
        cen = (r0["c"] + r1["c"]) / 2
        for i in range(seg):
            j = (i + 1) % seg
            u0, u1 = ang_u(r0["angs"][i]), ang_u(r0["angs"][j])
            if u1 < u0:
                u1 += 1.0
            if u0 >= 1.0:
                u0, u1 = u0 - 1.0, u1 - 1.0
            uvs = [ruv(reg, u0, r0["v"]), ruv(reg, u1, r0["v"]), ruv(reg, u1, r1["v"]), ruv(reg, u0, r1["v"])]
            m.face([r0["pts"][i], r0["pts"][j], r1["pts"][j], r1["pts"][i]], "white", mat=mat, uvs=uvs,
                   smooth=True, outward=cen, groups=[r0["w"], r0["w"], r1["w"], r1["w"]])
    for cap, r, inward in ((cap_bottom, rings[0], rings[1]["c"]), (cap_top, rings[-1], rings[-2]["c"])):
        if cap:
            uv = ruv(cap, 0.5, 0.5)
            m.face(r["pts"], "white", mat=mat, uvs=[uv] * seg, smooth=False, outward=inward, groups=[r["w"]] * seg)


def _ring(y, rx, rz, zoff, seg):
    pts, angs = [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        pts.append(Vector((math.sin(a) * rx, y, math.cos(a) * rz + zoff)))
        angs.append(a)
    return pts, angs


def tube(m, centers, radii, weights, mat, reg, seg=6, v0=0.0, v1=1.0, cap_end=None):
    d = (centers[-1] - centers[0]).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    fwd = side.cross(d).normalized()
    if fwd.z < 0:
        fwd, side = -fwd, -side
    n = len(centers)
    rings = []
    for k, (c, r, w) in enumerate(zip(centers, radii, weights)):
        pts, angs = [], []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            pts.append(c + fwd * math.cos(a) * r + side * math.sin(a) * r)
            angs.append(a)
        rings.append({"pts": pts, "angs": angs, "c": c, "w": w, "v": v0 + (v1 - v0) * k / (n - 1)})
    loft(m, rings, mat, reg, cap_top=cap_end)


def _deform(n, rx, ry, rz):
    """An angular PS1 head: tapered jaw, flat face plane, cheekbones, rounder back."""
    x, y, z = n.x * rx, n.y * ry, n.z * rz
    if n.y < 0:
        k = -n.y
        x *= 1 - 0.28 * k
        z *= 1 - 0.04 * k
    if n.z < -0.2:
        z *= 1.07
    if n.z > 0.55 and n.y > 0.1:
        z *= 0.95
    if n.z > 0.3 and -0.3 < n.y < 0.2:
        x *= 1.04
    return Vector((x, y, z))


def ellipsoid(m, c, radii, keep_fn, mat, uv_fn, seg=8, rings=6, deform=True, smooth=True):
    rx, ry, rz = radii
    grid = []
    for r in range(rings + 1):
        phi = math.pi * r / rings
        grid.append([Vector((math.sin(phi) * math.sin(2 * math.pi * s / seg), math.cos(phi),
                             math.sin(phi) * math.cos(2 * math.pi * s / seg))) for s in range(seg)])
    def pos(n):
        return c + (_deform(n, rx, ry, rz) if deform else Vector((n.x * rx, n.y * ry, n.z * rz)))
    for r in range(rings):
        for s in range(seg):
            t = (s + 1) % seg
            ns = [grid[r][s], grid[r][t], grid[r + 1][t], grid[r + 1][s]]
            if r == 0:
                ns = [ns[0], ns[2], ns[3]]
            elif r == rings - 1:
                ns = [ns[0], ns[1], ns[2]]
            avg = sum(ns, Vector()).normalized()
            if keep_fn and not keep_fn(avg):
                continue
            pts = [pos(n) for n in ns]
            mm, uvs = uv_fn(avg, pts, ns)
            m.face(pts, "white", mat=mm or mat, uvs=uvs, smooth=smooth, outward=c)


HAIR_STYLES = {
    "buzz": lambda n: (n.y > 0.5) if n.z > 0.3 else (n.y > 0.2 or (n.z < -0.2 and n.y > -0.72) or
                                                     (abs(n.x) > 0.7 and n.y > -0.1)),   # down to the nape
    "messy": lambda n: (n.y > 0.42) if n.z > 0.3 else (n.y > -0.05 or (n.z < -0.2 and n.y > -0.55) or
                                                       (abs(n.x) > 0.72 and n.y > -0.3 and n.z < 0.3)),
    "neat": lambda n: (n.y > 0.55) if n.z > 0.3 else (n.y > 0.0 or (n.z < -0.2 and n.y > -0.6) or
                                                      (abs(n.x) > 0.75 and n.y > -0.25 and n.z < 0.3)),
    "bald_fringe": lambda n: (abs(n.x) > 0.62 and -0.45 < n.y < 0.35 and n.z < 0.45) or (n.z < -0.5 and -0.55 < n.y < 0.25),
    "perm": lambda n: not (n.z > 0.5 and n.y < 0.42) and n.y > -0.8,
}


def head(m, spec, mat, hc):
    m.group = "head"
    def head_uv(n, pts, ns):
        if n.z > 0.35 and -0.8 < n.y < 0.62:   # face: front projection
            return mat, [ruv("face", (p.x + 0.11) / 0.22, (hc.y + 0.135 - p.y) / 0.27) for p in pts]
        return mat, [ruv("skin", 0.2 + 0.6 * ang_u(math.atan2(q.x, q.z)), 0.5 - 0.45 * q.y) for q in ns]
    ellipsoid(m, hc, (0.098, 0.122, 0.108), None, mat, head_uv)
    m.box((0, hc.y - 0.012, 0.112), (0.028, 0.046, 0.032), "white", mat=mat, top_scale=(0.5, 0.4),
          uv_rect=rect_uv("skin", 6))
    for sx in (-1, 1):
        m.box((sx * 0.099, hc.y - 0.006, -0.008), (0.018, 0.05, 0.034), "white", mat=mat, top_scale=(1.0, 0.6),
              uv_rect=rect_uv("skin", 4))
    def hair_uv(n, pts, ns):
        return mat, [ruv("hair", ang_u(math.atan2(q.x, q.z)), 0.5 - 0.5 * q.y) for q in ns]
    style = spec.get("hair_style", "neat")
    if style == "perm":
        ellipsoid(m, hc + Vector((0, 0.03, -0.025)), (0.155, 0.15, 0.145), HAIR_STYLES["perm"], mat, hair_uv,
                  seg=8, rings=6, deform=False)
    else:
        big = 1.04 if style == "buzz" else 1.08
        ellipsoid(m, hc, (0.098 * big, 0.122 * big, 0.108 * big), HAIR_STYLES[style], mat, hair_uv)
    if style == "messy":
        r = random.Random(7)
        for i in range(5):
            a = i / 5 * math.tau
            m.box((math.sin(a) * 0.05, hc.y + 0.115, math.cos(a) * 0.05 - 0.01), (0.045, 0.06, 0.04), "white",
                  mat=mat, rot=(r.uniform(-35, 35), math.degrees(a), r.uniform(-30, 30)), top_scale=(0.3, 0.3),
                  uv_rect=rect_uv("hair", 4))
    if spec.get("beard_geo"):
        ellipsoid(m, hc, (0.104, 0.126, 0.114), lambda n: n.y < -0.18 and n.z > -0.35 and not (n.z > 0.78 and n.y > -0.55),
                  mat, hair_uv)
    if spec.get("ponytail"):
        tube(m, [hc + Vector((0, 0.03, -0.11)), hc + Vector((0, -0.07, -0.135)), hc + Vector((0, -0.17, -0.15))],
             [0.03, 0.026, 0.016], ["head"] * 3, mat, "hair", seg=5)
    if spec.get("bun"):
        m.box((0, hc.y + 0.075, -0.095), (0.09, 0.08, 0.08), "white", mat=mat, top_scale=(0.7, 0.7),
              uv_rect=rect_uv("hair", 4))


def _torso_rings(spec, h, g):
    base = [
        [0.84, 0.135, 0.095, 0.000, {"hips": 1}],
        [0.93, 0.168, 0.112, 0.000, {"hips": 1}],
        [1.02, 0.156, 0.104, 0.006, {"hips": 0.55, "spine": 0.45}],
        [1.13, 0.158, 0.110, 0.012, {"hips": 0.15, "spine": 0.85}],
        [1.26, 0.176, 0.118, 0.014, {"spine": 1}],
        [1.38, 0.196, 0.104, 0.004, {"spine": 1}],
        [1.45, 0.105, 0.072, -0.004, {"spine": 1}],
    ]
    b = spec.get("belly", 1.0)
    base[3][1] *= 1 + (b - 1) * 0.6
    base[3][2] *= b
    base[3][3] *= b * 2
    base[2][2] *= 1 + (b - 1) * 0.5
    base[4][2] *= 1 + (b - 1) * 0.35
    if spec.get("fem"):
        base[1][1] *= 1.08
        base[2][1] *= 0.88
        base[3][1] *= 0.9
        base[4][2] *= 1.14
        base[4][3] += 0.012
        base[5][1] *= 0.92
    return [(f * h, rx * g, rz * g, zo * g, w) for f, rx, rz, zo, w in base]


def body(spec, key):
    h = spec.get("h", 1.0)
    g = spec.get("girth", 1.0)
    fem = spec.get("fem", False)
    mat = "tex_body_" + key
    tr = _torso_rings(spec, h, g)
    sx = tr[5][1] + 0.012
    lx = 0.092 * g * (1.05 if fem else 1.0)
    sk = skeleton(h, sx, lx)
    m = K.MB(spec["name"])
    y_top, y_bot = tr[-1][0], tr[0][0]
    rings = []
    for (y, rx, rz, zo, w) in tr:
        pts, angs = _ring(y, rx, rz, zo, 8)
        rings.append({"pts": pts, "angs": angs, "c": Vector((0, y, zo)), "w": w, "v": (y_top - y) / (y_top - y_bot)})
    loft(m, rings, mat, "torso", cap_bottom="leg", cap_top="skin")
    tube(m, [Vector((0, 1.43 * h, -0.004)), Vector((0, 1.56 * h, 0.0))], [0.05, 0.045],
         [{"spine": 0.8, "head": 0.2}, "head"], mat, "skin", v0=0.6, v1=0.2)
    hc = Vector((0, 1.62 * h, 0.0))
    head(m, spec, mat, hc)
    m.group = None
    sg = math.sqrt(g)
    bag = spec.get("baggy", 1.0)
    for side, s in (("L", 1), ("R", -1)):
        u_h, u_t, _ = sk["arm_u." + side]
        _, l_t, _ = sk["arm_l." + side]
        u_h, u_t, l_t = Vector(u_h), Vector(u_t), Vector(l_t)
        sl = spec.get("sleeve_bag", 1.0)
        tube(m, [u_h + Vector((-0.02 * s, 0.02, 0)), u_h.lerp(u_t, 0.5), u_t, u_t.lerp(l_t, 0.5), l_t],
             [0.06 * sg * sl, 0.052 * sg * sl, 0.044 * sg * sl, 0.04 * sg * sl, 0.034 * sg * sl],
             [{"spine": 0.35, "arm_u." + side: 0.65}, "arm_u." + side, {"arm_u." + side: 0.5, "arm_l." + side: 0.5},
              "arm_l." + side, "arm_l." + side], mat, "arm", cap_end="skin")
        d = (l_t - u_t).normalized()
        ang = math.degrees(math.atan2(d.x, -d.y))
        m.group = "arm_l." + side
        m.box(tuple(l_t + d * 0.055), (0.066, 0.105, 0.034), "white", mat=mat, rot=(0, 0, ang), top_scale=(1.1, 1.15),
              uv_rect=rect_uv("skin", 3))
        m.box(tuple(l_t + d * 0.035 + Vector((-0.013 * s, 0, 0.027))), (0.022, 0.052, 0.022), "white", mat=mat,
              rot=(25, 0, ang), uv_rect=rect_uv("skin", 5))
        m.group = None
    skirt = spec.get("pants", {}).get("kind") == "skirt"
    for side in ("L", "R"):
        u_h, u_t, _ = sk["leg_u." + side]
        _, l_t, _ = sk["leg_l." + side]
        u_h, u_t, l_t = Vector(u_h), Vector(u_t), Vector(l_t)
        rs = [0.086 * sg * bag, 0.073 * sg * bag, 0.058 * sg * bag, 0.054 * sg * bag ** 1.6,
              (0.036 if spec.get("cuffed") else 0.042) * bag ** 1.3]
        if skirt:
            rs = [0.07, 0.062, 0.046, 0.044, 0.034]
        tube(m, [u_h, u_h.lerp(u_t, 0.5), u_t, u_t.lerp(l_t, 0.5), l_t + Vector((0, 0.03, 0))], rs,
             [{"hips": 0.45, "leg_u." + side: 0.55}, "leg_u." + side, {"leg_u." + side: 0.5, "leg_l." + side: 0.5},
              "leg_l." + side, "leg_l." + side], mat, "leg")
        m.group = "leg_l." + side
        x = l_t.x
        m.box((x, 0.048, 0.03), (0.11, 0.096, 0.24), "white", mat=mat, top_scale=(0.85, 0.7), uv_rect=rect_uv("shoe", 1))
        m.box((x, 0.034, 0.13), (0.104, 0.068, 0.07), "white", mat=mat, top_scale=(0.8, 0.6), uv_rect=rect_uv("shoe", 1))
        m.group = None
    if skirt:
        srings = []
        for k, (y, rx, rz) in enumerate(((1.02, 0.154, 0.106), (0.9, 0.18, 0.13), (0.75, 0.2, 0.14), (0.6, 0.205, 0.145))):
            pts, angs = _ring(y * h, rx * g, rz * g, 0.004, 8)
            srings.append({"pts": pts, "angs": angs, "c": Vector((0, y * h, 0)), "w": {"hips": 1}, "v": k / 3})
        loft(m, srings, mat, "misc")
    if spec.get("hood"):   # bunched hood behind the neck
        m.group = "spine"
        m.box((0, 1.47 * h, -0.075), (0.2, 0.09, 0.1), "white", mat=mat, top_scale=(0.75, 0.6), rot=(-15, 0, 0),
              uv_rect=rect_uv("misc", 1))
    if spec.get("shoulder_pads"):
        m.group = "spine"
        for s in (-1, 1):
            m.box((s * (sx - 0.02), 1.43 * h, 0.0), (0.12, 0.045, 0.17), "white", mat=mat, top_scale=(0.8, 0.8),
                  uv_rect=rect_uv("arm", 2))
    if spec.get("pager"):
        m.group = "hips"
        m.box((0.13 * g, 1.0 * h, 0.1 * g), (0.04, 0.055, 0.03), "black")
    m.group = None
    _atlases[key] = paint_atlas(key, spec)
    return m, sk


# --------------------------------------------------------------------------- texture painting
def rgb(c):
    if isinstance(c, str):
        return np.array(PAL.PALETTE[c], dtype=float)
    return np.array(c[:3], dtype=float)


def _grid(reg):
    x, y, w, h = REG[reg]
    U, V = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    return x, y, w, h, U, V


def _noise(shape, amp, rng, scale=1):
    n = rng.uniform(-1, 1, (shape[0] // scale + 1, shape[1] // scale + 1))
    n = np.kron(n, np.ones((scale, scale)))[: shape[0], : shape[1]]
    return 1.0 + amp * n


def _streaks(shape, amp, rng, vertical=True):
    """Fabric/hair grain: noise stretched along one axis."""
    if vertical:
        n = rng.uniform(-1, 1, (1, shape[1]))
        n = np.repeat(n, shape[0], axis=0) * 0.6 + rng.uniform(-1, 1, shape) * 0.4
    else:
        n = rng.uniform(-1, 1, (shape[0], 1))
        n = np.repeat(n, shape[1], axis=1) * 0.6 + rng.uniform(-1, 1, shape) * 0.4
    return 1.0 + amp * n


def _folds(U, V, rng, k=0.18, freq=9.0):
    ph = rng.uniform(0, 6.28)
    f = np.sin(V * freq * math.pi + np.sin(U * 6.28 * 2 + ph) * 1.6 + ph)
    return 1.0 - k * np.clip(f, 0, 1) ** 4


def _side(U, amt=0.24):
    return (1.0 - amt) + amt * np.cos(2 * math.pi * (U - 0.5))


def _cloth(kind, color, U, V, rng, extra=None):
    """Base cloth pattern for a garment region -> HxWx3."""
    c = rgb(color)
    img = np.ones(U.shape + (3,)) * c
    if kind == "plaid":
        c2 = rgb(extra or "cream")
        lines = ((np.mod(U * 14, 1.0) < 0.22) | (np.mod(V * 12, 1.0) < 0.22)).astype(float)
        cross = ((np.mod(U * 14, 1.0) < 0.22) & (np.mod(V * 12, 1.0) < 0.22)).astype(float)
        img = img * (1 - 0.45 * lines[..., None]) + c2 * 0.45 * lines[..., None]
        img *= (1 - 0.25 * cross)[..., None]
        img *= _noise(U.shape, 0.06, rng)[..., None]
    elif kind == "leather":
        img *= _streaks(U.shape, 0.22, rng)[..., None]
        sheen = np.clip(np.sin(U * 20 + V * 7 + _noise(U.shape, 1.5, rng, 3)), 0, 1) ** 6
        img += 70 * sheen[..., None]
    elif kind == "denim":
        img *= _noise(U.shape, 0.14, rng)[..., None] * _streaks(U.shape, 0.08, rng)[..., None]
    elif kind == "knit":
        ribs = 0.92 + 0.08 * (np.mod(np.floor(U * 32), 2))
        img *= ribs[..., None] * _noise(U.shape, 0.05, rng)[..., None]
    else:   # cotton / wool
        img *= _noise(U.shape, 0.07, rng)[..., None]
    return img


def paint_atlas(key, spec):
    rng = np.random.default_rng(abs(hash(key)) % (2 ** 31))
    A = np.zeros((ATLAS, ATLAS, 3))
    top = spec.get("top", {})
    pants = spec.get("pants", {})
    skin = rgb(spec["skin"])

    # ---- torso
    x, y, w, h, U, V = _grid("torso")
    hem = top.get("hem", 0.74)
    tk = top.get("kind", "tee")
    pat = top.get("pattern", "cotton")
    img = _cloth(pat, top.get("color", "white"), U, V, rng, top.get("pattern2"))
    du = np.abs(U - 0.5)
    if tk in ("jacket_open", "blazer", "cardigan"):
        width = {"jacket_open": 0.09 + 0.03 * V, "blazer": np.clip(0.13 - 0.22 * V, 0, 1),
                 "cardigan": 0.075 + 0.0 * V}[tk]
        inner = _cloth(top.get("inner_pattern", "cotton"), top.get("inner", "white"), U, V, rng)
        m_open = (du < width)
        img = np.where(m_open[..., None], inner, img)
        edge = (np.abs(du - width) < 0.012)
        img = np.where(edge[..., None], img * 0.55, img)
        lapel = (du > width) & (du < width + 0.04) & (V < 0.35)
        img = np.where(lapel[..., None], img * 1.18, img)
        if tk == "cardigan":
            for bv in (0.25, 0.42, 0.59):
                img[(np.abs(V - bv) < 0.02) & (np.abs(du - width - 0.02) < 0.02)] = rgb("cream")
        if top.get("hoodie"):     # drawstrings, kangaroo-pocket seam and an original doodle
            for sx in (0.47, 0.53):
                img[(np.abs(U - sx) < 0.008) & (V < 0.2)] = rgb("white")
            img[(np.abs(V - 0.62) < 0.012) & (du < 0.08)] *= 0.7
            r = np.hypot((U - 0.5) / 0.6, V - 0.34)
            img[(np.abs(r - 0.06) < 0.008) & (V > 0.34)] *= 0.55     # a little smile
    if tk == "dress":   # dress shirt: placket, buttons, collar points
        img[(du < 0.008)] *= 0.85
        for bv in np.arange(0.12, hem, 0.1):
            img[(du < 0.012) & (np.abs(V - bv) < 0.012)] = rgb("light_gray")
        img[(du < 0.07) & (V < 0.07) & (du > V * 0.6)] *= 0.8
    if tk == "tee":
        img[(V < 0.05) & (du < 0.16)] *= 0.7                         # crew neck
    if spec.get("tie"):
        tw = 0.016 + 0.035 * V
        img[(du < tw) & (V < 0.62) & (V > 0.04)] = rgb("tie_red") * _noise((h, w), 0.05, rng)[(du < tw) & (V < 0.62) & (V > 0.04)][..., None]
        img[(du < 0.03) & (V <= 0.06)] = rgb("dark_red")
        img[(du < tw) & (np.abs(V - 0.62) < 0.012)] = rgb("dark_red")
    if spec.get("suspenders"):
        for su in (0.42, 0.58, 0.08, 0.92):
            img[(np.abs(U - su) < 0.016) & (V < hem)] = rgb("red") * 0.9
    if spec.get("pocket_protector"):
        img[(np.abs(U - 0.43) < 0.035) & (V > 0.17) & (V < 0.27)] = rgb("white")
        for k, c in enumerate(("blue", "red", "black")):
            img[(np.abs(U - (0.41 + k * 0.02)) < 0.005) & (V > 0.12) & (V < 0.2)] = rgb(c)
    if spec.get("lanyard"):
        for sgn in (-1, 1):
            img[(np.abs(du - (0.08 - V * 0.19)) < 0.012) & (V < 0.42) & (np.sign(U - 0.5) == sgn)] = rgb("blue")
        img[(du < 0.04) & (V > 0.42) & (V < 0.56)] = rgb("white")
        img[(du < 0.04) & (V > 0.42) & (V < 0.46)] = rgb("blue")
    if spec.get("print"):  # Gary's band tee (original emblem)
        r = np.hypot((U - 0.5) / 0.55, V - 0.3)
        img[np.abs(r - 0.075) < 0.012] = rgb("light_gray")
        img[(np.abs(U - 0.5 - (V - 0.3) * 0.3) < 0.01) & (np.abs(V - 0.3) < 0.06)] = rgb("yellow")
    if spec.get("brooch"):
        img[(np.abs(U - 0.6) < 0.02) & (np.abs(V - 0.2) < 0.02)] = rgb("mustard")
    # lower torso: pants (or skirt), belt
    pimg = _cloth(pants.get("pattern", "cotton"), pants.get("color", "denim"), U, V, rng)
    if pants.get("kind") in ("denim", "slacks", "khaki", "sweats"):
        pimg[(du < 0.006) & (V > hem + 0.04)] *= 0.75                 # fly
        for pu in (0.36, 0.64):
            pimg[(np.abs(np.hypot(U - pu, V - hem) - 0.08) < 0.01) & (V > hem)] *= 0.7
    img = np.where((V > hem)[..., None], pimg, img)
    if spec.get("belt") and top.get("tucked", True):
        bm = (V > hem - 0.02) & (V < hem + 0.04)
        img[bm] = rgb(spec["belt"])
        img[bm & (du < 0.03)] = rgb("metal")
    img *= _side(U)[..., None]
    img *= _folds(U, V, rng, 0.12)[..., None]
    pit = np.exp(-((du - 0.25) ** 2) / 0.004 - (V - 0.12) ** 2 / 0.01)
    img *= (1 - 0.35 * pit)[..., None]
    A[y:y + h, x:x + w] = img

    # ---- arms: v = shoulder -> wrist
    x, y, w, h, U, V = _grid("arm")
    sleeve_end = 0.33 if spec.get("short_sleeves") else 0.94
    sleeve_pat = "leather" if top.get("pattern") == "leather" else top.get("pattern", "cotton")
    img = _cloth(sleeve_pat, top.get("color", "white"), U, V, rng, top.get("pattern2"))
    img *= _folds(U, V, rng, 0.25, 14)[..., None]
    sk_img = np.ones(U.shape + (3,)) * skin * (0.92 + 0.08 * np.cos(2 * math.pi * (U - 0.5)))[..., None]
    sk_img *= (1 - 0.15 * np.exp(-((V - 0.5) ** 2) / 0.004) * (np.abs(U - 0.5) > 0.35))[..., None]
    img = np.where((V > sleeve_end)[..., None], sk_img, img)
    img[np.abs(V - sleeve_end) < 0.03] *= 0.75     # cuff / hem
    img *= _side(U, 0.2)[..., None]
    A[y:y + h, x:x + w] = img

    # ---- legs: v = hip -> ankle
    x, y, w, h, U, V = _grid("leg")
    pk = pants.get("kind", "denim")
    img = _cloth(pants.get("pattern", "cotton"), pants.get("color", "denim"), U, V, rng)
    if pk == "denim":
        for su in (0.25, 0.75):
            img[np.abs(U - su) < 0.02] = img[np.abs(U - su) < 0.02] * 1.25
        img *= (1 + 0.18 * np.exp(-((V - 0.5) ** 2) / 0.01) * (np.abs(U - 0.5) < 0.2))[..., None]
    if pk == "sweats":
        img *= _folds(U, V * 1.3, rng, 0.22, 7)[..., None]
        cuff = V > 0.88
        img[cuff] *= (0.82 + 0.12 * np.mod(np.floor(V[cuff] * 120), 2))[..., None]
    if pk in ("slacks", "khaki"):
        img[np.abs(U - 0.5) < 0.012] *= 1.15    # crease
    if pk == "shorts":
        img = np.where((V > 0.4)[..., None], np.ones(U.shape + (3,)) * skin, img)
        img[np.abs(V - 0.4) < 0.02] *= 0.7
    if pk == "skirt":
        img = np.ones(U.shape + (3,)) * rgb(spec.get("legs", "skin2"))
    if spec.get("socks"):
        img[V > 0.9] = rgb(spec["socks"])
    img *= _side(U, 0.22)[..., None] * _folds(U, V, rng, 0.1, 10)[..., None]
    A[y:y + h, x:x + w] = img

    # ---- shoes
    x, y, w, h, U, V = _grid("shoe")
    sh = spec.get("shoes", {"kind": "dress", "color": "black"})
    img = np.ones(U.shape + (3,)) * rgb(sh.get("color", "black"))
    if sh.get("kind") == "sneaker":
        img *= _noise(U.shape, 0.04, rng)[..., None]
        img[V > 0.72] = rgb("light_gray")                                 # sole
        img[(V > 0.82)] = rgb("gray")
        acc = rgb(sh.get("accent", "navy"))
        img[(np.abs(V - (0.45 + (U - 0.5) * 0.6)) < 0.06) & (V < 0.72)] = acc   # one original side swoop
        img[(np.abs(U - 0.5) < 0.12) & (V < 0.4) & (np.mod(np.floor(V * 20), 2) == 0)] *= 0.55   # laces
    else:
        img *= (1 + 0.5 * np.exp(-((U - 0.4) ** 2 + (V - 0.3) ** 2) / 0.01))[..., None]   # polish highlight
        img[V > 0.8] *= 0.6
    A[y:y + h, x:x + w] = img

    # ---- hair, skin, misc
    x, y, w, h, U, V = _grid("hair")
    A[y:y + h, x:x + w] = rgb(spec["hair"]) * _streaks(U.shape, 0.25, rng)[..., None] * (0.85 + 0.25 * (1 - V))[..., None]
    x, y, w, h, U, V = _grid("skin")
    A[y:y + h, x:x + w] = skin * (0.85 + 0.2 * (1 - V))[..., None] * _noise(U.shape, 0.03, rng)[..., None]
    x, y, w, h, U, V = _grid("misc")
    if spec.get("hood"):
        # hood: hoodie-coloured outside, the green lining only shows along the top fold
        img = _cloth("cotton", top.get("inner", "orange"), U, V, rng) * 0.92
        img[V < 0.28] = rgb(spec["hood"])
        A[y:y + h, x:x + w] = img * _folds(U, V, rng, 0.3, 5)[..., None]
    elif pk == "skirt":
        img = _cloth("cotton", pants.get("color", "navy"), U, V, rng)
        img *= (0.85 + 0.15 * np.abs(np.sin(U * math.pi * 10)))[..., None]    # pleats
        A[y:y + h, x:x + w] = img * _side(U)[..., None]
    else:
        A[y:y + h, x:x + w] = rgb(pants.get("color", "denim"))

    # ---- face
    x, y = REG["face"][:2]
    A[y:y + 64, x:x + 64] = paint_face(spec, rng)
    return np.clip(A, 0, 255)


def paint_face(spec, rng):
    W = 64
    skin = rgb(spec["skin"])
    yy, xx = np.mgrid[0:W, 0:W]
    U, V = (xx + 0.5) / W, (yy + 0.5) / W
    dx = (U - 0.5) * 2
    img = np.ones((W, W, 3)) * skin
    shade = 1.0 - 0.26 * dx ** 2 - 0.12 * np.clip((V - 0.68) / 0.3, 0, 1)    # temples + jaw underside
    shade += 0.07 * np.exp(-((U - 0.5) ** 2) / 0.02 - (V - 0.22) ** 2 / 0.01)    # forehead light
    for cx in (0.3, 0.7):
        shade += 0.06 * np.exp(-((U - cx) ** 2 + (V - 0.56) ** 2) / 0.006)         # cheekbones
        shade -= 0.07 * np.exp(-((U - cx) ** 2 + (V - 0.68) ** 2) / 0.006)         # under cheekbones
    img *= shade[..., None]
    img *= _noise((W, W), 0.035, rng)[..., None]
    hair = rgb(spec.get("brow", spec["hair"]))
    eye_col = np.array(spec.get("eye_col", (80, 55, 35)), dtype=float)
    def ell(cx, cy, rx, ry):
        return ((U - cx) / rx) ** 2 + ((V - cy) / ry) ** 2 < 1
    eyes = [(0.33, 0.44), (0.67, 0.44)]
    if spec.get("stubble") or spec.get("beard"):
        dens = 0.55 if spec.get("beard") else 0.3
        area = (V > 0.6) & ~ell(0.5, 0.72, 0.13, 0.035)
        area |= ell(0.5, 0.66, 0.16, 0.03)
        speck = rng.uniform(0, 1, (W, W)) < dens
        img[area & speck] *= 0.62
        if spec.get("beard"):
            img[area] = img[area] * 0.55 + rgb(spec["hair"]) * 0.45
    for ex, ey in eyes:
        sock = np.exp(-((U - ex) ** 2) / 0.008 - (V - ey + 0.01) ** 2 / 0.003)
        img *= (1 - 0.22 * sock)[..., None]
        if spec.get("eyeshadow"):
            img[ell(ex, ey - 0.03, 0.07, 0.025)] = img[ell(ex, ey - 0.03, 0.07, 0.025)] * 0.5 + rgb(spec["eyeshadow"]) * 0.5
        img[ell(ex, ey, 0.065, 0.022)] = (235, 230, 220)
        img[ell(ex, ey, 0.026, 0.024)] = eye_col
        img[ell(ex, ey, 0.012, 0.014)] = (18, 14, 16)
        img[(np.abs(V - (ey - 0.025)) < 0.009) & (np.abs(U - ex) < 0.07)] = skin * 0.35     # upper lid
        tilt = {"angry": 0.03, "raised": -0.03, "skeptic": -0.03 if ex > 0.5 else 0.0}.get(spec.get("brows", ""), 0.0)
        inner = np.clip((0.5 - U) / 0.17 if ex < 0.5 else (U - 0.5) / 0.17, 0, 1)
        brow_v = ey - 0.085 + tilt * (1 - inner)
        img[(np.abs(V - brow_v) < 0.018) & (np.abs(U - ex) < 0.085)] = hair * 0.9
    # nose: bridge highlight, side shadow, tip, nostrils
    img[(np.abs(U - 0.48) < 0.012) & (V > 0.45) & (V < 0.6)] *= 1.1
    img[(np.abs(U - 0.555) < 0.014) & (V > 0.46) & (V < 0.62)] *= 0.8
    img[ell(0.5, 0.615, 0.05, 0.022)] *= 1.08
    for nx in (0.46, 0.54):
        img[ell(nx, 0.64, 0.014, 0.01)] *= 0.55
    # mouth
    lip = rgb(spec["lip"]) if spec.get("lip") else skin * 0.72
    img[ell(0.5, 0.715, 0.11, 0.016)] = lip * 0.85
    img[ell(0.5, 0.74, 0.09, 0.016)] = lip * 1.05
    img[(np.abs(V - 0.727) < 0.006) & (np.abs(U - 0.5) < 0.1)] = lip * 0.5
    mouth = spec.get("mouth", "flat")
    for cx in (0.4, 0.6):
        cy = {"smile": 0.71, "frown": 0.75}.get(mouth, 0.728)
        if mouth == "smirk" and cx < 0.5:
            cy = 0.728
        img[ell(cx, cy, 0.015, 0.01)] = lip * 0.5
    img[ell(0.5, 0.86, 0.07, 0.04)] *= 1.06     # chin
    if spec.get("mustache"):
        img[ell(0.5, 0.675, 0.14, 0.03)] = rgb(spec["hair"]) * 0.85
    if spec.get("wrinkles"):
        for wv in (0.2, 0.26):
            img[(np.abs(V - wv) < 0.008) & (np.abs(U - 0.5) < 0.2)] *= 0.82
        for cx in (0.38, 0.62):
            img[(np.abs(U - cx - (V - 0.62) * (0.4 if cx < 0.5 else -0.4)) < 0.01) & (V > 0.6) & (V < 0.72)] *= 0.8
    if spec.get("blush"):
        for cx in (0.27, 0.73):
            b = np.exp(-((U - cx) ** 2 + (V - 0.6) ** 2) / 0.004)
            img = img * (1 - 0.3 * b)[..., None] + np.array([230, 120, 130]) * (0.3 * b)[..., None]
    if spec.get("glasses"):
        gc = rgb(spec["glasses"])
        big = 0.02 if spec.get("big_glasses") else 0.0
        for ex, ey in eyes:
            outer = (np.abs(U - ex) < 0.1 + big) & (np.abs(V - ey) < 0.06 + big)
            inner = (np.abs(U - ex) < 0.08 + big) & (np.abs(V - ey) < 0.045 + big)
            img[outer & ~inner] = gc
        img[(np.abs(V - 0.43) < 0.01) & (np.abs(U - 0.5) < 0.09)] = gc
    return img


# --------------------------------------------------------------------------- Blender AO bake
def finish_texture(obj, key, samples=32):
    """Bake ambient occlusion from the real mesh onto the atlas UVs (Cycles) and multiply it
    into the painted atlas, then save assets/textures/body_<key>.png (15-bit)."""
    base = _atlases[key]
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.device = "CPU"
    img = bpy.data.images.new("ao_" + key, ATLAS, ATLAS, alpha=False)
    for mat in obj.data.materials:
        mat.use_nodes = True
        nt = mat.node_tree
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        nt.nodes.active = node
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    try:
        bpy.ops.object.bake(type="AO", margin=2, use_clear=True)
        ao = np.array(img.pixels[:]).reshape(ATLAS, ATLAS, 4)[::-1, :, 0]
        ao = np.clip(ao, 0.0, 1.0)
        final = base * (0.5 + 0.5 * ao)[..., None]
        print("[bake] AO baked for", key, "mean %.2f" % float(ao.mean()))
    except Exception as e:   # no Cycles available: keep the painted atlas
        print("[bake] AO bake skipped:", e)
        final = base
    for mat in obj.data.materials:   # leave materials clean for export
        nt = mat.node_tree
        for n in list(nt.nodes):
            if n.type == "TEX_IMAGE":
                nt.nodes.remove(n)
    px = [tuple(int(c) for c in final[yy, xx]) for yy in range(ATLAS) for xx in range(ATLAS)]
    K.write_png(os.path.join(K.TEXTURES, "body_%s.png" % key), px, ATLAS, ATLAS)


# --------------------------------------------------------------------------- the cast
CAST = {
    # Dev - after the reference: short dark hair and a beard, brown leather jacket open over an
    # orange hoodie with a green-lined hood, baggy light sweatpants with cuffs, white sneakers.
    "dev": dict(name="Dev", h=1.0, girth=1.0, skin="skin1", hair=(44, 34, 30), hair_style="buzz",
                beard=True, eye_col=(70, 50, 30), mouth="flat",
                top={"kind": "jacket_open", "color": (86, 52, 40), "pattern": "leather", "inner": (232, 112, 40),
                     "hoodie": True, "hem": 0.84, "tucked": False},
                hood=(60, 150, 70), sleeve_bag=1.1,
                pants={"kind": "sweats", "color": (226, 196, 196)}, baggy=1.22, cuffed=True,
                shoes={"kind": "sneaker", "color": (236, 234, 230), "accent": (40, 40, 48)}),
    "boss": dict(name="Boss", h=1.06, girth=1.18, belly=1.38, skin="skin_ruddy", hair="hair_brown",
                 hair_style="bald_fringe", mustache=True, brows="angry", mouth="frown", eye_col=(60, 80, 110),
                 top={"kind": "dress", "color": "shirt_white", "hem": 0.74}, tie=True, belt="black",
                 pants={"kind": "slacks", "color": "slacks"}, shoes={"kind": "dress", "color": "black"}),
    "linda": dict(name="Linda", h=0.97, girth=0.92, fem=True, skin="skin1", hair="hair_auburn", hair_style="perm",
                  top={"kind": "blazer", "color": "blazer", "inner": "shirt_white", "hem": 0.78, "tucked": False},
                  shoulder_pads=True, brooch=True, pants={"kind": "skirt", "color": "navy"}, legs="skin2",
                  shoes={"kind": "dress", "color": "black"}, glasses="mauve", lip=(190, 40, 60), eyeshadow="purple",
                  blush=True, brows="skeptic", mouth="smirk", eye_col=(60, 110, 70)),
    "gary": dict(name="Gary", h=1.0, girth=1.1, belly=1.15, skin="skin2", hair="hair_brown", ponytail=True,
                 beard_geo=True, beard=True, top={"kind": "tee", "color": "tee_black", "hem": 0.74}, print=True,
                 short_sleeves=True, belt="black", pager=True, pants={"kind": "shorts", "color": "khaki"}, socks="white",
                 shoes={"kind": "sneaker", "color": (90, 90, 96), "accent": (30, 30, 34)}, glasses="black",
                 eye_col=(50, 40, 30)),
    "priya": dict(name="Priya", h=0.93, girth=0.88, fem=True, skin="skin3", hair="hair_black", bun=True,
                  top={"kind": "cardigan", "color": "cardigan", "pattern": "knit", "inner": "shirt_white", "hem": 0.78,
                       "tucked": False}, lanyard=True, pants={"kind": "khaki", "color": "khaki"},
                  shoes={"kind": "dress", "color": "brown"}, blush=True, brows="raised", mouth="smile",
                  lip=(150, 70, 70), eye_col=(40, 28, 20)),
    "frank": dict(name="Frank", h=0.98, girth=1.04, belly=1.12, skin="skin1", hair="hair_gray",
                  hair_style="bald_fringe", beard_geo=True, beard=True, brow="hair_gray",
                  top={"kind": "dress", "color": (70, 100, 70), "pattern": "plaid", "pattern2": (200, 180, 120),
                       "hem": 0.74}, suspenders=True, pocket_protector=True,
                  pants={"kind": "khaki", "color": (196, 178, 140)}, shoes={"kind": "dress", "color": "brown"},
                  glasses="black", big_glasses=True, wrinkles=True, mouth="frown", eye_col=(70, 90, 110)),
}
