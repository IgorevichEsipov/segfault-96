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
		_:
			push_warning("unknown autotest " + test_name)
	print("[test] done ", test_name)
	o.get_tree().quit()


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
	ide._submit()
	await wait(o, 2.5)
	print("[test] state after submit=", o.state)


static func _m1(o: Office) -> void:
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
	for p in [Vector3(-6.8, 0, 2), Vector3(-6.8, 0, 9.2)]:
		await walk_to(o, p, true)
	await shot(o, "m1_farm_south")
	for p in [Vector3(-8, 0, 7.5), Vector3(-11, 0, 8)]:
		await walk_to(o, p, true)
	await shot(o, "m1_lobby")
	await walk_to(o, Vector3(-12, 0, 2.5))
	await walk_to(o, Vector3(-11, 0, -0.5))
	await shot(o, "m1_accounting")
	print("[test] stamina ", o.player.stamina)
