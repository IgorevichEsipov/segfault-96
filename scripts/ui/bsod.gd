class_name BSOD
extends Control
## Game over: an original "blue screen" homage. Any key -> retry prompt.

var reason := "deadline"
var detail := ""
var t := 0.0


func _ready() -> void:
	size = Vector2(640, 480)
	Audio.set_music_mode("off")
	Audio.sfx("bsod")


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if t < 1.0 or not _is_real_press(event):
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.keycode == KEY_T:
		Game.main.show_title()
	else:
		Game.main.start_level(Game.level_index)


## Only genuine key/mouse/button presses: analog stick or trigger motion (drift, triggers that
## rest at -1) must never skip the screen.
static func _is_real_press(e: InputEvent) -> bool:
	return (e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton) \
		and e.is_pressed() and not e.is_echo()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color8(0, 0, 170))
	var f := WinTheme.font("mono")
	var fb := WinTheme.font("ui_bold")
	var hdr := " PANES 96 "
	var hw := fb.get_string_size(hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_rect(Rect2(320 - hw / 2 - 4, 92, hw + 8, 15), Color8(170, 170, 170))
	draw_string(fb, Vector2(320 - hw / 2, 104), hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(0, 0, 170))
	var what := "A fatal PERFORMANCE REVIEW has occurred at 05:00 PM in module DEV.EXE."
	if reason == "deadline":
		what = "A fatal DEADLINE EXCEPTION has occurred at 05:00 PM in module DEV.EXE."
	var lines := [what, "The current employee will be terminated.", ""]
	if detail != "":
		for l in detail.split("\n"):
			lines.append(l)
		lines.append("")
	lines.append_array([
		"*  Press any key to start %s over again." % Game.day_name(Game.level_index),
		"*  Press T to return to the title screen.",
		"*  Press CTRL+ALT+DEL to cry. You will lose any unsaved dignity.",
		"",
		"Error code: 0x0000C0FFEE (%s)" % ("PATIENCE_EXHAUSTED" if reason == "review" else "DEADLINE_MISSED"),
	])
	var y := 140.0
	for l in lines:
		draw_string(f, Vector2(70, y), l, HORIZONTAL_ALIGNMENT_LEFT, 520, 11, Color.WHITE)
		y += 16
	if int(t * 2) % 2 == 0 and t > 1.0:
		draw_string(f, Vector2(200, 430), "Press any key to continue _", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
