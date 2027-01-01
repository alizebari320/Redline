extends RefCounted
## The town of Badinan Coast: arcaded shops, tea houses, offices, workshops, the
## covered bazaar, the market, the old inn and the Great Mosque.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const Stone = preload("res://world/stone.gd")
const Signs = preload("res://world/signs.gd")
const U := Vector3.UP
const F := Vector3.BACK
const R := Vector3.RIGHT
const SHOPS := ["bakery", "clothes", "phone", "pharmacy", "gold", "butcher", "fruit", "shoes", "tea", "books", "sweets", "tailor", "barber", "kebab", "carpet", "electric",
	"honey", "children", "photo", "spice", "glasses", "flowers", "women", "juice", "copper", "toys", "restaurant", "dairy", "furniture", "bakery2", "ice", "grocer", "fish", "computer", "cafe", "print"]
const OFFICES := ["bank", "clinic", "lawyer", "travel", "post", "engineer", "language", "estate", "hotel", "library"]
const WORKSHOPS := ["garage", "tyre", "parts", "oil", "wash", "smith", "carpenter", "build"]
const PANELS := [Color("22304a"), Color("7a2f2a"), Color("1f5a52"), Color("3d2c4f"), Color("5a3a1e"), Color("20252e"), Color("f0e8d6"), Color("204f78")]
const LETTERS := [Signs.WHITE, Signs.GOLD, Signs.WHITE, Signs.GOLD, Signs.ORANGE, Signs.ICE, Signs.INK, Signs.WHITE]
const SPREAD := ["fruit", "honey", "spice", "dairy", "fish", "grocer", "butcher", "sweets", "bakery", "bakery2", "juice"]


static func _board(kit: Kit, chunk, at: Vector3, key: String, w: float, h: float) -> void:
	var look := kit.rng.randi_range(0, PANELS.size() - 1)
	Signs.board(kit, chunk, at, key, w, h, LETTERS[look], PANELS[look])


static func _arcade(kit: Kit, w: float, d: float, chunk, shops: int, floors: int) -> void:
	var fine: bool = chunk.detailed
	var wall := kit.pick(Stone.PLASTER if kit.rng.randf() < 0.7 else Stone.LIME)
	var upper := 3.0 if kit.rng.randf() < 0.75 else 2.0
	var first := kit.rng.randi_range(0, SHOPS.size() - 1)
	var high := 4.5
	var back := -d * 0.5 + 0.2
	var front := d * 0.5 - 0.5
	B.slab(kit, w, d, Stone.PAVING)
	var deep := front - back
	var recess := 3.0 if fine else 0.0
	Stone.walls(kit, Vector3(0, 0, (back + front - recess) * 0.5), w - 0.2, deep - recess, high, Color("4d463d"), 4.0)
	Stone.walls(kit, Vector3(0, high, (back + front) * 0.5), w - 0.2, deep, floors * 3.3, wall, upper)
	var roof := Vector3(0, high + floors * 3.3, (back + front) * 0.5)
	if not fine:
		return
	# The ceiling of the walk, then its arches.
	kit.quad(Vector3(-w * 0.5 + 0.1, high, front - recess), Vector3(-w * 0.5 + 0.1, high, front), Vector3(w * 0.5 - 0.1, high, front), Vector3(w * 0.5 - 0.1, high, front - recess), wall.darkened(0.35), Stone.PLAIN)
	Stone.arcade(kit, Vector3(-w * 0.5 + 0.1, 0, front), Vector3(w * 0.5 - 0.1, 0, front), high, 5.0, wall.lightened(0.06))
	Stone.parapet(kit, roof, w - 0.1, deep + 0.3, 0.8, wall.darkened(0.1))
	kit.box(Vector3(0, high + 0.1, front + 0.12), Vector3(w - 0.1, 0.22, 0.3), wall.lightened(0.2), Stone.PLAIN)
	var span := w / shops
	for k in shops:
		var x := (k - (shops - 1) * 0.5) * span
		var key: String = SHOPS[(first + k * 7) % SHOPS.size()]
		_board(kit, chunk, Vector3(x, high + 0.95, front + 0.3), key, span - 1.4, 1.35)
		if kit.rng.randf() < 0.6:
			Stone.awning(kit, x, front + 0.05, span - 2.0, 3.55, 1.7, kit.pick(Stone.CLOTH))
		if key in SPREAD:
			Stone.crates(kit, Vector3(x, 0, front - 1.3), 4)
		elif key in ["tea", "cafe", "restaurant", "kebab", "ice"]:
			Stone.tea_table(kit, Vector3(x - 1.5, 0, front - 1.5))
			Stone.tea_table(kit, Vector3(x + 1.5, 0, front - 1.5))
		elif key in ["clothes", "women", "children", "carpet"]:
			for s in 4:
				kit.quad(Vector3(x - 2.0 + s, 0.7, front - 0.8), Vector3(x - 2.0 + s, 2.3, front - 0.9), Vector3(x - 1.2 + s, 2.3, front - 0.9), Vector3(x - 1.2 + s, 0.7, front - 0.8), kit.pick(Stone.CLOTH), Stone.PLAIN)
	for k in floors:
		kit.box(Vector3(w * (0.42 if k % 2 else -0.42), high + 1.9 + k * 3.3, front + 0.3), Vector3(0.9, 0.7, 0.5), Color("cfd2d0"))
	Stone.roof_life(kit, roof, w, deep)


static func make_arcade(kit: Kit, w: float, d: float, chunk) -> void:
	_arcade(kit, w, d, chunk, 2, kit.rng.randi_range(1, 2))


