class_name Office
extends Node
## One level of the office. Owns the 320x240 world viewport + post pass, the fixed/rail
## camera system, level state (deadline, items, effects, catches), interactions, the Boss,
## NPC dialog, power-ups, and the CRT desktop (rendered live onto Dev's monitor and shown
## full-screen when seated).

const WORLD_RES := Vector2i(320, 240)
# Slightly brighter indoor fog so the office reads clearly at 320x240.
const INDOOR_FOG := [Color(0.34, 0.34, 0.36), 12.0, 30.0]
const OUTDOOR_FOG := [Color(0.66, 0.72, 0.78), 10.0, 36.0]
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
var _desk_refresh := 0.0          # idle monitor: UPDATE_ONCE on an interval
var _anim_cull_t := 0.0           # distant NPC AnimationPlayer freeze (Low)

# UI
var ui_layer: CanvasLayer
var hud: HUD
var dialog_box: DialogBox

# level state
var state := "office"          # office | crt | transition | dialog | over
var time_total := 360.0
var time_left := 360.0
var items := {"duck": 0, "floppy": 0, "coffee": 1, "cigarettes": 0}   # coffee = cups in your desk mug
const MUG_MAX := 3
const PACK_SIZE := 5
var cups := 0                  # coffee drunk today
var chain := 0                 # cigarettes smoked back to back
var max_chain := 0
var _last_smoke_end := -999.0
var ashtray_it: Dictionary = {}
# ERP hack (Day 4+, Lead Developer)
const ERP_DAY := 4
const ERP_CAREER := 5
var erp_term: ErpTerminal = null
var erp_pending := 0.0         # moved today; clears at 5 PM (day submitted)
var erp_uses := {}
var audit := 0.0
var _audit_warned := 0
var _clock := 0.0
var effects := {}               # effect -> seconds left
var bonus_hints := 0
var npc_hints := 0
var npc_hint_given := {}
var used_once := {}            # day-local + seeded from week dialog_topics
var _crt_walkman := false      # personal Walkman playing while coding (not the stealth pickup)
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
# manager patience (replaces the old three-strikes rule)
var patience := 100.0
var tier := "Calm"
var boss_cfg: Dictionary = {}
var forgiven_once := false
var final_warned := false
var green_rewarded := false
var bonus_rewarded := 0
# progression + hidden side quest
var mystery: Mystery
var basement: Node
var kit: HeroKit
var day_events: DayEvents
var greeted := {}             # coworkers who've said hello today
var _thought_t := 75.0         # next chance of a (self-aware) inner thought
var _thought_lbl: Label3D
var god_mode_used := false
const GOLDEN_DUCKS := [Vector3(-15.3, 0.12, 11.3), Vector3(-1.5, 0.12, -11.5), Vector3(22.9, 0.12, -2.3),
	Vector3(-15.5, 0.12, -11.5), Vector3(15.5, 0.12, 11.5)]
var extra_mail: Array = []
var anomaly_xp := 0
# several tickets (bugs) per day, one after another
var tickets: Array = []
var ticket_index := 0
var day_stats := {"compile_fails": 0, "hacks": 0, "bonus": 0, "bonus_total": 0}
var fixed_before := 0
# daily drama + wandering staff
var day_data: Dictionary = {}
var fired_events := {}
var talking_id := ""
const TIERS := [[60.0, "Calm"], [35.0, "Irritated"], [15.0, "Furious"], [0.0, "Final Warning"]]
var typist: AudioStreamPlayer3D
var _type_t := 2.0
var _type_burst := 0


func _ready() -> void:
	rng.randomize()
	level = Game.load_level_data(level_index)
	dialog_data = Game.load_json("res://data/dialog.json")
	_merge_banter()
	time_total = float(level.get("time_limit", 900)) * Game.WORKDAY_SPEED[clampi(int(Game.settings.get("workday", 1)), 0, 2)] * Hero.time_mult() \
		+ Run.time_bonus()
	time_left = time_total
	tickets = [level] + level.get("extra_tickets", [])
	bugs_total = 0
	for tk in tickets:
		bugs_total += tk.get("bugs", []).size()
	var days = Game.load_json("res://data/days.json")
	day_data = days.get(str(level_index), {}) if days else {}
	tricks = level.get("boss", {}).get("tricks", [])
	phone_timer = rng.randf_range(55, 80)
	meeting_timer = rng.randf_range(70, 95)
	_build_desktop()
	_build_world()
	_build_ui()
	_build_boss()
	_build_interactables()
	_spawn_pickups()
	boss_cfg = level.get("boss", {})
	if Progress.rank("tools") >= 1:
		items.floppy += 1
	audit = maxf(0.0, float(Game.save.get("audit", 0.0)) - 10.0)   # the auditors cool off overnight
	kit = HeroKit.new()          # the developer's ability, weakness and vice
	add_child(kit)
	kit.setup(self)
	_apply_clock_in()
	# this week's morning perks
	items.floppy += Run.floppy_extra()
	items.duck += Run.duck_extra()
	if Run.has("gossip"):
		effects["intel"] = 30.0
	# today's random office event, and a golden duck hidden somewhere
	day_events = DayEvents.new()
	add_child(day_events)
	day_events.setup(self, level_index)
	_spawn_golden_duck()
	mystery = Mystery.new()
	add_child(mystery)
	mystery.setup(self, level_index)
	mystery.fragment_found.connect(_on_fragment)
	basement = BasementMystery.new()
	add_child(basement)
	basement.setup(self)
	basement.clue_found.connect(_on_basement_clue)
	apply_perf_settings()
	_seed_dialog_memory()
	if Game.args.has("autotest") and Game.args.autotest != "none":
		OfficeTests.run(self, Game.args.autotest)
	elif level.has("intro"):
		_intro()


## Pull week-long topic keys into today's used_once so "once" choices stay spent across days.
func _seed_dialog_memory() -> void:
	var bag: Dictionary = Game.save.get("dialog_topics", {})
	for npc in bag:
		for topic in bag[npc]:
			used_once[str(topic)] = true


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
	# Idle desk is throttled in apply_perf_settings / _process — never burn a second 640x480 pass for free.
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
		lbl.outline_size = 2 if Game.quality() == 0 else 4
		lbl.width = 260
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.position = n.pos + Vector3(0, 2.15 if id != "vending" else 2.1, 0)
		lbl.no_depth_test = true
		world.add_child(lbl)
		n.bubble = lbl
		bark_cooldown[id] = rng.randf_range(2, 8)
		if dialog_data.get("npcs", {}).has(id):
			var tag := Label3D.new()
			tag.font = WinTheme.font("ui_bold")
			tag.font_size = 32
			tag.pixel_size = 0.005
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			tag.outline_size = 4 if Game.quality() == 0 else 8
			tag.modulate = Color(1.0, 0.95, 0.65)
			tag.text = dialog_data.npcs[id].get("name", id)
			tag.position = Vector3(0, 1.9, 0)
			tag.no_depth_test = true
			tag.visible = false
			var host: Node3D = n.node if n.node else world
			if n.node == null:
				tag.position = n.pos + Vector3(0, 1.9, 0)
			host.add_child(tag)
			n.name_tag = tag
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
		n.interact = add_interactable(n.pos + n.face * 0.6, 1.4, lbl, func(): talk(npc_id), "npc")
	if world.elevator.has("button"):
		add_interactable(world.elevator.button, 1.2, "Press the elevator button", func(): _elevator_use(), "elevator")
	if world.erp.has("interact_pos"):
		add_interactable(world.erp.interact_pos, 1.2, "Use the ERP terminal", use_erp, "erp")
		# Exploration route to the Nest Egg path: Gary's sticky note (password THURSDAY).
		var note_pos: Vector3 = world.erp.interact_pos + Vector3(0.55, 0, 0.15)
		add_interactable(note_pos, 1.0, "Peek at the sticky note", _read_erp_sticky, "erp_sticky")
	# Stealth / physical route: search the supply closet for the B1 stencil.
	for s in world.hide_spots:
		if s.get("kind", "") == "closet":
			add_interactable(s.pos + Vector3(0.8, 0, 0), 1.1, "Search the closet", func(): basement.search_closet(), "closet_search")
			break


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
		if p.type == "cigarette" and ashtray_it.is_empty():
			# chain smoking: light another from your pack, patio only
			ashtray_it = add_interactable(pk.position + Vector3(0, 0, 0.7), 1.5, "", light_up, "ashtray")
			ashtray_it.enabled = false


