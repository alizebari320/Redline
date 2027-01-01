extends Node3D
## Port Azure streets, the summit road and the wider road network. All
## coordinates are in metres (x, z).
##
## Segment ids: the original city and ridge first, one per entry of "edges", then
## everything in "net" (world/network.gd). Queries take an optional segment the
## caller was on, so a car on a bridge or in a tunnel stays on its own level.

const Batch = preload("res://road_mesh.gd")
const Grid = preload("res://road_grid.gd")
const Ridge = preload("res://road_ridge.gd")
const Surface = preload("res://rendering/surface.gd")
const Network = preload("res://world/network.gd")
const Plan = preload("res://world/plan.gd")
const LIMIT := 480.0
const STEP := 160.0
const HALF_WIDTH := 14.0
const CLEARANCE := 1.1
const BRIDGE_HEIGHT := 42.0
const BRIDGE_END := 150.0
const CELL := 64.0
## Roads further apart than this in height never exchange cars.
const LEVEL := 3.6
const TAR := Color("575e70")
const RUBBER := Color("535a6b")
const GUTTER := Color("414958")
const WHITE := Color("e1e6e5")
const GOLD := Color("ffc355")

var nodes: Array[Vector2] = []
var edges: Array[Vector2i] = []
var mountain := PackedVector2Array()
var heights := PackedFloat32Array()
var lengths := PackedFloat32Array()
var sides := PackedVector3Array()
var bridge_z: float
var net := Network.new()
## Every road outside the original city for maps: {"points", "kind", "deck", "name"}.
## The original streets stay in nodes, edges and mountain.
var map_lines: Array[Dictionary] = []

var _graph := AStar2D.new()
var _bins: Dictionary[Vector2i, PackedInt32Array] = {}
var _mountain_start: int
var _legacy: int # number of original segments; larger ids belong to net
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _stacked: Dictionary[Vector2i, bool] = {}
var _everywhere := AStar2D.new()
var _map_cells: Dictionary[Vector2i, PackedVector2Array] = {}
var _P: PackedVector2Array
var _D: PackedVector2Array
var _L: PackedFloat32Array
var _H: PackedFloat32Array
var _direction := Vector2.UP
var _asphalt: Surface
var _stone: Surface
var _ground: Surface
var _paint: Surface
var _lamps: StandardMaterial3D
var _signals: Array[MeshInstance3D] = []
var _signal_axis := 0
var _signal_off: StandardMaterial3D
var asphalt: Batch
var stone: Batch
var paint: Batch
var lamps: Batch


func setup() -> void:
	if not nodes.is_empty():
		return
	_build_graph()
	_materials()
	_begin_sector()
	Grid.new().build(self)
	Ridge.new().build(self)
	set_night(0.0)


## Streets of the original city: seven run east, listed north to south, and seven run south, west to east.
const ROWS: Array[String] = ["Summit Avenue", "Glass Avenue", "Lantern Avenue", "Central Avenue", "Meridian Avenue", "Tidewater Avenue", "Quayside Avenue"]
const COLUMNS: Array[String] = ["Marina Street", "Copper Street", "Orchard Street", "Crown Street", "Beacon Street", "Station Street", "Signal Street"]


func _build_graph() -> void:
	for row in 7:
		for col in 7:
			nodes.append(Vector2(col * STEP - LIMIT, row * STEP - LIMIT))
	# First 42 edges run east; the next 42 run south, ordered by column.
	for row in 7:
		for col in 6:
			var i := row * 7 + col
			edges.append(Vector2i(i, i + 1))
	for col in 7:
		for row in 6:
			var i := row * 7 + col
			edges.append(Vector2i(i, i + 7))
	_mountain_start = edges.size()
	_mountain_path()
	var previous := 0
	for i in range(1, mountain.size()):
		var current := 6
		if i < mountain.size() - 1:
			current = nodes.size()
			nodes.append(mountain[i])
		edges.append(Vector2i(previous, current))
		previous = current
	_graph.reserve_space(nodes.size() + 2)
	for i in nodes.size():
		_graph.add_point(i, nodes[i])
	for e in edges:
		_graph.connect_points(e.x, e.y)
	_legacy = edges.size()
	_build_network()