static func make_arcade_wide(kit: Kit, w: float, d: float, chunk) -> void:
	_arcade(kit, w, d, chunk, 3, kit.rng.randi_range(1, 3))


## Banks, surgeries and law offices: pale stone over a glazed hall, the name at the top.
static func make_bureau(kit: Kit, w: float, d: float, chunk) -> void:
	var stone := kit.pick([Color("d9cdb4"), Color("cdbb98"), Color("e2dccd"), Color("c9c2b2")])
	var glass := kit.pick([Color("416080"), Color("3c6a78"), Color("4e6a78")])
	var floors := kit.rng.randi_range(3, 6)
	var key: String = OFFICES[kit.rng.randi_range(0, OFFICES.size() - 1)]
	B.slab(kit, w, d, Stone.PAVING)
	var bw := w - 3.0
	var bd := d - 4.5
	var h := floors * 3.5
	Stone.walls(kit, Vector3(0, 0, -1), bw - 1.0, bd - 1.0, 4.6, Color("59544a"), 4.0)
	Stone.walls(kit, Vector3(0, 4.6, -1), bw, bd, h, stone, 3.0, 3.5)
	var front := bd * 0.5 - 1.0
	var top := Vector3(0, 4.6 + h, -1)
	kit.quad(Vector3(-bw * 0.22, 4.6, front + 0.35), Vector3(-bw * 0.22, 3.4 + h, front + 0.35), Vector3(bw * 0.22, 3.4 + h, front + 0.35), Vector3(bw * 0.22, 4.6, front + 0.35), glass, 1.0, Vector2(5, floors), 7.0)
	if not chunk.detailed:
		return
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * bw * 0.235, 4.6 + h * 0.5, front + 0.3), Vector3(0.7, h + 0.8, 0.9), stone.lightened(0.1), Stone.PLAIN)
		for k in 2:
			kit.box(Vector3(s * bw * (0.3 + k * 0.17), 2.3, front + 0.25), Vector3(0.8, 4.6, 0.8), stone, Stone.PLAIN)
		B.plant(kit, chunk, "bush", Vector3(s * w * 0.4, 0.2, d * 0.5 - 1.2), 0.7)
	Stone.parapet(kit, top, bw + 0.3, bd + 0.3, 1.0, stone.darkened(0.08))
	Signs.board(kit, chunk, Vector3(0, 4.9 + h, front + 0.55), key, minf(bw * 0.62, 13.0), 1.9, Signs.ICE, Color("1d2b40"))
	Signs.board(kit, chunk, Vector3(0, 3.9, front + 0.4), key, bw * 0.36, 1.0, Signs.GOLD, Color("20252e"))
	for k in 3:
		kit.box(Vector3(0, 0.1 + k * 0.14, front + 2.0 - k * 0.45), Vector3(6.0, 0.2 + k * 0.28, 0.5), Color("cfc6b2"), Stone.PLAIN)
	Stone.roof_life(kit, top, bw, bd)


## A vine-shaded terrace with low tables in front of a small house.
static func make_tea_house(kit: Kit, w: float, d: float, chunk) -> void:
	var wall := kit.pick(Stone.LIME)
	var key: String = ["tea", "tea2", "cafe", "restaurant"][kit.rng.randi_range(0, 3)]
	B.slab(kit, w, d, Color("c2ae8a"))
	var bd := d * 0.42
	var z := -d * 0.5 + bd
	Stone.walls(kit, Vector3(0, 0, -d * 0.5 + bd * 0.5 + 0.2), w - 2.0, bd, 4.4, wall, 3.0, 4.4)
	B.plant(kit, chunk, "tree", Vector3(-w * 0.38, 0, d * 0.34), 0.75)
	if not chunk.detailed:
		kit.box(Vector3(0, 3.1, z + 3.2), Vector3(w - 3.0, 0.3, 6.0), Color("6f7a45"), Stone.PLAIN)
		return
	Stone.parapet(kit, Vector3(0, 4.4, -d * 0.5 + bd * 0.5 + 0.2), w - 1.8, bd + 0.3, 0.6, wall.darkened(0.1))
	Stone.arcade(kit, Vector3(-w * 0.5 + 1.0, 0, z + 0.45), Vector3(w * 0.5 - 1.0, 0, z + 0.45), 4.4, 4.0, wall.lightened(0.07), 0.3)
	Signs.board(kit, chunk, Vector3(0, 5.3, z + 0.6), key, w * 0.56, 1.5, Signs.GOLD, Color("5a3a1e"))
	# The pergola and its vine.
	for s: float in [-1.0, 1.0]:
		for k in 2:
			kit.box(Vector3(s * (w * 0.5 - 1.6), 1.5, z + 1.6 + k * 4.6), Vector3(0.22, 3.0, 0.22), Kit.WOOD)
		kit.box(Vector3(s * (w * 0.5 - 1.6), 3.05, z + 3.6), Vector3(0.2, 0.2, 6.2), Kit.WOOD)
	for k in 7:
		var tint := Color("57783f") if k % 2 else Color("6c8a45")
		var x := (k - 3) * (w - 3.4) / 6.0
		kit.quad(Vector3(x - 0.9, 3.15, z + 6.4), Vector3(x - 0.9, 3.3, z + 0.6), Vector3(x + 0.9, 3.3, z + 0.6), Vector3(x + 0.9, 3.15, z + 6.4), tint)
		kit.quad(Vector3(x - 0.9, 3.28, z + 0.6), Vector3(x - 0.9, 3.13, z + 6.4), Vector3(x + 0.9, 3.13, z + 6.4), Vector3(x + 0.9, 3.28, z + 0.6), tint.darkened(0.4))
	for k in 5:
		Stone.tea_table(kit, Vector3((k - 2) * (w - 5.0) / 4.0, 0, z + 2.0 + (k % 2) * 2.7))
	for k in 6:
		kit.box(Vector3((k - 2.5) * (w - 4.0) / 5.0, 2.85, z + 3.5), Vector3(0.16, 0.16, 0.16), Kit.GLOW, -1.8)
	B.plant(kit, chunk, "bush", Vector3(w * 0.38, 0, d * 0.4), 0.7)


