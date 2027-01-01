extends RefCounted
## Shared pieces of the buildings on Badinan Coast: plain walls, arches, domes,
## parapets, awnings. All in kit.gd's local space, +Z towards the road.

const Kit = preload("res://world/kit.gd")
const U := Vector3.UP
const F := Vector3.BACK
const R := Vector3.RIGHT
const PLASTER := [Color("e9dcc0"), Color("dfc9a2"), Color("efe7d6"), Color("d9bd94"), Color("e6d2b4"), Color("d8d0bd"), Color("cfae86"), Color("e3dccb")]
const LIME := [Color("c8b48d"), Color("bba57c"), Color("d2c19c"), Color("b39c75"), Color("c5b394")]
const TRIM := Color("efe6d2")
const PAVING := Color("b7aa92")
const SHADE := Color("3a3229")
const TURQUOISE := Color("2f8f9b")
const DOORS := [Color("2f6d8c"), Color("7a4a2c"), Color("2c7f79"), Color("8c3b34"), Color("4a5d7a")]
const CLOTH := [Color("c8503f"), Color("2f7a78"), Color("35597f"), Color("d59a3c"), Color("7d3f5f"), Color("b5683a")]
const PLAIN := 0.06 # a face kind that is never mistaken for foliage


## Like kit.block, but always rendered or stone walls, never brick.
static func walls(kit: Kit, base: Vector3, w: float, d: float, h: float, tint: Color, kind := 3.0, storey := 3.3, spacing := 2.9) -> void:
	var x := R * w * 0.5
	var z := F * d * 0.5
	var corner: Array[Vector3] = [base - x + z, base + x + z, base + x - z, base - x - z]
	var rise := U * h
	for i in 4:
		var a := corner[i]
		var b := corner[(i + 1) % 4]
		var bays := Vector2(maxf(1.0, roundf(a.distance_to(b) / spacing)), 1.0 if kind >= 4.0 else maxf(1.0, roundf(h / storey)))
		# The facade shader lays bricks where this seed has a large fraction.
		kit.quad(a, a + rise, b + rise, b, tint, kind, bays, (kit.rng.randi_range(0, 90) + 0.2) / 3.71)
	kit.quad(corner[0] + rise, corner[3] + rise, corner[2] + rise, corner[1] + rise, tint.lightened(0.08), PLAIN)


## The ground of a plot on a slope, with walls down to the hillside.
static func base(kit: Kit, w: float, d: float, tint: Color) -> void:
	kit.box(U * -3.0, Vector3(w, 6.0, d), tint, PLAIN)


## A low wall round a flat roof: its outside, top and inside, without hidden faces.
static func parapet(kit: Kit, base: Vector3, w: float, d: float, h: float, tint: Color, thick := 0.3) -> void:
	var out: Array[Vector3] = [Vector3(-w, 0, d) * 0.5, Vector3(w, 0, d) * 0.5, Vector3(w, 0, -d) * 0.5, Vector3(-w, 0, -d) * 0.5]
	var t := thick * 2.0
	var into: Array[Vector3] = [Vector3(t - w, 0, d - t) * 0.5, Vector3(w - t, 0, d - t) * 0.5, Vector3(w - t, 0, t - d) * 0.5, Vector3(t - w, 0, t - d) * 0.5]
	var rise := U * h
	for k in 4:
		var a := base + out[k]
		var b := base + out[(k + 1) % 4]
		var c := base + into[k]
		var e := base + into[(k + 1) % 4]
		kit.quad(a, a + rise, b + rise, b, tint, PLAIN)
		kit.quad(a + rise, c + rise, e + rise, b + rise, tint.lightened(0.06), PLAIN)
		kit.quad(e, e + rise, c + rise, c, tint.darkened(0.06), PLAIN)


