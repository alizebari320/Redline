extends RefCounted
## Open-air places of Badinan Coast: the corniche along the river, the sea promenade,
## the harbour, viewpoints, the works of the dam and the boards beside the roads.

const Kit = preload("res://world/kit.gd")
const B = preload("res://world/buildings.gd")
const Stone = preload("res://world/stone.gd")
const Signs = preload("res://world/signs.gd")
const Sights = preload("res://world/sights.gd")
const Land = preload("res://world/coast_land.gd")
const U := Vector3.UP
const F := Vector3.BACK
const R := Vector3.RIGHT


static func _lamp(kit: Kit, at: Vector3, h := 3.6) -> void:
	kit.box(at + U * h * 0.5, Vector3(0.14, h, 0.14), Kit.DARK)
	kit.box(at + U * (h + 0.2), Vector3(0.5, 0.5, 0.5), Kit.GLOW, -2.0)
	kit.box(at + U * (h + 0.52), Vector3(0.7, 0.12, 0.7), Kit.DARK)


static func _rail(kit: Kit, a: Vector3, b: Vector3) -> void:
	var n := maxi(1, int(a.distance_to(b) / 4.0))
	kit.beam(a + U * 1.05, b + U * 1.05, 0.12, Color("e9e4d6"))
	kit.beam(a + U * 0.55, b + U * 0.55, 0.08, Color("e9e4d6"))
	for k in n + 1:
		kit.box(a.lerp(b, float(k) / n) + U * 0.55, Vector3(0.16, 1.1, 0.16), Color("d8cba8"), Stone.PLAIN)


## Riverside park: a paved walk above the quay, lawns, benches under trees. Local -Z
## is the river, and the quay wall reaches below its water.
static func _park(kit: Kit, w: float, d: float, chunk, tea: bool) -> void:
	kit.box(Vector3(0, -5.0, 0), Vector3(w, 10.0, d), Color("c9b995"), Stone.PLAIN)
	for s: float in [-1.0, 1.0]:
		kit.flat(Vector3(s * w * 0.25, 0.05, d * 0.14), w * 0.4, d * 0.5, Color("6f9455"))
		B.plant(kit, chunk, "tree", Vector3(s * w * 0.3, 0, d * 0.28), 0.95)
		B.plant(kit, chunk, "tree", Vector3(s * w * 0.12, 0, d * 0.02), 0.75)
		B.plant(kit, chunk, "palm", Vector3(s * w * 0.42, 0, -d * 0.28), 0.9)
	if not chunk.detailed:
		return
	kit.box(Vector3(0, 0.2, -d * 0.5 + 0.3), Vector3(w, 0.5, 0.6), Color("d8cba8"), Stone.PLAIN)
	_rail(kit, Vector3(-w * 0.5 + 0.2, 0.4, -d * 0.5 + 0.3), Vector3(w * 0.5 - 0.2, 0.4, -d * 0.5 + 0.3))
	for k in 3:
		var x := (k - 1) * w * 0.32
		_lamp(kit, Vector3(x + w * 0.08, 0, -d * 0.5 + 2.2))
		Stone.bench(kit, Vector3(x - w * 0.05, 0, -d * 0.5 + 3.4), PI)
		kit.box(Vector3(x, 0.03, -d * 0.24), Vector3(w * 0.3, 0.06, 0.25), Color("2f8f9b"), Stone.PLAIN)
	if tea:
		for k in 8:
			Stone.tea_table(kit, Vector3((k % 4 - 1.5) * 5.4, 0, -d * 0.33 + (k / 4) * 4.2))
		for k in 3:
			var x := (k - 1) * 7.6
			kit.box(Vector3(x, 1.5, -d * 0.24), Vector3(0.14, 3.0, 0.14), Kit.WOOD)
			for s: float in [-1.0, 1.0]:
				var a := Vector3(x - 3.3, 2.5, -d * 0.24 + s * 3.3)
				var b := Vector3(x + 3.3, 2.5, -d * 0.24 + s * 3.3)
				var top := Vector3(x, 3.5, -d * 0.24)
				if s > 0.0: kit.tri(a, top, b, Stone.CLOTH[k], Stone.PLAIN)
				else: kit.tri(b, top, a, Stone.CLOTH[k], Stone.PLAIN)
				var e := Vector3(x + s * 3.3, 2.5, -d * 0.24 + 3.3)
				var g := Vector3(x + s * 3.3, 2.5, -d * 0.24 - 3.3)
				if s > 0.0: kit.tri(e, top, g, Color("f1ebdd"), Stone.PLAIN)
				else: kit.tri(g, top, e, Color("f1ebdd"), Stone.PLAIN)
		Stone.walls(kit, Vector3(w * 0.3, 0, d * 0.16), 11.0, 7.0, 3.8, Color("d2c19c"), 4.0)
		kit.box(Vector3(w * 0.3, 4.0, d * 0.16), Vector3(12.0, 0.4, 8.0), Color("8c4a36"), Stone.PLAIN)
		Signs.board(kit, chunk, Vector3(w * 0.3, 4.9, d * 0.16 + 3.9), "tea2", 8.6, 1.4, Signs.GOLD, Color("5a3a1e"))
		var stand := kit.at
		kit.at = stand * Transform3D(Basis(U, PI), Vector3(w * 0.3, 4.9, d * 0.16 - 3.9))
		Signs.board(kit, chunk, Vector3.ZERO, "tea2", 8.6, 1.4, Signs.GOLD, Color("5a3a1e"))
		kit.at = stand
	else:
		Signs.slab(kit, chunk, Vector3(0, 2.4, d * 0.5 - 0.6), "park", 6.0, 1.2, Signs.WHITE, Color("1f5a52"))
		for s: float in [-2.6, 2.6]:
			kit.box(Vector3(s, 0.95, d * 0.5 - 0.75), Vector3(0.3, 1.9, 0.3), Color("c8b48d"), Stone.PLAIN)


