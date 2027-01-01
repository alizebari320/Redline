extends RefCounted
## Nizarke and Malta: taller shops with flats above them, glazed galleries, corner
## blocks and garden houses. Fronts have depth - piers, bays, balconies, canopies -
## because they stand close to the road; the far version keeps the same outline.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const Stone = preload("res://world/stone.gd")
const Signs = preload("res://world/signs.gd")
const Bazaar = preload("res://world/bazaar.gd")
const Oldtown = preload("res://world/oldtown.gd")
const Shorefront = preload("res://world/shorefront.gd")
const U := Vector3.UP
const F := Vector3.BACK
const R := Vector3.RIGHT
const GLASS := Color("35424d")
const FRAME := Color("2a2f36")


## Shop windows between stone piers under one canopy, a board over each shop.
static func _shops(kit: Kit, chunk, w: float, front: float, high: float, count: int, stone: Color) -> void:
	var span := w / count
	for k in count + 1:
		kit.box(Vector3((k - count * 0.5) * span, high * 0.5, front + 0.12), Vector3(0.7, high, 0.5), stone, Stone.PLAIN)
	kit.box(Vector3(0, high + 0.05, front + 0.75), Vector3(w + 0.3, 0.24, 1.7), FRAME, Stone.PLAIN, true)
	var first := kit.rng.randi_range(0, Bazaar.SHOPS.size() - 1)
	for k in count:
		var x := (k - (count - 1) * 0.5) * span
		var key: String = Bazaar.SHOPS[(first + k * 11) % Bazaar.SHOPS.size()]
		Bazaar._board(kit, chunk, Vector3(x, high + 0.85, front + 1.45), key, span - 1.2, 1.25)
		if kit.rng.randf() < 0.45:
			Stone.awning(kit, x, front + 0.3, span - 1.6, high - 0.35, 1.9, kit.pick(Stone.CLOTH))
		if key in Bazaar.SPREAD:
			Stone.crates(kit, Vector3(x, 0, front + 1.0), 3)


## A balcony: slab, glass rail and the door behind it.
static func _balcony(kit: Kit, x: float, y: float, z: float, w: float, rail: Color) -> void:
	kit.box(Vector3(x, y, z + 0.6), Vector3(w, 0.18, 1.2), Stone.TRIM, Stone.PLAIN, true)
	kit.quad(Vector3(x - w * 0.5, y + 0.09, z + 1.16), Vector3(x - w * 0.5, y + 1.05, z + 1.16), Vector3(x + w * 0.5, y + 1.05, z + 1.16), Vector3(x + w * 0.5, y + 0.09, z + 1.16), rail, Stone.PLAIN)


## Two or three shops with three to five floors of flats above.
static func make_shop_tower(kit: Kit, w: float, d: float, chunk) -> void:
	var wall := kit.pick(Stone.PLASTER)
	var stone := kit.pick(Stone.LIME)
	var floors := kit.rng.randi_range(3, 5)
	var style := kit.rng.randi_range(0, 2)
	var rail := kit.pick([Color("6f8f9b"), Color("3b4148"), Color("8a6a46")])
	var high := 4.3
	var bd := d - 3.4
	var mid := -d * 0.5 + bd * 0.5 + 0.2
	var front := mid + bd * 0.5
	var h := floors * 3.2
	B.slab(kit, w, d, Stone.PAVING)
	Stone.walls(kit, Vector3(0, 0, mid), w - 0.3, bd, high, GLASS, 4.0)
	Stone.walls(kit, Vector3(0, high, mid), w - 0.3, bd, h, wall, 3.0, 3.2)
	var roof := Vector3(0, high + h, mid)
	# What juts out of the front is part of the outline, so it shows from afar as well.
	if style == 0:
		for s: float in [-1.0, 1.0]:
			kit.box(Vector3(s * w * 0.27, high + h * 0.5 + 0.2, front + 0.45), Vector3(w * 0.24, h - 0.4, 0.9), wall.lightened(0.09), 3.0 if not chunk.detailed else Stone.PLAIN)
	elif style == 1:
		kit.box(Vector3(0, high + h * 0.5 + 0.5, front + 0.2), Vector3(w * 0.2, h + 1.0, 0.5), Color("5d7a86"), 1.0)
	if not chunk.detailed:
		return
	_shops(kit, chunk, w - 0.3, front, high, 3 if kit.rng.randf() < 0.6 else 2, stone)
	for k in floors:
		var y := high + k * 3.2
		if style == 0:
			for s: float in [-1.0, 1.0]:
				# The window of the bay.
				kit.box(Vector3(s * w * 0.27, y + 1.8, front + 0.92), Vector3(w * 0.17, 1.5, 0.05), GLASS.lightened(0.1), 1.0)
		elif style == 1:
			for s: float in [-1.0, 1.0]:
				_balcony(kit, s * w * 0.3, y + 0.1, front, w * 0.28, rail)
		else:
			kit.box(Vector3(0, y + 0.05, front + 0.1), Vector3(w - 0.1, 0.3, 0.5), wall.darkened(0.12), Stone.PLAIN)
			_balcony(kit, (w * 0.25) * (1.0 if k % 2 else -1.0), y + 0.1, front, w * 0.34, rail)
	Stone.parapet(kit, roof, w - 0.1, bd + 0.3, 0.9, wall.darkened(0.1))
	kit.box(roof + Vector3(0, 0.1, bd * 0.5 + 0.35), Vector3(w, 0.3, 0.7), stone.lightened(0.12), Stone.PLAIN)
	Stone.roof_life(kit, roof, w, bd)


