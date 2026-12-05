class_name Boss
extends CharacterBody3D
## Mr. Kowalski. Patrols a waypoint graph (random choices), sees with a vision cone blocked by
## cubicle walls, hears running/coughing, investigates, chases, rants, and periodically
## re-enters from the elevator with a fresh absurd deadline.

signal caught_player
signal dodged
signal elevator_arrived(line: String)
signal stopped_by_desk

const EYE_H := 1.25
var office: Node
var world: OfficeWorld
var player: Player
var model: CharModel
var bubble: Label3D
var cfg: Dictionary = {}
var state := "offstage"      # offstage | arriving | patrol | pause | investigate | chase | rant | chat | leaving
var detection := 0.0
var peak := 0.0
var path: PackedVector3Array = []
var cur_wp := 0
var prev_wp := -1
var target := Vector3.ZERO
var pause_t := 0.0
var state_t := 0.0
var elevator_timer := 12.0
var immunity := 0.0
var hold_secs := 0.0
var steps: AudioStreamPlayer3D
var _step_from := Vector3.ZERO
var last_seen := Vector3.ZERO
var sees_player := false
var meeting_t := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var walk_speed := 1.5
var chase_speed := 2.6
var fury := false         # set by the office when patience is Furious or worse
var _cued := false
# stuck watchdog: if he hasn't really moved for a few seconds he re-routes, then relocates
var _watch_t := 0.0
var _watch_pos := Vector3.ZERO
var stuck_count := 0
const MOVING_STATES := ["arriving", "patrol", "investigate", "chase", "meeting", "to_desk", "walk_off", "to_meeting"]
const MEET_SPOT := Vector3(6.3, 0, -9.5)            # head of the conference table
const MEET_ROOM := Rect2(1.0, -12.0, 7.0, 5.0)      # conference room (x, z)
var meeting_left := 0.0


func setup(o: Node, w: OfficeWorld, p: Player, level_cfg: Dictionary) -> void:
	office = o
	world = w
	player = p
	cfg = level_cfg
	walk_speed = float(cfg.get("speed", 1.5)) * Hero.boss_speed()
	chase_speed = float(cfg.get("chase_speed", 2.6)) * Hero.boss_speed()
	rng.randomize()


func _ready() -> void:
	collision_layer = OfficeWorld.LAYER_BOSS
	collision_mask = OfficeWorld.LAYER_WORLD   # not LAYER_DOOR: he can never be trapped behind the elevator doors
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = CharModel.new().setup("char_boss")
	add_child(model)
	bubble = Label3D.new()
	bubble.font = WinTheme.font("ui_bold")
	bubble.font_size = 22
	bubble.pixel_size = 0.012
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	bubble.no_depth_test = true
	bubble.outline_size = 6
	bubble.position.y = 2.15
	bubble.modulate = Color(1, 0.9, 0.2)
	add_child(bubble)
	# his footsteps, positional: you hear him coming before you see him
	steps = AudioStreamPlayer3D.new()
	steps.stream = load("res://audio/sfx/step.ogg")
	steps.bus = "SFX"
	steps.unit_size = 3.0
	steps.max_distance = 16.0
	steps.volume_db = -2.0
	steps.position = Vector3(0, 0.1, 0)
	add_child(steps)
	visible = false
	global_position = Vector3(0, -50, 0)


func view_range() -> float:
	var r := float(cfg.get("view_range", 8.0))
	if office.headphones_stealth():
		r *= 0.55
	return r


func hear_mult() -> float:
	return (0.5 if office.headphones_stealth() else 1.0) * (office.day_events.hear_mult() if office.day_events else 1.0)


func forward() -> Vector3:
	return Vector3(sin(model.rotation.y), 0, cos(model.rotation.y))


