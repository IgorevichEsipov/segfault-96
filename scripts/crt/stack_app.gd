class_name StackApp
extends Control
## STACK OVERFLOW - a falling-block puzzle on the office CRT (an original design).
## Code blocks (3- and 5-cell pieces, each a file type) drop into a narrow 8x16 build queue.
## Fill a row and it COMPILES (clears). Some blocks carry a BUG (red): a full row with a bug fixes
## the bug on the first compile and only clears on the next. Every 8 rows the deadline moves up
## and blocks fall faster. Reach the top and the stack overflows.
## Left/Right (A/D) move, Up (W) rotates, Down (S) drops faster, Space slams it down.

const COLS := 8
const ROWS := 16
const CELL := 16
const SHAPES := {
	"C": [[0, 0], [1, 0], [2, 0]],                          # a line of 3
	"H": [[0, 0], [1, 0], [0, 1]],                          # a corner
	"BAS": [[0, 0], [2, 0], [0, 1], [1, 1], [2, 1]],        # a cup
	"EXE": [[0, 0], [1, 0], [0, 1], [1, 1], [0, 2]],        # a block with a tail
	"DLL": [[1, 0], [0, 1], [1, 1], [2, 1], [1, 2]],        # a plus
	"TXT": [[0, 0], [0, 1], [1, 1], [1, 2], [2, 2]],        # a staircase
}
const COLORS := {"C": Color8(90, 200, 255), "H": Color8(255, 200, 60), "BAS": Color8(120, 230, 120),
	"EXE": Color8(255, 120, 200), "DLL": Color8(180, 140, 255), "TXT": Color8(240, 240, 240)}
const BUG_COL := Color8(230, 40, 40)

var desktop: Desktop
var grid: Array = []                 # ROWS x COLS: "" empty, else {"k": kind, "bug": bool}
var piece := {}                      # {k, cells: [[x,y]...] relative, x, y, bug_idx}
var next_k := ""
var fall_t := 0.0
var score := 0
var rows_compiled := 0
var level := 1
var over := false
var flash_rows: Array = []
var flash_t := 0.0
var msg := ""
var msg_t := 0.0
var high := 0
var auto := false
var rng := RandomNumberGenerator.new()
var _keys := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	rng.randomize()
	high = int(Game.meta.get("stack_high", 0))
	_reset()
	call_deferred("grab_focus")


func _reset() -> void:
	grid = []
	for y in ROWS:
		var row := []
		row.resize(COLS)
		row.fill("")
		grid.append(row)
	score = 0
	rows_compiled = 0
	level = 1
	over = false
	next_k = _rand_kind()
	_spawn()
	_say("Build queue open. Compile some rows.", 2.5)


func _rand_kind() -> String:
	var ks := SHAPES.keys()
	return ks[rng.randi() % ks.size()]


func _spawn() -> void:
	var k := next_k
	next_k = _rand_kind()
	var cells: Array = SHAPES[k].duplicate(true)
	var bug := -1
	if rng.randf() < 0.12 + 0.03 * level:
		bug = rng.randi() % cells.size()
	piece = {"k": k, "cells": cells, "x": COLS / 2 - 1, "y": 0, "bug": bug}
	if not _fits(piece.cells, piece.x, piece.y):
		over = true
		Audio.sfx("error")
		if score > high:
			high = score
			Game.meta.stack_high = score
			Game.save_game()
		_say("STACK OVERFLOW!  %d rows compiled.  Space to try again." % rows_compiled, 999.0)


func _fits(cells: Array, px: int, py: int) -> bool:
	for c in cells:
		var x: int = px + int(c[0])
		var y: int = py + int(c[1])
		if x < 0 or x >= COLS or y >= ROWS:
			return false
		if y >= 0 and typeof(grid[y][x]) == TYPE_DICTIONARY:
			return false
	return true


func _rotated(cells: Array) -> Array:
	var out := []
	var max_y := 0
	for c in cells:
		max_y = maxi(max_y, int(c[1]))
	for c in cells:
		out.append([max_y - int(c[1]), int(c[0])])        # 90 degrees clockwise
	return out


func move(dx: int) -> bool:
	if over or _fits(piece.cells, piece.x + dx, piece.y) == false:
		return false
	piece.x += dx
	Audio.keyboard(KEY_A, -14.0)
	return true


func rotate() -> bool:
	if over:
		return false
	var r := _rotated(piece.cells)
	for kick in [0, -1, 1, -2, 2]:                          # nudge off the walls if needed
		if _fits(r, piece.x + kick, piece.y):
			piece.cells = r
			piece.x += kick
			Audio.keyboard(KEY_W, -12.0)
			return true
	return false


func drop_step() -> bool:
	if over:
		return false
	if _fits(piece.cells, piece.x, piece.y + 1):
		piece.y += 1
		return true
	_lock()
	return false


