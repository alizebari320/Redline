extends RefCounted
## Builders for the one-off places listed in landmarks.gd.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const Shops = preload("res://world/shops.gd")
const U := Vector3.UP
const F := Vector3.BACK
const GRASS := Color("639a55")
const PAVE := Color("b3ada1")


static func _pond(kit: Kit, at: Vector3, rx: float, rz: float) -> void:
	var steps := 18
	for i in steps:
		var a := TAU * i / steps
		var b := TAU * (i + 1) / steps
		var ka := 1.0 + 0.16 * sin(a * 3.0)
		var kb := 1.0 + 0.16 * sin(b * 3.0)
		var p := at + Vector3(cos(a) * rx * ka, 0, -sin(a) * rz * ka)
		var q := at + Vector3(cos(b) * rx * kb, 0, -sin(b) * rz * kb)
		kit.tri(at + U * 0.05, q + U * 0.05, p + U * 0.05, Color("4a8fa6"))
		var pp := at + (p - at) * 1.09
		var qq := at + (q - at) * 1.09
		kit.quad(pp + U * 0.02, p + U * 0.16, q + U * 0.16, qq + U * 0.02, Color("c0b592"))


static func _bench(kit: Kit, at: Vector3) -> void:
	kit.box(at + U * 0.45, Vector3(1.9, 0.1, 0.5), Kit.WOOD)
	kit.box(at + Vector3(0, 0.8, -0.25), Vector3(1.9, 0.5, 0.08), Kit.WOOD)
	for s: float in [-0.8, 0.8]:
		kit.box(at + Vector3(s, 0.22, 0), Vector3(0.1, 0.44, 0.45), Kit.DARK)


static func make_pond_park(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, GRASS)
	for k in 14:
		var a := TAU * k / 14.0
		B.plant(kit, chunk, "tree" if k % 3 else "birch", Vector3(cos(a) * w * 0.43, 0, sin(a) * d * 0.4), kit.rng.randf_range(0.7, 1.05))
	_pond(kit, Vector3(-w * 0.14, 0, 0), w * 0.17, d * 0.24)
	if not chunk.detailed:
		return
	kit.flat(Vector3(w * 0.14, 0.03, 0), 3.0, d - 2, PAVE)
	kit.flat(Vector3(0, 0.035, d * 0.36), w - 8, 2.4, PAVE)
	for k in 4:
		_bench(kit, Vector3(-w * 0.3 + k * 9.0, 0, d * 0.3))
	# Playground: swing and slide.
	var p := Vector3(w * 0.28, 0, -d * 0.1)
	kit.flat(p + U * 0.04, 15, 13, Color("d2bb83"))
	for s: float in [-2.4, 2.4]:
		kit.beam(p + Vector3(s, 0, -1), p + Vector3(s, 2.7, 0), 0.12, Kit.CORAL)
		kit.beam(p + Vector3(s, 0, 1), p + Vector3(s, 2.7, 0), 0.12, Kit.CORAL)
	kit.beam(p + Vector3(-2.4, 2.7, 0), p + Vector3(2.4, 2.7, 0), 0.12, Kit.CORAL)
	for s: float in [-1.0, 1.0]:
		kit.box(p + Vector3(s, 0.6, 0), Vector3(0.6, 0.06, 0.25), Kit.DARK)
		for c: float in [-0.25, 0.25]:
			kit.box(p + Vector3(s + c, 1.65, 0), Vector3(0.03, 2.1, 0.03), Kit.STEEL)
	var tower := p + Vector3(5, 0, -3)
	kit.box(tower + U * 1.0, Vector3(1.6, 2.0, 1.6), Color("d9a441"))
	kit.hip(tower + U * 3.0, 1.6, 1.6, 1.0, Color("3a7ca5"), 0.3)
	for s: float in [-0.7, 0.7]:
		kit.box(tower + Vector3(s, 2.5, 0.7), Vector3(0.1, 1.0, 0.1), Kit.WHITE)
		kit.box(tower + Vector3(s, 2.5, -0.7), Vector3(0.1, 1.0, 0.1), Kit.WHITE)
	kit.quad(tower + Vector3(-0.5, 0.2, 4.6), tower + Vector3(-0.5, 2.0, 0.8), tower + Vector3(0.5, 2.0, 0.8), tower + Vector3(0.5, 0.2, 4.6), Color("c8ced4"))


