"""Builds the modular office architecture (floors, walls, ceiling tiles, light panels,
patio railing, distant skyline) from data/office_layout.json -> assets/models/office.glb.

Lighting is *pre-baked into vertex colours* (fluorescent panel pools + wall AO), the way
PS1 games pre-lit their rooms. Objects named *-col get trimesh collision in Godot.
Run:  blender -b -P tools/blender/build_office.py
"""
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps1kit as K  # noqa: E402

L = K.load_json("office_layout.json")
H = L["wall_height"]
T = L["wall_thickness"]
WALLS = L["walls"]
PATIO = [16, -10.5, 23.5, -1.5]


def in_rect(x, z, r):
    return r[0] - 1e-4 <= x <= r[2] + 1e-4 and r[1] - 1e-4 <= z <= r[3] + 1e-4


def light_positions():
    pts = []
    b = L["bounds"]
    x = b[0] + 2.0
    while x < b[2]:
        z = b[1] + 2.0
        while z < b[3]:
            pts.append((x, z))
            z += 4.0
        x += 4.0
    pts.append((-17.2, 8.0))
    return pts


LIGHTS = light_positions()


def seg_dist(px, pz, s):
    ax, az, bx, bz = s
    dx, dz = bx - ax, bz - az
    l2 = dx * dx + dz * dz
    t = 0 if l2 == 0 else max(0, min(1, ((px - ax) * dx + (pz - az) * dz) / l2))
    return math.hypot(px - (ax + t * dx), pz - (az + t * dz))


def lighting(x, y, z, ao=True):
    if in_rect(x, z, PATIO) and x > 16.1:
        return 1.0
    f = 0.42
    for lx, lz in LIGHTS:
        d = math.sqrt((x - lx) ** 2 + (2.95 - y) ** 2 + (z - lz) ** 2)
        f += 0.42 * max(0.0, 1.0 - d / 4.8)
    f = min(1.0, f)
    if ao:
        dw = min(seg_dist(x, z, s) for s in WALLS)
        f *= 0.72 + 0.28 * min(1.0, max(0.0, dw - T / 2) / 0.9)
    return f


def gray(v):
    return (v, v, v)


def floor_mat_fn(idx):
    floors = L["floors"]
    def fn(cx, cz):
        r = floors[idx]
        if not in_rect(cx, cz, r["rect"]):
            return None
        for later in floors[idx + 1:]:
            if in_rect(cx, cz, later["rect"]):
                return None
        return "tex_" + r["mat"]
    return fn


def build_floor():
    mb = K.MB("Floor-col")
    for i, fl in enumerate(L["floors"]):
        x0, z0, x1, z1 = fl["rect"]
        mb.quad_grid(x0, z0, x1, z1, 0.0, 0.5,
                     lambda x, z, m: gray(lighting(x, 0.0, z)), floor_mat_fn(i), up=True, uv=0.5)
    return mb


def build_ceiling():
    mb = K.MB("Ceiling")
    for r in L["ceilings"]:
        mb.quad_grid(r[0], r[1], r[2], r[3], H, 1.0,
                     lambda x, z, m: gray(0.55 + 0.45 * lighting(x, H, z, ao=False)),
                     lambda cx, cz: "tex_ceiling", up=False, uv=1 / 1.2)
    for lx, lz in LIGHTS:  # fluorescent panels
        mb.box((lx, H - 0.025, lz), (1.2, 0.05, 0.6), "light", mat="emit_light", skip=("py",))
    # roof seen from the patio camera
    b = L["bounds"]
    mb.quad_grid(b[0] - 0.2, b[1] - 0.2, b[2] + 0.2, b[3] + 0.2, H + 0.3, 4.0,
                 lambda x, z, m: K.C("charcoal"), lambda cx, cz: "vc", up=True)
    return mb


