extends RefCounted
## Where the driving buttons go. Pure functions in canvas units (720 to the height of
## a phone): the same numbers fit any screen, because everything hangs on an edge.

const GAP := 10.0
const EDGE := 14.0
const THUMB := 9.0 # smallest target in millimetres
const PEDAL_MM := 17.0 # a thumb needs no more than this, even on a tablet
const SIZES := [0.8, 0.9, 1.0, 1.15, 1.3]
const STEER := ["steer_left", "steer_right"]
const PEDALS := ["gas", "brake", "handbrake", "nitro"]
const GEARS := ["shift_up", "shift_down"]
const TOP := ["pause", "camera", "repair", "reset", "cockpit", "more"]
## Buttons added later. They look for room beside a layout somebody made before.
const LATE := ["cockpit"]


## Canvas units in one millimetre, or 0 where the screen does not tell.
static func per_mm(extent: Vector2) -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var dpi := DisplayServer.screen_get_dpi()
	var height := DisplayServer.window_get_size().y
	return dpi / 25.4 * extent.y / height if dpi > 60 and height > 0 else 0.0


static func least(mm: float) -> float:
	return clampf(mm * THUMB, 56.0, 112.0) if mm > 0.0 else 84.0


## Tablets show the same buttons at about the same size as phones do.
static func factor(mm: float) -> float:
	return clampf(mm * PEDAL_MM / 132.0, 0.6, 1.0) if mm > 0.0 else 1.0


## The buttons for the current settings, most important first.
static func keys(tilt: bool, gearbox: int) -> Array[String]:
	var out: Array[String] = []
	if not tilt:
		out.append_array(STEER)
	out.append_array(PEDALS)
	out.append_array(TOP)
	out.append_array(["look_back", "horn", "interact"])
	if gearbox > 0:
		out.append_array(GEARS)
	if gearbox == 2:
		out.append("clutch")
	return out


## Every button's touch area. Custom entries move or resize single buttons.
static func arrange(names: Array[String], safe: Rect2, scale: float, smallest: float, custom: Dictionary = {}, mirrored := false) -> Dictionary:
	var out := {}
	for attempt in 14:
		out = _defaults(names, safe, scale, smallest)
		if mirrored: _mirror(out, safe)
		if _fits(out, safe):
			break
		scale *= 0.93
		smallest *= 0.95
	var changed := names.filter(func(key: String) -> bool: return custom.get(key) is Dictionary and not custom[key].is_empty())
	if changed.is_empty():
		return out
	var placed := {}
	for key in names:
		if key not in changed and key not in LATE:
			placed[key] = out[key]
	for key: String in changed:
		var entry: Dictionary = custom[key]
		var was: Rect2 = out[key]
		var size := (was.size * clampf(_number(entry, "size", 1.0), 0.6, 1.8)).max(Vector2.ONE * smallest)
		var rect := Rect2(unpin(entry, safe) if entry.has("x") else was.get_center(), Vector2.ZERO)
		rect = _free(Rect2(rect.position - size * 0.5, size), safe, placed)
		if not _clear(rect, placed):
			rect = _free(Rect2(rect.get_center() - Vector2.ONE * smallest * 0.5, Vector2.ONE * smallest), safe, placed)
		placed[key] = rect
	for key: String in LATE:
		if key in names and not placed.has(key):
			placed[key] = out[key] if _clear(out[key], placed) else _free(out[key], safe, placed)
	return placed


## Steering under the right thumb and the pedals under the left one.
static func _mirror(rects: Dictionary, safe: Rect2) -> void:
	for key: String in rects:
		if key not in TOP: rects[key].position.x = safe.position.x + safe.end.x - rects[key].end.x
	if rects.has("steer_left"):
		var left: Rect2 = rects.steer_left
		rects.steer_left = rects.steer_right
		rects.steer_right = left


## A position as an offset from the nearest edges, or from the middle.
static func pin(at: Vector2, safe: Rect2) -> Dictionary:
	var part := (at - safe.position) / safe.size
	var side := Vector2(0.0 if part.x < 0.38 else (1.0 if part.x > 0.62 else 0.5), 0.0 if part.y < 0.38 else (1.0 if part.y > 0.62 else 0.5))
	var from := safe.position + safe.size * side
	return {"h": side.x, "v": side.y, "x": at.x - from.x, "y": at.y - from.y}


static func unpin(entry: Dictionary, safe: Rect2) -> Vector2:
	var side := Vector2(clampf(_number(entry, "h", 0.5), 0.0, 1.0), clampf(_number(entry, "v", 0.5), 0.0, 1.0))
	return safe.position + safe.size * side + Vector2(_number(entry, "x", 0.0), _number(entry, "y", 0.0))


