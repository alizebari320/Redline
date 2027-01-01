extends RefCounted
## The fleet: every catalog car builds, fits its description, performs within
## its class, bends and lights up like the others, and can be driven.

const Catalog = preload("res://vehicles/catalog.gd")
const Cars = preload("res://cars.gd")
const Dress = preload("res://vehicles/customization.gd")
const Designs = preload("res://vehicles/bodies/designs.gd")
const Kit = preload("res://vehicles/bodies/kit.gd")
const Imported = preload("res://vehicles/bodies/imported.gd")
const Ratings = preload("res://vehicles/performance.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const DamageMesh = preload("res://vehicles/damage_mesh.gd")
const Panels = preload("res://car_mesh.gd")
## Slowest and quickest acceptable figures: top km/h, 0-100 s.
const CLASS_LIMITS := {"economy": [170, 215, 3.9, 6.0], "sport": [200, 260, 2.4, 4.5], "muscle": [235, 275, 2.6, 5.0], "rally": [205, 235, 2.0, 3.6], "luxury": [240, 270, 2.4, 4.0],
	"suv": [235, 265, 2.0, 3.4], "utility": [165, 215, 3.4, 6.5], "electric": [225, 260, 2.0, 3.4], "track": [215, 250, 2.0, 3.2], "super": [270, 300, 2.0, 3.4], "hyper": [285, 340, 1.5, 2.6]}

var t


func run(harness) -> void:
	t = harness
	_catalog()
	for id in Catalog.size(): _body(id)
	_damage()
	_figures()
	for id in Catalog.size(): _drive(id)
	await t.process_frame


func _catalog() -> void:
	t._check(Catalog.size() >= 15, "at least fifteen cars")
	t._check(Catalog.DATA.slice(0, 5).map(func(d): return d.id) == ["kairo_s1", "tempest_rs", "vanta_gt", "mistral_x", "solstice_r"], "the first five cars keep their place")
	var ids := {}
	var models := {}
	for entry: Dictionary in Catalog.DATA:
		ids[entry.id] = true
		models[entry.model] = true
	t._check(ids.size() == Catalog.size() and models.size() == Catalog.size(), "every car has its own id and body")
	t._check(ids.has_all(["minnow_pico", "aldine_vela", "brannock_maul", "nordvik_skar", "terrax_bastion", "harrow_packhorse", "lumen_arc", "castellan_meridian", "dobbin_haul",
		"fennick_splinter", "auriga_nocturne", "veldt_kestrel", "cinder_vesper"]), "every id of an older save still has a car")
	var titles := {}
	for entry: Dictionary in Catalog.DATA: titles[entry.title] = true
	t._check(titles.size() == Catalog.size(), "every car has its own name")
	for key: String in Catalog.CLASSES: t._check(not Catalog.in_class(key).is_empty(), "class %s has a car" % key)


func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	for part in root.find_children("*", "MeshInstance3D", true, false):
		if part.name == "Shadow" or part.mesh is PlaneMesh: continue
		for s in part.mesh.get_surface_count():
			var arrays: Array = part.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var tags: Variant = arrays[Mesh.ARRAY_TEX_UV]
			for i in points.size():
				if tags and tags[i].x > 9.5: continue # nitro flames, folded away
				var p: Vector3 = part.global_transform * points[i]
				out = AABB(p, Vector3.ONE * 0.0001) if not out.has_surface() else out.expand(p)
	return out


func _body(id: int) -> void:
	var name: String = Catalog.DATA[id].id
	var spec = Catalog.spec(id)
	for detail: bool in [true, false]:
		var car: Node3D = Cars.build(Cars.model(id), Color.WHITE, 0, false, detail)
		t.root.add_child(car)
		var box := _bounds(car)
		t._check(box.is_finite() and absf(box.size.z * 0.5 - spec.half_length) < 0.26 and absf(box.get_center().z) < 0.25, "%s length %.2f fits its contact box (detail %s)" % [name, box.size.z, detail])
		t._check(box.size.x * 0.5 > spec.half_width - 0.1 and box.size.x * 0.5 < spec.half_width + 0.28 and box.size.y > 0.75 and box.size.y < 2.6, "%s width %.2f height %.2f" % [name, box.size.x, box.size.y])
		var triangles := 0
		for part in car.find_children("*", "MeshInstance3D", true, false):
			for s in part.mesh.get_surface_count():
				var index: Variant = part.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
				if index is PackedInt32Array: triangles += index.size() / 3
		t._check(triangles > 300 and triangles < (16000 if detail else 7000), "%s has %d triangles (detail %s)" % [name, triangles, detail])
		if detail:
			t._check(car.wheels.size() == 4, name + " has four wheels")
			var grounded: bool = car.wheels.all(func(w): return absf(w.global_transform.origin.y - spec.wheel_radius) < 0.03)
			var base: float = absf(car.wheels[0].position.z - car.wheels[2].position.z)
			t._check(grounded and absf(base - spec.wheelbase) < 0.15, "%s wheels stand on the road, base %.2f" % [name, base])
			_lamps(name, car.shell.mesh)
		_picture(name, Cars.model(id), car)
		car.free()
	var dash: Node3D = Dress.cockpit(id, {})
	t._check(dash.find_children("*", "MeshInstance3D", true, false).size() > 0, name + " has a dashboard")
	dash.free()


## A car of the series looks up its badges, lamps and dials in one shared picture, others in none.
func _picture(name: String, model: int, car: Node3D) -> void:
	var series: bool = Imported.DATA.get(model, {}).get("series", false)
	t._check((car.finish.get_shader_parameter("skin") is Texture2D) == series, "%s has the right picture" % name)
	if not series: return
	for mesh: Mesh in [car.shell.mesh, car.wheels[0].mesh if not car.wheels.is_empty() else car.shell.mesh]:
		for s in mesh.get_surface_count():
			var places: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV2]
			var inside: bool = places is PackedVector2Array and Array(places).all(func(p): return p.x >= -0.001 and p.x <= 1.001 and p.y >= -0.001 and p.y <= 1.001)
			t._check(inside, "%s looks up every corner of surface %d in the picture" % [name, s])