def wall_piece(mb, a, b, y0, y1, first, last, top):
    """One subdivided slab of wall between points a and b (x,z)."""
    ax, az = a
    bx, bz = b
    dx, dz = bx - ax, bz - az
    ln = math.hypot(dx, dz)
    nx, nz = -dz / ln * T / 2, dx / ln * T / 2
    corners = {}
    for s, (px, pz) in (("a", a), ("b", b)):
        for side, sgn in (("l", 1), ("r", -1)):
            for h, y in (("lo", y0), ("hi", y1)):
                corners[(s, side, h)] = (px + sgn * nx, y, pz + sgn * nz)
    cen = ((ax + bx) / 2, (y0 + y1) / 2, (az + bz) / 2)
    def lit(p):
        return gray(0.35 + 0.65 * lighting(p[0], p[1], p[2], ao=False) * (0.82 + 0.18 * p[1] / H))
    def quad(keys):
        pts = [corners[k] for k in keys]
        # UVs: along-wall distance and height, 1 texture per 2 m
        uvs = []
        for p in pts:
            along = ((p[0] - ax) * dx + (p[2] - az) * dz) / ln + (abs(ax) + abs(az))
            uvs.append((along * 0.5, -p[1] * 0.5))
        mb.face(pts, None, "tex_wall", uvs, False, colors=[lit(p) for p in pts], outward=cen)
    quad([("a", "l", "lo"), ("b", "l", "lo"), ("b", "l", "hi"), ("a", "l", "hi")])
    quad([("a", "r", "lo"), ("b", "r", "lo"), ("b", "r", "hi"), ("a", "r", "hi")])
    if top:
        quad([("a", "l", "hi"), ("b", "l", "hi"), ("b", "r", "hi"), ("a", "r", "hi")])
    if first:
        quad([("a", "l", "lo"), ("a", "r", "lo"), ("a", "r", "hi"), ("a", "l", "hi")])
    if last:
        quad([("b", "l", "lo"), ("b", "r", "lo"), ("b", "r", "hi"), ("b", "l", "hi")])


def build_walls():
    mb = K.MB("Walls-col")
    for s in WALLS:
        ax, az, bx, bz = s
        ln = math.hypot(bx - ax, bz - az)
        ux, uz = (bx - ax) / ln, (bz - az) / ln
        # extend by half thickness so corners close
        ax, az, bx, bz = ax - ux * T / 2, az - uz * T / 2, bx + ux * T / 2, bz + uz * T / 2
        ln += T
        n = max(1, int(math.ceil(ln / 1.5)))
        for i in range(n):
            pa = (ax + (bx - ax) * i / n, az + (bz - az) * i / n)
            pb = (ax + (bx - ax) * (i + 1) / n, az + (bz - az) * (i + 1) / n)
            for (y0, y1, top) in ((0.0, 1.2, False), (1.2, H, True)):
                wall_piece(mb, pa, pb, y0, y1, i == 0, i == n - 1, top)
        # baseboard strip on both faces
        cx, cz = (ax + bx) / 2, (az + bz) / 2
        ang = math.degrees(math.atan2(bx - ax, bz - az))
        mb.box((cx, 0.06, cz), (T + 0.03, 0.12, ln), "baseboard", rot=(0, ang, 0), skip=("ny",))
    return mb


def build_railings():
    mb = K.MB("Railing-col")
    for ax, az, bx, bz in L["railings"]:
        ln = math.hypot(bx - ax, bz - az)
        ang = math.degrees(math.atan2(bx - ax, bz - az))
        cx, cz = (ax + bx) / 2, (az + bz) / 2
        mb.box((cx, 1.05, cz), (0.08, 0.06, ln), "rail", rot=(0, ang, 0))
        mb.box((cx, 0.5, cz), (0.04, 0.04, ln), "rail", rot=(0, ang, 0))
        n = int(ln)
        for i in range(n + 1):
            t = i / max(1, n)
            mb.box((ax + (bx - ax) * t, 0.5, az + (bz - az) * t), (0.05, 1.0, 0.05), "metal_dark",
                   skip=("ny", "py"))
    # patio parapet edge so the floor doesn't look paper thin
    mb.box((19.5, -0.15, -6.0), (7.2, 0.3, 8.2), "concrete", skip=("py",))
    return mb


def build_skyline():
    """Distant city blocks that fade into the fog behind the smoking patio."""
    import random
    r = random.Random(96)
    mb = K.MB("Skyline")
    for i in range(14):
        x = 34 + r.uniform(0, 26)
        z = -30 + i * 4.5 + r.uniform(-1, 1)
        h = r.uniform(6, 26)
        mb.box((x, h / 2 - 12, z), (r.uniform(3, 7), h, r.uniform(3, 5)),
               r.choice(["navy", "metal_dark", "charcoal"]), skip=("ny",))
        for k in range(5):  # a few lit windows
            mb.box((x - 1.6 - 0.01 * k, r.uniform(-8, h - 13), z + r.uniform(-1.2, 1.2)),
                   (0.05, 0.4, 0.5), "mustard", mat="emit_light", skip=("ny",))
    return mb


if __name__ == "__main__":
    K.reset()
    for mb in (build_floor(), build_walls(), build_ceiling(), build_railings(), build_skyline()):
        print(mb.name, mb.tri_count(), "tris")
        mb.build(palette_snap=False)
    K.export_glb("office.glb")
