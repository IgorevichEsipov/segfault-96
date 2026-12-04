class_name CareerApp
extends Control
## CAREER.EXE - "Meridian Career Development Portal". Spend skill points (from promotions)
## and, once you've found something you shouldn't have, Cipher points.

signal changed

var box: VBoxContainer


func _ready() -> void:
	theme = WinTheme.theme()
	build()


func build() -> void:
	for c in get_children():
		c.queue_free()
	var head := Panel.new()
	head.add_theme_stylebox_override("panel", WinTheme.box("field", WinTheme.LIGHT, 0))
	head.size = Vector2(size.x, 46)
	add_child(head)
	var lv := Progress.career_level()
	var nxt := Progress.next_threshold()
	var t1 := WinTheme.label("%s  (career level %d)" % [Progress.title(), lv], "ui_bold")
	t1.position = Vector2(6, 4)
	head.add_child(t1)
	var t2 := WinTheme.label("XP %d%s      Skill points: %d%s" % [int(Game.save.xp), (" / %d" % nxt) if nxt > 0 else "",
		int(Game.save.sp), ("      Cipher: %d" % int(Game.save.cp)) if _show_hidden() else ""])
	t2.position = Vector2(6, 18)
	head.add_child(t2)
	var bar := ColorRect.new()
	bar.color = Color8(0, 0, 128)
	var prev: int = Progress.CAREER_XP[lv - 1]
	var frac := 1.0 if nxt <= 0 else clampf(float(int(Game.save.xp) - prev) / float(nxt - prev), 0.0, 1.0)
	bar.position = Vector2(6, 34)
	bar.size = Vector2((size.x - 12) * frac, 6)
	head.add_child(bar)
	var sc := ScrollContainer.new()
	sc.position = Vector2(0, 50)
	sc.size = Vector2(size.x, size.y - 50)
	add_child(sc)
	box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(size.x - 18, 0)
	box.add_theme_constant_override("separation", 3)
	sc.add_child(box)
	for id in Progress.SKILLS:
		var s: Dictionary = Progress.SKILLS[id]
		if s.get("hidden", false) and not _show_hidden():
			continue
		box.add_child(_row(id, s))
	if not _show_hidden():
		var l := WinTheme.label("(Some benefits are only available to employees who notice things.)", "ui", WinTheme.SHADOW)
		box.add_child(l)


func _show_hidden() -> bool:
	return Game.save.lore.size() > 0


func _row(id: String, s: Dictionary) -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(size.x - 18, 40)
	var hidden: bool = s.get("hidden", false)
	p.add_theme_stylebox_override("panel", WinTheme.box("thin_raised", Color8(200, 214, 200) if hidden else WinTheme.FACE, 0))
	var r := Progress.rank(id)
	var pips := ""
	for i in int(s.max):
		pips += "#" if i < r else "-"
	var name_l := WinTheme.label("%s  [%s]" % [s.name, pips], "ui_bold", Color8(0, 80, 40) if hidden else WinTheme.DARK)
	name_l.position = Vector2(6, 3)
	p.add_child(name_l)
	var ranks: Array = s.ranks
	var desc: String = ranks[mini(r, ranks.size() - 1)] if r < int(s.max) else "MAXED: " + ranks[ranks.size() - 1]
	var d := WinTheme.label(("Next: " if r < int(s.max) else "") + desc)
	d.position = Vector2(6, 20)
	d.size = Vector2(size.x - 120, 14)
	d.clip_text = true
	p.add_child(d)
	var b := Button.new()
	b.text = "%s (%d %s)" % ["Upgrade" if r < int(s.max) else "Done", int(s.price), "CP" if s.cur == "cp" else "SP"]
	b.position = Vector2(size.x - 112, 8)
	b.size = Vector2(92, 22)
	b.disabled = not Progress.can_buy(id)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		if Progress.buy(id):
			Audio.sfx("success", -4.0)
			changed.emit()
			build())
	p.add_child(b)
	return p