static func make_sports_field(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, GRASS)
	var stripes := 10
	for k in stripes:
		if k % 2 == 0:
			kit.flat(Vector3((k - stripes * 0.5 + 0.5) * 9.0, 0.02, 0), 9.0, d - 10, Color("70a75e"))
	for s: float in [-1.0, 1.0]:
		var at := Vector3(s * (w * 0.5 - 4), 0, -d * 0.4)
		kit.box(at + U * 7.0, Vector3(0.4, 14, 0.4), Kit.STEEL)
		kit.box(at + U * 14.2, Vector3(3.2, 1.5, 0.4), Color("fff6dd"), -1.1)
	if not chunk.detailed:
		return
	var hx := 45.0
	var hz := d * 0.5 - 5.0
	for s: float in [-1.0, 1.0]:
		kit.flat(Vector3(0, 0.04, s * hz), hx * 2, 0.16, Kit.WHITE)
		kit.flat(Vector3(s * hx, 0.04, 0), 0.16, hz * 2, Kit.WHITE)
		kit.flat(Vector3(s * (hx - 11), 0.04, 0), 0.16, 22, Kit.WHITE)
		for c: float in [-1.0, 1.0]:
			kit.flat(Vector3(s * (hx - 5.5), 0.04, c * 11), 11, 0.16, Kit.WHITE)
			kit.box(Vector3(s * hx, 1.2, c * 3.6), Vector3(0.12, 2.4, 0.12), Kit.WHITE)
			kit.beam(Vector3(s * hx, 2.4, c * 3.6), Vector3(s * (hx + 1.8), 0, c * 3.6), 0.08, Kit.WHITE)
		kit.beam(Vector3(s * hx, 2.4, -3.6), Vector3(s * hx, 2.4, 3.6), 0.12, Kit.WHITE)
	kit.flat(Vector3(0, 0.04, 0), 0.16, hz * 2, Kit.WHITE)
	for step in 3:
		kit.box(Vector3(0, 0.35 + step * 0.45, -d * 0.5 + 2.6 - step * 0.8), Vector3(34, 0.3, 0.8), [Kit.CORAL, Kit.WHITE, Color("3a6ea5")][step])


static func make_water_tower(kit: Kit, _w: float, _d: float, chunk) -> void:
	B.slab(kit, 14, 14, PAVE)
	for k in 6:
		var a := TAU * k / 6
		var p := Vector3(cos(a), 0, sin(a))
		kit.beam(p * 5.6, p * 4.2 + U * 23, 0.6, Color("b9c4cb"))
		if chunk.detailed:
			var q := Vector3(cos(a + TAU / 6), 0, sin(a + TAU / 6))
			for h: float in [7.0, 15.0]:
				kit.beam(p * (5.6 - h * 0.061) + U * h, q * (5.6 - h * 0.061) + U * h, 0.2, Color("8fa0ab"))
	kit.drum(U * 0, 0.9, 23, Color("a7b4bc"))
	kit.drum(U * 21, 1.5, 3, Color("dfe5e6"), 0.0, 6.6, 16)
	kit.drum(U * 24, 6.6, 6, Color("e8ecec"), 0.0, -1.0, 16)
	kit.drum(U * 26, 6.65, 1.2, Kit.CORAL, 0.0, -1.0, 16, false)
	kit.drum(U * 30, 6.8, 2.6, Color("4a7a8c"), 0.0, 0.3, 16)
	for f: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		kit.text(f * 6.95 + U * 28.2, f, 8.0, "LINDEN", Color("35506b"), 0.0)
	kit.box(U * 33.2, Vector3(0.4, 0.6, 0.4), Kit.CORAL, -2.0)


static func make_church(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, GRASS)
	var wall := Color("e9e4d8")
	kit.block(Vector3(0, 0, -5), 12, 24, 8, wall, 3.0, 0.0, 8.0)
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, PI * 0.5), Vector3(0, 8, -5))
	kit.gable(Vector3.ZERO, 24, 12, 6.5, Color("59616e"), wall)
	kit.at = stand
	var t := Vector3(0, 0, 9)
	kit.block(t, 6, 6, 17, wall, 0.0)
	kit.hip(t + U * 17, 6, 6, 11, Color("59616e"), 0.3)
	kit.box(t + U * 28.8, Vector3(0.16, 2.0, 0.16), Kit.GOLD)
	kit.box(t + U * 29.0, Vector3(1.0, 0.16, 0.16), Kit.GOLD)
	for k in 6:
		B.plant(kit, chunk, "birch", Vector3((-1.0 if k % 2 else 1.0) * w * 0.4, 0, -d * 0.4 + (k / 2) * d * 0.36), 0.9)
	if chunk.detailed:
		for f: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]:
			kit.quad(t + f * 3.03 - U.cross(f) * 0.9 + U * 12, t + f * 3.03 - U.cross(f) * 0.9 + U * 15, t + f * 3.03 + U.cross(f) * 0.9 + U * 15, t + f * 3.03 + U.cross(f) * 0.9 + U * 12, Kit.DARK)
		kit.box(t + Vector3(0, 1.7, 3.05), Vector3(2.4, 3.4, 0.1), Kit.WOOD)
		kit.flat(t + Vector3(0, 0.03, 9.5), 3, d * 0.5 - 12, PAVE)


