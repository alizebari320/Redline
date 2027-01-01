extends RefCounted
## Shopping streets, offices, cafes and hotels.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const Stone = preload("res://world/stone.gd")
const U := Vector3.UP
const F := Vector3.BACK
const NAMES := ["CAFE", "RECORDS", "NOODLES", "BOOKS", "ARCADE", "PIZZA", "TAILOR", "MARKET", "OPTICS", "GALLERY", "HARDWARE", "DINER", "TOYS", "MUSIC", "PHARMACY", "SNEAKERS"]
const FACADES := [Color("d8c3a5"), Color("b86f52"), Color("c9ced2"), Color("9fb3b5"), Color("e2d9c8"), Color("a85f4b"), Color("8d9db3"), Color("d6a77a")]
const PAVE := Color("a7a49c")
const ENTRY := [Color("7f3b32"), Color("2f4d72"), Color("6b4a33"), Color("3b4148")]


static func _roof_gear(kit: Kit, at: Vector3, w: float, d: float) -> void:
	for k in kit.rng.randi_range(1, 3):
		var p := at + Vector3(kit.rng.randf_range(-0.3, 0.3) * w, 0.6, kit.rng.randf_range(-0.3, 0.25) * d)
		kit.box(p, Vector3(2.0, 1.2, 1.5), Color("9aa3a8"))
		kit.box(p + U * 0.66, Vector3(1.2, 0.12, 1.2), Color("5c6870"))
	if kit.rng.randf() < 0.4:
		kit.drum(at + Vector3(w * 0.28, 0.0, -d * 0.24), 1.3, 2.4, Color("8a6a52"))
		kit.drum(at + Vector3(w * 0.28, 2.4, -d * 0.24), 1.45, 0.9, Color("5b4a40"), 0.0, 0.05)


## A balcony on a wall at z: its floor and a solid rail on three sides.
static func _balcony(kit: Kit, x: float, y: float, z: float, w: float, tint: Color) -> void:
	var side := Vector3.RIGHT * w * 0.5
	var out := F * 1.1
	var at := Vector3(x, y, z)
	var rise := U * 1.05
	kit.quad(at - side + out, at - side + out + rise, at + side + out + rise, at + side + out, tint, Stone.PLAIN)
	kit.quad(at + side + out, at + side + out + rise, at + side + rise, at + side, tint.darkened(0.08), Stone.PLAIN)
	kit.quad(at - side, at - side + rise, at - side + out + rise, at - side + out, tint.darkened(0.08), Stone.PLAIN)
	kit.quad(at - side + out, at + side + out, at + side, at - side, tint.darkened(0.3), Stone.PLAIN)
	kit.quad(at - side + out + U * 0.15, at - side + U * 0.15, at + side + U * 0.15, at + side + out + U * 0.15, PAVE, Stone.PLAIN)


## What gives a shop front depth: corner piers, the door to the flats, and either
## balconies in front of the windows or stone courses under a raised gable.
static func _front(kit: Kit, w: float, z: float, floors: int, wall: Color, kind: float) -> void:
	var stone := wall.lightened(0.16)
	var high := 4.2 + floors * 3.3
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 0.4), high * 0.5, z + 0.05), Vector3(0.6, high, 0.4), stone, Stone.PLAIN)
	kit.box(Vector3(0, 4.3, z), Vector3(w - 0.3, 0.36, 0.3), stone, Stone.PLAIN)
	var door := Vector3((1.0 if kit.rng.randf() < 0.5 else -1.0) * (w * 0.5 - 1.7), 0, z)
	kit.box(door + U * 1.35, Vector3(1.6, 2.7, 0.3), stone, Stone.PLAIN)
	kit.quad(door + Vector3(-0.55, 0.1, 0.17), door + Vector3(-0.55, 2.4, 0.17), door + Vector3(0.55, 2.4, 0.17), door + Vector3(0.55, 0.1, 0.17), kit.pick(ENTRY), Stone.PLAIN)
	if kind == 2.0 or kit.rng.randf() < 0.4:
		# In line with the window bays that kit.block lays out.
		var bays := maxf(1.0, roundf((w - 0.2) / (3.8 if kind == 2.0 else 2.75)))
		var bay := (w - 0.2) / bays
		var rail := kit.pick([wall.darkened(0.28), stone, Color("4a5560")])
		for k in range(1, floors):
			for s: float in [-1.0, 1.0]:
				_balcony(kit, s * (bays * 0.5 - 1.5) * bay, 4.1 + k * 3.3, z, bay * 0.84, rail)
		return
	for k in range(1, floors):
		kit.box(Vector3(0, 4.2 + k * 3.3, z), Vector3(w - 0.3, 0.26, 0.24), stone, Stone.PLAIN)
	kit.box(Vector3(0, high + 1.0, z + 0.05), Vector3(w * 0.4, 0.9, 0.5), wall.darkened(0.1), Stone.PLAIN)
	kit.box(Vector3(0, high + 1.5, z + 0.05), Vector3(w * 0.42, 0.14, 0.64), stone, Stone.PLAIN)


