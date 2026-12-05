class_name BugSweeper
extends Control
## Easter egg: a mine-sweeping style mini game, but you're sweeping for bugs.
## Left click reveals, right click flags. Classic 9x9 raised-button grid.

const N := 9
const BUGS := 10
const CELL := 20
const TOP := 28

var desktop: Desktop
var grid: Array = []        # -1 bug, else neighbour count
var shown: Array = []
var flags: Array = []
var over := false
var first := true
var face: Button
var info: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(N * CELL + 12, TOP + N * CELL + 8)
	# Fill the window content so origin math always has a real size.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face = Button.new()
	face.text = ":-)"
	face.size = Vector2(40, 22)
	face.focus_mode = Control.FOCUS_NONE
	face.pressed.connect(_reset)
	add_child(face)
	info = WinTheme.label("")
	info.position = Vector2(4, 6)
	add_child(info)
	_reset()
	# Size may settle one frame after the window mounts.
	resized.connect(_layout_chrome)
	call_deferred("_layout_chrome")


func _layout_chrome() -> void:
	if face:
		face.position = Vector2((size.x - 40.0) * 0.5, 2.0)
	queue_redraw()


func _reset() -> void:
	grid.clear()
	shown.clear()
	flags.clear()
	for i in N * N:
		grid.append(0)
		shown.append(false)
		flags.append(false)
	over = false
	first = true
	if face:
		face.text = ":-)"
	if info:
		info.text = "%d" % BUGS
	_layout_chrome()


func _plant(safe: int) -> void:
	var placed := 0
	while placed < BUGS:
		var i := randi() % (N * N)
		if grid[i] == -1 or i == safe:
			continue
		grid[i] = -1
		placed += 1
	for i in N * N:
		if grid[i] == -1:
			continue
		var c := 0
		for n in _nb(i):
			if grid[n] == -1:
				c += 1
		grid[i] = c


func _nb(i: int) -> Array:
	var out: Array = []
	var x := i % N
	var y := int(i / float(N))
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx: int = x + dx
			var ny: int = y + dy
			if nx >= 0 and ny >= 0 and nx < N and ny < N:
				out.append(ny * N + nx)
	return out


func _origin() -> Vector2:
	var w := maxf(size.x, float(N * CELL + 8))
	return Vector2((w - N * CELL) * 0.5, TOP)


func _draw_raised(r: Rect2) -> void:
	# Classic PANES raised button — explicit lines so a 20px cell always reads as a grid.
	draw_rect(r, WinTheme.FACE)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), WinTheme.LIGHT)
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), WinTheme.LIGHT)
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 1)), WinTheme.LIGHT2)
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(1, r.size.y - 2)), WinTheme.LIGHT2)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), WinTheme.DARK)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), WinTheme.DARK)
	draw_rect(Rect2(r.position + Vector2(1, r.size.y - 2), Vector2(r.size.x - 2, 1)), WinTheme.SHADOW)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 2, 1), Vector2(1, r.size.y - 2)), WinTheme.SHADOW)


func _draw_sunken_frame(r: Rect2) -> void:
	draw_rect(r, WinTheme.SHADOW)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), WinTheme.SHADOW)
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), WinTheme.SHADOW)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), WinTheme.LIGHT)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), WinTheme.LIGHT)
	draw_rect(r.grow(-2), WinTheme.FACE)


func _draw() -> void:
	var o := _origin()
	_draw_sunken_frame(Rect2(o - Vector2(3, 3), Vector2(N * CELL + 6, N * CELL + 6)))
	var f := WinTheme.font("ui_bold")
	var cols := [Color8(0, 0, 255), Color8(0, 128, 0), Color8(255, 0, 0), Color8(0, 0, 128), Color8(128, 0, 0),
		Color8(0, 128, 128), Color8(0, 0, 0), Color8(128, 128, 128)]
	for i in N * N:
		var cx := i % N
		var cy := int(i / float(N))
		var r := Rect2(o + Vector2(cx * CELL, cy * CELL), Vector2(CELL, CELL))
		if shown[i]:
			draw_rect(r, Color8(192, 192, 192))
			draw_rect(r, Color8(128, 128, 128), false, 1.0)
			if grid[i] == -1:
				# Little bug: body + antenna
				draw_rect(Rect2(r.position + Vector2(5, 6), Vector2(10, 8)), Color8(200, 0, 0))
				draw_rect(Rect2(r.position + Vector2(7, 4), Vector2(2, 3)), Color8(0, 0, 0))
				draw_rect(Rect2(r.position + Vector2(11, 4), Vector2(2, 3)), Color8(0, 0, 0))
			elif grid[i] > 0:
				draw_string(f, r.position + Vector2(6, 14), str(grid[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cols[grid[i] - 1])
		else:
			_draw_raised(r)
			if flags[i]:
				draw_rect(Rect2(r.position + Vector2(8, 4), Vector2(2, 11)), Color8(0, 0, 0))
				draw_rect(Rect2(r.position + Vector2(10, 4), Vector2(6, 5)), Color8(255, 0, 0))


func _gui_input(event: InputEvent) -> void:
	if over or not (event is InputEventMouseButton and event.pressed):
		return
	var p: Vector2 = (event.position - _origin()) / float(CELL)
	if p.x < 0.0 or p.y < 0.0 or p.x >= N or p.y >= N:
		return
	var i := int(p.y) * N + int(p.x)
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if not shown[i]:
			flags[i] = not flags[i]
			Audio.sfx("click", -8.0)
	elif event.button_index == MOUSE_BUTTON_LEFT and not flags[i]:
		if first:
			_plant(i)
			first = false
		_reveal(i)
		Audio.sfx("click", -10.0)
		if grid[i] == -1:
			over = true
			face.text = "X-("
			for k in N * N:
				if grid[k] == -1:
					shown[k] = true
			Audio.sfx("error", -6.0)
		else:
			var left := 0
			for k in N * N:
				if not shown[k] and grid[k] != -1:
					left += 1
			if left == 0:
				over = true
				face.text = "B-)"
				Audio.sfx("success")
				if desktop:
					desktop.msgbox("Bug Sweeper", "You found all the bugs!\n\nIf only real work were this easy.", "info")
	var fl := 0
	for k in N * N:
		if flags[k]:
			fl += 1
	info.text = "%d" % (BUGS - fl)
	queue_redraw()


func _reveal(i: int) -> void:
	if shown[i]:
		return
	shown[i] = true
	if grid[i] == 0:
		for n in _nb(i):
			if not flags[n]:
				_reveal(n)