func slam() -> void:
	while not over and drop_step():
		pass


func _lock() -> void:
	for i in piece.cells.size():
		var c: Array = piece.cells[i]
		var y: int = piece.y + int(c[1])
		var x: int = piece.x + int(c[0])
		if y >= 0:
			grid[y][x] = {"k": piece.k, "bug": i == int(piece.bug)}
	Audio.sfx("disk", -10.0)
	_compile()
	if not over:
		_spawn()


func _compile() -> void:
	var cleared := 0
	var fixed := 0
	var y := ROWS - 1
	while y >= 0:
		var full := true
		for x in COLS:
			if typeof(grid[y][x]) != TYPE_DICTIONARY:
				full = false
				break
		if not full:
			y -= 1
			continue
		var had_bug := false
		for x in COLS:
			if grid[y][x].bug:
				had_bug = true
				grid[y][x].bug = false                 # first compile finds the bug and fixes it
		if had_bug:
			fixed += 1
			flash_rows.append(y)
			y -= 1
			continue
		grid.remove_at(y)                              # clean build: the row compiles away
		var row := []
		row.resize(COLS)
		row.fill("")
		grid.insert(0, row)
		cleared += 1
	if fixed > 0:
		flash_t = 0.4
		_say("BUG FIXED. Compile that row again.", 1.6)
		Audio.sfx("error", -8.0, 1.3)
	if cleared > 0:
		rows_compiled += cleared
		score += 100 * cleared * cleared * level
		Audio.sfx("success", -6.0, 1.0 + cleared * 0.1)
		_say(["", "COMPILED", "2 ROWS COMPILED!", "3 ROWS! ZERO WARNINGS!", "4+ ROWS! SHIP IT!"][mini(cleared, 4)], 1.4)
		if rows_compiled >= 10:
			Achievements.unlock("stack_compile10")
		var lv := 1 + rows_compiled / 8
		if lv > level:
			level = lv
			_say("DEADLINE MOVED UP. Level %d." % level, 2.0)


func _say(t: String, secs: float) -> void:
	msg = t
	msg_t = secs


func _fall_interval() -> float:
	return maxf(0.08, 0.7 - 0.06 * (level - 1))


func _process(delta: float) -> void:
	msg_t -= delta
	flash_t = maxf(0.0, flash_t - delta)
	if flash_t <= 0.0:
		flash_rows.clear()
	if not auto and has_focus():
		_handle_keys()
	if not over and not auto:
		fall_t += delta * (6.0 if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) else 1.0)
		if fall_t >= _fall_interval():
			fall_t = 0.0
			drop_step()
	queue_redraw()


func _handle_keys() -> void:
	var held := {
		"left": Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A),
		"right": Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D),
		"rot": Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W),
		"slam": Input.is_key_pressed(KEY_SPACE),
	}
	for k in held:
		var was: bool = _keys.get(k, false)
		if held[k] and not was:
			if over:
				if k == "slam":
					_reset()
			else:
				match k:
					"left": move(-1)
					"right": move(1)
					"rot": rotate()
					"slam": slam()
		_keys[k] = held[k]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		grab_focus()
		accept_event()


