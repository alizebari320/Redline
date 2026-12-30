extends RefCounted
## Shows the city for the first time behind the loading screen, one kind of surface per
## frame. The first use of a shader makes the driver compile it, which can take a phone
## a good part of a second; all of them at once would look like a hang.


## Everything drawable that is visible now, sorted by the shaders it uses.
static func groups(world: Node) -> Array[Array]:
	var found := {}
	for item: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if not item.is_visible_in_tree():
			continue
		var kind := [item.get_class()]
		for material in _materials(item):
			var key: Variant = material.shader if material is ShaderMaterial else material
			if key not in kind: kind.append(key)
		if not found.has(kind): found[kind] = []
		found[kind].append(item)
	var out: Array[Array] = []
	out.assign(found.values())
	return out


static func _materials(item: GeometryInstance3D) -> Array:
	if item.material_override:
		return [item.material_override]
	var mesh: Mesh = null
	if item is MeshInstance3D: mesh = item.mesh
	elif item is MultiMeshInstance3D and item.multimesh: mesh = item.multimesh.mesh
	var out := []
	if mesh:
		for i in mesh.get_surface_count():
			var own: Material = item.get_surface_override_material(i) if item is MeshInstance3D else null
			if own == null: own = mesh.surface_get_material(i)
			if own: out.append(own)
	return out
