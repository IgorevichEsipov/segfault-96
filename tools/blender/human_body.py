"""Human body builder for the SEGFAULT '96 cast (v2: rounded, smoothly skinned, textured faces).

Every body is ONE continuous mesh built from lofted rings:
  * torso: 8 elliptical rings (crotch -> neck base), optional female shape / belly
  * arms & legs: tapered 8-sided tubes; shoulder, elbow, hip, knee and waist rings are
    weight-blended between bones so joints bend organically (no gaps)
  * head: shaped skull (jaw taper, flatter face, rounder back), nose, ears, hair as a shell,
    and a painted 64x64 face texture (eyes, brows, lips, glasses, stubble...) - textured faces
    on low-poly heads are exactly how PS1-era games did characters.
Same 11-bone skeleton as before, so every animation keeps working.
Budget: ~1,000-1,400 triangles per character.
"""
import os, math, random
from mathutils import Vector
import ps1kit as K
import palette as PAL

TEX_DIR = K.TEXTURES


# --------------------------------------------------------------------------- skeleton
def skeleton(h, sx=0.21, lx=0.1):
    """Bone name -> (head, tail, parent) in Godot space. sx = shoulder x, lx = hip x."""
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


# --------------------------------------------------------------------------- lofting
def _ring_torso(y, rx, rz, zoff, seg):
    pts, angs = [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        pts.append(Vector((math.sin(a) * rx, y, math.cos(a) * rz + zoff)))
        angs.append(a)
    return pts, angs


def loft(m, rings, color_fn, cap_bottom=None, cap_top=None):
    """rings: list of dicts {pts, angs, c (Vector centre), w (weights)}. color_fn(band, seg_i, deg)."""
    seg = len(rings[0]["pts"])
    for b in range(len(rings) - 1):
        r0, r1 = rings[b], rings[b + 1]
        cen = (r0["c"] + r1["c"]) / 2
        for i in range(seg):
            j = (i + 1) % seg
            a0, a1 = r0["angs"][i], r0["angs"][j] if j else 2 * math.pi
            deg = math.degrees((a0 + a1) / 2)
            if deg > 180:
                deg -= 360
            m.face([r0["pts"][i], r0["pts"][j], r1["pts"][j], r1["pts"][i]], color_fn(b, i, deg), smooth=True,
                   outward=cen, groups=[r0["w"], r0["w"], r1["w"], r1["w"]])
    for cap, r, inward in ((cap_bottom, rings[0], rings[1]["c"]), (cap_top, rings[-1], rings[-2]["c"])):
        if cap:
            m.face(r["pts"], cap, smooth=False, outward=inward, groups=[r["w"]] * seg)


def tube(m, centers, radii, weights, color_fn, seg=8, cap_end=None):
    """Tapered tube through `centers` (straight-ish limb). a=0 points to the character's front."""
    d = (centers[-1] - centers[0]).normalized()
    front = Vector((0, 0, 1))
    side = d.cross(front)
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    fwd = side.cross(d).normalized()
    if fwd.z < 0:
        fwd, side = -fwd, -side
    rings = []
    for c, r, w in zip(centers, radii, weights):
        pts, angs = [], []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            pts.append(c + fwd * math.cos(a) * r + side * math.sin(a) * r)
            angs.append(a)
        rings.append({"pts": pts, "angs": angs, "c": c, "w": w})
    loft(m, rings, color_fn, cap_top=cap_end)


# --------------------------------------------------------------------------- head
def _deform(n, rx, ry, rz):
    x, y, z = n.x * rx, n.y * ry, n.z * rz
    if n.y < 0:                      # jaw taper
        k = -n.y
        x *= 1 - 0.24 * k
        z *= 1 - 0.05 * k
    if n.z < -0.2:                   # rounder back of the skull
        z *= 1.06
    if n.z > 0.6 and n.y > 0.15:     # flatter forehead/face plane
        z *= 0.97
    return Vector((x, y, z))


def ellipsoid(m, c, radii, keep_fn, color_fn, seg=12, rings=8, deform=True, mat_fn=None, uv_fn=None):
    rx, ry, rz = radii
    grid = []
    for r in range(rings + 1):
        phi = math.pi * r / rings
        row = []
        for s in range(seg):
            th = 2 * math.pi * s / seg
            row.append(Vector((math.sin(phi) * math.sin(th), math.cos(phi), math.sin(phi) * math.cos(th))))
        grid.append(row)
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
            mat = mat_fn(avg) if mat_fn else "vc"
            uvs = [uv_fn(p) for p in pts] if (uv_fn and mat != "vc") else None
            m.face(pts, color_fn(avg), mat=mat, uvs=uvs, smooth=True, outward=c)


HAIR_STYLES = {
    "messy": lambda n: (n.y > 0.42) if n.z > 0.3 else (n.y > -0.05 or (n.z < -0.2 and n.y > -0.55) or
                                                       (abs(n.x) > 0.72 and n.y > -0.3 and n.z < 0.3)),
    "neat": lambda n: (n.y > 0.55) if n.z > 0.3 else (n.y > 0.0 or (n.z < -0.2 and n.y > -0.6) or
                                                      (abs(n.x) > 0.75 and n.y > -0.25 and n.z < 0.3)),
    "bald_fringe": lambda n: (abs(n.x) > 0.62 and -0.45 < n.y < 0.35 and n.z < 0.45) or (n.z < -0.5 and -0.55 < n.y < 0.25),
    "perm": lambda n: not (n.z > 0.5 and n.y < 0.42) and n.y > -0.8,
}


def head(m, spec, key, hc):
    m.group = "head"
    skin = spec["skin"]
    face_mat = "tex_face_" + key
    def uv(p):
        return ((p.x + 0.115) / 0.23, (hc.y + 0.14 - p.y) / 0.28)
    ellipsoid(m, hc, (0.098, 0.12, 0.108), None, lambda n: skin,
              mat_fn=lambda n: face_mat if (n.z > 0.35 and -0.8 < n.y < 0.62) else "vc", uv_fn=uv)
    # nose, ears
    m.box((0, hc.y - 0.012, 0.112), (0.026, 0.046, 0.03), skin, top_scale=(0.55, 0.45))
    for sx in (-1, 1):
        m.sphere((sx * 0.097, hc.y - 0.006, -0.008), (0.016, 0.028, 0.02), skin, seg=6, rings=3)
    hair = spec["hair"]
    style = spec.get("hair_style", "neat")
    if style == "perm":
        ellipsoid(m, hc + Vector((0, 0.03, -0.025)), (0.155, 0.15, 0.145), HAIR_STYLES["perm"], lambda n: hair,
                  seg=12, rings=7, deform=False)
    else:
        ellipsoid(m, hc, (0.106, 0.13, 0.116), HAIR_STYLES[style], lambda n: hair, seg=12, rings=8)
    if style == "messy":
        r = random.Random(7)
        for i in range(6):
            a = i / 6 * math.tau
            m.box((math.sin(a) * 0.05, hc.y + 0.115, math.cos(a) * 0.05 - 0.01), (0.045, 0.06, 0.04), hair,
                  rot=(r.uniform(-35, 35), math.degrees(a), r.uniform(-30, 30)), top_scale=(0.3, 0.3))
    if spec.get("beard"):
        col = spec["beard"]
        ellipsoid(m, hc, (0.104, 0.125, 0.114),
                  lambda n: n.y < -0.18 and n.z > -0.35 and not (n.z > 0.78 and n.y > -0.55), lambda n: col)
    if spec.get("ponytail"):
        tube(m, [hc + Vector((0, 0.03, -0.11)), hc + Vector((0, -0.07, -0.135)), hc + Vector((0, -0.17, -0.15))],
             [0.03, 0.026, 0.016], ["head"] * 3, lambda b, i, d: hair, seg=6, cap_end=hair)
    if spec.get("bun"):
        m.sphere((0, hc.y + 0.075, -0.095), (0.055, 0.05, 0.05), hair, seg=8, rings=4)


# --------------------------------------------------------------------------- face texture
def _rgb(name):
    return PAL.PALETTE[name] if isinstance(name, str) else name


def paint_face(key, spec):
    W = H = 64
    skin = _rgb(spec["skin"])
    hair = _rgb(spec.get("brow", spec["hair"]))
    px = [[(0, 0, 0)] * W for _ in range(H)]
    def mul(c, f):
        return tuple(max(0, min(255, int(v * f))) for v in c)
    def mix(a, b, t):
        return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
    for y in range(H):
        for x in range(W):
            dx = (x - 32) / 32
            f = 1.0 - 0.24 * dx * dx - 0.1 * max(0.0, (y - 42) / 22)
            px[y][x] = mul(skin, f)
    def put(x, y, c):
        if 0 <= x < W and 0 <= y < H:
            px[y][x] = c
    def rect(x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                put(x, y, c)
    r = random.Random(hash(key) & 0xffff)
    eyes = [(21, 28), (43, 28)]
    if spec.get("wrinkles"):
        for y0 in (13, 17):
            for x in range(22, 43):
                if (x + y0) % 3:
                    put(x, y0 + (1 if 28 < x < 36 else 0), mul(skin, 0.82))
        for ex, ey in eyes:
            for k in range(3):
                put(ex + (6 if ex > 32 else -6), ey - 1 + k, mul(skin, 0.8))
        for k in range(6):
            put(26 - k // 3, 37 + k, mul(skin, 0.84))
            put(38 + k // 3, 37 + k, mul(skin, 0.84))
    if spec.get("stubble"):
        for y in range(39, 60):
            for x in range(16, 49):
                if r.random() < 0.32 and not (43 <= y <= 47 and 26 <= x <= 38):
                    put(x, y, mul(px[y][x], 0.8))
    if spec.get("blush"):
        for cx in (17, 47):
            for y in range(35, 41):
                for x in range(cx - 4, cx + 5):
                    if (x - cx) ** 2 + (y - 38) ** 2 < 14:
                        put(x, y, mix(px[y][x], (230, 120, 130), 0.3))
    eye_col = spec.get("eye_col", (80, 55, 35))
    for ex, ey in eyes:
        rect(ex - 5, ey - 3, ex + 4, ey + 2, mul(skin, 0.9))           # socket shadow
        if spec.get("eyeshadow"):
            rect(ex - 4, ey - 3, ex + 3, ey - 2, mix(skin, _rgb(spec["eyeshadow"]), 0.6))
        rect(ex - 3, ey - 1, ex + 2, ey + 1, (238, 234, 222))           # white
        rect(ex - 1, ey - 1, ex, ey + 1, eye_col)                       # iris
        put(ex - 1 if ex < 32 else ex, ey, (20, 16, 18))                 # pupil
        rect(ex - 3, ey - 2, ex + 2, ey - 2, mul(skin, 0.42))            # upper lid
        if spec.get("lashes"):
            put(ex + 3 if ex > 32 else ex - 4, ey - 2, (30, 20, 20))
        tilt = {"angry": 2, "raised": -2, "skeptic": -2 if ex > 32 else 0}.get(spec.get("brows", ""), 0)
        for k, x in enumerate(range(ex - 4, ex + 4)):
            inner = (x - ex) * (1 if ex < 32 else -1) / 4.0   # +1 towards the nose
            yy = ey - 6 + int(round(tilt * max(0.0, inner)))
            put(x, yy, hair)
            put(x, yy + 1, mul(hair, 0.9))
    # nose
    for y in range(29, 37):
        put(34, y, mul(skin, 0.78))
        put(31, y, mul(skin, 1.06))
    put(30, 37, mul(skin, 0.55))
    put(34, 37, mul(skin, 0.55))
    # mouth
    lip = _rgb(spec.get("lip", mul(skin, 0.7)))
    rect(27, 45, 37, 45, mul(lip, 0.75))
    rect(28, 46, 36, 46, lip)
    mouth = spec.get("mouth", "flat")
    if mouth == "smile":
        put(26, 44, mul(lip, 0.7)); put(38, 44, mul(lip, 0.7))
        rect(28, 46, 36, 46, (240, 236, 226)) if spec.get("teeth") else None
    elif mouth == "frown":
        put(26, 46, mul(lip, 0.7)); put(38, 46, mul(lip, 0.7))
    elif mouth == "smirk":
        put(38, 44, mul(lip, 0.7))
    if spec.get("mustache"):
        mc = _rgb(spec["hair"])
        for y in range(40, 44):
            w = 9 - (43 - y)
            rect(32 - w, y, 32 + w, y, mc)
    if spec.get("glasses"):
        gc = _rgb(spec["glasses"])
        big = 1 if spec.get("big_glasses") else 0
        for ex, ey in eyes:
            x0, x1, y0, y1 = ex - 6 - big, ex + 5 + big, ey - 4 - big, ey + 3 + big
            rect(x0, y0, x1, y0, gc); rect(x0, y1, x1, y1, gc)
            rect(x0, y0, x0, y1, gc); rect(x1, y0, x1, y1, gc)
        rect(27 + big, 27, 37 - big, 27, gc)
    K.write_png(os.path.join(TEX_DIR, "face_%s.png" % key), [c for row in px for c in row], W, H)


# --------------------------------------------------------------------------- body
def _torso_rings(spec, h, g):
    base = [
        [0.84, 0.135, 0.095, 0.000, {"hips": 1}],
        [0.93, 0.168, 0.112, 0.000, {"hips": 1}],
        [0.985, 0.158, 0.107, 0.004, {"hips": 0.8, "spine": 0.2}],
        [1.02, 0.154, 0.104, 0.006, {"hips": 0.55, "spine": 0.45}],
        [1.13, 0.158, 0.110, 0.012, {"hips": 0.15, "spine": 0.85}],
        [1.26, 0.175, 0.118, 0.014, {"spine": 1}],
        [1.38, 0.190, 0.105, 0.004, {"spine": 1}],
        [1.45, 0.105, 0.072, -0.004, {"spine": 1}],
    ]
    b = spec.get("belly", 1.0)
    base[4][1] *= 1 + (b - 1) * 0.6
    base[4][2] *= b
    base[4][3] *= b * 2
    base[3][2] *= 1 + (b - 1) * 0.5
    base[5][2] *= 1 + (b - 1) * 0.35
    if spec.get("fem"):
        base[1][1] *= 1.08
        base[3][1] *= 0.88
        base[4][1] *= 0.9
        base[5][2] *= 1.14
        base[5][3] += 0.012
        base[6][1] *= 0.92
    return [(f * h, rx * g, rz * g, zo * g, w) for f, rx, rz, zo, w in base]


def body(spec, key):
    h = spec.get("h", 1.0)
    g = spec.get("girth", 1.0)
    fem = spec.get("fem", False)
    tr = _torso_rings(spec, h, g)
    sx = tr[6][1] + 0.015
    lx = 0.092 * g * (1.05 if fem else 1.0)
    sk = skeleton(h, sx, lx)
    m = K.MB(spec["name"])
    skin, shirt, pants, shoes = spec["skin"], spec["shirt"], spec["pants"], spec["shoes"]
    skirt = spec.get("skirt")
    belt = spec.get("belt")

    def front_z(y, x=0.0):
        """z of the torso's front surface at height y and lateral offset x."""
        def at(rx, rz, zo):
            return rz * math.sqrt(max(0.0, 1.0 - (x / rx) ** 2)) + zo
        for (y0, rx0, rz0, zo0, _), (y1, rx1, rz1, zo1, _) in zip(tr, tr[1:]):
            if y0 <= y <= y1:
                t = (y - y0) / (y1 - y0)
                return at(rx0, rz0, zo0) * (1 - t) + at(rx1, rz1, zo1) * t
        return tr[-1][2]

    # ---- torso
    def torso_col(band, i, deg):
        if band <= 1:
            return skirt or pants
        if band == 2:
            return belt or (pants if not skirt else skirt)
        for (col, half, bands, centre) in spec.get("front", []):
            hv = half(band) if callable(half) else half
            if band in bands and abs(((deg - centre) + 180) % 360 - 180) <= hv:
                return col
        return shirt
    rings = []
    for (y, rx, rz, zo, w) in tr:
        pts, angs = _ring_torso(y, rx, rz, zo, 12)
        rings.append({"pts": pts, "angs": angs, "c": Vector((0, y, zo)), "w": w})
    loft(m, rings, torso_col, cap_bottom=skirt or pants, cap_top=shirt)
    # ---- neck
    tube(m, [Vector((0, 1.43 * h, -0.004)), Vector((0, 1.5 * h, -0.002)), Vector((0, 1.56 * h, 0.0))],
         [0.05, 0.046, 0.044], [{"spine": 0.8, "head": 0.2}, {"spine": 0.3, "head": 0.7}, "head"],
         lambda b, i, d: spec.get("collar", skin) if b == 0 else skin)
    # ---- head
    hc = Vector((0, 1.62 * h, 0.0))
    head(m, spec, key, hc)
    m.group = None
    # ---- arms
    sg = math.sqrt(g)
    short = spec.get("short_sleeves", False)
    for side, s in (("L", 1), ("R", -1)):
        u_h, u_t, _ = sk["arm_u." + side]
        l_h, l_t, _ = sk["arm_l." + side]
        u_h, u_t, l_t = Vector(u_h), Vector(u_t), Vector(l_t)
        cs = [u_h + Vector((-0.02 * s, 0.02, 0)), u_h.lerp(u_t, 0.5), u_t, u_t.lerp(l_t, 0.5), l_t]
        rs = [0.058 * sg, 0.05 * sg, 0.042 * sg, 0.038 * sg, 0.031 * sg]
        ws = [{"spine": 0.35, "arm_u." + side: 0.65}, "arm_u." + side,
              {"arm_u." + side: 0.5, "arm_l." + side: 0.5}, "arm_l." + side, "arm_l." + side]
        fore = spec.get("forearm", shirt)
        tube(m, cs, rs, ws, lambda b, i, d: shirt if (b == 0 or (b == 1 and not short)) else
             (skin if short else fore), cap_end=skin)
        # mitten hand + thumb
        d = (l_t - u_t).normalized()
        ang = math.degrees(math.atan2(d.x, -d.y))
        m.group = "arm_l." + side
        m.box(tuple(l_t + d * 0.055), (0.062, 0.1, 0.032), skin, rot=(0, 0, ang), top_scale=(1.1, 1.15))
        m.box(tuple(l_t + d * 0.035 + Vector((-0.012 * s, 0, 0.026))), (0.02, 0.05, 0.022), skin,
              rot=(25, 0, ang))
        m.group = None
    # ---- legs
    bag = spec.get("baggy", 1.0)
    shin = spec.get("shin", pants)
    shorts = spec.get("shorts", False)
    for side in ("L", "R"):
        u_h, u_t, _ = sk["leg_u." + side]
        l_h, l_t, _ = sk["leg_l." + side]
        u_h, u_t, l_t = Vector(u_h), Vector(u_t), Vector(l_t)
        cs = [u_h + Vector((0, 0.0, 0)), u_h.lerp(u_t, 0.5), u_t, u_t.lerp(l_t, 0.5), l_t + Vector((0, 0.03, 0))]
        rs = [0.085 * sg * bag, 0.072 * sg * bag, 0.056 * sg * bag, 0.052 * sg * bag ** 1.6, 0.04 * bag ** 1.6]
        if skirt:
            rs = [0.07, 0.062, 0.046, 0.044, 0.034]
        ws = [{"hips": 0.45, "leg_u." + side: 0.55}, "leg_u." + side,
              {"leg_u." + side: 0.5, "leg_l." + side: 0.5}, "leg_l." + side, "leg_l." + side]
        tube(m, cs, rs, ws, lambda b, i, d: (shin if skirt else pants) if b == 0 else
             (shin if (skirt or (shorts and b >= 2)) else (pants if b < 2 else shin)))
        m.group = "leg_l." + side
        x = l_t.x
        m.box((x, 0.045, 0.03), (0.1, 0.09, 0.22), shoes, top_scale=(0.85, 0.7))
        m.box((x, 0.032, 0.125), (0.095, 0.064, 0.07), shoes, top_scale=(0.8, 0.6))
        if spec.get("socks"):
            tube(m, [Vector((x, 0.06, 0)), Vector((x, 0.13, 0))], [0.042, 0.04], ["leg_l." + side] * 2,
                 lambda b, i, d: spec["socks"])
        m.group = None
    # ---- skirt
    if skirt:
        srings = []
        for y, rx, rz in ((1.02, 0.152, 0.106), (0.9, 0.18, 0.13), (0.75, 0.2, 0.14), (0.6, 0.205, 0.145)):
            pts, angs = _ring_torso(y * h, rx * g, rz * g, 0.004, 12)
            srings.append({"pts": pts, "angs": angs, "c": Vector((0, y * h, 0)), "w": {"hips": 1}})
        loft(m, srings, lambda b, i, d: skirt)
    # ---- extras
    ctx = {"h": h, "g": g, "front_z": front_z, "hc": hc, "sx": sx, "lx": lx}
    for fn in spec.get("extras", []):
        fn(m, ctx)
    m.group = None
    paint_face(key, spec)
    return m, sk


# --------------------------------------------------------------------------- accessories
def _strip(m, ctx, y_top, y_bot, w_top, w_bot, col, x=0.0, lift=0.008):
    """A flat strap/tie following the torso's front surface."""
    # follows the curved front (chest, belly) in short segments so it never sinks into the body
    h = ctx["h"]
    n = 6
    ys = [(y_top + (y_bot - y_top) * k / n) * h for k in range(n + 1)]
    m.group = "spine"
    for k in range(n):
        yt, yb = ys[k], ys[k + 1]
        # the surface bulges between samples: sit on the outermost point of the segment
        fz = ctx["front_z"]
        zt = max(fz(yt, x), fz((yt + yb) / 2, x)) + lift
        zb = max(fz(yb, x), fz((yt + yb) / 2, x)) + lift
        wt = w_top + (w_bot - w_top) * k / n
        wb = w_top + (w_bot - w_top) * (k + 1) / n
        th = math.atan2(zt - zb, yt - yb)
        ln = math.hypot(yt - yb, zt - zb) + 0.004
        m.box((x, (yt + yb) / 2, (zt + zb) / 2), (wb, ln, 0.006), col, rot=(math.degrees(th), 0, 0),
              top_scale=(wt / wb, 1.0), skip=("nz",))


def tie(m, ctx):
    h = ctx["h"]
    _strip(m, ctx, 1.4, 1.1, 0.035, 0.06, "tie_red", lift=0.012)
    m.group = "spine"
    m.box((0, 1.42 * h, ctx["front_z"](1.42 * h) + 0.008), (0.045, 0.035, 0.02), "tie_red")


def suspenders(m, ctx):
    for x in (-0.08, 0.08):
        _strip(m, ctx, 1.42, 1.0, 0.02, 0.02, "red", x=x * ctx["g"])


def pocket_protector(m, ctx):
    h, g = ctx["h"], ctx["g"]
    y = 1.3 * h
    z = ctx["front_z"](y) + 0.006
    m.group = "spine"
    m.box((-0.075 * g, y, z), (0.05, 0.06, 0.008), "white")
    for k, c in enumerate(("blue", "red", "black")):
        m.box((-0.09 * g + k * 0.014, y + 0.04, z), (0.008, 0.04, 0.008), c)


def lanyard(m, ctx):
    h = ctx["h"]
    _strip(m, ctx, 1.44, 1.2, 0.05, 0.015, "blue")
    m.group = "spine"
    m.box((0, 1.17 * h, ctx["front_z"](1.17 * h) + 0.012), (0.05, 0.07, 0.008), "white")


def shoulder_pads(m, ctx):
    h, g = ctx["h"], ctx["g"]
    m.group = "spine"
    for s in (-1, 1):
        m.box((s * (ctx["sx"] - 0.02), 1.43 * h, 0.0), (0.12, 0.045, 0.17), "blazer", top_scale=(0.8, 0.8))
    m.box((0.06 * g, 1.36 * h, ctx["front_z"](1.36 * h) + 0.008), (0.025, 0.025, 0.01), "mustard")


def belt_pager(m, ctx):
    h, g = ctx["h"], ctx["g"]
    m.group = "hips"
    m.box((0.13 * g, 1.0 * h, ctx["front_z"](1.0 * h) - 0.01), (0.04, 0.055, 0.03), "black")


V = lambda half, bands, centre=0.0: (half, bands, centre)  # noqa: E731

CAST = {
    "dev": dict(name="Dev", h=1.0, girth=0.95, skin="skin1", hair="hair_brown", hair_style="messy",
                shirt="flannel", pants="denim", shoes="white", belt="brown", baggy=1.15, socks="white",
                front=[("tee_black", 32, {3, 4, 5, 6}, 0.0)], glasses="charcoal", stubble=True,
                eye_col=(70, 50, 30), mouth="flat", extras=[]),
    "boss": dict(name="Boss", h=1.06, girth=1.18, belly=1.38, skin="skin_ruddy", hair="hair_brown",
                 hair_style="bald_fringe", shirt="shirt_white", pants="slacks", shoes="black", belt="black",
                 mustache=True, brows="angry", mouth="frown", eye_col=(60, 80, 110), extras=[tie]),
    "linda": dict(name="Linda", h=0.97, girth=0.92, fem=True, skin="skin1", hair="hair_auburn", hair_style="perm",
                  shirt="blazer", pants="slacks", skirt="navy", shin="skin2", shoes="black",
                  front=[("shirt_white", lambda b: {4: 8, 5: 22, 6: 38}.get(b, 0), {4, 5, 6}, 0.0)],
                  glasses="mauve", lip=(190, 40, 60), eyeshadow="purple", blush=True, lashes=True,
                  brows="skeptic", mouth="smirk", eye_col=(60, 110, 70), extras=[shoulder_pads]),
    "gary": dict(name="Gary", h=1.0, girth=1.1, belly=1.15, skin="skin2", hair="hair_brown", ponytail=True,
                 beard="hair_brown", shirt="tee_black", short_sleeves=True, pants="khaki", shorts=True,
                 shin="skin2", socks="white", shoes="charcoal", belt="black", glasses="black", stubble=True,
                 eye_col=(50, 40, 30), extras=[belt_pager]),
    "priya": dict(name="Priya", h=0.93, girth=0.88, fem=True, skin="skin3", hair="hair_black", bun=True,
                  shirt="cardigan", pants="khaki", shoes="brown", belt="brown",
                  front=[("shirt_white", 24, {3, 4, 5, 6}, 0.0)], blush=True, lashes=True, brows="raised",
                  mouth="smile", teeth=True, lip=(150, 70, 70), eye_col=(40, 28, 20), extras=[lanyard]),
    "frank": dict(name="Frank", h=0.98, girth=1.04, belly=1.12, skin="skin1", hair="hair_gray",
                  hair_style="bald_fringe", beard="hair_gray", brow="hair_gray", shirt="shirt_blue",
                  short_sleeves=True, pants="brown", shoes="black", glasses="black", big_glasses=True,
                  wrinkles=True, mouth="frown", eye_col=(70, 90, 110), extras=[suspenders, pocket_protector]),
}
