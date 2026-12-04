"""Builds every office prop as its own GLB in assets/models (vertex coloured, < 200 tris).
Props face +Z (Godot space), origin at floor/base centre unless noted.
Run:  blender -b -P tools/blender/build_props.py            (all props)
      blender -b -P tools/blender/build_props.py -- desk crt (only these)
"""
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps1kit as K  # noqa: E402

PROPS = {}


def prop(fn):
    PROPS[fn.__name__] = fn
    return fn


def _panel(w):
    m = K.MB("panel")
    m.box((0, 0.69, 0), (w - 0.1, 1.34, 0.07), "fabric", mat="tex_fabric", uv=1.0, skip=("py", "ny"))
    m.box((0, 1.385, 0), (w, 0.05, 0.09), "light_gray")
    for sx in (-1, 1):
        m.box((sx * (w / 2 - 0.03), 0.69, 0), (0.06, 1.38, 0.09), "gray", skip=("py",))
    m.box((0, 0.01, 0), (w, 0.02, 0.3), "metal_dark", skip=("ny",))
    return m


@prop
def panel_long():
    return _panel(3.0)


@prop
def panel_short():
    return _panel(2.0)


@prop
def desk():
    m = K.MB("desk")
    m.box((0, 0.73, 0), (2.0, 0.04, 0.72), "wood", mat="tex_wood", uv=1.5)
    for sx in (-1, 1):
        m.box((sx * 0.97, 0.355, 0), (0.04, 0.71, 0.68), "laminate", skip=("ny",))
    m.box((0, 0.45, -0.33), (1.9, 0.5, 0.025), "laminate", skip=("ny",))
    m.box((0.62, 0.39, 0.02), (0.5, 0.6, 0.62), "beige_dark", skip=("ny",),
          colors={"pz": "laminate"})
    for k in range(3):
        m.box((0.62, 0.18 + k * 0.2, 0.335), (0.3, 0.025, 0.02), "metal_dark", skip=("ny", "nz"))
    return m


@prop
def crt_monitor():
    m = K.MB("crt_monitor")
    m.box((0, 0.015, 0.0), (0.26, 0.03, 0.24), "beige_dark")
    m.box((0, 0.06, 0.0), (0.1, 0.06, 0.1), "beige_dark", skip=("ny", "py"))
    m.box((0, 0.27, 0.13), (0.44, 0.38, 0.1), "beige", skip=("pz",))
    m.box((0, 0.26, -0.04), (0.36, 0.32, 0.26), "beige", top_scale=(0.9, 1.0), skip=("pz",))
    m.box((0, 0.24, -0.22), (0.22, 0.2, 0.12), "beige_dark", skip=("pz",))
    # bezel (front frame) around the screen
    z = 0.18
    m.face([(-0.22, 0.08, z), (0.22, 0.08, z), (0.22, 0.12, z), (-0.22, 0.12, z)], "beige")
    m.face([(-0.22, 0.42, z), (0.22, 0.42, z), (0.22, 0.46, z), (-0.22, 0.46, z)], "beige")
    m.face([(-0.22, 0.12, z), (-0.17, 0.12, z), (-0.17, 0.42, z), (-0.22, 0.42, z)], "beige")
    m.face([(0.17, 0.12, z), (0.22, 0.12, z), (0.22, 0.42, z), (0.17, 0.42, z)], "beige")
    # screen surface: UV 0..1, Godot puts the desktop SubViewport here
    zs = 0.172
    m.face([(-0.17, 0.12, zs), (0.17, 0.12, zs), (0.17, 0.42, zs), (-0.17, 0.42, zs)], "screen",
           mat="screen", uvs=[(0, 1), (1, 1), (1, 0), (0, 0)])
    m.box((0.15, 0.095, 0.185), (0.02, 0.012, 0.01), "led_green", mat="emit_light", skip=("nz",))
    return m


