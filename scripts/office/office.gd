class_name Office
extends Node
## One level of the office. Owns the 320x240 world viewport + post pass, the fixed/rail
## camera system, level state (deadline, items, effects, catches), interactions, the Boss,
## NPC dialog, power-ups, and the CRT desktop (rendered live onto Dev's monitor and shown
## full-screen when seated).

const WORLD_RES := Vector2i(320, 240)
const INDOOR_FOG := [Color(0.16, 0.17, 0.2), 8.0, 22.0]
const OUTDOOR_FOG := [Color(0.62, 0.68, 0.74), 9.0, 34.0]
const VOICE := {"linda": 1.1, "gary": 0.85, "priya": 1.35, "frank": 0.72, "boss": 0.6, "vending": 1.7, "dev": 1.0}

var world_vp: SubViewport
var view: TextureRect
var post_mat: ShaderMaterial
var world: OfficeWorld
var cam: Camera3D
var env: Environment
var player: Player
var boss: Boss
var zone: Dictionary = {}
var cam_override := false
var shake := 0.0
var level_index := 1
var level: Dictionary = {}
var dialog_data: Dictionary = {}

# CRT desktop
var desk_vp: SubViewport
var desk_container: SubViewportContainer
var desktop: Desktop
var screen_mat: ShaderMaterial

# UI
var ui_layer: CanvasLayer
var hud: HUD
var dialog_box: DialogBox

# level state
var state := "office"          # office | crt | transition | dialog | over
var time_total := 360.0
var time_left := 360.0
var items := {"duck": 0, "floppy": 0}
var effects := {}               # effect -> seconds left
var bonus_hints := 0
var npc_hints := 0
var npc_hint_given := {}
var used_once := {}
var impossible_tasks: Array = []
var catches := 0
var dodges := 0
var penalties := 0.0
var smokes := 0
var bugs_fixed := 0
var bugs_total := 1
var build_green := false
var interactables: Array = []
var focus_interact: Dictionary = {}
var tricks: Array = []
var phone_timer := 0.0
var phone_deadline := 0.0
var meeting_timer := 0.0
var chat_cooldown := 20.0
var bark_cooldown := {}
var _sat_once := false
var _hide_exit := Vector3.ZERO
var _hide_t := 0.0
var rng := RandomNumberGenerator.new()
var typist: AudioStreamPlayer3D
var _type_t := 2.0
var _type_burst := 0


func _ready() -> void:
	rng.randomize()
	level = Game.load_level_data(level_index)
	dialog_data = Game.load_json("res://data/dialog.json")
	time_total = float(level.get("time_limit", 360))
	time_left = time_total
	bugs_total = level.get("bugs", []).size()
	tricks = level.get("boss", {}).get("tricks", [])
	phone_timer = rng.randf_range(55, 80)
	meeting_timer = rng.randf_range(70, 95)
	_build_desktop()
	_build_world()
	_build_ui()
	_build_boss()
	_build_interactables()
	_spawn_pickups()
	if Game.args.has("autotest") and Game.args.autotest != "none":
		OfficeTests.run(self, Game.args.autotest)
	elif level.has("intro"):
		_intro()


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
	screen_mat.set_shader_parameter("tint", Color(1, 1, 1))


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
	player.coughed.connect(func(): hud.popup("*cough cough*", Color(0.9, 0.6, 0.6)))
	_update_zone(true)
	_set_fog(INDOOR_FOG)
	for id in world.npc_bodies:
		var n: Dictionary = world.npc_bodies[id]
		var lbl := Label3D.new()
		lbl.font = WinTheme.font("ui")
		lbl.font_size = 11
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		lbl.outline_size = 4
		lbl.width = 260
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.position = n.pos + Vector3(0, 2.15 if id != "vending" else 2.1, 0)
		lbl.no_depth_test = true
		world.add_child(lbl)
		n.bubble = lbl
		bark_cooldown[id] = rng.randf_range(2, 8)
	if world.npc_bodies.has("linda"):
		# Linda hammers her clicky keyboard all day (positional ambience)
		typist = AudioStreamPlayer3D.new()
		typist.bus = "SFX"
		typist.unit_size = 2.5
		typist.max_distance = 16.0
		typist.volume_db = -6.0
		typist.position = world.npc_bodies.linda.pos + Vector3(0.55, 0.8, 0)
		world.add_child(typist)


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	hud = HUD.new()
	hud.office = self
	ui_layer.add_child(hud)
	dialog_box = DialogBox.new()
	ui_layer.add_child(dialog_box)


