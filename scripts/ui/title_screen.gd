class_name TitleScreen
extends Control
## Boot sequence (BIOS POST -> PANES 96 splash + modem handshake) then a 90s desktop
## whose Start menu holds New Game / Continue / Options / Quit.

var phase := "post"
var t := 0.0
var post_lines: Array = []
var shown_lines := 0
var mem := 0
var skip := false
var desktop_root: Control
var start_menu: Panel = null
var menu_buttons: Array = []

const POST := [
	"SEGFAULT BIOS v1.996  (c) 1996 Original Homage Systems Inc.",
	"",
	"Main Processor : 486DX2-66 MHz (Turbo ON)",
	"@MEM",
	"Detecting Primary Master ... BIGDISK 540MB",
	"Detecting Primary Slave  ... CD-ROM 2X",
	"Mouse ........................ Ball (needs cleaning)",
	"Modem ........................ 14.4k  'Hayes-ish'",
	"Coffee ....................... NOT DETECTED - please insert coffee",
	"",
	"Starting PANES 96...",
]


func _ready() -> void:
	size = Vector2(640, 480)
	theme = WinTheme.theme()
	Audio.set_music_mode("off")
	if Game.args.has("skip_boot"):
		_show_desktop()


func _unhandled_input(event: InputEvent) -> void:
	if phase in ["post", "splash"] and BSOD._is_real_press(event):
		_show_desktop()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	t += delta
	match phase:
		"post":
			if shown_lines < POST.size() and t > 0.35 + shown_lines * 0.28:
				if POST[shown_lines] == "@MEM" and mem < 8192:
					mem = mini(8192, mem + int(delta * 16000))
					if mem >= 8192:
						shown_lines += 1
				else:
					shown_lines += 1
					Audio.keyboard(0, -14.0)
			if shown_lines >= POST.size() and t > 4.4:
				phase = "splash"
				t = 0.0
				Audio.sfx("startup")
		"splash":
			if t > 0.6 and not skip:
				skip = true
				Audio.sfx("modem", -6.0)
			if t > 5.6:
				_show_desktop()
	queue_redraw()


func _draw() -> void:
	var f := WinTheme.font("mono")
	match phase:
		"post":
			draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
			# an original 'energy saver' style badge
			draw_rect(Rect2(500, 20, 110, 40), Color8(0, 120, 60))
			draw_string(WinTheme.font("ui_bold"), Vector2(512, 38), "ECO-BEIGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(200, 255, 200))
			draw_string(f, Vector2(512, 52), "  compliant", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(200, 255, 200))
			for i in mini(shown_lines + 1, POST.size()):
				var line: String = POST[i]
				if line == "@MEM":
					line = "Memory Test : %dK %s" % [mem, "OK" if mem >= 8192 else ""]
				elif i >= shown_lines:
					continue
				draw_string(f, Vector2(24, 30 + i * 14), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(190, 190, 190))
			draw_string(f, Vector2(24, 460), "Press any key to skip. Press DEL to enter SETUP (you can't).", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(120, 120, 120))
		"splash":
			draw_rect(Rect2(Vector2.ZERO, size), Color8(0, 0, 0))
			var a := clampf(t / 0.8, 0.0, 1.0)
			_draw_logo(Vector2(320, 190), a)
			draw_string(WinTheme.font("ui"), Vector2(226, 330), "Connecting to the office mainframe...", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.7, a))
			var bar := int(t * 40) % 360
			draw_rect(Rect2(140, 360, 360, 10), Color8(40, 40, 40))
			for k in 4:
				draw_rect(Rect2(140 + (bar + k * 14) % 360, 361, 10, 8), Color8(0, 90 + k * 30, 170 + k * 20))


