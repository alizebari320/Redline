extends "res://core/module.gd"
## Moving scenery: a train on its own bridge beside the motorway, ships and sailing
## boats, airliners using the airfield, a tower crane at work and flags in the wind.
## Everything follows a clock, so it costs a few transforms per frame and no physics.

const Kit = preload("res://world/kit.gd")
const Works = preload("res://world/works.gd")
const Sights = preload("res://world/sights.gd")
const FLAG = preload("res://rendering/flag.gdshader")
const U := Vector3.UP
const SEA := -1.62
const SEEN := 1900.0 # metres at which moving things are drawn

# The railway: straight along x = -1075, from the harbour quay to the woods.
const TRACK_X := -1075.0
const SOUTH := 520.0
const NORTH := -1240.0
const SPAN := 40.0
const HALT_SOUTH := 470.0 # middle of the train at the platform
const HALT_NORTH := -1190.0
const CARS := 4
const CAR := 21.0
const CRUISE := 33.0 # m/s
const PUSH := 0.9 # m/s2, both ways
const DWELL := 22.0

# The airfield.
const RUNWAY := Vector3(0, 3.1, 2160)
const FLIGHT := 240.0 # seconds from one landing of the same airliner to the next
const APART := 60.0 # the second one is this far ahead: never both on the runway
const TOUCH := 1960.0
const LEAVE := 1024.0 # x of the taxiway in, and of the way out
const START := 1666.0
const TAXI_Z := 1864.0
const APPROACH := 66.0 # m/s

const SITE := Vector3(438, 0.5, 704) # see "crane_site" in landmarks.gd

## World x, z, level of the ground, height of the pole.
const FLAGS := [[1000.0, 1735.0, 3.2, 11.0], [1016.0, 1735.0, 3.2, 11.0], [1204.0, 1735.0, 3.2, 11.0], [1220.0, 1735.0, 3.2, 11.0],
	[-1080.8, 430.0, 14.6, 7.0], [-1080.8, 510.0, 14.6, 7.0], [-1080.8, -1150.0, 26.0, 7.0]]

var clock := 0.0
var _train: Node3D
var _planes: Array[Node3D] = []
var _boats: Array = [] # [node, middle, radii, seconds per lap, start]
var _jib: Node3D
var _material: Material


func setup(owner) -> void:
	super(owner)
	_material = game.city._city
	var kit := Kit.new()
	_bridge(kit)
	_show(kit, self)
	_train = _node()
	for i in CARS:
		_carriage(kit, (i - (CARS - 1) * 0.5) * CAR, i)
	_show(kit, _train)
	for stripe: Color in [Kit.CORAL, Color("2c7da0")]:
		var jet := _node()
		Works.plane(kit, Vector3.ZERO, 0.0, stripe)
		_show(kit, jet)
		_planes.append(jet)
	kit.rng.seed = 77
	_afloat(kit, func(): Works.make_ship(kit, 24.0, 170.0, null), Vector2(-2050, 300), Vector2(360, 2100), 640.0, 0.0)
	_afloat(kit, func(): Works.make_ship(kit, 20.0, 130.0, null), Vector2(-2050, 300), Vector2(360, 2100), 640.0, 0.47)
	_afloat(kit, func(): _ferry(kit), Vector2(-770, -200), Vector2(130, 560), 260.0, 0.3)
	for i in 5:
		_afloat(kit, func(): Sights.boat(kit, Vector3.ZERO, 0.0, true), Vector2(-740 + 24 * (i % 3), -380 + 170 * i), Vector2(42 + 9 * i, 66), 150.0 + 17 * i, i * 0.23)
	_afloat(kit, func(): Sights.boat(kit, Vector3.ZERO, 0.0, false), Vector2(-600, 2850), Vector2(330, 70), 90.0, 0.0)
	_jib = _node()
	_crane_top(kit)
	_show(kit, _jib)
	_jib.position = SITE + U * 34.0
	_flags(kit)
	_pose()


func frame(dt: float) -> void:
	if game.game_state in ["pause", "photo"]:
		return
	clock += dt
	_pose()


