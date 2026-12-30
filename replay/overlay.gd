extends Control
## Timeline and key hints of the replay viewer, in the 1280 x 720 menu design space.

const Clip = preload("res://replay/clip.gd")
const BAR := Rect2(70, 628, 1140, 8)
const RED := Color("f94332")
const ICE := Color("7ff4ee")
const WHITE := Color("fcfbf6")
const MUTE := Color("b8c5d5")

var viewer
var ui
var unit := 1.0
var inset := Vector2.ZERO


func setup(owner_viewer, interface) -> void:
	viewer = owner_viewer
	ui = interface
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Position along the bar 0..1, or -1 when the point is not on it.
func timeline_at(point: Vector2) -> float:
	var p := (point - inset) / unit
	return clampf((p.x - BAR.position.x) / BAR.size.x, 0.0, 1.0) if BAR.grow(14.0).has_point(p) else -1.0


static func clock(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)]


func _draw() -> void:
	unit = maxf(0.01, minf(size.x / 1280.0, size.y / 720.0))
	inset = (size - Vector2(1280, 720) * unit) * 0.5
	draw_set_transform(inset, 0.0, Vector2(unit, unit))
	var side := inset.x / unit
	draw_rect(Rect2(-side, 588, 1280 + side * 2.0, 132 + inset.y / unit), Color("060e1cd8"))
	var length: float = maxf(0.05, viewer.length())
	draw_rect(BAR, Color("38485f"))
	draw_rect(Rect2(BAR.position, Vector2(BAR.size.x * viewer.time / length, BAR.size.y)), RED)
	draw_circle(Vector2(BAR.position.x + BAR.size.x * viewer.time / length, BAR.get_center().y), 9.0, WHITE)
	var who: int = viewer.clip.actor(viewer.focus, viewer.time)
	var subject := "YOUR CAR" if who >= 0 and viewer.clip.cast[who].player else "CAR %d" % viewer.focus
	_text(ui.bold, "%s   /   %s" % [clock(viewer.time), clock(length)], 70, 614, 20, WHITE)
	_text(ui.bold, "%s     %s x     %s CAMERA     %s" % ["PLAYING" if viewer.playing else "PAUSED", str(viewer.SPEEDS[viewer.speed]),
		viewer.VIEWS[viewer.view].to_upper(), subject], 300, 614, 18, ICE)
	var keys := "SPACE  Pause    /    ARROWS  Seek, speed    /    C  Camera    /    TAB  Car    /    H  Hide    /    ENTER  Save    /    ESC  Back"
	if game_pad():
		keys = "A  Pause    /    D-PAD  Seek, speed    /    Y  Camera    /    X  Car    /    VIEW  Hide    /    START  Save    /    B  Back"
	elif viewer.VIEWS[viewer.view] == "Free":
		keys = "WASD QE  Move    /    DRAG  Look    /    SCROLL  Zoom    /    SHIFT  Fast    /    " + keys.get_slice("    /    ", 0) + "    /    C  Camera    /    ESC  Back"
	_text(ui.bold, keys, 70, 676, 16, MUTE)
	if viewer.game.message_time > 0.0:
		_text(ui.bold, viewer.game.message, 70, 580, 20, ICE)


func game_pad() -> bool:
	return viewer.game.using_pad


func _text(font: Font, text: String, x: float, y: float, px: int, color: Color) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if x + wide > 1210.0:
		px = maxi(11, floori(px * (1210.0 - x) / wide))
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