func _set_fog(f: Array) -> void:
	RenderingServer.global_shader_parameter_set("ps1_fog_color", f[0])
	RenderingServer.global_shader_parameter_set("ps1_fog_near", f[1])
	RenderingServer.global_shader_parameter_set("ps1_fog_far", f[2])
	env.background_color = f[0]


# ------------------------------------------------------------------ queries used by the IDE / HUD
func hint_level() -> int:
	var lvl := 1 + int(Game.save.books) + bonus_hints + npc_hints + (1 if Progress.rank("pattern") >= 1 else 0) + Hero.hint_bonus() + kit.hint_delta() + Run.hint_bonus()
	if nicotine_active():
		lvl += 1
	return lvl


## One-line coach for the HUD. Keeps the day focused on: hints → desk → fix → submit.
func objective() -> String:
	if state == "crt":
		if build_green:
			return "Submit the fix"
		return "Run, fix, Compile, Submit"
	if basement and basement.can_attempt():
		return "Elevator panel — try the year"
	if bugs_fixed >= bugs_total:
		return "Day done. Clock out before 5"
	if not _sat_once:
		if npc_hints <= 0:
			return "Ask a coworker, then sit (E)"
		return "Sit at your desk (E)"
	var n := bugs_fixed + 1
	return "Fix bug %d of %d before 5 PM" % [mini(n, bugs_total), bugs_total]


func nicotine_active() -> bool:
	return effects.get("nicotine", 0.0) > 0.0


func impossible_pending() -> int:
	var n := 0
	for t in impossible_tasks:
		if not t.done:
			n += 1
	return n


func clock_text() -> String:
	# the real-time deadline is mapped onto a 9:00 AM - 5:00 PM workday
	var m := Game.WORKDAY_START_MIN + int((1.0 - time_left / time_total) * Game.WORKDAY_LENGTH_MIN)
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
	bugs_fixed = fixed_before + fixed_count
	build_green = main_ok
	if main_ok and not green_rewarded:
		green_rewarded = true
		change_patience(15.0, "Build is green")
	var bonus := fixed_count - (1 if main_ok else 0)
	while bonus_rewarded < bonus:
		bonus_rewarded += 1
		change_patience(8.0, "Clean code")


func on_task_answered() -> void:
	hud.popup("Task 'handled'", Color(0.7, 0.9, 1))
	change_patience(10.0, "Email answered")


func _refresh_ide() -> void:
	var ide := desktop.ide()
	if ide:
		ide._refresh()
	var m := desktop.mail()
	if m:
		m.rebuild()


# ------------------------------------------------------------------ perf
## Dual SubViewports are the biggest low-end cost: only one needs to be hot at a time.
func apply_perf_settings() -> void:
	if world_vp == null or desk_vp == null:
		return
	if state == "crt":
		world_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		desk_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if Game.quality() >= 2:
			desk_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		else:
			desk_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_desk_refresh = 0.05   # kick a refresh soon so the monitor isn't black


func _refresh_idle_desk(delta: float) -> void:
	if state == "crt" or Game.quality() >= 2 or desk_vp == null:
		return
	_desk_refresh -= delta
	if _desk_refresh <= 0.0:
		desk_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		# Low: ~3 Hz frozen CRT glow. Medium: ~6 Hz. High uses ALWAYS above.
		_desk_refresh = 0.35 if Game.quality() == 0 else 0.16


func _cull_distant_anims(delta: float) -> void:
	if Game.quality() > 0 or cam == null or world == null:
		return
	_anim_cull_t -= delta
	if _anim_cull_t > 0.0:
		return
	_anim_cull_t = 0.4
	var cam_xz := Vector3(cam.global_position.x, 0, cam.global_position.z)
	for id in world.npc_bodies:
		var n: Dictionary = world.npc_bodies[id]
		if n.node == null or not (n.node is CharModel):
			continue
		var cm: CharModel = n.node
		var d := cam_xz.distance_to(Vector3(cm.global_position.x, 0, cm.global_position.z))
		# Keep nearby + talking NPCs animated; freeze far skinned characters.
		var keep: bool = d < 11.0 or (state == "dialog" and talking_id == id) or id == "linda"
		cm.set_anim_active(keep)


# ------------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	if state == "over":
		return
	time_left -= delta
	_refresh_idle_desk(delta)
	if time_left <= 0.0:
		time_left = 0.0
		_game_over("deadline")
		return
	_tick_effects(delta)
	_tick_patience(delta)
	_tick_tricks(delta)
	_tick_days()
	# At the CRT the world is not on screen — skip visual NPC busywork (boss physics still runs).
	if state != "crt":
		_tick_wanderers(delta)
		_tick_barks(delta)
		_tick_typist(delta)
		_cull_distant_anims(delta)
		if not cam_override:
			_update_zone(false)
			_track_camera(delta, false)
		_find_focus()
		_tick_name_tags()
	elif typist and typist.playing:
		typist.stop()
	if effects.has("jitters"):
		shake = maxf(shake, 0.5)
	if state != "crt":
		if shake > 0.0:
			shake = maxf(0.0, shake - delta)
			cam.h_offset = randf_range(-1, 1) * 0.03 * minf(shake, 1.0)
			cam.v_offset = randf_range(-1, 1) * 0.03 * minf(shake, 1.0)
		else:
			cam.h_offset = 0
			cam.v_offset = 0
	if player.is_hidden():
		_hide_t += delta
	Audio.set_tension(boss.detection if boss.visible else 0.0,
		boss.global_position.distance_to(player.global_position) if boss.visible else 99.0)


func _tick_effects(delta: float) -> void:
	_clock += delta
	for k in effects.keys():
		effects[k] -= delta
		if effects[k] <= 0.0:
			effects.erase(k)
			if k == "headphones":
				Audio.walkman_off()
			# First few cups are clean. Overdo it and the jitters show up.
			if k == "coffee" and cups >= 3:
				effects["jitters"] = 8.0 if cups < 5 else 18.0
				hud.popup("Too much coffee: JITTERS", Color(0.9, 0.5, 0.3))
	# Lungs recover between smokes so they aren't a second health bar to babysit.
	if player.lungs < 100.0 and _clock - _last_smoke_end > 10.0 and not nicotine_active():
		player.lungs = minf(100.0, player.lungs + 1.4 * delta)
	if not ashtray_it.is_empty():
		var n := int(items.cigarettes)
		ashtray_it.enabled = n > 0
		ashtray_it.label = ("Light another (%d left)" if _clock - _last_smoke_end < 25.0 else "Smoke (%d left)") % n
	player.speed_mult = (1.35 if effects.has("coffee") else (0.85 if effects.has("jitters") else 1.0)) * kit.walk_mult() * Run.walk_mult()
	_tick_thoughts(delta)


