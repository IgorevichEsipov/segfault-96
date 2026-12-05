class_name FxLayers
extends RefCounted
## Small "juice" overlays: confetti + a big banner (build successful), and the achievement toast.


## Confetti falling over `parent` for a couple of seconds, with a banner.
static func confetti(parent: Node, banner := "BUILD SUCCESSFUL!", sub := "") -> void:
	var c := Confetti.new()
	c.banner = banner
	c.sub = sub
	parent.add_child(c)


static func achievement(parent: Node, a: Dictionary) -> void:
	var t := Toast.new()
	t.title = str(a.get("name", ""))
	t.desc = str(a.get("desc", ""))
	parent.add_child(t)


class Confetti extends Control:
	var banner := ""
	var sub := ""
	var t := 0.0
	var bits: Array = []
	const COLS := [Color8(255, 220, 60), Color8(255, 80, 80), Color8(80, 200, 255), Color8(120, 255, 140), Color8(255, 140, 255)]

	func _ready() -> void:
		size = Vector2(640, 480)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in 90:
			bits.append({"p": Vector2(randf_range(0, 640), randf_range(-240, -10)), "v": Vector2(randf_range(-30, 30), randf_range(90, 210)),
				"c": COLS[randi() % COLS.size()], "s": randf_range(3, 7), "w": randf_range(2, 9)})
		Audio.sfx("success")

	func _process(delta: float) -> void:
		t += delta
		for b in bits:
			b.p += b.v * delta
			b.p.x += sin(t * b.w) * 0.6
		if t > 2.8:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var a := clampf(2.8 - t, 0.0, 1.0)
		for b in bits:
			draw_rect(Rect2(b.p, Vector2(b.s, b.s * 0.6)), Color(b.c.r, b.c.g, b.c.b, a))
		if banner != "":
			var f := WinTheme.font("ui_bold")
			var sc := 1.0 + 0.15 * maxf(0.0, 0.3 - t) / 0.3
			var fs := int(33 * sc)
			var w := f.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var r := Rect2(320 - w / 2 - 16, 190, w + 32, 64 if sub != "" else 50)
			draw_rect(r.grow(2), Color(0, 0, 0, a))
			draw_rect(r, Color(0.0, 0.0, 0.5, a))
			draw_string(f, Vector2(320 - w / 2, 226), banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.9, 0.3, a))
			if sub != "":
				var sw := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				draw_string(f, Vector2(320 - sw / 2, 246), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, a))


class Toast extends Control:
	var title := ""
	var desc := ""
	var t := 0.0

	func _ready() -> void:
		size = Vector2(640, 480)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		Audio.sfx("success", -4.0, 1.25)

	func _process(delta: float) -> void:
		t += delta
		if t > 4.5:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var slide := clampf(t / 0.3, 0, 1) * clampf((4.5 - t) / 0.3, 0, 1)
		var r := Rect2(Vector2(640 - 250 * slide, 300), Vector2(240, 46))
		draw_rect(r, WinTheme.FACE)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), WinTheme.LIGHT)
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), Color8(0, 0, 0))
		draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(r.size.x - 6, 14)), WinTheme.NAVY)
		var f := WinTheme.font("ui_bold")
		draw_string(f, r.position + Vector2(8, 14), "ACHIEVEMENT UNLOCKED", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1))
		draw_string(f, r.position + Vector2(8, 31), title, HORIZONTAL_ALIGNMENT_LEFT, 226, 11, Color8(0, 0, 128))
		draw_string(WinTheme.font("ui"), r.position + Vector2(8, 42), desc, HORIZONTAL_ALIGNMENT_LEFT, 226, 11, WinTheme.DARK)
