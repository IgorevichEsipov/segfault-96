class_name Ending
extends RefCounted
## Friday outcomes. The player is never told these paths exist up front —
## Nest Egg (ERP money) and CEO (basement secrets) are discovered or missed.

const NEST_EGG_MIN := 5000.0   # meaningful siphon — enough for the Rolex tell


static func has_nest_egg() -> bool:
	return float(Game.save.get("retirement", 0.0)) >= NEST_EGG_MIN


static func has_ceo() -> bool:
	return bool(Game.save.get("basement_open", false))


## nest_egg | ceo | best | bad
static func kind() -> String:
	var money := has_nest_egg()
	var power := has_ceo()
	if money and power:
		return "best"
	if money:
		return "nest_egg"
	if power:
		return "ceo"
	return "bad"


static func title(k := "") -> String:
	match (k if k != "" else kind()):
		"best":
			return "GOLDEN PARACHUTE"
		"nest_egg":
			return "NEST EGG"
		"ceo":
			return "CORNER OFFICE"
		_:
			return "BOXED OUT"


static func blurb(k := "") -> String:
	var fund := float(Game.save.get("retirement", 0.0))
	match (k if k != "" else kind()):
		"best":
			return "You took the money AND the throne. The elevator couldn't decide which way was up - then it did. Both, somehow."
		"nest_egg":
			return "You boxed your stuff, rode down, and left with a Nest Egg of $%s. The Rolex catches the light. HR never saw it coming - but you did." % ErpTerminal.money(fund)
		"ceo":
			return "You opened Level B, learned what Meridian really is, and rode the elevator UP. The boardroom is yours. Casual Friday is cancelled forever."
		_:
			return "You boxed your stuff. No Rolex. No corner office. Just Friday at 5, and a job that ended exactly when the email said it would."
