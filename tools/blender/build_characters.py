"""Builds the six rigged characters (Dev, Boss, Linda, Gary, Priya, Frank).

PS1-style segmented bodies: every body part is a low-poly box/ellipsoid rigidly bound to
one bone (weight 1.0), so no weight painting is needed. All characters share one 11-bone
skeleton and one animation set:
    Idle, Walk, Run, Talk, Sit, Type, Smoke, Crouch, Rant
Run:  blender -b -P tools/blender/build_characters.py [-- dev boss]
"""
import os, sys, math
import bpy
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps1kit as K  # noqa: E402

FPS = 24


# --------------------------------------------------------------------------- skeleton
def skeleton(h):
    """Bone name -> (head, tail, parent) in Godot space for a character of height scale h."""
    y = lambda v: v * h  # noqa: E731
    return {
        "hips": ((0, y(0.95), 0), (0, y(1.08), 0), None),
        "spine": ((0, y(1.08), 0), (0, y(1.45), 0), "hips"),
        "head": ((0, y(1.47), 0), (0, y(1.75), 0), "spine"),
        "arm_u.L": ((0.21, y(1.42), 0), (0.24, y(1.13), 0), "spine"),
        "arm_l.L": ((0.24, y(1.13), 0), (0.26, y(0.86), 0), "arm_u.L"),
        "arm_u.R": ((-0.21, y(1.42), 0), (-0.24, y(1.13), 0), "spine"),
        "arm_l.R": ((-0.24, y(1.13), 0), (-0.26, y(0.86), 0), "arm_u.R"),
        "leg_u.L": ((0.1, y(0.93), 0), (0.1, y(0.5), 0), "hips"),
        "leg_l.L": ((0.1, y(0.5), 0), (0.1, y(0.07), 0), "leg_u.L"),
        "leg_u.R": ((-0.1, y(0.93), 0), (-0.1, y(0.5), 0), "hips"),
        "leg_l.R": ((-0.1, y(0.5), 0), (-0.1, y(0.07), 0), "leg_u.R"),
    }


def limb(m, bone, a, b, w, d, color):
    """A box spanning from point a to point b (Godot space), bound to `bone`."""
    a, b = Vector(a), Vector(b)
    mid = (a + b) / 2
    ln = (b - a).length
    ang = math.degrees(math.atan2((b - a).x, -(b - a).y))  # tilt in the X/Y plane
    m.group = bone
    m.box(tuple(mid), (w, ln, d), color, rot=(0, 0, ang))


# --------------------------------------------------------------------------- body
def body(spec):
    h = spec.get("h", 1.0)
    g = spec.get("girth", 1.0)
    sk = skeleton(h)
    m = K.MB(spec["name"])
    skin, hair = spec["skin"], spec["hair"]
    shirt, pants, shoes = spec["shirt"], spec["pants"], spec["shoes"]
    sleeve_l = spec.get("forearm", shirt)
    shin_col = spec.get("shin", pants)
    # pelvis + torso
    m.group = "hips"
    if spec.get("skirt"):
        m.box((0, 0.86 * h, 0), (0.34 * g, 0.36 * h, 0.24 * g), spec["skirt"], top_scale=(0.85, 0.85))
    else:
        m.box((0, 0.98 * h, 0), (0.32 * g, 0.16 * h, 0.2 * g), pants)
    m.group = "spine"
    m.box((0, 1.26 * h, 0), (0.36 * g, 0.4 * h, 0.22 * g), shirt, top_scale=(1.12, 1.0),
          colors=spec.get("torso_colors"))
    # head
    m.group = "head"
    m.box((0, 1.49 * h, 0), (0.08, 0.07, 0.08), skin, skip=("py", "ny"))
    hc = (0, 1.62 * h, 0.0)
    m.sphere(hc, (0.105, 0.125, 0.11), skin, seg=8, rings=5, colors_fn=spec.get("hair_fn", default_hair(skin, hair)))
    fz = 0.103
    for sx in (-1, 1):
        m.box((sx * 0.04, hc[1] + 0.02, fz), (0.024, 0.02, 0.01), "eye", skip=("nz",))
    m.box((0, hc[1] - 0.06, fz - 0.004), (0.05, 0.012, 0.01), "lip", skip=("nz",))
    m.box((0, hc[1] - 0.012, fz + 0.008), (0.022, 0.04, 0.03), skin, skip=("nz",))
    # arms
    for side in ("L", "R"):
        ua_h, ua_t, _ = sk["arm_u." + side]
        la_h, la_t, _ = sk["arm_l." + side]
        limb(m, "arm_u." + side, ua_h, ua_t, 0.095, 0.095, shirt)
        limb(m, "arm_l." + side, la_h, la_t, 0.08, 0.08, sleeve_l)
        m.group = "arm_l." + side
        m.box((la_t[0], la_t[1] - 0.05, 0.005), (0.075, 0.1, 0.06), skin)  # chunky hands
        ul_h, ul_t, _ = sk["leg_u." + side]
        ll_h, ll_t, _ = sk["leg_l." + side]
        bag = spec.get("baggy", 1.0)
        limb(m, "leg_u." + side, ul_h, ul_t, 0.13 * bag, 0.14 * bag, pants if not spec.get("skirt") else shin_col)
        limb(m, "leg_l." + side, ll_h, ll_t, 0.11 * bag * bag, 0.12 * bag * bag, shin_col)
        m.group = "leg_l." + side
        m.box((ll_t[0], 0.04, 0.045), (0.13, 0.08, 0.26), shoes, top_scale=(0.9, 0.85))  # big 90s sneakers
    m.group = None
    for fn in spec.get("extras", []):
        fn(m, h, g)
    return m, sk


