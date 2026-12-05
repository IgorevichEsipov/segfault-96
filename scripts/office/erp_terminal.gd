class_name ErpTerminal
extends Control
## MERIDIAN ERP/3: the 1971 ledger console in the server closet. From Day 4, a Lead Developer
## can run "micro-transaction" batches (salami slicing) into a retirement account.
## Every batch raises AUDIT RISK; at 100% you're fired and the fund is seized. You stand at the
## console in plain view, so the top of the screen stays clear to watch for Mr. Kowalski.
## Money moved today only clears at 5 PM (when you submit the day's last ticket).

signal closed

const GREEN := Color(0.3, 1.0, 0.45)
const DIM := Color(0.12, 0.5, 0.2)
const AMBER := Color(1.0, 0.75, 0.25)
const RED := Color(1.0, 0.35, 0.3)
const PANEL := Rect2(36, 150, 568, 318)

## id, verb, description, [min $, max $], audit risk %, batch seconds
const ACTIONS := [
	["skim", "SKIM", "fractions of a cent off every payroll line", [250, 450], 4.0, 3.0],
	["round", "ROUND", "vendor invoices down to the nearest dollar", [1200, 2400], 10.0, 3.5],
	["siphon", "SIPHON", "the dormant ARCHIVE account (once a day)", [6000, 11000], 24.0, 4.5],
	["probe", "PROBE", "ARCHIVE host path (basement route; once)", [0, 0], 6.0, 4.0],
	["scrub", "SCRUB", "the audit log (uses 1 floppy disk)", [0, 0], -18.0, 5.0],
]

var office: Node
var sel := 0
var log_lines: Array = []       # [text, color]
var batch := {}                 # {id, t, total, lines, shown}
var _t := 0.0
var _type_t := 0.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_STOP
	rng.randomize()
	Audio.sfx("click")
	_log("MERIDIAN ERP/3 (C) 1971 MERIDIAN BUSINESS SYSTEMS", DIM)
	_log("LOGIN: GARY   PASSWORD: ********   (%s)" % ("you never needed the sticky note" if Hero.stat("hack") >= 5 else "it's on a sticky note"), DIM)
	_log("LEDGERS ONLINE: GENERAL  PAYROLL  VENDORS  ARCHIVE", DIM)
	if float(office.erp_pending) > 0.0:
		_log("TODAY'S TRANSFERS PENDING: $%s (clears at 5:00 PM)" % money(office.erp_pending), GREEN)
	_log("READY.", GREEN)


static func money(v: float) -> String:
	var s := str(int(round(v)))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


func _log(t: String, c := GREEN) -> void:
	log_lines.append([t, c])
	while log_lines.size() > 7:
		log_lines.pop_front()


## Audit risk a batch would add right now (repeat runs on the same day are noticed faster;
## Tool Upgrades make your scripts tidier).
func risk_of(i: int) -> float:
	var a: Array = ACTIONS[i]
	var r: float = a[4]
	if r <= 0.0:
		return r
	var uses := int(office.erp_uses.get(a[0], 0))
	return r * (1.0 + 0.5 * uses) * (1.0 - 0.15 * Progress.rank("tools")) * Hero.hack_risk_mult()


func can_run(i: int) -> String:
	var id: String = ACTIONS[i][0]
	if id == "siphon" and int(office.erp_uses.get("siphon", 0)) > 0:
		return "ARCHIVE LOCKED UNTIL TOMORROW"
	if id == "probe" and int(office.erp_uses.get("probe", 0)) > 0:
		return "PROBE ALREADY RAN"
	if id == "probe" and Hero.stat("hack") < 3 and Progress.rank("tools") < 1:
		return "ACCESS LEVEL TOO LOW (need hack skill or Tool Upgrades)"
	if id == "scrub" and int(office.items.floppy) <= 0:
		return "NO FLOPPY DISK"
	if id == "scrub" and float(office.audit) <= 0.0:
		return "LOG ALREADY CLEAN"
	return ""


func run(i: int) -> void:
	if not batch.is_empty() or office.state != "erp":
		return
	var why := can_run(i)
	if why != "":
		Audio.sfx("vend_beep", -6.0, 0.7)
		_log("?ERR: " + why, RED)
		return
	var a: Array = ACTIONS[i]
	var secs: float = float(a[5]) / Progress.speed_mult()
	if office.effects.has("coffee"):
		secs *= 0.75
	batch = {"i": i, "t": 0.0, "total": secs, "lines": _batch_lines(a[0]), "shown": 0}
	_log("> RUN %s.BAT" % a[1], AMBER)
	if a[0] == "scrub":
		office.items.floppy = int(office.items.floppy) - 1


