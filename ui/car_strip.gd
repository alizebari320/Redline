extends RefCounted
## Only a tap picks a car. Dragging moves one lightweight texture under
## the finger, without instantiating any of the cars it passes. A flick runs on and
## comes to rest with whole pictures; "offset" is where, "shown" what is drawn now.
const ATLAS = preload("res://ui/cars.webp")
const Catalog = preload("res://vehicles/catalog.gd")
const AREA := Rect2(70, 524, 1140, 126)
const TRACK := Rect2(130, 524, 1020, 116)
const STEP := 170.0
const VISIBLE := 6
const FLICK := 350.0 # slowest throw, units per second
const CARRY := 0.30 # seconds of speed that a throw runs on
const COLUMNS := 6 # pictures in a row of the atlas, twice as wide as high

var ids: Array = []
var offset := 0.0
var shown := 0.0
var _selected := -1
var _down := false
var _moved := false
var _start := Vector2.ZERO
var _origin := 0.0
var _last := 0.0
var _at_time := 0.0
var _speed := 0.0
var _thrown := false
var _fresh := true


func sync(order: Array, id: int) -> void:
	if ids == order and _selected == id: return
	cancel()
	_fresh = _fresh or ids != order
	ids = order
	_selected = id
	var i := ids.find(id)
	offset = clampf(offset, (i - VISIBLE + 1) * STEP, i * STEP)
	offset = clampf(offset, 0.0, _maximum())
	if _fresh: shown = offset # a new list is simply there
	_fresh = false


## Move the pictures towards their resting place.
func glide(dt: float, still := false) -> void:
	if _down: return
	shown = lerpf(shown, offset, 1.0 - exp(-dt * (5.5 if _thrown else 15.0)))
	if still or absf(shown - offset) < 0.6:
		shown = offset
		_thrown = false


func _maximum() -> float:
	return maxi(0, ids.size() - VISIBLE) * STEP


func cancel() -> void:
	_down = false
	_speed = 0.0
	offset = roundf(offset / STEP) * STEP


func _drag(at: Vector2) -> void:
	var shift := at - _start
	if shift.length() > 12.0: _moved = true
	if _moved:
		offset = clampf(_origin - shift.x, 0.0, _maximum())
		shown = offset


# The speed of the finger, in the clock of the menus.
func _track(x: float, now: float) -> void:
	_speed = lerpf(_speed, (_last - x) / maxf(0.004, now - _at_time), 0.5)
	_last = x
	_at_time = now


func input(ui, event: InputEvent, pick: Callable, allow_current := false) -> bool:
	if not event is InputEventMouse: return false
	var at: Vector2 = (event.position - ui.inset) / ui.unit
	if event is InputEventMouseMotion:
		if not _down: return false
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag(at)
			_track(at.x, ui._age)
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
		# A touch catches a thrown strip where it is, like any list. It picks nothing.
		_moved = _thrown and absf(shown - offset) > 20.0
		if _moved: offset = shown
		else: shown = offset
		_thrown = false
		_start = at
		_origin = offset
		_down = true
		_last = at.x
		_at_time = ui._age
		_speed = 0.0
		ui._fling = 0.0
		return true
	if not _down: return false
	if not event.is_canceled(): _drag(at)
	var run := _speed if _moved and not event.is_canceled() and ui._age - _at_time < 0.08 and absf(_speed) > FLICK else 0.0
	if run != 0.0:
		offset = clampf(offset + clampf(run * CARRY, -STEP * VISIBLE, STEP * VISIBLE), 0.0, _maximum())
		_thrown = true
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
	glide(ui.get_process_delta_time(), ui.option("reduced_motion") == 1)
	var cell := Vector2(ATLAS.get_width() / float(COLUMNS), ATLAS.get_width() / float(COLUMNS) * 0.5)
	ui.draw_rect(AREA, Color("070e1df5"))
	for side in [-1, 1]:
		var pos := Vector2(640 + side * 540, 582)
		var enabled := offset > 0 if side < 0 else offset < _maximum()
		var point := Vector2(side * 6, 0)
		ui.draw_polyline(PackedVector2Array([pos - point + Vector2.UP * 13, pos + point, pos - point + Vector2.DOWN * 13]), ice if enabled else Color("3e5065"), 3.5, true)
	var first := floori(shown / STEP)
	for i in range(first, mini(ids.size(), first + VISIBLE + 1)):
		var id: int = ids[i]
		var selected := id == _selected
		var x := TRACK.position.x + i * STEP - shown
		var tile := Rect2(x + 4, 528, 162, 110)
		var cut := tile.intersection(TRACK)
		if not cut.has_area(): continue
		ui.draw_rect(cut, Color("204555") if selected else Color("15253a"))
		var picture := Rect2(x + 5, 528, 160, 80)
		var visible := picture.intersection(TRACK)
		if visible.has_area():
			var source := Vector2(id % COLUMNS, id / COLUMNS) * cell + (visible.position - picture.position) * cell.x / 160.0
			ui.draw_texture_rect_region(ATLAS, visible, Rect2(source, visible.size * cell.x / 160.0))
		if selected and cut.size.x > 3.0: ui.draw_rect(cut.grow(-1.5), ice, false, 3.0)
		if cut.size.x >= 110.0:
			ui._text(ui.bold, Catalog.DATA[id].title, cut.position.x + 5, 628, 17, ice if selected else ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, cut.size.x - 10)
	if ids.size() > VISIBLE:
		var scale := TRACK.size.x / (STEP * ids.size())
		ui.draw_rect(Rect2(130, 644, TRACK.size.x, 3), Color("36465c"))
		ui.draw_rect(Rect2(130 + shown * scale, 644, TRACK.size.x * scale, 3), ice)