static func make_corniche(kit: Kit, w: float, d: float, chunk) -> void:
	_park(kit, w, d, chunk, false)


static func make_corniche_tea(kit: Kit, w: float, d: float, chunk) -> void:
	_park(kit, w, d, chunk, true)


## Sea front: a walk with palms, kiosks and a low wall; local -Z is the beach.
static func make_promenade(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(Vector3(0, -2.4, 0), Vector3(w, 4.8, d), Color("d2c3a0"), Stone.PLAIN)
	for k in 4:
		B.plant(kit, chunk, "palm", Vector3((k - 1.5) * w * 0.25, 0, d * 0.24), 0.9 + 0.1 * (k % 2))
	if not chunk.detailed:
		return
	kit.box(Vector3(0, 0.35, -d * 0.5 + 0.3), Vector3(w, 0.7, 0.6), Color("e9e0c8"), Stone.PLAIN)
	for k in 8:
		kit.box(Vector3((k - 3.5) * w * 0.125, 0.02, -d * 0.12), Vector3(w * 0.06, 0.05, d * 0.3), Color("b9a57e"), Stone.PLAIN)
	for k in 3:
		_lamp(kit, Vector3((k - 1) * w * 0.33, 0, -d * 0.5 + 1.6), 4.2)
		Stone.bench(kit, Vector3((k - 1) * w * 0.33 + 4.0, 0, -d * 0.5 + 2.0), PI)
	var key: String = ["ice", "juice", "boats", "fish", "cafe"][kit.rng.randi_range(0, 4)]
	var at := Vector3(w * 0.16, 0, d * 0.16)
	kit.box(at + U * 1.3, Vector3(4.6, 2.6, 3.0), Color("e9e4d6"), Stone.PLAIN)
	kit.box(at + Vector3(0, 1.75, 1.52), Vector3(3.8, 1.1, 0.06), Kit.GLOW, -1.1)
	kit.at = kit.at * Transform3D(Basis.IDENTITY, at)
	Stone.awning(kit, 0, 1.5, 4.8, 3.2, 1.6, kit.pick(Stone.CLOTH))
	Signs.board(kit, chunk, Vector3(0, 3.5, 1.7), key, 4.8, 1.1, Signs.WHITE, Color("1f5a6a"))
	kit.at = kit.at * Transform3D(Basis.IDENTITY, -at)


## Fishing boats at a stone quay; at sea level, local +Z towards the land.
static func make_fishing_quay(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(Vector3(0, -1.2, d * 0.5 - 4.0), Vector3(w, 5.4, 8.0), Color("b7aa8c"), Stone.PLAIN)
	for s: float in [-0.34, 0.0, 0.34]:
		kit.box(Vector3(s * w, 1.0, -2.0), Vector3(2.6, 0.4, d - 12.0), Color("a98a64"))
		for k in 2:
			for side: float in [-1.0, 1.0]:
				if kit.rng.randf() < 0.85:
					Sights.boat(kit, Vector3(s * w + side * 4.3, 0, -d * 0.3 + k * 11.5), PI * (0.0 if k else 1.0), kit.rng.randf() < 0.3)
		if chunk.detailed:
			for k in 5:
				kit.box(Vector3(s * w, -1.5, d * 0.24 - k * d * 0.16), Vector3(0.4, 5.0, 0.4), Color("6d5842"))
	if not chunk.detailed:
		return
	for k in 6:
		Stone.crates(kit, Vector3((k - 2.5) * w * 0.15, 1.5, d * 0.5 - 2.2), 2)
	for k in 3:
		_lamp(kit, Vector3((k - 1) * w * 0.4, 1.5, d * 0.5 - 6.8))
	Signs.slab(kit, chunk, Vector3(0, 5.4, d * 0.5 - 0.5), "harbour", 9.0, 1.7, Signs.WHITE, Color("1f5a6a"))
	for s: float in [-3.8, 3.8]:
		kit.box(Vector3(s, 3.2, d * 0.5 - 0.7), Vector3(0.35, 3.6, 0.35), Color("c8b48d"), Stone.PLAIN)


## The fish market hall behind the quay.
static func make_fish_hall(kit: Kit, w: float, d: float, chunk) -> void:
	B.slab(kit, w, d, Stone.PAVING)
	Stone.walls(kit, Vector3(0, 0, -1.5), w - 2.0, d - 5.0, 5.4, Color("d9cdb0"), 4.0, 5.4)
	kit.gable(Vector3(0, 5.4, -1.5), w - 2.0, d - 5.0, 2.6, Color("37788a"), Color("d9cdb0"), 0.8)
	if not chunk.detailed:
		return
	var z := (d - 5.0) * 0.5 - 1.5
	Stone.awning(kit, 0, z + 0.1, w - 4.0, 4.0, 2.2, Color("2f7a78"))
	Signs.board(kit, chunk, Vector3(0, 4.9, z + 0.3), "fish", w * 0.4, 1.4, Signs.WHITE, Color("204f78"))
	Stone.crates(kit, Vector3(0, 0, z + 1.4), 8, 1.3)


## Shelter with low walls and seats at a viewpoint; the board faces the car park.
static func _view(kit: Kit, w: float, d: float, chunk, key: String) -> void:
	var stone := Color("c8b48d")
	Stone.base(kit, w, d, Color("b9a884"))
	kit.box(U * -11.0, Vector3(w - 1.6, 10.0, d - 1.6), Color("a89878"), Stone.PLAIN) # where the slope falls away
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			kit.box(Vector3(s * 4.0, 1.7, t * 3.0 - d * 0.12), Vector3(0.7, 3.4, 0.7), stone, Stone.PLAIN)
	kit.hip(Vector3(0, 3.4, -d * 0.12), 9.0, 7.0, 2.2, Color("9a5a40"), 0.9)
	if not chunk.detailed:
		return
	kit.box(Vector3(0, 0.5, -d * 0.5 + 0.3), Vector3(w, 1.0, 0.6), stone.lightened(0.06), Stone.PLAIN)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (w * 0.5 - 0.3), 0.5, -d * 0.1), Vector3(0.6, 1.0, d * 0.8), stone, Stone.PLAIN)
		Stone.bench(kit, Vector3(s * w * 0.34, 0, -d * 0.34), PI)
		kit.box(Vector3(s * w * 0.34, 1.1, -d * 0.5 + 1.0), Vector3(0.16, 2.2 * 0.5, 0.16), Kit.DARK)
		kit.box(Vector3(s * w * 0.34, 1.75, -d * 0.5 + 0.9), Vector3(0.36, 0.3, 0.7), Kit.CORAL)
	Stone.tea_table(kit, Vector3(0, 0, -d * 0.12))
	kit.box(Vector3(0, 3.2, -d * 0.12), Vector3(0.5, 0.3, 0.5), Kit.GLOW, -2.0)
	Signs.board(kit, chunk, Vector3(0, 3.9, -d * 0.12 + 4.5), key, 7.4, 1.5, Signs.GOLD, Color("3b2c1d"))


