extends Control
## The photo studio's option list and composition grid.

const Badini = preload("res://core/badini.gd")
const Studio = preload("res://replay/photo.gd")
const ROW := 34.0
const TOP := 112.0
const LEFT := 70.0
const WIDTH := 372.0

## Buttons for fingers: label, width, what they do.
const BUTTONS := [["Exit", 110, "exit"], ["Save photo", 160, "save"], ["Studio", 130, "studio"], ["Hide", 110, "hide"]]

var studio
var ui
var unit := 1.0
var inset := Vector2.ZERO


func setup(module, interface) -> void:
	studio = module
	ui = interface
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Taller rows where fingers choose them.
func _row() -> float: return 44.0 if ui.touch else ROW

func _top() -> float: return 78.0 if ui.touch else TOP

func _wide() -> float: return 440.0 if ui.touch else WIDTH


func row_at(point: Vector2) -> int:
	var p: Vector2 = (point - ui.inset) / ui.unit
	if p.x < LEFT or p.x > LEFT + _wide() or p.y < _top():
		return -1
	var index := int((p.y - _top()) / _row())
	return index if index < Studio.ROWS.size() else -1


## For fingers: the left half of the value steps back, the right half forward.
func direction_at(point: Vector2) -> int:
	var x: float = (point.x - ui.inset.x) / ui.unit - LEFT
	if Badini.enabled: x = _wide() - x # the list is mirrored
	return 0 if x < 170.0 else (-1 if x < 305.0 else 1)


## What the button at a point does, or "".
func button_at(point: Vector2) -> String:
	var p: Vector2 = (point - ui.inset) / ui.unit
	var x := LEFT
	for item: Array in BUTTONS:
		if Rect2(x, 655, item[1], 65).has_point(p): return item[2]
		x += item[1] + 12
	return ""


func _draw() -> void:
	if studio.grid:
		for i in [1, 2]:
			var line := Color(1, 1, 1, 0.42)
			draw_line(Vector2(size.x * i / 3.0, 0), Vector2(size.x * i / 3.0, size.y), line, 1.0)
			draw_line(Vector2(0, size.y * i / 3.0), Vector2(size.x, size.y * i / 3.0), line, 1.0)
	if not studio.game.photo_info:
		return
	unit = ui.unit
	inset = ui.inset
	draw_set_transform(inset, 0.0, Vector2(unit, unit))
	var pad: bool = studio.game.using_pad
	var tall := _row()
	var top := _top()
	var wide_ := _wide()
	if ui.touch: _buttons()
	if not studio.open and ui.touch: return
	if not studio.open:
		draw_rect(Rect2(LEFT - 14, 616, 190, 34), Color("060e1cc8"))
		_text(("X" if pad else "TAB") + "    Photo studio", LEFT, 640, 17, ui.WHITE)
		return
	draw_rect(Rect2(LEFT - 14, top - 52, wide_ + 28, tall * Studio.ROWS.size() + (58 if ui.touch else 66)), Color("060e1cd2"))
	var right := Badini.enabled # names on the right, values on the left
	draw_string(ui.condensed, Vector2(LEFT, top - 14), Badini.localize("PHOTO STUDIO"), HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, wide_ if right else -1.0, 32, ui.WHITE)
	var middle := LEFT + (wide_ - 305.0 if right else 305.0)
	for i in Studio.ROWS.size():
		var y := top + i * tall
		if i == studio.row:
			draw_rect(Rect2(LEFT - 6, y + 1, wide_ + 12, tall - 2), ui.SELECTED)
		var title := Badini.localize(Studio.ROWS[i][1])
		_text(title, LEFT + (wide_ - 6 - ui.bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x if right else 6.0), y + tall * 0.5 + 6, 18, ui.WHITE)
		var value: String = Badini.localize(studio.value(Studio.ROWS[i][0]))
		var wide: float = ui.bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		if ui.touch and Studio.ROWS[i][0] != "reset":
			for side: float in [-1.0, 1.0]:
				var c := Vector2(middle + side * 112, y + tall * 0.5)
				draw_polyline(PackedVector2Array([c + Vector2(-5 * side, -8), c + Vector2(5 * side, 0), c + Vector2(-5 * side, 8)]), ui.WHITE, 3.0, true)
			_text(value, middle - wide * 0.5, y + 28, 18, ui.WHITE if i == studio.row else ui.ICE)
		else: _text(value, LEFT + 8 if right else LEFT + wide_ - 8 - wide, y + tall * 0.5 + 6, 18, ui.WHITE if i == studio.row else ui.ICE)
	if ui.touch: return
	var side := inset.x / unit
	draw_rect(Rect2(-side, 660, 1280 + side * 2.0, 60 + inset.y / unit), Color("060e1cef"))
	var keys := "ARROWS  Choose, change    /    DRAG  %s    /    SCROLL  Zoom    /    ENTER  Save photo    /    TAB  Close    /    P  Exit" % ("Look" if studio.free else "Orbit")
	if pad:
		keys = "D-PAD  Choose, change    /    STICKS, LT & RT  Camera    /    A  Save photo    /    X  Close    /    B  Exit"
	elif studio.free:
		keys = "WASD QE  Move    /    " + keys
	_text(keys, 70, 696, 15, ui.MUTE)
	if studio.game.message_time > 0.0:
		_text(studio.game.message, 560, 90, 18, ui.ICE)


func _buttons() -> void:
	draw_rect(Rect2(-inset.x / unit, 654, size.x / unit, (size.y - inset.y) / unit - 653), Color("060e1cd8"))
	var x := LEFT
	for item: Array in BUTTONS:
		var on: bool = item[2] == "studio" and studio.open
		draw_rect(Rect2(x, 662, item[1], 50), ui.SELECTED if on else Color("1c2b44"))
		var words := Badini.localize(item[0])
		draw_string(ui.bold, Vector2(x + 4, 693), words, HORIZONTAL_ALIGNMENT_CENTER, item[1] - 8, Badini.fit(ui.bold, words, 18, item[1] - 10), ui.WHITE)
		x += item[1] + 12
	var help := "Drag to look, two fingers to move" if studio.free else "Drag to turn, pinch to zoom"
	_text(help, x + 14, 693, 17, ui.MUTE)
	if studio.game.message_time > 0.0: _text(studio.game.message, 620, 640, 18, ui.ICE)


func _text(text: String, x: float, y: float, px: int, color: Color) -> void:
	draw_string(ui.bold, Vector2(x, y), Badini.localize(text), HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