static func _shop(kit: Kit, w: float, d: float, chunk, floors: int) -> void:
	var fine: bool = chunk.detailed
	var wall := kit.pick(FACADES)
	var kind: float = [3.0, 3.0, 2.0][kit.rng.randi_range(0, 2)]
	var bright := kit.pick([Kit.GOLD, Kit.ICE, Kit.CORAL, Color("9ee6a0"), Color("ffd9f0")])
	var title: String = NAMES[kit.rng.randi_range(0, NAMES.size() - 1)]
	B.slab(kit, w, d, PAVE)
	var bd := d - 2.6
	var base := Vector3(0, 0, -1.2)
	kit.block(base, w - 0.2, bd, 4.2, Color("4a4f59"), 4.0)
	kit.block(base + U * 4.2, w - 0.2, bd, floors * 3.3, wall, kind, 0.0, 3.3)
	var top := base + U * (4.2 + floors * 3.3)
	kit.box(top + U * 0.35, Vector3(w + 0.3, 0.7, bd + 0.5), wall.darkened(0.18))
	if not fine:
		return
	var z := bd * 0.5 - 1.2
	kit.sign_board(Vector3(0, 4.35, z + 0.3), F, w * 0.62, 1.15, title, bright)
	var strips := int(w / 2.0)
	var cloth := kit.pick([Color("c8503f"), Color("2f7a78"), Color("35597f"), Color("d59a3c")])
	for k in strips:
		var x := (k - strips * 0.5) * 2.0
		kit.quad(Vector3(x, 2.85, z + 1.8), Vector3(x, 3.55, z), Vector3(x + 2.0, 3.55, z), Vector3(x + 2.0, 2.85, z + 1.8), cloth if k % 2 else Color("efe9dc"))
	_roof_gear(kit, top + U * 0.7, w, bd)
	if kit.rng.randf() < 0.4:
		# A blade sign, readable along the street.
		var side := w * 0.42
		kit.box(Vector3(side, 7.2, z + 0.9), Vector3(0.3, 4.6, 1.3), Kit.INK)
		for s: float in [-1.0, 1.0]:
			kit.box(Vector3(side + s * 0.17, 7.2, z + 0.9), Vector3(0.04, 4.0, 0.7), bright, -1.5)
	if kit.rng.randf() < 0.5:
		kit.box(Vector3(-w * 0.3, 0.45, z + 2.0), Vector3(1.8, 0.12, 0.5), Kit.WOOD)
		kit.box(Vector3(-w * 0.3, 0.2, z + 2.0), Vector3(1.4, 0.4, 0.12), Kit.DARK)
	_front(kit, w, z, floors, wall, kind)


static func make_shops(kit: Kit, w: float, d: float, chunk) -> void:
	_shop(kit, w, d, chunk, kit.rng.randi_range(1, 4))


static func make_shops_wide(kit: Kit, w: float, d: float, chunk) -> void:
	_shop(kit, w, d, chunk, kit.rng.randi_range(2, 5))


