extends RefCounted
## Houses and monuments of Badinan Coast: flat-roofed homes, the castle and the lanes
## on the rock, the water mill and the villages in the hills.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const Stone = preload("res://world/stone.gd")
const Signs = preload("res://world/signs.gd")
const Bazaar = preload("res://world/bazaar.gd")
const U := Vector3.UP
const F := Vector3.BACK
const R := Vector3.RIGHT


static func _door(kit: Kit, x: float, z: float, tint: Color, w := 1.3, h := 2.3) -> void:
	kit.quad(Vector3(x - w * 0.5 - 0.2, 0, z + 0.03), Vector3(x - w * 0.5 - 0.2, h + 0.25, z + 0.03), Vector3(x + w * 0.5 + 0.2, h + 0.25, z + 0.03), Vector3(x + w * 0.5 + 0.2, 0, z + 0.03), Stone.TRIM, Stone.PLAIN)
	kit.quad(Vector3(x - w * 0.5, 0, z + 0.06), Vector3(x - w * 0.5, h, z + 0.06), Vector3(x + w * 0.5, h, z + 0.06), Vector3(x + w * 0.5, 0, z + 0.06), tint, Stone.PLAIN)


## A home round a small yard: an upper floor at the back, a wing, a wall with a
## painted gate, and a flat roof to sleep on in summer.
static func _home(kit: Kit, w: float, d: float, chunk, wide: bool) -> void:
	var wall := kit.pick(Stone.PLASTER)
	var base := kit.pick(Stone.LIME)
	var paint := kit.pick(Stone.DOORS)
	var flip := 1.0 if kit.rng.randf() < 0.5 else -1.0
	Stone.base(kit, w, d, Color("b9a884"))
	var bd := d * 0.44
	var back := Vector3(0, 0, -d * 0.5 + bd * 0.5 + 0.3)
	Stone.walls(kit, back, w - 0.8, bd, 3.5, base, Stone.PLAIN if chunk.detailed else 3.0)
	var upper := w * (0.62 if wide else 0.74)
	var ux := flip * (w - 0.8 - upper) * 0.5
	Stone.walls(kit, back + Vector3(ux, 3.5, 0), upper, bd, 3.3, wall, 3.0, 3.3)
	var wing := w * 0.34
	var wd := d * 0.36
	Stone.walls(kit, Vector3(-flip * (w * 0.5 - wing * 0.5 - 0.4), 0, -d * 0.5 + bd + wd * 0.5 + 0.2), wing, wd, 3.4, wall.darkened(0.04), 3.0, 3.4)
	B.plant(kit, chunk, "tree", Vector3(flip * w * 0.24, 0, d * 0.22), kit.rng.randf_range(0.5, 0.7))
	if not chunk.detailed:
		return
	var z := back.z + bd * 0.5
	# Arches under the upper floor.
	Stone.arcade(kit, Vector3(ux - upper * 0.5, 0, z + 1.6), Vector3(ux + upper * 0.5, 0, z + 1.6), 3.5, 3.4, wall.lightened(0.05), 0.35, 4)
	kit.box(Vector3(ux, 3.6, z + 0.85), Vector3(upper + 0.1, 0.24, 1.9), wall.lightened(0.1), Stone.PLAIN)
	kit.box(Vector3(ux, 4.15, z + 1.7), Vector3(upper, 0.9, 0.16), paint.lightened(0.15), Stone.PLAIN)
	Stone.parapet(kit, back + Vector3(ux, 6.8, 0), upper + 0.2, bd + 0.2, 0.7, wall.darkened(0.08))
	kit.box(Vector3(-flip * (w * 0.5 - wing * 0.5 - 0.4), 3.55, -d * 0.5 + bd + wd * 0.5 + 0.2), Vector3(wing + 0.3, 0.3, wd + 0.3), wall.darkened(0.15), Stone.PLAIN)
	# The yard wall and its gate.
	var gate := flip * w * 0.12
	for s: float in [-1.0, 1.0]:
		var end := s * (w * 0.5 - 0.15)
		var start := gate + s * 1.5
		kit.box(Vector3((end + start) * 0.5, 0.95, d * 0.5 - 0.25), Vector3(absf(end - start), 1.9, 0.3), base, Stone.PLAIN)
		kit.box(Vector3(s * (w * 0.5 - 0.15), 0.95, d * 0.2), Vector3(0.3, 1.9, d * 0.56), base.darkened(0.06), Stone.PLAIN)
		kit.box(Vector3(gate + s * 1.5, 1.35, d * 0.5 - 0.25), Vector3(0.5, 2.7, 0.5), base.lightened(0.08), Stone.PLAIN)
	kit.box(Vector3(gate, 2.75, d * 0.5 - 0.25), Vector3(3.6, 0.3, 0.6), base.lightened(0.08), Stone.PLAIN)
	kit.quad(Vector3(gate - 1.25, 0, d * 0.5 - 0.3), Vector3(gate - 1.25, 2.6, d * 0.5 - 0.3), Vector3(gate + 1.25, 2.6, d * 0.5 - 0.3), Vector3(gate + 1.25, 0, d * 0.5 - 0.3), paint, Stone.PLAIN)
	Stone.roof_life(kit, back + Vector3(ux, 6.8, 0), upper, bd)
	B.plant(kit, chunk, "bush", Vector3(-flip * w * 0.3, 0, d * 0.36), 0.6)


