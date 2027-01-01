extends "res://core/module.gd"
## The photo studio: Tab in photo mode opens camera, lens, light and picture options.
## Closed, photo mode works as it always has. Leaving restores the game exactly:
## the preview, the camera's own environment and the hidden car are all undone.

const Platform = preload("res://mobile/platform.gd")
const Preview = preload("res://replay/preview.gd")
const Settings = preload("res://core/settings.gd")
const Fingers = preload("res://ui/fingers.gd")
const FREE_RANGE := 70.0
const FREE_HEIGHT := 45.0
const MAX_WIDTH := 7680
const APERTURES := [0.0, 11.0, 8.0, 5.6, 4.0, 2.8, 2.0, 1.4]
## Exposure, contrast, saturation, and a tint for shadows and highlights.
const FILTERS := {
	"None": [1.0, 1.0, 1.0, Color.BLACK, Color.WHITE],
	"Vivid": [1.02, 1.10, 1.35, Color.BLACK, Color.WHITE],
	"Noir": [1.05, 1.30, 0.0, Color.BLACK, Color.WHITE],
	"Sunset": [1.0, 1.06, 1.10, Color("1c0a20"), Color("ffe2b4")],
	"Midnight": [0.86, 1.12, 0.80, Color("04102a"), Color("d4e6ff")],
	"Film": [1.04, 0.90, 0.82, Color("141a1c"), Color("fff4dd")],
	"Bleach": [1.10, 1.28, 0.42, Color.BLACK, Color("f6f8ff")],
}
const ROWS := [["camera", "Camera"], ["fov", "Field of view"], ["tilt", "Tilt"], ["aperture", "Aperture"], ["focus", "Focus distance"],
	["exposure", "Exposure"], ["filter", "Filter"], ["time", "Time of day"], ["weather", "Weather"], ["car", "Your car"],
	["grid", "Grid"], ["size", "Picture size"], ["reset", "Reset everything"]]
const ONLY_DEPTH := 1 << 19 # visual layer nothing else uses
## First pass, off screen: how far each pixel is out of focus. Red is too near, green too far.
const DEPTH := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float focus = 8.0;
uniform float blur = 0.0;
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }
void fragment() {
    float z = texture(depth, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    vec4 p = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, z) * 2.0 - 1.0, 1.0);
#else
    vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
#endif
    float d = -p.z / p.w;
    float v = blur * (d - focus) / max(d, 0.1) / 0.022;
    vec3 c = vec3(clamp(-v, 0.0, 1.0), clamp(v, 0.0, 1.0), 0.0);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
    // These renderers convert to sRGB on the way out; undo that in advance.
    c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
#endif
    ALBEDO = c;
}
"""
## Second pass, on the finished picture, so glass, sky and grading are blurred too.
## A thin-lens disc of 64 taps, the same in every renderer.
const LENS := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D picture : PICTURE_HINT repeat_disable, filter_linear;
uniform sampler2D coc : repeat_disable, filter_linear;
uniform float aspect = 1.777;
float blurred(vec2 uv) {
    vec2 v = texture(coc, uv).rg;
    return v.g - v.r;
}
void fragment() {
    vec2 at = PICTURE_UV;
    float here = blurred(at);
    vec3 total = textureLod(picture, at, 0.0).rgb;
    float weight = 1.0;
    float turn = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) * 6.2831;
    for (int i = 1; i < 64; i++) {
        float r = sqrt(float(i) / 64.0);
        float a = float(i) * 2.399963 + turn;
        vec2 uv = clamp(at + vec2(cos(a) / aspect, sin(a)) * r * 0.022, vec2(0.001), vec2(0.999));
        float there = blurred(uv);
        // Sharp things in front must not bleed into the blur behind them.
        float reach = there < here ? abs(there) : min(abs(there), abs(here));
        float w = smoothstep(r - 0.07, r + 0.02, reach);
        total += textureLod(picture, uv, 0.0).rgb * w;
        weight += w;
    }
    COLOR = vec4(total / weight, 1.0);
}
"""