func _build_boss() -> void:
	boss = Boss.new()
	boss.setup(self, world, player, level.get("boss", {}))
	world.add_child(boss)
	boss.elevator_timer = 14.0
	boss.caught_player.connect(_on_caught)
	boss.dodged.connect(_on_dodge)
	boss.elevator_arrived.connect(_on_boss_arrival)
	boss.stopped_by_desk.connect(_on_boss_at_desk)


func _build_interactables() -> void:
	add_interactable(world.player_desk.interact_pos, 1.3, "Sit down and debug", enter_crt, "desk")
	for spot in world.hide_spots:
		var s: Dictionary = spot
		add_interactable(s.pos, 1.15, s.label, func(): _try_hide(s), "hide")
	for id in world.npc_bodies:
		var n: Dictionary = world.npc_bodies[id]
		var nm: String = dialog_data.npcs[id].name
		var lbl := "Talk to %s" % nm if id != "vending" else "Use the vending machine"
		var npc_id: String = id
		add_interactable(n.pos + n.face * 0.6, 1.4, lbl, func(): talk(npc_id), "npc")
	if world.elevator.has("button"):
		add_interactable(world.elevator.button, 1.2, "Press the elevator button", func(): open_elevator(false), "elevator")


func add_interactable(pos: Vector3, radius: float, label: String, cb: Callable, id := "") -> Dictionary:
	var it := {"pos": pos, "radius": radius, "label": label, "cb": cb, "id": id, "enabled": true}
	interactables.append(it)
	return it


func _spawn_pickups() -> void:
	for p in level.get("pickups", []):
		if not world.pickup_spots.has(p.spot):
			continue
		var pk := Pickup.new().setup(p.type, world.pickup_spots[p.spot])
		world.add_child(pk)
		var pick: Pickup = pk
		pk.interact = add_interactable(pk.position, 1.25, Pickup.LABELS[p.type], func(): collect(pick), "pickup")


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
	hud.popup("-%d s  %s" % [int(secs), why], Color(1, 0.4, 0.3))


func refund(secs: float) -> void:
	time_left += secs
	penalties = maxf(0.0, penalties - secs)
	hud.popup("+%d s restored" % int(secs), Color(0.5, 1, 0.5))


func on_bug_progress(fixed_count: int, _total: int, main_ok: bool) -> void:
	bugs_fixed = fixed_count
	build_green = main_ok


func on_task_answered() -> void:
	hud.popup("Task 'handled'", Color(0.7, 0.9, 1))


func _refresh_ide() -> void:
	var ide := desktop.ide()
	if ide:
		ide._refresh()
	var m := desktop.mail()
	if m:
		m.rebuild()


# ------------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	if state == "over":
		return
	time_left -= delta
	RenderingServer.global_shader_parameter_set("ps1_time", Time.get_ticks_msec() / 1000.0)
	if time_left <= 0.0:
		time_left = 0.0
		_game_over("deadline")
		return
	_tick_effects(delta)
	_tick_tricks(delta)
	_tick_barks(delta)
	_tick_typist(delta)
	if not cam_override:
		_update_zone(false)
		_track_camera(delta, false)
	if effects.has("jitters"):
		shake = maxf(shake, 0.5)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta)
		cam.h_offset = randf_range(-1, 1) * 0.03 * minf(shake, 1.0)
		cam.v_offset = randf_range(-1, 1) * 0.03 * minf(shake, 1.0)
	else:
		cam.h_offset = 0
		cam.v_offset = 0
	_find_focus()
	if player.is_hidden():
		_hide_t += delta
	Audio.set_tension(boss.detection if boss.visible else 0.0,
		boss.global_position.distance_to(player.global_position) if boss.visible else 99.0)


func _tick_effects(delta: float) -> void:
	for k in effects.keys():
		effects[k] -= delta
		if effects[k] <= 0.0:
			effects.erase(k)
			if k == "coffee":
				effects["jitters"] = 10.0
				hud.popup("Caffeine crash: JITTERS", Color(0.9, 0.5, 0.3))
	player.speed_mult = 1.35 if effects.has("coffee") else (0.85 if effects.has("jitters") else 1.0)


