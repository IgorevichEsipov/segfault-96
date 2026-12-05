class_name PinballApp
extends Control
## SPACE PINBALL '96 — tiny CRT pinball. Retro table art, chiptune bed, chunky SFX.
## Left/Right or A/D / Z/X / mouse buttons = flippers. Down / Space = plunge.

const TABLE := Vector2(280, 370)
const BALL_R := 5.0
const GRAV := 420.0
const FLIP_LEN := 42.0
const FLIP_REST := 0.55
const FLIP_UP := -0.55

var desktop: Desktop
var ball := Vector2(250, 360)
var vel := Vector2.ZERO
var plunging := true
var plunge := 0.0
var score := 0
var balls_left := 3
var combo := 0
var left_on := false
var right_on := false
var left_ang := FLIP_REST
var right_ang := -FLIP_REST
var left_pivot := Vector2(78, 330)
var right_pivot := Vector2(202, 330)
var bumpers: Array = []   # {pos, r, flash}
var music: AudioStreamPlayer
var alive := true
var shake := 0.0
var status: Label
var score_l: Label
var _tick := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bumpers = [
		{"pos": Vector2(90, 120), "r": 14.0, "flash": 0.0, "pts": 100},
		{"pos": Vector2(190, 120), "r": 14.0, "flash": 0.0, "pts": 100},
		{"pos": Vector2(140, 175), "r": 16.0, "flash": 0.0, "pts": 250},
		{"pos": Vector2(70, 230), "r": 11.0, "flash": 0.0, "pts": 50},
		{"pos": Vector2(210, 230), "r": 11.0, "flash": 0.0, "pts": 50},
	]
	score_l = WinTheme.label("SCORE 0", "ui_bold", Color8(255, 255, 100))
	score_l.position = Vector2(8, 4)
	add_child(score_l)
	status = WinTheme.label("BALLS 3   [A/D or click] flip  [Space] plunge", "ui", Color8(200, 220, 255))
	status.position = Vector2(8, 18)
	add_child(status)
	_start_music()
	call_deferred("grab_focus")
	_serve()


func _start_music() -> void:
	music = AudioStreamPlayer.new()
	music.bus = "Walkman"
	var s: AudioStream = load("res://audio/music/pinball_theme.ogg") if ResourceLoader.exists("res://audio/music/pinball_theme.ogg") else null
	if s:
		if s is AudioStreamOggVorbis:
			s = s.duplicate()
			s.loop = true
		music.stream = s
		music.volume_db = -6.0
		add_child(music)
		music.play()
		# Duck the coding walkman while pinball is open
		if Audio.walkman_player and Audio.walkman_player.playing:
			Audio.walkman_player.volume_db = -28.0


func _exit_tree() -> void:
	if music and music.playing:
		music.stop()
	if Audio.walkman_player and Audio.walkman_level > 0.0:
		Audio.walkman_player.volume_db = -2.0


func _serve() -> void:
	plunging = true
	plunge = 0.0
	ball = Vector2(252, 310)
	vel = Vector2.ZERO
	combo = 0
	_refresh_hud()


func _refresh_hud() -> void:
	score_l.text = "SCORE %d" % score
	status.text = ("BALLS %d   GAME OVER — click face to restart" if balls_left <= 0 and not alive else "BALLS %d   [A/D] flippers  [Space] hold+release plunge") % maxi(balls_left, 0)


func _process(delta: float) -> void:
	_tick += delta
	shake = maxf(0.0, shake - delta * 4.0)
	left_ang = move_toward(left_ang, FLIP_UP if left_on else FLIP_REST, delta * 14.0)
	right_ang = move_toward(right_ang, -FLIP_UP if right_on else -FLIP_REST, delta * 14.0)
	for b in bumpers:
		b.flash = maxf(0.0, float(b.flash) - delta * 4.0)
	if not alive:
		queue_redraw()
		return
	if plunging:
		if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_SPACE):
			plunge = minf(1.0, plunge + delta * 1.4)
		elif plunge > 0.05:
			vel = Vector2(0, -520.0 - plunge * 480.0)
			plunging = false
			_sfx("pinball_plunge", "ding", -4.0)
			plunge = 0.0
		ball = Vector2(252, 310 + plunge * 28.0)
		queue_redraw()
		return
	# Integrate
	vel.y += GRAV * delta
	vel *= 0.999
	ball += vel * delta
	_collide_walls()
	_collide_bumpers()
	_collide_flipper(true)
	_collide_flipper(false)
	# Drain
	if ball.y > TABLE.y - 8.0 and ball.x > 70.0 and ball.x < 210.0:
		_drain()
	queue_redraw()


