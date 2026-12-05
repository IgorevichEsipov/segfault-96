class_name Progress
extends RefCounted
## Career progression: XP -> career levels -> skill points (SP), plus Cipher points (CP)
## earned only from the hidden side quest. All state lives in Game.save so it persists.

const CAREER_XP := [0, 150, 380, 700, 1100, 1600, 2200, 2900, 3700]  # XP needed for career level 1..9
const TITLES := ["Junior Developer", "Developer", "Developer II", "Senior Developer", "Lead Developer",
	"Principal Developer", "Distinguished Engineer", "Fellow", "Legend of the 4th Floor"]

const SKILLS := {
	"speed": {"name": "Speed Reader", "cur": "sp", "max": 3, "price": 1,
		"ranks": ["Run/step 25% faster, compiles 20% faster", "Run/step 50% faster, compiles 40% faster",
			"Run/step 75% faster, compiles 60% faster"]},
	"pattern": {"name": "Pattern Recognition", "cur": "sp", "max": 3, "price": 1,
		"ranks": ["+1 hint level on every bug", "Suspicious lines are pre-highlighted (free duck)",
			"After the first crash, the guilty line is flagged in the gutter"]},
	"thick": {"name": "Thick Skin", "cur": "sp", "max": 3, "price": 1,
		"ranks": ["Manager patience losses -15%", "Patience losses -30%, regenerates 50% faster",
			"Losses -45%, and he lets your first slip each day slide"]},
	"sneak": {"name": "Quiet Sneakers", "cur": "sp", "max": 3, "price": 1,
		"ranks": ["Boss notices you 12% slower, footsteps 20% quieter", "Notices 24% slower, 40% quieter",
			"Notices 36% slower, 60% quieter"]},
	"tools": {"name": "Tool Upgrades", "cur": "sp", "max": 3, "price": 1,
		"ranks": ["Start every day with a spare floppy", "Wrong builds cost half the time",
			"The BugTrack Wizard marks one nonsense suggestion"]},
	# hidden branch: bought with Cipher points from the side quest
	"between": {"name": "Read Between the Lines", "cur": "cp", "max": 1, "price": 1, "hidden": true,
		"ranks": ["Anomalies linger twice as long, and a faint '?' warns you before they surface"]},
	"static": {"name": "Static Sight", "cur": "cp", "max": 1, "price": 2, "hidden": true,
		"ranks": ["During glitches you can see what Mr. Kowalski really is (and where)"]},
	"root": {"name": "Root Access", "cur": "cp", "max": 1, "price": 3, "hidden": true,
		"ranks": ["You may ask him the question. Unlocks the last fragment."]},
}


static func rank(id: String) -> int:
	return int(Game.save.get("skills", {}).get(id, 0))


static func career_level() -> int:
	var xp := int(Game.save.xp)
	var lv := 1
	for i in CAREER_XP.size():
		if xp >= CAREER_XP[i]:
			lv = i + 1
	return lv


static func title() -> String:
	return TITLES[clampi(career_level() - 1, 0, TITLES.size() - 1)]


static func next_threshold() -> int:
	var lv := career_level()
	return CAREER_XP[lv] if lv < CAREER_XP.size() else -1


## Adds XP; returns the list of promotion messages (one skill point per career level gained).
static func add_xp(n: int) -> Array:
	var before := career_level()
	Game.save.xp = int(Game.save.xp) + n
	var msgs := []
	for lv in range(before + 1, career_level() + 1):
		Game.save.sp = int(Game.save.sp) + 1
		msgs.append("PROMOTION! You are now a %s. +1 skill point." % TITLES[clampi(lv - 1, 0, TITLES.size() - 1)])
	return msgs


static func can_buy(id: String) -> bool:
	var s: Dictionary = SKILLS[id]
	if rank(id) >= int(s.max):
		return false
	if s.get("hidden", false) and int(Game.save.cp) <= 0 and Game.save.lore.size() == 0:
		return false
	return int(Game.save[s.cur]) >= int(s.price)


static func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	var s: Dictionary = SKILLS[id]
	Game.save[s.cur] = int(Game.save[s.cur]) - int(s.price)
	Game.save.skills[id] = rank(id) + 1
	Game.save_game()
	return true


## Records a lore fragment; returns true the first time it is found.
static func add_fragment(id: String, cipher := 0) -> bool:
	if id in Game.save.lore:
		return false
	Game.save.lore.append(id)
	Game.save.cp = int(Game.save.cp) + cipher
	return true


# ---- skill effects (one place to read them)
static func speed_mult() -> float:
	return (1.0 + 0.25 * rank("speed")) * Hero.debug_speed()


static func compile_mult() -> float:
	return (1.0 - 0.2 * rank("speed")) * Hero.compile_mult()


static func patience_loss_mult() -> float:
	return (1.0 - 0.15 * rank("thick")) * Hero.patience_loss_mult()


static func detect_mult() -> float:
	return (1.0 - 0.12 * rank("sneak")) * Hero.detect_mult()


static func noise_mult() -> float:
	return (1.0 - 0.2 * rank("sneak")) * Hero.noise_mult()
