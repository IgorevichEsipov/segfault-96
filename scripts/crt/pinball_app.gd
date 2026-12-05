class_name PinballApp
extends Control
## SPACE PINBALL '96 — Space Cadet–inspired CRT table.
## Flow: plunger → deployment chute → top curve → re-entry → bumpers/slings → flippers.
## A/Z/Left or LMB = left flipper. D/X/Right or RMB = right. Hold Space = plunge.

const TABLE := Vector2(280, 372)
const BALL_R := 4.6
const GRAV := 560.0
const FLIP_LEN := 46.0
const LEFT_REST := 0.70
const LEFT_UP := -0.52
const RIGHT_REST := PI - 0.70
const RIGHT_UP := PI + 0.52
const LANE_L := 248.0
const LANE_R := 274.0
const STEPS := 4

var desktop: Desktop
var ball := Vector2(261, 310)
var vel := Vector2.ZERO
var plunging := true
var plunge := 0.0
var score := 0
var balls_left := 3
var combo := 0
var left_on := false
var right_on := false
var left_ang := LEFT_REST
var right_ang := RIGHT_REST
var left_pivot := Vector2(78, 330)
var right_pivot := Vector2(202, 330)
var music: AudioStreamPlayer
var alive := true
var shake := 0.0
var status: Label
var score_l: Label
var _wall_cool := 0.0
var _flip_cool := 0.0
var _nudge_cool := 0.0

# Geometry
var walls: Array = []          # {a, b, bounce}
var gates: Array = []          # one-way {a, b, n} — collide only if vel against n
var bumpers: Array = []        # pop bumpers {pos, r, kick, pts, flash}
var slings: Array = []         # triangular slingshots {pts:[3], kick, pts_score, flash}
var rollovers: Array = []      # top re-entry lanes {x0,x1,y, lit, pts}
var skill_lit := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_table()
	score_l = WinTheme.label("SCORE 0", "ui_bold", Color8(255, 255, 120))
	score_l.position = Vector2(8, 4)
	add_child(score_l)
	status = WinTheme.label("BALLS 3   Space Cadet rules — hold Space to launch", "ui", Color8(180, 210, 255))
	status.position = Vector2(8, 18)
	add_child(status)
	_start_music()
	call_deferred("grab_focus")
	_serve()


