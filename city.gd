extends Node3D
## Port Azure. Static scenery is batched by block. Window bays are shaded on the
## building faces, so a 50-floor tower costs the same as a five-floor one.

const UP = Vector3.UP
const EAST = Vector3.RIGHT
const SOUTH = Vector3.BACK
const ICE = Color("77f4fa")
const GOLD = Color("ffcd78")
const CORAL = Color("ff594e")
const PINK = Color("ff7198")
const LILAC = Color("b396ff")
const STEEL = Color("364459")
const INK = Color("20283e")
const WHITE = Color("e1e4df")
const LIGHTS = [ICE, GOLD, CORAL, PINK, LILAC, Color("ffe8c2")]
const GLASS = [Color("416080"), Color("365678"), Color("386376"), Color("58678b"), Color("494e73")]
const STUCCO = [Color("e9ba96"), Color("dfe2de"), Color("db907a"), Color("a0c3c3"), Color("d5bbac"), Color("d4abc1")]
const CARGO = [Color("b84c46"), Color("347682"), Color("e3994d"), Color("6782a2"), Color("bfcec9")]

# UV2.x: negative = luminous paint, 0 = opaque, 1..5 = curtain wall,
# balconies, masonry, street-level glazing, corrugated steel. UV2.y seeds bays.
const CITY_SHADER = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float night = 0.42;
varying vec3 pos;
varying vec3 outward;

void vertex() {
    pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    outward = mat3(MODEL_MATRIX) * NORMAL;
}

float tile_hash(vec2 p) {
    vec3 s = fract(p.xyx * vec3(.1031, .1030, .0973));
    s += dot(s, s.yzx + 33.33);
    return fract((s.x + s.y) * s.z);
}

