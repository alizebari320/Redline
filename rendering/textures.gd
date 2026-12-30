extends RefCounted
## Tileable detail textures made in code, shared by every surface shader.
## R broad cloud, G fine grain, B distance to cell edges (cracks), A broad cloud 2.

const SIZE := 256
static var _noise: ImageTexture
static var _normal: ImageTexture


## Build once and publish as global shader parameters.
static func install() -> void:
	if _noise == null:
		_build()
	RenderingServer.global_shader_parameter_set("detail_noise", _noise)
	RenderingServer.global_shader_parameter_set("detail_normal", _normal)


## Drop the textures so nothing outlives the renderer.
static func release() -> void:
	_noise = null
	_normal = null


static func noise() -> ImageTexture:
	if _noise == null:
		_build()
	return _noise


static func _layer(seed_value: int, type: FastNoiseLite.NoiseType, frequency: float, octaves: int) -> PackedByteArray:
	var source := FastNoiseLite.new()
	source.seed = seed_value
	source.noise_type = type
	source.frequency = frequency
	source.fractal_octaves = octaves
	if octaves < 2:
		source.fractal_type = FastNoiseLite.FRACTAL_NONE
	if type == FastNoiseLite.TYPE_CELLULAR:
		source.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	return source.get_seamless_image(SIZE, SIZE).get_data()


## Spread the values evenly, so a threshold in a shader equals a covered fraction.
static func _even(layer: PackedByteArray) -> PackedByteArray:
	var counts := PackedInt32Array()
	counts.resize(256)
	for value in layer: counts[value] += 1
	var total := 0
	for i in 256:
		total += counts[i]
		counts[i] = total
	for i in layer.size(): layer[i] = floori(counts[layer[i]] * 255.0 / layer.size())
	return layer


static func _build() -> void:
	var broad := _even(_layer(712, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.016, 5))
	var grain := _layer(95, FastNoiseLite.TYPE_SIMPLEX, 0.31, 2)
	var cells := _layer(31, FastNoiseLite.TYPE_CELLULAR, 0.035, 1)
	var second := _even(_layer(4409, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.022, 4))
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		var j := i * 4
		data[j] = broad[i]
		data[j + 1] = grain[i]
		data[j + 2] = cells[i]
		data[j + 3] = second[i]
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)
	var relief := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_L8, grain)
	relief.convert(Image.FORMAT_RGBA8)
	relief.bump_map_to_normal_map(2.2)
	relief.convert(Image.FORMAT_RGB8)
	relief.generate_mipmaps()
	_normal = ImageTexture.create_from_image(relief)
