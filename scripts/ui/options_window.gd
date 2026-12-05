class_name OptionsWindow
extends WinWindow
## Options dialog (shared by the title screen and the pause menu): audio, PS1 video
## settings, tank controls, and keyboard/gamepad remapping.

signal done

var page: Control
var waiting_action := ""
var waiting_kind := ""
var remap_buttons := {}


func _init() -> void:
	super._init("Control Panel - Options", Rect2(80, 40, 480, 380), "computer")


func _ready() -> void:
	closed.connect(_finish)
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(4, 2)
	content.add_child(tabs)
	for d in [["General", _general], ["Controls", _controls]]:
		var b := Button.new()
		b.text = d[0]
		b.custom_minimum_size = Vector2(90, 22)
		var fn: Callable = d[1]
		b.pressed.connect(func(): Audio.sfx("click"); fn.call())
		tabs.add_child(b)
	var ok := Button.new()
	ok.text = "OK"
	ok.size = Vector2(80, 23)
	ok.position = Vector2(content.size.x - 86, content.size.y - 28)
	ok.pressed.connect(func(): Audio.sfx("click"); _finish(); queue_free())
	content.add_child(ok)
	_general()
	ok.grab_focus()


func _new_page() -> Control:
	if page:
		page.queue_free()
	page = Panel.new()
	page.add_theme_stylebox_override("panel", WinTheme.box("thin_raised", WinTheme.FACE, 6))
	page.position = Vector2(4, 28)
	page.size = Vector2(content.size.x - 8, content.size.y - 62)
	content.add_child(page)
	return page


func _general() -> void:
	var p := _new_page()
	var y := 6.0
	var ql := WinTheme.label("Graphics")
	ql.position = Vector2(12, y + 5)
	p.add_child(ql)
	var qb := OptionButton.new()
	for n in ["Low (30 FPS, lighter)", "Medium (recommended)", "High"]:
		qb.add_item(n)
	qb.selected = Game.quality()
	qb.position = Vector2(140, y)
	qb.size = Vector2(250, 22)
	qb.item_selected.connect(func(i):
		Game.apply_quality_preset(i)
		_apply()
		_general())   # refresh checkboxes to match the preset
	p.add_child(qb)
	y += 28
	for d in [["Music volume", "music_vol"], ["Sound volume", "sfx_vol"]]:
		var l := WinTheme.label(d[0])
		l.position = Vector2(12, y + 4)
		p.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = float(Game.settings[d[1]])
		s.position = Vector2(140, y)
		s.size = Vector2(260, 20)
		var key: String = d[1]
		s.value_changed.connect(func(v): Game.settings[key] = v; Audio.apply_volumes())
		p.add_child(s)
		y += 28
	for d in [["CRT scanlines", "scanlines"], ["Dithering (15-bit colour)", "dither"],
			["Smoke / particle FX", "particles"], ["Fullscreen", "fullscreen"],
			["Tank controls (rotate with left/right)", "tank_controls"]]:
		var c := CheckBox.new()
		c.text = d[0]
		c.button_pressed = bool(Game.settings.get(d[1], true))
		c.position = Vector2(10, y)
		var key: String = d[1]
		c.toggled.connect(func(on): Game.settings[key] = on; _apply())
		p.add_child(c)
		y += 22
	var wl := WinTheme.label("Vertex wobble")
	wl.position = Vector2(12, y + 5)
	p.add_child(wl)
	var ob := OptionButton.new()
	for n in ["Subtle (640x480 grid)", "Authentic (320x240)", "Extreme (160x120)"]:
		ob.add_item(n)
	ob.selected = int(Game.settings.wobble)
	ob.position = Vector2(140, y)
	ob.size = Vector2(200, 22)
	ob.item_selected.connect(func(i): Game.settings.wobble = i; _apply())
	p.add_child(ob)
	y += 28
	var dl := WinTheme.label("Workday length")
	dl.position = Vector2(12, y + 5)
	p.add_child(dl)
	var ob2 := OptionButton.new()
	for n in ["Short (~9 min)", "Normal (~15 min)", "Relaxed (~22 min)"]:
		ob2.add_item(n)
	ob2.selected = int(Game.settings.get("workday", 1))
	ob2.position = Vector2(140, y)
	ob2.size = Vector2(200, 22)
	ob2.item_selected.connect(func(i): Game.settings.workday = i)
	p.add_child(ob2)
	y += 30
	var note := WinTheme.label("Low caps at 30 FPS and idles the CRT desk when you walk. OK saves. Workday length = next day.", "ui", WinTheme.SHADOW)
	note.position = Vector2(12, y)
	note.size = Vector2(p.size.x - 20, 36)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(note)


func _apply() -> void:
	Game.apply_settings()
	if Game.main:
		Game.main.apply_settings()


func _controls() -> void:
	var p := _new_page()
	remap_buttons = {}
	var hdr := WinTheme.label("Action                     Keyboard            Gamepad (PS layout)", "ui_bold")
	hdr.position = Vector2(10, 6)
	p.add_child(hdr)
	var y := 24.0
	for a in Controls.ACTIONS:
		var l := WinTheme.label(Controls.ACTIONS[a][0])
		l.position = Vector2(10, y + 5)
		p.add_child(l)
		var kb := Button.new()
		kb.position = Vector2(150, y)
		kb.size = Vector2(110, 20)
		kb.text = Controls.key_name(a)
		var pb := Button.new()
		pb.position = Vector2(270, y)
		pb.size = Vector2(110, 20)
		pb.text = Controls.pad_name(a)
		var act: String = a
		kb.pressed.connect(func(): _wait_for(act, "key", kb))
		pb.pressed.connect(func(): _wait_for(act, "pad", pb))
		p.add_child(kb)
		p.add_child(pb)
		remap_buttons[a] = [kb, pb]
		y += 23
	var rst := Button.new()
	rst.text = "Reset to defaults"
	rst.position = Vector2(10, y + 4)
	rst.size = Vector2(130, 22)
	rst.pressed.connect(func(): Controls.reset_defaults(); _controls())
	p.add_child(rst)


func _wait_for(action: String, kind: String, b: Button) -> void:
	Audio.sfx("click")
	waiting_action = action
	waiting_kind = kind
	b.text = "Press a %s..." % ("key" if kind == "key" else "button")


func _input(event: InputEvent) -> void:
	if waiting_action == "":
		return
	var ok: bool = (waiting_kind == "key" and event is InputEventKey and event.pressed) or \
		(waiting_kind == "pad" and event is InputEventJoypadButton and event.pressed)
	if not ok:
		return
	get_viewport().set_input_as_handled()
	Controls.rebind(waiting_action, event)
	waiting_action = ""
	Audio.sfx("ding_ui", -6.0)
	_controls()


func _finish() -> void:
	Game.save_game()
	done.emit()
