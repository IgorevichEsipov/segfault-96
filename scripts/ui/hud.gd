class_name HUD
extends Control
## In-office HUD: deadline timer, stamina, lungs, active power-ups, inventory, bug counter,
## strikes, boss detection eye, interaction prompt, floating popups and the pager minimap.

var office: Node
var popups: Array = []
var toast_text := ""
var toast_t := 0.0
var toast_col := Color.WHITE
var _blink := 0.0
var card_t := 0.0
var card_title := ""
var card_sub := ""


## Full-screen "MONDAY  9:00 AM" card at the start of each workday.
func day_card(title: String, sub: String, secs := 3.2) -> void:
	card_title = title
	card_sub = sub
	card_t = secs

const EFFECT_INFO := {
	"nicotine": ["NICOTINE FOCUS", Color(0.95, 0.85, 0.5)],
	"coffee": ["COFFEE RUSH", Color(0.85, 0.6, 0.35)],
	"jitters": ["JITTERS", Color(0.9, 0.4, 0.3)],
	"headphones": ["HEADPHONES", Color(1.0, 0.6, 0.2)],
	"pager": ["PAGER", Color(0.5, 1.0, 0.6)],
	"intel": ["BOSS INTEL", Color(0.6, 0.85, 1.0)],
	"meeting": ["BOSS IN MEETING", Color(0.6, 0.9, 1.0)],
}


func _ready() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func popup(text: String, col := Color.WHITE) -> void:
	popups.append({"text": text, "t": 2.2, "col": col})


func toast(text: String, secs := 3.5, col := Color(1, 1, 0.8)) -> void:
	toast_text = text
	toast_t = secs
	toast_col = col


func _process(delta: float) -> void:
	_blink += delta
	for p in popups:
		p.t -= delta
	popups = popups.filter(func(p): return p.t > 0.0)
	if toast_t > 0.0:
		toast_t -= delta
	if card_t > 0.0:
		card_t -= delta
	queue_redraw()


func _panel(r: Rect2, alpha := 0.62) -> void:
	draw_rect(r, Color(0.02, 0.03, 0.08, alpha))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color(0.55, 0.6, 0.75, 0.9))
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), Color(0.55, 0.6, 0.75, 0.9))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), Color(0.1, 0.1, 0.2, 0.9))
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), Color(0.1, 0.1, 0.2, 0.9))


func _text(p: Vector2, t: String, col := Color.WHITE, size_px := 11, kind := "ui_bold") -> void:
	var f := WinTheme.font(kind)
	draw_string(f, p + Vector2(1, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(0, 0, 0, 0.85))
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)


func _bar(p: Vector2, w: float, frac: float, col: Color, label: String, cap := 1.0) -> void:
	_text(p, label, Color(0.85, 0.88, 1.0), 11, "ui")
	var r := Rect2(p + Vector2(48, -8), Vector2(w, 8))
	draw_rect(r, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2((w - 2) * cap, 6)), Color(0.25, 0.25, 0.3, 0.8))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2((w - 2) * clampf(frac, 0, 1), 6)), col)
	for i in range(1, 10):
		draw_rect(Rect2(r.position + Vector2(i * w / 10.0, 1), Vector2(1, 6)), Color(0, 0, 0, 0.35))


