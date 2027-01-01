extends Node3D
## The cabin seen from the driver's seat, in the space of the car itself (origin on
## the road, forward -Z). Shared parts are placed by each body's own dimensions, so
## any catalog vehicle gets a cabin that fits. LOOKS, or a "cockpit" dictionary in
## a catalog entry, chooses instruments, wheel, trim and colours.

const Panels = preload("res://car_mesh.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Gauges = preload("res://vehicles/gauges.gd")
const DamageMesh = preload("res://vehicles/damage_mesh.gd")
const Platform = preload("res://mobile/platform.gd")
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
const MATTE = Panels.MATTE
const COAT = Panels.COAT
const METAL = Panels.METAL
const LED = Panels.LED
const INK = Panels.INK
const FACTORY = "res://vehicles/bodies/factory.gd"
const IMPORTED = "res://vehicles/bodies/imported.gd"
const CABIN_LAYER := 1 << 18 # cabin lights and the mirror camera use this to tell cabin from world
const GAUGE_SIZE := Vector2i(768, 224)

## gauges: twin, tach, bar, wide. wheel: round, flat, deep, yoke. A cabin that came with the
## body only needs its instruments: how the dials of its time looked, and the light they give.
const LOOKS := {
	"tourbillon": {"gauges": "twin", "wheel": "round", "accent": Color("6de4ff"), "trim": Color("102342"), "hide": Color("b27445"), "metal": Color("e5ceb1"), "face": Color("faf4e6"), "ink": Color("192032"), "spine": true, "aux": true},
	"kairo_s1": {"gauges": "twin", "wheel": "round", "accent": Color("ff4a38"), "trim": Color("2a2e38"), "hide": Color("191b21"),
		"metal": Color("9aa4b0"), "face": Color("0c0f16"), "ink": Color("f2f5fa")},
	"tempest_rs": {"gauges": "twin", "accent": Color("ff5a2a"), "face": Color("0b0c0e"), "ink": Color("f6d23c")},
	"vanta_gt": {"gauges": "twin", "accent": Color("ff6a1e"), "face": Color("101113"), "ink": Color("e9ecec")},
	"mistral_x": {"gauges": "twin", "accent": Color("ff3b30"), "face": Color("0d0e12"), "ink": Color("f4f6f8")},
	"solstice_r": {"gauges": "twin", "accent": Color("ff7a1f"), "face": Color("0c0c0d"), "ink": Color("ff9d3a")},
	"minnow_pico": {"gauges": "twin", "accent": Color("d8302a"), "face": Color("14120f"), "ink": Color("f2ead2")},
	"aldine_vela": {"gauges": "twin", "wheel": "deep", "accent": Color("ffb45a"), "trim": Color("5b3a22"), "hide": Color("6d2f22"), "metal": Color("c9ced4"),
		"face": Color("14120f"), "ink": Color("f3e8cf"), "aux": true},
	"brannock_maul": {"gauges": "twin", "accent": Color("ff7d2b"), "face": Color("0d0e10"), "ink": Color("e6efe4")},
	"nordvik_skar": {"gauges": "twin", "accent": Color("ff4438"), "face": Color("0c0e12"), "ink": Color("f1f5f8")},
	"terrax_bastion": {"gauges": "twin", "accent": Color("e8452c"), "face": Color("17150f"), "ink": Color("efe6cc")},
	"harrow_packhorse": {"gauges": "twin", "accent": Color("ff8a2b"), "face": Color("0e0f11"), "ink": Color("d9e6e2")},
	"lumen_arc": {"gauges": "wide", "wheel": "yoke", "accent": Color("46e0ff"), "trim": Color("868e97"), "hide": Color("d5d9dd"), "spine": true},
	"castellan_meridian": {"gauges": "twin", "accent": Color("ff3e3a"), "face": Color("e9e6dc"), "ink": Color("1c1f24")},
	"dobbin_haul": {"gauges": "twin", "accent": Color("ff7b2a"), "face": Color("0f1011"), "ink": Color("dfe5e0")},
	"fennick_splinter": {"gauges": "tach", "accent": Color("ff4a2e"), "face": Color("e6e9ea"), "ink": Color("16181b")},
	"auriga_nocturne": {"gauges": "twin", "accent": Color("ffb21f"), "face": Color("0b0b0c"), "ink": Color("f7f3e6")},
	"veldt_kestrel": {"gauges": "bar", "accent": Color("ff8b3d"), "face": Color("0b0d11"), "ink": Color("eef3f6")},
	"cinder_vesper": {"gauges": "twin", "accent": Color("ff5b2e"), "face": Color("0d0d0e"), "ink": Color("f0efe6")},
}

const RAIN := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float wet = 0.0;
uniform float rush = 0.0;       // airflow, 0..1
uniform float phase = 0.0;      // wiper cycle 0..1
uniform float wiping = 0.0;
uniform float dirt = 0.05;
uniform vec4 pivots;            // two blade pivots in metres on the glass
uniform float blade = 0.55;
uniform vec4 glow : source_color = vec4(0.6, 0.72, 0.85, 1.0);
varying vec2 at;                // metres on the glass
void vertex() { at = UV; }
vec3 hash3(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}
// Seconds, in cycles, since a blade last crossed this point; 1 where none reaches.
float since(vec2 p, vec2 pivot) {
	vec2 d = p - pivot;
	float r = length(d);
	if (r > blade || r < 0.05 || d.y < 0.0) { return 1.0; }
	float angle = atan(d.y, -d.x) / 1.95;
	if (angle > 1.0) { return 1.0; }
	float cross_at = acos(clamp(1.0 - 2.0 * angle, -1.0, 1.0)) / 6.2831853;
	return min(fract(phase - cross_at), fract(phase + cross_at));
}
void fragment() {
	float fresh = mix(1.0, min(since(at, pivots.xy), since(at, pivots.zw)), wiping);
	float amount = wet * smoothstep(0.02, 0.55, fresh);
	float alpha = 0.0;
	vec3 tint = glow.rgb;
	for (int layer = 0; layer < 2; layer++) {
		float size = layer == 0 ? 34.0 : 58.0;
		vec2 flow = at * size + vec2(0.0, -TIME * rush * (layer == 0 ? 5.0 : 9.0));
		vec2 cell = floor(flow);
		vec3 h = hash3(cell + float(layer) * 17.0);
		float life = fract(TIME * (0.12 + 0.35 * h.z) + h.x);
		vec2 d = fract(flow) - 0.5 - (h.xy - 0.5) * 0.55;
		d.y *= mix(1.0, 0.35, rush);
		float r = (0.10 + 0.26 * h.z) * smoothstep(0.0, 0.2, life) * (1.0 - 0.6 * life);
		float drop = smoothstep(r, r * 0.55, length(d)) * step(h.y, amount * 0.75);
		float rim = smoothstep(0.3, 1.0, length(d) / max(r, 0.001));
		alpha = max(alpha, drop * mix(0.10, 0.52, rim));
		tint = mix(tint, vec3(0.95), drop * (1.0 - rim) * smoothstep(-r, r, d.y) * 0.5);
	}
	ALBEDO = tint;
	ALPHA = clamp(alpha + dirt * 0.35 + amount * 0.05, 0.0, 0.8);
}
"""

var eye := Vector3(-0.33, 1.05, 0.1) # in the space of the car
var headroom := 0.06 # how far the seat can go up before the roof covers the road
var bonnet := Vector3(0, 1.13, -1.23) # where the outside cameras sit
var bumper := Vector3(0, 0.55, -2.36)
var look: Dictionary

var _w := 0.98
var _hood := 0.78
var _roof := 1.28
var _cowl := -0.95
var _rail_f := -0.22
var _rail_r := 0.42
var _deck := 1.4
var _length := 2.2
var _half_roof := 0.64
var _belt := 0.84
var _dash_y := 0.8
var _brow := -0.5
var _model := 0
var _eye := Vector3(-0.33, 1.05, 0.1)
var _lift := 0.0 # tall cars carry the whole cabin higher; heights below are without it
var _open := false # no roof
var _glass_top := Vector2(1.22, -0.27) # y, z of the upper edge of the windscreen

var _finish: ShaderMaterial
var _wheel: Node3D
var _lever: Node3D
var _blades: Array[Node3D] = []
var _glass: MeshInstance3D
var _rain: ShaderMaterial
var _cracks: MeshInstance3D
var _cracked := -1
var _nose: MeshInstance3D
var _dome := OmniLight3D.new()
var _glow := OmniLight3D.new()
var _screens: SubViewport
var _gauges: Gauges
var _mirror_view: SubViewport
var _mirror_camera: Camera3D
var _mirror_glass: StandardMaterial3D
var _mirror_mode := -1
var _tick := 0
var _source: Mesh # coachwork the nose was cut from
var _modelled := {} # measurements of a cabin that came with the body
var _cut := PackedInt32Array() # corners of the bonnet, kept while only dents change
var _cut_from := -1
var _gauge_wait := 0.0

static var _shader: Shader


## model is the "model" of a catalog entry. Everything heavy is built once per cabin.
func build(model: int, material: ShaderMaterial) -> void:
	name = "Cockpit"
	_finish = material
	_model = model
	var id := 0
	for i in Catalog.size():
		if Catalog.DATA[i].model == model: id = i
	var spec = Catalog.spec(id)
	look = _default_look(spec).merged(LOOKS.get(spec.id, {}), true).merged(Catalog.DATA[id].get("cockpit", {}), true)
	_measure(spec, Catalog.DATA[id])
	var cabin: MeshInstance3D
	if _modelled.is_empty():
		var p := Panels.new()
		_dashboard(p)
		_console(p)
		_doors(p)
		_frame(p)
		_seats(p)
		cabin = _add(self, p.mesh(), _finish)
		_steering_wheel()
		_shift_lever()
	else:
		cabin = _add(self, load(IMPORTED).mesh(_model, "cabin"), _finish)
		_modelled_wheel()
	cabin.name = "Cabin"
	_windscreen()
	_instruments()
	_mirrors()
	for light: OmniLight3D in [_dome, _glow]:
		light.light_cull_mask = CABIN_LAYER
		light.shadow_enabled = false
		light.light_energy = 0.0
		add_child(light)
	_dome.position = Vector3(0, _roof - 0.12, _rail_f + 0.18)
	_dome.omni_range = 1.9
	_dome.light_color = Color("ffe3b8")
	_glow.position = Vector3(_eye.x, _dash_y - 0.02, _brow + 0.30)
	_glow.omni_range = 0.95
	_glow.light_color = look.accent.lerp(Color.WHITE, 0.45)
	_nose = MeshInstance3D.new()
	_nose.position.y = -_lift
	add_child(_nose)


static func _default_look(spec) -> Dictionary:
	# Repeatable variety for cars without a hand-made cabin.
	var pick := absi(hash(spec.id))
	var accent := Color.from_hsv((pick % 97) / 97.0, 0.72, 1.0)
	return {"gauges": "wide" if spec.electric else ["twin", "tach", "bar", "wide"][pick % 4], "wheel": ["round", "flat", "deep"][pick / 7 % 3],
		"accent": accent, "trim": Color("262a33").lerp(accent, 0.05), "hide": [Color("1b1d23"), Color("3a2a22"), Color("4a4d55")][pick / 11 % 3],
		"metal": Color("8f98a5"), "face": Color("0b0e14"), "ink": Color("f0f4fa")}


func _measure(spec, data: Dictionary) -> void:
	_length = spec.half_length
	_w = spec.half_width
	var share := 0.66
	var sight := INF
	var design := _design()
	if not design.is_empty():
		_open = not design.has("roof")
		sight = design.get("eye", INF)
		var line: Array = design.get("roof", [])
		if _open:
			_cowl = design.hood[0] - 0.05
			_hood = _along(design.top, _cowl)
			_rail_f = _cowl + 0.62
			_roof = sight + 0.24
			_rail_r = _rail_f + 0.55
			_deck = _rail_r + 0.4
		else:
			_cowl = line[0][0]
			_hood = line[0][1]
			_rail_f = design.glass[0]
			_rail_r = clampf(design.glass[1], _rail_f + 0.6, _rail_f + 1.5)
			_deck = clampf(line[-1][0], _rail_r + 0.35, minf(_length - 0.1, _rail_r + 1.0))
			_roof = minf(_along(line, _rail_f), _along(line, _rail_f + 0.36))
			share = _along(design.cant, _rail_f) / _w
		bonnet = Vector3(0, design.hood[1], design.hood[0])
		bumper = Vector3(0, design.bumper[1], design.bumper[0])
	else:
		_roof = data.get("roof", 1.36)
		_hood = _roof * 0.62
		_cowl = -_length * 0.42
		_rail_f = _cowl + 0.68
		_rail_r = _length * 0.22
		_deck = _length * 0.62
	if design.is_empty():
		bumper.z = -_length - 0.14
	for key: String in ["hood", "roof", "cowl", "rail_f", "rail_r", "deck"]:
		if look.has(key): set("_" + key, look[key]) # measured by hand for this body
	_half_roof = _w * share
	_eye = Vector3(-0.335 * _w / 0.98, minf(minf(sight, _roof - 0.20) if sight < INF else _roof - 0.225, _hood + (0.31 if sight < INF else 0.265)), _rail_f + 0.36)
	eye = _eye
	if sight < INF:
		_lift = maxf(-0.08, _eye.y - 1.04)
		_hood -= _lift
		_roof -= _lift
		_eye.y -= _lift
	position.y = _lift
	_belt = _hood + 0.07
	_dash_y = clampf(_eye.y - 0.25, _hood - 0.1, _hood + 0.055)
	_brow = minf(_cowl + 0.62, _eye.z - 0.62)
	_glass_top = Vector2(_hood + 0.16, _cowl + 0.16) if _open else Vector2(_roof - 0.058, lerpf(_cowl, _rail_f, 0.93))
	if _modelled.is_empty(): return
	# A modelled cabin stays where its body has it. Its places were measured on the model
	# itself, see scripts/bake-cabins.py.
	_lift = 0.0
	position.y = 0.0
	eye = Vector3(_modelled.eye[0], _modelled.eye[1], _modelled.eye[2])
	_eye = eye
	_cowl = _modelled.cowl
	_hood = design.roof[0][1]
	_roof = _modelled.high[1] + 0.005
	headroom = clampf(design.roof[1][1] - 0.10 - eye.y, 0.0, 0.06)
	_rail_f = design.glass[0]
	var dials := _dials()
	_dash_y = dials[0][1]
	_brow = dials[0][2]
	_glass_top = Vector2(_along(design.roof, _rail_f) - 0.01, _rail_f)


## Corners of the instruments of a modelled cabin: the dials, one screen for everything, or a
## panel between the rim and the dashboard where the model has neither.
func _dials() -> Array:
	for key: String in ["cluster", "screen"]:
		if _modelled.panes.has(key): return _modelled.panes[key]
	var at: Array = _modelled.steering.at
	var high: float = at[1] + _modelled.steering.radius * 0.75
	return [[at[0] - 0.15, high, at[2] - 0.20], [at[0] + 0.15, high, at[2] - 0.20], [at[0] + 0.15, high - 0.13, at[2] - 0.17], [at[0] - 0.15, high - 0.13, at[2] - 0.17]]


## Shape of a body from vehicles/bodies/, or nothing.
func _design() -> Dictionary:
	var imported = load(IMPORTED)
	if imported.has(_model):
		if imported.info(_model).has("steering"): _modelled = imported.info(_model)
		return imported.design(_model)
	return load(FACTORY).curves(_model)


## Height of a [[z, value], ...] profile at z.
static func _along(line: Array, z: float) -> float:
	for i in range(1, line.size()):
		if z <= line[i][0]:
			return lerpf(line[i - 1][1], line[i][1], clampf(inverse_lerp(line[i - 1][0], line[i][0], z), 0.0, 1.0))
	return line[-1][1]


## How much higher than the car's origin the cabin stands.
func rise() -> float:
	return _lift


func roof_height() -> float:
	return _roof + _lift


func _add(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.layers = CABIN_LAYER
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


## Smooth surface through rows of points with equal counts. Normals face "toward".
static func _loft(p: Panels, rows: Array, tint: Color, toward: Vector3, finish: int = MATTE) -> void:
	var n: int = rows[0].size()
	var base := p.points.size()
	for i in rows.size():
		for j in n:
			var du: Vector3 = rows[mini(i + 1, rows.size() - 1)][j] - rows[maxi(i - 1, 0)][j]
			var dv: Vector3 = rows[i][mini(j + 1, n - 1)] - rows[i][maxi(j - 1, 0)]
			var normal := du.cross(dv).normalized()
			if normal.dot(toward) < 0.0: normal = -normal
			p._vertex(rows[i][j], normal, tint, finish)
	for i in rows.size() - 1:
		for j in n - 1:
			var a := base + i * n + j
			var b := a + 1
			var c := a + n + 1
			var d := a + n
			var face: Vector3 = (p.points[c] - p.points[a]).cross(p.points[d] - p.points[b])
			var order := [a, b, c, a, c, d] if face.dot(toward) < 0.0 else [a, c, b, a, d, c]
			p.indices.append_array(PackedInt32Array(order))


# --- Fixed parts --------------------------------------------------------------

func _dashboard(p: Panels) -> void:
	var trim: Color = look.trim
	var soft := trim.darkened(0.35)
	var edge := _w * 0.86
	var xs := [-edge, _eye.x - 0.27, _eye.x - 0.21, _eye.x - 0.10, _eye.x + 0.10, _eye.x + 0.21, _eye.x + 0.27, 0.28, edge]
	var top := []
	var face := []
	for x: float in xs:
		var over := 1.0 - smoothstep(0.19, 0.27, absf(x - _eye.x))
		var y := _dash_y + 0.052 * over - 0.018 * smoothstep(0.35, edge, absf(x))
		var bow := 0.035 * (absf(x) / edge) * (absf(x) / edge) # curves around the driver
		var lip := _brow + 0.035 * over + bow
		top.append(PackedVector3Array([Vector3(x, _hood + 0.012, _cowl - 0.02), Vector3(x, y + 0.004, lerpf(_cowl, lip, 0.5)),
			Vector3(x, y, lip - 0.07), Vector3(x, y - 0.012, lip - 0.012), Vector3(x, y - 0.034, lip)]))
		var depth := 0.075 * over
		face.append(PackedVector3Array([Vector3(x, y - 0.034, lip), Vector3(x, y - 0.040, lip - 0.03 - depth), Vector3(x, _dash_y - 0.17, lip - 0.03 - depth),
			Vector3(x, _dash_y - 0.20, lip + 0.01), Vector3(x, _dash_y - 0.29, lip - 0.02), Vector3(x, 0.30, lip - 0.16)]))
	_loft(p, top, soft, Y)
	_loft(p, face, trim, Z)
	# A band of trim across the passenger side, with the accent line above it.
	var z := _brow + 0.004
	var from := _eye.x + 0.29
	p.quad(Vector3(from, _dash_y - 0.075, z), Vector3(edge, _dash_y - 0.085, z + 0.036), Vector3(edge, _dash_y - 0.165, z + 0.036), Vector3(from, _dash_y - 0.16, z), Z, look.metal, METAL)
	p.strip(Vector3(from, _dash_y - 0.070, z + 0.003), Vector3(edge, _dash_y - 0.080, z + 0.039), 0.006, Z, look.accent, LED)
	for x: float in [-edge + 0.10, edge - 0.10]:
		_vent(p, Vector3(x, _dash_y - 0.085, _brow + 0.052), 0.12)
	if look.has("spine"):
		p.strip(Vector3(from + 0.06, _dash_y - 0.118, z + 0.010), Vector3(edge - 0.22, _dash_y - 0.122, z + 0.030), 0.045, Z, Color("0a2622"), MATTE)
		p.strip(Vector3(from + 0.07, _dash_y - 0.118, z + 0.013), Vector3(edge - 0.36, _dash_y - 0.121, z + 0.026), 0.012, Z, look.accent, LED)
	if look.has("aux"): # three small dials on top of the dash
		for i in 3:
			var c := Vector3(0.0 + i * 0.105, _dash_y + 0.043, _brow - 0.035)
			p.ring(c - Z * 0.05, X, Y, 0.042, 0.047, Vector3.ZERO, INK, MATTE, 18, Z * 0.058)
			p.ring(c, X, Y, 0.038, 0.048, Z, look.metal, METAL, 18)
			p.ring(c - Z * 0.004, X, Y, 0.0, 0.039, Z, look.face, MATTE, 18)
			for k in 7:
				var way := Y.rotated(Z, lerpf(2.1, -2.1, k / 6.0))
				p.strip(c + way * 0.028, c + way * 0.035, 0.0025, Z, look.ink, LED)
			var needle := Y.rotated(Z, [0.5, -0.3, 0.9][i])
			p.strip(c + Z * 0.002, c + Z * 0.002 + needle * 0.030, 0.0035, Z, look.accent, LED)
	# Lower dash: glovebox shut line and knee pad.
	p.strip(Vector3(0.30, _dash_y - 0.215, _brow + 0.022), Vector3(edge - 0.1, _dash_y - 0.215, _brow + 0.05), 0.004, Z, INK)
	p.box(Vector3(edge - 0.33, _dash_y - 0.235, _brow + 0.035), Vector3(0.09, 0.018, 0.012), look.metal, METAL)


func _vent(p: Panels, c: Vector3, width: float) -> void:
	p.box(c, Vector3(width, 0.066, 0.02), INK)
	for i in 4:
		p.box(c + Vector3(0, -0.022 + i * 0.0145, 0.012), Vector3(width * 0.9, 0.004, 0.012), look.metal.darkened(0.3), METAL)


func _console(p: Panels) -> void:
	var trim: Color = look.trim
	var z0 := _brow + 0.01
	var z1 := _eye.z - 0.24
	for s: float in [-1.0, 1.0]:
		var rows := []
		for t: float in [0.0, 0.35, 0.7, 1.0]:
			var z := lerpf(z0, z1, t)
			var y := lerpf(_dash_y - 0.19, 0.50, smoothstep(0.0, 1.0, t))
			rows.append(PackedVector3Array([Vector3(0, y, z), Vector3(s * 0.10, y, z), Vector3(s * 0.125, y - 0.03, z), Vector3(s * 0.14, 0.22, z)]))
		rows.append(PackedVector3Array([Vector3(0, 0.49, _rail_r + 0.15), Vector3(s * 0.10, 0.49, _rail_r + 0.15), Vector3(s * 0.125, 0.46, _rail_r + 0.15), Vector3(s * 0.14, 0.22, _rail_r + 0.15)]))
		_loft(p, rows, trim.darkened(0.15), Y + X * s)
		p.strip(Vector3(s * 0.108, _dash_y - 0.187, z0 + 0.012), Vector3(s * 0.112, 0.506, z1), 0.007, Y, look.metal, METAL)
	for x: float in [-0.062, 0.062]:
		_vent(p, Vector3(x, _dash_y - 0.215, _brow + 0.02), 0.10)
	# Climate knobs, switches and a start button.
	var slope := Vector3(0, 0.52, 0.85).normalized()
	for i in 3:
		var c := Vector3((i - 1) * 0.062, _dash_y - 0.275, _brow + 0.09)
		p.ring(c, X, slope.cross(X).normalized() * -1.0, 0.0, 0.021, slope, look.metal, METAL, 16)
		p.ring(c + slope * 0.003, X, slope.cross(X).normalized() * -1.0, 0.0, 0.013, slope, INK, MATTE, 12)
		p.strip(c + slope * 0.005, c + slope * 0.005 + Y * 0.012, 0.003, slope, look.accent, LED)
	p.box(Vector3(0, 0.545, _eye.z - 0.02), Vector3(0.17, 0.055, 0.32), look.hide) # armrest
	for s: float in [-1.0, 1.0]:
		p.strip(Vector3(s * 0.066, 0.5735, _eye.z - 0.16), Vector3(s * 0.066, 0.5735, _eye.z + 0.12), 0.004, Y, look.accent)


func _doors(p: Panels) -> void:
	var trim: Color = look.trim
	var hide: Color = look.hide
	var z0 := _cowl + 0.12
	var z1 := _rail_r + 0.12
	for s: float in [-1.0, 1.0]:
		var side := X * s
		var x := _w * 0.862
		var rows := []
		for z: float in [z0, lerpf(z0, z1, 0.35), lerpf(z0, z1, 0.7), z1]:
			rows.append(PackedVector3Array([Vector3(s * (x + 0.05), _belt, z), Vector3(s * (x - 0.012), _belt + 0.004, z), Vector3(s * (x - 0.035), _belt - 0.02, z),
				Vector3(s * (x - 0.022), _belt - 0.12, z), Vector3(s * (x - 0.03), 0.60, z), Vector3(s * (x - 0.045), 0.30, z), Vector3(s * (x - 0.08), 0.18, z)]))
		_loft(p, rows, trim, -side + Y * 0.4)
		var face := x - 0.030
		# Upholstered insert, armrest with pull, handle, speaker and accent line.
		p.quad(Vector3(s * face, _belt - 0.075, z0 + 0.2), Vector3(s * face, _belt - 0.075, z1 - 0.08), Vector3(s * (face - 0.006), 0.615, z1 - 0.08), Vector3(s * (face - 0.006), 0.615, z0 + 0.32), -side, hide)
		p.strip(Vector3(s * (face - 0.004), _belt - 0.066, z0 + 0.18), Vector3(s * (face - 0.004), _belt - 0.066, z1 - 0.06), 0.006, -side, look.accent, LED)
		p.box(Vector3(s * (face - 0.035), 0.585, _eye.z - 0.22), Vector3(0.09, 0.045, 0.56), trim.darkened(0.3))
		p.box(Vector3(s * (face - 0.035), 0.612, _eye.z - 0.14), Vector3(0.075, 0.012, 0.36), hide)
		p.box(Vector3(s * (face - 0.016), _belt - 0.13, _eye.z - 0.50), Vector3(0.02, 0.022, 0.13), look.metal, METAL)
		for i in 3:
			p.box(Vector3(s * (face - 0.05), 0.614, _eye.z - 0.40 + i * 0.035), Vector3(0.03, 0.008, 0.022), look.metal.darkened(0.2), METAL)
		var speaker := Vector3(s * (face - 0.012), 0.42, z0 + 0.34)
		p.ring(speaker, Z, Y, 0.0, 0.085, -side, INK, MATTE, 20)
		p.ring(speaker - side * 0.003, Z, Y, 0.075, 0.088, -side, look.metal, METAL, 20)


## Pillars, roof lining, header and visors: the outline that makes it a cabin.
func _frame(p: Panels) -> void:
	# Cowl strip under the glass, rear bench, shelf and floor.
	p.quad(Vector3(-_w * 0.8, _hood + 0.012, _cowl - 0.02), Vector3(_w * 0.8, _hood + 0.012, _cowl - 0.02), Vector3(_w * 0.8, _hood - 0.05, _cowl + 0.01), Vector3(-_w * 0.8, _hood - 0.05, _cowl + 0.01), Z, INK)
	p.quad(Vector3(-_w * 0.78, 0.78, _rail_r + 0.30), Vector3(_w * 0.78, 0.78, _rail_r + 0.30), Vector3(_w * 0.78, 0.34, _rail_r + 0.12), Vector3(-_w * 0.78, 0.34, _rail_r + 0.12), -Z, look.hide.darkened(0.2))
	p.quad(Vector3(-_w * 0.80, _belt, _rail_r + 0.30), Vector3(_w * 0.80, _belt, _rail_r + 0.30), Vector3(_w * 0.80, _belt + 0.02, _deck), Vector3(-_w * 0.80, _belt + 0.02, _deck), Y, INK)
	p.quad(Vector3(-_w * 0.86, 0.19, _cowl), Vector3(_w * 0.86, 0.19, _cowl), Vector3(_w * 0.86, 0.19, _rail_r + 0.2), Vector3(-_w * 0.86, 0.19, _rail_r + 0.2), Y, INK)
	if _open:
		_hoop(p)
		return
	var lining: Color = Color("5a606c") if look.hide.v < 0.5 else Color("b9b7b0")
	var roof_y := _roof - 0.050
	var head := Vector3(0, roof_y - 0.012, _rail_f + 0.02)
	for s: float in [-1.0, 1.0]:
		var side := X * s
		var foot := Vector3(s * _w * 0.815, _hood + 0.01, _cowl + 0.03)
		var knee := Vector3(s * lerpf(_w * 0.815, _half_roof + 0.02, 0.82), lerpf(_hood, _roof - 0.075, 0.82) + 0.012, lerpf(_cowl, _rail_f, 0.82))
		var top := Vector3(s * (_half_roof - 0.008), roof_y - 0.012, _rail_f + 0.02)
		var back := Vector3(s * (_half_roof - 0.008), roof_y - 0.018, _rail_r)
		var rows := []
		for point: Array in [[foot, 1.0], [knee, 0.66], [top, 0.60]]:
			var a: Vector3 = point[0]
			var k: float = point[1]
			rows.append(PackedVector3Array([a, a - side * 0.026 * k + Z * 0.028 * k, a - side * 0.036 * k + Z * 0.066 * k, a - side * 0.020 * k + Z * 0.100 * k, a + side * 0.014 + Z * 0.125 * k]))
		_loft(p, rows, lining, Z - side)
		# Roof rail over the side window, with a grab handle.
		_loft(p, [PackedVector3Array([top + side * 0.012 - Y * 0.045, top - side * 0.03 - Y * 0.012, top - side * 0.09 + Y * 0.012]),
			PackedVector3Array([back + side * 0.012 - Y * 0.045, back - side * 0.03 - Y * 0.012, back - side * 0.09 + Y * 0.012])], lining, -side - Y)
		var grip := (top + back) * 0.5 - side * 0.03 - Y * 0.04
		p.box(grip, Vector3(0.018, 0.018, 0.19), look.trim)
		# Centre and rear pillars.
		var sill := Vector3(s * _w * 0.86, _belt, _eye.z + 0.20)
		var high := Vector3(s * (_half_roof + 0.01), roof_y - 0.03, _eye.z + 0.13)
		p.quad(sill - Z * 0.055, sill + Z * 0.085, high + Z * 0.05, high - Z * 0.045, -side, lining)
		p.quad(sill - Z * 0.055, high - Z * 0.045, high - Z * 0.045 + side * 0.05, sill - Z * 0.055 + side * 0.05, -Z, lining.darkened(0.25))
		var tail := Vector3(s * _w * 0.80, _belt + 0.02, _deck - 0.25)
		p.quad(tail, tail - Z * 0.22, back - Z * 0.02, back + Z * 0.14, -side - Z, lining)
		p.quad(Vector3(s * _w * 0.862, _belt, _rail_r + 0.10), Vector3(s * _w * 0.80, _belt + 0.02, _deck - 0.25), Vector3(s * _w * 0.80, 0.3, _deck - 0.25), Vector3(s * _w * 0.862, 0.3, _rail_r + 0.10), -side, look.trim)
		# Sun visors.
		p.box(Vector3(s * _half_roof * 0.5, roof_y - 0.026, _rail_f + 0.10), Vector3(_half_roof * 0.72, 0.016, 0.13), lining.lightened(0.06))
		if look.has("cage"):
			p.box(Vector3(s * (_half_roof - 0.03), (roof_y + 0.35) * 0.5, _eye.z + 0.24), Vector3(0.042, roof_y - 0.35, 0.042), Color("c8ced6"), METAL)
			p.strip(Vector3(s * (_half_roof - 0.05), roof_y - 0.03, _eye.z + 0.24), Vector3(-s * _half_roof * 0.8, 0.45, _eye.z + 0.42), 0.042, -Z, Color("c8ced6"), METAL)
	# Header above the glass and the lining itself.
	p.box(head + Z * 0.005, Vector3(_half_roof * 2.0 + 0.05, 0.03, 0.08), lining.darkened(0.12))
	p.quad(Vector3(-_half_roof, roof_y, _rail_f + 0.02), Vector3(_half_roof, roof_y, _rail_f + 0.02), Vector3(_half_roof, roof_y - 0.006, _rail_r + 0.05), Vector3(-_half_roof, roof_y - 0.006, _rail_r + 0.05), -Y, lining)
	p.box(Vector3(0, roof_y - 0.012, _rail_f + 0.16), Vector3(0.16, 0.020, 0.09), look.trim)


## Roll hoop and the edge of the wind deflector of a car without a roof.
func _hoop(p: Panels) -> void:
	var steel := Color("aeb6c0")
	var z := _eye.z + 0.36
	var high := _eye.y + 0.17
	for s: float in [-1.0, 1.0]:
		p.strip(Vector3(s * 0.52, 0.35, z), Vector3(s * 0.46, high, z), 0.045, -Z, steel, METAL)
		p.strip(Vector3(s * 0.52, 0.35, z), Vector3(s * 0.46, high, z), 0.045, -X * s, steel, METAL)
		p.strip(Vector3(s * 0.46, high, z), Vector3(s * 0.52, 0.5, z + 0.55), 0.04, -X * s + Y, steel, METAL)
	p.strip(Vector3(-0.47, high, z), Vector3(0.47, high, z), 0.045, -Z, steel, METAL)
	p.strip(Vector3(-_half_roof, _glass_top.x, _glass_top.y), Vector3(_half_roof, _glass_top.x, _glass_top.y), 0.012, Z + Y, INK)


func _seats(p: Panels) -> void:
	var hide: Color = look.hide
	var base := minf(0.44, _roof - 0.74)
	for s: float in [-1.0, 1.0]:
		var x := absf(_eye.x) * s
		var z := _eye.z + 0.16
		var lean := Basis(X, -0.22)
		# Cushion and back as lofted buckets, bolsters raised at the sides. The
		# driver's own backrest would only fill the view over a shoulder.
		var driver := s < 0.0
		for part: Array in [[Vector3(x, base - 0.04, z - 0.22), Basis(X, PI * 0.5 + 0.10), 0.27, hide], [Vector3(x, base, z), lean, 0.52, hide.lightened(0.03)]].slice(0, 1 if driver else 2):
			var rows := []
			for t: float in [-0.02, 0.25, 0.75, 1.0]:
				var row := PackedVector3Array()
				for u: Vector2 in [Vector2(-0.24, -0.02), Vector2(-0.225, 0.075), Vector2(-0.16, 0.06), Vector2(-0.12, 0.012), Vector2(0.12, 0.012), Vector2(0.16, 0.06), Vector2(0.225, 0.075), Vector2(0.24, -0.02)]:
					var narrow := 1.0 - 0.16 * t if part[2] > 0.4 else 1.0
					row.append(part[0] + part[1] * Vector3(u.x * narrow, t * part[2], -u.y * (1.0 - 0.35 * t * float(part[2] > 0.4))))
				rows.append(row)
			var toward: Vector3 = part[1] * -Z
			_loft(p, rows, part[3], toward)
			for u: float in [-0.13, 0.13]:
				var a: Vector3 = part[0] + part[1] * Vector3(u, 0.02, -0.020)
				var b: Vector3 = part[0] + part[1] * Vector3(u * 0.86, part[2] * 0.95, -0.018)
				p.strip(a, b, 0.006, toward, look.accent)
		if driver: continue
		var rest := Vector3(x, base, z) + lean * Vector3(0, 0.62, -0.005)
		p.box(rest, Vector3(0.24, 0.17, 0.075), hide.darkened(0.1), MATTE, lean)
		p.quad(Vector3(x, base, z) + lean * Vector3(-0.24, 0, 0.05), Vector3(x, base, z) + lean * Vector3(0.24, 0, 0.05), Vector3(x, base, z) + lean * Vector3(0.2, 0.54, 0.05), Vector3(x, base, z) + lean * Vector3(-0.2, 0.54, 0.05), Z, look.trim)
		p.strip(Vector3(s * _w * 0.83, _belt + 0.17, _eye.z + 0.19), Vector3(x + s * 0.17, 0.42, z - 0.02), 0.045, -X * s - Z, Color("15171c"))


# --- Moving parts -------------------------------------------------------------

func _steering_wheel() -> void:
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	# Local XY is the plane of the rim, +Z points at the driver.
	_wheel.position = Vector3(_eye.x, _dash_y - 0.140, _eye.z - 0.455)
	_wheel.rotation.x = -0.38
	add_child(_wheel)
	var spin := Node3D.new()
	spin.name = "Rim"
	_wheel.add_child(spin)
	var p := Panels.new()
	var kind: String = look.wheel
	var r := 0.182 if kind == "deep" else 0.172
	var thick := 0.0135 if kind == "deep" else 0.0165
	var leather: Color = Color("4a2a1a") if kind == "deep" else Color("17191f")
	var rim := func(t: float) -> Vector3:
		var q := Vector3(sin(t) * r, cos(t) * r, 0)
		if kind == "flat": q.y = maxf(q.y, -r * 0.72)
		elif kind == "yoke": q.y = clampf(q.y, -r * 0.62, r * 0.60)
		return q
	var rows := []
	var count := 44
	for i in count + 1:
		var t := i * TAU / count
		var c: Vector3 = rim.call(t)
		var out := c.normalized()
		var row := PackedVector3Array()
		for k in 9:
			var a := k * TAU / 8.0
			row.append(c + (out * cos(a) + Z * sin(a)) * thick)
		rows.append(row)
	_tube(p, rows, func(i: int) -> Color:
		var share := float(i) / count
		if kind != "deep" and (share < 0.012 or share > 0.988): return look.accent
		var grip := absf(share - 0.27) < 0.07 or absf(share - 0.73) < 0.07
		return leather.lightened(0.10) if grip and kind != "deep" else leather)
	# Spokes, hub, badge, thumb switches and paddles.
	var angles: Array = {"round": [PI * 0.5, PI * 1.5, PI], "flat": [PI * 0.54, PI * 1.46, PI * 0.93, PI * 1.07], "deep": [PI * 0.5, PI * 1.5, PI], "yoke": [PI * 0.53, PI * 1.47]}[kind]
	for t: float in angles:
		var end: Vector3 = rim.call(t)
		var across := Vector3(end.y, -end.x, 0).normalized()
		var wide := 0.021 if kind != "yoke" else 0.034
		var hub := end.normalized() * 0.045 - Z * (0.035 if kind == "deep" else 0.012)
		var metal: bool = kind == "deep" or absf(t - PI) < 0.3
		p.quad(hub - across * wide * 1.3, hub + across * wide * 1.3, end + across * wide * 0.7, end - across * wide * 0.7, Z, look.metal if metal else look.trim, METAL if metal else MATTE)
		p.quad(hub - across * wide * 1.3 - Z * 0.012, hub - across * wide * 1.3, end - across * wide * 0.7, end - across * wide * 0.7 - Z * 0.012, -across, INK)
		p.quad(hub + across * wide * 1.3 - Z * 0.012, hub + across * wide * 1.3, end + across * wide * 0.7, end + across * wide * 0.7 - Z * 0.012, across, INK)
		if not metal:
			for k in 3:
				p.box(end * (0.52 + k * 0.11) + Z * 0.004, Vector3(0.012, 0.015, 0.006), Color("39404c") if k != 1 else look.accent)
	var plate := -Z * (0.032 if kind == "deep" else 0.006)
	var sides := 28 if kind != "yoke" else 6
	p.ring(plate + Z * 0.008, X, Y, 0.0, 0.050, Z, look.trim.darkened(0.2), MATTE, sides)
	p.ring(plate, X, Y, 0.050, 0.062, Z, look.trim, MATTE, sides, Vector3.ZERO)
	p.ring(plate - Z * 0.02, X, Y, 0.062, 0.062, Vector3.ZERO, INK, MATTE, sides, Z * 0.02)
	p.ring(plate + Z * 0.009, X, Y, 0.021, 0.025, Z, look.metal, METAL, 20)
	for s: float in [-1.0, 1.0]:
		p.tri(plate + Vector3(s * 0.012, 0.010, 0.010), plate + Vector3(s * 0.003, 0.005, 0.010), plate + Vector3(0, -0.013, 0.010), Z, look.metal, METAL)
		if kind != "deep":
			p.box(Vector3(s * 0.128, 0.026, -0.035), Vector3(0.026, 0.070, 0.005), look.metal.darkened(0.45), METAL, Basis(Z, -s * 0.25))
	_add(spin, p.mesh(), _finish)
	# Column and stalks stay still.
	var q := Panels.new()
	q.box(Vector3(0, -0.005, -0.085), Vector3(0.10, 0.09, 0.12), look.trim.darkened(0.25))
	for s: float in [-1.0, 1.0]:
		q.strip(Vector3(s * 0.05, 0.0, -0.060), Vector3(s * 0.165, 0.030, -0.045), 0.013, Z, INK)
		q.box(Vector3(s * 0.165, 0.030, -0.045), Vector3(0.028, 0.017, 0.015), Color("2b3038"))
	_add(_wheel, q.mesh(), _finish)


## The steering wheel of a modelled cabin, turning on the axis of its own column.
func _modelled_wheel() -> void:
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	_wheel.position = Vector3(_modelled.steering.at[0], _modelled.steering.at[1], _modelled.steering.at[2])
	_wheel.rotation.x = -asin(_modelled.steering.axis[1])
	add_child(_wheel)
	var spin := Node3D.new()
	spin.name = "Rim"
	_wheel.add_child(spin)
	var rim := _add(spin, load(IMPORTED).mesh(_model, "rim"), _finish)
	rim.rotation.x = -_wheel.rotation.x


## Closed tube through rings of points, coloured along its length.
static func _tube(p: Panels, rows: Array, tint_at: Callable) -> void:
	var n: int = rows[0].size()
	for i in rows.size() - 1:
		var tint: Color = tint_at.call(i)
		var ca := Vector3.ZERO
		var cb := Vector3.ZERO
		for k in n - 1:
			ca += rows[i][k] / (n - 1)
			cb += rows[i + 1][k] / (n - 1)
		for k in n - 1:
			var a: Vector3 = rows[i][k]
			var b: Vector3 = rows[i][k + 1]
			var c: Vector3 = rows[i + 1][k + 1]
			var d: Vector3 = rows[i + 1][k]
			var base := p.points.size()
			for v: Array in [[a, ca], [b, ca], [c, cb], [d, cb]]:
				p._vertex(v[0], (v[0] - v[1]).normalized(), tint, MATTE)
			var out := (a + c) * 0.5 - (ca + cb) * 0.5
			var flip := (c - a).cross(d - b).dot(out) > 0.0
			p.indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2] if flip else [base, base + 1, base + 2, base, base + 2, base + 3]))


func _shift_lever() -> void:
	_lever = Node3D.new()
	_lever.name = "ShiftLever"
	_lever.position = Vector3(0, 0.50, _eye.z - 0.27)
	add_child(_lever)
	var p := Panels.new()
	p.ring(Vector3(0, 0.02, 0), X, Z, 0.018, 0.048, Y, look.hide, MATTE, 16, -Y * 0.02)
	p.box(Vector3(0, 0.065, 0), Vector3(0.012, 0.11, 0.012), look.metal, METAL)
	p.box(Vector3(0, 0.135, 0), Vector3(0.036, 0.046, 0.042), look.metal if look.wheel == "deep" else look.trim, METAL if look.wheel == "deep" else MATTE)
	p.box(Vector3(0, 0.160, 0), Vector3(0.022, 0.004, 0.026), look.accent, LED)
	_add(_lever, p.mesh(), _finish)


# --- Glass ---------------------------------------------------------------------

func _glass_basis() -> Transform3D:
	# Origin at the middle of the lower edge; X across, Y up along the glass, Z inwards.
	var low := Vector3(0, _hood + 0.018, _cowl + 0.005)
	var high := Vector3(0, _glass_top.x, _glass_top.y)
	var up := (high - low).normalized()
	return Transform3D(Basis(X, up, X.cross(up)), low)


func _windscreen() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = RAIN
	_rain = ShaderMaterial.new()
	_rain.shader = _shader
	var plane := _glass_basis()
	var tall := Vector2(_hood + 0.018, _cowl + 0.005).distance_to(_glass_top)
	var low := _w * 0.80
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-low, 0, 0), Vector3(low, 0, 0), Vector3(_half_roof, tall, 0), Vector3(-_half_roof, tall, 0)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(-low, 0), Vector2(low, 0), Vector2(_half_roof, tall), Vector2(-_half_roof, tall)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_glass = _add(self, mesh, _rain)
	_glass.name = "Windscreen"
	_glass.transform = plane
	var blade := minf(tall * 0.94, _w * 0.62)
	var pivots := [Vector2(-_w * 0.10, 0.012), Vector2(_w * 0.62, 0.012)]
	_rain.set_shader_parameter("pivots", Vector4(pivots[0].x, pivots[0].y, pivots[1].x, pivots[1].y))
	_rain.set_shader_parameter("blade", blade)
	if _open: _rain.set_shader_parameter("blade", 0.0) # too low to need a wiper
	for pivot: Vector2 in (pivots if not _open else []):
		var arm := Node3D.new()
		arm.transform = plane * Transform3D(Basis.IDENTITY, Vector3(pivot.x, pivot.y, -0.012))
		add_child(arm)
		var turn := Node3D.new()
		arm.add_child(turn)
		var p := Panels.new()
		p.strip(Vector3.ZERO, Vector3(-blade * 0.62, 0.012, 0), 0.013, Z, Color("20242b"))
		p.strip(Vector3(-blade * 0.18, 0.004, 0.004), Vector3(-blade, 0.004, 0.004), 0.011, Z, INK)
		p.ring(Vector3.ZERO, X, Y, 0.0, 0.017, Z, Color("20242b"), MATTE, 10)
		_add(turn, p.mesh(), _finish)
		_blades.append(turn)


func _crack(level: int) -> void:
	if level == _cracked:
		return
	_cracked = level
	if is_instance_valid(_cracks):
		_cracks.queue_free()
		_cracks = null
	if level < 2:
		return
	var p := Panels.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for spot: Vector3 in ([Vector3(0.36, 0.30, 0.17)] if level == 2 else [Vector3(0.30, 0.34, 0.26), Vector3(-0.46, 0.14, 0.16)]):
		DamageMesh.cracks(p, Vector3(spot.x * _w, spot.y, -0.004), X, Y, Z, spot.z, rng, 0.0016)
	_cracks = _add(self, p.mesh(), _finish)
	_cracks.transform = _glass_basis()


# --- Screens and mirrors --------------------------------------------------------

func _panel_mesh(size: Vector2, region: Rect2) -> ArrayMesh:
	var h := size * 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-h.x, h.y, 0), Vector3(h.x, h.y, 0), Vector3(h.x, -h.y, 0), Vector3(-h.x, -h.y, 0)])
	var a := region.position
	var b := region.end
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _instruments() -> void:
	_screens = SubViewport.new()
	_screens.size = GAUGE_SIZE
	_screens.disable_3d = true
	_screens.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_screens)
	_gauges = Gauges.new()
	_screens.add_child(_gauges)
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_texture = _screens.get_texture()
	lit.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	if not _modelled.is_empty():
		_modelled_screens(lit)
		return
	# Cluster, under the hood of the dash.
	var wide := 0.345
	var cluster := _add(self, _panel_mesh(Vector2(wide, wide * 224.0 / 512.0), Rect2(0, 0, 2.0 / 3.0, 1)), lit)
	cluster.name = "Cluster"
	cluster.position = Vector3(_eye.x, _dash_y - 0.066, _brow - 0.022)
	cluster.rotation.x = -0.20
	# Centre screen, turned towards the driver.
	var holder := Node3D.new()
	holder.position = Vector3(0.0, _dash_y - 0.085, _brow + 0.055)
	holder.rotation = Vector3(-0.12, -0.22, 0)
	add_child(holder)
	var frame := Panels.new()
	frame.box(-Z * 0.009, Vector3(0.216, 0.192, 0.016), INK)
	frame.box(-Z * 0.012, Vector3(0.222, 0.198, 0.012), look.metal, METAL)
	_add(holder, frame.mesh(), _finish)
	_add(holder, _panel_mesh(Vector2(0.204, 0.1785), Rect2(2.0 / 3.0, 0, 1.0 / 3.0, 1)), lit)


## A picture on a part of the modelled cabin. corners: as the driver sees them, from the upper
## left clockwise. area: the share of that part to fill. It floats a hair in front of the part.
func _pane(corners: Array, region: Rect2, material: Material, area := Rect2(0, 0, 1, 1), lift := 0.004) -> MeshInstance3D:
	var q: Array[Vector3] = []
	for c: Array in corners: q.append(Vector3(c[0], c[1], c[2]))
	var spot := func(u: float, v: float) -> Vector3: return q[0].lerp(q[1], u).lerp(q[3].lerp(q[2], u), v)
	var out := (q[3] - q[0]).cross(q[1] - q[0]).normalized() * lift
	var middle: Vector3 = spot.call(area.get_center().x, area.get_center().y)
	var points := PackedVector3Array()
	for c: Vector2 in [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]:
		points.append(spot.call(c.x, c.y) + out - middle)
	var mesh := _panel_mesh(Vector2.ONE, region)
	var arrays := mesh.surface_get_arrays(0)
	arrays[Mesh.ARRAY_VERTEX] = points
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var part := _add(self, mesh, material)
	part.position = middle
	return part


## The instruments stand where the maker put them: behind the wheel, or all on one screen.
func _modelled_screens(lit: Material) -> void:
	var panes: Dictionary = _modelled.panes
	var dials := Rect2(0, 0, 2.0 / 3.0, 1)
	var map := Rect2(2.0 / 3.0, 0, 1.0 / 3.0, 1)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color("05070b")
	if panes.has("screen"): _pane(panes.screen, map, dark, Rect2(0, 0, 1, 1), 0.002)
	var cluster: MeshInstance3D
	if panes.has("cluster") or not panes.has("screen"):
		cluster = _pane(_dials(), dials, lit)
		if panes.has("screen"): _pane(panes.screen, map, lit, Rect2(0.03, 0.04, 0.42, 0.92))
	else:
		cluster = _pane(panes.screen, dials, lit, Rect2(0.02, 0.02, 0.96, 0.53))
		_pane(panes.screen, map, lit, Rect2(0.30, 0.56, 0.40, 0.43))
	cluster.name = "Cluster"


func _mirrors() -> void:
	_mirror_view = SubViewport.new()
	_mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mirror_view.positional_shadow_atlas_size = 0
	_mirror_view.size = Vector2i(384, 108)
	add_child(_mirror_view)
	_mirror_camera = Camera3D.new()
	_mirror_camera.fov = 26.0
	_mirror_camera.far = 260.0
	_mirror_camera.near = 0.2
	_mirror_camera.cull_mask = 0xFFFFF & ~CABIN_LAYER
	_mirror_view.add_child(_mirror_camera)
	_mirror_glass = StandardMaterial3D.new()
	_mirror_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mirror_glass.albedo_color = Color("8fa3b5")
	if not _modelled.is_empty(): # glass in the mirrors that the model has
		var regions := {"mirror": Rect2(0.76, 0.06, -0.52, 0.88), "left": Rect2(1.0, 0.0, -0.40, 1.0), "right": Rect2(0.40, 0.0, -0.40, 1.0)}
		for key: String in regions:
			if _modelled.panes.has(key): _pane(_modelled.panes[key], regions[key], _mirror_glass).name = key.capitalize()
		return
	# Interior mirror: the middle of the rear view, left and right exchanged.
	var inner := Node3D.new()
	inner.name = "Mirror"
	# Behind the glass, and never lower than the driver's line of sight.
	var hang := minf(_rail_f - 0.115, _eye.z - 0.42)
	inner.position = Vector3(-0.02, maxf(lerpf(_glass_top.x, _hood, inverse_lerp(_glass_top.y, _cowl, hang)) - 0.075, _eye.y + 0.03), hang)
	if _open: inner.position = Vector3(-0.02, _dash_y + 0.13, _brow - 0.05)
	add_child(inner)
	inner.look_at_from_position(inner.position, inner.position - (_eye - inner.position).normalized() - Vector3(0, 0, 0.55))
	var p := Panels.new()
	p.box(-Z * 0.012, Vector3(0.216, 0.066, 0.022), INK)
	if _open: p.strip(Vector3(0, -0.03, -0.02), Vector3(0, -0.12, -0.02), 0.02, Z, INK)
	else: p.strip(Vector3(0, 0.03, -0.02), Vector3(0, 0.12, 0.05), 0.02, Z, INK)
	_add(inner, p.mesh(), _finish)
	_add(inner, _panel_mesh(Vector2(0.206, 0.056), Rect2(0.76, 0.06, -0.52, 0.88)), _mirror_glass)
	# Door mirrors show the outer thirds.
	for s: float in [-1.0, 1.0]:
		var outer := Node3D.new()
		outer.position = Vector3(s * (_w + 0.045), _hood + 0.150, lerpf(_cowl, _rail_f, 0.36))
		outer.rotation.y = -s * 0.32 if s < 0.0 else -0.42
		add_child(outer)
		var q := Panels.new()
		q.box(-Z * 0.045, Vector3(0.205, 0.118, 0.080), Color.WHITE, COAT)
		q.box(-Z * 0.003, Vector3(0.196, 0.108, 0.010), INK)
		q.strip(Vector3(-s * 0.09, -0.045, -0.04), Vector3(-s * 0.21, -0.10, -0.03), 0.045, Z, INK)
		_add(outer, q.mesh(), _finish)
		var face := _add(outer, _panel_mesh(Vector2(0.182, 0.094), Rect2(1.0, 0.0, -0.40, 1.0) if s < 0.0 else Rect2(0.40, 0.0, -0.40, 1.0)), _mirror_glass)
		face.position.z = 0.004


func _set_mirrors(mode: int) -> void:
	_mirror_mode = mode
	_mirror_view.size = Vector2i(768, 216) if mode == 2 else Vector2i(384, 108)
	_mirror_glass.albedo_texture = _mirror_view.get_texture() if mode > 0 else null
	# The picture is graded twice, once in the mirror and once on screen.
	_mirror_glass.albedo_color = Color(1.7, 1.7, 1.7) if mode > 0 else Color("73828f")


## Bonnet and wings as the driver sees them, cut from the present coachwork. A modelled cabin
## has its own, until the first dent.
func _cut_nose(shell: MeshInstance3D) -> void:
	_source = shell.mesh
	var coat: ShaderMaterial = shell.get_surface_override_material(0)
	if not _modelled.is_empty() and not _source.resource_path.is_empty():
		_nose.mesh = load(IMPORTED).mesh(_model, "nose")
	else:
		var arrays := _source.surface_get_arrays(0)
		arrays[Mesh.ARRAY_TANGENT] = null
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.size() != _cut_from: # a dent moves corners and never adds any
			_cut_from = indices.size()
			_cut = _ahead(arrays[Mesh.ARRAY_VERTEX], indices)
		if _cut.is_empty():
			_nose.mesh = null
			return
		arrays[Mesh.ARRAY_INDEX] = _cut
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_nose.mesh = mesh
	_nose.layers = CABIN_LAYER
	_nose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _nose.mesh.get_surface_count() > 0: _nose.set_surface_override_material(0, coat) # some bonnets are out of sight
	for key: String in ["paint", "finish", "pearl"]:
		var value: Variant = coat.get_shader_parameter(key)
		if value != null: _finish.set_shader_parameter(key, value)


func _ahead(points: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		if maxf(a.z, maxf(b.z, c.z)) < _cowl + 0.02 and maxf(a.y, maxf(b.y, c.y)) > 0.45:
			kept.append(indices[i])
			kept.append(indices[i + 1])
			kept.append(indices[i + 2])
	return kept


# --- Every frame while in view ----------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _screens and not is_visible_in_tree():
		_screens.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func refresh(dt: float, game) -> void:
	var player = game.player
	var sim = player.sim
	var lights = game.module("lights")
	var condition = game.module("condition")
	if _gauges._roads == null:
		_gauges.setup(look, game.roads)
	if game.body.shell.mesh != _source:
		_cut_nose(game.body.shell)
	_wheel.get_child(0).rotation.z = clampf(sim.steer_angle * 5.5, -2.7, 2.7)
	if _lever: _lever.rotation.x = lerpf(_lever.rotation.x, (0.14 if sim.gear % 2 == 0 else -0.14) if sim.gear != 0 else 0.0, 1.0 - exp(-14.0 * dt))
	var wet: float = game.climate.wet
	var night: float = game.climate.night
	var swing: float = lights.wiper if lights else 0.0
	for blade in _blades:
		blade.rotation.z = -swing * 1.95
		if not _modelled.is_empty(): blade.visible = swing > 0.01 # the model has its own pair at rest
	# The film covers the whole picture: draw it only while there is something on the glass.
	_glass.visible = wet > 0.005 or sim.damage > 0.05
	_rain.set_shader_parameter("wet", wet)
	_rain.set_shader_parameter("rush", smoothstep(20.0, 160.0, sim.speed))
	_rain.set_shader_parameter("phase", lights._wipe if lights else 0.0)
	_rain.set_shader_parameter("wiping", 1.0 if lights and lights.wiping else 0.0)
	_rain.set_shader_parameter("dirt", 0.03 + 0.10 * sim.damage)
	_rain.set_shader_parameter("glow", Color(0.62, 0.74, 0.86).lerp(Color(0.20, 0.26, 0.40), night))
	_crack(condition.stages[0] if condition else 0)
	var lamps: bool = game.headlights.visible
	_dome.light_energy = 0.0 if _open else 0.5 * (lights.dome if lights else 0.0)
	_glow.light_energy = lerpf(0.05, 0.16, night) if lamps or night > 0.1 else 0.0
	_tick += 1
	# Instruments at 30 Hz, 20 on a phone; mirrors at the rate the player chose.
	_gauge_wait -= dt
	if _gauge_wait <= 0.0:
		_gauge_wait = maxf(0.0, _gauge_wait + (0.05 if Platform.mobile() else 1.0 / 30.0))
		_gauges.show_state(_reading(game, sim, lights))
		_screens.render_target_update_mode = SubViewport.UPDATE_ONCE
	var mode: int = game.profile.settings.get("mirrors", 1)
	if mode != _mirror_mode:
		_set_mirrors(mode)
	if mode > 0 and _tick % (3 if mode == 1 else 1) == 0:
		var pose: Transform3D = player.drawn()
		_mirror_camera.global_transform = pose * Transform3D(Basis(Y, PI), Vector3(0, _roof + _lift - 0.05, 0.4))
		_mirror_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _reading(game, sim, lights) -> Dictionary:
	var mph: bool = game.profile.settings.units == 1
	var scale_to := 0.621371 if mph else 1.0
	var hour: float = game.climate.hour
	return {"speed": sim.speed * scale_to, "unit": "mph" if mph else "km/h", "dial": 200.0 if mph else 320.0, "rpm": sim.rpm, "redline": sim.spec.redline,
		"gear": sim.gear, "fuel": sim.fuel if sim.fuel_on else -1.0, "temp": clampf((sim.engine_temp - 50.0) / 80.0, 0.0, 1.0) if sim.damage_mode == sim.Damage.FULL else 0.3,
		"boosting": sim.boosting, "g": absf(sim.lateral_g), "signals": lights.signals if lights else 0, "lit": lights.blinking if lights else false,
		"high": lights.high if lights else false, "lamps": game.headlights.visible, "handbrake": sim.braking and sim.slide > 0.1,
		"engine_warning": sim.engine_wear > 0.4, "flat": sim.damage_mode == sim.Damage.FULL and sim.tires.count(1.0) < 4, "low_fuel": sim.fuel_on and sim.fuel < 0.15,
		"abs_off": not sim.abs_on, "tc_off": not sim.traction_control, "pos": sim.pos, "yaw": sim.yaw,
		"route": game.activity.route if game.activity else game.nav.route, "clock": "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)],
		"note": "RAIN" if game.climate.wet > 0.0 else "", "place": game.roads.district(sim.pos)}
