extends ShaderMaterial
## A world surface drawn by rendering/<name>.gdshader. Weather and time of day reach
## it through global shader parameters, so only the finish is stored here.

var roughness: float:
	set(value):
		roughness = value
		set_shader_parameter("roughness", value)


func _init(surface: String, finish: float = 0.85) -> void:
	shader = load("res://rendering/%s.gdshader" % surface)
	roughness = finish
