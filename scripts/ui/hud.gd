class_name HUD
extends Control
## Lean in-office HUD: clock, one objective, situational meters, compact inventory.
## Drawn in PANES 96 beige chrome so it matches the CRT desktop instead of a survival HUD.

var office: Node
var popups: Array = []
var toast_text := ""
var toast_t := 0.0
var toast_col := Color.WHITE
var _blink := 0.0
var card_t := 0.0
var card_title := ""
var card_sub := ""
var _redraw_accum := 0.0
var _last_sig := ""

const FACE := Color8(192, 192, 192)
const NAVY := Color8(0, 0, 128)
const TIP := Color8(255, 255, 225)

const EFFECT_INFO := {
	"nicotine": ["FOCUS", Color(0.55, 0.35, 0.1)],
	"coffee": ["COFFEE", Color(0.45, 0.28, 0.12)],
	"jitters": ["JITTERS", Color(0.7, 0.2, 0.15)],
	"headphones": ["QUIET", Color(0.25, 0.25, 0.55)],
	"pager": ["PAGER", Color(0.1, 0.45, 0.2)],
	"intel": ["INTEL", Color(0.15, 0.35, 0.55)],
	"meeting": ["MEETING", Color(0.15, 0.4, 0.5)],
	"focus": ["DEEP FOCUS", Color(0.15, 0.35, 0.7)],
	"blackout": ["BLACKOUT", Color(0.3, 0.3, 0.5)],
	"satisfied": ["SATISFIED", Color(0.1, 0.55, 0.2)],
	"withdrawal": ["WITHDRAWAL", Color(0.75, 0.1, 0.1)],
	"event": ["EVENT", Color(0.6, 0.4, 0.0)],
}


## Full-screen "MONDAY  9:00 AM" card at the start of each workday.
func day_card(title: String, sub: String, secs := 3.2) -> void:
	card_title = title
	card_sub = sub
	card_t = secs


func _ready() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func popup(text: String, col := Color.WHITE) -> void:
	popups.append({"text": text, "t": 2.0, "col": col})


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
	# Avoid redrawing beige chrome at 60 Hz when nothing changed (big win on weak CPUs).
	_redraw_accum += delta
	var live: bool = toast_t > 0.0 or card_t > 0.0 or popups.size() > 0
	if office != null and office.get("boss") != null and office.boss.detection > 0.02:
		live = true
	var sig := _state_sig()
	if live or sig != _last_sig or _redraw_accum >= (0.2 if Game.quality() == 0 else 0.1):
		_last_sig = sig
		_redraw_accum = 0.0
		queue_redraw()


func _state_sig() -> String:
	if office == null:
		return ""
	var det := 0
	if office.get("boss") != null:
		det = int(office.boss.detection * 20.0)
	var mins := int(office.time_left) if office.get("time_left") != null else 0
	return "%s|%d|%d|%s|%d" % [str(office.state), mins, det, office.objective() if office.has_method("objective") else "",
		int(_blink * 3.0) % 2]


func _chrome(r: Rect2, title := "", title_w := 0.0) -> void:
	# Raised beige panel (same language as WinTheme windows).
	draw_rect(r, FACE)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color8(255, 255, 255))
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), Color8(255, 255, 255))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), Color8(0, 0, 0))
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), Color8(0, 0, 0))
	draw_rect(Rect2(r.position + Vector2(1, r.size.y - 2), Vector2(r.size.x - 2, 1)), Color8(128, 128, 128))
	draw_rect(Rect2(r.position + Vector2(r.size.x - 2, 1), Vector2(1, r.size.y - 2)), Color8(128, 128, 128))
	if title != "":
		var tw := title_w if title_w > 0.0 else r.size.x - 4.0
		draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(tw, 14)), NAVY)
		_text(r.position + Vector2(6, 13), title, Color.WHITE, 11, "ui_bold")


func _text(p: Vector2, t: String, col := Color.WHITE, size_px := 11, kind := "ui_bold") -> void:
	var f := WinTheme.font(kind)
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)