var active := false
var open := false
var row := 0
var free := false
var fov := 42.0
var tilt := 0.0
var aperture := 0
var focus := 0.0 # metres, 0 = the car
var exposure := 0.0 # stops
var filter := 0
var time := -1
var weather := -1
var show_car := true
var grid := false
var size := 0 # 1x, 2x, 4x
var saving := false

var _preview: Preview
var _layer: CanvasLayer
var _panel: Control
var _fingers := Fingers.new()
var _dragged := 0.0 # movement of the finger on the screen, -1 when it pressed a button
var _depth: SubViewport
var _blur: ColorRect
var _pos := Vector3.ZERO
var _look := Vector2.ZERO
var _orbit := Vector3.ZERO # what the game's orbit camera had before its keys were read


func setup(owner) -> void:
	super(owner)
	_preview = Preview.new(game)


func state_changed(state: String) -> void:
	if (state == "photo") == active:
		return
	active = state == "photo"
	if active:
		defaults()
		open = false
		_orbit = Vector3(game.camera.orbit, game.camera.elevation, game.camera.zoom)
		_layer = CanvasLayer.new()
		add_child(_layer)
		_panel = load("res://replay/photo_panel.gd").new()
		_layer.add_child(_panel)
		_panel.setup(self, game.interface)
	else:
		defaults()
		_layer.queue_free()
		_layer = null
		_panel = null


func defaults() -> void:
	free = false
	fov = 42.0
	tilt = 0.0
	aperture = 0
	focus = 0.0
	exposure = 0.0
	filter = 0
	time = -1
	weather = -1
	show_car = true
	grid = false
	size = 0
	_preview.restore()
	game.camera.environment = null
	_drop_lens()
	game.player.visible = true


# --- Options ----------------------------------------------------------------

func adjust(key: String, direction: int) -> void:
	match key:
		"camera":
			free = not free
			if free:
				_start_free()
		"fov": fov = clampf(fov + direction * 3.0, 12.0, 105.0)
		"tilt": tilt = clampf(tilt + direction * 2.0, -45.0, 45.0)
		"aperture": aperture = clampi(aperture + direction, 0, APERTURES.size() - 1)
		"focus":
			if focus == 0.0:
				focus = _subject_distance()
			focus = clampf(focus * (1.12 if direction > 0 else 1.0 / 1.12), 0.5, 300.0)
		"exposure": exposure = clampf(snappedf(exposure + direction * 0.25, 0.25), -2.5, 2.5)
		"filter": filter = posmod(filter + direction, FILTERS.size())
		"time": time = _cycle(time, "time", direction)
		"weather": weather = _cycle(weather, "weather", direction)
		"car": show_car = not show_car
		"grid": grid = not grid
		"size": size = posmod(size + direction, 3)
		"reset": defaults()
	if key in ["time", "weather"]:
		if time < 0 and weather < 0:
			_preview.restore()
		else:
			_preview.show(time, weather)
	game.player.visible = show_car
	_grade()


## -1 (as it is now), then every value of the setting.
static func _cycle(value: int, key: String, direction: int) -> int:
	return posmod(value + 1 + direction, Settings.limit(key) + 2) - 1


func value(key: String) -> String:
	match key:
		"camera": return "Free" if free else "Orbit"
		"fov": return "%d°" % roundi(fov)
		"tilt": return "%d°" % roundi(tilt)
		"aperture": return "Off" if aperture == 0 else "f/%s" % str(APERTURES[aperture])
		"focus": return "Car, %.1f m" % _subject_distance() if focus == 0.0 else "%.1f m" % focus
		"exposure": return "%+.2f" % exposure if exposure else "0"
		"filter": return FILTERS.keys()[filter]
		"time": return "As it is" if time < 0 else Settings.text("time", time)
		"weather": return "As it is" if weather < 0 else Settings.text("weather", weather)
		"car": return "Shown" if show_car else "Hidden"
		"grid": return "On" if grid else "Off"
		"size":
			var pixels := _picture_size()
			return "%d x %d" % [pixels.x, pixels.y]
	return ""


func _picture_size() -> Vector2i:
	var base := get_viewport().get_visible_rect().size if DisplayServer.get_name() == "headless" else Vector2(get_viewport().size)
	return Vector2i(base * minf([1.0, 2.0, 4.0][size], maxf(1.0, MAX_WIDTH / maxf(base.x, base.y))))


