extends Node
## Root of the game. Swaps between the boot/title screen, office levels, the report card,
## the BSOD game-over screen and the end-of-demo screen. Owns pause and the scanline overlay.

var screen: Node = null
var scanlines: ColorRect
var overlay: CanvasLayer
var pause_menu: PauseMenu = null
var just_unlocked := ""   # developer unlocked by the week just finished (announced on the end screen)


func _ready() -> void:
	Game.main = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay = CanvasLayer.new()
	overlay.layer = 50
	add_child(overlay)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	scanlines = ColorRect.new()
	scanlines.set_anchors_preset(Control.PRESET_FULL_RECT)
	scanlines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/scanlines.gdshader")
	scanlines.material = m
	layer.add_child(scanlines)
	apply_settings()
	var start: String = Game.args.get("start", "office" if Game.args.has("autotest") else "title")
	match start:
		"office":
			start_level(int(Game.args.get("level", "1")))
		"report":
			level_complete({"level": 1, "title": "Off By One", "time_left": 141.0, "time_total": 360.0,
				"compile_fails": 1, "hacks": 0, "bonus": 1, "bonus_total": 1, "catches": 1, "dodges": 2,
				"smokes": 1, "lungs": 80.0})
		"bsod":
			game_over("review", "After careful consideration, management has decided to transition your role\ninto an exciting opportunity elsewhere.")
		"demo_end":
			show_demo_end()
		"ending":
			_force_ending_save(str(Game.args.get("ending", "bad")))
			show_ending(str(Game.args.get("ending", "")))
		"perkdraft":
			_morning_perk(int(Game.args.get("level", "1")))
		"clockin":
			clock_in(int(Game.args.get("level", "1")))
		"cover":
			set_screen(CoverArt.new())   # store art renderer (marketing/steam)
		_:
			show_title()
	if Game.args.has("shot"):
		get_tree().create_timer(float(Game.args.get("shot_delay", "1.5"))).timeout.connect(func():
			await Game.screenshot(str(Game.args.shot))
			get_tree().quit())


func apply_settings() -> void:
	scanlines.visible = bool(Game.settings.scanlines)
	if screen is Office:
		var o := screen as Office
		o.post_mat.set_shader_parameter("dither_on", bool(Game.settings.dither))
		o.player.tank_controls = bool(Game.settings.tank_controls)
		o.apply_perf_settings()


