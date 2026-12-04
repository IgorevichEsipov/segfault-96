extends Node
## Root of the game. Swaps between the title/boot screen, the office level and end screens,
## and owns the global scanline overlay.

var screen: Node = null
var scanlines: ColorRect


func _ready() -> void:
	Game.main = self
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	scanlines = ColorRect.new()
	scanlines.set_anchors_preset(Control.PRESET_FULL_RECT)
	scanlines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/scanlines.gdshader")
	scanlines.material = m
	layer.add_child(scanlines)
	apply_settings()
	var start: String = Game.args.get("start", "")
	if Game.args.has("autotest") or start == "office":
		start_level(int(Game.args.get("level", "1")))
	else:
		start_level(1)


func apply_settings() -> void:
	scanlines.visible = bool(Game.settings.scanlines)


func set_screen(n: Node) -> void:
	if screen:
		screen.queue_free()
	screen = n
	add_child(n)
	move_child(n, 0)


func start_level(i: int) -> void:
	Game.level_index = i
	var o := Office.new()
	o.level_index = i
	set_screen(o)
