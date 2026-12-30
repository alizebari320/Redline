extends RefCounted
## What a player can change about the look of a car, what it costs, and how it
## reaches the model. Choices live in profile.cars[i].custom as plain JSON values;
## nothing read from there is trusted: clean() repairs or drops it.
##
## Paint, finishes, vinyls, rims, tint and lamps are shader uniforms. Bolt-on parts
## are one extra mesh per car, rebuilt only when a part changes.

const Catalog = preload("res://vehicles/catalog.gd")
const Cars = preload("res://cars.gd")
const Designs = preload("res://vehicles/bodies/designs.gd")
const Wheels = preload("res://vehicles/bodies/wheels.gd")
const Kit = preload("res://vehicles/bodies/kit.gd")
const Paint = preload("res://rendering/paint.gd")
const Tuning = preload("res://vehicles/tuning.gd")

const PLATE_LENGTH := 8
const SECTIONS := ["Paint", "Wheels", "Body", "Details"]

## key: section, label, kind, then what the kind needs.
##   list    [[name, price], ...]; index 0 is the factory state
##   colour  price; an empty string is the factory colour
##   text, number   price
const OPTIONS := {
	"paint": ["Paint", "Paint", "colour", 450],
	"finish": ["Paint", "Finish", "list", [["Factory metallic", 0], ["Gloss", 600], ["Pearl", 1500], ["Satin", 900], ["Matte", 1100], ["Chrome", 3800], ["Carbon", 2900]]],
	"pearl": ["Paint", "Pearl shift", "colour", 300],
	"paint2": ["Paint", "Second colour", "colour", 350],
	"vinyl": ["Paint", "Vinyl", "list", [["None", 0], ["Twin stripes", 500], ["Offset stripe", 500], ["Sash", 600], ["Two-tone", 700], ["Spear", 600],
		["Hex fade", 1200], ["Camouflage", 1100], ["Slashes", 1000], ["Checkered tail", 900], ["Contour lines", 1200], ["Colour fade", 1300]]],
	"vinyl_paint": ["Paint", "Vinyl colour", "colour", 200],
	"number": ["Paint", "Race number", "number", 250],
	"wheel": ["Wheels", "Design", "list", []], # filled from wheels.gd
	"wheel_size": ["Wheels", "Rim size", "list", [["Factory", 0], ["Small", 300], ["Medium", 500], ["Large", 900], ["Extra large", 1400]]],
	"tyre": ["Wheels", "Tyres", "list", [["Factory", 0], ["Street", 300], ["Semi-slick", 600], ["All-terrain", 700], ["Whitewall", 500]]],
	"wheel_paint": ["Wheels", "Rim colour", "colour", 300],
	"caliper_paint": ["Wheels", "Calipers", "colour", 250],
	"wide": ["Body", "Wide body", "list", [["Factory", 0], ["Moulded arches", 2600], ["Riveted arches", 2200]]],
	"front": ["Body", "Front bumper", "list", [["Factory", 0], ["Street lip", 700], ["Track splitter", 1600], ["Rally bar", 1200]]],
	"rear": ["Body", "Rear bumper", "list", [["Factory", 0], ["Street valance", 700], ["Track diffuser", 1500], ["Steel guard", 1100]]],
	"skirts": ["Body", "Side skirts", "list", [["Factory", 0], ["Blades", 600], ["Winglets", 1100], ["Rock sliders", 900]]],
	"bonnet": ["Body", "Bonnet", "list", [["Factory", 0], ["Twin vents", 700], ["Ram scoop", 950], ["Raised cowl", 900], ["Louvres", 1000]]],
	"roof": ["Body", "Roof", "list", [["Factory", 0], ["Carbon panel", 1400], ["Roof scoop", 800], ["Rack and box", 650], ["Light bar", 750]]],
	"spoiler": ["Body", "Spoiler", "list", [["Factory", 0], ["Ducktail", 700], ["Street wing", 1100], ["Race wing", 1900], ["Swan neck", 2600]]],
	"exhaust": ["Body", "Exhaust", "list", [["Factory", 0], ["Twin round", 600], ["Quad", 900], ["Centre exit", 950], ["Titanium", 1500]]],
	"tint": ["Details", "Window tint", "list", [["Factory", 0], ["Light smoke", 200], ["Dark smoke", 350], ["Limousine", 500], ["Blue mirror", 700], ["Gold mirror", 700]]],
	"glow": ["Details", "Underglow", "colour", 800],
	"lamp": ["Details", "Headlights", "list", [["Factory", 0], ["Warm halogen", 150], ["Pure white", 250], ["Ice blue", 350], ["Endurance yellow", 350], ["Violet", 450]]],
	"trim": ["Details", "Interior", "list", [["Factory", 0], ["Charcoal", 400], ["Tan leather", 900], ["Oxblood", 900], ["Ivory", 1100], ["Midnight blue", 900], ["Racing green", 900], ["Signal orange", 700]]],
	"plate": ["Details", "Number plate", "text", 150],
}
const FINISHES := [Paint.METALLIC, Paint.GLOSS, Paint.PEARL, Paint.SATIN, Paint.MATTE, Paint.CHROME, Paint.CARBON]
const FILMS := [Color(1, 1, 1, 0), Color(0.75, 0.78, 0.84, 0.35), Color(0.45, 0.48, 0.54, 0.65), Color(0.16, 0.17, 0.20, 0.94), Color(0.55, 0.95, 1.7, 0.70), Color(1.75, 1.25, 0.55, 0.70)]
const LAMP_COLOURS := [Color(1, 1, 1, 0), Color(1.0, 0.80, 0.50, 1), Color(1, 1, 1, 1), Color(0.55, 0.82, 1.0, 1), Color(1.0, 0.86, 0.22, 1), Color(0.74, 0.52, 1.0, 1)]
const TRIM_COLOURS := [Color(0, 0, 0, 0), Color(0.12, 0.13, 0.15, 1), Color(0.62, 0.38, 0.19, 1), Color(0.42, 0.06, 0.09, 1), Color(0.85, 0.81, 0.72, 1), Color(0.08, 0.14, 0.36, 1), Color(0.05, 0.25, 0.15, 1), Color(0.92, 0.32, 0.06, 1)]
const KIT_KEYS := ["front", "rear", "skirts", "bonnet", "roof", "spoiler", "wide", "exhaust", "plate", "number"]

