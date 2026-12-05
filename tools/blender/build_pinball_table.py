"""Builds and renders the CORPORATE LADDER pinball table (original design) for the CRT desktop.

Reads data/pinball_table.json - the same layout the game's physics uses - models the table in
low-poly 3D (rails, lane guides, slingshots, coffee-mug pop bumpers, B-U-G-S drop targets, the
Coffee Break saucer, the Elevator ramp, the plunger) over a painted playfield with dark insert
lights and labels, and renders it top-down at exactly 280x372 (1 table unit = 1 pixel), no
anti-aliasing, quantized to 15-bit colour:

    assets/textures/pinball_table.png   the playfield (ramp hidden)
    assets/textures/pinball_ramp.png    the ramp alone, transparent (drawn over the ball)

Run:  blender -b --factory-startup -P tools/blender/build_pinball_table.py
"""
import os, sys, json, math
import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
T = json.load(open(os.path.join(ROOT, "data", "pinball_table.json")))
W, H = T["size"]
U = 0.01                      # one table unit (pixel) in metres
OUT = os.path.join(ROOT, "assets", "textures")


def P(x, y, z=0.0):
    """Table coordinates (x right, y down, z up in units) -> Blender."""
    return (x * U, -y * U, z * U)


# ----------------------------------------------------------------- scene
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    sc.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "BLENDER_EEVEE_NEXT"
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.resolution_percentage = 100
    sc.render.filter_size = 0.0
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.35, 0.35, 0.4, 1)
    bg.inputs["Strength"].default_value = 0.6
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = H * U
    cam.location = (W * U / 2, -H * U / 2, 5.0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for rot, energy in (((math.radians(28), math.radians(-18), 0), 3.2), ((math.radians(-35), math.radians(25), 0), 1.0)):
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = energy
        sun.rotation_euler = rot
        sc.collection.objects.link(sun)
    return sc


MATS = {}


def mat(name, rgb, emit=0.0, alpha=1.0, metal=0.0, rough=0.5):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*rgb, 1)
        b.inputs["Emission Strength"].default_value = emit
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = "BLENDED"
        elif hasattr(m, "blend_method"):
            m.blend_method = "BLEND"
    MATS[name] = m
    return m


def link(ob, coll=None):
    (coll or bpy.context.scene.collection).objects.link(ob)
    return ob


