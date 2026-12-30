extends RefCounted
## Steering by turning the device like a wheel. The engine already reports sensors in
## screen directions, so both landscape orientations give the same signs.

const RANGES := [42.0, 34.0, 27.0, 21.0, 16.0] # degrees for full lock
const DEAD := 2.0
const CURVE := 1.25
const FOLLOW := 9.0 # how fast the smoothed angle follows gravity

var angle := 0.0 # degrees, positive with the right edge down
var working := false


## How far the right edge of the screen hangs down, whatever the backward lean.
static func roll(gravity: Vector3) -> float:
	var length := gravity.length()
	return rad_to_deg(asin(clampf(gravity.x / length, -1.0, 1.0))) if length > 0.5 else 0.0


## Steering from -1 (left) to 1 (right).
static func steer(degrees: float, neutral: float, sensitivity: int) -> float:
	var turned := degrees - neutral
	var full: float = RANGES[clampi(sensitivity, 0, RANGES.size() - 1)]
	var amount := clampf((absf(turned) - DEAD) / (full - DEAD), 0.0, 1.0)
	return signf(turned) * pow(amount, CURVE)


static func gravity() -> Vector3:
	var pull := Input.get_gravity()
	return pull if pull.length_squared() > 1.0 else Input.get_accelerometer()


static func present() -> bool:
	return gravity().length_squared() > 1.0


## The gyroscope gives a quick answer; gravity keeps it from drifting away.
func step(dt: float) -> void:
	var pull := gravity()
	if pull.length_squared() <= 1.0:
		working = false
		return
	if not working:
		working = true
		angle = roll(pull)
		return
	var spin := Input.get_gyroscope()
	var rate := (spin.z * pull.y - spin.y * pull.z) / pull.length()
	angle += rad_to_deg(rate) / maxf(0.35, cos(deg_to_rad(angle))) * dt
	angle = lerpf(angle, roll(pull), 1.0 - exp(-FOLLOW * dt))
	angle = clampf(angle, -90.0, 90.0)
