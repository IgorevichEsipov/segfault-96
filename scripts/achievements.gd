class_name Achievements
extends RefCounted
## Achievements (data/achievements.json) and the lifetime stats behind them. Both live in Game.meta,
## so they survive New Week. Unlocking pops a toast via Game.main.

static var _data: Array = []


static func list() -> Array:
	if _data.is_empty():
		_data = Game.load_json("res://data/achievements.json").list
	return _data


static func info(id: String) -> Dictionary:
	for a in list():
		if a.id == id:
			return a
	return {}


static func has(id: String) -> bool:
	return id in Game.meta.get("achievements", [])


static func unlock(id: String) -> bool:
	if has(id) or info(id).is_empty():
		return false
	if not Game.meta.has("achievements"):
		Game.meta.achievements = []
	Game.meta.achievements.append(id)
	Game.save_game()
	if Game.main and Game.main.has_method("achievement_popup"):
		Game.main.achievement_popup(info(id))
	print("[achievement] ", id)
	return true


static func stats() -> Dictionary:
	if not Game.meta.has("stats"):
		Game.meta.stats = {}
	return Game.meta.stats


## Count something; the matching achievements check themselves.
static func bump(stat: String, n := 1) -> int:
	var s := stats()
	s[stat] = int(s.get(stat, 0)) + n
	var v: int = s[stat]
	match stat:
		"caught":
			if v >= 10: unlock("caught10")
		"late":
			if v >= 5: unlock("late5")
		"perks_drafted":
			if v >= 10: unlock("perks10")
		"overtime_days":
			if v >= 3: unlock("overtime3")
		"simulation":
			unlock("simulation")
			if v >= 5: unlock("simulation5")
	return v


## Remember one of a set (vices fed, tracks heard, events seen, heroes played, ducks found).
static func collect(set_name: String, item: String, need: int, ach: String) -> void:
	var s := stats()
	if not s.has(set_name):
		s[set_name] = []
	if not (item in s[set_name]):
		s[set_name].append(item)
	if s[set_name].size() >= need:
		unlock(ach)


static func count() -> int:
	return Game.meta.get("achievements", []).size()
