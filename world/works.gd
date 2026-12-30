extends RefCounted
## Harbour, industry and airport buildings.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const U := Vector3.UP
const F := Vector3.BACK
const YARD := Color("85888c")
const METAL := [Color("8fa3ad"), Color("b0574a"), Color("4f7f8c"), Color("c9b27c"), Color("6b7f93"), Color("9aa89b")]
const CARGO := [Color("b84c46"), Color("347682"), Color("e3994d"), Color("6782a2"), Color("bfcec9"), Color("4f7d55")]


static func _roller(kit: Kit, at: Vector3, w: float, h: float, tint: Color) -> void:
	kit.quad(at + Vector3(-w * 0.5, 0.05, 0), at + Vector3(-w * 0.5, h, 0), at + Vector3(w * 0.5, h, 0), at + Vector3(w * 0.5, 0.05, 0), tint, 5.0, Vector2(roundf(w / 0.9), 1))


static func container(kit: Kit, at: Vector3, tint: Color, along_x := true) -> void:
	var s := Vector3(12.2, 2.6, 2.45) if along_x else Vector3(2.45, 2.6, 12.2)
	kit.block(at, s.x, s.z, s.y, tint, 5.0)


static func truck(kit: Kit, at: Vector3, tint: Color) -> void:
	kit.box(at + Vector3(0, 1.0, -1.0), Vector3(2.5, 0.35, 12.0), Kit.DARK)
	kit.box(at + Vector3(0, 2.6, -2.4), Vector3(2.5, 2.8, 9.0), tint)
	kit.box(at + Vector3(0, 1.9, 4.2), Vector3(2.5, 2.4, 2.4), Color("dfe3e4"))
	kit.box(at + Vector3(0, 2.4, 5.42), Vector3(2.2, 0.9, 0.06), Color("2d3d4c"))
	for z: float in [4.2, -1.0, -5.0, -6.2]:
		for x: float in [-1.1, 1.1]:
			kit.box(at + Vector3(x, 0.5, z), Vector3(0.34, 1.0, 1.0), Color("22262c"))


static func make_warehouse(kit: Kit, w: float, d: float, chunk) -> void:
	var tint := kit.pick(METAL)
	B.slab(kit, w, d, YARD)
	var h := kit.rng.randf_range(7.0, 10.0)
	var bd := d - 9.0
	kit.block(Vector3(0, 0, -4), w - 3, bd, h, tint, 5.0)
	kit.gable(Vector3(0, h, -4), w - 3, bd, 2.2, tint.darkened(0.25), tint, 0.4)
	if not chunk.detailed:
		return
	var z := bd * 0.5 - 4.0
	for k in 3:
		var x := (k - 1) * w * 0.27
		_roller(kit, Vector3(x, 0, z + 0.05), 4.6, 4.6, Color("d6dadb"))
		kit.box(Vector3(x, 4.9, z + 0.7), Vector3(5.4, 0.2, 1.4), tint.darkened(0.3))
		for s: float in [-2.7, 2.7]:
			kit.box(Vector3(x + s, 0.5, z + 0.5), Vector3(0.25, 1.0, 0.25), Kit.GOLD)
	kit.sign_board(Vector3(0, h - 1.4, z + 0.2), F, 13, 1.7, kit.word(["KOBALT", "NORDIC", "TRITON", "HARBOR", "PACIFIC", "CARGO"]), Kit.WHITE, Color("2c3c50"))
	truck(kit, Vector3((kit.rng.randi_range(0, 1) * 2 - 1) * w * 0.27, 0, z + 1.6), kit.pick(CARGO))
	for k in 4:
		kit.box(Vector3(-w * 0.4 + k * 1.5, 0.45 + 0.0, z + 5.2), Vector3(1.2, 0.9, 1.2), Color("a98256"))