## A small square with a spring under a plane tree.
static func make_spring_square(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("c6b795"))
	B.plant(kit, chunk, "tree", Vector3(0, 0, -d * 0.1), 1.15)
	B.plant(kit, chunk, "tree", Vector3(w * 0.34, 0, -d * 0.32), 0.7)
	if not chunk.detailed:
		return
	var z := -d * 0.32
	kit.box(Vector3(-w * 0.2, 1.3, z), Vector3(4.6, 2.6, 0.8), Color("c8b48d"), Stone.PLAIN)
	Stone.arch(kit, Vector3(-w * 0.2 - 1.6, 0, z + 0.62), Vector3(-w * 0.2 + 1.6, 0, z + 0.62), 2.4, 2.0, 0.9, 1.0, Color("d8c8a4"), 0.2)
	kit.box(Vector3(-w * 0.2, 0.3, z + 1.3), Vector3(3.4, 0.6, 1.2), Color("bba57c"), Stone.PLAIN)
	kit.flat(Vector3(-w * 0.2, 0.62, z + 1.3), 3.0, 0.9, Color("4fb0c8"))
	for k in 3:
		Stone.bench(kit, Vector3((k - 1) * 4.6, 0, d * 0.3), PI)


## Roller doors, tyres and a name board.
static func make_workshop(kit: Kit, w: float, d: float, chunk) -> void:
	var wall := kit.pick([Color("cfc4ae"), Color("b9b4a6"), Color("d8c6a0"), Color("a9b3b5")])
	var key: String = WORKSHOPS[kit.rng.randi_range(0, WORKSHOPS.size() - 1)]
	B.slab(kit, w, d, Color("8f897d"))
	var bd := d - 6.0
	Stone.walls(kit, Vector3(0, 0, -2.8), w - 1.0, bd, 5.2, wall, Stone.PLAIN)
	if not chunk.detailed:
		return
	var z := bd * 0.5 - 2.8
	Stone.parapet(kit, Vector3(0, 5.2, -2.8), w - 0.8, bd + 0.2, 0.7, wall.darkened(0.12))
	var doors := int(w / 7.5)
	for k in doors:
		var x := (k - (doors - 1) * 0.5) * 6.6
		kit.quad(Vector3(x - 2.4, 0.05, z + 0.04), Vector3(x - 2.4, 3.7, z + 0.04), Vector3(x + 2.4, 3.7, z + 0.04), Vector3(x + 2.4, 0.05, z + 0.04), Color("3b342c") if k == 0 else kit.pick([Color("4f7f8c"), Color("9a5b3c"), Color("6b7f93")]), Stone.PLAIN if k == 0 else 5.0, Vector2(5, 1))
	_board(kit, chunk, Vector3(0, 4.8, z + 0.25), key, w * 0.66, 1.4)
	for stack in 3:
		for k in 1 + stack:
			kit.drum(Vector3(w * 0.5 - 1.4 - stack * 1.1, k * 0.26, z + 1.2), 0.45, 0.25, Color("25272b"), 0.0, -1.0, 8)
	kit.box(Vector3(-w * 0.5 + 1.4, 0.45, z + 1.3), Vector3(0.6, 0.9, 0.6), Color("b0463a"))
	kit.drum(Vector3(-w * 0.5 + 2.4, 0, z + 1.3), 0.32, 0.9, Color("35597f"), 0.0, -1.0, 8)
	Stone.roof_life(kit, Vector3(0, 5.2, -2.8), w, bd)


## Flats and guest houses along the shore.
static func make_shore_flats(kit: Kit, w: float, d: float, chunk) -> void:
	var wall := kit.pick(Stone.PLASTER)
	var floors := kit.rng.randi_range(3, 5)
	var key: String = ["hotel2", "hotel", "restaurant2", "cafe"][kit.rng.randi_range(0, 3)]
	B.slab(kit, w, d, Stone.PAVING)
	var bd := d - 6.0
	Stone.walls(kit, Vector3(0, 0, -2.5), w - 3.0, bd, 4.2, Color("5b5246"), 4.0)
	Stone.walls(kit, Vector3(0, 4.2, -2.5), w - 3.0, bd, floors * 3.2, wall, 2.0, 3.2, 3.8)
	B.plant(kit, chunk, "palm", Vector3(-w * 0.4, 0, d * 0.38), 0.85)
	if not chunk.detailed:
		return
	var top := Vector3(0, 4.2 + floors * 3.2, -2.5)
	Stone.parapet(kit, top, w - 2.8, bd + 0.2, 0.9, wall.darkened(0.1))
	var z := bd * 0.5 - 2.5
	Signs.board(kit, chunk, Vector3(0, 4.9, z + 0.3), key, w * 0.55, 1.5, Signs.WHITE, Color("1f5a6a"))
	Stone.awning(kit, 0, z + 0.1, w - 5.0, 3.9, 3.0, kit.pick(Stone.CLOTH))
	for k in 3:
		Stone.tea_table(kit, Vector3((k - 1) * 4.4, 0, z + 2.6))
	B.plant(kit, chunk, "palm", Vector3(w * 0.4, 0, d * 0.38), 0.75)
	Stone.roof_life(kit, top, w, bd)