func _drain() -> void:
	balls_left -= 1
	_sfx("pinball_drain", "error", -6.0)
	combo = 0
	shake = 0.6
	if balls_left <= 0:
		alive = false
		_refresh_hud()
		if desktop:
			desktop.msgbox("SPACE PINBALL '96", "GAME OVER\n\nFinal score: %d\n\nPlease return to your assigned tickets." % score, "warn")
	else:
		_serve()
		_refresh_hud()


func _collide_walls() -> void:
	# Playfield bounds with a curved top
	if ball.x < BALL_R + 8.0:
		ball.x = BALL_R + 8.0
		vel.x = absf(vel.x) * 0.85
		_tick_wall()
	if ball.x > TABLE.x - BALL_R - 8.0 and ball.y < 320.0:
		ball.x = TABLE.x - BALL_R - 8.0
		vel.x = -absf(vel.x) * 0.85
		_tick_wall()
	if ball.y < BALL_R + 24.0:
		ball.y = BALL_R + 24.0
		vel.y = absf(vel.y) * 0.85
		_tick_wall()
	# Left / right drain rails (slanted)
	_seg_collide(Vector2(20, 275), Vector2(70, 350), 0.9)
	_seg_collide(Vector2(260, 275), Vector2(210, 350), 0.9)
	# Plunge lane wall
	if ball.x > 240.0 and ball.y < 330.0:
		if ball.x < 244.0:
			ball.x = 244.0
			vel.x = absf(vel.x) * 0.7


func _tick_wall() -> void:
	if vel.length() > 80.0:
		_sfx("pinball_wall", "blip", -14.0, randf_range(0.9, 1.1))


