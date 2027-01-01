extends "res://ui/page.gd"
## City map: zoom, pan, set a GPS destination and see the running course.

const MapArt = preload("res://ui/map_art.gd")
const AREA := Rect2(470, 105, 732, 535)
const CLOSE := Rect2(1138, 31, 64, 64)
const PLACES := [["Harborfront", Vector2(-480, 240)], ["City center", Vector2.ZERO], ["North pass", Vector2.INF], ["East end", Vector2(480, 0)], ["South coast", Vector2(0, 480)]]
const Places = preload("res://world/places.gd")
const KIND_TINT := {"dealer": "red", "poi": "white", "fuel": "gold", "repair": "ice", "garage": "ice", "business": "gold", "camera": "white", "works": "gold"}

var _zoom := 1.0
var _center := Vector2.ZERO
var _fit := 1.0
var _box := Rect2()
var _drag := Vector2.INF
var _moved := 0.0
var _closing := false
## All roads, drawn once in metres on a picture of their own that shows the part in view.
## Moving the map only moves them; the frame of the map cuts them off.
var _sheet: SubViewport
var _roads: Node2D
var _shown: Array = [] # the view in the picture
var _wide := 0.0 # of a road, in metres


func _init() -> void:
	title = "PORT AZURE"
	scenic = false
	show_level = false
	touch_bottom = 566


func opened() -> void:
	_box = game.roads.map_bounds() if game.roads.has_method("map_bounds") else MapArt.bounds(MapArt.streets(game.roads)).grow(50.0)
	_fit = minf(AREA.size.x / _box.size.x, AREA.size.y / _box.size.y)
	_zoom = 1.0
	_center = _box.get_center()
	let_go()


func closed() -> void:
	if _sheet: _sheet.queue_free()
	_sheet = null


func _make_sheet() -> void:
	_sheet = SubViewport.new()
	_sheet.disable_3d = true
	_sheet.gui_disable_input = true
	_sheet.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var ground := ColorRect.new()
	ground.color = Color("0b2541")
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.add_child(ground)
	_roads = Node2D.new()
	_roads.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # the picture is made at once
	_roads.draw.connect(_draw_roads)
	_sheet.add_child(_roads)
	ui.add_child(_sheet)
	_shown = []
	_wide = 0.0


func _draw_roads() -> void:
	var streets := MapArt.streets(game.roads)
	if streets.is_empty(): return
	_roads.draw_multiline(streets, Color("07172b"), _wide + 2.5 / _scale())
	_roads.draw_multiline(streets, Color("8394a7"), _wide)


## The ground and the roads, in the pixels of the screen.
func _streets(width: float) -> void:
	if not is_instance_valid(_sheet): _make_sheet()
	var pixels: float = ui.unit * ui.get_viewport().get_final_transform().get_scale().x
	var corner: Vector2 = ui.point_of(AREA.position) * pixels / ui.unit
	corner -= corner.floor()
	var now := [pixels, corner, _center, _scale()]
	if now != _shown:
		if _shown.is_empty() or _shown[3] != now[3]:
			_wide = width / _scale()
			_roads.queue_redraw()
		_shown = now
		_sheet.size = Vector2i((AREA.size * pixels + corner).ceil())
		_roads.transform = Transform2D(0.0, Vector2.ONE * _scale() * pixels, 0.0, (to_map(Vector2.ZERO) - AREA.position) * pixels + corner)
		_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	ui.draw_texture_rect_region(_sheet.get_texture(), AREA, Rect2(corner, AREA.size * pixels))


func build() -> void:
	hints = [["WHEEL", "LT RT", "Zoom", ""], ["DRAG", "RS", "Move", ""], ["M", "B", "Close map", "back"]]
	if game.mode == "free":
		hints.push_front(["CLICK", "A", "Set destination", ""])
		for i in PLACES.size():
			ui._add("place%d" % i, PLACES[i][0], 200 + i * 45, 39, 350)
		ui._add("clear", "Clear destination", 437, 39, 350)
		ui._add("mode", "Route: " + game.Settings.TABLE.gps_route[3][game.profile.settings.gps_route].to_lower(), 527, 39, 350)
	ui._add("center", "Show my car", 482, 39, 350)
	ui._add("back", "Close map", 601, 39, 350)