static func make_containers(kit: Kit, w: float, d: float, _chunk) -> void:
	B.slab(kit, w, d, YARD)
	for row in 6:
		for col in 2:
			var high := kit.rng.randi_range(1, 3)
			for level in high:
				container(kit, Vector3((col - 0.5) * 13.2, level * 2.62, -d * 0.5 + 2.4 + row * 3.4), kit.pick(CARGO))


static func make_yard(kit: Kit, w: float, d: float, chunk) -> void:
	## A terminal: long rows of stacks with a straddling gantry.
	B.slab(kit, w, d, YARD)
	var rows := int((d - 8) / 11.0)
	var cols := int((w - 6) / 13.0)
	for row in rows:
		var z := (row - (rows - 1) * 0.5) * 11.0
		for col in cols:
			var x := (col - (cols - 1) * 0.5) * 13.0
			for lane: float in [-1.35, 1.35]:
				for level in kit.rng.randi_range(0, 4):
					container(kit, Vector3(x, level * 2.62, z + lane), kit.pick(CARGO))
		if chunk.detailed:
			kit.flat(Vector3(0, 0.03, z + 5.5), w - 8, 0.2, Kit.GOLD)
	var gz := (kit.rng.randi_range(0, maxi(rows - 1, 0)) - (rows - 1) * 0.5) * 11.0
	var gx := kit.rng.randf_range(-0.25, 0.25) * w
	for s: float in [-1.0, 1.0]:
		for t: float in [-3.0, 3.0]:
			kit.box(Vector3(gx + t, 8, gz + s * 4.4), Vector3(0.6, 16, 0.6), Color("e2a93b"))
		kit.box(Vector3(gx, 1.0, gz + s * 4.4), Vector3(8, 1.2, 1.0), Color("e2a93b"))
	for t: float in [-3.0, 3.0]:
		kit.box(Vector3(gx + t, 16.2, gz), Vector3(1.0, 1.2, 12), Color("e2a93b"))
	kit.box(Vector3(gx, 15.2, gz), Vector3(3.4, 1.8, 2.2), Color("dfe3e4"))
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 2), 8, 0), Vector3(0.35, 16, 0.35), Kit.STEEL)
		kit.box(Vector3(s * (w * 0.5 - 2), 16.2, 0), Vector3(2.6, 0.9, 2.6), Color("fff0cf"), -1.1)


static func make_tanks(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("777b7e"))
	for k in 3:
		var at := Vector3((k - 1) * 9.4, 0, -2.0 if k != 1 else 1.5)
		var r := 4.1
		var h := kit.rng.randf_range(8, 12)
		kit.drum(at, r, h, Color("dadfdf"), 0.0, -1.0, 14, false)
		kit.drum(at + U * h, r, 1.2, Color("c3caca"), 0.0, 0.4, 14)
		kit.drum(at + U * h * 0.62, r + 0.05, 1.0, [Kit.CORAL, Color("3a7ca5"), Kit.GOLD][k], 0.0, -1.0, 14, false)
		if chunk.detailed:
			for i in 12:
				var a := TAU * i / 12.0 * 0.6
				kit.box(at + Vector3(cos(a) * (r + 0.4), (i + 1) * h / 13.0, sin(a) * (r + 0.4)), Vector3(1.0, 0.1, 0.8), Kit.STEEL)
			kit.beam(at + Vector3(0, 0.7, r), at + Vector3(0, 0.7, d * 0.5 - 2), 0.35, Color("8fa0a8"))
	kit.beam(Vector3(-w * 0.45, 0.7, d * 0.5 - 2), Vector3(w * 0.45, 0.7, d * 0.5 - 2), 0.45, Color("8fa0a8"))
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(0, 0.4, s * (d * 0.5 - 0.6)), Vector3(w - 1, 0.8, 0.4), Color("a6a8a8"))


