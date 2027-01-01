extends "res://car_mesh.gd"
## Lofted coachwork for the catalog cars after the first five. A design from
## designs.gd supplies curves along the car; this file turns them into panels,
## arches, glass and an interior. fleet.gd adds each model's face and trim.
##
## Metres, forward is -Z, origin on the contact plane. UV.y marks the zones that
## customisation recolours without a rebuild (see livery.gd).

const Panels = preload("res://car_mesh.gd")
const SECOND = 1.0 # two-tone panels
const LEATHER = 2.0 # interior trim
const RIMS = 3.0
const CALIPERS = 4.0
const LAMPS = 5.0
const LINER = Color("070a12")
const LENS = Color("ff1630")
const AMBER = Color("ff8b24")
const SCREEN = Color("5579a0")
const SIDEGLASS = Color("405878")

## Columns of a section: across the top, round the shoulder and down the side. "split"
## counts rows of cladding from the sill, so finer sections keep the coarse lines.
const ACROSS = [0.0, 0.30, 0.56, 0.74, 0.88, 1.0]
const ARC = [60.0, 30.0, 0.0]
const DOWN = [0.16, 0.32, 0.48, 0.62, 0.76, 0.88, 1.0]
const FINE_ACROSS = [0.0, 0.15, 0.30, 0.43, 0.56, 0.65, 0.74, 0.81, 0.88, 0.94, 1.0]
const FINE_ARC = [75.0, 60.0, 45.0, 30.0, 15.0, 0.0]
const FINE_DOWN = [0.08, 0.16, 0.24, 0.32, 0.40, 0.48, 0.55, 0.62, 0.69, 0.76, 0.82, 0.88, 0.94, 1.0]

var design: Dictionary
var detail: bool
var fine: bool # close to the camera, on the two upper graphics presets
var zone := 0.0
var glazing: Panels
var length: float
var width: float
var front: float
var rear: float
var radius: float
var opening: float # radius of the wheel opening
var rounding: float
var bare := false # leave off every factory spoiler
var corner: int # column where the side begins


func _init(data: Dictionary, high: bool, grade := 1) -> void:
	design = data
	detail = high
	fine = high and grade > 1
	length = data.size[0]
	width = data.size[1]
	front = data.size[2]
	rear = data.size[3]
	radius = data.size[4]
	opening = radius + data.get("gap", 0.045)
	rounding = data.get("round", 0.09)


func _vertex(p: Vector3, n: Vector3, c: Color, finish: int) -> void:
	points.append(p)
	normals.append(n)
	colors.append(c)
	tags.append(Vector2(finish, zone))


## Monotone cubic through [x, y] pairs: smooth, and never overshoots a corner.
static func along(curve: Array, x: float) -> float:
	var last := curve.size() - 1
	if x <= curve[0][0]: return curve[0][1]
	if x >= curve[last][0]: return curve[last][1]
	var i := 0
	while x > curve[i + 1][0]: i += 1
	var h: float = curve[i + 1][0] - curve[i][0]
	var slope: float = (curve[i + 1][1] - curve[i][1]) / h
	var a := _tangent(curve, i, slope)
	var b := _tangent(curve, i + 1, slope)
	var t: float = (x - curve[i][0]) / h
	var u := 1.0 - t
	return (1.0 + 2.0 * t) * u * u * curve[i][1] + t * u * u * h * a + t * t * (3.0 - 2.0 * t) * curve[i + 1][1] - t * t * u * h * b


static func _tangent(curve: Array, i: int, slope: float) -> float:
	if i == 0 or i == curve.size() - 1: return slope
	var before: float = (curve[i][1] - curve[i - 1][1]) / (curve[i][0] - curve[i - 1][0])
	var after: float = (curve[i + 1][1] - curve[i][1]) / (curve[i + 1][0] - curve[i][0])
	return 0.0 if before * after <= 0.0 else 2.0 * before * after / (before + after)


# --- The lower body as a surface: these also place every lamp, groove and decal.

func _gap(z: float) -> float:
	return minf(absf(z - front), absf(z - rear))

func half(z: float) -> float:
	return width * along(design.plan, z) + design.get("hips", 0.0) * (1.0 - smoothstep(0.1, 0.75, _gap(z)))

func floor_at(z: float) -> float:
	return along(design.sill, z) if design.has("sill") else 0.16

func arch(z: float) -> float:
	var gap := _gap(z)
	if gap > opening: return 0.0
	var n: float = design.get("square", 2.0)
	return radius + pow(maxf(0.0, pow(opening, n) - pow(gap, n)), 1.0 / n)

func shoulder(z: float) -> float:
	var h := along(design.side, z)
	# Keep metal above the tyre: the fender swells over the wheel where it must.
	var gap := _gap(z)
	var need: float = radius + opening + rounding + design.get("lid", 0.045)
	if need > h: h = lerpf(h, need, 1.0 - smoothstep(opening * 0.55, opening * 1.9, gap))
	return h

func surface(x: float, z: float) -> float:
	var w := half(z)
	var inner := w - rounding * 1.1
	var f := clampf(absf(x) / inner, 0.0, 1.0)
	var h: float = along(design.top, z) + design.get("crown", 0.03) * (1.0 - f * f)
	var sh := shoulder(z)
	var y := lerpf(h, sh, smoothstep(design.get("valley", 0.62), design.get("crest", 1.0), f))
	if absf(x) > inner:
		var a := minf(1.0, (absf(x) - inner) / (rounding * 1.1))
		y = sh - rounding * (1.0 - sqrt(1.0 - a * a))
	return y