func _tick_tricks(delta: float) -> void:
	if state == "dialog" or state == "transition":
		return
	if boss.state in ["to_meeting", "in_meeting"]:
		return   # he's busy: no phone checks, surprise meetings or desk visits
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
				change_patience(-float(boss_cfg.get("phone_cost", 8)), "Missed call")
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
			chat_cooldown = float(boss_cfg.get("chat_cooldown", 55))
			boss.chat()
			var lines: Array = dialog_data.boss.chats
			if build_green:
				change_patience(5.0, "He likes what he sees")
			else:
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


func _tick_name_tags() -> void:
	if state != "office":
		for id in world.npc_bodies:
			var tag: Label3D = world.npc_bodies[id].get("name_tag")
			if tag:
				tag.visible = false
		return
	var here: Vector3 = player.global_position
	for id in world.npc_bodies:
		var n: Dictionary = world.npc_bodies[id]
		var tag: Label3D = n.get("name_tag")
		if tag == null:
			continue
		var at: Vector3 = n.node.global_position if n.node else n.pos
		var talking: bool = n.bubble and str(n.bubble.text) != ""
		tag.visible = not talking and here.distance_to(at) < 5.5


func _tick_barks(delta: float) -> void:
	for id in world.npc_bodies:
		var n: Dictionary = world.npc_bodies[id]
		bark_cooldown[id] -= delta
		if bark_cooldown[id] <= -3.5:
			n.bubble.text = ""
		if bark_cooldown[id] <= -3.5 and state == "office" and player.global_position.distance_to(n.pos) < 4.0 \
				and rng.randf() < 0.01:
			var barks: Array = dialog_data.npcs[id].barks
			var today: Array = day_data.get("barks", {}).get(id, [])
			if today.size() > 0 and rng.randf() < 0.45:
				barks = today      # today's gossip first
			var line: String = barks[rng.randi() % barks.size()]
			if Banter.roll(rng):   # replays on hard: someone notices it's ALWAYS 1996
				var sim := Banter.sim_npc(id, rng)
				if sim.size() > 0:
					line = str(sim[0])
			n.bubble.text = Hero.text(line)
			bark_cooldown[id] = 0.0
			if id == "vending":
				Audio.sfx("vend_beep", -8.0)
		elif bark_cooldown[id] > 0.0:
			pass


func _unhandled_input(event: InputEvent) -> void:
	if state == "office" and event.is_action_pressed("ability"):
		kit.use()
		get_viewport().set_input_as_handled()
		return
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
	# Keep the elevator prompt honest as clues accumulate.
	for it in interactables:
		if it.get("id", "") == "elevator" and basement:
			it.label = basement.elevator_label()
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
	Run.on_caught()
	Game.save.week_catches = int(Game.save.get("week_catches", 0)) + 1
	Achievements.bump("caught")
	if headphones_stealth() == false and effects.has("headphones"):
		Achievements.unlock("brad_sings")
	_catch_flash()
	if player.is_hidden():
		player.unhide()
	if state == "crt":
		exit_crt()
	if state == "erp":
		if erp_term:
			erp_term.abort("KOWALSKI")
		state = "office"
		erp_audit(8.0)
		hud.popup("+8% audit risk: he saw the ledger", Color(1, 0.6, 0.3))
		if state == "over":
			return
	# Thick Skin III: the first slip each level is waved off
	if Progress.rank("thick") >= 3 and not forgiven_once:
		forgiven_once = true
		await say_lines("boss", ["...Hm. Away from your desk.", "I'll let it slide. THIS time."])
		boss.end_rant()
		return
	var rants: Array = dialog_data.boss.rants
	var rant: Array = rants[rng.randi() % rants.size()]
	var tasks: Array = dialog_data.boss.tasks
	var task: String = tasks[rng.randi() % tasks.size()]
	impossible_tasks.append({"text": task, "done": false})
	apply_penalty(20.0, "Caught!")
	var cost := float(boss_cfg.get("catch_cost", 20)) * float(kit.weakness.get("patience_loss", 1.0)) * day_events.catch_cost_mult()
	var lost := change_patience(-cost, "")
	var lines := rant.duplicate()
	if Banter.roll(rng):            # replays on hard: even he has his doubts
		lines = Banter.sim_boss(rng) + lines
	lines.append("NEW TASK: \"%s\". It's in your Inbox. Reply before you submit ANYTHING." % task)
	await say_lines("boss", lines, false)
	if patience > 0.0:
		await _recovery_talk(-lost)
	dialog_box.close()
	_end_dialog_state()
	_refresh_ide()
	if patience <= 0.0:
		_game_over("review")
		return
	boss.end_rant()


## After a rant the player gets one line to defend themself; the right words win patience back.
func _recovery_talk(lost: float) -> void:
	var rc: Dictionary = dialog_data.boss.recover
	var sig: Dictionary = Hero.info().get("recover", {})     # each developer's own way of talking back
	var keys := ["honest", "signature", "claim"]
	if Progress.rank("root") > 0:
		keys.append("root")
	dialog_box.show_line(Hero.hero_name(), "", rc.prompt, _portrait(Hero.id()), 1.0)
	dialog_box.show_choices(keys.map(func(k): return (str(sig.get("text", "...")) if k == "signature"
		else str(rc[k].get("text_" + Hero.id(), rc[k].text)))))
	var pick: String = keys[await dialog_box.choice_made]
	var reply: Array = []
	match pick:
		"honest":
			reply = rc.honest.reply
			change_patience(lost * clampf(0.4 + Hero.charisma_odds(), 0.15, 0.7), "Apology accepted")
		"signature":
			var odds := clampf(float(sig.get("odds", 0.5)) + Hero.charisma_odds() * 0.5 + Run.talk_odds(), 0.05, 0.95)
			var win := rng.randf() < odds
			if sig.get("needs_fix", false) and not (build_green or bugs_fixed > 0):
				win = false
			reply = sig.get("win", []) if win else sig.get("lose", [])
			change_patience(lost * float(sig.get("gain", 0.7)) if win else -float(sig.get("cost", 5)),
				"That worked" if win else "")
		"claim":
			var did := build_green or bugs_fixed > 0
			reply = rc.claim["true"] if did else rc.claim["false"]
			change_patience(lost * 0.8 if did else -8.0, "Good work noticed" if did else "")
		"root":
			reply = rc.root.reply
			change_patience(lost, "")
			boss_flicker()
			if mystery and Progress.add_fragment("fq", 0):
				mystery.fragment_found.emit("fq", mystery.data.fragments.fq)
	for l in reply:
		await say("boss", l)


func _end_dialog_state() -> void:
	if state == "dialog":
		state = "office"
	if player.state == "busy":
		player.state = "walk"


func _on_dodge() -> void:
	if state == "over":
		return
	dodges += 1
	time_left += 15.0
	change_patience(3.0, "")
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