func _batch_lines(id: String) -> Array:
	var names := ["LINDA", "GARY", "PRIYA", "FRANK", "STEVE", "EARL", "KOWALSKI"]
	var out := []
	match id:
		"skim":
			for k in 4:
				var n: String = names[rng.randi() % names.size()]
				var amt := rng.randf_range(400, 1900)
				out.append("TXN %06d PAYROLL/%-8s %8.4f -> %8.2f  +0.%04d" % [rng.randi_range(1000, 999999), n, amt, floorf(amt * 100) / 100,
					rng.randi_range(10, 99)])
		"round":
			for v in ["ACME TONER", "COFFEE SVC", "FAX REPAIR", "CARPET CO"]:
				out.append("INV %05d %-10s $%7.2f -> $%d.00" % [rng.randi_range(10000, 99999), v, rng.randf_range(80, 900),
					rng.randi_range(80, 900)])
		"siphon":
			out = ["ARCHIVE BALANCE: $9,999,999.99 (UNCHANGED SINCE 1971)",
				"ARCHIVE PAYEES: 214   STATUS: RETAINED",
				"PAYEE 215: DEV   STATUS: PENDING",
				"AUTHORIZED BY: K."]
		"probe":
			out = ["NSLOOKUP ARCHIVE.HOST ...",
				"HOST = /basement/retention",
				"GATE = 1971",
				"STATUS = humming (214 sockets open)"]
		"scrub":
			out = ["MOUNT A:  ... OK", "OVERWRITE AUDIT.LOG  ... 37%", "OVERWRITE AUDIT.LOG  ... 81%", "AUDIT.LOG: 0 BYTES"]
	return out


func _finish() -> void:
	var a: Array = ACTIONS[batch.i]
	var id: String = a[0]
	var risk := risk_of(batch.i)
	batch = {}
	if id == "scrub":
		office.erp_audit(risk)
		_log("AUDIT LOG SCRUBBED. RISK %+d%%" % int(risk), GREEN)
		Audio.sfx("disk")
		return
	if id == "probe":
		office.erp_uses[id] = int(office.erp_uses.get(id, 0)) + 1
		office.erp_audit(risk)
		_log("PROBE OK. PATH WRITTEN TO NOTES.TXT", AMBER)
		Audio.sfx("glitch", -8.0, 0.85)
		if office.basement:
			office.basement.from_probe()
		return
	var range_v: Array = a[3]
	var amt := rng.randf_range(float(range_v[0]), float(range_v[1])) * Hero.hack_payout_mult()
	office.erp_uses[id] = int(office.erp_uses.get(id, 0)) + 1
	office.erp_pending = float(office.erp_pending) + amt
	_log("BATCH OK  +$%s  -> ACCT 0401-DEV-RTRMNT" % money(amt), GREEN)
	Audio.sfx("pager", -10.0, 1.4)
	if id == "siphon":
		Audio.sfx("glitch", -10.0, 0.6)
		_log("THE ARCHIVE NOTICED. IT DOES NOT MIND. YET.", AMBER)
	office.erp_audit(risk)


## The boss walked in on you (or you were dragged away): the batch is dropped.
func abort(why: String) -> void:
	if not batch.is_empty():
		batch = {}
	_log("*** SESSION TERMINATED: %s ***" % why, RED)
	close()


func close() -> void:
	if not is_inside_tree():
		return
	Audio.sfx("click", -6.0)
	closed.emit()
	queue_free()


func _process(delta: float) -> void:
	_t += delta
	if not batch.is_empty():
		batch.t += delta
		var n := int(batch.t / batch.total * (batch.lines.size() + 1))
		while batch.shown < mini(n, batch.lines.size()):
			_log(batch.lines[batch.shown], DIM)
			batch.shown += 1
		_type_t -= delta
		if _type_t <= 0.0:
			_type_t = rng.randf_range(0.06, 0.16)
			Audio.keyboard(KEY_A + rng.randi() % 26, -9.0)
		if batch.t >= batch.total:
			_finish()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if office.state != "erp":
		return
	var used := true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_4:
		sel = event.keycode - KEY_1
		run(sel)
	elif event.is_action_pressed("move_up"):
		sel = (sel + ACTIONS.size()) % (ACTIONS.size() + 1)
		Audio.sfx("click", -12.0)
	elif event.is_action_pressed("move_down"):
		sel = (sel + 1) % (ACTIONS.size() + 1)
		Audio.sfx("click", -12.0)
	elif event.is_action_pressed("interact"):
		if sel >= ACTIONS.size():
			if batch.is_empty():
				close()
		else:
			run(sel)
	elif event.is_action_pressed("cancel"):
		if batch.is_empty():
			close()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var row := _row_at(event.position)
		if row >= 0:
			sel = row
			if row >= ACTIONS.size():
				if batch.is_empty():
					close()
			else:
				run(row)
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()


