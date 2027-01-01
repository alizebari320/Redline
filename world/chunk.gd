extends RefCounted
## Builds everything in one 256 m square of the map as plain arrays. run() is safe
## on a worker thread; world/streamer.gd turns the result into nodes.

const Network = preload("res://world/network.gd")
const Terrain = preload("res://world/terrain.gd")
const Pavement = preload("res://world/pavement.gd")
const Plan = preload("res://world/plan.gd")
const Kit = preload("res://world/kit.gd")
const Lots = preload("res://world/lots.gd")
const Buildings = preload("res://world/buildings.gd")
const Batch = preload("res://road_mesh.gd")
const SIZE := 256.0
const FINE := 20 # terrain cells across a near chunk
const COARSE := 6
const CLIFFS := 34 # a finer grid where the canyon walls stand
## The main thread hands over one surface at a time, so none may be larger than this.
const MOST_VERTICES := 10000
## Trees tried per chunk, by district style.
const PLANTS := [0, 5, 34, 30, 10, 62, 26, 150, 210, 70]

var key: Vector2i
var detailed: bool
var net: Network
var terrain: Terrain
var lots: Lots
## [surface arrays, material name], ready for ArrayMesh.
var surfaces: Array = []
var lenses: Array = []
var signs: Array = [] # world transform, Badini title, tint
## Instance kind -> MultiMesh buffer of 12 floats each.
var instances: Dictionary[String, PackedFloat32Array] = {}
## Road lookups of the 64 m cells in this square, for roads.adopt().
var lookup: Dictionary[Vector2i, Array] = {}
var _roads
var _cells: Array[Vector2i] = []
var _bored := false # a tunnel runs through
var cost := 0 # microseconds spent


func _init(chunk: Vector2i, near: bool, world) -> void:
	key = chunk
	detailed = near
	net = world.net
	terrain = world.terrain
	lots = world.lots


## Prepare the road lookups of this square too. Call before run().
func survey(roads) -> void:
	_roads = roads
	var many := int(SIZE / roads.CELL)
	for x in many:
		for y in many:
			var cell := key * many + Vector2i(x, y)
			if not roads.prepared(cell): _cells.append(cell)


func run() -> void:
	var began := Time.get_ticks_usec()
	for cell in _cells: lookup[cell] = _roads.look(cell)
	var corner := Vector2(key) * SIZE
	var ground := Batch.new()
	_land(ground, corner)
	var road := Pavement.new()
	road.net = net
	road.terrain = terrain
	var kit := Kit.new()
	var area := Rect2(corner, Vector2(SIZE, SIZE))
	for i: int in lots.segments_in(key):
		if detailed:
			road.segment(i)
		else:
			road.far(i)
	if detailed:
		for joint: Network.Joint in lots.joints_in(key):
			road.joint(joint)
		for circle in net.circles:
			if area.has_point(circle.pos):
				road.circle(circle)
		for link in net.links:
			if link.kind == Plan.LOT and area.has_point(net.points[link.first]):
				if link.garage >= 0: road.storey(link)
				else: road.lot(link)
	for lot: Lots.Lot in lots.in_chunk(key):
		kit.rng.seed = lot.mark
		kit.place(Vector3(lot.pos.x, lot.height, lot.pos.y), lot.yaw)
		Buildings.build(kit, lot, self)
	kit.at = Transform3D.IDENTITY
	_plants(corner, kit.rng)
	for post: Array in road.posts:
		add("lamp", post[0], post[1])
	_store(ground, "ground")
	_store(road.asphalt, "asphalt")
	_store(road.paint, "paint")
	_store(road.lamps, "lamps")
	if not road.lenses[0].is_empty() or not road.lenses[2].is_empty():
		for lens in road.lenses:
			# Every axis needs a surface, even an invisible one.
			if lens.is_empty():
				var hidden := Vector3(corner.x, -90, corner.y)
				lens.quad(hidden, hidden, hidden, hidden, Color.BLACK)
			lenses.append(lens.surface())
	_store(road.stone, "stone")
	if not kit.empty():
		_hand_over(kit.take(), "city")
	cost = Time.get_ticks_usec() - began