func _dish(z: float, y: float) -> float:
	var start := shoulder(z) - rounding
	var t := clampf((start - y) / maxf(0.05, start - floor_at(z)), 0.0, 1.0)
	return along(design.flank, t)

## Fore and aft offset of the end caps: rounded in plan and leaning in profile.
func _push(end: float, x: float, y: float) -> float:
	var bow: Array = design.bow
	var back := along(design.nose if end < 0.0 else design.tail, y)
	return back + bow[0 if end < 0.0 else 1] * pow(clampf(absf(x) / width, 0.0, 1.0), design.get("curve", 2.4))

func _blend(z: float) -> float:
	var near := (absf(front) if z < 0.0 else rear) + opening
	return smoothstep(minf(near, length - 0.12), length, absf(z))

func _placed(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z - signf(z) * _push(signf(z), x, y) * _blend(z))

## Station whose displaced surface passes through a real position.
func _station(x: float, y: float, z: float) -> float:
	var guess := z
	for i in 3: guess = clampf(z + signf(z) * _push(signf(z), x, y) * _blend(guess), -length, length)
	return guess

func side(s: float, z: float, y: float, lift: float = 0.008) -> Vector3:
	var at := _station(half(z), y, z)
	var sh := shoulder(at)
	var x := half(at) - _dish(at, y)
	if y > sh - rounding:
		var a := clampf((y - sh + rounding) / rounding, 0.0, 1.0)
		x = half(at) - rounding * 1.1 * (1.0 - sqrt(1.0 - a * a))
	return Vector3(s * (x + lift), y, z)

func top(x: float, z: float, lift: float = 0.008) -> Vector3:
	var at := _station(x, surface(x, z), z)
	return Vector3(x, surface(x, at) + lift, z)

func face(end: float, x: float, y: float, lift: float = 0.0) -> Vector3:
	return Vector3(x, y, end * (length - _push(end, x, y) + lift))


# --- Lofting. rows run front to back, columns outwards and down on the right side.
# paint(i, j) returns [mesh, tint, finish] for a quad, or an empty array to skip it.

func loft(rows: Array, s: float, paint: Callable, creases: Array = [], flip: bool = false) -> void:
	var nr := rows.size()
	var nc: int = rows[0].size()
	var faces := PackedVector3Array()
	for i in nr - 1:
		var p: PackedVector3Array = rows[i]
		var q: PackedVector3Array = rows[i + 1]
		for j in nc - 1:
			var n := (q[j] - p[j + 1]).cross(q[j + 1] - p[j])
			faces.append(-n if flip else n)
	var mirror := Vector3(s, 1.0, 1.0)
	var turned := (s < 0.0) != flip
	for i in nr - 1:
		for j in nc - 1:
			var look: Array = paint.call(i, j)
			if look.is_empty() or faces[i * (nc - 1) + j].length_squared() < 1e-12: continue
			var mesh_out: Panels = look[0]
			var first := mesh_out.points.size()
			for k in 4:
				var vi := i + (0 if k < 2 else 1)
				var vj := j + (1 if k == 1 or k == 2 else 0)
				var n := Vector3.ZERO
				for a in [vi - 1, vi]:
					if a < 0 or a >= nr - 1: continue
					for b in [vj - 1, vj]:
						if b < 0 or b >= nc - 1 or (b != j and vj in creases): continue
						n += faces[a * (nc - 1) + b]
				mesh_out._vertex(rows[vi][vj] * mirror, (n * mirror).normalized(), look[1], look[2])
			var order := [0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]
			for k: int in order: mesh_out.indices.append(first + k)


func _stations() -> PackedFloat32Array:
	var result := PackedFloat32Array([-length])
	var steps := (20 if fine else 10) if detail else 4
	if detail: result.append_array([-length + 0.05, -length + 0.14])
	var before := -length + (0.26 if detail else 0.0)
	for axle in [front, rear]:
		var a: float = axle - opening - 0.008
		if a > before + 0.05:
			if detail and a - before > 0.5:
				for k in [0.33, 0.66]: result.append(lerpf(before, a, k))
			result.append(a)
		for i in steps + 1: result.append(axle - opening * cos(i * PI / steps))
		before = axle + opening + 0.008
		result.append(before)
	for z: float in design.get("cuts", []): result.append(z)
	if detail: result.append_array([length - 0.14, length - 0.05])
	result.append(length)
	result.sort()
	var unique := PackedFloat32Array([result[0]])
	for z in result:
		if z - unique[-1] > 0.004:
			if fine and z - unique[-1] > 0.07: # halve what is still long
				var parts := ceili((z - unique[-1]) / 0.11)
				var from := unique[-1]
				for k in range(1, parts): unique.append(lerpf(from, z, float(k) / parts))
			unique.append(z)
	return unique


func _section(z: float) -> PackedVector3Array:
	var w := half(z)
	var sh := shoulder(z)
	var inner := w - rounding * 1.1
	var row := PackedVector3Array()
	for f in ((FINE_ACROSS if fine else ACROSS) if detail else [0.0, 0.74, 1.0]):
		row.append(_placed(inner * f, surface(inner * f, z), z))
	for angle in ((FINE_ARC if fine else ARC) if detail else [0.0]):
		var t := deg_to_rad(angle)
		var x := inner + rounding * 1.1 * cos(t)
		var y := sh - rounding + rounding * sin(t)
		row.append(_placed(x, y, z))
	corner = row.size() - 1
	var bottom := maxf(floor_at(z), minf(arch(z), sh - rounding - 0.012))
	for t in ((FINE_DOWN if fine else DOWN) if detail else [DOWN[-2] if design.has("split") else 0.5, 1.0]):
		var y := lerpf(sh - rounding, bottom, t)
		row.append(_placed(w - _dish(z, y), y, z))
	return row


