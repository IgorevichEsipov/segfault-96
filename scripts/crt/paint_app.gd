class_name PaintApp
extends Control
## PanePaint 95 — a tiny MS Paint clone for the office CRT.
## Pencil / brush / eraser / fill / line / rect / ellipse + 16-color VGA palette.

signal dirty_changed

enum Tool { PENCIL, BRUSH, ERASER, FILL, LINE, RECT, ELLIPSE }

const CANVAS_W := 320
const CANVAS_H := 220
const PALETTE := [
	Color8(0, 0, 0), Color8(128, 128, 128), Color8(128, 0, 0), Color8(128, 128, 0),
	Color8(0, 128, 0), Color8(0, 128, 128), Color8(0, 0, 128), Color8(128, 0, 128),
	Color8(128, 128, 64), Color8(0, 64, 64), Color8(0, 128, 255), Color8(0, 64, 128),
	Color8(255, 0, 255), Color8(255, 255, 0), Color8(255, 255, 255), Color8(255, 0, 0),
]

var desktop: Desktop
var tool := Tool.PENCIL
var color := Color8(0, 0, 0)
var brush := 2
var img: Image
var tex: ImageTexture
var view: TextureRect
var drawing := false
var start_px := Vector2i.ZERO
var last_px := Vector2i.ZERO
var preview: Image
var status: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	img = Image.create(CANVAS_W, CANVAS_H, false, Image.FORMAT_RGBA8)
	img.fill(Color8(255, 255, 255))
	tex = ImageTexture.create_from_image(img)
	_build_ui()
	queue_redraw()


func _build_ui() -> void:
	var toolbar := HBoxContainer.new()
	toolbar.position = Vector2(4, 4)
	toolbar.size = Vector2(size.x - 8, 22)
	toolbar.add_theme_constant_override("separation", 2)
	add_child(toolbar)
	var tools := [["Pencil", Tool.PENCIL], ["Brush", Tool.BRUSH], ["Eraser", Tool.ERASER],
		["Fill", Tool.FILL], ["Line", Tool.LINE], ["Rect", Tool.RECT], ["Oval", Tool.ELLIPSE]]
	for t in tools:
		var b := Button.new()
		b.text = t[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(42, 20)
		var id: int = t[1]
		b.pressed.connect(func(): tool = id; Audio.sfx("click", -10.0))
		toolbar.add_child(b)
	var clear := Button.new()
	clear.text = "New"
	clear.focus_mode = Control.FOCUS_NONE
	clear.pressed.connect(_new_canvas)
	toolbar.add_child(clear)

	var pal := HBoxContainer.new()
	pal.position = Vector2(4, 28)
	pal.size = Vector2(size.x - 8, 18)
	pal.add_theme_constant_override("separation", 2)
	add_child(pal)
	for c in PALETTE:
		var sw := ColorRect.new()
		sw.color = c
		sw.custom_minimum_size = Vector2(16, 16)
		sw.mouse_filter = Control.MOUSE_FILTER_STOP
		var col: Color = c
		sw.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				color = col
				Audio.sfx("click", -12.0)
				queue_redraw())
		pal.add_child(sw)

	view = TextureRect.new()
	view.texture = tex
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.position = Vector2(4, 50)
	view.size = Vector2(CANVAS_W, CANVAS_H)
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	view.gui_input.connect(_on_canvas_input)
	add_child(view)

	# Sunken frame around canvas
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", WinTheme.box("sunken", WinTheme.FACE, 0))
	frame.position = view.position - Vector2(2, 2)
	frame.size = view.size + Vector2(4, 4)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	move_child(frame, view.get_index())

	status = WinTheme.label("PanePaint 95 — drag to draw. Right-click picks color.")
	status.position = Vector2(4, 50 + CANVAS_H + 6)
	add_child(status)


func _new_canvas() -> void:
	img.fill(Color8(255, 255, 255))
	_commit()
	Audio.sfx("click")


func _commit() -> void:
	tex.update(img)
	queue_redraw()