func _store(batch: Batch, material: String) -> void:
	if not batch.is_empty():
		_hand_over(batch.surface(material == "asphalt"), material)


func _hand_over(arrays: Array, material: String) -> void:
	for piece: Array in split(arrays, MOST_VERTICES):
		surfaces.append([piece, material])


## The same triangles in the same order, in pieces of at most "most" vertices. Geometry
## is appended object by object, so a run of triangles uses a run of vertices.
static func split(arrays: Array, most: int) -> Array:
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	if count <= most:
		return [arrays]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out := []
	var from := 0
	var low := count
	var high := -1
	for k in range(0, indices.size() + 1, 3):
		var least := count
		var greatest := -1
		if k < indices.size():
			least = mini(indices[k], mini(indices[k + 1], indices[k + 2]))
			greatest = maxi(indices[k], maxi(indices[k + 1], indices[k + 2]))
		if k == indices.size() or maxi(high, greatest) - mini(low, least) >= most and k > from:
			if k > from: out.append(_part(arrays, count, indices.slice(from, k), low, high + 1))
			from = k
			low = count
			high = -1
		low = mini(low, least)
		high = maxi(high, greatest)
	return out


static func _part(arrays: Array, count: int, indices: PackedInt32Array, low: int, high: int) -> Array:
	var piece := []
	piece.resize(Mesh.ARRAY_MAX)
	for k in arrays.size():
		if k == Mesh.ARRAY_INDEX or arrays[k] == null: continue
		var each: int = arrays[k].size() / count # values for one vertex
		piece[k] = arrays[k].slice(low * each, high * each)
	for k in indices.size(): indices[k] -= low
	piece[Mesh.ARRAY_INDEX] = indices
	return piece


## Place one instance of a shared model.
func add(kind: String, p: Vector3, yaw: float, scale := Vector3.ONE) -> void:
	if not instances.has(kind):
		instances[kind] = PackedFloat32Array()
	var c := cos(yaw)
	var s := sin(yaw)
	instances[kind].append_array(PackedFloat32Array([c * scale.x, 0.0, s * scale.z, p.x, 0.0, scale.y, 0.0, p.y, -s * scale.x, 0.0, c * scale.z, p.z]))


static func _downtown(a: Vector3, b: Vector3) -> bool:
	return maxf(maxf(absf(a.x), absf(b.x)), maxf(absf(a.z), absf(b.z))) < 494.0


func _land(batch: Batch, corner: Vector2) -> void:
	for i: int in lots.segments_in(key):
		_bored = _bored or net.decks[i] == Network.TUNNEL
	_bored = _bored and detailed
	var cells := FINE if detailed else COARSE
	if detailed and Terrain.canyon(corner + Vector2(SIZE, SIZE) * 0.5) > 0.0:
		cells = CLIFFS
	var step := SIZE / cells
	var n := cells + 1
	var points := PackedVector3Array()
	points.resize(n * n)
	var highest := -INF
	for z in n:
		for x in n:
			var p := corner + Vector2(x, z) * step
			var h := terrain.height(p, not detailed)
			highest = maxf(highest, h)
			points[z * n + x] = Vector3(p.x, h, p.y)
	if highest < -6.0:
		return # open sea
	for z in cells:
		for x in cells:
			var a := points[z * n + x]
			var b := points[z * n + x + 1]
			var c := points[(z + 1) * n + x]
			var d := points[(z + 1) * n + x + 1]
			if maxf(maxf(a.y, b.y), maxf(c.y, d.y)) < -7.5 or _downtown(a, d):
				continue # deep water, or the original city, which has its own ground
			# Alternate the diagonal so slopes do not look combed.
			if (x + z) % 2 == 0:
				_face(batch, a, b, c)
				_face(batch, b, d, c)
			else:
				_face(batch, a, b, d)
				_face(batch, a, d, c)
	# A skirt hides cracks against neighbours of another detail level.
	var deep := Vector3.DOWN * (3.0 if detailed else 14.0)
	for k in cells:
		for edge: Array in [[k, k + 1], [cells * n + k, cells * n + k + 1], [k * n, (k + 1) * n], [k * n + cells, (k + 1) * n + cells]]:
			var a := points[edge[0]]
			var b := points[edge[1]]
			if maxf(a.y, b.y) < -7.0 or _downtown(a, b):
				continue
			var tint := terrain.tint(Vector2(a.x, a.z), a.y, 1.0, Plan.style(Vector2(a.x, a.z)))
			batch.quad(a, b, b + deep, a + deep, tint)


