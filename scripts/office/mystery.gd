class_name Mystery
extends Node
## THE ARCHIVE - the hidden side quest. Subtle, optional anomalies that escalate per level:
##  * a code line briefly changes into something it shouldn't say (click it while it's wrong)
##  * a ~5 s screen glitch on the CRT with a one-frame flash of text
##  * an anomalous line that manifests at the end of the listing for a few seconds, then
##    vanishes; fix it while it's there for bonus XP and Cipher points
##  * (L3+) the boss flickers in the hallway; (L4+) mail from nobody
## Fragments are logged in NOTES.TXT on the desktop once the first one is found.

signal fragment_found(id: String, text: String)

var office: Node
var data: Dictionary = {}
var lv: Dictionary = {}
var crt_time := 0.0
var queue: Array = []          # [{t, kind}] scheduled against seated time
var anomaly_done := false
var manifest_timer := 30.0
var sighting_done := false
var email_sent := false
var rng := RandomNumberGenerator.new()


func setup(o: Node, level_index: int) -> void:
	office = o
	rng.randomize()
	data = Game.load_json("res://data/mystery.json")
	lv = data.levels.get(str(level_index), {})
	if lv.is_empty():
		return
	# spread a handful of events over the time spent at the desk; later levels get more
	var n := int(lv.get("events", 2))
	var kinds := ["line", "screen"]
	for i in n:
		kinds.append("line" if i % 2 == 0 else "screen")
	kinds.resize(n)
	for i in kinds.size():
		queue.append({"t": 25.0 + i * rng.randf_range(28.0, 45.0), "kind": kinds[i]})
	var a: Dictionary = lv.get("anomaly", {})
	anomaly_done = a.is_empty() or (a.get("requires_skill", "") != "" and Progress.rank(a.requires_skill) == 0) \
		or a.id in Game.save.lore
	manifest_timer = rng.randf_range(35.0, 50.0)


func linger() -> float:
	return 2.0 if Progress.rank("between") > 0 else 1.0


func _process(delta: float) -> void:
	if lv.is_empty() or office.state == "over":
		return
	if office.state == "crt" and not office.desktop.is_busy():
		crt_time += delta
		_tick_desk(delta)
	elif office.state == "office":
		_tick_office(delta)


func _tick_desk(delta: float) -> void:
	var ide: IDEApp = office.desktop.ide()
	if ide == null:
		return
	if queue.size() > 0 and crt_time >= queue[0].t:
		var ev: Dictionary = queue.pop_front()
		if ev.kind == "line" and lv.has("glitch_lines") and office.ticket_index == 0:
			var g: Dictionary = lv.glitch_lines[0]
			ide.code.glitch(int(g.line), g.text, 4.5 * linger(), g.id)
			Audio.sfx("glitch", -16.0, 1.3)
		elif ev.kind == "screen" and lv.has("screen"):
			var s: Dictionary = lv.screen[0]
			office.desktop.screen_glitch(5.0, s.flash)
			Audio.sfx("glitch", -8.0)
			if data.fragments.has(s.id):
				_found(s.id)
			if Progress.rank("static") > 0:
				office.effects["pager"] = maxf(float(office.effects.get("pager", 0.0)), 5.0)
	if not anomaly_done and not ide.anomaly_visible:
		manifest_timer -= delta
		if manifest_timer <= 2.0 and Progress.rank("between") > 0:
			ide.code.omen = true
		if manifest_timer <= 0.0:
			ide.code.omen = false
			ide.manifest(lv.anomaly, 7.0 * linger())
			Audio.sfx("glitch", -14.0, 0.7)
			manifest_timer = rng.randf_range(40.0, 60.0)
	if lv.has("email") and not email_sent and crt_time > 60.0:
		email_sent = true
		office.extra_mail.append(lv.email)
		office._refresh_ide()


func _tick_office(_delta: float) -> void:
	if sighting_done or not lv.has("sighting"):
		return
	var b: Boss = office.boss
	if b.visible and b.state in ["patrol", "pause"] and b.global_position.distance_to(office.player.global_position) < 7.0 \
			and rng.randf() < 0.004:
		sighting_done = true
		office.boss_flicker()
		_found(lv.sighting.id)


func _found(id: String) -> void:
	if not data.fragments.has(id):
		return
	if Progress.add_fragment(id, 0):
		fragment_found.emit(id, data.fragments[id])


## IDE callbacks --------------------------------------------------------------------------
func on_glitch_clicked(id: String) -> void:
	Audio.sfx("glitch", -6.0, 0.8)
	_found(id)
	var msgs := Progress.add_xp(25)
	office.hud.popup("+25 XP  (?)", Color(0.6, 1.0, 0.8))
	office.on_promotions(msgs)


func on_anomaly_fixed(a: Dictionary) -> void:
	anomaly_done = true
	Audio.sfx("glitch", -4.0, 0.6)
	Progress.add_fragment(a.id, int(a.get("cp", 1)))
	fragment_found.emit(a.id, data.fragments.get(a.id, ""))
	var msgs := Progress.add_xp(int(a.get("xp", 50)))
	office.anomaly_xp += int(a.get("xp", 50))
	var cp := int(a.get("cp", 1))
	office.desktop.msgbox("?", "The line stops moving.\n\n+%d XP%s" % [int(a.get("xp", 50)),
		("   +%d CIPHER" % cp) if cp > 0 else ""], "warn")
	office.on_promotions(msgs)
