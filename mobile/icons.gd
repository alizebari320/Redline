extends RefCounted
## Button symbols drawn with lines and shapes, in a circle of the given radius.


static func draw(on: CanvasItem, name: String, at: Vector2, r: float, tint: Color) -> void:
	on.draw_set_transform(at, 0.0, Vector2.ONE * r)
	var w := 0.13
	match name:
		"steer_left": _chevrons(on, -1.0, tint)
		"steer_right": _chevrons(on, 1.0, tint)
		"gas": _pedal(on, Rect2(-0.32, -0.75, 0.64, 1.3), 5, tint)
		"brake": _pedal(on, Rect2(-0.62, -0.5, 1.24, 0.8), 3, tint)
		"clutch": _pedal(on, Rect2(-0.45, -0.6, 0.9, 0.95), 3, tint)
		"handbrake": # a car leaving two curved marks
			on.draw_set_transform(at + Vector2(0.2, -0.22) * r, 0.65, Vector2.ONE * r)
			_box(on, Rect2(-0.26, -0.5, 0.52, 0.95), tint)
			on.draw_rect(Rect2(-0.17, -0.24, 0.34, 0.17), Color(0.03, 0.05, 0.1, tint.a))
			on.draw_set_transform(at, 0.0, Vector2.ONE * r)
			on.draw_arc(Vector2(0.55, 0.95), 1.15, PI * 1.02, PI * 1.24, 12, tint, w, true)
			on.draw_arc(Vector2(0.55, 0.95), 0.72, PI * 1.0, PI * 1.3, 12, tint, w, true)
		"nitro":
			on.draw_colored_polygon(PackedVector2Array([Vector2(0.18, -0.85), Vector2(-0.5, 0.12), Vector2(-0.06, 0.12), Vector2(-0.2, 0.85), Vector2(0.5, -0.18), Vector2(0.05, -0.18)]), tint)
		"camera", "photo":
			_frame(on, Rect2(-0.72, -0.4, 1.44, 0.95), tint, w)
			on.draw_rect(Rect2(-0.28, -0.62, 0.56, 0.22), tint)
			on.draw_arc(Vector2(0, 0.08), 0.26, 0, TAU, 20, tint, w, true)
			if name == "photo":
				on.draw_circle(Vector2(0, 0.08), 0.12, tint)
		"cockpit": # a steering wheel
			on.draw_arc(Vector2.ZERO, 0.62, 0, TAU, 32, tint, w * 1.3, true)
			on.draw_circle(Vector2.ZERO, 0.17, tint)
			on.draw_line(Vector2(-0.56, -0.04), Vector2(0.56, -0.04), tint, w * 1.2)
			on.draw_line(Vector2(0, 0.1), Vector2(0, 0.56), tint, w * 1.2)
		"look_back":
			on.draw_arc(Vector2(0, -0.05), 0.5, PI, TAU, 16, tint, w * 1.2, true)
			on.draw_line(Vector2(0.5, -0.07), Vector2(0.5, 0.55), tint, w * 1.2)
			_arrow(on, Vector2(-0.5, 0.62), Vector2.DOWN, 0.36, tint)
			on.draw_line(Vector2(-0.5, -0.07), Vector2(-0.5, 0.3), tint, w * 1.2)
		"pause":
			on.draw_rect(Rect2(-0.42, -0.55, 0.28, 1.1), tint)
			on.draw_rect(Rect2(0.14, -0.55, 0.28, 1.1), tint)
		"reset":
			on.draw_arc(Vector2.ZERO, 0.56, -PI * 0.35, PI * 1.25, 28, tint, w * 1.2, true)
			_arrow(on, Vector2(-0.02, -0.72), Vector2(-0.9, -0.35), 0.36, tint)
		"repair": # open-ended wrench
			on.draw_line(Vector2(-0.39, 0.39), Vector2(0.15, -0.15), tint, 0.26, true)
			on.draw_arc(Vector2(0.34, -0.34), 0.31, 0.0, PI * 1.5, 24, tint, 0.21, true)
			on.draw_arc(Vector2(-0.49, 0.49), 0.17, 0.0, TAU, 16, tint, w, true)
		"interact": # a finger pressing
			on.draw_arc(Vector2(0, -0.2), 0.42, PI * 0.85, PI * 2.15, 18, tint, w, true)
			_box(on, Rect2(-0.12, -0.3, 0.24, 1.0), tint)
			on.draw_line(Vector2(-0.45, 0.3), Vector2(-0.1, 0.62), tint, w * 1.4)
			on.draw_line(Vector2(0.1, 0.62), Vector2(0.45, 0.2), tint, w * 1.4)
		"more":
			for i in 3:
				on.draw_circle(Vector2(-0.45 + i * 0.45, 0), 0.14, tint)
		"horn":
			on.draw_colored_polygon(PackedVector2Array([Vector2(-0.7, -0.18), Vector2(-0.35, -0.18), Vector2(0.15, -0.55), Vector2(0.15, 0.55), Vector2(-0.35, 0.18), Vector2(-0.7, 0.18)]), tint)
			on.draw_arc(Vector2(0.1, 0), 0.4, -0.7, 0.7, 10, tint, w * 0.8, true)
			on.draw_arc(Vector2(0.1, 0), 0.66, -0.7, 0.7, 12, tint, w * 0.8, true)
		"shift_up", "shift_down":
			var way := -1.0 if name == "shift_up" else 1.0
			for y: float in [-0.28, 0.28]:
				on.draw_polyline(PackedVector2Array([Vector2(-0.5, y - 0.22 * way), Vector2(0, y + 0.22 * way), Vector2(0.5, y - 0.22 * way)]), tint, w * 1.6, true)
		"lights", "high_beam":
			on.draw_colored_polygon(_half_disc(Vector2(0.05, 0), 0.5), tint)
			for i in 4:
				var y := -0.42 + i * 0.28
				on.draw_line(Vector2(-0.14, y), Vector2(-0.8, y + (0.0 if name == "high_beam" else 0.2)), tint, w * 0.8)
		"signal_left": _arrow(on, Vector2(-0.75, 0), Vector2.LEFT, 0.7, tint, true)
		"signal_right": _arrow(on, Vector2(0.75, 0), Vector2.RIGHT, 0.7, tint, true)
		"hazards":
			for size: float in [0.85, 0.42]:
				var points := PackedVector2Array()
				for i in 4:
					points.append(Vector2.UP.rotated(TAU * i / 3.0) * size + Vector2(0, 0.14))
				on.draw_polyline(points, tint, w, true)
		"wipers":
			on.draw_arc(Vector2(0, 0.6), 1.05, PI * 1.2, PI * 1.8, 20, tint, w * 0.8, true)
			on.draw_arc(Vector2(0, 0.6), 0.35, PI * 1.2, PI * 1.8, 12, tint, w * 0.8, true)
			on.draw_line(Vector2(0.05, 0.6), Vector2(0.42, -0.28), tint, w * 1.3)
			on.draw_circle(Vector2(0.05, 0.6), 0.11, tint)
		"radio":
			on.draw_line(Vector2(-0.18, 0.45), Vector2(-0.18, -0.6), tint, w)
			on.draw_line(Vector2(0.5, 0.3), Vector2(0.5, -0.75), tint, w)
			on.draw_line(Vector2(-0.18, -0.55), Vector2(0.5, -0.7), tint, w * 2.0)
			on.draw_circle(Vector2(-0.36, 0.48), 0.2, tint)
			on.draw_circle(Vector2(0.32, 0.33), 0.2, tint)
		"hud":
			on.draw_arc(Vector2(0, 0.2), 0.62, PI * 0.95, PI * 2.05, 24, tint, w, true)
			on.draw_line(Vector2(0, 0.2), Vector2(0.32, -0.2), tint, w)
			on.draw_circle(Vector2(0, 0.2), 0.12, tint)
		"chat":
			_frame(on, Rect2(-0.68, -0.55, 1.36, 0.85), tint, w)
			on.draw_colored_polygon(PackedVector2Array([Vector2(-0.35, 0.3), Vector2(0.05, 0.3), Vector2(-0.35, 0.68)]), tint)
	on.draw_set_transform(Vector2.ZERO)


