extends "res://core/module.gd"
## Loads the map around the player in 256 m squares: a detailed ring, a coarse
## ring out to the haze, nothing beyond. Worker threads build the arrays; the
## main thread uploads a few milliseconds' worth per frame.

const Terrain = preload("res://world/terrain.gd")
const Lots = preload("res://world/lots.gd")
const Chunk = preload("res://world/chunk.gd")
const Pavement = preload("res://world/pavement.gd")
const Buildings = preload("res://world/buildings.gd")
const Props = preload("res://world/props.gd")
const Platform = preload("res://mobile/platform.gd")
const SignFont = preload("res://fonts/badini/NotoSansArabic-Bold.ttf")
const SIZE := 256.0
const NEAR := 520.0 # metres to the square in which it is detailed
const FAR := 1650.0
const KEEP := 110.0 # hysteresis before a square is dropped again
const JOBS := 3
const BUDGET := 2200 # microseconds of uploads per frame
const JUMP := 300.0 # a move this far in one frame is a teleport

class Square:
	var key: Vector2i
	var node: Node3D
	var shown := 0 # 0 nothing, 1 coarse, 2 detailed
	var wanted := 0
	var task := -1
	var builder: Chunk
	var level := 0 # what the builder is making
	var next: Node3D # being filled from the builder
	var step := 0
	var lights: MeshInstance3D
	var signs: Array = []

var terrain := Terrain.new()
var lots := Lots.new()
var net
## Off while a caller wants a still scene, for example in a benchmark.
var active := true
var shadows := false
var late := 0 # times the car outran the loader
var longest_upload := 0 # microseconds, for tests and the performance overlay

var _squares: Dictionary[Vector2i, Square] = {}
var _queue: Array[Square] = []
var _busy: Array[Square] = []
var _models: Dictionary[String, Mesh] = {}
var _materials: Dictionary[String, Material] = {}
var _near := NEAR
var _far := FAR
var _jobs := JOBS
var _budget := BUDGET
var _signs: Array[Label3D] = []
var _sign_center := Vector2.INF
var _sign_at: Array[Vector3] = [] # which sign a board shows now
var _sign_queue: Array = [] # signs that still need a board
var _center := Vector2.INF
var _last := Vector2.INF
var _wait := 0.0
var _planning := -1 # task id while the map is being planned


func setup(owner) -> void:
	super(owner)
	net = game.roads.net
	Buildings.prepare()
	for link in net.links:
		Pavement.bands(link.kind, link.half) # fill the shared cache before threads read it
	_models = Props.models(game.city)
	_materials = {"ground": game.roads._ground, "stone": game.roads._stone, "asphalt": game.roads._asphalt,
		"paint": game.roads._paint, "lamps": game.roads._lamps, "city": game.city._city}
	game.nav.player = game.player
	# Planning takes a moment. The menu shows the original city meanwhile.
	_planning = WorkerThreadPool.add_task(_survey, true, "map plan")


func _survey() -> void:
	terrain.build(game.roads)
	lots.build(net, terrain)


## Block until the plan of the map exists.
func ready_now() -> void:
	if _planning >= 0:
		WorkerThreadPool.wait_for_task_completion(_planning)
		_planning = -1


func reset_drive() -> void:
	arrive()


func settings_changed(settings: Dictionary) -> void:
	game.nav.set_mode(settings.gps_route, game.player.pos)
	# Keep the collision ring and velocity prediction intact. Limit the outer
	# scene, simultaneous builders and upload bursts on small devices.
	if Platform.mobile():
		var tier := clampi(settings.graphics, 0, 3)
		if settings.distance > 0: tier = settings.distance - 1
		_near = [300.0, 360.0, 440.0, NEAR][tier]
		_far = [800.0, 1050.0, 1320.0, FAR][tier]
		_jobs = 2
		_budget = 1400
		_wait = 0.0


func state_changed(state: String) -> void:
	if state in ["countdown", "drive"] and _planning >= 0:
		arrive()


func frame(dt: float) -> void:
	if not active:
		return
	if _planning >= 0:
		if not WorkerThreadPool.is_task_completed(_planning):
			return
		ready_now()
	var p: Vector2 = game.player.pos
	if _last.is_finite() and p.distance_squared_to(_last) > JUMP * JUMP:
		arrive()
	_last = p
	_wait -= dt
	if _wait <= 0.0 or _center.distance_squared_to(p) > 40.0 * 40.0:
		_wait = 0.5
		# Look ahead at speed, so detail is ready where the car is going.
		_plan(p, game.player.velocity.limit_length(90.0) * 1.6)
	_start()
	_collect(_budget if dt < 0.025 else _budget * 2) # as much in a second at 30 pictures as at 60
	if _sign_center.distance_squared_to(p) > 100.0:
		_update_signs(p)
	if not _sign_queue.is_empty(): _hang_signs(1)
	if not _solid(p):
		# The workers fell behind. A short wait is better than no road.
		late += 1
		_finish(p, 140.0)