static func make_view_zawa(kit: Kit, w: float, d: float, chunk) -> void:
	_view(kit, w, d, chunk, "zawa")


static func make_view_dam(kit: Kit, w: float, d: float, chunk) -> void:
	_view(kit, w, d, chunk, "dam")


static func make_view_gorge(kit: Kit, w: float, d: float, chunk) -> void:
	_view(kit, w, d, chunk, "sulav")


## The intake tower in the reservoir, and the water itself.
static func make_intake(kit: Kit, w: float, _d: float, chunk) -> void:
	kit.drum(U * -16.0, w * 0.5, 23.0, Color("c3c1b6"), Stone.PLAIN, w * 0.44, 12 if chunk.detailed else 7)
	kit.drum(U * 7.0, w * 0.56, 0.6, Color("dedace"), Stone.PLAIN, -1.0, 12 if chunk.detailed else 7)
	kit.drum(U * 7.6, w * 0.36, 3.0, Color("d2cdbd"), Stone.PLAIN, -1.0, 8, false)
	kit.drum(U * 10.6, w * 0.46, 1.8, Color("9a5a40"), Stone.PLAIN, 0.1, 8, false)


## The water behind the dam: one shared mesh, see world/props.gd.
static func make_reservoir(_kit: Kit, _w: float, _d: float, chunk) -> void:
	chunk.add("reservoir", Vector3(Land.LAKE[0].x, Land.LAKE_LEVEL, Land.LAKE[0].y), 0.0)


