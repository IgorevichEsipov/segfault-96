class_name Hero
extends RefCounted
## The playable developer and the difficulty chosen at New Week, read from data/characters.json.
## Stats run 1-5 (3 = baseline); every gameplay modifier they cause lives here, in one place.
## Game.save.hero / Game.save.difficulty belong to the current week; Game.meta.unlocked_heroes
## survives New Week (e.g. Dameon, once earned).

static var _data: Dictionary = {}
# live multipliers from the developer's weakness / vice, refreshed every frame by HeroKit
static var runtime_noise := 1.0
static var runtime_detect := 1.0


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Game.load_json("res://data/characters.json")
	return _data


static func id() -> String:
	var h: String = str(Game.save.get("hero", "dev"))
	return h if data().heroes.has(h) else "dev"


static func info(h := "") -> Dictionary:
	return data().heroes.get(h if h != "" else id(), data().heroes.dev)


static func hero_name() -> String:
	return str(info().name)


static func stat(s: String, h := "") -> int:
	return int(info(h).stats.get(s, 3))


static func _d(s: String) -> int:
	return stat(s) - 3


static func is_unlocked(h: String) -> bool:
	var inf := info(h)
	if inf.get("locked", false):
		return false
	if not inf.has("unlock"):
		return true
	return h in Game.meta.get("unlocked_heroes", [])


static func unlock(h: String) -> bool:
	if h in Game.meta.unlocked_heroes:
		return false
	Game.meta.unlocked_heroes.append(h)
	Game.save_game()
	return true


# ---- difficulty
static func difficulty() -> Dictionary:
	var want: String = str(Game.save.get("difficulty", "developer"))
	for d in data().difficulties:
		if d.id == want:
			return d
	return data().difficulties[1]


static func _diff(k: String) -> float:
	return float(difficulty().get(k, 1.0))


# ---- modifiers (multiplied into the existing systems)
static func debug_speed() -> float:          # run/step speed
	return 1.0 + 0.15 * _d("debug")


static func compile_mult() -> float:         # compile time
	return 1.0 - 0.12 * _d("debug")


static func hint_bonus() -> int:
	return 1 if stat("debug") >= 5 else 0


static func bad_build_mult() -> float:       # time lost to a wrong fix
	return 1.0 - 0.15 * _d("debug")


static func hack_risk_mult() -> float:       # ERP audit risk per batch
	return 1.0 - 0.18 * _d("hack")


static func hack_payout_mult() -> float:
	return 1.0 + 0.25 * _d("hack")


static func hack_visibility() -> float:      # how much more visible you are at the ERP console
	return 1.3 - 0.12 * _d("hack")


static func erp_career(default_level: int) -> int:
	var h := stat("hack")
	if h >= 5:
		return 3
	if h <= 1:
		return default_level + 1
	return default_level


static func charisma_odds() -> float:        # added to talk-back success odds
	return 0.1 * _d("charisma")


static func patience_regen() -> float:
	return 1.0 + 0.2 * _d("charisma")


static func npc_bonus() -> bool:             # coworkers give a little extra
	return stat("charisma") >= 5


static func detect_mult() -> float:
	return (1.0 - 0.1 * _d("stealth")) * _diff("detect") * runtime_detect


static func noise_mult() -> float:
	return (1.0 - 0.12 * _d("stealth")) * runtime_noise


static func patience_loss_mult() -> float:
	return _diff("patience_loss") * Run.patience_loss_mult()


static func time_mult() -> float:
	return _diff("time")


static func boss_speed() -> float:
	return _diff("boss_speed")


## Dialog, mail and tickets were written to "Dev": address whoever is actually playing
## (the default developer is Terry).
static func text(s: String) -> String:
	if hero_name() == "Dev" or not s.contains("Dev"):
		return s
	var re := RegEx.create_from_string("\\bDev\\b")
	return re.sub(s, hero_name(), true)