def mesh_obj(name, verts, faces, m, coll=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(m)
    return link(ob, coll)


def box(name, cx, cy, z0, sx, sy, sz, m, angle=0.0, coll=None):
    """Axis box sx*sy*sz (table units) centred at cx,cy, standing on z0, rotated `angle` rad."""
    c, s = math.cos(angle), math.sin(angle)
    vs = []
    for dz in (z0, z0 + sz):
        for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            x, y = dx * sx / 2, dy * sy / 2
            vs.append(P(cx + x * c - y * s, cy + x * s + y * c, dz))
    fs = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return mesh_obj(name, vs, fs, m, coll)


def rail(name, a, b, width, height, m, z0=0.0, coll=None):
    ax, ay = a
    bx, by = b
    L = math.hypot(bx - ax, by - ay)
    return box(name, (ax + bx) / 2, (ay + by) / 2, z0, L + width, width, height, m, math.atan2(by - ay, bx - ax), coll)


def cyl(name, cx, cy, z0, r, h, m, seg=12, coll=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=r * U, depth=h * U, location=P(cx, cy, z0 + h / 2))
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(m)
    if coll:
        bpy.context.scene.collection.objects.unlink(ob)
        coll.objects.link(ob)
    return ob


def text(s, x, y, size, m, z=0.4, align="CENTER", rot=0.0, coll=None):
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = s
    cu.size = size * U
    cu.align_x = align
    cu.align_y = "CENTER"
    ob = bpy.data.objects.new("txt_" + s[:8], cu)
    ob.location = P(x, y, z)
    ob.rotation_euler = (0, 0, rot)
    ob.data.materials.append(m)
    return link(ob, coll)


# ----------------------------------------------------------------- painted playfield
def paint_playfield():
    img = np.zeros((H, W, 4), np.float32)
    yy, xx = np.mgrid[0:H, 0:W]
    top = np.array([0.10, 0.06, 0.22])
    bot = np.array([0.03, 0.10, 0.20])
    t = (yy / H)[..., None]
    img[..., :3] = top * (1 - t) + bot * t
    rng = np.random.default_rng(1996)
    speck = rng.random((H, W)) < 0.025                       # office-carpet speckle
    cols = np.array([[0.5, 0.2, 0.6], [0.1, 0.5, 0.6], [0.6, 0.5, 0.1]])
    img[speck, :3] = cols[rng.integers(0, 3, speck.sum())] * 0.55
    img[..., 3] = 1.0

    def disc(cx, cy, r, rgb, ring=None):
        d = np.hypot(xx - cx, yy - cy)
        img[d <= r, :3] = rgb
        if ring:
            img[(d > r) & (d <= r + 1.2), :3] = ring

    def arrow(cx, cy, w, h, rgb):   # points up
        for row in range(h):
            half = int(w / 2 * (1 - row / h)) if row < h * 0.6 else int(w * 0.18)
            ys = int(cy + h / 2 - row)
            img[ys, int(cx - half):int(cx + half + 1), :3] = rgb

    # the ladder: seven rank inserts up the middle, on a gold rail
    rl = T["rank_lights"]
    img[int(rl["y0"] + rl["dy"] * 6) - 6:int(rl["y0"]) + 6, int(rl["x"]) - 1:int(rl["x"]) + 2, :3] = [0.35, 0.28, 0.05]
    for i in range(len(T["ranks"])):
        disc(rl["x"], rl["y0"] + rl["dy"] * i, 4.2, [0.22, 0.17, 0.05], ring=[0.7, 0.6, 0.2])
    # elevator floor arrows leading to the ramp
    for x, y in T["floor_lights"]:
        arrow(x, y, 9, 9, [0.05, 0.25, 0.32])
    # top-lane inserts
    for ln in T["lanes"]:
        disc((ln["x0"] + ln["x1"]) / 2, ln["y"] + 14, 4, [0.3, 0.08, 0.08], ring=[0.8, 0.3, 0.3])
    # inlane arrows
    for x in (40, 216):
        arrow(x, 270, 8, 10, [0.08, 0.3, 0.12])
    # bumper pads, saucer ring
    for b in T["bumpers"]:
        disc(b["pos"][0], b["pos"][1], b["r"] + 5, [0.16, 0.1, 0.3])
    s = T["saucer"]
    disc(s["pos"][0], s["pos"][1], s["r"] + 6, [0.3, 0.18, 0.08])
    # plunger lane
    img[:, 247:272, :3] *= 0.7
    # 15-bit
    img[..., :3] = np.round(img[..., :3] * 31) / 31
    im = bpy.data.images.new("playfield", W, H, alpha=True)
    im.pixels = img[::-1].ravel()
    return im


# ----------------------------------------------------------------- the table
def build(sc):
    base = bpy.data.collections.new("base")
    sc.collection.children.link(base)
    ramp_c = bpy.data.collections.new("ramp")
    sc.collection.children.link(ramp_c)
    # playfield plane with the painted art (emissive so it reads evenly from straight above)
    im = paint_playfield()
    m = bpy.data.materials.new("playfield")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = im
    tx.interpolation = "Closest"
    nt.links.new(tx.outputs["Color"], em.inputs["Color"])
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    me = bpy.data.meshes.new("pf")
    me.from_pydata([P(0, 0), P(W, 0), P(W, H), P(0, H)], [], [(3, 2, 1, 0)])
    me.uv_layers.new()
    uv = me.uv_layers[0].data
    for i, (u, v) in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv[i].uv = (u, v)
    pf = bpy.data.objects.new("playfield", me)
    pf.data.materials.append(m)
    base.objects.link(pf)

    chrome = mat("chrome", (0.75, 0.76, 0.8), metal=0.8, rough=0.3)
    white = mat("plastic_white", (0.9, 0.9, 0.88), rough=0.4)
    dark = mat("apron", (0.12, 0.12, 0.16))
    red = mat("sling_red", (0.75, 0.08, 0.06))
    rubber = mat("rubber", (0.95, 0.95, 0.95), rough=0.9)
    yellow = mat("target_yellow", (0.95, 0.78, 0.1))
    ink = mat("ink", (0.05, 0.05, 0.08))
    gold = mat("label_gold", (1.0, 0.82, 0.25), emit=0.6)
    cyan = mat("label_cyan", (0.4, 0.9, 1.0), emit=0.6)
    pink = mat("label_pink", (1.0, 0.45, 0.6), emit=0.6)

    kinds = {"rail": (chrome, 2.6, 8), "guide": (white, 2.4, 6), "apron": (dark, 4.0, 5), "ramp_guide": (chrome, 2.0, 9)}
    for i, wall in enumerate(T["walls"]):
        mm, w, h = kinds.get(wall["kind"], (chrome, 2.4, 6))
        pts = wall["pts"]
        for k in range(len(pts) - 1):
            rail("wall%d_%d" % (i, k), pts[k], pts[k + 1], w, h, mm, coll=base)
    for g in T["gates"]:
        rail("gate", g["a"], g["b"], 1.4, 4, chrome, coll=base)
    for i, p in enumerate(T["posts"]):
        rail("post%d" % i, (p[0], p[1]), (p[2], p[3]), 3.0, 7, white, coll=base)
    # slingshots: red plastic wedge + white rubber on the kicking edge
    for i, s in enumerate(T["slings"]):
        (ax, ay), (bx, by), (cx, cy) = s["pts"]
        vs = [P(ax, ay, 0), P(bx, by, 0), P(cx, cy, 0), P(ax, ay, 7), P(bx, by, 7), P(cx, cy, 7)]
        fs = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
        mesh_obj("sling%d" % i, vs, fs, red, base)
        e0, e1 = s["kick_edge"]
        rail("sling_rubber%d" % i, s["pts"][e0], s["pts"][e1], 2.2, 8, rubber, coll=base)
    # pop bumpers: coffee mugs (white mug, coloured band, handle, coffee inside)
    bands = [(0.85, 0.15, 0.15), (0.15, 0.45, 0.85), (0.15, 0.6, 0.25)]
    for i, b in enumerate(T["bumpers"]):
        x, y = b["pos"]
        r = b["r"]
        cyl("mug%d" % i, x, y, 0, r, 11, white, 16, base)
        cyl("band%d" % i, x, y, 4, r + 0.6, 3, mat("band%d" % i, bands[i % 3]), 16, base)
        cyl("coffee%d" % i, x, y, 0, r - 2.2, 11.6, mat("coffee", (0.28, 0.16, 0.08)), 16, base)
        bpy.ops.mesh.primitive_torus_add(major_radius=4 * U, minor_radius=1.4 * U, location=P(x + r + 2, y, 6),
                                         rotation=(math.radians(90), 0, 0))
        hd = bpy.context.active_object
        hd.data.materials.append(white)
        bpy.context.scene.collection.objects.unlink(hd)
        base.objects.link(hd)
    # B-U-G-S drop targets
    for i, tg in enumerate(T["targets"]):
        x, y = tg["pos"]
        sx, sy = tg["size"]
        box("target%d" % i, x, y, 0, sx, sy, 8, yellow, coll=base)
        text(tg["label"], x, y, 7, ink, z=8.4, rot=math.radians(90), coll=base)
    # Coffee Break saucer
    s = T["saucer"]
    cyl("saucer", s["pos"][0], s["pos"][1], 0.1, s["r"], 0.5, mat("hole", (0.02, 0.02, 0.02)), 16, base)
    bpy.ops.mesh.primitive_torus_add(major_radius=(s["r"] + 1.2) * U, minor_radius=1.2 * U, location=P(s["pos"][0], s["pos"][1], 1.2))
    ring = bpy.context.active_object
    ring.data.materials.append(chrome)
    bpy.context.scene.collection.objects.unlink(ring)
    base.objects.link(ring)
    # plunger
    px, py = T["plunger"]["pos"]
    box("plunger", px, py + 12, 0, 6, 18, 6, chrome, coll=base)
    box("plunger_tip", px, py + 4, 0, 10, 3, 7, red, coll=base)
    # labels
    text("CORPORATE LADDER", 128, 193, 11, gold, coll=base)
    for i, rk in enumerate(T["ranks"]):
        rl = T["rank_lights"]
        text(rk, rl["x"] + 8, rl["y0"] + rl["dy"] * i, 7.5, cyan, align="LEFT", coll=base)
    for ln in T["lanes"]:
        text(ln["label"], (ln["x0"] + ln["x1"]) / 2, ln["y"] + 26, 8, pink, coll=base)
    text("COFFEE", s["pos"][0] + 2, s["pos"][1] + 15, 7.5, gold, coll=base)
    text("BREAK", s["pos"][0] + 2, s["pos"][1] + 23, 7.5, gold, coll=base)
    text("SEGFAULT '96", 128, 366, 8, gold, coll=base)
    # the Elevator ramp: a raised translucent strip along its path, with chrome edges
    path = T["ramp"]["path"]
    half = 8.0
    left, right = [], []
    for k, (x, y) in enumerate(path):
        a = path[max(0, k - 1)]
        b = path[min(len(path) - 1, k + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / L, dx / L
        left.append((x + nx * half, y + ny * half))
        right.append((x - nx * half, y - ny * half))
    z = 14.0
    vs = [P(x, y, z) for x, y in left] + [P(x, y, z) for x, y in right]
    n = len(path)
    fs = [(k, k + 1, n + k + 1, n + k) for k in range(n - 1)]
    mesh_obj("ramp", vs, fs, mat("ramp_plastic", (0.35, 0.8, 0.95), emit=0.25, alpha=0.55), ramp_c)
    for side in (left, right):
        for k in range(n - 1):
            rail("ramp_rail", side[k], side[k + 1], 1.6, 3, chrome, z0=z, coll=ramp_c)
    rx, ry = (T["ramp"]["mouth"][0] + T["ramp"]["mouth"][2]) / 2, (T["ramp"]["mouth"][1] + T["ramp"]["mouth"][3]) / 2
    text("ELEVATOR", rx - 2, ry + 26, 7, cyan, z=0.4, coll=base)
    return base, ramp_c


def render(path, transparent):
    sc = bpy.context.scene
    sc.render.film_transparent = transparent
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    px = np.array(img.pixels[:])
    rgb = px.reshape(-1, 4)
    # 15-bit colour with a 4x4 ordered dither (no hard gradient bands), like the in-game post pass
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.47
    th = np.tile(bayer, (H // 4 + 1, W // 4 + 1))[:H, :W].reshape(-1, 1)
    rgb[:, :3] = np.clip(np.floor(rgb[:, :3] * 31 + 0.5 + th * 0.9), 0, 31) / 31
    rgb[:, 3] = np.where(rgb[:, 3] > 0.35, 1.0, 0.0)    # crisp edges, no fringe
    img.pixels = rgb.ravel()
    img.save()
    print("wrote", os.path.relpath(path, ROOT))


if __name__ == "__main__":
    sc = reset()
    base, ramp_c = build(sc)
    os.makedirs(OUT, exist_ok=True)
    # 1) the playfield without the ramp, 2) the ramp alone over transparency
    ramp_c.hide_render = True
    render(os.path.join(OUT, "pinball_table.png"), False)
    ramp_c.hide_render = False
    base.hide_render = True
    render(os.path.join(OUT, "pinball_ramp.png"), True)