static var _kits := {} # recent kit meshes
static var _rims := {}
static var _glow: Shader


static func list_of(key: String) -> Array:
	if key != "wheel": return OPTIONS[key][3]
	var out := [["Factory", 0]]
	for i in Wheels.DESIGNS.size(): out.append([Wheels.DESIGNS[i].name, 500 + 150 * i])
	return out


## Parts that make no sense on a car are not offered: no exhaust on electric
## cars, no roof parts on open ones.
static func offered(id: int, key: String) -> bool:
	if not OPTIONS.has(key) or id < 0 or id >= Catalog.size(): return false
	if Catalog.Extra.MODELS.has(Catalog.DATA[id].model):
		return key not in KIT_KEYS and key != "tint" and key not in Catalog.DATA[id].get("omit", [])
	if key == "exhaust": return not Catalog.spec(id).electric
	if key in ["roof", "tint"]: return not _open(id)
	return true

static func _open(id: int) -> bool:
	var model: int = Catalog.DATA[id].model
	return model >= Designs.FIRST and not Designs.DATA[model - Designs.FIRST].has("roof")

static func keys_in(section: String, id: int) -> Array[String]:
	var out: Array[String] = []
	for key: String in OPTIONS:
		if OPTIONS[key][0] == section and offered(id, key): out.append(key)
	return out


static func plate_text(raw: Variant) -> String:
	var out := ""
	if not raw is String: return out
	for ch: String in raw.left(64).to_upper():
		if out.length() >= PLATE_LENGTH: break
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or (ch in ["-", " "] and not out.is_empty()): out += ch
	return out.strip_edges()


static func colour(raw: Variant) -> String:
	if not raw is String or raw.length() > 9 or not raw.is_valid_html_color(): return ""
	return Color(raw).to_html(false)


