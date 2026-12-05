class_name ReportCard
extends Control
## Level-complete "Performance Review" styled as a 90s dialog: rating + funny review.

var stats: Dictionary
var rating := "C"
var score := 0

const REVIEWS := {
	"S": ["S RANK. Flawless, invisible, on time. HR has opened an investigation into how.",
		"Perfect day. Mr. Kowalski looked for something to yell about and found nothing. He went home early, shaken."],
	"A+": ["Employee of the Month! Your photo will hang next to the fax machine, where everyone will ignore it.",
		"Flawless. Management is suspicious. Please be slightly worse so we don't have to pay you more."],
	"A": ["Excellent work. You have been rewarded with more work.",
		"Solid fix. Linda says it's 'not terrible', which is the highest honor Accounting can bestow."],
	"B": ["Good job. Kowalski said 'synergy' approvingly, then left. We think it was approval.",
		"It works on your machine AND theirs. A modern miracle."],
	"C": ["Meets expectations. Expectations were low. Congratulations on clearing them.",
		"The bug is fixed. Several feelings were hurt. Net positive."],
	"D": ["Technically shipped. 'Technically' is doing a lot of heavy lifting in that sentence.",
		"Your fix is held together with tape, hope, and one (1) HACK comment."],
	"F": ["You shipped it, which is the bare minimum. The bare minimum is now under review.",
		"HR would like a word. Several words. Mostly in capital letters."],
}


func setup(s: Dictionary) -> void:
	stats = s
	var tf: float = clampf(float(s.time_left) / float(s.time_total), 0.0, 1.0)
	var clean := 1.0 if int(s.get("bonus_total", 0)) == 0 else float(s.bonus) / float(s.bonus_total)
	score = int(round(tf * 45.0 + clean * 20.0 + (25.0 if int(s.hacks) == 0 else 8.0)
		- 8.0 * int(s.compile_fails) - 6.0 * int(s.catches) + 3.0 * int(s.dodges) + 10.0 * float(s.get("patience", 100.0)) / 100.0))
	score = clampi(score, 0, 100)
	rating = "S" if (score >= 95 and int(s.catches) == 0) else "A+" if score >= 90 else ("A" if score >= 80 else ("B" if score >= 68 else ("C" if score >= 55 else ("D" if score >= 40 else "F"))))