static func make_school(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, GRASS)
	var brick := Color("b9705a")
	kit.block(Vector3(-14, 0, -8), 58, 15, 7.4, brick, 3.0, 0.0, 3.7)
	kit.box(Vector3(-14, 7.6, -8), Vector3(59, 0.5, 16), Color("dcd6c8"))
	kit.block(Vector3(28, 0, -8), 22, 22, 9.0, brick.lightened(0.12), 0.0)
	kit.box(Vector3(28, 9.3, -8), Vector3(23, 0.6, 23), Color("66727e"))
	kit.block(Vector3(-14, 0, 1.5), 9, 5, 8.6, Color("dcd6c8"), 1.0)
	if not chunk.detailed:
		return
	kit.sign_board(Vector3(-14, 9.6, 4.1), F, 13, 1.5, "LINDEN SCHOOL", Kit.GOLD, Color("3b5a78"))
	kit.flat(Vector3(-14, 0.03, 13), 6, 20, PAVE)
	kit.flat(Vector3(24, 0.03, 13), 28, 15, Color("7c6f66"))
	for s: float in [-1.0, 1.0]:
		kit.flat(Vector3(24 + s * 13, 0.05, 13), 0.12, 14, Kit.WHITE)
		kit.box(Vector3(24 + s * 13.4, 1.6, 13), Vector3(0.18, 3.2, 0.18), Kit.STEEL)
		kit.box(Vector3(24 + s * 12.9, 3.2, 13), Vector3(0.1, 1.1, 1.8), Kit.WHITE)
	kit.box(Vector3(-26, 4.5, 14), Vector3(0.14, 9, 0.14), Kit.WHITE)
	kit.leaf(Vector3(-26, 8.8, 14), Vector3(-26, 7.2, 14), Vector3(-23, 8.0, 14), Kit.CORAL)
	for k in 5:
		B.plant(kit, chunk, "tree", Vector3(-50 + k * 9, 0, 20), 0.8)


static func make_mall(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, PAVE)
	var stone := Color("d9d4c8")
	kit.block(Vector3(0, 0, -4), w - 6, d - 12, 11, stone, 0.0)
	kit.block(Vector3(0, 0, 6), 34, 24, 14, Color("4f7288"), 1.0, 3.0)
	for s: float in [-1.0, 1.0]:
		kit.block(Vector3(s * 32, 0, 12), 28, 10, 5, Color("565d68"), 4.0)
		kit.box(Vector3(s * 32, 5.4, 12), Vector3(29, 0.8, 11), stone.darkened(0.15))
	kit.sign_board(Vector3(0, 16.5, 17.6), F, 30, 4.2, "LINDEN MALL", Kit.GOLD, Color("23405c"))
	for k in 3:
		kit.box(Vector3((k - 1) * 24, 12.2, -8), Vector3(8, 2.4, 6), Color("9aa3a8"))
	if chunk.detailed:
		for s: float in [-1.0, 1.0]:
			kit.sign_board(Vector3(s * 32, 6.9, 17.2), F, 14, 1.8, ["CINEMA", "SPORTS"][int(s > 0)], [Kit.CORAL, Kit.ICE][int(s > 0)])
			for k in 3:
				kit.drum(Vector3(s * (14 + k * 7), 0, 21), 0.9, 0.7, Color("8d9196"), 0.0, 1.1, 8)
				B.plant(kit, chunk, "tree", Vector3(s * (14 + k * 7), 0.5, 21), 0.55)
		kit.box(Vector3(0, 4.4, 20.5), Vector3(20, 0.4, 6), Kit.WHITE)
		kit.box(Vector3(0, 4.15, 20.5), Vector3(19, 0.08, 5), Kit.GLOW, -1.2)
		for s: float in [-9.0, 9.0]:
			kit.drum(Vector3(s, 0, 22.8), 0.3, 4.2, Kit.WHITE, 0.0, -1.0, 8)


