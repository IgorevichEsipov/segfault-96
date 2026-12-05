class_name Run
extends RefCounted
## The current run: game mode (week / quick / daily / overtime), morning perks (they stack for the
## week), the no-catch streak, and the generated days for the endless modes. Week-scoped state lives
## in Game.save; lifetime stats live in Game.meta. All perk effects are read from here.

const QUICK_SECS := 330.0
static var _perks: Dictionary = {}


static func mode() -> String:
	return str(Game.save.get("mode", "week"))


static func perk_data() -> Dictionary:
	if _perks.is_empty():
		for p in Game.load_json("res://data/perks.json").perks:
			_perks[p.id] = p
	return _perks


static func has(id: String) -> bool:
	return id in Game.save.get("perks", [])


static func add_perk(id: String) -> void:
	if not Game.save.has("perks"):
		Game.save.perks = []
	if not (id in Game.save.perks):
		Game.save.perks.append(id)
	Achievements.bump("perks_drafted")


## Three perks you don't have yet (and have unlocked), for the morning draft.
static func draft_options(r: RandomNumberGenerator) -> Array:
	var pool: Array = []
	for id in perk_data():
		var p: Dictionary = perk_data()[id]
		if has(id):
			continue
		if p.has("unlock") and not Achievements.has(p.unlock):
			continue
		pool.append(p)
	var out: Array = []
	while out.size() < 3 and pool.size() > 0:
		out.append(pool.pop_at(r.randi() % pool.size()))
	return out


## Crunch Time and Death March are proper runs: get fired and the week is over.
static func permadeath() -> bool:
	return mode() in ["week", "overtime"] and str(Game.save.get("difficulty", "developer")) in ["crunch", "deathmarch"]


# ---- perk effects
static func walk_mult() -> float: return 1.12 if has("ergo_chair") else 1.0
static func noise_mult() -> float: return 0.75 if has("noise_cancel") else 1.0
static func step_mult() -> float: return 0.85 if has("second_monitor") else 1.0
static func hint_bonus() -> int: return 1 if has("sticky_notes") else 0
static func mug_extra() -> int: return 2 if has("thermos") else 0
static func patience_loss_mult() -> float: return 0.85 if has("thick_skin") else 1.0
static func charges_extra() -> int: return 1 if has("extra_charge") else 0
static func floppy_extra() -> int: return 2 if has("floppy_box") else 0
static func duck_extra() -> int: return 1 if has("rubber_duck") else 0
static func craving_mult() -> float: return 1.3 if has("cool_vice") else 1.0     # longer to fill
static func late_free() -> bool: return has("late_pass")
static func streak_rate() -> int: return 2 if has("streak_bonus") else 1
static func time_bonus() -> float: return 45.0 if has("deadline_ext") else 0.0
static func talk_odds() -> float: return 0.15 if has("smooth_talker") else 0.0
static func detect_mult() -> float: return 0.85 if has("ghost") else 1.0


# ---- streak (tickets closed in a row without getting caught)
static func streak() -> int:
	return int(Game.save.get("streak", 0))


static func on_ticket_closed() -> int:
	Game.save.streak = streak() + streak_rate()
	Game.save.best_streak = maxi(int(Game.save.get("best_streak", 0)), streak())
	if streak() >= 5:
		Achievements.unlock("streak5")
	if streak() >= 10:
		Achievements.unlock("streak10")
	return streak()


static func on_caught() -> void:
	Game.save.streak = 0


static func multiplier() -> float:      # applied to the day's XP and score
	return 1.0 + 0.1 * mini(streak(), 10)


# ---- levels for the endless / short modes
static func daily_seed() -> int:
	return int(Time.get_date_string_from_system().replace("-", ""))


static func is_generated(day: int) -> bool:
	return mode() in ["quick", "daily"] or day > Game.LEVEL_COUNT_PLAYABLE


## A playable level dictionary for generated days: hand-tuned boss/pickups from the nearest real
## day, with procedurally generated tickets.
static func make_level(day: int) -> Dictionary:
	var base_day := clampi(day, 1, Game.LEVEL_COUNT_PLAYABLE)
	var seed_v := int(Game.save.get("run_seed", 1996)) * 31 + day
	var tickets := 3
	var tier := 1 + (day - Game.LEVEL_COUNT_PLAYABLE if day > Game.LEVEL_COUNT_PLAYABLE else 0)
	match mode():
		"quick":
			base_day = 2
			tickets = 1
			seed_v = randi()
		"daily":
			base_day = 3
			tickets = 2
			seed_v = daily_seed()
	var lv: Dictionary = Game.load_level_file(base_day)
	var t := BugGen.generate(seed_v, tier)
	for k in ["file", "ticket", "code", "bugs", "trace", "fixed_trace", "hints", "duck", "generated", "family"]:
		lv[k] = t[k]
	lv.erase("requires_note")
	lv.erase("intro")
	lv.extra_tickets = []
	for i in range(1, tickets):
		lv.extra_tickets.append(BugGen.generate(seed_v + i * 7919, tier))
	lv.title = {"quick": "Quick Shift", "daily": "Daily Standup %s" % Time.get_date_string_from_system()}.get(mode(),
		"Overtime, Day %d" % (day - Game.LEVEL_COUNT_PLAYABLE))
	if mode() == "quick":
		lv.time_limit = QUICK_SECS
	if day > Game.LEVEL_COUNT_PLAYABLE:       # Overtime: he only gets worse
		var b: Dictionary = lv.get("boss", {}).duplicate()
		var k := 1.0 + 0.07 * (day - Game.LEVEL_COUNT_PLAYABLE)
		b.speed = float(b.get("speed", 1.5)) * minf(k, 1.6)
		b.detect_mult = float(b.get("detect_mult", 1.0)) * minf(k, 1.8)
		lv.boss = b
		lv.time_limit = maxf(600.0, float(lv.get("time_limit", 780)) - 20.0 * (day - Game.LEVEL_COUNT_PLAYABLE))
	return lv
