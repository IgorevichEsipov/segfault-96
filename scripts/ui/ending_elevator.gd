class_name EndingElevator
extends Control
## Friday 5:00 — box your desk, ride the elevator, learn what kind of week you had.
## Four finales (player never saw a menu for these): nest_egg | ceo | best | bad.

signal finished

var kind := "bad"            # nest_egg | ceo | best | bad
var phase := "desk"          # desk | walk | elevator | ride | open | hold
var t := 0.0
var floor_n := 4
var target_floor := 1
var shake := 0.0
var box_fill := 0.0
var watch_flash := 0.0
var caption := ""
var _done := false
var skippable := true


func _ready() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if kind == "":
		kind = Ending.kind()
	match kind:
		"ceo", "best":
			target_floor = 12 if kind == "best" else 9
		_:
			target_floor = 1
	Audio.set_music_mode("off")
	Audio.sfx("hum", -8.0, 0.85)
	caption = _line_for("desk")
	if Game.args.has("shot") or Game.args.has("autotest"):
		# smoke / screenshot: jump to the payoff beat
		phase = "open"
		t = 0.0
		floor_n = target_floor
		box_fill = 1.0
		caption = _line_for("open")
		if kind in ["nest_egg", "best"]:
			watch_flash = 1.6


func _process(delta: float) -> void:
	t += delta
	shake = maxf(0.0, shake - delta * 2.5)
	watch_flash = maxf(0.0, watch_flash - delta)
	match phase:
		"desk":
			box_fill = clampf(t / 2.4, 0.0, 1.0)
			if t > 0.35 and int(t * 3.0) != int((t - delta) * 3.0):
				Audio.sfx("click", -14.0, 0.7)
				shake = 0.35
			if t > 3.0:
				_go("walk", _line_for("walk"))
		"walk":
			if t > 2.2:
				_go("elevator", _line_for("elevator"))
				Audio.sfx("ding", -4.0)
		"elevator":
			if t > 1.4:
				_go("ride", _line_for("ride"))
				Audio.sfx("hum", -2.0, 0.55)
		"ride":
			var span := absf(float(target_floor - 4))
			var step := 0.55
			var progressed := int(t / step)
			if kind in ["ceo", "best"]:
				floor_n = mini(4 + progressed, target_floor)
			else:
				floor_n = maxi(4 - progressed, target_floor)
			if t > span * step + 0.4:
				_go("open", _line_for("open"))
				Audio.sfx("ding")
				if kind in ["nest_egg", "best"]:
					watch_flash = 1.6
					Audio.sfx("success", -6.0)
		"open":
			if t > 2.4 and not _done:
				_go("hold", caption)
		"hold":
			if t > 1.6 and not _done:
				_done = true
				finished.emit()
	queue_redraw()


func _go(p: String, line: String) -> void:
	phase = p
	t = 0.0
	caption = line


func _line_for(p: String) -> String:
	match kind:
		"best":
			match p:
				"desk": return "You pack the box. Then you unpack the Rolex. Then you leave the box."
				"walk": return "Lobby? Boardroom? The elevator is still deciding."
				"elevator": return "Both buttons light up. Of course they do."
				"ride": return "Up. Down. Up. Wealth and power share a shaft."
				"open": return "Top floor AND a Swiss movement."
		"nest_egg":
			match p:
				"desk": return "Banker's box. Mug. Stress ball. Something heavy and gold under the socks."
				"walk": return "Facilities left empty boxes by the elevators. Yours is full."
				"elevator": return "You press Lobby. The watch catches the fluorescent light."
				"ride": return "Going down. Audit never looked under the cuff."
				"open": return "You leave with your stuff... and a Rolex."
		"ceo":
			match p:
				"desk": return "You don't pack. You straighten your badge. Level B is quiet behind you."
				"walk": return "The elevator doesn't go to Lobby today."
				"elevator": return "You press a floor that isn't on the panel. It lights anyway."
				"ride": return "Going up. The muzak learns a new key."
				"open": return "Welcome to the top floor, boss."
		_:
			match p:
				"desk": return "Banker's box. Mug. One sad plant. Badge on top."
				"walk": return "The carpet remembers every Friday that ended like this."
				"elevator": return "Lobby. Same button everyone presses on the way out."
				"ride": return "Going down. No Rolex. No promotion. Just 5:00."
				"open": return "The email was right. Act normal. Then leave."
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if not skippable or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel") \
			or event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		if not _done:
			_done = true
			phase = "hold"
			t = 2.0
			finished.emit()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 3.0
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.03))
	var f := WinTheme.font("ui_bold")
	var mono := WinTheme.font("mono")
	_c(f, "FRIDAY  -  5:00 PM", Vector2(320, 22), 14, Color(0.65, 0.68, 0.75))

	if phase in ["desk", "walk"]:
		_draw_desk(off, f, mono)
	else:
		_draw_elevator(off, f, mono)

	var a := clampf(t / 0.5, 0.0, 1.0) if phase != "hold" else 1.0
	_c(mono, Ending.title(kind), Vector2(320, 418), 12, Color(_accent(), a))
	_c(f, caption, Vector2(320, 442), 12, Color(0.82, 0.84, 0.9, a))
	if skippable and phase != "hold":
		_l(mono, "[Esc] skip", Vector2(560, 470), 11, Color(0.35, 0.35, 0.4))


