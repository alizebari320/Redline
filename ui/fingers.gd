extends RefCounted
## Two-finger gestures. Feed it every event; the first finger also arrives as mouse
## events, so ignore the mouse while "busy" is true.

## True from the second finger down until every finger is lifted.
var busy := false
## Change of the distance between the fingers, 1.0 when it stays the same.
var pinch := 1.0
## Movement and place of the point between the fingers, in event pixels.
var slide := Vector2.ZERO
var center := Vector2.ZERO

var _down := {}


## Returns true when "pinch" and "slide" hold a new movement.
func feed(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed:
			_down[event.index] = event.position
		else:
			_down.erase(event.index)
		if _down.size() > 1:
			busy = true
		return false
	if not event is InputEventScreenDrag or not _down.has(event.index):
		return false
	if _down.size() != 2:
		_down[event.index] = event.position
		return false
	var before := _measure()
	_down[event.index] = event.position
	var after := _measure()
	pinch = clampf(after.z / maxf(before.z, 1.0), 0.5, 2.0)
	center = Vector2(after.x, after.y)
	slide = center - Vector2(before.x, before.y)
	return true


## The mouse button that belongs to the first finger is released before its touch
## event arrives, so a gesture ends with the next press.
func pressed() -> void:
	if _down.is_empty():
		busy = false


func _measure() -> Vector3:
	var points: Array = _down.values()
	var middle: Vector2 = (points[0] + points[1]) * 0.5
	return Vector3(middle.x, middle.y, points[0].distance_to(points[1]))