func _pose() -> void:
	var eye: Vector3 = game.camera.global_position if game.camera and game.camera.is_inside_tree() else Vector3.ZERO
	var rail := train(clock)
	_train.position = Vector3(TRACK_X, level(rail), rail)
	_train.rotation.x = atan2(level(NORTH) - level(SOUTH), SOUTH - NORTH)
	_seen(_train, eye)
	for i in _planes.size():
		var pose := flight(clock + i * APART)
		_planes[i].transform = pose
		_seen(_planes[i], eye)
	for boat: Array in _boats:
		var turn: float = TAU * (clock / boat[3] + boat[4])
		var way := Vector2(-sin(turn) * boat[2].x, cos(turn) * boat[2].y)
		var node: Node3D = boat[0]
		node.position = Vector3(boat[1].x + cos(turn) * boat[2].x, SEA + 0.12 * sin(clock * 0.9 + boat[4] * 40.0), boat[1].y + sin(turn) * boat[2].y)
		node.rotation = Vector3(0.012 * sin(clock * 0.8 + boat[4] * 9.0), atan2(way.x, way.y), 0.02 * sin(clock * 1.1 + boat[4] * 20.0))
		_seen(node, eye)
	_jib.rotation.y = 1.9 * sin(clock * 0.045) + 0.4 * sin(clock * 0.11)
	_seen(_jib, eye)


static func _seen(node: Node3D, eye: Vector3) -> void:
	node.visible = node.position.y > -50.0 and node.position.distance_squared_to(eye) < SEEN * SEEN


## Height of the rails.
static func level(z: float) -> float:
	return lerpf(13.0, 26.0, clampf((SOUTH - z) / (SOUTH - NORTH), 0.0, 1.0))


## Where the middle of the train is: wait, run north, wait, run south.
static func train(t: float) -> float:
	var way := HALT_SOUTH - HALT_NORTH
	var ramp := CRUISE / PUSH
	var run := way / CRUISE + ramp
	var leg := DWELL + run
	var now := fposmod(t, leg * 2.0)
	var north := now < leg
	now = clampf(fposmod(now, leg) - DWELL, 0.0, run)
	var gone: float
	if now < ramp:
		gone = 0.5 * PUSH * now * now
	elif now > run - ramp:
		gone = way - 0.5 * PUSH * (run - now) * (run - now)
	else:
		gone = 0.5 * PUSH * ramp * ramp + CRUISE * (now - ramp)
	return HALT_SOUTH - gone if north else HALT_NORTH + gone


## An airliner's round: land from the east, taxi to the apron and back out, take off
## to the west. While it is away it waits below the ground.
static func flight(t: float) -> Transform3D:
	var now := fposmod(t, FLIGHT)
	const DOWN := 45.0 # touches the runway
	var brake := (APPROACH * APPROACH - 64.0) / (2.0 * (TOUCH - LEAVE)) # down to 8 m/s at the exit
	var rolled := (APPROACH - 8.0) / brake
	if now < DOWN:
		var left := DOWN - now
		var flare := 3.0 * exp(-left * 0.8)
		return _fly(Vector3(TOUCH + APPROACH * left, RUNWAY.y + left * 3.4 - (3.0 - flare) * minf(left, 1.0), RUNWAY.z), -PI * 0.5, -0.045 + 0.10 * exp(-left * 0.35))
	now -= DOWN
	if now < rolled:
		return _fly(Vector3(TOUCH - APPROACH * now + 0.5 * brake * now * now, RUNWAY.y, RUNWAY.z), -PI * 0.5, 0.055 * exp(-now * 0.8))
	now -= rolled
	# Taxi at 14 m/s along the taxiways: in, past the stands, out, and line up.
	var path := [Vector2(LEAVE, RUNWAY.z), Vector2(LEAVE, TAXI_Z), Vector2(START, TAXI_Z), Vector2(START, RUNWAY.z)]
	var gone := now * 14.0
	for i in 3:
		var leg: Vector2 = path[i + 1] - path[i]
		if gone < leg.length():
			var p: Vector2 = path[i] + leg.normalized() * gone
			var yaw := atan2(leg.x, leg.y)
			var before := -PI * 0.5 if i == 0 else atan2((path[i] - path[i - 1]).x, (path[i] - path[i - 1]).y)
			return _fly(Vector3(p.x, RUNWAY.y, p.y), lerp_angle(before, yaw, smoothstep(0.0, 22.0, gone)), 0.0)
		gone -= leg.length()
	now = gone / 14.0
	if now < 6.0:
		return _fly(Vector3(START, RUNWAY.y, RUNWAY.z), lerp_angle(0.0, -PI * 0.5, smoothstep(0.0, 5.0, now)), 0.0)
	now -= 6.0
	var run := 0.5 * 4.6 * now * now if now < 20.0 else 920.0 + 92.0 * (now - 20.0)
	var lift := maxf(0.0, now - 15.5)
	if run > 5600.0:
		return _fly(Vector3(START, -200.0, RUNWAY.z), 0.0, 0.0)
	return _fly(Vector3(START - run, RUNWAY.y + (1.1 * lift * lift if lift < 6.0 else 39.6 + 13.2 * (lift - 6.0)), RUNWAY.z), -PI * 0.5, 0.17 * smoothstep(0.0, 3.0, lift))