func _elevator_use() -> void:
	if basement:
		basement.on_elevator()
	else:
		open_elevator(false)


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
			_take_pack(p)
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
			put_on_headphones()
		"pager":
			effects["pager"] = 45.0
			Audio.sfx("pager")
			hud.popup("Pager: boss on the minimap (45 s)", Color(0.5, 1, 0.6))
	p.take()
	_refresh_ide()


## The patio pack: +5 cigarettes, and you light the first one right away.
func _take_pack(p: Pickup) -> void:
	p.take(120.0)
	items.cigarettes = mini(int(items.cigarettes) + PACK_SIZE, PACK_SIZE * 2)
	hud.popup("Pack of cigarettes (%d left)" % int(items.cigarettes), Color(1, 0.85, 0.6))
	light_up()


## Patio-only smoke. Flat lungs cost; focus refreshes to 40s. Chain 3+ still coughs (comedy + noise).
func light_up() -> void:
	if int(items.cigarettes) <= 0 or player.state != "walk":
		return
	items.cigarettes = int(items.cigarettes) - 1
	chain = chain + 1 if _clock - _last_smoke_end < 25.0 else 1
	max_chain = maxi(max_chain, chain)
	if chain >= 3:
		Achievements.unlock("chain3")
	await _smoke()
	kit.satisfy("smoke")
	_last_smoke_end = _clock


func _smoke() -> void:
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
	# Flat cost keeps the vice readable: smoke = focus buff + a stamina hit, not a spreadsheet.
	var cost := 20.0
	player.lungs = maxf(10.0, player.lungs - cost)
	player.stamina = minf(player.stamina, player.max_stamina())
	effects["nicotine"] = 40.0
	if chain >= 3:
		Audio.sfx("cough", 0.0, 0.85)
		player.noise_radius = 14.0
		player.coughed.emit()
		await get_tree().create_timer(0.7).timeout
		Audio.sfx("cough", 0.0, 0.95)
		await get_tree().create_timer(0.8).timeout
		Audio.sfx("cough", -2.0, 0.9)
		await get_tree().create_timer(0.6).timeout
	if player.state == "smoke":
		player.state = "walk"
	var msg := "Nicotine Focus (40 s): clearer hints. %d left." % int(items.cigarettes)
	if chain >= 3:
		msg = "Coughing fit! Boss can hear you. Focus 40 s, %d left." % int(items.cigarettes)
	elif player.lungs <= 30.0:
		msg = "Focus 40 s, but your lungs are shot (%d%%). %d left." % [int(player.lungs), int(items.cigarettes)]
	hud.toast(msg, 3.5, Color(1, 0.85, 0.6))
	_refresh_ide()


func _smoke_particles() -> CPUParticles3D:
	var pt := CPUParticles3D.new()
	if not bool(Game.settings.get("particles", true)):
		pt.amount = 0
		pt.emitting = false
		return pt
	# Low: fewer quads + alpha scissor (no blended overdraw). Medium/High: soft smoke.
	var low := Game.quality() == 0
	pt.amount = 6 if low else 14
	pt.lifetime = 1.6 if low else 2.2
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
	if low:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.4
	else:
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
	cups += 1
	items.coffee = MUG_MAX + Run.mug_extra()
	kit.satisfy("coffee")
	if player.state == "smoke":
		player.state = "walk"
	hud.popup("COFFEE RUSH (15 s)", Color(0.9, 0.7, 0.4))
	hud.toast("Mug refilled (%d sips). Press %s at your desk to drink." % [MUG_MAX + Run.mug_extra(), Controls.key_name("sip")], 3.0,
		Color(0.95, 0.8, 0.55))


## Sip at the desk: faster runs/steps/compiles. Clean boost until cup 3+, then a short crash.
func sip_coffee() -> bool:
	if state != "crt" or desktop.is_busy():
		return false
	if int(items.coffee) <= 0:
		Audio.sfx("click", -6.0)
		desktop.msgbox("Coffee", "Your mug is empty.\n\nRefill it at the break room machine.", "info")
		return false
	items.coffee = int(items.coffee) - 1
	cups += 1
	Audio.sfx("slurp")
	effects["coffee"] = 20.0
	effects.erase("jitters")
	kit.satisfy("coffee")
	if cups >= 5:
		hud.popup("Cup #%d. Maybe water next time." % cups, Color(1, 0.55, 0.4))
	elif cups >= 3:
		hud.popup("COFFEE RUSH (20 s): getting shaky", Color(0.9, 0.7, 0.4))
	else:
		hud.popup("COFFEE RUSH: faster debugging (20 s)", Color(0.9, 0.7, 0.4))
	return true


## Headphones on: the developer's own walkman track (audio/walkman), and a NOW PLAYING note.
func put_on_headphones() -> void:
	var wm: Dictionary = Hero.info().get("walkman", {})
	if not wm.is_empty():
		Achievements.collect("tracks_heard", str(wm.track), 5, "walkman_all")
	if wm.is_empty() or not Audio.walkman_on(str(wm.track)):
		hud.popup("Headphones: boss notices you less (20 s)", Color(1, 0.7, 0.3))
		return
	hud.toast("NOW PLAYING  (%s)\n%s - \"%s\"\n%s" % [wm.get("genre", ""), wm.artist, wm.title, wm.get("quip", "")],
		5.0, Color(1, 0.85, 0.45))


## Brad sings along, so his headphones don't make him any quieter.
func headphones_stealth() -> bool:
	return effects.has("headphones") and not bool(Hero.info().get("walkman", {}).get("sings", false))


func coffee_active() -> bool:
	return effects.has("coffee")


# ------------------------------------------------------------------ ERP hack
## High-hack heroes crack Gary's sticky note earlier; password / crack heroes can go sooner.
func erp_day_needed() -> int:
	var h := Hero.stat("hack")
	if h >= 5:
		return 2
	if h >= 4:
		return 3
	return ERP_DAY


## Vlad / Chang / Dameon can crack the login themselves (no sticky note required).
func erp_can_crack() -> bool:
	return Hero.id() in ["vlad", "chang", "dameon"]


func erp_has_password() -> bool:
	return bool(Game.save.get("erp_password", false))


func erp_day_unlocked() -> bool:
	if level_index >= erp_day_needed():
		return true
	if erp_has_password():
		return true
	if erp_can_crack():
		return true
	return false


func erp_locked_reason() -> String:
	if not erp_day_unlocked():
		return ("MERIDIAN ERP/3\nLOGIN: ____   ACCESS DENIED.\n\n" +
			"Gary changes the password every Monday. Find it, ask for it, or wait until %s when he gets lazy.") % Game.day_name(erp_day_needed())
	if Progress.career_level() < Hero.erp_career(ERP_CAREER):
		return ("MERIDIAN ERP/3\nLOGIN: GARY ... OK. Then 4,000 lines of 1971 ledger code scroll past.\n\n" +
			"You can't make heads or tails of it yet. (Needs Career Level %d, %s. You're level %d.)") % [
				Hero.erp_career(ERP_CAREER), Progress.TITLES[Hero.erp_career(ERP_CAREER) - 1], Progress.career_level()]
	return ""


