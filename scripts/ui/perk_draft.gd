class_name PerkDraft
extends Control
## Every morning before the office: pick one of three perks. They stack for the rest of the week.
## (1/2/3, arrows + Enter, mouse, or the gamepad.)

signal picked(id: String)

var day := 1
var opts: Array = []
var buttons: Array = []


func _ready() -> void:
	size = Vector2(640, 480)
	theme = WinTheme.theme()
	var bg := ColorRect.new()
	bg.color = WinTheme.TEAL
	bg.size = size
	add_child(bg)
	var r := RandomNumberGenerator.new()
	r.seed = int(Game.save.get("run_seed", 1996)) * 101 + day
	opts = Run.draft_options(r)
	if opts.is_empty():
		_done.call_deferred("")
		return
	var w := WinWindow.new("%s Morning - Pick a perk" % Game.day_name(day), Rect2(30, 40, 580, 380), "info")
	w.set_closable(false)
	add_child(w)
	var c := w.content
	var head := WinTheme.label("Something good happened on the way in. Pick one: it lasts all week.", "ui_bold")
	head.position = Vector2(12, 10)
	c.add_child(head)
	for i in opts.size():
		var p: Dictionary = opts[i]
		var b := Button.new()
		b.position = Vector2(12 + i * 186, 40)
		b.size = Vector2(176, 210)
		b.text = ""
		var pid: String = p.id
		b.pressed.connect(func(): _done(pid))
		c.add_child(b)
		buttons.append(b)
		var ic := TextureRect.new()
		ic.texture = WinTheme.icon(str(p.get("icon", "info")))
		ic.position = Vector2(72, 14)
		ic.size = Vector2(32, 32)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		var nm := WinTheme.label("%d. %s" % [i + 1, p.name], "ui_bold", Color8(0, 0, 128))
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.custom_minimum_size = Vector2(160, 0)
		nm.position = Vector2(8, 58)
		nm.size = Vector2(160, 30)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(nm)
		var d := WinTheme.label(str(p.desc))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(160, 0)
		d.position = Vector2(8, 96)
		d.size = Vector2(160, 100)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(d)
	var have: Array = Game.save.get("perks", [])
	var hl := WinTheme.label("Your perks this week: " + (", ".join(have.map(func(x): return Run.perk_data().get(x, {}).get("name", x))) if have.size() > 0 else "none yet"), "ui", WinTheme.SHADOW)
	hl.position = Vector2(12, 262)
	hl.size = Vector2(c.size.x - 24, 40)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.add_child(hl)
	if Run.permadeath():
		var pd := WinTheme.label("%s: get fired and the week is over." % Hero.difficulty().name, "ui_bold", Color8(128, 0, 0))
		pd.position = Vector2(12, 300)
		c.add_child(pd)
	buttons[0].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode < KEY_1 + opts.size():
		get_viewport().set_input_as_handled()
		_done(opts[event.keycode - KEY_1].id)


func _done(id: String) -> void:
	if id != "":
		Run.add_perk(id)
		Audio.sfx("success", -6.0)
	picked.emit(id)
