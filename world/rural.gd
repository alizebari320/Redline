extends RefCounted
## Farms, orchards, mountain houses and the forest.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const Homes = preload("res://world/homes.gd")
const U := Vector3.UP
const F := Vector3.BACK
const YARD := Color("9c8a68")
const RED := Color("9c3f35")
const TRIM := Color("ece6d8")
const LOG := Color("7d5c43")


static func _barn(kit: Kit, at: Vector3, w: float, d: float, tint: Color, fine: bool) -> void:
	## Gambrel roof, ridge along x, doors to +Z.
	var h := 4.6
	kit.block(at, w, d, h, tint, 5.0)
	var hz := d * 0.5 + 0.5
	var hx := w * 0.5 + 0.5
	var profile := [Vector2(hz, h - 0.3), Vector2(hz * 0.62, h + 3.4), Vector2(0, h + 5.0), Vector2(-hz * 0.62, h + 3.4), Vector2(-hz, h - 0.3)]
	for k in 4:
		var p: Vector2 = profile[k]
		var q: Vector2 = profile[k + 1]
		kit.quad(at + Vector3(-hx, p.y, p.x), at + Vector3(-hx, q.y, q.x), at + Vector3(hx, q.y, q.x), at + Vector3(hx, p.y, p.x), Color("5c5f63") if k % 2 else Color("676b70"))
	for s: float in [-1.0, 1.0]:
		for k in 4:
			var p: Vector2 = profile[k]
			var q: Vector2 = profile[k + 1]
			var a := at + Vector3(s * w * 0.5, p.y, p.x * 0.96)
			var b := at + Vector3(s * w * 0.5, q.y, q.x * 0.96)
			var c := at + Vector3(s * w * 0.5, h - 0.3, 0)
			if s > 0.0: kit.tri(a, b, c, tint)
			else: kit.tri(b, a, c, tint)
	if fine:
		var z := at + F * (d * 0.5 + 0.06)
		kit.box(z + U * 1.9, Vector3(5.0, 3.8, 0.1), TRIM)
		for s: float in [-1.2, 1.2]:
			kit.box(z + Vector3(s, 1.85, 0.06), Vector3(2.2, 3.5, 0.1), tint.darkened(0.15))
			kit.beam(z + Vector3(s - 1.0, 0.2, 0.16), z + Vector3(s + 1.0, 3.5, 0.16), 0.16, TRIM)
			kit.beam(z + Vector3(s + 1.0, 0.2, 0.16), z + Vector3(s - 1.0, 3.5, 0.16), 0.16, TRIM)


static func _silo(kit: Kit, at: Vector3, h: float) -> void:
	kit.drum(at, 2.5, h, Color("b9c2c5"), 0.0, -1.0, 12, false)
	kit.drum(at + U * h, 2.5, 1.6, Color("d9dfe0"), 0.0, 0.3, 12)
	for k in int(h / 3.0):
		kit.drum(at + U * (k * 3.0 + 1.0), 2.56, 0.2, Color("8f9a9e"), 0.0, -1.0, 12, false)


static func _bale(kit: Kit, at: Vector3, yaw: float) -> void:
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, yaw) * Basis(Vector3.RIGHT, PI * 0.5), at + U * 0.75 - Basis(U, yaw) * F * 0.6)
	kit.drum(Vector3.ZERO, 0.8, 1.3, Color("cdb25f"), 0.0, -1.0, 10)
	kit.at = stand


