extends "res://vehicles/bodies/coach.gd"
## Lamps, grilles, trim and accessories of each model in designs.gd.

const MARKER := Color(1.0, 0.62, 0.42) # roof lamps: paler than AMBER, which lights.gd uses as indicators
const Designs = preload("res://vehicles/bodies/designs.gd")

## Where each model carries its number plates: [y, x, width, end, lift]. Filled
## while a body is built, so custom plates always land on the real ones.
static var plates := {}

var id: String


func _init(data: Dictionary, high: bool, grade := 1) -> void:
	super(data, high, grade)
	id = design.id


func construct(wing: bool, no_wing: bool = false) -> ArrayMesh:
	bare = no_wing
	if detail: glazing = Panels.new()
	for s in [-1.0, 1.0]:
		hull(s)
		cabin(s)
		if detail: calipers(s)
		else: far_wheels(s)
		if has_method("_" + id): call("_" + id, s)
	if has_method("_whole_" + id): call("_whole_" + id, wing)
	var result := mesh()
	if detail: glazing.add_surface(result)
	return result


func plate(text: String, y: float, x: float = 0.0, wide: float = 0.5, end: float = 1.0, lift: float = 0.0) -> void:
	super(text, y, x, wide, end, lift)
	if not plates.has(id): plates[id] = []
	if plates[id].size() < 2 and not plates[id].any(func(p): return p[3] == end): plates[id].append([y, x, wide, end, lift])


func _on_roof(x: float, z: float) -> float:
	return cabin_height(z) - design.get("dome", 0.028) * pow(absf(x) / roof_half(z), 2.0)


# Minnow Pico: a friendly city car. Round lamps, black sills, upright tail.
func _minnow_pico(s: float) -> void:
	slab(-1, s, [0, 0.475, 0.40, 0.475, 0.34, 0.345, 0, 0.345], 0.008, LINER)
	disc(-1, s, 0.56, 0.592, 0.108, 0.012, LINER, MATTE, 0.0, 0.022)
	zone = LAMPS
	disc(-1, s, 0.56, 0.592, 0.082, 0.020, ICE, HEAD)
	zone = 0.0
	slab(1, s, [0.60, 0.90, 0.745, 0.90, 0.745, 0.62, 0.62, 0.62], 0.008, LINER)
	taillamp(s, [0.615, 0.885, 0.73, 0.885, 0.73, 0.76, 0.622, 0.76], 0.016)
	for axle in [front, rear]: arch_lip(s, axle, 0.055, 0.022, CARBON, MATTE)
	flank(s, [front + 0.38, 0.27, rear - 0.38, 0.27, rear - 0.38, 0.17, front + 0.38, 0.17], 0.012, CARBON)
	if not detail: return
	slats(-1, s, 0.37, 0.445, 0.375, 3, 0.012, 0.014, GRAPHITE, METAL, 0.03)
	bar(-1, s, 0.46, 0.62, 0.40, 0.41, 0.05, 0.010, LINER)
	disc(-1, s, 0.54, 0.38, 0.028, 0.016, WHITE, HEAD)
	bar(-1, s, 0.0, 0.62, 0.29, 0.30, 0.055, 0.016, CARBON)
	slab(1, s, [0.628, 0.745, 0.73, 0.745, 0.73, 0.70, 0.632, 0.70], 0.016, AMBER, LED)
	slab(1, s, [0.634, 0.685, 0.73, 0.685, 0.73, 0.64, 0.638, 0.64], 0.016, WHITE, METAL)
	bar(1, s, 0.0, 0.66, 0.33, 0.33, 0.10, 0.012, CARBON)
	bar(1, s, 0.44, 0.60, 0.43, 0.43, 0.03, 0.012, Color("ad1322"), TAIL)
	door(s, -0.66, 0.40, 0.29)
	handle(s, 0.24, 0.80, WHITE, COAT)
	mirror(s, -0.60)
	seam(s, [0.55, -1.62, 0.63, -1.02])
	groove(s, [1.30, 0.86, 1.44, 0.86, 1.44, 0.74, 1.30, 0.74, 1.30, 0.86] if s > 0 else [0.5, 0.88, 0.5, 0.881], 0.006)

func _whole_minnow_pico(wing: bool) -> void:
	if not detail:
		return
	badge(0.655)
	plate(design.plate, 0.52)
	plate(design.plate, 0.315, 0.0, 0.40, -1.0)
	script("PICO", 0.70, 0.30)
	bar(1, 1, 0.0, 0.07, 0.645, 0.645, 0.03, 0.03, ALLOY, METAL)
	pipe(1.0, 0.42, 0.24, 0.032)
	box(Vector3(0, 1.545, 1.05), Vector3(0.012, 0.05, 0.05), INK)
	strip(Vector3(0, 1.55, 1.05), Vector3(0, 1.72, 1.32), 0.008, X, INK)
	if wing: aerofoil(Vector3(0, 1.45, 1.47), 0.60, 0.28, CARBON, MATTE, 0.0, 0.05, 0.05)
	else: aerofoil(Vector3(0, 1.418, 1.44), 0.56, 0.20, WHITE, COAT, 0.0, 0.0, 0.10)
	interior({"dash": -0.60, "back": 1.35, "seats": [-0.02, 0.72], "tint": Color("5b6675"), "piping": Color("22cfbd")})


# Aldine Vela: a small sixties grand tourer in chrome and curves.
func _aldine_vela(s: float) -> void:
	slab(-1, s, [0, 0.505, 0.22, 0.495, 0.25, 0.42, 0, 0.375], 0.006, LINER, MATTE, 5)
	disc(-1, s, 0.455, 0.565, 0.092, 0.004, LINER, MATTE, 0.0, 0.026)
	zone = LAMPS
	disc(-1, s, 0.455, 0.565, 0.076, 0.016, ICE, HEAD)
	zone = 0.0
	beam(-1, s, 0.10, 0.56, 0.345, 0.055, 0.055, ALLOY, METAL, 0.03)
	beam(1, s, 0.10, 0.56, 0.42, 0.055, 0.055, ALLOY, METAL, 0.02)
	for x in [0.31, 0.455]: disc(1, s, x, 0.56, 0.052, 0.010, LENS, TAIL, 0.0, 0.014)
	if not detail: return
	for y in [0.475, 0.445, 0.415]: bar(-1, s, 0.0, 0.235, y, y, 0.007, 0.012, ALLOY, METAL)
	slab(-1, s, [0, 0.515, 0.225, 0.505, 0.22, 0.495, 0, 0.505], 0.018, ALLOY, METAL)
	slab(-1, s, [0, 0.378, 0.255, 0.42, 0.25, 0.41, 0, 0.365], 0.018, ALLOY, METAL)
	slab(-1, s, [0.225, 0.505, 0.255, 0.42, 0.247, 0.415, 0.215, 0.497], 0.018, ALLOY, METAL)
	disc(-1, s, 0.455, 0.44, 0.030, 0.012, AMBER, LED, 0.0, 0.010)
	box(face(-1, s * 0.16, 0.36, 0.055), Vector3(0.035, 0.13, 0.05), ALLOY, METAL)
	box(face(1, s * 0.17, 0.43, 0.055), Vector3(0.035, 0.13, 0.05), ALLOY, METAL)
	disc(1, s, 0.31, 0.56, 0.026, 0.014, Color("ff9784"), TAIL)
	disc(1, s, 0.455, 0.56, 0.026, 0.014, AMBER, LED)
	for axle in [front, rear]: arch_lip(s, axle, 0.022, 0.008, WHITE, COAT)
	# A long chrome spear, sill and vents behind the front wheel.
	flank(s, [-1.95, 0.60, 1.90, 0.60, 1.90, 0.588, -1.95, 0.588], 0.010, ALLOY, METAL, 14)
	flank(s, [front + 0.40, 0.235, rear - 0.40, 0.235, rear - 0.40, 0.205, front + 0.40, 0.205], 0.010, ALLOY, METAL)
	for i in 3: flank(s, [-0.80 + i * 0.06, 0.72, -0.765 + i * 0.06, 0.72, -0.785 + i * 0.06, 0.64, -0.82 + i * 0.06, 0.64], 0.008, LINER)
	door(s, -0.46, 0.56, 0.28)
	handle(s, 0.42, 0.72, ALLOY, METAL)
	mirror(s, -0.42, ALLOY, METAL, 0.75)
	seam(s, [0.0, -1.80, 0.40, -1.72, 0.50, -0.72])
	seam(s, [0.0, 1.88, 0.36, 1.80, 0.40, 1.66])
	pipe(s, 0.25, 0.27, 0.030, 1.0, 0.07)