static func make_stone_house(kit: Kit, w: float, d: float, chunk) -> void:
	_home(kit, w, d, chunk, false)


static func make_stone_house_wide(kit: Kit, w: float, d: float, chunk) -> void:
	_home(kit, w, d, chunk, true)


## Tall narrow houses of the old town, wall to wall, with wooden bays over the lane.
static func make_lane_house(kit: Kit, w: float, d: float, chunk) -> void:
	var stone := kit.pick(Stone.LIME)
	var paint := kit.pick(Stone.DOORS)
	var h := kit.rng.randf_range(6.4, 9.6)
	Stone.base(kit, w, d, Color("a8976f"))
	var low := h * kit.rng.randf_range(0.5, 0.62)
	var s := 1.0 if kit.rng.randf() < 0.5 else -1.0
	var main := w * 0.62
	var x := s * (w - main) * 0.5
	Stone.walls(kit, Vector3(x, 0, -0.5), main, d - 1.2, h, stone, 3.0, 3.2)
	Stone.walls(kit, Vector3(-s * main * 0.5, 0, -1.4), w - main, d - 3.0, low, stone.darkened(0.06), 3.0, 3.2)
	if not chunk.detailed:
		return
	var z := (d - 1.2) * 0.5 - 0.5
	Stone.parapet(kit, Vector3(x, h, -0.5), main + 0.15, d - 1.05, 0.6, stone.lightened(0.06))
	Stone.parapet(kit, Vector3(-s * main * 0.5, low, -1.4), w - main, d - 2.9, 0.6, stone)
	# The bay, on brackets.
	kit.box(Vector3(x, h * 0.66, z + 0.55), Vector3(main * 0.5, 2.3, 1.1), Color("7a5334"), Stone.PLAIN, true)
	kit.box(Vector3(x, h * 0.66 + 0.1, z + 1.12), Vector3(main * 0.44, 1.2, 0.04), Kit.GLOW.darkened(0.25), -0.7)
	for k in 4:
		kit.box(Vector3(x + (k - 1.5) * main * 0.14, h * 0.66 + 0.1, z + 1.16), Vector3(0.1, 1.3, 0.04), Color("5b3d26"))
	_door(kit, x - s * main * 0.2, z, paint)
	_door(kit, -s * main * 0.5, (d - 3.0) * 0.5 - 1.4, paint.darkened(0.15), 1.1, 2.1)
	for k in int(main / 1.1): # the ends of the roof beams
		kit.box(Vector3(x - main * 0.5 + 0.6 + k * 1.1, h - 0.25, z + 0.16), Vector3(0.2, 0.2, 0.34), Color("6a4b30"))
	B.plant(kit, chunk, "bush", Vector3(-s * w * 0.3, 0.1, d * 0.42), 0.5)
	if kit.rng.randf() < 0.3:
		Stone.bench(kit, Vector3(x + s * main * 0.22, 0, z + 0.6))