static func _tractor(kit: Kit, at: Vector3) -> void:
	kit.box(at + Vector3(0, 1.1, 0.9), Vector3(0.9, 0.9, 2.0), Color("3f7d46"))
	kit.box(at + Vector3(0, 1.0, -0.6), Vector3(1.3, 0.8, 1.4), Color("3f7d46"))
	kit.box(at + Vector3(0, 2.0, -0.6), Vector3(1.3, 1.3, 1.3), Color("35505f"))
	kit.box(at + Vector3(0, 2.72, -0.6), Vector3(1.5, 0.14, 1.5), Color("e8d14c"))
	for s: float in [-0.85, 0.85]:
		var stand := kit.at
		kit.at = stand * Transform3D(Basis(Vector3.BACK, -PI * 0.5), at + Vector3(s - 0.2, 0.9, -0.8))
		kit.drum(Vector3.ZERO, 0.9, 0.4, Color("23262b"), 0.0, -1.0, 12)
		kit.at = stand * Transform3D(Basis(Vector3.BACK, -PI * 0.5), at + Vector3(s - 0.15, 0.5, 1.4))
		kit.drum(Vector3.ZERO, 0.5, 0.3, Color("23262b"), 0.0, -1.0, 10)
		kit.at = stand


static func _fence(kit: Kit, a: Vector3, b: Vector3) -> void:
	var n := maxi(1, int(a.distance_to(b) / 3.0))
	for k in n + 1:
		kit.box(a.lerp(b, float(k) / n) + U * 0.55, Vector3(0.14, 1.1, 0.14), LOG)
	for h: float in [0.5, 0.95]:
		kit.beam(a + U * h, b + U * h, 0.1, LOG)


static func _cow(kit: Kit, at: Vector3, yaw: float) -> void:
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, yaw), at)
	var hide := kit.pick([Color("e9e3d6"), Color("7a5238"), Color("3a3532")])
	kit.box(Vector3(0, 1.05, 0), Vector3(0.7, 0.8, 1.7), hide, 0.0, true)
	kit.box(Vector3(0, 1.35, 1.1), Vector3(0.42, 0.45, 0.6), hide.darkened(0.15), 0.0, true)
	for x: float in [-0.25, 0.25]:
		for z: float in [-0.65, 0.65]:
			kit.box(Vector3(x, 0.33, z), Vector3(0.16, 0.66, 0.16), hide.darkened(0.25))
	kit.at = stand