func _ready() -> void:
	size = Vector2(640, 480)
	theme = WinTheme.theme()
	var bg := ColorRect.new()
	bg.color = WinTheme.TEAL
	bg.size = size
	add_child(bg)
	Audio.sfx("success")
	var w := WinWindow.new("Daily Review - %s: %s" % [Game.day_name(int(stats.level)), stats.title], Rect2(60, 30, 520, 410), "info")
	w.set_closable(false)
	add_child(w)
	var c := w.content
	var big := WinTheme.label(rating, "ui_bold", Color8(0, 0, 128) if rating.begins_with("A") else (Color8(128, 0, 0) if rating == "F" else WinTheme.DARK))
	big.add_theme_font_size_override("font_size", 44)
	big.position = Vector2(20, 6)
	c.add_child(big)
	var l1 := WinTheme.label("OVERALL RATING   (score %d / 100)" % score, "ui_bold")
	l1.position = Vector2(110, 14)
	c.add_child(l1)
	var lungs := int(stats.get("lungs", 100))
	var lines := [
		["Time left at submit", "%d:%02d of %d:%02d" % [int(stats.time_left) / 60, int(stats.time_left) % 60, int(stats.time_total) / 60, int(stats.time_total) % 60]],
		["Tickets closed", "%d" % int(stats.get("tickets", 1))],
		["Wrong builds (illegal ops)", str(stats.compile_fails)],
		["Hacks shipped", str(stats.hacks) + ("  (it compiles... morally?)" if int(stats.hacks) > 0 else "  (clean!)")],
		["Bonus bugs fixed (cleanliness)", "%d / %d" % [int(stats.bonus), int(stats.bonus_total)]],
		["Times caught by Mr. Kowalski", str(stats.catches)],
		["Manager patience left", "%d%%" % int(stats.get("patience", 100))],
		["No-catch streak", "%d   (score and XP x%.1f)" % [int(stats.get("streak", 0)), float(stats.get("multiplier", 1.0))]],
		["Successful dodges", str(stats.dodges)],
		["Cigarettes / coffee", "%d smoked (longest chain %d), %d cups   Lungs %d%%" % [int(stats.get("smokes", 0)),
			int(stats.get("max_chain", 0)), int(stats.get("cups", 0)), lungs]],
	]
	if float(stats.get("retirement", 0.0)) > 0.0 or float(stats.get("erp_today", 0.0)) > 0.0:
		lines.append(["Retirement fund (ERP)", "$%s  (+$%s today, audit risk %d%%)" % [ErpTerminal.money(float(stats.retirement)),
			ErpTerminal.money(float(stats.get("erp_today", 0.0))), int(stats.get("audit", 0))]])
	var y := 50.0
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", WinTheme.box("field", WinTheme.LIGHT, 0))
	p.position = Vector2(10, y)
	p.size = Vector2(c.size.x - 20, lines.size() * 15 + 10)
	c.add_child(p)
	for i in lines.size():
		var a := WinTheme.label(lines[i][0])
		a.position = Vector2(8, 5 + i * 15)
		p.add_child(a)
		var b := WinTheme.label(lines[i][1], "ui_bold")
		b.position = Vector2(200, 5 + i * 15)
		p.add_child(b)
	y += p.size.y + 10
	var rv := WinTheme.label("Manager's comments:", "ui_bold")
	rv.position = Vector2(10, y)
	c.add_child(rv)
	var pool: Array = REVIEWS[rating]
	var txt: String = pool[randi() % pool.size()]
	if int(stats.get("max_chain", 0)) >= 3:
		txt += "\n\nHR note: Facilities asks you to stop chain-smoking under the patio smoke detector. The health plan covers patches."
	elif int(stats.get("smokes", 0)) >= 2:
		txt += "\n\nHR note: your 'focus breaks' on the patio are noted, as is the cough. The company health plan covers nicotine patches."
	if lungs < 50:
		txt += " Please see the nurse."
	if int(stats.get("cups", 0)) >= 5:
		txt += " Someone drank the whole pot. Again."
	var xpd: Dictionary = stats.get("xp", {})
	var parts := []
	for k in xpd:
		if int(xpd[k]) > 0:
			parts.append("%s +%d" % [k, int(xpd[k])])
	var xpl := WinTheme.label("XP +%d%s" % [int(stats.get("xp_total", 0)), ("   (" + ", ".join(parts) + ")") if parts.size() > 0 else ""], "ui_bold", Color8(0, 0, 128))
	xpl.position = Vector2(10, y + 82)
	xpl.size = Vector2(c.size.x - 20, 26)
	xpl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.add_child(xpl)
	var promo: Array = stats.get("promotions", [])
	var pl := WinTheme.label("\n".join(promo) if promo.size() > 0 else "Career: %s (level %d), %d skill point(s) to spend." % [Progress.title(), Progress.career_level(), int(Game.save.sp)], "ui_bold" if promo.size() > 0 else "ui", Color8(128, 0, 0) if promo.size() > 0 else WinTheme.DARK)
	pl.position = Vector2(10, y + 110)
	c.add_child(pl)
	var rl := WinTheme.label(txt)
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rl.position = Vector2(10, y + 16)
	rl.size = Vector2(c.size.x - 20, 64)
	c.add_child(rl)
	var last: bool = int(stats.level) >= Game.LEVEL_COUNT_PLAYABLE and Run.mode() == "week"
	var next_label: String = ("On to " + Game.day_name(int(stats.level) + 1)) if not last else "Clock out"
	var btns := [[next_label, _next], ["Career...", _career], ["Redo day", _retry], ["Title", _title]]
	match Run.mode():
		"quick":
			btns = [["Another shift", func(): Game.main.clock_in(1)], ["Career...", _career], ["Title", _title]]
		"daily":
			btns = [["Career...", _career], ["Title", _title]]
	if Run.permadeath():
		btns = btns.filter(func(b): return b[0] != "Redo day")
	for i in btns.size():
		var bb := Button.new()
		bb.text = btns[i][0]
		bb.size = Vector2(100, 23)
		bb.position = Vector2(c.size.x - btns.size() * 108 + i * 108, c.size.y - 28)
		var fn: Callable = btns[i][1]
		bb.pressed.connect(func(): Audio.sfx("click"); fn.call())
		c.add_child(bb)
		if i == 0:
			bb.grab_focus()


func _next() -> void:
	if int(stats.level) >= Game.LEVEL_COUNT_PLAYABLE and Run.mode() == "week":
		Game.main.show_demo_end()
	else:
		Game.main.clock_in(int(stats.level) + 1)


func _career() -> void:
	var w := WinWindow.new("CAREER.EXE - Meridian Career Development Portal", Rect2(110, 40, 420, 380), "star")
	add_child(w)
	var ca := CareerApp.new()
	ca.size = w.content.size
	w.content.add_child(ca)


func _retry() -> void:
	Game.main.start_level(int(stats.level))


func _title() -> void:
	Game.main.show_title()