## Stalls in rows, open to the streets on two sides.
static func make_market(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("b9a98c"))
	var fine: bool = chunk.detailed
	var cols := int(w / 13.0)
	for row in 4:
		for col in cols:
			var cloth := kit.pick(Stone.CLOTH)
			var at := Vector3((col - (cols - 1) * 0.5) * 12.6, 0, (row - 1.5) * d * 0.235)
			if row in [1, 2] and absi(col * 2 - cols + 1) < 2:
				continue # the spring in the middle
			var y := 3.1
			for s: float in [-1.0, 1.0]:
				var e := at + Vector3(0, y - 0.8, s * 2.5)
				var top := at + U * (y + 0.3)
				if s > 0.0: kit.quad(e - R * 4.4, top - R * 4.4, top + R * 4.4, e + R * 4.4, cloth, Stone.PLAIN)
				else: kit.quad(e + R * 4.4, top + R * 4.4, top - R * 4.4, e - R * 4.4, cloth.lightened(0.12), Stone.PLAIN)
			if not fine:
				continue
			for x: float in [-4.2, 4.2]:
				kit.beam(at + Vector3(x, 0, -2.2), at + Vector3(x, y, -0.3), 0.12, Kit.WOOD)
				kit.beam(at + Vector3(x, 0, 2.2), at + Vector3(x, y, 0.3), 0.12, Kit.WOOD)
			kit.box(at + U * 0.45, Vector3(7.8, 0.9, 1.5), Color("8a6a48"))
			for k in 6:
				kit.box(at + Vector3(-3.2 + k * 1.28, 1.0, 0), Vector3(1.1, 0.22, 1.3), [Color("d2452f"), Color("e49a2e"), Color("b9c44a"), Color("8a2f45"), Color("e8d24f"), Color("c76a2a"), Color("5b8a3c")][kit.rng.randi_range(0, 6)], Stone.PLAIN)
	B.plant(kit, chunk, "tree", Vector3(0, 0, -5), 1.1)
	if fine:
		kit.drum(Vector3(0, 0, 4), 3.0, 0.7, Color("c8b48d"), Stone.PLAIN, -1.0, 8)
		kit.drum(Vector3(0, 0.7, 4), 2.6, 0.03, Color("4fb0c8"), 0.0, -1.0, 8)
		kit.drum(Vector3(0, 0.7, 4), 0.35, 1.3, Color("d8c8a4"), Stone.PLAIN, 0.6, 8)
	# A gateway with the name towards each street.
	var stand := kit.at
	for s: float in [-1.0, 1.0]:
		kit.at = stand * Transform3D(Basis(U, s * PI * 0.5), Vector3(s * (w * 0.5 - 1.0), 0, 0))
		for x: float in [-5.5, 5.5]:
			kit.box(Vector3(x, 2.6, 0), Vector3(1.0, 5.2, 1.0), Color("c8b48d"), Stone.PLAIN)
		if fine:
			Signs.board(kit, chunk, Vector3(0, 5.3, 0.5), "market", 11.0, 1.6, Signs.GOLD, Color("1f5a52"))
	kit.at = stand