func _bar(p: Vector2, w: float, frac: float, col: Color, label: String, cap := 1.0) -> void:
	_text(p, label, Color8(0, 0, 0), 11, "ui")
	var r := Rect2(p + Vector2(52, -8), Vector2(w, 8))
	draw_rect(r, Color8(0, 0, 0))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2((w - 2) * cap, 6)), Color8(64, 64, 64))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2((w - 2) * clampf(frac, 0, 1), 6)), col)


func _draw() -> void:
	if office == null:
		return
	if office.state == "crt" or office.state == "over":
		_draw_crt_overlay()
		return
	var p: Player = office.player
	# --- Clock: the workday time is the number you read. "4h 48m left" is the deadline.
	_chrome(Rect2(8, 8, 156, 56), Game.day_short(office.level_index), 152)
	var mins_left := 0
	if office.time_total > 0.0:
		mins_left = int(round(office.time_left / office.time_total * float(Game.WORKDAY_LENGTH_MIN)))
	var urgent: bool = mins_left < 30
	var tcol := Color8(0, 0, 80) if not urgent else (Color8(180, 0, 0) if int(_blink * 3) % 2 == 0 else Color8(140, 80, 0))
	_text(Vector2(14, 38), office.clock_text(), tcol, 16)
	var left := "%dh %02dm left" % [mins_left / 60, mins_left % 60] if mins_left >= 60 else "%d min left" % mins_left
	_text(Vector2(14, 54), left, Color8(64, 64, 64) if not urgent else tcol, 11, "ui")

	# --- Objective + bugs (top-right). Objective wraps instead of clipping mid-word.
	var talking: bool = office.state == "dialog"
	var obj: String = office.objective() if office.has_method("objective") else ""
	var lines := _wrap(obj, 250.0)
	var streak_on: bool = (not talking) and Run.streak() >= 2
	var body_lines := (1 if talking else lines.size()) + (1 if streak_on else 0)
	var panel_h := 22.0 + body_lines * 14.0 + (18.0 if office.tier != "Calm" else 4.0)
	panel_h = maxf(panel_h, 48.0)
	# Keep the title short so it never clips out of the navy bar.
	var head := "TODAY  %d/%d" % [office.bugs_fixed, office.bugs_total]
	_chrome(Rect2(360, 8, 272, panel_h), head, 268)
	var oy := 32.0
	if not talking:
		for line in lines:
			_text(Vector2(366, oy), line, Color8(0, 100, 0) if office.build_green else Color8(0, 0, 80), 11, "ui")
			oy += 14.0
		if streak_on:
			_text(Vector2(366, oy), "Streak x%d" % Run.streak(), Color8(140, 80, 0), 11, "ui")
			oy += 14.0
	else:
		_text(Vector2(366, 34), "Talking...", Color8(64, 64, 64), 11, "ui")
		oy = 48.0
	if office.tier != "Calm":
		_patience(Vector2(366, oy + 4.0))

	# --- Stamina only when it matters (skip during talk so the dialog owns the floor)
	var show_stam: bool = not talking and (p.stamina < 95.0 or p.is_running or p.exhausted)
	var show_lungs: bool = not talking and (p.lungs < 70.0 or bool(office.nicotine_active()))
	if show_stam or show_lungs:
		var h := 22.0 + (14.0 if show_stam else 0.0) + (14.0 if show_lungs else 0.0)
		_chrome(Rect2(8, 62, 168, h))
		var y := 76.0
		if show_stam:
			_bar(Vector2(14, y), 100, p.stamina / 100.0,
				Color8(0, 160, 40) if not p.exhausted else Color8(200, 120, 0),
				"STAMINA", p.max_stamina() / 100.0)
			y += 14
		if show_lungs:
			_bar(Vector2(14, y), 100, p.lungs / 100.0, Color8(180, 60, 80), "LUNGS")

	if not talking:
		# --- Active buffs as small chips
		var chips: Array = []
		for k in office.effects:
			if EFFECT_INFO.has(k):
				chips.append(k)
		if chips.size() > 0:
			var x := 8.0
			var y := 430.0
			for k in chips:
				var info: Array = EFFECT_INFO[k]
				var label: String = str(info[0]) if k == "withdrawal" else "%s %ds" % [info[0], int(ceil(office.effects[k]))]
				if k == "event" and office.get("day_events"):
					label = "%s %ds" % [office.day_events.current_name().to_upper(), int(ceil(office.effects[k]))]
				var tw := WinTheme.font("ui").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10
				draw_rect(Rect2(x, y, tw, 16), FACE)
				draw_rect(Rect2(x, y, tw, 16), Color8(0, 0, 0), false)
				draw_rect(Rect2(x + 1, y + 1, 3, 14), info[1])
				_text(Vector2(x + 7, y + 12), label, Color8(0, 0, 0), 11, "ui")
				x += tw + 4
				if x > 300:
					x = 8
					y -= 18

		# --- Inventory: only what you have
		var bits: Array = []
		if int(office.items.duck) > 0:
			bits.append("Duck %d" % int(office.items.duck))
		if int(office.items.floppy) > 0:
			bits.append("Floppy %d" % int(office.items.floppy))
		if int(Game.save.books) > 0:
			bits.append("Books %d" % int(Game.save.books))
		if int(office.items.coffee) > 0:
			bits.append("Mug %d" % int(office.items.coffee))
		if int(office.items.cigarettes) > 0:
			bits.append("Cigs %d" % int(office.items.cigarettes))
		if int(Game.save.sp) > 0:
			bits.append("Skill pts!")
		if bits.size() > 0:
			var inv := "   ".join(bits)
			var iw := WinTheme.font("ui").get_string_size(inv, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 16
			_chrome(Rect2(8, 454, mini(iw, 400), 18))
			_text(Vector2(14, 467), inv, Color8(0, 0, 0), 11, "ui")

		# --- Interact prompt
		if not office.focus_interact.is_empty():
			var t := "%s  %s" % [Controls.prompt("interact"), office.focus_interact.label]
			var tw2 := WinTheme.font("ui_bold").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			_chrome(Rect2(320 - tw2 / 2 - 10, 400, tw2 + 20, 22))
			_text(Vector2(320 - tw2 / 2, 415), t, Color8(0, 0, 80))
		elif p.is_hidden():
			var t2 := "Hidden. %s to leave" % Controls.prompt("interact")
			_chrome(Rect2(230, 400, 180, 22))
			_text(Vector2(242, 415), t2, Color8(0, 80, 0))

		_dev_panel(Vector2(472, 408))

	# --- Boss detection
	var b: Boss = office.boss
	if b and b.detection > 0.01:
		# fits in the gap between the clock panel (ends ~x164) and the TODAY panel (starts x360)
		var w := 136.0
		var cx := 174.0 + 28.0
		_chrome(Rect2(cx - 28, 8, w + 40, 24))
		_eye(Vector2(cx - 12, 20), b.detection)
		draw_rect(Rect2(cx, 14, w, 10), Color8(0, 0, 0))
		var dc := Color(1, 0.9, 0.3).lerp(Color(1, 0.2, 0.15), clampf(b.detection, 0, 1))
		draw_rect(Rect2(cx + 1, 15, (w - 2) * clampf(b.detection, 0, 1), 8), dc)

	# --- Minimap
	if not talking and (office.effects.has("pager") or office.effects.has("intel") or Input.is_action_pressed("map")):
		_minimap(Rect2(472, 72, 160, 124), office.effects.has("pager") or office.effects.has("intel"))
	_draw_common()


const TIER_COL := {"Calm": Color8(0, 128, 0), "Irritated": Color8(160, 100, 0),
	"Furious": Color8(180, 50, 0), "Final Warning": Color8(180, 0, 0)}


func _patience(p: Vector2) -> void:
	var pt: float = office.patience
	var tr: String = office.tier
	var col: Color = TIER_COL.get(tr, Color.BLACK)
	if tr == "Final Warning" and int(_blink * 4) % 2 == 0:
		col = Color8(200, 80, 80)
	_text(p, tr.to_upper(), col, 11, "ui")
	var r := Rect2(p + Vector2(100, -8), Vector2(70, 8))
	draw_rect(r, Color8(0, 0, 0))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(68 * pt / 100.0, 6)), col)