## Space Cadet skeleton compressed to a 280×372 CRT playfield.
func _build_table() -> void:
	walls.clear()
	gates.clear()
	bumpers.clear()
	slings.clear()
	rollovers.clear()

	# --- Outer rails (playfield, not chute) ---------------------------------
	# Left wall
	_wall(Vector2(12, 40), Vector2(12, 268), 0.92)
	# Left outlane outer
	_wall(Vector2(12, 268), Vector2(28, 360), 0.9)
	# Right playfield wall (inside of chute divider) — open near top for feeder
	_wall(Vector2(LANE_L, 110), Vector2(LANE_L, 268), 0.92)
	# Right outlane / lower divider
	_wall(Vector2(LANE_L, 268), Vector2(230, 360), 0.9)
	# Chute outer right wall
	_wall(Vector2(LANE_R, 40), Vector2(LANE_R, 350), 0.85)
	# Chute left wall (lower section only — top is open into the curve)
	_wall(Vector2(LANE_L, 110), Vector2(LANE_L, 350), 0.85)
	# Bottom of chute (plunger stop)
	_wall(Vector2(LANE_L, 350), Vector2(LANE_R, 350), 0.4)

	# Top curved rail: chute exit → across re-entry → down left
	# Approximated with polyline (Space Cadet deployment → re-entry area)
	var curve := [
		Vector2(LANE_R, 40), Vector2(250, 22), Vector2(210, 14), Vector2(160, 12),
		Vector2(110, 14), Vector2(60, 22), Vector2(28, 40), Vector2(16, 60), Vector2(12, 90),
	]
	for i in curve.size() - 1:
		_wall(curve[i], curve[i + 1], 0.95)

	# Feeder shelf under the curve (guides ball left out of chute)
	_wall(Vector2(LANE_L, 110), Vector2(220, 55), 0.9)
	_wall(Vector2(220, 55), Vector2(170, 42), 0.9)

	# One-way gate at chute mouth: ball may leave chute, not fall back in
	gates.append({
		"a": Vector2(LANE_L, 108), "b": Vector2(LANE_L, 55),
		"n": Vector2(-1, 0), "bounce": 0.5,
	})

	# Inlanes — return ball to flippers (Space Cadet return lanes)
	_wall(Vector2(28, 300), Vector2(70, 338), 0.88)   # left inlane guide
	_wall(Vector2(230, 300), Vector2(210, 338), 0.88) # right inlane guide

	# Upper side rebounds (passive kickers near attack bumpers)
	_wall(Vector2(30, 95), Vector2(55, 130), 1.05)
	_wall(Vector2(215, 95), Vector2(190, 130), 1.05)

	# --- Pop / Attack bumpers (3, Space Cadet triangle) --------------------
	bumpers = [
		{"pos": Vector2(110, 100), "r": 13.0, "kick": 420.0, "pts": 100, "flash": 0.0},
		{"pos": Vector2(168, 100), "r": 13.0, "kick": 420.0, "pts": 100, "flash": 0.0},
		{"pos": Vector2(139, 140), "r": 14.0, "kick": 460.0, "pts": 250, "flash": 0.0},
	]

	# --- Slingshot rebounds above flippers (active speed boosters) ---------
	# Left sling: kick up-right. Right sling: kick up-left.
	slings = [
		{
			"pts": [Vector2(55, 270), Vector2(95, 310), Vector2(55, 318)],
			"kick": Vector2(340, -400), "pts_score": 50, "flash": 0.0, "cool": 0.0,
		},
		{
			"pts": [Vector2(225, 270), Vector2(185, 310), Vector2(225, 318)],
			"kick": Vector2(-340, -400), "pts_score": 50, "flash": 0.0, "cool": 0.0,
		},
	]

	# Re-entry rollover lanes (skill shot / re-entry lights)
	rollovers = [
		{"x0": 70.0, "x1": 95.0, "y": 48.0, "lit": false, "pts": 500},
		{"x0": 115.0, "x1": 140.0, "y": 42.0, "lit": false, "pts": 500},
		{"x0": 160.0, "x1": 185.0, "y": 48.0, "lit": false, "pts": 500},
	]


func _wall(a: Vector2, b: Vector2, bounce: float) -> void:
	walls.append({"a": a, "b": b, "bounce": bounce})


func _start_music() -> void:
	music = AudioStreamPlayer.new()
	music.bus = "Walkman"
	var path := "res://audio/music/pinball_theme.ogg"
	if not ResourceLoader.exists(path):
		return
	var s: AudioStream = load(path)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		(s as AudioStreamOggVorbis).loop = true
	music.stream = s
	music.volume_db = -6.0
	add_child(music)
	music.play()
	if Audio.walkman_player and Audio.walkman_player.playing:
		Audio.walkman_player.volume_db = -28.0


func _exit_tree() -> void:
	if music and is_instance_valid(music) and music.playing:
		music.stop()
	if Audio.walkman_player and Audio.walkman_level > 0.0:
		Audio.walkman_player.volume_db = -2.0


func _serve() -> void:
	plunging = true
	plunge = 0.0
	ball = Vector2(261, 318)
	vel = Vector2.ZERO
	combo = 0
	for r in rollovers:
		r.lit = false
	skill_lit = 0
	_refresh_hud()


func _refresh_hud() -> void:
	score_l.text = "SCORE %d" % score
	if not alive:
		status.text = "BALLS 0   GAME OVER — click to restart"
	else:
		status.text = "BALLS %d   [A/D] flip  [Space] plunge  skill %d/3" % [maxi(balls_left, 0), skill_lit]