func _subject_distance() -> float:
	return game.camera.global_position.distance_to(game.player.global_position + Vector3.UP * 0.8)


## Exposure and colour live in a private copy of the sky's environment, on the camera only.
func _grade() -> void:
	var look: Array = FILTERS.values()[filter]
	if exposure == 0.0 and filter == 0:
		game.camera.environment = null
	else:
		var environment: Environment = game.climate.atmosphere.duplicate()
		environment.tonemap_exposure *= pow(2.0, exposure) * look[0]
		environment.adjustment_enabled = true
		environment.adjustment_brightness = 1.0
		environment.adjustment_contrast = look[1]
		environment.adjustment_saturation = look[2]
		if look[3] != Color.BLACK or look[4] != Color.WHITE:
			var gradient := Gradient.new()
			gradient.set_color(0, look[3])
			gradient.set_color(1, look[4])
			var ramp := GradientTexture1D.new()
			ramp.gradient = gradient
			environment.adjustment_color_correction = ramp
		game.camera.environment = environment
	if aperture > 0 and _depth == null:
		var view: Vector2 = get_viewport().get_visible_rect().size
		_depth = _depth_pass(Vector2i(view * 0.5))
		_depth.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		game.camera.cull_mask &= ~ONLY_DEPTH
		_blur = _lens_pass(_depth.get_texture(), null)
		_layer.add_child(_blur)
		_layer.move_child(_blur, 0)
	elif aperture == 0:
		_drop_lens()


func _drop_lens() -> void:
	if _depth == null:
		return
	_depth.queue_free()
	_blur.queue_free()
	_depth = null
	_blur = null
	game.camera.cull_mask |= ONLY_DEPTH


