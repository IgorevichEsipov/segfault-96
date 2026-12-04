class_name Office
extends Node
## One level of the office. Owns the 320x240 world viewport + post pass, the fixed/rail
## camera system, level state (deadline, items, effects, catches), interactions, and the CRT
## desktop (rendered live onto Dev's monitor and shown full-screen when seated).

const WORLD_RES := Vector2i(320, 240)
const INDOOR_FOG := [Color(0.16, 0.17, 0.2), 8.0, 22.0]
const OUTDOOR_FOG := [Color(0.62, 0.68, 0.74), 9.0, 34.0]

var world_vp: SubViewport
var view: TextureRect
var post_mat: ShaderMaterial
var world: OfficeWorld
var cam: Camera3D
var env: Environment
var player: Player
var zone: Dictionary = {}
var cam_override := false
var shake := 0.0
var level_index := 1
var level: Dictionary = {}

# CRT desktop
var desk_vp: SubViewport
var desk_container: SubViewportContainer
var desktop: Desktop
var screen_mat: ShaderMaterial

# level state
var state := "office"          # office | crt | transition | dialog | over
var time_total := 360.0
var time_left := 360.0
var items := {"duck": 0, "floppy": 0}
var effects := {}               # effect -> seconds left
var bonus_hints := 0
var npc_hints := 0
var impossible_tasks: Array = []
var catches := 0
var dodges := 0
var penalties := 0.0
var bugs_fixed := 0
var bugs_total := 1
var build_green := false
var interactables: Array = []
var focus_interact: Dictionary = {}
var hud: Node = null
var _sat_once := false


func _ready() -> void:
	level = Game.load_level_data(level_index)
	time_total = float(level.get("time_limit", 360))
	time_left = time_total
	bugs_total = level.get("bugs", []).size()
	_build_desktop()
	_build_world()
	_build_interactables()
	if Game.args.has("autotest"):
		OfficeTests.run(self, Game.args.autotest)


# ------------------------------------------------------------------ construction
func _build_desktop() -> void:
	desk_container = SubViewportContainer.new()
	desk_container.stretch = true
	desk_container.size = Vector2(640, 480)
	desk_container.modulate.a = 0.0
	desk_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk_vp = SubViewport.new()
	desk_vp.size = Vector2i(640, 480)
	desk_vp.disable_3d = true
	desk_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	desk_vp.gui_disable_input = true
	desk_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	desk_container.add_child(desk_vp)
	desktop = Desktop.new()
	desktop.office = self
	desktop.level = level
	desktop.stand_up_requested.connect(exit_crt)
	desk_vp.add_child(desktop)
	screen_mat = PS1.material_for("screen").duplicate()
	screen_mat.set_shader_parameter("albedo_tex", desk_vp.get_texture())
	screen_mat.set_shader_parameter("use_texture", true)


func _build_world() -> void:
	world_vp = SubViewport.new()
	world_vp.size = WORLD_RES
	world_vp.own_world_3d = true
	world_vp.msaa_3d = Viewport.MSAA_DISABLED
	world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world_vp.audio_listener_enable_3d = true
	add_child(world_vp)
	view = TextureRect.new()
	view.texture = world_vp.get_texture()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	post_mat = ShaderMaterial.new()
	post_mat.shader = preload("res://shaders/post.gdshader")
	post_mat.set_shader_parameter("dither_on", bool(Game.settings.dither))
	view.material = post_mat
	add_child(view)
	add_child(desk_container)

	world = OfficeWorld.new()
	world.name = "World"
	world_vp.add_child(world)
	world.build(screen_mat)

	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	world.add_child(we)

	cam = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.05
	cam.far = 45.0
	world.add_child(cam)
	cam.current = true

	player = Player.new()
	player.cam = cam
	world.add_child(player)
	var sp: Dictionary = world.layout.player_spawn
	player.global_position = Vector3(sp.pos[0], 0.05, sp.pos[1])
	player.model.face_instant(Vector3(sin(deg_to_rad(sp.face)), 0, cos(deg_to_rad(sp.face))))
	_update_zone(true)
	_set_fog(INDOOR_FOG)


func _build_interactables() -> void:
	add_interactable(world.player_desk.interact_pos, 1.3, "Sit down and debug", enter_crt, "desk")


func add_interactable(pos: Vector3, radius: float, label: String, cb: Callable, id := "") -> Dictionary:
	var it := {"pos": pos, "radius": radius, "label": label, "cb": cb, "id": id, "enabled": true}
	interactables.append(it)
	return it


func _set_fog(f: Array) -> void:
	RenderingServer.global_shader_parameter_set("ps1_fog_color", f[0])
	RenderingServer.global_shader_parameter_set("ps1_fog_near", f[1])
	RenderingServer.global_shader_parameter_set("ps1_fog_far", f[2])
	env.background_color = f[0]


# ------------------------------------------------------------------ queries used by the IDE / HUD
func hint_level() -> int:
	var lvl := 1 + int(Game.save.books) + bonus_hints + npc_hints
	if nicotine_active():
		lvl += 1
	return lvl


func nicotine_active() -> bool:
	return effects.get("nicotine", 0.0) > 0.0


func impossible_pending() -> int:
	var n := 0
	for t in impossible_tasks:
		if not t.done:
			n += 1
	return n


func clock_text() -> String:
	var start: int = int(level.get("clock_start_min", 960))
	var m := start + int((1.0 - time_left / time_total) * 60.0)
	var h := (m / 60) % 24
	var ampm := "PM" if h >= 12 else "AM"
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, m % 60, ampm]


func apply_penalty(secs: float, why := "") -> void:
	time_left = maxf(1.0, time_left - secs)
	penalties += secs
	if hud:
		hud.popup("-%d s  %s" % [int(secs), why], Color(1, 0.4, 0.3))