func _whole_aldine_vela(wing: bool) -> void:
	if not detail:
		return
	# Power bulge down the bonnet.
	scoop(-1.55, -0.74, 0.17, 0.028, func(x, z): return surface(x, z), WHITE, COAT)
	badge(0.545)
	plate(design.plate, 0.52, 0.0, 0.40)
	script("VELA", 0.625, 0.20, 0.034)
	var cap := top(0.44, 1.30, 0.012)
	ring(cap, X, Z, 0.0, 0.045, Y, ALLOY, METAL, 14)
	if wing: aerofoil(Vector3(0, 0.80, 1.92), 0.52, 0.17, WHITE, COAT, 0.0, 0.0, -0.25)
	interior({"dash": -0.22, "back": 0.92, "floor": 0.36, "seats": [0.30], "x": [-0.32, 0.32], "tint": Color("8a5a32"), "piping": Color("e8cf9f")})


# Brannock Maul: slab sides, hidden brows and four lamps in a dark cave.
func _brannock_maul(s: float) -> void:
	slab(-1, s, [0, 0.765, 0.86, 0.765, 0.84, 0.575, 0, 0.555], 0.006, LINER, MATTE, 5)
	zone = LAMPS
	for x in [0.555, 0.735]: disc(-1, s, x, 0.668, 0.068, 0.016, ICE, HEAD)
	zone = 0.0
	beam(-1, s, 0.0, 0.88, 0.475, 0.10, 0.07, ALLOY, METAL)
	beam(1, s, 0.0, 0.86, 0.505, 0.10, 0.07, ALLOY, METAL)
	slab(1, s, [0, 0.83, 0.85, 0.83, 0.85, 0.625, 0, 0.625], 0.006, LINER)
	for i in 4:
		var x := 0.30 + i * 0.135
		taillamp(s, [x + 0.02, 0.81, x + 0.115, 0.81, x + 0.095, 0.645, x, 0.645])
	if not detail: return
	for x in [0.555, 0.735]: disc(-1, s, x, 0.668, 0.074, 0.012, GRAPHITE, METAL, 0.066, 0.02, STEEL)
	slats(-1, s, 0.46, 0.74, 0.60, 5, 0.010, 0.014, GRAPHITE, METAL)
	bar(-1, s, 0.0, 0.87, 0.785, 0.785, 0.016, 0.012, ALLOY, METAL)
	slab(-1, s, [0.62, 0.40, 0.80, 0.40, 0.78, 0.35, 0.64, 0.35], 0.010, AMBER, LED)
	slab(-1, s, [0, 0.41, 0.52, 0.41, 0.46, 0.30, 0, 0.30], 0.008, LINER)
	for i in 4:
		var x := 0.30 + i * 0.135
		slab(1, s, [x + 0.034, 0.79, x + 0.10, 0.79, x + 0.096, 0.755, x + 0.030, 0.755], 0.020, Color("ff6972"), TAIL)
	for axle in [front, rear]: arch_lip(s, axle, 0.035, 0.012, WHITE, COAT)
	flank(s, [front + 0.43, 0.27, rear - 0.43, 0.27, rear - 0.43, 0.235, front + 0.43, 0.235], 0.012, ALLOY, METAL)
	# Broken stripe that kicks up over the hips.
	zone = SECOND
	flank(s, [-0.86, 0.70, 0.86, 0.70, 0.80, 0.66, -0.86, 0.66], 0.007, INK, MATTE, 6)
	flank(s, [0.90, 0.70, 1.05, 0.92, 0.98, 0.92, 0.84, 0.70], 0.007, INK)
	zone = 0.0
	door(s, -0.52, 0.62, 0.29)
	handle(s, 0.46, 0.80, ALLOY, METAL)
	mirror(s, -0.44, WHITE, COAT, 0.9)
	seam(s, [0.80, -2.30, 0.80, -0.84])
	seam(s, [0.74, 1.50, 0.74, 2.30])
	pipe(s, 0.58, 0.345, 0.048, 1.5, 0.08)
	for i in 3: flank(s, [0.70 + i * 0.075, 0.90, 0.745 + i * 0.075, 0.90, 0.72 + i * 0.075, 0.80, 0.675 + i * 0.075, 0.80], 0.007, LINER)

func _whole_brannock_maul(wing: bool) -> void:
	if not detail: return
	for s in [-1.0, 1.0]:
		var p := top(0.30, -1.62)
		# Twin bonnet nostrils
		var a := Vector3(s * 0.20, p.y + 0.055, -1.80)
		var b := Vector3(s * 0.44, p.y + 0.050, -1.79)
		var c := Vector3(s * 0.46, top(0.46, -1.25).y, -1.22)
		var d := Vector3(s * 0.18, top(0.18, -1.25).y, -1.22)
		quad(a, b, c, d, Y, WHITE, COAT)
		quad(a, b, b - Y * 0.06, a - Y * 0.06, -Z, LINER)
		quad(b, c, Vector3(b.x, c.y - 0.01, c.z), b - Y * 0.06, X * s, WHITE, COAT)
		quad(a, d, Vector3(a.x, d.y - 0.01, d.z), a - Y * 0.06, -X * s, WHITE, COAT)
	badge(0.67)
	plate(design.plate, 0.38, 0.0, 0.46)
	script("BRANNOCK", 0.70, 0.50, 0.05)
	aerofoil(Vector3(0, 1.02 if not wing else 1.12, 2.22), 0.84, 0.24, CARBON if wing else WHITE, MATTE if wing else COAT, 0.09 if not wing else 0.19, 0.0 if not wing else 0.14, 0.08)
	interior({"dash": -0.34, "back": 1.0, "seats": [0.28, 0.80], "tint": Color("23262d"), "piping": Color("c9ced6")})


# Nordvik Skar: a boxy saloon dressed for gravel stages.
func _nordvik_skar(s: float) -> void:
	slab(-1, s, [0, 0.715, 0.86, 0.715, 0.84, 0.585, 0, 0.585], 0.006, LINER)
	zone = LAMPS
	slab(-1, s, [0.47, 0.70, 0.80, 0.70, 0.79, 0.60, 0.48, 0.60], 0.016, ICE, HEAD)
	zone = 0.0
	slab(1, s, [0.42, 0.86, 0.85, 0.86, 0.85, 0.66, 0.42, 0.66], 0.006, LINER)
	taillamp(s, [0.44, 0.85, 0.84, 0.85, 0.84, 0.77, 0.44, 0.77])
	for axle in [front, rear]: arch_lip(s, axle, 0.085, 0.050, WHITE, COAT)
	# Lamp pod
	for x in [0.20, 0.47]:
		disc(-1, s, x, 0.70, 0.098, 0.12, CARBON, MATTE, 0.0, 0.016, GRAPHITE)
		zone = LAMPS
		disc(-1, s, x, 0.70, 0.084, 0.126, Color("fff3c4"), HEAD)
		zone = 0.0
	for z in [front + 0.42, rear + 0.42]:
		box(Vector3(s * (width - 0.10), 0.21, z), Vector3(0.24, 0.30, 0.018), Color("c62020"))
	if not detail: return
	slats(-1, s, 0.44, 0.69, 0.61, 4, 0.010, 0.012, STEEL, METAL)
	bar(-1, s, 0.81, 0.86, 0.70, 0.69, 0.10, 0.014, AMBER, LED)
	beam(-1, s, 0.0, 0.86, 0.53, 0.05, 0.022, CARBON)
	slab(-1, s, [0, 0.47, 0.50, 0.47, 0.44, 0.33, 0, 0.33], 0.008, LINER)
	slats(-1, s, 0.45, 0.43, 0.37, 2, 0.010, 0.014, GRAPHITE, METAL, 0.03)
	disc(-1, s, 0.68, 0.41, 0.055, 0.010, Color("fff3c4"), HEAD, 0.0, 0.012, GRAPHITE)
	for x in [0.20, 0.47]: strip(face(-1, x, 0.60, 0.05) * Vector3(s, 1, 1), face(-1, x, 0.52, 0.03) * Vector3(s, 1, 1), 0.02, -Z, STEEL, METAL)
	taillamp(s, [0.44, 0.755, 0.64, 0.755, 0.64, 0.675, 0.44, 0.675], 0.014, AMBER)
	slab(1, s, [0.65, 0.755, 0.84, 0.755, 0.84, 0.675, 0.65, 0.675], 0.014, Color("a01424"), TAIL)
	beam(1, s, 0.0, 0.86, 0.56, 0.05, 0.022, CARBON)
	for i in 2: door(s, -0.62 + i * 0.76, 0.10 + i * 0.70, 0.29, 0.0)
	handle(s, -0.02, 0.80, INK)
	handle(s, 0.60, 0.80, INK)
	mirror(s, -0.56)
	flank(s, [front + 0.44, 0.30, rear - 0.44, 0.30, rear - 0.44, 0.215, front + 0.44, 0.215], 0.016, CARBON)
	zone = SECOND
	flank(s, [front + 0.47, 0.60, rear - 0.47, 0.70, rear - 0.47, 0.46, front + 0.47, 0.54], 0.007, Color("f3c623"), COAT, 5)
	flank(s, [front + 0.47, 0.52, rear - 0.47, 0.44, rear - 0.47, 0.38, front + 0.47, 0.50], 0.007, INK, MATTE, 5)
	zone = 0.0
	seam(s, [0.72, -2.02, 0.74, -0.94])
	for i in 4: lid(s, [0.24, -1.62 + i * 0.09, 0.50, -1.60 + i * 0.09, 0.50, -1.56 + i * 0.09, 0.24, -1.58 + i * 0.09], 0.008, LINER)