# ------------------------------------------------------------------ perception
func _perceive(delta: float) -> void:
	sees_player = false
	if immunity > 0.0:
		immunity -= delta
		detection = maxf(0.0, detection - delta)
		return
	var p_state := player.state
	var to_p := player.global_position - global_position
	to_p.y = 0
	var dist := to_p.length()
	if p_state == "walk" or p_state == "smoke" or p_state == "hack":
		var rng_v := view_range()
		var in_cone := dist < rng_v and forward().angle_to(to_p.normalized()) < deg_to_rad(float(cfg.get("fov", 70)) * 0.5)
		if dist < 1.3:
			in_cone = true
		if in_cone and _line_of_sight():
			sees_player = true
			last_seen = player.global_position
			var closeness := 1.0 - dist / rng_v
			var rate := 0.55 + 1.6 * closeness
			if player.is_running:
				rate *= 1.4
			if p_state == "smoke":
				rate *= 1.3
			elif p_state == "hack":
				rate *= Hero.hack_visibility()
			detection += rate * delta * float(cfg.get("detect_mult", 1.0)) * Progress.detect_mult()
			if detection > 0.4 and not _cued:
				_cued = true
				Audio.sfx("suspicion", -10.0, 1.2)   # audible warning before it's too late
		elif player.noise_radius > 0.0 and dist < player.noise_radius * hear_mult():
			detection += 0.12 * delta
			if state == "patrol" or state == "pause":
				_investigate(player.global_position)
	if not sees_player:
		detection -= 0.3 * delta
		if detection < 0.15:
			_cued = false
	detection = clampf(detection, 0.0, 1.05)
	peak = maxf(peak, detection)
	if detection <= 0.0 and peak > 0.45:
		peak = 0.0
		dodged.emit()
	elif detection <= 0.0:
		peak = 0.0
	if detection >= 1.0 and state != "rant":
		_catch()


