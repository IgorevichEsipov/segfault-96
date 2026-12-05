class_name Desktop
extends Control
## "PANES 96" - the fake 90s desktop that runs on Dev's CRT (640x480).
## Taskbar + Start menu + clock, desktop icons, windows, message boxes, hourglass,
## software cursor (and a gamepad-driven virtual cursor), and a screensaver easter egg.

signal stand_up_requested

const W := 640
const H := 480
const TASKBAR_H := 28

var office: Node = null
var level: Dictionary = {}
var windows_layer: Control
var overlay_layer: Control
var taskbar: Panel
var start_btn: Button
var start_menu: Panel = null
var clock_label: Label
var tray_label: Label
var sip_btn: Button
var cursor_rect: TextureRect
var task_box: HBoxContainer
var busy_time := 0.0
var _busy_cb: Callable
var _busy_blocker: Control = null
var idle_time := 0.0
var screensaver: Control = null
var active := false
var apps := {}             # app id -> WinWindow
var pad_pos := Vector2(320, 240)
var _last_mouse := Vector2.ZERO
var _icons_built := false
var icon_root: Control


func _ready() -> void:
	size = Vector2(W, H)
	theme = WinTheme.theme()
	var bg := ColorRect.new()
	bg.color = WinTheme.TEAL
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_close_start())
	add_child(bg)
	var logo := WinTheme.label("PANES 96", "ui_bold", Color8(0, 104, 104))
	logo.position = Vector2(W - 70, H - TASKBAR_H - 18)
	add_child(logo)
	_build_icons()
	windows_layer = Control.new()
	windows_layer.size = Vector2(W, H - TASKBAR_H)
	windows_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(windows_layer)
	_build_taskbar()
	overlay_layer = Control.new()
	overlay_layer.size = Vector2(W, H)
	overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay_layer)
	cursor_rect = TextureRect.new()
	cursor_rect.texture = WinTheme.cursor("arrow")
	cursor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_rect.z_index = 100
	add_child(cursor_rect)


# ------------------------------------------------------------------ icons & taskbar
func refresh_icons() -> void:
	if icon_root:
		icon_root.queue_free()
	_build_icons()
	move_child(icon_root, 2)


func _build_icons() -> void:
	icon_root = Control.new()
	icon_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon_root)
	var defs := [["ide", "BugTrack\nStudio", "ide"], ["mail", "Inbox", "mail"], ["star", "CAREER\n.EXE", "career"],
		["bug", "Bug\nSweeper", "sweeper"], ["pinball", "LADDER\nPINBALL", "pinball"], ["stack", "STACK\nOVERFLOW", "stack"],
		["paint", "PanePaint\n95", "paint"], ["bin", "Trash", "trash"], ["computer", "My Box", "mybox"]]
	if Game.save.lore.size() > 0:
		defs.append(["page", "NOTES\n.TXT", "notes"])
	# Two columns so the desk still fits on a 640 CRT.
	for i in defs.size():
		var d: Array = defs[i]
		var ic := Control.new()
		var col := 0 if i < 5 else 1
		var row := i if i < 5 else i - 5
		ic.position = Vector2(10 + col * 72, 10 + row * 62)
		ic.size = Vector2(64, 56)
		ic.mouse_filter = Control.MOUSE_FILTER_STOP
		var tr := TextureRect.new()
		tr.texture = WinTheme.icon(d[0], 2)
		tr.position = Vector2(16, 0)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.add_child(tr)
		var l := WinTheme.label(d[1], "ui", WinTheme.LIGHT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector2(0, 34)
		l.size = Vector2(64, 22)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.add_child(l)
		var app: String = d[2]
		ic.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_close_start()
				if e.double_click:
					open_app(app)
				else:
					Audio.sfx("click", -8.0))
		icon_root.add_child(ic)


