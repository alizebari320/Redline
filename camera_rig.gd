extends Camera3D

const Badini = preload("res://core/badini.gd")

# Saves store the index: append only.
const VIEWS = ["Chase", "Cockpit", "Hood", "Bumper", "Far chase", "Roof", "Cinematic"]
enum { CHASE, COCKPIT, HOOD, BUMPER, FAR, ROOF, CINEMATIC }
const SHOT_TIME := 7.0
const SIDEWALK := 1.6 # where a trackside camera stands, metres from the kerb
const VAULT := 3.9 # headroom for a camera in a tunnel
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
# Set by vehicles/cabin.gd from the player's settings.
var distance_scale := 1.0
var fov_offset := 0.0
var speed_effect := 1.0
var look := 1.0 # look sensitivity
var seat_height := 0.0 # metres, chosen by the player
var gaze := Vector2.ZERO # free look: x right, y up, radians
var _far := 0.0 # 0 chase .. 1 far chase
var _boom := 1.0 # share of the chase distance that is free of walls
var _shot := 0
var _shot_left := 0.0
var _spot := Vector3.ZERO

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
		player.add_child(dashboard)
		dashboard.visible = false
	last_view = -1

func showroom(dt: float, garage_ui = null) -> void:
	if dashboard: dashboard.visible = false
	car_body.visible = true
	last_view = -1
	cinema += dt
	if garage_ui:
		frame_car(garage_ui, player.yaw + 2.48 + cinema * 0.185, 0.10)
		return
	var angle = player.yaw + 0.62 + sin(cinema * 0.19) * 0.125
	var radial = Vector3(sin(angle),0,cos(angle))
	var side = Vector3(radial.z,0,-radial.x)
	var origin = player.drawn().origin
	var focus = origin + Vector3.UP - side * (-1.58 if Badini.enabled else 1.58) # the menu is on the other side
	var eye = origin + radial * 6.25 + Vector3.UP * (1.69 + sin(cinema*.23)*.18)
	fov = 38.0
	look_at_from_position(eye, focus)

## Fit the rotating car between the menu panels. Work in the same safe area
## as the UI so that a tablet or a camera cutout doesn't move the wheels under it.
func frame_car(ui, angle: float, lift: float, distance := 1.0) -> void:
	var area: Rect2 = ui.custom().CAR_VIEW
	var focal: float = 980.0 * ui.unit
	var screen: Vector2 = ui.size * 0.5
	fov = rad_to_deg(2.0 * atan(screen.y / focal))
	var slope: Vector2 = (ui.point_of(area.get_center()) - screen) * Vector2(1, -1) / focal
	var half: Vector2 = area.size * ui.unit * 0.5 / focal
	var view := Basis.from_euler(Vector3(-lift - atan(slope.y), angle + atan(slope.x), 0))
	var shell: MeshInstance3D = car_body.shell
	var box: AABB = shell.transform * shell.get_aabb()
	var kit: MeshInstance3D = shell.get_node_or_null("Kit")
	if kit and kit.mesh: box = box.merge(shell.transform * kit.transform * kit.get_aabb())
	box = box.expand(Vector3.DOWN * 0.04) # tire contact plane
	var centre := car_body.to_global(box.get_center())
	var axes := view.transposed() * car_body.global_basis
	# Each edge of the picture is a plane. Find the closest distance at which
	# all eight corners fit between each pair, then centre the spare space.
	var low := Vector2(INF, INF)
	var high := -low
	for i in 8:
		var corner := axes * (box.get_endpoint(i) - box.get_center())
		var xy := Vector2(corner.x, corner.y)
		low = low.min(xy + (slope - half) * corner.z)
		high = high.max(xy + (slope + half) * corner.z)
	var fit := (high - low) / (2.0 * half)
	var depth := maxf(6.0, maxf(fit.x, fit.y)) * distance
	var shift := slope * depth - (low + high) * 0.5
	var eye := centre + view * Vector3(-shift.x, -shift.y, depth)
	eye.y = maxf(eye.y, car_body.global_position.y + 0.22)
	global_transform = Transform3D(view, eye)