## Two wings of shops and a tall glazed passage between them.
static func make_gallery(kit: Kit, w: float, d: float, chunk) -> void:
	var stone := kit.pick(Stone.LIME).lightened(0.08)
	var key: String = ["bazaar", "gold", "clothes", "carpet"][kit.rng.randi_range(0, 3)]
	var hall := w * 0.28
	var wing := (w - hall) * 0.5 - 0.2
	var bd := d - 3.6
	var mid := -d * 0.5 + bd * 0.5 + 0.2
	var front := mid + bd * 0.5
	B.slab(kit, w, d, Stone.PAVING)
	for s: float in [-1.0, 1.0]:
		var x := s * (hall + wing) * 0.5
		Stone.walls(kit, Vector3(x, 0, mid), wing, bd, 4.3, GLASS, 4.0)
		Stone.walls(kit, Vector3(x, 4.3, mid), wing, bd, 6.6, stone, 3.0, 3.3)
	# The passage: a glass front under a pitched glass roof.
	kit.quad(Vector3(-hall * 0.5, 4.6, front - 0.5), Vector3(-hall * 0.5, 12.2, front - 0.5), Vector3(hall * 0.5, 12.2, front - 0.5), Vector3(hall * 0.5, 4.6, front - 0.5), Color("5f8796"), 1.0, Vector2(3, 3), 11.0)
	kit.quad(Vector3(-hall * 0.5, 0, front - 4.0), Vector3(-hall * 0.5, 4.6, front - 4.0), Vector3(hall * 0.5, 4.6, front - 4.0), Vector3(hall * 0.5, 0, front - 4.0), GLASS, 4.0, Vector2(3, 1), 5.0)
	var here := kit.at
	kit.at = here * Transform3D(Basis(U, PI * 0.5), Vector3(0, 12.2, mid))
	kit.gable(Vector3.ZERO, bd, hall, 2.4, Color("7fa3ad"), Color("7fa3ad"), 0.1)
	kit.at = here
	if not chunk.detailed:
		return
	kit.quad(Vector3(-hall * 0.5, 4.6, front - 4.0), Vector3(-hall * 0.5, 4.6, front - 0.5), Vector3(hall * 0.5, 4.6, front - 0.5), Vector3(hall * 0.5, 4.6, front - 4.0), Color("f2e6c8"), Stone.PLAIN)
	for s: float in [-1.0, 1.0]:
		var x := s * (hall + wing) * 0.5
		var stand := kit.at
		kit.at = stand * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0))
		_shops(kit, chunk, wing - 0.1, front, 4.3, 2, stone)
		Stone.parapet(kit, Vector3(0, 10.9, mid), wing + 0.1, bd + 0.3, 0.9, stone.darkened(0.08))
		kit.at = stand
		kit.box(Vector3(s * hall * 0.5, 6.1, front - 0.2), Vector3(0.9, 12.2, 0.9), stone.lightened(0.1), Stone.PLAIN)
		B.plant(kit, chunk, "bush", Vector3(s * hall * 0.36, 0.1, d * 0.5 - 1.0), 0.7)
	for k in 3:
		kit.box(Vector3(0, 4.3, front - 1.0 - k * 1.1), Vector3(0.3, 0.25, 0.3), Kit.GLOW, -1.8)
	Signs.board(kit, chunk, Vector3(0, 5.5, front + 0.05), key, hall - 1.2, 1.6, Signs.GOLD, Color("20252e"))


## A narrow block of flats with its stair tower and a balcony on every floor.
static func make_corner_flats(kit: Kit, w: float, d: float, chunk) -> void:
	var wall := kit.pick([Color("d9cdb4"), Color("cfa98a"), Color("e5ddcb"), Color("b9b09c"), Color("d6b48d")])
	var accent := kit.pick([Color("a5573c"), Color("2f6d78"), Color("6a7350"), Color("8a6a46")])
	var floors := kit.rng.randi_range(3, 6)
	var side := 1.0 if kit.rng.randf() < 0.5 else -1.0
	var bd := d - 3.8
	var mid := -d * 0.5 + bd * 0.5 + 0.2
	var front := mid + bd * 0.5
	var h := 4.2 + floors * 3.1
	B.slab(kit, w, d, Stone.PAVING)
	Stone.walls(kit, Vector3(0, 0, mid), w - 0.3, bd, 4.2, GLASS, 4.0)
	Stone.walls(kit, Vector3(0, 4.2, mid), w - 0.3, bd, h - 4.2, wall, 3.0, 3.1)
	kit.box(Vector3(side * (w * 0.5 - 1.7), (h + 1.6) * 0.5, front + 0.3), Vector3(3.0, h + 1.6, 1.0), accent, Stone.PLAIN)
	if not chunk.detailed:
		return
	_shops(kit, chunk, w - 0.3, front, 4.2, 2, wall.darkened(0.15))
	for k in floors:
		var y := 4.2 + k * 3.1
		_balcony(kit, -side * 1.6, y + 0.1, front, w * 0.56, accent.lightened(0.2))
		kit.box(Vector3(side * (w * 0.5 - 1.7), y + 1.7, front + 0.82), Vector3(1.0, 1.7, 0.06), Kit.GLOW.darkened(0.3) if k % 2 else GLASS, -0.5 if k % 2 else 1.0)
	Stone.parapet(kit, Vector3(0, h, mid), w - 0.1, bd + 0.3, 0.9, wall.darkened(0.12))
	Stone.roof_life(kit, Vector3(0, h, mid), w, bd)


