class_name Player
extends CharacterBody3D
## Dev. Camera-relative (or tank) movement under fixed cameras, stamina + lungs, hiding, sitting.

const WALK_SPEED := 2.1
const RUN_SPEED := 4.4
const GRAVITY := 20.0

var model: CharModel
var cam: Camera3D
var state := "walk"          # walk | sit | hide | smoke | busy | caught
var stamina := 100.0
var lungs := 100.0
var exhausted := false
var speed_mult := 1.0
var noise_radius := 0.0
var is_running := false
var hidden_spot: Dictionary = {}
var _held_basis := Basis.IDENTITY
var _holding := false
var _cough_timer := 0.0
var _step_timer := 0.0
var tank_controls := false
var autopilot := Vector3.ZERO   # used by automated tests: world-space move dir
var autopilot_run := false
var _work_t := 0.0
const WORK_ANIMS := [["Type", 0.55], ["Click", 0.33], ["Think", 0.12]]

signal coughed


func _ready() -> void:
	collision_layer = OfficeWorld.LAYER_PLAYER
	collision_mask = OfficeWorld.LAYER_WORLD | OfficeWorld.LAYER_NPC | OfficeWorld.LAYER_DOOR
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	model = CharModel.new().setup("char_" + Hero.id())
	add_child(model)
	model.play("Idle")
	tank_controls = bool(Game.settings.tank_controls)


func max_stamina() -> float:
	return 35.0 + 65.0 * lungs / 100.0


## Called by the office when the fixed camera cuts: keep the old mapping while the stick is held
## (classic survival-horror trick so you don't walk back through the cut).
func on_camera_cut(old_cam_basis: Basis) -> void:
	if _input_vec().length() > 0.2:
		_held_basis = old_cam_basis
		_holding = true


func _input_vec() -> Vector2:
	if autopilot != Vector3.ZERO:
		return Vector2(1, 0)
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0
	if state == "sit":
		_tick_work(delta)
	match state:
		"walk":
			_walk(delta)
		_:
			velocity.x = 0
			velocity.z = 0
			noise_radius = 0.0
			is_running = false
			_regen(delta)
	if state == "walk" or state == "busy":
		move_and_slide()


func _regen(delta: float) -> void:
	stamina = minf(stamina + 14.0 * delta, max_stamina())
	if exhausted and stamina > 30.0:
		exhausted = false


func _walk(delta: float) -> void:
	var iv := _input_vec()
	var dir := Vector3.ZERO
	if autopilot != Vector3.ZERO:
		dir = autopilot.normalized()
	elif tank_controls:
		model.rotation.y -= iv.x * 3.2 * delta
		var fwd := Vector3(sin(model.rotation.y), 0, cos(model.rotation.y))
		dir = fwd * -iv.y
	else:
		if iv.length() < 0.2:
			_holding = false
		var b := _held_basis if _holding else (cam.global_transform.basis if cam else Basis.IDENTITY)
		var fwd := -b.z
		fwd.y = 0
		fwd = fwd.normalized()
		var right := b.x
		right.y = 0
		right = right.normalized()
		dir = right * iv.x + fwd * -iv.y
		if dir.length() > 1.0:
			dir = dir.normalized()
	var want_run := (Input.is_action_pressed("run") or autopilot_run) and dir.length() > 0.2
	is_running = want_run and not exhausted and stamina > 0.0
	var spd := (RUN_SPEED if is_running else WALK_SPEED) * speed_mult
	if lungs < 50.0:
		spd *= 0.9
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if is_running:
		stamina -= 24.0 * delta
		if stamina <= 0.0:
			stamina = 0.0
			exhausted = true
	else:
		_regen(delta)
	stamina = minf(stamina, max_stamina())
	var moving := dir.length() > 0.1
	noise_radius = ((7.5 if is_running else 2.2) if moving else 0.0) * Progress.noise_mult()
	if moving:
		if not tank_controls or autopilot != Vector3.ZERO:
			model.face_dir(dir, delta, 12.0)
		model.play("Run" if is_running else "Walk", (1.25 if is_running else 1.1) * speed_mult)
		_step_timer -= delta * spd
		if _step_timer <= 0.0:
			_step_timer = 0.95
			Audio.sfx("step", -10.0 if not is_running else -4.0, randf_range(0.9, 1.1))
	else:
		model.play("Idle")
	# Heavy smokers cough when running — only kicks in once lungs are actually bad.
	if is_running and lungs < 50.0:
		_cough_timer -= delta
		if _cough_timer <= 0.0:
			_cough_timer = randf_range(2.5, 5.0) * (0.5 + lungs / 100.0)
			Audio.sfx("cough", -2.0, randf_range(0.9, 1.1))
			noise_radius = 10.0
			coughed.emit()


## Seated: randomly alternate between typing, mouse clicking and thinking, at varying tempo,
## so Dev looks like he's actually working at the PC.
func _tick_work(delta: float) -> void:
	_work_t -= delta
	if _work_t > 0.0:
		return
	var r := randf()
	var pick: String = WORK_ANIMS[0][0]
	for w in WORK_ANIMS:
		r -= w[1]
		if r <= 0.0:
			pick = w[0]
			break
	model.play(pick, randf_range(0.8, 1.35), 0.25)
	_work_t = randf_range(1.2, 2.6) if pick != "Think" else randf_range(2.0, 3.5)


func sit_at(pos: Vector3, face: Vector3) -> void:
	state = "sit"
	global_position = pos
	model.face_instant(face)
	model.play("Type", 1.0, 0.1)
	_work_t = randf_range(1.5, 3.0)
	_set_collide(false)


func stand_up(pos: Vector3) -> void:
	state = "walk"
	global_position = pos
	model.play("Idle", 1.0, 0.1)
	_set_collide(true)


func hide_in(spot: Dictionary) -> void:
	state = "hide"
	hidden_spot = spot
	global_position = spot.pos
	if spot.has("face"):
		model.face_instant(spot.face)
	model.play("Crouch", 1.0, 0.1)
	model.visible = spot.kind in ["desk", "plant"]
	_set_collide(false)


func unhide() -> void:
	var spot := hidden_spot
	hidden_spot = {}
	state = "walk"
	model.visible = true
	_set_collide(true)
	if spot.has("exit"):
		global_position = spot.exit


func _set_collide(on: bool) -> void:
	collision_layer = OfficeWorld.LAYER_PLAYER if on else 0
	collision_mask = (OfficeWorld.LAYER_WORLD | OfficeWorld.LAYER_NPC | OfficeWorld.LAYER_DOOR) if on else 0


func is_hidden() -> bool:
	return state == "hide"

