extends "res://core/module.gd"
## Applies the graphics settings and runs the camera-side effects: speed blur, rain on
## the lens, wipers, wet-road reflections and the optional live reflection probe.

const Quality = preload("res://rendering/quality.gd")
const Renderer = preload("res://rendering/renderer.gd")
const Lamps = preload("res://rendering/street_lamps.gd")
const CHUNK := 320.0

var quality: Dictionary = {}
var _glass := ColorRect.new()
var _lens := ShaderMaterial.new()
var _sheen := ShaderMaterial.new()
var _probe := ReflectionProbe.new()
var _blades: Array[Node3D] = []
var _wiped := 0.0
var _on_glass := 0.0
var _clock := 0.0
var _blur := 0.0
var _drawn := 0
var _resolution := -1
var _body
var _sheen_on := false
var _lamps := Lamps.new()
var _segment := -1
var _look := 0.0
var _covered := false


func setup(owner) -> void:
	super(owner)
	var layer := CanvasLayer.new()
	layer.layer = 0 # over the world, under the instruments
	add_child(layer)
	_lens.shader = preload("res://rendering/lens.gdshader")
	_glass.material = _lens
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glass.visible = false
	layer.add_child(_glass)
	_sheen.shader = preload("res://rendering/sheen.gdshader")
	_sheen.render_priority = -50 # under smoke, shadows and markers
	_probe.size = Vector3(180, 90, 180)
	_probe.origin_offset = Vector3(0, -38, 0)
	_probe.max_distance = 420.0
	_probe.blend_distance = 30.0
	_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_probe.cull_mask = 1
	_probe.visible = false
	add_child(_probe)
	_chunk(game.city)
	add_child(_lamps)
	_lamps.follow(0.0, game.player.pos)
	_build_wipers()
	_resolution = game.profile.settings.resolution
	if game.profile.settings.renderer != Renderer.chosen():
		# The start-up guard may have switched renderers since this was saved.
		game.profile.settings.renderer = Renderer.chosen()


func settings_changed(settings: Dictionary) -> void:
	quality = Quality.resolve(settings)
	Quality.apply(quality, settings, get_viewport(), game.climate)
	game.effects.set_quality(quality.particles)
	Renderer.choose(settings.renderer)
	if settings.resolution != _resolution:
		_resolution = settings.resolution
		Quality.set_resolution(_resolution)
	_sheen.set_shader_parameter("steps", [0, 14, 20, 28][quality.reflections])
	_reflect()
	_probe.visible = quality.reflections > 2
	var reach: float = Quality.DISTANCES[quality.distance]
	var casts := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality.shadows > 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for item: GeometryInstance3D in game.city.find_children("*", "GeometryInstance3D", true, false):
		if String(item.name) not in ["Pacific", "Foothills"] and not item.is_in_group("no_shadow"):
			item.cast_shadow = casts
		if item.is_in_group("scatter"):
			item.visibility_range_end = reach
	if game.module("streamer"): game.module("streamer").set_shadows(quality.shadows > 1)
	game.headlights.shadow_enabled = quality.shadows > 2


func reset_drive() -> void:
	_on_glass = 0.0
	_blur = 0.0
	game.climate.calm()


func state_changed(state: String) -> void:
	if state == "menu": game.climate.calm()


func frame(dt: float) -> void:
	if _drawn < 120:
		_drawn += 1
		if _drawn == 120: Renderer.confirm()
	var state: String = game.game_state
	if state in ["menu", "garage", "events", "career"]: game.climate.drift(dt)
	_reflect()
	var climate = game.climate
	_lamps.follow(dt, game.player.pos)
	_lamps.set_lit(climate.lamps > 0.01)
	_shelter(dt)
	game.effects.sky(0.0 if _covered else climate.rain, climate.wind)
	if _probe.visible: _move_probe()
	var driving: bool = state == "drive"
	if not driving and state != "countdown":
		_glass.visible = false
		_show_blades(false)
		return
	if driving: _clock += dt
	var speed: float = game.player.speed
	var view: int = game.profile.settings.camera
	var strength: float = [0.0, 0.045, 0.09][quality.motion_blur] * (1.0 - game.profile.settings.reduced_motion)
	var rush := smoothstep(110.0, 290.0, speed) + (0.35 if game.player.boosting else 0.0)
	_blur = lerpf(_blur, strength * rush, 1.0 - exp(-6.0 * dt))
	var exposed: float = [0.0, 1.0, 0.75, 0.8][view]
	var falling: float = 0.0 if _covered else climate.rain * exposed
	_on_glass = move_toward(_on_glass, falling, dt * (0.5 if falling > _on_glass else 0.12))
	_wipers(dt if driving else 0.0, view == 1)
	_glass.visible = _blur > 0.002 or _on_glass > 0.01
	if _glass.visible:
		_lens.set_shader_parameter("blur", _blur)
		_lens.set_shader_parameter("rain", _on_glass)
		_lens.set_shader_parameter("wiped", _wiped)
		_lens.set_shader_parameter("clock", _clock)
		_lens.set_shader_parameter("speed", clampf(speed / 160.0, 0.0, 1.0))
		_lens.set_shader_parameter("aspect", _glass.size.x / maxf(_glass.size.y, 1.0))