## The covered bazaar: vaulted lanes under rows of small domes behind a tall portal.
static func make_qaysari(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var stone := Color("cbb68c")
	B.slab(kit, w, d, Stone.PAVING)
	var high := 7.2
	var bw := w - 2.0
	var bd := d - 5.0
	var front := bd * 0.5 - 2.0
	Stone.walls(kit, Vector3(0, 0, -2.0), bw, bd, high, stone, Stone.PLAIN)
	# Lanes of domes, and a long vault over the middle one.
	for row in 3:
		for col in 6:
			var at := Vector3((col - 2.5) * bw / 6.2, high, -2.0 + (row - 1) * bd * 0.3)
			if row == 1:
				continue
			kit.drum(at, 5.2, 0.9, stone.darkened(0.06), Stone.PLAIN, -1.0, 8, false)
			Stone.dome(kit, at + U * 0.9, 5.0, 3.6, Color("d9c9a6"), 8 if fine else 6, 3)
			if fine:
				kit.drum(at + U * 4.4, 0.7, 0.9, Color("3b342c"), 0.0, -1.0, 6)
	for k in 5:
		var a := PI * k / 5.0
		var b := PI * (k + 1) / 5.0
		var p := Vector3(0, high + sin(a) * 4.2, -2.0 + cos(a) * 5.0)
		var q := Vector3(0, high + sin(b) * 4.2, -2.0 + cos(b) * 5.0)
		kit.quad(p - R * (bw * 0.5 - 1), q - R * (bw * 0.5 - 1), q + R * (bw * 0.5 - 1), p + R * (bw * 0.5 - 1), Color("d3c19a").darkened(0.05 * (k % 2)), Stone.PLAIN)
	for s: float in [-1.0, 1.0]:
		for k in 5:
			var a := PI * k / 5.0
			var b := PI * (k + 1) / 5.0
			var hub := Vector3(s * (bw * 0.5 - 1), high, -2.0)
			var p := hub + Vector3(0, sin(a) * 4.2, cos(a) * 5.0)
			var q := hub + Vector3(0, sin(b) * 4.2, cos(b) * 5.0)
			if s > 0.0: kit.tri(p, q, hub, stone, Stone.PLAIN)
			else: kit.tri(q, p, hub, stone, Stone.PLAIN)
	# The portal.
	var gate := Vector3(0, 0, front + 1.4)
	kit.box(gate + Vector3(-5.6, 5.5, -0.8), Vector3(3.0, 11.0, 2.2), stone.lightened(0.08), Stone.PLAIN)
	kit.box(gate + Vector3(5.6, 5.5, -0.8), Vector3(3.0, 11.0, 2.2), stone.lightened(0.08), Stone.PLAIN)
	kit.box(gate + Vector3(0, 10.0, -0.9), Vector3(8.4, 2.0, 2.0), stone.lightened(0.05), Stone.PLAIN)
	if not fine:
		return
	Stone.arch(kit, gate + Vector3(-4.1, 0, 0), gate + Vector3(4.1, 0, 0), 9.0, 6.4, 4.2, 3.4, stone, 1.2, 10)
	kit.quad(gate + Vector3(-3.2, 0, -1.3), gate + Vector3(-3.2, 7.6, -1.3), gate + Vector3(3.2, 7.6, -1.3), gate + Vector3(3.2, 0, -1.3), Color("2b241c"), Stone.PLAIN)
	kit.box(gate + Vector3(0, 3.4, -1.1), Vector3(0.5, 0.5, 0.5), Kit.GLOW, -2.2)
	kit.quad(gate + Vector3(-7.1, 8.9, 0.33), gate + Vector3(-7.1, 9.3, 0.33), gate + Vector3(7.1, 9.3, 0.33), gate + Vector3(7.1, 8.9, 0.33), Stone.TURQUOISE, Stone.PLAIN)
	Signs.board(kit, chunk, gate + Vector3(0, 10.2, 0.4), "qaysari", 8.0, 1.5, Signs.GOLD, Color("1d4f57"))
	# Shops in the walls either side.
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * 7.4, 0, front + 0.5)
		var b := Vector3(s * (bw * 0.5), 0, front + 0.5)
		var left := a if s > 0.0 else b
		var right := b if s > 0.0 else a
		kit.quad(left - F * 0.45, left - F * 0.45 + U * 4.2, right - F * 0.45 + U * 4.2, right - F * 0.45, Color("4d463d"), 4.0, Vector2(12, 1), 3.0)
		var n := Stone.arcade(kit, left, right, 6.4, 5.4, stone.lightened(0.1), 0.4)
		for k in n:
			var mid := left.lerp(right, (k + 0.5) / n)
			if k % 2 == 0:
				_board(kit, chunk, Vector3(mid.x, 5.55, front + 0.68), SHOPS[(k * 5 + (0 if s > 0.0 else 17)) % SHOPS.size()], 4.6, 1.1)
			else:
				Stone.awning(kit, mid.x, front + 0.5, 4.2, 3.7, 1.8, kit.pick(Stone.CLOTH))
	Stone.battlement(kit, Vector3(-bw * 0.5, high, front + 0.2), Vector3(bw * 0.5, high, front + 0.2), 0.4, stone.lightened(0.1), 3.4)


