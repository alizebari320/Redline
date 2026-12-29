extends Control
## Drive overlay. Everything is drawn in a 1280 x 720 design space; wide and
## tall viewports get extra room between the instruments, never cropped edges.

const WHITE = Color("f4f9ff")
const MUTED = Color("c5d3e3")
const RED = Color("ff4839")
const ICE = Color("72f7fa")
const GOLD = Color("ffcd72")
const INK = Color("0a1224")
const SHADE = Color(0.012, 0.025, 0.06, 0.76)
const MARGIN = 32.0
const RADIUS = 96.0
const MODES = {"free": "FREE ROAM", "race": "STREET RACE", "time": "TIME TRIAL",
	"drift": "DRIFT", "drag": "DRAG RACE", "pursuit": "PURSUIT"}
# Seven-segment order: top, upper right, lower right, bottom, lower left,
# upper left, middle. The polygons have a built-in 10-degree forward lean.
const MASKS = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]

var _state: Dictionary = {}
var _bold: Font = preload("res://fonts/barlow/Barlow-Bold.ttf")
var _italic: Font = preload("res://fonts/barlow/Barlow-BlackItalic.ttf")
var _fade: GradientTexture2D
var _segments: Array[PackedVector2Array] = []
var _streets = PackedVector2Array()
var _scale = 1.0
var _view = Vector2(1280.0, 720.0)
var _map_center = Vector2.ZERO
var _map_zoom = 0.35
var _heading = 0.0
var _empty = PackedVector2Array()


func setup(roads) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade = GradientTexture2D.new()
	_fade.width = 256
	_fade.height = 160
	_fade.fill = GradientTexture2D.FILL_RADIAL
	_fade.fill_from = Vector2(0, 0)
	_fade.fill_to = Vector2(1, 0)
	_fade.gradient = Gradient.new()
	_fade.gradient.offsets = PackedFloat32Array([0.0, 0.52, 0.76, 1.0])
	_fade.gradient.colors = PackedColorArray([Color(INK, 0.86), Color(INK, 0.65), Color(INK, 0.45), Color(INK, 0.0)])
	_make_segments()
	# Cache endpoint pairs once. The grid and winding pass can share the
	# same graph, so only append a separate mountain polyline when needed.
	_streets.clear()
	var has_pass = false
	var nodes: Array = roads.nodes
	for edge: Vector2i in roads.edges:
		var a: Vector2 = nodes[edge.x]
		var b: Vector2 = nodes[edge.y]
		_streets.append(a)
		_streets.append(b)
		has_pass = has_pass or a.y < -481.0 or b.y < -481.0
	if not has_pass:
		var pass_points: PackedVector2Array = roads.mountain
		for i in range(1, pass_points.size()):
			_streets.append(pass_points[i - 1])
			_streets.append(pass_points[i])
	queue_redraw()


func update_hud(d: Dictionary) -> void:
	_state = d
	queue_redraw()


func _draw() -> void:
	if _state.is_empty() or _bold == null or size.x <= 0.0 or size.y <= 0.0:
		return
	_scale = minf(size.x / 1280.0, size.y / 720.0) * _state.get("scale", 1.0)
	_view = size / _scale
	_corner(Vector2.ZERO, Vector2(490, 182), Vector2.ONE)
	_corner(Vector2(_view.x, 0), Vector2(330, 185), Vector2(-1, 1))
	_corner(Vector2(0, _view.y), Vector2(340, 324), Vector2(1, -1))
	_corner(_view, Vector2(435, 302), Vector2(-1, -1))
	_origin(Vector2.ZERO)
	var target: Vector2 = _state.get("target", Vector2.INF)
	var route: PackedVector2Array = _state.get("route", _empty)
	var pos: Vector2 = _state.get("pos", Vector2.ZERO)
	_heading = _state.get("yaw", 0.0)
	_status()
	_hints()
	if target.is_finite():
		_navigation(pos, target, route)
	_radar(pos, target, route)
	_instruments()
	_announcement()