static func make_office(kit: Kit, w: float, d: float, chunk) -> void:
	var glass := kit.pick([Color("416080"), Color("365678"), Color("386376"), Color("4e6a78")])
	var floors := kit.rng.randi_range(5, 11)
	B.slab(kit, w, d, PAVE)
	kit.block(Vector3(0, 0, -1), w - 5, d - 5, 4.6, Color("59616c"), 4.0)
	kit.block(Vector3(0, 4.6, -1), w - 4, d - 4, floors * 3.5, glass, 1.0, 1.6, 3.5)
	var top := Vector3(0, 4.6 + floors * 3.5, -1)
	kit.box(top + U * 0.4, Vector3(w - 6, 0.8, d - 6), Color("515d6b"))
	kit.box(top + U * 1.8, Vector3(w * 0.4, 2.6, d * 0.3), Color("6c7783"))
	if chunk.detailed:
		var z := (d - 4) * 0.5 - 1.0
		kit.sign_board(top + Vector3(0, -1.6, (d - 4) * 0.5 + 0.2), F, w * 0.5, 1.7, kit.word(["NOVA", "ORBIT", "VERTEX", "HELIO", "MERIDIAN", "ATLAS"]), Kit.ICE)
		kit.box(Vector3(0, 3.6, z + 1.2), Vector3(6, 0.2, 2.6), Color("c4cad0"))
		_roof_gear(kit, top + U * 0.8, w * 0.8, d * 0.8)
		for s: float in [-1.0, 1.0]:
			kit.box(Vector3(s * w * 0.36, 0.35, d * 0.5 - 1.2), Vector3(3.4, 0.7, 1.2), Color("8d9196"))
			B.plant(kit, chunk, "bush", Vector3(s * w * 0.36, 0.6, d * 0.5 - 1.2), 0.7)
			# Fins up the glass and posts under the canopy.
			kit.box(Vector3(s * w * 0.3, 4.6 + floors * 1.75, z + 0.15), Vector3(0.35, floors * 3.5, 0.6), glass.lightened(0.35), Stone.PLAIN)
			kit.box(Vector3(s * 2.7, 1.75, z + 2.2), Vector3(0.22, 3.5, 0.22), Color("c4cad0"))
		kit.box(Vector3(0, 1.5, z - 0.3), Vector3(3.4, 3.0, 0.5), Color("2a333c"), Stone.PLAIN)
		for s: float in [-0.8, 0.8]:
			kit.box(Vector3(s, 1.45, z - 0.02), Vector3(1.4, 2.6, 0.08), glass.lightened(0.15), 1.0)


static func make_plaza(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("b9b2a4"))
	B.plant(kit, chunk, "tree", Vector3(-w * 0.3, 0, -d * 0.25), 0.75)
	B.plant(kit, chunk, "tree", Vector3(w * 0.3, 0, -d * 0.25), 0.8)
	if chunk.detailed:
		kit.drum(Vector3(0, 0, 0), 2.6, 0.5, Color("cfc9bd"))
		kit.drum(Vector3(0, 0.5, 0), 2.2, 0.03, Color("4fb0c8"))
		kit.drum(Vector3(0, 0.5, 0), 0.4, 1.4, Color("cfc9bd"), 0.0, 0.7)
		for s: float in [-1.0, 1.0]:
			kit.box(Vector3(s * 4.6, 0.45, 1), Vector3(0.5, 0.12, 2.2), Kit.WOOD)
			kit.box(Vector3(s * 4.6, 0.2, 1), Vector3(0.14, 0.4, 1.8), Kit.DARK)


static func parasol(kit: Kit, at: Vector3, tint: Color, radius := 1.5) -> void:
	kit.box(at + U * 1.1, Vector3(0.07, 2.2, 0.07), Kit.WHITE)
	for i in 8:
		var a := Vector3(cos(TAU * i / 8), 0, -sin(TAU * i / 8)) * radius
		var b := Vector3(cos(TAU * (i + 1) / 8), 0, -sin(TAU * (i + 1) / 8)) * radius
		var c := tint if i % 2 else Color("f4efe4")
		kit.tri(at + a + U * 2.0, at + U * 2.6, at + b + U * 2.0, c)
		kit.tri(at + a + U * 2.0, at + b + U * 2.0, at + U * 2.5, c.darkened(0.3))


