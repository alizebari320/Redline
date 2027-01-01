extends RefCounted
## Every driving control as a named, rebindable action. Menus keep fixed keys.
## Overrides live in the profile under records.bindings as {action: {"key": n, "pad": n}}.

const AXIS := 1000 # pad codes from here are axes: AXIS + axis * 2, plus 1 for the positive half

## action: [label, group, keyboard keys, pad code or -1]
const TABLE := {
	"throttle": ["Accelerate", "Driving", [KEY_W, KEY_UP], AXIS + JOY_AXIS_TRIGGER_RIGHT * 2 + 1],
	"brake": ["Brake / reverse", "Driving", [KEY_S, KEY_DOWN], AXIS + JOY_AXIS_TRIGGER_LEFT * 2 + 1],
	"steer_left": ["Steer left", "Driving", [KEY_A, KEY_LEFT], AXIS + JOY_AXIS_LEFT_X * 2],
	"steer_right": ["Steer right", "Driving", [KEY_D, KEY_RIGHT], AXIS + JOY_AXIS_LEFT_X * 2 + 1],
	"handbrake": ["Handbrake / drift", "Driving", [KEY_SPACE], JOY_BUTTON_A],
	"nitro": ["Nitro", "Driving", [KEY_SHIFT], JOY_BUTTON_X],
	"shift_up": ["Shift up", "Gearbox", [KEY_E], JOY_BUTTON_DPAD_UP],
	"shift_down": ["Shift down", "Gearbox", [KEY_Q], JOY_BUTTON_DPAD_DOWN],
	"clutch": ["Clutch", "Gearbox", [KEY_CTRL], JOY_BUTTON_LEFT_STICK],
	"camera": ["Change camera", "View", [KEY_C], JOY_BUTTON_Y],
	"cockpit": ["Cockpit view", "View", [KEY_I], -1],
	"look_back": ["Look back", "View", [KEY_V], JOY_BUTTON_LEFT_SHOULDER],
	"look_left": ["Look left", "View", [KEY_KP_4], AXIS + JOY_AXIS_RIGHT_X * 2],
	"look_right": ["Look right", "View", [KEY_KP_6], AXIS + JOY_AXIS_RIGHT_X * 2 + 1],
	"look_up": ["Look up", "View", [KEY_KP_8], AXIS + JOY_AXIS_RIGHT_Y * 2],
	"look_down": ["Look down", "View", [KEY_KP_2], AXIS + JOY_AXIS_RIGHT_Y * 2 + 1],
	"lights": ["Headlights", "Vehicle", [KEY_L], JOY_BUTTON_DPAD_LEFT],
	"high_beam": ["High beams", "Vehicle", [KEY_K], -1],
	"signal_left": ["Left turn signal", "Vehicle", [KEY_Z], -1],
	"signal_right": ["Right turn signal", "Vehicle", [KEY_X], -1],
	"hazards": ["Hazard lights", "Vehicle", [KEY_J], -1],
	"horn": ["Horn", "Vehicle", [KEY_B], JOY_BUTTON_RIGHT_STICK],
	"wipers": ["Wipers", "Vehicle", [KEY_U], -1],
	"repair": ["Repair car", "Vehicle", [KEY_G], -1],
	"interact": ["Use / enter", "World", [KEY_F], JOY_BUTTON_DPAD_RIGHT],
	"radio": ["Next radio station", "World", [KEY_N], -1],
	"reset": ["Return to road", "World", [KEY_R], JOY_BUTTON_RIGHT_SHOULDER],
	"map": ["Map", "World", [KEY_M], JOY_BUTTON_BACK],
	"photo": ["Photo mode", "World", [KEY_P], -1],
	"hud": ["Hide instruments", "World", [KEY_H], -1],
	"pause": ["Pause", "World", [KEY_ESCAPE], JOY_BUTTON_START],
}
## Keys that menus and the window rely on, so they cannot be reassigned.
const RESERVED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_F11, KEY_F12]
## Actions that came with later versions, and their usual keys.
const LATE := [["repair", KEY_G], ["cockpit", KEY_I]]
const DEADZONES := [0.05, 0.09, 0.13, 0.18, 0.25]
## What prompts call the buttons on the screen.
const TOUCH_NAMES := {"throttle": "Gas", "steer_left": "the left arrow", "steer_right": "the right arrow", "handbrake": "Drift", "interact": "Use",
	"radio": "Radio, behind the three dots,", "reset": "The round arrow", "map": "The minimap", "repair": "Repair", "shift_up": "the upper arrow", "shift_down": "the lower arrow"}

## The touch buttons are in use, see mobile/touch.gd.
static var touch := false