func _origin(p: Vector2, factor: float = 1.0) -> void:
	draw_set_transform(p * _scale, 0.0, Vector2.ONE * _scale * factor)


func _corner(p: Vector2, extent: Vector2, flip: Vector2) -> void:
	draw_set_transform(p * _scale, 0.0, flip * _scale)
	draw_texture_rect(_fade, Rect2(Vector2.ZERO, extent), false)


# Position is the baseline. Width reserves a fixed alignment box and also
# limits very long localized district and event labels.
func _text(s: String, x: float, y: float, px: int, tint: Color = WHITE,
		italic: bool = false, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font = _italic if italic else _bold
	var p = Vector2(x, y)
	draw_string(font, p + Vector2(0, 1.6), s, align, width, px, SHADE)
	draw_string(font, p, s, align, width, px, tint)


func _bar(x: float, y: float, w: float, h: float, slant: float, tint: Color) -> void:
	if w <= 0.0:
		return
	draw_colored_polygon(PackedVector2Array([Vector2(x + slant, y), Vector2(x + w + slant, y),
		Vector2(x + w, y + h), Vector2(x, y + h)]), tint)


func _status() -> void:
	var mode: String = _state.get("mode", "free")
	var heat = clampi(int(_state.get("heat", 0)), 0, 5)
	var label: String = MODES.get(mode, mode.to_upper())
	if heat > 0 and mode == "free":
		label = "PURSUIT"
	_bar(MARGIN, 29, 7, 25, 9, RED)
	_bar(MARGIN + 11, 29, 4, 25, 9, RED)
	_text(label, MARGIN + 31, 52, 27, WHITE, true)
	var baseline = 80.0
	if mode in ["race", "time", "drag", "drift"]:
		var total = int(_state.get("total", 0))
		var left = MARGIN
		if total > 1:
			_text("POS", left, baseline, 13, MUTED)
			_text("%d / %d" % [int(_state.get("rank", 1)), total], left + 35, baseline, 20, ICE, true)
			left += 103
		var cs = maxi(0, int(float(_state.get("clock", 0.0)) * 100.0))
		_text("TIME", left, baseline, 13, MUTED)
		_text("%02d:%02d.%02d" % [cs / 6000, cs / 100 % 60, cs % 100], left + 42, baseline, 20, WHITE, true)
		baseline += 23
	var info: String = _state.get("info", "")
	if not info.is_empty():
		var px = 17 if _bold.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x < 390 else 15
		var start = Vector2(MARGIN, baseline)
		draw_multiline_string(_bold, start + Vector2(0, 1.6), info, HORIZONTAL_ALIGNMENT_LEFT, 420, px, 2, SHADE)
		draw_multiline_string(_bold, start, info, HORIZONTAL_ALIGNMENT_LEFT, 420, px, 2, WHITE)
	var right = _view.x - MARGIN
	var amount = str(int(_state.get("credits", 0)))
	for i in range(amount.length() - 3, 0, -3):
		amount = amount.insert(i, ",")
	var badge_x = right - _italic.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x - 51
	_bar(badge_x, 30, 35, 22, 6, RED)
	_text("CR", badge_x + 2, 47, 15, WHITE, true, 35, HORIZONTAL_ALIGNMENT_CENTER)
	_text(amount, right - 215, 51, 26, WHITE, true, 215, HORIZONTAL_ALIGNMENT_RIGHT)
	_text("HEAT", right - 157, 79, 14, WHITE if heat > 0 else MUTED)
	for i in 5:
		_bar(right - 108 + 21 * i, 67, 17, 12, 4, RED if i < heat else Color(WHITE, 0.30))
	var escape = clampf(float(_state.get("escape_progress", 0.0)), 0.0, 1.0)
	var capture = clampf(float(_state.get("capture_progress", 0.0)), 0.0, 1.0)
	if heat > 0 or mode == "pursuit" or escape > 0.0:
		var tint = RED if capture > 0.0 else ICE
		_text("CAPTURE" if capture > 0.0 else "ESCAPE", right - 157, 101, 13, tint)
		_bar(right - 94, 93, 92, 6, 2, Color(WHITE, 0.25))
		_bar(right - 94, 93, 92 * (capture if capture > 0 else escape), 6, 2, tint)
	var fps = int(_state.get("fps", 0))
	if fps > 0:
		_text("%d FPS" % fps, right - 104, 124 if heat > 0 or mode == "pursuit" or escape > 0.0 else 102,
			13, MUTED, false, 104, HORIZONTAL_ALIGNMENT_RIGHT)


func _hints() -> void:
	var pad = _state.get("gamepad", false)
	var x = _view.x * 0.5 - (202 if pad else 179)
	var y = _view.y - 25
	var keys = [["VIEW", "MAP", 98], ["Y", "CAMERA", 102], ["RB", "RESET", 95], ["START", "MENU", 109]] if pad else [["M", "MAP", 76], ["C", "CAMERA", 102], ["R", "RESET", 88], ["ESC", "MENU", 92]]
	for item in keys:
		var key_width = maxi(23, item[0].length() * 9 + 10)
		_bar(x, y - 15, key_width, 20, 3, Color(INK, 0.78))
		_text(item[0], x + 1, y, 13, WHITE, false, key_width, HORIZONTAL_ALIGNMENT_CENTER)
		_text(item[1], x + key_width + 8, y, 13, WHITE)
		x += item[2]


# Returns (signed turn, distance in metres). Event routes start with a short
# lateral snap to the road and can run through many gates beyond the active one.
func _guidance(pos: Vector2, target: Vector2, route: PackedVector2Array) -> Vector2:
	var forward = Vector2.UP.rotated(-_heading)
	var first = 1
	if route.size() > 2 and _state.get("mode", "free") in ["race", "time", "drag", "drift"]:
		if route[0].distance_squared_to(route[1]) <= 32.0 * 32.0:
			first = 2
	while first < route.size() and route[first].distance_squared_to(route[first - 1]) < 0.01:
		first += 1
	if first >= route.size():
		return Vector2(forward.angle_to(target - pos), pos.distance_to(target))
	var direction = route[first] - route[first - 1]
	var correction = forward.angle_to(direction)
	if absf(correction) > 0.8:
		return Vector2(correction, 0.0)
	var prev = Geometry2D.get_closest_point_to_segment(pos, route[first - 1], route[first])
	var distance = 0.0
	for i in range(first, route.size()):
		var leg = route[i] - prev
		if leg.length_squared() < 0.01:
			continue
		var turn = direction.angle_to(leg)
		if absf(turn) > 0.70:
			return Vector2(turn, distance)
		var on_leg = Geometry2D.get_closest_point_to_segment(target, prev, route[i])
		if on_leg.distance_squared_to(target) < 1.0:
			# Gates immediately before a corner should announce that corner.
			if i + 1 < route.size() and on_leg.distance_to(route[i]) < 42.0:
				var next = direction.angle_to(route[i + 1] - route[i])
				if absf(next) > 0.70:
					return Vector2(next, distance + leg.length())
			return Vector2(0.0, distance + prev.distance_to(on_leg))
		distance += leg.length()
		prev = route[i]
	return Vector2(0.0, distance)


func _navigation(pos: Vector2, target: Vector2, route: PackedVector2Array) -> void:
	var guidance = _guidance(pos, target, route)
	var turn = guidance.x
	var distance = guidance.y
	var x = _view.x * 0.5
	_bar(x - 72, 26, 133, 39, 11, SHADE)
	_bar(x - 72, 26, 4, 39, 11, ICE)
	var base = Vector2(x - 40, 55)
	var stem = Vector2.UP
	var tip = base + stem * 19.0
	if absf(turn) > 0.65:
		var side = signf(turn)
		base.x -= side * 7.0
		var corner = base + Vector2.UP * 15.0
		draw_line(base, corner, ICE, 4.0, true)
		stem = Vector2.RIGHT * side
		tip = corner + stem * 16.0
		draw_line(corner + Vector2.DOWN * 2, tip + Vector2.DOWN * 2, ICE, 4.0, true)
		if absf(turn) > 2.40:
			stem = Vector2.DOWN
			tip += stem * 16.0
			draw_line(tip - stem * 16.0, tip, ICE, 4.0, true)
		else:
			tip.y += 2.0
	else:
		draw_line(base, tip, ICE, 4.0, true)
	var wing = stem.orthogonal() * 7.5
	draw_colored_polygon(PackedVector2Array([tip + stem * 3.0, tip - stem * 6.0 + wing, tip - stem * 6.0 - wing]), ICE)
	var distance_text = "%.1f KM" % (distance / 1000.0) if distance >= 1000 else "%d M" % roundi(distance)
	if distance < 4.0 and absf(turn) > 0.65:
		distance_text = "NOW"
	_text(distance_text, x - 19, 53, 19, WHITE, true, 78, HORIZONTAL_ALIGNMENT_CENTER)


func _radar(pos: Vector2, target: Vector2, route: PackedVector2Array) -> void:
	var center = Vector2(MARGIN + RADIUS + 7.0, _view.y - RADIUS - 52.0)
	_origin(center)
	# The player sits just below center to give the road ahead more space.
	_map_zoom = lerpf(0.37, 0.275, clampf(float(_state.get("speed", 0.0)) / 250.0, 0.0, 1.0))
	_map_center = pos + Vector2.UP.rotated(-_heading) * (16.0 / _map_zoom)
	draw_circle(Vector2.ZERO, RADIUS + 4.0, SHADE, true, -1.0, true)
	draw_circle(Vector2.ZERO, RADIUS, Color("192940de"), true, -1.0, true)
	_region(Vector2.LEFT.rotated(_heading), (_map_center.x + 502) * _map_zoom, false)
	_region(Vector2.UP.rotated(_heading), (_map_center.y + 498) * _map_zoom, true)
	var streets = _project_lines(_streets, 2)
	if not streets.is_empty():
		draw_multiline(streets, Color("0d1b2c"), 10.0, true)
		draw_multiline(streets, Color("718498"), 6.8, true)
	var path = _project_lines(route, 1)
	if not path.is_empty():
		draw_multiline(path, Color("093a4e"), 9.0, true)
		draw_multiline(path, ICE, 4.5, true)
	for t in _state.get("traffic", _empty):
		var p = _project(t)
		if p.length_squared() < 91.0 * 91.0:
			draw_circle(p, 2.2, INK)
			draw_circle(p, 1.5, MUTED)
	var player = _project(pos)
	var nearby: Array[Vector2] = []
	for t in _state.get("rivals", _empty):
		var p = _marker(_project(t), player, nearby)
		_diamond(p, 6.0, INK)
		_diamond(p, 4.5, GOLD)
	for t in _state.get("cops", _empty):
		var p = _marker(_project(t), player, nearby)
		draw_circle(p, 5.6, INK, true, -1.0, true)
		draw_circle(p, 4.4, Color("4a91ff"), true, -1.0, true)
		draw_arc(p, 2.5, -PI * 0.5, PI * 0.5, 10, RED, 4.0, true)
	# Finish the rim after drawing the clipped road strokes.
	draw_arc(Vector2.ZERO, RADIUS + 1.0, 0, TAU, 100, INK, 4.0, true)
	draw_arc(Vector2.ZERO, RADIUS + 1.5, 0, TAU, 100, Color(WHITE, 0.63), 1.4, true)
	var north = Vector2.UP.rotated(_heading)
	for i in range(1, 12):
		var v = north.rotated(i * TAU / 12.0)
		draw_line(v * (RADIUS - (6 if i % 3 == 0 else 3)), v * RADIUS, Color(WHITE, 0.68), 1.6, true)
	var n = north * (RADIUS + 1.0)
	draw_circle(n, 9.5, INK, true, -1.0, true)
	_text("N", n.x - 8, n.y + 4.5, 12, WHITE, false, 16, HORIZONTAL_ALIGNMENT_CENTER)
	if target.is_finite():
		var pin = _project(target)
		if pin.length() > RADIUS - 9.0:
			# If the checkpoint is off-screen, mark where its road exits the map.
			for i in range(1, path.size(), 2):
				if path[i].length_squared() >= (RADIUS - 1.0) * (RADIUS - 1.0):
					pin = path[i]
					break
			pin = pin.limit_length(RADIUS - 9.0)
		_diamond(pin, 9.0, INK)
		_diamond(pin, 7.5, ICE)
		_diamond(pin, 3.2, INK)
	_pointer(player, 1.29, INK)
	_pointer(player, 1.08, WHITE)
	_pointer(player, 0.76, RED)
	var district = str(_state.get("district", "Port Azure")).to_upper()
	var px = 17 if _italic.get_string_size(district, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= 240 else 14
	_text(district, -127, RADIUS + 31, px, WHITE, true, 254, HORIZONTAL_ALIGNMENT_CENTER)


# Keep a nearby car's bearing while moving its icon clear of the player's
# arrow. Stagger cars on the same bearing, as on the starting grid.
func _marker(point: Vector2, player: Vector2, nearby: Array[Vector2]) -> Vector2:
	var offset = point - player
	if offset.length_squared() > 40 * 40:
		return point.limit_length(RADIUS - 6.0)
	var ray = offset.normalized() if not offset.is_zero_approx() else Vector2.DOWN
	var p = player + ray * maxf(20.0, offset.length())
	for other in nearby:
		if p.distance_squared_to(other) < 11 * 11:
			p = player + ray * (player.distance_to(other) + 11.0)
	nearby.append(p)
	return p.limit_length(RADIUS - 6.0)


func _project(p: Vector2) -> Vector2:
	return (p - _map_center).rotated(_heading) * _map_zoom


# Fill the circular segment on the far side of a coastline or mountain base.
func _region(normal: Vector2, boundary: float, mountain: bool) -> void:
	if boundary >= RADIUS - 0.25:
		return
	var fill = Color("1e414b") if mountain else Color("115574")
	var outline = Color("5e858b") if mountain else Color("479bbc")
	if boundary <= -RADIUS + 0.25:
		draw_circle(Vector2.ZERO, RADIUS, fill)
		return
	var half = acos(boundary / RADIUS)
	var points = PackedVector2Array()
	var count = maxi(4, ceili(half * 23.0))
	for i in count + 1:
		points.append(normal.rotated(half * (2.0 * i / count - 1.0)) * RADIUS)
	draw_colored_polygon(points, fill)
	draw_line(points[0], points[-1], outline, 1.5, true)
	if boundary > 58 or boundary < -78:
		return
	var p = normal * (RADIUS + maxf(boundary, 10)) * 0.5
	if mountain:
		draw_polyline(PackedVector2Array([p + Vector2(-12, 5), p + Vector2(-4, -7),
			p + Vector2(4, 5), p + Vector2(-12, 5)]), outline, 1.5, true)
		draw_polyline(PackedVector2Array([p + Vector2(1, 0), p + Vector2(6, -5),
			p + Vector2(12, 5), p + Vector2(4, 5)]), outline, 1.5, true)
	else:
		for y in [-3.0, 3.0]:
			draw_polyline(PackedVector2Array([p + Vector2(-11, y), p + Vector2(-6, y - 2),
				p + Vector2(0, y), p + Vector2(6, y - 2), p + Vector2(11, y)]), outline, 1.6, true)


# Clip each centerline analytically to the rotating circular radar. The road
# mesh and the active route each become a single batched set of line pairs.
func _project_lines(source: PackedVector2Array, stride: int) -> PackedVector2Array:
	var out = PackedVector2Array()
	const RR = RADIUS * RADIUS
	for i in range(1, source.size(), stride):
		var a = _project(source[i - 1])
		var b = _project(source[i])
		if minf(a.x, b.x) > RADIUS or maxf(a.x, b.x) < -RADIUS or minf(a.y, b.y) > RADIUS or maxf(a.y, b.y) < -RADIUS:
			continue
		var delta = b - a
		var length_sq = delta.length_squared()
		if length_sq < 0.0001:
			continue
		if a.length_squared() > RR or b.length_squared() > RR:
			var near = -a.dot(delta) / length_sq
			var chord_sq = RR - (a + near * delta).length_squared()
			if chord_sq <= 0.0:
				continue
			var half = sqrt(chord_sq / length_sq)
			var lo = maxf(0.0, near - half)
			var hi = minf(1.0, near + half)
			if hi <= lo:
				continue
			b = a + hi * delta
			a += lo * delta
		out.append(a)
		out.append(b)
	return out


func _diamond(p: Vector2, r: float, tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2.UP * r, p + Vector2.RIGHT * r,
		p + Vector2.DOWN * r, p + Vector2.LEFT * r]), tint)


