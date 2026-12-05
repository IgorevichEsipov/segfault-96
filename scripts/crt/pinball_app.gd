class_name PinballApp
extends Control
## CORPORATE LADDER - the office pinball table on the CRT desktop (an original table).
## Climb Intern -> Junior -> Dev -> Senior -> Lead -> VP -> CEO: knock down the B-U-G-S targets or
## ride the Elevator ramp four floors to get promoted. Light 9 / TO / 5 for a bonus multiplier.
## The Coffee Break saucer holds the ball and pays out. Layout: data/pinball_table.json; art rendered
## in Blender from the same layout (tools/blender/build_pinball_table.py).
## Flippers: Z / Left / A / left mouse and X / Right / D / right mouse. Plunger: hold Space / Down.

const STEPS := 6
const GRAV := 520.0
const MAX_SPEED := 1050.0
const FLIP_UP_SPEED := 20.0       # rad/s
const FLIP_DOWN_SPEED := 13.0
const FLIP_THICK := 3.2
const HUD_H := 34.0

var desktop: Desktop
var T: Dictionary = {}
var tex_table: Texture2D
var tex_ramp: Texture2D
var segs: Array = []              # {a, b, bounce, kick, n?, id}
var ball := Vector2.ZERO
var vel := Vector2.ZERO
var R := 4.6
var state := "plunge"             # plunge | play | ramp | saucer | over
var plunge := 0.0
var score := 0
var balls := 3
var ball_no := 1
var rank := 0
var mult := 1
var lanes_lit := [false, false, false]
var targets_down := [false, false, false, false]
var floors := 0
var flash := {}                   # id -> seconds of glow left
var msg := ""
var msg_t := 0.0
var save_t := 0.0
var hold_t := 0.0
var ramp_t := 0.0
var high := 0
var left_ang := 0.0
var right_ang := 0.0
var left_w := 0.0                 # angular velocity this step (for the flipper's push)
var right_w := 0.0
var left_on := false
var right_on := false
var shake := 0.0
var music: AudioStreamPlayer
var stats := {"hits": 0, "escapes": 0, "ramps": 0, "drains": 0, "top_y": 999.0}
var _pressed_plunge := false
var _targets_reset_t := 0.0
var auto := false                  # attract mode / tests drive the flippers


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	T = Game.load_json("res://data/pinball_table.json")
	R = float(T.ball_r)
	tex_table = load("res://assets/textures/pinball_table.png")
	tex_ramp = load("res://assets/textures/pinball_ramp.png")
	left_ang = float(T.flippers.rest)
	right_ang = float(T.flippers.rest)
	high = int(Game.meta.get("pinball_high", 0))
	_build_segments()
	_start_music()
	call_deferred("grab_focus")
	_serve("Hold SPACE to pull the plunger. Climb the ladder!")


func _exit_tree() -> void:
	if music:
		music.stop()


func _start_music() -> void:
	var path := "res://audio/music/pinball_theme.ogg"
	if not ResourceLoader.exists(path):
		return
	music = AudioStreamPlayer.new()
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		s.loop = true
	music.stream = s
	music.bus = "Music"
	music.volume_db = -14.0
	add_child(music)
	music.play()