func _build_taskbar() -> void:
	taskbar = Panel.new()
	taskbar.position = Vector2(0, H - TASKBAR_H)
	taskbar.size = Vector2(W, TASKBAR_H)
	taskbar.add_theme_stylebox_override("panel", WinTheme.box("thin_raised", WinTheme.FACE, 0))
	add_child(taskbar)
	start_btn = Button.new()
	start_btn.text = "Start"
	start_btn.icon = WinTheme.icon("coffee")
	start_btn.add_theme_font_override("font", WinTheme.font("ui_bold"))
	start_btn.position = Vector2(3, 3)
	start_btn.size = Vector2(62, 22)
	start_btn.focus_mode = Control.FOCUS_NONE
	start_btn.pressed.connect(_toggle_start)
	taskbar.add_child(start_btn)
	task_box = HBoxContainer.new()
	task_box.position = Vector2(70, 3)
	task_box.size = Vector2(292, 22)
	task_box.clip_contents = true
	task_box.add_theme_constant_override("separation", 3)
	taskbar.add_child(task_box)
	var su := Button.new()   # always-visible way back to the office
	su.text = "Stand Up (%s)" % Controls.key_name("cancel")
	su.position = Vector2(W - 212, 3)
	su.size = Vector2(88, 22)
	su.clip_text = true
	su.focus_mode = Control.FOCUS_NONE
	su.pressed.connect(func(): _close_start(); stand_up_requested.emit())
	taskbar.add_child(su)
	sip_btn = Button.new()   # the mug on your desk
	sip_btn.icon = WinTheme.icon("coffee")
	sip_btn.position = Vector2(W - 270, 3)
	sip_btn.size = Vector2(54, 22)
	sip_btn.focus_mode = Control.FOCUS_NONE
	sip_btn.tooltip_text = "Sip coffee (%s)" % Controls.key_name("sip")
	sip_btn.pressed.connect(func(): _close_start(); _sip())
	taskbar.add_child(sip_btn)
	var tray := Panel.new()
	tray.add_theme_stylebox_override("panel", WinTheme.box("thin_sunken", WinTheme.FACE, 0))
	tray.position = Vector2(W - 120, 3)
	tray.size = Vector2(117, 22)
	taskbar.add_child(tray)
	tray_label = WinTheme.label("")
	tray_label.position = Vector2(5, 5)
	tray.add_child(tray_label)
	clock_label = WinTheme.label("4:00 PM")
	clock_label.position = Vector2(66, 5)
	tray.add_child(clock_label)


func _sip() -> void:
	if office and office.has_method("sip_coffee"):
		office.sip_coffee()


func _toggle_start() -> void:
	Audio.sfx("click")
	if start_menu:
		_close_start()
		return
	start_menu = Panel.new()
	start_menu.add_theme_stylebox_override("panel", WinTheme.box("window"))
	var items := [["ide", "BugTrack Studio", "ide"], ["mail", "Inbox", "mail"], ["bug", "Bug Sweeper", "sweeper"],
		["pinball", "Corporate Ladder Pinball", "pinball"], ["stack", "STACK OVERFLOW", "stack"], ["paint", "PanePaint 95", "paint"],
		["computer", "Screen Saver", "screensaver"], ["", "", ""], ["info", "Help", "help"],
		["star", "Achievements", "awards"], ["warn", "Stand Up...", "standup"]]
	var hgt := 8 + items.size() * 26
	start_menu.size = Vector2(170, hgt)
	start_menu.position = Vector2(2, H - TASKBAR_H - hgt + 2)
	var banner := ColorRect.new()
	banner.color = WinTheme.SHADOW
	banner.position = Vector2(3, 3)
	banner.size = Vector2(20, hgt - 6)
	start_menu.add_child(banner)
	var bl := WinTheme.label("PANES 96", "ui_bold", WinTheme.LIGHT)
	bl.rotation = -PI / 2
	bl.position = Vector2(5, hgt - 10)
	banner.add_child(bl)
	for i in items.size():
		var it: Array = items[i]
		if it[2] == "":
			var sep := ColorRect.new()
			sep.color = WinTheme.SHADOW
			sep.position = Vector2(26, 4 + i * 26 + 12)
			sep.size = Vector2(138, 1)
			start_menu.add_child(sep)
			continue
		var b := Button.new()
		b.text = it[1]
		b.icon = WinTheme.icon(it[0])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("hover", WinTheme.flat(WinTheme.NAVY))
		b.add_theme_color_override("font_hover_color", WinTheme.LIGHT)
		b.position = Vector2(26, 4 + i * 26)
		b.size = Vector2(140, 24)
		var id: String = it[2]
		b.pressed.connect(func(): _close_start(); _start_item(id))
		start_menu.add_child(b)
	overlay_layer.add_child(start_menu)


