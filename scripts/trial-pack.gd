extends SceneTree
## Compile the Blender conversion to native meshes before export. This runs only
## in trial.py's temporary project; the app never needs a model importer.

func _initialize() -> void:
	for key in OS.get_cmdline_user_args():
		var data := FileAccess.open("res://" + key + ".bin", FileAccess.READ)
		var model := Node3D.new()
		model.name = key
		for i in 5:
			var part := MeshInstance3D.new()
			part.name = "Coachwork" if i == 0 else "Wheel%d" % (i - 1)
			part.position = Vector3(data.get_float(), data.get_float(), data.get_float())
			if i > 0:
				part.rotation.y = PI if i % 2 else 0.0
				part.scale = Vector3(1, part.position.y, part.position.y)
			var count := data.get_32()
			var triangles := data.get_32()
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = data.get_buffer(count * 12).to_vector3_array()
			arrays[Mesh.ARRAY_NORMAL] = data.get_buffer(count * 12).to_vector3_array()
			arrays[Mesh.ARRAY_TEX_UV] = data.get_buffer(count * 8).to_vector2_array()
			var raw := data.get_buffer(count * 4)
			var colors := PackedColorArray()
			for j in count: colors.append(Color8(raw[4*j], raw[4*j+1], raw[4*j+2], 255))
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_INDEX] = data.get_buffer(triangles * 4).to_int32_array()
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			part.mesh = mesh
			model.add_child(part)
			part.owner = model
		assert(data.get_position() == data.get_length())
		var scene := PackedScene.new()
		if scene.pack(model) != OK or ResourceSaver.save(scene, "res://" + key + ".scn", ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		model.free()
	quit()