func _whole_nordvik_skar(wing: bool) -> void:
	scoop(-0.12, 0.30, 0.20, 0.085, _on_roof)
	aerofoil(Vector3(0, 1.30 if wing else 1.20, 1.93), 0.86, 0.30, CARBON if wing else WHITE, MATTE if wing else COAT, 0.36 if wing else 0.27, 0.22, 0.14)
	if not detail: return
	scoop(-1.22, -0.98, 0.28, 0.045, func(x, z): return surface(x, z))
	badge(0.775)
	plate(design.plate, 0.43, 0.0, 0.46)
	script("NORDVIK", 0.80, 0.46, 0.05)
	pipe(1.0, 0.58, 0.36, 0.052, 1.0, 0.08)
	quad(Vector3(-0.5, 0.29, -2.06), Vector3(0.5, 0.29, -2.06), Vector3(0.5, 0.20, -1.6), Vector3(-0.5, 0.20, -1.6), Vector3(0, -1, -0.3), STEEL, METAL)
	strip(Vector3(0.2, 1.42, 0.7), Vector3(0.2, 1.80, 1.0), 0.010, Z, INK)
	interior({"dash": -0.46, "back": 1.1, "seats": [0.12], "tint": Color("2b2f38"), "piping": Color("ff4335")})
	# Cage tubes behind the seats
	for s in [-1.0, 1.0]:
		strip(Vector3(s * 0.52, 0.80, 0.42), Vector3(s * 0.48, 1.34, 0.42), 0.04, -Z, Color("e8ecef"))
		strip(Vector3(s * 0.48, 1.30, 0.42), Vector3(-s * 0.48, 0.90, 0.46), 0.035, -Z, Color("e8ecef"))


# Terrax Bastion: ladder-frame honesty. Everything bolts on.
func _terrax_bastion(s: float) -> void:
	slab(-1, s, [0, 1.055, 0.86, 1.055, 0.86, 0.78, 0, 0.78], 0.006, INK)
	zone = LAMPS
	slab(-1, s, [0.60, 1.03, 0.80, 1.03, 0.80, 0.935, 0.60, 0.935], 0.026, ICE, HEAD, 1)
	slab(-1, s, [0.60, 0.90, 0.80, 0.90, 0.80, 0.805, 0.60, 0.805], 0.026, ICE, HEAD, 1)
	zone = 0.0
	beam(-1, s, 0.0, 0.93, 0.645, 0.17, 0.14, CARBON)
	beam(1, s, 0.0, 0.93, 0.645, 0.15, 0.10, CARBON)
	taillamp(s, [0.78, 1.04, 0.90, 1.04, 0.90, 0.80, 0.78, 0.80], 0.02)
	for axle in [front, rear]: arch_lip(s, axle, 0.085, 0.055, CARBON, MATTE)
	flank(s, [front + 0.50, 0.50, rear - 0.50, 0.50, rear - 0.50, 0.435, front + 0.50, 0.435], 0.012, CARBON)
	# Steps
	box(Vector3(s * (width + 0.05), 0.40, 0.0), Vector3(0.15, 0.045, 1.50), CARBON)
	if not detail: return
	for y in [0.98, 0.855]:
		slab(-1, s, [0.575, y + 0.066, 0.825, y + 0.066, 0.825, y - 0.063, 0.575, y - 0.063], 0.016, STEEL, METAL, 1)
	for i in 3: bar(-1, s, 0.0, 0.50, 1.035 - i * 0.082, 1.035 - i * 0.082, 0.050, 0.020, GRAPHITE, METAL)
	slab(-1, s, [0.66, 0.70, 0.84, 0.70, 0.84, 0.63, 0.66, 0.63], 0.150, Color("fff3c4"), HEAD, 1)
	box(Vector3(s * 0.40, 0.60, -length - 0.16), Vector3(0.045, 0.09, 0.07), Color("e0491f"))
	taillamp(s, [0.79, 0.88, 0.89, 0.88, 0.89, 0.84, 0.79, 0.84], 0.026, AMBER)
	door(s, -0.74, 0.14, 0.50, 0.0)
	door(s, 0.18, 0.98, 0.50, 0.0)
	handle(s, 0.02, 1.08)
	handle(s, 0.86, 1.08)
	for z in [-0.70, 0.22]:
		for y in [1.06, 0.70]: box(side(s, z, y, 0.012), Vector3(0.022, 0.055, 0.075), INK)
	mirror(s, -0.70, CARBON, MATTE, 1.2)
	# Gutter and rack
	for z in [-0.35, 0.45, 1.25, 1.85]:
		box(Vector3(s * 0.70, 1.925, z), Vector3(0.03, 0.09, 0.04), INK)
		box(Vector3(s * 0.35, 1.965, z), Vector3(0.72, 0.022, 0.035), INK)
	box(Vector3(s * 0.71, 1.985, 0.75), Vector3(0.035, 0.05, 2.34), INK)
	seam(s, [0.70, -2.04, 0.70, -0.94])
	lid(s, [0.52, -1.35, 0.70, -1.35, 0.70, -1.05, 0.52, -1.05], 0.012, CARBON)

func _whole_terrax_bastion(wing: bool) -> void:
	# Spare wheel on the tailgate
	var hub := Vector3(0.0, 1.16, length + 0.055)
	ring(hub + Z * 0.13, X, Y, 0.0, 0.33, Z, Color("e8ecef"), COAT, 24 if detail else 10)
	ring(hub + Z * 0.13, X, Y, 0.33, 0.395, Z, RUBBER, MATTE, 24 if detail else 10)
	ring(hub - Z * 0.08, X, Y, 0.395, 0.395, Z, RUBBER, MATTE, 24 if detail else 10, Z * 0.21)
	if not detail: return
	letters("TERRAX", face(-1, 0, 0.94, 0.03), -X, Y, 0.62, 0.085, WHITE, MATTE, 0.22)
	letters("4X4", hub + Z * 0.136, X, Y, 0.26, 0.12, INK, MATTE, 0.2)
	plate(design.plate, 0.645, -0.62, 0.40, 1.0, 0.10)
	box(Vector3(0, 0.66, -length - 0.16), Vector3(0.42, 0.10, 0.08), STEEL, METAL)
	for s in [-1.0, 1.0]:
		for k in 2:
			quad(Vector3(s * 0.08, 1.75, 2.055), Vector3(s * 0.62, 1.75, 2.055), Vector3(s * 0.62, 1.44, 2.075), Vector3(s * 0.08, 1.44, 2.075), Z, SIDEGLASS, GLASS)
	# Snorkel, jerry can, rack lamps
	box(Vector3(0.93, 1.44, -0.86), Vector3(0.075, 0.62, 0.085), INK, MATTE, Basis(X, -0.42))
	box(Vector3(0.90, 1.76, -0.70), Vector3(0.10, 0.13, 0.12), INK)
	box(Vector3(0, 2.03, -0.42), Vector3(1.22, 0.085, 0.07), INK)
	for i in 6: box(Vector3(-0.50 + i * 0.20, 2.03, -0.46), Vector3(0.15, 0.06, 0.01), Color("fff3c4"), HEAD)
	box(Vector3(0.36, 2.10, 1.25), Vector3(0.50, 0.24, 0.62), Color("4c5a3c"))
	box(Vector3(-0.38, 2.08, 1.05), Vector3(0.36, 0.20, 0.50), Color("8e2a1c"))
	pipe(1.0, 0.72, 0.54, 0.036)
	if wing: aerofoil(Vector3(0, 1.95, 2.10), 0.70, 0.24, CARBON, MATTE, 0.0, 0.0, 0.05)
	interior({"dash": -0.52, "back": 1.95, "floor": 0.72, "seats": [0.02, 0.80], "tint": Color("6d6250"), "piping": Color("c9b48a")})