@prop
def pc_tower():
    m = K.MB("pc_tower")
    m.box((0, 0.22, 0), (0.2, 0.44, 0.44), "beige", skip=("ny",))
    m.box((0, 0.36, 0.222), (0.15, 0.04, 0.01), "beige_dark", skip=("nz",))
    m.box((0, 0.27, 0.222), (0.12, 0.012, 0.01), "black", skip=("nz",))
    m.box((-0.04, 0.12, 0.222), (0.03, 0.03, 0.012), "gray", skip=("nz",))
    m.box((0.05, 0.12, 0.222), (0.012, 0.012, 0.012), "led_green", mat="emit_light", skip=("nz",))
    m.box((0, 0.44, 0), (0.18, 0.006, 0.3), "beige_dark", skip=("ny",))
    return m


@prop
def keyboard():
    m = K.MB("keyboard")
    m.box((0, 0.015, 0), (0.46, 0.03, 0.17), "beige", rot=(4, 0, 0), skip=("ny",))
    for r in range(3):
        m.box((-0.03, 0.035, -0.045 + r * 0.04), (0.36, 0.012, 0.03), "putty", skip=("ny",))
    m.box((0.19, 0.035, 0.02), (0.06, 0.012, 0.07), "putty", skip=("ny",))
    m.box((0.33, 0.012, 0.03), (0.06, 0.024, 0.1), "beige", top_scale=(0.8, 0.8), skip=("ny",))
    m.box((0.33, 0.006, 0.03), (0.13, 0.002, 0.17), "teal", skip=("ny",))  # mouse pad
    return m


@prop
def office_chair():
    m = K.MB("office_chair")
    for i in range(5):
        a = i * 72
        m.box((0, 0.05, 0), (0.05, 0.04, 0.6), "black", rot=(0, a, 0), skip=("ny",))
    m.cyl((0, 0.07, 0), 0.025, 0.36, "metal", seg=6, caps=(False, False))
    m.box((0, 0.47, 0.02), (0.48, 0.08, 0.46), "chair", top_scale=(0.95, 0.95))
    m.box((0, 0.78, -0.22), (0.44, 0.5, 0.06), "chair", rot=(-8, 0, 0), top_scale=(0.9, 1.0))
    m.box((0, 0.56, -0.2), (0.06, 0.2, 0.04), "black", skip=("py", "ny"))
    for sx in (-1, 1):
        m.box((sx * 0.25, 0.62, 0.02), (0.05, 0.03, 0.3), "black")
        m.box((sx * 0.25, 0.55, -0.06), (0.03, 0.14, 0.03), "black", skip=("py", "ny"))
    return m


@prop
def filing_cabinet():
    m = K.MB("filing_cabinet")
    m.box((0, 0.65, 0), (0.46, 1.3, 0.62), "putty", skip=("ny",))
    for k in range(4):
        y = 0.18 + k * 0.31
        m.box((0, y, 0.312), (0.4, 0.27, 0.01), "light_gray", skip=("nz",))
        m.box((0, y + 0.06, 0.322), (0.14, 0.025, 0.02), "metal_dark", skip=("nz",))
        m.box((0, y + 0.1, 0.32), (0.08, 0.035, 0.005), "white", skip=("nz",))
    return m


def _pot(m, r=0.2, h=0.32, color="terracotta"):
    m.cyl((0, 0, 0), r * 0.75, h, color, seg=6, r_top=r, caps=(False, False), smooth=False)
    m.cyl((0, h - 0.04, 0), r * 0.95, 0.001, "brown", seg=6, caps=(False, True), smooth=False)


@prop
def plant():
    m = K.MB("plant")
    _pot(m)
    m.cyl((0, 0.3, 0), 0.025, 0.8, "wood_dark", seg=4, caps=(False, False), smooth=False)
    for (x, y, z, s) in ((0, 1.25, 0, 0.36), (0.16, 0.95, 0.06, 0.28), (-0.14, 1.0, -0.08, 0.27)):
        m.sphere((x, y, z), (s, s * 0.9, s), "leaf", seg=6, rings=3, smooth=False,
                 colors_fn=lambda n: "dark_green" if n.y < -0.2 else ("leaf" if n.y < 0.5 else "green"))
    return m


