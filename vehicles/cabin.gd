extends "res://core/module.gd"
## Keeps the cockpit in step with the car while somebody looks at it, and hands
## the camera settings to the camera.


func settings_changed(settings: Dictionary) -> void:
	var camera = game.camera
	camera.distance_scale = [0.84, 1.0, 1.25][settings.camera_distance]
	camera.fov_offset = [-6.0, 0.0, 7.0, 14.0][settings.fov]
	camera.look = [0.6, 0.8, 1.0, 1.25, 1.5][settings.look]
	camera.seat_height = [-0.045, 0.0, 0.03, 0.055][settings.seat]
	camera.speed_effect = float(settings.speed_effect)


func frame(dt: float) -> void:
	var cabin: Node3D = game.camera.dashboard
	if is_instance_valid(cabin) and cabin.visible:
		cabin.refresh(dt, game)