func _close_start() -> void:
	if start_menu:
		start_menu.queue_free()
		start_menu = null


func _start_item(id: String) -> void:
	match id:
		"standup":
			stand_up_requested.emit()
		"screensaver":
			start_screensaver()
		"help":
			msgbox("Help", "BugTrack Studio quick reference:\n\n" +
				"Click a line to select it. Click the left gutter (or F9) to set a breakpoint.\n" +
				"RUN (F5) runs until a breakpoint or the crash.  STEP (F10) runs one line.\n" +
				"Watch the variables and the output window to find the bug.\n" +
				"EDIT (Enter / double-click) changes the selected line.\n" +
				"COMPILE (F7) builds and tests your fix. Wrong fixes cost time!\n" +
				"SUBMIT when the build is green. Then stand up and walk away like nothing happened.", "info")
		_:
			open_app(id)


# ------------------------------------------------------------------ windows
func open_app(id: String) -> WinWindow:
	Audio.sfx("click")
	if apps.has(id) and is_instance_valid(apps[id]):
		focus_window(apps[id])
		return apps[id]
	var w: WinWindow = null
	match id:
		"ide":
			w = WinWindow.new("BugTrack Studio 96 - " + level.get("file", "UNTITLED.C"), Rect2(70, 6, 566, 440), "ide")
			var ide := IDEApp.new()
			ide.desktop = self
			ide.size = w.content.size
			w.content.add_child(ide)
			ide.setup(level)
		"mail":
			w = WinWindow.new("Inbox - PaneMail", Rect2(90, 40, 480, 330), "mail")
			var m := MailApp.new()
			m.desktop = self
			m.size = w.content.size
			w.content.add_child(m)
		"sweeper":
			# Content needs room for 9x20 cells + chrome (face / bug counter).
			w = WinWindow.new("Bug Sweeper", Rect2(190, 70, 220, 270), "bug")
			var s := BugSweeper.new()
			s.desktop = self
			s.size = w.content.size
			w.content.add_child(s)
		"pinball":
			w = WinWindow.new("CORPORATE LADDER - Pinball", Rect2(168, 2, 304, 448), "pinball")
			var pb := PinballApp.new()
			pb.desktop = self
			pb.size = w.content.size
			w.content.add_child(pb)
		"stack":
			w = WinWindow.new("STACK OVERFLOW", Rect2(180, 30, 280, 340), "stack")
			var st := StackApp.new()
			st.desktop = self
			st.size = w.content.size
			w.content.add_child(st)
		"paint":
			w = WinWindow.new("PanePaint 95 - untitled", Rect2(120, 24, 360, 340), "paint")
			var pa := PaintApp.new()
			pa.desktop = self
			pa.size = w.content.size
			w.content.add_child(pa)
		"career":
			w = WinWindow.new("CAREER.EXE - Meridian Career Development Portal", Rect2(120, 30, 420, 380), "star")
			var ca := CareerApp.new()
			ca.size = w.content.size
			w.content.add_child(ca)
			ca.changed.connect(func():
				if ide():
					ide()._refresh())
		"notes":
			w = WinWindow.new("notes.txt - Notepad", Rect2(150, 50, 430, 360), "page")
			var na := NotesApp.new()
			na.size = w.content.size
			w.content.add_child(na)
		"awards":
			w = AchievementsWindow.new()
		"trash":
			msgbox("Trash", "The Trash contains:\n\n  RESUME_FINAL_v7.DOC\n  RESUME_FINAL_v8_REALLYFINAL.DOC\n  kowalski_impression.wav\n\nBetter keep those.", "info")
			return null
		"mybox":
			msgbox("My Box", "PANES 96 - Version 4.00.950\n\nProcessor: 486DX2-66 (Turbo button: ON)\nMemory: 8,192 KB RAM\nDisk: 540 MB (12 MB free)\nModem: 14.4 kbps\n\nRegistered to: Dev\nThis box is property of the company.", "info")
			return null
	if w == null:
		return null
	w.app_id = id
	apps[id] = w
	windows_layer.add_child(w)
	w.activated.connect(func(): focus_window(w))
	w.closed.connect(func(): apps.erase(id); _refresh_tasks())
	focus_window(w)
	_refresh_tasks()
	return w