static func make_arena(kit: Kit, w: float, _d: float, chunk) -> void:
	B.slab(kit, w, w, PAVE)
	var steps := 28
	var shell := Color("d5dadd")
	for i in steps:
		var a := TAU * i / steps
		var b := TAU * (i + 1) / steps
		var u := Vector3(cos(a), 0, -sin(a))
		var v := Vector3(cos(b), 0, -sin(b))
		kit.quad(u * 44, u * 44 + U * 5, v * 44 + U * 5, v * 44, Color("4a4f59"), 4.0, Vector2(4, 1), i)
		kit.quad(u * 44 + U * 5, u * 49 + U * 17, v * 49 + U * 17, v * 44 + U * 5, shell if i % 2 else Color("b9c2c9"))
		kit.quad(u * 49 + U * 17, u * 48 + U * 19, v * 48 + U * 19, v * 49 + U * 17, Kit.ICE, -1.4)
		kit.quad(u * 48 + U * 19, u * 24 + U * 27, v * 24 + U * 27, v * 48 + U * 19, Color("8a98a3") if i % 2 else Color("7b8a96"))
		kit.tri(u * 24 + U * 27, U * 29.5, v * 24 + U * 27, Color("a7b3bb"))
		if chunk.detailed and i % 2 == 0:
			kit.beam(u * 52, u * 47 + U * 20, 0.8, Kit.WHITE)
	kit.sign_board(Vector3(0, 12, 48.4), F, 30, 4.6, "EASTGATE ARENA", Kit.CORAL)
	if chunk.detailed:
		for k in 8:
			var a := TAU * (k + 0.5) / 8
			B.plant(kit, chunk, "tree", Vector3(cos(a) * 68, 0, sin(a) * 68).clamp(Vector3(-58, 0, -58), Vector3(58, 0, 58)), 0.8)


static func make_monument(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, GRASS)
	kit.drum(Vector3.ZERO, 26, 0.12, PAVE, 0.0, -1.0, 28)
	for k in 4:
		var a := PI * 0.5 * k
		var f := Vector3(sin(a), 0, cos(a))
		var s := U.cross(f)
		kit.quad(f * 26 - s * 4 + U * 0.05, f * w * 0.5 - s * 4 + U * 0.05, f * w * 0.5 + s * 4 + U * 0.05, f * 26 + s * 4 + U * 0.05, PAVE)
		# Four sails leaning together into a spire.
		kit.beam(f * 11, f * 1.2 + U * 58, 1.5, Color("dfe4e6"))
		kit.leaf(f * 11, f * 1.2 + U * 58, s * 5 + f * 4 + U * 4, Color("b9ccd4"))
		for t in 3:
			B.plant(kit, chunk, "tree", (f + s).normalized() * (38.0 + t * 9.0) + (f - s) * (t % 2) * 7.0, 0.95)
	kit.drum(U * 40, 2.4, 1.6, Kit.ICE, -1.3, -1.0, 12)
	kit.box(U * 59, Vector3(0.7, 3.0, 0.7), Kit.CORAL, -1.8)
	if chunk.detailed:
		kit.drum(U * 0.12, 16, 0.6, Color("cfc9bd"), 0.0, -1.0, 24)
		kit.drum(U * 0.72, 15, 0.03, Color("4fa6bf"), 0.0, -1.0, 24)
		for k in 8:
			var a := TAU * k / 8 + 0.2
			_bench(kit, Vector3(cos(a) * 21, 0.1, sin(a) * 21))


# --- Coral Sands -----------------------------------------------------------