@prop
def plant_dead():
    m = K.MB("plant_dead")
    _pot(m, 0.16, 0.26)
    for i, (rx, rz, ln) in enumerate(((20, 0, 0.5), (-25, 30, 0.45), (10, 140, 0.55), (30, 250, 0.4))):
        m.box((0, 0.22 + ln / 2, 0), (0.015, ln, 0.015), "brown", rot=(rx, rz, 0))
    m.box((0.12, 0.05, 0.25), (0.06, 0.005, 0.04), "mustard", rot=(0, 30, 0))
    return m


@prop
def water_cooler():
    m = K.MB("water_cooler")
    m.box((0, 0.45, 0), (0.32, 0.9, 0.32), "white", skip=("ny",))
    m.box((0, 0.6, 0.165), (0.2, 0.12, 0.02), "light_gray", skip=("nz",))
    m.box((-0.05, 0.62, 0.18), (0.03, 0.04, 0.03), "blue")
    m.box((0.05, 0.62, 0.18), (0.03, 0.04, 0.03), "red")
    m.cyl((0, 0.9, 0), 0.13, 0.4, "water", seg=8, r_top=0.13, smooth=True)
    m.cyl((0, 1.3, 0), 0.05, 0.05, "water", seg=6, smooth=True)
    m.cyl((0.2, 0.55, 0), 0.03, 0.2, "white", seg=6, caps=(False, True))
    return m


@prop
def vending_machine():
    m = K.MB("vending_machine")
    m.box((0, 0.925, 0), (1.0, 1.85, 0.8), "red", skip=("pz",),
          colors={"py": "charcoal", "px": "dark_red", "nx": "dark_red"})
    z = 0.4
    m.face([(-0.5, 0, z), (0.5, 0, z), (0.5, 1.85, z), (-0.5, 1.85, z)], "white", mat="tex_vending",
           uvs=[(0, 1), (1, 1), (1, 0), (0, 0)])
    return m


@prop
def copier():
    m = K.MB("copier")
    m.box((0, 0.42, 0), (1.0, 0.84, 0.62), "light_gray", skip=("ny",))
    m.box((0, 0.88, -0.02), (0.9, 0.08, 0.56), "putty")
    m.box((0.3, 0.9, 0.27), (0.36, 0.05, 0.12), "charcoal", rot=(15, 0, 0))
    m.box((0.38, 0.93, 0.3), (0.03, 0.01, 0.02), "led_green", mat="emit_light", skip=("ny",))
    m.box((-0.56, 0.6, 0), (0.12, 0.02, 0.32), "white")
    m.box((0.54, 0.35, 0), (0.08, 0.04, 0.3), "light_gray")
    for k in range(3):
        m.box((0, 0.15 + k * 0.17, 0.315), (0.8, 0.12, 0.01), "gray", skip=("nz",))
    return m


@prop
def fax():
    m = K.MB("fax")
    m.box((0, 0.06, 0), (0.42, 0.12, 0.32), "beige", top_scale=(1.0, 0.85))
    m.box((0.12, 0.125, 0.05), (0.13, 0.01, 0.12), "charcoal", skip=("ny",))
    m.box((-0.15, 0.13, -0.02), (0.08, 0.04, 0.26), "black")
    m.box((0.0, 0.08, 0.2), (0.22, 0.005, 0.12), "white", rot=(-20, 0, 0))
    m.box((-0.05, 0.16, -0.14), (0.22, 0.08, 0.005), "white", rot=(-30, 0, 0))
    return m