func snap() -> void:
	yaw_follow = player.yaw
	current_pitch = 0.0
	fov_extra = 0.0
	shake = 0
	gaze = Vector2.ZERO
	last_view = -1

func drive(dt: float, view: int, rear: bool, vibrate: bool) -> void:
	var mode: int = CHASE if rear else view
	# Between the two chase views the camera glides; every other change is a cut.
	var cut = view != last_view or rear != last_rear
	if cut and not rear and not last_rear and view in [CHASE, FAR] and last_view in [CHASE, FAR]:
		cut = false
		last_view = view
	if cut:
		last_view = view
		last_rear = rear
		yaw_follow = player.yaw
		gaze = Vector2.ZERO
		_boom = 1.0
		_far = 1.0 if view == FAR and not rear else 0.0
		_shot_left = 0.0
	if dashboard: dashboard.visible = mode == COCKPIT
	car_body.visible = mode not in [COCKPIT, BUMPER]
	_look(dt, mode)
	var heading: float = player.drawn().basis.get_euler().y
	var target_yaw = heading
	if player.speed > 22 and player.gear > 0:
		var vel: Vector2 = player.velocity
		target_yaw = lerp_angle(heading, atan2(-vel.x,-vel.y), 0.28)
	yaw_follow = lerp_angle(yaw_follow, target_yaw, 1.0-exp(-8.5*dt))
	var outside: bool = mode in [CHASE, FAR]
	var aim_angle = heading+PI if rear else (yaw_follow if outside else heading)
	if outside: aim_angle -= gaze.x
	var flat = Vector2(-sin(aim_angle),-cos(aim_angle))
	var slope = (player.sim.ground_at(player.pos+flat*4.0)-player.sim.ground_at(player.pos-flat*2.0))/6.0
	var grade = clampf(slope,-0.53,0.53)
	current_pitch = grade if cut else lerpf(current_pitch,grade,1.0-exp(-10.0*dt))
	var speed_ratio = clampf(player.speed/240.0,0.0,1.0) * speed_effect
	fov_extra = lerpf(fov_extra,8.5*speed_effect if player.boosting else 0.0,1-exp(-5*dt))
	shake = move_toward(shake,0.0,dt*1.1)
	var jolt = Vector3(randf()-.5,randf()-.5,0)*shake if vibrate and shake > 0 else Vector3.ZERO
	match mode:
		CHASE, FAR:
			_far = move_toward(_far, float(mode == FAR), dt*2.2)
			_chase(dt, Vector3(flat.x,0,flat.y), smoothstep(0.0, 1.0, _far), speed_ratio, jolt)
		CINEMATIC: _cinematic(dt, jolt)
		_: _mounted(mode, speed_ratio, jolt)

# Held keys turn the head, a stick points it. Letting go looks ahead again.
func _look(dt: float, mode: int) -> void:
	var side = Input.get_action_strength("look_right") - Input.get_action_strength("look_left")
	var up = Input.get_action_strength("look_up") - Input.get_action_strength("look_down")
	var reach = Vector2(1.6, 0.55) if mode == COCKPIT else (Vector2(2.6, 0.45) if mode in [CHASE, FAR] else Vector2(1.6, 0.5))
	reach *= minf(look, 1.15)
	gaze = gaze.lerp(Vector2(side, up)*reach, 1.0-exp(-7.5*look*dt))