## The built face of the dam over the slope that world/coast_land.gd shapes: bands of
## stone with walks between them, a spillway and the power house at its foot. The
## hillsides on both ends hide what reaches into them. Local -Z is downstream.
static func make_dam(kit: Kit, w: float, d: float, chunk) -> void:
	const FALL := 0.56 # as in coast_land.gd
	var fine: bool = chunk.detailed
	var bands := 6
	var stone := Color("cfc8b4")
	for k in bands:
		var z0 := d * (0.5 - float(k) / bands)
		var z1 := d * (0.5 - float(k + 1) / bands)
		var y0 := 1.3 - (d * 0.5 - z0) * FALL
		var y1 := 1.3 - (d * 0.5 - z1) * FALL
		var x := R * w * 0.5
		var walk := 2.4
		kit.quad(Vector3(0, y1, z1) + x, Vector3(0, y0 - 1.0, z0 - walk) + x, Vector3(0, y0 - 1.0, z0 - walk) - x, Vector3(0, y1, z1) - x, stone.darkened(0.05 * (k % 2)), Stone.PLAIN)
		if fine and k > 0:
			kit.quad(Vector3(0, y0 - 1.0, z0 - walk) + x, Vector3(0, y0 + 0.1, z0) + x, Vector3(0, y0 + 0.1, z0) - x, Vector3(0, y0 - 1.0, z0 - walk) - x, Color("a59c86"), Stone.PLAIN)
			kit.box(Vector3(0, y0 - 0.5, z0 - walk), Vector3(w, 1.0, 0.35), stone.lightened(0.12), Stone.PLAIN)
	# The spillway.
	var chute := w * 0.195 # above the river, which starts left of the middle
	var steps := 12 if fine else 3
	for k in steps:
		var z0 := d * (0.5 - float(k) / steps)
		var z1 := d * (0.5 - float(k + 1) / steps)
		var y0 := 2.0 - (d * 0.5 - z0) * FALL
		var y1 := 2.0 - (d * 0.5 - z1) * FALL
		kit.quad(Vector3(chute + 5.5, y1, z1), Vector3(chute + 5.5, y0, z0), Vector3(chute - 5.5, y0, z0), Vector3(chute - 5.5, y1, z1), Color("d5eef2") if k % 2 else Color("9fd0de"), Stone.PLAIN)
	var top := Vector3(chute, 2.2, d * 0.5)
	var foot := Vector3(chute, 2.2 - d * FALL, -d * 0.5)
	for s: float in [-6.1, 6.1]:
		kit.beam(top + R * s, foot + R * s, 1.9, Color("dcd6c4"), Stone.PLAIN)
	# The power house and its name.
	var base := Vector3(-w * 0.03, 2.0 - d * 0.9 * FALL, -d * 0.4)
	Stone.walls(kit, base - U * 8.0, 46.0, 13.0, 19.0, Color("e0d9c5"), 3.0, 9.5, 5.0)
	kit.box(base + U * 11.3, Vector3(48.0, 0.8, 15.0), Color("9a5a40"), Stone.PLAIN)
	if not fine:
		return
	var stand := kit.at
	kit.at = stand * Transform3D(Basis(U, PI), base + Vector3(0, 9.0, -6.6))
	Signs.board(kit, chunk, Vector3.ZERO, "dam", 26.0, 3.6, Signs.WHITE, Color("1f5a6a"))
	kit.at = stand
	for k in 5:
		kit.box(base + Vector3((k - 2) * 9.0, -1.0, -7.2), Vector3(4.0, 0.6, 1.6), Kit.GLOW, -1.2)