func _line_of_sight() -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, EYE_H, 0)
	var to := player.global_position + Vector3(0, 1.0, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, OfficeWorld.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	return hit.is_empty()


# ------------------------------------------------------------------ states
func _physics_process(delta: float) -> void:
	if not visible and state != "offstage":
		return
	state_t += delta
	if visible and steps and global_position.distance_to(_step_from) > (0.75 if state == "chase" else 0.62):
		_step_from = global_position
		steps.pitch_scale = randf_range(0.8, 0.95)     # heavier than yours
		steps.play()
	match state:
		"offstage":
			elevator_timer -= delta
			if elevator_timer <= 0.0:
				arrive_by_elevator()
			return
		"arriving":
			_move_along(delta, walk_speed)
			if path.is_empty():
				_start_patrol()
		"patrol":
			_perceive(delta)
			_move_along(delta, walk_speed)
			if path.is_empty():
				pause_t = rng.randf_range(0.6, 2.4) if rng.randf() < 0.45 else 0.0
				state = "pause" if pause_t > 0.0 else "patrol"
				state_t = 0.0
				if state == "patrol":
					_next_patrol_leg()
		"pause":
			_perceive(delta)
			model.play("Idle")
			model.rotation.y += sin(state_t * 2.0) * delta * 1.4  # look around
			if state_t > pause_t:
				state = "patrol"
				_next_patrol_leg()
		"investigate":
			_perceive(delta)
			_move_along(delta, walk_speed * 1.2)
			if detection > 0.55 and sees_player:
				state = "chase"
			elif path.is_empty():
				state = "pause"
				pause_t = 2.5
				state_t = 0.0
		"chase":
			_perceive(delta)
			var tgt := player.global_position if sees_player else last_seen
			var d := tgt - global_position
			d.y = 0
			if d.length() < 0.5 and not sees_player:
				state = "pause"
				pause_t = 2.5
				state_t = 0.0
			else:
				_move_dir(d.normalized(), chase_speed, delta)
			if detection < 0.2:
				_start_patrol()
		"meeting":
			_perceive(delta)
			meeting_t -= delta
			if state_t > 1.5 or path.is_empty():
				state_t = 0.0
				path = world.path_between(global_position, player.global_position)
			_move_along(delta, chase_speed * 0.9)
			if meeting_t <= 0.0:
				_start_patrol()
		"rant":
			model.play("Rant")
			_face(player.global_position - global_position, delta)
			velocity = Vector3.ZERO
		"chat":
			model.play("Talk")
			_face(player.global_position - global_position, delta)
			if state_t > 5.0:
				_start_patrol()
		"hold":          # cornered by Brad at the water cooler
			model.play("Talk")
			_face(player.global_position - global_position, delta)
			if state_t > hold_secs:
				bubble.text = ""
				_start_patrol()
		"to_meeting":
			meeting_left -= delta
			_move_along(delta, walk_speed * 1.1)
			if path.is_empty():
				state = "in_meeting"
				state_t = 0.0
		"in_meeting":   # holding court in the conference room; only notices you if you walk in
			meeting_left -= delta
			model.play("Talk")
			_face(Vector3(-1, 0, 0), delta)
			velocity = Vector3.ZERO
			if MEET_ROOM.has_point(Vector2(player.global_position.x, player.global_position.z)):
				_perceive(delta)
			if meeting_left <= 0.0:
				_start_patrol()
		"walk_off":   # after a rant he stomps off somewhere else; no perception on the way
			_move_along(delta, walk_speed)
			if path.is_empty():
				_start_patrol()
		"to_desk":
			_move_along(delta, walk_speed * 1.3)
			if path.is_empty():
				stopped_by_desk.emit()
				state = "pause"
				pause_t = 3.0
				state_t = 0.0
	_update_bubble()
	_check_stuck(delta)
	_watchdog(delta)
	if state != "offstage":
		elevator_timer -= delta
		if elevator_timer <= 0.0 and state in ["patrol", "pause"] and not _player_can_see_me():
			leave_and_return()


func _update_bubble() -> void:
	if state == "rant":
		bubble.text = "!!!"
		bubble.modulate = Color(1, 0.3, 0.2)
	elif detection > 0.55:
		bubble.text = "!"
		bubble.modulate = Color(1, 0.5, 0.2)
	elif detection > 0.08 or state == "investigate":
		bubble.text = "?"
		bubble.modulate = Color(1, 0.95, 0.3)
	else:
		bubble.text = ""


func _player_can_see_me() -> bool:
	return global_position.distance_to(player.global_position) < 9.0


func _move_dir(dir: Vector3, spd: float, delta: float) -> void:
	if fury:
		spd *= 1.15
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = 0
	move_and_slide()
	_face(dir, delta)
	model.play("Run" if spd > 2.3 else "Walk", spd / 1.7)


func _face(dir: Vector3, delta: float) -> void:
	model.face_dir(Vector3(dir.x, 0, dir.z), delta, 7.0)


func _move_along(delta: float, spd: float) -> void:
	if path.is_empty():
		velocity = Vector3.ZERO
		return
	var tgt := path[0]
	var d := tgt - global_position
	d.y = 0
	if d.length() < 0.25:
		path.remove_at(0)
		return
	_move_dir(d.normalized(), spd, delta)


func _check_stuck(delta: float) -> void:
	if state in ["rant", "chat", "pause", "offstage", "in_meeting"]:
		_stuck_t = 0.0
		_last_pos = global_position
		return
	_stuck_t += delta
	if _stuck_t > 2.0:
		if global_position.distance_to(_last_pos) < 0.3 and not path.is_empty():
			path.remove_at(0)  # skip the waypoint we can't reach
			if state == "patrol":
				_skip_unreachable()
		_stuck_t = 0.0
		_last_pos = global_position


## If he has barely moved for 3 s while he should be walking, re-route along the waypoint graph;
## if that keeps failing, put him back on the graph (or send him upstairs if you can see him).
func _watchdog(delta: float) -> void:
	if not (state in MOVING_STATES):
		_watch_t = 0.0
		_watch_pos = global_position
		return
	_watch_t += delta
	if _watch_t < 3.0:
		return
	var moved := global_position.distance_to(_watch_pos)
	_watch_t = 0.0
	_watch_pos = global_position
	if moved > 0.5:
		stuck_count = 0
		return
	stuck_count += 1
	if state == "chase":
		_investigate(last_seen)          # can't go straight at you: go around
	elif stuck_count >= 3:
		stuck_count = 0
		var wp := world.waypoints[world.nearest_waypoint(global_position)]
		if _player_can_see_me():
			leave_and_return()
		else:
			global_position = wp
			_start_patrol()
	elif state == "patrol" or state == "arriving":
		_start_patrol()
	elif not path.is_empty():
		var goal := path[path.size() - 1]
		path = world.path_between(global_position, goal)


func _start_patrol() -> void:
	state = "patrol"
	state_t = 0.0
	cur_wp = world.nearest_waypoint(global_position)
	path = PackedVector3Array([world.waypoints[cur_wp]])


func _next_patrol_leg() -> void:
	var nbs: Array = world.adjacency[cur_wp].duplicate()
	if nbs.size() > 1:
		nbs.erase(prev_wp)
	var nxt: int = nbs[rng.randi() % nbs.size()]
	# bias towards the player's area as levels progress ("he always seems to know")
	if rng.randf() < 0.18 * float(office.level_index):
		var best := INF
		for n in nbs:
			var dd: float = world.waypoints[n].distance_to(player.global_position)
			if dd < best:
				best = dd
				nxt = n
	prev_wp = cur_wp
	cur_wp = nxt
	path = PackedVector3Array([world.waypoints[nxt]])


## Patrol legs always start from where he actually is, so an unreachable waypoint can't strand him.
func _skip_unreachable() -> void:
	cur_wp = world.nearest_waypoint(global_position)
	prev_wp = -1


func _investigate(p: Vector3) -> void:
	state = "investigate"
	state_t = 0.0
	path = world.path_between(global_position, p)
	path.append(Vector3(p.x, 0, p.z))


func _catch() -> void:
	state = "rant"
	state_t = 0.0
	detection = 0.0
	peak = 0.0
	immunity = 8.0
	caught_player.emit()


## After a rant he walks off to the far side of the office and leaves you alone for a while,
## so one mistake can't turn into back-to-back catches.
func end_rant() -> void:
	immunity = 20.0
	detection = 0.0
	var far := -1
	var best := 0.0
	for i in world.waypoints.size():
		var dd: float = world.waypoints[i].distance_to(player.global_position)
		if dd > best and dd < 30.0:
			best = dd
			far = i
	if far < 0:
		_start_patrol()
		return
	state = "walk_off"
	state_t = 0.0
	path = world.path_between(global_position, world.waypoints[far])


## Teleport into the elevator car, DING, doors open, walk out with a new absurd deadline.
func arrive_by_elevator() -> void:
	visible = true
	state = "arriving"
	state_t = 0.0
	detection = 0.0
	var e: Dictionary = world.elevator
	global_position = e.car
	model.face_instant(Vector3(1, 0, 0))
	path = PackedVector3Array([e.front + Vector3(0.5, 0, 0)])
	elevator_timer = rng.randf_range(cfg.elevator_every[0], cfg.elevator_every[1])
	var lines: Array = office.dialog_data.boss.arrivals
	elevator_arrived.emit(lines[rng.randi() % lines.size()])


func leave_and_return() -> void:
	# he "goes back to his office" and pops out of the elevator a bit later
	visible = false
	state = "offstage"
	global_position = Vector3(0, -50, 0)
	elevator_timer = rng.randf_range(4.0, 9.0)


func start_meeting(secs: float) -> void:
	if state == "offstage":
		arrive_by_elevator()
	state = "meeting"
	meeting_t = secs
	state_t = 99.0


func go_to_desk(p: Vector3) -> void:
	if state == "offstage":
		arrive_by_elevator()
	state = "to_desk"
	path = world.path_between(global_position, p)
	path.append(p)


## Scheduled meeting: walk to the conference room and stay there for secs.
func go_to_meeting(secs: float) -> void:
	if state == "rant":
		return
	if state == "offstage":
		arrive_by_elevator()
	state = "to_meeting"
	state_t = 0.0
	meeting_left = secs
	detection = 0.0
	path = world.path_between(global_position, MEET_SPOT)
	path.append(MEET_SPOT)


## Stop and talk for `secs` (Brad's Water Cooler Moment), with a line in the speech bubble.
func hold(secs: float, line: String) -> void:
	state = "hold"
	state_t = 0.0
	hold_secs = secs
	bubble.text = line


func chat() -> void:
	state = "chat"
	state_t = 0.0