@prop
def elevator():
    frame = K.MB("Frame")
    frame.box((0, 2.35, 0.06), (2.5, 0.3, 0.12), "metal_dark")
    for sx in (-1, 1):
        frame.box((sx * 1.12, 1.1, 0.06), (0.26, 2.2, 0.12), "metal_dark", skip=("ny",))
    frame.box((0, 2.66, 0.04), (0.5, 0.16, 0.06), "black")
    frame.box((0, 2.66, 0.075), (0.1, 0.07, 0.01), "led_amber", mat="emit_light", skip=("nz",))
    frame.box((1.45, 1.2, 0.03), (0.16, 0.3, 0.04), "metal")
    frame.box((1.45, 1.25, 0.055), (0.05, 0.05, 0.02), "orange", mat="emit_light", skip=("nz",))
    frame.box((1.45, 1.13, 0.055), (0.05, 0.05, 0.02), "orange", mat="emit_light", skip=("nz",))
    doors = []
    for name, sx in (("DoorL", -1), ("DoorR", 1)):
        d = K.MB(name)
        d.box((sx * 0.5, 1.1, 0.0), (1.0, 2.2, 0.05), "metal", mat="tex_metal", uv=1.0)
        d.box((sx * 0.02, 1.1, 0.03), (0.02, 2.2, 0.01), "metal_dark", skip=("nz",))
        doors.append(d)
    return [frame] + doors


@prop
def ashtray():
    m = K.MB("ashtray")
    m.cyl((0, 0, 0), 0.18, 0.03, "metal_dark", seg=8, caps=(False, True), smooth=False)
    m.cyl((0, 0.03, 0), 0.025, 0.62, "metal", seg=6, caps=(False, False))
    m.cyl((0, 0.65, 0), 0.12, 0.08, "metal_dark", seg=8, r_top=0.16, caps=(True, False), smooth=False)
    m.cyl((0, 0.72, 0), 0.155, 0.001, "concrete", seg=8, caps=(False, True))
    for (x, z, a) in ((0.05, 0.03, 30), (-0.06, -0.02, 110), (0.0, -0.07, 200)):
        m.box((x, 0.73, z), (0.012, 0.012, 0.05), "cream", rot=(0, a, 0), skip=("ny",))
    return m


@prop
def bench():
    m = K.MB("bench")
    for k in range(3):
        m.box((0, 0.44, -0.15 + k * 0.15), (1.6, 0.03, 0.12), "wood", mat="tex_wood", uv=2.0)
    m.box((0, 0.75, -0.25), (1.6, 0.25, 0.03), "wood", mat="tex_wood", uv=2.0, rot=(-10, 0, 0))
    for sx in (-1, 1):
        m.box((sx * 0.7, 0.22, 0), (0.05, 0.44, 0.45), "metal_dark", skip=("ny",))
    return m


@prop
def id_badge():
    m = K.MB("id_badge")
    m.box((0, 0.045, 0), (0.06, 0.09, 0.004), "white")
    m.box((0, 0.08, 0.0025), (0.06, 0.02, 0.002), "blue", skip=("nz",))
    m.box((-0.012, 0.045, 0.0025), (0.022, 0.028, 0.002), "skin1", skip=("nz",))
    m.box((0.016, 0.04, 0.0025), (0.022, 0.004, 0.002), "charcoal", skip=("nz",))
    m.box((0, 0.098, 0), (0.014, 0.012, 0.006), "metal")
    return m


@prop
def cigarette():
    """Pickup: a pack with one cigarette poking out."""
    m = K.MB("cigarette")
    m.box((0, 0.043, 0), (0.056, 0.086, 0.022), "white", colors={"pz": "red", "nz": "red"})
    m.box((0, 0.08, 0.0115), (0.056, 0.012, 0.001), "red", skip=("nz",))
    m.box((0.012, 0.095, 0), (0.008, 0.035, 0.008), "white", skip=("ny",))
    m.box((0.012, 0.087, 0), (0.0085, 0.012, 0.0085), "orange", skip=("ny", "py"))
    return m