## Who you are: your ability (key + charges left) and your vice's craving meter.
func _dev_panel(p: Vector2) -> void:
	var kit: HeroKit = office.kit if office.get("kit") else null
	if kit == null:
		return
	var has_vice: bool = not kit.vice.is_empty()
	_chrome(Rect2(p, Vector2(160, 54 if has_vice else 36)), Hero.hero_name().to_upper(), 156)
	var ab := "%s %s x%d" % [Controls.prompt("ability"), kit.ability_name(), kit.charges]
	_text(p + Vector2(6, 28), ab, Color8(0, 0, 80) if kit.charges > 0 else Color8(128, 128, 128), 11, "ui")
	if not has_vice:
		return
	var col := Color8(0, 140, 40)
	if kit.in_withdrawal():
		col = Color8(200, 30, 20) if int(_blink * 3) % 2 == 0 else Color8(140, 20, 10)
	elif kit.craving >= 75.0:
		col = Color8(200, 120, 0)
	var vn := str(kit.vice.name).to_upper()
	_text(p + Vector2(6, 46), vn.left(8), Color8(0, 0, 0), 11, "ui")
	var r := Rect2(p + Vector2(62, 38), Vector2(90, 8))
	draw_rect(r, Color8(0, 0, 0))
	var frac := 0.0 if kit.satisfied() else kit.craving / 100.0
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(88 * frac, 6)), col)


