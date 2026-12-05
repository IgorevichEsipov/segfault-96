class_name OfficeTests
extends RefCounted
## Automated play-throughs used to verify each milestone. Run with:
##   godot --path . -- --autotest=<name>
## Screenshots land in tools/test/out/. The game quits when the test ends.


static func run(o: Office, test_name: String) -> void:
	await o.get_tree().create_timer(0.5).timeout
	match test_name:
		"m1":
			await _m1(o)
		"m3":
			await _m3(o)
		"m4":
			await _m4(o)
		"m5":
			await _m5(o)
		"anims":
			await _anims(o)
		"cast":
			await _cast(o)
		"pack":
			await _pack(o)
		"m8":
			await _m8(o)
		"bossfix":
			await _bossfix(o)
		"days":
			await _days(o)
		"sit":
			await _sit(o)
		"m6":
			await _m6(o)
		"pause":
			o.boss.elevator_timer = 999.0
			var ev := InputEventAction.new()
			ev.action = "pause"
			ev.pressed = true
			Input.parse_input_event(ev)
			await Game.get_tree().create_timer(0.6, true).timeout
			check(o.get_tree().paused and Game.main.pause_menu != null, "pause menu pauses the game")
			var tl := o.time_left
			await Game.get_tree().create_timer(1.0, true).timeout
			check(o.time_left == tl, "deadline frozen while paused")
			await Game.screenshot("m7_pause")
			Game.main.pause_menu.resume()
			await Game.get_tree().create_timer(0.5).timeout
			check(not o.get_tree().paused and o.time_left < tl, "resumed")
		"m7":
			await _m7(o)
			return  # _m7 hands over to the next level / quits by itself
		"vices":
			await _vices(o)
			return  # ends on the report card / week-end screen and quits by itself
		"audit":
			await _audit(o)
			return
		"heroes":
			await _heroes(o)
		"gallery":
			await _gallery(o)
		"trailer":
			await _trailer(o)
		"loop":
			await _loop(o)
		"apps":
			await _apps(o)
		_:
			push_warning("unknown autotest " + test_name)
	print("[test] done ", test_name)
	Game.get_tree().quit()


static func walk_to(o: Office, target: Vector3, run := false, timeout := 12.0) -> bool:
	var p := o.player
	var t := 0.0
	p.autopilot_run = run
	while t < timeout:
		var d := target - p.global_position
		d.y = 0
		if d.length() < 0.35:
			p.autopilot = Vector3.ZERO
			return true
		p.autopilot = d.normalized()
		await o.get_tree().physics_frame
		t += 1.0 / 60.0
	p.autopilot = Vector3.ZERO
	print("[test] walk_to timed out at ", p.global_position, " target ", target)
	return false


static func shot(o: Office, n: String) -> void:
	await o.get_tree().create_timer(0.35).timeout
	await Game.screenshot(n)


static func wait(o: Office, s: float) -> void:
	await o.get_tree().create_timer(s).timeout


static func wait_idle(o: Office) -> void:
	while o.desktop.is_busy():
		await o.get_tree().process_frame


static func click_msgbox(o: Office) -> void:
	# press the first button of the top-most message box
	for c in o.desktop.overlay_layer.get_children():
		for w in c.get_children():
			if w is WinWindow:
				for b in w.content.get_children():
					if b is Button:
						b.pressed.emit()
						return


static func _m3(o: Office) -> void:
	await walk_to(o, o.world.player_desk.interact_pos)
	print("[test] focus=", o.focus_interact.get("label", "none"))
	await shot(o, "m3_at_desk_prompt")
	o.enter_crt()
	await wait(o, 0.9)
	await Game.screenshot("m3_pushin")
	await wait(o, 1.2)
	print("[test] state=", o.state)
	await shot(o, "m3_desktop")
	var ide := o.desktop.ide()
	ide._toggle_bp(6)
	ide._action("run")
	await wait(o, 8.0)
	print("[test] pc=", ide.pc, " vars=", ide.vars)
	await shot(o, "m3_breakpoint")
	ide._action("run")
	await wait(o, 6.0)
	await shot(o, "m3_crash")
	# a wrong fix first
	ide.working[4] = "for (i = 1; i <= count; i++) {"
	ide._compile()
	await wait_idle(o)
	await shot(o, "m3_wrong_fix")
	print("[test] time_left after penalty=", o.time_left, " penalties=", o.penalties)
	click_msgbox(o)
	# open the editor UI for a screenshot, then apply the right fix + bonus
	ide.code.selected = 5
	ide._open_editor()
	await shot(o, "m3_editor")
	click_msgbox(o)  # no-op if none
	for c in o.desktop.overlay_layer.get_children():
		c.queue_free()
	ide.working[4] = "for (i = 0; i < count; i++) {"
	ide.working[8] = "print(\"Grand total: $\", total);"
	ide._compile()
	await wait_idle(o)
	print("[test] main_fixed=", ide.main_fixed, " fixed=", ide.fixed)
	click_msgbox(o)
	ide.code.breakpoints.clear()
	ide._action("run")
	await wait(o, 9.0)
	await shot(o, "m3_fixed_run")
	o.desktop.open_app("sweeper")
	await shot(o, "m3_sweeper")
	o.desktop.start_screensaver()
	await shot(o, "m3_screensaver")
	o.desktop.screensaver.queue_free()
	o.desktop.screensaver = null
	o.desktop.ide()._submit()   # fresh lookup: the window may have been reopened since
	await Game.get_tree().create_timer(3.0).timeout
	check(Game.main.screen == o and o.ticket_index == 1 and o.state == "crt", "submitting closes ticket 1; ticket 2 arrives")
	await Game.screenshot("m3_next_ticket")


## Advance any open dialog; pick `choice` when choices appear. Returns when the box closes.
## choice: an option index, or a String to pick the first option containing that text
## (robust when new options are added to a menu).
static func advance_dialog(o: Office, choice: Variant = 0, max_steps := 30, shot_name := "") -> void:
	for i in max_steps:
		await Game.get_tree().create_timer(0.25).timeout
		if not is_instance_valid(o):
			return
		var db := o.dialog_box
		if not db.visible:
			return
		if db.waiting_choice:
			if shot_name != "":
				await Game.screenshot(shot_name)
				shot_name = ""
			var idx: int = 0
			if typeof(choice) == TYPE_STRING:
				for j in db.choices.size():
					if str(db.choices[j]).contains(str(choice)):
						idx = j
						break
			else:
				idx = int(choice)
			db._pick(idx)
		else:
			db.shown = db.full_text.length()
			db.line_done.emit()


static func teleport(o: Office, p: Vector3, face := Vector3.ZERO) -> void:
	o.player.global_position = p + Vector3(0, 0.05, 0)
	if face != Vector3.ZERO:
		o.player.model.face_instant(face)
	await o.get_tree().physics_frame
	o.zone = {}
	o._update_zone(true)


static func check(cond: bool, what: String) -> void:
	print("[test] ", "PASS " if cond else "FAIL ", what)