func _face(batch: Batch, a: Vector3, b: Vector3, c: Vector3) -> void:
	var mid := (a + b + c) / 3.0
	var flat := Vector2(mid.x, mid.z)
	var up := absf((b - a).cross(c - a).normalized().y)
	if _bored and (_in_portal(flat, mid.y) or _in_portal(Vector2(a.x, a.z), a.y) or _in_portal(Vector2(b.x, b.z), b.y) or _in_portal(Vector2(c.x, c.z), c.y)):
		return
	# Blend the borders between districts.
	var shift := Vector2(terrain._fine.get_noise_2dv(flat), terrain._fine.get_noise_2dv(flat + Vector2(900, 0))) * 34.0
	batch.triangle(a, c, b, terrain.tint(flat, mid.y, up, Plan.style(flat + shift)))


## The hillside must not close the mouth of a tunnel.
func _in_portal(p: Vector2, h: float) -> bool:
	for i in net.near(p):
		if net.decks[i] != Network.TUNNEL:
			continue
		var s := (p - net.points[i]).dot(net.dirs[i])
		if s < -1.0 or s > net.lens[i] + 1.0:
			continue
		if absf((p - net.points[i]).cross(net.dirs[i])) > net.halves[i] + 1.5:
			continue
		var road := net.height_at(i, p)
		if h > road - 0.2 and h < road + 6.4:
			return true
	return false


func _plants(corner: Vector2, rng: RandomNumberGenerator) -> void:
	rng.seed = key.x * 8887 + key.y * 104729
	var tries: int = PLANTS[Plan.style(corner + Vector2(SIZE, SIZE) * 0.5)]
	for k in tries:
		var p := corner + Vector2(rng.randf(), rng.randf()) * SIZE
		var size := rng.randf_range(0.75, 1.3)
		var tall := size * rng.randf_range(0.85, 1.2)
		var yaw := rng.randf_range(0.0, TAU)
		var pick := rng.randf()
		if not detailed and k % 3 != 0:
			continue
		var style := Plan.style(p)
		if absf(p.x) < 512.0 and absf(p.y) < 512.0:
			continue
		if terrain.shore(p) < (14.0 if style == Plan.BEACH else 26.0):
			continue
		if net.clearance(p) < (4.5 if style != Plan.PORT else 7.0) or lots.covers(p, 2.5) or terrain.ridge_gap(p) < 5.0:
			continue
		var h := terrain.height(p)
		if h < -0.8 or h > 236.0 + 14.0 * pick:
			continue
		var kind := "tree"
		match style:
			Plan.BEACH:
				kind = "palm" if pick < 0.8 else "bush"
			Plan.PORT:
				kind = "bush"
			Plan.ALPINE:
				kind = "pine" if pick < 0.93 else "rock"
			Plan.FOREST:
				kind = "pine" if pick < 0.74 else ("birch" if pick < 0.94 else "rock")
			Plan.FARM:
				if Terrain.crop(Terrain.plot(p)) < 5 and pick < 0.8:
					continue
				kind = "tree" if pick > 0.3 else "bush"
			Plan.DESERT:
				if not detailed:
					continue
				kind = "sage" if pick < 0.46 else ("cactus" if pick < 0.72 else "boulder")
				if kind != "boulder" and absf(terrain.height(p + Vector2(2.5, 0)) - h) + absf(terrain.height(p + Vector2(0, 2.5)) - h) > 1.6:
					continue
			Plan.SUBURB, Plan.MARKET:
				kind = "tree" if pick < 0.7 else ("bush" if pick < 0.88 else "birch")
		if not detailed:
			if kind in ["bush", "rock"]:
				continue
			kind = "far_pine" if kind == "pine" else "far_tree"
			size *= 1.25
		add(kind, Vector3(p.x, h - 0.15, p.y), yaw, Vector3(size, tall, size))