## A villa behind a garden wall: a veranda, a shaded roof terrace and fruit trees.
static func make_garden_house(kit: Kit, w: float, d: float, chunk) -> void:
	var wall := kit.pick(Stone.PLASTER)
	var roof := kit.pick([Color("9a5a40"), Color("a8674a"), Color("7d5a46")])
	var paint := kit.pick(Stone.DOORS)
	var side := 1.0 if kit.rng.randf() < 0.5 else -1.0
	Stone.base(kit, w, d, Color("8fa066"))
	var bd := d * 0.42
	var bw := w - 2.6
	var back := Vector3(0, 0, -d * 0.5 + bd * 0.5 + 0.8)
	var front := back.z + bd * 0.5
	Stone.walls(kit, back, bw, bd, 3.4, wall, 3.0, 3.4)
	var upper := bw * 0.58
	var ux := side * (bw - upper) * 0.5
	Stone.walls(kit, back + Vector3(ux, 3.4, 0), upper, bd, 3.2, wall.lightened(0.05), 3.0, 3.2)
	kit.hip(back + Vector3(ux, 6.6, 0), upper, bd, 2.0, roof, 0.7)
	B.plant(kit, chunk, "tree", Vector3(-side * w * 0.3, 0, d * 0.2), kit.rng.randf_range(0.55, 0.8))
	if not chunk.detailed:
		return
	# The veranda under the upper floor, and a pergola on the roof beside it.
	Stone.arcade(kit, Vector3(ux - upper * 0.5, 0, front + 2.2), Vector3(ux + upper * 0.5, 0, front + 2.2), 3.3, 3.3, wall.lightened(0.07), 0.3, 4)
	kit.box(Vector3(ux, 3.42, front + 1.1), Vector3(upper + 0.3, 0.25, 2.5), wall.lightened(0.12), Stone.PLAIN)
	kit.box(Vector3(ux, 4.0, front + 2.2), Vector3(upper, 0.9, 0.12), paint.lightened(0.1), Stone.PLAIN)
	var px := -side * upper * 0.5
	for k in 4:
		kit.box(back + Vector3(px + (k - 1.5) * (bw - upper) * 0.3, 5.9, 0), Vector3(0.16, 0.16, bd - 0.4), Kit.WOOD)
	for s: float in [-1.0, 1.0]:
		kit.box(back + Vector3(px, 4.65, s * (bd * 0.5 - 0.3)), Vector3(0.18, 2.5, 0.18), Kit.WOOD)
	Oldtown._door(kit, ux, front, paint)
	# A hedge, a wall and the gate towards the road.
	var gate := side * w * 0.2
	for s: float in [-1.0, 1.0]:
		var end := s * (w * 0.5 - 0.2)
		var start := gate + s * 1.7
		kit.box(Vector3((end + start) * 0.5, 0.55, d * 0.5 - 0.3), Vector3(absf(end - start), 1.1, 0.35), Stone.LIME[1], Stone.PLAIN)
		kit.box(Vector3((end + start) * 0.5, 1.35, d * 0.5 - 0.3), Vector3(absf(end - start), 0.6, 0.6), Color("4f7440"))
		kit.box(Vector3(s * (w * 0.5 - 0.25), 0.8, d * 0.1), Vector3(0.5, 1.6, d * 0.74), Color("4f7440"))
		kit.box(Vector3(gate + s * 1.7, 0.95, d * 0.5 - 0.3), Vector3(0.5, 1.9, 0.5), Stone.LIME[2], Stone.PLAIN)
	kit.flat(Vector3(gate, 0.04, (front + d * 0.5) * 0.5), 2.8, d * 0.5 - front, Color("c6b795"))
	B.plant(kit, chunk, "bush", Vector3(side * w * 0.36, 0, d * 0.3), 0.7)
	B.plant(kit, chunk, "bush", Vector3(-side * w * 0.05, 0, d * 0.36), 0.5)


static func make_view_gara(kit: Kit, w: float, d: float, chunk) -> void:
	Shorefront._view(kit, w, d, chunk, "gara")
