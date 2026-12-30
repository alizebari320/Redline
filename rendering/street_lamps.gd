extends Node3D
## Street lighting for the whole map without a single real-time light: a top-down map
## of light around the player that every surface looks up by position, and a small halo
## at each lamp. The map is drawn on a worker thread whenever lamps load or the player
## has moved on, so a change costs the game no more than one texture upload.
##
## A lamp group is any node in "street_lamps" whose meta "posts" holds a MultiMesh
## buffer: 12 floats per post, standing at its origin and leaning along local +Z.

const METRES := 2.0 # per texel
const TEXELS := 800
const SHIFT := 220.0 # distance from the middle of the map before it is moved
const REACH := 32.0
const HEIGHT := 10.0 # a little higher than the posts, for a soft pool over four lanes
const LEAN := 5.5 # light is thrown out over the carriageway
const BASE := 8.0 # metres below zero that the height channel can hold

var _map := ImageTexture.new()
var _halos := MultiMeshInstance3D.new()
var _kernel := PackedByteArray()
var _span := int(REACH / METRES)
var _origin := Vector2.INF
var _stamp := 0
var _wait := 0.0
var _task := -1
var _on := false
# Shared with the worker, which owns them until its task is done.
var _posts: Array[PackedFloat32Array] = []
var _next_origin := Vector2.ZERO
var _pixels := PackedByteArray()
var _spots := PackedFloat32Array()


func _init() -> void:
	name = "StreetLamps"
	for y in range(-_span, _span + 1):
		for x in range(-_span, _span + 1):
			var d2 := (x * x + y * y) * METRES * METRES
			# Inverse square with the lamp's cosine, faded to zero at the rim.
			var light := pow(HEIGHT * HEIGHT / (HEIGHT * HEIGHT + d2), 1.5) * maxf(0.0, 1.0 - d2 / (REACH * REACH))
			_kernel.append(int(light * 200.0))
	var glow := QuadMesh.new()
	glow.material = ShaderMaterial.new()
	glow.material.shader = preload("res://rendering/halo.gdshader")
	_halos.multimesh = MultiMesh.new()
	_halos.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_halos.multimesh.mesh = glow
	_halos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halos.visible = false
	add_child(_halos)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func set_lit(on: bool) -> void:
	_on = on
	_halos.visible = on and _halos.multimesh.instance_count > 0


func follow(dt: float, p: Vector2) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_publish()
	_wait -= dt
	var away := INF if not _origin.is_finite() else p.distance_to(_origin + Vector2.ONE * TEXELS * METRES * 0.5)
	if _wait > 0.0 and away < SHIFT * 2.0:
		return
	_wait = 0.5
	var stamp := 7
	_posts.clear()
	for group in get_tree().get_nodes_in_group("street_lamps"):
		stamp = hash(stamp ^ group.get_instance_id())
		_posts.append(group.get_meta("posts"))
	if stamp == _stamp and away < SHIFT:
		return
	_stamp = stamp
	_next_origin = ((p / METRES).round() - Vector2.ONE * TEXELS * 0.5) * METRES
	if away > SHIFT * 2.0:
		# Start of a drive or a jump across the map: the new place must be lit at once.
		_draw()
		_publish()
	else:
		_task = WorkerThreadPool.add_task(_draw, false, "street lamps")


func _draw() -> void:
	var data := PackedByteArray()
	data.resize(TEXELS * TEXELS * 2)
	var nearest := PackedByteArray()
	nearest.resize(TEXELS * TEXELS)
	var spots := PackedFloat32Array()
	var wide := _span * 2 + 1
	for buffer in _posts:
		for i in range(0, buffer.size(), 12):
			# Columns of the post's basis: local +Z is (2, 6, 10), its place (3, 7, 11).
			var foot := Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11])
			var lean := Vector2(buffer[i + 2], buffer[i + 10])
			var at := (Vector2(foot.x, foot.z) + lean * LEAN - _next_origin) / METRES - Vector2(0.5, 0.5)
			var cx := roundi(at.x)
			var cy := roundi(at.y)
			if cx < -_span or cy < -_span or cx >= TEXELS + _span or cy >= TEXELS + _span:
				continue
			spots.append_array(PackedFloat32Array([1, 0, 0, foot.x + lean.x * 1.28, 0, 1, 0, foot.y + 8.36, 0, 0, 1, foot.z + lean.y * 1.28]))
			var level := clampi(roundi(foot.y + BASE), 0, 255)
			for y in range(maxi(0, cy - _span), mini(TEXELS, cy + _span + 1)):
				var from := (y - cy + _span) * wide - cx + _span
				var row := y * TEXELS
				for x in range(maxi(0, cx - _span), mini(TEXELS, cx + _span + 1)):
					var add := _kernel[from + x]
					if add == 0: continue
					var k := row + x
					data[k * 2] = mini(255, data[k * 2] + add)
					if add > nearest[k]:
						nearest[k] = add
						data[k * 2 + 1] = level
	_pixels = data
	_spots = spots


func _publish() -> void:
	var picture := Image.create_from_data(TEXELS, TEXELS, false, Image.FORMAT_RG8, _pixels)
	if _map.get_width() == 0:
		_map.set_image(picture)
		RenderingServer.global_shader_parameter_set("lamp_map", _map)
	else:
		_map.update(picture)
	_origin = _next_origin
	var size := 1.0 / (TEXELS * METRES)
	RenderingServer.global_shader_parameter_set("lamp_rect", Vector4(_origin.x, _origin.y, size, size))
	_halos.multimesh.instance_count = _spots.size() / 12
	if not _spots.is_empty():
		_halos.multimesh.buffer = _spots
	set_lit(_on)