## Build the squares next to the player before the next frame is drawn.
func arrive() -> void:
	ready_now()
	var p: Vector2 = game.player.pos
	_last = p
	_plan(p, Vector2.ZERO)
	_finish(p, 150.0)
	_update_signs(p)
	_hang_signs(99)


## Label3D shapes joined Badini on the main thread. Reuse only the closest
## signs, so a street with hundreds of shops has a fixed label budget.
func _update_signs(p: Vector2) -> void:
	_sign_center = p
	var nearby := []
	if preload("res://world/plan.gd").BAZAAR.grow(130).has_point(p):
		for square: Square in _squares.values():
			for sign_data: Array in square.signs:
				var o: Vector3 = sign_data[0].origin
				var d := p.distance_squared_to(Vector2(o.x, o.z))
				if d < 120.0 * 120.0: nearby.append([d, sign_data])
		nearby.sort_custom(func(a, b): return a[0] < b[0])
	var count := mini(nearby.size(), 16 if Platform.mobile() else 32)
	while _signs.size() < count:
		var board := Label3D.new()
		board.font = SignFont
		board.font_size = 64
		board.pixel_size = 0.016
		board.outline_size = 3
		board.double_sided = false
		board.text_direction = TextServer.DIRECTION_RTL
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(board)
		_signs.append(board)
		_sign_at.append(Vector3.INF)
	# A board keeps its sign while that is near. Dealing them out again by distance shaped
	# up to sixteen words at once, every ten metres of the bazaar.
	_sign_queue.clear()
	var wanted := {}
	for i in count: wanted[nearby[i][1][0].origin] = nearby[i][1]
	for i in _signs.size():
		if wanted.has(_sign_at[i]):
			wanted.erase(_sign_at[i])
			_signs[i].visible = true
		else:
			_sign_at[i] = Vector3.INF
			_signs[i].visible = false
	_sign_queue.assign(wanted.values()) # nearest first


func _hang_signs(most: int) -> void:
	for i in _signs.size():
		if most <= 0 or _sign_queue.is_empty(): return
		if _sign_at[i].is_finite(): continue
		var data: Array = _sign_queue.pop_front()
		var board := _signs[i]
		_sign_at[i] = data[0].origin
		board.transform = data[0]
		board.text = data[1]
		board.modulate = data[2]
		board.visible = true
		most -= 1
	_sign_queue.clear()