# Harrow Packhorse: a working pickup with a split tailgate and cab lamps.
func _harrow_packhorse(s: float) -> void:
	slab(-1, s, [0, 1.00, 0.58, 1.00, 0.54, 0.66, 0, 0.66], 0.006, LINER)
	slab(-1, s, [0.60, 1.01, 0.86, 1.00, 0.86, 0.66, 0.57, 0.66], 0.006, INK)
	zone = LAMPS
	slab(-1, s, [0.625, 0.985, 0.84, 0.975, 0.84, 0.90, 0.622, 0.90], 0.018, ICE, HEAD)
	slab(-1, s, [0.620, 0.80, 0.84, 0.80, 0.84, 0.72, 0.617, 0.72], 0.018, ICE, HEAD)
	zone = 0.0
	beam(-1, s, 0.0, 0.88, 0.545, 0.17, 0.09, ALLOY, METAL)
	beam(1, s, 0.0, 0.92, 0.60, 0.13, 0.10, ALLOY, METAL)
	taillamp(s, [0.82, 1.05, 0.925, 1.05, 0.925, 0.76, 0.82, 0.76], 0.014)
	for axle in [front, rear]: arch_lip(s, axle, 0.075, 0.045, CARBON, MATTE)
	box(Vector3(s * (width + 0.035), 0.42, -0.22), Vector3(0.12, 0.05, 1.70), CARBON)
	# Tubular hoop behind the cab, legs in the bed
	box(Vector3(s * 0.70, 1.42, 0.84), Vector3(0.055, 0.66, 0.055), INK, MATTE, Basis(X, -0.12))
	box(Vector3(s * 0.35, 1.745, 0.80), Vector3(0.72, 0.055, 0.055), INK)
	if not detail: return
	bar(-1, s, 0.0, 0.565, 0.862, 0.862, 0.060, 0.030, ALLOY, METAL)
	bar(-1, s, 0.0, 0.58, 1.02, 1.02, 0.030, 0.022, ALLOY, METAL)
	slats(-1, s, 0.55, 0.96, 0.89, 3, 0.012, 0.014, GRAPHITE, METAL)
	slats(-1, s, 0.54, 0.78, 0.69, 4, 0.012, 0.014, GRAPHITE, METAL)
	bar(-1, s, 0.622, 0.84, 0.87, 0.87, 0.045, 0.018, AMBER, LED)
	slab(-1, s, [0.0, 0.565, 0.30, 0.565, 0.28, 0.50, 0.0, 0.50], 0.096, LINER)
	taillamp(s, [0.83, 0.90, 0.915, 0.90, 0.915, 0.84, 0.83, 0.84], 0.020, WHITE)
	door(s, -0.86, 0.34, 0.48, 0.0)
	groove(s, [0.58, 1.10, 0.58, 0.46])
	handle(s, 0.20, 0.98, ALLOY, METAL)
	mirror(s, -0.76, CARBON, MATTE, 1.35)
	seam(s, [0.80, -2.42, 0.80, -1.02])
	flank(s, [front + 0.52, 0.60, rear - 0.52, 0.60, rear - 0.52, 0.56, front + 0.52, 0.56], 0.012, CARBON)
	# Bed caps and work lamps
	for z in [0.75, 1.05, 1.35, 1.65, 1.95, 2.25]:
		box(Vector3(s * 0.902, surface(0.89, z + 0.13) + 0.010, z + 0.13), Vector3(0.075, 0.03, 0.27), CARBON)
	box(Vector3(s * 0.42, 1.80, 0.79), Vector3(0.16, 0.07, 0.06), INK)
	box(Vector3(s * 0.42, 1.80, 0.757), Vector3(0.13, 0.05, 0.006), Color("fff3c4"), HEAD)

func _whole_harrow_packhorse(wing: bool) -> void:
	box(Vector3(0, 1.0, 0.92), Vector3(1.62, 0.34, 0.34), Color("3a424e"), METAL)
	if not detail: return
	for x in [-0.46, -0.23, 0.0, 0.23, 0.46]: box(Vector3(x, _on_roof(x, -0.28) + 0.012, -0.28), Vector3(0.10, 0.030, 0.05), MARKER, LED)
	badge(0.832, -1, 0.036)
	letters("HARROW", face(1, 0, 0.93, 0.012), X, Y, 1.02, 0.15, INK, MATTE, 0.20)
	bar(1, 1, 0.0, 0.10, 1.06, 1.06, 0.035, 0.02, INK)
	bar(1, -1, 0.0, 0.10, 1.06, 1.06, 0.035, 0.02, INK)
	plate(design.plate, 0.60, 0.0, 0.46, 1.0, 0.10)
	box(Vector3(0, 0.45, length + 0.10), Vector3(0.08, 0.06, 0.18), STEEL, METAL)
	pipe(1.0, 0.70, 0.46, 0.045)
	for i in 7: box(Vector3(-0.75 + i * 0.25, 0.812, 1.75), Vector3(0.05, 0.016, 1.35), Color("30363f"))
	if wing: aerofoil(Vector3(0, 1.27, 2.40), 0.90, 0.26, CARBON, MATTE, 0.14, 0.10, 0.1)
	interior({"dash": -0.62, "back": 0.44, "floor": 0.68, "seats": [-0.06], "x": [-0.40, 0.0, 0.40], "tint": Color("5a4636"), "piping": Color("b08a5e")})


# Lumen Arc: sealed nose, one light line, glass roof.
func _lumen_arc(s: float) -> void:
	slab(-1, s, [0, 0.585, 0.80, 0.625, 0.80, 0.585, 0, 0.545], 0.004, LINER, MATTE, 6)
	zone = LAMPS
	slab(-1, s, [0, 0.575, 0.52, 0.598, 0.52, 0.586, 0, 0.562], 0.012, ICE, LED, 6)
	slab(-1, s, [0.54, 0.612, 0.79, 0.622, 0.79, 0.588, 0.54, 0.578], 0.012, ICE, HEAD)
	zone = 0.0
	slab(-1, s, [0.30, 0.33, 0.76, 0.40, 0.80, 0.24, 0.26, 0.20], 0.006, LINER)
	slab(1, s, [0, 0.80, 0.86, 0.775, 0.86, 0.72, 0, 0.745], 0.004, LINER, MATTE, 6)
	slab(1, s, [0, 0.782, 0.85, 0.758, 0.85, 0.738, 0, 0.762], 0.012, LENS, TAIL, 6)
	# Dark sill blade
	flank(s, [front + 0.40, 0.27, rear - 0.40, 0.33, rear - 0.40, 0.15, front + 0.40, 0.15], 0.010, CARBON, MATTE, 4)
	if not detail: return
	for i in 4: slab(-1, s, [0.575 + i * 0.052, 0.607, 0.605 + i * 0.052, 0.608, 0.605 + i * 0.052, 0.592, 0.575 + i * 0.052, 0.591], 0.016, WHITE, LED, 1)
	for i in 3: slab(-1, s, [0.32 - i * 0.008, 0.315 - i * 0.035, 0.765 + i * 0.006, 0.375 - i * 0.04, 0.767 + i * 0.006, 0.363 - i * 0.04, 0.32 - i * 0.008, 0.303 - i * 0.035], 0.012, GRAPHITE, METAL)
	bar(-1, s, 0.0, 0.90, 0.175, 0.185, 0.020, 0.030, CARBON)
	flank(s, [front + 0.42, 0.268, rear - 0.42, 0.328, rear - 0.42, 0.318, front + 0.42, 0.258], 0.014, Color("46e0ff"), LED, 4)
	for x in [0.66, 0.74, 0.82]: slab(1, s, [x, 0.70, x + 0.045, 0.70, x + 0.035, 0.62, x - 0.01, 0.62], 0.008, LENS, TAIL, 1)
	for i in 2:
		door(s, -0.70 + i * 0.90, 0.18 + i * 0.86, 0.32, 0.02)
		flank(s, [0.0 + i * 0.74, 0.735, 0.15 + i * 0.74, 0.735, 0.15 + i * 0.74, 0.720, 0.0 + i * 0.74, 0.720], 0.006, STEEL, METAL)
	# Camera pods instead of mirrors
	var p := side(s, -0.62, 0.80, 0.0)
	strip(p, p + Vector3(s * 0.15, 0.07, 0.02), 0.035, Y, CARBON)
	box(p + Vector3(s * 0.16, 0.075, 0.03), Vector3(0.07, 0.04, 0.12), WHITE, COAT)
	seam(s, [0.0, -2.02, 0.45, -1.98, 0.66, -1.72, 0.70, -1.06])
	seam(s, [0.0, 2.14, 0.60, 2.10, 0.62, 1.96])