func set_screen(n: Node) -> void:
	if pause_menu:
		pause_menu.queue_free()
		pause_menu = null
	get_tree().paused = false
	if screen:
		screen.queue_free()
	screen = n
	n.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(n)
	move_child(n, 0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func show_title() -> void:
	set_screen(TitleScreen.new())


## Start a workday the dramatic way: punch the time clock, ride the elevator, then the office.
## (Automated tests go straight in.)
func clock_in(i: int) -> void:
	if Game.args.has("autotest"):
		start_level(i)
		return
	var ci := ClockIn.new()
	ci.day = i
	ci.finished.connect(func():
		Game.clock_in_result = ci.result
		_morning_perk(i))
	set_screen(ci)


## Week and Overtime runs draft a perk every morning (they stack); short modes go straight in.
func _morning_perk(i: int) -> void:
	if not (Run.mode() in ["week", "overtime"]):
		start_level(i)
		return
	var pd := PerkDraft.new()
	pd.day = i
	pd.picked.connect(func(_id): start_level(i))
	set_screen(pd)


## Start a game mode from the title: week (New Week), quick (Quick Shift), daily (Daily Standup).
func new_run(mode: String, hero: String, difficulty: String) -> void:
	Game.wipe_progress()
	Game.save.hero = hero
	Game.save.difficulty = difficulty
	Game.save.mode = mode
	Game.save.run_seed = Run.daily_seed() if mode == "daily" else randi() % 1000000
	Game.save_game()
	clock_in(1)


func achievement_popup(a: Dictionary) -> void:
	FxLayers.achievement(overlay, a)


func start_level(i: int) -> void:
	Game.level_index = i
	var o := Office.new()
	o.level_index = i
	set_screen(o)


func level_complete(stats: Dictionary) -> void:
	var rc := ReportCard.new()
	rc.setup(stats)
	var lv := int(stats.level)
	if rc.rating == "S":
		Achievements.unlock("s_rank")
	# best rating per developer and day (lifetime), and today's Daily Standup score
	var bh: Dictionary = Game.meta.best_by_hero
	if not bh.has(Hero.id()):
		bh[Hero.id()] = {}
	var key := str(lv) if Run.mode() == "week" else Run.mode()
	if int(bh[Hero.id()].get(key, {}).get("score", -1)) < rc.score:
		bh[Hero.id()][key] = {"score": rc.score, "rating": rc.rating}
	if Run.mode() == "daily":
		var dk := str(Run.daily_seed())
		Game.meta.daily[dk] = maxi(int(Game.meta.daily.get(dk, 0)), rc.score)
	if Run.mode() == "quick" or Run.mode() == "daily":
		Game.save_game()
		Audio.set_music_mode("normal")
		set_screen(rc)
		return
	if Run.mode() == "overtime":
		Game.save.unlocked = lv + 1
	else:
		Game.save.unlocked = maxi(int(Game.save.unlocked), mini(lv + 1, Game.LEVEL_COUNT_PLAYABLE))
	if lv == Game.LEVEL_COUNT_PLAYABLE and Run.mode() == "week":     # clocked out on Friday
		Game.meta.weeks_done = int(Game.meta.get("weeks_done", 0)) + 1
		Achievements.unlock("first_week")
		if int(Game.save.get("week_catches", 0)) == 0:
			Achievements.unlock("no_catch_week")
	var best: Dictionary = Game.save.best
	if not best.has(str(lv)) or int(best[str(lv)].score) < rc.score:
		best[str(lv)] = {"score": rc.score, "rating": rc.rating}
	# a strong week (three or more days rated A or better) unlocks Dameon for good
	if lv >= Game.LEVEL_COUNT_PLAYABLE:
		var good := 0
		for k in best:
			if str(best[k].rating).begins_with("A"):
				good += 1
		if good >= 3 and Hero.unlock("dameon"):
			just_unlocked = "dameon"
			Achievements.unlock("dameon")
	Game.save_game()
	Audio.set_music_mode("normal")
	set_screen(rc)


func game_over(reason: String, detail := "") -> void:
	var b := BSOD.new()
	b.reason = reason
	b.detail = detail
	set_screen(b)


## Friday clock-out: elevator finale, then the README end screen.
func show_ending(forced := "") -> void:
	var ee := EndingElevator.new()
	ee.kind = forced if forced != "" else Ending.kind()
	ee.finished.connect(func(): show_demo_end(ee.kind))
	set_screen(ee)


func _force_ending_save(k: String) -> void:
	## Seed save flags so Ending.kind() / blurbs match a --start=ending smoke test.
	match k:
		"best":
			Game.save.retirement = 25000.0
			Game.save.basement_open = true
		"nest_egg":
			Game.save.retirement = 12000.0
			Game.save.basement_open = false
		"ceo":
			Game.save.retirement = 0.0
			Game.save.basement_open = true
		_:
			Game.save.retirement = 0.0
			Game.save.basement_open = false


func show_demo_end(ending_kind := "") -> void:
	var ek: String = ending_kind if ending_kind != "" else Ending.kind()
	var c := Control.new()
	c.size = Vector2(640, 480)
	c.theme = WinTheme.theme()
	var bg := ColorRect.new()
	bg.color = WinTheme.TEAL
	bg.size = c.size
	c.add_child(bg)
	var w := WinWindow.new("README.TXT - Notepad", Rect2(70, 40, 500, 390), "info")
	w.set_closable(false)
	c.add_child(w)
	var road: Dictionary = Game.load_json("res://data/levels/roadmap.json")
	var txt := "FRIDAY, 5:00 PM.\n\n%s\n\n%s\n\nThanks for playing SEGFAULT '96!\n\nNext week (coming in the full version):\n" % [
		Ending.title(ek), Ending.blurb(ek)]
	for l in road.levels:
		if not l.playable:
			txt += "  %s - %s: %s\n" % [Game.DAYS[(int(l.id) - 1) % 5], l.title, l.bug]
	txt += "\nYour week: "
	for k in Game.save.best:
		txt += "%s %s   " % [Game.day_short(int(k)), Game.save.best[k].rating]
	if just_unlocked != "":
		txt = "NEW DEVELOPER UNLOCKED: %s\n(Pick him next time you start a New Week.)\n\n" % Hero.info(just_unlocked).name + txt
		just_unlocked = ""
	var fund := float(Game.save.get("retirement", 0.0))
	if fund > 0.0 and ek in ["nest_egg", "best"]:
		txt += "\n\nRETIREMENT FUND (ERP): $%s. %s" % [ErpTerminal.money(fund), retirement_verdict(fund)]
	var m: Dictionary = Game.load_json("res://data/mystery.json")
	if ek in ["ceo", "best"] or "f14" in Game.save.lore:
		if m.has("finale"):
			txt = str(m.finale) + "\n\n" + txt
	elif Game.save.lore.size() > 0:
		txt += "\n\nNOTES.TXT: %d of 15 fragments recovered. Something is still running in the server closet." % Game.save.lore.size()
	var l := WinTheme.label(txt, "mono")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector2(8, 8)
	l.size = Vector2(w.content.size.x - 16, 300)
	w.content.add_child(l)
	var b := Button.new()
	b.text = "Back to title"
	b.position = Vector2(w.content.size.x - 130, w.content.size.y - 28)
	b.size = Vector2(120, 23)
	b.pressed.connect(show_title)
	w.content.add_child(b)
	var ot := Button.new()           # endless mode: the week never really ends
	ot.text = "Keep going: Overtime"
	ot.position = Vector2(8, w.content.size.y - 28)
	ot.size = Vector2(170, 23)
	ot.pressed.connect(func():
		Game.save.mode = "overtime"
		Game.save_game()
		clock_in(Game.LEVEL_COUNT_PLAYABLE + 1))
	w.content.add_child(ot)
	set_screen(c)
	b.grab_focus()


static func retirement_verdict(fund: float) -> String:
	if fund >= 50000.0:
		return "RETIREMENT SECURED. You hand in your badge in 1997 and buy a houseboat named SEGFAULT. Every Christmas, a postcard arrives from the ARCHIVE. It is blank. It is postmarked 1971."
	if fund >= 25000.0:
		return "Early retirement in a Florida condo... in 2031. Still, the condo has a pool."
	if fund >= 5000.0:
		return "Enough for a used Buick and a lifetime supply of guilt."
	return "Enough for a nice weekend in Atlantic City. You lose it by Sunday."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and screen is Office and pause_menu == null:
		var o: Office = screen
		if o.state == "over" or o.state == "transition":
			return
		get_viewport().set_input_as_handled()
		pause_menu = PauseMenu.new()
		overlay.add_child(pause_menu)
		get_tree().paused = true
		Audio.sfx("click")


func on_unpaused() -> void:
	pause_menu = null
	if screen is Office and (screen as Office).state == "crt":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
