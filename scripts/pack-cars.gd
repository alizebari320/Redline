extends SceneTree
## Second step of scripts/import-cars.py and scripts/import-series.py: raw levels of detail to native meshes.
##   godot --headless --path . --script res://scripts/pack-cars.gd [-- NAME ...]

const FROM := "res://.godot/cars/"
const TO := "res://vehicles/models/"
const Kit = preload("res://vehicles/bodies/kit.gd")
const Imported = preload("res://vehicles/bodies/imported.gd")


func _initialize() -> void:
	var wanted := OS.get_cmdline_user_args()
	var total := 0
	var files := Array(DirAccess.get_files_at(FROM))
	files.sort_custom(func(a, b): return a.ends_with(".json") and not b.ends_with(".json")) # measured before they are fitted out
	for file: String in files:
		var name := file.get_basename()
		var car := name.get_slice("-", 0)
		if not wanted.is_empty() and car not in wanted: continue
		DirAccess.make_dir_recursive_absolute(TO + car)
		var target := "%s%s/%s.res" % [TO, car, name.substr(car.length() + 1) if file.ends_with(".bin") else "info"]
		var result: Resource = _mesh(FROM + file, _fittings(car) if "-body-" in name and not name.ends_with("far") else null) if file.ends_with(".bin") else _info(FROM + file)
		if ResourceSaver.save(result, target, ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		total += FileAccess.get_file_as_bytes(target).size()
	print("PACKED %.2f MB" % (total / 1048576.0))
	quit()


## Plates, lettering and exhausts in the game's own style, for the near levels.
func _fittings(car: String) -> Kit:
	for model: int in Imported.DATA:
		if Imported.DATA[model].id == car:
			if Imported.DATA[model].get("real_wheel", false) and not Imported.DATA[model].get("fit", false): return null
			var kit := Kit.new(model)
			kit.fittings()
			return kit
	return null


func _mesh(path: String, extra: Kit = null) -> ArrayMesh:
	var data := FileAccess.open(path, FileAccess.READ)
	var mesh := ArrayMesh.new()
	# Bit 16 of the number of surfaces: each has a second coordinate, after its colours.
	var head := data.get_32()
	var printed := head & 0x10000 != 0
	for surface in head & 0xffff:
		var count := data.get_32()
		var corners := data.get_32()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = data.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = data.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = data.get_buffer(count * 8).to_vector2_array()
		var raw := data.get_buffer(count * 4)
		var colors := PackedColorArray()
		colors.resize(count)
		for i in count: colors[i] = Color8(raw[4 * i], raw[4 * i + 1], raw[4 * i + 2], 255)
		arrays[Mesh.ARRAY_COLOR] = colors
		if printed: arrays[Mesh.ARRAY_TEX_UV2] = data.get_buffer(count * 8).to_vector2_array()
		arrays[Mesh.ARRAY_INDEX] = data.get_buffer(corners * 4).to_int32_array()
		var far := {}
		for i in data.get_32():
			var error := data.get_float()
			far[error] = data.get_buffer(data.get_32() * 4).to_int32_array()
		if extra and surface == 0:
			if printed:
				var plain := PackedVector2Array()
				plain.resize(extra.points.size())
				plain.fill(Imported.WHITE)
				arrays[Mesh.ARRAY_TEX_UV2].append_array(plain)
			for row: Array in [[Mesh.ARRAY_VERTEX, extra.points], [Mesh.ARRAY_NORMAL, extra.normals], [Mesh.ARRAY_TEX_UV, extra.tags], [Mesh.ARRAY_COLOR, extra.colors]]:
				arrays[row[0]].append_array(row[1])
			for index in extra.indices: arrays[Mesh.ARRAY_INDEX].append(count + index)
		if corners == 0: continue # a bonnet that cannot be seen from the seat
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], far)
	assert(data.get_position() == data.get_length())
	return mesh


## Measurements for body kits and the cockpit, see vehicles/bodies/imported.gd.
func _info(path: String) -> Resource:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for key: String in source.gauge: source.gauge[key].data = PackedFloat32Array(source.gauge[key].data)
	var result := Resource.new()
	result.set_meta("info", source)
	return result
