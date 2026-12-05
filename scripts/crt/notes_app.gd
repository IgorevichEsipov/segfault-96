class_name NotesApp
extends Control
## NOTES.TXT - appears on the desktop after the first anomaly. Nobody remembers creating it.


func _ready() -> void:
	theme = WinTheme.theme()
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", WinTheme.box("field", WinTheme.LIGHT, 0))
	p.size = size
	add_child(p)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.position = Vector2(6, 4)
	rt.size = size - Vector2(12, 8)
	rt.add_theme_font_override("normal_font", WinTheme.font("mono"))
	p.add_child(rt)
	var m: Dictionary = Game.load_json("res://data/mystery.json")
	var order := ["f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "fq", "f10", "f11", "f12", "f13", "f14"]
	var found := 0
	var txt := "notes.txt   (i don't remember making this file)\n\n"
	for id in order:
		if id in Game.save.lore:
			found += 1
			txt += "- " + str(m.fragments[id]) + "\n\n"
		else:
			txt += "[color=#a0a0a0]- [ #### corrupted #### ][/color]\n\n"
	txt = txt.replace("(i don't", "%d/%d recovered  (i don't" % [found, order.size()])
	var b: Dictionary = Game.load_json("res://data/basement.json")
	var bclues: Array = Game.save.get("basement_clues", [])
	if bclues.size() > 0 or bool(Game.save.get("basement_open", false)):
		txt += "\n---- LEVEL B / BASEMENT ----\n\n"
		if bool(Game.save.get("basement_open", false)):
			txt += "[color=#008000]ACCESS LOGGED. You rode to B. Do not forget.[/color]\n\n"
		for id in b.get("clues", {}).keys():
			if id in bclues:
				var c: Dictionary = b.clues[id]
				txt += "[b]%s[/b]\n%s\n\n" % [c.title, c.text]
			else:
				txt += "[color=#a0a0a0]- [ clue missing ][/color]\n\n"
		txt += "Clues %d / need %d. Elevator panel wants a year.\n" % [
			bclues.size(), int(b.get("access", {}).get("need_clues", 4))]
	rt.append_text(txt)
