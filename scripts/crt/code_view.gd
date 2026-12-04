class_name CodeView
extends Control
## Notepad-style monospace code listing with a gutter (line numbers, breakpoints,
## execution arrow) used by BugTrack Studio.

signal line_clicked(line: int)
signal gutter_clicked(line: int)
signal line_double_clicked(line: int)

const LH := 12
const GUTTER := 34
var lines: Array = []
var original: Array = []
var selected := 1
var exec_line := -1
var crash_line := -1
var breakpoints := {}
var duck_lines: Array = []
var scroll_x := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _draw() -> void:
	draw_style_box(WinTheme.box("field", WinTheme.LIGHT, 0), Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(2, 2, GUTTER - 4, size.y - 4), Color8(224, 224, 224))
	var mono := WinTheme.font("mono")
	for i in lines.size():
		var ln := i + 1
		var y := 4 + i * LH
		var text_col := WinTheme.DARK
		if ln in duck_lines:
			draw_rect(Rect2(GUTTER, y, size.x - GUTTER - 2, LH), Color8(255, 240, 120))
		if ln == crash_line:
			draw_rect(Rect2(GUTTER, y, size.x - GUTTER - 2, LH), Color8(255, 170, 170))
		if ln == exec_line:
			draw_rect(Rect2(GUTTER, y, size.x - GUTTER - 2, LH), Color8(255, 255, 0))
		if ln == selected and has_focus_line():
			draw_rect(Rect2(GUTTER, y, size.x - GUTTER - 2, LH), WinTheme.NAVY)
			text_col = WinTheme.LIGHT
		draw_string(mono, Vector2(4, y + 9), "%2d" % ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.SHADOW)
		if breakpoints.has(ln):
			draw_rect(Rect2(19, y + 2, 7, 7), Color8(200, 0, 0))
			draw_rect(Rect2(20, y + 3, 2, 2), Color8(255, 120, 120))
		if ln == exec_line:
			draw_string(mono, Vector2(26, y + 9), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.DARK)
		var modified: bool = i < original.size() and lines[i] != original[i]
		if modified:
			draw_string(mono, Vector2(14, y + 9), "*", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(0, 128, 0))
		var t: String = lines[i]
		draw_string(mono, Vector2(GUTTER + 2 - scroll_x, y + 9), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color8(0, 110, 0) if (modified and text_col == WinTheme.DARK) else text_col)


func has_focus_line() -> bool:
	return selected >= 1


func line_at(p: Vector2) -> int:
	var i := int((p.y - 4) / LH)
	return clampi(i + 1, 1, lines.size())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_RIGHT or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll_x = mini(scroll_x + 24, 400)
			queue_redraw()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_LEFT or event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll_x = maxi(scroll_x - 24, 0)
			queue_redraw()
			return
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		if event.position.y > 4 + lines.size() * LH:
			return
		var ln := line_at(event.position)
		if event.position.x < GUTTER:
			gutter_clicked.emit(ln)
		elif event.double_click:
			line_double_clicked.emit(ln)
		else:
			line_clicked.emit(ln)