## Nose along local +Z; a positive pitch lifts it.
static func _fly(at: Vector3, yaw: float, pitch: float) -> Transform3D:
	return Transform3D(Basis(U, yaw) * Basis(Vector3.RIGHT, -pitch), at)


func _node() -> Node3D:
	var node := Node3D.new()
	add_child(node)
	return node


func _show(kit: Kit, parent: Node3D) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, kit.take())
	mesh.surface_set_material(0, _material)
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	parent.add_child(shown)
	kit.at = Transform3D.IDENTITY
	return shown


func _afloat(kit: Kit, build: Callable, middle: Vector2, radii: Vector2, lap: float, start: float) -> void:
	var node := _node()
	build.call()
	_show(kit, node)
	_boats.append([node, middle, radii, lap, start])


# --- Models -----------------------------------------------------------------

func _bridge(kit: Kit) -> void:
	var concrete := Color("a9a79f")
	var tilt := atan2(level(NORTH) - level(SOUTH), SOUTH - NORTH)
	var spans := int((SOUTH - NORTH) / SPAN)
	for i in spans:
		var z := SOUTH - (i + 0.5) * SPAN
		var rail := level(z)
		kit.at = Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(TRACK_X, rail, z))
		kit.box(Vector3(0, -0.95, 0), Vector3(5.6, 1.3, SPAN + 0.1), concrete, 0.0, true)
		for s: float in [-1.0, 1.0]:
			kit.box(Vector3(s * 2.9, -0.35, 0), Vector3(0.3, 1.1, SPAN + 0.1), Color("c4c1b6"), 0.0, true)
			kit.box(Vector3(s * 0.75, -0.2, 0), Vector3(0.12, 0.2, SPAN + 0.1), Kit.STEEL)
		var top := level(z - SPAN * 0.5) - 1.6
		kit.at = Transform3D(Basis.IDENTITY, Vector3(TRACK_X, 0, z - SPAN * 0.5))
		kit.box(Vector3(0, top - 0.7, 0), Vector3(5.2, 1.4, 2.6), concrete, 0.0, true)
		kit.box(Vector3(0, (top - 12.0) * 0.5, 0), Vector3(2.6, top + 12.0, 1.9), concrete)
		if i % 2 == 0: # overhead line
			kit.at.origin.y = level(z - SPAN * 0.5)
			kit.box(Vector3(2.9, 2.9, 0), Vector3(0.22, 6.6, 0.22), Kit.STEEL)
			kit.beam(Vector3(2.9, 6.0, 0), Vector3(0, 6.0, 0), 0.14, Kit.STEEL)
	kit.at = Transform3D.IDENTITY
	kit.beam(Vector3(TRACK_X, level(SOUTH) + 5.9, SOUTH), Vector3(TRACK_X, level(NORTH) + 5.9, NORTH), 0.05, Kit.DARK)
	for halt: Array in [[HALT_SOUTH, "HARBOUR"], [HALT_NORTH, "NORTHWOOD"]]:
		_station(kit, halt[0], halt[1])


