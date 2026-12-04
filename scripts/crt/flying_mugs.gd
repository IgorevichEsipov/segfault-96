class_name FlyingMugs
extends Control
## Screensaver easter egg: winged coffee mugs and floppy disks drifting across the screen.
## Original pixel art (a homage to the classic flying-appliance screensavers).

const MUG := [
	"..........kkkkkk..........",
	"...kk....kwwwwwwk....kk...",
	"..kwwk...kwuuuuwk...kwwk..",
	".kwwwwk..kwwwwwwkk.kwwwwk.",
	"kwwwwwwk.kwwwwwwk.kkwwwwwk",
	".kkwwwwwkkwwwwwwkkkwwwwkk.",
	"...kkwwwkkwwwwwwk.kwwwkk..",
	".....kkk.kwwwwwwk..kkk....",
	"..........kwwwwk..........",
	"...........kkkk...........",
]
const MUG_UP := [
	"..........kkkkkk..........",
	"kkk......kwwwwwwk......kkk",
	"kwwkk....kwuuuuwk....kkwwk",
	".kwwwkk..kwwwwwwkk.kkwwwk.",
	"..kwwwwkkkwwwwwwk.kwwwwk..",
	"...kkwwwkkwwwwwwkkwwwkk...",
	".....kkk.kwwwwwwk.kkk.....",
	"..........kwwwwwwk........",
	"..........kwwwwk..........",
	"...........kkkk...........",
]
const PAL := {"k": Color8(0, 0, 0), "w": Color8(240, 240, 240), "u": Color8(120, 70, 30),
	"n": Color8(30, 40, 160), "g": Color8(190, 190, 190)}

var sprites := []
var t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in 14:
		sprites.append({"p": Vector2(randf_range(40, 900), randf_range(-300, 420)), "kind": "mug" if i % 3 else "floppy",
			"phase": randf() * TAU, "s": randf_range(50, 90)})


func _process(delta: float) -> void:
	t += delta
	for s in sprites:
		s.p += Vector2(-1, 1) * s.s * delta
		if s.p.x < -60 or s.p.y > 520:
			s.p = Vector2(randf_range(400, 760), randf_range(-200, -30))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0))
	for s in sprites:
		if s.kind == "mug":
			var flap := int((t * 6.0 + s.phase) as float) % 2 == 0
			_blit(MUG if flap else MUG_UP, s.p, 3)
		else:
			draw_rect(Rect2(s.p, Vector2(30, 30)), PAL.n)
			draw_rect(Rect2(s.p + Vector2(7, 0), Vector2(15, 11)), PAL.g)
			draw_rect(Rect2(s.p + Vector2(4, 16), Vector2(22, 12)), PAL.w)
	var f := WinTheme.font("ui")
	draw_string(f, Vector2(8, 470), "PANES 96 - Flying Mugs screen saver. Move the mouse to return to work.",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(90, 90, 90))


func _blit(rows: Array, p: Vector2, sc: int) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var c: String = row[x]
			if PAL.has(c):
				draw_rect(Rect2(p + Vector2(x, y) * sc, Vector2(sc, sc)), PAL[c])
