extends "res://core/module.gd"
## Records the last minutes of driving and plays recordings back.
## Open the list with game.command("page:replays"); replay/viewer.gd does the showing.
##
## Any system may offer more vehicles to the recorder by having a method
##   replay_cars() -> Array[Node3D]     # car nodes made by cars.gd
## on traffic, the active mode or a module. Without it, car nodes that are direct
## children of those are found automatically.

const Clip = preload("res://replay/clip.gd")
const Cars = preload("res://cars.gd")
const Dress = preload("res://vehicles/customization.gd")
const Registry = preload("res://missions/registry.gd")
const DIR := "user://replays"
const MAX_SAVED := 60
const NEAR := 220.0
const FAR := 300.0

var clip := Clip.new()
var viewer
## The recording being watched, or null.
var watching
var watching_name := ""

var _wait := 0.0
var _scan := 0
var _last := Vector2.INF
var _slots: Array[Node3D] = []
var _nodes: Array[Node3D] = []
var _spots: Array[Vector3] = []
var _s := Clip.Sample.new()


func setup(owner) -> void:
	super(owner)
	_slots.resize(Clip.SLOTS)
	_spots.resize(Clip.SLOTS)


func reset_drive() -> void:
	_forget()
	clip.clear()
	_wait = 0.0
	_scan = 0
	_last = Vector2.INF


func _forget() -> void:
	_slots.fill(null)
	_nodes.clear()


