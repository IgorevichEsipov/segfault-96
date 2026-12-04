class_name Office
extends Node
## One level of the office: owns the 320x240 world viewport, the fixed-camera system and
## (in later milestones) the level flow, boss, pickups, HUD, dialog and the CRT desktop.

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
var cam_override := false     # true while a cutscene / CRT push-in owns the camera
var shake := 0.0
var level_index := 1


func _ready() -> void:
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

	world = OfficeWorld.new()
	world.name = "World"
	world_vp.add_child(world)
	world.build(null)

	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	world.add_child(we)

	cam = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.08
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

	if Game.args.has("autotest"):
		OfficeTests.run(self, Game.args.autotest)


func _set_fog(f: Array) -> void:
	RenderingServer.global_shader_parameter_set("ps1_fog_color", f[0])
	RenderingServer.global_shader_parameter_set("ps1_fog_near", f[1])
	RenderingServer.global_shader_parameter_set("ps1_fog_far", f[2])
	env.background_color = f[0]


func _process(delta: float) -> void:
	if not cam_override:
		_update_zone(false)
		_track_camera(delta, false)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta)
		cam.h_offset = randf_range(-1, 1) * 0.02 * minf(shake, 1.0)
		cam.v_offset = randf_range(-1, 1) * 0.02 * minf(shake, 1.0)
	else:
		cam.h_offset = 0
		cam.v_offset = 0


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
