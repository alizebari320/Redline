extends "res://ui/page.gd"
## Shared by the Garage and the pages with an interactive showroom camera.

const Catalog = preload("res://vehicles/catalog.gd")
const REV := ["V", "R3", "Engine", "extra_V"]


func room():
	return game.module("showroom")


func car() -> Dictionary:
	return game.profile.cars[game.garage_id]


func extra(button: String) -> void:
	if button == "V": room().rev_engine()


func input(event: InputEvent) -> bool:
	if event is InputEventKey:
		if not event.pressed or event.echo or event.keycode != KEY_V: return false
	elif event is InputEventJoypadButton:
		if not event.pressed or event.button_index != JOY_BUTTON_RIGHT_STICK: return false
	else:
		return false
	room().rev_engine()
	return true