func _build_network() -> void:
	net.build()
	_P = net.points
	_D = net.dirs
	_L = net.lens
	_H = net.halves
	# Points of net follow the original junctions in the combined routing graph.
	var base := nodes.size()
	_everywhere.reserve_space(base + _P.size() + 2)
	for i in base:
		_everywhere.add_point(i, nodes[i])
	for e in edges:
		_everywhere.connect_points(e.x, e.y)
	for i in _P.size():
		var weight := 1.0
		match net.links[net.owner[i]].kind:
			Plan.HIGHWAY: weight = 0.72
			Plan.DIRT, Plan.LOT: weight = 1.8
			Plan.CIRCUIT: weight = 4.0
		_everywhere.add_point(base + i, _P[i], weight)
	for link in net.links:
		for i in range(link.first, link.first + link.count - 1):
			_everywhere.connect_points(base + i, base + i + 1, not link.one_way)
	for joint in net.joints:
		var ids := PackedInt32Array()
		if joint.kind == Network.GATE:
			ids.append(nodes.find(joint.pos))
		for arm: Array in joint.arms:
			var link := net.links[arm[0]]
			ids.append(base + link.first + (link.count - 1 if arm[1] else 0))
		for i in ids.size():
			for j in i:
				_everywhere.connect_points(ids[i], ids[j])
	for link in net.links:
		if link.garage > 0 or link.garage == 0 and link.kind != Plan.LOT:
			continue # a map shows only the ground floor of a car park
		var line := PackedVector2Array()
		var last := link.first + link.count - 1
		for i in range(link.first, last + 1):
			# Straight runs need only their ends on a map.
			if i == link.first or i == last or absf(_D[i - 1].angle_to(_D[i])) > 0.02 or net.decks[i] != net.decks[i - 1]:
				line.append(_P[i])
		var middle := (link.first + last) >> 1
		map_lines.append({"points": line, "kind": link.kind, "deck": net.decks[middle], "name": link.name})
	for i in range(edges.size()):
		_map_pair(nodes[edges[i].x], nodes[edges[i].y])
	for line in map_lines:
		var pts: PackedVector2Array = line.points
		for i in range(1, pts.size()):
			_map_pair(pts[i - 1], pts[i])


