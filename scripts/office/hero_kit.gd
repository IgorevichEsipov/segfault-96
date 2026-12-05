class_name HeroKit
extends Node
## The playing developer's kit, live in the office: their special ability (limited charges per
## day), their weakness (always on) and their vice (a craving that fills during the day; feed it
## for a short reward, ignore it and withdrawal kicks in until you do). Data: data/characters.json.

const REWARD_SECS := 40.0

var office: Node
var ability: Dictionary = {}
var weakness: Dictionary = {}
var vice: Dictionary = {}
var charges := 0
var craving := 0.0            # 0..100
var fill_secs := 240.0        # real seconds from fed to withdrawal
var sweeper_time := 0.0
var _outburst_t := 20.0
const OUTBURSTS := ["*&%#@ VENDING MACHINE!", "WHO ATE MY *#@% CHIPS?!", "I swear to *&%$ if I don't eat soon...",
	"#@!% THIS #@!% BUG!", "Somebody get me a %&#@ candy bar!"]


func setup(o: Node) -> void:
	office = o
	var inf := Hero.info()
	ability = inf.get("ability", {})
	weakness = inf.get("weakness", {})
	vice = inf.get("vice", {})
	charges = int(ability.get("charges", 0)) + Run.charges_extra()
	# the craving clock scales with the length of the day (workday option, difficulty)
	fill_secs = float(vice.get("minutes", 4.0)) * 60.0 * float(office.time_total) / 900.0 * Run.craving_mult()
	craving = 35.0      # you walk in wanting it a little already


# ------------------------------------------------------------------ ability
func ability_name() -> String:
	return str(ability.get("name", ""))


func can_use() -> String:
	if ability.is_empty():
		return "No special ability."
	if charges <= 0:
		return "%s is used up for today." % ability_name()
	var where: String = ability.get("where", "any")
	if where == "crt" and office.state != "crt":
		return "%s only works at your PC." % ability_name()
	if where == "office" and office.state != "office":
		return "%s only works out on the floor." % ability_name()
	if office.state not in ["office", "crt"]:
		return "Not now."
	if ability.get("id", "") == "water_cooler":
		var b: Boss = office.boss
		if not b.visible or b.global_position.distance_to(office.player.global_position) > 10.0:
			return "Nobody to schmooze: the boss isn't nearby."
	if ability.get("id", "") == "god_mode":
		var ide: IDEApp = office.desktop.ide()
		if ide == null or ide.main_fixed:
			return "Nothing left to fix on this ticket."
	return ""


func use() -> bool:
	var why := can_use()
	if why != "":
		Audio.sfx("error", -8.0)
		_say(why, Color(1, 0.6, 0.5))
		return false
	charges -= 1
	var b: Boss = office.boss
	match str(ability.id):
		"look_busy":
			b.detection = 0.0
			b.immunity = maxf(b.immunity, 5.0)
			office.change_patience(5.0, "Looking busy")
			Audio.sfx("key", -2.0)
			_say("LOOK BUSY: furious typing noises. Suspicion gone.", Color(0.6, 0.9, 1))
		"deep_focus":
			office.effects["focus"] = 30.0
			Audio.sfx("crt_on", -6.0)
			_say("DEEP FOCUS: the office fades away. Everything runs 3x faster.", Color(0.6, 0.9, 1))
		"kill_switch":
			Achievements.unlock("kill_switch")
			office.effects["blackout"] = 15.0
			b.detection = 0.0
			b.immunity = maxf(b.immunity, 15.0)
			office.post_mat.set_shader_parameter("fade", 0.55)
			Audio.sfx("hum", 0.0, 0.5)
			_say("KILL SWITCH: the breaker trips. Nobody can see a thing for 15 seconds.", Color(0.8, 0.8, 1))
		"water_cooler":
			b.detection = 0.0
			b.immunity = maxf(b.immunity, 15.0)
			b.hold(15.0, "...and THAT's how I got my handicap down to 30!")
			Audio.sfx("blip")
			_say("WATER COOLER MOMENT: the boss is telling Brad about his golf game. 15 seconds.", Color(0.6, 1, 0.7))
		"god_mode":
			office.god_mode_used = true
			var ide: IDEApp = office.desktop.ide()
			for bug in ide.bugs:
				if bug.get("main", false) and bug.fixes.size() > 0:
					ide.working[int(bug.line) - 1] = bug.fixes[0]
			ide._sync_lines()
			ide._refresh()
			ide._compile()
			_say("GOD MODE: Dameon cracks his knuckles and types the fix without looking.", Color(1, 0.85, 0.4))
	return true