## Beds and open cockpits remove the top panel between two stations.
func _open(z: float) -> bool:
	return design.has("well") and z > design.well[0] and z < design.well[1]


func hull(s: float) -> void:
	var stations := _stations()
	var rows := []
	for z in stations: rows.append(_section(z))
	var last := rows.size() - 1
	var columns: int = rows[0].size()
	var inner_column := corner - ((FINE_ARC.size() if fine else ARC.size()) if detail else 1)
	var body_paint := [self, WHITE, COAT]
	var split: float = design.get("split", -1.0) * (2.0 if fine else 1.0)
	loft(rows, s, func(i, j):
		if j < inner_column and _open((stations[i] + stations[i + 1]) * 0.5): return []
		if split > 0.0 and j >= columns - 1 - split: return [self, design.get("cladding", CARBON), MATTE]
		return body_paint, [corner] if design.get("crease", false) else [])
	# Wheel housings and the rolled edge of the sills.
	var recess := Vector3(-0.29, 0.0, 0.0)
	for i in last:
		var a: Vector3 = rows[i][-1]
		var b: Vector3 = rows[i + 1][-1]
		if arch(stations[i]) > 0.0 or arch(stations[i + 1]) > 0.0:
			var axle := front if a.z < 0.0 else rear
			_mirrored(s, [a, b, b + recess, a + recess], Vector3(0, axle, 0), LINER)
			tri(Vector3(s * (a.x + recess.x), a.y, a.z), Vector3(s * (b.x + recess.x), b.y, b.z),
				Vector3(s * (width - 0.30), 0.17, axle), s * X, LINER)
	for end in [-1.0, 1.0]: _cap(end, s, rows[0 if end < 0.0 else last])
	# Floor pan
	for i in range(0, last, 1 if detail else 4):
		var k := mini(i + (1 if detail else 4), last)
		var a: Vector3 = rows[i][-1]
		var b: Vector3 = rows[k][-1]
		var ya := floor_at(stations[i])
		var yb := floor_at(stations[k])
		quad(Vector3(0, ya, a.z), Vector3(s * (a.x - 0.02 if arch(stations[i]) == 0.0 else width - 0.3), ya, a.z),
			Vector3(s * (b.x - 0.02 if arch(stations[k]) == 0.0 else width - 0.3), yb, b.z), Vector3(0, yb, b.z), -Y, INK)
	if design.has("well"): _well(s)


func _mirrored(s: float, p: Array, outward: Vector3, tint: Color, finish: int = MATTE) -> void:
	var m := Vector3(s, 1, 1)
	quad(p[0] * m, p[1] * m, p[2] * m, p[3] * m, outward * m, tint, finish)


## Bumper surface. Shares its border with the first or last section.
func _cap(end: float, s: float, edge: PackedVector3Array) -> void:
	var rows := []
	var low := edge.size() - 1
	var steps := [corner] if not detail else []
	if detail:
		for j in range(corner, low + 1): steps.append(j)
	else: steps.append_array([low - 1, low] if design.has("split") else [low]) # keeps the cladding line
	for j: int in steps:
		var row := PackedVector3Array()
		var t := (edge[corner].y - edge[j].y) / (edge[corner].y - edge[low].y)
		for k in corner + 1:
			var x := edge[k].x / edge[corner].x * edge[j].x
			row.append(face(end, x, lerpf(edge[k].y, edge[low].y, t)))
		rows.append(row)
	if end < 0.0: rows.reverse()
	var split: float = design.get("split", -1.0) * (2.0 if fine else 1.0)
	loft(rows, s, func(i, _j):
		var from_low: int = i if end < 0.0 else rows.size() - 2 - i
		return [self, design.get("cladding", CARBON), MATTE] if from_low < split else [self, WHITE, COAT])


func _well(s: float) -> void:
	var well: Array = design.well # front, back, floor, tint
	var z0: float = well[0]
	var z1: float = well[1]
	var tint: Color = well[3]
	var steps := 5 if detail else 1
	for i in steps:
		var a := lerpf(z0, z1, float(i) / steps)
		var b := lerpf(z0, z1, float(i + 1) / steps)
		var xa := half(a) - rounding * 1.1
		var xb := half(b) - rounding * 1.1
		quad(Vector3(s * xa, surface(xa, a) + 0.004, a), Vector3(s * xb, surface(xb, b) + 0.004, b), Vector3(s * xb, well[2], b), Vector3(s * xa, well[2], a), -s * X, tint)
		quad(Vector3(0, well[2], a), Vector3(s * xa, well[2], a), Vector3(s * xb, well[2], b), Vector3(0, well[2], b), Y, tint.lightened(0.05))
	for z in [z0, z1]:
		var x := half(z) - rounding * 1.1
		quad(Vector3(0, surface(0, z) + 0.004, z), Vector3(s * x, surface(x, z) + 0.004, z), Vector3(s * x, well[2], z), Vector3(0, well[2], z), Z * (1.0 if z == z0 else -1.0), tint)


# --- Glasshouse

func cabin_height(z: float) -> float:
	return along(design.roof, z)

## Half width of the cabin where it meets the body.
func waist(z: float) -> float:
	return (half(z) - rounding * 1.1) * design.get("tuck", 0.965)

