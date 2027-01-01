extends RefCounted
## Houses: suburbs, beach and terraces.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const U := Vector3.UP
const F := Vector3.BACK # towards the road
const WALLS := [Color("e8dcc4"), Color("d9e1e0"), Color("e3b99a"), Color("c9d6c3"), Color("dfc9b8"), Color("b9c9d6"), Color("e6e3da"), Color("cfa58c")]
const ROOFS := [Color("7a4a3f"), Color("4d5966"), Color("8b5d46"), Color("5b4b4a"), Color("6d7278"), Color("944f42")]
const DOORS := [Color("7f3b32"), Color("2f5d62"), Color("355070"), Color("c98b3d"), Color("e8e4da"), Color("3f4a3c")]
const LAWN := Color("6a9a5a")
const PATH := Color("b3aca0")
const HEDGE := Color("47724a")
const FRAME := Color("ece9e0")


static func _door(kit: Kit, at: Vector3, tint: Color, w := 1.1) -> void:
	kit.box(at + U * 1.18, Vector3(w + 0.3, 2.36, 0.1), FRAME)
	kit.box(at + U * 1.08 + F * 0.05, Vector3(w, 2.16, 0.1), tint)


static func _garage(kit: Kit, at: Vector3, w: float, d: float, wall: Color, roof: Color, fine: bool) -> void:
	kit.block(at, w, d, 2.8, wall, 0.0)
	kit.box(at + U * 2.92, Vector3(w + 0.5, 0.25, d + 0.5), roof)
	if fine:
		var front := at + F * (d * 0.5 + 0.03)
		kit.quad(front + Vector3(-w * 0.4, 0.05, 0), front + Vector3(-w * 0.4, 2.3, 0), front + Vector3(w * 0.4, 2.3, 0), front + Vector3(w * 0.4, 0.05, 0),
			Color("d8d5cc"), 5.0, Vector2(4, 1))


static func _hedges(kit: Kit, w: float, d: float, gate_x: float, gate: float) -> void:
	var kind := kit.rng.randi_range(0, 2)
	if kind == 2:
		return
	var tint := HEDGE if kind == 0 else FRAME
	var high := 1.05 if kind == 0 else 0.85
	var thick := 0.7 if kind == 0 else 0.12
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 0.5), high * 0.5, 0), Vector3(thick, high, d - 1.0), tint)
	kit.box(Vector3(0, high * 0.5, -d * 0.5 + 0.5), Vector3(w - 1.0, high, thick), tint)
	# The front is open at the drive.
	var left := gate_x - gate * 0.5 + w * 0.5 - 1.0
	var right := w * 0.5 - 1.0 - gate_x - gate * 0.5
	if left > 1.0:
		kit.box(Vector3(-w * 0.5 + 0.5 + left * 0.5, high * 0.5, d * 0.5 - 0.6), Vector3(left, high, thick), tint)
	if right > 1.0:
		kit.box(Vector3(w * 0.5 - 0.5 - right * 0.5, high * 0.5, d * 0.5 - 0.6), Vector3(right, high, thick), tint)


static func _drive(kit: Kit, x: float, from: float, d: float, wide: float) -> void:
	kit.flat(Vector3(x, 0.03, (from + d * 0.5) * 0.5), wide, d * 0.5 - from, PATH)
	# Down to the pavement, whatever the difference in height.
	var z := d * 0.5
	kit.quad(Vector3(x - wide * 0.5, -0.32, z + 0.9), Vector3(x - wide * 0.5, 0.03, z), Vector3(x + wide * 0.5, 0.03, z), Vector3(x + wide * 0.5, -0.32, z + 0.9), PATH)