func focus_window(w: WinWindow) -> void:
	if not is_instance_valid(w):
		return
	windows_layer.move_child(w, -1)
	for c in windows_layer.get_children():
		if c is WinWindow:
			c.set_active(c == w)
	_refresh_tasks()


func _refresh_tasks() -> void:
	for c in task_box.get_children():
		c.queue_free()
	for id in apps:
		var w: WinWindow = apps[id]
		if not is_instance_valid(w):
			continue
		var b := Button.new()
		b.text = w.title_label.text
		b.custom_minimum_size = Vector2(0, 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.tooltip_text = w.title_label.text
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if w.active:
			b.add_theme_stylebox_override("normal", WinTheme.box("sunken", Color8(220, 220, 220), 4))
			b.add_theme_font_override("font", WinTheme.font("ui_bold"))
		b.pressed.connect(func(): focus_window(w))
		task_box.add_child(b)


func ide() -> IDEApp:
	if apps.has("ide") and is_instance_valid(apps["ide"]):
		return apps["ide"].content.get_child(0)
	return null


func mail() -> MailApp:
	if apps.has("mail") and is_instance_valid(apps["mail"]):
		return apps["mail"].content.get_child(0)
	return null


## Modal message box. icon: error | info | warn. Returns the window.
func msgbox(title: String, text: String, icon_name := "info", buttons := ["OK"], cb := Callable()) -> WinWindow:
	text = Hero.text(text)
	if icon_name == "error":
		Audio.sfx("error")
	elif icon_name == "warn":
		Audio.sfx("ding_ui")
	var blocker := Control.new()
	blocker.size = Vector2(W, H)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay_layer.add_child(blocker)
	var lbl := WinTheme.label(text)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tw := 320.0
	lbl.custom_minimum_size = Vector2(tw, 0)
	lbl.size = Vector2(tw, 0)
	var lines := text.count("\n") + 1 + int(text.length() / 55)
	var hgt := clampf(70 + lines * 12, 110, 400)
	var w := WinWindow.new(title, Rect2((W - (tw + 70)) / 2, (H - hgt) / 2 - 20, tw + 70, hgt))
	w.set_closable(false)
	var ic := TextureRect.new()
	ic.texture = WinTheme.icon(icon_name, 2)
	ic.position = Vector2(8, 6)
	w.content.add_child(ic)
	lbl.position = Vector2(50, 8)
	w.content.add_child(lbl)
	var bx := (w.content.size.x - buttons.size() * 80) / 2
	for i in buttons.size():
		var b := Button.new()
		b.text = buttons[i]
		b.size = Vector2(74, 23)
		b.position = Vector2(bx + i * 80, w.content.size.y - 28)
		b.focus_mode = Control.FOCUS_NONE
		var choice: String = buttons[i]
		b.pressed.connect(func():
			Audio.sfx("click")
			blocker.queue_free()
			w.queue_free()
			if cb.is_valid():
				cb.call(choice))
		w.content.add_child(b)
	blocker.add_child(w)
	return w


## Hourglass: blocks input for `secs`, then calls cb.
func run_busy(secs: float, label: String, cb: Callable) -> void:
	busy_time = secs
	_busy_cb = cb
	tray_label.text = label.left(9)
	_busy_blocker = Control.new()
	_busy_blocker.size = Vector2(W, H)
	_busy_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay_layer.add_child(_busy_blocker)
	cursor_rect.texture = WinTheme.cursor("wait")


func is_busy() -> bool:
	return busy_time > 0.0


## True while a message box / confirm owns the CRT (used by the HUD to hide popups).
func has_modal() -> bool:
	return overlay_layer != null and overlay_layer.get_child_count() > 0


# ------------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	if office and office.has_method("clock_text"):
		clock_label.text = office.clock_text()
	if office and sip_btn and "items" in office:
		sip_btn.text = "Sip %d" % int(office.items.get("coffee", 0))
		sip_btn.disabled = int(office.items.get("coffee", 0)) <= 0
	if busy_time > 0.0:
		busy_time -= delta
		if busy_time <= 0.0:
			busy_time = 0.0
			tray_label.text = ""
			cursor_rect.texture = WinTheme.cursor("arrow")
			if is_instance_valid(_busy_blocker):
				_busy_blocker.queue_free()
			if _busy_cb.is_valid():
				_busy_cb.call()
	if not active:
		cursor_rect.visible = false
		return
	cursor_rect.visible = true
	_pad_cursor(delta)
	var mp := get_local_mouse_position()
	cursor_rect.position = mp - (Vector2(5, 7) if busy_time > 0 else Vector2.ZERO)
	if office and "effects" in office and office.effects.has("jitters"):
		cursor_rect.position += Vector2(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5))   # caffeine shakes
	if mp.distance_to(_last_mouse) > 0.5:
		idle_time = 0.0
	_last_mouse = mp
	idle_time += delta
	if idle_time > 40.0 and screensaver == null and busy_time <= 0.0:
		start_screensaver()