func _pointer(p: Vector2, k: float, tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -14) * k, p + Vector2(9.5, 10) * k,
		p + Vector2(0, 6) * k, p + Vector2(-9.5, 10) * k]), tint)


func _make_segments() -> void:
	_segments.clear()
	var h = PackedVector2Array([Vector2(4, 4.5), Vector2(8, 0), Vector2(38, 0),
		Vector2(42, 4.5), Vector2(37, 9), Vector2(9, 9)])
	var v = PackedVector2Array([Vector2(3.2, 5.5), Vector2(9, 11), Vector2(9, 33),
		Vector2(4, 39), Vector2(0, 35), Vector2(0, 9)])
	for index in 7:
		var points = PackedVector2Array()
		for p: Vector2 in (h if index in [0, 3, 6] else v):
			if index in [1, 2]:
				p.x = 46.0 - p.x
			if index in [2, 3, 4]:
				p.y = 80.0 - p.y
			if index == 6:
				p.y += 35.5
			p.x += (80.0 - p.y) * 0.18
			points.append(p)
		_segments.append(points)


func _digit(value: int, tint: Color, ghost: bool = true) -> void:
	var mask = int(MASKS[value]) if value >= 0 else 0
	for i in 7:
		if mask & (1 << i):
			draw_colored_polygon(_segments[i], tint)
		elif ghost:
			draw_colored_polygon(_segments[i], Color(WHITE, 0.105))