# ------------------------------------------------------------------ layout -> collision
func _v(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


func _build_segments() -> void:
	segs.clear()
	for w in T.walls:
		var pts: Array = w.pts
		for k in range(pts.size() - 1):
			segs.append({"a": _v(pts[k]), "b": _v(pts[k + 1]), "bounce": float(w.bounce), "id": str(w.kind)})
	for i in T.posts.size():
		var p: Array = T.posts[i]
		segs.append({"a": Vector2(p[0], p[1]), "b": Vector2(p[2], p[3]), "bounce": 0.5, "id": "post"})
	for i in T.slings.size():
		var s: Dictionary = T.slings[i]
		var pts: Array = s.pts
		for k in 3:
			var kick := 0.0
			var e0 := int(s.kick_edge[0])
			var e1 := int(s.kick_edge[1])
			if (k == e0 and (k + 1) % 3 == e1) or (k == e1 and (k + 1) % 3 == e0):
				kick = float(s.kick)
			segs.append({"a": _v(pts[k]), "b": _v(pts[(k + 1) % 3]), "bounce": 0.4, "kick": kick, "id": "sling%d" % i,
				"score": int(s.score) if kick > 0.0 else 0})


func _target_rect(i: int) -> Rect2:
	var tg: Dictionary = T.targets[i]
	var c := _v(tg.pos)
	var sz := _v(tg.size)
	return Rect2(c - sz / 2.0, sz)


# ------------------------------------------------------------------ flow
func _serve(text := "") -> void:
	state = "plunge"
	plunge = 0.0
	ball = _v(T.plunger.pos)
	vel = Vector2.ZERO
	if text != "":
		_say(text, 4.0)


func _launch() -> void:
	state = "play"
	vel = Vector2(0, -float(T.plunger.max) * clampf(0.45 + plunge * 0.55, 0.45, 1.0))
	save_t = float(T.ball_save_secs)
	_sfx("pinball_plunge", "ding", -4.0)
	plunge = 0.0


func _say(t: String, secs := 2.5) -> void:
	msg = t
	msg_t = secs


func _add(points: int) -> void:
	score += points


func _promote(why: String) -> void:
	if rank < T.ranks.size() - 1:
		rank += 1
		_add(5000 * rank)
		_say("%s  PROMOTED TO %s!" % [why, T.ranks[rank]], 3.0)
		Audio.sfx("success", -6.0, 1.0 + rank * 0.05)
		if rank == T.ranks.size() - 1:
			_add(100000)
			_say("CEO! +100,000. You own the building now.", 4.0)
			Achievements.unlock("pinball_ceo")
	else:
		_add(25000)
		_say("%s  CEO BONUS +25,000" % why, 2.5)
	shake = 0.5


func _drain() -> void:
	stats.drains += 1
	if save_t > 0.0:
		_serve("BALL SAVED. HR approved your sick day.")
		return
	var bonus := (rank + 1) * 1000 * mult
	_add(bonus)
	_sfx("pinball_drain", "error", -6.0)
	balls -= 1
	if balls <= 0:
		state = "over"
		if score > high:
			high = score
			Game.meta.pinball_high = score
			Game.save_game()
		_say("GAME OVER  -  %s, %d pts.  Click or SPACE to play again." % [T.ranks[rank], score], 999.0)
		return
	ball_no += 1
	mult = 1
	_serve("Bonus %d x%d. Ball %d. Back to work." % [(rank + 1) * 1000, mult, ball_no])


func _restart() -> void:
	score = 0
	balls = 3
	ball_no = 1
	rank = 0
	mult = 1
	floors = 0
	lanes_lit = [false, false, false]
	targets_down = [false, false, false, false]
	_serve("New hire! Hold SPACE to launch.")


# ------------------------------------------------------------------ input
func _read_controls() -> void:
	if auto:
		return
	var active := has_focus()
	var l := active and (Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var r := active and (Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))
	if get_global_rect().has_point(get_global_mouse_position()):
		l = l or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		r = r or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if l and not left_on:
		_sfx("pinball_flip", "click", -8.0)
		lanes_lit = [lanes_lit[1], lanes_lit[2], lanes_lit[0]]     # lane change
	if r and not right_on:
		_sfx("pinball_flip", "click", -8.0)
		lanes_lit = [lanes_lit[2], lanes_lit[0], lanes_lit[1]]
	left_on = l
	right_on = r
	var p := active and (Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_ENTER))
	if state == "over" and p and not _pressed_plunge:
		_restart()
	elif state == "plunge":
		if p:
			plunge = minf(1.0, plunge + get_process_delta_time() * 1.1)
		elif _pressed_plunge:
			_launch()
	_pressed_plunge = p


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		grab_focus()
		if state == "over":
			_restart()
		accept_event()


# ------------------------------------------------------------------ simulation
func _process(delta: float) -> void:
	_read_controls()
	delta = minf(delta, 1.0 / 30.0)
	msg_t -= delta
	shake = maxf(0.0, shake - delta * 2.0)
	save_t = maxf(0.0, save_t - delta)
	for k in flash.keys():
		flash[k] -= delta
		if flash[k] <= 0.0:
			flash.erase(k)
	if _targets_reset_t > 0.0:
		_targets_reset_t -= delta
		if _targets_reset_t <= 0.0:
			targets_down = [false, false, false, false]
	var h := delta / STEPS
	for i in STEPS:
		_step_flippers(h)
		match state:
			"play":
				_physics(h)
			"ramp":
				_ride_ramp(h)
			"saucer":
				hold_t -= h
				if hold_t <= 0.0:
					state = "play"
					var c := _v(T.saucer.pos)
					vel = (Vector2(150, 210) - c).normalized() * 340.0
					ball = c + vel.normalized() * (float(T.saucer.r) + R + 2.0)
					Audio.sfx("pinball_plunge", -8.0, 1.3)
	queue_redraw()