static func make_factory(kit: Kit, w: float, d: float, chunk) -> void:
	var brick := kit.pick([Color("a05a48"), Color("8f6a56"), Color("7d8891")])
	B.slab(kit, w, d, YARD)
	kit.block(Vector3(-4, 0, -3), w - 14, d - 8, 8.5, brick, 3.0, 0.0, 8.5)
	var teeth := 5
	var tw := (w - 14) / teeth
	for k in teeth:
		var x := -4 - (w - 14) * 0.5 + k * tw
		var z0 := -3 - (d - 8) * 0.5
		var z1 := -3 + (d - 8) * 0.5
		var a := Vector3(x, 8.5, z0)
		var b := Vector3(x, 8.5, z1)
		kit.quad(b, b + U * 3.4, a + U * 3.4, a, Color("4d6f82"), 1.0, Vector2(8, 1))
		kit.quad(a + Vector3(tw, 0, 0), a + U * 3.4, b + U * 3.4, b + Vector3(tw, 0, 0), Color("59616b"))
		kit.tri(b, b + U * 3.4, b + Vector3(tw, 0, 0), brick)
		kit.tri(a + Vector3(tw, 0, 0), a + U * 3.4, a, brick)
	for k in 2:
		var at := Vector3(w * 0.5 - 5, 0, -8 + k * 9)
		kit.drum(at, 1.9, 26 - k * 5, Color("b7a99a"), 0.0, 1.2, 10)
		kit.drum(at + U * (20 - k * 5), 1.52, 2.2, Kit.CORAL, 0.0, 1.45, 10, false)
		kit.box(at + U * (26.4 - k * 5), Vector3(0.5, 0.5, 0.5), Kit.CORAL, -2.2)
	if chunk.detailed:
		_roller(kit, Vector3(-10, 0, d * 0.5 - 6.95), 5.5, 5.0, Color("c5cacb"))
		_roller(kit, Vector3(4, 0, d * 0.5 - 6.95), 5.5, 5.0, Color("c5cacb"))
		kit.sign_board(Vector3(-3, 6.8, d * 0.5 - 6.75), F, 14, 1.6, kit.word(["FOUNDRY", "STEELWORKS", "TURBINE", "FORGE"]), Kit.GOLD)


static func make_yard_office(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, YARD)
	kit.block(Vector3(0, 0, -2), w - 4, d - 7, 6.8, Color("c9cdc8"), 3.0)
	kit.box(Vector3(0, 7.0, -2), Vector3(w - 3, 0.4, d - 6), Color("4f7f8c"))
	if chunk.detailed:
		kit.box(Vector3(0, 1.1, (d - 7) * 0.5 - 1.95), Vector3(1.6, 2.2, 0.1), Kit.DARK)
		kit.box(Vector3(w * 0.36, 4.5, d * 0.5 - 1), Vector3(0.14, 9, 0.14), Kit.WHITE)
		kit.leaf(Vector3(w * 0.36, 8.8, d * 0.5 - 1), Vector3(w * 0.36, 7.4, d * 0.5 - 1), Vector3(w * 0.36 - 2.6, 8.1, d * 0.5 - 1), Color("3a7ca5"))
		B.plant(kit, chunk, "bush", Vector3(-w * 0.3, 0, d * 0.4), 0.8)