## Exploration: yellow sticky under the monitor bezel. Non-hack / non-social route to the password.
func _read_erp_sticky() -> void:
	if state != "office" or player.state != "walk":
		return
	Audio.sfx("rustle", -6.0)
	if erp_has_password():
		hud.toast("Sticky note under the bezel:\nPASSWORD: THURSDAY\n(You already knew.)", 3.5, Color(1, 0.95, 0.55))
		return
	Game.grant_erp_password()
	Game.remember_topic("gary", "sticky_note")
	used_once["sticky_note"] = true
	hud.toast("Sticky note under the bezel:\nPASSWORD: THURSDAY\n(Main server / ERP. Don't tell Gary.)", 5.0, Color(1, 0.95, 0.55))


func use_erp() -> void:
	if state != "office" or player.state != "walk":
		return
	var why := erp_locked_reason()
	if why != "":
		Audio.sfx("vend_beep", -6.0, 0.7)
		hud.toast(why, 5.0, Color(0.4, 1.0, 0.5))
		return
	# First early entry: flavor how you got in.
	if level_index < erp_day_needed() and not used_once.has("erp_early_toast"):
		used_once["erp_early_toast"] = true
		if erp_has_password():
			hud.toast("LOGIN: GARY   PASSWORD: THURSDAY\n(You knew the sticky note.)", 3.5, Color(0.45, 1.0, 0.55))
		elif erp_can_crack():
			hud.toast("LOGIN bypassed. You never needed the sticky note.", 3.5, Color(0.45, 1.0, 0.55))
	state = "erp"
	player.state = "hack"
	var to_t: Vector3 = world.erp.node.global_position - player.global_position
	to_t.y = 0.0
	if to_t.length() > 0.1:
		player.model.face_instant(to_t.normalized())
	player.model.play("Talk", 0.6)
	erp_term = ErpTerminal.new()
	erp_term.office = self
	erp_term.closed.connect(_on_erp_closed)
	ui_layer.add_child(erp_term)


func _on_erp_closed() -> void:
	erp_term = null
	if state == "erp":
		state = "office"
	if player.state == "hack":
		player.state = "walk"


## Changes audit risk. Warnings at 50% and 80%; 100% means the auditors arrive.
func erp_audit(d: float) -> void:
	audit = clampf(audit + d, 0.0, 100.0)
	if audit >= 50.0 and _audit_warned < 1:
		_audit_warned = 1
		Audio.sfx("intercom")
		hud.toast("INTERCOM: 'Would whoever keeps rounding the payroll please... stop. Accounting is counting.'", 4.5,
			Color(1, 0.8, 0.45))
	if audit >= 80.0 and _audit_warned < 2:
		_audit_warned = 2
		Audio.sfx("suspicion", -2.0)
		extra_mail.append({"from": "Internal Audit", "subject": "Routine review (not routine)",
			"body": "Dev,\n\nWe are conducting a routine review of irregularities in the payroll ledger.\n\nIt is not routine.\n\nPlease do not leave the building.\n\nInternal Audit"})
		_refresh_ide()
	if audit >= 100.0:
		if erp_term:
			erp_term.abort("AUDIT")
		Game.save.audit_seized = float(Game.save.get("retirement", 0.0)) + erp_pending
		Game.save.retirement = 0.0
		Game.save.audit = 0.0
		erp_pending = 0.0
		Game.save_game()
		_game_over("audit")


# ------------------------------------------------------------------ dialog
func _portrait(id: String) -> Texture2D:
	var path := "res://assets/portraits/%s.png" % id
	return load(path) if ResourceLoader.exists(path) else null


func say(id: String, text: String) -> void:
	var is_you := id == "dev" or id == Hero.id()
	var nm: String = "Mr. Kowalski" if id == "boss" else (dialog_data.npcs[id].name if dialog_data.npcs.has(id) else Hero.hero_name())
	var tt: String = "Your Boss" if id == "boss" else (dialog_data.npcs[id].title if dialog_data.npcs.has(id) else "")
	dialog_box.show_line(nm, tt, Hero.text(text), _portrait(Hero.id() if is_you else id), VOICE.get(id, 1.0))
	await dialog_box.line_done


func say_lines(id: String, lines: Array, finish := true) -> void:
	state = "dialog"
	if player.state in ["walk", "smoke"]:
		player.state = "busy"
	for l in lines:
		await say(id, l)
	if not finish:
		return
	dialog_box.close()
	_end_dialog_state()


func _intro() -> void:
	await get_tree().create_timer(0.8).timeout
	hud.day_card(Game.day_name(level_index).to_upper(), Game.DAY_LINES[clampi(level_index - 1, 0, 4)])
	await get_tree().create_timer(2.6).timeout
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
	talking_id = id
	var n: Dictionary = world.npc_bodies[id]
	player.model.face_instant(n.pos - player.global_position)
	var cm: CharModel = n.node
	var prev_anim := ""
	if cm:
		prev_anim = cm.current
		if id != "linda":
			cm.face_instant(player.global_position - cm.position)
			cm.play("Talk")
	# a hello for whoever you are (once a day), and on hard replays, the odd crack in reality
	if not greeted.has(id) and Banter.greet(id) != "":
		greeted[id] = true
		await say(id, Banter.greet(id))
	if Banter.roll(rng):
		for l in Banter.sim_npc(id, rng):
			await say(id, l)
	if state == "dialog":
		await _run_node(id, "start")
	dialog_box.close()
	if id != "vending" and state == "dialog":
		kit.satisfy("talk")                     # Brad's vice: a good chat
		if kit.talk_cost() > 0.0:               # Chang's weakness: it went on too long
			apply_penalty(kit.talk_cost(), "Awkward small talk")
	if cm:
		cm.play(prev_anim if prev_anim != "" else "Idle")
		if id != "linda" and not n.data.has("wander"):
			cm.face_instant(n.face)
	talking_id = ""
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
		elif s == "@truth":   # Earl: how much he says depends on how much you've noticed
			var lore: int = Game.save.lore.size()
			var tiers: Array = npc.get("truth", [["..."]])
			var ti: int = 0 if lore < 2 else (1 if lore < 6 else (2 if lore < 11 else 3))
			for l2 in tiers[mini(ti, tiers.size() - 1)]:
				out.append(l2)
		elif s == "@tip":
			var tips: Array = npc.get("tips", ["..."])
			out.append(tips[rng.randi() % tips.size()])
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


func _choice_available(id: String, c: Dictionary) -> bool:
	var hid := Hero.id()
	if c.has("once") and used_once.has(c.once):
		return false
	if c.has("only") and not (hid in c.only):
		return false
	if c.has("day") and int(c.day) != level_index:
		return false
	if c.has("min_day") and level_index < int(c.min_day):
		return false
	if c.has("max_day") and level_index > int(c.max_day):
		return false
	if c.has("need_topic") and not Game.has_topic(id, str(c.need_topic)):
		return false
	if c.has("need_any") and not Game.has_any_topic(id, c.need_any):
		return false
	# Cross-NPC: need_topic_from "gary:gary_pw"
	if c.has("need_flag"):
		var flag := str(c.need_flag)
		if flag == "erp_password" and not erp_has_password():
			return false
		if flag.begins_with("topic:"):
			var parts := flag.substr(6).split(":", true, 1)
			if parts.size() < 2 or not Game.has_topic(parts[0], parts[1]):
				return false
	if c.has("forbid_topic") and Game.has_topic(id, str(c.forbid_topic)):
		return false
	if c.has("min_rep") and int(Game.save.reputation.get(id, 0)) < int(c.min_rep):
		return false
	return true