func _step_flippers(h: float) -> void:
	var fl: Dictionary = T.flippers
	var rest: float = fl.rest
	var up: float = fl.up
	var prev_l := left_ang
	var prev_r := right_ang
	left_ang = move_toward(left_ang, up if left_on else rest, (FLIP_UP_SPEED if left_on else FLIP_DOWN_SPEED) * h)
	right_ang = move_toward(right_ang, up if right_on else rest, (FLIP_UP_SPEED if right_on else FLIP_DOWN_SPEED) * h)
	left_w = (left_ang - prev_l) / h
	right_w = (right_ang - prev_r) / h


func _flipper_tip(left: bool) -> Vector2:
	var fl: Dictionary = T.flippers
	var pv := _v(fl.left if left else fl.right)
	var a := left_ang if left else right_ang
	var L := float(fl.len)
	return pv + (Vector2(cos(a), sin(a)) if left else Vector2(-cos(a), sin(a))) * L


func _physics(h: float) -> void:
	vel.y += GRAV * h
	if vel.length() > MAX_SPEED:
		vel = vel.normalized() * MAX_SPEED
	ball += vel * h
	for s in segs:
		_collide_seg(s)
	for i in T.targets.size():
		if not targets_down[i]:
			_collide_target(i)
	for i in T.bumpers.size():
		_collide_bumper(i)
	_collide_flipper(true)
	_collide_flipper(false)
	for g in T.gates:
		_collide_gate(g)
	_check_lanes()
	_check_saucer()
	_check_ramp()
	if ball.y > float(T.size[1]) + 12.0:
		_drain()
		return
	# safety net: if anything ever tunnels the ball out of the cabinet, bring it back and count it
	if ball.x < 0.0 or ball.x > float(T.size[0]) or ball.y < -8.0:
		stats.escapes += 1
		_serve("TILT? The ball left the building.")
	stats.top_y = minf(float(stats.get("top_y", 999.0)), ball.y)    # how high up the table the ball got


func _closest(a: Vector2, b: Vector2, p: Vector2) -> Vector2:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return a + ab * t


func _collide_seg(s: Dictionary) -> void:
	var c := _closest(s.a, s.b, ball)
	var d := ball - c
	var dist := d.length()
	if dist >= R + 1.0 or dist < 0.0001:
		return
	var n := d / dist
	ball = c + n * (R + 1.0)
	var vn := vel.dot(n)
	if vn < 0.0:
		vel -= (1.0 + float(s.bounce)) * vn * n
		if absf(vn) > 220.0:
			_sfx("pinball_wall", "click", -16.0, randf_range(0.9, 1.1))
	var kick := float(s.get("kick", 0.0))
	if kick > 0.0 and vn < -40.0:
		vel += n * kick
		_add(int(s.get("score", 0)))
		flash[str(s.id)] = 0.15
		stats.hits += 1
		_sfx("pinball_bumper", "blip", -8.0, 1.4)


func _collide_gate(g: Dictionary) -> void:
	var a := _v(g.a)
	var b := _v(g.b)
	var gn := _v(g.n)
	if vel.dot(gn) <= 0.0:          # only stops a ball moving against the gate's normal
		_collide_seg({"a": a, "b": b, "bounce": 0.3})


func _collide_target(i: int) -> void:
	var r := _target_rect(i)
	var c := Vector2(clampf(ball.x, r.position.x, r.end.x), clampf(ball.y, r.position.y, r.end.y))
	var d := ball - c
	var dist := d.length()
	if dist >= R or dist < 0.0001:
		return
	var n := d / dist
	ball = c + n * (R + 0.5)
	var vn := vel.dot(n)
	if vn < 0.0:
		vel -= 1.5 * vn * n
	if vn < -60.0:
		targets_down[i] = true
		_add(750)
		stats.hits += 1
		_sfx("pinball_wall", "click", -6.0, 0.8)
		var lbl: String = T.targets[i].label
		_say("BUG %s SQUASHED" % lbl, 1.2)
		if not targets_down.has(false):
			_promote("BUG BOUNTY!")
			_targets_reset_t = 2.0


func _collide_bumper(i: int) -> void:
	var b: Dictionary = T.bumpers[i]
	var c := _v(b.pos)
	var d := ball - c
	var dist := d.length()
	var rr := float(b.r) + R
	if dist >= rr or dist < 0.0001:
		return
	var n := d / dist
	ball = c + n * (rr + 0.5)
	vel = n * maxf(float(b.kick), vel.length() * 0.7) + vel.project(n.orthogonal()) * 0.3
	_add(int(b.score))
	flash["bumper%d" % i] = 0.18
	stats.hits += 1
	shake = maxf(shake, 0.15)
	_sfx("pinball_bumper", "success", -9.0, randf_range(0.9, 1.2))