def default_hair(skin, hair):
    def fn(n):
        if n.y > 0.45 or (n.z < -0.35 and n.y > -0.5) or (abs(n.x) > 0.75 and n.y > 0.1):
            return hair
        return skin
    return fn


# --------------------------------------------------------------------------- accessories
def glasses(color="charcoal", lens="sky", big=False):
    def fn(m, h, g):
        m.group = "head"
        y = 1.64 * h
        s = 0.045 if big else 0.038
        for sx in (-1, 1):
            m.box((sx * 0.042, y, 0.114), (s, s * 0.8, 0.008), lens, skip=("nz",))
            m.box((sx * 0.042, y + s * 0.45, 0.115), (s + 0.006, 0.008, 0.01), color, skip=("nz",))
        m.box((0, y + 0.004, 0.116), (0.03, 0.008, 0.008), color, skip=("nz",))
    return fn


def messy_hair(m, h, g):
    m.group = "head"
    for (x, z, rx, rz) in ((0.04, 0.02, 10, 25), (-0.05, 0.0, -5, -30), (0.0, -0.05, -25, 5), (0.0, 0.07, 30, 0)):
        m.box((x, 1.74 * h, z), (0.07, 0.06, 0.05), "hair_brown", rot=(rx, 0, rz))


def flannel_open(m, h, g):
    m.group = "spine"
    m.box((0, 1.24 * h, 0.112 * g), (0.12 * g, 0.36 * h, 0.01), "tee_black", skip=("nz",))
    m.box((0, 1.05 * h, 0.1 * g), (0.33 * g, 0.03, 0.03), "brown")  # belt


def tie(m, h, g):
    m.group = "spine"
    m.box((0, 1.3 * h, 0.122 * g), (0.05, 0.3 * h, 0.01), "tie_red", top_scale=(0.6, 1.0), skip=("nz",))
    m.box((0, 1.44 * h, 0.115 * g), (0.05, 0.04, 0.02), "tie_red")
    m.box((0, 1.05 * h, 0.12 * g), (0.36 * g, 0.03, 0.03), "black")  # belt over the belly


def mustache(m, h, g):
    m.group = "head"
    m.box((0, 1.575 * h, 0.112), (0.08, 0.022, 0.02), "hair_brown", top_scale=(0.8, 1.0))
    for sx in (-1, 1):  # bushy eyebrows
        m.box((sx * 0.042, 1.67 * h, 0.106), (0.04, 0.014, 0.012), "hair_brown")


def big_perm(m, h, g):
    m.group = "head"
    m.sphere((0, 1.67 * h, -0.03), (0.165, 0.15, 0.15), "hair_auburn", seg=8, rings=4,
             colors_fn=lambda n: "hair_auburn" if n.z < 0.55 or n.y > 0.35 else None)


