extends Node3D
## Covered bays over the kerb lane. A car that stops inside unseen is out of
## sight of patrols and of the helicopter.

const Models = preload("res://police/models.gd")
const HALF_LENGTH := 7.6
const HALF_WIDTH := 3.6
const LANE := 10.4

var places := PackedVector2Array()
var ways := PackedVector2Array()


func setup(roads, keep_clear: Vector2) -> void:
	# Every ninth street, halfway between two junctions, so one is never far away.
	var count := 0
	for edge: Vector2i in roads.edges:
		var a: Vector2 = roads.nodes[edge.x]
		var b: Vector2 = roads.nodes[edge.y]
		if minf(a.y, b.y) < -480.0 or a.distance_to(b) < 120.0:
			continue
		count += 1
		if count % 9 != 4:
			continue
		var way := a.direction_to(b)
		var p := a.lerp(b, 0.5) + Vector2(-way.y, way.x) * LANE
		if p.distance_squared_to(keep_clear) > 90.0 * 90.0:
			places.append(p)
			ways.append(way)
	if places.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = Models._mesh("carport")
	many.instance_count = places.size()
	for i in places.size():
		var way := ways[i]
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Vector3(places[i].x, 0.0, places[i].y)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = Models.Cars._material(Color.WHITE)
	add_child(node)


func covers(p: Vector2) -> bool:
	for i in places.size():
		var gap := p - places[i]
		if gap.length_squared() < 100.0 and absf(gap.dot(ways[i])) < HALF_LENGTH and absf(gap.cross(ways[i])) < HALF_WIDTH:
			return true
	return false


func nearest(p: Vector2) -> Vector2:
	var best := Vector2.INF
	for place in places:
		if place.distance_squared_to(p) < best.distance_squared_to(p):
			best = place
	return best