static func make_farm(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	B.slab(kit, w, d, YARD)
	var tint := kit.pick([RED, RED, Color("6f7f86"), Color("e4ddcc")])
	_barn(kit, Vector3(9, 0, -9), 22, 14, tint, fine)
	_silo(kit, Vector3(-5.5, 0, -14), 12)
	_silo(kit, Vector3(-11, 0, -13), 9.5)
	var wall := Color("ebe6da")
	kit.block(Vector3(-13, 0, 7), 11, 8.5, 6.2, wall, 3.0, 0.0, 3.1)
	kit.gable(Vector3(-13, 6.2, 7), 11, 8.5, 3.2, kit.pick(Homes.ROOFS), wall)
	B.plant(kit, chunk, "tree", Vector3(-20, 0, 15), 1.1)
	if fine:
		Homes._door(kit, Vector3(-13, 0, 11.32), RED)
		kit.box(Vector3(-13, 2.8, 12.4), Vector3(8, 0.16, 2.4), Color("5c5f63"))
		for s: float in [-3.8, 3.8]:
			kit.box(Vector3(-13 + s, 1.4, 13.4), Vector3(0.14, 2.8, 0.14), TRIM)
		_tractor(kit, Vector3(4, 0, 4))
		for k in 5:
			_bale(kit, Vector3(14 + (k % 3) * 1.9, 0, 3 + (k / 3) * 1.8), 0.2)
		_fence(kit, Vector3(8, 0, 9), Vector3(22, 0, 9))
		_fence(kit, Vector3(8, 0, 20), Vector3(22, 0, 20))
		_fence(kit, Vector3(8, 0, 9), Vector3(8, 0, 20))
		_fence(kit, Vector3(22, 0, 9), Vector3(22, 0, 20))
		for k in 3:
			_cow(kit, Vector3(11 + k * 3.6, 0, 13 + (k % 2) * 3.4), kit.rng.randf() * TAU)


static func make_barn_yard(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, YARD)
	_barn(kit, Vector3(-3, 0, -5), 20, 13, kit.pick([RED, Color("74614c"), Color("8c8f84")]), chunk.detailed)
	_silo(kit, Vector3(12, 0, -8), 11)
	if chunk.detailed:
		for k in 7:
			_bale(kit, Vector3(9 + (k % 3) * 1.8, 0, 4 + (k / 3) * 1.9), 0.0)
		_tractor(kit, Vector3(-9, 0, 7))


static func make_orchard(kit: Kit, w: float, d: float, chunk) -> void:
	for row in 5:
		for col in 6:
			B.plant(kit, chunk, "tree", B.settle(kit, chunk, Vector3((col - 2.5) * w / 6.2, -0.2, (row - 2) * d / 5.2)), kit.rng.randf_range(0.42, 0.55))
	if chunk.detailed:
		for k in 5:
			kit.box(B.settle(kit, chunk, Vector3(-w * 0.4 + k * 2.2, 0.2, d * 0.5 - 1.5)), Vector3(1.1, 0.7, 0.8), Color("a47c4a"))


static func make_greenhouse(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, YARD)
	for k in 3:
		var x := (k - 1) * 10.0
		kit.block(Vector3(x, 0, -1), 8.6, d - 5, 2.6, Color("8fc4c0"), 1.0, 0.0, 2.6)
		var stand := kit.at
		kit.at = stand * Transform3D(Basis(U, PI * 0.5), Vector3(x, 2.6, -1))
		kit.gable(Vector3.ZERO, d - 5, 8.6, 2.0, Color("b5dcd8"), Color("8fc4c0"), 0.1)
		kit.at = stand
	if chunk.detailed:
		for k in 8:
			kit.box(Vector3(-w * 0.42 + k * 1.6, 0.3, d * 0.5 - 1.4), Vector3(1.2, 0.6, 0.8), Color("8c6a45"))
			B.plant(kit, chunk, "bush", Vector3(-w * 0.42 + k * 1.6, 0.3, d * 0.5 - 1.4), 0.35)


static func make_bales(kit: Kit, w: float, d: float, chunk) -> void:
	if not chunk.detailed:
		return
	for k in 9:
		_bale(kit, B.settle(kit, chunk, Vector3(kit.rng.randf_range(-0.42, 0.42) * w, -0.15, kit.rng.randf_range(-0.42, 0.42) * d)), kit.rng.randf() * PI)


static func make_chalet(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(U * -1.6, Vector3(w - 4, 4.0, d - 5), Color("8b8a86"))
	var wood := kit.pick([Color("8a5f3f"), Color("74503a"), Color("9a7048")])
	kit.block(U * 0.4, w - 5, d - 6, 3.0, Color("d9d2c4"), 3.0)
	kit.block(U * 3.4, w - 4.4, d - 5.4, 2.8, wood, 3.0, 0.0, 2.8)
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, PI * 0.5), U * 6.2)
	kit.gable(Vector3.ZERO, d - 5.4, w - 4.4, 5.4, Color("4e4a4a"), wood, 1.3)
	kit.at = stand
	if chunk.detailed:
		var z := (d - 5.4) * 0.5
		kit.box(Vector3(0, 3.4, z + 0.8), Vector3(w - 4.4, 0.18, 1.7), wood.darkened(0.2))
		for k in 9:
			kit.box(Vector3((k - 4) * (w - 5) / 8.4, 3.95, z + 1.55), Vector3(0.1, 1.0, 0.1), wood.darkened(0.2))
		kit.box(Vector3(0, 4.45, z + 1.55), Vector3(w - 4.4, 0.12, 0.16), wood.darkened(0.2))
		Homes._door(kit, Vector3(2.4, 0.4, z - 0.25), Color("3f5a4a"))
		kit.box(Vector3(-3.0, 10.2, -1.5), Vector3(1.0, 3.6, 1.0), Color("8b8a86"))
		for k in 3:
			kit.box(Vector3(-w * 0.42, 0.3 + k * 0.4, 1.0), Vector3(0.9, 0.36, 4.0 - k * 0.5), LOG.lightened(k * 0.08))