## Merlons along a line.
static func battlement(kit: Kit, a: Vector3, b: Vector3, thick: float, tint: Color, step := 2.6) -> void:
	var n := maxi(1, int(a.distance_to(b) / step))
	var way := (b - a).normalized()
	var stand := kit.at
	for k in n:
		var at := a.lerp(b, (k + 0.5) / n)
		kit.at = stand * Transform3D(Basis(U, atan2(-way.z, way.x)), at)
		kit.box(U * 0.5, Vector3(step * 0.52, 1.0, thick), tint, PLAIN)
	kit.at = stand


## Height of a pointed arch, 0..1, at t from -1 to 1 across its opening.
static func curve(t: float) -> float:
	return pow(maxf(0.0, 1.0 - pow(absf(t), 1.75)), 0.58)


## A wall from "left" to "right" (as seen from outside) with one arched opening.
static func arch(kit: Kit, left: Vector3, right: Vector3, high: float, gap: float, spring: float, rise: float, tint: Color, depth := 0.5, steps := 5) -> void:
	var along := (right - left).normalized()
	var wide := left.distance_to(right)
	var into := U.cross(along) * depth # away from the viewer
	var mid := (left + right) * 0.5
	var a := mid - along * gap * 0.5
	var b := mid + along * gap * 0.5
	if wide > gap + 0.02:
		kit.quad(left, left + U * high, a + U * high, a, tint, PLAIN)
		kit.quad(b, b + U * high, right + U * high, right, tint, PLAIN)
	kit.quad(a, a + U * spring, a + U * spring + into, a + into, tint.darkened(0.25), PLAIN)
	kit.quad(b + into, b + U * spring + into, b + U * spring, b, tint.darkened(0.25), PLAIN)
	for k in steps:
		var t0 := -1.0 + 2.0 * k / steps
		var t1 := -1.0 + 2.0 * (k + 1) / steps
		var p := mid + along * gap * 0.5 * t0 + U * (spring + rise * curve(t0))
		var q := mid + along * gap * 0.5 * t1 + U * (spring + rise * curve(t1))
		kit.quad(p, Vector3(p.x, left.y + high, p.z), Vector3(q.x, left.y + high, q.z), q, tint, PLAIN)
		if depth > 0.0:
			kit.quad(p + into, p, q, q + into, tint.darkened(0.3), PLAIN)


## A row of arches between two points; "every" is the spacing wanted.
static func arcade(kit: Kit, left: Vector3, right: Vector3, high: float, every: float, tint: Color, depth := 0.5, steps := 5) -> int:
	var n := maxi(1, roundi(left.distance_to(right) / every))
	for k in n:
		var a := left.lerp(right, float(k) / n)
		var b := left.lerp(right, float(k + 1) / n)
		var wide := a.distance_to(b)
		arch(kit, a, b, high, wide * 0.78, high * 0.58, high * 0.3, tint, depth, steps)
	return n


## Dome on a round drum.
static func dome(kit: Kit, base: Vector3, radius: float, h: float, tint: Color, sides := 12, rings := 5, point := 0.0) -> void:
	var last := radius
	var low := 0.0
	for k in rings:
		var a := (k + 1.0) / rings * PI * 0.5
		var r := radius * cos(a) + point * radius * sin(a * 2.0) * 0.5
		if k == rings - 1: r = 0.02
		var y := h * sin(a)
		kit.drum(base + U * low, last, y - low, tint.darkened(0.06 * (k % 2)), PLAIN, r, sides, false)
		last = r
		low = y


## A thin crescent on a stem.
static func crescent(kit: Kit, at: Vector3, size := 0.7) -> void:
	kit.box(at + U * size, Vector3(0.1, size * 2.0, 0.1), Kit.GOLD)
	for k in 5:
		var a := deg_to_rad(-60.0 + k * 60.0) - PI * 0.5
		var b := a + deg_to_rad(60.0)
		kit.beam(at + U * size * 2.6 + Vector3(cos(a), sin(a), 0) * size * 0.6, at + U * size * 2.6 + Vector3(cos(b), sin(b), 0) * size * 0.6, 0.14, Kit.GOLD)