static func make_beach(kit: Kit, w: float, d: float, chunk) -> void:
	## A stretch of sand: parasols, towels, a lifeguard tower and a net.
	if not chunk.detailed:
		return
	var tints := [Kit.CORAL, Color("2f9aa0"), Color("e6b93f"), Color("3a6ea5"), Color("8b5fa8")]
	for k in 11:
		var at := Vector3(kit.rng.randf_range(-0.45, 0.45) * w, -0.2, kit.rng.randf_range(-0.4, 0.3) * d)
		if absf(at.x) < 8.0:
			continue
		Shops.parasol(kit, at, kit.pick(tints), 1.4)
		for s: float in [-0.8, 0.8]:
			kit.box(at + Vector3(s, 0.12, 1.2), Vector3(0.8, 0.12, 1.9), kit.pick(tints))
	var g := Vector3(0, 0, -d * 0.12)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.beam(g + Vector3(x * 1.5, -0.4, z * 1.5), g + Vector3(x * 1.1, 2.4, z * 1.1), 0.16, Kit.WHITE)
	kit.box(g + U * 2.45, Vector3(3, 0.14, 3), Kit.WOOD)
	kit.block(g + U * 2.5, 2.3, 2.3, 2.0, Kit.CORAL, 0.0)
	kit.hip(g + U * 4.5, 2.3, 2.3, 0.9, Kit.WHITE, 0.4)
	kit.beam(g + Vector3(0, -0.4, 3.4), g + Vector3(0, 2.4, 1.6), 0.9, Kit.WOOD)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(w * 0.3 + s * 4.5, 1.2, 0), Vector3(0.1, 2.8, 0.1), Kit.DARK)
	kit.quad(Vector3(w * 0.3 - 4.5, 1.6, 0), Vector3(w * 0.3 - 4.5, 2.5, 0), Vector3(w * 0.3 + 4.5, 2.5, 0), Vector3(w * 0.3 + 4.5, 1.6, 0), Color("e9e6dc"))
	kit.quad(Vector3(w * 0.3 + 4.5, 1.6, 0), Vector3(w * 0.3 + 4.5, 2.5, 0), Vector3(w * 0.3 - 4.5, 2.5, 0), Vector3(w * 0.3 - 4.5, 1.6, 0), Color("e9e6dc"))


static func make_pier(kit: Kit, w: float, d: float, chunk) -> void:
	## Runs out to sea along local -Z, with a big wheel at its head.
	var deck := Color("a98a64")
	kit.box(Vector3(0, -0.2, 0), Vector3(w * 0.55, 0.5, d), deck)
	kit.box(Vector3(0, -0.2, -d * 0.5 + 16), Vector3(w, 0.5, 32), deck)
	var n := int(d / 9.0)
	for k in n:
		for s: float in [-1.0, 1.0]:
			kit.box(Vector3(s * w * 0.24, -4.5, (k - n * 0.5 + 0.5) * 9.0), Vector3(0.6, 9, 0.6), Color("6d5842"))
			if chunk.detailed:
				kit.box(Vector3(s * w * 0.27, 0.6, (k - n * 0.5 + 0.5) * 9.0), Vector3(0.12, 1.2, 0.12), Kit.WHITE)
				if k % 2 == 0:
					kit.box(Vector3(s * w * 0.27, 2.2, (k - n * 0.5 + 0.5) * 9.0), Vector3(0.12, 4.0, 0.12), Kit.WHITE)
					kit.box(Vector3(s * w * 0.27, 4.3, (k - n * 0.5 + 0.5) * 9.0), Vector3(0.6, 0.6, 0.6), Kit.GLOW, -1.6)
		if chunk.detailed:
			kit.box(Vector3(0, 0.07, (k - n * 0.5 + 0.5) * 9.0), Vector3(w * 0.54, 0.04, 0.14), deck.darkened(0.3))
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * w * 0.27, 1.15, 8), Vector3(0.1, 0.1, d - 18), Kit.WHITE)
	var hub := Vector3(0, 22, -d * 0.5 + 16)
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.beam(Vector3(s * 3.4, 0, hub.z + z * 9), hub + Vector3(s * 2.0, 0, 0), 0.7, Kit.WHITE)
	var spokes := 14
	for k in spokes:
		var a := TAU * k / spokes
		var b := TAU * (k + 1) / spokes
		var u := Vector3(0, sin(a), cos(a)) * 19.0
		var v := Vector3(0, sin(b), cos(b)) * 19.0
		for s: float in [-1.4, 1.4]:
			kit.beam(hub + u + Vector3(s, 0, 0), hub + v + Vector3(s, 0, 0), 0.4, [Kit.CORAL, Kit.ICE, Kit.GOLD][k % 3], -1.3)
			if chunk.detailed:
				kit.beam(hub + Vector3(s, 0, 0), hub + u + Vector3(s, 0, 0), 0.16, Kit.WHITE)
		kit.box(hub + u * 1.0 - U * 1.6, Vector3(2.0, 2.0, 1.8), [Color("e0785a"), Color("2f9aa0"), Color("e6b93f")][k % 3], 0.0, true)
	kit.block(Vector3(0, 0, d * 0.5 - 8), 6.4, 6, 3.2, Color("e0785a"), 4.0)
	kit.hip(Vector3(0, 3.2, d * 0.5 - 8), 6.4, 6, 1.8, Kit.WHITE)
	kit.sign_board(Vector3(0, 5.6, d * 0.5 - 4.6), F, 9, 1.6, "SANDS PIER", Kit.GOLD, Color("184a55"))