func refund(secs: float) -> void:
	time_left += secs
	penalties = maxf(0.0, penalties - secs)
	if hud:
		hud.popup("+%d s restored" % int(secs), Color(0.5, 1, 0.5))


func on_bug_progress(fixed_count: int, _total: int, main_ok: bool) -> void:
	bugs_fixed = fixed_count
	build_green = main_ok


func on_task_answered() -> void:
	if hud:
		hud.popup("Task 'handled'", Color(0.7, 0.9, 1))


func level_submit(stats: Dictionary) -> void:
	print("[level] submitted ", stats, " time_left=", time_left)
	state = "over"


# ------------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	if state != "over":
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
	for k in effects.keys():
		effects[k] -= delta
		if effects[k] <= 0.0:
			effects.erase(k)
	if not cam_override:
		_update_zone(false)
		_track_camera(delta, false)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta)
		cam.h_offset = randf_range(-1, 1) * 0.03 * minf(shake, 1.0)
		cam.v_offset = randf_range(-1, 1) * 0.03 * minf(shake, 1.0)
	else:
		cam.h_offset = 0
		cam.v_offset = 0
	_find_focus()


func _unhandled_input(event: InputEvent) -> void:
	if state == "office" and event.is_action_pressed("interact"):
		if player.is_hidden():
			return
		if not focus_interact.is_empty():
			focus_interact.cb.call()
			get_viewport().set_input_as_handled()
	elif state == "crt" and event.is_action_pressed("cancel") and not desktop.is_busy():
		if not (get_viewport().gui_get_focus_owner() is LineEdit):
			exit_crt()


func _find_focus() -> void:
	focus_interact = {}
	if state != "office" or player.state != "walk":
		return
	var best := INF
	var pp := player.global_position
	for it in interactables:
		if not it.enabled:
			continue
		var d := Vector2(pp.x - it.pos.x, pp.z - it.pos.z).length()
		if d < it.radius and d < best:
			best = d
			focus_interact = it


func _update_zone(force: bool) -> void:
	var z := world.zone_at(player.global_position)
	if z.is_empty():
		return
	if force or z.id != zone.get("id", ""):
		var old_basis := cam.global_transform.basis
		var was_outdoor: bool = zone.get("outdoor", false)
		zone = z
		cam.global_position = _rail_pos() if z.rail != null else z.cam
		_track_camera(0.0, true)
		if not force:
			player.on_camera_cut(old_basis)
		if z.outdoor != was_outdoor or force:
			_set_fog(OUTDOOR_FOG if z.outdoor else INDOOR_FOG)
		Audio.set_music_mode(z.music)


## Rail cameras slide along with the player at a fixed offset (big open-plan rooms).
func _rail_pos() -> Vector3:
	var p: Vector3 = player.global_position + zone.rail
	p.y = zone.rail.y
	if zone.clamp != null:
		var r: Rect2 = zone.clamp
		p.x = clampf(p.x, r.position.x, r.end.x)
		p.z = clampf(p.z, r.position.y, r.end.y)
	p.x = clampf(p.x, -15.6, 15.6)
	p.z = clampf(p.z, -11.6, 11.6)
	return p


func _track_camera(delta: float, snap: bool) -> void:
	if zone.get("rail") != null and not snap:
		cam.global_position = cam.global_position.lerp(_rail_pos(), clampf(delta * 4.0, 0.0, 1.0))
	var target := player.global_position + Vector3(0, 0.9, 0)
	var desired := cam.global_transform.looking_at(target, Vector3.UP)
	if snap:
		cam.global_transform = desired
	else:
		var q := cam.global_transform.basis.get_rotation_quaternion().slerp(
			desired.basis.get_rotation_quaternion(), clampf(delta * 6.0, 0.0, 1.0))
		cam.global_transform = Transform3D(Basis(q), cam.global_position)


# ------------------------------------------------------------------ the CRT
func enter_crt() -> void:
	if state != "office":
		return
	state = "transition"
	cam_override = true
	var d: Dictionary = world.player_desk
	player.sit_at(d.sit_pos, d.sit_face)
	Audio.sfx("chair")
	var sc: Vector3 = d.screen_center
	var n: Vector3 = d.screen_normal
	var over_shoulder := Transform3D(Basis(), sc + n * 1.25 + Vector3(0, 0.45, 0)).looking_at(sc, Vector3.UP)
	var close := Transform3D(Basis(), sc + n * 0.26).looking_at(sc, Vector3.UP)
	var tw := create_tween()
	tw.tween_method(func(t): cam.global_transform = cam.global_transform.interpolate_with(over_shoulder, t),
		0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.15)
	tw.tween_callback(func(): player.model.visible = false)
	tw.tween_method(func(t): cam.global_transform = over_shoulder.interpolate_with(close, t),
		0.0, 1.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_show_desktop)


func _show_desktop() -> void:
	state = "crt"
	desk_container.modulate.a = 1.0
	desk_container.mouse_filter = Control.MOUSE_FILTER_STOP
	desk_vp.gui_disable_input = false
	desktop.active = true
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Audio.set_music_mode("muffled")
	Audio.sfx("crt_on")
	if not _sat_once:
		_sat_once = true
		desktop.open_app("mail")
		desktop.open_app("ide")


func exit_crt() -> void:
	if state != "crt":
		return
	state = "transition"
	desktop.active = false
	desk_vp.gui_disable_input = true
	desk_container.modulate.a = 0.0
	desk_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.sfx("chair")
	player.model.visible = true
	player.stand_up(world.player_desk.interact_pos)
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_callback(func():
		cam_override = false
		state = "office"
		zone = {}
		_update_zone(true))