static func install(bindings: Dictionary = {}, deadzone: int = 2) -> void:
	# Older profiles could use these keys for any action. They keep them, and the newer
	# action gets a free one.
	for late: Array in LATE: _make_room(late[0], late[1], bindings)
	for action: String in TABLE:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, DEADZONES[clampi(deadzone, 0, 4)])
		for event in events(action, bindings):
			InputMap.action_add_event(action, event)


static func _make_room(late: String, usual: int, bindings: Dictionary) -> void:
	if bindings.is_empty() or bindings.get(late) is Dictionary and bindings[late].has("key"): return
	var used := []
	for action: String in TABLE:
		if action != late: used.append_array(keys(action, bindings))
	if usual not in used: return
	for spare in [KEY_T, KEY_Y, KEY_I, KEY_O] + range(KEY_A, KEY_Z + 1) + range(KEY_0, KEY_9 + 1):
		if spare not in used:
			_assign(late, "key", spare, bindings)
			return


static func keys(action: String, bindings: Dictionary) -> Array:
	var custom: Variant = bindings.get(action)
	if custom is Dictionary and (custom.get("key") is int or custom.get("key") is float):
		return [int(custom.key)]
	return TABLE[action][2]


static func pad(action: String, bindings: Dictionary) -> int:
	var custom: Variant = bindings.get(action)
	if custom is Dictionary and (custom.get("pad") is int or custom.get("pad") is float):
		return int(custom.pad)
	return TABLE[action][3]


static func events(action: String, bindings: Dictionary) -> Array[InputEvent]:
	var out: Array[InputEvent] = []
	for code: int in keys(action, bindings):
		if code <= 0:
			continue
		var press := InputEventKey.new()
		press.physical_keycode = code as Key
		out.append(press)
	var code := pad(action, bindings)
	if code >= AXIS:
		var motion := InputEventJoypadMotion.new()
		motion.device = -1
		motion.axis = ((code - AXIS) >> 1) as JoyAxis
		motion.axis_value = 1.0 if (code - AXIS) & 1 else -1.0
		out.append(motion)
	elif code >= 0:
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = code as JoyButton
		out.append(button)
	return out


## The action a fresh press belongs to, or "". Works on events handed over directly.
static func pressed(event: InputEvent) -> String:
	if event.is_echo() or not event.is_pressed() or event is InputEventMouse:
		return ""
	for action: String in TABLE:
		if InputMap.has_action(action) and event.is_action_pressed(action, false, false):
			return action
	return ""


## Assign the key or button in this event. An action that held it swaps to the
## old one, so nothing ever becomes unreachable. Returns "" or a refusal.
static func rebind(action: String, event: InputEvent, bindings: Dictionary) -> String:
	var slot := ""
	var code := -1
	if event is InputEventKey and event.pressed:
		slot = "key"
		code = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code in RESERVED and action != "pause":
			return "That key is reserved for menus"
	elif event is InputEventJoypadButton and event.pressed:
		slot = "pad"
		code = event.button_index
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		slot = "pad"
		code = AXIS + event.axis * 2 + int(event.axis_value > 0.0)
	if code < 0:
		return "Not a key or button"
	var previous: int = keys(action, bindings)[0] if slot == "key" else pad(action, bindings)
	for other: String in TABLE:
		if other == action:
			continue
		var taken: bool = code in keys(other, bindings) if slot == "key" else pad(other, bindings) == code
		if taken:
			_assign(other, slot, previous, bindings)
	_assign(action, slot, code, bindings)
	return ""


static func _assign(action: String, slot: String, code: int, bindings: Dictionary) -> void:
	if not bindings.get(action) is Dictionary:
		bindings[action] = {}
	bindings[action][slot] = code


static func key_name(action: String, bindings: Dictionary) -> String:
	if touch:
		return TOUCH_NAMES.get(action, TABLE[action][0].get_slice(" / ", 0))
	var names: Array = keys(action, bindings).map(func(code): return OS.get_keycode_string(code) if code > 0 else "--")
	return " / ".join(names)


static func pad_name(action: String, bindings: Dictionary) -> String:
	var code := pad(action, bindings)
	if code < 0:
		return "--"
	if code >= AXIS:
		return ["L stick left", "L stick right", "L stick up", "L stick down", "R stick left", "R stick right",
			"R stick up", "R stick down", "LT", "LT", "RT", "RT"][mini(code - AXIS, 11)]
	return {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "View",
		JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "D-pad up",
		JOY_BUTTON_DPAD_DOWN: "D-pad down", JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right"}.get(code, "Button %d" % code)