## A farmstead in the hills: low stone rooms, a pen and stacked hay.
static func make_hill_farm(kit: Kit, w: float, d: float, chunk) -> void:
	var stone := kit.pick(Stone.LIME)
	Stone.base(kit, w, d, Color("a89a72"))
	Stone.walls(kit, Vector3(-w * 0.14, 0, -d * 0.2), w * 0.62, d * 0.4, 3.4, stone, 3.0, 3.4)
	Stone.walls(kit, Vector3(w * 0.3, 0, -d * 0.06), w * 0.26, d * 0.5, 2.9, stone.darkened(0.08), Stone.PLAIN)
	B.plant(kit, chunk, "tree", Vector3(-w * 0.32, 0, d * 0.28), 0.8)
	if not chunk.detailed:
		return
	kit.box(Vector3(-w * 0.14, 3.55, -d * 0.2), Vector3(w * 0.64, 0.35, d * 0.44), Color("9b8560"), Stone.PLAIN)
	kit.box(Vector3(w * 0.3, 3.0, -d * 0.06), Vector3(w * 0.28, 0.3, d * 0.53), Color("9b8560"), Stone.PLAIN)
	_door(kit, -w * 0.2, 0.0, kit.pick(Stone.DOORS))
	for k in 4:
		kit.drum(Vector3(w * 0.3 + (k % 2) * 1.5 - 0.7, 3.15 + (k / 2) * 1.0, -d * 0.06), 0.9, 1.0, Color("c9a659"), Stone.PLAIN, -1.0, 7)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 0.3), 0.55, d * 0.22), Vector3(0.5, 1.1, d * 0.52), stone.darkened(0.1), Stone.PLAIN)
		kit.box(Vector3(s * w * 0.3, 0.55, d * 0.5 - 0.3), Vector3(w * 0.36, 1.1, 0.5), stone.darkened(0.1), Stone.PLAIN)
	for k in 3: # beehives
		kit.box(Vector3(w * 0.1 + k * 1.3, 0.5, d * 0.32), Vector3(0.7, 1.0, 0.7), [Color("7fb0c4"), Color("e5e0cf"), Color("d8b455")][k])
	Stone.roof_life(kit, Vector3(-w * 0.14, 3.7, -d * 0.2), w * 0.5, d * 0.3)


## Dry stone terraces with vines and pomegranates.
static func make_terraces(kit: Kit, w: float, d: float, chunk) -> void:
	var stone := kit.pick(Stone.LIME).darkened(0.08)
	for row in 3:
		var z := (row - 1) * d * 0.33
		if chunk.detailed:
			for k in 4:
				var a := B.settle(kit, chunk, Vector3((k * 0.25 - 0.5) * w, 0, z))
				var b := B.settle(kit, chunk, Vector3((k * 0.25 - 0.25) * w, 0, z))
				kit.quad(a - U * 0.6 + F * 0.3, a + U * 0.8 + F * 0.3, b + U * 0.8 + F * 0.3, b - U * 0.6 + F * 0.3, stone, Stone.PLAIN)
				kit.quad(b - U * 0.6 - F * 0.3, b + U * 0.8 - F * 0.3, a + U * 0.8 - F * 0.3, a - U * 0.6 - F * 0.3, stone, Stone.PLAIN)
				kit.quad(a + U * 0.8 + F * 0.3, a + U * 0.8 - F * 0.3, b + U * 0.8 - F * 0.3, b + U * 0.8 + F * 0.3, stone.lightened(0.1), Stone.PLAIN)
		for k in 5:
			B.plant(kit, chunk, "tree" if (k + row) % 3 == 0 else "bush", B.settle(kit, chunk, Vector3((k - 2) * w * 0.19, 0, z - d * 0.14)), kit.rng.randf_range(0.45, 0.75))


## Oaks, scrub and limestone on an open hillside.
static func make_thicket(kit: Kit, w: float, d: float, chunk) -> void:
	for k in 9:
		var at := Vector3(kit.rng.randf_range(-0.5, 0.5) * w, 0, kit.rng.randf_range(-0.5, 0.5) * d)
		var kind: String = ["tree", "bush", "rock", "tree", "bush", "sage", "tree", "bush", "rock"][k]
		var size := kit.rng.randf_range(0.6, 1.1) * (1.5 if kind == "rock" else 1.0)
		B.plant(kit, chunk, kind, B.settle(kit, chunk, at) - U * 0.15, size)


