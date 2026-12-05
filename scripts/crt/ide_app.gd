class_name IDEApp
extends Control
## BugTrack Studio 96: the debugging mini-game.
## Read code, set breakpoints, run/step through a scripted execution trace while watching
## variables and output, edit a line, compile (wrong fixes cost time), submit.

var desktop: Desktop
var level: Dictionary
var original: Array = []
var working: Array = []
var bug_by_line := {}
var bugs: Array = []
var fixed := {}               # bug id -> "clean" | "hack"
var main_fixed := false       # last successful build contains the main fix
var trace: Array = []
var pc := -1
var running := false
var run_timer := 0.0
var vars := {}
var output: Array = []
var compile_fails := 0
var refundable := 0.0
var duck_used := false
var anomaly: Dictionary = {}
var anomaly_visible := false
var anomaly_t := 0.0
var editing := false
var built_once := false

var code: CodeView
var watch: RichTextLabel
var out_box: RichTextLabel
var hint_box: RichTextLabel
var status: Label
var btn := {}


func _o() -> Node:
	return desktop.office if desktop else null


func setup(lv: Dictionary) -> void:
	level = lv
	original = lv.get("code", []).duplicate()
	working = original.duplicate()
	bugs = lv.get("bugs", [])
	for b in bugs:
		bug_by_line[int(b.line)] = b
	trace = lv.get("trace", [])
	_build_ui()
	if Progress.rank("pattern") >= 2:
		code.duck_lines = lv.get("duck", [])
	var o := _o()
	if o and o.get("mystery"):
		code.glitch_clicked.connect(o.mystery.on_glitch_clicked)
	_refresh()


func _build_ui() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(0, 0)
	bar.size = Vector2(size.x, 24)
	bar.add_theme_constant_override("separation", 2)
	add_child(bar)
	for d in [["run", "Run", "Run the program (F5)"], ["step", "Step", "Step one line (F10)"],
			["bp", "Break", "Toggle breakpoint (F9)"], ["edit", "Edit", "Change the selected line"],
			["compile", "Compile", "Build it (F7)"], ["submit", "Submit", "Turn the ticket in"],
			["duck", "Duck", "Highlight the suspicious lines"], ["floppy", "Floppy", "Undo a penalty or unlock a hint"]]:
		var b := Button.new()
		b.text = d[1]
		b.tooltip_text = d[2]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 22)
		var id: String = d[0]
		b.pressed.connect(func(): _action(id))
		bar.add_child(b)
		btn[id] = b
	code = CodeView.new()
	code.position = Vector2(0, 27)
	code.size = Vector2(size.x, maxf(10, original.size() + 1) * CodeView.LH + 10)
	code.lines = working
	code.original = original
	code.line_clicked.connect(func(l): code.selected = l; Audio.sfx("click", -12.0); code.queue_redraw())
	code.gutter_clicked.connect(func(l): code.selected = l; _toggle_bp(l))
	code.line_double_clicked.connect(func(l): code.selected = l; _open_editor())
	add_child(code)
	var y0 := code.position.y + code.size.y + 4
	var ph := 104.0
	add_child(_caption("Watch", Vector2(0, y0)))
	watch = _rich(Rect2(0, y0 + 13, 176, ph), WinTheme.LIGHT)
	add_child(_caption("Output", Vector2(180, y0)))
	out_box = _rich(Rect2(180, y0 + 13, size.x - 180, ph), Color8(0, 0, 0))
	out_box.add_theme_color_override("default_color", Color8(200, 200, 200))
	var y1 := y0 + 13 + ph + 4
	add_child(_caption("Ticket & hints", Vector2(0, y1)))
	hint_box = _rich(Rect2(0, y1 + 13, size.x, size.y - y1 - 13 - 20), Color8(255, 255, 225))
	status = WinTheme.label("Ready.")
	var sb := Panel.new()
	sb.add_theme_stylebox_override("panel", WinTheme.box("thin_sunken", WinTheme.FACE, 0))
	sb.position = Vector2(0, size.y - 18)
	sb.size = Vector2(size.x, 18)
	add_child(sb)
	status.position = Vector2(4, 3)
	sb.add_child(status)


func _caption(t: String, p: Vector2) -> Label:
	var l := WinTheme.label(t, "ui_bold")
	l.position = p
	return l


