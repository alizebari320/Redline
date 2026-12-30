extends RefCounted
## Quality presets and the individual overrides from the graphics page.
## resolve() turns the saved settings into plain numbers; apply() is the only place
## that touches the viewport, the environment and the renderer's own quality switches.

const Renderer = preload("res://rendering/renderer.gd")
const Platform = preload("res://mobile/platform.gd")

## Values per preset: Low, Medium, High, Ultra. An override stores 0 for "Preset" and
## level + 1 otherwise, so a new save follows the preset.
const PRESETS := {
	"shadows": [1, 2, 3, 4], # off, cars, street, high, ultra
	"reflections": [0, 1, 2, 3], # sky, wet roads, everything (Forward+), plus a live probe
	"occlusion": [0, 1, 2, 3], # off, low, high, high with indirect light (Forward+)
	"antialias": [1, 3, 4, 5], # off, FXAA, SMAA, MSAA 2x, MSAA 4x, MSAA 4x + SMAA, temporal
	"scale": [1, 3, 4, 4], # index into SCALES
	"distance": [0, 1, 2, 3],
	"volumetric": [0, 0, 1, 2],
	"bloom": [0, 1, 1, 1],
	"particles": [0, 1, 2, 2], # index into PARTICLES
	"detail": [0, 1, 1, 1], # texture layers, normal maps, rooms behind windows
	"motion_blur": [0, 0, 1, 1],
}
## The same four names on a phone, for tile-based graphics chips in Compatibility. Passes
## that read the picture back (wet-road mirror, speed blur, occlusion) wait for Ultra.
const PHONE := {
	"shadows": [0, 1, 2, 2],
	"reflections": [0, 0, 0, 1],
	"occlusion": [0, 0, 0, 1],
	"antialias": [0, 3, 3, 4],
	"scale": [4, 4, 4, 4], # PHONE_LINES decides
	"distance": [0, 0, 1, 2],
	"volumetric": [0, 0, 0, 0],
	"bloom": [0, 0, 1, 1],
	"particles": [0, 0, 1, 2],
	"detail": [0, 1, 1, 1],
	"motion_blur": [0, 0, 0, 1],
}
## Most lines the city is drawn with on a phone, whatever its screen has.
const PHONE_LINES := [720, 900, 1080, 1440]
const SCALES := [0.5, 0.67, 0.8, 0.9, 1.0, 1.25]
const PARTICLES := [0.4, 0.7, 1.0]
const FRAME_LIMITS := [0, 30, 60, 75, 90, 120, 144, 165, 240]
const RESOLUTIONS := [Vector2i.ZERO, Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
	Vector2i(1366, 768), Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(3440, 1440)]
## Metres after which scattered plants and lamps are dropped; 0 keeps everything.
const DISTANCES := [320.0, 560.0, 950.0, 0.0]
const SHADOW_RANGE := [0.0, 45.0, 120.0, 190.0, 300.0]
const SHADOW_SIZE := [1024, 2048, 2048, 4096, 8192]

## The battery saver of a phone is on; set by mobile/device.gd.
static var saver := false


static func resolve(settings: Dictionary) -> Dictionary:
	var out := {}
	var preset: int = clampi(settings.graphics, 0, 3)
	var phone := Platform.mobile()
	var table := PHONE if phone else PRESETS
	for key: String in table:
		var own: int = settings.get(key, 0)
		out[key] = table[key][preset] if own <= 0 else own - 1
	out.preset = preset
	# 0 leaves the render scale to the percentage alone.
	out.lines = PHONE_LINES[preset] if phone and settings.get("scale", 0) <= 0 else 0
	out.rain_lens = not phone or preset > 1
	if phone and saver:
		out.lines = PHONE_LINES[0] if out.lines == 0 else mini(out.lines, PHONE_LINES[0])
		out.rain_lens = false
		for key in ["reflections", "occlusion", "bloom", "particles", "motion_blur"]: out[key] = 0
		out.shadows = mini(out.shadows, 1)
	out.particles = PARTICLES[out.particles]
	return out


## Share of the screen's own pixels that the 3D picture is drawn with.
static func render_scale(q: Dictionary, screen: Vector2) -> float:
	var scale: float = SCALES[q.scale]
	var lines := minf(screen.x, screen.y)
	return minf(scale, q.lines / lines) if q.lines > 0 and lines > 0.0 else scale