## Every option with a valid value, whatever the save file contained.
static func clean(id: int, raw: Variant) -> Dictionary:
	var source: Dictionary = raw if raw is Dictionary else {}
	var out := {}
	for key: String in OPTIONS:
		var value: Variant = source.get(key)
		if value != null and not offered(id, key): value = null
		match OPTIONS[key][2]:
			"list":
				var size := list_of(key).size()
				out[key] = int(value) if (value is int or value is float) and is_finite(value) and value >= 0 and value < size else 0
			"colour": out[key] = colour(value)
			"text": out[key] = plate_text(value)
			"number": out[key] = int(value) if (value is int or value is float) and is_finite(value) and value >= 0 and value <= 99 else -1
	return out


static func price_of(key: String, value: Variant) -> int:
	if key == "wheel" or OPTIONS[key][2] == "list": return list_of(key)[value][1]
	if value is String and value.is_empty() or value is int and value < 0: return 0
	return OPTIONS[key][3]


## Parts stay with the car: fitting one again costs nothing. Paint is a job, not a part.
static func has_part(car: Dictionary, key: String, value: Variant) -> bool:
	if price_of(key, value) == 0: return true
	return OPTIONS[key][2] == "list" and "%s%d" % [key, value] in _shelf(car)

static func _shelf(car: Dictionary) -> Array:
	var shelf: Variant = car.get("custom", {}).get("shelf")
	return shelf.filter(func(entry): return entry is String and entry.length() < 20).slice(0, 160) if shelf is Array else []


## What a draft would change: [{key, label, text, price}].
static func changes(id: int, car: Dictionary, draft: Dictionary) -> Array:
	var now := clean(id, car.custom)
	var next := clean(id, draft)
	var out := []
	for key: String in OPTIONS:
		if now[key] == next[key]: continue
		out.append({"key": key, "label": OPTIONS[key][1], "text": text(key, next[key]), "price": 0 if has_part(car, key, next[key]) else price_of(key, next[key])})
	return out

static func total(list: Array) -> int:
	return list.reduce(func(sum, item): return sum + item.price, 0)


## Pay for a draft and fit it. Returns "" or the reason it was refused.
static func buy(profile, id: int, draft: Dictionary) -> String:
	if id < 0 or id >= profile.cars.size() or not profile.cars[id].owned: return "Buy this car first"
	var car: Dictionary = profile.cars[id]
	var list := changes(id, car, draft)
	if list.is_empty(): return "Nothing to change"
	var cost := total(list)
	if profile.credits < cost: return "%s short" % profile.money(cost - profile.credits)
	var next := clean(id, draft)
	var shelf := _shelf(car)
	for item: Dictionary in list:
		var key: String = item.key
		var entry := "%s%s" % [key, next[key]]
		if item.price > 0 and OPTIONS[key][2] == "list" and entry not in shelf: shelf.append(entry)
		if next[key] is String and next[key].is_empty() or next[key] is int and (next[key] < 0 or next[key] == 0 and OPTIONS[key][2] == "list"):
			car.custom.erase(key)
		else: car.custom[key] = next[key]
	if not shelf.is_empty(): car.custom.shelf = shelf
	profile.credits -= cost
	profile.save()
	return ""


## Money spent on parts that stay with the car, for resale.
static func invested(car: Dictionary) -> int:
	var sum := 0
	for entry: String in _shelf(car):
		for key: String in OPTIONS:
			var index := entry.trim_prefix(key)
			if OPTIONS[key][2] == "list" and entry.begins_with(key) and index.is_valid_int() and int(index) > 0 and int(index) < list_of(key).size():
				sum += price_of(key, int(index))
				break
	return sum


static func text(key: String, value: Variant) -> String:
	match OPTIONS[key][2]:
		"list": return list_of(key)[value][0]
		"colour": return "#" + value.to_upper() if not value.is_empty() else ("Off" if key == "glow" else "Factory")
		"number": return str(value) if value >= 0 else "None"
	return value if not value.is_empty() else "Factory"


# --- The model

## Factory choices of a car, as indices into wheels.gd.
static func _factory(id: int, car: Dictionary) -> Array:
	var model: int = Catalog.DATA[id].model
	var wheel := posmod(int(Tuning.number(car.get("wheel"), 0, 63, 0)), 4)
	if model < Designs.FIRST or Catalog.Extra.MODELS.has(model): return [wheel, 1, 0]
	var design: Dictionary = Designs.DATA[model - Designs.FIRST]
	return [wheel if wheel > 0 else design.get("wheel", 0), design.get("size_step", 1), design.get("tyre", 0)]


