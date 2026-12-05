class_name BSOD
extends Control
## Game over: an original "blue screen" homage. The wording is shuffled every time you get fired
## (headline, HR's explanation, the 'options', the error code), never twice the same in a row.
## Any key -> retry the day, T -> title.

var reason := "deadline"
var detail := ""
var t := 0.0
var lines: Array = []

const HEAD_REVIEW := [
	"A fatal PERFORMANCE REVIEW has occurred at %s in module DEV.EXE.",
	"DEV.EXE has caused an unrecoverable MANAGER EXCEPTION at %s.",
	"A fatal PATIENCE UNDERFLOW was detected in MANAGER.SYS at %s.",
	"KOWALSKI.EXE has terminated process DEV.EXE at %s. Reason: 'attitude'.",
	"General Protection Fault in module HR.DLL at %s. Your employment has been unloaded.",
	"An illegal STANDING-AROUND instruction was executed by DEV.EXE at %s.",
]
const HEAD_DEADLINE := [
	"A fatal DEADLINE EXCEPTION has occurred at 05:00 PM in module DEV.EXE.",
	"CLOCK.SYS reached 17:00:00 before BUGFIX.EXE returned. Stack overflow of excuses.",
	"The deadline has performed an illegal operation: it arrived.",
	"TIMEOUT in module PRODUCTIVITY.VXD at 05:00 PM. No bug fix was received.",
	"A fatal 5 O'CLOCK FAULT has occurred. The build was not delivered.",
]
const HEAD_AUDIT := [
	"A fatal AUDIT EXCEPTION occurred in LEDGER.SYS at %s. Rounding errors: yours.",
	"INTERNAL_AUDIT.EXE found $0.0071 x 40,000 in DEV.EXE at %s. It adds up.",
	"PAYROLL.DLL caused a General Protection Fault in your retirement plan at %s.",
	"The ledger has performed an illegal operation: it balanced. Except for you.",
]
const AUDIT_NOTES := [
	"Internal Audit thanks you for your contribution to the company retirement fund.\nIt is now the company's retirement fund.",
	"All funds have been seized. The fractions of a cent go back to the ARCHIVE.\nThe ARCHIVE says thank you.",
	"Gary would like it known that he has never met you,\nand that his password was never THURSDAY.",
]
const VERDICTS := [
	"The current employee will be terminated.",
	"The current employee has been moved to the Recycle Bin.",
	"Your badge has been reformatted. All employee data will be lost.",
	"The current employee will be 'transitioned into an exciting opportunity elsewhere'.",
	"You have been unplugged without a proper shutdown. Again.",
	"Please return your stapler to HR on your way out. Yes, that stapler.",
]
const HR_NOTES := [
	"After careful consideration, management has decided to transition your role\ninto an exciting opportunity elsewhere.",
	"HR notes: 'Was seen away from desk. Was seen near water cooler. Was seen.'",
	"Exit interview scheduled for 4:59 PM. It will be conducted by the fax machine.",
	"Your desk plant has been reassigned to Steve from Sales.",
	"Mr. Kowalski would like you to know this hurts him more than it hurts you.\nIt does not.",
	"Severance package: one (1) Meridian Business Systems mouse pad. Slightly used.",
	"Reason for dismissal: 'Insufficient synergy.' HR is still looking up what that means.",
]
const OPTIONS := [
	["*  Press any key to start %s over again.", "*  Press T to return to the title screen.",
		"*  Press CTRL+ALT+DEL to cry. You will lose any unsaved dignity."],
	["*  Press any key to beg for %s back.", "*  Press T to update your resume (title screen).",
		"*  Press CTRL+ALT+DEL to file a grievance. It will be ignored."],
	["*  Press any key to pretend %s never happened.", "*  Press T to walk out with your box of stuff.",
		"*  Press the Turbo button. It does nothing. It never did."],
	["*  Press any key to clock back in for %s.", "*  Press T to leave via the stairs (title screen).",
		"*  Press F1 for help. Nobody is coming."],
]
const CODES := ["0x0000C0FFEE", "0x00DEADBEEF", "0x0000B055ED", "0x00000FIRED", "0x0000F1R3D0", "0x00000BYE96",
	"0x0FFDE5K000", "0x0000NOPE00"]