func _station(kit: Kit, z: float, title: String) -> void:
	kit.at = Transform3D(Basis.IDENTITY, Vector3(TRACK_X, level(z), z))
	var long := CARS * CAR + 8.0
	kit.box(Vector3(-5.6, 0.2, 0), Vector3(6.0, 1.7, long), Color("bdb9ae"), 0.0, true)
	kit.box(Vector3(-2.95, 1.07, 0), Vector3(0.4, 0.05, long), Kit.GOLD)
	kit.box(Vector3(-8.4, 1.7, 0), Vector3(0.15, 1.3, long), Kit.STEEL)
	for i in 5:
		var at := (i - 2) * long * 0.19
		kit.box(Vector3(-7.0, 3.2, at), Vector3(0.25, 4.3, 0.25), Kit.DARK)
		kit.box(Vector3(-5.6, 5.2, at), Vector3(3.2, 0.1, 0.5), Kit.GLOW, -1.6, true)
	kit.box(Vector3(-5.8, 5.45, 0), Vector3(5.4, 0.3, long * 0.86), Kit.CORAL, 0.0, true)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(-7.4, -7.5, s * long * 0.4), Vector3(1.4, 14.0, 1.4), Color("a9a79f"))
	kit.sign_board(Vector3(-8.6, 7.0, 0), Vector3.LEFT, 13.0, 2.2, title, Kit.ICE)
	kit.sign_board(Vector3(-3.0, 7.0, 0), Vector3.RIGHT, 13.0, 2.2, title, Kit.ICE)


func _carriage(kit: Kit, z: float, index: int) -> void:
	var white := Color("eceae4")
	var half := CAR * 0.5 - 0.35
	var ends := [-half, half]
	if index == 0: ends[0] += 3.4
	if index == CARS - 1: ends[1] -= 3.4
	var middle: float = (ends[0] + ends[1]) * 0.5
	var long: float = ends[1] - ends[0]
	kit.at = Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
	kit.box(Vector3(0, 0.65, middle), Vector3(2.5, 0.9, long - 1.0), Kit.DARK, 0.0, true)
	kit.box(Vector3(0, 2.25, middle), Vector3(2.9, 2.5, long), white, 0.0, true)
	kit.box(Vector3(0, 3.72, middle), Vector3(2.4, 0.45, long - 0.4), Color("c9ccca"))
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 1.46, 1.35, middle), Vector3(0.04, 0.4, long), Kit.CORAL)
		for k in 6: # lit windows
			kit.box(Vector3(s * 1.46, 2.65, middle + (k - 2.5) * long / 6.4), Vector3(0.05, 0.95, 1.9), Color("7c9099") if k % 5 else Color("5d6e78"), -0.35)
	if index in [0, CARS - 1]:
		var s := -1.0 if index == 0 else 1.0
		var base: float = ends[0] if index == 0 else ends[1]
		var nose := base + s * 3.6
		for side: float in [-1.0, 1.0]:
			var a := Vector3(side * 1.45, 1.0, base)
			var b := Vector3(side * 1.45, 3.5, base)
			var c := Vector3(side * 0.9, 1.5, nose)
			var d := Vector3(side * 0.9, 1.0, nose)
			if side * s > 0.0: kit.quad(d, c, b, a, white)
			else: kit.quad(a, b, c, d, white)
			kit.box(Vector3(side * 0.6, 1.35, nose), Vector3(0.35, 0.22, 0.1), Kit.GLOW, -2.4)
		var l := Vector3(-1.45 * s, 3.5, base)
		var r := Vector3(1.45 * s, 3.5, base)
		kit.quad(Vector3(-0.9 * s, 1.5, nose), l, r, Vector3(0.9 * s, 1.5, nose), Color("26313d"))
		kit.quad(Vector3(-0.9 * s, 1.0, nose), Vector3(-0.9 * s, 1.5, nose), Vector3(0.9 * s, 1.5, nose), Vector3(0.9 * s, 1.0, nose), white)