func _tick_tricks(delta: float) -> void:
	if state == "dialog" or state == "transition":
		return
	# phone check (level 2+)
	if "phone" in tricks:
		if phone_deadline > 0.0:
			phone_deadline -= delta
			if player.state == "sit":
				phone_deadline = 0.0
				Audio.sfx("click")
				hud.toast("You picked up. \"Just making sure you're at your desk!\" *click*", 3.0)
			elif phone_deadline <= 0.0:
				hud.toast(dialog_data.boss.phone_miss, 4.0, Color(1, 0.6, 0.5))
				boss.go_to_desk(world.player_desk.interact_pos)
		else:
			phone_timer -= delta
			if phone_timer <= 0.0 and boss.state != "rant":
				phone_timer = rng.randf_range(80, 110)
				if player.state != "sit":
					phone_deadline = 15.0
					Audio.sfx("phone")
					hud.toast(dialog_data.boss.phone, 5.0, Color(1, 0.85, 0.5))
	# surprise meeting (level 3)
	if "meeting" in tricks:
		meeting_timer -= delta
		if meeting_timer <= 0.0 and boss.state != "rant":
			meeting_timer = rng.randf_range(85, 115)
			if player.state != "sit":
				Audio.sfx("intercom")
				hud.toast(dialog_data.boss.meeting, 5.0, Color(1, 0.6, 0.4))
				boss.start_meeting(14.0)
	# boss stops by while you're working
	chat_cooldown -= delta
	if state == "crt" and boss.visible and chat_cooldown <= 0.0 and boss.state in ["patrol", "pause", "to_desk"]:
		if boss.global_position.distance_to(world.player_desk.sit_pos) < 2.6:
			chat_cooldown = 55.0
			boss.chat()
			var lines: Array = dialog_data.boss.chats
			apply_penalty(8.0, "Boss chat")
			desktop.msgbox("Mr. Kowalski (behind you)", lines[rng.randi() % lines.size()], "warn")


func _tick_typist(delta: float) -> void:
	if typist == null:
		return
	_type_t -= delta
	if _type_t > 0.0:
		return
	if _type_burst > 0:
		_type_burst -= 1
		typist.stream = Audio.keyboard_stream()
		typist.pitch_scale = rng.randf_range(0.95, 1.05)
		typist.play()
		_type_t = rng.randf_range(0.07, 0.19)
	else:
		_type_burst = rng.randi_range(6, 26)
		_type_t = rng.randf_range(0.8, 3.5)


func _tick_barks(delta: float) -> void:
	for id in world.npc_bodies:
		var n: Dictionary = world.npc_bodies[id]
		bark_cooldown[id] -= delta
		if bark_cooldown[id] <= -3.5:
			n.bubble.text = ""
		if bark_cooldown[id] <= -3.5 and state == "office" and player.global_position.distance_to(n.pos) < 4.0 \
				and rng.randf() < 0.01:
			var barks: Array = dialog_data.npcs[id].barks
			n.bubble.text = barks[rng.randi() % barks.size()]
			bark_cooldown[id] = 0.0
			if id == "vending":
				Audio.sfx("vend_beep", -8.0)
		elif bark_cooldown[id] > 0.0:
			pass


func _unhandled_input(event: InputEvent) -> void:
	if state == "office" and event.is_action_pressed("interact"):
		if player.is_hidden():
			if _hide_t > 0.3:
				_unhide()
			get_viewport().set_input_as_handled()
			return
		if not focus_interact.is_empty() and player.state == "walk":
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
		if state == "office":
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


# ------------------------------------------------------------------ stealth
func _try_hide(spot: Dictionary) -> void:
	if boss.sees_player and boss.detection > 0.6:
		hud.toast("Too late - he's looking right at you!", 2.0, Color(1, 0.5, 0.4))
		return
	_hide_exit = player.global_position
	_hide_t = 0.0
	var s := spot.duplicate()
	s.exit = _hide_exit
	player.hide_in(s)
	Audio.sfx("rustle")


func _unhide() -> void:
	player.unhide()
	Audio.sfx("rustle")