static func table(kit: Kit, at: Vector3) -> void:
	kit.drum(at + U * 0.7, 0.5, 0.06, Kit.WHITE, 0.0, -1.0, 8)
	kit.box(at + U * 0.35, Vector3(0.08, 0.7, 0.08), Kit.DARK)
	for s: float in [-0.85, 0.85]:
		kit.box(at + Vector3(s, 0.42, 0), Vector3(0.4, 0.06, 0.4), Color("d8a24c"))
		kit.box(at + Vector3(s, 0.2, 0), Vector3(0.3, 0.4, 0.3), Kit.DARK)
		kit.box(at + Vector3(s * 1.22, 0.7, 0), Vector3(0.05, 0.5, 0.4), Color("d8a24c"))


static func make_beach_bar(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Color("d3bd8c"))
	var thatch := Color("b08e54")
	kit.block(Vector3(0, 0, -3), 8.0, 6.0, 3.0, kit.pick([Color("2f8f9b"), Color("e0785a"), Color("f0c65a")]), 4.0)
	kit.hip(Vector3(0, 3.0, -3), 8.0, 6.0, 2.4, thatch, 1.4)
	B.plant(kit, chunk, "palm", Vector3(-w * 0.4, 0, -d * 0.3), 0.9)
	if chunk.detailed:
		kit.sign_board(Vector3(0, 3.6, 1.5), F, 6.4, 1.1, kit.word(["SURF", "TIKI", "LIMONE", "SHAKES", "TACOS"]), Kit.GOLD, Color("184a55"))
		var tint := kit.pick([Kit.CORAL, Color("2f9aa0"), Color("e6b93f")])
		for k in 3:
			var at := Vector3((k - 1) * 5.2, 0, 4.2 + (k % 2) * 1.6)
			parasol(kit, at + Vector3(0, 0, -0.9), tint)
			table(kit, at)


static func make_hotel(kit: Kit, w: float, d: float, chunk) -> void:
	var wall := kit.pick([Color("f0e6d6"), Color("e7d0bd"), Color("d5e3e4"), Color("eebfa4")])
	var accent := kit.pick([Kit.CORAL, Kit.ICE, Kit.GOLD])
	var floors := kit.rng.randi_range(5, 9)
	B.slab(kit, w, d, Color("bdb4a2"))
	kit.block(Vector3(0, 0, -2), w - 4, d - 8, 4.4, wall.darkened(0.2), 4.0)
	kit.block(Vector3(0, 4.4, -2.5), w - 6, d - 10, floors * 3.3, wall, 2.0, 0.0, 3.3)
	var top := Vector3(0, 4.4 + floors * 3.3, -2.5)
	kit.box(top + U * 0.3, Vector3(w - 5, 0.6, d - 9), wall.darkened(0.12))
	kit.block(top + Vector3(-w * 0.16, 0.6, 0), 9, 8, 3.4, wall, 1.0)
	var title: String = ["CORAL", "PALMS", "AZURE", "LAGUNA", "SANDS", "MIRAMAR"][kit.rng.randi_range(0, 5)]
	kit.sign_board(top + Vector3(w * 0.14, 2.0, 2.0), F, 12.0, 2.4, title, accent)
	B.plant(kit, chunk, "palm", Vector3(-w * 0.4, 0, d * 0.4), 1.0)
	B.plant(kit, chunk, "palm", Vector3(w * 0.4, 0, d * 0.4), 0.9)
	if chunk.detailed:
		var z := (d - 8) * 0.5 - 2.0
		kit.box(Vector3(0, 3.5, z + 2.4), Vector3(9, 0.3, 5), accent.darkened(0.3))
		kit.box(Vector3(0, 3.3, z + 2.4), Vector3(8.4, 0.06, 4.4), Kit.GLOW, -1.2)
		for s: float in [-4.0, 4.0]:
			kit.box(Vector3(s, 1.7, z + 4.5), Vector3(0.3, 3.4, 0.3), Kit.WHITE)
		kit.flat(Vector3(0, 0.03, z + 3.0), 7, 5.5, Color("8c3f3a"))
		# Two columns of balconies, in line with the window bays.
		var bays := maxf(1.0, roundf((w - 6.0) / 3.8))
		var bay := (w - 6.0) / bays
		for k in range(1, floors):
			for s: float in [-1.0, 1.0]:
				_balcony(kit, s * (bays * 0.5 - 1.5) * bay, 4.3 + k * 3.3, d * 0.5 - 7.5, bay * 0.84, wall.lightened(0.2))