@prop
def cigarette_single():
    m = K.MB("cigarette_single")
    m.box((0, 0, 0.03), (0.008, 0.008, 0.06), "white")
    m.box((0, 0, -0.008), (0.0085, 0.0085, 0.018), "orange", skip=("pz",))
    m.box((0, 0, 0.061), (0.008, 0.008, 0.002), "orange", mat="emit_light", skip=("nz",))
    return m


@prop
def coffee_mug():
    m = K.MB("coffee_mug")
    m.cyl((0, 0, 0), 0.045, 0.1, "white", seg=8, caps=(True, False))
    m.cyl((0, 0.085, 0), 0.042, 0.001, "brown", seg=8, caps=(False, True))
    m.box((0.055, 0.05, 0), (0.02, 0.06, 0.012), "white")
    m.box((0, 0.05, 0.044), (0.04, 0.03, 0.002), "teal", skip=("nz",))
    return m


@prop
def floppy():
    m = K.MB("floppy")
    m.box((0, 0.0017, 0), (0.09, 0.0034, 0.094), "navy")
    m.box((0, 0.0036, -0.027), (0.05, 0.001, 0.04), "metal", skip=("ny",))
    m.box((0, 0.0036, 0.022), (0.07, 0.001, 0.045), "white", skip=("ny",))
    m.box((0, 0.0042, 0.012), (0.05, 0.001, 0.003), "blue", skip=("ny",))
    return m


@prop
def book_stack():
    m = K.MB("book_stack")
    books = [("navy", 0.22, 0.05, 0), ("dark_red", 0.2, 0.04, 8), ("green", 0.21, 0.06, -6),
             ("mustard", 0.18, 0.035, 14)]
    y = 0
    for col, w, h, a in books:
        m.box((0, y + h / 2, 0), (w, h, w * 1.3), col, rot=(0, a, 0),
              colors={"px": "cream", "pz": "cream", "nz": "cream"})
        y += h
    return m


@prop
def rubber_duck():
    m = K.MB("rubber_duck")
    m.sphere((0, 0.04, 0), (0.05, 0.04, 0.065), "yellow", seg=6, rings=4)
    m.sphere((0, 0.1, 0.035), (0.032, 0.032, 0.032), "yellow", seg=6, rings=4)
    m.box((0, 0.095, 0.072), (0.03, 0.01, 0.025), "orange")
    for sx in (-1, 1):
        m.box((sx * 0.02, 0.11, 0.06), (0.008, 0.008, 0.004), "eye", skip=("nz",))
    return m


@prop
def headphones():
    m = K.MB("headphones")
    pts = 7
    for i in range(pts):
        a0 = math.pi * i / pts
        a1 = math.pi * (i + 1) / pts
        x0, y0 = math.cos(a0) * 0.09, math.sin(a0) * 0.1
        x1, y1 = math.cos(a1) * 0.09, math.sin(a1) * 0.1
        ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
        m.box(((x0 + x1) / 2, 0.03 + (y0 + y1) / 2, 0), (math.hypot(x1 - x0, y1 - y0) + 0.004, 0.008, 0.02),
              "metal", rot=(0, 0, ang))
    for sx in (-1, 1):
        m.cyl((sx * 0.09, 0.03, 0), 0.032, 0.02, "orange", seg=6, rot=(0, 0, 90), smooth=False)
    return m


@prop
def pager():
    m = K.MB("pager")
    m.box((0, 0.012, 0), (0.06, 0.024, 0.045), "black", top_scale=(0.95, 0.95))
    m.box((0, 0.025, 0.004), (0.042, 0.002, 0.022), "screen_glow", mat="emit_light", skip=("ny",))
    m.box((0.024, 0.026, -0.016), (0.008, 0.004, 0.008), "charcoal", skip=("ny",))
    return m


