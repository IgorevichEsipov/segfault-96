class_name NewWeekWindow
extends Control
## New Week setup: choose your developer (portrait, bio, stat bars, perk) and a difficulty, then
## clock in. Locked developers show as silhouettes with how to unlock them; ??? is a future slot.

var sel := "dev"
var mode := "week"        # week | quick | daily
var diff := "developer"
var tiles := {}
var big: TextureRect
var name_l: Label
var title_l: Label
var bio_l: Label
var perk_l: RichTextLabel
var bars: StatBars
var diff_desc: Label
var diff_btns := {}
var start_btn: Button


func _ready() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.size = size
	add_child(dim)
	var titles := {"week": "Start New Game - Who's clocking in?", "quick": "Quick Shift - one bug, five minutes",
		"daily": "Daily Standup - today's puzzle, same for everyone"}
	var w := WinWindow.new(str(titles.get(mode, titles.week)), Rect2(14, 12, 612, 456), "computer")
	w.set_closable(false)
	add_child(w)
	var c := w.content
	# --- roster tiles
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(8, 8)
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	c.add_child(grid)
	var first: Button = null
	for h in Hero.data().roster:
		var hid: String = h
		var b := Button.new()
		b.custom_minimum_size = Vector2(92, 108)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var unlocked := Hero.is_unlocked(hid)
		var tex := _portrait(hid)
		b.icon = tex
		b.text = Hero.info(hid).name if unlocked or not Hero.info(hid).has("unlock") else "LOCKED"
		if not unlocked:
			b.add_theme_color_override("icon_normal_color", Color(0.2, 0.17, 0.26))     # a dark ghost of him
			b.add_theme_color_override("icon_hover_color", Color(0.3, 0.25, 0.38))
			b.add_theme_color_override("icon_focus_color", Color(0.3, 0.25, 0.38))
			b.add_theme_color_override("icon_pressed_color", Color(0.2, 0.17, 0.26))
		b.pressed.connect(func(): _select(hid); Audio.sfx("click", -6.0))
		b.focus_entered.connect(func(): _select(hid))
		grid.add_child(b)
		tiles[hid] = b
		if first == null:
			first = b
	# --- detail panel
	var px := 306.0
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", WinTheme.box("sunken", WinTheme.SHADOW, 2))
	frame.position = Vector2(px, 8)
	frame.size = Vector2(100, 100)
	c.add_child(frame)
	big = TextureRect.new()
	big.position = Vector2(px + 2, 10)
	big.size = Vector2(96, 96)
	big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big.stretch_mode = TextureRect.STRETCH_SCALE
	c.add_child(big)
	name_l = WinTheme.label("", "ui_bold")
	name_l.add_theme_font_size_override("font_size", 22)
	name_l.position = Vector2(px + 112, 6)
	c.add_child(name_l)
	title_l = WinTheme.label("", "ui", WinTheme.SHADOW)
	title_l.position = Vector2(px + 112, 30)
	c.add_child(title_l)
	bars = StatBars.new()
	bars.position = Vector2(px + 112, 48)
	bars.size = Vector2(170, 60)
	c.add_child(bars)
	bio_l = WinTheme.label("")
	bio_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bio_l.position = Vector2(px, 114)
	bio_l.size = Vector2(288, 56)
	c.add_child(bio_l)
	perk_l = RichTextLabel.new()          # ability / weakness / vice
	perk_l.bbcode_enabled = true
	perk_l.scroll_active = false
	perk_l.add_theme_font_override("normal_font", WinTheme.font("ui"))
	perk_l.add_theme_font_override("bold_font", WinTheme.font("ui_bold"))
	perk_l.add_theme_font_size_override("normal_font_size", 11)
	perk_l.add_theme_font_size_override("bold_font_size", 11)
	perk_l.add_theme_color_override("default_color", WinTheme.DARK)
	perk_l.add_theme_constant_override("line_separation", 1)
	perk_l.position = Vector2(px, 170)
	perk_l.size = Vector2(290, 124)
	c.add_child(perk_l)
	# --- difficulty
	var sep := ColorRect.new()
	sep.color = WinTheme.SHADOW
	sep.position = Vector2(8, 300)
	sep.size = Vector2(c.size.x - 16, 1)
	c.add_child(sep)
	var dl := WinTheme.label("Difficulty", "ui_bold")
	dl.position = Vector2(8, 306)
	c.add_child(dl)
	var group := ButtonGroup.new()
	var dx := 8.0
	for d in Hero.data().difficulties:
		var did: String = d.id
		var db := Button.new()
		db.text = d.name
		db.toggle_mode = true
		db.button_group = group
		db.position = Vector2(dx, 324)
		db.size = Vector2(142, 24)
		db.pressed.connect(func(): _set_diff(did); Audio.sfx("click", -6.0))
		c.add_child(db)
		diff_btns[did] = db
		dx += 148
	diff_desc = WinTheme.label("")
	diff_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diff_desc.position = Vector2(8, 354)
	diff_desc.size = Vector2(c.size.x - 16, 40)
	c.add_child(diff_desc)
	# --- buttons
	var back := Button.new()
	back.text = "Cancel"
	back.position = Vector2(c.size.x - 236, c.size.y - 32)
	back.size = Vector2(100, 24)
	back.pressed.connect(func(): Audio.sfx("click"); queue_free())
	c.add_child(back)
	start_btn = Button.new()
	start_btn.text = "Clock In >"
	start_btn.add_theme_font_override("font", WinTheme.font("ui_bold"))
	start_btn.position = Vector2(c.size.x - 128, c.size.y - 32)
	start_btn.size = Vector2(120, 24)
	start_btn.pressed.connect(_start)
	c.add_child(start_btn)
	_set_diff(str(Game.save.get("difficulty", "developer")))
	var want := str(Game.save.get("hero", "dev"))
	_select(want if Hero.is_unlocked(want) else "dev")
	if tiles.has(sel):
		tiles[sel].grab_focus()
	elif first:
		first.grab_focus()