func _whole_lumen_arc(wing: bool) -> void:
	diffuser(0.16, 0.56, 5, 0.06)
	if not detail: return
	badge(0.66, -1, 0.012)
	plate(design.plate, 0.44)
	script("LUMEN", 0.85, 0.40, 0.034, 1.0, ALLOY, 0.008)
	var port := side(1.0, 1.62, 0.76, 0.006)
	ring(port, Z, Y, 0.045, 0.053, X, Color("46e0ff"), LED, 16)
	if wing: aerofoil(Vector3(0, 1.02, 2.08), 0.80, 0.24, CARBON, MATTE, 0.12, 0.10, 0.10)
	else: aerofoil(Vector3(0, 0.915, 2.17), 0.74, 0.17, WHITE, COAT, 0.0, 0.0, 0.10)
	interior({"dash": -0.46, "back": 1.3, "floor": 0.34, "seats": [0.12, 0.88], "tint": Color("d9dde2"), "piping": Color("46e0ff")})


# Castellan Meridian: a long formal saloon with a fanned grille.
func _castellan_meridian(s: float) -> void:
	slab(-1, s, [0, 0.815, 0.27, 0.80, 0.30, 0.52, 0, 0.485], 0.012, LINER, MATTE, 3)
	slab(-1, s, [0.36, 0.755, 0.80, 0.785, 0.80, 0.665, 0.39, 0.655], 0.006, LINER)
	zone = LAMPS
	slab(-1, s, [0.385, 0.742, 0.565, 0.755, 0.560, 0.675, 0.405, 0.670], 0.014, ICE, HEAD)
	slab(-1, s, [0.585, 0.757, 0.785, 0.770, 0.785, 0.682, 0.580, 0.677], 0.014, ICE, HEAD)
	zone = 0.0
	slab(1, s, [0.46, 0.80, 0.80, 0.79, 0.80, 0.60, 0.46, 0.62], 0.006, LINER)
	taillamp(s, [0.47, 0.79, 0.79, 0.78, 0.79, 0.725, 0.47, 0.735])
	taillamp(s, [0.715, 0.72, 0.79, 0.718, 0.79, 0.615, 0.715, 0.62])
	if not detail: return
	# A fan of bars, each a little wider than the one above, either side of a spine.
	for i in 6:
		var y := 0.785 - i * 0.050
		slab(-1, s, [0.030, y, 0.262 + i * 0.006, y - 0.012, 0.262 + i * 0.006, y - 0.034, 0.030, y - 0.026], 0.030, ALLOY, METAL, 2)
	slab(-1, s, [0, 0.835, 0.018, 0.835, 0.018, 0.475, 0, 0.475], 0.040, ALLOY, METAL, 1)
	slab(-1, s, [0, 0.832, 0.285, 0.816, 0.27, 0.798, 0, 0.813], 0.030, ALLOY, METAL, 3)
	slab(-1, s, [0.35, 0.775, 0.81, 0.805, 0.81, 0.788, 0.36, 0.758], 0.014, ALLOY, METAL)
	slab(-1, s, [0.38, 0.44, 0.76, 0.46, 0.76, 0.34, 0.34, 0.32], 0.008, LINER)
	bar(-1, s, 0.36, 0.75, 0.39, 0.40, 0.018, 0.016, ALLOY, METAL)
	bar(-1, s, 0.0, 0.32, 0.41, 0.41, 0.075, 0.008, LINER)
	bar(1, s, 0.0, 0.80, 0.815, 0.805, 0.016, 0.012, ALLOY, METAL)
	bar(1, s, 0.0, 0.84, 0.36, 0.37, 0.016, 0.012, ALLOY, METAL)
	slab(1, s, [0.40, 0.315, 0.66, 0.32, 0.65, 0.25, 0.41, 0.245], 0.020, ALLOY, METAL)
	slab(1, s, [0.42, 0.305, 0.645, 0.31, 0.635, 0.26, 0.43, 0.255], 0.026, LINER)
	plume(face(1, 0.53, 0.28, 0.03) * Vector3(s, 1, 1), X * 0.025)
	for axle in [front, rear]: arch_lip(s, axle, 0.02, 0.006, WHITE, COAT)
	flank(s, [front + 0.43, 0.345, rear - 0.43, 0.345, rear - 0.43, 0.325, front + 0.43, 0.325], 0.010, ALLOY, METAL)
	# Fender vent: one tall chrome blade
	flank(s, [-1.08, 0.80, -1.02, 0.80, -1.05, 0.52, -1.11, 0.52], 0.008, ALLOY, METAL)
	for i in 2: door(s, -0.72 + i * 0.88, 0.12 + i * 0.94, 0.27, 0.02)
	handle(s, -0.02, 0.78, ALLOY, METAL)
	handle(s, 0.86, 0.78, ALLOY, METAL)
	mirror(s, -0.66)
	seam(s, [0.27, -2.44, 0.60, -2.32, 0.72, -1.06])
	seam(s, [0.68, 1.92, 0.68, 2.40])
	zone = SECOND
	flank(s, [-2.10, 0.862, 2.10, 0.862, 2.10, 0.855, -2.10, 0.855], 0.006, ALLOY, METAL, 14)
	zone = 0.0

func _whole_castellan_meridian(wing: bool) -> void:
	if not detail: return
	badge(0.862, -1, 0.004)
	plate(design.plate, 0.52, 0.0, 0.50)
	script("CASTELLAN", 0.70, 0.62, 0.042)
	plate(design.plate, 0.40, 0.0, 0.44, -1.0, 0.01)
	if wing: aerofoil(Vector3(0, 1.0, 2.36), 0.76, 0.22, CARBON, MATTE, 0.08, 0.0, 0.08)
	interior({"dash": -0.56, "back": 1.45, "floor": 0.40, "seats": [0.02, 0.96], "tint": Color("b79a74"), "piping": Color("5e3b24")})