static func make_crane(kit: Kit, w: float, d: float, chunk) -> void:
	## A ship-to-shore crane; local -Z points out to sea.
	var paint := Color("d8663f") if kit.rng.randf() < 0.6 else Color("3f86a8")
	kit.box(Vector3(0, -1.6, 0), Vector3(w, 3.5, d), YARD)
	var hx := w * 0.5 - 2.0
	var hz := d * 0.5 - 2.0
	for x: float in [-hx, hx]:
		for z: float in [-hz, hz]:
			kit.beam(Vector3(x, 0, z), Vector3(x * 0.8, 30, z * 0.8), 1.3, paint)
			kit.box(Vector3(x, 0.8, z), Vector3(3.2, 1.6, 1.6), Kit.DARK)
		kit.beam(Vector3(x, 12, -hz), Vector3(x, 12, hz), 1.0, paint)
		kit.beam(Vector3(x * 0.8, 30, -hz), Vector3(x * 0.8, 30, hz), 1.3, paint)
		kit.beam(Vector3(x * 0.8, 30, -hz * 0.8), Vector3(0, 46, -2), 0.8, paint)
		kit.beam(Vector3(x * 0.4, 31, hz + 8), Vector3(x * 0.4, 31, -hz - 40), 1.2, paint)
	for z: float in [-hz, hz]:
		kit.beam(Vector3(-hx, 12, z), Vector3(hx, 12, z), 1.0, paint)
	kit.beam(Vector3(0, 46, -2), Vector3(0, 32, -hz - 36), 0.35, Kit.STEEL)
	kit.beam(Vector3(0, 46, -2), Vector3(0, 32, hz + 6), 0.35, Kit.STEEL)
	kit.box(Vector3(0, 33.5, hz + 3), Vector3(8, 4, 7), Color("dfe3e4"))
	kit.box(Vector3(0, 28.8, -hz - 14), Vector3(3, 2.4, 3), Color("dfe3e4"))
	if chunk.detailed:
		for s: float in [-0.8, 0.8]:
			kit.box(Vector3(s, 21, -hz - 14), Vector3(0.1, 13, 0.1), Kit.DARK)
		container(kit, Vector3(0, 11.5, -hz - 14), kit.pick(CARGO), false)
	kit.box(Vector3(0, 46.6, -2), Vector3(0.8, 0.8, 0.8), Kit.CORAL, -2.2)


static func make_ship(kit: Kit, w: float, d: float, _chunk) -> void:
	## A container ship along local Z, bow towards +Z, waterline at 0.
	var red := Color("8c3b34")
	var hull := kit.pick([Color("27405c"), Color("30504a"), Color("4a3a4e")])
	var hw := w * 0.5
	var z0 := -d * 0.5
	var z1 := d * 0.5 - 16.0
	for part: Array in [[-1.5, 1.0, red, 0.92], [1.0, 8.5, hull, 1.0]]:
		var lo: float = part[0]
		var hi: float = part[1]
		var x: float = hw * part[3]
		var c: Color = part[2]
		kit.quad(Vector3(x, lo, z1), Vector3(x, hi, z1), Vector3(x, hi, z0), Vector3(x, lo, z0), c)
		kit.quad(Vector3(-x, lo, z0), Vector3(-x, hi, z0), Vector3(-x, hi, z1), Vector3(-x, lo, z1), c)
		kit.quad(Vector3(x, lo, z0), Vector3(x, hi, z0), Vector3(-x, hi, z0), Vector3(-x, lo, z0), c)
		var bow := d * 0.5 + (0.0 if hi > 2 else -3.0)
		kit.quad(Vector3(0, lo, bow - 3), Vector3(0, hi + (2.0 if hi > 2 else 0.0), bow), Vector3(x, hi, z1), Vector3(x, lo, z1), c)
		kit.quad(Vector3(-x, lo, z1), Vector3(-x, hi, z1), Vector3(0, hi + (2.0 if hi > 2 else 0.0), bow), Vector3(0, lo, bow - 3), c)
	kit.flat(Vector3(0, 8.4, (z0 + z1) * 0.5), w, z1 - z0, Color("7c5a50"))
	kit.tri(Vector3(-hw, 8.4, z1), Vector3(0, 9.8, d * 0.5), Vector3(hw, 8.4, z1), Color("7c5a50"))
	kit.block(Vector3(0, 8.4, z0 + 12), w * 0.86, 11, 19, Color("e6e8e6"), 3.0)
	kit.box(Vector3(0, 28.4, z0 + 12), Vector3(w + 2, 2, 5), Color("e6e8e6"))
	kit.drum(Vector3(0, 27, z0 + 6), 2.2, 7, Kit.CORAL, 0.0, 1.8, 10)
	var bays := int((z1 - z0 - 26) / 13.4)
	for bay in bays:
		var z := z0 + 26 + bay * 13.4
		var across := int((w - 1) / 2.6)
		var tall := kit.rng.randi_range(2, 5)
		for k in across:
			for level in maxi(1, tall - kit.rng.randi_range(0, 1)):
				container(kit, Vector3((k - (across - 1) * 0.5) * 2.6, 8.4 + level * 2.62, z), kit.pick(CARGO), false)