func _input(event: InputEvent) -> void:
	if not active:
		return
	# Stand up: handled here, BEFORE any window sees the key. Focused lists (Inbox, suggestions)
	# search-as-you-type and used to swallow Q, which made it impossible to leave the desk.
	if event.is_action_pressed("cancel") and not is_busy() and screensaver == null \
			and not (get_viewport().gui_get_focus_owner() is LineEdit):
		get_viewport().set_input_as_handled()
		_close_start()
		stand_up_requested.emit()
		return
	if event.is_action_pressed("ability") and not is_busy() and screensaver == null \
			and not (get_viewport().gui_get_focus_owner() is LineEdit) and office and office.get("kit"):
		get_viewport().set_input_as_handled()
		office.kit.use()
		return
	if event.is_action_pressed("sip") and not is_busy() and screensaver == null \
			and not (get_viewport().gui_get_focus_owner() is LineEdit):
		get_viewport().set_input_as_handled()
		_sip()
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		idle_time = 0.0
		if screensaver and event.is_pressed():
			screensaver.queue_free()
			screensaver = null
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed:
		Audio.keyboard(event.keycode, -8.0 if event.echo else -3.0)
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		_pad_click(event.pressed)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var ide_app := ide()
		if ide_app and apps["ide"].active and not get_viewport().gui_get_focus_owner() is LineEdit:
			if ide_app.handle_key(event.keycode):
				get_viewport().set_input_as_handled()


func _pad_cursor(delta: float) -> void:
	if Input.get_connected_joypads().is_empty():
		return
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if v.length() < 0.2:
		return
	pad_pos = get_local_mouse_position() + v * v.length() * 420.0 * delta
	pad_pos = pad_pos.clamp(Vector2.ZERO, Vector2(W - 1, H - 1))
	Input.warp_mouse(get_tree().root.get_final_transform() * pad_pos)


func _pad_click(pressed: bool) -> void:
	var p := get_tree().root.get_final_transform() * get_local_mouse_position()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = p
	ev.global_position = p
	Input.parse_input_event(ev)


## Hidden side quest: a few seconds of signal tear with a single-frame flash of text.
func screen_glitch(secs: float, flash: String) -> void:
	var r := ColorRect.new()
	r.size = Vector2(W, H)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/screen_glitch.gdshader")
	r.material = m
	overlay_layer.add_child(r)
	var l := WinTheme.label(flash, "ui_bold", Color(1, 1, 1))
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 4)
	l.position = Vector2(40, 210)
	l.visible = false
	overlay_layer.add_child(l)
	var tw := create_tween()
	tw.tween_method(func(a): m.set_shader_parameter("amount", a), 0.0, 0.9, secs * 0.2)
	tw.tween_interval(secs * 0.25)
	tw.tween_callback(func(): l.visible = true)
	tw.tween_interval(0.18)
	tw.tween_callback(func(): l.visible = false)
	tw.tween_interval(secs * 0.2)
	tw.tween_method(func(a): m.set_shader_parameter("amount", a), 0.9, 0.0, secs * 0.3)
	tw.tween_callback(func():
		r.queue_free()
		l.queue_free())


func start_screensaver() -> void:
	if screensaver:
		return
	screensaver = FlyingMugs.new()
	screensaver.size = Vector2(W, H)
	overlay_layer.add_child(screensaver)
