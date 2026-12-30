extends RefCounted
## One top-down light map for every street light. Surfaces look it up by world
## position, so hundreds of lamps cost one texture read and never pop.

const METRES := 2.0 # per texel
const REACH := 34.0
const HEIGHT := 12.0 # higher than the posts, for a soft pool across four lanes
const LIMIT := 1536


## Find lamp posts by node name or by the group "street_lamps", so new districts only
## have to scatter their posts. A post stands at its origin and leans along local +Z.
static func publish(world: Node) -> int:
	var spots := PackedVector2Array()
	for node: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D", true, false):
		if not (node.is_in_group("street_lamps") or String(node.name).contains("Light")) or node.multimesh == null:
			continue
		var frame := node.global_transform
		for i in node.multimesh.instance_count:
			var head := frame * node.multimesh.get_instance_transform(i) * Vector3(0.0, 0.0, 6.0)
			spots.append(Vector2(head.x, head.z))
	if spots.is_empty():
		return 0
	var area := Rect2(spots[0], Vector2.ZERO)
	for spot in spots:
		area = area.expand(spot)
	area = area.grow(REACH + METRES)
	var scale := maxf(METRES, maxf(area.size.x, area.size.y) / LIMIT)
	var size := Vector2i((area.size / scale).ceil())
	RenderingServer.global_shader_parameter_set("lamp_map", ImageTexture.create_from_image(_draw(spots, area.position, scale, size)))
	RenderingServer.global_shader_parameter_set("lamp_rect", Vector4(area.position.x, area.position.y, 1.0 / (size.x * scale), 1.0 / (size.y * scale)))
	return spots.size()


static func _draw(spots: PackedVector2Array, origin: Vector2, scale: float, size: Vector2i) -> Image:
	var data := PackedByteArray()
	data.resize(size.x * size.y)
	var reach := int(REACH / scale)
	for spot in spots:
		var at := (spot - origin) / scale - Vector2(0.5, 0.5)
		var cx := roundi(at.x)
		var cy := roundi(at.y)
		for y in range(maxi(0, cy - reach), mini(size.y, cy + reach + 1)):
			for x in range(maxi(0, cx - reach), mini(size.x, cx + reach + 1)):
				var d2 := (Vector2(x, y) - at).length_squared() * scale * scale
				# Inverse square with the lamp's cosine, faded to zero at the rim.
				var light := pow(HEIGHT * HEIGHT / (HEIGHT * HEIGHT + d2), 1.5) * maxf(0.0, 1.0 - d2 / (REACH * REACH))
				var i := y * size.x + x
				data[i] = mini(255, data[i] + int(light * 190.0))
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, data)