func _seg_collide(a: Vector2, b: Vector2, bounce: float) -> void:
	var ab := b - a
	var t := clampf((ball - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var closest := a + ab * t
	var d := ball - closest
	if d.length() < BALL_R + 2.0 and d.length() > 0.001:
		var n := d.normalized()
		ball = closest + n * (BALL_R + 2.0)
		var vn := vel.dot(n)
		if vn < 0.0:
			vel -= (1.0 + bounce) * vn * n
			_tick_wall()


func _collide_bumpers() -> void:
	for b in bumpers:
		var d: Vector2 = ball - b.pos
		var min_d: float = BALL_R + float(b.r)
		if d.length() < min_d and d.length() > 0.001:
			var n := d.normalized()
			ball = b.pos + n * min_d
			vel = n * maxf(280.0, vel.length() * 0.6 + 200.0)
			b.flash = 1.0
			combo += 1
			var pts: int = int(b.pts) * mini(combo, 5)
			score += pts
			shake = 0.35
			_sfx("pinball_bumper", "success", -10.0, randf_range(0.85, 1.2))
			_refresh_hud()


func _flip_end(left: bool) -> Vector2:
	var piv := left_pivot if left else right_pivot
	var ang := left_ang if left else right_ang
	return piv + Vector2(cos(ang), sin(ang)) * FLIP_LEN


func _collide_flipper(left: bool) -> void:
	var piv := left_pivot if left else right_pivot
	var ang := left_ang if left else right_ang
	var tip := _flip_end(left)
	var ab := tip - piv
	var t := clampf((ball - piv).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var closest := piv + ab * t
	var d := ball - closest
	if d.length() >= BALL_R + 3.0 or d.length() < 0.001:
		return
	var n := d.normalized()
	# Prefer upward normal
	if n.y > 0.0:
		n.y = -absf(n.y)
		n = n.normalized()
	ball = closest + n * (BALL_R + 3.0)
	var on := left_on if left else right_on
	var power := 520.0 if on else 120.0
	var vn := vel.dot(n)
	if vn < 0.0 or on:
		vel = n * power + Vector2(vel.x * 0.3, minf(vel.y, 0.0) * 0.2)
		if on:
			_sfx("pinball_flip", "click", -6.0, randf_range(0.95, 1.05))
			combo = maxi(1, combo)


func _sfx(preferred: String, fallback: String, vol := 0.0, pitch := 1.0) -> void:
	if ResourceLoader.exists("res://audio/sfx/%s.ogg" % preferred):
		Audio.sfx(preferred, vol, pitch)
	else:
		Audio.sfx(fallback, vol, pitch)


func _unhandled_input(event: InputEvent) -> void:
	_handle_input(event)


func _gui_input(event: InputEvent) -> void:
	_handle_input(event)
	# Restart when dead
	if not alive and event is InputEventMouseButton and event.pressed:
		balls_left = 3
		score = 0
		alive = true
		_serve()
		_refresh_hud()
		Audio.sfx("ding")


func _handle_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var e := event as InputEventKey
		var on := e.pressed and not e.echo
		match e.keycode:
			KEY_Z, KEY_A, KEY_LEFT:
				if on and not left_on:
					_sfx("pinball_flip", "click", -8.0)
				left_on = on or (left_on and e.pressed)
				if not e.pressed:
					left_on = false
			KEY_X, KEY_D, KEY_RIGHT:
				if on and not right_on:
					_sfx("pinball_flip", "click", -8.0)
				right_on = on or (right_on and e.pressed)
				if not e.pressed:
					right_on = false
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			left_on = mb.pressed
			if mb.pressed:
				_sfx("pinball_flip", "click", -8.0)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			right_on = mb.pressed
			if mb.pressed:
				_sfx("pinball_flip", "click", -8.0)


func _table_origin() -> Vector2:
	return Vector2((size.x - TABLE.x) * 0.5, 36.0)


func _draw() -> void:
	var o := _table_origin() + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 3.0
	# Cabinet
	draw_rect(Rect2(o - Vector2(6, 6), TABLE + Vector2(12, 12)), Color8(40, 40, 70))
	draw_rect(Rect2(o, TABLE), Color8(16, 18, 40))
	# Neon playfield stripes
	for i in 6:
		var y := 40.0 + i * 28.0
		draw_rect(Rect2(o + Vector2(16, y), Vector2(TABLE.x - 32, 2)), Color8(60, 40, 120, 80))
	# Top arch glow
	draw_arc(o + Vector2(TABLE.x * 0.5, 40), 110.0, PI, TAU, 24, Color8(255, 80, 180), 3.0, true)
	draw_string(WinTheme.font("ui_bold"), o + Vector2(78, 48), "SPACE PINBALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color8(255, 220, 80))
	draw_string(WinTheme.font("mono"), o + Vector2(100, 62), "'96", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(120, 255, 255))
	# Side walls
	draw_rect(Rect2(o + Vector2(4, 20), Vector2(8, 280)), Color8(80, 90, 140))
	draw_rect(Rect2(o + Vector2(TABLE.x - 12, 20), Vector2(8, 260)), Color8(80, 90, 140))
	# Plunge lane
	draw_rect(Rect2(o + Vector2(244, 70), Vector2(28, 270)), Color8(24, 28, 50))
	draw_rect(Rect2(o + Vector2(246, 72), Vector2(24, 266)), Color8(30, 34, 60))
	# Rails
	draw_line(o + Vector2(20, 275), o + Vector2(70, 350), Color8(180, 200, 255), 3.0)
	draw_line(o + Vector2(260, 275), o + Vector2(210, 350), Color8(180, 200, 255), 3.0)
	# Bumpers
	for b in bumpers:
		var flash: float = float(b.flash)
		var col := Color8(255, 60, 120).lerp(Color8(255, 255, 180), flash)
		draw_circle(o + b.pos, float(b.r) + 2.0, Color8(20, 10, 30))
		draw_circle(o + b.pos, float(b.r), col)
		draw_circle(o + b.pos, float(b.r) * 0.45, Color8(255, 255, 255, 160))
	# Flippers
	_draw_flipper(o, true)
	_draw_flipper(o, false)
	# Plunger
	var py := 310.0 + plunge * 28.0
	draw_rect(Rect2(o + Vector2(248, py), Vector2(20, 10)), Color8(200, 200, 220))
	draw_rect(Rect2(o + Vector2(252, py + 10), Vector2(12, 40)), Color8(140, 140, 160))
	# Ball
	if alive or balls_left > 0:
		draw_circle(o + ball, BALL_R + 1.0, Color8(0, 0, 0))
		draw_circle(o + ball, BALL_R, Color8(240, 240, 255))
		draw_circle(o + ball + Vector2(-1.5, -1.5), 1.5, Color8(255, 255, 255))
	# Scanline vibe
	for i in range(0, int(TABLE.y), 3):
		draw_rect(Rect2(o + Vector2(0, i), Vector2(TABLE.x, 1)), Color(0, 0, 0, 0.08))


func _draw_flipper(o: Vector2, left: bool) -> void:
	var piv := left_pivot if left else right_pivot
	var tip := _flip_end(left)
	draw_line(o + piv, o + tip, Color8(255, 200, 60), 7.0)
	draw_line(o + piv, o + tip, Color8(255, 255, 200), 3.0)
	draw_circle(o + piv, 5.0, Color8(200, 180, 80))
