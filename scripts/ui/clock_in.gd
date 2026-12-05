class_name ClockIn
extends Control
## The start of every workday: the lobby time clock ticks toward 9:00:00 and YOU punch the card
## (E / Cross). Last three seconds = PERFECT (+XP). After nine = LATE (the boss starts the day less
## patient). Then a slow elevator ride to the 4th floor... *DING*. Esc skips (counts as on time).

signal finished

var day := 1
var phase := "lobby"         # lobby | clock | punched | elevator | open
var t := 0.0
var secs := 50.0             # seconds past 8:59:00 on the time clock
var tick_t := 0.0
var result := ""             # early | perfect | late
var stamp := ""
var floor_n := 1
var shake := 0.0
var line := ""
var _done := false

const TICK := 0.42           # real seconds per clock second: the last stretch feels long
const DREAD := ["Somewhere above you, Mr. Kowalski is already awake.",
	"The elevator smells like burnt coffee and somebody else's deadline.",
	"Floor 4. Same floor. Same carpet. Same bug, probably.",
	"You can hear the fluorescent lights deciding whether to work today.",
	"Mr. Kowalski's car is already in the lot. It's always already in the lot.",
	"The muzak in here is a smooth jazz cover of your own anxiety."]


func _ready() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Audio.set_music_mode("off")
	Audio.sfx("hum", -6.0, 0.9)
	line = DREAD[randi() % DREAD.size()]


func clock_text() -> String:
	var s := int(secs)
	var h := 8 if s < 60 else 9
	var m := 59 if s < 60 else (s - 60) / 60
	var ss := s % 60
	return "%d:%02d:%02d AM" % [h, m, ss]


