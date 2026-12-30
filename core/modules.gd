extends RefCounted
## Game systems created by main.gd, in update order. One line each.

const LIST := [
	"res://missions/career.gd",
	"res://world/streamer.gd",
	"res://replay/replay.gd",
	"res://vehicles/condition.gd",
	"res://replay/photo.gd",
	"res://rendering/graphics.gd",
	"res://vehicles/lights.gd",
	"res://vehicles/cabin.gd",
	"res://police/police.gd",
	"res://audio/radio.gd",
	"res://audio/soundscape.gd",
	"res://ui/coach.gd",
	"res://missions/career.gd", # last: settles results after the car has stored its wear
	"res://net/online.gd",
]