func _chase(dt: float, fwd: Vector3, back: float, speed_ratio: float, jolt: Vector3) -> void:
	var origin = player.drawn().origin
	var distance = (lerpf(6.35,9.4,back)+speed_ratio*.85) * distance_scale
	var height = lerpf(2.84,3.75,back) * lerpf(1.0, distance_scale, 0.6) - gaze.y*3.4
	var wish = origin - fwd * distance + Vector3.UP * (height - current_pitch*distance)
	# Come in at once when a wall is behind the car, drift back out gently.
	var clear = _clear_eye(origin, wish)
	var free = Vector2(clear.x-origin.x, clear.z-origin.z).length() / distance
	_boom = free if free < _boom else lerpf(_boom, free, 1.0-exp(-4.0*dt))
	var eye = origin - fwd * distance * _boom + Vector3.UP * (height - current_pitch*distance*_boom)
	eye.y = maxf(eye.y,player.sim.ground_at(Vector2(eye.x,eye.z))+(1.1 if gaze.y < 0.05 else 0.5))
	eye = _under_vault(eye)
	var focus = origin + fwd*5.8 + Vector3.UP*(1.08+current_pitch*5.8+maxf(0.0,gaze.y)*4.0)
	fov = 57.0 + speed_ratio*8.0 + fov_extra + fov_offset
	look_at_from_position(eye+jolt,focus)

# Views bolted to the car. They pitch with it, so the bonnet stays put on hills.
func _mounted(mode: int, speed_ratio: float, jolt: Vector3) -> void:
	var seat = Vector3(0,1.13,-1.23)
	if dashboard:
		match mode:
			COCKPIT: seat = dashboard.eye
			HOOD: seat = dashboard.bonnet
			BUMPER: seat = dashboard.bumper
			ROOF: seat = Vector3(0,dashboard.roof_height()+.24,-.10)
	var car: Transform3D = player.drawn()
	var tilt = Basis.from_euler(Vector3((-.10 if mode == COCKPIT else -.067)+gaze.y, -gaze.x, 0))
	if mode == COCKPIT:
		# The neck: looking over a shoulder also moves the head sideways and forward.
		var turn = clampf(gaze.x/1.6,-1,1)
		seat += Vector3(turn*.07, minf(seat_height, dashboard.headroom), -absf(turn)*.05)
		jolt *= .25
		if dashboard:
			# The same pose as the camera, to the bit: a cabin half a metre away shows every
			# difference between two ways of smoothing as a tremble.
			dashboard.global_transform = car * Transform3D(Basis.IDENTITY, Vector3(0, dashboard.rise(), 0))
	fov = (68.0 if mode==COCKPIT else 69.0) + speed_ratio*5.0 + fov_extra + fov_offset
	if mode == COCKPIT: fov = _cabin_fov(fov)
	global_transform = Transform3D(car.basis.orthonormalized() * tilt, car * seat + jolt)

# The angle is measured upright. On a long phone screen the same number would show far more to
# the sides, stretch the door and push the instruments away, so the width is held instead.
func _cabin_fov(upright: float) -> float:
	var screen := get_viewport().get_visible_rect().size
	var wide := maxf(1.0, screen.x / maxf(screen.y, 1.0)) / (16.0 / 9.0)
	return upright if wide <= 1.0 else rad_to_deg(2.0 * atan(tan(deg_to_rad(upright) * 0.5) / lerpf(1.0, wide, 0.75)))

# Cuts between a trackside camera ahead of the car, a low tracking shot and a crane.
func _cinematic(dt: float, jolt: Vector3) -> void:
	var origin = player.drawn().origin + Vector3.UP*.75
	_shot_left -= dt
	var kind = _shot % 3
	var gone = kind == 0 and (_spot.distance_to(origin) > 78.0 or _hidden(_spot, origin))
	if _shot_left <= 0.0 or gone:
		if last_view == CINEMATIC and _shot_left != 0.0: _shot += 1
		_shot_left = SHOT_TIME
		kind = _shot % 3
		if kind == 0 and not _trackside(origin):
			_shot += 1
			kind = 1
	var t = 1.0 - _shot_left / SHOT_TIME
	var side = -1.0 if (_shot / 3) % 2 == 0 else 1.0
	var eye = _spot
	fov = 40.0
	if kind == 0:
		fov = clampf(rad_to_deg(2.0*atan(5.2/maxf(4.0,_spot.distance_to(origin)))), 11.0, 62.0)
	else:
		var angle = player.yaw + (side*lerpf(1.95,2.65,t) if kind == 1 else side*lerpf(2.4,-.5,smoothstep(0,1,t))) - gaze.x
		var reach = 5.4 if kind == 1 else 9.0
		eye = origin + Vector3(sin(angle),0,cos(angle))*reach + Vector3.UP*(-.15 if kind == 1 else lerpf(1.2,4.6,t))
		eye = _clear_eye(origin, eye)
		eye.y = maxf(eye.y, player.sim.ground_at(Vector2(eye.x,eye.z))+.38)
		eye = _under_vault(eye)
		fov = 48.0
	look_at_from_position(eye+jolt*.3, origin)