static func make_cabin(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(U * -1.5, Vector3(w - 3, 3.6, d - 4), Color("77756f"))
	kit.block(U * 0.3, w - 3.6, d - 4.6, 2.9, LOG, 3.0)
	kit.gable(U * 3.2, w - 3.6, d - 4.6, 3.0, Color("445548"), LOG, 0.9)
	if chunk.detailed:
		Homes._door(kit, Vector3(1.4, 0.3, (d - 4.6) * 0.5 + 0.05), Color("8f4a34"), 1.0)
		kit.box(Vector3(-2.6, 5.4, -0.8), Vector3(0.8, 3.0, 0.8), Color("77756f"))
		for k in 5:
			kit.box(Vector3(0, 0.55 + k * 0.6, (d - 4.6) * 0.5 + 0.03), Vector3(w - 3.4, 0.08, 0.1), LOG.darkened(0.3))


static func make_logs(kit: Kit, w: float, _d: float, chunk) -> void:
	var stand := kit.at
	var steps := 8 if chunk.detailed else 5
	for level in 3:
		for k in 4 - level:
			kit.at = stand * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-w * 0.4, 0.45 + level * 0.82, (k - (3 - level) * 0.5) * 0.98))
			kit.drum(Vector3.ZERO, 0.48, w * 0.8, Color("8a6a4c") if (k + level) % 2 else Color("7a5b41"), 0.0, -1.0, steps)
	kit.at = stand


static func make_turbine(kit: Kit, _w: float, _d: float, chunk) -> void:
	## Tower and hub; the blades turn as their own instances.
	kit.drum(U * -2, 2.6, 3, Color("a9adae"), 0.0, -1.0, 10)
	kit.drum(U * 0, 1.7, 58, Color("e6eaeb"), 0.0, 0.9, 10)
	kit.box(Vector3(0, 59, 0.6), Vector3(2.4, 2.4, 6.4), Color("e6eaeb"), 0.0, true)
	chunk.add("rotor", kit.at * Vector3(0, 59, 4.4), Basis(kit.at.basis).get_euler().y)


static func make_windmill(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("8a9a62"))
	kit.drum(Vector3.ZERO, 5.0, 14, Color("e5dcc8"), 0.0, 3.4, 8)
	kit.drum(U * 14, 3.8, 3.6, Color("6b4a3c"), 0.0, 0.3, 8)
	kit.box(U * 5.0 + F * 0, Vector3(12, 0.3, 12), LOG)
	for k in 4:
		var a := PI * 0.5 * k + 0.4
		var r := Vector3(cos(a), sin(a), 0)
		var s := Vector3(-r.y, r.x, 0)
		var hub := Vector3(0, 14.6, 4.6)
		kit.beam(hub, hub + r * 11, 0.35, LOG)
		kit.quad(hub + r * 2.5, hub + r * 10.6, hub + r * 10.6 + s * 2, hub + r * 2.5 + s * 2, TRIM)
		kit.quad(hub + r * 2.5 + s * 2, hub + r * 10.6 + s * 2, hub + r * 10.6, hub + r * 2.5, TRIM)
	if chunk.detailed:
		Homes._door(kit, Vector3(0, 0, 4.95), Color("3a6ea5"), 1.3)


# --- Redrock Canyon ---------------------------------------------------------

const REDROCK := [Color("b9522f"), Color("d27a48"), Color("a3432a"), Color("e0a070"), Color("c4633a")]