# --- Boards beside the road ---------------------------------------------------

## Two posts and up to three names with arrows. A lot of this kind carries its texts
## in world/coast.gd; the seed of the plot is the index there.
static func make_road_sign(kit: Kit, w: float, _d: float, chunk) -> void:
	if not chunk.detailed:
		return
	var rows: Array = preload("res://world/coast.gd").board_at(Vector2(kit.at.origin.x, kit.at.origin.z))
	var high := 1.25 * rows.size() + 0.4
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * w * 0.36, 1.4 + high * 0.5 - 1.0, -0.2), Vector3(0.16, 4.8 + high, 0.16), Color("8d949c"))
	kit.box(Vector3(0, 2.6 + high * 0.5, 0), Vector3(w + 0.16, high + 0.16, 0.1), Color("eceff0"))
	kit.box(Vector3(0, 2.6 + high * 0.5, 0.03), Vector3(w, high, 0.1), Color("1e6a4a") if rows.size() > 1 else Color("22507f"))
	for k in rows.size():
		var y := 2.6 + high - 0.2 - (k + 0.5) * 1.25
		var way: int = rows[k][1]
		Signs.put(kit, chunk, Vector3(-0.45 if way < 2 else 0.0, y, 0.12), rows[k][0], w - 2.1 if way < 2 else w - 0.8, 0.95)
		if way < 2: # -1 left, 0 ahead, 1 right
			var stand := kit.at
			kit.at = stand * Transform3D(Basis(Vector3.BACK, -PI * 0.5 * way), Vector3(w * 0.5 - 0.75, y, 0.1))
			kit.box(Vector3(0, -0.12, 0), Vector3(0.14, 0.5, 0.02), Kit.WHITE)
			kit.tri(Vector3(-0.3, 0.1, 0.01), Vector3(0, 0.48, 0.01), Vector3(0.3, 0.1, 0.01), Kit.WHITE)
			kit.at = stand


## The arch of welcome over the road into town: two posts, each on its own plot. The
## first also carries the beam, which reaches "SPAN" metres along its local +Z.
const SPAN := 36.0


