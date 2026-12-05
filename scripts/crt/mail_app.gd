class_name MailApp
extends Control
## PaneMail inbox: the bug ticket, office flavour mail, and the Boss's "Impossible Tasks"
## which must be answered (hourglass!) before a fix can be submitted.

var desktop: Desktop
var list: ItemList
var body: RichTextLabel
var reply_btn: Button
var mails: Array = []
var current := -1

const FLAVOR := [
	{"from": "IT Helpdesk", "subject": "Reminder: do NOT install screensavers from floppies",
		"body": "Whoever installed FLYING_MUGS.SCR on the file server: it was funny for a day. It is now running on the payroll mainframe and we can't make it stop.\n\n- IT"},
	{"from": "HR", "subject": "Lunch & Learn: What Is The World Wide Web?",
		"body": "Join us Thursday in Conference Room B for an introduction to the 'Information Superhighway'.\nTopics: what is a 'homepage', is it safe, and should accounting have one.\n\nThere will be a cake shaped like a modem."},
	{"from": "Priya (Intern)", "subject": "i made a webpage!!!",
		"body": "Hi!! I made a homepage on my school account!!! It has a GUESTBOOK and a hit counter and an animated under-construction sign. please sign my guestbook!!!\n\n(sorry if this email is too long. or too short. sorry)"},
	{"from": "FW: FW: FW: FW: Steve", "subject": "FW: FW: FW: dancing baby.avi (2.3 MB)",
		"body": "The attachment was removed because it was larger than the entire mail server.\n\n> > > > this is SO funny"},
	{"from": "Facilities", "subject": "Smoking patio etiquette",
		"body": "A reminder that the patio is the ONLY place smoking is permitted. Please don't use the potted plant as an ashtray. It has suffered enough.\n\nAlso: the Health Plan now covers 'Quit Smoking' patches. Just saying."},
]


func _ready() -> void:
	list = ItemList.new()
	list.position = Vector2(0, 0)
	list.size = Vector2(size.x, 110)
	list.item_selected.connect(_open)
	add_child(list)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", WinTheme.box("field", WinTheme.LIGHT, 0))
	p.position = Vector2(0, 114)
	p.size = Vector2(size.x, size.y - 144)
	add_child(p)
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.position = Vector2(5, 4)
	body.size = p.size - Vector2(10, 8)
	p.add_child(body)
	reply_btn = Button.new()
	reply_btn.text = "Reply: \"Sure, no problem!\""
	reply_btn.position = Vector2(0, size.y - 26)
	reply_btn.size = Vector2(220, 24)
	reply_btn.focus_mode = Control.FOCUS_NONE
	reply_btn.pressed.connect(_reply)
	add_child(reply_btn)
	rebuild()
	if mails.size() > 0:
		list.select(0)
		_open(0)


func rebuild() -> void:
	mails = []
	var o: Node = desktop.office if desktop else null
	if o:
		for t in o.impossible_tasks:
			mails.append({"from": "Mr. Kowalski", "subject": "!! " + t.text, "task": t,
				"body": "[b]%s[/b]\n\nNeed this ASAP. Reply to confirm you're on it.\n\n- K.\n\n[color=#808080]Sent from my desk. Which is right there. I could have just come over.[/color]" % t.text})
	if o:
		for em in o.extra_mail:
			mails.append(em)
	var tk: Dictionary = desktop.level.get("ticket", {}) if desktop else {}
	if not tk.is_empty():
		mails.append({"from": tk.from, "subject": tk.subject, "body": tk.body})
	for f in FLAVOR:
		mails.append(f)
	list.clear()
	for m in mails:
		var unread: bool = m.has("task") and not m.task.done
		list.add_item(("* " if unread else "  ") + "%-18s %s" % [m.from.left(18), m.subject])
	_update_reply()


func _open(i: int) -> void:
	current = i
	Audio.sfx("click", -10.0)
	var m: Dictionary = mails[i]
	if m.has("id") and desktop and desktop.office and desktop.office.mystery:
		desktop.office.mystery._found(m.id)
	if m.has("basement") and desktop and desktop.office and desktop.office.basement:
		desktop.office.basement.grant(str(m.basement))
	body.clear()
	body.append_text(Hero.text("[b]From:[/b] %s\n[b]Subject:[/b] %s\n\n%s" % [m.from, m.subject, m.body]))
	_update_reply()


func _update_reply() -> void:
	var ok: bool = current >= 0 and current < mails.size() and mails[current].has("task") and not mails[current].task.done
	reply_btn.disabled = not ok


func _reply() -> void:
	if current < 0 or not mails[current].has("task"):
		return
	var t: Dictionary = mails[current].task
	Audio.keyboard()
	desktop.run_busy(6.0, "Sending", func():
		t.done = true
		Audio.sfx("success", -6.0)
		if desktop.office:
			desktop.office.on_task_answered()
		var keep := current
		rebuild()
		if keep < mails.size():
			list.select(keep)
			_open(keep))