func _accent() -> Color:
	match kind:
		"best": return Color8(255, 210, 90)
		"nest_egg": return Color8(180, 220, 140)
		"ceo": return Color8(255, 160, 80)
		_: return Color8(160, 150, 150)


func _draw_desk(off: Vector2, f: Font, mono: Font) -> void:
	# desk surface
	draw_rect(Rect2(Vector2(80, 200) + off, Vector2(480, 160)), Color8(90, 70, 50))
	draw_rect(Rect2(90, 210, 460, 12), Color8(70, 54, 40))
	# CRT
	draw_rect(Rect2(Vector2(120, 120) + off * 0.5, Vector2(140, 100)), Color8(40, 42, 48))
	draw_rect(Rect2(132, 132, 116, 72), Color8(20, 40, 30))
	_c(mono, "C:\\>_", Vector2(190, 175), 12, Color8(80, 200, 100))
	# banker's box
	var bx := Rect2(Vector2(340, 230) + off, Vector2(120, 90))
	draw_rect(bx, Color8(196, 170, 120))
	draw_rect(Rect2(bx.position + Vector2(8, 8), Vector2(104, 20)), Color8(170, 145, 100))
	_c(f, "PERSONAL", bx.get_center() + Vector2(0, 8), 11, Color8(80, 60, 40))
	# fill items rising into box
	if kind != "ceo":
		var fill_h := 50.0 * box_fill
		draw_rect(Rect2(bx.position + Vector2(14, 70 - fill_h), Vector2(92, fill_h)), Color8(120, 100, 80))
		if box_fill > 0.35:
			_l(mono, "mug", bx.position + Vector2(20, 40), 10, Color8(60, 50, 40))
		if box_fill > 0.7 and kind == "bad":
			_l(mono, "badge", bx.position + Vector2(55, 55), 10, Color8(60, 50, 40))
	else:
		_c(f, "(no box)", Vector2(400, 280), 12, Color(0.55, 0.55, 0.6))
		_c(mono, "badge polished", Vector2(400, 300), 11, Color8(200, 180, 100))
	# Rolex tell
	if kind in ["nest_egg", "best"] and (box_fill > 0.55 or watch_flash > 0.0):
		_draw_rolex(Vector2(400, 200) + off * 0.3, f)
	if phase == "walk":
		var walk_a := clampf(t / 2.0, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, walk_a * 0.85))
		_c(f, "→  elevator", Vector2(320, 240), 22, Color(1, 1, 1, walk_a))


func _draw_rolex(p: Vector2, f: Font) -> void:
	draw_circle(p, 18.0, Color8(40, 36, 30))
	draw_circle(p, 14.0, Color8(220, 190, 90))
	draw_circle(p, 11.0, Color8(30, 35, 40))
	draw_line(p, p + Vector2(0, -8), Color8(230, 220, 180), 2.0)
	draw_line(p, p + Vector2(6, 2), Color8(230, 220, 180), 2.0)
	var flash := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.01)
	_c(f, "ROLEX", p + Vector2(0, 36), 11, Color(1.0, 0.85, 0.4, flash))