static func _post(kit: Kit, w: float) -> void:
	kit.box(U * 4.0, Vector3(w, 13.0, w), Color("d3c298"), Stone.PLAIN)
	kit.box(U * 10.8, Vector3(w + 0.5, 0.8, w + 0.5), Color("e2d6b4"), Stone.PLAIN)
	Stone.dome(kit, U * 11.2, w * 0.58, 1.9, Stone.TURQUOISE, 8, 3, 0.2)


static func make_welcome_post(kit: Kit, w: float, _d: float, _chunk) -> void:
	_post(kit, w)


static func make_welcome_arch(kit: Kit, w: float, _d: float, chunk) -> void:
	_post(kit, w)
	kit.box(Vector3(0, 9.1, SPAN * 0.5), Vector3(1.2, 2.3, SPAN - w), Color("dacba4"), Stone.PLAIN, true)
	if not chunk.detailed:
		return
	for s: float in [-1.0, 1.0]:
		var stand := kit.at
		kit.at = stand * Transform3D(Basis(U, s * PI * 0.5), Vector3(s * 0.64, 9.1, SPAN * 0.5))
		Signs.board(kit, chunk, Vector3.ZERO, "goodbye" if s > 0.0 else "welcome_to", 17.0, 2.1, Signs.GOLD, Color("1d4f57"))
		kit.box(Vector3(0, -1.3, 0.1), Vector3(20.0, 0.12, 0.3), Kit.GLOW, -1.6)
		kit.at = stand


## A post at a street corner with the names of both streets.
static func make_street_plate(kit: Kit, _w: float, _d: float, chunk) -> void:
	if not chunk.detailed:
		return
	kit.box(U * 1.5, Vector3(0.12, 3.4, 0.12), Color("59636e"))
	var names: Array = preload("res://world/coast.gd").board_at(Vector2(kit.at.origin.x, kit.at.origin.z))
	for k in names.size():
		for turn in 2:
			var stand := kit.at
			kit.at = stand * Transform3D(Basis(U, names[k][1] + PI * turn), U * (2.95 - 0.5 * k))
			if turn == 0:
				kit.box(Vector3.ZERO, Vector3(2.3, 0.44, 0.08), Color("204f78"))
			Signs.put(kit, chunk, Vector3(0, 0, 0.07), names[k][0], 2.1, 0.38)
			kit.at = stand


## A stone by the road into town. Its text is one of the streamer's few labels, which
## shape their letters at run time and so are sharper from close by.
static func make_welcome_stone(kit: Kit, w: float, d: float, chunk) -> void:
	kit.box(U * 0.3, Vector3(w, 1.6, d), Color("b9a884"), Stone.PLAIN)
	kit.box(U * 2.2, Vector3(w - 0.8, 2.6, d * 0.5), Color("1d4f57"), Stone.PLAIN)
	kit.box(U * 3.6, Vector3(w - 0.4, 0.3, d * 0.6), Color("d8b46a"), Stone.PLAIN)
	if chunk.detailed:
		for s: float in [-1.0, 1.0]:
			B.plant(kit, chunk, "bush", Vector3(s * w * 0.4, 1.0, d * 0.34), 0.55)
		chunk.signs.append([kit.at.translated_local(Vector3(0, 2.2, d * 0.25 + 0.06)), Signs.text("welcome"), Kit.GOLD])


## Ground and name board of the service stops, which vehicles/service_stops.gd builds.
static func _stop(kit: Kit, w: float, d: float, chunk, key: String, high: float) -> void:
	B.slab(kit, w, d, Color("8f897d"))
	Signs.slab(kit, chunk, Vector3(0, high, d * 0.5 + 2.6), key, 9.0, 1.5, Signs.WHITE, Color("1f5a52"))


static func make_coast_fuel(kit: Kit, w: float, d: float, chunk) -> void:
	_stop(kit, w, d, chunk, "fuel", 6.1)


static func make_coast_repair(kit: Kit, w: float, d: float, chunk) -> void:
	_stop(kit, w, d, chunk, "garage", 6.2)