func _remember_choice(id: String, choice: Dictionary) -> void:
	var topic := str(choice.get("topic", choice.get("once", "")))
	if topic != "":
		used_once[topic] = true
		Game.remember_topic(id, topic)
	if choice.has("once"):
		used_once[str(choice.once)] = true
		Game.remember_topic(id, str(choice.once))


func _run_node(id: String, key: String) -> void:
	var tree: Dictionary = dialog_data.npcs[id].tree
	if not tree.has(key):
		return
	var node: Dictionary = tree[key]
	if node.has("once") and used_once.has(node.once) and node.has("alt"):
		node = tree[node.alt]
	elif node.has("once"):
		used_once[node.once] = true
		Game.remember_topic(id, str(node.once))
	for l in _expand(id, node.get("lines", [])):
		await say(id, l)
		if state != "dialog":
			return  # interrupted (e.g. caught mid-conversation)
	var fx: Dictionary = node.get("fx", {})
	if fx.get("gamble", false):
		var rep := int(Game.save.reputation.get(id, 0))
		var good := rng.randf() < (0.5 + 0.1 * rep + (0.2 if Hero.npc_bonus() else 0.0)) * kit.npc_help()
		await _run_node(id, "gamble_good" if good else "gamble_bad")
		return
	_apply_fx(id, fx)
	if node.has("choices"):
		var opts := []
		var hid := Hero.id()
		for c in node.choices:
			if not _choice_available(id, c):
				continue
			opts.append(c)
		if opts.is_empty():
			return
		# each developer words the same choice their own way ("text_vlad", "text_brad", ...)
		# Follow-ups that need a prior topic get a quiet "(they mentioned this)" tag.
		var labels: Array = []
		for c in opts:
			var label := Hero.text(str(c.get("text_" + hid, c.text)))
			if c.has("need_topic") or c.has("need_any") or c.has("need_flag"):
				label = label + "  (follow-up)"
			labels.append(label)
		dialog_box.show_choices(labels)
		var idx: int = await dialog_box.choice_made
		var choice: Dictionary = opts[idx]
		_remember_choice(id, choice)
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
		effects["intel"] = float(fx.intel) * (1.5 if Hero.npc_bonus() else 1.0) * kit.npc_help() * day_events.intel_mult()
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
		kit.satisfy("vending")
		player.stamina = player.max_stamina()
		player.exhausted = false
		Audio.sfx("vend")
		hud.popup("Snack! Stamina restored", Color(0.5, 1, 0.5))
	if fx.has("basement") and basement:
		basement.grant(str(fx.basement))
	if fx.get("password", false):
		if Game.grant_erp_password():
			Audio.sfx("modem", -8.0)
			hud.toast("PASSWORD LEARNED: THURSDAY\n(Main server / ERP login.)", 4.5, Color(0.5, 1.0, 0.55))
		else:
			hud.popup("You already know the password.", Color(0.7, 0.85, 0.7))
	if fx.has("topic"):
		Game.remember_topic(id, str(fx.topic))
		used_once[str(fx.topic)] = true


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
	_start_coding_walkman()
	apply_perf_settings()   # freeze the 3D world buffer while the desktop covers it
	if not _sat_once:
		_sat_once = true
		desktop.open_app("mail")
		desktop.open_app("ide")
	_refresh_ide()


## Personal Walkman / Discman — music while coding without hunting a radio.
func _start_coding_walkman() -> void:
	var wm: Dictionary = Hero.info().get("walkman", {})
	if wm.is_empty():
		return
	if effects.has("headphones"):
		# Floor pickup already running the same track.
		_crt_walkman = false
		return
	if Audio.walkman_on(str(wm.track)):
		_crt_walkman = true
		Achievements.collect("tracks_heard", str(wm.track), 5, "walkman_all")
		if not used_once.has("coding_walkman_toast"):
			used_once["coding_walkman_toast"] = true
			hud.toast("WALKMAN  -  coding mix\n%s - \"%s\"\n%s" % [wm.artist, wm.title, wm.get("quip", "")],
				4.0, Color(1, 0.85, 0.45))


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
	if _crt_walkman and not effects.has("headphones"):
		Audio.walkman_off()
	_crt_walkman = false
	player.model.visible = true
	player.stand_up(world.player_desk.interact_pos)
	cam_override = false
	state = "office"
	apply_perf_settings()   # world on again; idle the desk monitor
	zone = {}
	_update_zone(true)


# ------------------------------------------------------------------ variety, juice, collectibles
## data/banter.json: more barks per coworker, more boss chats and rants.
func _merge_banter() -> void:
	var bd := Banter.data()
	for id in bd.barks:
		if dialog_data.npcs.has(id):
			dialog_data.npcs[id].barks = dialog_data.npcs[id].barks + bd.barks[id]
	dialog_data.boss.chats = dialog_data.boss.chats + bd.boss_chats
	dialog_data.boss.rants = dialog_data.boss.rants + bd.boss_rants


## One golden rubber duck per day, tucked into a corner. Find all five.
func _spawn_golden_duck() -> void:
	var i := (level_index - 1) % GOLDEN_DUCKS.size()
	if Run.mode() != "week" or str(i) in Achievements.stats().get("ducks", []):
		return
	var pk := Pickup.new().setup("golden_duck", GOLDEN_DUCKS[i])
	world.add_child(pk)
	PS1.set_param(pk.mats, "tint", Color(1.0, 0.82, 0.25))
	var pick: Pickup = pk
	pk.interact = add_interactable(pk.position, 1.0, "Pick up the GOLDEN rubber duck", func():
		items.duck += 1
		Audio.sfx("quack", 0.0, 1.3)
		Achievements.unlock("duck1")
		Achievements.collect("ducks", str(i), GOLDEN_DUCKS.size(), "duck_all")
		hud.popup("GOLDEN DUCK! (%d of %d)" % [Achievements.stats().ducks.size(), GOLDEN_DUCKS.size()], Color(1, 0.85, 0.3))
		pick.take(), "pickup")


## Caught: a red flash and a jolt.
func _catch_flash() -> void:
	shake = 1.2
	post_mat.set_shader_parameter("fade_color", Color(0.7, 0.0, 0.0))
	post_mat.set_shader_parameter("fade", 0.45)
	var tw := create_tween()
	tw.tween_method(func(v): post_mat.set_shader_parameter("fade", v), 0.45, 0.0, 0.6)
	tw.tween_callback(func(): post_mat.set_shader_parameter("fade_color", Color(0, 0, 0)))


## Inner thoughts over your head: on replays at harder difficulties, the odd self-aware one.
func _tick_thoughts(delta: float) -> void:
	if state != "office" or Banter.sim_chance() <= 0.0:
		return
	_thought_t -= delta
	if _thought_t > 0.0:
		return
	_thought_t = rng.randf_range(45.0, 80.0)
	if rng.randf() > Banter.sim_chance() * 2.5:
		return
	var txt := Banter.sim_thought(rng)
	if txt == "":
		return
	if _thought_lbl == null:
		_thought_lbl = Label3D.new()
		_thought_lbl.font = WinTheme.font("ui")
		_thought_lbl.font_size = 11
		_thought_lbl.pixel_size = 0.011
		_thought_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_thought_lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_thought_lbl.outline_size = 4
		_thought_lbl.width = 240
		_thought_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_thought_lbl.no_depth_test = true
		_thought_lbl.modulate = Color(0.75, 0.85, 1.0)
		_thought_lbl.position = Vector3(0, 2.25, 0)
		player.add_child(_thought_lbl)
	_thought_lbl.text = "(%s)" % txt
	get_tree().create_timer(5.0).timeout.connect(func():
		if is_instance_valid(_thought_lbl):
			_thought_lbl.text = "")