func _rich(r: Rect2, bg: Color) -> RichTextLabel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", WinTheme.box("field", bg, 0))
	p.position = r.position
	p.size = r.size
	add_child(p)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.position = Vector2(4, 3)
	rt.size = r.size - Vector2(8, 5)
	rt.scroll_following = true
	rt.add_theme_font_override("normal_font", WinTheme.font("ui"))
	rt.add_theme_font_override("mono_font", WinTheme.font("mono"))
	rt.add_theme_font_override("bold_font", WinTheme.font("ui_bold"))
	p.add_child(rt)
	return rt


# ------------------------------------------------------------------ actions
func handle_key(k: int) -> bool:
	match k:
		KEY_F5: _action("run")
		KEY_F10: _action("step")
		KEY_F9: _action("bp")
		KEY_F7: _action("compile")
		KEY_ENTER, KEY_KP_ENTER: _action("edit")
		KEY_UP:
			code.selected = maxi(1, code.selected - 1); code.queue_redraw()
		KEY_DOWN:
			code.selected = mini(working.size(), code.selected + 1); code.queue_redraw()
		_:
			return false
	return true


func _action(id: String) -> void:
	if desktop and desktop.is_busy():
		return
	match id:
		"run":
			Audio.sfx("click")
			if pc < 0 or pc >= trace.size():
				_reset_run()
			running = true
			run_timer = 0.0
			_set_status("Running...")
		"step":
			Audio.keyboard()
			running = false
			if pc < 0 or pc >= trace.size():
				_reset_run()
			_step()
		"bp":
			_toggle_bp(code.selected)
		"edit":
			_open_editor()
		"compile":
			_compile()
		"submit":
			_submit()
		"duck":
			_use_duck()
		"floppy":
			_use_floppy()


func _toggle_bp(l: int) -> void:
	Audio.sfx("click", -6.0)
	if code.breakpoints.has(l):
		code.breakpoints.erase(l)
	else:
		code.breakpoints[l] = true
	code.queue_redraw()


func _reset_run() -> void:
	pc = -1
	vars = {}
	output = []
	code.exec_line = -1
	code.crash_line = -1
	out_box.clear()
	out_box.append_text("[color=#888888]C:\\WORK> %s[/color]\n" % level.get("file", "PROG.EXE").get_basename())
	_refresh_watch()


## The developer's live modifiers: Deep Focus, withdrawal, sugar rush (HeroKit).
func _kit_mult() -> float:
	var o := _o()
	if not (o and o.get("kit")):
		return 1.0
	return o.kit.step_mult() * Run.step_mult() * (o.day_events.ide_slow() if o.day_events else 1.0)


func _step_interval() -> float:
	var o := _o()
	return (0.16 if (o and o.nicotine_active()) else 0.4) / Progress.speed_mult() * (0.7 if (o and o.coffee_active()) else 1.0) * _kit_mult()


func _process(delta: float) -> void:
	if anomaly_visible and not editing:
		anomaly_t -= delta
		if anomaly_t <= 0.0:
			_hide_anomaly()
	if not running:
		return
	run_timer -= delta
	if run_timer > 0.0:
		return
	run_timer = _step_interval()
	_step()
	if pc >= 0 and pc < trace.size() and code.breakpoints.has(int(trace[pc][0])):
		running = false
		_set_status("Breakpoint hit at line %d. Press STEP or RUN." % int(trace[pc][0]))
		Audio.sfx("ding_ui", -6.0)


func _step() -> void:
	if pc >= trace.size() - 1:
		if pc == trace.size() - 1:
			pc += 1
		running = false
		return
	pc += 1
	var e: Array = trace[pc]
	code.exec_line = int(e[0])
	var vs: Dictionary = e[1]
	for k in vs:
		vars[k] = vs[k]
	var out: String = e[2]
	if out != "":
		out = _subst(out)
		output.append(out)
		out_box.append_text(out + "\n")
	_refresh_watch()
	if e.size() > 3:
		running = false
		code.crash_line = int(e[0])
		code.exec_line = -1
		out_box.append_text("[color=#ff5050]*** %s[/color]\n" % e[3])
		_set_status("Program crashed at line %d." % int(e[0]))
		if Progress.rank("pattern") >= 3 and not main_fixed:
			for b in bugs:
				if b.get("main", false):
					code.flag_line = int(b.line)
		Audio.sfx("error", -4.0)
		pc = trace.size()
	elif pc == trace.size() - 1:
		running = false
		out_box.append_text("[color=#50ff50]Program finished normally.[/color]\n")
		_set_status("Program finished.")
		code.exec_line = -1
		pc = trace.size()
	code.queue_redraw()