# Dobbin Haul: a tall delivery van, all doors and volume.
func _dobbin_haul(s: float) -> void:
	slab(-1, s, [0.46, 0.91, 0.80, 0.92, 0.82, 0.70, 0.56, 0.66], 0.006, LINER)
	zone = LAMPS
	slab(-1, s, [0.50, 0.89, 0.785, 0.90, 0.80, 0.80, 0.55, 0.77], 0.016, ICE, HEAD)
	zone = 0.0
	slab(-1, s, [0, 0.74, 0.48, 0.74, 0.52, 0.60, 0, 0.60], 0.006, LINER)
	bar(-1, s, 0.0, 0.84, 0.56, 0.56, 0.28, 0.016, CARBON, MATTE)
	bar(1, s, 0.0, 0.92, 0.50, 0.50, 0.17, 0.030, CARBON, MATTE)
	taillamp(s, [0.855, 1.08, 0.945, 1.08, 0.945, 0.66, 0.855, 0.66], 0.010)
	for axle in [front, rear]: arch_lip(s, axle, 0.05, 0.022, CARBON, MATTE)
	flank(s, [front + 0.44, 0.56, rear - 0.44, 0.56, rear - 0.44, 0.44, front + 0.44, 0.44], 0.014, CARBON)
	# Windows in the rear doors
	quad(Vector3(s * 0.07, 1.86, 2.425), Vector3(s * 0.70, 1.86, 2.425), Vector3(s * 0.72, 1.34, 2.463), Vector3(s * 0.07, 1.34, 2.463), Z, SIDEGLASS, GLASS)
	if not detail: return
	slats(-1, s, 0.49, 0.72, 0.63, 4, 0.012, 0.012, GRAPHITE, METAL)
	bar(-1, s, 0.57, 0.80, 0.74, 0.775, 0.045, 0.016, AMBER, LED)
	disc(-1, s, 0.66, 0.42, 0.055, 0.022, Color("fff3c4"), HEAD, 0.0, 0.010, GRAPHITE)
	slab(-1, s, [0, 0.47, 0.48, 0.47, 0.44, 0.35, 0, 0.35], 0.022, LINER)
	taillamp(s, [0.865, 0.86, 0.94, 0.86, 0.94, 0.78, 0.865, 0.78], 0.016, WHITE)
	taillamp(s, [0.865, 0.95, 0.94, 0.95, 0.94, 0.88, 0.865, 0.88], 0.016, AMBER)
	door(s, -1.18, -0.42, 0.42, 0.0)
	handle(s, -0.56, 1.00)
	mirror(s, -1.20, CARBON, MATTE, 1.5)
	# Sliding door, its rail and cargo panel pressings
	groove(s, [-0.38, 1.10, -0.38, 0.40, 0.72, 0.40, 0.72, 1.10])
	handle(s, -0.24, 0.94)
	for z in [-0.38, 0.72]:
		strip(Vector3(s * (waist(z) + 0.013), 1.22, z), Vector3(s * (roof_half(z) + 0.012), 1.90, z), 0.012, s * X, INK)
	flank(s, [0.74, 1.075, 2.20, 1.075, 2.20, 1.045, 0.74, 1.045], 0.012, INK)
	for i in 6:
		var x := s * (0.10 + 0.0 * i)
		if s > 0: strip(Vector3(-0.65, _on_roof(0.65, -0.3 + i * 0.45) + 0.012, -0.3 + i * 0.45), Vector3(0.65, _on_roof(0.65, -0.3 + i * 0.45) + 0.012, -0.3 + i * 0.45), 0.05, Y, Color(0.86, 0.86, 0.86), COAT)
	strip(Vector3(s * 0.008, 2.00, 2.40), Vector3(s * 0.008, 1.17, 2.468), 0.012, Z, INK)
	bar(1, s, 0.0, 0.012, 1.17, 1.17, 0.70, 0.006, INK)
	for y in [1.80, 1.36, 0.95, 0.62]: box(Vector3(s * 0.90, y, 2.42 if y > 1.2 else 2.475), Vector3(0.10, 0.07, 0.04), INK)
	zone = SECOND
	flank(s, [-1.05, 0.90, 0.92, 0.97, 0.92, 0.73, -1.05, 0.84], 0.006, Color("2366f5"), COAT, 6)
	flank(s, [1.92, 1.00, 2.36, 1.02, 2.36, 0.66, 1.92, 0.69], 0.006, Color("2366f5"), COAT, 3)
	zone = 0.0

func _whole_dobbin_haul(wing: bool) -> void:
	if not detail: return
	badge(0.83)
	plate(design.plate, 0.42, -0.45, 0.46, 1.0, 0.02)
	plate(design.plate, 0.41, 0.0, 0.44, -1.0, 0.01)
	script("DOBBIN", 0.98, 0.42, 0.055)
	box(Vector3(0.12, 1.02, length + 0.012), Vector3(0.05, 0.16, 0.03), INK)
	if wing: aerofoil(Vector3(0, 2.12, 2.34), 0.78, 0.30, CARBON, MATTE, 0.0, 0.10, 0.08)
	interior({"dash": -1.22, "back": -0.40, "floor": 0.66, "seats": [-0.72], "x": [-0.42, 0.12, 0.50], "tint": Color("4a5563"), "piping": Color("8fa3b8")})


# Fennick Splinter: no roof, no doors, no excuses.
func _fennick_splinter(s: float) -> void:
	slab(-1, s, [0, 0.31, 0.40, 0.31, 0.46, 0.19, 0, 0.18], 0.008, LINER)
	beam(-1, s, 0.0, 0.84, 0.135, 0.024, 0.11, CARBON)
	zone = LAMPS
	lid(s, [0.60, -1.66, 0.74, -1.62, 0.72, -1.50, 0.62, -1.56], 0.010, ICE, HEAD)
	zone = 0.0
	slab(1, s, [0, 0.62, 0.70, 0.62, 0.66, 0.34, 0, 0.34], 0.006, LINER)
	taillamp(s, [0.52, 0.665, 0.80, 0.665, 0.80, 0.635, 0.52, 0.635])
	taillamp(s, [0.77, 0.63, 0.80, 0.63, 0.80, 0.46, 0.77, 0.46])
	for axle in [front, rear]: arch_lip(s, axle, 0.03, 0.012, CARBON, MATTE)
	# Roll hoop with a stay
	box(Vector3(s * 0.27, 0.94, 0.56), Vector3(0.05, 0.46, 0.05), Color("d1dce5"), METAL, Basis(Z, s * 0.16))
	box(Vector3(s * 0.12, 1.165, 0.56), Vector3(0.26, 0.05, 0.05), Color("d1dce5"), METAL)
	if not detail: return
	strip(Vector3(s * 0.24, 1.10, 0.58), Vector3(s * 0.34, 0.74, 1.05), 0.045, X * s, STEEL, METAL)
	for i in 3: box(face(-1, s * (0.10 + i * 0.13), 0.245, 0.01), Vector3(0.012, 0.11, 0.05), CARBON)
	slab(-1, s, [0.60, 0.40, 0.84, 0.44, 0.84, 0.36, 0.62, 0.33], 0.010, LINER)
	# Dive planes
	for y in [0.34, 0.45]:
		var a := side(s, -1.80, y, 0.0)
		var b := side(s, -1.58, y + 0.05, 0.0)
		quad(a, b, b + X * s * 0.09, a + X * s * 0.05, Y, CARBON)
	# Side intakes and louvred front arches
	flank(s, [0.36, 0.56, 0.70, 0.62, 0.70, 0.26, 0.40, 0.30], 0.010, LINER)
	for i in 3: flank(s, [0.42 + i * 0.08, 0.565 + i * 0.015, 0.45 + i * 0.08, 0.57 + i * 0.015, 0.47 + i * 0.075, 0.30, 0.44 + i * 0.075, 0.30], 0.016, CARBON)
	for i in 4: lid(s, [0.60, -1.28 + i * 0.07, 0.78, -1.28 + i * 0.07, 0.78, -1.25 + i * 0.07, 0.60, -1.25 + i * 0.07], 0.007, LINER)
	flank(s, [-0.80, 0.21, 0.72, 0.21, 0.72, 0.14, -0.80, 0.14], 0.045, CARBON)
	mirror(s, -0.42, CARBON, MATTE, 0.8)
	zone = SECOND
	lid(s, [0.05, -1.86, 0.15, -1.86, 0.22, -0.34, 0.09, -0.34], 0.006, INK, COAT, 8)
	zone = 0.0
	for x in [0.09, 0.27]:
		for z in [0.86, 1.02]:
			var t := Vector3(s * x, 0.80, z)
			ring(t + Y * 0.05, X, Z, 0.030, 0.048, Y, ALLOY, METAL, 10)
			ring(t + Y * 0.05, X, Z, 0.034, 0.030, X, STEEL, METAL, 10, -Y * 0.12)

