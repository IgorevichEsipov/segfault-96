extends Node
## Global game state: settings, save data, level progression, command-line test hooks.

const SAVE_PATH := "user://segfault96_save.json"
const LEVEL_COUNT_PLAYABLE := 5   # one work week: Monday (1) .. Friday (5)
const DAYS := ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]
const DAY_LINES := [
	"Week 1 at Meridian Business Systems. Somebody has a case of the Mondays.",
	"Tuesday. Like Monday, but with less of an excuse.",
	"Hump day. The fax machine has been humming to itself.",
	"Thursday. Almost there. The elevator has been very busy.",
	"Casual Friday. Mr. Kowalski is not dressed casually.",
]
const WORKDAY_START_MIN := 540     # 9:00 AM
const WORKDAY_LENGTH_MIN := 480    # ... until the 5:00 PM deadline
const WORKDAY_SPEED := [0.6, 1.0, 1.5]   # Options > Workday length: Short / Normal / Relaxed


static func day_name(i: int) -> String:
	return DAYS[clampi(i - 1, 0, DAYS.size() - 1)]


static func day_short(i: int) -> String:
	return day_name(i).left(3).to_upper()

var settings := {
	"music_vol": 0.75, "sfx_vol": 0.9, "scanlines": true, "dither": true,
	"wobble": 1, "tank_controls": false, "fullscreen": false, "workday": 1,
	# 0=Low (30 FPS, lighter CRT desk, no particles/scanlines/dither), 1=Medium, 2=High
	"quality": 1, "particles": true,
}
var save := _default_save()
var meta := _default_meta()             # survives New Week: unlocks, achievements, lifetime stats
var clock_in_result := ""              # early | perfect | late (from the time clock; read by the office)
var level_index := 1
var args := {}           # parsed "--key=value" user args (after `--`)
var main: Node = null    # scenes/main.tscn root


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	load_game()
	if args.has("hero"):                  # e.g. --hero=vlad --difficulty=crunch (tests / quick starts)
		save.hero = str(args.hero)
	if args.has("difficulty"):
		save.difficulty = str(args.difficulty)
	if args.has("mode"):                  # --mode=quick|daily|overtime   --perks=a,b   --weeks=N (tests)
		save.mode = str(args.mode)
	if args.has("perks"):
		save.perks = Array(str(args.perks).split(","))
	if args.has("weeks"):
		meta.weeks_done = int(args.weeks)
	apply_settings()
	if args.has("autotest"):
		# watchdog: automated runs always terminate
		get_tree().create_timer(float(args.get("timeout", "320" if args.autotest == "m7" else "150")), true).timeout.connect(func():
			print("[test] WATCHDOG TIMEOUT")
			get_tree().quit(2))


static func _default_save() -> Dictionary:
	return {"unlocked": 1, "books": 0, "best": {}, "reputation": {},
		"xp": 0, "sp": 0, "cp": 0, "skills": {}, "lore": [],
		"retirement": 0.0, "audit": 0.0, "hero": "dev", "difficulty": "developer",
		"mode": "week", "perks": [], "streak": 0, "best_streak": 0, "run_seed": 1996, "week_catches": 0,
		"basement_clues": [], "basement_open": false,
		# Hidden Nest Egg path: know the main-server password (THURSDAY) to hit ERP before Gary gets lazy.
		"erp_password": false,
		# Per-NPC topic keys from dialogue choices (carry Mon→Fri within a week).
		"dialog_topics": {}}


## Week-long dialogue memory (per NPC topic keys).
func has_topic(npc: String, topic: String) -> bool:
	var bag: Dictionary = save.get("dialog_topics", {})
	var arr: Array = bag.get(npc, [])
	return topic in arr


func has_any_topic(npc: String, topics: Array) -> bool:
	for t in topics:
		if has_topic(npc, str(t)):
			return true
	return false


func remember_topic(npc: String, topic: String) -> void:
	if topic == "":
		return
	var bag: Dictionary = save.get("dialog_topics", {})
	var arr: Array = bag.get(npc, [])
	if topic in arr:
		return
	arr.append(topic)
	bag[npc] = arr
	save.dialog_topics = bag


func grant_erp_password() -> bool:
	if bool(save.get("erp_password", false)):
		return false
	save.erp_password = true
	return true


static func _default_meta() -> Dictionary:
	return {"unlocked_heroes": [], "achievements": [], "stats": {}, "weeks_done": 0, "best_by_hero": {}, "daily": {}}


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_game() -> void:
	# automated tests always start from defaults: your own progress (skills, XP, settings) must
	# never change what a test sees
	if args.has("autotest") or not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	for k in data.get("settings", {}):
		settings[k] = data.settings[k]
	for k in data.get("save", {}):
		save[k] = data.save[k]
	var m: Dictionary = data.get("meta", {})
	for k in m:
		meta[k] = m[k]
	var d := _default_save()
	for k in d:
		if not save.has(k):
			save[k] = d[k]
	save.unlocked = int(save.unlocked)
	save.books = int(save.books)
	Controls.load_from(data.get("bindings", {}))


func save_game() -> void:
	if args.has("autotest") and not args.has("allow_save"):
		return  # automated tests never touch the player's save
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"settings": settings, "save": save, "meta": meta, "bindings": Controls.bindings}, "  "))


func wipe_progress() -> void:
	save = _default_save()


## 0=Low, 1=Medium, 2=High. Bundles the toggles that matter on weak GPUs.
func apply_quality_preset(q: int) -> void:
	settings.quality = clampi(q, 0, 2)
	match int(settings.quality):
		0:
			settings.scanlines = false
			settings.dither = false
			settings.particles = false
		1:
			settings.scanlines = true
			settings.dither = true
			settings.particles = true
		_:
			settings.scanlines = true
			settings.dither = true
			settings.particles = true


func quality() -> int:
	return clampi(int(settings.get("quality", 1)), 0, 2)


func apply_settings() -> void:
	RenderingServer.global_shader_parameter_set("ps1_snap_res",
		[Vector2(640, 480), Vector2(320, 240), Vector2(160, 120)][clampi(int(settings.wobble), 0, 2)])
	# Cap FPS on Low so weak CPUs/iGPUs stay smooth instead of rendering 60 discarded frames.
	if not args.has("autotest"):
		Engine.max_fps = 30 if quality() == 0 else 60
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode and not args.has("autotest"):
		DisplayServer.window_set_mode(mode)
	if has_node("/root/Audio"):
		get_node("/root/Audio").apply_volumes()


func level_path(i: int) -> String:
	return "res://data/levels/level%d.json" % i


func load_level_data(i: int) -> Dictionary:
	if Run.is_generated(i):          # Quick Shift, Daily Standup, Overtime: generated tickets
		return Run.make_level(i)
	return load_level_file(i)


## The hand-written day from data/levels (no generation).
func load_level_file(i: int) -> Dictionary:
	var f := FileAccess.open(level_path(i), FileAccess.READ)
	if f == null:
		push_error("missing level %d" % i)
		return {}
	var lv: Dictionary = JSON.parse_string(f.get_as_text())
	# follow-up tickets for the same day (data/levels/levelN_tickets.json)
	var extra = load_json("res://data/levels/level%d_tickets.json" % i)
	if extra:
		lv.extra_tickets = extra.get("tickets", [])
	return lv


func load_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	return JSON.parse_string(f.get_as_text()) if f else null


## Save a screenshot of the root viewport (used by the automated tests).
func screenshot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://tools/test/out")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join(file_name + ".png"))
	print("[test] screenshot ", file_name)