def _strip_none(mb):
    """Drop faces painted None (used to cut the face opening out of hair volumes)."""
    keep = []
    for f in mb.faces:
        if f[1][0] is not None and f[1][0] != (None,):
            keep.append(f)
    mb.faces = keep


def shoulder_pads(m, h, g):
    m.group = "spine"
    for sx in (-1, 1):
        m.box((sx * 0.2 * g, 1.45 * h, 0), (0.12, 0.05, 0.2), "blazer")
    m.box((0, 1.33 * h, 0.115 * g), (0.08, 0.18 * h, 0.01), "shirt_white", top_scale=(1.6, 1.0), skip=("nz",))
    m.box((0.06, 1.38 * h, 0.12 * g), (0.03, 0.03, 0.01), "mustard", skip=("nz",))  # brooch


def ponytail_beard(m, h, g):
    m.group = "head"
    m.box((0, 1.56 * h, -0.13), (0.05, 0.16, 0.05), "hair_brown", rot=(15, 0, 0))
    m.box((0, 1.535 * h, 0.07), (0.15, 0.08, 0.1), "hair_brown", top_scale=(1.0, 0.8))
    m.group = "hips"
    m.box((0.17 * g, 1.0 * h, 0.04), (0.04, 0.06, 0.03), "black")  # the pager on the belt


def bun_lanyard(m, h, g):
    m.group = "head"
    m.sphere((0, 1.72 * h, -0.08), (0.06, 0.06, 0.06), "hair_black", seg=6, rings=3, smooth=False)
    m.group = "spine"
    m.box((0, 1.3 * h, 0.115 * g), (0.1, 0.3 * h, 0.01), "blue", top_scale=(2.2, 1.0), skip=("nz",))
    m.box((0, 1.14 * h, 0.12 * g), (0.05, 0.07, 0.008), "white")
    m.box((0, 1.24 * h, 0.113 * g), (0.12 * g, 0.38 * h, 0.006), "shirt_white", skip=("nz",))


def frank_extras(m, h, g):
    m.group = "head"
    m.box((0, 1.54 * h, 0.08), (0.17, 0.1, 0.08), "hair_gray", top_scale=(1.0, 0.7))
    m.group = "spine"
    for sx in (-1, 1):
        m.box((sx * 0.09 * g, 1.26 * h, 0.113 * g), (0.025, 0.4 * h, 0.01), "red", skip=("nz",))
    m.box((-0.07 * g, 1.36 * h, 0.115 * g), (0.05, 0.06, 0.01), "white", skip=("nz",))  # pocket protector
    for k in range(3):
        m.box((-0.085 * g + k * 0.014, 1.4 * h, 0.117 * g), (0.008, 0.04, 0.008), ("blue", "red", "black")[k])


CAST = {
    "dev": dict(name="Dev", h=1.0, girth=0.95, skin="skin1", hair="hair_brown", shirt="flannel",
                pants="denim", shoes="white", baggy=1.18, extras=[messy_hair, glasses(), flannel_open]),
    "boss": dict(name="Boss", h=1.06, girth=1.28, skin="skin_ruddy", hair="hair_brown", shirt="shirt_white",
                 pants="slacks", shoes="black", extras=[tie, mustache],
                 hair_fn=lambda n: "hair_brown" if (abs(n.x) > 0.7 and -0.4 < n.y < 0.45) or
                 (n.z < -0.6 and -0.5 < n.y < 0.3) else "skin_ruddy"),
    "linda": dict(name="Linda", h=0.97, girth=0.95, skin="skin1", hair="hair_auburn", shirt="blazer",
                  pants="slacks", skirt="navy", shin="skin2", shoes="black",
                  extras=[big_perm, shoulder_pads, glasses("mauve")]),
    "gary": dict(name="Gary", h=1.0, girth=1.12, skin="skin2", hair="hair_brown", shirt="tee_black",
                 forearm="skin2", pants="khaki", shin="skin2", shoes="charcoal",
                 extras=[ponytail_beard, glasses("black")]),
    "priya": dict(name="Priya", h=0.93, girth=0.9, skin="skin3", hair="hair_black", shirt="cardigan",
                  pants="khaki", shoes="brown", extras=[bun_lanyard]),
    "frank": dict(name="Frank", h=0.98, girth=1.05, skin="skin1", hair="hair_gray", shirt="shirt_blue",
                  forearm="skin1", pants="brown", shoes="black", extras=[frank_extras, glasses("black", big=True)],
                  hair_fn=lambda n: "hair_gray" if (abs(n.x) > 0.65 and -0.4 < n.y < 0.4) or
                  (n.z < -0.55 and -0.5 < n.y < 0.35) else "skin1"),
}