# --- Airfield --------------------------------------------------------------

static func plane(kit: Kit, at: Vector3, yaw: float, stripe: Color, scale := 1.0) -> void:
	## An airliner of our own design: high tail, twin engines under the wing.
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, yaw).scaled(Vector3.ONE * scale), at)
	var white := Color("eef0ef")
	kit.at = kit.at * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 3.6, -15))
	kit.drum(Vector3.ZERO, 2.0, 30, white, 0.0, 2.0, 12, false)
	kit.drum(Vector3(0, 30, 0), 2.0, 3.6, white, 0.0, 0.5, 12)
	kit.drum(Vector3(0, -7, 0), 0.6, 7, white, 0.0, 2.0, 12, false)
	kit.at = stand * Transform3D(Basis(U, yaw).scaled(Vector3.ONE * scale), at)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 1.99, 4.1, 0), Vector3(0.08, 0.5, 27), Color("31485c"))
		kit.box(Vector3(s * 1.96, 3.3, 0), Vector3(0.1, 0.5, 29), stripe)
		var root := Vector3(s * 1.6, 2.8, 4)
		var tip := Vector3(s * 17, 3.9, -6)
		for y: float in [0.0, 0.35]:
			if (y > 0.0) == (s > 0.0):
				kit.quad(root + U * y, root + Vector3(0, y, -7), tip + Vector3(0, y, -2), tip + U * y, Color("d3d9dc"))
			else:
				kit.quad(tip + U * y, tip + Vector3(0, y, -2), root + Vector3(0, y, -7), root + U * y, Color("d3d9dc"))
		if s > 0.0:
			kit.quad(root, root + U * 0.35, tip + U * 0.35, tip, white)
		else:
			kit.quad(tip, tip + U * 0.35, root + U * 0.35, root, white)
		kit.leaf(tip + U * 0.3, tip + Vector3(0, 0.3, -2), tip + Vector3(s * 0.4, 2.4, -2.6), stripe)
		kit.at = stand * Transform3D(Basis(U, yaw).scaled(Vector3.ONE * scale), at) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(s * 6, 1.9, -1.5))
		kit.drum(Vector3.ZERO, 0.8, 4, stripe, 0.0, 1.05, 10)
		kit.at = stand * Transform3D(Basis(U, yaw).scaled(Vector3.ONE * scale), at)
		kit.leaf(Vector3(s * 0.5, 4.6, -17), Vector3(s * 6, 5.2, -21), Vector3(s * 0.5, 4.6, -21), Color("d3d9dc"))
		kit.box(Vector3(s * 2.6, 0.9, -2), Vector3(0.7, 1.8, 0.9), Kit.DARK)
	kit.quad(Vector3(0.18, 5.4, -14.5), Vector3(0.18, 11.4, -20), Vector3(0.18, 11.4, -22.5), Vector3(0.18, 5.2, -21.5), stripe)
	kit.quad(Vector3(-0.18, 5.2, -21.5), Vector3(-0.18, 11.4, -22.5), Vector3(-0.18, 11.4, -20), Vector3(-0.18, 5.4, -14.5), stripe)
	kit.box(Vector3(0, 0.9, 12), Vector3(0.6, 1.8, 0.8), Kit.DARK)
	kit.box(Vector3(0, 4.6, 16.6), Vector3(2.6, 0.7, 1.0), Color("31485c"))
	kit.at = stand