func roof_half(z: float) -> float:
	return along(design.cant, z)

func _cabin_row(z: float) -> PackedVector3Array:
	var cowl: float = design.roof[0][0]
	var deck: float = design.roof[-1][0]
	var crest: Array = design.glass # end of the screen, start of the rear window
	var wt := roof_half(z)
	var y := cabin_height(z)
	var arc: float = design.get("dome", 0.028)
	var drop: float = design.get("rail", 0.055)
	var bows: Array = design.get("screens", [0.11, 0.08])
	var f_bow: float = bows[0] * (1.0 - smoothstep(crest[0], lerpf(crest[0], crest[1], 0.5), z))
	var r_bow: float = bows[1] * smoothstep(lerpf(crest[0], crest[1], 0.5), crest[1], z)
	var xb := waist(z)
	var yb := surface(xb, z) - 0.014
	var skew := along(design.skew, z) if design.has("skew") else 0.0
	var row := PackedVector3Array()
	for f in (([0.0, 0.18, 0.36, 0.52, 0.68, 0.80, 0.915, 1.0] if fine else [0.0, 0.36, 0.68, 0.915, 1.0]) if detail else [0.0, 0.68, 1.0]):
		var x: float = wt * f
		var h: float = y - arc * f * f - (drop * 0.22 if f == 0.915 else 0.0) - (drop if f == 1.0 else 0.0)
		var shift: float = (r_bow - f_bow) * (1.0 - f * f)
		var ground := surface(x, z + shift) - 0.012
		if z <= cowl + 0.001 or z >= deck - 0.001: h = minf(h, ground)
		row.append(Vector3(x, maxf(h, ground), z + shift))
	# Side glass bulges slightly between the rail and the waist.
	var c := row[-1]
	for t in (([0.25, 0.5, 0.75, 1.0] if fine else [0.5, 1.0]) if detail else [1.0]):
		var yy := lerpf(c.y, minf(yb, c.y), t)
		row.append(Vector3(lerpf(c.x, maxf(xb, c.x), t) + 0.012 * sin(PI * t), yy, z + skew * (c.y - yy)))
	return row

func cabin(s: float) -> void:
	if not design.has("roof"): return
	var windows: Panels = glazing if detail else self
	var cowl: float = design.roof[0][0]
	var deck: float = design.roof[-1][0]
	var crest: Array = design.glass
	var zs: Array = [cowl, crest[0], crest[1], deck]
	if detail:
		zs.append_array([lerpf(cowl, crest[0], 0.35), lerpf(cowl, crest[0], 0.7), lerpf(crest[1], deck, 0.5)])
		if fine: for t in [0.12, 0.24, 0.47, 0.58, 0.85]: zs.append_array([lerpf(cowl, crest[0], t), lerpf(crest[1], deck, t)])
		var roof_steps := maxi(3, roundi((crest[1] - crest[0]) / (0.14 if fine else 0.42)))
		for i in range(1, roof_steps): zs.append(lerpf(crest[0], crest[1], float(i) / roof_steps))
	for w: Array in design.windows: zs.append_array([w[0], w[1]])
	zs.sort()
	var stations := [zs[0]]
	for z: float in zs:
		if z - stations[-1] > 0.02: stations.append(z)
	var rows := []
	for z: float in stations: rows.append(_cabin_row(z))
	var over := (7 if fine else 4) if detail else 2
	var rear_glass: bool = design.get("rear_glass", true)
	var tone: Color = design.get("roof_tint", WHITE)
	var roof_finish: int = design.get("roof_finish", COAT)
	var look := func(i, j):
		var z: float = (stations[i] + stations[i + 1]) * 0.5
		if j < over - 1:
			if z < crest[0] or (z > crest[1] and rear_glass): return [windows, SCREEN if z < 0.0 else SIDEGLASS, GLASS]
			return [self, tone, roof_finish]
		if j == over - 1: return [self, tone, roof_finish]
		for w: Array in design.windows:
			if z > w[0] and z < w[1]: return [windows, SIDEGLASS, GLASS]
		return [self, WHITE, COAT]
	loft(rows, s, look, [over])
	if not detail: return
	var trim: Color = design.get("window_trim", INK)
	var trim_finish: int = design.get("window_finish", MATTE)
	var m := Vector3(s, 1, 1)
	for i in rows.size() - 1:
		var a: PackedVector3Array = rows[i]
		var b: PackedVector3Array = rows[i + 1]
		var z: float = (stations[i] + stations[i + 1]) * 0.5
		# Black frit beside the screens, a rubber along the rail and trim along the waist.
		if z < crest[0] or (z > crest[1] and rear_glass):
			strip(a[over - 1] * m + Y * 0.004, b[over - 1] * m + Y * 0.004, 0.022, Y, INK)
		if design.windows.any(func(w): return z > w[0] and z < w[1]):
			strip(a[over] * m + s * X * 0.005, b[over] * m + s * X * 0.005, 0.016, s * X, trim, trim_finish)
			strip(a[-1] * m + s * X * 0.007 + Y * 0.012, b[-1] * m + s * X * 0.007 + Y * 0.012, 0.022, s * X, trim, trim_finish)
	for z: float in design.get("pillars", []):
		var row := _cabin_row(z)
		var wide: float = design.get("pillar", 0.07)
		for j in range(over, row.size() - 1):
			strip(row[j] * m + s * X * 0.006, row[j + 1] * m + s * X * 0.006, wide, s * X, design.get("pillar_tint", INK), design.get("pillar_finish", MATTE))
	for z: float in ([cowl, deck] if rear_glass else [cowl]):
		var row := _cabin_row(z)
		for j in over:
			quad(row[j] * m + Y * 0.012, row[j + 1] * m + Y * 0.012, row[j + 1] * m - Y * 0.06, row[j] * m - Y * 0.06, Z * signf(z), INK)