# --------------------------------------------------------------------------- rig + anim
def make_armature(sk, name):
    arm = bpy.data.armatures.new(name + "_rig")
    obj = bpy.data.objects.new("Armature", arm)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    ebs = {}
    for bn, (hd, tl, parent) in sk.items():
        eb = arm.edit_bones.new(bn)
        eb.head = K.g2b(hd)
        eb.tail = K.g2b(tl)
        eb.align_roll(Vector(K.g2b((0, 0, 1))))  # local Z = character front => +X rot swings forward
        ebs[bn] = eb
    for bn, (hd, tl, parent) in sk.items():
        if parent:
            ebs[bn].parent = ebs[parent]
            ebs[bn].use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


# animation tables: action -> (length in frames, {bone: [(frame, rx, ry, rz)]}, {bone: [(frame, dy, dz)]})
def anims(h):
    sit_drop = -(0.95 * h - 0.52)
    crouch_drop = -0.42 * h
    # Expressive cycles (original): bouncy, weight-shifting "attitude" walk with hip twist and
    # sway, counter-rotating torso, loose arm swing and a contact dip on every step.
    walk = {
        "leg_u.L": [(0, 30), (6, 0), (12, -28), (18, 0), (24, 30)],
        "leg_u.R": [(0, -28), (6, 0), (12, 30), (18, 0), (24, -28)],
        "leg_l.L": [(0, -8), (3, -22), (6, -12), (12, -18), (18, -62), (24, -8)],
        "leg_l.R": [(0, -18), (6, -62), (12, -8), (15, -22), (18, -12), (24, -18)],
        "arm_u.L": [(0, -28, 0, 6), (12, 28, 0, 6), (24, -28, 0, 6)],
        "arm_u.R": [(0, 28, 0, -6), (12, -28, 0, -6), (24, 28, 0, -6)],
        "arm_l.L": [(0, 18), (12, 38), (24, 18)], "arm_l.R": [(0, 38), (12, 18), (24, 38)],
        "spine": [(0, 5, 9, -2), (12, 5, -9, 2), (24, 5, 9, -2)],
        "hips": [(0, 0, -7, 3), (12, 0, 7, -3), (24, 0, -7, 3)],
        "head": [(0, -3, -4, 0), (6, 0, 0, 0), (12, -3, 4, 0), (18, 0, 0, 0), (24, -3, -4, 0)],
    }
    run = {
        "leg_u.L": [(0, 50), (4, 0), (8, -42), (12, 0), (16, 50)],
        "leg_u.R": [(0, -42), (4, 0), (8, 50), (12, 0), (16, -42)],
        "leg_l.L": [(0, -20), (4, -30), (8, -35), (12, -110), (16, -20)],
        "leg_l.R": [(0, -35), (4, -110), (8, -20), (12, -30), (16, -35)],
        "arm_u.L": [(0, -45, 0, 8), (8, 50, 0, 8), (16, -45, 0, 8)],
        "arm_u.R": [(0, 50, 0, -8), (8, -45, 0, -8), (16, 50, 0, -8)],
        "arm_l.L": [(0, 70), (8, 90), (16, 70)], "arm_l.R": [(0, 90), (8, 70), (16, 90)],
        "spine": [(0, 16, 10, 0), (8, 16, -10, 0), (16, 16, 10, 0)],
        "hips": [(0, 0, -9, 0), (8, 0, 9, 0), (16, 0, -9, 0)],
        "head": [(0, -10, -5, 0), (8, -10, 5, 0), (16, -10, -5, 0)],
    }
    # idle: weight shift between legs, look around, then a quick watch-check fidget
    idle = {
        "hips": [(0, 0, 0, 2), (48, 0, 0, -2), (96, 0, 0, 2)],
        "spine": [(0, 1, 0, -2.5), (24, 2.5, 4, -1), (48, 1, 0, 2.5), (72, 2, -3, 1), (96, 1, 0, -2.5)],
        "head": [(0, 0, 0, 0), (20, -2, 18, 0), (36, -2, 18, 0), (48, 0, 0, 0), (60, 10, -8, 3), (74, 10, -8, 3), (96, 0, 0, 0)],
        "arm_u.L": [(0, 0, 0, 5), (52, 0, 0, 5), (60, 38, 0, 22), (74, 38, 0, 22), (82, 0, 0, 5), (96, 0, 0, 5)],
        "arm_l.L": [(0, 8), (52, 8), (60, 105), (74, 105), (82, 8), (96, 8)],
        "arm_u.R": [(0, 0, 0, -5), (48, 3, 0, -7), (96, 0, 0, -5)],
        "arm_l.R": [(0, 10), (48, 15), (96, 10)],
        "leg_u.L": [(0, 0, 0, -2), (48, 4, 0, 0), (96, 0, 0, -2)],
        "leg_l.L": [(0, 0), (48, -9), (96, 0)],
        "leg_u.R": [(0, 4, 0, 0), (48, 0, 0, 2), (96, 4, 0, 0)],
        "leg_l.R": [(0, -9), (48, 0), (96, -9)],
    }
    sit = {
        "leg_u.L": [(0, 88), (24, 88)], "leg_u.R": [(0, 88), (24, 88)],
        "leg_l.L": [(0, -88), (24, -88)], "leg_l.R": [(0, -88), (24, -88)],
        "arm_u.L": [(0, 25), (24, 25)], "arm_u.R": [(0, 25), (24, 25)],
        "arm_l.L": [(0, 45), (24, 45)], "arm_l.R": [(0, 45), (24, 45)],
    }
    typ = dict(sit)
    typ.update({
        "arm_u.L": [(0, 38), (24, 38)], "arm_u.R": [(0, 38), (24, 38)],
        "arm_l.L": [(0, 55), (3, 62), (6, 55), (9, 60), (12, 55), (15, 63), (18, 55), (21, 61), (24, 55)],
        "arm_l.R": [(0, 60), (3, 55), (6, 63), (9, 55), (12, 61), (15, 55), (18, 62), (21, 55), (24, 60)],
        "head": [(0, 8), (12, 11), (24, 8)], "spine": [(0, 6), (24, 6)],
    })
    return {
        "Idle": (96, idle, {"hips": [(0, 0, 0, 0.014), (48, -0.008, 0, -0.014), (96, 0, 0, 0.014)]}),
        "Walk": (24, walk, {"hips": [(0, 0, 0), (3, -0.03, 0), (6, 0.045, 0), (12, 0, 0), (15, -0.03, 0),
                                     (18, 0.045, 0), (24, 0, 0)]}),
        "Run": (16, run, {"hips": [(0, -0.03, 0), (4, 0.06, 0), (8, -0.03, 0), (12, 0.06, 0), (16, -0.03, 0)]}),
        "Talk": (36, {"head": [(0, 0), (9, 7), (18, -2), (27, 5), (36, 0)],
                      "arm_u.R": [(0, 20, 0, -8), (9, 40, 0, -15), (18, 25, 0, -8), (27, 45, 0, -12), (36, 20, 0, -8)],
                      "arm_l.R": [(0, 50), (9, 80), (18, 45), (27, 85), (36, 50)],
                      "arm_u.L": [(0, 5), (18, 12), (36, 5)], "arm_l.L": [(0, 15), (18, 30), (36, 15)],
                      "spine": [(0, 0, 3), (18, 2, -3), (36, 0, 3)]}, {}),
        "Sit": (24, sit, {"hips": [(0, sit_drop, 0), (24, sit_drop, 0)]}),
        "Type": (24, typ, {"hips": [(0, sit_drop, 0), (24, sit_drop, 0)]}),
        "Smoke": (72, {"arm_u.R": [(0, 10, 0, -5), (16, 40, 0, -28), (34, 40, 0, -28), (50, 10, 0, -5), (72, 10, 0, -5)],
                       "arm_l.R": [(0, 25), (16, 135), (34, 135), (50, 25), (72, 25)],
                       "head": [(0, 0), (16, -6), (34, -12), (42, 4), (72, 0)],
                       "arm_u.L": [(0, 0, 0, 4), (72, 0, 0, 4)], "arm_l.L": [(0, 8), (72, 8)]}, {}),
        "Crouch": (24, {"leg_u.L": [(0, 95), (24, 95)], "leg_u.R": [(0, 95), (24, 95)],
                        "leg_l.L": [(0, -125), (24, -125)], "leg_l.R": [(0, -125), (24, -125)],
                        "spine": [(0, 30), (24, 30)], "head": [(0, -20), (24, -20)],
                        "arm_u.L": [(0, 50), (24, 50)], "arm_u.R": [(0, 50), (24, 50)],
                        "arm_l.L": [(0, 70), (24, 70)], "arm_l.R": [(0, 70), (24, 70)]},
                   {"hips": [(0, crouch_drop, 0.05), (24, crouch_drop, 0.05)]}),
        "Rant": (24, {"arm_u.L": [(0, 70, 0, 10), (6, 130, 0, 20), (12, 70, 0, 10), (18, 120, 0, 25), (24, 70, 0, 10)],
                      "arm_u.R": [(0, 120, 0, -20), (6, 70, 0, -10), (12, 130, 0, -25), (18, 70, 0, -10), (24, 120, 0, -20)],
                      "arm_l.L": [(0, 40), (6, 80), (12, 40), (18, 85), (24, 40)],
                      "arm_l.R": [(0, 80), (6, 40), (12, 85), (18, 40), (24, 80)],
                      "head": [(0, 0, 10), (6, -8, -10), (12, 0, 10), (18, -8, -10), (24, 0, 10)],
                      "spine": [(0, 6), (12, 10), (24, 6)]},
                 {"hips": [(0, 0, 0), (6, 0.03, 0), (12, 0, 0), (18, 0.03, 0), (24, 0, 0)]}),
    }


