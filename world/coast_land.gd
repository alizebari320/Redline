extends RefCounted
## The land of Badinan Coast: mountains, the gorge with its dam, the river, the rock of
## the old town and the headland. world/terrain.gd blends this patch into the map, whose
## own rasters stay as they were. Read-only after build(): safe on worker threads.

const Plan = preload("res://world/plan.gd")
const CELL := 32.0
const ORIGIN := Vector2(2624, 1184)
const COLS := 81
const ROWS := 76
## Everything below happens inside this area only.
const AREA := Rect2(2624, 1184, 2560, 2400)
const SEA := -1.62

## Land lies north of this line.
const SHORE: PackedVector2Array = [Vector2(2300, 2720), Vector2(3000, 2640), Vector2(3250, 2634), Vector2(3480, 2640), Vector2(3548, 2662), Vector2(3618, 2668),
	Vector2(3700, 2652), Vector2(3765, 2690), Vector2(3830, 2760), Vector2(3920, 2790), Vector2(3990, 2850), Vector2(4040, 2960), Vector2(4110, 3060), Vector2(4220, 3100),
	Vector2(4320, 3060), Vector2(4380, 2960), Vector2(4420, 2860), Vector2(4560, 2800), Vector2(4800, 2770), Vector2(5600, 2800), Vector2(5600, 900), Vector2(2300, 900)]
## Middle of the river from the foot of the dam to the sea, with half its width.
const RIVER: PackedVector3Array = [Vector3(3590, 15, 1596), Vector3(3574, 17, 1680), Vector3(3568, 21, 1790), Vector3(3566, 24, 1900), Vector3(3568, 24, 2020),
	Vector3(3570, 24, 2150), Vector3(3568, 24, 2260), Vector3(3566, 25, 2400), Vector3(3574, 27, 2520), Vector3(3584, 32, 2640), Vector3(3596, 40, 2760)]
const BED := -6.5
## The lake behind the dam, its level, and the dam's crest as a line.
const LAKE: PackedVector2Array = [Vector2(3512, 1462), Vector2(3498, 1400), Vector2(3512, 1330), Vector2(3566, 1284), Vector2(3640, 1268), Vector2(3716, 1282),
	Vector2(3762, 1334), Vector2(3750, 1396), Vector2(3716, 1432), Vector2(3690, 1452)]
const LAKE_LEVEL := 60.0
const DAM: Array[Vector2] = [Vector2(3505, 1490), Vector2(3700, 1450)]
const DAM_LEVEL := 65.7
## The flat rock that carries the old town.
const ROCK: PackedVector2Array = [Vector2(3772, 1974), Vector2(3850, 1962), Vector2(3932, 1968), Vector2(3944, 2030), Vector2(3940, 2120), Vector2(3918, 2172),
	Vector2(3850, 2190), Vector2(3784, 2176), Vector2(3762, 2110), Vector2(3760, 2030)]
const ROCK_LEVEL := 55.8
## Ground that carries a whole car park with its squared-off corners: x, height, z, radius.
const PADS: Array[Vector4] = [Vector4(3091, 137.5, 1324, 23), Vector4(3784, 65.5, 1456, 21), Vector4(3631, 21.0, 1631, 20), Vector4(4244, 31.5, 2991, 23), Vector4(3883, 2.5, 2753, 31),
	Vector4(4511.2, 103.5, 1687, 23)]
## Summits: x, z, height, radius.
const PEAKS := [
	[2770, 1260, 118, 100], [2900, 1246, 158, 90], [3010, 1240, 172, 80], [3190, 1226, 160, 90], [3330, 1220, 142, 90], [3356, 1480, 96, 50],
	[2720, 1440, 76, 80], [2704, 1560, 40, 70], [3000, 1455, 90, 30], [3400, 1560, 56, 70], [3470, 1660, 36, 50],
	[3600, 1206, 104, 110], [3800, 1220, 128, 100], [3890, 1330, 142, 110], [3960, 1480, 150, 120], [4050, 1660, 138, 120], [4150, 1300, 168, 180], [4330, 1500, 190, 200],
	[3770, 1640, 62, 60], [3750, 1760, 48, 60], [4160, 1860, 118, 130], [4230, 2080, 92, 120], [4200, 2220, 66, 70], [4420, 1930, 92, 130],
	[4180, 2560, 50, 90], [4050, 2480, 34, 70], [3880, 2300, 24, 50], [4300, 2960, 40, 60], [4130, 2900, 30, 60], [4240, 2660, 42, 50], [4900, 1500, 160, 300],
	# the hills that close off Nizarke and Malta in the east
	[4990, 1960, 104, 130], [5070, 2230, 88, 130], [5080, 2500, 54, 110],
]

