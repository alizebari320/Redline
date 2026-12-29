extends "res://ui/page.gd"
## Pause menu of a test drive.

func _init() -> void:
	title = "TEST DRIVE"


func build() -> void:
	ui._add("resume_test", "Resume", 200, 48)
	ui._add("again", "Start over", 256, 48)
	ui._add("return", "Return to dealership", 312, 48)


func draw() -> void:
	ui._text(ui.body, "Nothing you do here costs, earns or records anything.", 70, 168, 19, ui.MUTE)


func activate(key: String, _direction: int) -> bool:
	var room = game.module("showroom")
	match key:
		"resume_test", "back": game._screen(game.resumed_state)
		"again": room.begin_test(room.demo)
		"return": room.end_test()
		_: return false
	return true