static func apply(q: Dictionary, settings: Dictionary, viewport: Viewport, climate) -> void:
	var advanced := Renderer.advanced()
	var env: Environment = climate.atmosphere
	_antialias(q.antialias, viewport, advanced)
	var scale := render_scale(q, viewport.get_visible_rect().size if not viewport is Window else Vector2(viewport.size))
	viewport.scaling_3d_scale = scale
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if advanced and scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.positional_shadow_atlas_size = [0, 0, 1024, 2048, 4096][q.shadows]

	var key: DirectionalLight3D = climate.key
	key.shadow_enabled = q.shadows > 0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q.shadows > 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_max_distance = maxf(SHADOW_RANGE[q.shadows], 1.0)
	key.directional_shadow_split_1 = 0.14 if q.shadows > 1 else 0.35
	# A wide sun gives penumbrae that grow with distance, at the price of more samples.
	key.light_angular_distance = 0.6 if advanced and q.shadows > 3 else 0.0
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZE[q.shadows], true)
	var softness: int = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q.shadows]
	RenderingServer.directional_soft_shadow_filter_set_quality(softness)
	RenderingServer.positional_soft_shadow_filter_set_quality(softness)

	RenderingServer.global_shader_parameter_set("world_detail", float(q.detail > 0))
	env.ssao_enabled = q.occlusion > 0
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.6 if advanced else 1.1
	env.ssao_light_affect = 0.12
	env.ssil_enabled = advanced and q.occlusion > 2
	env.ssil_intensity = 0.7
	RenderingServer.environment_set_ssao_quality(
		RenderingServer.ENV_SSAO_QUALITY_LOW if q.occlusion < 2 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, q.occlusion < 3, 0.5, 2, 60, 260)
	env.ssr_enabled = advanced and q.reflections > 1
	env.ssr_max_steps = 40 if q.reflections < 3 else 72
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 1.6
	env.ssr_depth_tolerance = 0.6
	RenderingServer.environment_set_ssr_half_size(q.reflections < 3)

	var bloom: int = q.bloom
	# In Compatibility a post pass without glow clips the scene at white, so the grade,
	# occlusion and glow come as one. Low skips the pass and is tone mapped directly.
	var post: bool = advanced or bloom > 0 or q.occlusion > 0
	env.adjustment_enabled = post
	env.tonemap_agx_contrast = 1.45 if post else 1.62
	env.glow_enabled = bloom > 0 or (post and not advanced)
	env.glow_intensity = [0.02, 0.42, 0.9][bloom] if advanced else [0.0, 0.16, 0.34][bloom]
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

	if advanced and q.volumetric > 0:
		var size := 64 if q.volumetric == 1 else 128
		RenderingServer.environment_set_volumetric_fog_volume_size(size, 64)
		RenderingServer.environment_set_volumetric_fog_filter_active(true)
	climate.set_volumetric(advanced and q.volumetric > 0)
	_window(settings)


static func _antialias(level: int, viewport: Viewport, advanced: bool) -> void:
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED,
		Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X, Viewport.MSAA_DISABLED][level]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	if advanced:
		viewport.screen_space_aa = [Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, Viewport.SCREEN_SPACE_AA_SMAA,
			Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_SMAA, Viewport.SCREEN_SPACE_AA_DISABLED][level]
	elif level in [1, 2, 6]:
		# Compatibility has no post-process antialiasing; the nearest cost is MSAA.
		viewport.msaa_3d = Viewport.MSAA_DISABLED if level == 1 else Viewport.MSAA_2X
	viewport.use_taa = advanced and level == 6


static func _window(settings: Dictionary) -> void:
	if Platform.mobile(): return # device.gd owns the effective cap, including on resize
	Engine.max_fps = FRAME_LIMITS[settings.get("frame_limit", 0)]
	if DisplayServer.get_name() == "headless":
		return
	var modes := [DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_ADAPTIVE, DisplayServer.VSYNC_MAILBOX]
	var vsync: DisplayServer.VSyncMode = modes[settings.get("vsync", 1)]
	if DisplayServer.window_get_vsync_mode() != vsync:
		DisplayServer.window_set_vsync_mode(vsync)


## Only called when the player changes the entry: a resized window must stay as it is.
static func set_resolution(index: int) -> void:
	if DisplayServer.get_name() == "headless" or Platform.mobile() or index <= 0 or DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var size: Vector2i = RESOLUTIONS[index].min(screen.size)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
