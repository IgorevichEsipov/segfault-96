"""Renders pre-rendered dialog portraits (96x96) of each character's head from the GLBs.
Workbench engine, flat vertex-colour lighting, then 15-bit quantised.
Run:  blender -b -P tools/blender/render_portraits.py   (after build_characters.py)"""
import os, sys, math
import bpy
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps1kit as K  # noqa: E402

BG = {"dev": (0.2, 0.35, 0.45), "boss": (0.55, 0.15, 0.12), "linda": (0.4, 0.25, 0.45),
      "gary": (0.12, 0.3, 0.18), "priya": (0.55, 0.45, 0.15), "frank": (0.3, 0.3, 0.33)}
HEAD_H = {"dev": 1.62, "boss": 1.72, "linda": 1.58, "gary": 1.62, "priya": 1.51, "frank": 1.59}
OUT = os.path.join(K.ROOT, "assets", "portraits")


def spec_name(key):
    return {"dev": "Dev", "boss": "Boss", "linda": "Linda", "gary": "Gary", "priya": "Priya", "frank": "Frank"}[key]


def render(key):
    K.reset()
    bpy.ops.import_scene.gltf(filepath=os.path.join(K.MODELS, "char_%s.glb" % key))
    sc = bpy.context.scene
    for o in list(sc.objects):
        if o.type == "ARMATURE":
            o.data.pose_position = "REST"   # importer leaves the last action applied
            if o.animation_data:
                o.animation_data.action = None
        elif o.type == "MESH" and not o.name.lower().startswith(key[:3]) and o.name != spec_name(key):
            o.hide_render = True             # bone-shape helper meshes from the importer
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "VERTEX"
    sh.show_specular_highlight = False
    sc.display.render_aa = "OFF"
    sc.render.resolution_x = sc.render.resolution_y = 96
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = BG[key]
    sh.background_type = "WORLD"
    sc.view_settings.view_transform = "Standard"
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 85
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    h = HEAD_H[key]
    # Godot (x, y, z) -> Blender (x, -z, y); look at the face from slightly left and above
    target = Vector((0, 0, h))
    cam.location = Vector((0.35, -1.25, h + 0.12))
    d = target - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, key + ".png")
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    px = list(img.pixels)
    for i in range(len(px)):
        if i % 4 != 3:
            px[i] = round(px[i] * 31.0) / 31.0   # 15-bit colour
    img.pixels = px
    img.save()
    print("portrait", path)


if __name__ == "__main__":
    for k in ["dev", "boss", "linda", "gary", "priya", "frank"]:
        render(k)