static func make_lighthouse(kit: Kit, w: float, d: float, _chunk) -> void:
	kit.drum(U * -2, w * 0.5, 2.6, Color("7d8087"), 0.0, w * 0.42, 9)
	for k in 5:
		var r0 := 4.0 - k * 0.42
		kit.drum(U * (0.6 + k * 5.0), r0, 5.0, Kit.CORAL if k % 2 else Kit.WHITE, 0.0, r0 - 0.42, 14, false)
	kit.drum(U * 25.6, 3.0, 0.5, Kit.DARK, 0.0, -1.0, 14)
	kit.drum(U * 26.1, 1.6, 2.6, Kit.GLOW, -2.6, -1.0, 10)
	kit.drum(U * 28.7, 2.2, 1.6, Kit.CORAL, 0.0, 0.2, 14)
	kit.block(Vector3(d * 0.24, 0.5, d * 0.2), 5, 4, 3, Kit.WHITE, 3.0)
	kit.hip(Vector3(d * 0.24, 3.5, d * 0.2), 5, 4, 1.4, Kit.CORAL)


static func make_marina(kit: Kit, w: float, d: float, chunk) -> void:
	## Jetties with moored sailing boats; at sea level.
	for row in 3:
		var z := (row - 1) * d * 0.33
		kit.box(Vector3(0, 0.5, z), Vector3(w, 0.4, 2.2), Color("a98a64"))
		var n := int(w / 9.0)
		for k in n:
			var x := (k - n * 0.5 + 0.5) * 9.0
			for s: float in [-1.0, 1.0]:
				if kit.rng.randf() < 0.7:
					boat(kit, Vector3(x, 0, z + s * 6.4), 0.0 if s > 0 else PI, kit.rng.randf() < 0.65)
			if chunk.detailed:
				kit.box(Vector3(x + 4.4, 1.0, z), Vector3(0.3, 1.2, 0.3), Kit.WHITE)


static func boat(kit: Kit, at: Vector3, yaw: float, sail: bool) -> void:
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, yaw), at)
	var hull := kit.pick([Kit.WHITE, Kit.WHITE, Color("27405c"), Color("8c3b34"), Color("2f7a78")])
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * 1.0, -0.4, -4)
		var b := Vector3(s * 1.5, 1.1, -4)
		var c := Vector3(s * 1.4, 1.1, 1.5)
		var e := Vector3(s * 0.9, -0.4, 1.5)
		if s > 0:
			kit.quad(e, c, b, a, hull)
			kit.quad(Vector3(0, -0.2, 3.8), Vector3(0, 1.4, 4.6), c, e, hull)
		else:
			kit.quad(a, b, c, e, hull)
			kit.quad(e, c, Vector3(0, 1.4, 4.6), Vector3(0, -0.2, 3.8), hull)
	kit.quad(Vector3(1.0, -0.4, -4), Vector3(1.5, 1.1, -4), Vector3(-1.5, 1.1, -4), Vector3(-1.0, -0.4, -4), hull)
	kit.quad(Vector3(-1.5, 1.05, -4), Vector3(-1.4, 1.05, 1.5), Vector3(1.4, 1.05, 1.5), Vector3(1.5, 1.05, -4), Color("c9a97d"))
	kit.tri(Vector3(-1.4, 1.05, 1.5), Vector3(0, 1.35, 4.6), Vector3(1.4, 1.05, 1.5), Color("c9a97d"))
	kit.box(Vector3(0, 1.6, -1.0), Vector3(1.7, 1.1, 2.6), Color("e6e8e6"))
	if sail:
		kit.box(Vector3(0, 6.5, 0.7), Vector3(0.14, 11, 0.14), Kit.WHITE)
		kit.beam(Vector3(0, 2.5, 0.6), Vector3(0, 2.5, -3.6), 0.22, Kit.WHITE)
	else:
		kit.box(Vector3(0, 2.4, -1.4), Vector3(1.6, 0.6, 1.4), Color("35505f"))
	kit.at = stand


# --- Vale Circuit ----------------------------------------------------------