func _on_caught() -> void:
	if state == "over":
		return
	catches += 1
	Audio.sfx("caught")
	if player.is_hidden():
		player.unhide()
	if state == "crt":
		exit_crt()
	var rants: Array = dialog_data.boss.rants
	var rant: Array = rants[rng.randi() % rants.size()]
	var tasks: Array = dialog_data.boss.tasks
	var task: String = tasks[rng.randi() % tasks.size()]
	impossible_tasks.append({"text": task, "done": false})
	apply_penalty(45.0, "Caught!")
	var lines := rant.duplicate()
	if catches >= 3:
		lines.append("That's THREE times today. My office. Now. Bring your badge.")
	else:
		lines.append("NEW TASK: \"%s\". It's in your Inbox. Reply before you submit ANYTHING." % task)
	await say_lines("boss", lines)
	_refresh_ide()
	if catches >= 3:
		_game_over("review")
		return
	boss.end_rant()


func _on_dodge() -> void:
	if state == "over":
		return
	dodges += 1
	time_left += 15.0
	var lines: Array = dialog_data.boss.dodge
	hud.popup("Dodged! +15 s", Color(0.5, 1, 0.6))
	hud.toast("Kowalski: \"%s\"" % lines[rng.randi() % lines.size()], 2.5)


func _on_boss_arrival(line: String) -> void:
	open_elevator(true)
	var cost: float = float(dialog_data.boss.get("deadline_cost", 15))
	time_left = maxf(1.0, time_left - cost)
	hud.toast("*DING*  Mr. Kowalski: \"%s\"\n(Deadline moved up %d s)" % [line, int(cost)], 4.0, Color(1, 0.85, 0.55))
	if state == "crt":
		desktop.msgbox("New message", "Mr. Kowalski has entered the building.\n\n\"%s\"" % line, "warn")


func _on_boss_at_desk() -> void:
	if player.state == "sit":
		boss.chat()
		return
	# not at your desk when he came to check: that's a catch
	boss.detection = 1.0
	boss._catch()


func open_elevator(arrival: bool) -> void:
	var e: Dictionary = world.elevator
	if e.is_empty() or e.get("busy", false):
		return
	e.busy = true
	Audio.sfx("ding")
	e.door_shape.disabled = true
	var tw := create_tween()
	tw.tween_property(e.door_l, "position:x", -0.95, 0.8)
	tw.parallel().tween_property(e.door_r, "position:x", 0.95, 0.8)
	tw.tween_interval(3.5 if arrival else 4.5)
	tw.tween_property(e.door_l, "position:x", 0.0, 0.8)
	tw.parallel().tween_property(e.door_r, "position:x", 0.0, 0.8)
	tw.tween_callback(func():
		e.busy = false
		# never trap the player in the car
		var car: Vector3 = e.car
		if absf(player.global_position.x - car.x) < 1.3 and absf(player.global_position.z - car.z) < 1.3:
			e.door_shape.disabled = true
		else:
			e.door_shape.disabled = false)


# ------------------------------------------------------------------ power-ups
func collect(p: Pickup) -> void:
	match p.kind:
		"cigarette":
			_smoke(p)
			return
		"coffee":
			_drink(p)
			return
		"floppy":
			items.floppy += 1
			Audio.sfx("disk")
			hud.popup("Floppy disk +1", Color(0.6, 0.8, 1))
		"duck":
			items.duck += 1
			Audio.sfx("quack")
			hud.popup("Rubber duck! Ask it about your code.", Color(1, 1, 0.4))
		"books":
			Game.save.books = int(Game.save.books) + 1
			Game.save_game()
			Audio.sfx("page")
			hud.popup("+1 hint level, permanently!", Color(0.6, 1, 0.8))
		"headphones":
			effects["headphones"] = 20.0
			Audio.sfx("click")
			hud.popup("Headphones: boss notices you less (20 s)", Color(1, 0.7, 0.3))
		"pager":
			effects["pager"] = 45.0
			Audio.sfx("pager")
			hud.popup("Pager: boss on the minimap (45 s)", Color(0.5, 1, 0.6))
	p.take()
	_refresh_ide()


