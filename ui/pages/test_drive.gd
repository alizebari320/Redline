extends "res://ui/page.gd"
## Pause menu of a test drive.

func _init() -> void:
	title = "TEST DRIVE"


func build() -> void:
	ui._add("resume_test", "Resume", 200, 48)
	ui._add("again", "Start over", 256, 48)
	ui._add("return", "Return to dealership", 312, 48)


func draw() -> void:
	ui._text(ui.body, "A test drive leaves your car and driving records unchanged.", 70, 168, 19, ui.MUTE)


func back() -> bool:
	if not game.module("showroom").testing(): return false
	game._screen(game.resumed_state)
	return true


func activate(key: String, _direction: int) -> bool:
	var room = game.module("showroom")
	if not room.testing(): return false
	match key:
		"resume_test": game._screen(game.resumed_state)
		"again": room.begin_test(room.test.car)
		"return": room.end_test()
		_: return false
	return true
