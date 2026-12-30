extends Node3D

var route = PackedVector2Array()
var target = Vector2.INF
var distance = 0.0
var remaining = 0.0
var roads
var player # optional: its road segment keeps routes on the right level
var sign = Node3D.new()
var time = 0.0

func setup(network) -> void:
	roads = network
	add_child(sign)
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("6dfff5")
	for i in 3:
		var mesh = MeshInstance3D.new()
		if i == 0:
			var ring = TorusMesh.new()
			ring.inner_radius = 4.65
			ring.outer_radius = 5.0
			mesh.mesh = ring
			mesh.position.y = .25
		else:
			var bar = BoxMesh.new()
			bar.size = Vector3(2.3, .48, .48)
			mesh.mesh = bar
			mesh.position = Vector3(-.85 if i == 1 else .85, 4, 0)
			mesh.rotation.z = -.6 if i == 1 else .6
		mesh.material_override = material
		sign.add_child(mesh)
	sign.visible = false

func navigate(p: Vector2) -> void:
	target = roads.closest(p) if p.is_finite() else Vector2.INF
	sign.visible = target.is_finite()
	remaining = 0.0
	distance = 0.0
	route.clear()
	if sign.visible: position = Vector3(target.x, roads.altitude(target), target.y)

func refresh(pos: Vector2) -> void:
	distance = 0.0
	if not target.is_finite(): return
	remaining = .35
	route = roads.route(pos,target,player.sim.segment if player else -1)
	for i in range(1,route.size()): distance += route[i-1].distance_to(route[i])

func step(dt: float, pos: Vector2) -> bool:
	if not target.is_finite(): return false
	time += dt
	sign.rotation.y = atan2(pos.x-target.x,pos.y-target.y)
	sign.position.y = .15+.14*sin(time*3.5)
	if pos.distance_to(target) < 15:
		navigate(Vector2.INF)
		return true
	remaining -= dt
	if remaining <= 0.0: refresh(pos)
	return false
