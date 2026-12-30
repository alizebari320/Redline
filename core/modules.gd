extends RefCounted
## Game systems created by main.gd, in update order. One line each.

const LIST := [
	"res://replay/replay.gd",
	"res://vehicles/condition.gd",
	"res://vehicles/lights.gd",
	"res://replay/photo.gd",
	"res://audio/radio.gd",
	"res://audio/soundscape.gd",
	"res://ui/coach.gd",
	"res://missions/career.gd", # last: settles results after the car has stored its wear
]