func _draw_elevator(off: Vector2, f: Font, mono: Font) -> void:
	var open_frac := 0.0
	if phase == "open" or phase == "hold":
		open_frac = clampf(t / 1.0, 0.0, 1.0) if phase == "open" else 1.0
	elif phase == "elevator":
		open_frac = 1.0 - clampf(t / 1.0, 0.0, 1.0)
	var gap := 270.0 * open_frac
	# shaft / beyond doors
	var beyond: Color
	match kind:
		"best": beyond = Color8(40, 35, 20)
		"ceo": beyond = Color8(35, 30, 45)
		"nest_egg": beyond = Color8(25, 40, 30)
		_: beyond = Color8(18, 18, 22)
	draw_rect(Rect2(100, 90, 440, 330), beyond if open_frac > 0.05 else Color(0.1, 0.1, 0.12))
	if open_frac > 0.4:
		_draw_beyond(f, mono, open_frac)
	draw_rect(Rect2(Vector2(100, 90) + off, Vector2(220 - gap / 2, 330)), Color8(120, 124, 132))
	draw_rect(Rect2(Vector2(320 + gap / 2, 90) + off, Vector2(220 - gap / 2, 330)), Color8(112, 116, 124))
	draw_rect(Rect2(Vector2(318, 90), Vector2(4, 330)), Color(0, 0, 0, 1.0 - open_frac))
	# floor indicator
	var ind := Rect2(285, 34, 70, 40)
	draw_rect(ind, Color8(30, 10, 10))
	var fl_label := str(floor_n)
	if kind == "best" and phase in ["open", "hold"]:
		fl_label = "TOP"
	elif kind == "ceo" and floor_n >= target_floor:
		fl_label = "EXEC"
	_c(mono, fl_label, ind.get_center() + Vector2(0, 11), 22 if fl_label.length() <= 2 else 14, Color8(255, 120, 60))
	# direction
	var up := kind in ["ceo", "best"]
	var arrow_col := Color8(80, 255, 120) if up else Color8(255, 140, 80)
	if phase in ["ride", "open", "hold", "elevator"]:
		_c(f, "UP" if up else "DOWN", Vector2(370, 58), 11, arrow_col)
	# Rolex on wrist during ride/open for money endings
	if kind in ["nest_egg", "best"] and phase in ["ride", "open", "hold"]:
		_draw_rolex(Vector2(520, 380) + off * 0.2, f)
	if phase == "open" and open_frac > 0.6:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, clampf((t - 0.5) / 0.8, 0, 0.35)))


func _draw_beyond(f: Font, mono: Font, a: float) -> void:
	match kind:
		"best":
			_c(f, "BOARDROOM / LOBBY", Vector2(320, 200), 16, Color(1, 0.9, 0.5, a))
			_c(mono, "wealth  +  power", Vector2(320, 230), 12, Color(0.9, 0.85, 0.6, a))
			_draw_rolex(Vector2(320, 280), f)
		"ceo":
			_c(f, "EXECUTIVE FLOOR", Vector2(320, 210), 18, Color(1, 0.85, 0.55, a))
			_c(mono, "corner office - reserved", Vector2(320, 245), 12, Color(0.8, 0.75, 0.7, a))
			draw_rect(Rect2(250, 270, 140, 80), Color(0.24, 0.2, 0.16, 0.8 * a))
			_c(f, "CEO", Vector2(320, 320), 22, Color(1, 0.8, 0.4, a))
		"nest_egg":
			_c(f, "PARKING GARAGE", Vector2(320, 210), 16, Color(0.7, 0.9, 0.7, a))
			_c(mono, "your stuff  -  your watch", Vector2(320, 245), 12, Color(0.65, 0.8, 0.65, a))
		_:
			_c(f, "LOBBY", Vector2(320, 210), 18, Color(0.7, 0.7, 0.75, a))
			_c(mono, "Facilities will recycle the box.", Vector2(320, 245), 11, Color(0.55, 0.55, 0.6, a))


func _c(font: Font, s: String, center: Vector2, fs: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, center - Vector2(w / 2.0, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _l(font: Font, s: String, p: Vector2, fs: int, col: Color) -> void:
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