func _portrait(hid: String) -> Texture2D:
	var path := "res://assets/portraits/%s.png" % hid
	return load(path) if ResourceLoader.exists(path) else null


func _select(hid: String) -> void:
	sel = hid
	var inf := Hero.info(hid)
	var unlocked := Hero.is_unlocked(hid)
	big.texture = _portrait(hid)
	big.modulate = Color(1, 1, 1) if unlocked else Color(0.2, 0.17, 0.26)
	name_l.text = str(inf.name) if unlocked or not inf.has("unlock") else "???"
	title_l.text = str(inf.get("title", ""))
	bars.stats = inf.get("stats", {})
	bars.hidden_stats = not unlocked
	bars.queue_redraw()
	if inf.get("locked", false):
		bio_l.text = str(inf.bio)
		perk_l.text = "[b]Not playable yet.[/b]"
	elif not unlocked:
		bio_l.text = "Somebody's been shipping code at 3 AM under a name nobody recognises."
		perk_l.text = "[color=#800000][b]LOCKED:[/b][/color] " + str(inf.get("unlock", ""))
	else:
		bio_l.text = str(inf.bio)
		var ab: Dictionary = inf.get("ability", {})
		var wk: Dictionary = inf.get("weakness", {})
		var vc: Dictionary = inf.get("vice", {})
		perk_l.text = ("[color=#000080][b]+ %s[/b] (%s, x%d a day):[/color] %s\n" % [ab.get("name", ""),
				Controls.key_name("ability"), int(ab.get("charges", 0)), ab.get("desc", "")] +
			"[color=#900000][b]- %s:[/b][/color] %s\n" % [wk.get("name", ""), wk.get("desc", "")] +
			"[color=#6a3a00][b]Vice: %s.[/b][/color] %s" % [vc.get("name", ""), vc.get("desc", "")])
	start_btn.disabled = not unlocked


func _set_diff(did: String) -> void:
	diff = did
	for d in Hero.data().difficulties:
		if d.id == did:
			diff_desc.text = str(d.desc)
	if diff_btns.has(did):
		diff_btns[did].button_pressed = true


func _start() -> void:
	if not Hero.is_unlocked(sel):
		Audio.sfx("error")
		return
	Audio.sfx("click")
	Game.main.new_run(mode, sel, diff)


## Four stats as 5-pip bars, drawn in the desktop's style.
class StatBars extends Control:
	var stats: Dictionary = {}
	var hidden_stats := false
	const ROWS := [["DEBUG", "debug"], ["HACKING", "hack"], ["CHARISMA", "charisma"], ["STEALTH", "stealth"]]

	func _draw() -> void:
		var f := WinTheme.font("ui_bold")
		for i in ROWS.size():
			var y := i * 15.0
			draw_string(f, Vector2(0, y + 10), ROWS[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.DARK)
			var v := int(stats.get(ROWS[i][1], 0))
			for p in 5:
				var r := Rect2(70 + p * 18, y + 1, 15, 10)
				draw_rect(r, WinTheme.SHADOW)
				var on := p < v and not hidden_stats
				draw_rect(r.grow(-1), Color8(0, 0, 128) if on else WinTheme.LIGHT)
			if hidden_stats:
				draw_string(f, Vector2(74, y + 10), "?  ?  ?  ?  ?", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WinTheme.SHADOW)