## An old inn round a courtyard: blind stone outside, two floors of arches inside.
static func make_khan(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var stone := Color("bda67b")
	B.slab(kit, w, d, Color("b3a17d"))
	var high := 7.6
	var deep := 11.0
	var bw := w - 2.0
	var bd := d - 4.0
	var mid := Vector3(0, 0, -1.0)
	# Four wings; the front one is split by the gate.
	Stone.walls(kit, mid + Vector3(0, 0, -(bd - deep) * 0.5), bw, deep, high, stone, 3.0, 3.8, 4.4)
	for s: float in [-1.0, 1.0]:
		Stone.walls(kit, mid + Vector3(s * (bw - deep) * 0.5, 0, 0), deep, bd - deep * 2.0, high, stone.darkened(0.04), 3.0, 3.8, 4.4)
		var half := bw * 0.5 - 4.5
		Stone.walls(kit, mid + Vector3(s * (4.5 + half * 0.5), 0, (bd - deep) * 0.5), half, deep, high, stone, 3.0, 3.8, 4.4)
		kit.box(mid + Vector3(s * 5.2, 5.2, bd * 0.5 + 0.3), Vector3(2.4, 10.4, 1.6), stone.lightened(0.1), Stone.PLAIN)
	kit.box(mid + Vector3(0, 9.0, bd * 0.5 - deep * 0.5), Vector3(9.2, 2.8, deep + 0.4), stone.lightened(0.05), Stone.PLAIN)
	B.plant(kit, chunk, "tree", Vector3(-6, 0, -6), 1.0)
	if not fine:
		return
	Stone.arch(kit, mid + Vector3(-4.5, 0, bd * 0.5 + 0.4), mid + Vector3(4.5, 0, bd * 0.5 + 0.4), 8.0, 6.6, 3.8, 3.2, stone.lightened(0.06), 1.0, 10)
	Signs.board(kit, chunk, mid + Vector3(0, 9.3, bd * 0.5 + 0.75), "khan", 7.0, 1.5, Signs.GOLD, Color("4a2f1c"))
	# The courtyard.
	var x := bw * 0.5 - deep - 0.35
	var z := bd * 0.5 - deep - 0.35
	for level in 2:
		var y := U * (level * 3.8)
		Stone.arcade(kit, mid + Vector3(-x, 0, -z) + y, mid + Vector3(x, 0, -z) + y, 3.8, 5.2, stone.lightened(0.1), 0.3, 4)
		Stone.arcade(kit, mid + Vector3(x, 0, -z) + y + R * 0.0, mid + Vector3(x, 0, z) + y, 3.8, 6.2, stone.lightened(0.07), 0.3, 4)
		Stone.arcade(kit, mid + Vector3(-x, 0, z) + y, mid + Vector3(-x, 0, -z) + y, 3.8, 6.2, stone.lightened(0.07), 0.3, 4)
	kit.drum(mid, 2.4, 0.7, Color("d8c8a4"), Stone.PLAIN, -1.0, 8)
	kit.drum(mid + U * 0.7, 2.0, 0.03, Color("4fb0c8"), 0.0, -1.0, 8)
	for k in 6:
		Stone.tea_table(kit, mid + Vector3((k % 3 - 1) * 6.0 + 4.0, 0, 5.0 + (k / 3) * 4.5))
	Stone.battlement(kit, mid + Vector3(-bw * 0.5, high, bd * 0.5 - 0.2), mid + Vector3(-6.5, high, bd * 0.5 - 0.2), 0.4, stone.lightened(0.08), 3.2)
	Stone.battlement(kit, mid + Vector3(6.5, high, bd * 0.5 - 0.2), mid + Vector3(bw * 0.5, high, bd * 0.5 - 0.2), 0.4, stone.lightened(0.08), 3.2)


static func minaret(kit: Kit, at: Vector3, high: float, stone: Color, cap: Color, fine: bool) -> void:
	var sides := 10 if fine else 6
	kit.box(at + U * 3.0, Vector3(4.6, 6.0, 4.6), stone, Stone.PLAIN)
	kit.drum(at + U * 6.0, 2.3, 1.4, stone.lightened(0.08), Stone.PLAIN, 1.7, sides, false)
	kit.drum(at + U * 7.4, 1.7, high - 13.4, stone.darkened(0.04), Stone.PLAIN, 1.5, sides, false)
	var y := high - 6.0
	kit.drum(at + U * y, 1.5, 1.2, stone.lightened(0.12), Stone.PLAIN, 2.5, sides)
	kit.drum(at + U * (y + 1.2), 2.5, 0.9, stone.lightened(0.18), Stone.PLAIN, -1.0, sides, false)
	kit.drum(at + U * (y + 1.2), 1.15, 3.2, stone, Stone.PLAIN, 1.05, sides, false)
	kit.drum(at + U * (y + 4.4), 1.5, 3.8, cap, Stone.PLAIN, 0.05, sides, false)
	if fine:
		for k in 3: # bands of glazed tile
			kit.drum(at + U * (9.0 + k * (high - 17.0) / 2.6), 1.72 - k * 0.05, 0.7, cap, Stone.PLAIN, -1.0, sides, false)
		kit.drum(at + U * (y + 2.15), 2.56, 0.16, Color("8ff0c0"), -1.6, -1.0, sides, false)
		Stone.crescent(kit, at + U * (high + 1.9), 0.6)


## Domed prayer hall, portico and a walled court with a fountain.
static func make_great_mosque(kit: Kit, w: float, d: float, chunk) -> void:
	var fine: bool = chunk.detailed
	var stone := Color("e3d5b4")
	var tile := Color("2c8494")
	B.slab(kit, w, d, Color("cfc4a8"))
	var hall := Vector3(0, 0, -d * 0.2)
	var hw := w * 0.66
	var hd := d * 0.44
	kit.box(hall + U * 0.3, Vector3(hw + 5, 0.6, hd + 5), Color("d9cfb6"), Stone.PLAIN)
	Stone.walls(kit, hall + U * 0.6, hw, hd, 9.0, stone, 3.0, 9.0, 5.0)
	var roof := hall + U * 9.6
	kit.box(roof + U * 1.6, Vector3(21, 3.2, 21), stone.lightened(0.05), Stone.PLAIN)
	kit.drum(roof + U * 3.2, 9.6, 2.6, stone, Stone.PLAIN, -1.0, 16 if fine else 8, false)
	Stone.dome(kit, roof + U * 5.8, 9.6, 9.4, tile, 16 if fine else 8, 6 if fine else 3, 0.22)
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			kit.drum(roof + Vector3(s * hw * 0.38, 0, t * hd * 0.33), 3.4, 1.0, stone, Stone.PLAIN, -1.0, 8, false)
			Stone.dome(kit, roof + Vector3(s * hw * 0.38, 1.0, t * hd * 0.33), 3.3, 3.2, tile.lightened(0.08), 10 if fine else 6, 3, 0.15)
		minaret(kit, hall + Vector3(s * (hw * 0.5 + 1.8), 0, hd * 0.5 + 1.0), 38.0, stone, tile, fine)
	var front := hall.z + hd * 0.5
	# The portico and the wall round the court.
	if not fine:
		kit.box(Vector3(0, 3.4, front + 3.0), Vector3(hw, 6.8, 6.0), stone.darkened(0.05), Stone.PLAIN)
		for s: float in [-1.0, 1.0]:
			kit.box(Vector3(s * (w * 0.5 - 0.8), 1.8, d * 0.16), Vector3(0.8, 3.6, d * 0.66), stone, Stone.PLAIN)
		return
	Stone.arcade(kit, Vector3(-hw * 0.5, 0.6, front + 6.0), Vector3(hw * 0.5, 0.6, front + 6.0), 6.6, hw / 7.0, stone.lightened(0.08), 0.8, 8)
	kit.box(Vector3(0, 7.35, front + 3.0), Vector3(hw + 0.6, 0.5, 6.8), stone.darkened(0.06), Stone.PLAIN, true)
	kit.box(Vector3(0, 0.3, front + 4.5), Vector3(hw + 5, 0.6, 5.0), Color("d9cfb6"), Stone.PLAIN)
	for k in 7:
		Stone.dome(kit, Vector3((k - 3) * hw / 7.0, 7.6, front + 3.0), 2.6, 2.0, tile.lightened(0.14), 8, 3)
		kit.box(Vector3((k - 3) * hw / 7.0, 5.9, front + 3.0), Vector3(0.4, 0.5, 0.4), Kit.GLOW, -2.0)
	kit.box(Vector3(0, 7.9, front + 6.5), Vector3(hw + 0.6, 0.5, 0.2), tile, Stone.PLAIN)
	Stone.crescent(kit, roof + U * 15.0, 0.9)
	var z0 := d * 0.5 - 0.9
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 0.8), 1.7, d * 0.16), Vector3(0.7, 3.4, d * 0.66), stone, Stone.PLAIN)
		var a := Vector3(s * 5.6, 0, z0)
		var b := Vector3(s * (w * 0.5 - 0.5), 0, z0)
		Stone.arcade(kit, a if s > 0.0 else b, b if s > 0.0 else a, 3.4, 4.4, stone, 0.5)
		kit.box(Vector3(s * 4.7, 3.6, z0), Vector3(2.0, 7.2, 1.8), stone.lightened(0.05), Stone.PLAIN)
		B.plant(kit, chunk, "palm", Vector3(s * w * 0.36, 0, d * 0.3), 0.95)
		B.plant(kit, chunk, "tree", Vector3(s * w * 0.22, 0, d * 0.36), 0.7)
	Stone.arch(kit, Vector3(-3.7, 0, z0 + 0.6), Vector3(3.7, 0, z0 + 0.6), 7.2, 5.2, 3.0, 2.6, stone.lightened(0.1), 1.0, 8)
	Signs.board(kit, chunk, Vector3(0, 6.5, z0 + 0.8), "mosque", 6.6, 1.1, Signs.GOLD, Color("1d5560"))
	# Ablution fountain.
	kit.drum(Vector3(0, 0, d * 0.27), 3.6, 0.5, Color("d8cba8"), Stone.PLAIN, -1.0, 8)
	kit.drum(Vector3(0, 0.5, d * 0.27), 2.0, 0.6, Color("4fb0c8"), 0.0, -1.0, 8)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		kit.box(Vector3(cos(a) * 3.2, 2.0, d * 0.27 + sin(a) * 3.2), Vector3(0.26, 3.2, 0.26), stone, Stone.PLAIN)
	kit.drum(Vector3(0, 3.5, d * 0.27), 4.2, 2.2, tile, Stone.PLAIN, 0.1, 8, false)