## The complete car as its owner built it. car is an entry of profile.cars.
static func build(id: int, car: Dictionary, paint: Color, level := 1) -> Node3D:
	id = clampi(id, 0, Catalog.size() - 1)
	var look := clean(id, car.get("custom"))
	var model: int = Catalog.DATA[id].model
	var body: Node3D = Cars.build(model, paint, int(car.get("wheel", 0)), car.get("wing", false) == true and look.spoiler == 0, true, look.spoiler > 0, level)
	restyle(body, id, car, look, paint)
	return body


## Bring an existing model in line with new choices. Cheap enough for every keypress.
static func restyle(body: Node3D, id: int, car: Dictionary, look: Dictionary, paint: Color) -> void:
	var model: int = Catalog.DATA[id].model
	var tuning := Tuning.clean(car.get("tuning"))
	var finish: ShaderMaterial = body.finish
	var size := dimensions(id)
	Paint.apply(finish, Color(look.paint) if not look.paint.is_empty() else paint, FINISHES[look.finish], Color(look.pearl) if not look.pearl.is_empty() else Color("7a5cff"))
	finish.set_shader_parameter("shape", Vector4(size.x, size.y, size.z, size.w))
	finish.set_shader_parameter("vinyl", look.vinyl)
	finish.set_shader_parameter("vinyl_tint", Color(look.vinyl_paint) if not look.vinyl_paint.is_empty() else Color("14171f"))
	finish.set_shader_parameter("zone_tint", [Color(0, 0, 0, 0), _tint(look.paint2), TRIM_COLOURS[look.trim], _tint(look.wheel_paint), _tint(look.caliper_paint), LAMP_COLOURS[look.lamp]])
	if body.shell.mesh.get_surface_count() > 1:
		var glass: ShaderMaterial = Cars._glazing()
		if look.tint > 0:
			glass = glass.duplicate()
			glass.set_shader_parameter("film", FILMS[look.tint])
		body.shell.set_surface_override_material(1, glass)
	_fit_wheels(body, id, car, look, tuning)
	if not Catalog.Extra.MODELS.has(model): _fit_kit(body, model, look)
	_fit_glow(body, look, size)
	body.ride = tuning.ride
	body.shell.position.y = tuning.ride


static func _tint(html: String) -> Color:
	return Color(0, 0, 0, 0) if html.is_empty() else Color(html)


## Half width, half length, waist and roof height in metres.
static func dimensions(id: int) -> Vector4:
	var model: int = Catalog.DATA[id].model
	if Catalog.Extra.MODELS.has(model):
		var spec := Catalog.spec(id)
		return Vector4(spec.half_width, spec.half_length, 0.79, 1.30)
	if model < Designs.FIRST:
		var d: Array = Cars.Body.MODELS[model]
		return Vector4(d[1], d[0], d[6], d[8])
	var design: Dictionary = Designs.DATA[model - Designs.FIRST]
	return Vector4(design.size[1], design.size[0], Kit.along(design.side, 0.0), Kit.along(design.roof, 0.2) if design.has("roof") else 1.1)


