extends "res://ui/page.gd"
## Placeholder for the state in which replay/viewer.gd shows a recording.
## The viewer hides the menu and draws its own controls.


func _init() -> void:
	title = "REPLAY"


func build() -> void:
	ui._add("back", "Back", 585, 43, 300)