func _smoke(p: Pickup) -> void:
	p.take(90.0)
	player.state = "smoke"
	player.model.play("Smoke")
	var cig := PS1.model("cigarette_single")
	cig.scale = Vector3.ONE * 1.4
	var att := player.model.attach("arm_l.R", cig)
	if att:
		cig.position = Vector3(0, 0.27, 0.05)
	Audio.sfx("lighter")
	var smoke := _smoke_particles()
	player.add_child(smoke)
	smoke.position = Vector3(0, 1.62, 0.15)
	await get_tree().create_timer(4.5).timeout
	smoke.emitting = false
	if is_instance_valid(att):
		att.queue_free()
	get_tree().create_timer(3.0).timeout.connect(smoke.queue_free)
	smokes += 1
	player.lungs = maxf(10.0, player.lungs - 20.0)
	player.stamina = minf(player.stamina, player.max_stamina())
	effects["nicotine"] = 30.0
	if player.state == "smoke":
		player.state = "walk"
	hud.toast("NICOTINE FOCUS (30 s): clearer hints, faster debugging.\nCOST: Lungs -20 (max stamina down, you'll cough when you run).\nThe Surgeon General is very disappointed in you.", 5.5, Color(1, 0.85, 0.6))
	_refresh_ide()


func _smoke_particles() -> CPUParticles3D:
	var pt := CPUParticles3D.new()
	pt.amount = 14
	pt.lifetime = 2.2
	pt.direction = Vector3(0, 1, 0)
	pt.spread = 18.0
	pt.initial_velocity_min = 0.15
	pt.initial_velocity_max = 0.3
	pt.gravity = Vector3(0.05, 0.12, 0)
	pt.scale_amount_min = 0.05
	pt.scale_amount_max = 0.12
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.8, 0.8, 0.82, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	qm.material = m
	pt.mesh = qm
	pt.emitting = true
	return pt


func _drink(p: Pickup) -> void:
	p.take(60.0)
	player.state = "smoke"
	player.model.play("Smoke", 1.6)
	var mug := PS1.model("coffee_mug")
	var att := player.model.attach("arm_l.R", mug)
	if att:
		mug.position = Vector3(0, 0.27, 0.05)
	Audio.sfx("slurp")
	await get_tree().create_timer(2.2).timeout
	if is_instance_valid(att):
		att.queue_free()
	effects["coffee"] = 15.0
	effects.erase("jitters")
	if player.state == "smoke":
		player.state = "walk"
	hud.popup("COFFEE RUSH: speed up (15 s), then jitters", Color(0.9, 0.7, 0.4))


# ------------------------------------------------------------------ dialog
func _portrait(id: String) -> Texture2D:
	var path := "res://assets/portraits/%s.png" % id
	return load(path) if ResourceLoader.exists(path) else null


func say(id: String, text: String) -> void:
	var nm: String = "Mr. Kowalski" if id == "boss" else (dialog_data.npcs[id].name if dialog_data.npcs.has(id) else "Dev")
	var tt: String = "Your Boss" if id == "boss" else (dialog_data.npcs[id].title if dialog_data.npcs.has(id) else "")
	dialog_box.show_line(nm, tt, text, _portrait(id), VOICE.get(id, 1.0))
	await dialog_box.line_done


func say_lines(id: String, lines: Array) -> void:
	state = "dialog"
	if player.state in ["walk", "smoke"]:
		player.state = "busy"
	for l in lines:
		await say(id, l)
	dialog_box.close()
	if state == "dialog":
		state = "office"
	if player.state == "busy":
		player.state = "walk"


func _intro() -> void:
	await get_tree().create_timer(0.8).timeout
	var intro: Dictionary = dialog_data.intros.get(level.intro, {})
	if intro.is_empty():
		return
	Audio.sfx("phone")
	await say_lines(intro.speaker, intro.lines)
	hud.toast("Your desk is the cubicle right behind you.\n%s to interact. Hold %s to run. Avoid Mr. Kowalski!" %
		[Controls.prompt("interact"), Controls.prompt("run")], 6.0)


func talk(id: String) -> void:
	if state != "office":
		return
	state = "dialog"
	player.state = "busy"
	var n: Dictionary = world.npc_bodies[id]
	player.model.face_instant(n.pos - player.global_position)
	var cm: CharModel = n.node
	var prev_anim := ""
	if cm:
		prev_anim = cm.current
		if id != "linda":
			cm.face_instant(player.global_position - n.pos)
			cm.play("Talk")
	await _run_node(id, "start")
	dialog_box.close()
	if cm:
		cm.play(prev_anim if prev_anim != "" else "Idle")
		if id != "linda":
			cm.face_instant(n.face)
	if state == "dialog":
		state = "office"
	if player.state == "busy":
		player.state = "walk"