static func _m4(o: Office) -> void:
	var b := o.boss
	await teleport(o, Vector3(-11.5, 0, 9.5), Vector3(-1, 0, 0))
	b.arrive_by_elevator()
	b.elevator_timer = 999.0
	await wait(o, 1.6)
	await shot(o, "m4_elevator_ding")
	check(b.visible and b.state == "arriving", "boss arrives by elevator")
	await wait(o, 2.0)
	# line of sight: cubicle back panel between boss and player
	b.global_position = Vector3(-0.5, 0, 9.2)
	o.player.global_position = Vector3(-0.5, 0.05, 5.2)
	await o.get_tree().physics_frame
	check(not b._line_of_sight(), "cubicle panel blocks line of sight")
	o.player.global_position = Vector3(-0.5, 0.05, 2.0)
	b.global_position = Vector3(3.0, 0, 2.0)
	await o.get_tree().physics_frame
	check(b._line_of_sight(), "clear line of sight across the aisle")
	# get spotted in the open aisle
	await teleport(o, Vector3(1.0, 0, 2.0), Vector3(1, 0, 0))
	b.global_position = Vector3(5.5, 0, 2.0)
	b.model.face_instant(Vector3(-1, 0, 0))
	b.state = "patrol"
	b.path = PackedVector3Array([Vector3(-0.5, 0, 2.0)])
	var t0 := o.time_left
	for i in 90:
		await o.get_tree().physics_frame
		if i == 40:
			await Game.screenshot("m4_spotted")
		if o.state == "dialog":
			break
	await wait(o, 0.6)
	await shot(o, "m4_caught_rant")
	await advance_dialog(o)
	check(o.catches == 1, "caught once (catches=%d)" % o.catches)
	check(o.impossible_tasks.size() == 1, "impossible task added: %s" % str(o.impossible_tasks))
	check(o.time_left < t0 - 15, "timer shortened (%.1f -> %.1f)" % [t0, o.time_left])
	check(o.patience < 100.0 and o.patience > 80.0, "caught: patience dented then partly recovered by an apology (%.0f)" % o.patience)
	# hiding: boss walks right past the lobby plant
	await wait(o, 1.0)
	await teleport(o, Vector3(-15.0, 0, 11.0))
	var spot: Dictionary = {}
	for s in o.world.hide_spots:
		if s.id == "plant_lobby":
			spot = s
	o._try_hide(spot)
	b.immunity = 0.0
	b.global_position = Vector3(-11.0, 0, 8.0)
	b._investigate(Vector3(-14.8, 0, 10.8))
	var maxd := 0.0
	for i in 300:
		await o.get_tree().physics_frame
		maxd = maxf(maxd, b.detection)
		if i == 150:
			await Game.screenshot("m4_hidden")
	check(o.player.is_hidden() and maxd == 0.0, "hidden behind plant: detection stayed 0 (max %.2f)" % maxd)
	# dodge: partially detected, then break line of sight until it decays
	b.detection = 0.6
	b.peak = 0.6
	var d0 := o.dodges
	for i in 240:
		await o.get_tree().physics_frame
	check(o.dodges == d0 + 1, "dodge rewarded (+15 s)")
	o._unhide()
	# a hard catch at the desk for the phone trick is exercised in m6; three catches = review
	o.patience = 5.0
	b.immunity = 0.0
	await teleport(o, Vector3(-11.0, 0, 7.0), Vector3(-1, 0, 0))
	b.global_position = Vector3(-12.5, 0, 7.0)
	b.model.face_instant(Vector3(1, 0, 0))
	b.state = "pause"
	b.pause_t = 20.0
	for i in 200:
		await o.get_tree().physics_frame
		if o.state == "dialog":
			break
	await advance_dialog(o)
	await Game.get_tree().create_timer(1.0).timeout
	check(Game.main.screen is BSOD, "patience exhausted ends the level (Performance Review BSOD)")
	await Game.screenshot("m4_bsod")
	# a drifting analog stick must not dismiss the BSOD
	var jm := InputEventJoypadMotion.new()
	jm.axis = JOY_AXIS_TRIGGER_LEFT
	jm.axis_value = -1.0
	await Game.get_tree().create_timer(1.2).timeout
	Input.parse_input_event(jm)
	await Game.get_tree().create_timer(0.5).timeout
	check(Game.main.screen is BSOD, "analog drift ignored on the BSOD")


