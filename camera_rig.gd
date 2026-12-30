extends Camera3D

const VIEWS = ["Chase", "Cockpit", "Hood", "Bumper"]
var dashboard: Node3D
var car_body: Node3D
var player
var roads
var yaw_follow = 0.0
var cinema = 0.0
var orbit = 0.0
var elevation = 0.22
var zoom = 6.8
var camera_mode = 0
var shake = 0.0
var fov_extra = 0.0
var current_pitch = 0.0
var last_view = -1
var last_rear = false

func setup(car, network) -> void:
	player = car
	roads = network
	current = true
	near = 0.052
	far = 1700

func set_model(body: Node3D, dash: Node3D) -> void:
	car_body = body
	if is_instance_valid(dashboard):
		dashboard.visible = false
		dashboard.queue_free()
	dashboard = dash
	if dashboard:
		add_child(dashboard)
		dashboard.visible = false
	last_view = -1

func showroom(dt: float, garage: bool) -> void:
	if dashboard: dashboard.visible = false
	car_body.visible = true
	last_view = -1
	cinema += dt
	var spin = cinema * 0.185 if garage else sin(cinema * 0.19) * 0.125
	var angle = player.yaw + (2.48 if garage else 0.62) + spin
	var radial = Vector3(sin(angle),0,cos(angle))
	var side = Vector3(radial.z,0,-radial.x)
	var origin = player.global_position
	var focus = origin + Vector3.UP * 1.0 - side * (1.45 if garage else 1.58)
	var eye = origin + radial * (6.6 if garage else 6.25) + Vector3.UP * (1.69 + sin(cinema*.23)*.18)
	fov = 39.5 if garage else 38.0
	look_at_from_position(eye, focus)

func snap() -> void:
	yaw_follow = player.yaw
	current_pitch = 0.0
	fov_extra = 0.0
	shake = 0
	last_view = -1

func drive(dt: float, view: int, rear: bool, vibrate: bool) -> void:
	var cut = view != last_view or rear != last_rear
	if cut:
		last_view = view
		last_rear = rear
		yaw_follow = player.yaw
	var mode = 0 if rear else view
	if dashboard: dashboard.visible = mode == 1
	car_body.visible = mode == 0 or mode == 2
	var target_yaw = player.yaw
	if player.speed > 22 and player.gear > 0:
		var vel: Vector2 = player.velocity
		target_yaw = lerp_angle(player.yaw, atan2(-vel.x,-vel.y), 0.28)
	yaw_follow = lerp_angle(yaw_follow, target_yaw, 1.0-exp(-8.5*dt))
	var aim_angle = player.yaw+PI if rear else (yaw_follow if mode==0 else player.yaw)
	var flat = Vector2(-sin(aim_angle),-cos(aim_angle))
	var fwd = Vector3(flat.x,0,flat.y)
	var slope = (player.sim.ground_at(player.pos+flat*4.0)-player.sim.ground_at(player.pos-flat*2.0))/6.0
	var grade = clampf(slope,-0.53,0.53)
	current_pitch = grade if cut else lerpf(current_pitch,grade,1.0-exp(-10.0*dt))
	var origin = player.global_position
	var speed_ratio = clampf(player.speed/240.0,0.0,1.0)
	fov_extra = lerpf(fov_extra,8.5 if player.boosting else 0.0,1-exp(-5*dt))
	var eye: Vector3
	var focus: Vector3
	if mode == 0:
		var distance = 6.35+speed_ratio*.85
		eye = origin - fwd * distance + Vector3.UP * (2.84 - current_pitch*distance)
		eye = _clear_eye(origin, eye)
		eye.y = maxf(eye.y,player.sim.ground_at(Vector2(eye.x,eye.z))+1.1)
		focus = origin + fwd*5.8 + Vector3.UP*(1.08+current_pitch*5.8)
		fov = 57.0 + speed_ratio*8.0 + fov_extra
	else:
		var offset = [0.0,0.19,1.23,2.36][mode]
		eye = origin + fwd*offset + Vector3.UP*([0.0,1.04,1.13,0.55][mode]+current_pitch*offset)
		if mode == 1: eye -= Vector3(-fwd.z,0,fwd.x)*.30
		focus = eye+fwd*20.0+Vector3.UP*(current_pitch*20.0-1.35)
		fov = (75.0 if mode==1 else 69.0) + speed_ratio*5.0 + fov_extra
	shake = move_toward(shake,0.0,dt*1.1)
	if vibrate and shake > 0: eye += Vector3(randf()-.5,randf()-.5,0)*shake
	look_at_from_position(eye,focus)

# The scenery has no physics colliders. Shorten the boom before it goes
# through roadside buildings, using the same road boundary as the cars.
func _clear_eye(origin: Vector3, eye: Vector3) -> Vector3:
	var start = Vector2(origin.x, origin.z)
	var end = Vector2(eye.x, eye.z)
	var length = start.distance_to(end)
	var steps = maxi(1, ceili(length / 1.5))
	for i in range(1, steps + 1):
		var point = start.lerp(end, float(i) / steps)
		if roads.clearance(point, player.sim.segment) > 3.5:
			# Refine the edge so a slow orbit doesn't jump by a whole step.
			var lo = float(i - 1) / steps
			var hi = float(i) / steps
			for j in 7:
				var mid = (lo + hi) * 0.5
				point = start.lerp(end, mid)
				if roads.clearance(point, player.sim.segment) > 3.5:
					hi = mid
				else:
					lo = mid
			var safe = start.lerp(end, lo)
			return Vector3(safe.x, eye.y, safe.y)
	return eye

func photo() -> void:
	if dashboard: dashboard.visible = false
	car_body.visible = true
	var center = player.global_position + Vector3.UP*.86
	var angle = player.yaw + orbit
	var ray = Vector3(sin(angle)*cos(elevation),sin(elevation),cos(angle)*cos(elevation))
	var eye = _clear_eye(center, center + zoom*ray)
	eye.y = maxf(eye.y,player.sim.ground_at(Vector2(eye.x,eye.z))+.28)
	fov = 42
	look_at_from_position(eye,center)
