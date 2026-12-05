class_name Banter
extends RefCounted
## More to say, so days don't repeat (data/banter.json): bigger bark pools, coworkers greeting each
## developer their own way, more boss lines - and, once you've finished a week and come back on a
## harder difficulty, the odd line from someone (or your own head) wondering why it's ALWAYS 1996.

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Game.load_json("res://data/banter.json")
	return _data


static func barks(id: String) -> Array:
	return data().barks.get(id, [])


static func greet(id: String) -> String:
	return str(data().greet.get(id, {}).get(Hero.id(), ""))


# ---- "are we in a simulation?"
## Chance (0..1) that a line turns self-aware. Zero until you've finished a week; grows with
## every week you've played and with difficulty.
static func sim_chance() -> float:
	var weeks := int(Game.meta.get("weeks_done", 0))
	if weeks < 1:
		return 0.0
	var d := str(Game.save.get("difficulty", "developer"))
	var base: float = {"intern": 0.0, "developer": 0.03, "crunch": 0.1, "deathmarch": 0.18}.get(d, 0.03)
	if base <= 0.0:
		return 0.0
	return minf(0.4, base + 0.03 * (weeks - 1))


## How deep it goes: 0 = deja vu, 1 = questioning, 2 = nearly sure.
static func sim_tier() -> int:
	var weeks := int(Game.meta.get("weeks_done", 0))
	var t := weeks - 1 + (1 if str(Game.save.get("difficulty", "")) == "deathmarch" else 0)
	return clampi(t, 0, 2)


static func roll(r: RandomNumberGenerator) -> bool:
	return r.randf() < sim_chance()


## A self-aware line from a coworker (Array of lines), or [] if they have none.
static func sim_npc(id: String, r: RandomNumberGenerator) -> Array:
	var tiers: Array = data().simulation.npc.get(id, [])
	if tiers.is_empty():
		return []
	var t: int = r.randi_range(0, mini(sim_tier(), tiers.size() - 1))
	Achievements.bump("simulation")
	return tiers[t]


static func sim_thought(r: RandomNumberGenerator) -> String:
	var tiers: Array = data().simulation.thoughts.get(Hero.id(), [])
	if tiers.is_empty():
		return ""
	var pool: Array = tiers[r.randi_range(0, mini(sim_tier(), tiers.size() - 1))]
	Achievements.bump("simulation")
	return str(pool[r.randi() % pool.size()])


static func sim_boss(r: RandomNumberGenerator) -> Array:
	var tiers: Array = data().simulation.boss
	Achievements.bump("simulation")
	return tiers[r.randi_range(0, mini(sim_tier(), tiers.size() - 1))]