func _whole_fennick_splinter(wing: bool) -> void:
	aerofoil(Vector3(0, 1.10 if wing else 1.00, 1.74), 0.82, 0.34 if wing else 0.28, CARBON, MATTE, 0.36 if wing else 0.28, 0.24, 0.16)
	diffuser(0.20, 0.62, 7, 0.10)
	if not detail: return
	badge(0.39, -1, 0.008)
	plate(design.plate, 0.47, 0.0, 0.40)
	for s in [-1.0, 1.0]: pipe(s, 0.10, 0.585, 0.045, 1.0, 0.07)
	# Low screen
	for s in [-1.0, 1.0]:
		var a := Vector3(0, 0.71, -0.42)
		var b := Vector3(s * 0.50, 0.64, -0.24)
		glazing.quad(a, b, b + Vector3(0, 0.12, 0.05), a + Vector3(0, 0.17, 0.09), Vector3(0, 0.4, -1), SCREEN, GLASS)
		strip(b + Vector3(0, 0.125, 0.05), a + Vector3(0, 0.175, 0.09), 0.012, -Z, INK)
	interior({"dash": -0.24, "back": 0.50, "floor": 0.23, "seats": [0.24], "x": [-0.30, 0.30], "tint": Color("20242c"), "piping": Color("ff4335")})


# Auriga Nocturne: a teardrop cabin, a spine and three slashes of light.
func _auriga_nocturne(s: float) -> void:
	zone = LAMPS
	for i in 3:
		var x := 0.60 + i * 0.085
		slab(-1, s, [x, 0.52 + i * 0.03, x + 0.034, 0.532 + i * 0.03, x + 0.066, 0.36 + i * 0.02, x + 0.036, 0.35 + i * 0.02], 0.010, ICE, HEAD, 1)
	zone = 0.0
	slab(-1, s, [0.10, 0.33, 0.54, 0.40, 0.60, 0.19, 0.06, 0.17], 0.008, LINER)
	beam(-1, s, 0.0, 0.92, 0.135, 0.026, 0.09, CARBON)
	slab(1, s, [0, 0.72, 0.90, 0.72, 0.84, 0.44, 0, 0.44], 0.004, LINER, MATTE, 5)
	# Crescents
	for i in 6:
		var a := lerpf(-0.5, 1.75, i / 6.0)
		var b := lerpf(-0.5, 1.75, (i + 1) / 6.0)
		var c := Vector2(0.62, 0.575)
		slab(1, s, [c.x + 0.20 * sin(a), c.y + 0.115 * cos(a), c.x + 0.20 * sin(b), c.y + 0.115 * cos(b),
			c.x + 0.165 * sin(b), c.y + 0.085 * cos(b), c.x + 0.165 * sin(a), c.y + 0.085 * cos(a)], 0.014, LENS, TAIL, 1)
	flank(s, [0.12, 0.60, 0.86, 0.72, 0.90, 0.28, 0.34, 0.26], 0.006, LINER, MATTE, 5)
	flank(s, [front + 0.42, 0.20, rear - 0.42, 0.22, rear - 0.42, 0.125, front + 0.42, 0.125], 0.030, CARBON, MATTE, 4)
	if not detail: return
	for i in 3: slab(-1, s, [0.12 - i * 0.012, 0.30 - i * 0.045, 0.555 + i * 0.012, 0.355 - i * 0.05, 0.555 + i * 0.012, 0.343 - i * 0.05, 0.12 - i * 0.012, 0.288 - i * 0.045], 0.014, GRAPHITE, METAL)
	slab(-1, s, [0.66, 0.30, 0.86, 0.36, 0.88, 0.20, 0.68, 0.18], 0.008, LINER)
	zone = SECOND
	flank(s, [0.02, 0.61, 0.12, 0.60, 0.34, 0.26, 0.24, 0.25], 0.028, ALLOY, METAL, 3)
	flank(s, [0.12, 0.625, 0.86, 0.745, 0.86, 0.72, 0.12, 0.60], 0.020, ALLOY, METAL, 5)
	zone = 0.0
	for i in 4: slab(1, s, [0.0, 0.70 - i * 0.055, 0.34, 0.70 - i * 0.055, 0.34, 0.685 - i * 0.055, 0.0, 0.685 - i * 0.055], 0.010, GRAPHITE, METAL)
	door(s, -0.84, 0.10, 0.26, -0.10)
	for i in 5: lid(s, [0.52, -1.72 + i * 0.075, 0.76, -1.66 + i * 0.075, 0.76, -1.63 + i * 0.075, 0.52, -1.69 + i * 0.075], 0.006, LINER)
	seam(s, [0.0, -2.12, 0.40, -2.04, 0.50, -1.30])
	var p := side(s, -0.78, 0.70, 0.0)
	strip(p - X * s * 0.02, p + Vector3(s * 0.12, 0.13, 0.02), 0.030, Y, CARBON)
	box(p + Vector3(s * 0.13, 0.14, 0.03), Vector3(0.14, 0.05, 0.10), WHITE, COAT)
	# Engine deck slots beside the spine
	for i in 5: lid(s, [0.10, 0.98 + i * 0.13, 0.34 + i * 0.012, 1.02 + i * 0.13, 0.34 + i * 0.012, 1.07 + i * 0.13, 0.10, 1.03 + i * 0.13], 0.055 if i < 1 else 0.010, LINER)

func _whole_auriga_nocturne(wing: bool) -> void:
	diffuser(0.24, 0.66, 7, 0.13)
	# Spine from the roof to the tail
	var steps := 7 if detail else 3
	for i in steps:
		var a := lerpf(0.30, 2.30, float(i) / steps)
		var b := lerpf(0.30, 2.30, float(i + 1) / steps)
		var ya := cabin_height(a) if a < 1.85 else surface(0, a)
		var yb := cabin_height(b) if b < 1.85 else surface(0, b)
		var ha: float = ya + 0.22 * smoothstep(0.30, 2.0, a)
		var hb: float = yb + 0.22 * smoothstep(0.30, 2.0, b)
		for s in [-1.0, 1.0]: quad(Vector3(s * 0.012, ha, a), Vector3(s * 0.012, hb, b), Vector3(s * 0.030, yb - 0.02, b), Vector3(s * 0.030, ya - 0.02, a), s * X, CARBON)
		quad(Vector3(-0.012, ha, a), Vector3(0.012, ha, a), Vector3(0.012, hb, b), Vector3(-0.012, hb, b), Y, CARBON)
	aerofoil(Vector3(0, 1.06 if wing else 0.95, 2.20), 0.94, 0.32 if wing else 0.24, CARBON, MATTE, 0.22 if wing else 0.13, 0.12, 0.10)
	if not detail: return
	badge(0.46, -1, 0.010)
	plate(design.plate, 0.40, 0.0, 0.42)
	script("AURIGA", 0.755, 0.40, 0.036, 1.0, ALLOY, 0.006)
	for x in [-0.13, 0.0, 0.13]: pipe(1.0, x, 0.60, 0.050, 1.0, 0.05, Color("7f8fd0"))
	interior({"dash": -0.66, "back": 0.56, "floor": 0.28, "seats": [-0.10], "x": [-0.29, 0.29], "tint": Color("3a2030"), "piping": Color("d9b36a")})


