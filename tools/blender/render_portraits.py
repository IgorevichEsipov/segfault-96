"""Renders pre-rendered dialog portraits (96x96) of each character's head from the GLBs.
Workbench engine, flat vertex-colour lighting, then 15-bit quantised.
Run:  blender -b -P tools/blender/render_portraits.py   (after import_ps1_pack.py and build_pack_cast.py)"""
import os, sys, math
import bpy
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps1kit as K  # noqa: E402

BG = {"earl": (0.3, 0.32, 0.3), "steve": (0.25, 0.3, 0.5), "dev": (0.2, 0.35, 0.45), "boss": (0.55, 0.15, 0.12), "linda": (0.4, 0.25, 0.45),
      "gary": (0.12, 0.3, 0.18), "priya": (0.55, 0.45, 0.15), "frank": (0.3, 0.3, 0.33),
      "chang": (0.24, 0.3, 0.5), "vlad": (0.32, 0.12, 0.12), "brad": (0.3, 0.45, 0.6), "dameon": (0.45, 0.22, 0.55)}
HEAD_H = {"dev": 1.62, "boss": 1.65, "linda": 1.60, "gary": 1.67, "priya": 1.51, "frank": 1.59, "steve": 1.63, "earl": 1.61,
          "chang": 1.6, "vlad": 1.63, "brad": 1.66, "dameon": 1.63}
OUT = os.path.join(K.ROOT, "assets", "portraits")
CAM_DY = {"priya": -0.09}   # per-character camera height tweak (her bangs hide her eyes from above)


def spec_name(key):
    return {"dev": "Dev", "boss": "Boss", "linda": "Linda", "gary": "Gary", "priya": "Priya", "frank": "Frank",
            "steve": "Steve", "earl": "Earl", "chang": "Chang", "vlad": "Vlad", "brad": "Brad", "dameon": "Dameon"}[key]


def head_height(sc):
    """Face height of the current model, measured from its rest-pose mesh: the top of the head
    (hair or hat included) minus a little, so the camera frames the face, not the scalp."""
    top = None
    dg = bpy.context.evaluated_depsgraph_get()
    for o in sc.objects:
        if o.type != "MESH" or o.hide_render:
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        for v in me.vertices:
            z = (ev.matrix_world @ v.co).z
            top = z if top is None else max(top, z)
        ev.to_mesh_clear()
    return None if top is None else top - 0.16


def render(key):
    K.reset()
    bpy.ops.import_scene.gltf(filepath=os.path.join(K.MODELS, "char_%s.glb" % key))
    sc = bpy.context.scene
    for o in list(sc.objects):
        if o.type == "ARMATURE":
            o.data.pose_position = "REST"   # importer leaves the last action applied
            if o.animation_data:
                o.animation_data.action = None
        elif o.type == "MESH" and o.name.startswith("Icosphere"):
            o.hide_render = True             # bone-shape helper meshes from the importer
    # EEVEE with node materials: vertex colour x (face texture), so painted faces show up
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    sc.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "BLENDER_EEVEE_NEXT"
    col_name = "Col"
    for o in sc.objects:
        if o.type == "MESH" and not o.hide_render and o.data.color_attributes:
            col_name = o.data.color_attributes[0].name   # importer may rename COLOR_0
    for mat in bpy.data.materials:
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = col_name
        col = vc.outputs["Color"]
        name = mat.name.split(".")[0]
        if name.startswith("tex_"):
            img_path = os.path.join(K.TEXTURES, name[4:] + ".png")
            if os.path.exists(img_path):
                tex = nt.nodes.new("ShaderNodeTexImage")
                tex.image = bpy.data.images.load(img_path)
                tex.interpolation = "Closest"
                mix = nt.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 1.0
                nt.links.new(col, mix.inputs[6])
                nt.links.new(tex.outputs["Color"], mix.inputs[7])
                col = mix.outputs[2]
        nt.links.new(col, bsdf.inputs["Color"])
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(55), 0, math.radians(25))
    sc.collection.objects.link(sun)
    sc.render.resolution_x = sc.render.resolution_y = 96
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.render.filter_size = 0.0
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (*BG[key], 1.0)
    bg.inputs["Strength"].default_value = 1.0
    sc.view_settings.view_transform = "Standard"
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 85
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    h = head_height(sc) or HEAD_H[key]
    # Godot (x, y, z) -> Blender (x, -z, y); look at the face from slightly left and above
    dy = CAM_DY.get(key, 0.0)
    target = Vector((0, 0, h + dy * 0.4))
    cam.location = Vector((0.35, -1.25, h + 0.12 + dy))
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
    print("portrait", path, "face height %.2f" % h)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for k in ["dev", "boss", "linda", "gary", "priya", "frank", "steve", "earl", "chang", "vlad", "brad", "dameon"]:
        if not argv or k in argv:
            render(k)
