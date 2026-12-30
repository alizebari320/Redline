extends RefCounted
## Only a tap picks a car. Dragging moves one lightweight texture under
## the finger, without instantiating any of the cars it passes.
const ATLAS = preload("res://ui/cars.webp")
const Catalog = preload("res://vehicles/catalog.gd")
const AREA := Rect2(70, 524, 1140, 126)
const TRACK := Rect2(130, 524, 1020, 116)
const STEP := 170.0
const VISIBLE := 6

var ids: Array = []
var offset := 0.0
var _selected := -1
var _down := false
var _moved := false
var _start := Vector2.ZERO
var _origin := 0.0


func sync(order: Array, id: int) -> void:
	if ids == order and _selected == id: return
	cancel()
	ids = order
	_selected = id
	var i := ids.find(id)
	offset = clampf(offset, (i - VISIBLE + 1) * STEP, i * STEP)
	offset = clampf(offset, 0.0, _maximum())


func _maximum() -> float:
	return maxi(0, ids.size() - VISIBLE) * STEP


func cancel() -> void:
	_down = false
	offset = roundf(offset / STEP) * STEP


func _drag(at: Vector2) -> void:
	var shift := at - _start
	if shift.length() > 12.0: _moved = true
	if _moved: offset = clampf(_origin - shift.x, 0.0, _maximum())


func input(ui, event: InputEvent, pick: Callable, allow_current := false) -> bool:
	if not event is InputEventMouse: return false
	var at: Vector2 = (event.position - ui.inset) / ui.unit
	if event is InputEventMouseMotion:
		if not _down: return false
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT: _drag(at)
		else: cancel()
		ui.queue_redraw()
		return true
	if not event is InputEventMouseButton: return false
	if _down and event.pressed: cancel()
	if event.pressed and AREA.has_point(at) and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		var step := -1 if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 1
		offset = clampf(offset + STEP * step, 0.0, _maximum())
		ui.queue_redraw()
		return true
	if event.button_index != MOUSE_BUTTON_LEFT: return false
	if event.pressed:
		if not AREA.has_point(at): return false
		_start = at
		_origin = offset
		_down = true
		_moved = false
		ui._fling = 0.0
		return true
	if not _down: return false
	if not event.is_canceled(): _drag(at)
	cancel()
	if not event.is_canceled() and not _moved and AREA.has_point(at):
		if _start.x < TRACK.position.x or _start.x >= TRACK.end.x:
			var direction := -1 if _start.x < TRACK.position.x else 1
			offset = clampf(offset + (VISIBLE - 1) * STEP * direction, 0.0, _maximum())
		elif TRACK.has_point(_start):
			var index := floori((_start.x - TRACK.position.x + offset) / STEP)
			if index >= 0 and index < ids.size() and (allow_current or ids[index] != _selected):
				pick.call(ids[index])
				ui._refresh_page()
				ui.app.effects.cue("select")
	ui.queue_redraw()
	return true


func draw(ui) -> void:
	var ice: Color = ui.tone("ice")
	ui.draw_rect(AREA, Color("070e1df5"))
	for side in [-1, 1]:
		var pos := Vector2(640 + side * 540, 582)
		var enabled := offset > 0 if side < 0 else offset < _maximum()
		var point := Vector2(side * 6, 0)
		ui.draw_polyline(PackedVector2Array([pos - point + Vector2.UP * 13, pos + point, pos - point + Vector2.DOWN * 13]), ice if enabled else Color("3e5065"), 3.5, true)
	var first := floori(offset / STEP)
	for i in range(first, mini(ids.size(), first + VISIBLE + 1)):
		var id: int = ids[i]
		var selected := id == _selected
		var x := TRACK.position.x + i * STEP - offset
		var tile := Rect2(x + 4, 528, 162, 110)
		var cut := tile.intersection(TRACK)
		if not cut.has_area(): continue
		ui.draw_rect(cut, Color("204555") if selected else Color("15253a"))
		var picture := Rect2(x + 5, 528, 160, 80)
		var visible := picture.intersection(TRACK)
		if visible.has_area():
			var source := Vector2(id % 6 * 256, id / 6 * 128) + (visible.position - picture.position) * 1.6
			ui.draw_texture_rect_region(ATLAS, visible, Rect2(source, visible.size * 1.6))
		if selected and cut.size.x > 3.0: ui.draw_rect(cut.grow(-1.5), ice, false, 3.0)
		if cut.size.x >= 110.0:
			ui._text(ui.bold, Catalog.DATA[id].title, cut.position.x + 5, 628, 17, ice if selected else ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, cut.size.x - 10)
	if ids.size() > VISIBLE:
		var scale := TRACK.size.x / (STEP * ids.size())
		ui.draw_rect(Rect2(130, 644, TRACK.size.x, 3), Color("36465c"))
		ui.draw_rect(Rect2(130 + offset * scale, 644, TRACK.size.x * scale, 3), ice)