# --- Shared fittings

## Rolled lip around a wheel opening. wide also covers over-fenders and body kits.
func arch_lip(s: float, axle: float, band: float, flare: float, tint: Color, finish: int, foot: float = -1.0) -> void:
	var n: float = 2.0 / design.get("square", 2.0)
	var rows := []
	var steps := (24 if fine else 14) if detail else 5
	var low := foot if foot > 0.0 else floor_at(axle) + 0.03
	for i in range(-1, steps + 2):
		var t := clampf(float(i) / steps, 0.0, 1.0) * PI
		var c := cos(t)
		var dz := -signf(c) * pow(absf(c), n) if absf(c) > 0.001 else 0.0
		var dy := pow(sin(t), n) if sin(t) > 0.0 else 0.0
		var row := PackedVector3Array()
		for k in [[opening + band, 0.004], [opening + band * 0.72, flare * 0.8], [opening + 0.012, flare], [opening - 0.012, flare - 0.012], [opening - 0.014, -0.10]]:
			var y: float = radius + k[0] * dy if i >= 0 and i <= steps else low
			var z: float = axle + k[0] * dz
			var body_y: float = clampf(y, floor_at(z), shoulder(z) - rounding * 0.3)
			var at := side(1.0, clampf(z, -length + 0.03, length - 0.03), body_y, 0.0)
			row.append(Vector3(at.x + k[1], minf(y, shoulder(z) + flare * 0.3), z))
		rows.append(row)
	# Rows sweep over the wheel, so columns run towards the hub.
	loft(rows, s, func(_i, _j): return [self, tint, finish], [2, 3])


func slab(end: float, s: float, p: Array, lift: float, tint: Color, finish: int = MATTE, steps: int = 4) -> void:
	# p: four corners as x, y pairs on the bumper surface, in metres.
	_drape(p, steps, func(u, v): return face(end, u, v, lift) * Vector3(s, 1, 1), Z * end, tint, finish)


## Cover a four-sided outline with quads that follow a surface, so it never sinks in.
func _drape(p: Array, steps: int, place: Callable, outward: Vector3, tint: Color, finish: int) -> void:
	var across := steps if detail else maxi(1, steps / 3)
	var down := 1 if not detail else clampi(ceili(absf(p[1] - p[7]) / 0.075), 1, 5)
	for i in across:
		var t := float(i) / across
		var u := float(i + 1) / across
		for j in down:
			var v := float(j) / down
			var w := float(j + 1) / down
			var q: Array[Vector3] = []
			for k in [[t, v], [u, v], [u, w], [t, w]]:
				q.append(place.call(lerpf(lerpf(p[0], p[2], k[0]), lerpf(p[6], p[4], k[0]), k[1]),
					lerpf(lerpf(p[1], p[3], k[0]), lerpf(p[7], p[5], k[0]), k[1])))
			quad(q[0], q[1], q[2], q[3], outward, tint, finish)


func bar(end: float, s: float, x0: float, x1: float, y0: float, y1: float, high: float, lift: float, tint: Color, finish: int = MATTE, steps: int = 4) -> void:
	slab(end, s, [x0, y0, x1, y1, x1, y1 - high, x0, y0 - high], lift, tint, finish, steps)


func flank(s: float, p: Array, lift: float, tint: Color, finish: int = MATTE, steps: int = 3) -> void:
	# p: four corners as z, y pairs on the side of the body.
	_drape(p, steps, func(u, v): return side(s, u, v, lift), s * X, tint, finish)


func lid(s: float, p: Array, lift: float, tint: Color, finish: int = MATTE, steps: int = 3) -> void:
	# p: four corners as x, z pairs on the bonnet or boot.
	_drape(p, steps, func(u, v): return top(u, v, lift) * Vector3(s, 1, 1), Y, tint, finish)


func groove(s: float, path: Array, wide: float = 0.009, tint: Color = INK) -> void:
	# A panel gap down the side, as z, y pairs.
	for i in range(0, path.size() - 2, 2):
		var a := side(s, path[i], path[i + 1], 0.007)
		var b := side(s, path[i + 2], path[i + 3], 0.007)
		var m := side(s, (a.z + b.z) * 0.5, (a.y + b.y) * 0.5, 0.007)
		strip(a, m, wide, s * X, tint)
		strip(m, b, wide, s * X, tint)


func seam(s: float, path: Array, wide: float = 0.009, tint: Color = INK) -> void:
	# A panel gap across the bonnet or boot, as x, z pairs.
	for i in range(0, path.size() - 2, 2):
		var last := top(path[i], path[i + 1], 0.007)
		for k in 3:
			var t := (k + 1) / 3.0
			var next := top(lerpf(path[i], path[i + 2], t), lerpf(path[i + 1], path[i + 3], t), 0.007)
			strip(last * Vector3(s, 1, 1), next * Vector3(s, 1, 1), wide, Y, tint)
			last = next


func door(s: float, z0: float, z1: float, low: float, lean: float = 0.05) -> void:
	for z in [z0, z1]:
		var high := shoulder(z) - rounding * 0.4
		groove(s, [z, high, z - lean * 0.5, lerpf(high, low, 0.45), z - lean, low])
	groove(s, [z0 - lean, low, z1 - lean, low])