## No rain falls in a tunnel. Looking five times a second is enough at any speed.
func _shelter(dt: float) -> void:
	_look -= dt
	if _look > 0.0: return
	_look = 0.2
	_segment = game.roads.segment_at(game.player.pos, _segment)
	_covered = game.roads.in_tunnel(_segment)
	game.climate.set_altitude(game.player.global_position.y)


## The reflection pass exists only while there is water to reflect in.
func _reflect() -> void:
	var on: bool = quality.get("reflections", 0) > 0 and game.climate.wet > 0.05
	if on != _sheen_on:
		_sheen_on = on
		game.roads.set_sheen(_sheen if on else null)


## The lights module times the blades; here they are drawn and clear the glass.
func _wipers(dt: float, cockpit: bool) -> void:
	var stalk = game.module("lights")
	var turn: float = stalk.wiper if stalk else 0.0
	_wiped = maxf(_wiped - dt * 0.55, smoothstep(0.2, 0.9, turn)) if cockpit else 0.0
	_show_blades(cockpit and stalk != null and (stalk.wiping or turn > 0.01))
	for blade in _blades: blade.rotation.z = lerpf(1.42, -0.72, turn)


func _show_blades(on: bool) -> void:
	if _blades[0].visible != on:
		for blade in _blades: blade.visible = on


func _build_wipers() -> void:
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("0b0d12")
	rubber.roughness = 0.6
	var strip := BoxMesh.new()
	strip.size = Vector3(0.012, 0.74, 0.01)
	strip.material = rubber
	for x in [-0.42, 0.36]:
		var pivot := Node3D.new()
		pivot.position = Vector3(x, -0.47, -1.02)
		var blade := MeshInstance3D.new()
		blade.mesh = strip
		blade.position.y = 0.38
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(blade)
		pivot.visible = false
		game.camera.add_child(pivot)
		_blades.append(pivot)


## One capture every few dozen metres keeps the cost of six views occasional.
func _move_probe() -> void:
	if game.body != _body:
		_body = game.body
		# Seen by the camera and lights, but not by the probe that sits above the car.
		for part: VisualInstance3D in _body.find_children("*", "VisualInstance3D", true, false): part.layers = 2
	var at: Vector3 = game.player.global_position + Vector3.UP * 40.0
	if _probe.position.distance_squared_to(at) > 38.0 * 38.0:
		_probe.position = at


## Split large scatters into map cells, so culling and shadows see only what is near.
func _chunk(world: Node) -> void:
	for whole: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D", true, false):
		var source := whole.multimesh
		if source == null or source.instance_count < 64 or source.use_colors or source.use_custom_data or whole.is_in_group("scatter"):
			continue
		var cells: Dictionary[Vector2i, Array] = {}
		for i in source.instance_count:
			var place := source.get_instance_transform(i)
			var cell := Vector2i((Vector2(place.origin.x, place.origin.z) / CHUNK).floor())
			if not cells.has(cell): cells[cell] = []
			cells[cell].append(place)
		for cell in cells:
			var part := MultiMesh.new()
			part.transform_format = MultiMesh.TRANSFORM_3D
			part.mesh = source.mesh
			part.instance_count = cells[cell].size()
			var posts := PackedFloat32Array()
			for i in part.instance_count:
				var t: Transform3D = cells[cell][i]
				part.set_instance_transform(i, t)
				posts.append_array(PackedFloat32Array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]))
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%d_%d" % [whole.name, cell.x, cell.y]
			node.multimesh = part
			node.transform = whole.transform
			node.material_override = whole.material_override
			node.add_to_group("scatter")
			if String(whole.name).contains("Light"):
				node.set_meta("posts", posts)
				node.add_to_group("street_lamps")
			whole.get_parent().add_child(node)
		whole.queue_free()