static func make_grandstand(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, PAVE)
	var rows := 9
	for k in rows:
		var z := d * 0.5 - 2.0 - k * 1.5
		var h := 1.4 + k * 1.0
		kit.box(Vector3(0, h * 0.5, z - 0.75), Vector3(w - 2, h, 1.5), Color("9ea4a8"))
		if chunk.detailed:
			var seats := int((w - 6) / 6.0)
			for s in seats:
				kit.box(Vector3((s - seats * 0.5 + 0.5) * 6.0, h + 0.25, z - 0.7), Vector3(5.2, 0.5, 0.6), [Kit.CORAL, Color("3a6ea5"), Kit.WHITE][(s + k) % 3])
	var back := d * 0.5 - 2.0 - rows * 1.5
	for k in int(w / 14.0) + 1:
		var x := -w * 0.5 + 1.5 + k * 14.0
		if x < w * 0.5:
			kit.box(Vector3(x, 8.5, back), Vector3(0.6, 17, 0.6), Kit.STEEL)
			kit.beam(Vector3(x, 17, back), Vector3(x, 15.5, d * 0.5 - 1), 0.5, Kit.STEEL)
	kit.quad(Vector3(-w * 0.5, 15.8, d * 0.5 - 0.5), Vector3(-w * 0.5, 17.4, back - 1), Vector3(w * 0.5, 17.4, back - 1), Vector3(w * 0.5, 15.8, d * 0.5 - 0.5), Color("e3e6e6"))
	kit.quad(Vector3(w * 0.5, 15.7, d * 0.5 - 0.5), Vector3(w * 0.5, 17.3, back - 1), Vector3(-w * 0.5, 17.3, back - 1), Vector3(-w * 0.5, 15.7, d * 0.5 - 0.5), Color("8d969c"))
	kit.sign_board(Vector3(0, 16.0, d * 0.5 - 0.2), F, w * 0.5, 1.5, "VALE CIRCUIT", Kit.GOLD)


static func make_pit_building(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("8f9296"))
	kit.block(Vector3(0, 0, -2), w - 2, d - 7, 4.6, Color("c5cacb"), 0.0)
	kit.block(Vector3(0, 4.6, -2), w - 2, d - 6, 3.8, Color("47718a"), 1.0, 0.0, 3.8)
	kit.box(Vector3(0, 8.8, -1), Vector3(w, 0.5, d - 2), Kit.WHITE)
	kit.block(Vector3(-w * 0.38, 9.0, -2), 10, d - 8, 6, Color("47718a"), 1.0)
	var bays := int((w - 6) / 7.0)
	for k in bays:
		var x := (k - bays * 0.5 + 0.5) * 7.0
		var z := (d - 7) * 0.5 - 1.95
		kit.quad(Vector3(x - 2.7, 0.05, z), Vector3(x - 2.7, 3.8, z), Vector3(x + 2.7, 3.8, z), Vector3(x + 2.7, 0.05, z), Color("2b3138") if k % 3 else [Kit.CORAL, Kit.GOLD, Kit.ICE][k / 3 % 3].darkened(0.2))
		if chunk.detailed:
			kit.box(Vector3(x, 4.3, z + 0.1), Vector3(5.4, 0.5, 0.1), [Kit.CORAL, Kit.GOLD, Kit.ICE, Kit.WHITE][k % 4])


static func make_start_gantry(kit: Kit, w: float, _d: float, _chunk) -> void:
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * w * 0.5, 4.2, 0), Vector3(0.7, 8.4, 0.7), Kit.DARK)
	kit.box(Vector3(0, 8.4, 0), Vector3(w + 0.7, 1.9, 0.8), Kit.INK, 0.0, true)
	for f: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		kit.text(Vector3(0, 8.4, 0) + f * 0.45, f, 10, "VALE CIRCUIT", Kit.GOLD)
	for k in 5:
		kit.box(Vector3((k - 2) * 1.6, 7.0, 0), Vector3(0.7, 0.7, 0.4), Kit.CORAL, -1.8, true)


# --- Mountains and forest --------------------------------------------------