func _draw() -> void:
	if office == null:
		return
	if office.state == "crt" or office.state == "over":
		_draw_crt_overlay()
		return
	var p: Player = office.player
	# deadline
	_panel(Rect2(8, 8, 172, 62))
	_text(Vector2(16, 22), "%s  DEADLINE 5:00 PM" % Game.day_short(office.level_index), Color(0.8, 0.85, 1.0))
	var tl: float = office.time_left
	var tcol := Color(1, 1, 1) if tl > 60 else (Color(1, 0.35, 0.3) if int(_blink * 3) % 2 == 0 else Color(1, 0.8, 0.3))
	_text(Vector2(16, 46), "%d:%02d" % [int(tl) / 60, int(tl) % 60], tcol, 22)
	_text(Vector2(96, 44), office.clock_text(), Color(0.75, 0.8, 0.9), 11, "ui")
	_text(Vector2(96, 60), "left", Color(0.55, 0.6, 0.7), 11, "ui")
	# stamina / lungs
	_panel(Rect2(8, 74, 172, 40))
	_bar(Vector2(16, 90), 112, p.stamina / 100.0, Color(0.3, 0.9, 0.4) if not p.exhausted else Color(0.9, 0.5, 0.2),
		"STAMINA", p.max_stamina() / 100.0)
	_bar(Vector2(16, 106), 112, p.lungs / 100.0, Color(0.95, 0.45, 0.55), "LUNGS")
	# bugs / strikes
	_panel(Rect2(472, 8, 160, 54))
	_text(Vector2(480, 22), "BUGS FIXED %d/%d" % [office.bugs_fixed, office.bugs_total],
		Color(0.5, 1, 0.5) if office.build_green else Color(1, 0.9, 0.5))
	_patience(Vector2(480, 40))
	# active effects + inventory
	var y: float = 440.0 - 18.0 * office.effects.size()
	for k in office.effects:
		if not EFFECT_INFO.has(k):
			continue
		var info: Array = EFFECT_INFO[k]
		_panel(Rect2(8, y - 12, 172, 16), 0.5)
		_text(Vector2(14, y), info[0], info[1])
		_text(Vector2(140, y), "%ds" % int(ceil(office.effects[k])), Color(1, 1, 1), 11, "ui")
		y += 18
	var inv := "DUCK %d  FLOPPY %d  BOOKS %d  MUG %d/%d  CIGS %d" % [int(office.items.duck), int(office.items.floppy),
		int(Game.save.books), int(office.items.coffee), office.MUG_MAX, int(office.items.cigarettes)]
	_panel(Rect2(8, 454, 318, 18), 0.5)
	_text(Vector2(14, 467), inv, Color(0.9, 0.9, 1.0), 11, "ui")
	_text(Vector2(334, 467), "HINT LV %d" % office.hint_level(), Color(0.6, 0.85, 1.0), 11, "ui")
	_panel(Rect2(472, 454, 160, 18), 0.5)
	_text(Vector2(478, 467), "CAREER LV %d  XP %d%s" % [Progress.career_level(), int(Game.save.xp),
		"  SP!" if int(Game.save.sp) > 0 else ""], Color(1, 0.9, 0.55), 11, "ui")
	# detection eye
	var b: Boss = office.boss
	if b and b.detection > 0.01:
		var w := 140.0
		var cx := 320.0 - w / 2
		_panel(Rect2(cx - 30, 8, w + 38, 24))
		_eye(Vector2(cx - 14, 20), b.detection)
		draw_rect(Rect2(cx, 15, w, 10), Color(0, 0, 0, 0.8))
		var dc := Color(1, 0.9, 0.3).lerp(Color(1, 0.2, 0.15), clampf(b.detection, 0, 1))
		draw_rect(Rect2(cx + 1, 16, (w - 2) * clampf(b.detection, 0, 1), 8), dc)
	# prompt
	if not office.focus_interact.is_empty():
		var t := "%s %s" % [Controls.prompt("interact"), office.focus_interact.label]
		var tw := WinTheme.font("ui_bold").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		_panel(Rect2(320 - tw / 2 - 10, 404, tw + 20, 22))
		_text(Vector2(320 - tw / 2, 419), t, Color(1, 1, 0.7))
	elif p.is_hidden():
		var t2 := "Hidden. %s to come out" % Controls.prompt("interact")
		_panel(Rect2(220, 404, 200, 22))
		_text(Vector2(232, 419), t2, Color(0.7, 1, 0.7))
	# minimap (pager / intel)
	if office.effects.has("pager") or office.effects.has("intel") or Input.is_action_pressed("map"):
		_minimap(Rect2(472, 56, 160, 124), office.effects.has("pager") or office.effects.has("intel"))
	_draw_common()


const TIER_COL := {"Calm": Color(0.45, 0.9, 0.55), "Irritated": Color(1.0, 0.85, 0.35),
	"Furious": Color(1.0, 0.45, 0.25), "Final Warning": Color(1.0, 0.15, 0.15)}


func _patience(p: Vector2) -> void:
	var pt: float = office.patience
	var tr: String = office.tier
	var col: Color = TIER_COL.get(tr, Color.WHITE)
	if tr == "Final Warning" and int(_blink * 4) % 2 == 0:
		col = Color(1, 0.8, 0.8)
	_text(p, "PATIENCE", Color(0.85, 0.88, 1.0), 11, "ui")
	var r := Rect2(p + Vector2(56, -8), Vector2(88, 8))
	draw_rect(r, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(86 * pt / 100.0, 6)), col)
	for mark in [60.0, 35.0, 15.0]:
		draw_rect(Rect2(r.position + Vector2(1 + 86 * mark / 100.0, 0), Vector2(1, 8)), Color(1, 1, 1, 0.5))
	_text(p + Vector2(0, 14), tr.to_upper(), col)