var _level := PackedFloat32Array()
var _coast := PackedFloat32Array()
var _rough := PackedFloat32Array()


## Metres from the water's edge of the river; negative in the river.
static func river_gap(p: Vector2) -> float:
	if p.x < 3380.0 or p.x > 3800.0 or p.y < 1480.0 or p.y > 2900.0:
		return 1000.0
	var best := INF
	for i in RIVER.size() - 1:
		var a := Vector2(RIVER[i].x, RIVER[i].z)
		var b := Vector2(RIVER[i + 1].x, RIVER[i + 1].z)
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		best = minf(best, p.distance_to(q) - lerpf(RIVER[i].y, RIVER[i + 1].y, a.distance_to(q) / a.distance_to(b)))
	return best


## Distance to the edge of a closed outline, negative inside it.
static func outside(outline: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in outline.size():
		best = minf(best, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, outline[i], outline[(i + 1) % outline.size()])))
	return -sqrt(best) if Geometry2D.is_point_in_polygon(p, outline) else sqrt(best)


## How much of a point belongs to this patch: it fades out towards the older land.
static func share(p: Vector2) -> float:
	if not AREA.has_point(p):
		return 0.0
	return smoothstep(0.0, 96.0, minf(p.x - AREA.position.x, p.y - AREA.position.y))


## "before" is the older ground, which the patch meets along its north and west edges.
func build(net, before: Callable) -> void:
	var size := COLS * ROWS
	_level.resize(size)
	_coast.resize(size)
	_rough.resize(size)
	var total := PackedFloat32Array()
	var count := PackedInt32Array()
	total.resize(size)
	count.resize(size)
	for i in net.points.size():
		if net.lens[i] <= 0.0 or net.decks[i] != 0:
			continue
		var p: Vector2 = net.points[i].lerp(net.points[i + 1], 0.5)
		if AREA.has_point(p):
			var k := _cell(p)
			total[k] += (net.heights[i] + net.heights[i + 1]) * 0.5
			count[k] += 1
	for row in ROWS:
		for col in COLS:
			var k := row * COLS + col
			var p := ORIGIN + Vector2(col, row) * CELL
			_coast[k] = -outside(SHORE, p)
			var style := Plan.style(p)
			# Bare mountains in the north, softer hills by the sea.
			_rough[k] = 0.4 if style in [Plan.MARKET, Plan.BEACH] else (1.2 if style == Plan.SUBURB else lerpf(26.0, 9.0, smoothstep(1700.0, 2300.0, p.y)))
			if count[k] == 0 and river_gap(p) < 30.0 and p.y > 1760.0:
				total[k] = 5.5 if p.x < 3568.0 else 8.0
				count[k] = 1
	for peak: Array in PEAKS:
		var at := Vector2(peak[0], peak[1])
		var reach := maxf(CELL * 0.72, float(peak[3]) * 0.34)
		for col in range(maxi(0, ceili((at.x - ORIGIN.x - reach) / CELL)), mini(COLS - 1, floori((at.x - ORIGIN.x + reach) / CELL)) + 1):
			for row in range(maxi(0, ceili((at.y - ORIGIN.y - reach) / CELL)), mini(ROWS - 1, floori((at.y - ORIGIN.y + reach) / CELL)) + 1):
				var k := row * COLS + col
				if count[k] == 0 and (ORIGIN + Vector2(col, row) * CELL).distance_to(at) <= reach:
					total[k] = peak[2]
					count[k] = 1
	for k in size:
		if count[k] > 0:
			_level[k] = total[k] / count[k]
			count[k] = 1
		else:
			var p := ORIGIN + Vector2(k % COLS, k / COLS) * CELL
			_level[k] = 0.0 if _coast[k] < -40.0 else float(before.call(p))
			if _coast[k] < -40.0 or k % COLS == 0 or k < COLS:
				count[k] = 1
	# The older ground is a good first guess, so a few sweeps over ever smaller steps do.
	for step: int in [8, 4, 2, 1]:
		for turn in 16:
			for row in range(0, ROWS, step):
				for col in range(0, COLS, step):
					var k := row * COLS + col
					if count[k] == 0:
						_level[k] = (_level[k - step] + _level[k + step if col + step < COLS else k - step]
							+ _level[k - step * COLS] + _level[k + step * COLS if row + step < ROWS else k - step * COLS]) * 0.25
		if step > 1:
			# Carry the result to the cells in between.
			for row in range(0, ROWS - step, step):
				for col in range(0, COLS - step, step):
					var a := row * COLS + col
					for y in step:
						for x in step:
							var k := a + y * COLS + x
							if count[k] == 0 and x + y > 0:
								_level[k] = lerpf(lerpf(_level[a], _level[a + step], float(x) / step), lerpf(_level[a + step * COLS], _level[a + step * COLS + step], float(x) / step), float(y) / step)