@prop
def server_rack():
    m = K.MB("server_rack")
    m.box((0, 1.0, 0), (0.6, 2.0, 0.8), "charcoal", skip=("pz", "ny"))
    z = 0.4
    m.face([(-0.3, 0, z), (0.3, 0, z), (0.3, 2.0, z), (-0.3, 2.0, z)], "white", mat="tex_server",
           uvs=[(0, 1), (1, 1), (1, 0), (0, 0)])
    return m


@prop
def stall():
    m = K.MB("stall")
    for sx in (-1, 1):
        m.box((sx * 0.6, 1.05, 0), (0.04, 1.7, 1.5), "mauve")
    m.box((-0.42, 1.05, 0.75), (0.36, 1.7, 0.04), "mauve")
    m.box((0.18, 1.05, 0.95), (0.8, 1.7, 0.04), "mauve", rot=(0, -28, 0))
    m.box((0, 0.2, -0.45), (0.38, 0.4, 0.5), "white")
    m.box((0, 0.45, -0.62), (0.4, 0.4, 0.18), "white")
    m.box((0, 0.41, -0.4), (0.4, 0.03, 0.46), "white")
    return m


@prop
def sink():
    m = K.MB("sink")
    m.box((0, 0.42, 0), (1.0, 0.84, 0.5), "laminate", skip=("ny",), colors={"py": "white"})
    m.box((0, 0.84, 0.0), (0.4, 0.02, 0.3), "light_gray", skip=("ny",))
    m.box((0, 0.93, -0.16), (0.04, 0.16, 0.04), "metal")
    m.box((0, 1.0, -0.1), (0.03, 0.03, 0.14), "metal")
    m.box((0, 1.5, -0.24), (0.9, 0.7, 0.02), "sky", skip=("nz",))
    return m


@prop
def shelf():
    m = K.MB("shelf")
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box((sx * 0.58, 0.9, sz * 0.2), (0.03, 1.8, 0.03), "metal_dark", skip=("ny", "py"))
    for k in range(4):
        m.box((0, 0.1 + k * 0.55, 0), (1.2, 0.025, 0.44), "metal")
    import random
    r = random.Random(5)
    for k in range(3):
        x = -0.4
        while x < 0.4:
            w = r.uniform(0.2, 0.35)
            h = r.uniform(0.15, 0.32)
            m.box((x + w / 2, 0.11 + k * 0.55 + h / 2 + 0.01, 0), (w - 0.02, h, 0.34),
                  r.choice(["brown", "white", "khaki", "cream"]), skip=("ny",))
            x += w + 0.04
    return m


@prop
def conf_table():
    m = K.MB("conf_table")
    m.box((0, 0.735, 0), (3.0, 0.05, 1.2), "wood_dark", mat="tex_wood", uv=1.0)
    for sx in (-1, 1):
        m.box((sx * 0.9, 0.355, 0), (0.3, 0.71, 0.6), "wood_dark", skip=("ny", "py"))
    m.box((0.3, 0.77, 0.1), (0.22, 0.02, 0.3), "white", rot=(0, 12, 0), skip=("ny",))
    return m


@prop
def whiteboard():
    """Origin at the bottom edge of the board."""
    m = K.MB("whiteboard")
    m.box((0, 0.6, -0.01), (2.08, 1.08, 0.02), "light_gray")
    z = 0.002
    m.face([(-1, 0.1, z), (1, 0.1, z), (1, 1.1, z), (-1, 1.1, z)], "white", mat="tex_whiteboard",
           uvs=[(0, 1), (1, 1), (1, 0), (0, 0)])
    m.box((0, 0.06, 0.04), (1.6, 0.03, 0.08), "light_gray")
    for k, c in enumerate(("red", "blue", "green")):
        m.box((-0.3 + k * 0.12, 0.085, 0.04), (0.1, 0.02, 0.02), c, skip=("ny",))
    return m