## Rows of extra buttons beside the "more" button, where they cover the least.
static func popup(count: int, from: Rect2, safe: Rect2, cell: float, others: Array) -> Array[Rect2]:
	var best: Array[Rect2] = []
	var cost := INF
	for columns: int in [5, 4, 3]:
		var rows := ceili(float(count) / columns)
		var size := Vector2(columns, rows) * (cell + GAP) - Vector2.ONE * GAP
		var corners := [Vector2(from.end.x - size.x, from.end.y + GAP), Vector2(from.position.x, from.end.y + GAP),
			Vector2(from.end.x - size.x, from.position.y - GAP - size.y), Vector2(from.position.x, from.position.y - GAP - size.y),
			Vector2(from.position.x - GAP - size.x, from.position.y), Vector2(from.end.x + GAP, from.position.y)]
		for corner: Vector2 in corners:
			var area := _inside(Rect2(corner, size), safe)
			var covered := area.intersection(from).get_area() * 100.0
			for other: Rect2 in others:
				covered += area.intersection(other).get_area()
			if covered < cost - 1.0:
				cost = covered
				best.clear()
				for i in count:
					best.append(Rect2(area.position + Vector2(i % columns, i / columns) * (cell + GAP), Vector2.ONE * cell))
	return best


static func _number(entry: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = entry.get(key)
	return float(value) if (value is float or value is int) and is_finite(value) else fallback


static func _defaults(names: Array[String], safe: Rect2, scale: float, smallest: float) -> Dictionary:
	var out := {}
	var big := maxf(132.0 * scale, smallest)
	var middle := maxf(108.0 * scale, smallest)
	var small := maxf(82.0 * scale, smallest)
	var area := safe.grow(-EDGE)
	var x := area.position.x
	var y := area.end.y
	# Left thumb: steering, with look back and horn above it.
	if "steer_left" in names:
		out.steer_left = Rect2(x, y - big, big, big)
		out.steer_right = Rect2(x + big + GAP, y - big, big, big)
		y -= big + GAP
	out.look_back = Rect2(x, y - small, small, small)
	out.horn = Rect2(x + small + GAP, y - small, small, small)
	if "clutch" in names:
		x += (big if "steer_left" in names else small) * 2.0 + GAP * 2.0
		out.clutch = Rect2(x, area.end.y - big, small, big)
	# Right thumb: pedals, with nitro and drift above them.
	x = area.end.x
	y = area.end.y
	var tall := big * 1.18
	out.gas = Rect2(x - big, y - tall, big, tall)
	out.brake = Rect2(x - big * 2.0 - GAP, y - tall, big, tall)
	out.nitro = Rect2(x - (big + middle) * 0.5, y - tall - GAP - middle, middle, middle)
	out.handbrake = Rect2(out.nitro.position - Vector2(big + GAP, 0.0), out.nitro.size)
	out.interact = Rect2(x - small, out.nitro.position.y - GAP - small, small, small)
	if "shift_up" in names:
		x = out.brake.position.x - GAP - small
		out.shift_down = Rect2(x, y - small, small, small)
		out.shift_up = Rect2(x, y - small * 2.0 - GAP, small, small)
	for i in TOP.size():
		out[TOP[i]] = Rect2(area.end.x - small * (i + 1) - GAP * i, area.position.y, small, small)
	for key: String in out.keys():
		if key not in names:
			out.erase(key)
	return out


static func _fits(rects: Dictionary, safe: Rect2) -> bool:
	var list := rects.values()
	for i in list.size():
		if not safe.encloses(list[i]):
			return false
		for j in i:
			if list[i].intersects(list[j]):
				return false
	return true


static func _clear(rect: Rect2, placed: Dictionary) -> bool:
	return placed.values().all(func(other: Rect2) -> bool: return not rect.intersects(other))


static func _inside(rect: Rect2, safe: Rect2) -> Rect2:
	rect.position = rect.position.min(safe.end - rect.size).max(safe.position)
	return rect


## The nearest free place on the screen.
static func _free(rect: Rect2, safe: Rect2, placed: Dictionary) -> Rect2:
	rect = _inside(rect, safe)
	if _clear(rect, placed):
		return rect
	for ring in range(1, 110):
		for step in 32:
			var next := Rect2(rect.position + Vector2.from_angle(TAU * step / 32.0) * ring * 8.0, rect.size)
			if safe.encloses(next) and _clear(next, placed):
				return next
	return rect