## vehicles/lights.gd cuts its lamps out of these panels, on both sides of the car.
func _lamps(name: String, mesh: Mesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var found := {}
	for i in points.size():
		var tag := roundi(tags[i].x)
		if tag == Panels.HEAD and points[i].z < 0.0: found["head%d" % signf(points[i].x)] = true
		if tag == Panels.TAIL and points[i].z > 0.0: found["tail%d" % signf(points[i].x)] = true
	for key in ["head1", "head-1", "tail1", "tail-1"]: t._check(found.has(key), "%s has a %s lamp" % [name, key])


func _damage() -> void:
	for id in range(5, Catalog.size()):
		var spec = Catalog.spec(id)
		var car: Node3D = Cars.build(Cars.model(id), Color.WHITE)
		var bend := DamageMesh.new()
		bend.begin(car.shell.mesh, PackedInt32Array([3, 2, 1, 3]), spec.half_length, spec.half_width, id + 5)
		var mesh := bend.finish()
		var before: AABB = car.shell.mesh.get_aabb()
		var after := mesh.get_aabb()
		t._check(mesh.get_surface_count() == car.shell.mesh.get_surface_count() and after.is_finite() and before.grow(0.15).encloses(after) and after.size.z < before.size.z - 0.04,
			"%s crumples: %.2f to %.2f m" % [Catalog.DATA[id].id, before.size.z, after.size.z])
		var bent := mesh.surface_get_arrays(0)
		var places: Variant = bent[Mesh.ARRAY_TEX_UV2]
		t._check((places is PackedVector2Array) == (car.shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] is PackedVector2Array) and (places == null or places.size() == bent[Mesh.ARRAY_VERTEX].size()),
			"%s keeps its picture on dented panels" % Catalog.DATA[id].id)
		car.free()


func _figures() -> void:
	var stock: Array = []
	for id in Catalog.size():
		var figures := Ratings.rating(id)
		stock.append(figures)
		var limit: Array = CLASS_LIMITS[Catalog.class_of(id)]
		t._check(figures.top >= limit[0] and figures.top <= limit[1] and figures.to_100 >= limit[2] and figures.to_100 <= limit[3],
			"%s within its class: %.0f km/h, %.2f s" % [Catalog.DATA[id].id, figures.top, figures.to_100])
	# Wheelspin once held upgraded cars on the limiter: no part may slow a car.
	for id in Catalog.size():
		for part in ["engine", "weight"]:
			var now := Ratings.rating(id, {part: 3})
			t._check(now.to_100 <= stock[id].to_100 and now.quarter < stock[id].quarter, "%s is quicker with %s: %.2f to %.2f s" % [Catalog.DATA[id].id, part, stock[id].quarter, now.quarter])
	# Every pair should offer distinct driving characteristics in the showroom.
	for a in Catalog.size():
		for b in a:
			var distinct: bool = roundi(stock[a].top) != roundi(stock[b].top) or stock[a].to_100 != stock[b].to_100 or roundi(stock[a].grip) != roundi(stock[b].grip) or roundi(stock[a].braking) != roundi(stock[b].braking)
			t._check(distinct, "%s and %s have distinct ratings" % [Catalog.DATA[a].id, Catalog.DATA[b].id])


## A keyboard: full throttle and full lock, tapped on and off.
func _drive(id: int) -> void:
	var name: String = Catalog.DATA[id].id
	var sim := Sim.new()
	sim.setup(Ratings.FlatRoad.new(), Catalog.spec(id))
	sim.place(Vector2.ZERO, 0.0)
	var spun := 0.0
	var fastest := 0.0
	for i in 900:
		var time := i / 60.0
		var steer := 0.0
		if time > 4.0 and fmod(time, 1.6) < 0.35: steer = 1.0 if fmod(time, 3.2) < 1.6 else -1.0
		sim.advance(1.0 / 60.0, {"gas": 1.0 if time < 12.0 else 0.0, "brake": 1.0 if time >= 12.0 else 0.0, "steer": steer})
		fastest = maxf(fastest, sim.speed)
		if sim.speed > 30.0 and sim.gear > 0: spun = maxf(spun, absf(sim.velocity.angle_to(sim.forward())))
	t._check(sim.pos.is_finite() and fastest > 110.0, "%s survives a drive, %.0f km/h" % [name, fastest])
	t._check(spun < 0.75, "%s stays pointed forwards on a keyboard (%.2f rad)" % [name, spun])
