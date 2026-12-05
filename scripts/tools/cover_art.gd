class_name CoverArt
extends Node
## Renders the Steam store art with the game's own PS1 renderer (vertex snap, affine textures,
## 15-bit dither): the real office, Dev at his CRT, Mr. Kowalski looming behind him, and the logo.
##   godot --path . -- --start=cover            (all sizes)
##   godot --path . -- --start=cover --only=main_capsule
## Output: marketing/steam/<name>.png

const OUT_DIR := "res://marketing/steam"
const SCREEN_IMG := "res://marketing/steam/src/crt_screen.png"
const LOGO := "SEGFAULT '96"
const TAGLINE := "FIX THE BUG.  DODGE THE BOSS.  CLOCK OUT."
const BUBBLE := "WHERE'S MY BUILD?!"

## Steam capsule sizes. scale = output pixels per rendered PS1 pixel. logo = [x, y] (fraction of the
## image, the logo's top-left), mult = font size in multiples of the 11 px bitmap font.
## cam = [position, look-at, fov] in office coordinates.
const SPECS := [
	{"name": "main_capsule", "size": [1232, 706], "scale": 3, "logo": [0.045, 0.07], "mult": 9, "tag": 3,
		"bubble": 3, "cam": [[0.85, 1.5, 6.1], [-0.85, 1.1, 5.35], 66.0]},
	{"name": "header_capsule", "size": [920, 430], "scale": 2, "logo": [0.04, 0.07], "mult": 7, "tag": 2,
		"bubble": 2, "cam": [[0.85, 1.5, 6.1], [-0.75, 1.12, 5.35], 62.0]},
	{"name": "small_capsule", "size": [462, 174], "scale": 2, "logo": [0.05, 0.16], "mult": 4, "tag": 0,
		"bubble": 0, "cam": [[0.85, 1.5, 6.1], [-0.6, 1.25, 5.35], 56.0]},
	{"name": "vertical_capsule", "size": [748, 896], "scale": 3, "logo": [0.06, 0.05], "mult": 6, "tag": 2,
		"bubble": 2, "bubble_min": 0.17, "bubble_left": true, "cam": [[1.3, 2.5, 6.5], [-0.5, 0.82, 4.95], 64.0]},
	{"name": "library_capsule", "size": [600, 900], "scale": 3, "logo": [0.06, 0.05], "mult": 5, "tag": 2,
		"bubble": 2, "bubble_min": 0.16, "bubble_left": true, "cam": [[1.3, 2.5, 6.5], [-0.5, 0.82, 4.95], 66.0]},
	{"name": "library_hero", "size": [3840, 1240], "scale": 6, "logo": [], "mult": 0, "tag": 0,
		"bubble": 0, "cam": [[0.85, 1.5, 6.1], [-0.55, 1.15, 5.2], 52.0]},
	{"name": "library_logo", "size": [1280, 720], "scale": 1, "logo": [-1.0, -1.0], "mult": 15, "tag": 0,
		"bubble": 0, "cam": []},
	# Steam page background (store header backdrop)
	{"name": "page_background", "size": [1438, 810], "scale": 3, "logo": [0.04, 0.08], "mult": 8, "tag": 2,
		"bubble": 2, "cam": [[0.95, 1.55, 6.3], [-0.7, 1.1, 5.3], 58.0]},
]

var vp3d: SubViewport
var world: OfficeWorld
var cam: Camera3D
var boss: CharModel
var dev: CharModel


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	await _build_scene()
	var only: String = Game.args.get("only", "")
	for spec in SPECS:
		if only != "" and spec.name != only:
			continue
		await _render(spec)
	print("[cover] done")
	get_tree().quit()