## Weathered pillars, each with a harder cap that kept the rain off.
static func make_hoodoo(kit: Kit, w: float, d: float, _chunk) -> void:
	for k in kit.rng.randi_range(2, 4):
		var at := Vector3(kit.rng.randf_range(-0.32, 0.32) * w, -1.2, kit.rng.randf_range(-0.32, 0.32) * d)
		var tall := kit.rng.randf_range(5.0, 13.0)
		var wide := kit.rng.randf_range(1.1, 1.9)
		var up := 0.0
		var i := kit.rng.randi_range(0, 4)
		while up < tall:
			var layer := kit.rng.randf_range(1.2, 2.4)
			var next := wide * kit.rng.randf_range(0.78, 1.02)
			kit.drum(at + Vector3.UP * up, wide, layer, REDROCK[i % 5], 0.0, next, 7, false)
			wide = maxf(0.55, next)
			up += layer
			i += 1
		kit.drum(at + Vector3.UP * up, wide * 1.7, 0.9, Color("8f3d2b"), 0.0, wide * 1.25, 7)
		kit.drum(at + Vector3.UP * (up - 0.35), wide * 0.95, 0.35, Color("8f3d2b"), 0.0, wide * 1.7, 7, false)


## A natural arch over the road. Local X runs across the road.
static func make_rock_arch(kit: Kit, w: float, d: float, _chunk) -> void:
	w *= 0.5
	d *= 0.5
	var inner := w - 7.0
	var steps := 14
	for i in steps:
		var a := PI * i / steps
		var b := PI * (i + 1) / steps
		var ia := Vector3(-cos(a) * inner, sin(a) * 13.0 + 1.0, 0)
		var ib := Vector3(-cos(b) * inner, sin(b) * 13.0 + 1.0, 0)
		var oa := Vector3(-cos(a) * (w + 1.0), sin(a) * (18.0 + 2.0 * sin(a * 3.0)) + 1.0, 0)
		var ob := Vector3(-cos(b) * (w + 1.0), sin(b) * (18.0 + 2.0 * sin(b * 3.0)) + 1.0, 0)
		var deep := Vector3(0, 0, d * (0.75 + 0.25 * absf(cos(a))))
		var next := Vector3(0, 0, d * (0.75 + 0.25 * absf(cos(b))))
		var tint: Color = REDROCK[i % 5]
		kit.quad(ia + deep, oa + deep, ob + next, ib + next, tint)
		kit.quad(ib - next, ob - next, oa - deep, ia - deep, tint.darkened(0.06))
		kit.quad(oa + deep, oa - deep, ob - next, ob + next, tint.lightened(0.08))
		kit.quad(ib + next, ib - next, ia - deep, ia + deep, tint.darkened(0.2))
	for s: float in [-1.0, 1.0]:
		var foot := Vector3(s * (w - 3.0), 0, 0)
		kit.drum(foot + Vector3.DOWN * 5.0, 6.4, 7.5, REDROCK[2], 0.0, 4.2, 9, false)


## A flat-roofed store with a porch, a pump and a water tank.
static func make_trading_post(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("c69a68"))
	w *= 0.5
	d *= 0.5
	var wall := kit.pick([Color("c98a5e"), Color("d9b48a"), Color("a86a48")])
	kit.block(Vector3(-w * 0.15, 0, -d * 0.3), w * 1.2, d * 0.95, 4.2, wall, 3.0)
	kit.box(Vector3(-w * 0.15, 4.4, -d * 0.3), Vector3(w * 1.26, 0.5, d * 1.0), wall.darkened(0.15))
	kit.box(Vector3(-w * 0.15, 3.0, d * 0.32), Vector3(w * 1.2, 0.18, 3.2), Color("7a4a32"))
	for k in 5:
		kit.box(Vector3(-w * 0.72 + k * w * 0.285, 1.5, d * 0.46), Vector3(0.2, 3.0, 0.2), Color("6a3f2b"))
	kit.drum(Vector3(w * 0.78, 5.0, -d * 0.5), 1.8, 3.4, Color("8d6e58"), 0.0, -1.0, 10)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		kit.box(Vector3(w * 0.78 + s.x * 1.2, 2.5, -d * 0.5 + s.y * 1.2), Vector3(0.22, 5.0, 0.22), Color("5b4030"))
	if chunk.detailed:
		kit.sign_board(Vector3(-w * 0.15, 5.6, d * 0.12), Vector3.BACK, 9.0, 1.5, kit.word(["TRADING POST", "REDROCK", "LAST FUEL"]), Kit.GOLD, Color("5a2f22"))