func _draw_logo(c: Vector2, a: float) -> void:
	# PANES 96 logo (original design): a cascade of three overlapping beige-era windows,
	# each with a title bar, in the game's own teal / mauve / mustard palette.
	var cols := [Color8(0, 128, 128), Color8(150, 96, 126), Color8(206, 168, 52)]
	for i in 3:
		var r := Rect2(c + Vector2(-128 + i * 14, -46 + i * 12), Vector2(46, 36))
		draw_rect(r.grow(1), Color(0.85, 0.85, 0.85, a))
		draw_rect(r, Color(0.12, 0.12, 0.14, a))
		draw_rect(Rect2(r.position, Vector2(r.size.x, 7)), Color(cols[i], a))
		draw_rect(Rect2(r.position + Vector2(r.size.x - 6, 1), Vector2(5, 5)), Color(0.85, 0.85, 0.85, a))
		if i == 2:
			draw_rect(Rect2(r.position + Vector2(5, 12), Vector2(20, 2)), Color(0.4, 1, 0.6, a))
			draw_rect(Rect2(r.position + Vector2(5, 18), Vector2(12, 2)), Color(0.4, 1, 0.6, a))
			draw_rect(Rect2(r.position + Vector2(5, 24), Vector2(26, 2)), Color(1, 0.4, 0.4, a))
	draw_string(WinTheme.font("ui_bold"), c + Vector2(-40, -6), "PANES", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(1, 1, 1, a))
	draw_string(WinTheme.font("ui_bold"), c + Vector2(116, -6), "96", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 0.85, 0.3, a))


func _show_desktop() -> void:
	if phase == "desktop":
		return
	phase = "desktop"
	queue_redraw()
	Audio.set_music_mode("title")
	desktop_root = Control.new()
	desktop_root.size = size
	add_child(desktop_root)
	var bg := ColorRect.new()
	bg.color = WinTheme.TEAL
	bg.size = size
	desktop_root.add_child(bg)
	# title window
	var w := WinWindow.new("SEGFAULT '96", Rect2(110, 30, 420, 340), "ide")
	w.set_closable(false)
	desktop_root.add_child(w)
	var logo := TitleLogo.new()
	logo.position = Vector2(0, 0)
	logo.size = Vector2(w.content.size.x, 120)
	w.content.add_child(logo)
	var vb := VBoxContainer.new()
	vb.position = Vector2(130, 122)
	vb.size = Vector2(150, 180)
	vb.add_theme_constant_override("separation", 3)
	w.content.add_child(vb)
	menu_buttons = []
	var cont := "Continue (%s)" % Game.day_name(clampi(int(Game.save.unlocked), 1, Game.LEVEL_COUNT_PLAYABLE))
	if Run.mode() == "overtime":
		cont = "Continue (Overtime %d)" % (int(Game.save.unlocked) - Game.LEVEL_COUNT_PLAYABLE)
	for d in [["Start New Game", _new_game], [cont, _continue], ["Quick Shift", _quick], ["Daily Standup", _daily],
			["Achievements...", _achievements], ["Options...", _options], ["Quit", _quit]]:
		var b := Button.new()
		b.text = d[0]
		b.custom_minimum_size = Vector2(150, 22)
		var fn: Callable = d[1]
		b.pressed.connect(func(): Audio.sfx("click"); fn.call())
		vb.add_child(b)
		menu_buttons.append(b)
	if not Game.has_save() or int(Game.save.unlocked) <= 1:
		menu_buttons[1].disabled = true
	menu_buttons[0].grab_focus()
	# taskbar + Start menu
	var tb := Panel.new()
	tb.add_theme_stylebox_override("panel", WinTheme.box("thin_raised", WinTheme.FACE, 0))
	tb.position = Vector2(0, 452)
	tb.size = Vector2(640, 28)
	desktop_root.add_child(tb)
	var sb := Button.new()
	sb.text = "Start"
	sb.icon = WinTheme.icon("coffee")
	sb.add_theme_font_override("font", WinTheme.font("ui_bold"))
	sb.position = Vector2(3, 3)
	sb.size = Vector2(62, 22)
	sb.pressed.connect(_toggle_start)
	tb.add_child(sb)
	var clock := WinTheme.label("9:00 AM")
	clock.position = Vector2(586, 8)
	tb.add_child(clock)
	var hint := WinTheme.label("Walk the floor. Fix the bug. Don't get caught.  Arrows/D-pad + Enter/Cross, or the mouse.", "ui", Color8(200, 230, 230))
	hint.position = Vector2(12, 430)
	desktop_root.add_child(hint)
	var ver := WinTheme.label("BETA BUILD %s" % str(ProjectSettings.get_setting("application/config/version", "dev")),
		"ui_bold", Color8(255, 255, 160))
	ver.position = Vector2(500, 410)
	desktop_root.add_child(ver)
	if Game.args.has("open_options"):
		_options()
	if Game.args.has("open_new_week"):
		_open_new_week()
	if Game.args.has("open_achievements"):
		_achievements()