func _day_achievements(stats: Dictionary) -> void:
	if Hero.id() != "dameon":
		Achievements.collect("heroes_done", Hero.id(), 4, "all_heroes")
	if str(Game.save.get("difficulty", "")) == "deathmarch":
		Achievements.unlock("deathmarch")
	if cups >= 5:
		Achievements.unlock("coffee5")
	match Run.mode():
		"quick":
			Achievements.unlock("quick_shift")
		"daily":
			Achievements.unlock("daily")
	if level_index > Game.LEVEL_COUNT_PLAYABLE:
		Achievements.bump("overtime_days")
	if Game.save.get("retirement", 0.0) >= 50000.0:
		Achievements.unlock("retire")


# ------------------------------------------------------------------ endings
func level_submit(stats: Dictionary) -> void:
	if state == "over":
		return
	for k in day_stats:
		day_stats[k] = int(day_stats[k]) + int(stats.get(k, 0))
	fixed_before += 1 + int(stats.get("bonus", 0))
	var st := Run.on_ticket_closed()
	Achievements.unlock("first_fix")
	if st >= 2:
		hud.popup("STREAK x%d!  (score and XP x%.1f)" % [st, Run.multiplier()], Color(1, 0.85, 0.3))
	if ticket_index < tickets.size() - 1:
		_next_ticket()
		return
	for k in day_stats:
		stats[k] = day_stats[k]
	stats.tickets = tickets.size()
	stats.time_left = time_left
	stats.time_total = time_total
	stats.catches = catches
	stats.dodges = dodges
	stats.smokes = smokes
	stats.max_chain = max_chain
	stats.cups = cups
	stats.lungs = player.lungs
	# ERP transfers clear at 5 PM
	Game.save.retirement = float(Game.save.get("retirement", 0.0)) + erp_pending
	Game.save.audit = audit
	stats.erp_today = erp_pending
	stats.retirement = float(Game.save.get("retirement", 0.0))
	stats.audit = audit
	stats.level = level_index
	stats.title = level.get("title", "")
	stats.patience = patience
	# XP: the fix itself, cleanliness, speed and keeping the boss happy
	var xp := {"Bugs fixed": 60 * level_index * tickets.size(), "Bonus bugs": 40 * int(stats.bonus),
		"No hacks": 30 if int(stats.hacks) == 0 else 0, "Time to spare": int(60.0 * time_left / time_total),
		"Manager patience": int(patience / 4.0)}
	if level_index > Game.LEVEL_COUNT_PLAYABLE or Run.mode() != "week":
		xp["Bugs fixed"] = 60 * mini(level_index, 5) * tickets.size()
	var total := 0
	for k in xp:
		total += int(xp[k])
	if Run.streak() >= 2:                     # the no-catch streak multiplies the day's XP
		xp["Streak x%.1f" % Run.multiplier()] = int(total * (Run.multiplier() - 1.0))
		total = int(total * Run.multiplier())
	stats.streak = Run.streak()
	stats.multiplier = Run.multiplier()
	stats.mode = Run.mode()
	stats.hero = Hero.id()
	_day_achievements(stats)
	stats.xp = xp
	stats.xp_total = total
	stats.anomaly_xp = anomaly_xp
	stats.promotions = Progress.add_xp(total)
	print("[level] submitted ", stats)
	state = "over"
	desktop.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Game.main and Game.main.has_method("level_complete"):
		Game.main.level_complete(stats)


## How you punched the time clock this morning.
func _apply_clock_in() -> void:
	var r := Game.clock_in_result
	Game.clock_in_result = ""
	if r == "perfect":
		Achievements.unlock("perfect_punch")
	if r == "late":
		Achievements.bump("late")
	if r == "late" and Run.late_free():
		get_tree().create_timer(7.5).timeout.connect(func():
			if is_inside_tree() and state != "over":
				hud.popup("Late, but you have a Doctor's Note.", Color(0.8, 0.9, 1)))
	elif r == "late":
		patience = 90.0
		get_tree().create_timer(7.5).timeout.connect(func():
			if is_inside_tree() and state != "over":
				hud.toast("Mr. Kowalski saw you punch in late. Patience -10.", 4.0, Color(1, 0.6, 0.5)))
	elif r == "perfect":
		on_promotions(Progress.add_xp(10))
		get_tree().create_timer(7.5).timeout.connect(func():
			if is_inside_tree() and state != "over":
				hud.popup("Punched in at exactly 9:00. +10 XP", Color(0.6, 1, 0.7)))


func _exit_tree() -> void:
	Audio.walkman_off()     # never carry the headphones into the report card or the next day


func _game_over(reason: String) -> void:
	if state == "over":
		return
	print("[level] game over: ", reason)
	Achievements.unlock("fired")
	if reason == "audit":
		Achievements.unlock("fired_audit")
	if god_mode_used:
		Achievements.unlock("god_mode_fired")
	state = "over"
	desktop.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Game.main and Game.main.has_method("game_over"):
		Game.main.game_over(reason, dialog_data.boss.review if reason == "review" else "")


# ------------------------------------------------------------------ manager patience
## Change the boss's patience (negative = loss). Thick Skin scales losses. Returns the real change.
func change_patience(d: float, why := "") -> float:
	if d < 0.0:
		d *= Progress.patience_loss_mult()
	var before := patience
	patience = clampf(patience + d, 0.0, 100.0)
	var real := patience - before
	if why != "" and absf(real) >= 1.0:
		hud.popup("%s%d patience  %s" % ["+" if real > 0 else "", int(round(real)), why],
			Color(0.55, 1, 0.7) if real > 0 else Color(1, 0.55, 0.4))
	_update_tier()
	return real


func patience_tier() -> String:
	for t in TIERS:
		if patience >= t[0]:
			return t[1]
	return "Final Warning"


func _update_tier() -> void:
	var nt := patience_tier()
	if nt == tier:
		return
	var rank_of := func(x: String) -> int:
		for i in TIERS.size():
			if TIERS[i][1] == x:
				return i
		return 0
	var worse: bool = rank_of.call(nt) > rank_of.call(tier)
	tier = nt
	var tl: Dictionary = dialog_data.boss.tiers
	if worse:
		Audio.sfx("suspicion", -2.0)
		hud.toast(tl.get(nt, nt), 4.0, Color(1, 0.55, 0.4))
		if nt == "Final Warning" and not final_warned:
			final_warned = true
			extra_mail.append({"from": "Human Resources", "subject": "FINAL WRITTEN WARNING", "body": dialog_data.boss.hr_warning})
			_refresh_ide()
	else:
		hud.toast(tl.calmer, 2.5, Color(0.6, 1, 0.7))
	boss.fury = nt in ["Furious", "Final Warning"]


func _tick_patience(delta: float) -> void:
	var vs := {"Furious": 0.22, "Final Warning": 0.42}.get(tier, 0.0) as float
	if vs > 0.0:
		vs *= 0.75 + 0.25 * sin(Time.get_ticks_msec() / 250.0)
	post_mat.set_shader_parameter("vignette", Color(0.6, 0.0, 0.0, vs))
	# quietly working at your desk slowly earns his trust back
	if state == "crt" and patience < 100.0:
		var regen := float(boss_cfg.get("regen", 0.35)) * (1.5 if Progress.rank("thick") >= 2 else 1.0) * Hero.patience_regen() * kit.regen_mult() * day_events.regen_mult()
		patience = minf(100.0, patience + regen * delta)
		_update_tier()


