class_name AchievementsWindow
extends WinWindow
## All achievements (data/achievements.json): earned ones ticked, hidden ones stay ??? until earned.
## Plus a few lifetime stats and your best ranks per developer.


func _init() -> void:
	super._init("Achievements - %d of %d" % [Achievements.count(), Achievements.list().size()], Rect2(80, 24, 480, 420), "star")


func _ready() -> void:
	var box := RichTextLabel.new()
	box.bbcode_enabled = true
	box.position = Vector2(6, 6)
	box.size = content.size - Vector2(12, 12)
	box.add_theme_font_override("normal_font", WinTheme.font("ui"))
	box.add_theme_font_override("bold_font", WinTheme.font("ui_bold"))
	box.add_theme_font_size_override("normal_font_size", 11)
	box.add_theme_font_size_override("bold_font_size", 11)
	box.add_theme_color_override("default_color", WinTheme.DARK)
	box.add_theme_stylebox_override("normal", WinTheme.box("field", WinTheme.LIGHT, 4))
	content.add_child(box)
	var s := Achievements.stats()
	var txt := "[b]Weeks finished:[/b] %d    [b]Times caught:[/b] %d    [b]Golden ducks:[/b] %d/5    [b]Best streak:[/b] %d\n\n" % [
		int(Game.meta.get("weeks_done", 0)), int(s.get("caught", 0)), s.get("ducks", []).size(), int(Game.save.get("best_streak", 0))]
	for a in Achievements.list():
		var got := Achievements.has(a.id)
		if got:
			txt += "[color=#006000][b][X] %s[/b][/color] - %s\n" % [a.name, a.desc]
		elif a.get("hidden", false):
			txt += "[color=#808080][ ] ??? - keep playing. Harder.[/color]\n"
		else:
			txt += "[color=#404040][ ] %s[/color] - %s\n" % [a.name, a.desc]
	var bh: Dictionary = Game.meta.get("best_by_hero", {})
	if not bh.is_empty():
		txt += "\n[b]Best ranks[/b]\n"
		for h in bh:
			var parts: Array = []
			for k in bh[h]:
				parts.append("%s %s" % [Game.day_short(int(k)) if str(k).is_valid_int() else str(k).capitalize(), bh[h][k].rating])
			txt += "%s: %s\n" % [Hero.info(h).name, "   ".join(parts)]
	box.text = txt