func _px(local: Vector2) -> Vector2i:
	return Vector2i(clampi(int(local.x), 0, CANVAS_W - 1), clampi(int(local.y), 0, CANVAS_H - 1))


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var p := _px(mb.position)
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			color = img.get_pixelv(p)
			Audio.sfx("click", -12.0)
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			drawing = true
			start_px = p
			last_px = p
			preview = img.duplicate()
			match tool:
				Tool.PENCIL, Tool.BRUSH, Tool.ERASER:
					_stroke(p, p)
					_commit()
				Tool.FILL:
					_flood(p, color if tool != Tool.ERASER else Color8(255, 255, 255))
					_commit()
					drawing = false
					Audio.sfx("blip", -10.0)
		else:
			if drawing and tool in [Tool.LINE, Tool.RECT, Tool.ELLIPSE]:
				img.copy_from(preview)
				_shape(start_px, p)
				_commit()
				Audio.sfx("click", -10.0)
			drawing = false
	elif event is InputEventMouseMotion and drawing:
		var p := _px((event as InputEventMouseMotion).position)
		match tool:
			Tool.PENCIL, Tool.BRUSH, Tool.ERASER:
				_stroke(last_px, p)
				_commit()
			Tool.LINE, Tool.RECT, Tool.ELLIPSE:
				img.copy_from(preview)
				_shape(start_px, p)
				_commit()
		last_px = p


func _ink() -> Color:
	return Color8(255, 255, 255) if tool == Tool.ERASER else color


func _radius() -> int:
	if tool == Tool.BRUSH:
		return brush + 1
	if tool == Tool.ERASER:
		return brush + 2
	return 0


func _plot(p: Vector2i) -> void:
	var ink := _ink()
	var rad := _radius()
	if rad <= 0:
		img.set_pixelv(p, ink)
		return
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			if dx * dx + dy * dy <= rad * rad:
				var q := Vector2i(p.x + dx, p.y + dy)
				if q.x >= 0 and q.y >= 0 and q.x < CANVAS_W and q.y < CANVAS_H:
					img.set_pixelv(q, ink)


func _stroke(a: Vector2i, b: Vector2i) -> void:
	var steps := maxi(1, int(Vector2(a).distance_to(Vector2(b))))
	for s in steps + 1:
		var t := float(s) / float(steps)
		_plot(Vector2i(Vector2(a).lerp(Vector2(b), t).round()))


func _shape(a: Vector2i, b: Vector2i) -> void:
	match tool:
		Tool.LINE:
			_stroke(a, b)
		Tool.RECT:
			_stroke(Vector2i(a.x, a.y), Vector2i(b.x, a.y))
			_stroke(Vector2i(b.x, a.y), Vector2i(b.x, b.y))
			_stroke(Vector2i(b.x, b.y), Vector2i(a.x, b.y))
			_stroke(Vector2i(a.x, b.y), Vector2i(a.x, a.y))
		Tool.ELLIPSE:
			var cx := (a.x + b.x) * 0.5
			var cy := (a.y + b.y) * 0.5
			var rx := absf(b.x - a.x) * 0.5
			var ry := absf(b.y - a.y) * 0.5
			var n := maxi(12, int(maxf(rx, ry) * 2.0))
			var prev := Vector2i(int(cx + rx), int(cy))
			for i in n + 1:
				var ang := TAU * float(i) / float(n)
				var cur := Vector2i(int(cx + cos(ang) * rx), int(cy + sin(ang) * ry))
				_stroke(prev, cur)
				prev = cur


func _flood(start: Vector2i, fill: Color) -> void:
	var target := img.get_pixelv(start)
	if target.is_equal_approx(fill):
		return
	var stack: Array[Vector2i] = [start]
	var seen := {}
	while stack.size() > 0:
		var p: Vector2i = stack.pop_back()
		var key := p.x * 10000 + p.y
		if seen.has(key):
			continue
		if p.x < 0 or p.y < 0 or p.x >= CANVAS_W or p.y >= CANVAS_H:
			continue
		if not img.get_pixelv(p).is_equal_approx(target):
			continue
		seen[key] = true
		img.set_pixelv(p, fill)
		stack.append(Vector2i(p.x + 1, p.y))
		stack.append(Vector2i(p.x - 1, p.y))
		stack.append(Vector2i(p.x, p.y + 1))
		stack.append(Vector2i(p.x, p.y - 1))


func _draw() -> void:
	# Active color chip
	draw_rect(Rect2(size.x - 40, 28, 16, 16), color)
	draw_rect(Rect2(size.x - 40, 28, 16, 16), WinTheme.DARK, false)
