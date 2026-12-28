extends Node3D

# Sky, road lighting and headlamps share one continuous solar clock.
const SKY_CODE = """
shader_type sky;
uniform vec3 zenith;
uniform vec3 horizon;
uniform vec3 sun_direction;
uniform float darkness;
uniform float haze;
uniform float phase;
float hash(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise(vec2 p){
    vec2 a=floor(p),b=fract(p); b=b*b*(3.-2.*b);
    return mix(mix(hash(a),hash(a+vec2(1,0)),b.x),mix(hash(a+vec2(0,1)),hash(a+vec2(1)),b.x),b.y);
}
void sky(){
    vec3 dir=normalize(EYEDIR);
    float up=max(0.,dir.y);
    float angle=length(dir-sun_direction);
    vec3 color=mix(horizon,zenith,pow(min(1.,up*1.52),.62));
    float dusk=1.-smoothstep(.09,.65,sun_direction.y);
    vec3 glow=mix(vec3(.95,.32,.15),vec3(.12,.27,.51),darkness);
    color+=glow*exp(-angle*3.1)*(.65+.28*dusk);
    color+=mix(vec3(.9,.52,.16),vec3(.18,.4,.75),darkness)*exp(-angle*13.);
    float disk=1.-smoothstep(.056,.058,angle);
    color=mix(color,mix(vec3(1.8,1.45,.81),vec3(.8,.92,1.2),darkness),disk);
    vec2 stars=dir.xy/max(.08,abs(dir.z))*230.;
    float star=step(.994,hash(floor(stars)))*(1.-smoothstep(.03,.24,length(fract(stars)-.5)));
    color+=vec3(.92,.98,1.)*star*darkness*smoothstep(.08,.39,up);
    vec2 uv=dir.xz/(.065+up)*vec2(1.75,3.5)+vec2(phase,0.);
    float clouds=.59*noise(uv)+.29*noise(uv*2.1)+.12*noise(uv*5.);
    float alpha=smoothstep(.54-.17*haze,.73,clouds)*smoothstep(.01,.21,up);
    vec3 cloud=mix(horizon*1.27,zenith*.86,smoothstep(.58,.79,clouds));
    color=mix(color,cloud,alpha*(.67+.27*haze));
    color=mix(color,vec3(.35,.42,.54)*(1.-.72*darkness),.6*haze);
    COLOR=max(color,vec3(.003));
}
"""
var night = 0.15
var wet = 0.0
var hour = 18.1
var atmosphere = Environment.new()
var sky_material = ShaderMaterial.new()
var key = DirectionalLight3D.new()
var fill = DirectionalLight3D.new()
var elapsed = 0.0
var clock_mode = -1
var weather_mode = 0
var interval = 0.0
var roads
var city

func setup(road_network, downtown) -> void:
	roads = road_network
	city = downtown
	var env = WorldEnvironment.new()
	var shader = Shader.new()
	shader.code = SKY_CODE
	sky_material.shader = shader
	var sky = Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.sky_material = sky_material
	atmosphere.sky = sky
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	atmosphere.fog_enabled = true
	atmosphere.fog_sky_affect = 0.0
	atmosphere.fog_light_energy = 0.95
	atmosphere.fog_sun_scatter = 0.06
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	atmosphere.tonemap_exposure = 1.1
	atmosphere.tonemap_white = 4.0
	env.environment = atmosphere
	add_child(env)
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_max_distance = 85.0
	key.shadow_bias = 0.05
	key.shadow_normal_bias = 1.7
	add_child(key)
	fill.rotation_degrees = Vector3(-32, -127, 0)
	fill.light_color = Color("98ceff")
	add_child(fill)

func apply(settings: Dictionary) -> void:
	if clock_mode != settings.time:
		clock_mode = settings.time
		hour = [18.1, 13.0, 23.0, 6.6, 17.8][clock_mode]
	weather_mode = settings.weather
	wet = 1.0 if weather_mode == 1 else 0.0
	roads.set_wet(wet)
	key.shadow_enabled = settings.graphics >= 2
	key.directional_shadow_max_distance = 115.0 if settings.graphics == 3 else 72.0
	_refresh()

func step(dt: float) -> void:
	elapsed += dt
	if clock_mode == 4: hour = fposmod(hour+dt/40.0,24.0)
	interval -= dt
	if interval <= 0:
		interval = 0.8 if clock_mode == 4 else 3.0
		_refresh()

func _refresh() -> void:
	var solar = sin((hour - 6.0) * PI / 12.0)
	night = 1.0 - smoothstep(-0.38, 0.06, solar)
	var noon = smoothstep(0.02, 0.62, solar)
	var haze = [0.0, 0.73, 1.0][weather_mode]
	var top = Color("23346e").lerp(Color("2273c5"),noon).lerp(Color("071331"),night)
	var horizon = Color("ff986b").lerp(Color("b0e4f7"),noon).lerp(Color("294873"),night)
	var sun_dir = Vector3(-0.42, 0.135 + maxf(0,solar) * 1.04 + night * 0.19, -1.0).normalized()
	if hour < 12: sun_dir.x = -sun_dir.x
	sky_material.set_shader_parameter("zenith",Vector3(top.r,top.g,top.b))
	sky_material.set_shader_parameter("horizon",Vector3(horizon.r,horizon.g,horizon.b))
	sky_material.set_shader_parameter("sun_direction",sun_dir)
	sky_material.set_shader_parameter("darkness",night)
	sky_material.set_shader_parameter("haze",haze)
	sky_material.set_shader_parameter("phase",elapsed * 0.002)
	var ambient = Color("bed1ff").lerp(Color("d0e4ff"),noon).lerp(Color("7995e8"),night)
	atmosphere.ambient_light_color = ambient
	atmosphere.ambient_light_energy = lerpf(0.77,0.54,night)
	atmosphere.fog_light_color = horizon.lerp(Color("94aec7"), haze * (1.0-night*.84))
	atmosphere.fog_density = [0.00165,0.0038,0.0085][weather_mode]
	key.light_color = Color("ffb88b").lerp(Color("fff1dc"),noon).lerp(Color("a7cfff"),night)
	key.light_energy = lerpf(1.62,0.42,night)*(1.0-haze*.53)
	key.look_at_from_position(Vector3(sun_dir.x,maxf(sun_dir.y,.46),sun_dir.z)*110,Vector3.ZERO)
	fill.light_energy = lerpf(.47,.23,night)
	roads.set_night(night)
	city.set_night(night)