func _expand(id: String, lines: Array) -> Array:
	var npc: Dictionary = dialog_data.npcs[id]
	var out := []
	for l in lines:
		var s: String = l
		if s == "@level":
			out.append(npc.get("level", {}).get(str(level_index), "..."))
		elif s == "@bark":
			var b: Array = npc.barks
			out.append(b[rng.randi() % b.size()])
		elif s.contains("@hint"):
			var pre := s.replace("@hint", "").strip_edges()
			if pre != "":
				out.append(pre)
			for h in npc.get("hints", {}).get(str(level_index), ["..."]):
				out.append(h)
		else:
			out.append(s)
	return out


func _run_node(id: String, key: String) -> void:
	var tree: Dictionary = dialog_data.npcs[id].tree
	if not tree.has(key):
		return
	var node: Dictionary = tree[key]
	if node.has("once") and used_once.has(node.once) and node.has("alt"):
		node = tree[node.alt]
	elif node.has("once"):
		used_once[node.once] = true
	for l in _expand(id, node.get("lines", [])):
		await say(id, l)
		if state != "dialog":
			return  # interrupted (e.g. caught mid-conversation)
	var fx: Dictionary = node.get("fx", {})
	if fx.get("gamble", false):
		var rep := int(Game.save.reputation.get(id, 0))
		var good := rng.randf() < 0.5 + 0.1 * rep
		await _run_node(id, "gamble_good" if good else "gamble_bad")
		return
	_apply_fx(id, fx)
	if node.has("choices"):
		var opts := []
		for c in node.choices:
			if c.has("once") and used_once.has(c.once):
				continue
			opts.append(c)
		dialog_box.show_choices(opts.map(func(c): return c.text))
		var idx: int = await dialog_box.choice_made
		var choice: Dictionary = opts[idx]
		if choice.has("once"):
			used_once[choice.once] = true
		await _run_node(id, choice.next)


func _apply_fx(id: String, fx: Dictionary) -> void:
	if fx.has("rep"):
		Game.save.reputation[id] = int(Game.save.reputation.get(id, 0)) + int(fx.rep)
		hud.popup("%s %s" % [dialog_data.npcs[id].name, "likes that" if fx.rep > 0 else "will remember that"],
			Color(0.6, 1, 0.6) if fx.rep > 0 else Color(1, 0.6, 0.5))
	if fx.get("hint", false):
		if not npc_hint_given.has(id):
			npc_hint_given[id] = true
			npc_hints += 1
			hud.popup("Hint unlocked! (Hint LV %d)" % hint_level(), Color(0.5, 0.9, 1))
			_refresh_ide()
	if fx.has("intel"):
		effects["intel"] = float(fx.intel)
		var nxt := int(boss.elevator_timer)
		hud.toast("BOSS INTEL: he's on your minimap for %d s.\nNext elevator trip in about %d s." % [int(fx.intel), nxt], 4.0, Color(0.6, 0.85, 1))
	if fx.has("item"):
		items[fx.item] = int(items.get(fx.item, 0)) + 1
		Audio.sfx("disk")
		hud.popup("%s +1" % str(fx.item).capitalize(), Color(0.6, 0.8, 1))
		_refresh_ide()
	if fx.has("penalty"):
		apply_penalty(float(fx.penalty), "")
	if fx.get("snack", false):
		player.stamina = player.max_stamina()
		player.exhausted = false
		Audio.sfx("vend")
		hud.popup("Snack! Stamina restored", Color(0.5, 1, 0.5))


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
	if state != "transition":
		return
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
	_refresh_ide()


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
	cam_override = false
	state = "office"
	zone = {}
	_update_zone(true)


# ------------------------------------------------------------------ endings
func level_submit(stats: Dictionary) -> void:
	if state == "over":
		return
	stats.time_left = time_left
	stats.time_total = time_total
	stats.catches = catches
	stats.dodges = dodges
	stats.smokes = smokes
	stats.lungs = player.lungs
	stats.level = level_index
	stats.title = level.get("title", "")
	print("[level] submitted ", stats)
	state = "over"
	desktop.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Game.main and Game.main.has_method("level_complete"):
		Game.main.level_complete(stats)


func _game_over(reason: String) -> void:
	if state == "over":
		return
	print("[level] game over: ", reason)
	state = "over"
	desktop.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Game.main and Game.main.has_method("game_over"):
		Game.main.game_over(reason, dialog_data.boss.review if reason == "review" else "")
