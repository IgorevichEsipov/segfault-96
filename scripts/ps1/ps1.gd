class_name PS1
extends RefCounted
## Turns Blender-exported models into PS1-shaded nodes.
## Blender material names map to shader setups:
##   vc          vertex colour only
##   tex_<name>  res://assets/textures/<name>.png (nearest, affine)
##   emit_*      self-lit (light panels, LEDs)
##   screen      CRT screen (self-lit; gets the desktop texture on the player's PC)

const SHADER := preload("res://shaders/ps1.gdshader")
const MODEL_DIR := "res://assets/models/"

static var _mat_cache := {}
static var _scene_cache := {}


static func material_for(mat_name: String) -> ShaderMaterial:
	if _mat_cache.has(mat_name):
		return _mat_cache[mat_name]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if mat_name.begins_with("tex_"):
		var path := "res://assets/textures/%s.png" % mat_name.substr(4)
		if ResourceLoader.exists(path):
			m.set_shader_parameter("albedo_tex", load(path))
			m.set_shader_parameter("use_texture", true)
	elif mat_name.begins_with("emit_"):
		m.set_shader_parameter("emission", 1.0)
		m.set_shader_parameter("fog_amount", 0.6)
	elif mat_name == "screen":
		m.set_shader_parameter("emission", 1.0)
		m.set_shader_parameter("affine", false)
		m.set_shader_parameter("tint", Color(0.1, 0.18, 0.16))  # idle dark glass; live screens use white
	_mat_cache[mat_name] = m
	return m


static func clean_name(n: String) -> String:
	# Godot may suffix duplicates ("tex_wall_001"); strip numeric suffixes
	var parts := n.split("_")
	if parts.size() > 1 and parts[-1].is_valid_int():
		parts.remove_at(parts.size() - 1)
		return "_".join(parts)
	return n


## Replace every surface material under `node` with the PS1 equivalent.
static func apply(node: Node, overrides := {}) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var src := mesh.surface_get_material(i)
			var n := clean_name(src.resource_name) if src else "vc"
			if n == "":
				n = "vc"
			var mat: Material = overrides.get(n, material_for(n))
			mi.set_surface_override_material(i, mat)


## Give a node its own copies of its materials so per-instance params (flash, tint) work.
static func make_unique(node: Node) -> Array:
	var mats := []
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m:
				m = m.duplicate()
				mi.set_surface_override_material(i, m)
				mats.append(m)
	return mats


static func set_param(mats: Array, param: String, value) -> void:
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter(param, value)


## Instance a model from assets/models with PS1 materials applied.
static func model(model_name: String, overrides := {}) -> Node3D:
	var path := MODEL_DIR + model_name + ".glb"
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path)
	var ps: PackedScene = _scene_cache[path]
	if ps == null:
		push_error("missing model " + path)
		return Node3D.new()
	var n: Node3D = ps.instantiate()
	n.name = model_name
	apply(n, overrides)
	return n


## Local-space AABB of all meshes under `root`.
static func local_aabb(root: Node3D) -> AABB:
	var first := true
	var box := AABB()
	var inv := root.global_transform.affine_inverse() if root.is_inside_tree() else Transform3D.IDENTITY
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = _rel_xform(root, mi)
		var b: AABB = xf * mi.mesh.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


static func _rel_xform(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