static func _tower(kit: Kit, at: Vector3, r: float, h: float, stone: Color, fine: bool) -> void:
	kit.drum(at - U * 6.0, r * 1.14, h + 6.0, stone, Stone.PLAIN, r, 12 if fine else 7, false)
	kit.drum(at + U * h, r * 1.1, 1.0, stone.lightened(0.06), Stone.PLAIN, -1.0, 12 if fine else 7)
	if not fine:
		return
	for k in 8:
		var a := TAU * k / 8.0
		kit.box(at + Vector3(cos(a) * r * 0.98, h + 1.5, sin(a) * r * 0.98), Vector3(1.2, 1.1, 1.2), stone.lightened(0.1), Stone.PLAIN)
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		var out := Vector3(cos(a), 0, sin(a)) * (r * 1.05)
		kit.box(at + out + U * h * 0.6, Vector3(0.5, 1.8, 0.5), Stone.SHADE, Stone.PLAIN)


## The castle on the end of the rock. Local +Z looks into the old town.
static func make_castle(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var stone := Color("c3ad80")
	Stone.base(kit, w, d, Color("b09f78"))
	var x := w * 0.5 - 4.6
	var z := d * 0.5 - 4.6
	var high := 9.0
	for s: float in [-1.0, 1.0]:
		_tower(kit, Vector3(s * x, 0, z), 4.0, 13.0, stone, fine)
		_tower(kit, Vector3(s * x, 0, -z), 4.4, 15.0 if s > 0.0 else 9.5, stone.darkened(0.04), fine)
		kit.box(Vector3(s * x, high * 0.5 - 2.0, 0), Vector3(2.4, high + 4.0, z * 2.0), stone.darkened(0.05), Stone.PLAIN)
		kit.box(Vector3(s * (x + 6.5) * 0.5, high * 0.5, z), Vector3(x - 6.5, high, 2.4), stone, Stone.PLAIN)
		kit.box(Vector3(s * 5.4, 6.5, z + 0.8), Vector3(3.6, 13.0, 5.0), stone.lightened(0.05), Stone.PLAIN)
	kit.box(Vector3(0, high * 0.5 - 2.0, -z), Vector3(x * 2.0, high + 4.0, 2.4), stone.darkened(0.08), Stone.PLAIN)
	# The keep and the hall beside it.
	Stone.walls(kit, Vector3(-w * 0.2, 0, -3.0), 13.0, 13.0, 19.0, stone.lightened(0.04), 3.0, 6.3, 6.0)
	Stone.walls(kit, Vector3(w * 0.14, 0, -4.5), 22.0, 10.0, 8.0, stone.darkened(0.02), 3.0, 4.0, 3.6)
	kit.box(Vector3(0, 11.0, z + 0.6), Vector3(7.4, 4.0, 4.6), stone.lightened(0.05), Stone.PLAIN)
	if not fine:
		return
	Stone.arch(kit, Vector3(-3.6, 0, z + 3.0), Vector3(3.6, 0, z + 3.0), 9.1, 5.0, 3.6, 3.0, stone.lightened(0.1), 1.6, 8)
	kit.quad(Vector3(-2.6, 0, z + 1.2), Vector3(-2.6, 7.0, z + 1.2), Vector3(2.6, 7.0, z + 1.2), Vector3(2.6, 0, z + 1.2), Color("5d4128"), Stone.PLAIN)
	Signs.board(kit, chunk, Vector3(0, 10.9, z + 3.2), "castle", 9.6, 1.7, Signs.GOLD, Color("3b2c1d"))
	Stone.battlement(kit, Vector3(-x, high, z + 1.0), Vector3(-7.4, high, z + 1.0), 0.5, stone.lightened(0.08))
	Stone.battlement(kit, Vector3(7.4, high, z + 1.0), Vector3(x, high, z + 1.0), 0.5, stone.lightened(0.08))
	Stone.battlement(kit, Vector3(-x, high, -z - 1.0), Vector3(x, high, -z - 1.0), 0.5, stone.lightened(0.08))
	for s: float in [-1.0, 1.0]:
		Stone.battlement(kit, Vector3(s * (x + 1.0), high, -z), Vector3(s * (x + 1.0), high, z), 0.5, stone.lightened(0.08))
		Stone.battlement(kit, Vector3(-w * 0.2 + s * 6.3, 19.0, -9.2), Vector3(-w * 0.2 + s * 6.3, 19.0, 3.2), 0.5, stone.lightened(0.1), 2.2)
		Stone.battlement(kit, Vector3(-w * 0.2 - 6.0, 19.0, -3.0 + s * 6.3), Vector3(-w * 0.2 + 6.0, 19.0, -3.0 + s * 6.3), 0.5, stone.lightened(0.1), 2.2)
		kit.box(Vector3(s * 5.4, 2.6, z + 3.5), Vector3(0.3, 0.9, 0.3), Kit.GLOW, -2.4)
		B.plant(kit, chunk, "tree", Vector3(w * 0.14 + s * 7.0, 0, 5.5), 0.7)
	Stone.arcade(kit, Vector3(w * 0.14 - 11.0, 0, 1.6), Vector3(w * 0.14 + 11.0, 0, 1.6), 4.6, 3.8, stone.lightened(0.12), 0.5)
	kit.box(Vector3(w * 0.14, 4.7, 1.0), Vector3(22.2, 0.25, 2.2), stone.lightened(0.05), Stone.PLAIN)


## One of the two gate towers over the way into the old town. The arch spans the
## road, far above any roof; "arch" is drawn by the tower whose seed says so.
static func _gate(kit: Kit, w: float, d: float, chunk, span: float) -> void:
	var fine: bool = chunk.detailed
	var stone := Color("bfa97c")
	kit.box(Vector3(0, 6.0, 0), Vector3(w, 20.0, d), stone, Stone.PLAIN)
	if fine:
		Stone.parapet(kit, U * 16.0, w + 0.5, d + 0.5, 1.0, stone.lightened(0.08), 0.5)
		kit.box(Vector3(0, 4.2, d * 0.5 + 0.1), Vector3(0.35, 1.0, 0.3), Kit.GLOW, -2.4)
	if span <= 0.0:
		return
	# Across the road: local +Z faces it.
	var z := d * 0.5
	var along := span
	for s: float in [-1.0, 1.0]:
		var x := s * w * 0.32
		var n := 10 if fine else 5
		for k in n:
			var t0 := -1.0 + 2.0 * k / n
			var t1 := -1.0 + 2.0 * (k + 1) / n
			var a := Vector3(x, 6.2 + 5.0 * Stone.curve(t0), z + along * (t0 + 1.0) * 0.5)
			var b := Vector3(x, 6.2 + 5.0 * Stone.curve(t1), z + along * (t1 + 1.0) * 0.5)
			var high := Vector3(0, 14.0, 0)
			# Each face looks away from the other, and the vault closes the gap.
			if s > 0.0: kit.quad(b, Vector3(b.x, high.y, b.z), Vector3(a.x, high.y, a.z), a, stone.lightened(0.05), Stone.PLAIN)
			else: kit.quad(a, Vector3(a.x, high.y, a.z), Vector3(b.x, high.y, b.z), b, stone.lightened(0.05), Stone.PLAIN)
			if s > 0.0:
				var a2 := Vector3(-x, a.y, a.z)
				var b2 := Vector3(-x, b.y, b.z)
				kit.quad(a2, a, b, b2, stone.darkened(0.3), Stone.PLAIN)
				kit.quad(Vector3(-x, high.y, a.z), Vector3(-x, high.y, b.z), Vector3(x, high.y, b.z), Vector3(x, high.y, a.z), stone.lightened(0.1), Stone.PLAIN)
		if not fine: continue
		Stone.battlement(kit, Vector3(x, 14.0, z), Vector3(x, 14.0, z + along), 0.5, stone.lightened(0.1), 2.2)
		var stand := kit.at
		kit.at = stand * Transform3D(Basis(U, s * PI * 0.5), Vector3(x + s * 0.15, 12.6, z + along * 0.5))
		Signs.board(kit, chunk, Vector3.ZERO, "gate" if s > 0.0 else "old_town", 9.0, 1.6, Signs.GOLD, Color("3b2c1d"))
		kit.at = stand


static func make_gate_tower(kit: Kit, w: float, d: float, chunk) -> void:
	_gate(kit, w, d, chunk, 0.0)


static func make_gate_arch(kit: Kit, w: float, d: float, chunk) -> void:
	_gate(kit, w, d, chunk, 18.5)


static func make_old_mosque(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var stone := Color("d3c298")
	var tile := Color("5f8f7a")
	Stone.base(kit, w, d, Color("b8a985"))
	var mid := Vector3(-2.5, 0, -d * 0.14)
	Stone.walls(kit, mid, w - 8.0, d * 0.56, 6.6, stone, 3.0, 6.6, 4.4)
	kit.drum(mid + U * 6.6, 5.6, 1.8, stone.lightened(0.05), Stone.PLAIN, -1.0, 12 if fine else 7, false)
	Stone.dome(kit, mid + U * 8.4, 5.5, 5.0, Color("b9a578"), 12 if fine else 7, 5 if fine else 3, 0.2)
	Bazaar.minaret(kit, Vector3(w * 0.5 - 3.4, 0, d * 0.16), 27.0, stone, tile, fine)
	B.plant(kit, chunk, "tree", Vector3(-w * 0.26, 0, d * 0.34), 0.8)
	if not fine:
		return
	var z := mid.z + d * 0.28
	Stone.parapet(kit, mid + U * 6.6, w - 7.8, d * 0.56 + 0.2, 0.7, stone.lightened(0.06))
	Stone.arcade(kit, Vector3(mid.x - (w - 8.0) * 0.5, 0, z + 3.0), Vector3(mid.x + (w - 8.0) * 0.5, 0, z + 3.0), 4.8, 4.4, stone.lightened(0.1), 0.5)
	kit.box(Vector3(mid.x, 4.9, z + 1.7), Vector3(w - 7.8, 0.3, 3.4), stone.darkened(0.05), Stone.PLAIN, true)
	Stone.crescent(kit, mid + U * 13.2, 0.5)
	kit.box(Vector3(mid.x, 3.6, z + 1.6), Vector3(0.4, 0.4, 0.4), Kit.GLOW, -2.0)
	kit.drum(Vector3(3.0, 0, d * 0.36), 1.7, 0.7, Color("d8c8a4"), Stone.PLAIN, -1.0, 8)
	kit.drum(Vector3(3.0, 0.7, d * 0.36), 1.4, 0.03, Color("4fb0c8"), 0.0, -1.0, 8)


## The mill by the stone bridge. Its wheel turns in the river at local -Z... drawn still.
static func make_mill(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var stone := Color("bda983")
	Stone.base(kit, w, d, Color("a39672"))
	Stone.walls(kit, Vector3(-1.0, 0, 0), w * 0.66, d * 0.72, 7.2, stone, 3.0, 3.6)
	kit.gable(Vector3(-1.0, 7.2, 0), w * 0.66, d * 0.72, 3.0, Color("9a5a40"), stone, 0.7)
	B.plant(kit, chunk, "tree", Vector3(w * 0.38, 0, d * 0.3), 1.0)
	if not fine:
		return
	_door(kit, -1.0, d * 0.36, Color("7a4a2c"), 1.8, 2.6)
	Signs.board(kit, chunk, Vector3(-1.0, 4.3, d * 0.36 + 0.2), "mill", 5.4, 1.2, Signs.GOLD, Color("3b2c1d"))
	# The wheel and its trough on the side.
	var hub := Vector3(-w * 0.33 - 2.3, 2.6, 0)
	for k in 12:
		var a := TAU * k / 12.0
		var b := TAU * (k + 1) / 12.0
		var p := Vector3(0, sin(a), cos(a)) * 3.2
		var q := Vector3(0, sin(b), cos(b)) * 3.2
		for s: float in [-0.7, 0.7]:
			kit.beam(hub + p + R * s, hub + q + R * s, 0.24, Kit.WOOD)
		if k % 2 == 0:
			kit.beam(hub, hub + p, 0.18, Kit.WOOD.darkened(0.2))
		kit.box(hub + p, Vector3(1.5, 0.1, 0.6), Kit.WOOD.darkened(0.1))
	kit.beam(hub - R * 1.2, hub + R * 1.6, 0.35, Kit.DARK)
	kit.box(Vector3(hub.x, 6.2, -d * 0.25), Vector3(1.4, 0.4, d * 0.5), Color("8d7a58"))
	for k in 2:
		Stone.bench(kit, Vector3(w * 0.3, 0, -d * 0.3 + k * 3.4), -PI * 0.5)
	for k in 3:
		kit.drum(Vector3(2.6 + k * 0.9, 0, d * 0.42), 0.4, 0.8, Color("d9c9a2"), Stone.PLAIN, 0.3, 7)