## Paved ground for a stop of vehicles/service_stops.gd, which builds the rest.
static func make_forecourt(kit: Kit, w: float, d: float, _chunk) -> void:
	B.slab(kit, w, d, Color("7d8490"))


## A glass showroom with cars on the forecourt.
static func make_dealer(kit: Kit, w: float, d: float, chunk) -> void:
	var accent := kit.pick([Kit.CORAL, Kit.ICE])
	B.slab(kit, w, d, Color("b9bcbd"))
	kit.block(Vector3(0, 0, -d * 0.2), w * 0.86, d * 0.5, 5.2, Color("e9ebeb"), 4.0)
	kit.block(Vector3(w * 0.27, 0, -d * 0.32), w * 0.3, d * 0.28, 7.4, Color("3a4552"), 5.0)
	var face := -d * 0.2 + d * 0.25
	kit.box(Vector3(0, 5.5, -d * 0.2 + 0.6), Vector3(w * 0.92, 0.6, d * 0.58), Color("f3f4f3"))
	kit.box(Vector3(0, 5.5, face + 1.95), Vector3(w * 0.92, 0.22, 0.1), accent, -1.4)
	if not chunk.detailed:
		return
	kit.sign_board(Vector3(-w * 0.18, 6.9, face + 0.4), F, 13.0, 2.0, "ALPHA CARS", accent)
	for k in 5:
		var x := (k - 2) * w * 0.17
		kit.flat(Vector3(x, 0.17, d * 0.3), 3.0, 5.6, Color("8f9698"))
		_forecourt_car(kit, Vector3(x, 0.17, d * 0.3), [Kit.CORAL, Color("2e5e92"), Color("e6e4dc"), Color("d9a32c"), Color("37424d")][(k + int(w)) % 5])
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * w * 0.47, 3.0, d * 0.42), Vector3(0.14, 6.0, 0.14), Kit.INK)
		kit.box(Vector3(s * w * 0.47 - s * 0.7, 4.7, d * 0.42), Vector3(1.3, 2.4, 0.05), accent)


static func _forecourt_car(kit: Kit, at: Vector3, tint: Color) -> void:
	kit.box(at + Vector3(0, 0.62, 0), Vector3(1.86, 0.62, 4.4), tint)
	kit.box(at + Vector3(0, 1.14, -0.25), Vector3(1.6, 0.5, 2.1), Color("1f2a35"))
	kit.box(at + Vector3(0, 1.42, -0.25), Vector3(1.5, 0.08, 1.6), tint)
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.35, 1.35]:
			kit.box(at + Vector3(s * 0.88, 0.33, z), Vector3(0.24, 0.66, 0.66), Color("16191d"))


static func make_parking_sign(kit: Kit, _w: float, _d: float, chunk) -> void:
	kit.box(Vector3(0, 2.6, 0), Vector3(0.3, 5.2, 0.3), Kit.INK, 0.0, true)
	kit.box(Vector3(0, 5.9, 0), Vector3(2.6, 2.6, 0.3), Color("1f5fae"))
	if chunk.detailed:
		kit.text(Vector3(0, 5.95, 0.17), F, 1.6, "P", Color("ffffff"))
		kit.sign_board(Vector3(0, 4.05, 0.1), F, 3.0, 0.8, "240", Kit.ICE)
