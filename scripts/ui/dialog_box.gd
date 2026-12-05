class_name DialogBox
extends Control
## Typewriter dialog box with blip sounds, an optional pre-rendered portrait,
## and 2-3 branching choices (keyboard, gamepad or mouse).

signal line_done
signal choice_made(index: int)
signal closed

const CPS := 48.0
var speaker := ""
var title := ""
var portrait: Texture2D = null
var full_text := ""
var shown := 0.0
var choices: Array = []
var sel := 0
var waiting_choice := false
var pitch := 1.0
var _blip_acc := 0
var _cooldown := 0.0
var active := false


func _ready() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_line(who: String, who_title: String, text: String, pic: Texture2D, voice_pitch := 1.0) -> void:
	speaker = who
	title = who_title
	portrait = pic
	full_text = text
	shown = 0.0
	choices = []
	waiting_choice = false
	pitch = voice_pitch
	visible = true
	active = true
	_cooldown = 0.12
	mouse_filter = Control.MOUSE_FILTER_STOP


func show_choices(opts: Array) -> void:
	choices = opts
	sel = 0
	waiting_choice = true
	shown = full_text.length()
	_cooldown = 0.15


func close() -> void:
	visible = false
	active = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func typing() -> bool:
	return shown < full_text.length()


func _process(delta: float) -> void:
	if not visible:
		return
	_cooldown -= delta
	if typing():
		var before := int(shown)
		shown = minf(shown + CPS * delta, full_text.length())
		var now := int(shown)
		for i in range(before, now):
			if full_text[i] != " ":
				_blip_acc += 1
				if _blip_acc % 2 == 0:
					Audio.sfx("blip", -14.0, pitch * randf_range(0.95, 1.05))
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or _cooldown > 0.0:
		return
	if waiting_choice:
		if event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
			sel = (sel - 1 + choices.size()) % choices.size()
			Audio.sfx("click", -10.0)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
			sel = (sel + 1) % choices.size()
			Audio.sfx("click", -10.0)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact"):
			_pick(sel)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion:
			var i := _choice_at(event.position)
			if i >= 0:
				sel = i
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var i := _choice_at(event.position)
			if i >= 0:
				_pick(i)
				get_viewport().set_input_as_handled()
		return
	var adv: bool = event.is_action_pressed("interact") or event.is_action_pressed("cancel") or \
		(event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if adv:
		get_viewport().set_input_as_handled()
		if typing():
			shown = full_text.length()
		else:
			_cooldown = 0.1
			line_done.emit()


func _pick(i: int) -> void:
	Audio.sfx("click")
	waiting_choice = false
	_cooldown = 0.15
	choice_made.emit(i)


func _choice_rect(i: int) -> Rect2:
	# Sit the choices just above the dialog chrome so they never collide with the TODAY panel.
	var top := 318.0 - choices.size() * 20 - 8
	top = maxf(top, 200.0)
	return Rect2(280, top + i * 20, 340, 18)


func _choice_at(p: Vector2) -> int:
	for i in choices.size():
		if _choice_rect(i).has_point(p):
			return i
	return -1


func _draw() -> void:
	var box := Rect2(16, 336, 608, 128)
	# PANES 96 window chrome — matches the CRT desktop and new HUD.
	draw_rect(box, WinTheme.FACE)
	_frame(box)
	draw_rect(Rect2(box.position + Vector2(3, 3), Vector2(box.size.x - 6, 18)), WinTheme.NAVY)
	var f := WinTheme.font("ui_bold")
	var tag := speaker + ("  -  " + title if title != "" else "")
	draw_string(f, Vector2(28, 354), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	var tx := 32.0
	if portrait:
		var pr := Rect2(28, 362, 84, 84)
		draw_rect(pr.grow(2), WinTheme.SHADOW)
		draw_rect(pr.grow(1), WinTheme.LIGHT)
		draw_texture_rect(portrait, pr, false)
		tx = 128.0
	var txt := full_text.substr(0, int(shown))
	var lines := _wrap(full_text, 624.0 - tx - 16.0)
	var y := 380.0
	var used := 0
	for l in lines:
		var part := ""
		if used < txt.length():
			part = txt.substr(used, mini(l.length(), txt.length() - used))
		used += l.length()
		draw_string(f, Vector2(tx, y), part, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.DARK)
		y += 15
	if not typing() and not waiting_choice and int(Time.get_ticks_msec() / 300) % 2 == 0:
		draw_rect(Rect2(600, 448, 8, 6), WinTheme.NAVY)
	if waiting_choice:
		for i in choices.size():
			var r := _choice_rect(i)
			draw_rect(r, WinTheme.TIP if i == sel else WinTheme.FACE)
			_frame(r)
			draw_string(f, r.position + Vector2(10, 13), ("> " if i == sel else "  ") + str(choices[i]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.DARK)


func _frame(r: Rect2) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), WinTheme.LIGHT)
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), WinTheme.LIGHT)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), WinTheme.DARK)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), WinTheme.DARK)


func _wrap(t: String, width: float) -> Array:
	var f := WinTheme.font("ui_bold")
	var out := []
	var cur := ""
	for word in t.split(" "):
		var cand := word if cur == "" else cur + " " + word
		if f.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x > width and cur != "":
			out.append(cur + " ")
			cur = word
		else:
			cur = cand
	out.append(cur)
	return out
