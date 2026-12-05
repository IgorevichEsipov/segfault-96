class_name BasementMystery
extends Node
## THE BASEMENT mystery ladder: gather scattered clues across the week, then override
## the elevator panel with 1971. Character strengths open different routes to the same floor.

signal clue_found(id: String)
signal opened

var office: Node
var data: Dictionary = {}
var _panel_open := false
var _layer: CanvasLayer
var _ui: Control


func setup(o: Node) -> void:
	office = o
	data = Game.load_json("res://data/basement.json")
	if typeof(Game.save.get("basement_clues")) != TYPE_ARRAY:
		Game.save.basement_clues = []
	_seed_day()


func clues() -> Array:
	return Game.save.get("basement_clues", [])


func count() -> int:
	return clues().size()


func has_clue(id: String) -> bool:
	return id in clues()


func opened_before() -> bool:
	return bool(Game.save.get("basement_open", false))


func need() -> int:
	return int(data.get("access", {}).get("need_clues", 4))


func day_ready() -> bool:
	return office.level_index >= int(data.get("access", {}).get("day_min", 4))


func can_attempt() -> bool:
	return day_ready() and count() >= need() and not opened_before()


func prefer_ok(clue: Dictionary) -> bool:
	var pref: Array = clue.get("prefer", [])
	if pref.is_empty():
		return true
	# Preferred heroes always qualify; others can still find it later / via other routes.
	return Hero.id() in pref or count() >= 2


## Grant a clue once. Returns true if new.
func grant(id: String, silent := false) -> bool:
	if not data.get("clues", {}).has(id):
		return false
	if has_clue(id):
		return false
	var c: Dictionary = data.clues[id]
	if office.level_index < int(c.get("day_min", 1)):
		return false
	if not prefer_ok(c) and c.get("via", "") == "talk":
		# Non-preferred heroes still get a soft tip instead of the full clue.
		if not silent:
			office.hud.toast("They almost said something about a floor that isn't on the directory.", 3.0, Color(0.7, 0.75, 0.9))
		return false
	Game.save.basement_clues.append(id)
	Game.save_game()
	clue_found.emit(id)
	if not silent:
		Audio.sfx("page")
		office.hud.toast("BASEMENT CLUE  (%d/%d)\n%s\n— written to NOTES.TXT" % [count(), need(), c.title], 4.5, Color(0.75, 0.9, 1.0))
		office.hud.popup("Clue: %s" % c.title, Color(0.6, 0.85, 1.0))
	# Chang/analyst: once you have two clues, auto-surface the year if they have the pattern skill or debug 5
	if count() >= 2 and (Hero.stat("debug") >= 5 or Progress.rank("pattern") >= 1) and not has_clue("b_chang"):
		if data.clues.has("b_chang") and office.level_index >= int(data.clues.b_chang.day_min):
			call_deferred("_auto_pattern")
	return true


func _auto_pattern() -> void:
	grant("b_chang")


func _seed_day() -> void:
	# Security circular lands in the Inbox mid-week without needing a conversation.
	if office.level_index >= 2 and not has_clue("b_mail"):
		office.extra_mail.append({
			"from": "security@meridian",
			"subject": "RE: Elevator B-stop (do not circulate)",
			"body": "Elevator B-stop remains disabled.\nAny attempt to strobe the car panel in the sequence YEAR-OF-INSTALL will page SUPERVISOR.DAEMON.\n\n- Building Security",
			"basement": "b_mail"
		})


## Supply-closet search (stealth / physical route).
func search_closet() -> void:
	if has_clue("b_closet"):
		office.hud.toast("Same stencil. Same chalk. Still no mop that fits.", 2.5, Color(0.8, 0.8, 0.9))
		return
	if office.level_index < int(data.clues.b_closet.day_min):
		office.hud.toast("Just mops and toner. Something's painted under the dust, but you can't make it out yet.", 3.0)
		return
	if Hero.stat("stealth") < 3 and Hero.id() not in data.clues.b_closet.get("prefer", []):
		office.hud.toast("You kick a mop. Dust. Nothing useful - maybe someone quieter would notice.", 3.0, Color(1, 0.8, 0.6))
		return
	grant("b_closet")


## ERP PROBE result.
func from_probe() -> void:
	grant("b_probe")


func elevator_label() -> String:
	if opened_before():
		return "Elevator (B sealed again)"
	if can_attempt():
		return "Elevator service panel"
	if day_ready() and count() > 0:
		return "Press the elevator button (%d/%d clues)" % [count(), need()]
	return "Press the elevator button"


func on_elevator() -> void:
	if opened_before():
		office.hud.toast("The B-stop is sealed again. Facilities works fast.", 3.0, Color(0.7, 0.75, 0.85))
		office.open_elevator(false)
		return
	if can_attempt():
		_open_panel()
		return
	if day_ready() and count() > 0 and count() < need():
		office.hud.toast("%s\nClues %d/%d. Keep asking. Keep reading." % [
			data.access.get("hint_partial", "Not yet."), count(), need()], 4.0, Color(0.85, 0.9, 1.0))
	office.open_elevator(false)


func _open_panel() -> void:
	if _panel_open:
		return
	_panel_open = true
	office.state = "dialog"
	office.player.state = "busy"
	_layer = CanvasLayer.new()
	_layer.layer = 12
	office.add_child(_layer)
	var panel := Control.new()
	panel.set_script(load("res://scripts/office/basement_panel.gd"))
	panel.size = Vector2(640, 480)
	panel.set("basement", self)
	_layer.add_child(panel)
	_ui = panel
	Audio.sfx("ding_ui")


func submit_code(code: String) -> void:
	_close_panel()
	var want: String = str(data.access.get("code", "1971"))
	if code == want:
		_success()
	else:
		Audio.sfx("error")
		office.hud.toast(str(data.access.get("wrong", "Denied.")), 4.0, Color(1, 0.5, 0.4))
		office.change_patience(-8.0, "Unauthorized elevator call")
		office.apply_penalty(10.0, "Panel lockout")
		office.open_elevator(false)


func cancel_panel() -> void:
	_close_panel()
	office.open_elevator(false)


func _close_panel() -> void:
	_panel_open = false
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_ui = null
	if office.state == "dialog":
		office.state = "office"
	if office.player.state == "busy":
		office.player.state = "walk"


func _success() -> void:
	Game.save.basement_open = true
	# Tie into Archive lore: reaching B confirms the retention floor.
	if Progress.add_fragment("f12", 40) and office.mystery and office.mystery.data.fragments.has("f12"):
		office.mystery.fragment_found.emit("f12", office.mystery.data.fragments.f12)
	var msgs := Progress.add_xp(120)
	office.on_promotions(msgs)
	Achievements.unlock("basement")
	Game.save_game()
	opened.emit()
	Audio.sfx("modem", -4.0)
	office.hud.day_card(str(data.access.get("success_title", "LEVEL B")), "Meridian Retention Floor", 4.0)
	await office.get_tree().create_timer(4.2).timeout
	office.hud.toast(str(data.access.get("success", "")), 8.0, Color(0.7, 1.0, 0.85))
	office.items.floppy = int(office.items.floppy) + 2
	office.change_patience(12.0, "You came back")
	office.hud.popup("Maintenance floppies +2", Color(0.6, 0.85, 1.0))