func _draw_crt_overlay() -> void:
	# small boss proximity warning in the corner while at the CRT
	var b: Boss = office.boss
	if b and b.visible and office.state == "crt":
		var d: float = b.global_position.distance_to(office.player.global_position)
		if d < 7.0:
			var a := 0.5 + 0.5 * sin(_blink * 10.0)
			_panel(Rect2(440, 4, 196, 20), 0.75)
			_text(Vector2(448, 18), "! FOOTSTEPS BEHIND YOU !", Color(1, 0.4 + a * 0.4, 0.3))
	if office.state == "crt" and office.tier != "Calm":
		_panel(Rect2(440, 416, 196, 32), 0.75)
		_patience(Vector2(448, 430))
	_draw_common()


func _draw_common() -> void:
	var y := 250.0
	for p in popups:
		var a := clampf(p.t, 0.0, 1.0)
		var t: String = p.text
		var tw := WinTheme.font("ui_bold").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_text(Vector2(320 - tw / 2, y - (2.2 - p.t) * 20), t, Color(p.col.r, p.col.g, p.col.b, a), 22)
		y += 26
	if toast_t > 0.0:
		var f := WinTheme.font("ui_bold")
		var lines := toast_text.split("\n")
		var w := 0.0
		for l in lines:
			w = maxf(w, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
		var r := Rect2(320 - w / 2 - 12, 120, w + 24, 10 + lines.size() * 13)
		_panel(r, 0.8)
		for i in lines.size():
			_text(Vector2(r.position.x + 12, r.position.y + 17 + i * 13), lines[i], toast_col)
	_draw_card()


func _draw_card() -> void:
	if card_t <= 0.0:
		return
	var a := clampf(card_t / 0.6, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, a))
	var f := WinTheme.font("ui_bold")
	var w := f.get_string_size(card_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	draw_string(f, Vector2(320 - w / 2, 210), card_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(1, 0.9, 0.45, a))
	var c := "9:00 AM"
	var cw := f.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	draw_string(f, Vector2(320 - cw / 2, 248), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.8, 0.85, 1.0, a))
	var sw := WinTheme.font("ui").get_string_size(card_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(WinTheme.font("ui"), Vector2(320 - sw / 2, 282), card_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.75, 0.8, a))


func _eye(c: Vector2, amount: float) -> void:
	var col := Color(1, 1, 1).lerp(Color(1, 0.3, 0.2), clampf(amount, 0, 1))
	draw_rect(Rect2(c + Vector2(-9, -2), Vector2(18, 5)), col)
	draw_rect(Rect2(c + Vector2(-6, -4), Vector2(12, 9)), col)
	draw_rect(Rect2(c + Vector2(-2, -2), Vector2(5, 5)), Color(0.05, 0.05, 0.1))


func _minimap(r: Rect2, show_boss: bool) -> void:
	_panel(r, 0.75)
	var w: OfficeWorld = office.world
	var sx := (r.size.x - 10) / 40.0
	var sz := (r.size.y - 10) / 25.0
	var to_map := func(x: float, z: float) -> Vector2:
		return r.position + Vector2(5 + (x + 18.5) * sx, 5 + (z + 12.5) * sz)
	for seg in w.walls_2d:
		draw_line(to_map.call(seg[0].x, seg[0].y), to_map.call(seg[1].x, seg[1].y), Color(0.6, 0.7, 0.9), 1.0)
	var pp: Vector3 = office.player.global_position
	draw_rect(Rect2(to_map.call(pp.x, pp.z) - Vector2(2, 2), Vector2(4, 4)), Color(0.4, 1, 0.4))
	if show_boss and office.boss and office.boss.visible:
		var bp: Vector3 = office.boss.global_position
		if int(_blink * 4) % 2 == 0:
			draw_rect(Rect2(to_map.call(bp.x, bp.z) - Vector2(3, 3), Vector2(6, 6)), Color(1, 0.25, 0.2))
	_text(r.position + Vector2(5, r.size.y - 4), "PAGER: K" if show_boss else "MAP", Color(0.5, 1, 0.6), 11, "ui")
