extends RefCounted
## Height of the land. Coarse rasters hold the broad shape: a relaxed surface
## through every road and hill top, the distance to the coast and the roughness.
## height() adds noise and then cuts or fills along each road, so the ground
## always meets the tarmac. Read-only after build(): safe on worker threads.

const Plan = preload("res://world/plan.gd")
const Network = preload("res://world/network.gd")
const Land = preload("res://world/coast_land.gd")
const CELL := 64.0
const ORIGIN := Vector2(-3008, -4032)
const COLS := 118
const ROWS := 126
const SEA := -1.62
const AIRFIELD := Rect2(585, 1735, 1640, 460)
const STRATA: Array[Color] = [Color("b9522f"), Color("d27a48"), Color("a3432a"), Color("e0a070"), Color("c4633a"), Color("8f3d2b"), Color("d98d5c")]
const FLAT := 12.0 # level ground beside every road
const STEEP := 1.4 # steepest slope between two roads, rise over run
const ROUGH := [0.0, 0.0, 1.2, 0.3, 0.3, 2.2, 7.0, 34.0, 24.0, 5.0]

var net: Network
var coast := Land.new() # Badinan Coast has finer rasters of its own
var _level := PackedFloat32Array()
var _coast := PackedFloat32Array()
var _rough := PackedFloat32Array()
var _noise := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
# The original ridge road, which net does not contain.
var _ridge := PackedVector2Array()
var _ridge_heights := PackedFloat32Array()
var _ridge_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _bridge_z := 0.0