func activate(key: String, _direction: int) -> bool:
	if key.begins_with("place"):
		var place: Array = PLACES[key.trim_prefix("place").to_int()]
		game.set_destination(place[1] if place[1].is_finite() else Vector2(0, game.roads.bridge_z))
		return true
	match key:
		"clear": game.set_destination(Vector2.INF)
		"mode":
			game.change_setting("gps_route", 1)
			ui.show_screen("map", ui.focus)
		"center":
			_center = game.player.pos
			_zoom = maxf(_zoom, 2.5)
			_clamp()
		_: return false
	return true


func _scale() -> float:
	return _fit * _zoom


func to_map(p: Vector2) -> Vector2:
	return AREA.get_center() + (p - _center) * _scale()


func to_world(p: Vector2) -> Vector2:
	return _center + (p - AREA.get_center()) / _scale()


func _zoom_at(at: Vector2, factor: float) -> void:
	var under := to_world(at)
	_zoom = clampf(_zoom * factor, 1.0, 14.0)
	_center += under - to_world(at)
	_clamp()


func _clamp() -> void:
	_center = _center.clamp(_box.position, _box.end) if _zoom > 1.0 else _box.get_center()


func pinch(at: Vector2, factor: float, slide: Vector2) -> void:
	if not AREA.has_point(at): return
	_center -= slide / _scale()
	_zoom_at(at, factor)


func let_go() -> void:
	_drag = Vector2.INF
	_closing = false


func input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
		_zoom_at(AREA.get_center(), 0.8 if event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT] else 1.25)
		return true
	if not event is InputEventMouse:
		return false
	var at: Vector2 = ui.spot(event.position)
	if event is InputEventMouseMotion:
		if _closing:
			_closing = CLOSE.has_point(at)
			return true
		if _drag.is_finite():
			_moved += at.distance_to(_drag)
			if not ui.touch or _moved >= ui.SLACK: _center -= (at - _drag) / _scale()
			_drag = at
			_clamp()
			return true
		return AREA.has_point(at)
	if event is InputEventMouseButton:
		# The menu delivers the first finger as a mouse. Wait for lift on touch
		# so that a pinch can cancel it and the tap cannot reach the driving buttons.
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and CLOSE.has_point(at):
			if ui.touch: _closing = true
			else: game.command("back")
			return true
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _closing:
			_closing = false
			if CLOSE.has_point(at) and not event.is_canceled(): game.command("back")
			return true
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _drag.is_finite():
			_drag = Vector2.INF
			if _moved < (ui.SLACK if ui.touch else 6.0) and game.mode == "free":
				game.set_destination(to_world(at))
			return true
		if not AREA.has_point(at) or not event.pressed:
			return false
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _zoom_at(at, 1.2)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom_at(at, 1.0 / 1.2)
			MOUSE_BUTTON_LEFT:
				_drag = at
				_moved = 0.0
			_: return false
		return true
	return false


