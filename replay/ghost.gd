extends RefCounted
## One recorded lap for ghost racing. No nodes, no roads, safe to use from any mode.
##
##   const Ghost = preload("res://replay/ghost.gd")
##   var lap := Ghost.new()                # recording
##   lap.start(car_id, paint, wheel, wing)
##   lap.record(dt, player.sim, player.position.y)   # every fixed step while racing
##   lap.finish(clock)                     # seconds; keeps the final sample
##   lap.store("ridge")                    # user://ghosts/ridge.ghost, only if you want it kept
##
##   var rival := Ghost.fetch("ridge")     # null when there is none or it is damaged
##   var car := rival.body()               # a translucent car node; add_child() and free() it yourself
##   rival.pose(car, clock)                # place it for this moment of the race
##   rival.sample(clock)                   # or read pos, yaw, speed ... (Clip.Sample, reused)
##   rival.time                            # finishing time to beat
##
## Up to MAX_SECONDS at 20 samples a second: 24 KB per minute.

const Clip = preload("res://replay/clip.gd")
const Cars = preload("res://cars.gd")
const DIR := "user://ghosts"
const MAGIC := "RLGH"
const VERSION := 1
const HEADER := 24
const MAX_SECONDS := 600
const MAX_SAMPLES := MAX_SECONDS * Clip.RATE
## Works the same in every renderer, unlike GeometryInstance3D.transparency.
const GLASS := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
uniform vec4 tint : source_color;
void fragment() {
    float rim = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 2.0);
    ALBEDO = tint.rgb * (0.55 + 0.9 * rim);
    ALPHA = 0.22 + 0.5 * rim;
}
"""

static var _shader: Shader

var car_id := 0
var paint := Color.WHITE
var wheel := 0
var wing := false
## Finishing time in seconds, 0 while unfinished.
var time := 0.0
var count := 0

var _data := PackedByteArray()
var _wait := 0.0
var _last := Vector2.INF
var _in := Clip.Sample.new()
var _a := Clip.Sample.new()
var _b := Clip.Sample.new()
var _out := Clip.Sample.new()


func start(id: int = 0, color: Color = Color.WHITE, wheels: int = 0, spoiler: bool = false) -> void:
	car_id = id
	paint = color
	wheel = wheels
	wing = spoiler
	time = 0.0
	count = 0
	_wait = 0.0
	_last = Vector2.INF
	_data.resize(0)


## Feed every simulation step. Returns false once the recording is full.
func record(dt: float, sim, height: float = 0.0) -> bool:
	_wait -= dt
	if _wait > 0.0001 and count > 0:
		return true
	if count >= MAX_SAMPLES:
		return false
	_wait += 1.0 / Clip.RATE if count > 0 else 1.0 / Clip.RATE + dt
	_push(sim, height)
	return true


func finish(seconds: float) -> void:
	time = maxf(0.0, seconds)


func length() -> float:
	return maxf(0.0, (count - 1) / float(Clip.RATE))


func _push(sim, height: float) -> void:
	_in.pos = Vector3(sim.pos.x, height, sim.pos.y)
	_in.yaw = sim.yaw
	_in.roll = sim.roll
	_in.speed = absf(sim.speed)
	_in.steer = sim.steer_angle
	_in.rpm = sim.rpm
	_in.gear = sim.gear
	_in.drift = sim.drift
	_in.flags = (Clip.BRAKE if sim.braking else 0) | (Clip.BOOST if sim.boosting else 0)
	if _last.is_finite() and _last.distance_to(sim.pos) > 9.0:
		_in.flags |= Clip.CUT
	_last = sim.pos
	# Grow in blocks of ten seconds instead of on every sample.
	if (count + 1) * Clip.SIZE > _data.size():
		_data.resize(_data.size() + 10 * Clip.RATE * Clip.SIZE)
	Clip.encode(_data, count * Clip.SIZE, _in)
	count += 1


## The returned object is reused by the next call. "present" is false for an empty ghost.
func sample(seconds: float) -> Clip.Sample:
	_out.present = false
	if count > 0:
		var x := clampf(seconds * Clip.RATE, 0.0, count - 1.0)
		var i := mini(int(x), maxi(0, count - 2))
		Clip.decode(_data, i * Clip.SIZE, _a)
		Clip.decode(_data, mini(i + 1, count - 1) * Clip.SIZE, _b)
		Clip.blend(_a, _b, x - i, _out)
	return _out


func body() -> Node3D:
	var car: Node3D = Cars.build(Cars.model(car_id), paint, wheel, wing, true)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = GLASS
	var glass := ShaderMaterial.new()
	glass.shader = _shader
	glass.set_shader_parameter("tint", paint.lerp(Color("7ff4ee"), 0.55))
	for part in car.find_children("*", "GeometryInstance3D", true, false):
		if part.name == "Contact":
			part.visible = false
			continue
		part.material_override = glass
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return car


func pose(car: Node3D, seconds: float) -> void:
	var s := sample(seconds)
	car.visible = s.present
	car.position = s.pos
	car.rotation = Vector3(s.pitch, s.yaw, 0.0)
	Cars.animate(car, fmod(seconds * s.speed / 1.206, TAU), s.steer, s.flags & Clip.BRAKE != 0, false, -1.0, s.flags & Clip.BOOST != 0)


# --- Storage ----------------------------------------------------------------

func to_bytes() -> PackedByteArray:
	var out := MAGIC.to_ascii_buffer()
	out.resize(HEADER)
	out[4] = VERSION
	out[5] = clampi(car_id, 0, 255)
	out[6] = clampi(wheel, 0, 63)
	out[7] = int(wing)
	out.encode_u32(8, paint.to_rgba32())
	out.encode_u32(12, count)
	out.encode_double(16, time)
	return out + _data.slice(0, count * Clip.SIZE)


## Returns "" or the reason the data was refused. Leaves the ghost empty on refusal.
func from_bytes(data: PackedByteArray) -> String:
	start()
	if data.size() < HEADER or data.slice(0, 4) != MAGIC.to_ascii_buffer():
		return "This is not a ghost."
	if data[4] != VERSION:
		return "This ghost needs another version of the game."
	var samples := data.decode_u32(12)
	var seconds := data.decode_double(16)
	if samples < 1 or samples > MAX_SAMPLES or data.size() != HEADER + samples * Clip.SIZE or not is_finite(seconds) or seconds < 0.0 or seconds > 86400.0:
		return "The ghost is damaged."
	car_id = data[5]
	wheel = data[6] & 63
	wing = data[7] == 1
	paint = Color.hex(data.decode_u32(8))
	count = samples
	time = seconds
	_data = data.slice(HEADER)
	return ""


static func _path(key: String) -> String:
	return "%s/%s.ghost" % [DIR, key.to_lower().validate_filename().replace(".", "_").left(64)]


func store(key: String) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := _path(key)
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if not file or not file.store_buffer(to_bytes()):
		return false
	file.close()
	return DirAccess.rename_absolute(path + ".new", path) == OK


static func fetch(key: String):
	var path := _path(key)
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > HEADER + MAX_SAMPLES * Clip.SIZE:
		return null
	var ghost = load("res://replay/ghost.gd").new()
	return ghost if ghost.from_bytes(file.get_buffer(file.get_length())).is_empty() else null
