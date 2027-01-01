extends RefCounted
## Game systems created by main.gd, in update order. One line each.

const LIST := [
	"res://world/streamer.gd",
	"res://world/skyline.gd",
	"res://world/people.gd",
	"res://replay/replay.gd",
	"res://vehicles/condition.gd",
	"res://missions/estate.gd",
	"res://replay/photo.gd",
	"res://rendering/graphics.gd",
	"res://mobile/device.gd", # after graphics.gd, whose frame limit it refines
	"res://vehicles/lights.gd",
	"res://vehicles/cabin.gd",
	"res://police/police.gd",
	"res://audio/radio.gd",
	"res://audio/soundscape.gd",
	"res://audio/horns.gd",
	"res://ui/coach.gd",
	"res://ui/guide.gd",
	"res://ui/screen.gd",
	"res://world/roadside.gd",
	"res://mobile/probe.gd",
	"res://mobile/trial.gd",
	"res://mobile/touch.gd",
	"res://ui/assist.gd", # after touch.gd, whose releases it may hold back
	"res://missions/career.gd", # last: settles results after the car has stored its wear
	"res://net/online.gd",
	# Last, so that nothing written after a test drive survives it.
	"res://vehicles/showroom.gd",
]