func _subst(s: String) -> String:
	var subs: Dictionary = level.get("out_subst", {})
	for bid in subs:
		if fixed.has(bid) and main_fixed:
			s = s.replace(subs[bid][0], subs[bid][1])
	return s


func _refresh_watch() -> void:
	watch.clear()
	if vars.is_empty():
		watch.append_text("[color=#808080](not running)[/color]")
		return
	for k in vars:
		watch.append_text("[b]%s[/b] = %s\n" % [k, vars[k]])


# ------------------------------------------------------------------ editing
func _open_editor() -> void:
	if desktop == null:
		return
	var ln := code.selected
	var is_anomaly := anomaly_visible and ln == code.anomaly_line
	if ln > working.size() and not is_anomaly:
		return
	editing = true
	Audio.sfx("click")
	var blocker := Control.new()
	blocker.size = Vector2(Desktop.W, Desktop.H)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	desktop.overlay_layer.add_child(blocker)
	var w := WinWindow.new("Edit line %d" % ln, Rect2(30, 110, 580, 250), "ide")
	w.set_closable(false)
	blocker.add_child(w)
	var c := w.content
	var l := WinTheme.label("Line %d:" % ln, "ui_bold")
	l.position = Vector2(4, 2)
	c.add_child(l)
	var edit := LineEdit.new()
	edit.text = anomaly.text if is_anomaly else working[ln - 1]
	edit.position = Vector2(4, 16)
	edit.size = Vector2(c.size.x - 8, 22)
	c.add_child(edit)
	var l2 := WinTheme.label("Suggestions (from the BugTrack Wizard - may contain nonsense):")
	l2.position = Vector2(4, 44)
	c.add_child(l2)
	var list := ItemList.new()
	list.position = Vector2(4, 58)
	list.size = Vector2(c.size.x - 8, 108)
	list.add_theme_font_override("font", WinTheme.font("mono"))
	var opts: Array = anomaly.options if is_anomaly else _options_for(ln)
	var marked := _wizard_mark(ln, opts) if not is_anomaly else -1
	for i in opts.size():
		list.add_item(opts[i] + ("      <- Wizard: unlikely" if i == marked else ""))
	list.item_selected.connect(func(i): edit.text = opts[i]; Audio.keyboard(0, -8.0))
	c.add_child(list)
	var done := func(apply: bool, revert: bool):
		editing = false
		if is_anomaly:
			blocker.queue_free()
			if apply and norm(edit.text) == norm(anomaly.fix):
				var o := _o()
				var a := anomaly
				_hide_anomaly()
				if o and o.get("mystery"):
					o.mystery.on_anomaly_fixed(a)
			elif apply:
				Audio.sfx("glitch", -10.0, 1.4)
				_set_status("The line slips out of your hands.")
				_hide_anomaly()
			return
		if revert:
			working[ln - 1] = original[ln - 1]
		elif apply:
			working[ln - 1] = edit.text.strip_edges(false, true)
		_sync_lines()
		code.queue_redraw()
		blocker.queue_free()
		Audio.sfx("click")
		if apply or revert:
			_set_status("Line %d %s. Compile to test." % [ln, "reverted" if revert else "edited"])
	var names := [["OK", true, false], ["Revert", false, true], ["Cancel", false, false]]
	for i in names.size():
		var b := Button.new()
		b.text = names[i][0]
		b.size = Vector2(80, 23)
		b.position = Vector2(c.size.x - 3 * 86 + i * 86, c.size.y - 28)
		b.focus_mode = Control.FOCUS_NONE
		var a: bool = names[i][1]
		var r: bool = names[i][2]
		b.pressed.connect(func(): done.call(a, r))
		c.add_child(b)
	edit.text_submitted.connect(func(_t): done.call(true, false))


## Tool Upgrades III: point at one wrong suggestion.
func _wizard_mark(ln: int, opts: Array) -> int:
	if Progress.rank("tools") < 3 or not bug_by_line.has(ln):
		return -1
	var b: Dictionary = bug_by_line[ln]
	for i in opts.size():
		var ok := false
		for f in b.fixes + b.get("hacks", []):
			if norm(f) == norm(opts[i]):
				ok = true
		if not ok:
			return i
	return -1


func manifest(a: Dictionary, secs: float) -> void:
	anomaly = a
	anomaly_visible = true
	anomaly_t = secs
	_sync_lines()