func _draw_crt_overlay() -> void:
	var b: Boss = office.boss
	if b and b.visible and office.state == "crt":
		var d: float = b.global_position.distance_to(office.player.global_position)
		if d < 7.0:
			var a := 0.5 + 0.5 * sin(_blink * 10.0)
			_chrome(Rect2(420, 4, 216, 22))
			_text(Vector2(428, 18), "! Footsteps behind you !", Color(0.7 + a * 0.3, 0.15, 0.1))
	if office.state == "crt" and office.tier != "Calm":
		_chrome(Rect2(440, 416, 192, 36), "BOSS", 188)
		_patience(Vector2(448, 440))
	# at the PC the panel only shows when it matters (it would cover the ticket text otherwise)
	var kit: HeroKit = office.kit if office.get("kit") else null
	if office.state == "crt" and kit and (kit.craving >= 75.0 or kit.in_withdrawal() or office.effects.has("focus")):
		_dev_panel(Vector2(472, 360))
	_draw_common()


func _modal_open() -> bool:
	# Floating HUD popups must not cover dialog choices or CRT message boxes.
	if office == null:
		return false
	if office.state == "dialog":
		return true
	if office.state == "crt" and office.desktop:
		if office.desktop.has_method("has_modal") and office.desktop.has_modal():
			return true
		if office.desktop.has_method("is_busy") and office.desktop.is_busy():
			return true
	return false


