extends RefCounted
## Street map drawing shared by the map page and the event previews.

const Routes = preload("res://missions/routes.gd")

## Streets used by the modes in events.gd, for their previews.
const CLASSIC := {
	"race": [Vector2(-480, 265), Vector2(-480, -320), Vector2(0, -320), Vector2.ZERO, Vector2(320, 0), Vector2(320, 320), Vector2(-415, 320)],
	"drag": [Vector2(400, 160), Vector2(-400, 160)],
	"time": [Vector2(-480, -160), "bridge", Vector2(480, -160)],
	"drift": [Vector2(0, 108), Vector2.ZERO, Vector2(160, 0), Vector2(160, 160), Vector2(0, 160), Vector2(0, 108)],
}

static var _courses := {}
static var _streets := PackedVector2Array()


## Street segments as point pairs: the original grid plus any roads added to map_lines.
static func streets(roads) -> PackedVector2Array:
	if _streets.is_empty():
		for edge: Vector2i in roads.edges:
			_streets.append(roads.nodes[edge.x])
			_streets.append(roads.nodes[edge.y])
		var lines: Variant = roads.get("map_lines")
		if lines is Array:
			for line: Variant in lines:
				var points: PackedVector2Array = line.points if line is Dictionary else line
				for i in range(1, points.size()):
					_streets.append(points[i - 1])
					_streets.append(points[i])
	return _streets


## Segments near a point, for the minimap.
static func near(roads, p: Vector2, radius: float) -> PackedVector2Array:
	return roads.map_near(p, radius) if roads.has_method("map_near") else streets(roads)


## Places to stop, whether listed as positions or as {title, kind, road, side}.
static func spot(place: Variant) -> Vector2:
	return place.road + place.side * place.get("kerb", 14.0) if place is Dictionary else place


static func bounds(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2(-100, -100, 200, 200)
	var out := Rect2(points[0], Vector2.ZERO)
	for p in points:
		out = out.expand(p)
	return out


static func course(roads, id: String):
	if not _courses.has(id):
		_courses[id] = load("res://missions/course.gd").through(roads, CLASSIC[id]) if CLASSIC.has(id) else Routes.build(roads, id)
	return _courses[id]


## A course drawn over faint streets, fitted into an area.
static func preview(ui, roads, id: String, area: Rect2) -> void:
	area = ui.upright(area)
	var path = course(roads, id)
	var box := bounds(path.points).grow(70.0)
	var k := minf(area.size.x / box.size.x, area.size.y / box.size.y)
	var origin := area.get_center() - box.get_center() * k
	ui.draw_rect(area, Color("0a1b30"))
	var lines := streets(roads)
	var faint := PackedVector2Array()
	for i in range(1, lines.size(), 2):
		var a := origin + lines[i - 1] * k
		var b := origin + lines[i] * k
		if not Rect2(area).has_point(a) and not Rect2(area).has_point(b):
			continue
		var clipped := clip(a, b, area)
		if clipped.size() == 2:
			faint.append_array(clipped)
	if not faint.is_empty():
		ui.draw_multiline(faint, Color("2c4664"), 3.0)
	var line := PackedVector2Array()
	for p: Vector2 in path.points:
		line.append(origin + p * k)
	ui.draw_polyline(line, Color("06101f"), 8.0, true)
	ui.draw_polyline(line, ui.tone("ice"), 4.0, true)
	var start := line[0]
	ui.draw_circle(start, 6.5, ui.WHITE, true, -1.0, true)
	if not path.loop:
		var end := line[-1]
		ui.draw_rect(Rect2(end - Vector2(6, 6), Vector2(12, 12)), ui.tone("red"))
	ui.mirror(ui.mirrored())


static func clip(a: Vector2, b: Vector2, area: Rect2) -> PackedVector2Array:
	var from := 0.0
	var to := 1.0
	var d := b - a
	for axis in 2:
		if absf(d[axis]) < 0.0001:
			if a[axis] < area.position[axis] or a[axis] > area.end[axis]:
				return PackedVector2Array()
			continue
		var t1 := (area.position[axis] - a[axis]) / d[axis]
		var t2 := (area.end[axis] - a[axis]) / d[axis]
		from = maxf(from, minf(t1, t2))
		to = minf(to, maxf(t1, t2))
	return PackedVector2Array([a + d * from, a + d * to]) if from < to else PackedVector2Array()
