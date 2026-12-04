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
