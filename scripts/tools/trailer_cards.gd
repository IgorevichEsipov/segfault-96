class_name TrailerCards
extends CanvasLayer
## Trailer captions with a little GTA loading-screen energy:
## letterbox, hard white titles, hard black outline, orange subtitle.

var _label := ""
var _sub := ""
var _col := Color.WHITE
var _until := 0.0
var _mode := "none"   # none | card | end | black
var _pulse := 0.0
var _draw: Control
var letterbox := true


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_on_draw)
	add_child(_draw)


func _process(delta: float) -> void:
	_pulse += delta
	if _mode != "none" and _mode != "end" and Time.get_ticks_msec() / 1000.0 > _until:
		_mode = "none"
		_draw.queue_redraw()
	else:
		_draw.queue_redraw()


func clear() -> void:
	_mode = "none"
	_draw.queue_redraw()


func black(secs: float) -> void:
	_mode = "black"
	_until = Time.get_ticks_msec() / 1000.0 + secs
	_draw.queue_redraw()


func card(text: String, secs := 1.6, sub := "", col := Color8(255, 255, 255)) -> void:
	_label = text
	_sub = sub
	_col = col
	_mode = "card"
	_until = Time.get_ticks_msec() / 1000.0 + secs
	_draw.queue_redraw()


func end_card() -> void:
	_mode = "end"
	_label = "SEGFAULT '96"
	_sub = "FIX THE BUG.  DODGE THE BOSS.  CLOCK OUT."
	_draw.queue_redraw()


func _bars(sz: Vector2) -> void:
	if not letterbox:
		return
	var h := sz.y * 0.12
	_draw.draw_rect(Rect2(0, 0, sz.x, h), Color.BLACK)
	_draw.draw_rect(Rect2(0, sz.y - h, sz.x, h), Color.BLACK)


func _outline_string(f: Font, pos: Vector2, text: String, fs: int, fill: Color, thick := 2) -> void:
	for ox in range(-thick, thick + 1):
		for oy in range(-thick, thick + 1):
			if ox == 0 and oy == 0:
				continue
			_draw.draw_string(f, pos + Vector2(ox, oy), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
	_draw.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fill)


func _on_draw() -> void:
	var sz := _draw.size
	if sz.x < 8.0:
		sz = Vector2(640, 480)
	var f := WinTheme.font("ui_bold")
	match _mode:
		"black":
			_draw.draw_rect(Rect2(Vector2.ZERO, sz), Color.BLACK)
		"card":
			_bars(sz)
			var band_y := sz.y * 0.56
			_draw.draw_rect(Rect2(0, band_y, sz.x, sz.y - band_y), Color(0, 0, 0, 0.68))
			var fs := 24 if _label.length() > 26 else 32
			var w := f.get_string_size(_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := Vector2((sz.x - w) * 0.5, sz.y * 0.75)
			_outline_string(f, p, _label, fs, Color.WHITE, 2)
			if _sub != "":
				var sfs := 13
				var sw := f.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
				_outline_string(f, Vector2((sz.x - sw) * 0.5, p.y + 22), _sub, sfs, Color8(255, 190, 70), 1)
		"end":
			_draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.02, 0.04))
			_bars(sz)
			var wob := sin(_pulse * 5.0) * 1.2
			var fs2 := 48
			var w2 := f.get_string_size(_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
			var p2 := Vector2((sz.x - w2) * 0.5, sz.y * 0.40 + wob)
			_outline_string(f, p2, _label, fs2, Color8(255, 220, 60), 3)
			var sfs2 := 14
			var sw2 := f.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs2).x
			var sp := Vector2((sz.x - sw2) * 0.5, p2.y + 42)
			_draw.draw_rect(Rect2(sp + Vector2(-12, -15), Vector2(sw2 + 24, 22)), Color(0, 0, 0, 0.88))
			_draw.draw_string(f, sp, _sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs2, Color8(120, 255, 180))
		_:
			_bars(sz)
