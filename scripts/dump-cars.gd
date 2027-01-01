extends SceneTree
## First step of scripts/bake-cabins.py: packed car meshes back to plain arrays.
##   godot --headless --path . --script res://scripts/dump-cars.gd -- FOLDER CAR ...


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for car: String in args.slice(1):
		for part: String in ["body-3", "rim"]:
			var path := "res://vehicles/models/%s/%s.res" % [car, part]
			if ResourceLoader.exists(path): _mesh(load(path), "%s/%s-%s" % [args[0], car, part])
		var info := FileAccess.open("%s/%s.json" % [args[0], car], FileAccess.WRITE)
		info.store_string(JSON.stringify(load("res://vehicles/models/%s/info.res" % car).get_meta("info"), "", true, true))
	quit()


func _mesh(mesh: Mesh, target: String) -> void:
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var out := FileAccess.open("%s.%d.bin" % [target, i], FileAccess.WRITE)
		out.store_32(arrays[Mesh.ARRAY_VERTEX].size())
		out.store_32(arrays[Mesh.ARRAY_INDEX].size())
		for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
			out.store_buffer(arrays[kind].to_byte_array())