static func make_town_hall(kit: Kit, w: float, d: float, chunk) -> void:
	var stone := Color("dccfae")
	B.slab(kit, w, d, Stone.PAVING)
	var bw := w * 0.84
	var bd := d * 0.5
	var mid := Vector3(0, 0, -d * 0.16)
	Stone.walls(kit, mid, bw, bd, 11.0, stone, 3.0, 3.66, 3.4)
	kit.box(mid + Vector3(0, 8.0, bd * 0.5), Vector3(13, 16.0, 4.0), stone.lightened(0.07), Stone.PLAIN)
	kit.box(mid + Vector3(0, 18.5, bd * 0.5), Vector3(6, 5.0, 4.0), stone.lightened(0.1), Stone.PLAIN)
	kit.gable(mid + Vector3(0, 21.0, bd * 0.5), 6.0, 4.0, 1.8, Color("8c4a36"), stone, 0.3)
	if not chunk.detailed:
		return
	var z := mid.z + bd * 0.5 + 2.05
	Stone.parapet(kit, mid + U * 11.0, bw + 0.3, bd + 0.3, 0.9, stone.darkened(0.08))
	Stone.arcade(kit, Vector3(-6.5, 0, z + 0.3), Vector3(6.5, 0, z + 0.3), 8.0, 4.3, stone.lightened(0.14), 0.6, 8)
	kit.quad(Vector3(-6.0, 0, z), Vector3(-6.0, 7.0, z), Vector3(6.0, 7.0, z), Vector3(6.0, 0, z), Color("4a4438"), 4.0, Vector2(6, 2), 5.0)
	Signs.board(kit, chunk, Vector3(0, 10.2, z + 0.3), "town_hall", 10.5, 1.9, Signs.WHITE, Color("204f78"))
	# The clock.
	kit.at = kit.at * Transform3D(Basis(R, PI * 0.5), Vector3(0, 18.6, z))
	kit.drum(Vector3.ZERO, 1.7, 0.12, Color("f4efe0"), -0.8, -1.0, 12)
	kit.box(Vector3(0, 0.16, -0.55), Vector3(0.16, 0.05, 1.2), Kit.INK)
	kit.box(Vector3(0.4, 0.16, 0), Vector3(0.9, 0.05, 0.16), Kit.INK)
	kit.at = kit.at * Transform3D(Basis(R, PI * 0.5), Vector3(0, 18.6, z)).affine_inverse()
	kit.drum(Vector3(0, 0, d * 0.3), 4.0, 0.6, Color("c8b48d"), Stone.PLAIN, -1.0, 10)
	kit.drum(Vector3(0, 0.6, d * 0.3), 3.5, 0.03, Color("4fb0c8"), 0.0, -1.0, 10)
	for s: float in [-1.0, 1.0]:
		B.plant(kit, chunk, "palm", Vector3(s * w * 0.28, 0, d * 0.3), 1.0)
		B.plant(kit, chunk, "palm", Vector3(s * w * 0.42, 0, d * 0.34), 0.85)
		Stone.bench(kit, Vector3(s * 8.0, 0, d * 0.32), PI)