## Right stick and triggers, read every frame.
func _pad() -> void:
	if not game.using_pad:
		return
	var dt: float = ui.get_process_delta_time()
	var move := Vector2(Input.get_joy_axis(game.device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(game.device, JOY_AXIS_RIGHT_Y))
	if move.length() > 0.2:
		_center += move * 420.0 * dt / _scale()
		_clamp()
	var pull := Input.get_joy_axis(game.device, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(game.device, JOY_AXIS_TRIGGER_LEFT)
	if absf(pull) > 0.2:
		_zoom_at(AREA.get_center(), exp(pull * 1.8 * dt))


func _line(points: PackedVector2Array, color: Color, width: float) -> void:
	for i in range(1, points.size()):
		var part := MapArt.clip(to_map(points[i - 1]), to_map(points[i]), AREA)
		if part.size() == 2:
			ui.draw_line(part[0], part[1], color, width, true)


## A circle on the map, cut off at the frame.
func _area(center: Vector2, radius: float, tint: Color) -> void:
	var ring := PackedVector2Array()
	for i in 49:
		ring.append(center + Vector2.RIGHT.rotated(TAU * i / 48.0) * radius)
	var inside := PackedVector2Array()
	for i in 48:
		inside.append(to_map(ring[i]))
	var frame := PackedVector2Array([AREA.position, Vector2(AREA.end.x, AREA.position.y), AREA.end, Vector2(AREA.position.x, AREA.end.y)])
	for part in Geometry2D.intersect_polygons(inside, frame):
		ui.draw_colored_polygon(part, Color(tint, 0.2))
	_line(ring, tint, 2.0)


## Everything to mark. The road view hides stations on the way to a destination; the map does not.
func places() -> Array:
	var activity = game.activity
	if activity:
		var state := {}
		if activity.has_method("hud"): activity.hud(state)
		return state.get("places", [])
	var list := Places.LIST.duplicate()
	var condition = game.module("condition")
	if condition: list.append_array(condition.Stops.PLACES)
	var estate = game.module("estate")
	if estate and game.mode == "free": list.append_array(estate.places())
	var roadside = game.module("roadside")
	if roadside: list.append_array(roadside.places())
	return list


func draw() -> void:
	_pad()
	ui.draw_rect(CLOSE, ui.tone("selected") if _closing else Color("1c2b44"))
	ui.draw_rect(Rect2(CLOSE.position, Vector2(4, CLOSE.size.y)), ui.tone("red"))
	var cross := CLOSE.get_center()
	for diagonal: Vector2 in [Vector2(12, 12), Vector2(12, -12)]:
		ui.draw_line(cross - diagonal, cross + diagonal, ui.WHITE, 4.0, true)
	var width := clampf(_scale() * 16.0, 1.5, 14.0)
	_streets(width)
	var activity = game.activity
	var route: Variant = activity.route if activity else game.nav.route
	var target: Vector2 = activity.target if activity else game.nav.target
	if route != null:
		_line(PackedVector2Array(route), ui.tone("ice"), maxf(4.0, width * 0.55))
	var police = game.traffic.police
	if not activity and police.search_center.is_finite() and police.search_radius > 0.0:
		_area(police.search_center, police.search_radius, ui.tone("red"))
	for place: Variant in places():
		var at := to_map(MapArt.spot(place))
		if AREA.grow(-8).has_point(at):
			if place is Dictionary and place.get("kind", "") == "poi" and _zoom < 1.5: continue
			var tint: String = KIND_TINT.get(place.get("kind", "") if place is Dictionary else "", "red")
			ui.draw_circle(at, 7, Color("07172b"), true, -1.0, true)
			ui.draw_circle(at, 5, ui.tone(tint), true, -1.0, true)
			if place is Dictionary and _zoom > 2.2 and at.x < AREA.end.x - 160:
				ui._text(ui.bold, place.get("title", ""), at.x + 11, at.y + 5, 13, ui.WHITE)
	if target.is_finite():
		var at := to_map(target)
		if AREA.has_point(at):
			ui.draw_circle(at, 10, ui.tone("ice"), true, -1.0, true)
			ui.draw_circle(at, 4.5, ui.INK, true, -1.0, true)
	var car := to_map(game.player.pos)
	if AREA.has_point(car):
		var dir := Vector2(-sin(game.player.yaw), -cos(game.player.yaw))
		var right := Vector2(-dir.y, dir.x)
		ui.draw_circle(car, 13, ui.tone("red"), true, -1.0, true)
		ui.draw_colored_polygon(PackedVector2Array([car + dir * 10, car - dir * 7 + right * 7, car - dir * 4, car - dir * 7 - right * 7]), ui.WHITE)
	# Frame, north and scale
	ui.draw_rect(AREA, Color("50688a"), false, 1.0)
	ui._text(ui.display, "N", AREA.end.x - 34, AREA.position.y + 32, 20)
	var meters := 100.0
	while meters * _scale() < 70.0: meters *= 2.0 if fmod(meters / 100.0, 5.0) != 2.0 else 2.5
	ui.draw_line(Vector2(488, 620), Vector2(488 + meters * _scale(), 620), ui.WHITE, 3)
	ui._text(ui.bold, "%d m" % meters if meters < 1000 else "%.1f km" % (meters / 1000.0), 488, 611, 14)
	ui._text(ui.bold, game.roads.district(game.player.pos).to_upper(), 70, 166, 18, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 370)
	if game.mode != "free":
		ui._para(ui.body, "Destinations are available in Free drive. During an event the map shows its course.", 70, 210, 18, ui.MUTE, 350, 4)
	else:
		ui._text(ui.body, "%.1f km to go   /   %d min" % [game.nav.distance / 1000.0, maxi(1, roundi(game.nav.eta / 60.0))] if target.is_finite() else "No destination set", 72, 589, 18, ui.tone("ice") if target.is_finite() else ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 340)