func _build_scene() -> void:
	vp3d = SubViewport.new()
	vp3d.size = Vector2i(410, 235)
	vp3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp3d)
	var screen_mat: ShaderMaterial = PS1.material_for("screen").duplicate()
	var img := Image.load_from_file(ProjectSettings.globalize_path(SCREEN_IMG))
	if img:
		screen_mat.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(img))
		screen_mat.set_shader_parameter("use_texture", true)
		screen_mat.set_shader_parameter("tint", Color(1, 1, 1))
	world = OfficeWorld.new()
	vp3d.add_child(world)
	world.build(screen_mat)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.17, 0.2)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	world.add_child(we)
	RenderingServer.global_shader_parameter_set("ps1_fog_color", Color(0.16, 0.17, 0.2))
	RenderingServer.global_shader_parameter_set("ps1_fog_near", 7.0)
	RenderingServer.global_shader_parameter_set("ps1_fog_far", 20.0)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 45.0
	world.add_child(cam)
	cam.current = true
	# Dev, hard at work
	var sit: Vector3 = world.player_desk.sit_pos
	var face: Vector3 = world.player_desk.sit_face
	dev = CharModel.new().setup("char_dev")
	world.add_child(dev)
	dev.global_position = sit
	dev.face_instant(face)
	dev.play("Type")
	# ...and the boss, right behind him, mid-rant
	boss = CharModel.new().setup("char_boss")
	world.add_child(boss)
	boss.global_position = sit - face * 1.5 + Vector3(0.15, 0, 0)
	boss.face_instant((sit + face * 0.4) - boss.global_position)
	boss.play("Rant", 0.0)
	boss.anim.seek(0.3, true)
	dev.anim.seek(0.4, true)
	for i in 8:
		await RenderingServer.frame_post_draw


func _render(spec: Dictionary) -> void:
	var size := Vector2i(int(spec.size[0]), int(spec.size[1]))
	var sc: int = spec.scale
	var low := Vector2i(size.x / sc, size.y / sc)
	var transparent: bool = spec.cam.is_empty()
	var out := SubViewport.new()
	out.size = size
	out.transparent_bg = transparent
	out.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	out.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(out)
	var bubble_at := Vector2(-1, -1)
	var mouth := Vector2(-1, -1)
	if not transparent:
		vp3d.size = low
		RenderingServer.global_shader_parameter_set("ps1_snap_res", Vector2(low))
		var c: Array = spec.cam
		cam.fov = c[2]
		cam.global_position = Vector3(c[0][0], c[0][1], c[0][2])
		cam.look_at(Vector3(c[1][0], c[1][1], c[1][2]), Vector3.UP)
		# he rants at Dev, but plays to the camera a little
		var to_dev: Vector3 = (dev.global_position - boss.global_position).normalized()
		var to_cam: Vector3 = cam.global_position - boss.global_position
		to_cam.y = 0.0
		boss.face_instant(to_dev.lerp(to_cam.normalized(), 0.35))
		for i in 4:
			await RenderingServer.frame_post_draw
		var tr := TextureRect.new()
		tr.texture = vp3d.get_texture()
		tr.size = Vector2(size)
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var post := ShaderMaterial.new()
		post.shader = preload("res://shaders/post.gdshader")
		post.set_shader_parameter("src_res", Vector2(low))
		post.set_shader_parameter("dither_on", true)
		post.set_shader_parameter("vignette", Color(0.0, 0.0, 0.05, 0.55))
		tr.material = post
		out.add_child(tr)
		if int(spec.bubble) > 0:
			var head := boss.global_position + Vector3(0, 1.95, 0)
			if not cam.is_position_behind(head):
				bubble_at = cam.unproject_position(head) * float(sc)
				mouth = cam.unproject_position(boss.global_position + Vector3(0, 1.62, 0)) * float(sc)
	var art := Art.new()
	art.spec = spec
	art.size = Vector2(size)
	art.bubble_at = bubble_at
	art.mouth = mouth
	out.add_child(art)
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("%s/%s.png" % [OUT_DIR, spec.name])
	out.get_texture().get_image().save_png(path)
	print("[cover] wrote %s (%dx%d)" % [path, size.x, size.y])
	out.queue_free()