func _hide_anomaly() -> void:
	anomaly_visible = false
	if code.selected > working.size():
		code.selected = working.size()
	_sync_lines()


func _sync_lines() -> void:
	if anomaly_visible:
		code.lines = working + [anomaly.text]
		code.anomaly_line = working.size() + 1
	else:
		code.lines = working
		code.anomaly_line = -1
	code.queue_redraw()


func _options_for(ln: int) -> Array:
	if bug_by_line.has(ln):
		return bug_by_line[ln].options
	var t: String = original[ln - 1]
	var o := ["// " + t, t + "  // TODO: fix later"]
	if t.begins_with("'") or t.begins_with("//"):
		o = [t + " (I was here)", "' " + t.trim_prefix("'")]
	return o


static func norm(s: String) -> String:
	return s.to_lower().replace(" ", "").replace("\t", "")


# ------------------------------------------------------------------ compile & submit
func _compile() -> void:
	Audio.sfx("disk")
	_set_status("Compiling %s..." % level.get("file", ""))
	running = false
	var o := _o()
	var t := 3.0 * Progress.compile_mult() * (0.5 if (o and o.nicotine_active()) else 1.0) * (0.7 if (o and o.coffee_active()) else 1.0)
	desktop.run_busy(t * _kit_mult(), "Compiling", _compile_done)


func _compile_done() -> void:
	built_once = true
	var broken: Array = []
	var new_fixed := {}
	for i in working.size():
		var ln := i + 1
		if working[i] == original[i]:
			continue
		if bug_by_line.has(ln):
			var b: Dictionary = bug_by_line[ln]
			var n := norm(working[i])
			var kind := ""
			for f in b.fixes:
				if norm(f) == n:
					kind = "clean"
			for h in b.get("hacks", []):
				if norm(h) == n:
					kind = "hack"
			if kind == "":
				broken.append(ln)
			else:
				new_fixed[b.id] = kind
		else:
			broken.append(ln)
	var o := _o()
	if broken.size() > 0:
		compile_fails += 1
		var pen := (10.0 if Progress.rank("tools") >= 2 else 20.0) * Hero.bad_build_mult()
		refundable = pen
		if o:
			o.apply_penalty(pen, "Bad fix!")
			o.on_bad_build()
		_set_status("Build FAILED. -0:20 deadline penalty.")
		var exe: String = level.get("file", "PROG").get_basename().to_upper()
		desktop.msgbox(exe, "This program has performed an illegal operation and will be shut down.\n\n" +
			"If the problem persists, contact the program vendor (you).\n\n" +
			"Details: line %d did not do what you hoped. Deadline moved 20 seconds closer." % broken[0], "error")
		return
	fixed = new_fixed
	var main: Dictionary = {}
	for b in bugs:
		if b.get("main", false):
			main = b
	var main_ok: bool = fixed.has(main.get("id", "main"))
	if main_ok:
		for r in main.get("requires", []):
			if not fixed.has(r):
				main_ok = false
				_set_status("Build OK... but the test still crashes.")
				desktop.msgbox("BugTrack Wizard", level.get("requires_note", "Something else is still wrong."), "warn")
				_after_build(false)
				return
	_after_build(main_ok)
	if main_ok:
		Audio.sfx("success")
		var bonus := 0
		for b in bugs:
			if not b.get("main", false) and fixed.has(b.id):
				bonus += 1
		desktop.msgbox("Build", "Build succeeded.\n0 error(s), %d warning(s).\n\nThe crash is gone! Run it to admire your work, then SUBMIT.%s" %
			[hacks_used(), "\n\n(Warning: your fix smells like a hack.)" if hacks_used() > 0 else ""], "info")
		_set_status("Build succeeded. Bugs fixed: %d/%d" % [fixed.size(), bugs.size()])
	else:
		desktop.msgbox("Build", "Build succeeded.\n0 error(s), 0 warning(s).\n\n...but the bug is still in there. Watching you.", "warn")
		_set_status("Build succeeded, bug still present.")


func _after_build(main_ok: bool) -> void:
	if main_ok and not main_fixed:          # juice: the build just went green
		FxLayers.confetti(desktop.overlay_layer, "BUILD SUCCESSFUL!", ["0 errors, 0 warnings, 1 miracle",
			"Compiled on the first try. Suspicious.", "It works. Do not touch it.", "Ship it before it changes its mind."][randi() % 4])
	main_fixed = main_ok
	trace = level.fixed_trace if main_ok else level.trace
	_reset_run()
	_refresh()
	var o := _o()
	if o:
		o.on_bug_progress(fixed.size(), bugs.size(), main_ok)