## A second look through the same camera that draws distances instead of colours.
func _depth_pass(pixels: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size = pixels
	view.world_3d = game.camera.get_world_3d()
	view.positional_shadow_atlas_size = 0
	var plain := Environment.new()
	plain.background_mode = Environment.BG_COLOR
	plain.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var camera := Camera3D.new()
	camera.environment = plain
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	quad.layers = ONLY_DEPTH
	quad.extra_cull_margin = 16000.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.position.z = -1.0
	var shader := Shader.new()
	shader.code = DEPTH
	var material := ShaderMaterial.new()
	material.shader = shader
	quad.material_override = material
	camera.add_child(quad)
	view.add_child(camera)
	add_child(view)
	_aim_depth(view)
	return view


func _aim_depth(view: SubViewport) -> void:
	var camera: Camera3D = view.get_child(0)
	camera.near = game.camera.near
	camera.far = game.camera.far
	camera.fov = game.camera.fov
	camera.global_transform = game.camera.global_transform
	var material: ShaderMaterial = camera.get_child(0).material_override
	material.set_shader_parameter("focus", _subject_distance() if focus == 0.0 else focus)
	material.set_shader_parameter("blur", 0.03 / APERTURES[aperture])


## Blurs a given picture, or the screen when there is none.
func _lens_pass(coc: Texture2D, picture: Texture2D) -> ColorRect:
	var shader := Shader.new()
	shader.code = LENS.replace("PICTURE_HINT", "" if picture else "hint_screen_texture,").replace("PICTURE_UV", "UV" if picture else "SCREEN_UV")
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("coc", coc)
	if picture:
		material.set_shader_parameter("picture", picture)
	var rect := ColorRect.new()
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material.set_shader_parameter("aspect", coc.get_width() / maxf(1.0, coc.get_height()))
	return rect


# --- Camera -----------------------------------------------------------------

func _start_free() -> void:
	_pos = game.camera.global_position
	var direction: Vector3 = -game.camera.global_basis.z
	_look = Vector2(atan2(-direction.x, -direction.z), asin(clampf(direction.y, -1.0, 1.0)))


func frame(dt: float) -> void:
	if not active:
		return
	var camera = game.camera
	if open or free:
		# The arrow keys belong to the list now: undo what they did to the orbit.
		if not game.using_pad:
			camera.orbit = _orbit.x
			camera.elevation = _orbit.y
			camera.zoom = _orbit.z
		camera.photo()
	if free:
		_fly(dt)
	camera.fov = fov
	if tilt != 0.0:
		camera.rotate_object_local(Vector3.BACK, deg_to_rad(tilt))
	_orbit = Vector3(camera.orbit, camera.elevation, camera.zoom)
	if _depth:
		_aim_depth(_depth)
	var busy: bool = game.saving_photo or saving
	_panel.visible = not busy
	# The picture never contains the car's cockpit or the menu.
	game.interface.visible = not open or busy
	_panel.queue_redraw()


func _fly(dt: float) -> void:
	var move := Vector3(_down(KEY_D) - _down(KEY_A), _down(KEY_E) - _down(KEY_Q), _down(KEY_S) - _down(KEY_W))
	move.x += game._controller_axis(JOY_AXIS_LEFT_X)
	move.z += game._controller_axis(JOY_AXIS_LEFT_Y)
	move.y += game._controller_axis(JOY_AXIS_TRIGGER_RIGHT) - game._controller_axis(JOY_AXIS_TRIGGER_LEFT)
	_look.x -= game._controller_axis(JOY_AXIS_RIGHT_X) * dt * 1.6
	_look.y = clampf(_look.y - game._controller_axis(JOY_AXIS_RIGHT_Y) * dt * 1.2, -1.45, 1.45)
	var basis := Basis.from_euler(Vector3(_look.y, _look.x, 0.0))
	_pos = bound(_pos + basis * move.limit_length(1.0) * dt * (20.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 6.0))
	game.camera.global_transform = Transform3D(basis, _pos)


## Keep the free camera near the car, above ground and under a ceiling.
func bound(p: Vector3) -> Vector3:
	var car: Vector3 = game.player.global_position
	var flat := Vector2(p.x - car.x, p.z - car.z).limit_length(FREE_RANGE)
	var floor_y: float = game.roads.altitude(Vector2(car.x, car.z) + flat) + 0.25
	return Vector3(car.x + flat.x, clampf(p.y, floor_y, maxf(floor_y, car.y + FREE_HEIGHT)), car.z + flat.y)


func _down(code: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) else 0.0


# --- Input: seen before main.gd ----------------------------------------------

func _input(event: InputEvent) -> void:
	if not active: return
	game.interface.note(event)
	if handle(event):
		get_viewport().set_input_as_handled()


## Two fingers zoom the orbit; the free camera flies with them.
func _pinch() -> void:
	if free:
		var slide: Vector2 = _fingers.slide / game.interface.unit
		_pos = bound(_pos + Basis.from_euler(Vector3(_look.y, _look.x, 0.0)) * Vector3(-slide.x * 0.012, slide.y * 0.012, (1.0 - _fingers.pinch) * 9.0))
	else:
		game.camera.zoom = clampf(game.camera.zoom / _fingers.pinch, 3.4, 13.5)
		_orbit.z = game.camera.zoom


## Buttons and rows for fingers. Hidden controls come back with a tap.
func _tap(event: InputEventMouse) -> bool:
	if event is InputEventMouseMotion:
		if _dragged >= 0.0: _dragged += event.relative.length() / game.interface.unit
		return _dragged < 0.0
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return false
	if not event.pressed:
		if not game.photo_info and _dragged >= 0.0 and _dragged < 14.0: game.photo_info = true
		return true
	_dragged = 0.0
	if not game.photo_info: return true
	var button: String = _panel.button_at(event.position)
	var hit: int = _panel.row_at(event.position) if open else -1
	if button.is_empty() and hit < 0: return true
	_dragged = -1.0
	match button:
		"exit": game.command.call_deferred("back")
		"studio": open = not open
		"hide":
			game.photo_info = false
			game.toast("Tap to show the buttons again", 1.6)
		"save":
			if size > 0: _save_large()
			else: game.photograph()
		_:
			row = hit
			var step: int = _panel.direction_at(event.position)
			if ROWS[row][0] == "reset": step = 1
			if step: adjust(ROWS[row][0], step)
	return true


func handle(event: InputEvent) -> bool:
	if saving:
		return not event is InputEventMouseMotion
	if event is InputEventMouseButton and event.pressed: _fingers.pressed()
	if _fingers.feed(event) and _fingers.busy: _pinch()
	if event is InputEventScreenTouch or event is InputEventScreenDrag or _fingers.busy and event is InputEventMouse: return true
	if game.interface.touch and event is InputEventMouse and _tap(event): return true
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and (free or open):
		if free:
			_look -= event.relative * 0.0035
			_look.y = clampf(_look.y, -1.45, 1.45)
		else:
			_orbit.x -= event.relative.x * 0.006
			_orbit.y = clampf(_orbit.y + event.relative.y * 0.005, -0.065, 1.38)
		return true
	if event is InputEventMouseButton and event.pressed:
		var wheel := int(event.button_index == MOUSE_BUTTON_WHEEL_DOWN) - int(event.button_index == MOUSE_BUTTON_WHEEL_UP)
		if open and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var hit: int = _panel.row_at(event.position)
			if hit >= 0:
				row = hit
				adjust(ROWS[row][0], 1 if event.button_index == MOUSE_BUTTON_LEFT else -1)
				return true
		if wheel and free:
			fov = clampf(fov + wheel * 3.0, 12.0, 105.0)
			return true
		if wheel and open:
			_orbit.z = clampf(_orbit.z + wheel * 0.5, 3.4, 13.5)
			return true
		return false
	var code := 0
	if event is InputEventKey and event.pressed:
		code = event.keycode if event.keycode else event.physical_keycode
		if event.echo and (not open or code not in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]):
			return false
	elif event is InputEventJoypadButton and event.pressed:
		code = {JOY_BUTTON_X: KEY_TAB, JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT,
			JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_A: KEY_ENTER}.get(event.button_index, 0)
	if code == KEY_TAB:
		open = not open
		return true
	if code in [KEY_ENTER, KEY_F12] and size > 0:
		_save_large()
		return true
	if not open:
		return false
	match code:
		KEY_UP: row = posmod(row - 1, ROWS.size())
		KEY_DOWN: row = posmod(row + 1, ROWS.size())
		KEY_LEFT: adjust(ROWS[row][0], 1 if _panel.Badini.enabled else -1) # the list is mirrored
		KEY_RIGHT: adjust(ROWS[row][0], -1 if _panel.Badini.enabled else 1)
		_: return false
	return true


