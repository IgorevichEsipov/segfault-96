extends Node
## Input actions with remappable keyboard + gamepad bindings (PS-style layout labels).

# action -> [label, default key, default pad button]
const ACTIONS := {
	"move_up": ["Walk forward", KEY_W, JOY_BUTTON_DPAD_UP],
	"move_down": ["Walk back", KEY_S, JOY_BUTTON_DPAD_DOWN],
	"move_left": ["Walk left", KEY_A, JOY_BUTTON_DPAD_LEFT],
	"move_right": ["Walk right", KEY_D, JOY_BUTTON_DPAD_RIGHT],
	"run": ["Run", KEY_SHIFT, JOY_BUTTON_X],
	"interact": ["Interact / Talk", KEY_E, JOY_BUTTON_A],
	"cancel": ["Cancel / Back", KEY_Q, JOY_BUTTON_B],
	"map": ["Pager map", KEY_TAB, JOY_BUTTON_Y],
	"sip": ["Sip coffee (at desk)", KEY_C, JOY_BUTTON_RIGHT_SHOULDER],
	"ability": ["Special ability", KEY_F, JOY_BUTTON_LEFT_SHOULDER],
	"pause": ["Pause", KEY_ESCAPE, JOY_BUTTON_START],
}
# extra fixed bindings that are not remappable
const FIXED_KEYS := {
	"move_up": [KEY_UP], "move_down": [KEY_DOWN], "move_left": [KEY_LEFT], "move_right": [KEY_RIGHT],
	"interact": [KEY_SPACE, KEY_ENTER], "pause": [KEY_P],
}
const PS_NAMES := {
	JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
	JOY_BUTTON_START: "Start", JOY_BUTTON_BACK: "Select", JOY_BUTTON_LEFT_SHOULDER: "L1",
	JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_DPAD_UP: "D-Up", JOY_BUTTON_DPAD_DOWN: "D-Down",
	JOY_BUTTON_DPAD_LEFT: "D-Left", JOY_BUTTON_DPAD_RIGHT: "D-Right", JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
}

var bindings := {}  # action -> {"key": int, "pad": int}
var using_pad := false


func _ready() -> void:
	if bindings.is_empty():   # keep bindings Game already loaded from the save file
		reset_defaults()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false


func load_from(data: Dictionary) -> void:
	# Game (autoloaded first) may call this before our _ready(): make sure defaults exist
	if bindings.is_empty():
		reset_defaults()
	for a in data:
		if bindings.has(a):
			bindings[a] = {"key": int(data[a].get("key", bindings[a].key)),
				"pad": int(data[a].get("pad", bindings[a].pad))}
	apply_bindings()


func reset_defaults() -> void:
	for a in ACTIONS:
		bindings[a] = {"key": ACTIONS[a][1], "pad": ACTIONS[a][2]}
	apply_bindings()


func apply_bindings() -> void:
	for a in ACTIONS:
		if InputMap.has_action(a):
			InputMap.action_erase_events(a)
		else:
			InputMap.add_action(a, 0.25)
		var k := InputEventKey.new()
		k.physical_keycode = bindings[a].key
		InputMap.action_add_event(a, k)
		for extra in FIXED_KEYS.get(a, []):
			var e := InputEventKey.new()
			e.physical_keycode = extra
			InputMap.action_add_event(a, e)
		var b := InputEventJoypadButton.new()
		b.button_index = bindings[a].pad
		InputMap.action_add_event(a, b)
	_add_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	# make the PS layout drive the UI too
	_ensure_pad("ui_accept", JOY_BUTTON_A)
	_ensure_pad("ui_cancel", JOY_BUTTON_B)


func _add_axis(action: String, axis: int, dir: float) -> void:
	var m := InputEventJoypadMotion.new()
	m.axis = axis
	m.axis_value = dir
	InputMap.action_add_event(action, m)


func _ensure_pad(action: String, button: int) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and e.button_index == button:
			return
	var b := InputEventJoypadButton.new()
	b.button_index = button
	InputMap.action_add_event(action, b)


func rebind(action: String, event: InputEvent) -> void:
	if event is InputEventKey:
		bindings[action].key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	elif event is InputEventJoypadButton:
		bindings[action].pad = event.button_index
	apply_bindings()


func key_name(action: String) -> String:
	return OS.get_keycode_string(bindings[action].key)


func pad_name(action: String) -> String:
	return PS_NAMES.get(bindings[action].pad, "Btn %d" % bindings[action].pad)


## Label for on-screen prompts, e.g. "[E]" or "(Cross)" depending on the last device used.
func prompt(action: String) -> String:
	if using_pad:
		return "(%s)" % pad_name(action)
	return "[%s]" % key_name(action)