static func _fit_wheels(body: Node3D, id: int, car: Dictionary, look: Dictionary, tuning: Dictionary) -> void:
	if body.wheels.is_empty(): return
	var stock := _factory(id, car)
	var style := [look.wheel - 1 if look.wheel > 0 else stock[0], look.wheel_size - 1 if look.wheel_size > 0 else stock[1], look.tyre - 1 if look.tyre > 0 else stock[2]]
	var imported := Catalog.Extra.MODELS.has(Catalog.DATA[id].model)
	var changed: bool = look.wheel > 0 or look.wheel_size > 0 or look.tyre > 0 or (not imported and not look.wheel_paint.is_empty())
	var mesh: Mesh = null
	if changed or (not imported and Catalog.DATA[id].model >= Designs.FIRST): mesh = rim(style[0], style[1], style[2])
	elif body.has_meta("stock_wheel"): mesh = body.get_meta("stock_wheel")
	if not body.has_meta("stock_wheel"): body.set_meta("stock_wheel", body.wheels[0].mesh)
	var push: float = 0.030 if look.wide > 0 else 0.0
	var lean := deg_to_rad(tuning.camber - Tuning.SLIDERS.camber[4])
	for i in body.wheels.size():
		var wheel: Node3D = body.wheels[i]
		if imported:
			if not wheel.has_meta("original"): wheel.set_meta("original", wheel.mesh)
			wheel.mesh = mesh if changed else wheel.get_meta("original")
		elif mesh: wheel.mesh = mesh
		var side := -1.0 if i % 2 == 0 else 1.0
		var hub: Node3D = wheel.get_parent()
		if hub == body:
			if is_zero_approx(lean) and is_zero_approx(push): continue
			# A hub carries camber and track, so steering and spin stay simple.
			hub = Node3D.new()
			hub.name = "Hub%d" % i
			body.add_child(hub)
			# It pivots where the tyre meets the road.
			hub.set_meta("home", wheel.position * Vector3(1, 0, 1))
			wheel.reparent(hub, false)
			wheel.position = Vector3(0, wheel.position.y, 0)
		hub.position = hub.get_meta("home") + Vector3(side * push, 0, 0)
		hub.rotation.z = side * -lean


static func rim(index: int, size: int, tyre: int) -> ArrayMesh:
	var key := Vector3i(index, size, tyre)
	if not _rims.has(key):
		if _rims.size() > 40: _rims.clear()
		_rims[key] = Wheels.new().wheel(index, size, tyre)
	return _rims[key]


static func _fit_kit(body: Node3D, model: int, look: Dictionary) -> void:
	var parts := {}
	for name: String in KIT_KEYS: parts[name] = look[name]
	var key := "%d %s" % [model, JSON.stringify(parts)]
	var holder: MeshInstance3D = body.shell.get_node_or_null("Kit")
	if holder and holder.get_meta("key") == key: return
	if not _kits.has(key):
		if _kits.size() >= 32: _kits.erase(_kits.keys()[0])
		_kits[key] = Kit.new(model).construct(parts)
	if not holder:
		if _kits[key] == null: return
		holder = Cars._part(body.shell, "Kit", _kits[key], body.finish)
	holder.mesh = _kits[key]
	holder.set_meta("key", key)


static func _fit_glow(body: Node3D, look: Dictionary, size: Vector4) -> void:
	var glow: MeshInstance3D = body.get_node_or_null("Underglow")
	if look.glow.is_empty():
		if glow: glow.visible = false
		return
	if not glow:
		if _glow == null:
			_glow = Shader.new()
			_glow.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
void fragment() {
    vec2 d = abs(UV - 0.5) * 2.0;
    float edge = length(max(d - vec2(0.46, 0.62), vec2(0.0)) * vec2(1.85, 2.63));
    ALBEDO = tint.rgb * 1.35 * pow(clamp(1.0 - edge, 0.0, 1.0), 1.8);
}
"""
		var plane := PlaneMesh.new()
		var material := ShaderMaterial.new()
		material.shader = _glow
		glow = Cars._part(body, "Underglow", plane, material)
		glow.position.y = 0.024
		glow.scale = Vector3(size.x * 1.75, 1.0, size.y * 1.30)
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visible = true
	glow.material_override.set_shader_parameter("tint", Color(look.glow))


## Colour of the light the headlamps throw on the road.
static func lamp_light(id: int, car: Dictionary) -> Color:
	var index: int = clean(id, car.get("custom")).lamp
	return LAMP_COLOURS[index] if index > 0 else Color("ffefda")


## Dashboard for the driver's view, in the interior colour of the car.
static func cockpit(id: int, car: Dictionary) -> Node3D:
	id = clampi(id, 0, Catalog.size() - 1)
	var root: Node3D = Cars.cockpit(Catalog.DATA[id].model)
	var look := clean(id, car.get("custom"))
	for part in root.find_children("*", "MeshInstance3D", true, false):
		if look.trim > 0 and part.material_override is ShaderMaterial:
			part.material_override.set_shader_parameter("zone_tint", [TRIM_COLOURS[look.trim], Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0)])
	return root