func hacks_used() -> int:
	var n := 0
	for k in fixed:
		if fixed[k] == "hack":
			n += 1
	return n


func bonus_fixed() -> int:
	var n := 0
	for b in bugs:
		if not b.get("main", false) and fixed.has(b.id):
			n += 1
	return n


func _submit() -> void:
	Audio.sfx("click")
	if not main_fixed:
		desktop.msgbox("Submit", "You can't submit a build that still crashes.\n\n(Well, you CAN. People do. But not today.)", "warn")
		return
	var o := _o()
	if o and o.impossible_pending() > 0:
		desktop.msgbox("Submit", "Mr. Kowalski's 'quick requests' are still unanswered (%d). Check your Inbox and reply first." % o.impossible_pending(), "warn")
		return
	desktop.run_busy(2.0, "Sending", func():
		if o:
			o.level_submit({"compile_fails": compile_fails, "hacks": hacks_used(), "bonus": bonus_fixed(),
				"bonus_total": bugs.size() - 1}))


func _use_duck() -> void:
	var o := _o()
	if o == null or int(o.items.get("duck", 0)) <= 0:
		desktop.msgbox("Duck", "You don't have a rubber duck.\n\nThere's one somewhere in the office. Ducks are known to hang around sinks and tables.", "info")
		return
	o.items.duck -= 1
	code.duck_lines = level.get("duck", [])
	code.queue_redraw()
	Audio.sfx("quack")
	_set_status("You explain the code to the duck. It stares at lines %s." % str(code.duck_lines))
	_refresh()


func _use_floppy() -> void:
	var o := _o()
	if o == null or int(o.items.get("floppy", 0)) <= 0:
		desktop.msgbox("Floppy", "No floppy disks. Find some around the office:\nthey can restore a backup (undo a penalty) or hold a hint.", "info")
		return
	o.items.floppy -= 1
	Audio.sfx("disk")
	if refundable > 0.0:
		o.refund(refundable)
		desktop.msgbox("Floppy", "Restored yesterday's backup from floppy.\nYour last penalty (%d s) has been undone." % int(refundable), "info")
		refundable = 0.0
	else:
		o.bonus_hints += 1
		desktop.msgbox("Floppy", "The floppy is labelled 'NOTES - DO NOT ERASE'.\nA new hint has been unlocked.", "info")
	_refresh()


func _set_status(t: String) -> void:
	status.text = t


func _refresh() -> void:
	var o := _o()
	var lvl: int = o.hint_level() if o else 1
	var hints: Array = level.get("hints", [])
	hint_box.clear()
	var tk: Dictionary = level.get("ticket", {})
	hint_box.append_text("[b]%s[/b] - from %s\n" % [tk.get("subject", ""), tk.get("from", "")])
	for i in mini(lvl, hints.size()):
		hint_box.append_text("[color=#000080]Hint %d:[/color] %s\n" % [i + 1, hints[i]])
	if lvl < hints.size():
		hint_box.append_text("[color=#808080](Need another hint? Talk to a coworker.)[/color]\n")
	elif hints.size() > 0:
		hint_box.append_text("[color=#008000]All hints unlocked. Fix it, Compile, Submit.[/color]\n")
	if o:
		var ducks := int(o.items.get("duck", 0))
		var flops := int(o.items.get("floppy", 0))
		btn.duck.text = "Duck x%d" % ducks
		btn.floppy.text = "Floppy x%d" % flops
		btn.duck.visible = ducks > 0 or duck_used
		btn.floppy.visible = flops > 0
	btn.submit.disabled = not main_fixed
	btn.submit.add_theme_color_override("font_color", Color8(0, 110, 0) if main_fixed else WinTheme.SHADOW)
	if not running and (status.text in ["", "Ready.", "Running..."] or _is_coach(status.text)):
		_set_status(_coach())


func _coach() -> String:
	if main_fixed:
		return "Build is green. Hit Submit."
	if compile_fails > 0:
		return "Still broken. Edit the line, then Compile."
	if pc >= 0:
		return "See where it crashes, then Edit that line."
	return "Run it. The crash shows you where to look."


func _is_coach(t: String) -> bool:
	return t.begins_with("Run it.") or t.begins_with("See where") or t.begins_with("Still broken") or t.begins_with("Build is green")