static func make_observatory(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(U * -2.6, Vector3(w, 5.6, d), Color("8b8a86"))
	var wall := Color("e8e9e6")
	kit.drum(U * 0.2, 7.0, 6, wall, 0.0, -1.0, 16)
	var last := 7.4
	var y := 6.2
	for k in 5:
		var a := PI * 0.5 * (k + 1) / 5.0
		var r := 7.4 * cos(a)
		var h := 6.2 + 7.0 * sin(a)
		kit.drum(U * y, last, h - y, Color("cfd6da") if k % 2 else Color("bcc6cc"), 0.0, maxf(r, 0.05), 16, false)
		last = maxf(r, 0.05)
		y = h
	kit.beam(Vector3(0, 9.4, 3), Vector3(0, 13.6, 8.6), 1.8, Kit.DARK)
	kit.block(Vector3(-w * 0.3, 0.2, 2), 7, 9, 3.4, wall, 3.0)
	if chunk.detailed:
		for k in 8:
			var x := (k - 3.5) * w / 8.4
			kit.box(Vector3(x, 0.8, d * 0.5 - 0.3), Vector3(0.12, 1.2, 0.12), Kit.STEEL)
		kit.box(Vector3(0, 1.4, d * 0.5 - 0.3), Vector3(w - 1, 0.12, 0.12), Kit.STEEL)


static func make_mast(kit: Kit, _w: float, _d: float, _chunk) -> void:
	for k in 3:
		var a := TAU * k / 3
		var p := Vector3(cos(a), 0, sin(a))
		kit.beam(p * 3.0 - U * 3, p * 0.5 + U * 52, 0.3, Kit.CORAL)
		for h in 8:
			var q := Vector3(cos(a + TAU / 3), 0, sin(a + TAU / 3))
			var r := lerpf(3.0, 0.5, h / 8.6)
			kit.beam(p * r + U * h * 6.4, q * r + U * h * 6.4, 0.14, Kit.WHITE)
	kit.box(U * 56, Vector3(0.24, 9, 0.24), Kit.WHITE)
	for h: float in [26.0, 52.0, 60.5]:
		kit.box(U * h, Vector3(0.9, 0.9, 0.9), Kit.CORAL, -2.4)


static func make_lookout(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(U * -1.6, Vector3(w, 3.6, d), Color("8b8a86"))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.beam(Vector3(x * 3.0, 0, z * 3.0), Vector3(x * 1.8, 13, z * 1.8), 0.4, Kit.WOOD)
			kit.box(Vector3(x * 2.3, 14.6, z * 2.3), Vector3(0.2, 3.0, 0.2), Kit.WOOD)
	kit.box(U * 13.1, Vector3(5.6, 0.3, 5.6), Kit.WOOD)
	kit.hip(U * 16, 5.0, 5.0, 2.2, Color("445548"))
	if chunk.detailed:
		for f: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
			kit.beam(f * 2.6 + U.cross(f) * 2.6 + U * 14.1, f * 2.6 - U.cross(f) * 2.6 + U * 14.1, 0.14, Kit.WOOD)
		_bench(kit, Vector3(0, 0.2, d * 0.3))


static func make_lodge(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(U * -2.0, Vector3(w, 4.4, d), Color("8b8a86"))
	var wood := Color("8a5f3f")
	kit.block(U * 0.2, w - 6, d - 9, 3.6, Color("d9d2c4"), 4.0)
	kit.block(U * 3.8, w - 5, d - 8, 6.0, wood, 2.0, 0.0, 3.0)
	kit.gable(U * 9.8, w - 5, d - 8, 7.0, Color("4e4a4a"), wood, 1.4)
	if chunk.detailed:
		kit.sign_board(Vector3(0, 4.2, (d - 8) * 0.5 + 0.3), F, 13, 1.6, "CORVUS LODGE", Kit.GOLD, Color("3a2c24"))
		for s: float in [-1.0, 1.0]:
			B.plant(kit, chunk, "pine", Vector3(s * w * 0.44, 0, d * 0.4), 0.7)
			Shops.table(kit, Vector3(s * 6, 0.2, d * 0.36))


# --- Coast Ring ------------------------------------------------------------

static func make_pylon(kit: Kit, w: float, _d: float, chunk) -> void:
	## A cable tower astride both carriageways. The deck is 36 m above the sea.
	var pale := Color("d9dedf")
	var hx := w * 0.5
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * hx, -2, 0), Vector3(8, 6, 12), Color("9ca2a4"))
		kit.beam(Vector3(s * hx, 0, 0), Vector3(s * hx, 37, 0), 3.4, pale)
		kit.beam(Vector3(s * hx, 37, 0), Vector3(s * 5.0, 96, 0), 3.0, pale)
		for k in 7:
			for z: float in [-1.0, 1.0]:
				var top := Vector3(s * lerpf(hx, 5.0, (0.45 + k * 0.08)), 37 + 59 * (0.45 + k * 0.08), 0)
				kit.beam(top, Vector3(s * (hx - 2.0), 36.6, z * (24 + k * 20.0)), 0.3, Kit.WHITE)
	kit.box(Vector3(0, 32, 0), Vector3(w, 2.6, 3), pale)
	kit.box(Vector3(0, 95, 0), Vector3(12, 3, 3), pale)
	kit.box(U * 97.4, Vector3(1.4, 1.4, 1.4), Kit.CORAL, -2.4)
	if chunk.detailed:
		for s: float in [-1.0, 1.0]:
			kit.beam(Vector3(s * hx, 38, 1.8), Vector3(s * 5.0, 94, 1.8), 0.4, Kit.ICE, -1.3)
