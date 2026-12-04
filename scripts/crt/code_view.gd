class_name CodeView
extends Control
## Notepad-style monospace code listing with a gutter (line numbers, breakpoints,
## execution arrow) used by BugTrack Studio.

signal line_clicked(line: int)
signal gutter_clicked(line: int)
signal line_double_clicked(line: int)
signal glitch_clicked(id: String)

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
# anomalies (hidden side quest) and skill markers
var glitch_line := -1
var glitch_text := ""
var glitch_t := 0.0
var glitch_id := ""
var anomaly_line := -1      # index of a manifested extra line (1-based), -1 if none
var omen := false          # Read Between the Lines: faint '?' before an anomaly surfaces
var flag_line := -1        # Pattern Recognition III: the guilty line
const JUNK := "#@%&*?!/\\|"


func glitch(line: int, text: String, secs: float, id: String) -> void:
	glitch_line = line
	glitch_text = text
	glitch_t = secs
	glitch_id = id


func _process(delta: float) -> void:
	if glitch_t > 0.0:
		glitch_t -= delta
		if glitch_t <= 0.0:
			glitch_line = -1
		queue_redraw()
	elif anomaly_line > 0 or omen:
		queue_redraw()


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
		if ln == flag_line:
			draw_string(mono, Vector2(26, y + 9), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(200, 0, 0))
		if ln == glitch_line and glitch_t > 0.0:
			_draw_corrupt(mono, glitch_text, y, Color8(150, 0, 20), 0.06)
			continue
		if ln == anomaly_line:
			draw_rect(Rect2(GUTTER, y, size.x - GUTTER - 2, LH), Color(0.0, 0.0, 0.0, 0.06 + 0.04 * sin(Time.get_ticks_msec() / 90.0)))
			_draw_corrupt(mono, t, y, Color8(40, 90, 60) if ln != selected else WinTheme.LIGHT, 0.03)
			continue
		draw_string(mono, Vector2(GUTTER + 2 - scroll_x, y + 9), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color8(0, 110, 0) if (modified and text_col == WinTheme.DARK) else text_col)
	if omen:
		var oy := 4 + lines.size() * LH
		draw_string(mono, Vector2(12, oy + 9), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.6, 0.6, 0.35 + 0.3 * sin(Time.get_ticks_msec() / 120.0)))


func _draw_corrupt(mono: Font, t: String, y: float, col: Color, junk: float) -> void:
	var s := ""
	for c in t:
		s += JUNK[randi() % JUNK.length()] if (c != " " and randf() < junk) else c
	var jx := float(randi() % 3 - 1)
	draw_string(mono, Vector2(GUTTER + 2 - scroll_x + jx, y + 9), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)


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
		if ln == glitch_line and glitch_t > 0.0:
			glitch_clicked.emit(glitch_id)
			glitch_t = 0.25
			return
		if event.position.x < GUTTER:
			gutter_clicked.emit(ln)
		elif event.double_click:
			line_double_clicked.emit(ln)
		else:
			line_clicked.emit(ln)