func drive_step(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0001:
		return
	_wait += 1.0 / Clip.RATE
	if clip.frames == 0:
		_wait = 1.0 / Clip.RATE
		clip.meta = {"mode": game.mode, "hour": float(game.climate.hour), "weather": int(game.profile.settings.weather),
			"time": int(game.profile.settings.time), "date": Time.get_datetime_string_from_system(false, true)}
	clip.begin_frame()
	_player()
	if _scan % 10 == 0:
		_find()
	_scan += 1
	for slot in range(1, Clip.SLOTS):
		var car := _slots[slot]
		if car == null:
			continue
		if not is_instance_valid(car) or not car.is_inside_tree() or not car.is_visible_in_tree():
			_slots[slot] = null
			clip.leave(slot)
			continue
		_other(slot, car)


func _player() -> void:
	var sim = game.player.sim
	if clip.cast.is_empty():
		var id: int = game.player.car_id
		var custom: Dictionary = game.profile.cars[id]
		clip.enter(0, Cars.model(id), game.profile.paint(id), custom.wheel, custom.wing, true, id, Dress.clean(id, custom.get("custom")))
	_s.pos = game.player.position
	_s.yaw = sim.yaw
	_s.pitch = game.player.rotation.x
	_s.roll = sim.roll
	_s.speed = absf(sim.speed)
	_s.steer = sim.steer_angle
	_s.rpm = sim.rpm
	_s.gear = sim.gear
	_s.drift = sim.drift
	_s.flags = (Clip.BRAKE if sim.braking else 0) | (Clip.BOOST if sim.boosting else 0) | (Clip.LIGHTS if game.headlights.visible else 0)
	if _last.is_finite() and _last.distance_to(sim.pos) > 9.0:
		_s.flags |= Clip.CUT
	_last = sim.pos
	clip.write(0, _s)


func _other(slot: int, car: Node3D) -> void:
	var travelled := car.global_position - _spots[slot]
	var fresh := not _spots[slot].is_finite()
	_spots[slot] = car.global_position
	_s.pos = car.global_position
	_s.yaw = car.global_rotation.y
	_s.pitch = car.global_rotation.x
	_s.roll = 0.0
	_s.speed = 0.0 if fresh else travelled.length() * Clip.RATE * 3.6
	_s.steer = 0.0
	_s.rpm = 900.0
	_s.gear = 1 if fresh or travelled.dot(-car.global_basis.z) >= -0.05 else -1
	_s.drift = 0.0
	var lamps: Vector4 = car.get("state") if car.get("state") is Vector4 else Vector4.ZERO
	_s.flags = (Clip.BRAKE if lamps.x > 0.5 else 0) | (Clip.LIGHTS if lamps.y > 0.5 else 0) | (Clip.BOOST if lamps.w > 0.5 else 0) \
		| (Clip.SIREN if lamps.z != 0.0 else 0)
	if fresh or travelled.length() > 9.0:
		_s.flags |= Clip.CUT
		_s.speed = 0.0
	clip.write(slot, _s)


## Keep the nearest cars on stage. Twice a second is enough: they are 200 m away when they appear.
func _find() -> void:
	_nodes.clear()
	_collect(game.traffic)
	if game.traffic.get("police") is Node:
		_collect(game.traffic.police)
	if game.activity:
		_collect(game.activity)
	for module in game.modules.values():
		if module != self and module.has_method("replay_cars"):
			_collect(module)
	var here: Vector3 = game.player.position
	for slot in range(1, Clip.SLOTS):
		var car := _slots[slot]
		if car != null and (not is_instance_valid(car) or car.global_position.distance_to(here) > FAR):
			_slots[slot] = null
			clip.leave(slot)
	for slot in range(1, Clip.SLOTS):
		if _slots[slot] != null:
			continue
		var best: Node3D = null
		var range_left := NEAR
		for car in _nodes:
			if car in _slots:
				continue
			var d := car.global_position.distance_to(here)
			if d < range_left:
				range_left = d
				best = car
		if best == null:
			return
		_slots[slot] = best
		_spots[slot] = Vector3.INF
		var look := describe(best)
		clip.enter(slot, look.id, look.paint, look.wheel, look.wing, false, look.car, look.custom)


func _collect(source: Node) -> void:
	var cars: Array = source.replay_cars() if source.has_method("replay_cars") else source.get_children()
	for car: Node in cars:
		if car is Cars.Vehicle and car.is_visible_in_tree() and _nodes.size() < 96:
			_nodes.append(car)


## Which model a car node is, read from its shared mesh.
static func describe(car: Node3D) -> Dictionary:
	var out := {"id": 0, "paint": Color.WHITE, "wheel": 0, "wing": false, "car": -1, "custom": {}}
	if car.has_meta("look"):
		out.merge(car.get_meta("look"), true)
		return out
	var tint: Variant = car.finish.get_shader_parameter("paint") if car.finish else null
	if tint is Color:
		out.paint = tint
	for key: Variant in Cars._bodies:
		if car.shell and Cars._bodies[key] == car.shell.mesh:
			out.id = key.x
			out.wing = key.y != 0
			break
	return out


# --- Watching ---------------------------------------------------------------

## Show a recording: null means the drive that was just recorded.
func watch(recording = null, label: String = "") -> bool:
	watching = clip.copy() if recording == null else recording
	watching_name = label
	if watching.frames < 2:
		watching = null
		return false
	game.command("page:replay")
	return true


func state_changed(state: String) -> void:
	if state == "replay" and watching != null:
		if viewer == null:
			viewer = load("res://replay/viewer.gd").new()
			viewer.name = "Viewer"
			add_child(viewer)
			viewer.open(self, watching)
		game.interface.visible = false
	elif viewer != null:
		viewer.close()
		viewer.free()
		viewer = null
		watching = null
		watching_name = ""


func frame(dt: float) -> void:
	if viewer != null:
		viewer.advance(dt)


func can_watch() -> bool:
	return clip.frames > Clip.RATE


# --- Saved files ------------------------------------------------------------

## Newest first: {file, meta, seconds, size, error}. Reads the headers only.
func saved() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(DIR):
		return out
	var names := DirAccess.get_files_at(DIR)
	names.reverse()
	for file_name in names:
		if not file_name.ends_with(".replay") or out.size() >= MAX_SAVED:
			continue
		var file := FileAccess.open(DIR.path_join(file_name), FileAccess.READ)
		if not file:
			continue
		var entry := {"file": file_name, "meta": {}, "seconds": 0.0, "size": file.get_length(), "error": ""}
		if file.get_length() > Clip.MAX_FILE:
			entry.error = "Too large"
		else:
			var head := Clip.parse_header(file.get_buffer(Clip.PREFIX + Clip.MAX_HEADER))
			entry.error = head.get("error", "")
			if entry.error.is_empty():
				entry.meta = head.meta
				entry.seconds = (head.frames - 1.0) / Clip.RATE
		out.append(entry)
	return out


## Returns "" or the reason it could not be saved. The name becomes "saved_as".
func save(recording) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	if Array(DirAccess.get_files_at(DIR)).filter(func(n): return n.ends_with(".replay")).size() >= MAX_SAVED:
		return "%d replays are saved. Delete one first." % MAX_SAVED
	var data: PackedByteArray = recording.to_bytes()
	if data.size() > Clip.MAX_FILE:
		return "This replay is too large to save."
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "%s/%s-%s.replay" % [DIR, stamp, str(recording.meta.get("mode", "drive")).validate_filename()]
	if FileAccess.file_exists(path):
		path = path.replace(".replay", "-%d.replay" % Time.get_ticks_msec())
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if not file or not file.store_buffer(data):
		return "Could not save. Check available disk space."
	file.close()
	if DirAccess.rename_absolute(path + ".new", path) != OK:
		return "Could not save. Check available disk space."
	saved_as = path.get_file()
	return ""

var saved_as := ""


## A Clip, or a String that says why it cannot be opened.
func fetch(file_name: String) -> Variant:
	if file_name != file_name.get_file():
		return "This is not an Alpha Go replay."
	var file := FileAccess.open(DIR.path_join(file_name), FileAccess.READ)
	if not file:
		return "The replay file is missing."
	if file.get_length() > Clip.MAX_FILE:
		return "The replay file is damaged."
	var out := Clip.new(2)
	var problem := out.from_bytes(file.get_buffer(file.get_length()))
	return out if problem.is_empty() else problem


func remove(file_name: String) -> bool:
	return file_name == file_name.get_file() and file_name.ends_with(".replay") and DirAccess.remove_absolute(DIR.path_join(file_name)) == OK


static func title(meta: Dictionary) -> String:
	return Registry.title(str(meta.get("mode", "free")))