## Detail is in place where the car can touch or closely see it.
func _solid(p: Vector2) -> bool:
	var low := Vector2i(((p - Vector2(95, 95)) / SIZE).floor())
	var high := Vector2i(((p + Vector2(95, 95)) / SIZE).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var square: Square = _squares.get(Vector2i(x, y))
			if square == null or square.shown != 2:
				return false
	return true


## Build what is missing within a radius now, on all threads at once.
func _finish(p: Vector2, radius: float) -> void:
	var urgent: Array[Square] = []
	for square: Square in _squares.values():
		if _distance(square.key, p) < radius and square.shown < square.wanted:
			urgent.append(square)
	for square in urgent:
		if square.task < 0 and square.builder == null:
			_queue.erase(square)
			_launch(square)
	for square in urgent:
		while square.builder != null:
			if square.task >= 0:
				WorkerThreadPool.wait_for_task_completion(square.task)
				square.task = -1
				game.roads.adopt(square.builder.lookup)
			while square.builder != null:
				_upload(square)
			if square.shown < square.wanted:
				_launch(square)


## Nothing left to load at the present position.
func settled() -> bool:
	return _planning < 0 and _queue.is_empty() and _busy.is_empty()


func counts() -> Vector2i:
	var near := 0
	var far := 0
	for square: Square in _squares.values():
		if square.shown == 2: near += 1
		elif square.shown == 1: far += 1
	return Vector2i(near, far)


static func _distance(key: Vector2i, p: Vector2) -> float:
	var low := Vector2(key) * SIZE
	return p.distance_to(p.clamp(low, low + Vector2(SIZE, SIZE)))


func _plan(p: Vector2, lead: Vector2) -> void:
	_center = p
	var reach := ceili(_far / SIZE) + 1
	var home := Vector2i((p / SIZE).floor())
	for x in range(home.x - reach, home.x + reach + 1):
		for y in range(home.y - reach, home.y + reach + 1):
			var key := Vector2i(x, y)
			if not _squares.has(key) and _distance(key, p) < _far:
				var square := Square.new()
				square.key = key
				_squares[key] = square
	_queue.clear()
	var drop: Array[Vector2i] = []
	for key: Vector2i in _squares:
		var square := _squares[key]
		var d := minf(_distance(key, p), _distance(key, p + lead))
		var level := 2 if d < _near else (1 if d < _far else 0)
		if square.shown == 2 and d < _near + KEEP:
			level = 2
		elif square.shown > 0 and level == 0 and d < _far + KEEP:
			level = 1
		square.wanted = level
		if level == 0:
			if square.builder == null:
				drop.append(key)
		elif level != square.shown and square.builder == null:
			_queue.append(square)
	for key in drop:
		_clear(_squares[key])
		_squares.erase(key)
	var order := p + lead * 0.5
	var rank := {}
	for square in _queue:
		# Something everywhere first, then detail from the nearest outwards.
		rank[square] = _distance(square.key, order) + (0.0 if square.shown == 0 or square.wanted == 1 else 60.0)
	_queue.sort_custom(func(a, b): return rank[a] > rank[b])


func _start() -> void:
	while _busy.size() < _jobs and not _queue.is_empty():
		_launch(_queue.pop_back())


func _launch(square: Square) -> void:
	square.level = square.wanted
	square.builder = Chunk.new(square.key, square.level == 2, self)
	square.builder.survey(game.roads)
	square.step = 0
	square.task = WorkerThreadPool.add_task(square.builder.run, false, "map square")
	_busy.append(square)


func _collect(budget: int) -> void:
	var began := Time.get_ticks_usec()
	for square: Square in _busy.duplicate():
		if square.task >= 0:
			if not WorkerThreadPool.is_task_completed(square.task):
				continue
			WorkerThreadPool.wait_for_task_completion(square.task)
			square.task = -1
			game.roads.adopt(square.builder.lookup)
		while square.builder != null:
			var from := Time.get_ticks_usec()
			_upload(square)
			longest_upload = maxi(longest_upload, Time.get_ticks_usec() - from)
			if Time.get_ticks_usec() - began > budget:
				return


## One surface or instance group per call; the finished square then replaces the old one.
func _upload(square: Square) -> void:
	var made := square.builder
	if square.next == null:
		square.next = Node3D.new()
		square.next.name = "Map_%d_%d" % [square.key.x, square.key.y]
		square.next.visible = false
		add_child(square.next)
	var step := square.step
	square.step += 1
	if step < made.surfaces.size():
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made.surfaces[step][0])
		mesh.surface_set_material(0, _materials[made.surfaces[step][1]])
		var part := _show(square.next, mesh, made.surfaces[step][1])
		if square.level == 2 and made.surfaces[step][1] in ["city", "stone"]:
			part.set_meta("casts", true)
			part.cast_shadow = _caster(true)
		return
	step -= made.surfaces.size()
	if step < made.instances.size():
		var kind: String = made.instances.keys()[step]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _models[kind]
		many.instance_count = made.instances[kind].size() / 12
		many.buffer = made.instances[kind]
		var node := MultiMeshInstance3D.new()
		node.name = kind
		node.multimesh = many
		node.cast_shadow = _caster(square.level == 2)
		if kind == "lamp":
			# rendering/street_lamps.gd lights the road from these.
			node.set_meta("posts", made.instances[kind])
			node.add_to_group("street_lamps")
		square.next.add_child(node)
		return
	var lights: MeshInstance3D = null
	if not made.lenses.is_empty():
		var mesh := ArrayMesh.new()
		for arrays: Array in made.lenses:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, game.roads._signal_off)
		lights = _show(square.next, mesh, "signals")
	_clear(square)
	if lights:
		square.lights = lights
		game.roads.add_signals(lights)
	square.signs = made.signs
	if not square.signs.is_empty(): _sign_center = Vector2.INF
	square.node = square.next
	square.node.visible = true
	square.next = null
	square.shown = square.level
	square.builder = null
	_busy.erase(square)


## Set by rendering/graphics.gd: whether near buildings and trees throw shadows.
func set_shadows(on: bool) -> void:
	if on == shadows:
		return
	shadows = on
	for square: Square in _squares.values():
		if square.node == null or square.shown != 2:
			continue
		for part: GeometryInstance3D in square.node.get_children():
			if part is MultiMeshInstance3D or part.has_meta("casts"):
				part.cast_shadow = _caster(true)


func _caster(able: bool) -> GeometryInstance3D.ShadowCastingSetting:
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if able and shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _show(parent: Node3D, mesh: Mesh, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _clear(square: Square) -> void:
	if not square.signs.is_empty():
		square.signs = []
		_sign_center = Vector2.INF
	if square.lights:
		game.roads.remove_signals(square.lights)
		square.lights = null
	if square.node:
		square.node.queue_free()
		square.node = null
	square.shown = 0


func _exit_tree() -> void:
	# The pool must not outlive the data its tasks read.
	ready_now()
	for square in _busy:
		if square.task >= 0:
			WorkerThreadPool.wait_for_task_completion(square.task)
			square.task = -1
	_busy.clear()
	_queue.clear()