# --- Large pictures ----------------------------------------------------------

## Render the same view once into a larger off-screen picture.
func _save_large() -> void:
	if DisplayServer.get_name() == "headless" or saving:
		return
	saving = true
	var view := SubViewport.new()
	view.size = _picture_size()
	view.world_3d = game.camera.get_world_3d()
	view.msaa_3d = Viewport.MSAA_4X if size == 1 else Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var camera := Camera3D.new()
	view.add_child(camera)
	add_child(view)
	camera.near = game.camera.near
	camera.far = game.camera.far
	camera.fov = game.camera.fov
	camera.environment = game.camera.environment
	camera.global_transform = game.camera.global_transform
	camera.current = true
	camera.cull_mask = 0xfffff & ~ONLY_DEPTH
	await RenderingServer.frame_post_draw
	var picture := view.get_texture().get_image()
	if _depth:
		# The lens needs the finished picture, so it runs one frame later.
		var depth := _depth_pass(view.size / 2)
		depth.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var lens := SubViewport.new()
		lens.size = view.size
		lens.disable_3d = true
		lens.render_target_update_mode = SubViewport.UPDATE_ONCE
		lens.add_child(_lens_pass(depth.get_texture(), view.get_texture()))
		add_child(lens)
		await RenderingServer.frame_post_draw
		picture = lens.get_texture().get_image()
		lens.queue_free()
		depth.queue_free()
	view.queue_free()
	saving = false
	DirAccess.make_dir_recursive_absolute("user://photos")
	var path := "user://photos/Port-Azure-%s-%d-%dx%d.png" % [Time.get_datetime_string_from_system().replace(":", "-"), Time.get_ticks_msec(), picture.get_width(), picture.get_height()]
	var saved := picture.save_png(path) == OK
	var place := "Pictures/Alpha Go" if saved and Platform.share_photo(path) else "redline-midnight-rush/photos"
	game.toast("Saved %d x %d in %s" % [picture.get_width(), picture.get_height(), place] if saved else "Unable to save photo")
