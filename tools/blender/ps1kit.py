"""Shared helpers for the SEGFAULT '96 Blender build scripts.

All geometry is authored in *Godot* coordinates (X right, Y up, Z towards the
viewer, models face +Z) and converted to Blender's Z-up space when the mesh is
created, so the layout JSON and the game code use one coordinate system.
"""
import bpy, os, sys, math, json, struct, zlib, random
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import palette as PAL  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
MODELS = os.path.join(ROOT, "assets", "models")
TEXTURES = os.path.join(ROOT, "assets", "textures")
DATA = os.path.join(ROOT, "data")

TRI_BUDGET = {"prop": 200, "character": 1500}
_report = []


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24


def load_json(name):
    with open(os.path.join(DATA, name), "r", encoding="utf-8") as f:
        return json.load(f)


def C(c):
    """Colour spec -> sRGB float triple. Accepts a palette name or a tuple."""
    if isinstance(c, str):
        return PAL.get(c)
    return tuple(c[:3])


def g2b(p):
    """Godot (x, y, z) -> Blender (x, -z, y)."""
    return (p[0], -p[2], p[1])


def rot_y(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Y")


def rot_xyz(r):
    return (Matrix.Rotation(math.radians(r[1]), 4, "Y") @ Matrix.Rotation(math.radians(r[0]), 4, "X")
            @ Matrix.Rotation(math.radians(r[2]), 4, "Z"))


class MB:
    """A tiny mesh builder. Faces carry per-corner colour, UV, material and bone group."""

    def __init__(self, name):
        self.name = name
        self.verts, self.groups, self.faces = [], [], []
        self.mats = []
        self.group = None          # current vertex group (bone) for new geometry
        self.xf = Matrix.Identity(4)  # transform applied to new geometry (Godot space)

    # -- low level ---------------------------------------------------------
    def _mat(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def _v(self, p, group=None):
        p = self.xf @ Vector(p)
        self.verts.append((p.x, p.y, p.z))
        self.groups.append(self.group if group is None else group)
        return len(self.verts) - 1

    def face(self, pts, color, mat="vc", uvs=None, smooth=False, colors=None, outward=None, groups=None):
        """Add a polygon. If `outward` (a point inside the solid) is given, the
        winding is fixed so the normal points away from it. `groups` optionally gives a
        per-corner bone binding: a bone name or a {bone: weight} dict (smooth skinning)."""
        pts = [Vector(p) for p in pts]
        if outward is not None:
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            cen = sum(pts, Vector()) / len(pts)
            if n.dot(cen - Vector(outward)) < 0:
                pts = pts[::-1]
                if uvs:
                    uvs = uvs[::-1]
                if colors:
                    colors = colors[::-1]
                if groups:
                    groups = groups[::-1]
        idx = [self._v(p, groups[k] if groups else None) for k, p in enumerate(pts)]
        if mat.startswith("tex_") and not colors:
            color = "white"  # texture carries the colour; palette name is only an authoring hint
        cols = [C(c) for c in colors] if colors else [C(color)] * len(pts)
        if uvs is None:
            uvs = [(0.0, 0.0)] * len(pts)
        self.faces.append((idx, cols, list(uvs), self._mat(mat), smooth))
        return idx

    # -- primitives ----------------------------------------------------------
    def box(self, center, size, color, mat="vc", rot=(0, 0, 0), uv=None, skip=(), top_scale=(1.0, 1.0),
            colors=None, smooth=False, uv_rect=None):
        """Axis box (Godot space). top_scale tapers the +Y face. colors: dict face->color
        for faces named px nx py ny pz nz. uv: tiles per metre for planar UVs."""
        cx, cy, cz = center
        sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
        tx, tz = top_scale
        m = Matrix.Translation(Vector(center)) @ rot_xyz(rot)
        loc = {}
        for ix in (-1, 1):
            for iy in (-1, 1):
                for iz in (-1, 1):
                    k = (tx if iy > 0 else 1.0, tz if iy > 0 else 1.0)
                    loc[(ix, iy, iz)] = m @ Vector((ix * sx * k[0], iy * sy, iz * sz * k[1]))
        cen = m @ Vector((0, 0, 0))
        faces = {
            "px": [(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)],
            "nx": [(-1, -1, 1), (-1, 1, 1), (-1, 1, -1), (-1, -1, -1)],
            "py": [(-1, 1, -1), (-1, 1, 1), (1, 1, 1), (1, 1, -1)],
            "ny": [(-1, -1, 1), (-1, -1, -1), (1, -1, -1), (1, -1, 1)],
            "pz": [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)],
            "nz": [(1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)],
        }
        for fname, corners in faces.items():
            if fname in skip:
                continue
            pts = [loc[c] for c in corners]
            fuv = None
            if uv:
                fuv = planar_uv(pts, fname, uv)
            if uv_rect:
                # stretch each face over a sub-rectangle of a texture atlas (u0, v0, u1, v1)
                raw = planar_uv(pts, fname, 1.0)
                us, vs = [p[0] for p in raw], [p[1] for p in raw]
                du, dv = (max(us) - min(us)) or 1.0, (max(vs) - min(vs)) or 1.0
                fuv = [(uv_rect[0] + (p[0] - min(us)) / du * (uv_rect[2] - uv_rect[0]),
                        uv_rect[1] + (p[1] - min(vs)) / dv * (uv_rect[3] - uv_rect[1])) for p in raw]
            col = colors.get(fname, color) if colors else color
            self.face([tuple(p) for p in pts], col, mat, fuv, smooth, outward=cen)

    def cyl(self, base, radius, height, color, seg=8, mat="vc", caps=(True, True), rot=(0, 0, 0),
            r_top=None, smooth=True, cap_color=None):
        """Vertical cylinder/cone from `base` upwards (then rotated by rot)."""
        r_top = radius if r_top is None else r_top
        m = Matrix.Translation(Vector(base)) @ rot_xyz(rot)
        bot = [m @ Vector((math.cos(a) * radius, 0, math.sin(a) * radius)) for a in _ring(seg)]
        top = [m @ Vector((math.cos(a) * r_top, height, math.sin(a) * r_top)) for a in _ring(seg)]
        cen = m @ Vector((0, height / 2, 0))
        for i in range(seg):
            j = (i + 1) % seg
            u0, u1 = i / seg, (i + 1) / seg
            self.face([bot[i], bot[j], top[j], top[i]], color, mat,
                      [(u0, 0), (u1, 0), (u1, 1), (u0, 1)], smooth, outward=cen)
        cc = cap_color or color
        if caps[0]:
            self.face(bot, cc, mat, None, False, outward=m @ Vector((0, height, 0)))
        if caps[1]:
            self.face(top, cc, mat, None, False, outward=m @ Vector((0, 0, 0)))

    def sphere(self, center, radii, color, seg=8, rings=5, mat="vc", smooth=True, colors_fn=None):
        """Low-poly ellipsoid. colors_fn(normal)->colour lets you paint regions (hair, face)."""
        cx, cy, cz = center
        rx, ry, rz = radii
        rows = []
        for r in range(rings + 1):
            phi = math.pi * r / rings
            row = []
            for s in range(seg):
                th = 2 * math.pi * s / seg
                n = Vector((math.sin(phi) * math.sin(th), math.cos(phi), math.sin(phi) * math.cos(th)))
                row.append(n)
            rows.append(row)
        cen = Vector(center)
        for r in range(rings):
            for s in range(seg):
                t = (s + 1) % seg
                ns = [rows[r][s], rows[r][t], rows[r + 1][t], rows[r + 1][s]]
                pts = [Vector((cx + n.x * rx, cy + n.y * ry, cz + n.z * rz)) for n in ns]
                if r == 0:
                    pts, ns = [pts[0], pts[2], pts[3]], [ns[0], ns[2], ns[3]]
                elif r == rings - 1:
                    pts, ns = [pts[0], pts[1], pts[2]], [ns[0], ns[1], ns[2]]
                avg = sum(ns, Vector()).normalized()
                col = colors_fn(avg) if colors_fn else color
                if col is None:
                    continue  # colors_fn may cut faces away (e.g. the face opening in a hairdo)
                self.face(pts, col, mat, None, smooth, outward=cen)

    def quad_grid(self, x0, z0, x1, z1, y, step, color_fn, mat_fn, up=True, uv=1.0):
        """Horizontal subdivided plane (floors/ceilings). color_fn(x,z)->rgb, mat_fn(cx,cz)->mat."""
        nx = max(1, int(round((x1 - x0) / step)))
        nz = max(1, int(round((z1 - z0) / step)))
        dx, dz = (x1 - x0) / nx, (z1 - z0) / nz
        for i in range(nx):
            for k in range(nz):
                a, b = x0 + i * dx, x0 + (i + 1) * dx
                c, d = z0 + k * dz, z0 + (k + 1) * dz
                mat = mat_fn((a + b) / 2, (c + d) / 2)
                if mat is None:
                    continue
                pts = [(a, y, c), (a, y, d), (b, y, d), (b, y, c)]
                if not up:
                    pts = pts[::-1]
                uvs = [(p[0] * uv, p[2] * uv) for p in pts]
                cols = [color_fn(p[0], p[2], mat) for p in pts]
                self.face(pts, None, mat, uvs, False, colors=cols)

    # -- output ----------------------------------------------------------------
    def tri_count(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def build(self, palette_snap=True, quantize=True, merge=False):
        me = bpy.data.meshes.new(self.name)
        bverts = [g2b(v) for v in self.verts]
        me.from_pydata(bverts, [], [f[0] for f in self.faces])
        me.update()
        col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        me.color_attributes.active_color = col
        uvl = me.uv_layers.new(name="UVMap")
        for m in self.mats:
            me.materials.append(get_material(m))
        li = 0
        for pi, (idx, cols, uvs, mi, smooth) in enumerate(self.faces):
            poly = me.polygons[pi]
            poly.material_index = mi
            poly.use_smooth = smooth
            for k in range(len(idx)):
                c = cols[k]
                col.data[poly.loop_start + k].color_srgb = (c[0], c[1], c[2], 1.0)
                uvl.data[poly.loop_start + k].uv = (uvs[k][0], 1.0 - uvs[k][1])
        obj = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(obj)
        if any(g for g in self.groups):
            names = set()
            for g in self.groups:
                if isinstance(g, dict):
                    names |= set(g)
                elif g:
                    names.add(g)
            vgs = {n: obj.vertex_groups.new(name=n) for n in sorted(names)}
            for vi, g in enumerate(self.groups):
                if isinstance(g, dict):
                    tot = sum(g.values()) or 1.0
                    for n, w in g.items():
                        if w > 0:
                            vgs[n].add([vi], w / tot, "REPLACE")
                elif g:
                    vgs[g].add([vi], 1.0, "REPLACE")
        if merge:
            # weld coincident corners so smooth faces share normals (corner colours/UVs survive)
            import bmesh
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bm.to_mesh(me)
            bm.free()
        if quantize:
            PAL.apply(obj, snap=palette_snap)
        return obj


def _ring(seg):
    return [2 * math.pi * i / seg for i in range(seg)]


def planar_uv(pts, fname, scale):
    out = []
    for p in pts:
        if fname in ("px", "nx"):
            out.append((p.z * scale, -p.y * scale))
        elif fname in ("py", "ny"):
            out.append((p.x * scale, p.z * scale))
        else:
            out.append((p.x * scale, -p.y * scale))
    return out


_mat_cache = {}


def get_material(name):
    """Materials carry only a name; Godot maps names to PS1 shader materials:
    vc = vertex colour only, tex_<name> = assets/textures/<name>.png,
    emit_* = self-lit, screen = CRT screen surface."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.diffuse_color = (1, 1, 1, 1)
    return m


def check_budget(obj_or_mb, kind, name):
    tris = obj_or_mb.tri_count() if isinstance(obj_or_mb, MB) else count_tris(obj_or_mb)
    limit = TRI_BUDGET.get(kind)
    status = "OK" if (limit is None or tris <= limit) else "OVER BUDGET"
    _report.append((name, kind, tris, limit, status))
    print(f"[budget] {name:18s} {kind:9s} {tris:5d} tris (limit {limit}) {status}")
    return tris


def count_tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def export_glb(filename, animations=False):
    os.makedirs(MODELS, exist_ok=True)
    path = os.path.join(MODELS, filename)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", export_image_format="NONE",
        export_vertex_color="ACTIVE", export_apply=True, export_yup=True,
        export_animations=animations, export_animation_mode="ACTIONS",
        export_materials="EXPORT")
    print("exported", path)
    return path


def write_png(path, pixels, w, h):
    """pixels: list of (r,g,b) 0..255 rows top-to-bottom. 15-bit quantised on write."""
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            r, g, b = PAL.quantize15(pixels[y * w + x])
            raw += bytes((r, g, b))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def print_report():
    print("\n==== Triangle budget report ====")
    over = 0
    for name, kind, tris, limit, status in _report:
        print(f"  {name:18s} {kind:9s} {tris:5d} / {limit}  {status}")
        if status != "OK":
            over += 1
    print(f"  {len(_report)} assets, {over} over budget\n")
    return over