func _read_controls() -> void:
	var l := Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var r := Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	if has_focus() or get_global_rect().has_point(get_global_mouse_position()):
		l = l or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		r = r or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if l and not left_on and _flip_cool <= 0.0:
		_sfx("pinball_flip", "click", -8.0)
		_flip_cool = 0.04
	if r and not right_on and _flip_cool <= 0.0:
		_sfx("pinball_flip", "click", -8.0)
		_flip_cool = 0.04
	left_on = l
	right_on = r


func _process(delta: float) -> void:
	_wall_cool = maxf(0.0, _wall_cool - delta)
	_flip_cool = maxf(0.0, _flip_cool - delta)
	_nudge_cool = maxf(0.0, _nudge_cool - delta)
	shake = maxf(0.0, shake - delta * 4.0)
	_read_controls()
	left_ang = move_toward(left_ang, LEFT_UP if left_on else LEFT_REST, delta * 18.0)
	right_ang = move_toward(right_ang, RIGHT_UP if right_on else RIGHT_REST, delta * 18.0)
	for b in bumpers:
		b.flash = maxf(0.0, float(b.flash) - delta * 3.5)
	for s in slings:
		s.flash = maxf(0.0, float(s.flash) - delta * 4.0)
		s.cool = maxf(0.0, float(s.cool) - delta)
	if not alive:
		queue_redraw()
		return
	if plunging:
		_process_plunge(delta)
		queue_redraw()
		return
	var step := delta / float(STEPS)
	for _i in STEPS:
		_physics_step(step)
	_check_rollovers()
	_check_drain()
	queue_redraw()


func _process_plunge(delta: float) -> void:
	var holding := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_DOWN) \
		or Input.is_action_pressed("ui_down")
	if holding:
		plunge = minf(1.0, plunge + delta * 1.35)
	elif plunge > 0.06:
		# Stronger hold = higher up the deployment chute (Space Cadet skill shot)
		vel = Vector2(0, -(480.0 + plunge * 640.0))
		plunging = false
		_sfx("pinball_plunge", "ding", -4.0)
		plunge = 0.0
	ball = Vector2(261, 318 + plunge * 28.0)


func _physics_step(delta: float) -> void:
	vel.y += GRAV * delta
	vel *= 0.999
	var sp := vel.length()
	if sp > 980.0:
		vel *= 980.0 / sp
	ball += vel * delta
	for w in walls:
		_seg_collide(w.a, w.b, float(w.bounce))
	for g in gates:
		_gate_collide(g)
	_collide_bumpers()
	_collide_slings()
	_collide_flipper(true)
	_collide_flipper(false)
	# Soft clamp inside cabinet
	ball.x = clampf(ball.x, 8.0, TABLE.x - 6.0)
	ball.y = clampf(ball.y, 10.0, TABLE.y - 2.0)


func _check_rollovers() -> void:
	for r in rollovers:
		if r.lit:
			continue
		if ball.y < float(r.y) + 8.0 and ball.y > float(r.y) - 10.0 \
				and ball.x > float(r.x0) and ball.x < float(r.x1):
			r.lit = true
			skill_lit = mini(3, skill_lit + 1)
			score += int(r.pts) * skill_lit
			_sfx("pinball_bumper", "success", -8.0, 1.0 + skill_lit * 0.08)
			_refresh_hud()
			shake = 0.25


func _check_drain() -> void:
	# Center drain between flippers
	if ball.y > 358.0 and ball.x > 95.0 and ball.x < 185.0:
		_drain()
		return
	# Outlanes (sides past the inlane guides)
	if ball.y > 350.0 and (ball.x < 55.0 or (ball.x > 225.0 and ball.x < LANE_L)):
		_drain()


func _drain() -> void:
	balls_left -= 1
	_sfx("pinball_drain", "error", -6.0)
	combo = 0
	shake = 0.7
	if balls_left <= 0:
		alive = false
		_refresh_hud()
		if desktop:
			desktop.msgbox("SPACE PINBALL '96", "GAME OVER\n\nFinal score: %d\n\n rank: %s\n\nPlease return to your assigned tickets." % [score, _rank()], "warn")
	else:
		_serve()
		_refresh_hud()


