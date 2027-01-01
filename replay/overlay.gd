extends Control
## Timeline and key hints of the replay viewer, in the 1280 x 720 menu design space.

const Badini = preload("res://core/badini.gd")
const Clip = preload("res://replay/clip.gd")
const BAR := Rect2(70, 628, 1140, 8)
const RED := Color("f94332")
const ICE := Color("7ff4ee")
const WHITE := Color("fcfbf6")
const MUTE := Color("b8c5d5")
## For fingers: a thicker bar, higher up, and a row of buttons below it.
const TOUCH_BAR := Rect2(70, 606, 1140, 14)

var viewer
var ui
var unit := 1.0
var inset := Vector2.ZERO


func setup(owner_viewer, interface) -> void:
	viewer = owner_viewer
	ui = interface
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func bar() -> Rect2:
	return TOUCH_BAR if ui.touch else BAR


## Position along the bar 0..1, or -1 when the point is not on it.
func timeline_at(point: Vector2) -> float:
	var p: Vector2 = (point - ui.inset) / ui.unit
	return clampf((p.x - BAR.position.x) / BAR.size.x, 0.0, 1.0) if bar().grow(20.0 if ui.touch else 14.0).has_point(p) else -1.0


## Label, width and key of every button for fingers.
func buttons() -> Array:
	return [["Back", 100, KEY_ESCAPE], ["Pause" if viewer.playing else "Play", 110, KEY_SPACE], ["-2 s", 80, KEY_LEFT], ["+2 s", 80, KEY_RIGHT], ["Slower", 100, KEY_DOWN], ["Faster", 100, KEY_UP],
		["Camera", 110, KEY_C], ["Next car", 116, KEY_TAB], ["Hide", 90, KEY_H], ["Save", 90, KEY_ENTER]]


## The key of the button at a point, 0 for none.
func button_at(point: Vector2) -> int:
	var p: Vector2 = (point - ui.inset) / ui.unit
	var x := 70.0
	for item: Array in buttons():
		if Rect2(x, 644, item[1], 62).has_point(p): return item[2]
		x += item[1] + 18
	return 0


static func clock(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)]


func _draw() -> void:
	unit = ui.unit
	inset = ui.inset
	var line := bar()
	var up := BAR.position.y - line.position.y
	draw_set_transform(inset, 0.0, Vector2(unit, unit))
	var side := inset.x / unit
	draw_rect(Rect2(-side, 588 - up, size.x / unit, 132 + up + size.y / unit), Color("060e1cd8"))
	var length: float = maxf(0.05, viewer.length())
	draw_rect(line, Color("38485f"))
	draw_rect(Rect2(line.position, Vector2(line.size.x * viewer.time / length, line.size.y)), RED)
	draw_circle(Vector2(BAR.position.x + BAR.size.x * viewer.time / length, line.get_center().y), 15.0 if ui.touch else 9.0, WHITE)
	var who: int = viewer.clip.actor(viewer.focus, viewer.time)
	var subject := "YOUR CAR" if who >= 0 and viewer.clip.cast[who].player else "CAR %d" % viewer.focus
	_text(ui.bold, "%s   /   %s" % [clock(viewer.time), clock(length)], 70, 614 - up, 20, WHITE)
	_text(ui.bold, "%s     %s x     %s CAMERA     %s" % ["PLAYING" if viewer.playing else "PAUSED", str(viewer.SPEEDS[viewer.speed]),
		viewer.VIEWS[viewer.view].to_upper(), subject], 300, 614 - up, 18, ICE)
	var keys := "SPACE  Pause    /    ARROWS  Seek, speed    /    C  Camera    /    TAB  Car    /    H  Hide    /    ENTER  Save    /    ESC  Back"
	if game_pad():
		keys = "A  Pause    /    D-PAD  Seek, speed    /    Y  Camera    /    X  Car    /    VIEW  Hide    /    START  Save    /    B  Back"
	elif viewer.VIEWS[viewer.view] == "Free":
		keys = "WASD QE  Move    /    DRAG  Look    /    SCROLL  Zoom    /    SHIFT  Fast    /    " + keys.get_slice("    /    ", 0) + "    /    C  Camera    /    ESC  Back"
	if ui.touch: _buttons()
	else: _text(ui.bold, keys, 70, 676, 16, MUTE)
	if viewer.game.message_time > 0.0:
		_text(ui.bold, viewer.game.message, 70, 580 - up, 20, ICE)


func _buttons() -> void:
	var x := 70.0
	for item: Array in buttons():
		draw_rect(Rect2(x, 650, item[1], 50), Color("1c2b44"))
		draw_rect(Rect2(x, 650, 3, 50), RED if item[2] == KEY_ESCAPE else ICE)
		var words := Badini.localize(item[0])
		draw_string(ui.bold, Vector2(x + 5, 681), words, HORIZONTAL_ALIGNMENT_CENTER, item[1] - 6, Badini.fit(ui.bold, words, 18, item[1] - 8), WHITE)
		x += item[1] + 18


func game_pad() -> bool:
	return viewer.game.using_pad


func _text(font: Font, text: String, x: float, y: float, px: int, color: Color) -> void:
	text = Badini.localize(text)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if x + wide > 1210.0:
		px = maxi(11, floori(px * (1210.0 - x) / wide))
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