static func make_runway(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(Vector3(0, -0.45, 0), Vector3(w, 1.0, d), Color("4b515b"))
	for k in int(w / 30.0):
		kit.flat(Vector3((k + 0.5) * 30.0 - w * 0.5, 0.07, 0), 16, 0.9, Kit.WHITE)
	for s: float in [-1.0, 1.0]:
		kit.flat(Vector3(0, 0.07, s * (d * 0.5 - 1.5)), w, 0.7, Kit.WHITE)
		if chunk.detailed:
			for k in int(w / 20.0):
				kit.box(Vector3((k + 0.5) * 20.0 - w * 0.5, 0.25, s * (d * 0.5 + 0.8)), Vector3(0.4, 0.5, 0.4), Color("ffe3a8"), -2.0)


static func make_runway_end(kit: Kit, w: float, d: float, chunk) -> void:
	make_runway(kit, w, d, chunk)
	for k in 10:
		kit.flat(Vector3(-w * 0.5 + 20, 0.09, (k - 4.5) * 4.2), 26, 2.0, Kit.WHITE)
	for k in 12:
		kit.box(Vector3(-w * 0.5 - 0.5, 0.3, (k - 5.5) * 4.0), Vector3(0.5, 0.5, 0.5), Color("63f0a0"), -2.0)


static func make_apron(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(Vector3(0, -0.45, 0), Vector3(w, 1.0, d), Color("7d8287"))
	kit.flat(Vector3(0, 0.07, d * 0.5 - 12), w, 0.5, Kit.GOLD)
	if chunk.detailed:
		for k in int(w / 40.0):
			var x := (k + 0.5) * 40.0 - w * 0.5
			kit.flat(Vector3(x, 0.07, -4), 0.4, d - 30, Kit.GOLD)


static func make_taxiway(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(Vector3(0, -0.47, 0), Vector3(w, 1.0, d), Color("5d636c"))
	kit.flat(Vector3(0, 0.05, 0), 0.45, d, Kit.GOLD)
	if chunk.detailed:
		for k in int(d / 20.0):
			for s: float in [-1.0, 1.0]:
				kit.box(Vector3(s * (w * 0.5 + 0.5), 0.2, (k + 0.5) * 20.0 - d * 0.5), Vector3(0.35, 0.45, 0.35), Color("5b8cff"), -1.8)


static func make_gates(kit: Kit, w: float, d: float, chunk) -> void:
	## Apron with parked airliners, noses to the terminal (local -Z).
	make_apron(kit, w, d, chunk)
	var n := int(w / 42.0)
	for k in n:
		if kit.rng.randf() < 0.82:
			var x := (k + 0.5) * 42.0 - w * 0.5
			plane(kit, Vector3(x, 0.05, -d * 0.5 + 24), PI, kit.pick([Kit.CORAL, Color("2c7da0"), Color("e0a83a"), Color("4b8f62"), Color("6a4c93")]))
			if chunk.detailed:
				kit.box(Vector3(x + 6, 0.8, -d * 0.5 + 12), Vector3(1.6, 1.0, 3.0), Kit.GOLD)
				kit.box(Vector3(x + 6, 0.8, -d * 0.5 + 16), Vector3(1.4, 0.9, 2.2), Color("a9b2b8"))


static func make_terminal(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("aeb1b0"))
	var glass := Color("47718a")
	kit.block(Vector3(0, 0, -3), w - 10, d - 16, 6, Color("59616c"), 4.0)
	kit.block(Vector3(0, 6, -3), w - 4, d - 12, 8, glass, 1.0, 0.0, 4.0)
	# A roof in waves.
	var waves := 12
	var span := (w + 6) / waves
	for k in waves:
		var x := (k - waves * 0.5) * span
		var z0 := -d * 0.5
		var z1 := d * 0.5 - 1.0
		var low := 14.0
		var top := 18.4
		kit.quad(Vector3(x, low, z1), Vector3(x, low, z0), Vector3(x + span * 0.5, top, z0), Vector3(x + span * 0.5, top, z1), Color("dfe4e6"))
		kit.quad(Vector3(x + span * 0.5, top, z1), Vector3(x + span * 0.5, top, z0), Vector3(x + span, low, z0), Vector3(x + span, low, z1), Color("cdd5d9"))
		kit.tri(Vector3(x, low, z1), Vector3(x + span * 0.5, top, z1), Vector3(x + span, low, z1), Color("6f95a8"))
		kit.tri(Vector3(x + span, low, z0), Vector3(x + span * 0.5, top, z0), Vector3(x, low, z0), Color("6f95a8"))
	kit.sign_board(Vector3(0, 21.2, d * 0.5 - 2), F, 44, 4.6, "AZURE AIRPORT", Kit.ICE)
	for k in 5:
		var x := (k - 2) * w * 0.19
		kit.box(Vector3(x, 5.4, -d * 0.5 - 4), Vector3(3, 3, 12), Color("c7ced2"))
	if chunk.detailed:
		for k in 13:
			var x := (k - 6) * w / 13.4
			kit.box(Vector3(x, 7, d * 0.5 - 2.2), Vector3(0.7, 14, 0.7), Kit.WHITE)
		kit.box(Vector3(0, 5.2, d * 0.5 - 5.4), Vector3(w * 0.8, 0.3, 5), Kit.WHITE)
		kit.box(Vector3(0, 5.0, d * 0.5 - 5.4), Vector3(w * 0.78, 0.06, 0.6), Kit.GLOW, -1.8)
		for s: float in [-1.0, 1.0]:
			kit.sign_board(Vector3(s * w * 0.27, 6.4, d * 0.5 - 2.6), F, 16, 1.6, ["DEPARTURES", "ARRIVALS"][int(s > 0)], Kit.GOLD)


static func make_control_tower(kit: Kit, w: float, d: float, _chunk) -> void:
	B.slab(kit, w, d, Color("aeb1b0"))
	kit.block(Vector3(0, 0, 0), w - 6, d - 6, 6, Color("c9cdc8"), 3.0)
	kit.drum(U * 6, 3.4, 30, Color("d9dcda"), 0.0, 2.6, 12)
	kit.drum(U * 36, 2.6, 3, Color("b9c0c2"), 0.0, 6.0, 12)
	kit.drum(U * 39, 5.4, 4, Color("3f6579"), 0.0, 6.4, 12)
	kit.drum(U * 43, 6.8, 0.8, Color("e4e7e6"), 0.0, 6.0, 12)
	kit.box(U * 47, Vector3(0.3, 7, 0.3), Kit.CORAL)
	kit.box(U * 50.6, Vector3(0.7, 0.7, 0.7), Kit.CORAL, -2.4)


static func make_hangar(kit: Kit, w: float, d: float, chunk) -> void:
	var tint := kit.pick([Color("8fa3ad"), Color("b9b5a6"), Color("7f94a8")])
	B.slab(kit, w, d, Color("9b9e9f"))
	var steps := 8
	var hw := w * 0.5 - 2
	var z0 := -d * 0.5 + 1
	var z1 := d * 0.5 - 4
	var last := Vector3(-hw, 0, 0)
	for k in range(1, steps + 1):
		var a := PI - PI * k / steps
		var next := Vector3(cos(a) * hw, sin(a) * 15.0, 0)
		kit.quad(last + F * z1, last + F * z0, next + F * z0, next + F * z1, tint if k % 2 else tint.darkened(0.08))
		kit.tri(next + F * z0, last + F * z0, Vector3(0, 0, z0), tint.darkened(0.2))
		last = next
	# The open mouth: dark inside with half-open doors.
	last = Vector3(-hw, 0, 0)
	for k in range(1, steps + 1):
		var a := PI - PI * k / steps
		var next := Vector3(cos(a) * hw, sin(a) * 15.0, 0)
		kit.tri(last + F * (z1 - 0.4), next + F * (z1 - 0.4), Vector3(0, 0, z1 - 0.4), Color("20262c"))
		kit.quad(last * 0.93 + F * z1, last + F * z1, next + F * z1, next * 0.93 + F * z1, Color("e2e5e4"))
		last = next
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * hw * 0.55, 5.2, z1 + 0.2), Vector3(hw * 0.42, 10.4, 0.3), Color("c2c8c9"))
	if chunk.detailed:
		kit.sign_board(Vector3(0, 12.6, z1 + 0.5), F, 12, 1.6, kit.word(["AERO", "SKYLINE", "FALCON", "JETWORKS"]), Kit.WHITE, Color("2c3c50"))
		plane(kit, Vector3(0, 0.1, z1 - 2.0), 0.0, kit.pick([Kit.CORAL, Color("2c7da0"), Color("e0a83a")]), 0.55)


static func make_radar(kit: Kit, w: float, d: float, _chunk) -> void:
	B.slab(kit, w, d, Color("9b9e9f"))
	for x: float in [-3.0, 3.0]:
		for z: float in [-3.0, 3.0]:
			kit.beam(Vector3(x, 0, z), Vector3(x * 0.5, 16, z * 0.5), 0.4, Kit.CORAL)
	kit.box(U * 16.3, Vector3(5, 0.5, 5), Kit.WHITE)
	kit.drum(U * 16.6, 2.6, 1.6, Color("e8ecec"), 0.0, 3.0, 10)
	kit.drum(U * 18.2, 3.0, 2.4, Color("e8ecec"), 0.0, 1.2, 10)


## A building going up: raw floors, a hoarding and the mast of the tower crane.
## Its turning part belongs to skyline.gd.
static func make_crane_site(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(Vector3(0, -0.6, 0), Vector3(w, 1.3, d), Color("a58f72"))
	var raw := Color("b4b1a8")
	var x := -w * 0.5 + 15.0
	for floor_index in 5:
		kit.box(Vector3(x, 0.4 + floor_index * 3.4, 0), Vector3(22, 0.4, 26), raw, 0.0, true)
		if floor_index == 4: break
		for px: float in [-9.5, 0.0, 9.5]:
			for pz: float in [-11.5, 0.0, 11.5]:
				kit.box(Vector3(x + px, 2.3 + floor_index * 3.4, pz), Vector3(0.6, 3.2, 0.6), raw)
	for k in 8 if chunk.detailed else 0: # bars waiting for the next floor
		kit.box(Vector3(x - 9.5 + (k % 4) * 6.3, 14.9, -11.5 if k < 4 else 11.5), Vector3(0.12, 1.8, 0.12), Color("8c5a44"))
	var tall := 34.0
	for sx: float in [-0.8, 0.8]:
		for sz: float in [-0.8, 0.8]:
			kit.box(Vector3(sx, tall * 0.5, sz), Vector3(0.2, tall, 0.2), Color("e0a83a"))
	for k in 17 if chunk.detailed else 0:
		var y := k * 2.0
		kit.beam(Vector3(-0.8, y, 0.8), Vector3(0.8, y + 2.0, 0.8), 0.1, Color("e0a83a"))
		kit.beam(Vector3(0.8, y, -0.8), Vector3(-0.8, y + 2.0, -0.8), 0.1, Color("e0a83a"))
	kit.box(Vector3(0, 0.6, 0), Vector3(4, 1.2, 4), Color("8a8d8c"))
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(0, 1.1, s * (d * 0.5 - 0.3)), Vector3(w - 1, 2.0, 0.12), Color("3f7f8c"), 5.0)
		kit.box(Vector3(s * (w * 0.5 - 0.4), 1.1, 0), Vector3(0.12, 2.0, d - 1), Color("3f7f8c"), 5.0)
	kit.box(Vector3(w * 0.5 - 7, 1.4, -8), Vector3(6, 2.6, 2.5), Color("d9d5c8"), 3.0)
	truck(kit, Vector3(w * 0.5 - 8, 0.05, 6), Color("d8663f"))


## Only keeps the ground under the railway free of trees.
static func make_railhead(_kit: Kit, _w: float, _d: float, _chunk) -> void:
	pass
