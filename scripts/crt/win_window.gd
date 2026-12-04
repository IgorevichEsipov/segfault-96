class_name WinWindow
extends Panel
## A draggable bevelled window with a navy title bar and a close button.

signal closed
signal activated

var title_bar: ColorRect
var title_label: Label
var close_btn: Button
var content: Control
var app_id := ""
var closable := true
var _dragging := false
var _drag_off := Vector2.ZERO
var active := true


func _init(title: String, rect: Rect2, icon_name := "") -> void:
	position = rect.position
	size = rect.size
	add_theme_stylebox_override("panel", WinTheme.box("window"))
	mouse_filter = Control.MOUSE_FILTER_STOP
	title_bar = ColorRect.new()
	title_bar.color = WinTheme.NAVY
	title_bar.position = Vector2(3, 3)
	title_bar.size = Vector2(rect.size.x - 6, 18)
	title_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(title_bar)
	var x := 4
	if icon_name != "":
		var ic := TextureRect.new()
		ic.texture = WinTheme.icon(icon_name)
		ic.position = Vector2(2, 1)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_bar.add_child(ic)
		x = 21
	title_label = WinTheme.label(title, "ui_bold", WinTheme.LIGHT)
	title_label.position = Vector2(x, 3)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_bar.add_child(title_label)
	close_btn = Button.new()
	close_btn.text = "x"
	close_btn.add_theme_font_override("font", WinTheme.font("ui_bold"))
	close_btn.add_theme_stylebox_override("normal", WinTheme.box("raised", WinTheme.FACE, 0))
	close_btn.add_theme_stylebox_override("hover", WinTheme.box("raised", WinTheme.FACE, 0))
	close_btn.add_theme_stylebox_override("pressed", WinTheme.box("sunken", WinTheme.FACE, 0))
	close_btn.size = Vector2(16, 14)
	close_btn.position = Vector2(title_bar.size.x - 18, 2)
	close_btn.pressed.connect(_on_close)
	title_bar.add_child(close_btn)
	content = Control.new()
	content.position = Vector2(4, 24)
	content.size = rect.size - Vector2(8, 28)
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(content)


func set_closable(on: bool) -> void:
	closable = on
	close_btn.visible = on


func set_active(on: bool) -> void:
	active = on
	title_bar.color = WinTheme.NAVY if on else WinTheme.SHADOW
	title_label.add_theme_color_override("font_color", WinTheme.LIGHT if on else WinTheme.FACE)


func _on_close() -> void:
	if not closable:
		return
	Audio.sfx("click")
	closed.emit()
	queue_free()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			activated.emit()
			if event.position.y < 22:
				_dragging = true
				_drag_off = event.position
		else:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var p: Vector2 = position + event.position - _drag_off
		var par := get_parent_area_size()
		p.x = clampf(p.x, -size.x + 40, par.x - 40)
		p.y = clampf(p.y, 0, par.y - 30)
		position = p