func _ferry(kit: Kit) -> void:
	var white := Color("eef0ee")
	kit.box(Vector3(0, 0.9, 0), Vector3(9.0, 3.0, 30.0), Color("27405c"), 0.0, true)
	for s: float in [-1.0, 1.0]:
		var bow := Vector3(0, 2.8, s * 21.0)
		var l := Vector3(-4.5 * s, 2.4, s * 15.0)
		var r := Vector3(4.5 * s, 2.4, s * 15.0)
		var drop := Vector3(0, -3.0, 0)
		kit.quad(l + drop, l, bow, bow + drop, Color("27405c"))
		kit.quad(bow + drop, bow, r, r + drop, Color("27405c"))
		kit.tri(l, r, bow, Color("c9a97d"))
		kit.tri(l, bow, r, Color("c9a97d"))
	kit.block(Vector3(0, 2.4, 0), 8.0, 24.0, 3.2, white, 3.0)
	kit.block(Vector3(0, 5.6, 0), 7.0, 15.0, 2.8, white, 3.0)
	kit.box(Vector3(0, 9.3, 0), Vector3(5.0, 1.9, 5.0), Color("31485c"))
	kit.box(Vector3(0, 10.4, 0), Vector3(5.8, 0.3, 5.8), Kit.CORAL)
	kit.drum(Vector3(0, 8.4, -5.2), 0.9, 3.4, Kit.CORAL, 0.0, 0.8, 10)


## The turning part of the tower crane; the mast is on the plot.
func _crane_top(kit: Kit) -> void:
	var yellow := Color("e0a83a")
	kit.box(Vector3(0, 0.6, 0), Vector3(2.4, 1.2, 2.4), yellow, 0.0, true)
	kit.box(Vector3(1.6, 1.6, 0.6), Vector3(1.4, 2.0, 1.8), Color("dfe3e4"), 0.0, true)
	for s: float in [-0.7, 0.7]:
		kit.beam(Vector3(s, 1.6, -10), Vector3(s, 1.6, 30), 0.22, yellow)
		kit.beam(Vector3(s, 1.6, 0), Vector3(0, 8.0, 0), 0.24, yellow)
	kit.beam(Vector3(0, 3.0, 0), Vector3(0, 2.6, 30), 0.2, yellow)
	for i in 20:
		var z := -0.0 + i * 1.5
		kit.beam(Vector3(-0.7 if i % 2 else 0.7, 1.6, z), Vector3(0, 3.0, z + 0.75), 0.09, yellow)
	kit.beam(Vector3(0, 8.0, 0), Vector3(0, 2.7, 22), 0.09, Kit.DARK)
	kit.beam(Vector3(0, 8.0, 0), Vector3(0, 1.9, -9), 0.09, Kit.DARK)
	kit.box(Vector3(0, 1.0, -9), Vector3(2.2, 2.4, 2.6), Color("8a8d8c"), 0.0, true)
	kit.box(Vector3(0, 1.4, 19), Vector3(1.6, 0.4, 1.6), Kit.DARK, 0.0, true)
	kit.box(Vector3(0, -7.0, 19), Vector3(0.08, 16.4, 0.08), Kit.DARK)
	kit.box(Vector3(0, -15.6, 19), Vector3(3.4, 0.7, 1.2), Color("8c5a44"), 0.0, true)
	kit.box(Vector3(0, 8.2, 0), Vector3(0.5, 0.5, 0.5), Kit.CORAL, -2.4)


func _flags(kit: Kit) -> void:
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(3.0, 1.8)
	cloth.subdivide_width = 10
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.center_offset = Vector3(1.5, 0, 0)
	var material := ShaderMaterial.new()
	material.shader = FLAG
	cloth.material = material
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = cloth
	many.instance_count = FLAGS.size()
	for i in FLAGS.size():
		var at := Vector3(FLAGS[i][0], FLAGS[i][2], FLAGS[i][1])
		var tall: float = FLAGS[i][3]
		kit.box(at + U * tall * 0.5, Vector3(0.14, tall, 0.14), Kit.WHITE)
		many.set_instance_transform(i, Transform3D(Basis(U, -0.5), at + U * (tall - 1.0)))
		many.set_instance_color(i, [Kit.CORAL, Color("2c7da0"), Color("e0a83a")][i % 3])
	_show(kit, self)
	var flying := MultiMeshInstance3D.new()
	flying.multimesh = many
	flying.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flying)