func _trackside(origin: Vector3) -> bool:
	var way: Vector2 = player.velocity.normalized() if player.speed > 18 else Vector2(-sin(player.yaw),-cos(player.yaw))
	for ahead in [46.0, 30.0, 17.0]:
		for side in ([1.0,-1.0] if _shot % 2 == 0 else [-1.0,1.0]):
			var id: int = roads.segment_at(player.pos + way*ahead, player.sim.segment)
			if roads.in_tunnel(id): return false # no pavement to stand on
			var spot: Vector2 = roads.closest(player.pos + way*ahead, id) + Vector2(-way.y,way.x)*side*(roads.half_width(id)+SIDEWALK)
			_spot = Vector3(spot.x, player.sim.ground_at(spot)+[1.0,2.6,4.2][(_shot/3)%3], spot.y)
			if roads.clearance(spot, id) > -2.0 and not _hidden(_spot, origin): return true
	return false

func _hidden(eye: Vector3, target: Vector3) -> bool:
	var clear = _clear_eye(target, eye)
	return Vector2(clear.x-eye.x, clear.z-eye.z).length() > .5

# The scenery has no physics colliders. Shorten the boom before it goes
# through roadside buildings, using the same road boundary as the cars.
func _clear_eye(origin: Vector3, eye: Vector3) -> Vector3:
	var start = Vector2(origin.x, origin.z)
	var end = Vector2(eye.x, eye.z)
	var length = start.distance_to(end)
	var steps = maxi(1, ceili(length / 1.5))
	for i in range(1, steps + 1):
		var point = start.lerp(end, float(i) / steps)
		if _beyond(point):
			# Refine the edge so a slow orbit doesn't jump by a whole step.
			var lo = float(i - 1) / steps
			var hi = float(i) / steps
			for j in 7:
				var mid = (lo + hi) * 0.5
				point = start.lerp(end, mid)
				if _beyond(point):
					hi = mid
				else:
					lo = mid
			var safe = start.lerp(end, lo)
			return Vector3(safe.x, eye.y, safe.y)
	return eye

# Outside the space between the buildings, or through the wall of a tunnel.
func _beyond(point: Vector2) -> bool:
	var id: int = roads.segment_at(point, player.sim.segment)
	if roads.in_tunnel(player.sim.segment) and absf(roads.altitude(point, id) - player.drawn().origin.y) > 3.0: return true # a road over the hill
	return roads.clearance(point, id) > (.1 if roads.in_tunnel(id) else 3.5)

func _under_vault(eye: Vector3) -> Vector3:
	var point = Vector2(eye.x,eye.z)
	if roads.in_tunnel(roads.segment_at(point, player.sim.segment)): eye.y = minf(eye.y, player.sim.ground_at(point)+VAULT)
	return eye

func photo() -> void:
	if dashboard: dashboard.visible = false
	car_body.visible = true
	var center = player.drawn().origin + Vector3.UP*.86
	var angle = player.yaw + orbit
	var ray = Vector3(sin(angle)*cos(elevation),sin(elevation),cos(angle)*cos(elevation))
	var eye = _clear_eye(center, center + zoom*ray)
	eye.y = maxf(eye.y,player.sim.ground_at(Vector2(eye.x,eye.z))+.28)
	eye = _under_vault(eye)
	fov = 42
	look_at_from_position(eye,center)