func _instruments() -> void:
	var anchor = _view - Vector2(MARGIN + 264, 205)
	_origin(anchor)
	var rpm = clampf(float(_state.get("rpm", 0.0)), 0.0, 9000.0)
	var boosting = bool(_state.get("boosting", false))
	var drift = clampf(float(_state.get("drift", 0.0)), 0.0, 1.0)
	if drift > 0.08:
		_text("DRIFT", 162, -6, 15, GOLD, true)
		_bar(216, -16, 45, 8, 3, Color(WHITE, 0.28))
		_bar(216, -16, 45 * drift, 8, 3, GOLD)
	# Swept, 36-segment tachometer. Each numbered interval is 1,000 rpm.
	for i in 36:
		var x = 1.0 + 7.18 * i
		var rise = maxf(0.0, 1.0 - i / 14.0)
		var y = 23.0 + 20.0 * rise * rise
		var color = RED if i >= 28 else (ICE if boosting else WHITE)
		if rpm < (i + 0.5) * 250.0:
			color.a = 0.42 if i >= 28 else 0.23
		_bar(x, y, 5.35, 13, 4.4, color)
		if i % 4 == 3:
			_text(str((i + 1) / 4), x - 2, y - 5, 13, RED if i >= 28 else MUTED, true)
	var gear = int(_state.get("gear", 0))
	var gear_text = "R" if gear < 0 else ("N" if gear == 0 else str(gear))
	_bar(203, 49, 51, 47, 9, ICE if boosting else RED)
	_text(gear_text, 205, 86, 38, INK if boosting else WHITE, true, 54, HORIZONTAL_ALIGNMENT_CENTER)
	_text("MPH" if _state.get("mph", false) else "KM/H", 195, 123, 18, WHITE, true, 61, HORIZONTAL_ALIGNMENT_CENTER)
	var kmh = clampi(roundi(float(_state.get("speed", 0.0)) * (0.621371 if _state.get("mph", false) else 1.0)), 0, 999)
	for i in 3:
		var divisor = [100, 10, 1][i]
		var digit = int(kmh / divisor) % 10 if i == 2 or kmh >= divisor else -1
		_origin(anchor + Vector2(9 + 61 * i, 50))
		_digit(digit, WHITE)
	_origin(anchor)
	var nitro = clampf(float(_state.get("nitro", 0.0)), 0.0, 1.0)
	var damage = clampf(float(_state.get("damage", 0.0)), 0.0, 1.0)
	_meter("NITRO", 155, nitro, ICE, boosting)
	_meter("DMG", 181, damage, RED if damage >= 0.50 else GOLD, false)