func handle(s: float, z: float, y: float, tint: Color = CARBON, finish: int = MATTE) -> void:
	var p := side(s, z, y, 0.012)
	box(p, Vector3(0.02, 0.034, 0.165), tint, finish)


func mirror(s: float, z: float, tint: Color = WHITE, finish: int = COAT, big: float = 1.0) -> void:
	var foot := Vector3(s * (waist(z) + 0.01), surface(waist(z), z) + 0.02, z)
	var p := Vector3(s * (half(z) + 0.075 * big), foot.y + 0.115 * big, z - 0.02)
	var x := s * X
	var head := Vector3(0.105, 0.075, 0.0) * big
	strip(foot, p - x * 0.08 * big - Y * 0.045 * big, 0.05, Z, CARBON)
	strip(foot, p - x * 0.08 * big - Y * 0.045 * big, 0.05, Y, CARBON)
	# A rounded shell tapering forward, glass at the back.
	var ring_back := []
	var ring_front := []
	for i in 8:
		var a := (i + 0.5) * TAU / 8.0
		var u := Vector3(cos(a) * head.x, sin(a) * head.y, 0.0)
		ring_back.append(p + u + Z * 0.05 * big)
		ring_front.append(p + u * 0.55 - Z * 0.075 * big)
	for i in 8:
		var k := (i + 1) % 8
		var outward: Vector3 = ring_back[i] + ring_back[k] - 2.0 * p
		quad(ring_back[i], ring_back[k], ring_front[k], ring_front[i], outward - Z * outward.z, tint, finish)
		tri(p - Z * 0.09 * big, ring_front[i], ring_front[k], -Z, tint, finish)
		tri(p + Z * 0.045 * big, ring_back[i], ring_back[k], Z, Color("a6c3d4"), GLASS)


## Round lamp lying on the bumper surface, with an optional raised bezel.
func disc(end: float, s: float, x: float, y: float, r: float, lift: float, tint: Color, finish: int, inner: float = 0.0, bezel: float = 0.0, rim: Color = ALLOY) -> void:
	var m := Vector3(s, 1, 1)
	var u := ((face(end, x + 0.04, y) - face(end, x - 0.04, y)) * m).normalized()
	var v := ((face(end, x, y + 0.04) - face(end, x, y - 0.04)) * m).normalized()
	var n := u.cross(v).normalized()
	if n.z * end < 0.0: n = -n
	var p := face(end, x, y) * m + n * lift
	var count := (30 if fine else 18) if detail else 8
	ring(p, u, v, inner, r, n, tint, finish, count)
	if bezel > 0.0:
		var out := bezel if detail else 0.0
		ring(p + n * out, u, v, r, r * 1.10, n, rim, METAL, count)
		if detail:
			ring(p + n * out, u, v, r * 1.10, r * 1.14, u + v, rim, METAL, count, -n * (bezel + lift + 0.01))
			ring(p, u, v, r, r, n, GRAPHITE, METAL, count, n * out)


## A solid moulding following the bumper: chrome bars, steel bumpers, splitters.
func beam(end: float, s: float, x0: float, x1: float, y: float, high: float, depth: float, tint: Color, finish: int = MATTE, sweep: float = 0.0) -> void:
	var count := 5 if detail else 2
	for i in count:
		var a := lerpf(x0, x1, float(i) / count)
		var b := lerpf(x0, x1, float(i + 1) / count)
		var ya := y + sweep * pow(a / maxf(x1, 0.01), 2.0)
		var yb := y + sweep * pow(b / maxf(x1, 0.01), 2.0)
		var h := high * 0.5
		var q := [face(end, a, ya + h, depth), face(end, b, yb + h, depth), face(end, b, yb - h, depth), face(end, a, ya - h, depth)]
		var r := [face(end, a, ya + h, -0.02), face(end, b, yb + h, -0.02), face(end, b, yb - h, -0.02), face(end, a, ya - h, -0.02)]
		_mirrored(s, q, Z * end, tint, finish)
		_mirrored(s, [r[0], r[1], q[1], q[0]], Y, tint, finish)
		_mirrored(s, [r[3], r[2], q[2], q[3]], -Y, tint, finish)
		if i == count - 1: _mirrored(s, [r[1], q[1], q[2], r[2]], X, tint, finish)


## Aerofoil across the car with a rounded nose, end plates and two posts.
func aerofoil(p: Vector3, reach: float, chord: float, tint: Color, finish: int, post: float, plate_high: float = 0.13, rake: float = 0.12) -> void:
	if bare: return
	var profile := [[-0.5, 0.0], [-0.44, 0.10], [-0.2, 0.15], [0.15, 0.13], [0.5, 0.05], [0.5, 0.0], [0.1, 0.02], [-0.3, -0.03], [-0.5, 0.0]]
	var tilt := Basis(X, rake)
	for i in profile.size() - 1:
		var a: Vector3 = p + tilt * Vector3(0, profile[i][1] * chord, profile[i][0] * chord)
		var b: Vector3 = p + tilt * Vector3(0, profile[i + 1][1] * chord, profile[i + 1][0] * chord)
		var n: Vector3 = tilt * Vector3(0, profile[i + 1][0] - profile[i][0], -(profile[i + 1][1] - profile[i][1]))
		quad(a - X * reach, a + X * reach, b + X * reach, b - X * reach, n, tint, finish)
	for s in [-1.0, 1.0]:
		if plate_high > 0.0: box(p + X * s * reach, Vector3(0.018, plate_high, chord * 1.12), tint, finish, tilt)
		if post > 0.0: box(p + X * s * reach * 0.62 - Y * post * 0.5 - Z * 0.02, Vector3(0.022, post, chord * 0.42), CARBON, MATTE, Basis(X, 0.16))