## The 2D layer: logo, tagline and the boss's speech balloon, all in the game's pixel font.
class Art extends Control:
	var spec: Dictionary
	var bubble_at := Vector2(-1, -1)
	var mouth := Vector2(-1, -1)

	func _draw() -> void:
		var f := WinTheme.font("ui_bold")
		var mult: int = spec.mult
		if mult > 0:
			var fs := 11 * mult
			var px := float(mult)            # one font pixel, in output pixels
			var w := f.get_string_size(LOGO, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := Vector2(spec.logo[0] * size.x, spec.logo[1] * size.y)
			if spec.logo[0] < 0.0:           # centred (library logo)
				p = Vector2((size.x - w) / 2.0, (size.y - fs) / 2.0)
			var base := p + Vector2(0, fs * 0.75)
			# chunky outline, a deep red drop shadow, then the yellow face (like the title screen)
			for dx in [-2, -1, 0, 1, 2]:
				for dy in [-2, -1, 0, 1, 2]:
					draw_string(f, base + Vector2(dx, dy) * px * 0.5 + Vector2(px, px) * 1.6, LOGO,
						HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color8(20, 0, 0))
			draw_string(f, base + Vector2(px, px) * 1.6, LOGO, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color8(140, 0, 0))
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					draw_string(f, base + Vector2(dx, dy) * px * 0.5, LOGO, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color8(20, 0, 0))
			draw_string(f, base, LOGO, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color8(255, 220, 60))
			# a lighter top half: cheap 90s bevel
			var tag_mult: int = spec.tag
			if tag_mult > 0:
				var tfs := 11 * tag_mult
				var tp := base + Vector2(px * 1.5, px * 4.0 + tfs)
				var tw := f.get_string_size(TAGLINE, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x
				draw_rect(Rect2(tp + Vector2(-tag_mult * 4, -tfs * 0.95), Vector2(tw + tag_mult * 8, tfs * 1.3)),
					Color(0.0, 0.0, 0.08, 0.72))
				draw_string(f, tp + Vector2(tag_mult, tag_mult), TAGLINE, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color(0, 0, 0))
				draw_string(f, tp, TAGLINE, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color8(120, 255, 180))
		if bubble_at.x >= 0.0:
			_bubble(f, int(spec.bubble))

	func _bubble(f: Font, m: int) -> void:
		var fs := 11 * m
		var tw := f.get_string_size(BUBBLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pad := 5.0 * m
		var r := Rect2(bubble_at + Vector2(-tw * 0.15, -fs * 2.9), Vector2(tw + pad * 2, fs + pad * 2))
		if spec.get("bubble_left", false):   # beside his head, on the open side of the frame
			r.position = Vector2(mouth.x - r.size.x - 6.0 * m, mouth.y - r.size.y - 9.0 * m)
		r.position.x = clampf(r.position.x, 8.0, size.x - r.size.x - 8.0)
		r.position.y = maxf(r.position.y, maxf(10.0, float(spec.get("bubble_min", 0.0)) * size.y))
		# tail from the balloon's bottom edge down to his mouth, stopping just short of it
		var tip := mouth.lerp(Vector2(r.get_center().x, r.end.y), 0.25)
		var bx := clampf(tip.x, r.position.x + r.size.x * 0.15, r.end.x - r.size.x * 0.25)
		var tail := PackedVector2Array([Vector2(bx - 7 * m, r.end.y - 1), Vector2(bx + 7 * m, r.end.y - 1), tip])
		draw_rect(r.grow(m), Color(0, 0, 0))
		draw_colored_polygon(PackedVector2Array([tail[0] + Vector2(-m * 1.5, 0), tail[1] + Vector2(m * 1.5, 0), tail[2] + Vector2(0, m * 2)]), Color(0, 0, 0))
		draw_rect(r, Color(1, 1, 0.96))
		draw_colored_polygon(tail, Color(1, 1, 0.96))
		draw_string(f, r.position + Vector2(pad, pad + fs * 0.78), BUBBLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color8(180, 0, 0))