@prop
def counter():
    m = K.MB("counter")
    m.box((0, 0.43, 0), (2.4, 0.86, 0.58), "wood", mat="tex_wood", uv=1.5, skip=("ny",))
    m.box((0, 0.88, 0.01), (2.44, 0.04, 0.62), "laminate")
    for k in range(4):
        m.box((-0.9 + k * 0.6, 0.6, 0.292), (0.1, 0.03, 0.01), "metal", skip=("nz",))
    m.box((-0.75, 0.9, -0.1), (0.1, 0.14, 0.1), "red")  # rogue cup-noodles
    return m


@prop
def coffee_machine():
    m = K.MB("coffee_machine")
    m.box((0, 0.2, -0.07), (0.24, 0.4, 0.16), "black", skip=("ny",))
    m.box((0, 0.37, 0.05), (0.24, 0.07, 0.24), "black")
    m.box((0, 0.012, 0.05), (0.24, 0.025, 0.24), "charcoal")
    m.cyl((0, 0.025, 0.07), 0.07, 0.15, "brown", seg=8, r_top=0.055, caps=(False, True))
    m.box((0, 0.1, 0.15), (0.03, 0.08, 0.02), "black")
    m.box((0.08, 0.3, 0.012), (0.03, 0.02, 0.01), "led_red", mat="emit_light", skip=("nz",))
    return m


@prop
def table():
    m = K.MB("table")
    m.cyl((0, 0.72, 0), 0.6, 0.04, "laminate", seg=8, smooth=False)
    m.cyl((0, 0.04, 0), 0.05, 0.68, "metal_dark", seg=6, caps=(False, False))
    m.cyl((0, 0, 0), 0.3, 0.04, "metal_dark", seg=6, caps=(False, True), smooth=False)
    return m


@prop
def small_table():
    m = K.MB("small_table")
    m.box((0, 0.35, 0), (0.6, 0.7, 0.5), "laminate", skip=("ny",), colors={"py": "beige_dark"})
    return m


@prop
def trash_can():
    m = K.MB("trash_can")
    m.cyl((0, 0, 0), 0.15, 0.36, "gray", seg=8, r_top=0.17, caps=(True, False), smooth=False)
    m.box((0.02, 0.37, 0.03), (0.1, 0.08, 0.1), "white", rot=(20, 40, 10))
    return m


@prop
def poster():
    """Origin at the centre of the poster."""
    m = K.MB("poster")
    m.face([(-0.3, -0.4, 0.004), (0.3, -0.4, 0.004), (0.3, 0.4, 0.004), (-0.3, 0.4, 0.004)], "white",
           mat="tex_poster", uvs=[(0, 1), (1, 1), (1, 0), (0, 0)])
    m.box((0, 0, -0.002), (0.62, 0.82, 0.008), "black", skip=("pz",))
    return m


@prop
def phone():
    m = K.MB("phone")
    m.box((0, 0.03, 0), (0.2, 0.06, 0.22), "beige", top_scale=(1.0, 0.8))
    m.box((-0.05, 0.075, 0), (0.06, 0.03, 0.22), "beige_dark")
    for k in range(3):
        m.box((0.05, 0.062, -0.05 + k * 0.04), (0.08, 0.008, 0.025), "light_gray", skip=("ny",))
    return m


@prop
def paper_stack():
    m = K.MB("paper_stack")
    for k in range(3):
        m.box((k * 0.01, 0.01 + k * 0.02, 0), (0.22, 0.02, 0.3), "white", rot=(0, k * 7, 0),
              colors={"py": "cream"} if k == 2 else None)
    return m


def build(names=None):
    for name, fn in PROPS.items():
        if names and name not in names:
            continue
        K.reset()
        res = fn()
        mbs = res if isinstance(res, list) else [res]
        total = 0
        for mb in mbs:
            total += mb.tri_count()
            mb.build(palette_snap=True)
        K._report.append((name, "prop", total, 200,
                          "OK" if total <= (200) else "OVER BUDGET"))
        K.export_glb(name + ".glb")
    return K.print_report()


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build(argv or None)
