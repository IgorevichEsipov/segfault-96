class_name PauseMenu
extends Control
## "Coffee Break" pause dialog. Pauses the scene tree; this node always processes.

var win: WinWindow
var first: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(640, 480)
	theme = WinTheme.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.size = size
	add_child(dim)
	win = WinWindow.new("Coffee Break (Paused)", Rect2(210, 120, 220, 200), "coffee")
	win.set_closable(false)
	add_child(win)
	var vb := VBoxContainer.new()
	vb.position = Vector2(30, 10)
	vb.size = Vector2(150, 150)
	vb.add_theme_constant_override("separation", 6)
	win.content.add_child(vb)
	for d in [["Resume", resume], ["Options...", _options], ["Restart the day", _restart], ["Quit to title", _quit]]:
		var b := Button.new()
		b.text = d[0]
		b.custom_minimum_size = Vector2(150, 24)
		var fn: Callable = d[1]
		b.pressed.connect(func(): Audio.sfx("click"); fn.call())
		vb.add_child(b)
		if first == null:
			first = b
	first.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		resume()


func resume() -> void:
	get_tree().paused = false
	if Game.main:
		Game.main.on_unpaused()
	queue_free()


func _options() -> void:
	var w := OptionsWindow.new()
	add_child(w)
	w.done.connect(func(): first.grab_focus())


func _restart() -> void:
	get_tree().paused = false
	queue_free()
	Game.main.start_level(Game.level_index)


func _quit() -> void:
	get_tree().paused = false
	queue_free()
	Game.main.show_title()