## Striped cloth leaning out from a wall at z.
static func awning(kit: Kit, x: float, z: float, w: float, y: float, out: float, tint: Color) -> void:
	var n := maxi(2, roundi(w / 1.1))
	for k in n:
		var a := x - w * 0.5 + w * k / n
		var b := x - w * 0.5 + w * (k + 1) / n
		kit.quad(Vector3(a, y - 0.75, z + out), Vector3(a, y, z), Vector3(b, y, z), Vector3(b, y - 0.75, z + out), tint if k % 2 else Color("f1ebdd"), PLAIN)


## What stands on a flat roof: water tank, dish, a few poles.
static func roof_life(kit: Kit, at: Vector3, w: float, d: float) -> void:
	var x := kit.rng.randf_range(-0.3, 0.3) * w
	var z := -kit.rng.randf_range(0.1, 0.32) * d
	kit.box(at + Vector3(x, 0.5, z), Vector3(1.5, 1.0, 1.5), Color("8c8578"))
	kit.drum(at + Vector3(x, 1.0, z), 0.75, 1.5, Color("c9ced0"), 0.0, -1.0, 6)
	if kit.rng.randf() < 0.6:
		var p := at + Vector3(-x * 0.8 + 1.0, 0.0, z * 0.4)
		kit.box(p + U * 0.6, Vector3(0.1, 1.2, 0.1), Kit.STEEL)
		kit.quad(p + Vector3(-0.6, 0.9, 0.2), p + Vector3(-0.5, 2.0, -0.2), p + Vector3(0.6, 2.0, -0.2), p + Vector3(0.5, 0.9, 0.2), Color("dadfe0"))
		kit.quad(p + Vector3(0.5, 0.9, 0.17), p + Vector3(0.6, 2.0, -0.23), p + Vector3(-0.5, 2.0, -0.23), p + Vector3(-0.6, 0.9, 0.17), Color("9aa1a3"))


## A stand of boxes heaped with fruit.
static func crates(kit: Kit, at: Vector3, count: int, wide := 1.0) -> void:
	kit.box(at + U * 0.34, Vector3(wide * count, 0.68, 0.95), Color("a47c4a"))
	for k in count:
		var p := at + R * (k - (count - 1) * 0.5) * wide + U * 0.7
		var x := R * wide * 0.42
		kit.quad(p - x + F * 0.42, p - x - F * 0.42 + U * 0.16, p + x - F * 0.42 + U * 0.16, p + x + F * 0.42,
			[Color("d2452f"), Color("e49a2e"), Color("7f9b3a"), Color("8a2f45"), Color("e8d24f"), Color("c76a2a")][kit.rng.randi_range(0, 5)], PLAIN)


## The low tables and stools of a tea house.
static func tea_table(kit: Kit, at: Vector3) -> void:
	kit.box(at + U * 0.25, Vector3(0.86, 0.5, 0.86), Color("8a5a34"))
	kit.quad(at + Vector3(-0.3, 0.52, 0.3), at + Vector3(-0.3, 0.52, -0.3), at + Vector3(0.3, 0.52, -0.3), at + Vector3(0.3, 0.52, 0.3), Color("d9dcd6"))
	for s: float in [-1.0, 1.0]:
		kit.box(at + Vector3(s * 0.9, 0.2, 0), Vector3(0.44, 0.4, 0.9), Color("b5683a") if s > 0.0 else Color("2f7a78"))


static func bench(kit: Kit, at: Vector3, yaw := 0.0) -> void:
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, yaw), at)
	kit.box(Vector3(0, 0.46, 0), Vector3(1.9, 0.08, 0.5), Kit.WOOD)
	kit.box(Vector3(0, 0.82, -0.26), Vector3(1.9, 0.4, 0.07), Kit.WOOD)
	kit.box(Vector3(0, 0.21, 0), Vector3(1.5, 0.42, 0.3), Kit.DARK)
	kit.at = stand