func _row_y(i: int) -> float:
	return PANEL.position.y + 96 + i * 17


func _row_at(p: Vector2) -> int:
	for i in ACTIONS.size() + 1:
		if p.y >= _row_y(i) - 12 and p.y < _row_y(i) + 5 and p.x > PANEL.position.x and p.x < PANEL.end.x:
			return i
	return -1


func _draw() -> void:
	var f := WinTheme.font("mono")
	var x := PANEL.position.x + 12
	draw_rect(PANEL.grow(4), Color(0.35, 0.36, 0.33))
	draw_rect(PANEL, Color(0.01, 0.04, 0.02, 0.96))
	var y := PANEL.position.y + 16
	draw_string(f, Vector2(x, y), "MERIDIAN ERP/3   LEDGER CONSOLE   TTY04 (SERVER CLOSET)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GREEN)
	y += 8
	draw_rect(Rect2(x, y, PANEL.size.x - 24, 1), DIM)
	y += 16
	var fund: float = float(Game.save.get("retirement", 0.0))
	draw_string(f, Vector2(x, y), "RETIREMENT FUND (ACCT 0401-DEV): $%s" % money(fund), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GREEN)
	draw_string(f, Vector2(x + 330, y), "TODAY: +$%s" % money(office.erp_pending), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, AMBER)
	y += 18
	var au: float = office.audit
	var ac := GREEN.lerp(RED, clampf(au / 100.0, 0, 1))
	draw_string(f, Vector2(x, y), "AUDIT RISK", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ac)
	var bar := Rect2(x + 90, y - 9, 300, 10)
	draw_rect(bar, Color(0, 0.12, 0.04))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(au / 100.0, 0, 1), bar.size.y)), ac)
	draw_string(f, Vector2(bar.end.x + 8, y), "%d%%" % int(au), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ac)
	y += 14
	draw_string(f, Vector2(x, y), "100% = AUDITED: YOU'RE FIRED AND EVERY CENT IS SEIZED.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
	for i in ACTIONS.size() + 1:
		var ry := _row_y(i)
		var on := i == sel
		var col := GREEN
		var txt := ""
		if i < ACTIONS.size():
			var a: Array = ACTIONS[i]
			var r := risk_of(i)
			var gain: String = ("~$%s" % money((float(a[3][0]) + float(a[3][1])) * 0.5)) if float(a[3][1]) > 0.0 else "      "
			txt = "[%d] %-6s %-44s %8s  RISK %+3d%%" % [i + 1, a[1], a[2], gain, int(round(r))]
			if can_run(i) != "":
				col = DIM
		else:
			txt = "[%s] LOG OFF" % Controls.key_name("cancel")
		if on:
			draw_rect(Rect2(x - 4, ry - 11, PANEL.size.x - 16, 15), Color(0.1, 0.45, 0.18))
			col = Color(0.85, 1, 0.85)
		draw_string(f, Vector2(x, ry), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
	y = _row_y(ACTIONS.size()) + 12
	draw_rect(Rect2(x, y, PANEL.size.x - 24, 1), DIM)
	y += 14
	for l in log_lines:
		draw_string(f, Vector2(x, y), str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, l[1])
		y += 13
	if not batch.is_empty():
		var frac: float = clampf(batch.t / batch.total, 0, 1)
		var pr := Rect2(PANEL.end.x - 150, PANEL.position.y + 6, 136, 10)
		draw_rect(pr, Color(0, 0.12, 0.04))
		draw_rect(Rect2(pr.position, Vector2(pr.size.x * frac, pr.size.y)), AMBER)
	elif int(_t * 2.0) % 2 == 0:
		draw_rect(Rect2(x, y - 9, 7, 10), GREEN)