static func make_house(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var wall := kit.pick(WALLS)
	var roof := kit.pick(ROOFS)
	var floors := kit.rng.randi_range(1, 2)
	var side := -1.0 if kit.rng.randf() < 0.5 else 1.0
	var hipped := kit.rng.randf() < 0.45
	B.slab(kit, w, d, LAWN)
	var bw := 10.6 if w < 25.0 else 13.0
	var bd := kit.rng.randf_range(8.2, 9.6)
	var h := 3.0 * floors + 0.3
	var home := Vector3(-side * (w * 0.5 - bw * 0.5 - 1.2), 0, -1.6)
	kit.block(home, bw, bd, h, wall, 3.0, 0.0, 3.0)
	if hipped:
		kit.hip(home + U * h, bw, bd, 2.5, roof)
	else:
		kit.gable(home + U * h, bw, bd, 3.0, roof, wall)
	var gx := side * (w * 0.5 - 3.4)
	var gz := kit.rng.randf_range(-2.0, 1.5)
	_garage(kit, Vector3(gx, 0, gz), 4.6, 6.4, wall.darkened(0.08), roof, fine)
	B.plant(kit, chunk, "tree" if kit.rng.randf() < 0.7 else "birch", Vector3(-side * w * 0.36, 0, -d * 0.36), kit.rng.randf_range(0.6, 0.95))
	if not fine:
		return
	_drive(kit, gx, gz + 3.2, d, 3.6)
	_hedges(kit, w, d, gx, 4.4)
	var front := home + F * (bd * 0.5)
	_door(kit, front + F * 0.05, kit.pick(DOORS))
	# Porch with two posts and a step.
	kit.box(front + Vector3(0, 0.1, 1.0), Vector3(3.6, 0.2, 2.0), PATH.lightened(0.1))
	kit.box(front + Vector3(0, 2.75, 1.0), Vector3(3.9, 0.18, 2.2), roof)
	for s: float in [-1.6, 1.6]:
		kit.box(front + Vector3(s, 1.4, 1.8), Vector3(0.16, 2.5, 0.16), FRAME)
	kit.box(front + Vector3(0.0, 2.55, 0.9), Vector3(0.3, 0.08, 0.3), Kit.GLOW, -1.6)
	kit.flat(front + Vector3(0, 0.03, 1.0 + (d * 0.5 - front.z) * 0.5), 1.3, d * 0.5 - front.z - 1.6, PATH)
	kit.box(home + Vector3(bw * 0.28, h + 2.1, -bd * 0.16), Vector3(0.8, 2.6, 0.8), Kit.BRICK)
	# Letter box, bin and whatever this family owns.
	kit.box(Vector3(gx - side * 2.6, 0.55, d * 0.5 - 0.7), Vector3(0.1, 1.1, 0.1), FRAME)
	kit.box(Vector3(gx - side * 2.6, 1.15, d * 0.5 - 0.7), Vector3(0.28, 0.24, 0.5), Kit.CORAL)
	kit.box(Vector3(gx - side * 2.7, 0.55, gz + 2.6), Vector3(0.6, 1.1, 0.6), Color("3f5a4a"))
	match kit.rng.randi_range(0, 3):
		0: # pool
			kit.box(Vector3(side * 1.0, 0.03, -d * 0.36), Vector3(7.4, 0.12, 4.4), Color("d8d3c7"))
			kit.flat(Vector3(side * 1.0, 0.1, -d * 0.36), 6.4, 3.4, Color("45b4cc"))
		1: # trampoline
			kit.drum(Vector3(side * 2.0, 0.6, -d * 0.36), 1.7, 0.14, Color("33475a"))
			for k in 4:
				kit.box(Vector3(side * 2.0 + cos(k * TAU / 4) * 1.5, 0.3, -d * 0.36 + sin(k * TAU / 4) * 1.5), Vector3(0.08, 0.6, 0.08), Kit.STEEL)
		2: # shed
			kit.block(Vector3(side * 2.0, 0, -d * 0.38), 2.8, 2.2, 1.9, Kit.WOOD, 0.0)
			kit.gable(Vector3(side * 2.0, 1.9, -d * 0.38), 2.8, 2.2, 0.7, roof, Kit.WOOD, 0.2)
	B.plant(kit, chunk, "bush", Vector3(home.x - side * bw * 0.3, 0, front.z + 1.1), 0.7)
	B.plant(kit, chunk, "bush", Vector3(home.x + side * bw * 0.34, 0, front.z + 1.1), 0.6)


static func make_house_wide(kit: Kit, w: float, d: float, chunk) -> void:
	make_house(kit, w, d, chunk)


static func make_terrace(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	B.slab(kit, w, d, LAWN)
	var units := 5
	var uw := (w - 1.5) / units
	var roof := kit.pick(ROOFS)
	for i in units:
		var wall := kit.pick(WALLS)
		var x := (i - (units - 1) * 0.5) * uw
		var step := (i % 2) * 0.5
		kit.block(Vector3(x, 0, -1.0 + step), uw, 9.0, 6.4, wall, 3.0, 0.0, 3.1)
		kit.gable(Vector3(x, 6.4, -1.0 + step), uw, 9.0, 2.6, roof.darkened((i % 2) * 0.1), wall, 0.25)
		if fine:
			var front := Vector3(x - uw * 0.22, 0, 3.55 + step)
			_door(kit, front, DOORS[(i * 2) % DOORS.size()], 1.0)
			kit.box(front + Vector3(0, 0.1, 0.6), Vector3(1.8, 0.2, 1.1), PATH)
			kit.box(front + Vector3(0, 2.6, 0.5), Vector3(1.9, 0.12, 1.0), roof)
			kit.flat(Vector3(front.x, 0.03, (front.z + 1 + d * 0.5) * 0.5), 1.1, d * 0.5 - front.z - 1.0, PATH)
			kit.box(Vector3(x + uw * 0.5, 0.4, d * 0.5 - 2.3), Vector3(0.4, 0.8, 4.2), HEDGE)
			kit.box(Vector3(x + uw * 0.3, 8.2, -2.2), Vector3(0.7, 2.0, 0.7), Kit.BRICK)
			# A bay window over its own sill, in front of the painted one.
			var bay := Vector3(x + uw * 0.25, 0, 3.75 + step)
			kit.box(bay + U * 0.35, Vector3(2.5, 0.7, 0.6), wall.darkened(0.12))
			kit.box(bay + U * 1.6, Vector3(2.4, 1.8, 0.56), Color("46545f"), 1.0)
			kit.box(bay + U * 2.57, Vector3(2.7, 0.16, 0.8), roof)


static func make_corner_shop(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, PATH)
	var wall := kit.pick(WALLS)
	kit.block(Vector3(0, 0, -1.4), w - 3.0, d - 4.6, 3.8, wall, 4.0)
	kit.block(Vector3(0, 3.8, -1.4), w - 3.0, d - 4.6, 3.2, wall, 3.0)
	kit.hip(Vector3(0, 7.0, -1.4), w - 3.0, d - 4.6, 2.0, kit.pick(ROOFS))
	if chunk.detailed:
		var z := (d - 4.6) * 0.5 - 1.4
		kit.sign_board(Vector3(0, 4.3, z + 0.25), F, 7.6, 1.1, kit.word(["BAKERY", "GROCER", "CAFE", "FLORIST", "BIKES"]), Kit.GOLD)
		for k in 6:
			var x := -5.5 + k * 2.0
			kit.quad(Vector3(x, 2.9, z + 1.9), Vector3(x, 3.6, z), Vector3(x + 2.0, 3.6, z), Vector3(x + 2.0, 2.9, z + 1.9), Color("f1ece0") if k % 2 else Color("d9604f"))
		for s: float in [-1.0, 1.0]:
			kit.drum(Vector3(s * 5.0, 0.0, z + 2.8), 0.5, 0.6, Color("9a6a4c"), 0.0, 0.65, 8)
			B.plant(kit, chunk, "bush", Vector3(s * 5.0, 0.5, z + 2.8), 0.55)


static func make_bungalow(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var wall := kit.pick([Color("f1eee4"), Color("cfe6e4"), Color("f3d2b8"), Color("f0e2a8"), Color("e9b5a8"), Color("bcd8e6")])
	var accent := kit.pick([Color("2f8f9b"), Color("e0785a"), Color("3a6ea5"), Color("d9a441")])
	B.slab(kit, w, d, Color("cdb98a"))
	var bw := w - 5.0
	var home := Vector3(0, 0.6, -1.5)
	kit.box(home - U * 0.3, Vector3(bw + 0.6, 0.6, 9.6), Color("a89a84"))
	kit.block(home, bw, 9.0, 3.3, wall, 3.0)
	if kit.rng.randf() < 0.5:
		kit.block(home + Vector3(-bw * 0.2, 3.3, -1.0), bw * 0.56, 6.4, 3.0, wall.lightened(0.1), 3.0)
		kit.box(home + Vector3(-bw * 0.2, 6.4, -1.0), Vector3(bw * 0.56 + 0.8, 0.25, 7.2), accent)
		kit.box(home + Vector3(0, 3.38, 0), Vector3(bw + 0.8, 0.22, 9.8), accent)
	else:
		kit.hip(home + U * 3.3, bw, 9.0, 2.2, accent)
	B.plant(kit, chunk, "palm", Vector3(w * 0.4, 0, d * 0.36), kit.rng.randf_range(0.7, 1.0))
	if not fine:
		return
	var front := home + F * 4.5
	_door(kit, front + F * 0.05, accent)
	kit.box(front + Vector3(0, -0.1, 1.4), Vector3(bw, 0.2, 2.8), Color("c9a97d"))
	kit.box(front + Vector3(0, 2.95, 1.4), Vector3(bw + 0.3, 0.14, 3.0), Kit.WHITE)
	for k in 4:
		kit.box(front + Vector3((k - 1.5) * bw / 3.1, 1.4, 2.6), Vector3(0.14, 2.9, 0.14), Kit.WHITE)
	kit.flat(Vector3(0, 0.03, d * 0.5 - 1.9), 1.6, 3.8, Color("ded2b8"))
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 0.3), 0.45, 0), Vector3(0.12, 0.9, d - 1), Kit.WHITE)
	# Two boards against the wall.
	for k in 2:
		var x := bw * 0.36 + k * 0.6
		kit.beam(front + Vector3(x, 0.0, 0.7), front + Vector3(x, 2.2, 0.2), 0.42, [Kit.CORAL, Color("f2d15c"), Color("4bb5b0")][kit.rng.randi_range(0, 2)])
	B.plant(kit, chunk, "bush", Vector3(-w * 0.38, 0, d * 0.38), 0.8)