func _rank() -> String:
	if score >= 20000:
		return "ADMIRAL"
	if score >= 10000:
		return "CAPTAIN"
	if score >= 5000:
		return "LIEUTENANT"
	if score >= 2000:
		return "ENSIGN"
	return "CADET"


func _seg_collide(a: Vector2, b: Vector2, bounce: float) -> void:
	var ab := b - a
	var denom := ab.length_squared()
	if denom < 0.001:
		return
	var t := clampf((ball - a).dot(ab) / denom, 0.0, 1.0)
	var closest := a + ab * t
	var d := ball - closest
	var dist := d.length()
	if dist >= BALL_R + 1.8 or dist < 0.0001:
		return
	var n := d / dist
	ball = closest + n * (BALL_R + 1.8)
	var vn := vel.dot(n)
	if vn < 0.0:
		# bounce + small restitution boost on "live" rubber (bounce > 1)
		vel -= (1.0 + bounce) * vn * n
		if bounce > 1.0:
			vel += n * (bounce - 1.0) * 80.0
		_tick_wall()


func _gate_collide(g: Dictionary) -> void:
	# Only collide when trying to cross against the gate normal (back into chute)
	var a: Vector2 = g.a
	var b: Vector2 = g.b
	var gn: Vector2 = g.n
	if vel.dot(gn) >= 0.0:
		return
	var ab := b - a
	var denom := ab.length_squared()
	if denom < 0.001:
		return
	var t := clampf((ball - a).dot(ab) / denom, 0.0, 1.0)
	var closest := a + ab * t
	var d := ball - closest
	var dist := d.length()
	if dist >= BALL_R + 2.0 or dist < 0.0001:
		return
	# Are we on the forbidden side?
	if d.dot(gn) > 0.0:
		return
	ball = closest + gn * (BALL_R + 2.0)
	var vn := vel.dot(gn)
	if vn < 0.0:
		vel -= (1.0 + float(g.bounce)) * vn * gn


func _collide_bumpers() -> void:
	for b in bumpers:
		var d: Vector2 = ball - b.pos
		var min_d: float = BALL_R + float(b.r)
		var dist := d.length()
		if dist >= min_d or dist < 0.0001:
			continue
		var n := d / dist
		ball = b.pos + n * min_d
		# Pop bumper: replace velocity with strong outward kick (Space Cadet attack bumpers)
		var kick: float = float(b.kick)
		vel = n * kick + vel * 0.15
		b.flash = 1.0
		combo += 1
		score += int(b.pts) * mini(combo, 6)
		shake = 0.4
		_sfx("pinball_bumper", "success", -9.0, randf_range(0.9, 1.25))
		_refresh_hud()


func _collide_slings() -> void:
	for s in slings:
		if float(s.cool) > 0.0:
			continue
		var hit := _point_in_tri(ball, s.pts[0], s.pts[1], s.pts[2])
		if not hit:
			for i in 3:
				var a: Vector2 = s.pts[i]
				var b2: Vector2 = s.pts[(i + 1) % 3]
				var ab := b2 - a
				var denom := ab.length_squared()
				var t := clampf((ball - a).dot(ab) / maxf(denom, 0.001), 0.0, 1.0)
				if (ball - (a + ab * t)).length() < BALL_R + 3.0:
					hit = true
					break
		if not hit:
			continue
		# Coil-fired rubber: replace velocity with a fixed up-field kick
		var kick: Vector2 = s.kick
		var kn := kick.normalized()
		vel = kn * kick.length() + Vector2(vel.x * 0.15, minf(vel.y, 0.0) * 0.1)
		ball += kn * (BALL_R + 8.0)
		s.flash = 1.0
		s.cool = 0.18
		combo += 1
		score += int(s.pts_score)
		shake = 0.45
		_sfx("pinball_flip", "blip", -6.0, randf_range(0.8, 1.0))
		_refresh_hud()