func _collide_flipper(left: bool) -> void:
	var fl: Dictionary = T.flippers
	var pv := _v(fl.left if left else fl.right)
	var tip := _flipper_tip(left)
	var c := _closest(pv, tip, ball)
	var d := ball - c
	var dist := d.length()
	var rr := R + FLIP_THICK
	if dist >= rr or dist < 0.0001:
		return
	var n := d / dist
	ball = c + n * rr
	# surface velocity of the flipper where the ball touches it
	var a := left_ang if left else right_ang
	var w := left_w if left else right_w
	var s := (c - pv).length()
	var tang := Vector2(-sin(a), cos(a)) if left else Vector2(sin(a), cos(a))
	var v_surf := tang * w * s
	var rel := vel - v_surf
	var vn := rel.dot(n)
	if vn < 0.0:
		vel = v_surf + rel - 1.3 * vn * n
		if absf(w) > 1.0:
			stats.hits += 1


func _check_lanes() -> void:
	for i in T.lanes.size():
		var ln: Dictionary = T.lanes[i]
		if absf(ball.y - float(ln.y)) < 3.5 and ball.x > float(ln.x0) and ball.x < float(ln.x1) and vel.y > 0.0:
			if not lanes_lit[i]:
				lanes_lit[i] = true
				_add(500)
				_sfx("pinball_bumper", "blip", -10.0, 1.6)
				if not lanes_lit.has(false):
					mult = mini(mult + 1, 5)
					lanes_lit = [false, false, false]
					_say("9 TO 5 COMPLETE!  BONUS x%d" % mult, 2.0)
					_add(2000)


func _check_saucer() -> void:
	var c := _v(T.saucer.pos)
	if ball.distance_to(c) < float(T.saucer.r) and vel.length() < 480.0:
		state = "saucer"
		hold_t = 1.2
		ball = c
		vel = Vector2.ZERO
		var pay := 1000 * (rank + 1)
		_add(pay)
		_say("COFFEE BREAK +%d" % pay, 1.4)
		Audio.sfx("slurp", -8.0)


func _check_ramp() -> void:
	var m: Array = T.ramp.mouth
	if ball.x > m[0] and ball.x < m[2] and ball.y > m[1] and ball.y < m[3] and vel.y < -float(T.ramp.min_speed):
		state = "ramp"
		ramp_t = 0.0
		stats.ramps += 1
		_sfx("pinball_plunge", "ding", -10.0, 1.4)


func _ride_ramp(h: float) -> void:
	ramp_t += h
	var path: Array = T.ramp.path
	var f := clampf(ramp_t / float(T.ramp.secs), 0.0, 1.0)
	var seg := f * (path.size() - 1)
	var k := mini(int(seg), path.size() - 2)
	ball = _v(path[k]).lerp(_v(path[k + 1]), seg - k)
	if f >= 1.0:
		state = "play"
		vel = _v(T.ramp.exit_vel)
		floors += 1
		_add(2500 * floors)
		Audio.sfx("ding", -6.0, 0.9 + floors * 0.1)
		if floors >= T.floor_lights.size():
			floors = 0
			_promote("TOP FLOOR!")
		else:
			_say("ELEVATOR: FLOOR %d" % (floors + 1), 1.5)