# ------------------------------------------------------------------ drawing
func _board_origin() -> Vector2:
	return Vector2(10, 30)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color8(0, 0, 120))                     # DOS-IDE blue
	var f := WinTheme.font("ui_bold")
	var mono := WinTheme.font("mono")
	draw_string(f, Vector2(10, 18), "STACK OVERFLOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(255, 255, 80))
	var o := _board_origin()
	var board := Rect2(o, Vector2(COLS * CELL, ROWS * CELL))
	draw_rect(board.grow(2), Color8(170, 170, 170))
	draw_rect(board, Color8(0, 0, 50))
	for y in ROWS:
		for x in COLS:
			var cell = grid[y][x]
			if typeof(cell) == TYPE_DICTIONARY:
				var col: Color = BUG_COL if cell.bug else COLORS[cell.k]
				if y in flash_rows and int(flash_t * 20) % 2 == 0:
					col = Color(1, 1, 1)
				_block(o + Vector2(x, y) * CELL, col, cell.bug)
	if not over and not piece.is_empty():
		# ghost: where it will land
		var gy: int = piece.y
		while _fits(piece.cells, piece.x, gy + 1):
			gy += 1
		for c in piece.cells:
			var gp := o + Vector2(piece.x + int(c[0]), gy + int(c[1])) * CELL
			draw_rect(Rect2(gp + Vector2(2, 2), Vector2(CELL - 4, CELL - 4)), Color(1, 1, 1, 0.18), false, 1.0)
		for i in piece.cells.size():
			var c: Array = piece.cells[i]
			if piece.y + int(c[1]) >= 0:
				_block(o + Vector2(piece.x + int(c[0]), piece.y + int(c[1])) * CELL,
					BUG_COL if i == int(piece.bug) else COLORS[piece.k], i == int(piece.bug))
	# side panel
	var sx := o.x + COLS * CELL + 14
	draw_string(mono, Vector2(sx, o.y + 10), "NEXT FILE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(200, 200, 255))
	draw_string(f, Vector2(sx, o.y + 24), "." + next_k, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLORS.get(next_k, Color.WHITE))
	for c in SHAPES.get(next_k, []):
		_block(Vector2(sx, o.y + 32) + Vector2(int(c[0]), int(c[1])) * 12, COLORS[next_k], false, 12)
	var info := [["SCORE", str(score)], ["COMPILED", str(rows_compiled)], ["LEVEL", str(level)], ["BEST", str(high)]]
	for i in info.size():
		draw_string(mono, Vector2(sx, o.y + 92 + i * 30), info[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(200, 200, 255))
		draw_string(f, Vector2(sx, o.y + 106 + i * 30), info[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(255, 255, 255))
	draw_string(mono, Vector2(sx, o.y + 222), "RED = BUG", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, BUG_COL)
	draw_string(mono, Vector2(sx, o.y + 236), "compile x2", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(200, 200, 255))
	if msg_t > 0.0 and msg != "":
		var mw := minf(f.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12, size.x - 8)
		var mr := Rect2((size.x - mw) / 2, o.y + ROWS * CELL * 0.4, mw, 18)
		draw_rect(mr, Color(0, 0, 0, 0.8))
		draw_string(f, mr.position + Vector2(6, 13), msg, HORIZONTAL_ALIGNMENT_LEFT, mw - 12, 11, Color8(255, 255, 120))


func _block(p: Vector2, col: Color, bug: bool, s := CELL) -> void:
	draw_rect(Rect2(p, Vector2(s, s)), col.darkened(0.45))
	draw_rect(Rect2(p + Vector2(1, 1), Vector2(s - 2, s - 2)), col)
	draw_rect(Rect2(p + Vector2(1, 1), Vector2(s - 2, 2)), col.lightened(0.4))
	draw_rect(Rect2(p + Vector2(1, s - 3), Vector2(s - 2, 2)), col.darkened(0.25))
	if bug and s >= CELL:
		var c := p + Vector2(s, s) / 2.0
		draw_circle(c, 3.0, Color8(40, 0, 0))
		for k in [-1, 1]:
			draw_line(c + Vector2(k * 2, -1), c + Vector2(k * 5, -4), Color8(40, 0, 0), 1.0)
			draw_line(c + Vector2(k * 2, 1), c + Vector2(k * 5, 4), Color8(40, 0, 0), 1.0)


# ------------------------------------------------------------------ tests / attract mode
## A simple bot: for each piece, try every rotation and column, keep the placement with the lowest
## stack and fewest holes, then slam it down.
func autoplay(o: Node, pieces := 40) -> void:
	auto = true
	for n in pieces:
		if over or not is_inside_tree():
			break
		var best := {"score": INF}
		var cells: Array = piece.cells
		for r in 4:
			for x in range(-2, COLS + 1):
				if not _fits(cells, x, piece.y):
					continue
				var y: int = piece.y
				while _fits(cells, x, y + 1):
					y += 1
				var sc := _eval(cells, x, y)
				if sc < best.score:
					best = {"score": sc, "cells": cells.duplicate(true), "x": x}
			cells = _rotated(cells)
		if best.has("cells"):
			piece.cells = best.cells
			piece.x = best.x
		slam()
		await o.get_tree().process_frame
	auto = false


func _eval(cells: Array, px: int, py: int) -> float:
	var occ := {}
	for c in cells:
		occ[Vector2i(px + int(c[0]), py + int(c[1]))] = true
	var full_rows := 0
	var holes := 0
	var heights := []
	for x in COLS:
		var seen := false
		var h := 0
		for y in ROWS:
			var filled: bool = typeof(grid[y][x]) == TYPE_DICTIONARY or occ.has(Vector2i(x, y))
			if filled and not seen:
				seen = true
				h = ROWS - y
			elif seen and not filled:
				holes += 1
		heights.append(h)
	var aggregate := 0
	var bumpy := 0
	for x in COLS:
		aggregate += int(heights[x])
		if x > 0:
			bumpy += absi(int(heights[x]) - int(heights[x - 1]))
	for y in ROWS:
		var full := true
		for x in COLS:
			if not (typeof(grid[y][x]) == TYPE_DICTIONARY or occ.has(Vector2i(x, y))):
				full = false
				break
		if full:
			full_rows += 1
	return aggregate * 0.5 + holes * 3.5 + bumpy * 0.35 - full_rows * 7.0