def bake_actions(arm_obj, h):
    bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"
    ad = arm_obj.animation_data_create()
    for aname, (length, rots, locs) in anims(h).items():
        act = bpy.data.actions.new(aname)
        act.use_fake_user = True
        ad.action = act
        for pb in arm_obj.pose.bones:
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (0, 0, 0)
            pb.location = (0, 0, 0)
        keyed = set()
        for bone, keys in rots.items():
            pb = arm_obj.pose.bones[bone]
            for k in keys:
                f, rx = k[0], k[1]
                ry = k[2] if len(k) > 2 else 0
                rz = k[3] if len(k) > 3 else 0
                pb.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
                pb.keyframe_insert("rotation_euler", frame=f)
            keyed.add(bone)
        for bone, keys in locs.items():
            pb = arm_obj.pose.bones[bone]
            for k in keys:
                f, dy, dz = k[0], k[1], k[2]
                dx = k[3] if len(k) > 3 else 0.0
                pb.location = (dx, dy, dz)  # bone-local: Y along the (vertical) hips bone, Z = front, X = side
                pb.keyframe_insert("location", frame=f)
        # key every other bone at rest at both ends, so actions never inherit stray poses
        for pb in arm_obj.pose.bones:
            if pb.name not in keyed:
                pb.rotation_euler = (0, 0, 0)
                pb.keyframe_insert("rotation_euler", frame=0)
                pb.keyframe_insert("rotation_euler", frame=length)
            if pb.name not in locs:
                pb.location = (0, 0, 0)
                pb.keyframe_insert("location", frame=0)
                pb.keyframe_insert("location", frame=length)
        track = ad.nla_tracks.new()
        track.name = aname
        track.strips.new(aname, 0, act)
        ad.action = None
    for pb in arm_obj.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)


def build_one(key):
    spec = CAST[key]
    K.reset()
    mb, sk = body(spec)
    _strip_none(mb)
    tris = K.check_budget(mb, "character", spec["name"])
    mesh_obj = mb.build(palette_snap=True)
    arm = make_armature(sk, spec["name"])
    mesh_obj.parent = arm
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    bake_actions(arm, spec.get("h", 1.0))
    K.export_glb("char_" + key + ".glb", animations=True)
    return tris


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for key in CAST:
        if argv and key not in argv:
            continue
        build_one(key)
    K.print_report()