## Raised intake on the bonnet or roof. at gives the height of the panel.
func scoop(z0: float, z1: float, wide: float, high: float, at: Callable, tint: Color = WHITE, finish: int = COAT) -> void:
	for s in [-1.0, 1.0]:
		var a := Vector3(0, at.call(0.0, z0) + high, z0)
		var b := Vector3(s * wide * 0.86, at.call(wide * 0.86, z0) + high * 0.92, z0 + 0.02)
		var c := Vector3(s * wide, at.call(wide, z0) - 0.004, z0 + 0.03)
		var e := Vector3(0, at.call(0.0, z1) + 0.003, z1)
		var f := Vector3(s * wide * 0.80, at.call(wide * 0.80, z1) + 0.003, z1)
		var g := Vector3(s * wide * 0.92, at.call(wide * 0.92, z1) - 0.004, z1)
		quad(a, b, f, e, Y, tint, finish)
		quad(b, c, g, f, X * s, tint, finish)
		var d := Vector3(0, at.call(0.0, z0) - 0.004, z0 + 0.03)
		quad(a - Y * 0.014, b - Y * 0.014, c, d, -Z, LINER)
		quad(a, b, b - Y * 0.014, a - Y * 0.014, -Z, tint, finish)


## Dark lamp housing with a glowing lens inside. p as in slab().
func headlamp(s: float, p: Array, lens: Array) -> void:
	slab(-1.0, s, p, 0.008, LINER)
	zone = LAMPS
	slab(-1.0, s, lens, 0.018, ICE, HEAD)
	zone = 0.0

func taillamp(s: float, p: Array, lift: float = 0.014, tint: Color = LENS) -> void:
	slab(1.0, s, p, lift, tint, TAIL)

func slats(end: float, s: float, x: float, y0: float, y1: float, count: int, high: float, lift: float, tint: Color, finish: int = MATTE, taper: float = 0.0) -> void:
	if not detail: return
	for i in count:
		var t := float(i) / maxi(1, count - 1)
		bar(end, s, 0.0, x - taper * (1.0 - t), lerpf(y0, y1, t), lerpf(y0, y1, t), high, lift, tint, finish, 3)

func badge(y: float, end: float = -1.0, lift: float = 0.02) -> void:
	# A small winged diamond, shared by no real marque.
	var p := face(end, 0.0, y, lift)
	for s in [-1.0, 1.0]:
		tri(p + Y * 0.030, p + X * s * 0.022, p - Y * 0.030, Z * end, ALLOY, METAL)
		tri(p + X * s * 0.028 + Y * 0.012, p + X * s * 0.088 + Y * 0.020, p + X * s * 0.030 - Y * 0.012, Z * end, ALLOY, METAL)

func diffuser(high: float, wide: float, count: int, reach: float = 0.05, tint: Color = CARBON) -> void:
	var y := floor_at(length)
	for s in [-1.0, 1.0]:
		slab(1.0, s, [0.0, y + high, wide, y + high * 0.92, wide * 1.08, y + 0.01, 0.0, y + 0.01], 0.012, LINER)
		beam(1.0, s, 0.0, wide * 1.04, y + 0.012, 0.022, reach, tint)
	for i in count:
		var x := lerpf(-wide * 0.86, wide * 0.86, float(i) / maxi(1, count - 1))
		box(face(1.0, x, y + high * 0.45, reach * 0.3), Vector3(0.014, high * 0.9, reach * 1.7), tint, MATTE, Basis(X, -0.2))


func pipe(s: float, x: float, y: float, r: float, wide: float = 1.0, reach: float = 0.05, tint: Color = ALLOY) -> void:
	var p := face(1.0, x, y, reach) * Vector3(s, 1, 1)
	var u := X * wide
	var count := (22 if fine else 14) if detail else 6
	ring(p - Z * 0.14, u, Y, r * 0.96, r, Z * 0.15, GRAPHITE, METAL, count, Z * 0.14)
	ring(p, u, Y, r * 0.76, r, Z, tint, METAL, count)
	ring(p - Z * 0.02, u, Y, 0.0, r * 0.78, Z, LINER, MATTE, count)
	if detail: plume(p, u * r * 0.72)

func plume(p: Vector3, u: Vector3) -> void:
	# Nitro flames, folded away by the vertex shader until boosting.
	var v := Y * u.length()
	for i in 8:
		var a := i * PI / 4.0
		var q := p + (u * cos(a) + v * sin(a))
		var r := p + (u * cos(a + PI / 4.0) + v * sin(a + PI / 4.0))
		tri(q, r, p + Z * (0.59 if i % 2 == 0 else 0.54), Z, Color("258eff"), FIRE)
		tri(q + Z * 0.02, r + Z * 0.02, p + Z * 0.27, Z, Color("86ecff"), FIRE)


func plate(text: String, y: float, x: float = 0.0, wide: float = 0.5, end: float = 1.0, lift: float = 0.0) -> void:
	var p := face(end, x, y, 0.016 + lift)
	box(p, Vector3(wide, 0.125, 0.022), INK)
	box(p + Z * end * 0.012, Vector3(wide - 0.02, 0.108, 0.006), ALLOY, METAL)
	if end > 0.0:
		box(p + Z * 0.016 - X * (wide * 0.5 - 0.034), Vector3(0.042, 0.104, 0.003), Color("185bb2"))
		letters(text, p + X * 0.022 + Z * 0.018, X, Y, wide * 0.70, 0.066, INK, MATTE, 0.24)
	else:
		letters(text, p - Z * 0.018, -X, Y, wide * 0.74, 0.066, INK, MATTE, 0.24)