func build(roads) -> void:
	net = roads.net
	_ridge = roads.mountain
	_ridge_heights = roads.heights
	_bridge_z = roads.bridge_z
	_noise.seed = 4181
	_noise.frequency = 0.0042
	_noise.fractal_octaves = 3
	_fine.seed = 977
	_fine.frequency = 0.021
	_fine.fractal_octaves = 2
	for i in _ridge.size() - 1:
		var lo := Vector2i(((_ridge[i].min(_ridge[i + 1]) - Vector2(90, 90)) / 64.0).floor())
		var hi := Vector2i(((_ridge[i].max(_ridge[i + 1]) + Vector2(90, 90)) / 64.0).floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				var key := Vector2i(x, y)
				if not _ridge_cells.has(key):
					_ridge_cells[key] = PackedInt32Array()
				_ridge_cells[key].append(i)
	_rasters()
	coast.build(net, func(p: Vector2) -> float: return _bilinear(_level, p))


func _rasters() -> void:
	var size := COLS * ROWS
	_coast.resize(size)
	_rough.resize(size)
	_level.resize(size)
	var total := PackedFloat32Array()
	var count := PackedInt32Array()
	total.resize(size)
	count.resize(size)
	# The roads as they were before the coast grew, so the older land stays put.
	var points: PackedVector2Array = net.survey.points
	var heights: PackedFloat32Array = net.survey.heights
	for i in points.size():
		if net.survey.lens[i] > 0.0 and net.survey.decks[i] == Network.GROUND:
			_drop(total, count, points[i].lerp(points[i + 1], 0.5), (heights[i] + heights[i + 1]) * 0.5)
	for i in _ridge.size() - 1:
		if not _on_bridge(i):
			_drop(total, count, _ridge[i], _ridge_heights[i])
	for x in range(-496, 497, 62):
		for z in range(-496, 497, 62):
			_drop(total, count, Vector2(x, z), -0.1)
	var n := Plan.COAST.size()
	for row in ROWS:
		for col in COLS:
			var k := row * COLS + col
			var p := ORIGIN + Vector2(col, row) * CELL
			var d := INF
			for i in n:
				var q := Geometry2D.get_closest_point_to_segment(p, Plan.COAST[i], Plan.COAST[(i + 1) % n])
				d = minf(d, p.distance_squared_to(q))
			d = sqrt(d)
			_coast[k] = d if Geometry2D.is_point_in_polygon(p, Plan.COAST) else -d
			_rough[k] = ROUGH[Plan.FARM if Land.AREA.has_point(p) and not Plan.BAZAAR.has_point(p) else Plan.style(p)]
	for peak: Array in Plan.PEAKS:
		var at := Vector2(peak[0], peak[1])
		var reach := maxf(CELL * 0.72, float(peak[3]) * 0.34)
		var lo := Vector2i(((at - ORIGIN - Vector2(reach, reach)) / CELL).ceil())
		var hi := Vector2i(((at - ORIGIN + Vector2(reach, reach)) / CELL).floor())
		for col in range(maxi(lo.x, 0), mini(hi.x, COLS - 1) + 1):
			for row in range(maxi(lo.y, 0), mini(hi.y, ROWS - 1) + 1):
				var k := row * COLS + col
				if count[k] == 0 and (ORIGIN + Vector2(col, row) * CELL).distance_to(at) <= reach:
					total[k] = peak[2]
					count[k] = 1
	# Solve coarse to fine: every free cell becomes the mean of its neighbours.
	var step := 16
	var known := false
	while step >= 1:
		_relax(step, total, count, known)
		known = true
		step >>= 1
	for pass_index in 3:
		var before := _rough.duplicate()
		for row in range(1, ROWS - 1):
			for col in range(1, COLS - 1):
				var k := row * COLS + col
				_rough[k] = (before[k] * 2.0 + before[k - 1] + before[k + 1] + before[k - COLS] + before[k + COLS]) / 6.0


func _drop(total: PackedFloat32Array, count: PackedInt32Array, p: Vector2, h: float) -> void:
	var at := ((p - ORIGIN) / CELL).round()
	var k := int(at.y) * COLS + int(at.x)
	total[k] += h
	count[k] += 1


func _relax(step: int, total: PackedFloat32Array, count: PackedInt32Array, known: bool) -> void:
	var cols := (COLS - 1) / step + 1
	var rows := (ROWS - 1) / step + 1
	var fixed := PackedByteArray()
	fixed.resize(cols * rows)
	var grid := PackedFloat32Array()
	grid.resize(cols * rows)
	for r in rows:
		for c in cols:
			var sum := 0.0
			var hits := 0
			for y in range(maxi(r * step - step / 2, 0), mini(r * step + (step + 1) / 2, ROWS)):
				for x in range(maxi(c * step - step / 2, 0), mini(c * step + (step + 1) / 2, COLS)):
					var k := y * COLS + x
					if count[k] > 0:
						sum += total[k] / count[k]
						hits += 1
			var here := r * step * COLS + c * step
			var i := r * cols + c
			if hits > 0:
				grid[i] = sum / hits
				fixed[i] = 1
			elif _coast[here] < -40.0:
				grid[i] = 0.0
				fixed[i] = 1
			elif r == 0 or c == cols - 1 or r == rows - 1 or c == 0:
				var p := ORIGIN + Vector2(c, r) * CELL * step
				grid[i] = clampf(remap(p.y, -600.0, -2600.0, 60.0, 260.0), 60.0, 260.0)
				fixed[i] = 1
			elif known:
				grid[i] = _level[here]
			else:
				grid[i] = 40.0
	for turn in (40 if step >= 8 else 14):
		for r in range(1, rows - 1):
			var i := r * cols
			for c in range(1, cols - 1):
				var k := i + c
				if fixed[k] == 0:
					grid[k] = (grid[k - 1] + grid[k + 1] + grid[k - cols] + grid[k + cols]) * 0.25
	# Spread the result over the full raster for the next, finer pass.
	for row in ROWS:
		var v := float(row) / step
		var r := mini(int(v), rows - 2)
		v -= r
		for col in COLS:
			var u := float(col) / step
			var c := mini(int(u), cols - 2)
			u -= c
			var i := r * cols + c
			_level[row * COLS + col] = lerpf(lerpf(grid[i], grid[i + 1], u), lerpf(grid[i + cols], grid[i + cols + 1], u), clampf(v, 0.0, 1.0))


func _on_bridge(i: int) -> bool:
	return absf(_ridge[i].x + _ridge[i + 1].x) * 0.5 < 150.0 and _ridge[i].y == _bridge_z


func _bilinear(data: PackedFloat32Array, p: Vector2) -> float:
	var at := ((p - ORIGIN) / CELL).clamp(Vector2.ZERO, Vector2(COLS - 1.001, ROWS - 1.001))
	var c := int(at.x)
	var r := int(at.y)
	var k := r * COLS + c
	var u := at.x - c
	return lerpf(lerpf(data[k], data[k + 1], u), lerpf(data[k + COLS], data[k + COLS + 1], u), at.y - r)


## Metres inland; negative over the sea.
func shore(p: Vector2) -> float:
	var part := Land.share(p)
	if part > 0.0:
		# The river and the lake count as shores too: nothing is built or grows there.
		var inland := lerpf(_bilinear(_coast, p), coast.inland(p), part)
		if p.x > 3380.0 and p.x < 3860.0:
			inland = minf(inland, Land.river_gap(p) + 8.0)
			if p.y < 1560.0:
				inland = minf(inland, Land.outside(Land.LAKE, p) + 8.0)
		return inland
	return _bilinear(_coast, p)


func roughness(p: Vector2) -> float:
	var part := Land.share(p)
	return lerpf(_bilinear(_rough, p), coast.roughness(p), part) if part > 0.0 else _bilinear(_rough, p)


## Ground height. "low" sinks the land beside roads, for the coarse far mesh.
func height(p: Vector2, low := false) -> float:
	var base := _bilinear(_level, p)
	var rough := _bilinear(_rough, p)
	var inland := _bilinear(_coast, p)
	var part := Land.share(p)
	if part > 0.0:
		base = lerpf(base, coast.level(p), part)
		rough = lerpf(rough, coast.roughness(p), part)
		inland = lerpf(inland, coast.inland(p), part)
	var list := net.near(p)
	var gap := 100.0
	var floors := -1000.0
	var caps := 1000.0
	var steep := 1000.0 # the same, where a road higher up needs ground under it
	var under := 1000.0 # kept clear below a bridge
	var must := -1000.0 # right beneath a road
	var slope := lerpf(0.42, 0.95, clampf(rough / 26.0, 0.0, 1.0))
	var red := canyon(p)
	slope = lerpf(slope, 6.0, red)
	var drop := 2.2 if low else 0.3
	var last := -1
	for i in list:
		var a := net.points[i]
		var d := net.dirs[i]
		var s := (p - a).dot(d)
		var over := absf(s - clampf(s, 0.0, net.lens[i]))
		var e := p.distance_to(a + d * clampf(s, 0.0, net.lens[i])) - net.halves[i]
		if e > 68.0:
			continue
		var h := net.height_at(i, p)
		var deck := net.decks[i]
		if deck == Network.FRAME:
			continue # stands on the ground of its building
		if deck == Network.GROUND:
			gap = minf(gap, e)
			if e < 1.0:
				must = maxf(must, h - drop)
			# Beyond its end a segment says less: the road may climb on.
			floors = maxf(floors, h - drop - slope * maxf(0.0, e - 7.0) - 0.15 * over)
			caps = minf(caps, h - drop + slope * maxf(0.0, e - FLAT) + 0.15 * over)
			steep = minf(steep, h - drop + maxf(slope, STEEP) * maxf(0.0, e - FLAT) + 0.15 * over)
		elif deck == Network.BRIDGE:
			if e < 9.0 and over < 0.5:
				under = minf(under, h - 3.4)
		elif over < 1.0:
			# Rock over the tunnel, rising steeply behind each mouth.
			floors = maxf(floors, h + 10.0 - 0.8 * maxf(0.0, e - 22.0))
			gap = minf(gap, 30.0)
	var key := Vector2i((p / 64.0).floor())
	var bridge_gap := 100.0
	if _ridge_cells.has(key):
		for i in _ridge_cells[key]:
			var q := Geometry2D.get_closest_point_to_segment(p, _ridge[i], _ridge[i + 1])
			var e := p.distance_to(q) - 14.0
			if e > 68.0:
				continue
			var span := _ridge[i].distance_to(_ridge[i + 1])
			var h := lerpf(_ridge_heights[i], _ridge_heights[i + 1], _ridge[i].distance_to(q) / maxf(span, 0.01))
			if _on_bridge(i):
				bridge_gap = minf(bridge_gap, e)
				continue
			gap = minf(gap, e)
			floors = maxf(floors, h - 1.4 - slope * maxf(0.0, e - 9.0))
			caps = minf(caps, h - 1.4 + slope * maxf(0.0, e - FLAT))
	var city := Vector2(maxf(absf(p.x) - 496.0, 0.0), maxf(absf(p.y) - 496.0, 0.0)).length()
	gap = minf(gap, city)
	var wild := smoothstep(6.0, 84.0, gap)
	var land := base + rough * wild * (0.42 + 0.85 * _noise.get_noise_2dv(p) + 0.10 * _fine.get_noise_2dv(p))
	land += _fine.get_noise_2dv(p) * 0.5 * wild
	if red > 0.0:
		land += red * _walls(p, gap)
	if part > 0.0:
		land = Land.carve(p, land, _fine.get_noise_2dv(p))
	# The river runs out under the Skyline Bridge towards the city.
	if p.y > -970.0 and p.y < -470.0 and absf(p.x) < 152.0:
		var valley := (1.0 - smoothstep(52.0, 150.0, absf(p.x))) * smoothstep(-965.0, -846.0, p.y) * (1.0 - smoothstep(-520.0, -500.0, p.y))
		land = lerpf(land, -12.0 + _fine.get_noise_2dv(p) * 5.0, valley)
		floors = minf(floors, land + 200.0 * (1.0 - valley))
	if AIRFIELD.has_point(p):
		land = 2.5
	# Beaches shelve gently; harbour walls and the city drop straight down.
	var hard := Plan.style(p) in [Plan.PORT, Plan.CITY]
	if inland < 60.0:
		var sea := -9.0
		if hard:
			land = lerpf(sea, maxf(land, -0.5), smoothstep(-4.0, 4.0, inland)) # quays stay dry
		else:
			land = lerpf(sea, land, smoothstep(-70.0, 26.0, inland + _fine.get_noise_2dv(p) * 9.0))
	if part > 0.0: # mountain roads of the coast climb closely above each other
		land = minf(maxf(minf(maxf(minf(land, caps), floors), under), must), steep)
	else:
		land = minf(maxf(minf(maxf(land, floors), under), must), caps)
	if city < 60.0:
		land = minf(land, -0.7 + 0.5 * maxf(0.0, city - 1.0)) if city < 1.0 or inland > 0.0 else land
	return land


## How much a point belongs to the canyon country, 0..1.
static func canyon(p: Vector2) -> float:
	var area := Plan.CANYON
	if not area.has_point(p):
		return 0.0
	# The map ends in the east, so there is no far side to fade out on.
	return smoothstep(0.0, 130.0, minf(p.x - area.position.x, minf(p.y - area.position.y, area.end.y - p.y)))


## Cliffs in two steps on both sides of the canyon road, then mesas on the plateau.
func _walls(p: Vector2, gap: float) -> float:
	var broad := _noise.get_noise_2dv(p * 1.9 + Vector2(310, 77))
	var out := gap + _fine.get_noise_2dv(p) * 7.0 - maxf(0.0, broad) * 34.0 + 3.0
	var high := 24.0 * smoothstep(15.0, 21.0, out) + 4.0 * smoothstep(21.0, 34.0, out) + 27.0 * smoothstep(35.0, 42.0, out)
	var mesa := _noise.get_noise_2dv(p * 0.95 + Vector2(-700, 1400))
	return high + (34.0 * smoothstep(0.10, 0.17, mesa) + 26.0 * smoothstep(0.30, 0.36, mesa)) * smoothstep(48.0, 66.0, out)


## Colour of the ground, by height, slope and use.
func tint(p: Vector2, h: float, upright: float, style: int) -> Color:
	var n := _fine.get_noise_2dv(p * 0.7)
	var broad := _noise.get_noise_2dv(p * 2.3)
	if Land.share(p) > 0.5 + n * 0.4:
		return _dry(p, h, upright, style, n, broad)
	var green := Color("5d8a5c").lerp(Color("7c9a5a"), clampf(0.5 + broad, 0.0, 1.0))
	match style:
		Plan.PORT:
			green = Color("7d828c").lerp(Color("8a8c8e"), clampf(0.5 + broad, 0.0, 1.0))
		Plan.MARKET, Plan.CITY:
			green = Color("6f8f70").lerp(Color("8b938c"), clampf(0.4 + broad, 0.0, 1.0))
		Plan.AIRPORT:
			green = Color("7f9a63").lerp(Color("8ea56a"), clampf(0.5 + broad, 0.0, 1.0))
		Plan.SUBURB:
			green = Color("579157").lerp(Color("6ba35f"), clampf(0.5 + broad, 0.0, 1.0))
		Plan.FARM:
			green = field(p, green)
		Plan.BEACH:
			green = Color("8fa468").lerp(Color("c5b583"), clampf(0.5 + broad, 0.0, 1.0))
		Plan.ALPINE, Plan.FOREST:
			green = Color("41685a").lerp(Color("557552"), clampf(0.5 + broad, 0.0, 1.0))
			if h > 170.0:
				green = green.lerp(Color("8a907c"), smoothstep(170.0, 230.0, h + n * 20.0))
		Plan.DESERT:
			# Flat ground is sand with sage; rock faces show their layers.
			if upright > 0.80:
				var sand := Color("d8a66c").lerp(Color("c4854f"), clampf(0.5 + broad * 1.4, 0.0, 1.0))
				return sand.lerp(Color("a0996a"), smoothstep(0.12, 0.45, n) * 0.55)
			var layer := floori((h + broad * 7.0) / 10.5)
			return STRATA[posmod(layer * 7 + layer / 3, STRATA.size())].darkened(0.05 + n * 0.06)
	var inland := shore(p)
	if inland < 46.0 and style != Plan.PORT and style != Plan.CITY and h < 5.0:
		green = green.lerp(Color("e2cf9f"), 1.0 - smoothstep(20.0, 44.0, inland + n * 10.0))
	if h > 236.0:
		green = green.lerp(Color("e6ecf2"), smoothstep(236.0, 262.0, h + n * 26.0) * smoothstep(0.55, 0.8, upright))
	if upright < 0.86 and style != Plan.PORT:
		var rock := Color("6d7480").lerp(Color("857d78"), clampf(0.5 + broad, 0.0, 1.0))
		green = green.lerp(rock, 1.0 - smoothstep(0.70, 0.86, upright))
	return green.lightened(n * 0.05) if n > 0.0 else green.darkened(-n * 0.07)


## Badinan Coast: limestone, straw-coloured grass and oak scrub, greener by the water.
func _dry(p: Vector2, h: float, upright: float, style: int, n: float, broad: float) -> Color:
	if Land.on_dam(p, h):
		# Courses of pale stone on the built face.
		return Color("b9b3a4").darkened(0.05 + 0.07 * (floori(h / 4.0) % 2) + maxf(0.0, n) * 0.06)
	var river := Land.river_gap(p)
	var tone := Color("b0a268").lerp(Color("8f935a"), clampf(0.5 + broad * 1.3, 0.0, 1.0))
	match style:
		Plan.MARKET, Plan.SUBURB:
			tone = Color("b3a584").lerp(Color("a39a78"), clampf(0.5 + broad, 0.0, 1.0))
		Plan.BEACH:
			tone = Color("c9ba8c").lerp(Color("a5a067"), clampf(0.5 + broad, 0.0, 1.0))
	if river < 60.0:
		tone = tone.lerp(Color("7f9a55"), 1.0 - smoothstep(22.0, 60.0, river + n * 12.0))
	tone = tone.lerp(Color("c2b394"), smoothstep(0.1, 0.42, n) * 0.45)
	if h > 90.0:
		tone = tone.lerp(Color("b9ad93"), smoothstep(90.0, 190.0, h + n * 30.0))
	if p.y > 2500.0 and h < 5.0 and river > 20.0:
		tone = tone.lerp(Color("e2cf9f"), 1.0 - smoothstep(20.0, 48.0, shore(p) + n * 10.0))
	elif h < 0.6 and river < 20.0:
		tone = Color("a89f86") # shingle at the water's edge
	if h < Land.LAKE_LEVEL + 3.0 and h > Land.LAKE_LEVEL - 16.0 and p.y < 1500.0 and p.x > 3440.0 and p.x < 3800.0:
		tone = Color("cdc4ac") # the pale ring round a reservoir
	if upright < 0.84:
		# Bedding planes show in the rock.
		var layer := floori((h + broad * 9.0) / 4.5)
		var rock := [Color("a59a84"), Color("b8ac94"), Color("948a77"), Color("aba08a")][posmod(layer * 5 + layer / 3, 4)] as Color
		tone = tone.lerp(rock, 1.0 - smoothstep(0.66, 0.84, upright))
	return tone.lightened(n * 0.05) if n > 0.0 else tone.darkened(-n * 0.07)


## Patchwork of fields: each 150 x 110 m plot has one crop, chosen by its number.
static func plot(p: Vector2) -> Vector2i:
	var q := p.rotated(0.21)
	return Vector2i(floori(q.x / 150.0), floori(q.y / 110.0))


static func crop(cell: Vector2i) -> int:
	return hash(cell) % 9


static func field(p: Vector2, grass: Color) -> Color:
	match crop(plot(p)):
		0: return Color("b9a35c") # ripe wheat
		1: return Color("85694f") # ploughed
		2: return Color("5f8f45") # beet
		3: return Color("a3ab60") # barley
		4: return Color("c4b84e") # rape in flower
	return grass


## Distance outside the original ridge road; large away from it.
func ridge_gap(p: Vector2) -> float:
	var best := 100.0
	var key := Vector2i((p / 64.0).floor())
	if _ridge_cells.has(key):
		for i in _ridge_cells[key]:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, _ridge[i], _ridge[i + 1])) - 14.0)
	return best