void fragment() {
    vec3 base = COLOR.rgb;
    vec3 emit = vec3(0.0);
    float kind = UV2.x;
    float dusk = smoothstep(.0, .11, night) * (1.0 - smoothstep(.35, .97, night));
    float occupancy = night + dusk * .4 * (1.0 - night);
    if (kind < -0.1) {
        emit = base * -kind * (.77 + night * .38);
        base *= .30;
    } else if (kind > .5) {
        vec2 cell = floor(UV);
        vec2 p = fract(UV);
        float seed = UV2.y;
        float bay = tile_hash(cell + seed);
        float floor_id = tile_hash(vec2(seed, cell.y));
        vec2 fw = clamp(fwidth(UV), vec2(.001), vec2(.47));
        vec2 edge = min(p, 1.0 - p);
        if (kind > 4.5) {
            base *= .81 + .19 * smoothstep(.03, .16, edge.x);
        } else {
            bool shop = kind > 3.5;
            bool stucco = kind > 2.5 && !shop;
            bool balcony = kind > 1.5 && kind < 2.5;
            float trim = stucco ? .16 : (balcony ? .075 : .026);
            float lintel = stucco ? .20 : (balcony ? .16 : .068);
            vec2 inner = smoothstep(vec2(trim, lintel) - fw * .44,
                                    vec2(trim, lintel) + fw * .44, edge);
            float glass = inner.x * inner.y;
            float horizon = clamp(pos.y / 90.0, 0.0, 1.0);
            vec3 r = reflect(normalize(pos - CAMERA_POSITION_WORLD), normalize(outward));
            float sunset = max(0.0, dot(r, vec3(-.384, .14, -.912)));
            sunset = sunset * sunset * dusk;
            vec3 sky = mix(vec3(.13, .23, .37), vec3(.52, .69, .85), horizon);
            sky += sunset * vec3(.61,.25,.12) * (.42 + horizon * .58);
            vec3 pane = mix(sky, base, stucco ? .14 : .42);
            pane *= .64 + bay * .16 + floor_id * .25 + p.y * .08;
            float lit = smoothstep(.96 - occupancy * .54, .98 - occupancy * .54, bay * .78 + floor_id * .22);
            if (shop) {
                lit = .32 + bay * .63;
                pane *= .56;
                lit *= .6 + .4 * step(.32, p.y);
            }
            vec3 lamp = mix(vec3(1.,.69,.36),vec3(1.,.91,.72),floor_id);
            if (floor_id < .26 || bay < .19) { lamp = vec3(.42,.83,1.); }
            float blinds = 1.0 - .48 * step(.84, p.y);
            emit = glass * (pane * (.23 + .12 * dusk) + lamp * lit * (.22 + occupancy * .66) * blinds);
            if (balcony) {
                base *= .63 + .37 * step(.10,p.y);
                float rail = step(.18,p.y) * (1.0 - step(.25,p.y));
                glass *= 1.0 - rail;
                emit *= 1.0 - rail;
            }
            base = mix(base * (stucco || balcony ? .98 : .58), pane, glass);
        }
    }
    ALBEDO = base * .88;
    EMISSION = emit + base * (.135 - .035 * night);
    ROUGHNESS = .88;
}
"""

const OCEAN_SHADER = """
shader_type spatial;
render_mode unshaded;
uniform float night = 0.42;
varying vec3 pos;
void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec3 dir = normalize(pos - CAMERA_POSITION_WORLD);
    float dusk = smoothstep(.0, .11, night) * (1.0 - smoothstep(.35, .97, night));
    float t = TIME * 1.17;
    vec2 p = pos.xz;
    float a = sin(p.x * .43 + sin(p.y * .18 + t * .6) + t);
    float b = sin(p.y * 1.43 - p.x * .81 + a * 2.3 - t);
    float c = sin(p.x * 2.24 + p.y * 3.8 + b + t * 1.28);
    float ripple = (a + b + c) * .333;
    float reflection = clamp(1.0 - abs(dir.y) * 10.0 + ripple * .21, 0., 1.);
    vec3 water = mix(vec3(.055,.345,.49),vec3(.46,.63,.80), reflection * .78);
    water += vec3(.23,.016,.023) * reflection * dusk;
    water *= 1.0 - night * vec3(.83,.76,.59);
    float streak = max(0., dot(dir.xz, vec2(-.387,-.922)));
    streak = pow(streak, 16.) * dusk;
    float glint = smoothstep(.49, .86, ripple) * (1.0 - smoothstep(85.,320.,distance(CAMERA_POSITION_WORLD,pos)));
    water += vec3(.98,.56,.18) * streak * (.24 + glint);
    ALBEDO = water + vec3(.48,.71,.93) * glint * (.47 - night * .33);
}
"""

var _rng = RandomNumberGenerator.new()
var _city = ShaderMaterial.new()
var _sea = ShaderMaterial.new()
var _vertices = PackedVector3Array()
var _normals = PackedVector3Array()
var _uv = PackedVector2Array()
var _codes = PackedVector2Array()
var _colors = PackedColorArray()
var _indices = PackedInt32Array()
var _lamps: Array[Transform3D] = []
var _palms: Array[Transform3D] = []
var _trees: Array[Transform3D] = []
var _night = .42


func setup() -> void:
	if _city.shader != null:
		return
	_rng.seed = 712393
	_city.shader = Shader.new()
	_city.shader.code = CITY_SHADER
	_sea.shader = Shader.new()
	_sea.shader.code = OCEAN_SHADER
	set_night(_night)
	for i in 6:
		for j in 6:
			_block(i, j)
			_flush("Block_%d_%d" % [i, j])
	_coast()
	_hills()
	_lamp_model()
	_scatter("BoulevardLights", _lamps)
	_palm_model()
	_scatter("DatePalms", _palms)
	_tree_model()
	_scatter("StreetTrees", _trees)


func set_night(factor: float) -> void:
	_night = clampf(factor, 0.0, 1.0)
	_city.set_shader_parameter("night", _night)
	_sea.set_shader_parameter("night", _night)


# Faces use Godot's clockwise winding. All materials, including neon trim,
# share the same opaque surface. No alpha sorting or per-window geometry.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, kind: float = 0.0, bays: Vector2 = Vector2.ONE, seed_value: float = 0.0) -> void:
	var k = _vertices.size()
	var n = (d - a).cross(b - a).normalized()
	var code = Vector2(kind, seed_value)
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	_vertices.append(d)
	_uv.append(Vector2.ZERO)
	_uv.append(Vector2(0, bays.y))
	_uv.append(bays)
	_uv.append(Vector2(bays.x, 0))
	for v in 4:
		_normals.append(n)
		_colors.append(tint)
		_codes.append(code)
	_indices.append(k)
	_indices.append(k + 1)
	_indices.append(k + 2)
	_indices.append(k)
	_indices.append(k + 2)
	_indices.append(k + 3)


func _tri(a: Vector3, b: Vector3, c: Vector3, tint: Color, kind: float = 0.0) -> void:
	var k = _vertices.size()
	var n = (c - a).cross(b - a).normalized()
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	for v in 3:
		_normals.append(n)
		_colors.append(tint)
		_codes.append(Vector2(kind, 0))
		_uv.append(Vector2.ZERO)
		_indices.append(k + v)


func _mesh(mat: ShaderMaterial) -> ArrayMesh:
	var data = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _vertices
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _colors
	data[Mesh.ARRAY_TEX_UV] = _uv
	data[Mesh.ARRAY_TEX_UV2] = _codes
	data[Mesh.ARRAY_INDEX] = _indices
	var result = ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	result.surface_set_material(0, mat)
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()
	_uv = PackedVector2Array()
	_codes = PackedVector2Array()
	_indices = PackedInt32Array()
	return result


func _flush(title: String, water: bool = false) -> void:
	var batch = MeshInstance3D.new()
	batch.name = title
	batch.mesh = _mesh(_sea if water else _city)
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)


func _scatter(title: String, placements: Array[Transform3D]) -> void:
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh(_city)
	mm.instance_count = placements.size()
	for i in placements.size():
		mm.set_instance_transform(i, placements[i])
	var batch = MultiMeshInstance3D.new()
	batch.name = title
	batch.multimesh = mm
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	placements.clear()


func _pick(colors: Array) -> Color:
	return colors[_rng.randi_range(0, colors.size() - 1)]


func _plane(center: Vector3, width: float, depth: float, tint: Color, kind: float = 0.0) -> void:
	var dx = EAST * width * .5
	var dz = SOUTH * depth * .5
	_quad(center - dx + dz, center - dx - dz, center + dx - dz, center + dx + dz, tint, kind)


func _box(center: Vector3, size: Vector3, tint: Color, kind: float = 0.0, bottom: bool = false) -> void:
	var x = EAST * size.x * .5
	var y = UP * size.y * .5
	var z = SOUTH * size.z * .5
	var a = center - x - y + z
	var b = center + x - y + z
	var c = center + x - y - z
	var d = center - x - y - z
	var h = y * 2.0
	_quad(a, a+h, b+h, b, tint, kind)
	_quad(b, b+h, c+h, c, tint, kind)
	_quad(c, c+h, d+h, d, tint, kind)
	_quad(d, d+h, a+h, a, tint, kind)
	_quad(a+h, d+h, c+h, b+h, tint, kind)
	if bottom:
		_quad(a, b, c, d, tint, kind)


func _beam(a: Vector3, b: Vector3, width: float, tint: Color, kind: float = 0.0) -> void:
	var axis = (b - a).normalized()
	var side = EAST if absf(axis.y) > .99 else axis.cross(UP).normalized()
	var x = side * width * .5
	var z = side.cross(axis) * width * .5
	_quad(a-x+z, b-x+z, b+x+z, a+x+z, tint, kind)
	_quad(a+x+z, b+x+z, b+x-z, a+x-z, tint, kind)
	_quad(a+x-z, b+x-z, b-x-z, a-x-z, tint, kind)
	_quad(a-x-z, b-x-z, b-x+z, a-x+z, tint, kind)


func _building(base: Vector3, w: float, d: float, h: float, tint: Color, kind: float, cut: float = 0.0) -> void:
	var x = EAST * w * .5
	var z = SOUTH * d * .5
	var rise = UP * h
	var corners = [base-x+z, base+x+z, base+x-z, base-x-z]
	if cut > 0.0:
		var dx = EAST * cut
		var dz = SOUTH * cut
		corners = [base-x+z+dx, base+x+z-dx, base+x+z-dz, base+x-z+dz,
			base+x-z-dx, base-x-z+dx, base-x-z+dz, base-x+z-dz]
	var seed_value = _rng.randf_range(0, 340)
	var spacing = .63 if kind == 5.0 else (3.8 if kind == 2.0 else 2.75)
	var levels = 1.0 if kind >= 4.0 else maxf(1.0, roundf(h / 3.5))
	for i in corners.size():
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % corners.size()]
		var bays = Vector2(maxf(1.0, roundf(a.distance_to(b) / spacing)), levels)
		_quad(a, a+rise, b+rise, b, tint, kind, bays, seed_value + i)
		_tri(base+rise, b+rise, a+rise, tint, minf(0, kind))


func _block(i: int, j: int) -> void:
	var center = Vector3(i * 160 - 400, -.085, j * 160 - 400)
	var port = j == 5 && i < 5
	var coastal = i == 0
	var heights = j == 0
	var eastside = i == 5
	var pavement = Color("888895") if port else Color("adaaac")
	_plane(center, 124.0, 124.0, pavement)
	_plane(center + UP * .005, 112.0, 112.0, Color("767886") if port else Color("818d8c"))
	for n in [EAST, -EAST, SOUTH, -SOUTH]:
		var along: Vector3 = UP.cross(n)
		for s in [-1, 1]:
			_place_lamp(center + n * 60.8 + along * (s * 33.0), n)
			_plant(center + n * 59.4 + along * (s * 51.0), coastal || (!port && !heights && !eastside))
		if !port:
			# Keep the hotel marquee in clear view from the first chase camera.
			var shift = -22.0 if i == 0 && j == 4 && n == -EAST else 0.0
			_plant(center + n * 59.4 + SOUTH * shift, coastal || !heights && !eastside)
			var garden = center + n * 58.95
			_box(garden + UP * .30, along.abs() * 12.0 + n.abs() * 2.45 + UP * .60, Color("d7c8b6"))
			_box(garden + UP * .78, along.abs() * 11.6 + n.abs() * 2.1 + UP * .45, Color("41796a"))
	for u in [-1, 1]:
		for v in [-1, 1]:
			var lot = center + Vector3(u * 30, 0, v * 30)
			var face = Vector3(u, 0, 0) if (i + j) % 2 == 0 else Vector3(0, 0, v)
			if i == 0 && j == 4 && u == -1 && v == -1:
				_hotel(center + Vector3(-31, 0, -33))
			elif port:
				_docks(lot, u, v, i)
			elif coastal || heights || eastside:
				var count = _rng.randi_range(2, 7) if heights else _rng.randi_range(3, 10)
				if i == 0 && j == 4 && u == -1:
					lot += Vector3(7, 0, 8)
					_shops(lot, 39.0, 34.0, 2, -EAST, "")
				elif !heights && u == 1 && v == -1:
					_tower(lot, _rng.randi_range(12, 23), i + j)
				else:
					var nameplate = ""
					if u == -1 && v == 1:
						nameplate = ["MIRA", "ARIA", "NOVA", "SOL", "AVENUE", "PACIFIC"][(i + j) % 6]
					_shops(lot, _rng.randf_range(42, 51), _rng.randf_range(42, 51), count, face, nameplate)
			elif i == 2 && j == 2 && u == -1 && v == -1:
				_spire(lot)
			else:
				var distance = Vector2(lot.x, lot.z).length()
				var levels = roundi(11 + 34 * clampf(1.0 - distance / 360.0, 0, 1) * _rng.randf_range(.5, 1.17))
				if _rng.randf() < .23:
					_shops(lot, 50, 48, _rng.randi_range(3, 7), face, "METRO" if v == 1 else "")
				else:
					_tower(lot, levels, _rng.randi_range(0, 8))


func _podium(p: Vector3, w: float, d: float, light_color: Color, cut: float = 0.0) -> void:
	_building(p, w, d, 4.55, STEEL, 4, cut)
	_building(p + UP * 4.55, w + 1.55, d + 1.55, .77, INK, 0, cut)
	_building(p + UP * 5.32, w + 1.62, d + 1.62, .23, light_color, -.95, cut)


func _shops(p: Vector3, w: float, d: float, floors: int, face: Vector3, nameplate: String) -> void:
	var accent = _pick(LIGHTS)
	var stucco = _pick(STUCCO)
	var h = floors * 3.42
	var cut = 4.5 if _rng.randf() < .36 else 0.0
	_podium(p, w, d, accent, cut)
	_building(p + UP * 5.55, w, d, h, stucco, 2.0 if cut > 0.0 else 3.0, cut)
	_building(p + UP * (h + 5.55), w + .92, d + .92, .75, WHITE, 0, cut)
	_box(p + UP * (h + 7.28), Vector3(w * .54, 1.96, d * .51), STEEL)
	var right = UP.cross(face)
	var span = w if face.z != 0 else d
	var out = p + face * .5 * (d if face.z != 0 else w)
	for s in [-1, 1]:
		var entrance = out + right * (s * span * .205)
		_box(entrance + face * 1.2 + UP * 3.7, right.abs() * (span * .28) + face.abs() * 2.45 + UP * .25, stucco, 0, true)
		_box(entrance + face * 2.37 + UP * 3.5, right.abs() * (span * .28) + face.abs() * .21 + UP * .35, accent, -.7)
	if !nameplate.is_empty():
		_sign(out + face * .23 + UP * 8.35, face, 14.5, nameplate, accent)


func _tower(p: Vector3, levels: int, model: int) -> void:
	var w = _rng.randf_range(29, 44)
	var d = _rng.randf_range(31, 45)
	var h = levels * 3.68
	var glass = _pick(GLASS)
	var glow = _pick(LIGHTS)
	var cut = [0.0, 3.4, 8.5][model % 3]
	_podium(p, 49, 48, glow)
	_building(p + UP * 5.55, 48.3, 47.3, 7.22, glass.lightened(.13), 2)
	var foot = p + UP * 12.77
	_building(foot, w, d, h, glass, 1, cut)
	var roof = foot + UP * h
	_building(roof, w + .65, d + .65, 1.2, STEEL, 0, cut)
	_building(roof + UP * 1.2, w + .73, d + .73, .55, glow, -1, cut)
	if model % 3 == 0:
		for s in [-1, 1]:
			var rib = foot + Vector3(s * (w * .5 - 1.6), h * .5, 0)
			_box(rib, Vector3(1.8, h + 4, d + 1.25), Color("9daaba"))
			_box(rib, Vector3(.31, h + 4.1, d + 1.45), glow, -.85)
	elif model % 3 == 1:
		for k in range(5, levels, 5):
			_building(foot + UP * (k * 3.68), w + 1.13, d + 1.13, .8, Color("a0afbd"), 0, cut)
	else:
		_building(roof + UP * 1.75, w * .72, d * .72, 9.1, glass, 1, 5.2)
		_building(roof + UP * 10.85, w * .73, d * .73, .65, glow, -.95, 5.2)
		roof += UP * 9.75
	_box(roof + UP * 3.98, Vector3(w * .57, 4.46, d * .6), STEEL)
	if levels > 18 && model % 2 == 1:
		_mast(roof + UP * 6.21, 13.5)


func _mast(p: Vector3, h: float) -> void:
	_box(p + UP * h * .5, Vector3(.56, h, .56), Color("b6c2cf"))
	_box(p + UP * h, Vector3(.88, .94, .88), CORAL, -1.65)


func _spire(p: Vector3) -> void:
	_podium(p, 51, 51, ICE, 6.0)
	var foot = p + UP * 5.55
	for k in 5:
		var width = 49.0 - k * 7.0
		var h = 72.0 - 14.0 * k
		_building(foot, width, width, h, GLASS[1], 1, width * .24)
		_building(foot + UP * h, width + .8, width + .8, 1.4, ICE, -1, width * .24)
		for direction in [EAST, -EAST, SOUTH, -SOUTH]:
			var middle = foot + direction * width * .5 + UP * (h * .5 + 2.1)
			_box(middle, Vector3(1.8, h + 4.2, 1.8), WHITE)
			_box(middle + direction, Vector3(.5, h + 4.2, .5), ICE, -1)
		foot += UP * (h + 1.4)
	_mast(foot, 31.0)


func _hotel(p: Vector3) -> void:
	var cream = Color("ffe0b1")
	var stucco = Color("f0a787")
	_podium(p, 49, 46, CORAL, 10)
	_building(p + UP * 5.55, 49, 46, 10.5, stucco, 2, 10)
	for k in 3:
		_building(p + UP * (15.7 + k * .57), 50 + k * .36, 47 + k * .36, .57, cream, -.35, 10)
	var tower = p + Vector3(4, 17.41, -4)
	_building(tower, 35, 31, 28.8, Color("b6d0cd"), 2, 7)
	for k in 3:
		var setback = tower + UP * (28.8 + k * 3.8)
		_building(setback, 36 - k * 7, 32 - k * 6, .5, GOLD, -.95, 6)
		_building(setback + UP * .5, 32 - k * 7, 29 - k * 6, 3.3, stucco, 1, 5)
	var face = (SOUTH - EAST).normalized()
	var banner = p + Vector3(-19.5, 10.55, 18) + face * .33
	_sign(banner, face, 14.8, "AZURE", GOLD)
	for s in [-1, 1]:
		var along = UP.cross(face) * s
		for k in 3:
			var start = banner + along * 7.4 + UP * (.66 - k * .66)
			_beam(start, start + along * (3.85 - .65 * k), .28, CORAL, -1.12)
	var fin = tower + Vector3(-16.2, 14.2, 14.2)
	_box(fin, Vector3(3.6, 30, 3.9), INK)
	for s in [-1, 1]:
		_box(fin + EAST * (1.66 * s), Vector3(.23, 30.2, 4.17), CORAL, -1.2)
	for k in 5:
		_text(fin + UP * (10.4 - 5.2 * k) + SOUTH * 2, SOUTH, 2.33, "HOTEL"[k], cream)
	_mast(tower + UP * 40.2, 7.4)


# Original single-stroke lettering in a 4 by 6 grid. A negative point lifts
# the pen. The signs are coplanar ribbons within the same mesh as their shop.
const GLYPHS = {
	"A": [0,26,40,-1,12,32], "C": [45,36,16,5,1,10,30,41],
	"E": [46,6,0,40,-1,3,33], "F": [46,6,0,-1,3,33],
	"G": [45,36,16,5,1,10,30,41,43,23], "H": [6,0,-1,3,43,-1,46,40], "I": [6,46,-1,26,20,-1,0,40],
	"L": [6,0,40], "M": [0,6,22,46,40], "N": [0,6,40,46],
	"O": [1,5,16,36,45,41,30,10,1], "P": [0,6,36,45,44,33,3],
	"R": [0,6,36,45,44,33,3,-1,13,40], "S": [45,36,16,5,4,13,33,42,41,30,10,1],
	"T": [6,46,-1,26,20], "U": [6,1,10,30,41,46], "V": [6,20,46],
	"Y": [6,23,46,-1,23,20], "Z": [6,46,0,40], "0": [1,5,16,36,45,41,30,10,1],
	"7": [6,46,10], " ": []
}


func _text(mid: Vector3, face: Vector3, width: float, word: String, tint: Color) -> void:
	var right = UP.cross(face)
	var unit = width / (word.length() * 6.05 - 2.05)
	var origin = mid - right * (width * .5) - UP * (unit * 3)
	for letter in word:
		var pen = false
		var last = Vector3.ZERO
		for point in GLYPHS[letter]:
			if point < 0:
				pen = false
				continue
			var y = point % 10
			var pos = origin + unit * (right * (floorf(point * .1) + (y - 3) * .11) + UP * y)
			if pen:
				var axis = (pos - last).normalized() * (.43 * unit)
				var edge = face.cross(axis)
				_quad(last - axis - edge, last - axis + edge, pos + axis + edge, pos + axis - edge, tint, -1.25)
			last = pos
			pen = true
		origin += right * (unit * 6.05)


func _sign(mid: Vector3, face: Vector3, width: float, word: String, tint: Color) -> void:
	var x = UP.cross(face) * width * .5
	var y = UP * (.075 + .46 / word.length()) * width
	_quad(mid-x-y, mid-x+y, mid+x+y, mid+x-y, INK)
	_text(mid + face * .068, face, width * .81, word, tint)
	for s in [-1, 1]:
		var edge = mid + y * s + face * .05
		_beam(edge - x, edge + x, .17, tint, -.96)


func _docks(p: Vector3, u: int, v: int, i: int) -> void:
	if u == v:
		var height = _rng.randf_range(10, 17)
		var body = _pick([Color("778494"), Color("728998"), Color("abaca3")])
		_building(p, 49, 43, height, body, 5)
		_box(p + UP * (height + .5), Vector3(50.3, 1, 44.3), INK)
		var end = p + SOUTH * v * 21.66
		for k in [-1, 0, 1]:
			var door = end + EAST * (k * 14)
			_box(door + UP * 3.2, Vector3(10, 6.4, .28), STEEL)
			_box(door + UP * 6.9, Vector3(10, .23, .55), GOLD, -1.12)
		_sign(end + UP * (height - 1.9), SOUTH * v, 14, "PIER 07" if i < 2 else "CARGO", ICE)
	elif v == 1:
		for k in 4:
			var tank = p + Vector3((k % 2) * 22 - 11, 0, (k >> 1) * 22 - 11)
			var h = 18.0 + (i % 3) * 5
			_building(tank, 18, 18, h, Color("c4c5bd"), 0, 5.3)
			_building(tank + UP * h, 18.2, 18.2, 2.7, CORAL, 0, 5.36)
			_building(tank + UP * (h+2.7), 17, 17, 1.4, WHITE, 0, 5.0)
	else:
		for k in 12:
			var cargo = p + Vector3((k % 3) * 14.8 - 14.8, 0, floorf(k / 3.0) * 9 - 13.5)
			for layer in _rng.randi_range(1, 4):
				_building(cargo + UP * layer * 3.4, 13.2, 6.4, 3.38, _pick(CARGO), 5)


func _place_lamp(p: Vector3, facing: Vector3) -> void:
	_lamps.append(Transform3D(Basis(UP, atan2(facing.x, facing.z)), p))


func _plant(p: Vector3, palm: bool) -> void:
	var angle = _rng.randf_range(0, TAU)
	var scale_y = _rng.randf_range(.80, 1.21)
	var pose = Transform3D(Basis(UP, angle).scaled(Vector3(1, scale_y, 1)), p)
	if palm:
		_palms.append(pose)
	else:
		_trees.append(pose)


func _lamp_model() -> void:
	var metal = Color("40536a")
	_box(UP * .47, Vector3(.49, .94, .49), STEEL)
	_box(UP * 4.43, Vector3(.19, 7.1, .19), metal)
	_box(UP * 1.16, Vector3(.25, .32, .25), GOLD, -.82)
	_beam(UP * 7.88, Vector3(0, 8.62, .84), .21, metal)
	_box(Vector3(0, 8.59, 1.24), Vector3(.52, .23, 1.31), STEEL, 0, true)
	_box(Vector3(0, 8.42, 1.28), Vector3(.49, .18, 1.14), Color("fff2ca"), -1.3, true)


func _palm_model() -> void:
	var joint = Vector3(-.36, 4.9, .16)
	var crown = Vector3(.34, 10.2, .10)
	_beam(Vector3.ZERO, joint, .47, Color("83594a"))
	_beam(joint, crown, .36, Color("986b56"))
	_beam(crown - UP * .82, crown, .73, Color("684f3e"))
	for i in 11:
		var a = i * 2.39996
		var out = Vector3(cos(a), 0, sin(a))
		var side = out.cross(UP)
		var length = 3.02 - .13 * (i % 3) if i < 7 else 2.13
		var slope = -.82 - .48 * (i % 3) if i < 7 else .70 + .3 * (i % 2)
		var ridge = crown + out * length * .49 + UP * (1.0 + slope * .33)
		var tip = crown + out * length + UP * slope
		var green = _pick([Color("287665"), Color("2c8260"), Color("5a9a63"), Color("47784b")])
		for s in [-1, 1]:
			var edge = ridge + side * (.48 * s) - UP * .27
			var barb = tip.lerp(ridge, .26) + side * (.36 * s) - UP * .34
			var color = green.darkened(.16) if s == -1 else green
			if s == 1:
				_tri(crown, edge, ridge, color)
				_tri(ridge, edge, barb, color)
				_tri(ridge, barb, tip, color)
				_tri(crown, ridge, edge, color)
				_tri(ridge, tip, edge, color)
			else:
				_tri(crown, ridge, edge, color)
				_tri(ridge, barb, edge, color)
				_tri(ridge, tip, barb, color)
				_tri(crown, edge, ridge, color)
				_tri(ridge, edge, tip, color)


func _tree_model() -> void:
	_box(UP * 2.1, Vector3(.54, 4.2, .54), Color("684b42"))
	for i in 7:
		var a = i * TAU / 7
		var b = (i + 1) * TAU / 7
		var u = Vector3(cos(a), 0, -sin(a))
		var v = Vector3(cos(b), 0, -sin(b))
		var k1 = u * 2.87 + UP * (4.26 + .37 * (i % 2))
		var k2 = v * 2.87 + UP * (4.26 + .37 * (((i + 1) % 7) % 2))
		var k3 = u * 2.24 + UP * 6.25
		var k4 = v * 2.24 + UP * 6.25
		_tri(UP * 2.6, k1, k2, Color("306655"))
		_quad(k1, k3, k4, k2, Color("388469"))
		_tri(k3, UP * 7.36, k4, Color("639962"))


func _coast() -> void:
	_plane(Vector3(-1552, -1.62, 552), 2100, 2100, Color.WHITE)
	_flush("Pacific", true)
	_box(Vector3(-500, -1.24, 0), Vector3(4, 2.3, 996), Color("9da3ab"))
	_box(Vector3(-501.76, .15, 0), Vector3(.48, .54, 996), STEEL)
	for j in 6:
		var z = j * 160 - 400
		var spacing = [-59, -43, 6, 29, 55] if j == 4 else [-54, -26, 2, 29, 55]
		for offset in spacing:
			_plant(Vector3(-500.1, -.09, z + offset), true)
		for offset in [-40, 16]:
			_place_lamp(Vector3(-500, -.09, z + offset), EAST)
		for offset in range(-70, 80, 20):
			_box(Vector3(-501.76, .49, z + offset), Vector3(.34, .16, 13), GOLD, -.83)
	_flush("Seawall")
	_pier(105, 115, 22)
	_wheel(Vector3(-590, 27.9, 105))
	_pier(-196, 71, 9)
	_pier(-255, 58, 8)
	for k in 9:
		_sailboat(Vector3(-524 - (k % 4) * 23, -1.62, -273 + k * 22), _rng.randf_range(.8, 1.5))
	_sailboat(Vector3(-567, -1.62, 198), 1.1)
	_sailboat(Vector3(-591, -1.62, 180), 1.48)
	_sailboat(Vector3(-669, -1.62, 74), 1.85)
	_flush("SunsetPier")
	_pier(407, 165, 92)
	for k in 3:
		_crane(Vector3(-537 - k * 43, .1, 396 + (k % 2) * 26))
	for k in 8:
		for level in _rng.randi_range(1, 4):
			_building(Vector3(-519 - 18 * k, .1 + 3.4 * level, 445), 15.7, 6.4, 3.37, _pick(CARGO), 5)
	_flush("FreightTerminal")


func _pier(z: float, length: float, width: float) -> void:
	var p = Vector3(-502 - length * .5, -.36, z)
	_box(p, Vector3(length, .92, width), Color("86695f"))
	for side in [-1, 1]:
		var edge = p + SOUTH * side * (width * .5 - .25)
		_box(edge + UP * .57, Vector3(length, .22, .45), Color("e6bd91"))
		for k in range(4, int(length), 9):
			var pile = edge + EAST * (length * .5 - k)
			_box(pile - UP * .22, Vector3(.69, 2.88, .69), STEEL)
			_box(pile + UP * 1.28, Vector3(.56, .22, .56), GOLD, -1.03)


func _wheel(mid: Vector3) -> void:
	var face = Vector3(.562, 0, .827).normalized()
	var right = UP.cross(face)
	var pearl = Color("d4ccd5")
	for s in [-1, 1]:
		var hub = mid + face * (2.14 * s)
		for side in [-1, 1]:
			var foot = hub - UP * 27.8 + EAST * (13.5 * side)
			_beam(foot, hub, 1.48, pearl)
			_beam(foot + face * (.8 * s), hub + face * (.8 * s), .24, ICE, -1.05)
		_box(hub, Vector3(4.1, 4.1, 4.1), GOLD, -1.1)
	for k in 36:
		var a = k * TAU / 36.0
		var b = (k + 1) * TAU / 36.0
		var u = right * cos(a) + UP * sin(a)
		var v = right * cos(b) + UP * sin(b)
		var rim = mid + u * 23.6
		var light_color = ICE if k % 3 == 0 else Color("ff9693")
		_beam(rim, mid + v * 23.6, .69, STEEL)
		_beam(mid + u * 21.65, mid + v * 21.65, .49, light_color, -1.15)
		_beam(mid + u * 21.65, mid + v * 23.6, .28, STEEL)
		if k % 2 == 0:
			_beam(mid, rim, .29, INK if k % 4 == 0 else GOLD, 0 if k % 4 == 0 else -.91)
			_box(rim, Vector3(2.5, 2.0, 2.1), INK, 0, true)
			_box(rim - UP * .67, Vector3(2.63, .57, 2.23), light_color, -1.12, true)
			_box(rim + UP * 1.03, Vector3(2.77, .27, 2.34), GOLD, -1.03)


func _sailboat(p: Vector3, size: float) -> void:
	_box(p + UP * .26 * size, Vector3(2.6, 1.21, 8.2) * size, WHITE)
	_box(p + UP * .89 * size, Vector3(2.72, .25, 8.5) * size, STEEL)
	_beam(p, p + UP * size * 13, .14 * size, WHITE)
	var a = p + UP * size * 1.56
	var top = p + UP * size * 12.8
	var end = a + Vector3(-.67, .61, 4.67) * size
	_tri(a, top, end, WHITE)
	_tri(a, end, top, WHITE)
	var jib = a + Vector3(.2, -.32, -3.83) * size
	var tip = top - UP * size * 2.37
	_tri(a, tip, jib, CORAL)
	_tri(a, jib, tip, CORAL)


func _crane(p: Vector3) -> void:
	var red = Color("df6347")
	var top = p + UP * 31
	for s in [-1, 1]:
		var rail = p + EAST * s * 7.0
		for k in [-1, 1]:
			_beam(rail + SOUTH * (11 * k), rail + UP * 29 + SOUTH * (5 * k), 1.53, red)
		_box(rail + UP * 28.7, Vector3(2, 2.3, 23), red, 0, true)
	_box(top, Vector3(18, 2.65, 11.5), red, 0, true)
	_box(top + SOUTH * 6 + UP * 2, Vector3(8, 4, 5), WHITE, 0, true)
	_box(top + SOUTH * 8.6 + UP * 2.46, Vector3(6.7, 1.48, .2), STEEL)
	var apex = top + UP * 18
	_beam(top, apex, 1.64, red)
	_box(apex, Vector3(1, 1, 1), CORAL, -1.4)
	_box(top - SOUTH * 16 + UP * 3, Vector3(4.3, 2.13, 68), red, 0, true)
	for offset in [-49, -26, 17]:
		_beam(apex, top + SOUTH * offset + UP * 4, .27, STEEL)
	for offset in [-1, 1]:
		var end = top - SOUTH * 42 + EAST * offset
		_beam(end + UP * 2, end - UP * 12, .16, INK)
	_box(top - SOUTH * 42 - UP * 12, Vector3(4.1, 1.17, 2.4), GOLD, -.44, true)


func _hills() -> void:
	# The road mesh owns everything north of the grid, including the ridge.
	_plane(Vector3(998, -.1, 500), 1000, 1996, Color("5e816f"))
	_plane(Vector3(-2, -.1, 998), 1000, 1000, Color("637f72"))
	for n in [EAST, SOUTH]:
		var along = UP.cross(n)
		for k in range(-464, 470, 26):
			var point = n * 502 + along * k - UP * .1
			_plant(point, k % 3 == 0)
			if k % 4 == 0:
				_place_lamp(point - n * 1.7 - along * 9, -n)
		for row in 3:
			var normal = n * (536 + 144 * row)
			var lateral = SOUTH if n == EAST else EAST
			var shade = [Color("567469"), Color("526587"), Color("596593")][row]
			var step_size = 64 + 24 * row
			for k in range(-498, 1000, step_size):
				var start = normal + lateral * k
				var end = start + lateral * step_size
				var peak = start + lateral * _rng.randf_range(12, step_size - 9) + n * _rng.randf_range(35, 91)
				peak.y = _rng.randf_range(19, 45) * (1.0 + row * 1.48)
				var ridge = end + n * 48 + UP * (16 + 32 * row)
				var base = start + n * 48 + UP * (16 + 32 * row)
				if n == EAST:
					_tri(start, base, peak, shade)
					_tri(start, peak, end, shade.darkened(.14))
					_tri(end, peak, ridge, shade.lightened(.06))
				else:
					_tri(start, peak, base, shade)
					_tri(start, end, peak, shade.darkened(.14))
					_tri(end, ridge, peak, shade.lightened(.06))
	_flush("Foothills")
