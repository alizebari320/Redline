extends RefCounted
## Game systems created by main.gd, in update order. One line each.

const LIST := [
	"res://missions/career.gd",
	"res://replay/replay.gd",
	"res://vehicles/condition.gd",
	"res://vehicles/lights.gd",
	"res://replay/photo.gd",
	# Last, so that nothing written after a test drive survives it.
	"res://vehicles/showroom.gd",
]
