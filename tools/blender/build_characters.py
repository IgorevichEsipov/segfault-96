"""Builds the six rigged characters (Dev, Boss, Linda, Gary, Priya, Frank).

Bodies come from human_body.py (lofted, smoothly skinned, painted faces). All characters
share one 11-bone skeleton and one animation set:
    Idle, Walk, Run, Talk, Sit, Type, Smoke, Crouch, Rant
Run:  blender -b -P tools/blender/build_characters.py [-- dev boss]
"""
import os, sys, math
import bpy
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps1kit as K  # noqa: E402

FPS = 24


# Bodies, faces and the cast live in human_body.py (v2: rounded, smoothly skinned, textured faces).
from human_body import body, CAST  # noqa: E402
import human_body as HB  # noqa: E402

# these cast members use the PS1 office pack models (tools/blender/import_ps1_pack.py)
PACK_CHARACTERS = {"boss", "linda", "gary", "dev", "priya", "frank"}   # all built pack-style now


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
        "head": [(0, 10), (12, 13), (24, 10)], "spine": [(0, 12), (24, 12)],   # lean in to the monitor
    })
    # working at the PC, right hand on the mouse: two quick clicks per cycle, a little drag
    click = dict(sit)
    click.update({
        "spine": [(0, 11), (24, 11)],
        "head": [(0, 9, -5, 0), (12, 10, -7, 0), (24, 9, -5, 0)],
        "arm_u.L": [(0, 38, 0, 4), (24, 38, 0, 4)], "arm_l.L": [(0, 56), (24, 56)],
        "arm_u.R": [(0, 34, 0, 13), (6, 36, 0, 16), (12, 34, 0, 12), (18, 37, 0, 15), (24, 34, 0, 13)],
        "arm_l.R": [(0, 58), (2, 65), (4, 58), (6, 65), (8, 58), (16, 58), (18, 64), (20, 58), (24, 58)],
    })
    # stuck on the bug: lean back, hand on chin, look around the screen
    think = dict(sit)
    think.update({
        "spine": [(0, -4), (48, -2), (96, -4)],
        "head": [(0, -6, 10, 4), (48, -4, -8, 0), (96, -6, 10, 4)],
        "arm_u.R": [(0, 68, 0, -24), (96, 68, 0, -24)], "arm_l.R": [(0, 128), (96, 128)],
        "arm_u.L": [(0, 22, 0, 6), (96, 22, 0, 6)], "arm_l.L": [(0, 75), (96, 75)],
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
        "Click": (24, click, {"hips": [(0, sit_drop, 0), (24, sit_drop, 0)]}),
        "Think": (96, think, {"hips": [(0, sit_drop, 0), (96, sit_drop, 0)]}),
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
    mb, sk = body(spec, key)
    tris = K.check_budget(mb, "character", spec["name"])
    mesh_obj = mb.build(palette_snap=True, merge=True)
    HB.finish_texture(mesh_obj, key)   # Cycles AO bake onto the painted atlas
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
        if key in PACK_CHARACTERS and not argv:
            continue   # rigged from the PS1 office pack by import_ps1_pack.py
        build_one(key)
    K.print_report()
