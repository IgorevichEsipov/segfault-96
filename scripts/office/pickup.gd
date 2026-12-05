class_name Pickup
extends Node3D
## A collectible power-up: spins, bobs and pulses so it reads at 320x240.

const MODELS := {
	"cigarette": "cigarette", "coffee": "coffee_mug", "floppy": "floppy", "books": "book_stack",
	"duck": "rubber_duck", "headphones": "headphones", "pager": "pager", "golden_duck": "rubber_duck",
}
const SCALE := {"cigarette": 2.2, "coffee": 2.0, "floppy": 2.6, "books": 1.3, "duck": 2.0,
	"headphones": 1.8, "pager": 3.0, "golden_duck": 1.5}
const LABELS := {
	"cigarette": "Take a pack of cigarettes and light one (Nicotine Focus, costs Lungs)",
	"coffee": "Drink a coffee and fill your desk mug",
	"floppy": "Take the floppy disk", "books": "Read the programming books (+1 hint, permanent)",
	"duck": "Take the rubber duck", "headphones": "Put on headphones",
	"pager": "Clip on the pager (boss radar)",
	"golden_duck": "Pick up the GOLDEN rubber duck",
}

var kind := ""
var model: Node3D
var mats: Array = []
var base_y := 0.0
var t := 0.0
var respawn := 0.0
var interact: Dictionary = {}


func setup(k: String, pos: Vector3) -> Pickup:
	kind = k
	position = pos
	base_y = pos.y
	model = PS1.model(MODELS[k])
	model.scale = Vector3.ONE * SCALE.get(k, 1.5)
	add_child(model)
	mats = PS1.make_unique(model)
	return self


func _process(delta: float) -> void:
	t += delta
	if respawn > 0.0:
		respawn -= delta
		if respawn <= 0.0:
			visible = true
			if not interact.is_empty():
				interact.enabled = true
		return
	# Spin every frame (cheap). Flash uniforms only ~8 Hz — material uploads dominate on low-end.
	model.rotation.y += delta * 1.6
	position.y = base_y + 0.06 + sin(t * 3.0) * 0.03
	if int(t * 8.0) != int((t - delta) * 8.0):
		PS1.set_param(mats, "flash", 0.25 + 0.25 * sin(t * 5.0))


func take(respawn_secs := 0.0) -> void:
	visible = false
	if not interact.is_empty():
		interact.enabled = false
	if respawn_secs > 0.0:
		respawn = respawn_secs
	else:
		queue_free()