static var _last := {}


func _ready() -> void:
	size = Vector2(640, 480)
	Audio.set_music_mode("off")
	Audio.sfx("bsod")
	_compose()


func _pick(key: String, pool: Array):
	var i := randi() % pool.size()
	if pool.size() > 1 and _last.get(key, -1) == i:
		i = (i + 1 + randi() % (pool.size() - 1)) % pool.size()
	_last[key] = i
	return pool[i]


func _compose() -> void:
	var day: String = Game.day_name(Game.level_index)
	var when := "%d:%02d PM" % [randi_range(1, 4), randi_range(0, 59)]
	var pool: Array = HEAD_REVIEW if reason == "review" else (HEAD_AUDIT if reason == "audit" else HEAD_DEADLINE)
	var head: String = _pick("head_" + reason, pool)
	if head.contains("%s"):
		head = head % when
	lines = [head, _pick("verdict", VERDICTS), ""]
	var note: String = detail if (detail != "" and randf() < 0.25) else _pick("hr", HR_NOTES)
	if reason == "audit":
		note = _pick("audit", AUDIT_NOTES)
		var seized := float(Game.save.get("audit_seized", 0.0))
		if seized > 0.0:
			note += "\nFunds seized: $%s." % ErpTerminal.money(seized)
	for l in note.split("\n"):
		lines.append(l)
	lines.append("")
	var opts: Array = _pick("opts", OPTIONS)
	if Run.permadeath():
		lines.append("*  %s: your week is over. Your perks have been reclaimed by HR." % Hero.difficulty().name)
		lines.append("*  Press any key to go home and think about what you did.")
		lines.append("*  (Achievements and unlocks are yours to keep.)")
	else:
		lines.append(opts[0] % day)
		lines.append(opts[1])
		lines.append(opts[2])
	lines.append("")
	lines.append("Error code: %s (%s)" % [_pick("code", CODES), "PATIENCE_EXHAUSTED" if reason == "review" else ("EMBEZZLEMENT_DETECTED" if reason == "audit" else "DEADLINE_MISSED")])


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if t < 1.0 or not _is_real_press(event):
		return
	get_viewport().set_input_as_handled()
	if Run.permadeath():                 # Crunch Time / Death March: the week is over
		Game.save.unlocked = 1
		Game.save.perks = []
		Game.save.streak = 0
		Game.save.mode = "week"
		Game.save_game()
		Game.main.show_title()
	elif event is InputEventKey and event.keycode == KEY_T:
		Game.main.show_title()
	else:
		Game.main.start_level(Game.level_index)


## Only genuine key/mouse/button presses: analog stick or trigger motion (drift, triggers that
## rest at -1) must never skip the screen.
static func _is_real_press(e: InputEvent) -> bool:
	return (e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton) \
		and e.is_pressed() and not e.is_echo()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color8(0, 0, 170))
	var f := WinTheme.font("mono")
	var fb := WinTheme.font("ui_bold")
	var hdr := " PANES 96 "
	var hw := fb.get_string_size(hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_rect(Rect2(320 - hw / 2 - 4, 92, hw + 8, 15), Color8(170, 170, 170))
	draw_string(fb, Vector2(320 - hw / 2, 104), hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color8(0, 0, 170))
	var y := 140.0
	for l in lines:
		draw_string(f, Vector2(70, y), l, HORIZONTAL_ALIGNMENT_LEFT, 520, 11, Color.WHITE)
		y += 16
	if int(t * 2) % 2 == 0 and t > 1.0:
		draw_string(f, Vector2(200, 430), "Press any key to continue _", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