# ------------------------------------------------------------------ drawing
func _origin() -> Vector2:
	return Vector2((size.x - float(T.size[0])) * 0.5, HUD_H) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 2.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color8(10, 10, 18))
	var o := _origin()
	if tex_table:
		draw_texture(tex_table, o)
	# lit inserts
	var rl: Dictionary = T.rank_lights
	for i in T.ranks.size():
		var p := o + Vector2(rl.x, float(rl.y0) + float(rl.dy) * i)
		if i <= rank:
			draw_circle(p, 3.6, Color8(255, 210, 60) if i < rank else Color8(255, 240, 150))
	for i in T.lanes.size():
		if lanes_lit[i]:
			var ln: Dictionary = T.lanes[i]
			draw_circle(o + Vector2((float(ln.x0) + float(ln.x1)) / 2.0, float(ln.y) + 14.0), 3.4, Color8(255, 90, 90))
	for i in T.floor_lights.size():
		if i < floors or (i == floors and int(Time.get_ticks_msec() / 300) % 2 == 0):
			var fp := o + _v(T.floor_lights[i])
			draw_colored_polygon(PackedVector2Array([fp + Vector2(0, -4), fp + Vector2(4, 3), fp + Vector2(-4, 3)]), Color8(90, 230, 255))
	for i in T.targets.size():
		if targets_down[i]:
			var r := _target_rect(i)
			draw_rect(Rect2(o + r.position, r.size), Color8(30, 22, 50))
	for i in T.bumpers.size():
		if flash.has("bumper%d" % i):
			var b: Dictionary = T.bumpers[i]
			draw_arc(o + _v(b.pos), float(b.r) + 2.0, 0.0, TAU, 20, Color8(255, 255, 200), 2.0)
	for i in T.slings.size():
		if flash.has("sling%d" % i):
			var s: Dictionary = T.slings[i]
			draw_line(o + _v(s.pts[s.kick_edge[0]]), o + _v(s.pts[s.kick_edge[1]]), Color8(255, 255, 255), 3.0)
	# plunger pulled back
	var pp := o + _v(T.plunger.pos) + Vector2(0, 8 + plunge * 10)
	draw_rect(Rect2(pp + Vector2(-3, 0), Vector2(6, 12)), Color8(190, 190, 200))
	# flippers: chrome bat, orange rubber
	for left in [true, false]:
		var pv := o + _v(T.flippers.left if left else T.flippers.right)
		var tip := o + _flipper_tip(left)
		draw_line(pv, tip, Color8(232, 112, 40), FLIP_THICK * 2.0 + 1.0)
		draw_line(pv, tip, Color8(200, 200, 210), FLIP_THICK * 1.2)
		draw_circle(pv, 3.0, Color8(120, 120, 130))
	# the ball: under the ramp normally, on top of it while riding
	if state != "ramp":
		_draw_ball(o)
	if tex_ramp:
		draw_texture(tex_ramp, o)
	if state == "ramp":
		_draw_ball(o)
	_draw_hud()


func _draw_ball(o: Vector2) -> void:
	var p := o + ball
	draw_circle(p, R, Color8(196, 200, 210))
	draw_circle(p + Vector2(-1.4, -1.4), R * 0.45, Color8(250, 250, 255))
	draw_arc(p, R, 0.0, TAU, 12, Color8(90, 90, 100), 1.0)


func _draw_hud() -> void:
	var f := WinTheme.font("ui_bold")
	var small := WinTheme.font("ui")
	draw_rect(Rect2(0, 0, size.x, HUD_H - 2), Color8(0, 0, 40))
	draw_string(f, Vector2(6, 13), "%d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(255, 240, 120))
	draw_string(small, Vector2(6, 27), "BALL %d/3   x%d   HIGH %d" % [mini(ball_no, 3), mult, high], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(150, 200, 255))
	var rk: String = T.ranks[rank]
	var w := f.get_string_size(rk, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(f, Vector2(size.x - w - 6, 13), rk, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(255, 210, 60))
	if save_t > 0.0 and state == "play":
		draw_string(small, Vector2(size.x - 70, 27), "BALL SAVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(120, 255, 140))
	if msg_t > 0.0 and msg != "":
		var mw := minf(small.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12, size.x - 8)
		var mr := Rect2((size.x - mw) / 2, HUD_H + 150, mw, 18)
		draw_rect(mr, Color(0, 0, 0, 0.75))
		draw_string(small, mr.position + Vector2(6, 13), msg, HORIZONTAL_ALIGNMENT_LEFT, mw - 12, 11, Color8(255, 255, 200))


func _sfx(preferred: String, fallback: String, vol := 0.0, pitch := 1.0) -> void:
	if ResourceLoader.exists("res://audio/sfx/%s.ogg" % preferred):
		Audio.sfx(preferred, vol, pitch)
	else:
		Audio.sfx(fallback, vol, pitch)


## Tests / attract mode: launch and keep flipping whenever the ball comes near the flippers.
func autoplay(o: Node, secs := 14.0) -> void:
	auto = true
	plunge = 0.85
	_launch()
	var t := 0.0
	var hold := 0.0
	while t < secs and is_inside_tree():
		# tap (don't cradle): flip as the ball drops onto a flipper, then let go
		var dt: float = o.get_process_delta_time()
		hold -= dt
		if hold <= -0.25 and state == "play" and ball.y > 312.0 and vel.y > 0.0:
			hold = 0.14
			left_on = ball.x < 128.0
			right_on = ball.x >= 128.0
		elif hold <= 0.0:
			left_on = false
			right_on = false
		if state == "plunge":
			plunge = 0.9
			_launch()
		await o.get_tree().process_frame
		t += o.get_process_delta_time()
