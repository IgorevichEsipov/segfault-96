extends Control
## Tiny service-panel UI for the elevator override. Digits only; Esc / Circle cancels.

var basement: Node
var digits := ""
var _blink := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	set_process_unhandled_input(true)


func _process(delta: float) -> void:
	_blink += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel"):
		basement.cancel_panel()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact") and digits.length() >= 4:
		basement.submit_code(digits.left(4))
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var c := char(event.unicode)
		if c >= "0" and c <= "9" and digits.length() < 4:
			digits += c
			Audio.sfx("blip", -10.0)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_BACKSPACE and digits.length() > 0:
			digits = digits.left(digits.length() - 1)
			Audio.sfx("click", -12.0)
			get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var keys := _key_rects()
		for i in keys.size():
			if keys[i].has_point(event.position):
				_press_key(i)
				accept_event()
				return


func _press_key(i: int) -> void:
	if i == 9:  # clear
		digits = ""
		Audio.sfx("click", -10.0)
		return
	if i == 11:  # enter
		if digits.length() >= 4:
			basement.submit_code(digits.left(4))
		else:
			Audio.sfx("error", -8.0)
		return
	if i == 10:  # 0
		if digits.length() < 4:
			digits += "0"
			Audio.sfx("blip", -10.0)
		return
	if i < 9 and digits.length() < 4:
		digits += str(i + 1)
		Audio.sfx("blip", -10.0)


func _key_rects() -> Array:
	var out: Array = []
	var origin := Vector2(250, 220)
	for row in 4:
		for col in 3:
			out.append(Rect2(origin + Vector2(col * 46, row * 36), Vector2(42, 32)))
	return out


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var box := Rect2(180, 80, 280, 300)
	draw_rect(box, WinTheme.FACE)
	draw_rect(box, WinTheme.DARK, false)
	draw_rect(Rect2(box.position + Vector2(3, 3), Vector2(box.size.x - 6, 18)), WinTheme.NAVY)
	var f := WinTheme.font("ui_bold")
	draw_string(f, Vector2(190, 96), "ELEVATOR SERVICE PANEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	draw_string(WinTheme.font("ui"), Vector2(190, 128), "Override year:", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.DARK)
	var shown := digits + ("_" if int(_blink * 2) % 2 == 0 and digits.length() < 4 else "")
	draw_rect(Rect2(190, 140, 260, 28), WinTheme.LIGHT)
	draw_rect(Rect2(190, 140, 260, 28), WinTheme.DARK, false)
	draw_string(WinTheme.font("mono"), Vector2(200, 160), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, WinTheme.DARK)
	draw_string(WinTheme.font("ui"), Vector2(190, 188), "Clues %d · Esc cancel · Enter confirm" % basement.count(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.SHADOW)
	var labels := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK"]
	var rects := _key_rects()
	for i in rects.size():
		var r: Rect2 = rects[i]
		draw_rect(r, WinTheme.FACE)
		draw_rect(r, WinTheme.DARK, false)
		var tw := f.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(f, r.position + Vector2((r.size.x - tw) / 2, 20), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.DARK)
