extends Control
## The photo studio's option list and composition grid.

const Studio = preload("res://replay/photo.gd")
const ROW := 34.0
const TOP := 112.0
const LEFT := 70.0
const WIDTH := 372.0

var studio
var ui
var unit := 1.0
var inset := Vector2.ZERO


func setup(module, interface) -> void:
	studio = module
	ui = interface
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func row_at(point: Vector2) -> int:
	var p := (point - inset) / unit
	if p.x < LEFT or p.x > LEFT + WIDTH or p.y < TOP:
		return -1
	var index := int((p.y - TOP) / ROW)
	return index if index < Studio.ROWS.size() else -1


func _draw() -> void:
	if studio.grid:
		for i in [1, 2]:
			var line := Color(1, 1, 1, 0.42)
			draw_line(Vector2(size.x * i / 3.0, 0), Vector2(size.x * i / 3.0, size.y), line, 1.0)
			draw_line(Vector2(0, size.y * i / 3.0), Vector2(size.x, size.y * i / 3.0), line, 1.0)
	if not studio.game.photo_info:
		return
	unit = maxf(0.01, minf(size.x / 1280.0, size.y / 720.0))
	inset = (size - Vector2(1280, 720) * unit) * 0.5
	draw_set_transform(inset, 0.0, Vector2(unit, unit))
	var pad: bool = studio.game.using_pad
	if not studio.open:
		draw_rect(Rect2(LEFT - 14, 616, 190, 34), Color("060e1cc8"))
		_text(("X" if pad else "TAB") + "    Photo studio", LEFT, 640, 17, ui.WHITE)
		return
	draw_rect(Rect2(LEFT - 14, TOP - 52, WIDTH + 28, ROW * Studio.ROWS.size() + 66), Color("060e1cd2"))
	draw_string(ui.condensed, Vector2(LEFT, TOP - 14), "PHOTO STUDIO", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, ui.WHITE)
	for i in Studio.ROWS.size():
		var y := TOP + i * ROW
		if i == studio.row:
			draw_rect(Rect2(LEFT - 6, y + 1, WIDTH + 12, ROW - 2), ui.SELECTED)
		_text(Studio.ROWS[i][1], LEFT + 6, y + 23, 18, ui.WHITE)
		var value: String = studio.value(Studio.ROWS[i][0])
		var wide: float = ui.bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		_text(value, LEFT + WIDTH - 8 - wide, y + 23, 18, ui.WHITE if i == studio.row else ui.ICE)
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


func _text(text: String, x: float, y: float, px: int, color: Color) -> void:
	draw_string(ui.bold, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