func _map_pair(a: Vector2, b: Vector2) -> void:
	var lo := Vector2i((a.min(b) / 512.0).floor())
	var hi := Vector2i((a.max(b) / 512.0).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			var key := Vector2i(x, y)
			if not _map_cells.has(key):
				_map_cells[key] = PackedVector2Array()
			_map_cells[key].append(a)
			_map_cells[key].append(b)


## Street centre lines around a point as pairs of ends, for the minimap.
## A long street may appear twice. Cheap: joins at most nine cached lists.
func map_near(p: Vector2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var lo := Vector2i(((p - Vector2(radius, radius)) / 512.0).floor())
	var hi := Vector2i(((p + Vector2(radius, radius)) / 512.0).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			if _map_cells.has(Vector2i(x, y)):
				out.append_array(_map_cells[Vector2i(x, y)])
	return out


## Area of the whole map, for full-screen maps.
func map_bounds() -> Rect2:
	var box := Rect2(-LIMIT, bridge_z, LIMIT * 2.0, LIMIT - bridge_z)
	for link in net.links:
		box = box.merge(link.box)
	return box.grow(60.0)


func _line_to(p: Vector2) -> void:
	var start := mountain[-1]
	var count := ceili(start.distance_to(p) / 35.0)
	for i in range(1, count + 1):
		mountain.append(start.lerp(p, float(i) / count))


func _bend(degrees: float, radius: float) -> void:
	var angle := deg_to_rad(degrees)
	var right := Vector2(-_direction.y, _direction.x)
	var center := mountain[-1] + right * radius * signf(angle)
	var arm := mountain[-1] - center
	var count := ceili(absf(degrees) / 7.5)
	for i in range(1, count + 1):
		mountain.append(center + arm.rotated(angle * i / count))
	_direction = _direction.rotated(angle)


func _mountain_path() -> void:
	# Tangent circular arcs keep both edges of even the tightest hairpin open.
	mountain.append(nodes[0])
	_line_to(Vector2(-480, -512))
	_line_to(Vector2(-480, -575))
	_bend(125.0, 70.0)
	_line_to(mountain[-1] + _direction * 53.0)
	_bend(-215.0, 52.0)
	_line_to(mountain[-1] + _direction * 55.0)
	_bend(180.0, 55.0)
	bridge_z = mountain[-1].y
	_line_to(Vector2(-BRIDGE_END, bridge_z))
	var west := mountain.size() - 1
	_line_to(Vector2(BRIDGE_END, bridge_z))
	var east := mountain.size() - 1
	_line_to(Vector2(170.0, bridge_z))
	_bend(120.0, 89.0)
	_bend(-145.0, 65.0)
	var last_bend_x := LIMIT - 67.0 * (1.0 + sin(deg_to_rad(25.0)))
	_line_to(mountain[-1] + _direction * ((last_bend_x - mountain[-1].x) / _direction.x))
	_bend(115.0, 67.0)
	_line_to(Vector2(480, -512))
	_line_to(nodes[6])
	lengths.append(0.0)
	for i in range(1, mountain.size()):
		lengths.append(lengths[-1] + mountain[i - 1].distance_to(mountain[i]))
	for i in mountain.size():
		var up := smoothstep(32.0, lengths[west], lengths[i])
		var down := smoothstep(32.0, lengths[-1] - lengths[east], lengths[-1] - lengths[i])
		heights.append(BRIDGE_HEIGHT * minf(up, down))
		var a := mountain[maxi(i - 1, 0)].direction_to(mountain[i])
		var b := mountain[i].direction_to(mountain[mini(i + 1, mountain.size() - 1)])
		var tangent := (a + b).normalized()
		# Identical miter points on adjacent segments eliminate wedge-shaped gaps.
		var scale := 1.0 / maxf(tangent.dot(a), tangent.dot(b))
		sides.append(Vector3(-tangent.y, 0.0, tangent.x) * scale)


func _bin(key: Vector2i) -> PackedInt32Array:
	_bins[key] = _ridge_in(key)
	return _bins[key]


## Pieces of the mountain road that can be nearest somewhere in a 64 m cell.
func _ridge_in(key: Vector2i) -> PackedInt32Array:
	# A segment farther than the nearest + cell diagonal at the cell center
	# cannot win anywhere in the cell (triangle inequality).
	var center := (Vector2(key) + Vector2(0.5, 0.5)) * CELL
	var distances := PackedFloat32Array()
	var best := INF
	for i in mountain.size() - 1:
		var snap := Geometry2D.get_closest_point_to_segment(center, mountain[i], mountain[i + 1])
		var d := center.distance_to(snap)
		distances.append(d)
		best = minf(best, d)
	var entries := PackedInt32Array()
	for i in distances.size():
		if distances[i] <= best + CELL * 1.415:
			entries.append(i)
	return entries


func ridge_segment(p: Vector2) -> int:
	var key := Vector2i((p / CELL).floor())
	return _nearest_ridge(p, _bins[key] if _bins.has(key) else _bin(key))


func _nearest_ridge(p: Vector2, candidates: PackedInt32Array) -> int:
	var best := INF
	var result := 0
	for i in candidates:
		var q := Geometry2D.get_closest_point_to_segment(p, mountain[i], mountain[i + 1])
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			result = i
	return result


## "ridge" saves the look into the shared table, which only the main thread may do.
func _edge(p: Vector2, ridge := PackedInt32Array()) -> int:
	var tile := ((p + Vector2(LIMIT, LIMIT)) / STEP).clampf(0.0, 6.0)
	var col := int(roundf(tile.x))
	var row := int(roundf(tile.y))
	var horizontal := row * 6 + mini(int(tile.x), 5)
	if p.y < -LIMIT:
		var m := ridge_segment(p) if ridge.is_empty() else _nearest_ridge(p, ridge)
		var q := Geometry2D.get_closest_point_to_segment(p, mountain[m], mountain[m + 1])
		var north := Vector2(clampf(p.x, -LIMIT, LIMIT), -LIMIT)
		return _mountain_start + m if p.distance_squared_to(q) < p.distance_squared_to(north) else horizontal
	var qx := Vector2(col * STEP - LIMIT, clampf(p.y, -LIMIT, LIMIT))
	var qz := Vector2(clampf(p.x, -LIMIT, LIMIT), row * STEP - LIMIT)
	if p.distance_squared_to(qx) < p.distance_squared_to(qz):
		return 42 + col * 6 + mini(int(tile.y), 5)
	return horizontal


func _project(p: Vector2, edge: Vector2i) -> Vector2:
	return Geometry2D.get_closest_point_to_segment(p, nodes[edge.x], nodes[edge.y])


## The table for a cell nobody has prepared. world/streamer.gd prepares those around the
## player on its worker threads, because each takes some tenths of a millisecond.
func _cell(key: Vector2i) -> PackedInt32Array:
	adopt({key: look(key)})
	return _cells[key]


func prepared(key: Vector2i) -> bool:
	return _cells.has(key)


## Keep what look() found. Main thread only.
func adopt(found: Dictionary) -> void:
	for key: Vector2i in found:
		if _cells.has(key):
			continue
		_cells[key] = found[key][0]
		_stacked[key] = found[key][1]
		if not found[key][2].is_empty():
			_bins[key] = found[key][2]


## [every network segment that can win somewhere in a 64 m cell, whether roads cross
## above each other in it, the same for the mountain road]. The first list is empty when
## the original streets are nearest everywhere, and starts with -1 when they may be.
## Changes nothing, so a worker thread may call it.
func look(key: Vector2i) -> Array:
	var center := (Vector2(key) + Vector2(0.5, 0.5)) * CELL
	var ridge := _ridge_in(key) if key.y * CELL < -LIMIT else PackedInt32Array()
	var original := center.distance_to(_project(center, edges[_edge(center, ridge)])) - HALF_WIDTH
	var best := original
	var ids := PackedInt32Array()
	var gaps := PackedFloat32Array()
	for link in net.links:
		var box := link.box
		var out := (center - center.clamp(box.position, box.end)).length() - link.half
		if out > best + CELL * 1.415:
			continue
		for i in range(link.first, link.first + link.count - 1):
			var t := clampf((center - _P[i]).dot(_D[i]), 0.0, _L[i])
			var d := center.distance_to(_P[i] + _D[i] * t) - _H[i]
			if d <= best + CELL * 1.415:
				ids.append(i)
				gaps.append(d)
				best = minf(best, d)
	var entries := PackedInt32Array()
	if original <= best + CELL * 1.415:
		entries.append(-1)
	var low := INF
	var high := -INF
	for k in ids.size():
		if gaps[k] <= best + CELL * 1.415:
			entries.append(ids[k])
			if gaps[k] < CELL:
				var h := net.height_at(ids[k], center)
				low = minf(low, h)
				high = maxf(high, h)
	if entries.size() == 1 and entries[0] == -1:
		entries.clear()
	return [entries, high - low > LEVEL, ridge]


## The road segment under a point, or the nearest one. Pass the segment the
## caller was on to stay on that level where roads cross above each other.
func segment_at(p: Vector2, hint := -1) -> int:
	if absf(p.x) <= LIMIT and absf(p.y) <= LIMIT:
		return _edge(p)
	var here := hint - _legacy
	var key := Vector2i((p / CELL).floor())
	var list := _cells[key] if _cells.has(key) else _cell(key)
	if list.is_empty():
		return _edge(p)
	# Beside an original street a car crossing the mouth of a new road must be
	# free to leave it again, so only skip the search well away from them.
	if here >= 0 and list[0] != -1 and net.alone[here] == 1:
		var arm := p - _P[here]
		var s := arm.dot(_D[here])
		if s >= 0.0 and s <= _L[here] and absf(arm.cross(_D[here])) <= _H[here] + 0.5:
			return hint
	var guard := false
	var level := 0.0
	if here >= 0 and _stacked[key]:
		var t := clampf((p - _P[here]).dot(_D[here]), 0.0, _L[here])
		# A caller far from its old segment has been moved: start afresh.
		if p.distance_to(_P[here] + _D[here] * t) < 40.0:
			guard = true
			level = net.height_at(here, p)
	var best := INF
	var result := -1
	for i in list:
		if i < 0:
			var e := _edge(p)
			if guard and absf(level) > LEVEL and p.y > -512.0:
				continue
			best = p.distance_to(_project(p, edges[e])) - HALF_WIDTH
			result = e
			continue
		var t := clampf((p - _P[i]).dot(_D[i]), 0.0, _L[i])
		var d := p.distance_to(_P[i] + _D[i] * t) - _H[i]
		if d < best:
			if guard and absf(net.height_at(i, p) - level) > LEVEL:
				continue
			best = d
			result = _legacy + i
	return result if result >= 0 else segment_at(p)


func _snap(p: Vector2, id: int) -> Vector2:
	if id < _legacy:
		return _project(p, edges[id])
	var i := id - _legacy
	return _P[i] + _D[i] * clampf((p - _P[i]).dot(_D[i]), 0.0, _L[i])


func closest(p: Vector2, hint := -1) -> Vector2:
	if absf(p.x) <= LIMIT and absf(p.y) <= LIMIT:
		return _project(p, edges[_edge(p)])
	return _snap(p, segment_at(p, hint))


## Half the width of the drivable surface of a segment.
func half_width(id: int) -> float:
	return HALF_WIDTH if id < _legacy else _H[id - _legacy]


## Distance outside the nearest road edge; negative while on a road.
func clearance(p: Vector2, hint := -1) -> float:
	var id := segment_at(p, hint)
	return p.distance_to(_snap(p, id)) - half_width(id)


## Unit vector along a segment. One-way roads point with their traffic.
func direction_of(id: int) -> Vector2:
	if id < _legacy:
		return nodes[edges[id].x].direction_to(nodes[edges[id].y])
	return _D[id - _legacy]


func is_one_way(id: int) -> bool:
	return id >= _legacy and net.links[net.owner[id - _legacy]].one_way


## "street", "highway", "bridge", "dirt" ... (Plan.CLASS_NAMES)
func road_class(id: int) -> String:
	if id < _mountain_start:
		return "avenue"
	if id < _legacy:
		var a := mountain[id - _mountain_start]
		var b := mountain[id - _mountain_start + 1]
		return "bridge" if absf(a.x + b.x) * 0.5 < BRIDGE_END and a.y == bridge_z else "mountain"
	var i := id - _legacy
	if net.links[net.owner[i]].garage >= 0:
		return "lot"
	if net.decks[i] != Network.GROUND:
		return "bridge" if net.decks[i] == Network.BRIDGE else "tunnel"
	return Plan.CLASS_NAMES[net.links[net.owner[i]].kind]


func road_name(id: int) -> String:
	if id >= _legacy:
		return net.links[net.owner[id - _legacy]].name
	if id >= _mountain_start:
		return "Azure Ridge"
	return ROWS[id / 6] if id < 42 else COLUMNS[(id - 42) / 6]


## km/h
func speed_limit(id: int) -> float:
	return net.links[net.owner[id - _legacy]].limit if id >= _legacy else 60.0


## x: tyre grip, y: rolling resistance in m/s^2, as vehicle_sim.gd expects.
func surface_at(p: Vector2, hint := -1) -> Vector2:
	if absf(p.x) <= LIMIT and absf(p.y) <= LIMIT:
		return Vector2(1.0, 0.16)
	var id := segment_at(p, hint)
	if id < _legacy:
		return Vector2(1.0, 0.16)
	var data: Array = Plan.KINDS[net.links[net.owner[id - _legacy]].kind]
	return Vector2(data[5], data[6])


## Inside a tunnel, for lights, rain and sound.
func in_tunnel(id: int) -> bool:
	return id >= _legacy and (net.decks[id - _legacy] == Network.TUNNEL or net.links[net.owner[id - _legacy]].roofed)


# At a junction, choose the connected street best aligned with the car.
# At the map edge only headings leading back onto asphalt are valid.
func recovery_direction(point: Vector2, facing: Vector2, hint := -1) -> Vector2:
	var id := segment_at(point, hint)
	if id >= _legacy:
		var along := _D[id - _legacy]
		return -along if along.dot(facing) < 0.0 and not is_one_way(id) else along
	var best = -INF
	var result = facing
	for edge in edges:
		if _project(point, edge).distance_squared_to(point) > 0.01:
			continue
		for end in [nodes[edge.x], nodes[edge.y]]:
			if end.distance_squared_to(point) < 0.01:
				continue
			var direction = point.direction_to(end)
			var ahead = point + direction * 6.0
			if ahead.distance_to(closest(ahead)) > 1.0:
				continue
			var score = direction.dot(facing)
			if score > best:
				best = score
				result = direction
	return result


func confine(p: Vector2, hint := -1) -> Vector2:
	if absf(p.x) <= LIMIT and absf(p.y) <= LIMIT:
		var near := _project(p, edges[_edge(p)])
		return near + (p - near).limit_length(HALF_WIDTH - CLEARANCE)
	var id := segment_at(p, hint)
	var q := _snap(p, id)
	return q + (p - q).limit_length((HALF_WIDTH if id < _legacy else _H[id - _legacy]) - CLEARANCE)


func _station(p: Vector2, i: int) -> float:
	# At a turn, the edges have different lengths from the centerline. Interpolate
	# along the strip directly under the car, using the same miters as the mesh.
	var delta := mountain[i + 1] - mountain[i]
	var right := Vector2(-delta.y, delta.x).normalized()
	var offset := clampf((p - mountain[i]).dot(right), -HALF_WIDTH, HALF_WIDTH)
	var ra := Vector2(sides[i].x, sides[i].z) * offset
	var rb := Vector2(sides[i + 1].x, sides[i + 1].z) * offset
	return (p - mountain[i] - ra).dot(delta) / (delta + rb - ra).dot(delta)


func ridge_height(p: Vector2, i: int) -> float:
	var t := _station(p, i)
	# Both neighboring segments can project to the shared vertex on an outside turn.
	if t > 1.0 and i < mountain.size() - 2:
		i += 1
		t = _station(p, i)
	elif t < 0.0 and i > 0:
		i -= 1
		t = _station(p, i)
	return lerpf(heights[i], heights[i + 1], clampf(t, 0.0, 1.0))


func altitude(p: Vector2, hint := -1) -> float:
	if absf(p.x) <= LIMIT and absf(p.y) <= LIMIT:
		return 0.0
	return height_on(p, segment_at(p, hint))


## Height of a known segment's surface at a point.
func height_on(p: Vector2, id: int) -> float:
	if id >= _legacy:
		return net.height_at(id - _legacy, p)
	if p.y >= -512.0 or id < _mountain_start:
		return 0.0
	return ridge_height(p, id - _mountain_start)


func district(p: Vector2) -> String:
	if absf(p.x) > 520.0 or p.y > 500.0 or p.y < -860.0:
		var i := Plan.district(p)
		if i >= 0:
			return Plan.DISTRICTS[i][0]
		if p.x < -900.0:
			return "Bay Bridge"
	if p.y < -500.0:
		if absf(p.x) < BRIDGE_END and absf(p.y - bridge_z) < 24.0:
			return "Skyline Bridge"
		return "Azure Ridge"
	if p.x < -365.0:
		return "Sunset Bay"
	if p.y < -285.0:
		return "North Heights"
	if p.x > 275.0:
		return "Eastside"
	if p.y > 270.0:
		return "South Quay"
	return "Port Azure"


func route(a: Vector2, b: Vector2, hint_a := -1, hint_b := -1) -> PackedVector2Array:
	var from := segment_at(a, hint_a)
	var to := segment_at(b, hint_b)
	if from >= _legacy or to >= _legacy:
		return _long_route(a, b, from, to)
	var e := edges[from]
	var f := edges[to]
	var start := _project(a, e)
	var finish := _project(b, f)
	if start == finish:
		return PackedVector2Array([start])
	if e == f:
		return PackedVector2Array([start, finish])
	# Temporary vertices let A* choose either end of each snapped segment,
	# including the case where going back through the grid is faster.
	var s := nodes.size()
	var t := s + 1
	_graph.add_point(s, start)
	_graph.add_point(t, finish)
	_graph.connect_points(s, e.x)
	_graph.connect_points(s, e.y)
	_graph.connect_points(t, f.x)
	_graph.connect_points(t, f.y)
	var points := _graph.get_point_path(s, t)
	_graph.remove_point(t)
	_graph.remove_point(s)
	var result := PackedVector2Array()
	for point in points:
		if result.is_empty() or point != result[-1]:
			result.append(point)
	return result


func _long_route(a: Vector2, b: Vector2, from: int, to: int) -> PackedVector2Array:
	var start := _snap(a, from)
	var finish := _snap(b, to)
	if start.is_equal_approx(finish):
		return PackedVector2Array([start])
	var forward := direction_of(from)
	if from == to and (not is_one_way(from) or (finish - start).dot(forward) > 0.0):
		return PackedVector2Array([start, finish])
	var base := nodes.size()
	var s := base + _P.size()
	var t := s + 1
	_everywhere.add_point(s, start)
	_everywhere.add_point(t, finish)
	if from < _legacy:
		_everywhere.connect_points(s, edges[from].x, false)
		_everywhere.connect_points(s, edges[from].y, false)
	else:
		_everywhere.connect_points(s, base + from - _legacy + 1, false)
		if not is_one_way(from):
			_everywhere.connect_points(s, base + from - _legacy, false)
	if to < _legacy:
		_everywhere.connect_points(edges[to].x, t, false)
		_everywhere.connect_points(edges[to].y, t, false)
	else:
		_everywhere.connect_points(base + to - _legacy, t, false)
		if not is_one_way(to):
			_everywhere.connect_points(base + to - _legacy + 1, t, false)
	var found := _everywhere.get_point_path(s, t)
	_everywhere.remove_point(t)
	_everywhere.remove_point(s)
	var result := PackedVector2Array()
	for point in found:
		if result.is_empty() or point.distance_squared_to(result[-1]) > 0.01:
			result.append(point)
	return result


func _material(roughness: float, emissive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emissive:
		mat.emission_enabled = true
		mat.emission = Color.WHITE
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	return mat


func _materials() -> void:
	_asphalt = Surface.new("asphalt", 0.88)
	_stone = Surface.new("stone")
	_ground = Surface.new("ground")
	_paint = Surface.new("marking")
	_lamps = _material(0.45, true)


func set_night(factor: float) -> void:
	var night := clampf(factor, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("world_night", night)
	_lamps.emission_energy_multiplier = lerpf(0.5, 2.6, night)


func set_wet(factor: float) -> void:
	# Rain darkens the tarmac and sharpens sky and headlight reflections.
	var wet := clampf(factor, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("world_wet", wet)
	_asphalt.roughness = lerpf(0.88, 0.62, wet)


## A second pass over wet asphalt, or null; see rendering/sheen.gdshader.
func set_sheen(pass_material: Material) -> void:
	_asphalt.next_pass = pass_material


func submit_signals(lenses: Array[Batch]) -> void:
	# All junctions follow a common phase. Each axis has a red and a green
	# surface, so changing the phase never rebuilds geometry or visits each light.
	var off := _material(0.72)
	off.vertex_color_use_as_albedo = false
	off.albedo_color = Color("17212b")
	var mesh := ArrayMesh.new()
	for batch in lenses:
		batch.submit(mesh, off)
	var lights := MeshInstance3D.new()
	lights.name = "TrafficSignals"
	lights.mesh = mesh
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lights)
	_signal_off = off
	add_signals(lights)


## Lamp surfaces in the order red, green for north/south, then for east/west.
## They follow the common phase until removed.
func add_signals(lights: MeshInstance3D) -> void:
	_signals.append(lights)
	_light(lights)


func remove_signals(lights: MeshInstance3D) -> void:
	_signals.erase(lights)


func set_signals(axis: int) -> void:
	# 0: north/south, 1: east/west, -1: all red for crossing clearance.
	if axis == _signal_axis:
		return
	_signal_axis = axis
	for lights in _signals:
		_light(lights)


func _light(lights: MeshInstance3D) -> void:
	for axis in 2:
		var go := axis == _signal_axis
		lights.set_surface_override_material(axis * 2, null if go else _lamps)
		lights.set_surface_override_material(axis * 2 + 1, _lamps if go else null)


func _begin_sector() -> void:
	asphalt = Batch.new()
	stone = Batch.new()
	paint = Batch.new()
	lamps = Batch.new()


func submit_sector(label: String) -> void:
	var mesh := ArrayMesh.new()
	asphalt.submit(mesh, _asphalt, true)
	stone.submit(mesh, _stone)
	paint.submit(mesh, _paint)
	lamps.submit(mesh, _lamps)
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	_begin_sector()


func _band(batch: Batch, a: Vector3, b: Vector3, sa: Vector3, sb: Vector3,
		near: float, far: float, tint: Color) -> void:
	batch.top(a + sa * near, a + sa * far, b + sb * far, b + sb * near, tint)


func pave(a: Vector3, b: Vector3, sa: Vector3, sb: Vector3, start: float, end: float,
		trim_a: float = 0.0, trim_b: float = 0.0) -> void:
	# A common station coordinate keeps broken lines continuous through bends.
	# Asphalt is partitioned into adjacent ribbons, including worn wheel tracks.
	var t1 := trim_a / (end - start)
	var t2 := 1.0 - trim_b / (end - start)
	var pa := a.lerp(b, t1) + Vector3.UP * 0.019
	var pb := a.lerp(b, t2) + Vector3.UP * 0.019
	var right_a := sa.lerp(sb, t1)
	var right_b := sa.lerp(sb, t2)
	for side: float in [-1.0, 1.0]:
		var ra := sa * side
		var rb := sb * side
		for lane: float in [0.0, 7.0]:
			_band(asphalt, a, b, ra, rb, lane, lane + 2.17, TAR)
			_band(asphalt, a, b, ra, rb, lane + 2.17, lane + 2.92, RUBBER)
			_band(asphalt, a, b, ra, rb, lane + 2.92, lane + 4.08, TAR)
			_band(asphalt, a, b, ra, rb, lane + 4.08, lane + 4.83, RUBBER)
			var edge := 7.0 if lane == 0.0 else 13.56
			_band(asphalt, a, b, ra, rb, lane + 4.83, edge, TAR)
		_band(asphalt, a, b, ra, rb, 13.56, HALF_WIDTH, GUTTER)
		_band(paint, pa, pb, right_a * side, right_b * side, 0.12, 0.29, GOLD)
		_band(paint, pa, pb, right_a * side, right_b * side, 13.14, 13.34, WHITE)
	var station := floorf((start + trim_a) / 12.0) * 12.0
	while station < end - trim_b:
		var first := maxf(station + 3.0, start + trim_a)
		var last := minf(station + 7.7, end - trim_b)
		if last > first:
			var u := (first - start) / (end - start)
			var v := (last - start) / (end - start)
			var p := a.lerp(b, u) + Vector3.UP * 0.021
			var q := a.lerp(b, v) + Vector3.UP * 0.021
			for side: float in [-1.0, 1.0]:
				_band(paint, p, q, sa.lerp(sb, u) * side, sa.lerp(sb, v) * side,
					6.89, 7.11, WHITE)
		if station >= start + trim_a:
			var stud := a.lerp(b, (station - start) / (end - start)) + Vector3.UP * 0.033
			lamps.top(stud + Vector3(-0.08, 0, -0.11), stud + Vector3(0.08, 0, -0.11),
				stud + Vector3(0.08, 0, 0.11), stud + Vector3(-0.08, 0, 0.11), GOLD)
		station += 12.0
