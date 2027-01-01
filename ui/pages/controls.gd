extends "res://ui/page.gd"
## Summary of the current controls for keyboard and gamepad.

const Actions = preload("res://core/input_actions.gd")
const Pages = preload("res://ui/pages.gd")
## Text, then the actions it covers.
const HELP := [["Accelerate", "throttle"], ["Brake / reverse", "brake"], ["Steer", "steer_left", "steer_right"], ["Drift / handbrake", "handbrake"],
	["Nitro", "nitro"], ["Shift gears", "shift_down", "shift_up"], ["Camera / look back", "camera", "look_back"], ["Return to road", "reset"],
	["Repair car", "repair"], ["Map", "map"], ["Headlights / horn", "lights", "horn"], ["Radio / use", "radio", "interact"], ["Photo mode", "photo"], ["Pause", "pause"]]


func _init() -> void:
	title = "CONTROLS"
	scenic = false
	show_level = false
	touch_top = 596
	touch_bottom = 650


func build() -> void:
	ui._add("back", "Back", 608, 40, 290)
	ui._add("page:bindings", "Change controls", 608, 40, 290)
	ui.panel[-1].rect.position.x = 390
	if ui.phone:
		ui.panel[-1].rect.position.x = 70
		if Pages.TABLE.has("touch_layout"):
			ui._add("page:touch_layout", "Edit touch buttons", 608, 40, 290)
			ui.panel[-1].rect.position.x = 390


func sideways(step: int) -> void:
	ui._move(ui.focus + step)


func draw() -> void:
	ui._text(ui.bold, "ACTION", 75, 165, 16, ui.tone("ice"))
	ui._text(ui.bold, "ON THE SCREEN" if ui.touch else "KEYBOARD", 518, 165, 16, ui.tone("ice"))
	ui._text(ui.bold, "GAMEPAD", 916, 165, 16, ui.tone("ice"))
	var bindings: Dictionary = game.profile.record("bindings")
	for i in HELP.size():
		var row: Array = HELP[i]
		var y := 197 + i * 29
		ui.draw_line(Vector2(72, y - 23), Vector2(1206, y - 23), Color("9faccc33"))
		var keys := []
		var pads := []
		for k in range(1, row.size()):
			keys.append(ui.action_name(row[k]) if ui.touch else ui.Badini.key(Actions.key_name(row[k], bindings)))
			pads.append(ui.Badini.key(Actions.pad_name(row[k], bindings)))
		ui._text(ui.body, row[0], 75, y, 19, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 420)
		ui._text(ui.bold, "     ".join(keys), 518, y, 18, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 380)
		ui._text(ui.bold, "     ".join(pads), 916, y, 18, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 290)