func _toggle_start() -> void:
	Audio.sfx("click")
	if start_menu:
		start_menu.queue_free()
		start_menu = null
		return
	start_menu = Panel.new()
	start_menu.add_theme_stylebox_override("panel", WinTheme.box("window"))
	start_menu.size = Vector2(170, 8 + 7 * 27)
	start_menu.position = Vector2(2, 452 - (8 + 7 * 27))
	var banner := ColorRect.new()
	banner.color = WinTheme.SHADOW
	banner.position = Vector2(3, 3)
	banner.size = Vector2(20, 2 + 7 * 27)
	start_menu.add_child(banner)
	var items := [["computer", "Start New Game", _new_game], ["ide", "Continue", _continue], ["bug", "Quick Shift", _quick],
		["page", "Daily Standup", _daily], ["star", "Achievements", _achievements], ["info", "Options...", _options], ["warn", "Quit", _quit]]
	for i in items.size():
		var b := Button.new()
		b.text = items[i][1]
		b.icon = WinTheme.icon(items[i][0])
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_stylebox_override("hover", WinTheme.flat(WinTheme.NAVY))
		b.add_theme_color_override("font_hover_color", WinTheme.LIGHT)
		b.position = Vector2(26, 4 + i * 27)
		b.size = Vector2(140, 25)
		var fn: Callable = items[i][2]
		b.disabled = i == 1 and menu_buttons[1].disabled
		b.pressed.connect(func(): Audio.sfx("click"); start_menu.queue_free(); start_menu = null; fn.call())
		start_menu.add_child(b)
	desktop_root.add_child(start_menu)


func _new_game() -> void:
	if Game.has_save() and int(Game.save.unlocked) > 1:
		var blocker := Control.new()
		blocker.size = size
		desktop_root.add_child(blocker)
		var w := WinWindow.new("Start New Game", Rect2(170, 170, 300, 120), "warn")
		w.set_closable(false)
		blocker.add_child(w)
		var l := WinTheme.label("Start the week over? This resets your progress\nback to Monday (books, XP and skills too).")
		l.position = Vector2(10, 8)
		w.content.add_child(l)
		for i in 2:
			var b := Button.new()
			b.text = ["Yes", "No"][i]
			b.position = Vector2(60 + i * 100, 56)
			b.size = Vector2(80, 23)
			var yes := i == 0
			b.pressed.connect(func():
				blocker.queue_free()
				if yes:
					_open_new_week())
			w.content.add_child(b)
		return
	_open_new_week()


## Character select + difficulty; progress is only reset once you actually clock in.
func _open_new_week(mode := "week") -> void:
	var w := NewWeekWindow.new()
	w.mode = mode
	desktop_root.add_child(w)


func _quick() -> void:
	_open_new_week("quick")


func _daily() -> void:
	_open_new_week("daily")


func _achievements() -> void:
	desktop_root.add_child(AchievementsWindow.new())


func _continue() -> void:
	if Run.mode() == "overtime":
		Game.main.clock_in(maxi(int(Game.save.unlocked), Game.LEVEL_COUNT_PLAYABLE + 1))
		return
	Game.save.mode = "week"
	Game.main.clock_in(clampi(int(Game.save.unlocked), 1, Game.LEVEL_COUNT_PLAYABLE))


func _options() -> void:
	var w := OptionsWindow.new()
	desktop_root.add_child(w)
	w.done.connect(func():
		if menu_buttons.size() > 0:
			menu_buttons[0].grab_focus())


func _quit() -> void:
	Game.save_game()
	get_tree().quit()


class TitleLogo extends Control:
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color8(0, 0, 0))
		var f := WinTheme.font("ui_bold")
		for i in 40:  # starfield of tiny bugs
			var x := fmod(i * 97.3 + t * (10 + i % 5 * 6), size.x)
			var y := fmod(i * 53.1, size.y)
			draw_rect(Rect2(x, y, 2, 2), Color8(40, 90, 70))
		var wob := sin(t * 2.0) * 2.0
		draw_string(f, Vector2(34 + 3, 64 + 3 + wob), "SEGFAULT '96", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color8(120, 0, 0))
		draw_string(f, Vector2(34, 64 + wob), "SEGFAULT '96", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color8(255, 220, 60))
		if int(t * 2) % 2 == 0:
			draw_string(WinTheme.font("mono"), Vector2(150, 112), "C:\\WORK> _", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(180, 180, 180))