# Veldt Kestrel: a fast SUV with a shield grille and a falling roof.
func _veldt_kestrel(s: float) -> void:
	slab(-1, s, [0, 0.78, 0.40, 0.80, 0.27, 0.46, 0, 0.42], 0.010, LINER, MATTE, 3)
	slab(-1, s, [0.44, 0.835, 0.85, 0.885, 0.85, 0.800, 0.47, 0.775], 0.006, LINER)
	zone = LAMPS
	slab(-1, s, [0.47, 0.826, 0.84, 0.872, 0.84, 0.842, 0.485, 0.800], 0.014, ICE, HEAD)
	zone = 0.0
	slab(-1, s, [0.52, 0.66, 0.86, 0.71, 0.84, 0.50, 0.58, 0.46], 0.006, LINER)
	slab(1, s, [0, 0.955, 0.88, 0.955, 0.86, 0.845, 0, 0.845], 0.006, LINER, MATTE, 5)
	slab(1, s, [0, 0.935, 0.865, 0.935, 0.86, 0.905, 0, 0.905], 0.014 if detail else 0.055, LENS, TAIL, 5)
	for axle in [front, rear]: arch_lip(s, axle, 0.075, 0.030, CARBON, MATTE)
	flank(s, [front + 0.47, 0.46, rear - 0.47, 0.46, rear - 0.47, 0.285, front + 0.47, 0.285], 0.016, CARBON, MATTE, 4)
	if not detail: return
	for i in 5: slab(-1, s, [0, 0.750 - i * 0.062, 0.385 - i * 0.024, 0.768 - i * 0.062, 0.380 - i * 0.024, 0.752 - i * 0.062, 0, 0.734 - i * 0.062], 0.018, GRAPHITE, METAL, 2)
	slab(-1, s, [0.40, 0.812, 0.425, 0.800, 0.285, 0.445, 0.262, 0.462], 0.022, ALLOY, METAL, 1)
	slab(-1, s, [0, 0.798, 0.40, 0.816, 0.40, 0.800, 0, 0.780], 0.022, ALLOY, METAL)
	for i in 3: bar(-1, s, 0.56 + i * 0.012, 0.84, 0.645 - i * 0.06, 0.68 - i * 0.06, 0.012, 0.014, GRAPHITE, METAL)
	bar(-1, s, 0.0, 0.50, 0.385, 0.385, 0.05, 0.020, STEEL, METAL)
	for i in 4: slab(1, s, [0.56 + i * 0.078, 0.895, 0.60 + i * 0.078, 0.895, 0.585 + i * 0.078, 0.855, 0.545 + i * 0.078, 0.855], 0.014, LENS, TAIL, 1)
	bar(1, s, 0.0, 0.55, 0.40, 0.40, 0.055, 0.022, STEEL, METAL)
	slab(1, s, [0.56, 0.50, 0.80, 0.50, 0.77, 0.42, 0.59, 0.42], 0.030, ALLOY, METAL)
	slab(1, s, [0.58, 0.49, 0.78, 0.49, 0.755, 0.43, 0.605, 0.43], 0.036, LINER)
	plume(face(1, 0.68, 0.46, 0.04) * Vector3(s, 1, 1), X * 0.03)
	for i in 2: door(s, -0.72 + i * 0.90, 0.14 + i * 0.86, 0.36, 0.02)
	handle(s, 0.0, 0.88, WHITE, COAT)
	handle(s, 0.86, 0.90, WHITE, COAT)
	mirror(s, -0.66, WHITE, COAT, 1.1)
	for i in 4:
		var a := Vector3(s * 0.58, _on_roof(0.58, -0.22 + i * 0.34) + 0.045, -0.22 + i * 0.34)
		var b := Vector3(s * 0.58, _on_roof(0.58, 0.12 + i * 0.34) + 0.045, 0.12 + i * 0.34)
		box((a + b) * 0.5, Vector3(0.028, 0.024, a.distance_to(b)), ALLOY, METAL, Basis(X, atan2(a.y - b.y, 0.34)))
	for z in [-0.18, 1.08]: box(Vector3(s * 0.58, _on_roof(0.58, z) + 0.02, z), Vector3(0.03, 0.05, 0.09), INK)
	seam(s, [0.50, -2.20, 0.66, -2.05, 0.72, -1.10])
	flank(s, [-0.98, 0.86, -0.80, 0.86, -0.86, 0.78, -1.00, 0.78], 0.008, LINER)

func _whole_veldt_kestrel(wing: bool) -> void:
	if wing: aerofoil(Vector3(0, 1.50, 1.62), 0.68, 0.34, CARBON, MATTE, 0.0, 0.12, 0.08)
	else: aerofoil(Vector3(0, 1.43, 1.56), 0.60, 0.26, WHITE, COAT, 0.0, 0.0, 0.12)
	if not detail: return
	aerofoil(Vector3(0, 1.125, 2.24), 0.80, 0.16, WHITE, COAT, 0.0, 0.0, -0.10)
	badge(0.72, -1, 0.026)
	plate(design.plate, 0.66)
	script("VELDT", 0.80, 0.42, 0.05)
	interior({"dash": -0.56, "back": 1.75, "floor": 0.52, "seats": [0.02, 0.86], "tint": Color("402024"), "piping": Color("e0b070")})


# Cinder Vesper: a wedge with covered lamps, louvres and a pixel tail.
func _cinder_vesper(s: float) -> void:
	slab(-1, s, [0, 0.355, 0.84, 0.355, 0.84, 0.215, 0, 0.215], 0.006, LINER)
	beam(-1, s, 0.0, 0.88, 0.155, 0.030, 0.07, CARBON)
	zone = LAMPS
	slab(-1, s, [0.40, 0.345, 0.80, 0.345, 0.79, 0.285, 0.42, 0.285], 0.014, ICE, HEAD)
	zone = 0.0
	# Raised lamp covers
	lid(s, [0.42, -1.86, 0.74, -1.86, 0.74, -1.56, 0.42, -1.56], 0.022, Color(0.94, 0.94, 0.94), COAT, 1)
	slab(1, s, [0, 0.775, 0.90, 0.775, 0.90, 0.565, 0, 0.565], 0.004, LINER, MATTE, 5)
	for i in 5:
		for k in 2:
			var x := 0.36 + i * 0.104
			var y := 0.755 - k * 0.088
			taillamp(s, [x, y, x + 0.080, y, x + 0.080, y - 0.066, x, y - 0.066], 0.012)
	flank(s, [0.28, 0.70, 0.80, 0.735, 0.78, 0.46, 0.40, 0.52], 0.006, LINER, MATTE, 3)
	flank(s, [front + 0.42, 0.24, rear - 0.42, 0.24, rear - 0.42, 0.15, front + 0.42, 0.15], 0.020, CARBON)
	# Louvres over the engine
	for i in 6:
		var t := i / 6.0
		var z := lerpf(0.66, 1.56, t)
		var h := cabin_height(z) + 0.035
		var w := roof_half(z) - 0.02
		quad(Vector3(0, h, z), Vector3(s * w, h - 0.02, z), Vector3(s * w, h - 0.035, z + 0.12), Vector3(0, h - 0.015, z + 0.12), Y, CARBON)
		if detail: quad(Vector3(0, h - 0.015, z + 0.12), Vector3(s * w, h - 0.035, z + 0.12), Vector3(s * w, h - 0.05, z + 0.12), Vector3(0, h - 0.03, z + 0.12), Z, GRAPHITE)
	if not detail: return
	bar(-1, s, 0.0, 0.36, 0.33, 0.33, 0.010, 0.012, GRAPHITE, METAL)
	bar(-1, s, 0.0, 0.36, 0.29, 0.29, 0.010, 0.012, GRAPHITE, METAL)
	bar(-1, s, 0.42, 0.82, 0.268, 0.268, 0.030, 0.014, AMBER, LED)
	seam(s, [0.42, -1.86, 0.74, -1.86, 0.74, -1.56, 0.42, -1.56, 0.42, -1.86], 0.012)
	for i in 3: flank(s, [0.36 + i * 0.12, 0.70 + i * 0.008, 0.40 + i * 0.12, 0.703 + i * 0.008, 0.46 + i * 0.105, 0.50 - i * 0.014, 0.43 + i * 0.105, 0.503 - i * 0.014], 0.013, GRAPHITE)
	# A crease in the second colour runs from the nose to the tail.
	zone = SECOND
	flank(s, [-0.86, 0.560, 0.24, 0.625, 0.24, 0.612, -0.86, 0.547], 0.007, INK, MATTE, 5)
	zone = 0.0
	door(s, -0.66, 0.24, 0.27, 0.03)
	handle(s, 0.12, 0.70, INK)
	mirror(s, -0.62, WHITE, COAT, 0.9)
	seam(s, [0.62, -1.30, 0.62, -0.95])
	for axle in [front, rear]: arch_lip(s, axle, 0.05, 0.018, WHITE, COAT)
	bar(1, s, 0.0, 0.88, 0.545, 0.545, 0.030, 0.012, GRAPHITE, METAL)

func _whole_cinder_vesper(wing: bool) -> void:
	diffuser(0.17, 0.60, 5, 0.07)
	aerofoil(Vector3(0, 1.12 if wing else 0.905, 2.04 if wing else 2.09), 0.92, 0.30 if wing else 0.19, CARBON if wing else WHITE, MATTE if wing else COAT, 0.26 if wing else 0.0, 0.16 if wing else 0.0, 0.10)
	if not detail: return
	badge(0.425, -1, 0.008)
	plate(design.plate, 0.44)
	script("CINDER", 0.67, 0.42, 0.055, 1.0, ALLOY, 0.012)
	for s in [-1.0, 1.0]:
		for x in [0.33, 0.44]: pipe(s, x, 0.36, 0.044, 1.0, 0.06)
	interior({"dash": -0.52, "back": 0.52, "floor": 0.32, "seats": [-0.02], "x": [-0.31, 0.31], "tint": Color("e4dccb"), "piping": Color("d94f12")})