func _draw_common() -> void:
	# Park center popups while a modal owns the screen (they still expire on the timer).
	if not _modal_open():
		var y := 240.0
		for p in popups:
			var a := clampf(p.t, 0.0, 1.0)
			var t: String = p.text
			var tw := WinTheme.font("ui_bold").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			var r := Rect2(320 - tw / 2 - 10, y - (2.0 - p.t) * 16 - 14, tw + 20, 22)
			draw_rect(r, Color(FACE.r, FACE.g, FACE.b, a))
			draw_rect(r, Color(0, 0, 0, a), false)
			_text(Vector2(320 - tw / 2, y - (2.0 - p.t) * 16), t, Color(p.col.r, p.col.g, p.col.b, a), 18)
			y += 24
	if toast_t > 0.0 and not _modal_open():
		var f := WinTheme.font("ui")
		var lines := toast_text.split("\n")
		var w := 0.0
		for l in lines:
			w = maxf(w, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
		var r := Rect2(320 - w / 2 - 12, 112, w + 24, 24 + lines.size() * 14)
		_chrome(r)
		draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, 12)), TIP)
		_text(r.position + Vector2(6, 12), "Note", Color8(0, 0, 0), 11, "ui")
		for i in lines.size():
			_text(Vector2(r.position.x + 10, r.position.y + 30 + i * 14), lines[i], Color8(0, 0, 0), 11, "ui")
	_draw_card()


func _draw_card() -> void:
	if card_t <= 0.0:
		return
	var a := clampf(card_t / 0.6, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, a * 0.72))
	var panel := Rect2(120, 160, 400, 140)
	draw_rect(panel, FACE)
	draw_rect(panel, Color8(0, 0, 0), false)
	draw_rect(Rect2(panel.position + Vector2(3, 3), Vector2(panel.size.x - 6, 22)), NAVY)
	var f := WinTheme.font("ui_bold")
	draw_string(f, Vector2(132, 179), "MERIDIAN BUSINESS SYSTEMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, a))
	var w := f.get_string_size(card_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	draw_string(f, Vector2(320 - w / 2, 230), card_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color(0, 0, 0.5, a))
	var c := "9:00 AM"
	var cw := f.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(f, Vector2(320 - cw / 2, 258), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0, 0, 0, a))
	var sw := WinTheme.font("ui").get_string_size(card_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(WinTheme.font("ui"), Vector2(320 - sw / 2, 280), card_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 0.2, 0.25, a))


func _eye(c: Vector2, amount: float) -> void:
	var col := Color(0.1, 0.1, 0.15).lerp(Color(0.85, 0.15, 0.1), clampf(amount, 0, 1))
	draw_rect(Rect2(c + Vector2(-9, -2), Vector2(18, 5)), col)
	draw_rect(Rect2(c + Vector2(-6, -4), Vector2(12, 9)), col)
	draw_rect(Rect2(c + Vector2(-2, -2), Vector2(5, 5)), Color8(255, 255, 255))


func _minimap(r: Rect2, show_boss: bool) -> void:
	_chrome(r, "PAGER" if show_boss else "MAP", r.size.x - 4)
	var w: OfficeWorld = office.world
	var sx := (r.size.x - 10) / 40.0
	var sz := (r.size.y - 24) / 25.0
	var to_map := func(x: float, z: float) -> Vector2:
		return r.position + Vector2(5 + (x + 18.5) * sx, 18 + (z + 12.5) * sz)
	for seg in w.walls_2d:
		draw_line(to_map.call(seg[0].x, seg[0].y), to_map.call(seg[1].x, seg[1].y), Color8(80, 80, 120), 1.0)
	var pp: Vector3 = office.player.global_position
	draw_rect(Rect2(to_map.call(pp.x, pp.z) - Vector2(2, 2), Vector2(4, 4)), Color8(0, 160, 40))
	if show_boss and office.boss and office.boss.visible:
		var bp: Vector3 = office.boss.global_position
		if int(_blink * 4) % 2 == 0:
			draw_rect(Rect2(to_map.call(bp.x, bp.z) - Vector2(3, 3), Vector2(6, 6)), Color8(200, 30, 20))


func _wrap(t: String, width: float) -> Array:
	var f := WinTheme.font("ui")
	var out: Array = []
	var cur := ""
	for word in t.split(" "):
		var cand := word if cur == "" else cur + " " + word
		if f.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x > width and cur != "":
			out.append(cur)
			cur = word
		else:
			cur = cand
	if cur != "":
		out.append(cur)
	if out.is_empty():
		out.append("")
	return out.slice(0, 2)