static func _m5(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	# Gary: polite choice gives a real hint
	await teleport(o, Vector3(-10.4, 0, -7.6), Vector3(-1, 0, 0))
	var h0 := o.hint_level()
	o.talk("gary")
	await wait(o, 0.6)
	await Game.screenshot("m5_dialog_gary")
	await advance_dialog(o, 0, 30, "m5_dialog_choices")
	check(o.hint_level() == h0 + 1, "Gary's hint raises hint level (%d -> %d)" % [h0, o.hint_level()])
	# Linda: compliment gives a floppy, only once
	await teleport(o, Vector3(-11.2, 0, -1.5), Vector3(-1, 0, 0))
	var f0: int = o.items.floppy
	o.talk("linda")
	await advance_dialog(o, "Nice calculator")
	check(o.items.floppy == f0 + 1, "Linda gives a floppy")
	# vending machine snack
	o.player.stamina = 10.0
	await teleport(o, Vector3(14.4, 0, -9), Vector3(1, 0, 0))
	o.talk("vending")
	await advance_dialog(o, 0)
	check(o.player.stamina > 90.0, "snack restores stamina (%.0f)" % o.player.stamina)
	# coffee & pager
	for p in o.world.get_children():
		if p is Pickup and p.kind in ["coffee", "pager", "duck", "headphones", "floppy", "books"]:
			o.collect(p)
	await wait(o, 2.6)
	check(o.effects.has("coffee") and o.player.speed_mult > 1.3, "coffee speed boost")
	check(o.effects.has("pager"), "pager active")
	check(o.items.duck == 1, "duck collected")
	await teleport(o, Vector3(11.5, 0, -6.5), Vector3(0, 0, 1))
	o.boss.arrive_by_elevator()
	await wait(o, 1.0)
	await shot(o, "m5_hud_pager")
	# smoking on the patio
	await teleport(o, Vector3(20.0, 0, -8.6), Vector3(0, 0, -1))
	var lungs0 := o.player.lungs
	for p in o.world.get_children():
		if p is Pickup and p.kind == "cigarette":
			o.collect(p)
	await wait(o, 2.0)
	await Game.screenshot("m5_smoking")
	await wait(o, 3.0)
	check(o.nicotine_active() and o.player.lungs <= lungs0 - 19.0, "nicotine focus + lungs cost (%.0f)" % o.player.lungs)
	check(o.player.max_stamina() < 100.0, "max stamina reduced (%.0f)" % o.player.max_stamina())
	await shot(o, "m5_after_smoke")
	# coffee crash only after cup 3+ (keep the day readable)
	o.cups = 3
	o.effects.coffee = 0.05
	await wait(o, 0.3)
	check(o.effects.has("jitters"), "coffee crash -> jitters after cup 3+")
	# Priya's gamble always resolves to a floppy or a penalty
	await teleport(o, Vector3(10.6, 0, 2.3), Vector3(0, 0, -1))
	var f1: int = o.items.floppy
	var pen0 := o.penalties
	o.talk("priya")
	await advance_dialog(o, 0)
	check(o.items.floppy == f1 + 1 or o.penalties > pen0, "Priya helps (or 'helps')")


## Solves the current level's puzzle through the IDE, submits, and chains into the next level.
static func _m7(o: Office) -> void:
	var lv := o.level_index
	o.boss.elevator_timer = 999.0
	print("[test] level %d: %s (%s)" % [lv, o.level.title, o.level.file])
	check(o.desktop.level.has("ticket"), "level %d ticket loaded" % lv)
	if lv == 2:
		o.phone_timer = 0.1
		await wait(o, 0.5)
		check(o.phone_deadline > 0.0, "L2: desk phone rings")
		o.phone_deadline = 0.05
		await wait(o, 0.5)
		check(o.boss.state == "to_desk", "L2: missed call sends the boss to your desk")
		o.boss.leave_and_return()
		o.boss.elevator_timer = 999.0
	if lv == 3:
		await teleport(o, Vector3(1.0, 0, 2.0))
		o.meeting_timer = 0.1
		await wait(o, 0.5)
		check(o.boss.state == "meeting", "L3: surprise meeting - boss hunts you")
		o.boss.leave_and_return()
		o.boss.elevator_timer = 999.0
	await teleport(o, o.world.player_desk.interact_pos)
	o.enter_crt()
	await wait(o, 2.2)
	var ide := o.desktop.ide()
	click_msgbox(o)
	ide._action("run")
	await wait(o, 0.45 * ide.trace.size() + 1.0)
	await shot(o, "m7_l%d_crash" % lv)
	var bugs: Array = o.level.bugs
	if lv == 2:
		# only the NULL check: must be refused because fax is still garbage
		ide.working[6] = bugs[0].fixes[0]
		ide._compile()
		await wait_idle(o)
		check(not ide.main_fixed, "L2: NULL check alone is not enough (requires init)")
		click_msgbox(o)
	for b in bugs:
		if lv == 3 and b.main:
			ide.working[int(b.line) - 1] = b.hacks[0]   # ship the hack on purpose
		else:
			ide.working[int(b.line) - 1] = b.fixes[0]
	ide._compile()
	await wait_idle(o)
	check(ide.main_fixed, "L%d: build green" % lv)
	if lv == 3:
		check(ide.hacks_used() == 1, "L3: hack detected")
	click_msgbox(o)
	ide._action("run")
	await wait(o, 0.45 * ide.trace.size() + 1.0)
	await shot(o, "m7_l%d_fixed" % lv)
	ide._submit()
	await Game.get_tree().create_timer(3.0).timeout
	# the rest of the day's tickets
	while Game.main.screen == o and o.ticket_index < o.tickets.size():
		click_msgbox(o)
		var t2 := o.desktop.ide()
		if t2 == null:
			break
		for b2 in t2.bugs:
			t2.working[int(b2.line) - 1] = b2.fixes[0]
		t2._compile()
		await wait_idle(o)
		check(t2.main_fixed, "L%d ticket %d (%s): build green" % [lv, o.ticket_index + 1, t2.level.file])
		click_msgbox(o)
		t2._submit()
		await Game.get_tree().create_timer(3.0).timeout
	check(Game.main.screen is ReportCard, "L%d: report card shown after all tickets" % lv)
	await Game.screenshot("m7_l%d_report" % lv)
	check(int(Game.save.xp) > 0, "L%d: XP awarded (total %d, career level %d)" % [lv, int(Game.save.xp), Progress.career_level()])
	if lv < Game.LEVEL_COUNT_PLAYABLE:
		Game.main.start_level(lv + 1)
	else:
		Game.main.show_demo_end()
		await Game.get_tree().create_timer(0.8).timeout
		await Game.screenshot("m7_demo_end")
		print("[test] done m7")
		Game.get_tree().quit()


static func _m6(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	await wait(o, 1.0)
	check(Audio.normal_player.playing and Audio.tense_player.playing, "both music loops playing")
	check(Audio.normal_player.stream.loop and Audio.tense_player.stream.loop, "music streams loop")
	var names := ["step", "cough", "click", "key", "error", "ding_ui", "success", "disk", "quack", "chair", "crt_on",
		"blip", "caught", "rustle", "ding", "phone", "intercom", "lighter", "slurp", "vend", "vend_beep", "page",
		"pager", "bsod", "hum", "modem", "startup", "kb_1", "kb_2", "kb_3", "kb_4", "kb_5", "kb_6", "kb_space", "kb_enter"]
	var missing := []
	for n in names:
		if Audio._load(Audio.SFX_DIR + n + ".ogg") == null:
			missing.append(n)
	check(missing.is_empty(), "all %d SFX load (missing: %s)" % [names.size(), str(missing)])
	check(Audio.lowpass.cutoff_hz > 15000.0, "office mix unfiltered (%.0f Hz)" % Audio.lowpass.cutoff_hz)
	# walk into the elevator car -> muffled
	o.open_elevator(false)
	await wait(o, 1.0)
	await teleport(o, Vector3(-17.2, 0, 8.0))
	await wait(o, 1.5)
	check(o.zone.id == "elevator" and Audio.lowpass.cutoff_hz < 1500.0, "elevator muffles music (%.0f Hz)" % Audio.lowpass.cutoff_hz)
	await teleport(o, Vector3(-11.0, 0, 8.0))
	await wait(o, 1.5)
	check(Audio.lowpass.cutoff_hz > 10000.0, "leaving elevator restores music (%.0f Hz)" % Audio.lowpass.cutoff_hz)
	# boss close -> tense loop takes over
	o.boss.arrive_by_elevator()
	o.boss.global_position = Vector3(-12.0, 0, 8.0)
	o.boss.state = "pause"
	o.boss.pause_t = 30.0
	o.boss.immunity = 30.0
	await wait(o, 2.5)
	check(Audio.tense_player.volume_db > Audio.normal_player.volume_db, "tense mix when boss is close (%.1f vs %.1f dB)" % [Audio.tense_player.volume_db, Audio.normal_player.volume_db])
	o.boss.leave_and_return()
	o.boss.elevator_timer = 999.0
	await wait(o, 5.0)
	check(Audio.tense_player.volume_db < Audio.normal_player.volume_db, "relaxes when boss leaves")
	# at the CRT -> muffled
	await teleport(o, o.world.player_desk.interact_pos)
	o.enter_crt()
	await wait(o, 3.0)
	check(o.state == "crt" and Audio.lowpass.cutoff_hz < 1500.0, "CRT muffles music (%.0f Hz)" % Audio.lowpass.cutoff_hz)


## Dev sitting at his desk: facing, seat position, work animation (views from several angles).
static func _sit(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	var d: Dictionary = o.world.player_desk
	await teleport(o, d.interact_pos)
	o.enter_crt()
	await wait(o, 0.6)
	await Game.screenshot("sit_transition")
	await wait(o, 1.6)
	# look at the seated character from outside the CRT
	o.desk_container.modulate.a = 0.0
	o.player.model.visible = true
	o.cam_override = true
	var sp: Vector3 = d.sit_pos
	var face: Vector3 = d.sit_face
	var fwd := Vector3(sin(o.player.model.rotation.y), 0, cos(o.player.model.rotation.y))
	print("[test] sit_face=", face, " model_forward=", fwd, " dot=", fwd.dot(face), " anim=", o.player.model.current)
	check(fwd.dot(face) > 0.9, "Dev faces the monitor")
	var side := face.cross(Vector3.UP).normalized()
	var views := [["sit_rail", sp - face * 3.6 + Vector3(0, 2.9, 0), "Type"], ["sit_side", sp + side * 1.0 + Vector3(0, 1.1, 0), "Click"],
		["sit_front", sp + face * 0.5 + Vector3(0, 1.55, 0), "Type"], ["sit_think", sp + side * 1.0 - face * 0.6 + Vector3(0, 1.2, 0), "Think"]]
	for v in views:
		o.player.model.play(v[2], 1.0, 0.0)
		o.player._work_t = 99.0
		o.cam.global_position = v[1]
		o.cam.look_at(sp + Vector3(0, 0.8, 0) + face * 0.15)
		await wait(o, 0.45)
		await Game.screenshot(v[0])


## Standing up after using the Inbox, timed daily drama, the boss's meetings, and Earl.
static func _days(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	check(o.tickets.size() == 3, "Monday has %d tickets" % o.tickets.size())
	# 1) the stand-up bug: focus the Inbox list (search-as-you-type), then press Q / Circle
	await teleport(o, o.world.player_desk.interact_pos)
	o.enter_crt()
	await wait(o, 2.2)
	click_msgbox(o)
	var m := o.desktop.mail()
	if m:
		m.list.grab_focus()
	var ev := InputEventAction.new()
	ev.action = "cancel"
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait(o, 0.5)
	check(o.state == "office", "Q stands up even with the Inbox list focused (state=%s)" % o.state)
	# 2) daily drama: jump the clock and let the day's events fire
	o.time_left = o.time_total * (1.0 - (701.0 - 540.0) / 480.0)   # 11:41 AM
	await wait(o, 0.6)
	check(o.fired_events.size() >= 3, "Monday's events up to 11:41 fired (%d)" % o.fired_events.size())
	check(o.extra_mail.size() >= 1, "drama email arrived")
	await Game.screenshot("days_event")
	# 3) the boss's scheduled meeting
	o.boss.go_to_meeting(40.0)
	var t0 := 0.0
	while o.boss.state == "to_meeting" and t0 < 25.0:
		await wait(o, 0.5)
		t0 += 0.5
	check(o.boss.state == "in_meeting", "boss reaches the conference room for his meeting (%s)" % o.boss.state)
	o.cam_override = true
	o.cam.global_position = Vector3(5.0, 2.3, -7.4)
	o.cam.look_at(Vector3(6.0, 1.0, -9.8))
	await wait(o, 0.4)
	await Game.screenshot("days_meeting")
	o.cam_override = false
	# 4) Earl wanders, and talks
	var earl: Dictionary = o.world.npc_bodies.get("earl", {})
	check(not earl.is_empty() and earl.node != null, "Earl is in the office")
	var p0: Vector3 = earl.node.position
	var waited := 0.0
	while earl.node.position.distance_to(p0) <= 1.0 and waited < 45.0:   # he rests 9-16 s at each stop
		await wait(o, 1.0)
		waited += 1.0
	check(earl.node.position.distance_to(p0) > 1.0, "Earl wanders (moved %.1f m)" % earl.node.position.distance_to(p0))
	await teleport(o, earl.node.position + Vector3(0.8, 0, 0.8))
	o.talk("earl")
	await wait(o, 0.6)
	await Game.screenshot("days_earl")
	await advance_dialog(o, "Back to work")
	check(o.state == "office", "talking to Earl ends cleanly")


## Regression tests for: boss stuck in one spot, back-to-back catches, elevator trap, day length,
## and the firing screen's text varying.
static func _bossfix(o: Office) -> void:
	var b := o.boss
	check(o.time_total >= 780.0, "workday lasts %.0f s (~%d min) on Normal" % [o.time_total, int(o.time_total / 60)])
	# 1) shoved into a wall with a goal straight through it -> must work his way out
	b.arrive_by_elevator()
	b.elevator_timer = 999.0
	b.immunity = 999.0
	await teleport(o, Vector3(-11.0, 0, 9.0))
	b.global_position = Vector3(2.0, 0, -9.6)       # conference room
	b.state = "patrol"
	b.cur_wp = 14
	b.path = PackedVector3Array([o.world.waypoints[14]])  # out in the cubicle farm, behind the wall
	var start := b.global_position
	await wait(o, 14.0)
	check(b.global_position.distance_to(start) > 2.0, "boss stuck against a wall frees himself (moved %.1f m, state %s)" % [b.global_position.distance_to(start), b.state])
	# 2) after a catch he walks off; standing still in the open must not get you caught again
	await teleport(o, Vector3(-0.5, 0, 2.0), Vector3(1, 0, 0))
	b.immunity = 0.0
	b.global_position = Vector3(1.5, 0, 2.0)
	b.model.face_instant(Vector3(-1, 0, 0))
	b.state = "pause"
	b.pause_t = 99.0
	o.patience = 100.0
	b._catch()
	await advance_dialog(o, 0)
	await wait(o, 12.0)
	var dist := b.global_position.distance_to(o.player.global_position)
	check(o.catches == 1, "no back-to-back catch while standing still (catches=%d)" % o.catches)
	check(dist > 5.0, "boss walked away after the rant (%.1f m, state %s)" % [dist, b.state])
	# 3) elevator held open by the player when he arrives -> he still gets out
	b.leave_and_return()
	b.elevator_timer = 999.0
	await teleport(o, Vector3(-13.0, 0, 9.5))
	o.open_elevator(false)
	await wait(o, 0.3)
	b.arrive_by_elevator()
	b.elevator_timer = 999.0
	b.immunity = 999.0
	await wait(o, 8.0)
	check(b.global_position.x > -15.6, "boss never trapped in the elevator car (x=%.1f)" % b.global_position.x)
	# 4) the firing screen varies
	var seen := {}
	for i in 4:
		var s := BSOD.new()
		s.reason = "review" if i % 2 == 0 else "deadline"
		s._compose()
		seen["\n".join(s.lines)] = true
		s.free()
	check(seen.size() == 4, "firing screen text differs each time (%d unique of 4)" % seen.size())


## Progression, the patience system and the hidden side quest.
static func _m8(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	Game.save.sp = 4
	check(Progress.buy("speed") and Progress.buy("thick") and Progress.buy("sneak"), "skills bought with SP")
	check(Progress.speed_mult() > 1.2 and Progress.patience_loss_mult() < 0.9 and Progress.detect_mult() < 0.9, "skill effects active")
	check(not Progress.can_buy("between"), "hidden skills locked before any anomaly")
	var lv0 := Progress.career_level()
	var msgs := Progress.add_xp(400)
	check(Progress.career_level() > lv0 and msgs.size() > 0 and int(Game.save.sp) >= 1, "XP -> promotion -> skill point (%s)" % str(msgs))
	# patience tiers
	o.change_patience(-50.0, "test")
	check(o.tier == "Irritated" or o.tier == "Furious", "patience loss moves tier (%s, %.0f)" % [o.tier, o.patience])
	o.change_patience(-30.0, "test")
	await wait(o, 0.3)
	check(o.boss.fury and o.tier in ["Furious", "Final Warning"], "furious boss walks faster (%s)" % o.tier)
	await shot(o, "m8_hud_furious")
	# a caught player who claims a fix they didn't make loses more
	o.patience = 70.0
	o._update_tier()
	o.boss.arrive_by_elevator()
	var p0 := o.patience
	o._on_caught()
	await advance_dialog(o, 2)
	check(o.patience < p0, "bluffing about a fix backfires (%.0f -> %.0f)" % [p0, o.patience])
	check(o.patience > 0.0 and Game.main.screen == o, "one catch is survivable")
	o.boss.leave_and_return()
	o.boss.elevator_timer = 999.0
	# desk regeneration
	await teleport(o, o.world.player_desk.interact_pos)
	o.enter_crt()
	await wait(o, 2.2)
	var p1 := o.patience
	await wait(o, 2.0)
	check(o.patience > p1, "working at the desk restores patience (%.1f -> %.1f)" % [p1, o.patience])
	click_msgbox(o)
	var ide := o.desktop.ide()
	var m := o.mystery
	# 1) a code line briefly changes
	m.queue = [{"t": 0.0, "kind": "line"}]
	await wait(o, 0.6)
	check(ide.code.glitch_line > 0, "a line of code changes for a moment (line %d)" % ide.code.glitch_line)
	await Game.screenshot("m8_glitch_line")
	var xp0 := int(Game.save.xp)
	ide.code.glitch_clicked.emit(ide.code.glitch_id)
	check("f1" in Game.save.lore and int(Game.save.xp) > xp0, "clicking it records a fragment + XP")
	# 2) screen glitch
	m.queue = [{"t": 0.0, "kind": "screen"}]
	await wait(o, 2.6)
	await Game.screenshot("m8_screen_glitch")
	await wait(o, 3.0)
	check("f2" in Game.save.lore, "screen glitch witnessed")
	# 3) the anomalous line manifests; fix it through the real editor
	m.manifest_timer = 0.0
	await wait(o, 0.5)
	check(ide.anomaly_visible, "anomalous line manifests at the end of the listing")
	await Game.screenshot("m8_anomaly")
	ide.code.selected = ide.code.anomaly_line
	ide._open_editor()
	await wait(o, 0.3)
	var cp0 := int(Game.save.cp)
	for le in o.desktop.overlay_layer.find_children("*", "LineEdit", true, false):
		le.text = m.lv.anomaly.fix
		le.text_submitted.emit(le.text)
	await wait(o, 0.5)
	check("f3" in Game.save.lore and int(Game.save.cp) == cp0 + 1, "fixing the anomaly: fragment + Cipher point")
	check(not ide.anomaly_visible, "the anomaly is gone")
	click_msgbox(o)
	check(Progress.can_buy("between"), "hidden skill tree unlocked by Cipher")
	o.desktop.open_app("notes")
	await shot(o, "m8_notes")
	o.desktop.open_app("career")
	await shot(o, "m8_career")
	o.exit_crt()
	await wait(o, 0.5)
	o.boss.arrive_by_elevator()
	o.boss.global_position = o.player.global_position + Vector3(2.5, 0, 0)
	o.boss.immunity = 30.0
	o.boss.state = "pause"
	o.boss.pause_t = 30.0
	await wait(o, 0.3)
	o.boss_flicker()
	await wait(o, 0.05)
	await Game.screenshot("m8_flicker")


## The PS1 office pack in place: props on the walls, Steve at the water cooler.
static func _pack(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	o.cam_override = true
	o.player.visible = false
	for v in [["pack_break", Vector3(14.6, 2.2, -3.0), Vector3(10.8, 1.2, -10.8)],
			["pack_farm_north", Vector3(2.0, 2.0, -1.0), Vector3(3.5, 1.4, -7.0)],
			["pack_lobby", Vector3(-9.0, 2.0, 5.0), Vector3(-12.5, 1.3, 11.0)],
			["pack_conference", Vector3(4.5, 2.0, -7.6), Vector3(5.0, 1.2, -11.8)]]:
		o.cam.global_position = v[1]
		o.cam.look_at(v[2])
		await wait(o, 0.5)
		await Game.screenshot(v[0])
	check(o.world.npc_bodies.has("steve") and o.world.npc_bodies.steve.node != null, "Steve is in the office")
	o.player.visible = true
	o.cam_override = false
	await teleport(o, Vector3(10.4, 0, -9.4), Vector3(-0.5, 0, -1))
	o.talk("steve")
	await wait(o, 0.6)
	await Game.screenshot("pack_steve_talk")
	await advance_dialog(o, 1)
	check(o.items.floppy >= 1, "Steve hands over a trial disk")


## Line-up of the whole cast plus head close-ups (model / face-texture check).
static func _cast(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	o.cam_override = true
	o.player.visible = false
	var who := ["dev", "boss", "linda", "gary", "priya", "frank", "steve"]
	var models := []
	for i in who.size():
		var cm := CharModel.new().setup("char_" + who[i])
		cm.position = Vector3(-14.9 + i * 0.95, 0, 10.6)
		o.world.add_child(cm)
		cm.play("Idle", 1.0, 0.0)
		cm.face_instant(Vector3(0, 0, -1))
		models.append(cm)
	o.cam.fov = 50.0
	o.cam.global_position = Vector3(-12.1, 1.25, 6.4)
	o.cam.look_at(Vector3(-12.1, 0.9, 10.6))
	await wait(o, 0.6)
	await Game.screenshot("cast_lineup")
	for pair in [[0, 1], [2, 3], [4, 5]]:
		var mid: float = -14.6 + (pair[0] + 0.5) * 1.0
		o.cam.global_position = Vector3(mid, 1.6, 9.05)
		o.cam.look_at(Vector3(mid, 1.5, 10.6))
		await wait(o, 0.4)
		await Game.screenshot("cast_close_%s_%s" % [who[pair[0]], who[pair[1]]])
	# walking, from the side
	for m in models:
		m.play("Walk")
		m.face_instant(Vector3(1, 0, 0))
	o.cam.global_position = Vector3(-12.1, 1.1, 7.2)
	o.cam.look_at(Vector3(-12.1, 0.9, 10.6))
	await wait(o, 0.37)
	await Game.screenshot("cast_walk")


## Contact sheet of every character animation (rig sanity check).
static func _anims(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	o.cam_override = true
	o.player.visible = false
	var names := ["Idle", "Walk", "Run", "Talk", "Sit", "Type", "Smoke", "Crouch", "Rant"]
	for who in ["dev", "boss", "linda", "priya"]:
		var models := []
		for i in names.size():
			var cm := CharModel.new().setup("char_" + who)
			cm.position = Vector3(-15.4 + i * 0.95, 0, 10.6)
			o.world.add_child(cm)
			cm.play(names[i], 1.0, 0.0)
			cm.face_instant(Vector3(0, 0, -1))
			models.append(cm)
		o.cam.global_position = Vector3(-11.6, 1.2, 4.6)
		o.cam.look_at(Vector3(-11.6, 0.85, 10.6))
		await wait(o, 0.45)
		await Game.screenshot("anims_" + who)
		for m in models:
			m.queue_free()


static func _m1(o: Office) -> void:
	# Earl wanders through the lobby doorway this test walks through: park him for the duration
	if o.world.npc_bodies.has("earl"):
		o.world.npc_bodies.earl.w = {"idx": 0, "path": [], "pause": 9999.0}
	await shot(o, "m1_spawn")
	# walk the aisle east, through the break room to the patio
	var route := [Vector3(6, 0, 2), Vector3(7, 0, -3.25), Vector3(10, 0, -3.5), Vector3(14.5, 0, -3.5),
		Vector3(15.2, 0, -6), Vector3(18.5, 0, -6)]
	var names := ["m1_farm", "m1_farm_north", "m1_break", "", "", "m1_patio"]
	for i in route.size():
		var ok := await walk_to(o, route[i], i > 2)
		print("[test] reached ", i, " ", ok, " zone=", o.zone.get("id"), " pos=", o.player.global_position)
		if names[i] != "":
			await shot(o, names[i])
	# back inside, west to the lobby & elevator
	for p in [Vector3(15, 0, -6), Vector3(14.5, 0, -3.5), Vector3(9.5, 0, -3.25), Vector3(7, 0, -3.25),
			Vector3(6, 0, 2), Vector3(-0.5, 0, 2.6)]:
		await walk_to(o, p, true)
	await shot(o, "m1_mydesk")
	for p in [Vector3(-6.8, 0, 2), Vector3(-6.8, 0, 7.5)]:
		await walk_to(o, p, true)
	await shot(o, "m1_farm_south")
	for p in [Vector3(-9.2, 0, 7.5), Vector3(-11, 0, 8)]:
		await walk_to(o, p, true)
	await shot(o, "m1_lobby")
	await walk_to(o, Vector3(-12, 0, 2.5))
	await walk_to(o, Vector3(-11, 0, -0.5))
	await shot(o, "m1_accounting")
	print("[test] stamina ", o.player.stamina)
	# frame-rate sample while walking through the farm with the boss on screen
	o.boss.arrive_by_elevator()
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	o.player.autopilot = Vector3(1, 0, 0.3)
	while Time.get_ticks_usec() - t0 < 4_000_000:
		var f0 := Time.get_ticks_usec()
		await o.get_tree().process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - f0) / 1000.0)
		frames += 1
	o.player.autopilot = Vector3.ZERO
	var fps := frames / 4.0
	print("[test] average FPS %.1f (worst frame %.1f ms)" % [fps, worst])
	check(fps >= 58.0, "holds 60 fps (%.1f)" % fps)


## Coffee at the desk, chain smoking on the patio, and the Day 4 ERP hack.
static func _vices(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	o.boss.immunity = 999.0
	Game.save.retirement = 0.0
	Game.save.audit = 0.0
	# --- coffee at your desk
	check(int(o.items.coffee) == 1, "the day starts with one cup in your mug")
	await teleport(o, o.world.player_desk.interact_pos, Vector3(0, 0, -1))
	o.enter_crt()
	await wait(o, 2.4)
	var ide := o.desktop.ide()
	var step0 := ide._step_interval()
	var ev := InputEventAction.new()
	ev.action = "sip"
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait(o, 0.3)
	check(o.coffee_active() and int(o.items.coffee) == 0 and o.cups == 1, "sip coffee at the desk (C)")
	check(ide._step_interval() < step0 * 0.8, "coffee speeds up run/step (%.2f -> %.2f)" % [step0, ide._step_interval()])
	await shot(o, "vices_sip")
	check(not o.sip_coffee(), "empty mug: no more sips")
	click_msgbox(o)
	# First cups are clean; jitters only after overdoing it.
	o.effects.coffee = 0.05
	await wait(o, 0.4)
	check(not o.effects.has("jitters"), "first cups: no jitters crash")
	o.cups = 3
	o.effects.coffee = 0.05
	await wait(o, 0.4)
	check(o.effects.has("jitters"), "cup 3+: coffee crash -> jitters")
	await shot(o, "vices_jitters")
	o.exit_crt()
	await wait(o, 2.0)
	# --- break room machine refills the mug
	for p in o.world.get_children():
		if p is Pickup and p.kind == "coffee":
			await teleport(o, p.position + Vector3(0, 0, 0.8), Vector3(0, 0, -1))
			o.collect(p)
	await wait(o, 2.8)
	check(int(o.items.coffee) == o.MUG_MAX, "break room coffee refills the mug (%d)" % int(o.items.coffee))
	# --- chain smoking (patio only)
	await teleport(o, Vector3(20.0, 0, -8.6), Vector3(0, 0, -1))
	for p in o.world.get_children():
		if p is Pickup and p.kind == "cigarette":
			o.collect(p)
	await wait(o, 5.0)
	check(int(o.items.cigarettes) == 4 and o.chain == 1 and o.player.lungs == 80.0, "pack: +5, first one lit (lungs %.0f)" % o.player.lungs)
	await wait(o, 0.2)
	check(o.focus_interact.get("id", "") == "ashtray" and str(o.focus_interact.label).begins_with("Light another"),
		"ashtray offers another (%s)" % o.focus_interact.get("label", "none"))
	await shot(o, "vices_light_another")
	await o.light_up()
	check(o.chain == 2 and o.player.lungs == 60.0 and absf(float(o.effects.get("nicotine", 0)) - 40.0) < 1.0,
		"chain x2: flat -20 lungs, focus refreshed to 40s (%.0f)" % o.player.lungs)
	o.light_up()
	await wait(o, 2.0)
	await Game.screenshot("vices_chain3")
	await wait(o, 5.6)
	check(o.chain == 3 and o.max_chain == 3 and o.player.lungs == 40.0 and float(o.effects.get("nicotine", 0)) > 30.0,
		"chain x3: coughing fit, focus refreshed (lungs %.0f, focus %.0f)" % [o.player.lungs, float(o.effects.get("nicotine", 0))])
	check(o.player.state == "walk", "free to walk after the fit")
	# --- ERP: locked on Monday
	var ep: Vector3 = o.world.erp.interact_pos
	await teleport(o, ep, Vector3(0, 0, -1))
	await wait(o, 0.2)
	check(o.focus_interact.get("id", "") == "erp", "ERP terminal in the server closet")
	o.use_erp()
	check(o.state == "office" and o.erp_locked_reason().contains("ACCESS DENIED"), "locked before Thursday")
	await shot(o, "vices_erp_locked")
	o.level_index = 4
	Game.save.xp = 900
	check(o.erp_locked_reason().contains("Career Level"), "Thursday, but not senior enough")
	Game.save.xp = 1100
	o.use_erp()
	await wait(o, 0.3)
	check(o.state == "erp" and o.erp_term != null and o.player.state == "hack", "Thursday + Lead Developer: terminal opens")
	await shot(o, "vices_erp")
	o.erp_term.run(0)
	await wait(o, 3.6)
	check(o.erp_pending >= 250.0 and absf(o.audit - 4.0) < 0.01, "SKIM: +$%d, audit %.0f%%" % [int(o.erp_pending), o.audit])
	o.erp_term.run(2)
	await wait(o, 2.5)
	await Game.screenshot("vices_erp_siphon")
	await wait(o, 2.6)
	var after_siphon := o.erp_pending
	check(after_siphon > 6000.0 and o.audit > 27.0, "SIPHON the ARCHIVE: $%d, audit %.0f%%" % [int(after_siphon), o.audit])
	o.erp_term.run(2)
	await wait(o, 0.3)
	check(o.erp_pending == after_siphon and o.erp_term.batch.is_empty(), "ARCHIVE locked until tomorrow")
	o.items.floppy = 1
	var a0 := o.audit
	o.erp_term.run(4)  # SCRUB (PROBE is index 3)
	await wait(o, 5.6)
	check(o.audit < a0 and int(o.items.floppy) == 0, "SCRUB the log with a floppy (%.0f -> %.0f%%)" % [a0, o.audit])
	o.erp_audit(50.0 - o.audit)
	check(o._audit_warned == 1, "50%: Accounting is counting")
	var ev2 := InputEventAction.new()
	ev2.action = "cancel"
	ev2.pressed = true
	Input.parse_input_event(ev2)
	await wait(o, 0.3)
	check(o.state == "office" and o.player.state == "walk" and o.erp_term == null, "log off")
	# --- 5 PM: transfers clear, report card, end of week
	var pend := o.erp_pending
	o.ticket_index = o.tickets.size() - 1
	o.level_submit({"compile_fails": 0, "hacks": 0, "bonus": 0, "bonus_total": 0})
	check(absf(float(Game.save.retirement) - pend) < 0.01 and float(Game.save.audit) >= 50.0,
		"transfers clear at 5 PM: fund $%d" % int(Game.save.retirement))
	await Game.get_tree().create_timer(1.0).timeout
	await Game.screenshot("vices_report")
	Game.save.retirement = 52000.0
	Game.main.show_demo_end()
	await Game.get_tree().create_timer(0.8).timeout
	await Game.screenshot("vices_week_end")
	print("[test] done vices")
	Game.get_tree().quit()


## Audit risk hits 100%: fired, and the fund is seized.
static func _audit(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	o.boss.immunity = 999.0
	o.level_index = 4
	Game.save.xp = 1100
	Game.save.retirement = 12000.0
	await teleport(o, o.world.erp.interact_pos, Vector3(0, 0, -1))
	o.use_erp()
	await wait(o, 0.3)
	o.audit = 95.0
	o.erp_term.run(1)
	await wait(o, 4.5)
	check(Game.main.screen is BSOD and (Game.main.screen as BSOD).reason == "audit", "100% audit risk: fired")
	check(float(Game.save.retirement) == 0.0 and float(Game.save.audit_seized) > 12000.0,
		"fund seized ($%d)" % int(Game.save.audit_seized))
	await Game.get_tree().create_timer(1.2).timeout
	await Game.screenshot("audit_bsod")
	print("[test] done audit")
	Game.get_tree().quit()

## Smooth camera move for the trailer / gallery cinematics.
static func cam_dolly(o: Office, from_pos: Vector3, from_look: Vector3, to_pos: Vector3, to_look: Vector3, secs: float) -> void:
	o.cam_override = true
	var t := 0.0
	while t < secs:
		var u := clampf(t / secs, 0.0, 1.0)
		u = u * u * (3.0 - 2.0 * u)
		o.cam.global_position = from_pos.lerp(to_pos, u)
		o.cam.look_at(from_look.lerp(to_look, u), Vector3.UP)
		await o.get_tree().process_frame
		t += o.get_process_delta_time()


## Atmospheric 90s teaser + montage for Steam (--write-movie). Mood only — no systems spoilers.
## Cleaner lighting, letterbox captions, quick montage, title last. See marketing/TRAILER_NOTES_90s.md.
static func _trailer(o: Office) -> void:
	var cards := TrailerCards.new()
	Game.main.add_child(cards)
	var b := o.boss
	b.elevator_timer = 999.0
	b.immunity = 999.0
	b.detection = 0.0
	b.visible = true
	b.state = "pause"
	if o.hud:
		o.hud.visible = false
	# Cleaner trailer look: no CRT scanline veil, brighter fog so the office reads.
	if Game.main and Game.main.scanlines:
		Game.main.scanlines.visible = false
	o._set_fog([Color(0.22, 0.23, 0.26), 9.0, 28.0])
	Audio.set_music_mode("off")  # theme + VO mixed in post
	# --- 1) establishing — brighter aisle dolly ---
	await teleport(o, Vector3(-2.0, 0, 4.0), Vector3(1, 0, -0.2))
	o.player.visible = false
	b.visible = false
	o.cam_override = true
	# GTA-flavored satirical city cards (office edition)
	cards.card("IN A CITY OF CUBICLES", 2.3, "nineteen ninety-six", Color8(255, 255, 255))
	await cam_dolly(o,
		Vector3(-4.8, 2.6, 8.2), Vector3(2.5, 1.0, 1.2),
		Vector3(-1.2, 2.1, 5.8), Vector3(4.0, 1.05, 1.5), 4.0)
	cards.clear()
	cards.black(0.12)
	await wait(o, 0.12)
	# --- 2) CRT glow — typing silhouette ---
	o.player.visible = true
	var desk = o.world.player_desk
	await teleport(o, desk.sit_pos, desk.sit_face)
	o.player.sit_at(desk.sit_pos, desk.sit_face)
	o.player.model.play("Type")
	cards.card("ONE MAN. ONE BUILD.", 1.7, "", Color8(255, 255, 255))
	await cam_dolly(o,
		Vector3(1.6, 1.75, 7.0), Vector3(-0.5, 1.1, 5.2),
		Vector3(0.7, 1.4, 5.95), Vector3(-0.75, 1.2, 5.3), 3.0)
	cards.clear()
	cards.black(0.1)
	await wait(o, 0.1)
	# --- 3) CODE MONTAGE — BugTrack flashes ---
	cards.card("THE CODE NEVER SLEEPS", 1.4, "", Color8(255, 255, 255))
	o.enter_crt()
	await wait(o, 0.85)
	cards.clear()
	var ide = o.desktop.ide() if o.desktop else null
	if ide:
		ide._toggle_bp(6)
		ide._action("run")
		Audio.sfx("kb_enter")
		await wait(o, 1.5)
		ide.code.selected = 5
		ide._open_editor()
		await wait(o, 1.0)
		for c in o.desktop.overlay_layer.get_children():
			c.queue_free()
		ide.working[4] = "for (i = 0; i < count; i++) {"
		ide._compile()
		Audio.sfx("success")
		await wait(o, 0.95)
		ide.code.breakpoints.clear()
		ide._action("run")
		await wait(o, 1.3)
	else:
		await wait(o, 3.0)
	o.exit_crt()
	await wait(o, 0.35)
	cards.black(0.1)
	await wait(o, 0.1)
	# --- 4) the suit approaches ---
	b.visible = true
	b.global_position = Vector3(7.2, 0, 1.55)
	b.model.face_instant(Vector3(-1, 0, 0))
	b.model.play("Walk")
	cards.card("AND THE BOSSES WANT BLOOD", 1.8, "(or at least a build)", Color8(255, 255, 255))
	var t := 0.0
	while t < 3.0:
		var u := t / 3.0
		b.global_position = Vector3(7.2 - u * 3.6, 0, 1.55)
		o.cam.global_position = Vector3(-1.2, 1.95, 5.6)
		o.cam.look_at(Vector3(3.8 - u * 1.2, 1.25, 1.55), Vector3.UP)
		await o.get_tree().process_frame
		t += o.get_process_delta_time()
	cards.clear()
	cards.black(0.1)
	await wait(o, 0.1)
	# --- 5) office life montage ---
	o.player.state = "walk"
	await teleport(o, Vector3(-9.2, 0, -6.4), Vector3(-1, 0, 0))
	o.player.model.play("Idle")
	b.visible = false
	o.cam.global_position = Vector3(-6.2, 1.9, -4.5)
	o.cam.look_at(Vector3(-10.5, 1.15, -7.2), Vector3.UP)
	await wait(o, 1.0)
	# patio smoke pan
	await teleport(o, Vector3(20.0, 0, -8.6), Vector3(0, 0, -1))
	o._set_fog([Color(0.45, 0.55, 0.65), 12.0, 40.0])
	for p in o.world.get_children():
		if p is Pickup and p.kind == "cigarette":
			o.collect(p)
			break
	o.cam_override = true
	cards.card("TAKE A BREAK.  THEY WON'T.", 1.6, "", Color8(255, 255, 255))
	await cam_dolly(o,
		Vector3(17.4, 1.65, -6.0), Vector3(20.2, 1.15, -9.0),
		Vector3(18.6, 1.45, -6.8), Vector3(20.3, 1.25, -8.9), 2.5)
	cards.clear()
	await wait(o, 0.25)
	# aisle pressure
	o._set_fog([Color(0.22, 0.23, 0.26), 9.0, 28.0])
	b.visible = true
	await teleport(o, Vector3(0.2, 0, 2.4), Vector3(1, 0, 0))
	o.player.model.play("Walk")
	b.global_position = Vector3(5.2, 0, 1.5)
	b.model.face_instant(Vector3(-1, 0, 0))
	b.model.play("Walk")
	o.cam.global_position = Vector3(-2.5, 2.3, 5.2)
	o.cam.look_at(Vector3(2.2, 1.1, 1.8), Vector3.UP)
	cards.card("CLOCK OUT... IF YOU CAN", 1.5, "", Color8(255, 255, 255))
	t = 0.0
	while t < 1.55:
		var u2 := t / 1.55
		b.global_position = Vector3(5.2 - u2 * 1.5, 0, 1.5)
		o.player.global_position = Vector3(0.2 + u2 * 0.6, 0, 2.4)
		await o.get_tree().process_frame
		t += o.get_process_delta_time()
	cards.clear()
	# --- 6) title slam ---
	cards.black(0.35)
	await wait(o, 0.35)
	cards.end_card()
	Audio.sfx("ding")
	await wait(o, 3.6)
	cards.clear()
	if o.hud:
		o.hud.visible = true
	if Game.main and Game.main.scanlines:
		Game.main.scanlines.visible = bool(Game.settings.scanlines)
	o.player.visible = true
	print("[test] done trailer")


## Staged marketing shots (store page / socials): a fixed camera so both Dev and the boss are framed.
static func _gallery(o: Office) -> void:
	var b := o.boss
	b.elevator_timer = 999.0
	b.immunity = 0.0
	# 1) spotted in the aisle: suspicion meter climbing
	await teleport(o, Vector3(0.2, 0, 2.2), Vector3(-0.6, 0, 1))
	b.visible = true
	b.global_position = Vector3(4.2, 0, 1.6)
	b.model.face_instant(Vector3(-1, 0, 0.12))
	b.model.play("Walk")
	b.state = "pause"
	b.detection = 0.55
	o.cam_override = true
	o.cam.global_position = Vector3(-2.6, 2.4, 5.2)
	o.cam.look_at(Vector3(2.0, 1.0, 1.8), Vector3.UP)
	await wait(o, 0.25)
	b.detection = 0.55
	await Game.screenshot("gallery_stealth")
	# 2) hiding under an empty desk while he walks right past
	b.detection = 0.0
	b.immunity = 999.0
	var spot: Dictionary = {}
	for s in o.world.hide_spots:
		if s.id == "desk_c1":
			spot = s
	o.cam_override = false
	await teleport(o, spot.pos + Vector3(0, 0, 0.6))
	o._try_hide(spot)
	await wait(o, 0.6)
	b.global_position = spot.pos + Vector3(1.6, 0, 1.1)
	b.model.face_instant(Vector3(-1, 0, 0))
	b.model.play("Walk")
	o.cam_override = true
	o.cam.global_position = spot.pos + Vector3(1.9, 1.05, 2.9)
	o.cam.look_at(spot.pos + Vector3(0.1, 0.45, 0), Vector3.UP)
	await wait(o, 0.3)
	await Game.screenshot("gallery_hide")
	# 3) hard at work — 3D sit at the CRT with the boss looming (no desktop overlay)
	if o.player.state == "hide":
		o._unhide()
	o.cam_override = false
	b.immunity = 999.0
	b.detection = 0.0
	b.global_position = Vector3(2.8, 0, 3.2)
	b.model.face_instant(Vector3(-1, 0, -0.2))
	b.model.play("Walk")
	var desk = o.world.player_desk
	await teleport(o, desk.sit_pos, desk.sit_face)
	o.player.sit_at(desk.sit_pos, desk.sit_face)
	o.player.model.play("Type")
	o.cam_override = true
	o.cam.global_position = Vector3(0.95, 1.55, 6.25)
	o.cam.look_at(Vector3(-0.65, 1.1, 5.25), Vector3.UP)
	await wait(o, 0.35)
	await Game.screenshot("gallery_desk")
	# 4) break room / water cooler
	o.player.state = "walk"
	o.cam_override = false
	await teleport(o, Vector3(-9.2, 0, -6.8), Vector3(-1, 0, 0))
	o.cam_override = true
	o.cam.global_position = Vector3(-6.5, 2.0, -4.2)
	o.cam.look_at(Vector3(-10.5, 1.0, -7.2), Vector3.UP)
	await wait(o, 0.3)
	await Game.screenshot("gallery_break_room")
	# 5) basement year panel (staged — four clues unlocked)
	o.cam_override = false
	o.level_index = 4
	Game.save.basement_clues = ["b_mail", "b_closet", "b_chang", "b_probe"]
	Game.save.basement_open = false
	await teleport(o, Vector3(-14.2, 0, 0.0), Vector3(-1, 0, 0))
	o.basement._open_panel()
	await wait(o, 0.5)
	await Game.screenshot("gallery_basement_panel")
	o.basement.cancel_panel()
	# 6) coworker dialog frame
	await teleport(o, Vector3(-10.4, 0, -7.6), Vector3(-1, 0, 0))
	o.talk("gary")
	await wait(o, 0.7)
	await Game.screenshot("gallery_dialog")
	if o.dialog_box != null and o.dialog_box.visible:
		o.dialog_box.visible = false
		o.dialog_box.waiting_choice = false
	o.state = "office"
	o.player.state = "walk"

## Playable developers + difficulty: run with --hero=<id> [--difficulty=<id>].
static func _heroes(o: Office) -> void:
	var hid := Hero.id()
	o.boss.elevator_timer = 999.0
	print("[test] hero=%s difficulty=%s" % [hid, Hero.difficulty().id])
	check(o.player.model.get_child(0).name.to_lower().contains(hid) or ResourceLoader.exists("res://assets/models/char_%s.glb" % hid),
		"%s: model char_%s loads" % [hid, hid])
	check(ResourceLoader.exists("res://assets/portraits/%s.png" % hid), "%s: portrait exists" % hid)
	var st: Dictionary = Hero.info().stats
	# stats really change the game
	if int(st.debug) >= 5:
		check(Progress.speed_mult() > 1.25 and Hero.hint_bonus() == 1, "%s: debug 5 = faster steps + hint bonus" % hid)
	if int(st.hack) >= 5:
		check(Hero.erp_career(5) == 3 and Hero.hack_risk_mult() < 0.7, "%s: hack 5 = ERP at career 3, less audit risk" % hid)
	if int(st.charisma) >= 5:
		check(Hero.npc_bonus() and Hero.patience_regen() > 1.3, "%s: charisma 5 = better talk + faster patience" % hid)
	check(absf(o.time_total - 900.0 * Hero.time_mult()) < 1.0, "%s: day length follows difficulty (%.0f s)" % [hid, o.time_total])
	# NPC dialog: the character's own words, and the options only they get
	await teleport(o, o.world.npc_bodies.gary.pos + o.world.npc_bodies.gary.face * 0.9, -o.world.npc_bodies.gary.face)
	o.talk("gary")
	for i in 40:     # click through Gary's opening line until the choices show
		await o.get_tree().create_timer(0.25).timeout
		if o.dialog_box.waiting_choice:
			break
		o.dialog_box.shown = o.dialog_box.full_text.length()
		o.dialog_box.line_done.emit()
	await wait(o, 0.3)
	var labels: Array = o.dialog_box.choices.duplicate()
	print("[test] gary choices: ", labels)
	var gary: Dictionary = o.dialog_data.npcs.gary.tree.start
	var expect0: String = Hero.text(str(gary.choices[0].get("text_" + hid, gary.choices[0].text)))
	check(labels.size() > 0 and str(labels[0]) == expect0, "%s: speaks in their own words to Gary" % hid)
	var excl := 0
	var shared := 0
	for c in gary.choices:
		if not o._choice_available("gary", c):     # the game's own rule (only / once / day / follow-ups)
			continue
		if c.has("only"):
			excl += 1
		else:
			shared += 1
	check(labels.size() == shared + excl, "%s: %d exclusive option(s) with Gary (%d shared)" % [hid, excl, shared])
	await Game.screenshot("heroes_%s_gary" % hid)
	await advance_dialog(o, labels.size() - 1)
	await wait(o, 0.5)
	# the talk-back when caught is the character's own
	var sig: String = str(Hero.info().recover.text)
	print("[test] signature talk-back: ", sig)
	check(sig != "", "%s: has a signature talk-back" % hid)
	await shot(o, "heroes_%s_walk" % hid)
	var kit := o.kit
	# weakness
	if kit.talk_cost() > 0.0:
		check(o.penalties >= kit.talk_cost(), "%s: weakness (%s) cost time after talking" % [hid, kit.weakness.name])
	if float(kit.weakness.get("noise", 1.0)) > 1.0:
		check(Hero.runtime_noise > 1.3, "%s: weakness (%s) makes footsteps louder" % [hid, kit.weakness.name])
	# vice: craving -> withdrawal -> satisfied
	o.effects.erase("satisfied")   # (Brad's chat with Gary already fed his vice)
	kit.craving = 99.99
	await wait(o, 1.0)
	check(kit.in_withdrawal(), "%s: ignoring the vice (%s) causes withdrawal" % [hid, kit.vice.name])
	await shot(o, "heroes_%s_withdrawal" % hid)
	kit.satisfy(str(kit.vice.satisfy))
	check(not kit.in_withdrawal() and kit.satisfied() and kit.craving == 0.0, "%s: feeding the vice cures it" % hid)
	# ability
	var where: String = kit.ability.get("where", "any")
	var b := o.boss
	if where == "crt":
		o.enter_crt()
		await wait(o, 2.4)
	elif kit.ability.id == "water_cooler":
		b.visible = true
		b.state = "pause"
		b.global_position = o.player.global_position + Vector3(3, 0, 0)
	else:
		b.visible = true
		b.detection = 0.6
	var c0 := kit.charges
	var used := kit.use()
	await wait(o, 0.4)
	check(used and kit.charges == c0 - 1, "%s: ability %s fires (%d left)" % [hid, kit.ability_name(), kit.charges])
	match str(kit.ability.id):
		"look_busy":
			check(b.detection == 0.0, "look busy: suspicion wiped")
		"deep_focus":
			check(o.effects.has("focus") and o.desktop.ide()._step_interval() < 0.2, "deep focus: steps 3x faster")
		"kill_switch":
			check(o.effects.has("blackout") and b.immunity > 10.0, "kill switch: the boss is blind")
		"water_cooler":
			check(b.state == "hold", "water cooler: the boss is stuck telling a story")
		"god_mode":
			await wait(o, 4.0)
			check(o.desktop.ide().main_fixed, "god mode: the bug fixes itself")
	await Game.screenshot("heroes_%s_ability" % hid)
	if kit.charges == 0:
		check(not kit.use(), "%s: no charges left, ability refuses" % hid)
	# headphones: your own walkman track, NOW PLAYING, and Brad sings along (no stealth bonus)
	var wm: Dictionary = Hero.info().walkman
	o.effects["headphones"] = 20.0
	o.put_on_headphones()
	await wait(o, 1.2)
	check(Audio.walkman_player.playing and Audio.walkman_player.stream == Audio._load(Audio.WALKMAN_DIR + str(wm.track) + ".ogg", true),
		"%s: headphones play their track (%s - %s)" % [hid, wm.artist, wm.title])
	check(Audio.walkman_level > 0.5, "%s: walkman fades in over the office music" % hid)
	if wm.get("sings", false):
		check(o.boss.hear_mult() == 1.0, "%s: sings along, so no stealth bonus" % hid)
	else:
		check(o.boss.hear_mult() < 1.0, "%s: headphones make the boss notice less" % hid)
	await Game.screenshot("heroes_%s_walkman" % hid)
	o.effects["headphones"] = 0.05
	await wait(o, 2.0)
	check(Audio.walkman_level < 0.1, "%s: headphones off, the track fades out" % hid)

## The replay loop: generated bugs, perks, events, streaks, achievements, golden ducks, banter.
## Run with e.g. --mode=quick --perks=sticky_notes,thermos --event=printer_jam --weeks=3 --difficulty=deathmarch
static func _loop(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	# every bug family generates a consistent, solvable ticket
	var fams := {}
	for s in 60:
		var t := BugGen.generate(s * 7 + 1, 1 + s % 3)
		fams[t.family] = true
		var b: Dictionary = t.bugs[0]
		var ok: bool = t.code.size() >= int(b.line) and t.trace.size() > 2 and t.fixed_trace.size() > 2
		ok = ok and t.trace[-1].size() == 4 and t.fixed_trace[-1].size() == 3 and b.fixes[0] in b.options
		if not ok:
			check(false, "generated ticket %d (%s) is consistent" % [s, t.family])
			break
	check(fams.size() == BugGen.FAMILIES.size(), "all %d bug families generate (%s)" % [fams.size(), ", ".join(fams.keys())])
	# mode / generated level
	print("[test] mode=%s level=%s file=%s family=%s" % [Run.mode(), o.level.get("title", ""), o.level.get("file", ""), o.level.get("family", "-")])
	if Run.mode() == "quick":
		check(o.level.get("generated", false) and o.tickets.size() == 1, "Quick Shift: one generated ticket")
		check(o.time_total < 400.0, "Quick Shift: a short day (%.0f s)" % o.time_total)
	# perks
	for p in Game.save.perks:
		check(Run.has(p), "perk active: %s" % Run.perk_data()[p].name)
	if Run.has("sticky_notes"):
		check(o.hint_level() >= 2, "Sticky Notes: +1 hint level (%d)" % o.hint_level())
	# solve the generated ticket for real: streak, achievement, confetti
	await teleport(o, o.world.player_desk.interact_pos, Vector3(0, 0, -1))
	o.enter_crt()
	await wait(o, 2.4)
	var ide := o.desktop.ide()
	var bug: Dictionary = ide.bugs[0]
	ide.working[int(bug.line) - 1] = bug.fixes[0]
	ide._sync_lines()
	ide._compile()
	await wait(o, 4.5)
	check(ide.main_fixed, "generated bug compiles green with its fix")
	await Game.screenshot("loop_confetti")
	# events
	if Game.args.has("event"):
		for i in 40:
			await o.get_tree().process_frame
		check(o.day_events.is_on(str(Game.args.event)), "office event running: %s" % o.day_events.current_name())
		if Game.args.event == "printer_jam":
			check(o.boss.hear_mult() < 0.5, "printer jam: the boss can barely hear you")
	# banter / simulation
	print("[test] sim chance %.2f tier %d" % [Banter.sim_chance(), Banter.sim_tier()])
	if int(Game.meta.get("weeks_done", 0)) >= 1 and str(Game.save.difficulty) == "deathmarch":
		check(Banter.sim_chance() > 0.15, "replay on Death March: self-aware lines can surface (%.2f)" % Banter.sim_chance())
		var sl := Banter.sim_npc("earl", o.rng)
		check(sl.size() > 0, "Earl questions reality: \"%s\"" % str(sl[0]))
		check(Achievements.has("simulation"), "achievement: noticing 1996 never ends")
	else:
		check(Banter.sim_chance() == 0.0, "first week: nobody questions reality yet")
	check(Banter.greet("gary") != "", "Gary greets %s their own way: \"%s\"" % [Hero.hero_name(), Banter.greet("gary")])
	ide._submit()
	await Game.get_tree().create_timer(3.5).timeout
	check(Run.streak() >= 1, "closing a ticket starts a no-catch streak (%d)" % Run.streak())
	check(Achievements.has("first_fix"), "achievement unlocked: Hello, World")
	await Game.screenshot("loop_report")

## Desktop games: open each, let it run a moment (auto-launch the ball / let pieces fall), screenshot.
static func _apps(o: Office) -> void:
	o.boss.elevator_timer = 999.0
	await teleport(o, o.world.player_desk.interact_pos, Vector3(0, 0, -1))
	o.enter_crt()
	await wait(o, 2.4)
	for id in str(Game.args.get("apps", "pinball")).split(","):
		var w: WinWindow = o.desktop.open_app(id)
		check(w != null, "desktop app opens: %s" % id)
		await wait(o, 0.6)
		await Game.screenshot("apps_%s_start" % id)
		var app: Node = w.content.get_child(0) if w and w.content.get_child_count() > 0 else null
		if app and app.has_method("autoplay"):
			if id == "stack":
				app.rng.seed = 1996                # same deal every run: the test is repeatable
				app._reset()
				await app.autoplay(o, 18)          # stop mid-game for the screenshot
				await Game.screenshot("apps_stack_midgame")
			await app.autoplay(o)
		if app and app.get("stats") != null:
			print("[test] %s stats: %s  score=%d" % [id, str(app.stats), int(app.get("score"))])
		if id == "pinball" and app:
			check(app.stats.hits >= 3, "pinball: the ball plays the table (%d hits)" % app.stats.hits)
			check(app.stats.escapes == 0, "pinball: the ball never leaves the cabinet")
			check(app.score > 0, "pinball: scores points (%d)" % app.score)
		if id == "stack" and app:
			print("[test] stack: rows=%d score=%d level=%d over=%s" % [app.rows_compiled, app.score, app.level, str(app.over)])
			check(app.rows_compiled >= 3, "stack overflow: the bot compiles rows (%d)" % app.rows_compiled)
			var shapes_ok := true
			for k in StackApp.SHAPES:
				var n: int = StackApp.SHAPES[k].size()
				if n == 4:
					shapes_ok = false
			check(shapes_ok, "stack overflow: its own 3- and 5-cell pieces (no 4-cell tetrominoes)")
			# a bug row needs two compiles
			app._reset()
			for x in StackApp.COLS:
				app.grid[StackApp.ROWS - 1][x] = {"k": "C", "bug": x == 3}
			app._compile()
			var still_there: bool = typeof(app.grid[StackApp.ROWS - 1][0]) == TYPE_DICTIONARY
			app._compile()
			var gone: bool = typeof(app.grid[StackApp.ROWS - 1][0]) != TYPE_DICTIONARY
			check(still_there and gone, "stack overflow: a bug row survives the first compile, clears on the second")
		await wait(o, 2.0)
		await Game.screenshot("apps_%s_play" % id)
		if w:
			w.closed.emit()          # close it the way the X button does (the desktop forgets it)
			w.queue_free()
		await wait(o, 0.4)