static func _chevrons(on: CanvasItem, way: float, tint: Color) -> void:
	on.draw_polyline(PackedVector2Array([Vector2(0.12 * way, -0.62), Vector2(0.6 * way, 0), Vector2(0.12 * way, 0.62)]), tint, 0.22, true)
	on.draw_polyline(PackedVector2Array([Vector2(-0.45 * way, -0.45), Vector2(-0.1 * way, 0), Vector2(-0.45 * way, 0.45)]), Color(tint, tint.a * 0.6), 0.16, true)


static func _pedal(on: CanvasItem, area: Rect2, ribs: int, tint: Color) -> void:
	_frame(on, area, tint, 0.12)
	for i in ribs:
		var y := area.position.y + area.size.y * (i + 1) / (ribs + 1)
		on.draw_line(Vector2(area.position.x + 0.16, y), Vector2(area.end.x - 0.16, y), tint, 0.09)


static func _corners(area: Rect2, cut: float) -> PackedVector2Array:
	var a := area.position
	var b := area.end
	return PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), Vector2(a.x, a.y + cut)])


static func _frame(on: CanvasItem, area: Rect2, tint: Color, width: float) -> void:
	var points := _corners(area, 0.12)
	points.append(points[0])
	on.draw_polyline(points, tint, width, true)


static func _box(on: CanvasItem, area: Rect2, tint: Color) -> void:
	on.draw_colored_polygon(_corners(area, minf(area.size.x, area.size.y) * 0.28), tint)


static func _arrow(on: CanvasItem, tip: Vector2, way: Vector2, size: float, tint: Color, shaft: bool = false) -> void:
	way = way.normalized()
	var side := way.orthogonal() * size * 0.75
	var base := tip - way * size
	on.draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), tint)
	if shaft:
		on.draw_line(base, base - way * size * 1.1, tint, size * 0.6)


static func _half_disc(at: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 13:
		out.append(at + Vector2.from_angle(-PI * 0.5 + PI * i / 12.0) * r * Vector2(1.2, 1.0))
	return out
