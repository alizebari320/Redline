extends RefCounted
## Finds the builder for a plot. Every builder makes the massing first and adds
## detail only for nearby squares, so both levels show the same building.

const Homes = preload("res://world/homes.gd")
const Shops = preload("res://world/shops.gd")
const Works = preload("res://world/works.gd")
const Sights = preload("res://world/sights.gd")
const Rural = preload("res://world/rural.gd")
const Bazaar = preload("res://world/bazaar.gd")
const Oldtown = preload("res://world/oldtown.gd")
const Shorefront = preload("res://world/shorefront.gd")
const Newtown = preload("res://world/newtown.gd")
const Kit = preload("res://world/kit.gd")

static var _makers: Dictionary[String, Callable] = {}


## Call once on the main thread before any worker builds.
static func prepare() -> void:
	if not _makers.is_empty():
		return
	for script: GDScript in [Homes, Shops, Works, Sights, Rural, Bazaar, Oldtown, Shorefront, Newtown]:
		var maker = script.new()
		for method: Dictionary in maker.get_method_list():
			if String(method.name).begins_with("make_"):
				_makers[String(method.name).substr(5)] = Callable(script, method.name)


static func known(kind: String) -> bool:
	return _makers.has(kind)


static func build(kit: Kit, lot, chunk) -> void:
	if _makers.has(lot.kind):
		_makers[lot.kind].call(kit, lot.half.x * 2.0, lot.half.y * 2.0, chunk)


## A tree or lamp standing on the plot, in its local coordinates.
static func plant(kit: Kit, chunk, kind: String, local: Vector3, size := 1.0) -> void:
	if chunk.detailed:
		var p := kit.at * local
		chunk.add(kind, p, kit.rng.randf() * TAU, Vector3(size, size, size))
	elif kind in ["tree", "palm", "pine", "birch"]:
		chunk.add("far_pine" if kind == "pine" else "far_tree", kit.at * local, 0.0, Vector3(size, size, size))


## The same place on the plot, but at the level of the ground there. For loose things
## on a plot without a slab.
static func settle(kit: Kit, chunk, local: Vector3) -> Vector3:
	var p := kit.at * local
	return local + Vector3.UP * (chunk.terrain.height(Vector2(p.x, p.z)) - kit.at.origin.y)


## A plot surface that reaches down to sloping ground.
static func slab(kit: Kit, w: float, d: float, tint: Color, rise := 0.0) -> void:
	kit.box(Vector3(0, rise - 1.75, 0), Vector3(w, 3.5, d), tint)