func _meter(label: String, y: float, fraction: float, tint: Color, highlight: bool) -> void:
	_text(label, 0, y, 14, tint if fraction > 0.0 or label == "NITRO" else MUTED, true)
	for i in 10:
		var x = 56.0 + i * 16.0
		var amount = clampf(fraction * 10 - i, 0.0, 1.0)
		_bar(x, y - 10, 13.5, 10, 3.5, Color(WHITE, 0.23))
		_bar(x, y - 10, 13.5 * amount, 10, 3.5, tint)
		if highlight and amount > 0.0:
			_bar(x + 2.6, y - 10, 13.5 * amount, 2.5, 0.9, WHITE)
	_text("%d%%" % roundi(fraction * 100.0), 218, y, 14, WHITE, true, 46, HORIZONTAL_ALIGNMENT_RIGHT)


func _announcement() -> void:
	var countdown = float(_state.get("countdown", 0.0))
	var mid = _view.x * 0.5
	_origin(Vector2.ZERO)
	if countdown > 0.0:
		var pulse = 1.0 - (ceilf(countdown) - countdown)
		var k = 1.30 + pulse * pulse * 0.32
		var c = Vector2(mid, _view.y * 0.34)
		_bar(c.x - 129, c.y - 3, 54, 6, 3, RED)
		_bar(c.x + 72, c.y - 3, 54, 6, 3, RED)
		var number = clampi(ceili(countdown), 1, 3)
		var start = c - Vector2(48 if number == 1 else 30, 40) * k
		_origin(start + Vector2(1, 5), k)
		_digit(number, SHADE, false)
		_origin(start, k)
		_digit(number, WHITE, false)
		return
	var message: String = _state.get("message", "")
	if not message.is_empty():
		var px = 23 if _italic.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x < 445 else 17
		var w = minf(460, _italic.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 44)
		var y = _view.y * 0.19
		_bar(mid - w * 0.5 - 5, y - 28, w, 39, 10, SHADE)
		_bar(mid - w * 0.5 - 5, y - 28, 5, 39, 10, RED)
		_text(message, mid - w * 0.5 + 9, y, px, WHITE, true, w - 18, HORIZONTAL_ALIGNMENT_CENTER)
