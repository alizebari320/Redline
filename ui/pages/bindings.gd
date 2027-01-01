extends "res://ui/page.gd"
## Rebind every driving action. Pick a row, then press the new key or button.

const Actions = preload("res://core/input_actions.gd")
const ROWS := 16

var waiting := ""


func _init() -> void:
	title = "CHANGE CONTROLS"
	scenic = false


func opened() -> void:
	waiting = ""


func build() -> void:
	touch_note = "Press a key or gamepad button for %s" % Actions.TABLE[waiting][0].to_upper() if waiting else "For a keyboard or gamepad connected to this device"
	footer = "Press a new key or button for %s          /          ESC    Cancel" % Actions.TABLE[waiting][0].to_upper() if waiting else ""
	var names: Array = Actions.TABLE.keys()
	names.append("reset_bindings")
	for i in names.size():
		var name: String = names[i]
		ui._add(name, "Restore defaults" if name == "reset_bindings" else Actions.TABLE[name][0], 146 + (i % ROWS) * 31, 29, 555)
		ui.panel[-1].rect.position.x = 70 + (i / ROWS) * 585
	ui.panel[-1].rect.size.x = 340


func value(key: String) -> String:
	if not Actions.TABLE.has(key):
		return ""
	if key == waiting:
		return "..."
	var bindings: Dictionary = game.profile.record("bindings")
	return ui.Badini.key(Actions.pad_name(key, bindings) if game.using_pad or ui.touch else Actions.key_name(key, bindings))


func back() -> bool:
	if waiting.is_empty(): return false
	waiting = ""
	ui._refresh_page()
	return true


func activate(key: String, _direction: int) -> bool:
	if key == "reset_bindings":
		game.profile.record("bindings").clear()
		_changed()
		return true
	if Actions.TABLE.has(key):
		waiting = key
		return true
	return false


func input(event: InputEvent) -> bool:
	if waiting.is_empty():
		# Two columns: left and right jump across.
		if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT] \
				or event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			ui._move(clampi(ui.focus + (ROWS if ui.focus < ROWS else -ROWS), 0, ui.panel.size() - 1))
			return true
		return false
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE and waiting != "pause":
		waiting = ""
		ui._refresh_page()
		return true
	if event is InputEventMouseButton and not event.pressed: return false
	if event is InputEventMouseButton:
		waiting = ""
		ui._refresh_page()
		return true
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion) or event.is_echo():
		return true
	var refusal := Actions.rebind(waiting, event, game.profile.record("bindings"))
	if refusal.is_empty():
		waiting = ""
		_changed()
	elif event is InputEventKey and event.pressed:
		game.toast(refusal)
	return true


func _changed() -> void:
	game._bind_controls()
	game._save()
	ui._refresh_page()
