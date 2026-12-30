extends RefCounted
## Cars move at 60 steps a second whatever the frame rate. These two helpers draw them
## between the steps, so neither they nor the camera that follows them judder.


## What is animated once per frame inside the car (springs, wheels, cabin) stays exact.
static func start(car: Node3D) -> void:
	car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	for part in car.get_children():
		part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Move the car by one step. A jump is shown as a jump.
static func move(car: Node3D, place: Vector3, angles: Vector3) -> void:
	var jumped := car.position.distance_squared_to(place) > 25.0
	car.position = place
	car.rotation = angles
	if jumped and car.is_inside_tree(): car.reset_physics_interpolation()
