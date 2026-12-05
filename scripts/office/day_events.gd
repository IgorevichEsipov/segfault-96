class_name DayEvents
extends Node
## Random office events (data/events.json): one per day (two on Death March), announced over the
## intercom and bending the day's rules for a while: pizza party, fire drill, printer jam, CEO
## visit, broken AC, brownout, mandatory fun, network down, donut day.

var office: Node
var plan: Array = []          # [{ev, at (clock minute), until, state: pending|active|done}]
var active := {}              # id -> event dict while running
var pizza_it: Dictionary = {}
var _flick_t := 0.0
var rng := RandomNumberGenerator.new()


func setup(o: Node, day: int) -> void:
	office = o
	rng.seed = int(Game.save.get("run_seed", 1996)) * 977 + day * 13 + (Run.daily_seed() if Run.mode() == "daily" else 0)
	if Run.mode() == "quick":
		rng.randomize()
	var evs: Array = Game.load_json("res://data/events.json").events.duplicate()
	var n := 2 if str(Game.save.get("difficulty", "")) == "deathmarch" else 1
	if Game.args.has("event"):                        # tests: --event=pizza
		for e in evs:
			if e.id == Game.args.event:
				plan.append({"ev": e, "at": 541, "until": 541 + int(e.mins), "state": "pending"})
		return
	for i in n:
		if evs.is_empty():
			break
		var e: Dictionary = evs.pop_at(rng.randi() % evs.size())
		var at := rng.randi_range(int(e.at[0]), int(e.at[1]))
		if Run.mode() == "quick":
			at = 560 + i * 120                    # short shift: it happens early
		plan.append({"ev": e, "at": at, "until": at + int(e.mins), "state": "pending"})


func is_on(id: String) -> bool:
	return active.has(id)


func current_name() -> String:
	for id in active:
		return str(active[id].name)
	return ""


func _process(delta: float) -> void:
	if office == null or office.state == "over":
		return
	var now: int = office.clock_minute()
	for p in plan:
		if p.state == "pending" and now >= p.at:
			p.state = "active"
			_start(p.ev, p)
		elif p.state == "active" and now >= p.until:
			p.state = "done"
			_end(p.ev)
	if is_on("power_flicker"):
		_flick_t -= delta
		if _flick_t <= 0.0:
			_flick_t = rng.randf_range(4.0, 9.0)
			office.post_mat.set_shader_parameter("fade", 0.6)
			get_tree().create_timer(0.35).timeout.connect(func():
				if is_instance_valid(office) and not office.effects.has("blackout"):
					office.post_mat.set_shader_parameter("fade", 0.0))
	if is_on("heat_wave") and office.player.is_running:
		office.player.stamina = maxf(0.0, office.player.stamina - 8.0 * delta)


func _secs_left(p: Dictionary) -> float:
	return float(p.until - office.clock_minute()) * float(office.secs_per_game_minute())


func _start(e: Dictionary, p: Dictionary) -> void:
	active[e.id] = e
	Audio.sfx("intercom")
	office.hud.toast("%s\n(%s: %s)" % [e.intercom, e.name, e.desc], 6.0, Color(1, 0.85, 0.5))
	office.effects["event"] = _secs_left(p)
	Achievements.collect("events_seen", str(e.id), Game.load_json("res://data/events.json").events.size(), "events_all")
	var b: Boss = office.boss
	match str(e.id):
		"fire_drill":
			if b.visible:
				b.go_to_meeting(_secs_left(p))
			b.elevator_timer = maxf(b.elevator_timer, _secs_left(p))
		"mandatory_fun":
			b.go_to_meeting(_secs_left(p))
		"pizza":
			var spot: Vector3 = office.world.pickup_spots.get("break_table", Vector3(12.2, 0.76, -5.9))
			pizza_it = office.add_interactable(spot, 1.4, "Grab a slice of pizza", _eat_pizza, "pizza")


func _end(e: Dictionary) -> void:
	active.erase(e.id)
	office.effects.erase("event")
	office.hud.toast(str(e.end), 4.0, Color(0.8, 0.9, 1))
	if e.id == "pizza" and not pizza_it.is_empty():
		pizza_it.enabled = false
	if e.id == "power_flicker":
		office.post_mat.set_shader_parameter("fade", 0.0)


func _eat_pizza() -> void:
	if pizza_it.is_empty() or not pizza_it.enabled:
		return
	pizza_it.enabled = false
	Audio.sfx("vend")
	office.player.stamina = office.player.max_stamina()
	office.kit.satisfy("vending")
	office.hud.popup("Pizza! Stamina restored", Color(1, 0.8, 0.4))


# ---- modifiers the rest of the game reads
func hear_mult() -> float:
	return 0.4 if is_on("printer_jam") else 1.0


func detect_mult() -> float:
	return 0.7 if is_on("power_flicker") else 1.0


func catch_cost_mult() -> float:
	return 2.0 if is_on("ceo_visit") else 1.0


func boss_speed_mult() -> float:
	return 0.7 if is_on("ceo_visit") else 1.0


func ide_slow() -> float:
	return 1.4 if is_on("network_down") else 1.0


func regen_mult() -> float:
	return 1.5 if is_on("donut_day") else 1.0


func intel_mult() -> float:
	return 1.6 if is_on("donut_day") else 1.0