func _point_in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var v0 := c - a
	var v1 := b - a
	var v2 := p - a
	var dot00 := v0.dot(v0)
	var dot01 := v0.dot(v1)
	var dot02 := v0.dot(v2)
	var dot11 := v1.dot(v1)
	var dot12 := v1.dot(v2)
	var inv := 1.0 / maxf(dot00 * dot11 - dot01 * dot01, 0.0001)
	var u := (dot11 * dot02 - dot01 * dot12) * inv
	var v := (dot00 * dot12 - dot01 * dot02) * inv
	return u >= 0.0 and v >= 0.0 and (u + v) <= 1.0


func _flip_end(left: bool) -> Vector2:
	var piv := left_pivot if left else right_pivot
	var ang := left_ang if left else right_ang
	return piv + Vector2(cos(ang), sin(ang)) * FLIP_LEN


func _collide_flipper(left: bool) -> void:
	var piv := left_pivot if left else right_pivot
	var ang := left_ang if left else right_ang
	var tip := _flip_end(left)
	var ab := tip - piv
	var denom := ab.length_squared()
	if denom < 0.001:
		return
	var t := clampf((ball - piv).dot(ab) / denom, 0.0, 1.0)
	var closest := piv + ab * t
	var d := ball - closest
	var dist := d.length()
	if dist >= BALL_R + 4.2 or dist < 0.0001:
		return
	var n := d / dist
	if n.y > 0.2:
		n = Vector2(n.x, -absf(n.y)).normalized()
	ball = closest + n * (BALL_R + 4.2)
	var on := left_on if left else right_on
	# Tip gets more power (Space Cadet / real tables: outer tip = stronger shot)
	var tip_f := 0.55 + t * 0.45
	var power := (620.0 if on else 150.0) * tip_f
	var vn := vel.dot(n)
	if vn < 0.0 or on:
		var tangent := Vector2(-sin(ang), cos(ang))
		vel = n * power + tangent * (40.0 if on else 0.0)
		vel.y = minf(vel.y, -60.0)
		if on:
			combo = maxi(1, combo)


func _tick_wall() -> void:
	if _wall_cool > 0.0:
		return
	if vel.length() > 100.0:
		_sfx("pinball_wall", "blip", -14.0, randf_range(0.85, 1.15))
		_wall_cool = 0.06


func _sfx(preferred: String, fallback: String, vol := 0.0, pitch := 1.0) -> void:
	if ResourceLoader.exists("res://audio/sfx/%s.ogg" % preferred):
		Audio.sfx(preferred, vol, pitch)
	else:
		Audio.sfx(fallback, vol, pitch)


func _gui_input(event: InputEvent) -> void:
	if not alive and event is InputEventMouseButton and event.pressed:
		balls_left = 3
		score = 0
		alive = true
		_serve()
		_refresh_hud()
		Audio.sfx("ding")
		accept_event()
	elif event is InputEventMouseButton or event is InputEventKey:
		grab_focus()
		accept_event()


func _table_origin() -> Vector2:
	return Vector2((size.x - TABLE.x) * 0.5, 34.0)