## Hospital and school: plain modern blocks with a name.
static func _public(kit: Kit, w: float, d: float, chunk, key: String, floors: int, wall: Color, accent: Color) -> void:
	B.slab(kit, w, d, Stone.PAVING)
	var bd := d * 0.42
	Stone.walls(kit, Vector3(0, 0, -d * 0.24), w * 0.9, bd, floors * 3.5, wall, 3.0, 3.5)
	Stone.walls(kit, Vector3(-w * 0.26, 0, d * 0.1), w * 0.3, d * 0.34, (floors - 1) * 3.5, wall.darkened(0.05), 3.0, 3.5)
	kit.box(Vector3(w * 0.1, floors * 1.75 + 1.0, -d * 0.24 + bd * 0.5), Vector3(7.0, floors * 3.5 + 2.0, 2.0), accent, Stone.PLAIN)
	B.plant(kit, chunk, "tree", Vector3(w * 0.38, 0, d * 0.28), 0.9)
	if not chunk.detailed:
		return
	var z := -d * 0.24 + bd * 0.5
	Stone.parapet(kit, Vector3(0, floors * 3.5, -d * 0.24), w * 0.9 + 0.3, bd + 0.3, 0.8, wall.darkened(0.1))
	Signs.board(kit, chunk, Vector3(w * 0.1, floors * 3.5 - 0.4, z + 1.2), key, 12.0, 2.1, Signs.WHITE, accent.darkened(0.35))
	kit.box(Vector3(w * 0.1, 3.7, z + 4.0), Vector3(10, 0.35, 6.0), Color("e9e4d6"), Stone.PLAIN, true)
	kit.box(Vector3(w * 0.1, 3.5, z + 4.0), Vector3(8, 0.06, 0.5), Kit.GLOW, -1.8)
	for s: float in [-4.6, 4.6]:
		kit.box(Vector3(w * 0.1 + s, 1.8, z + 6.6), Vector3(0.35, 3.6, 0.35), Color("e9e4d6"), Stone.PLAIN)
	B.plant(kit, chunk, "tree", Vector3(w * 0.25, 0, d * 0.36), 0.75)
	B.plant(kit, chunk, "bush", Vector3(-w * 0.4, 0, d * 0.4), 0.9)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 0.2), 0.7, 0), Vector3(0.3, 1.4, d - 0.4), wall.darkened(0.12), Stone.PLAIN)


static func make_town_hospital(kit: Kit, w: float, d: float, chunk) -> void:
	_public(kit, w, d, chunk, "hospital", 5, Color("e9e7df"), Color("3a8a9a"))


static func make_town_school(kit: Kit, w: float, d: float, chunk) -> void:
	_public(kit, w, d, chunk, "school", 3, Color("e4cf9f"), Color("b0593a"))


static func _bus(kit: Kit, at: Vector3, tint: Color) -> void:
	kit.box(at + U * 1.45, Vector3(2.3, 2.1, 7.4), tint)
	kit.box(at + U * 1.95, Vector3(2.34, 0.8, 6.6), Color("26323e"))
	kit.box(at + U * 2.56, Vector3(2.1, 0.12, 7.0), Color("eceae2"))
	for z: float in [-2.3, 2.3]:
		kit.box(at + Vector3(0, 0.42, z), Vector3(2.36, 0.84, 0.84), Color("1b1d21"))


## Minibuses under a long roof, as in every town of the region.
static func make_bus_station(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("8f8a80"))
	Stone.walls(kit, Vector3(0, 0, -d * 0.5 + 5.0), w * 0.8, 8.0, 5.0, Color("dccdb0"), 4.0, 5.0)
	kit.box(Vector3(0, 5.3, 1.0), Vector3(w * 0.84, 0.4, 13.0), Color("c9b27c"), Stone.PLAIN, true)
	if not chunk.detailed:
		return
	for k in 6:
		kit.box(Vector3((k - 2.5) * w * 0.15, 2.6, 1.0), Vector3(0.4, 5.2, 0.4), Color("6b7f93"))
		kit.box(Vector3((k - 2.5) * w * 0.15, 5.06, 1.0), Vector3(3.0, 0.06, 0.4), Kit.GLOW, -1.5)
		if k != 2:
			_bus(kit, Vector3((k - 2.5) * w * 0.15 + 3.2, 0, 2.2), [Color("e6e0cf"), Color("d9a441"), Color("3f6f9a"), Color("b5533c")][k % 4])
	Signs.board(kit, chunk, Vector3(0, 6.6, 7.7), "bus", w * 0.42, 2.2, Signs.WHITE, Color("204f78"))
	for k in 3:
		Signs.board(kit, chunk, Vector3((k - 1) * w * 0.26, 4.3, -d * 0.5 + 9.3), ["zakho", "amedi", "akre"][k], 3.6, 0.9, Signs.GOLD, Color("20252e"))
		Stone.bench(kit, Vector3((k - 1) * w * 0.26, 0, -d * 0.5 + 10.2))
