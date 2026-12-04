"""SEGFAULT '96 master palette.

Every vertex colour and every generated texture goes through this module so the
whole game reads as one style: a muted 1996 office palette (beige, putty, teal,
mauve, institutional blue) quantised to 15-bit colour (5 bits per channel), as on
the original hardware.

Usage:
  * imported by the other build scripts (palette.get('beige'), palette.apply(obj))
  * stand-alone, re-applies the palette to every GLB in assets/models:
        blender -b -P tools/blender/palette.py
"""
import os

# name: sRGB 0..255
PALETTE = {
    # architecture
    "wall": (196, 186, 160), "wall_dark": (150, 140, 118), "baseboard": (92, 84, 76),
    "ceiling": (214, 210, 196), "light": (255, 252, 230), "carpet": (70, 92, 104),
    "door": (130, 104, 78), "rail": (110, 112, 116), "concrete": (150, 148, 140),
    # office plastics
    "beige": (206, 196, 168), "beige_dark": (164, 152, 124), "putty": (186, 180, 160),
    "black": (34, 34, 38), "charcoal": (62, 62, 68), "gray": (128, 128, 132),
    "light_gray": (180, 180, 182), "white": (236, 234, 226), "screen": (26, 44, 40),
    "screen_glow": (60, 170, 150), "led_green": (80, 230, 90), "led_red": (230, 60, 40),
    "led_amber": (240, 170, 40),
    # furniture
    "fabric": (92, 104, 128), "fabric_dark": (70, 78, 98), "wood": (176, 132, 86),
    "wood_dark": (122, 86, 54), "metal": (150, 154, 160), "metal_dark": (88, 92, 98),
    "chair": (58, 62, 84), "laminate": (200, 190, 166),
    # colour accents (the 90s)
    "teal": (40, 128, 128), "mauve": (150, 96, 126), "purple": (98, 70, 130),
    "magenta": (190, 60, 140), "mustard": (206, 168, 52), "orange": (220, 120, 40),
    "red": (186, 42, 40), "dark_red": (120, 30, 32), "green": (66, 130, 64),
    "dark_green": (36, 84, 44), "leaf": (72, 140, 60), "blue": (52, 84, 168),
    "navy": (34, 44, 88), "sky": (150, 178, 200), "yellow": (240, 210, 60),
    "pink": (226, 150, 170), "cream": (236, 226, 196), "brown": (110, 78, 50),
    "terracotta": (170, 92, 60), "water": (120, 170, 220),
    # people
    "skin1": (236, 196, 160), "skin2": (198, 150, 110), "skin3": (150, 100, 70),
    "skin_ruddy": (226, 160, 136), "hair_brown": (92, 60, 36), "hair_black": (30, 26, 28),
    "hair_gray": (170, 170, 168), "hair_blonde": (210, 176, 104), "hair_auburn": (136, 64, 40),
    "denim": (64, 86, 130), "khaki": (176, 158, 112), "shirt_white": (226, 226, 220),
    "shirt_blue": (140, 164, 200), "flannel": (160, 56, 48), "eye": (24, 22, 26),
    "lip": (170, 80, 80), "tie_red": (190, 30, 40), "slacks": (84, 84, 92),
    "blazer": (124, 62, 116), "cardigan": (220, 176, 70), "tee_black": (40, 40, 46),
}


def _q5(v):
    """Quantise an 0..255 channel to 5 bits and back (15-bit colour)."""
    v = max(0, min(255, int(round(v))))
    return (v >> 3) * 255 // 31


def quantize15(rgb255):
    return tuple(_q5(c) for c in rgb255)


def get(name):
    """Palette colour as sRGB floats 0..1, already 15-bit quantised."""
    r, g, b = quantize15(PALETTE[name])
    return (r / 255.0, g / 255.0, b / 255.0)


def nearest(rgb01):
    """Snap an sRGB float colour to the nearest palette entry."""
    r, g, b = (c * 255.0 for c in rgb01[:3])
    best, bd = None, 1e18
    for name, (pr, pg, pb) in PALETTE.items():
        # weighted distance, roughly perceptual
        d = 2 * (pr - r) ** 2 + 4 * (pg - g) ** 2 + 3 * (pb - b) ** 2
        if d < bd:
            best, bd = name, d
    return get(best)


def apply(obj, snap=True):
    """Snap (optionally) and 15-bit quantise every corner colour of a mesh object."""
    me = obj.data
    if not me.color_attributes:
        return
    attr = me.color_attributes.active_color or me.color_attributes[0]
    for d in attr.data:
        c = d.color_srgb if hasattr(d, "color_srgb") else d.color
        rgb = nearest(c) if snap else tuple(_q5(x * 255) / 255.0 for x in c[:3])
        if hasattr(d, "color_srgb"):
            d.color_srgb = (rgb[0], rgb[1], rgb[2], c[3])
        else:
            d.color = (rgb[0], rgb[1], rgb[2], c[3])


def _reapply_all():
    import bpy
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    models = os.path.join(root, "assets", "models")
    for fn in sorted(os.listdir(models)):
        if not fn.endswith(".glb") or fn.startswith("office"):
            continue  # office.glb carries baked lighting; rebuild it with build_office.py
        bpy.ops.wm.read_factory_settings(use_empty=True)
        path = os.path.join(models, fn)
        bpy.ops.import_scene.gltf(filepath=path)
        for o in bpy.context.scene.objects:
            if o.type == "MESH":
                apply(o, snap=True)
        has_anim = len(bpy.data.actions) > 0
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_image_format="NONE",
                                  export_vertex_color="ACTIVE", export_animations=has_anim,
                                  export_animation_mode="ACTIONS")
        print("palette applied:", fn)


if __name__ == "__main__":
    _reapply_all()
