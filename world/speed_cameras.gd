extends Node3D
## Fixed speed cameras. Each keeps the best speed ever measured there; too much of
## it also flashes and is reported to the police.

const Props = preload("res://world/roadside_props.gd")
## title, a point near the road; snapped to the closest one. On open ground only.
const LIST := {
	"parkway": ["Parkway East", Vector2(815, 640)],
	"ring_north": ["Coast Ring North", Vector2(-448, -1431)],
	"market": ["Market Street", Vector2(90, 760)],
	"airport": ["Airport Boulevard", Vector2(300, 1580)],
	"northgate": ["Northgate Road", Vector2(1010, -320)],
	"downtown": ["Crown Street", Vector2(0, 80)],
	"harbor": ["Marina Street", Vector2(-480, -80)],
	"quay": ["South Quay", Vector2(240, 480)],
	"ridge": ["Azure Ridge", Vector2(420, -700)],
	"meadow": ["Meadow Road", Vector2(1885, 587)],
}
const REST := 2.5 # seconds before the same camera looks again

var game
var spots := {} # id: {title, pos, way, segment, half, height, limit}
var last := "" # the camera that measured the most recent pass
var flashes := 0

var _before := Vector2.INF
var _rest := 0.0
var _flash := 0.0
var _lamp := OmniLight3D.new()


func setup(owner) -> void:
	game = owner
	var roads = game.roads
	for id: String in LIST:
		var at: Vector2 = roads.closest(LIST[id][1])
		var segment: int = roads.segment_at(at)
		var way: Vector2 = roads.direction_of(segment)
		var half: float = roads.half_width(segment)
		var stand := at + Vector2(-way.y, way.x) * (half + 1.3)
		var height: float = roads.height_on(at, segment)
		spots[id] = {"title": LIST[id][0], "pos": at, "way": way, "segment": segment, "half": half, "height": height,
			"limit": roads.speed_limit(segment), "stand": Vector3(stand.x, height, stand.y)}
		var node := Props.node("camera")
		node.position = spots[id].stand
		# It photographs cars that have just passed on its own side.
		node.rotation.y = atan2(way.x, way.y)
		add_child(node)
	_lamp.light_color = Color("e8f1ff")
	_lamp.omni_range = 26.0
	_lamp.visible = false
	add_child(_lamp)


func clear() -> void:
	_before = Vector2.INF
	_rest = 0.0
	_flash = 0.0
	_lamp.visible = false


## Above this the picture is taken: the limit plus a tenth and 3 km/h.
static func threshold(limit: float) -> float:
	return limit * 1.1 + 3.0


func step(dt: float) -> void:
	var p: Vector2 = game.player.pos
	var from := _before
	_before = p
	_rest = maxf(0.0, _rest - dt)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt)
		_lamp.light_energy = 60.0 * pow(_flash / 0.28, 2.0)
		_lamp.visible = _flash > 0.0
	if not from.is_finite() or from.distance_squared_to(p) > 15.0 * 15.0:
		return # just started or towed away
	for id: String in spots:
		var spot: Dictionary = spots[id]
		if spot.pos.distance_squared_to(p) > 40.0 * 40.0:
			continue
		var arm: Vector2 = p - spot.pos
		if (from - spot.pos).dot(spot.way) * arm.dot(spot.way) > 0.0 or from == p:
			continue
		if absf(arm.cross(spot.way)) > spot.half + 0.5 or absf(game.player.position.y - spot.height) > 4.0:
			continue
		if _rest <= 0.0 or last != id:
			_measure(id, game.player.speed)


func _measure(id: String, kph: float) -> void:
	last = id
	_rest = REST
	var spot: Dictionary = spots[id]
	var record: Dictionary = game.profile.record("cameras")
	var best := int(record.get(id, 0))
	if roundi(kph) > best:
		record[id] = roundi(kph)
	if kph <= threshold(spot.limit):
		return
	flashes += 1
	_flash = 0.28
	_lamp.position = spot.stand + Vector3.UP * 3.6
	game.traffic.police.flashed(kph, spot.limit)
	var text := "%s   /   %s in a %d zone" % [spot.title, spoken(kph), roundi(shown(spot.limit) / 5.0) * 5]
	if best > 0 and roundi(kph) > best:
		text += "   /   Your fastest here"
	game.toast(text, 2.6)


func shown(kph: float) -> float:
	return kph / 1.609 if game.profile.settings.units == 1 else kph


func spoken(kph: float) -> String:
	return "%d %s" % [roundi(shown(kph)), "mph" if game.profile.settings.units == 1 else "km/h"]


## For the map: where they stand and the best speed so far.
func places() -> Array:
	var list := []
	var record: Dictionary = game.profile.record("cameras")
	for id: String in spots:
		var best := int(record.get(id, 0))
		list.append({"title": "Speed camera" + ("  /  " + spoken(best) if best > 0 else ""), "kind": "camera", "road": spots[id].pos, "side": Vector2.ZERO, "id": id})
	return list