func _draw() -> void:
	var o := _table_origin() + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 3.0
	# Cabinet / nebula field
	draw_rect(Rect2(o - Vector2(6, 6), TABLE + Vector2(12, 14)), Color8(28, 32, 55))
	draw_rect(Rect2(o, TABLE), Color8(12, 16, 42))
	# Faint star field
	for i in 18:
		var sx := fmod(float(i * 47 + 13), TABLE.x - 20.0) + 10.0
		var sy := fmod(float(i * 73 + 29), 240.0) + 20.0
		draw_circle(o + Vector2(sx, sy), 1.0, Color8(80, 100, 160, 100))

	# Deployment chute
	draw_rect(Rect2(o + Vector2(LANE_L, 40), Vector2(LANE_R - LANE_L, 310)), Color8(20, 24, 48))
	draw_rect(Rect2(o + Vector2(LANE_L + 2, 42), Vector2(LANE_R - LANE_L - 4, 306)), Color8(28, 34, 60))
	# Deployment arrows
	for i in 5:
		var ay := 280.0 - i * 40.0
		_draw_arrow(o + Vector2((LANE_L + LANE_R) * 0.5, ay), Vector2(0, -1), Color8(255, 180, 40, 160))

	# Top curve + rails
	for w in walls:
		draw_line(o + w.a, o + w.b, Color8(160, 190, 230), 2.5)

	# Re-entry rollover lights
	for r in rollovers:
		var col := Color8(255, 220, 60) if r.lit else Color8(60, 80, 120)
		draw_rect(Rect2(o + Vector2(r.x0, r.y - 3.0), Vector2(r.x1 - r.x0, 6.0)), col)
	draw_string(WinTheme.font("ui_bold"), o + Vector2(72, 70), "SPACE PINBALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(255, 210, 70))
	draw_string(WinTheme.font("mono"), o + Vector2(118, 84), "'96", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color8(100, 255, 255))

	# Attack bumpers
	for b in bumpers:
		var flash: float = float(b.flash)
		var body := Color8(230, 230, 245).lerp(Color8(255, 80, 80), flash)
		var cap := Color8(40, 80, 220).lerp(Color8(255, 220, 80), flash)
		draw_circle(o + b.pos, float(b.r) + 2.0, Color8(10, 10, 20))
		draw_circle(o + b.pos, float(b.r), body)
		draw_circle(o + b.pos, float(b.r) * 0.45, cap)

	# Slingshots (triangular rebounds)
	for s in slings:
		var flash: float = float(s.flash)
		var col := Color8(40, 120, 255).lerp(Color8(180, 220, 255), flash)
		var pts: PackedVector2Array = PackedVector2Array([o + s.pts[0], o + s.pts[1], o + s.pts[2]])
		draw_colored_polygon(pts, Color(col, 0.55))
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color8(120, 200, 255), 2.0)
		_draw_arrow(o + (s.pts[0] + s.pts[1] + s.pts[2]) / 3.0, Vector2(s.kick).normalized(), Color8(255, 255, 100, 180))

	# Flippers — white rubber / red tip like Space Cadet
	_draw_flipper(o, true)
	_draw_flipper(o, false)

	# Center post hint
	draw_circle(o + Vector2(140, 348), 3.0, Color8(200, 60, 60))

	# Plunger
	var py := 318.0 + plunge * 28.0
	draw_rect(Rect2(o + Vector2(252, py), Vector2(18, 9)), Color8(210, 210, 230))
	draw_rect(Rect2(o + Vector2(255, py + 9), Vector2(12, 40)), Color8(140, 145, 170))

	# Ball
	if alive or balls_left > 0:
		draw_circle(o + ball, BALL_R + 1.2, Color8(0, 0, 0))
		draw_circle(o + ball, BALL_R, Color8(220, 225, 235))
		draw_circle(o + ball + Vector2(-1.4, -1.4), 1.4, Color8(255, 255, 255))

	# Scanlines
	for i in range(0, int(TABLE.y), 3):
		draw_rect(Rect2(o + Vector2(0, i), Vector2(TABLE.x, 1)), Color(0, 0, 0, 0.07))


func _draw_arrow(pos: Vector2, dir: Vector2, col: Color) -> void:
	var d := dir.normalized()
	var tip := pos + d * 7.0
	var left := tip - d * 5.0 + Vector2(-d.y, d.x) * 3.5
	var right := tip - d * 5.0 + Vector2(d.y, -d.x) * 3.5
	draw_line(pos - d * 4.0, tip, col, 2.0)
	draw_line(tip, left, col, 2.0)
	draw_line(tip, right, col, 2.0)


func _draw_flipper(o: Vector2, left: bool) -> void:
	var piv := left_pivot if left else right_pivot
	var tip := _flip_end(left)
	draw_line(o + piv, o + tip, Color8(230, 230, 240), 8.0)
	draw_line(o + piv, o + tip, Color8(255, 255, 255), 4.0)
	# Red tip
	var tip_base := piv.lerp(tip, 0.72)
	draw_line(o + tip_base, o + tip, Color8(220, 40, 40), 8.0)
	draw_circle(o + piv, 5.5, Color8(180, 180, 200))