static func _cell(p: Vector2) -> int:
	var at := ((p - ORIGIN) / CELL).round().clamp(Vector2.ZERO, Vector2(COLS - 1, ROWS - 1))
	return int(at.y) * COLS + int(at.x)


static func _read(data: PackedFloat32Array, p: Vector2) -> float:
	var at := ((p - ORIGIN) / CELL).clamp(Vector2.ZERO, Vector2(COLS - 1.001, ROWS - 1.001))
	var c := int(at.x)
	var r := int(at.y)
	var k := r * COLS + c
	var u := at.x - c
	return lerpf(lerpf(data[k], data[k + 1], u), lerpf(data[k + COLS], data[k + COLS + 1], u), at.y - r)


func level(p: Vector2) -> float:
	return _read(_level, p)


func inland(p: Vector2) -> float:
	return _read(_coast, p)


func roughness(p: Vector2) -> float:
	return _read(_rough, p)


## What people and water made of the hills: applied to the land before the roads are cut.
static func carve(p: Vector2, land: float, noise: float) -> float:
	for pad in PADS:
		var away := p.distance_to(Vector2(pad.x, pad.z)) - pad.w
		if away < 42.0:
			land = lerpf(pad.y, land, smoothstep(14.0, 42.0, away))
	if p.x < 3380.0:
		return land
	if p.y < 1660.0 and p.x < 3860.0:
		var side := outside(LAKE, p)
		if side < 60.0:
			# A shelving bed, and a rim nowhere lower than the water.
			land = maxf(land, LAKE_LEVEL + 1.5 + maxf(0.0, side - 8.0) * 0.25) if side > 6.0 else LAKE_LEVEL + 1.5 * smoothstep(-2.0, 6.0, side) - clampf(-side * 0.5, 0.0, 14.0)
		land = maxf(minf(land, 400.0), dam(p))
		var beside := beside_dam(p)
		if beside < 26.0:
			# The valley that the dam closes: its face is open, rock rises on both sides.
			land = lerpf(dam(p), land, smoothstep(0.0, 26.0, beside + noise * 3.0))
	var gap := river_gap(p)
	if gap < 70.0:
		# Steep rock in the gorge, a green bank in town.
		var bank := lerpf(34.0, 22.0, smoothstep(1700.0, 1900.0, p.y))
		land = lerpf(BED, land, smoothstep(-7.0, bank, gap + noise * 3.0))
		if p.y < 1660.0:
			land = maxf(land, dam(p))
	for pad in PADS:
		var away := p.distance_to(Vector2(pad.x, pad.z)) - pad.w
		if away < 24.0:
			land = maxf(land, lerpf(pad.y, land, smoothstep(9.0, 24.0, away)))
	if p.x > 3690.0 and p.y > 1900.0 and p.y < 2260.0 and p.x < 4010.0:
		var edge := outside(ROCK, p) + noise * 4.0
		# A wall of rock, then the scree below it.
		land = lerpf(minf(maxf(land, ROCK_LEVEL - 24.0 - edge * 0.35), ROCK_LEVEL), land, smoothstep(14.0, 60.0, edge)) if edge > 9.0 else lerpf(ROCK_LEVEL, maxf(land, ROCK_LEVEL - 24.0), smoothstep(0.0, 9.0, edge))
	return land


## Height of the dam's own slopes here, far below ground elsewhere.
static func dam(p: Vector2) -> float:
	var q := Geometry2D.get_closest_point_to_segment(p, DAM[0], DAM[1])
	return DAM_LEVEL - 0.56 * maxf(0.0, p.distance_to(q) - 9.0)


## Metres from the open face below the crest, which narrows towards the river; negative
## on it and far away elsewhere.
static func beside_dam(p: Vector2) -> float:
	var ahead := (DAM[1] - DAM[0]).normalized()
	var q := p - (DAM[0] + DAM[1]) * 0.5
	var down := q.dot(Vector2(-ahead.y, ahead.x))
	if down < 4.0 or down > 128.0:
		return 1000.0
	var t := clampf((down - 8.0) / 112.0, 0.0, 1.0)
	return absf(q.dot(ahead) + 20.0 * t) - lerpf(84.0, 45.0, t)


## On the built face of the dam rather than on the hillside.
static func on_dam(p: Vector2, h: float) -> bool:
	return p.x > 3480.0 and p.x < 3730.0 and p.y > 1440.0 and p.y < 1620.0 and absf(h - dam(p)) < 0.6
