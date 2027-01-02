extends Resource
## Physical description of one vehicle. Values are SI unless noted. Tyre and
## engine figures are scaled for arcade pace, so treat them as game balance.

@export var id := ""
@export var title := ""
@export var style := ""
@export var maker := ""
## Mesh index understood by cars.gd.
@export var model := 0
@export var electric := false
@export var mass := 1350.0
## Share of the static weight on the front axle.
@export var front_weight := 0.52
@export var wheelbase := 2.64
@export var cg_height := 0.46
@export var wheel_radius := 0.34
## Share of engine torque sent to the front axle: 0 rear drive, 1 front drive.
@export var front_drive := 0.0
## Dry friction relative to the reference sports tyre.
@export var tire_grip := 1.0
## Share of the usual power the driven wheels can put down.
@export var traction := 1.0
## Share of grip lost on a fully wet road.
@export var wet_loss := 0.23
## How far tyres and springs are made for gravel and dirt: 0 a road car, 1 an off-roader.
@export var off_road := 0.0
## Peak engine torque in Nm, and the normalised curve sampled from idle to redline.
@export var torque := 480.0
@export var curve := PackedFloat32Array([0.62, 0.80, 0.93, 1.0, 0.99, 0.90, 0.74])
@export var idle_rpm := 900.0
@export var redline := 8000.0
## Engine and flywheel drag, as a share of peak torque at the redline.
@export var engine_braking := 0.17
@export var gears := PackedFloat32Array([4.0, 2.55, 1.82, 1.40, 1.12, 0.90])
@export var final_drive := 4.1
@export var shift_time := 0.105
## How quickly the engine follows the pedal, per second: about 30 for an electric motor,
## 16 for a sports engine, 9 for an early turbocharger.
@export var throttle_rate := 16.0
## Drag force = drag * speed^2; downforce = downforce * speed^2 (newtons, m/s).
@export var drag := 1.0
@export var downforce := 0.55
## Peak brake deceleration in m/s^2 and front bias.
@export var brakes := 22.0
@export var brake_bias := 0.62
@export var steer_lock := 0.56
## 0 = eager to rotate, 1 = very stable.
@export var stability := 0.5
@export var suspension := 1.0
## Extra acceleration in m/s^2 while boosting.
@export var nitro_power := 8.5
## Litres, and litres burnt per megajoule of engine work.
@export var tank := 55.0
@export var burn := 0.42
## Half width and half length for contact, in metres.
@export var half_width := 0.98
@export var half_length := 2.22
## Voice of the engine: cylinders (0 = electric) and pitch factor.
@export var cylinders := 4
@export var voice_pitch := 1.0


func torque_at(rpm: float) -> float:
	var last := curve.size() - 1
	var x := clampf((rpm - idle_rpm) / (redline - idle_rpm), 0.0, 1.0) * last
	var i := mini(int(x), last - 1)
	return torque * lerpf(curve[i], curve[i + 1], x - i)


func gear_speed(gear: int) -> float:
	## Road speed at the redline in a forward gear, in m/s.
	return redline * TAU / 60.0 * wheel_radius / (gears[gear - 1] * final_drive)


func peak_power_kw() -> float:
	var best := 0.0
	for i in 41:
		var rpm := lerpf(idle_rpm, redline, i / 40.0)
		best = maxf(best, torque_at(rpm) * rpm * TAU / 60000.0)
	return best