func script(text: String, y: float, wide: float, high: float = 0.045, end: float = 1.0, tint: Color = ALLOY, lift: float = 0.012) -> void:
	letters(text, face(end, 0.0, y, lift), X * end, Y, wide, high, tint, METAL, 0.15)


## Seats, dash, wheel and shelf seen through the glass. rows: seat rows as z.
func interior(style: Dictionary) -> void:
	var tint: Color = style.get("tint", GRAPHITE)
	var base: float = style.get("floor", 0.42)
	var dash_z: float = style.dash
	var w := waist(dash_z) - 0.02
	var beltline := surface(waist(dash_z), dash_z)
	zone = LEATHER
	# A dark tub hides the road below the windows.
	var back: float = style.back
	for s in [-1.0, 1.0]:
		quad(Vector3(s * w, base, dash_z - 0.25), Vector3(s * w, base, back), Vector3(s * w, beltline + 0.02, back), Vector3(s * w, beltline + 0.02, dash_z - 0.25), -s * X, CARBON)
	quad(Vector3(-w, base, dash_z - 0.25), Vector3(w, base, dash_z - 0.25), Vector3(w, base, back), Vector3(-w, base, back), Y, INK)
	quad(Vector3(-w, base, back), Vector3(w, base, back), Vector3(w, beltline + 0.02, back), Vector3(-w, beltline + 0.02, back), -Z, CARBON)
	box(Vector3(0, beltline - 0.05, dash_z), Vector3(w * 2.0, 0.17, 0.34), CARBON)
	box(Vector3(-0.36, beltline + 0.045, dash_z + 0.06), Vector3(0.34, 0.05, 0.2), INK)
	box(Vector3(0, beltline - 0.28, dash_z + 0.40), Vector3(0.17, 0.2, 0.62), INK)
	var hub := Vector3(-0.36, beltline + 0.01, dash_z + 0.29)
	var up := Vector3(0, 0.94, -0.34)
	ring(hub, X, up, 0.135, 0.165, Z, tint, MATTE, 20)
	strip(hub - X * 0.15, hub + X * 0.15, 0.035, Z, INK)
	box(hub, Vector3(0.09, 0.08, 0.05), INK)
	var line := 0
	for z: float in style.seats:
		var ceiling := cabin_height(z + 0.1) if design.has("roof") else beltline + 0.42
		for x: float in style.get("x", [-0.36, 0.36]) if line == 0 else style.get("bench", [-0.36, 0.36]):
			_seat(Vector3(x, base + 0.20, z), minf(ceiling - 0.13, base + 0.92), tint, style.get("piping", tint.lightened(0.3)))
		line += 1
	zone = 0.0

func _seat(p: Vector3, high: float, tint: Color, piping: Color) -> void:
	box(p - Z * 0.20, Vector3(0.46, 0.13, 0.48), tint)
	var rake := Vector3(0, 1, 0.20)
	var a := p + Z * 0.02
	var up := high - p.y
	for s in [-1.0, 1.0]:
		var o: Vector3 = X * s
		quad(a, a + o * 0.19, a + o * 0.185 + rake * up * 0.74, a + rake * up * 0.74, -Z, tint.lightened(0.06))
		quad(a + o * 0.19, a + o * 0.25 - Z * 0.09, a + o * 0.23 + rake * up * 0.70 - Z * 0.05, a + o * 0.185 + rake * up * 0.74, -Z - o, tint)
		quad(a + o * 0.25 - Z * 0.09, a + o * 0.23 + Z * 0.07, a + o * 0.21 + rake * up * 0.70 + Z * 0.07, a + o * 0.23 + rake * up * 0.70 - Z * 0.05, o, tint.darkened(0.2))
		strip(a + o * 0.188 - Z * 0.004, a + o * 0.183 + rake * up * 0.73 - Z * 0.004, 0.012, -Z, piping)
	quad(a - X * 0.23 + Z * 0.08, a + X * 0.23 + Z * 0.08, a + X * 0.2 + rake * up * 0.74 + Z * 0.06, a - X * 0.2 + rake * up * 0.74 + Z * 0.06, Z, tint.darkened(0.25))
	box(a + rake * up * 0.90, Vector3(0.25, up * 0.20, 0.09), tint)


## Brake calipers stay with the car while the wheels turn over them.
func calipers(s: float) -> void:
	zone = CALIPERS
	for axle: float in [front, rear]:
		var p := Vector3(s * (width - 0.05), radius + 0.04, axle - signf(axle) * radius * 0.42)
		box(p, Vector3(0.05, radius * 0.50, radius * 0.17), design.get("caliper", Color("d62420")))
	zone = 0.0


## Block wheels for distant cars, which never steer or spin visibly.
func far_wheels(s: float) -> void:
	for z in [front, rear]:
		var p := Vector3(s * (width - 0.006), radius, z)
		ring(p, Y, Z, 0.0, radius, s * X, RUBBER, MATTE, 8)
		ring(p, Y, Z, radius, radius, Vector3.ZERO, RUBBER, MATTE, 8, -s * X * 0.25)
		ring(p + s * X * 0.005, Y, Z, 0.0, radius * 0.62, s * X, design.get("far_rim", STEEL), METAL, 8)