func on_bad_build() -> void:
	change_patience(-float(boss_cfg.get("compile_cost", 5)), "Bad build")


# ------------------------------------------------------------------ progression / side quest
func on_promotions(msgs: Array) -> void:
	for m in msgs:
		Audio.sfx("success")
		hud.toast(m + "\n(Spend skill points in CAREER.EXE on your desktop.)", 4.5, Color(1, 0.9, 0.5))
	if msgs.size() > 0:
		Game.save_game()


func _on_basement_clue(_id: String) -> void:
	if basement and basement.count() >= 4:
		Achievements.unlock("basement_clues4")
	_refresh_ide()


func _on_fragment(_id: String, _text: String) -> void:
	# deliberately quiet: no popup, just a flicker and a new file
	hud.toast("(something was written to NOTES.TXT)", 2.2, Color(0.55, 0.7, 0.6))
	desktop.refresh_icons()
	Game.save_game()


## For a moment you see what he really is.
func boss_flicker() -> void:
	if boss == null:
		return
	Audio.sfx("glitch", -6.0, 0.7)
	var static_sight := Progress.rank("static") > 0
	var tw := create_tween()
	for i in 3:
		tw.tween_callback(func():
			boss.model.set_flash(1.0, Color(0.02, 0.02, 0.03))
			post_mat.set_shader_parameter("glitch", 0.8)
			if static_sight:
				boss.bubble.text = "PID 1971"
				boss.bubble.modulate = Color(0.4, 1, 0.6))
		tw.tween_interval(0.07)
		tw.tween_callback(func():
			boss.model.set_flash(0.0)
			post_mat.set_shader_parameter("glitch", 0.0))
		tw.tween_interval(0.12)
	if static_sight:
		effects["pager"] = maxf(float(effects.get("pager", 0.0)), 5.0)

# ------------------------------------------------------------------ several tickets per day
func _next_ticket() -> void:
	ticket_index += 1
	var tk: Dictionary = tickets[ticket_index]
	desktop.level = tk
	green_rewarded = false
	bonus_rewarded = 0
	build_green = false
	change_patience(10.0, "Ticket closed")
	if desktop.apps.has("ide") and is_instance_valid(desktop.apps["ide"]):
		desktop.apps["ide"].queue_free()
	desktop.apps.erase("ide")
	await get_tree().process_frame
	if state == "crt":
		desktop.open_app("ide")
	_refresh_ide()
	Audio.sfx("pager")
	var msg := "Ticket closed. Nice work.\n\nNew ticket from %s:\n\"%s\"\n\n(Ticket %d of %d today. It's in BugTrack and your Inbox.)" % [
		tk.ticket.from, tk.ticket.subject, ticket_index + 1, tickets.size()]
	if state == "crt":
		desktop.msgbox("New ticket", msg, "info")
	hud.toast("New ticket: %s" % tk.ticket.subject, 4.0, Color(0.7, 0.9, 1))


# ------------------------------------------------------------------ daily drama
func clock_minute() -> int:
	return Game.WORKDAY_START_MIN + int((1.0 - time_left / time_total) * Game.WORKDAY_LENGTH_MIN)


func secs_per_game_minute() -> float:
	return time_total / float(Game.WORKDAY_LENGTH_MIN)


func _tick_days() -> void:
	if state == "transition" or state == "over":
		return
	var evs: Array = day_data.get("events", [])
	var m := clock_minute()
	for i in evs.size():
		if fired_events.has(i) or m < int(evs[i].at):
			continue
		fired_events[i] = true
		_fire_event(evs[i])


func _fire_event(ev: Dictionary) -> void:
	match str(ev.type):
		"intercom":
			Audio.sfx("intercom")
			hud.toast(ev.text, 5.5, Color(1, 0.9, 0.6))
		"email", "fax":
			extra_mail.append({"from": ev.get("from", "FAX MACHINE"), "subject": ev.subject, "body": ev.body})
			_refresh_ide()
			Audio.sfx("pager" if ev.type == "email" else "modem", -8.0 if ev.type == "email" else -14.0)
			hud.toast(("New mail: %s" if ev.type == "email" else "The fax machine prints by itself: %s") % ev.subject, 4.0,
				Color(0.8, 0.9, 1))
		"flicker":
			_flicker()
			hud.toast(ev.text, 4.5, Color(0.75, 0.85, 0.8))
		"bark":
			var n: Dictionary = world.npc_bodies.get(ev.npc, {})
			if not n.is_empty():
				n.bubble.text = ev.text
				bark_cooldown[ev.npc] = 6.0
			hud.toast("%s: \"%s\"" % [dialog_data.npcs[ev.npc].name, ev.text], 4.5, Color(1, 1, 0.85))
		"elevator13":
			open_elevator(false)
			hud.toast(ev.text, 4.5, Color(1, 0.8, 0.6))
		"meeting":
			var secs := float(int(ev.until) - int(ev.at)) * secs_per_game_minute()
			boss.go_to_meeting(secs)
			effects["meeting"] = secs
			hud.toast(ev.text, 5.0, Color(0.6, 0.9, 1))


func _flicker() -> void:
	Audio.sfx("glitch", -12.0, 0.5)
	var tw := create_tween()
	for i in 3:
		tw.tween_callback(func(): post_mat.set_shader_parameter("tint", Color(0.35, 0.35, 0.4)))
		tw.tween_interval(0.08 + 0.05 * i)
		tw.tween_callback(func(): post_mat.set_shader_parameter("tint", Color(1, 1, 1)))
		tw.tween_interval(0.12)


# ------------------------------------------------------------------ wandering staff (Earl)
func _tick_wanderers(delta: float) -> void:
	for id in world.npc_bodies:
		var n: Dictionary = world.npc_bodies[id]
		if n.node == null or not n.data.has("wander"):
			continue
		if state == "dialog" and talking_id == id:
			continue
		if not n.has("w"):
			n.w = {"idx": 0, "path": [], "pause": rng.randf_range(3.0, 6.0)}   # Array, not Packed: shared by reference
		var w: Dictionary = n.w
		var cm: CharModel = n.node
		if w.pause > 0.0:
			w.pause -= delta
			cm.play("Idle")
			continue
		if w.path.is_empty():
			var spots: Array = n.data.wander
			w.idx = (int(w.idx) + 1) % spots.size()
			var goal := Vector3(spots[w.idx][0], 0, spots[w.idx][1])
			w.path = Array(world.path_between(cm.position, goal))
			w.path.append(goal)
		var tgt: Vector3 = w.path[0]  # (Packed arrays inside a Dictionary are copied on access)
		var d := tgt - cm.position
		d.y = 0
		if d.length() < 0.2:
			w.path.remove_at(0)
			if w.path.is_empty():
				w.pause = rng.randf_range(9.0, 16.0)
			continue
		cm.position += d.normalized() * minf(0.95 * delta, d.length())
		cm.face_dir(d, delta, 6.0)
		cm.play("Walk", 0.75)
		n.pos = cm.position
		n.bubble.position = n.pos + Vector3(0, 2.15, 0)
		if n.has("interact"):
			n.interact.pos = n.pos