func _say(t: String, c: Color) -> void:
	office.hud.toast(t, 3.5, c)          # wraps, so long lines never run off the screen


# ------------------------------------------------------------------ vice
func satisfy(kind: String) -> void:
	if vice.is_empty() or str(vice.get("satisfy", "")) != kind:
		return
	var was_withdrawal: bool = office.effects.has("withdrawal")
	craving = 0.0
	office.effects.erase("withdrawal")
	office.effects["satisfied"] = REWARD_SECS
	Achievements.collect("vices_fed", str(vice.id), 5, "all_vices")
	if vice.id == "schmoozing":
		office.change_patience(6.0, "Networking")
	office.hud.popup(("%s: withdrawal over" if was_withdrawal else "%s: satisfied") % vice.name, Color(0.6, 1, 0.6))


func in_withdrawal() -> bool:
	return office.effects.has("withdrawal")


func satisfied() -> bool:
	return office.effects.has("satisfied")


func _process(delta: float) -> void:
	if office == null:
		return
	Hero.runtime_noise = noise_mult() * Run.noise_mult()
	Hero.runtime_detect = detect_mult() * Run.detect_mult() * (office.day_events.detect_mult() if office.day_events else 1.0)
	if office.state in ["over", "transition"] or vice.is_empty():
		return
	# the blackout fades back in
	if ability.get("id", "") == "kill_switch" and not office.effects.has("blackout"):
		var fv = office.post_mat.get_shader_parameter("fade")
		if fv != null and float(fv) > 0.0:
			office.post_mat.set_shader_parameter("fade", 0.0)
	# Chang's handheld: time spent with Bug Sweeper open and in front at his desk
	if vice.get("satisfy", "") == "sweeper" and office.state == "crt":
		var sw = office.desktop.apps.get("sweeper")
		if sw != null and is_instance_valid(sw) and sw.active:
			sweeper_time += delta
			if sweeper_time >= 6.0:
				sweeper_time = 0.0
				satisfy("sweeper")
	if satisfied():
		return
	var was := craving
	craving = minf(100.0, craving + 100.0 * delta / fill_secs)
	if was < 75.0 and craving >= 75.0:
		office.hud.popup("Craving: %s" % vice.name, Color(1, 0.85, 0.5))
	if craving >= 100.0 and not in_withdrawal():
		office.effects["withdrawal"] = 99999.0
		Achievements.unlock("withdrawal")
		Audio.sfx("suspicion", -8.0, 0.8)
		office.hud.toast("WITHDRAWAL: %s\n%s" % [vice.name, vice.get("withdrawal", "")], 4.5, Color(1, 0.6, 0.45))
	# Dameon, hangry: loud outbursts the boss can hear
	if in_withdrawal() and vice.id == "junk_food" and office.state == "office":
		_outburst_t -= delta
		if _outburst_t <= 0.0:
			_outburst_t = randf_range(18.0, 28.0)
			office.player.noise_radius = 12.0
			office.player.coughed.emit()
			office.hud.popup(OUTBURSTS[randi() % OUTBURSTS.size()], Color(1, 0.5, 0.4))


# ------------------------------------------------------------------ modifiers the game reads
func step_mult() -> float:          # multiplies the IDE step interval / compile time (lower = faster)
	var m := 1.0
	if office.effects.has("focus"):
		m *= 0.33
	if in_withdrawal() and vice.id == "coffee":
		m *= 1.35
	if satisfied() and vice.id == "junk_food":
		m *= 0.8
	return m


func walk_mult() -> float:
	if in_withdrawal() and vice.id == "coffee":
		return 0.82
	if satisfied() and vice.id == "coffee":
		return 1.1
	return 1.0


func hint_delta() -> int:
	if vice.get("id", "") == "handheld":
		if in_withdrawal():
			return -1
		if satisfied():
			return 1
	return 0


func detect_mult() -> float:
	if vice.get("id", "") == "cigarettes":
		if in_withdrawal():
			return 1.3
		if satisfied():
			return 0.8
	return 1.0


func noise_mult() -> float:
	var m := float(weakness.get("noise", 1.0))
	if in_withdrawal() and vice.get("id", "") == "cigarettes":
		m *= 1.4
	return m


func regen_mult() -> float:
	if in_withdrawal() and vice.get("id", "") == "schmoozing":
		return 0.0
	return 1.0


func npc_help() -> float:
	return float(weakness.get("npc_help", 1.0))


func talk_cost() -> float:
	return float(weakness.get("talk_cost", 0.0))