func _process(delta: float) -> void:
	t += delta
	shake = maxf(0.0, shake - delta * 3.0)
	match phase:
		"lobby":
			if t > 1.8:
				phase = "clock"
				t = 0.0
		"clock":
			tick_t += delta
			if tick_t >= TICK:
				tick_t -= TICK
				secs += 1.0
				var near := clampf((secs - 50.0) / 10.0, 0.0, 1.0)
				Audio.sfx("key", -16.0 + 10.0 * near, 0.8 + 0.3 * near)
				shake = maxf(shake, 0.15 + 0.4 * near * near)
				if secs >= 68.0:       # 9:00:08 and you still haven't punched: it does it for you
					_punch()
				elif Game.args.has("autopunch") and secs >= float(Game.args.autopunch):   # screenshots / tests
					_punch()
		"punched":
			if t > 1.9:
				phase = "elevator"
				t = 0.0
				Audio.sfx("hum", -2.0, 0.6)
		"elevator":
			var f := 1 + int(t / 0.9)
			if f != floor_n and f <= 4:
				floor_n = f
				Audio.sfx("blip", -10.0, 0.7 + 0.1 * f)
			if t > 4.0:
				phase = "open"
				t = 0.0
				Audio.sfx("ding")
		"open":
			if t > 1.2 and not _done:
				_done = true
				finished.emit()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if result == "":
			result = "early"
		phase = "open"
		t = 1.0
		get_viewport().set_input_as_handled()
		return
	if phase == "clock" and (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")
			or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		_punch()
		get_viewport().set_input_as_handled()


func _punch() -> void:
	if phase != "clock":
		return
	phase = "punched"
	t = 0.0
	stamp = clock_text()
	if secs < 57.0:
		result = "early"
	elif secs < 60.0:
		result = "perfect"
	else:
		result = "late"
	Audio.sfx("chair", 2.0, 0.55)       # KA-CHUNK
	Audio.sfx("click", 0.0, 0.6)
	if result == "late":
		Audio.sfx("suspicion", -4.0)
	shake = 1.0


# ------------------------------------------------------------------ drawing
func _draw() -> void:
	var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 4.0
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.03))
	var f := WinTheme.font("ui_bold")
	var mono := WinTheme.font("mono")
	if phase in ["lobby", "clock", "punched"]:
		var a := clampf(t / 1.2, 0.0, 1.0) if phase == "lobby" else 1.0
		_c(f, "MERIDIAN BUSINESS SYSTEMS  -  LOBBY", Vector2(320, 46), 22, Color(0.7, 0.72, 0.8, a))
		_c(f, Game.day_name(day).to_upper(), Vector2(320, 74), 11, Color(0.55, 0.6, 0.7, a))
		if phase == "lobby":
			return
		# the time clock
		var box := Rect2(Vector2(200, 100) + off, Vector2(240, 130))
		draw_rect(box, Color8(196, 186, 160))
		draw_rect(box.grow(-6), Color8(150, 142, 120))
		var lcd := Rect2(box.position + Vector2(22, 22), Vector2(196, 50))
		draw_rect(lcd, Color8(20, 30, 20))
		var late := secs >= 60.0
		var lc := Color8(255, 80, 60) if late else Color8(120, 255, 140)
		_c(mono, clock_text(), lcd.get_center() + Vector2(0, 11), 22, lc)
		_c(f, "TIME-O-MATIC 2000", box.position + Vector2(120, 98), 11, Color8(60, 56, 46))
		draw_rect(Rect2(box.position + Vector2(86, 108), Vector2(68, 10)), Color8(30, 28, 24))     # card slot
		# the punch card
		var card := Rect2(Vector2(232, 250) + off * 0.5, Vector2(176, 150))
		draw_rect(card, Color8(238, 228, 196))
		for i in 7:
			draw_rect(Rect2(card.position + Vector2(8, 34 + i * 15), Vector2(160, 1)), Color8(200, 180, 150))
		_l(f, "EMPLOYEE TIME CARD", card.position + Vector2(10, 18), 11, Color8(120, 40, 30))
		_l(mono, "NAME: " + Hero.hero_name().to_upper(), card.position + Vector2(10, 46), 11, Color8(30, 30, 40))
		_l(mono, "DEPT: SOFTWARE", card.position + Vector2(10, 61), 11, Color8(30, 30, 40))
		_l(mono, "MODE: " + str(Hero.difficulty().name).to_upper(), card.position + Vector2(10, 76), 11, Color8(30, 30, 40))
		_l(mono, "IN:", card.position + Vector2(10, 106), 11, Color8(30, 30, 40))
		if stamp != "":
			var sc := Color8(200, 20, 20) if result == "late" else Color8(30, 40, 160)
			_l(mono, stamp, card.position + Vector2(44, 106), 11, sc)
		if phase == "clock":
			if int(t * 2.5) % 2 == 0:
				_c(f, "%s  PUNCH IN" % Controls.prompt("interact"), Vector2(320, 432), 22, Color8(255, 220, 90))
			_c(mono, "be on time. he checks.", Vector2(320, 456), 11, Color(0.5, 0.5, 0.55))
		else:
			var msg: String = {"early": "EARLY BIRD", "perfect": "PERFECT TIMING!  +10 XP", "late": "LATE."}.get(result, "")
			var mc := Color8(255, 80, 60) if result == "late" else (Color8(120, 255, 140) if result == "perfect" else Color8(200, 200, 220))
			_c(f, msg, Vector2(320, 440), 22, mc)
			if result == "late":
				_c(mono, "Somebody upstairs saw that.", Vector2(320, 462), 11, Color(0.8, 0.5, 0.45))
	else:
		# the elevator: doors, floor counter, dread
		var open_frac := clampf(t / 1.0, 0.0, 1.0) if phase == "open" else 0.0
		var gap := 270.0 * open_frac
		draw_rect(Rect2(100, 90, 440, 330), Color(1, 0.98, 0.9) if phase == "open" else Color(0.1, 0.1, 0.12))
		draw_rect(Rect2(Vector2(100, 90) + off, Vector2(220 - gap / 2, 330)), Color8(120, 124, 132))
		draw_rect(Rect2(Vector2(320 + gap / 2, 90) + off, Vector2(220 - gap / 2, 330)), Color8(112, 116, 124))
		draw_rect(Rect2(Vector2(318, 90), Vector2(4, 330)), Color(0, 0, 0, 1.0 - open_frac))
		var ind := Rect2(285, 34, 70, 40)
		draw_rect(ind, Color8(30, 10, 10))
		_c(mono, str(floor_n) if phase != "open" else "4", ind.get_center() + Vector2(0, 11), 33, Color8(255, 120, 60))
		if phase == "elevator":
			var a := clampf(t / 1.0, 0.0, 1.0)
			_c(f, line, Vector2(320, 450), 11, Color(0.75, 0.75, 0.8, a))
		else:
			_c(f, "*DING*", Vector2(320, 450), 22, Color(1, 0.9, 0.5))
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, clampf((t - 0.6) / 0.6, 0, 1)))
	if phase != "open":
		_l(mono, "[Esc] skip", Vector2(560, 470), 11, Color(0.35, 0.35, 0.4))


func _c(font: Font, s: String, center: Vector2, fs: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, center - Vector2(w / 2.0, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _l(font: Font, s: String, p: Vector2, fs: int, col: Color) -> void:
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
