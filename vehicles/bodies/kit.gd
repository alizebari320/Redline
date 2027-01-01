extends "res://vehicles/bodies/coach.gd"
## Bolt-on parts for every car: bumpers, skirts, bonnets, spoilers, exhausts,
## arches, plates and race numbers. Built as one mesh over the finished body, so
## changing a part never touches the coachwork. The first five cars are measured
## through car_body.gd, the others through their own design curves.

const Designs = preload("res://vehicles/bodies/designs.gd")
const Fleet = preload("res://vehicles/bodies/fleet.gd")
const Classic = preload("res://car_body.gd")
const Imported = preload("res://vehicles/bodies/imported.gd")
const TITANIUM = Color("7f8fd0")

var old: Classic
var map := {} # height fields of an imported body
var model: int


func _init(index: int) -> void:
	model = index
	if Imported.has(index):
		var d: Dictionary = Imported.DATA[index]
		map = Imported.info(index).gauge
		super({"id": d.id, "plate": d.plate, "size": [d.size[0], d.size[1], d.axles[0], d.axles[1], d.radius], "gap": 0.041, "round": 0.10,
			"roof": d.roof, "glass": d.glass, "cant": [[-9.0, d.cant], [9.0, d.cant]]}, true)
		return
	if index >= Designs.FIRST:
		super(Designs.DATA[index - Designs.FIRST], true)
		return
	old = Classic.new(index, true)
	var d: Array = Classic.MODELS[index]
	super({"id": "", "size": [d[0], d[1], d[2], d[3], d[4]], "gap": 0.041, "round": 0.10,
		"roof": [[d[9], d[6]], [d[10], d[8]], [d[11], d[8] - 0.017], [d[12], d[7] + 0.02]], "glass": [d[10], d[11]],
		"cant": [[d[9], d[1] * 0.798], [d[10], d[1] * [0.651, 0.711, 0.675, 0.651, 0.628, 0.702][index]], [d[12], d[1] * 0.64]]}, true)


# --- Measuring the original cars

func half(z: float) -> float:
	if map: return maxf(Imported.read(map.side, 0.42, z), Imported.read(map.side, 0.58, z))
	return old._width(z) if old else super(z)

func floor_at(z: float) -> float:
	if map: return 0.15
	return 0.154 if old else super(z)

func shoulder(z: float) -> float:
	if map: return Imported.read(map.top, half(z) * 0.90, z)
	return old._section(1.0, z)[3].y if old else super(z)

func surface(x: float, z: float) -> float:
	if map: return Imported.read(map.top, absf(x), z)
	if not old: return super(x, z)
	var row := old._section(1.0, z)
	for j in 6:
		if absf(x) <= row[j + 1].x: return lerpf(row[j].y, row[j + 1].y, inverse_lerp(row[j].x, row[j + 1].x, absf(x)))
	return row[5].y

func top(x: float, z: float, lift: float = 0.008) -> Vector3:
	return Vector3(x, surface(x, z) + lift, z) if old or map else super(x, z, lift)

func side(s: float, z: float, y: float, lift: float = 0.008) -> Vector3:
	if map: return Vector3(s * (Imported.read(map.side, y, z) + lift), y, z)
	return old._side(s, z, y, lift) if old else super(s, z, y, lift)

func face(end: float, x: float, y: float, lift: float = 0.0) -> Vector3:
	if map: return Vector3(x, y, end * (Imported.read(map.front if end < 0.0 else map.back, absf(x), y) + lift))
	if not old: return super(end, x, y, lift)
	return Vector3(x, y, old._cut(absf(x) / old._width(end * length), end * length) + end * lift)


## What a modelled body lacks of the game's own: plates, name and exhausts.
## scripts/pack-cars.gd adds them to the near levels once and for all.
func fittings() -> void:
	var d: Dictionary = Imported.DATA[model]
	for p: Array in d.plates: plate(d.plate, p[0], p[1], p[2], p[3], p[4])
	if d.has("script"): script(d.script[0], d.script[1], d.script[2], d.script[3])
	for p: Array in d.get("pipes", []):
		for s in ([-1.0, 1.0] if p[0] > 0.0 else [1.0]): pipe(s, p[0], p[1], p[2], 1.0, p[3])


func cowl() -> float:
	return design.roof[0][0] if design.has("roof") else design.well[0]

func deck() -> float:
	return design.roof[-1][0] if design.has("roof") else design.well[1]

## Hatches and vans carry a spoiler on the roof, everything else on the tail.
func on_roof() -> bool:
	return design.has("roof") and deck() > length - 0.30 and not design.has("well")


func construct(look: Dictionary) -> ArrayMesh:
	call("_front%d" % look.front)
	call("_rear%d" % look.rear)
	call("_skirts%d" % look.skirts)
	call("_bonnet%d" % look.bonnet)
	call("_roof%d" % look.roof)
	call("_spoiler%d" % look.spoiler)
	call("_wide%d" % look.wide)
	call("_exhaust%d" % look.exhaust)
	if not look.plate.is_empty(): _plates(look.plate)
	if look.number >= 0: _numbers(str(look.number), look.bonnet == 0)
	return null if points.is_empty() else mesh()


func _front0() -> void: pass
func _rear0() -> void: pass
func _skirts0() -> void: pass
func _bonnet0() -> void: pass
func _roof0() -> void: pass
func _spoiler0() -> void: pass
func _wide0() -> void: pass
func _exhaust0() -> void: pass


## Street lip
func _front1() -> void:
	var y := floor_at(-length) + 0.018
	for s in [-1.0, 1.0]:
		beam(-1.0, s, 0.0, half(-length) * 0.96, y, 0.030, 0.075, CARBON, MATTE, 0.012)
		zone = SECOND
		beam(-1.0, s, 0.0, half(-length) * 0.96, y + 0.022, 0.012, 0.050, WHITE, COAT, 0.012)
		zone = 0.0


## Track splitter with stays and dive planes
func _front2() -> void:
	var y := floor_at(-length) + 0.008
	var w := half(-length)
	for s in [-1.0, 1.0]:
		beam(-1.0, s, 0.0, w * 0.98, y, 0.018, 0.150, CARBON)
		var foot := face(-1.0, w * 0.42, y + 0.01, 0.125) * Vector3(s, 1, 1)
		var hook := face(-1.0, w * 0.42, y + 0.17, 0.0) * Vector3(s, 1, 1)
		strip(foot, hook, 0.012, X, STEEL, METAL)
		strip(foot, hook, 0.012, Z, STEEL, METAL)
		box(face(-1.0, w * 0.93, y + 0.06, 0.05) * Vector3(s, 1, 1), Vector3(0.014, 0.12, 0.17), CARBON)
		for k in 2:
			var h := floor_at(-length) + 0.17 + k * 0.11
			var a := side(s, -length + 0.24, h, -0.01)
			var b := side(s, -length + 0.48, h + 0.06, -0.01)
			quad(a, b, b + X * s * 0.10, a + X * s * 0.07, Y, CARBON)
			quad(a + X * s * 0.07, b + X * s * 0.10, b + X * s * 0.10 + Y * 0.022, a + X * s * 0.07 + Y * 0.022, X * s, CARBON)


## Rally bar with a pair of driving lamps
func _front3() -> void:
	var base := floor_at(-length)
	var w := half(-length)
	var high := minf(0.30, along(design.top, -length) - base - 0.08) if not old else 0.30
	for s in [-1.0, 1.0]:
		beam(-1.0, s, 0.0, w * 0.70, base + 0.07, 0.045, 0.13, STEEL, METAL)
		beam(-1.0, s, 0.0, w * 0.52, base + high, 0.045, 0.13, STEEL, METAL)
		var a := face(-1.0, w * 0.52, base + 0.07, 0.11) * Vector3(s, 1, 1)
		var b := face(-1.0, w * 0.50, base + high, 0.11) * Vector3(s, 1, 1)
		box((a + b) * 0.5, Vector3(0.045, high - 0.07, 0.045), STEEL, METAL)
		disc(-1.0, s, w * 0.27, base + high * 0.62, 0.085, 0.16, CARBON, MATTE, 0.0, 0.014, GRAPHITE)
		zone = LAMPS
		disc(-1.0, s, w * 0.27, base + high * 0.62, 0.072, 0.166, Color("fff3c4"), HEAD)
		zone = 0.0
	quad(Vector3(-w * 0.55, base + 0.04, -length - 0.10), Vector3(w * 0.55, base + 0.04, -length - 0.10),
		Vector3(w * 0.55, base - 0.035, -length + 0.35), Vector3(-w * 0.55, base - 0.035, -length + 0.35), Vector3(0, -1, -0.4), ALLOY, METAL)


## Street valance
func _rear1() -> void:
	var w := half(length)
	var y := floor_at(length)
	for s in [-1.0, 1.0]:
		beam(1.0, s, 0.0, w * 0.95, y + 0.030, 0.060, 0.045, CARBON)
		zone = SECOND
		beam(1.0, s, 0.0, w * 0.95, y + 0.068, 0.012, 0.050, WHITE, COAT)
		zone = 0.0

## Track diffuser
func _rear2() -> void:
	diffuser(0.17, half(length) * 0.70, 7, 0.17)

## Steel guard with recovery hooks
func _rear3() -> void:
	var w := half(length)
	var y := floor_at(length)
	for s in [-1.0, 1.0]:
		beam(1.0, s, 0.0, w * 0.80, y + 0.10, 0.075, 0.11, STEEL, METAL)
		box(face(1.0, w * 0.62, y + 0.02, 0.05) * Vector3(s, 1, 1), Vector3(0.05, 0.16, 0.09), CARBON)
		box(face(1.0, w * 0.40, y + 0.07, 0.14) * Vector3(s, 1, 1), Vector3(0.035, 0.085, 0.07), Color("e0491f"))


## A shelf along the sill between the wheels.
func _ledge(s: float, lift: float, high: float, out: float, tint: Color, finish: int, tail: float = 0.0) -> void:
	var z0 := front + opening + 0.05
	var z1 := rear - opening - 0.05
	for i in 6:
		var a := lerpf(z0, z1, i / 6.0)
		var b := lerpf(z0, z1, (i + 1) / 6.0)
		var y := floor_at(0.0) + lift
		var pa := side(s, a, y + high, -0.012)
		var pb := side(s, b, y + high, -0.012)
		var oa := X * s * (out + tail * i / 6.0)
		var ob := X * s * (out + tail * (i + 1) / 6.0)
		quad(pa, pb, pb + ob, pa + oa, Y, tint, finish)
		quad(pa + oa, pb + ob, pb + ob - Y * high, pa + oa - Y * high, s * X, tint, finish)
		quad(pa - Y * high, pb - Y * high, pb + ob - Y * high, pa + oa - Y * high, -Y, INK)
		if i == 0: quad(pa, pa + oa, pa + oa - Y * high, pa - Y * high, -Z, tint, finish)
		if i == 5: quad(pb, pb + ob, pb + ob - Y * high, pb - Y * high, Z, tint, finish)

func _skirts1() -> void:
	for s in [-1.0, 1.0]: _ledge(s, 0.0, 0.055, 0.055, CARBON, MATTE)

## Flared skirts end in a small upright fin ahead of the rear wheel
func _skirts2() -> void:
	for s in [-1.0, 1.0]:
		_ledge(s, 0.035, 0.085, 0.030, WHITE, COAT, 0.05)
		_ledge(s, -0.004, 0.030, 0.070, CARBON, MATTE, 0.04)
		var z := rear - opening - 0.16
		var p := side(s, z, floor_at(0.0) + 0.03, 0.085)
		quad(p - Z * 0.10, p + Z * 0.10, p + Z * 0.10 + Y * 0.17, p + Z * 0.02 + Y * 0.17, X * s, CARBON)

func _skirts3() -> void:
	for s in [-1.0, 1.0]:
		_ledge(s, 0.02, 0.05, 0.115, STEEL, METAL)
		_ledge(s, 0.075, 0.012, 0.115, INK, MATTE)


## Two long vents
func _bonnet1() -> void:
	var z1 := cowl() - 0.30
	var z0 := maxf(-length + 0.45, z1 - 0.52)
	var x := half(z0) * 0.24
	for s in [-1.0, 1.0]:
		lid(s, [x, z0, x + 0.19, z0 + 0.05, x + 0.23, z1, x + 0.05, z1 - 0.03], 0.012, LINER)
		for i in 5:
			var z := lerpf(z0 + 0.06, z1 - 0.06, i / 4.0)
			lid(s, [x + 0.015, z, x + 0.20, z + 0.02, x + 0.20, z + 0.055, x + 0.015, z + 0.035], 0.024, CARBON)

## Ram scoop
func _bonnet2() -> void:
	var z1 := cowl() - 0.16
	scoop(maxf(-length + 0.40, z1 - 0.66), z1, 0.25, 0.085, func(x, z): return surface(x, z))

## Raised cowl, open towards the screen
func _bonnet3() -> void:
	var z1 := cowl() - 0.20
	var z0 := maxf(-length + 0.35, z1 - 0.72)
	for s in [-1.0, 1.0]:
		var a := top(0.0, z0, 0.004)
		var b := Vector3(s * 0.20, surface(0.20, z0) + 0.004, z0)
		var c := Vector3(s * 0.32, surface(0.32, z1) + 0.075, z1)
		var e := Vector3(0, surface(0.0, z1) + 0.090, z1)
		quad(a, b, c, e, Y, WHITE, COAT)
		tri(b, c, Vector3(s * 0.35, surface(0.35, z1), z1), X * s, WHITE, COAT)
		quad(e, c, Vector3(s * 0.35, surface(0.35, z1), z1), Vector3(0, surface(0, z1), z1), Z, LINER)

## A field of louvres
func _bonnet4() -> void:
	var z1 := cowl() - 0.26
	var z0 := maxf(-length + 0.42, z1 - 0.56)
	for s in [-1.0, 1.0]:
		for i in 7:
			var z := lerpf(z0, z1, i / 6.0)
			lid(s, [0.05, z, 0.27, z, 0.27, z + 0.018, 0.05, z + 0.018], 0.010, LINER, MATTE, 2)
			lid(s, [0.05, z + 0.018, 0.27, z + 0.018, 0.27, z + 0.050, 0.05, z + 0.050], 0.018, WHITE, COAT, 2)


func _roof_at(x: float, z: float) -> float:
	return cabin_height(z) - design.get("dome", 0.028) * pow(absf(x) / roof_half(z), 2.0)

## Woven carbon panel
func _roof1() -> void:
	if not design.has("roof"): return
	var z0: float = design.glass[0] + 0.05
	var z1: float = design.glass[1] - 0.05
	var steps := maxi(3, roundi((z1 - z0) / 0.25))
	for i in steps:
		var a := lerpf(z0, z1, float(i) / steps)
		var b := lerpf(z0, z1, float(i + 1) / steps)
		for k in 4:
			var u := lerpf(-0.88, 0.88, k / 4.0)
			var v := lerpf(-0.88, 0.88, (k + 1) / 4.0)
			var q: Array[Vector3] = []
			for p in [[u, a], [v, a], [v, b], [u, b]]:
				var x: float = p[0] * roof_half(p[1])
				q.append(Vector3(x, _roof_at(x, p[1]) + 0.012, p[1]))
			quad(q[0], q[1], q[2], q[3], Y, CARBON if (i + k) % 2 == 0 else Color("222834"), METAL)

func _roof2() -> void:
	if not design.has("roof"): return
	var z: float = lerpf(design.glass[0], design.glass[1], 0.18)
	scoop(z, z + minf(0.45, (design.glass[1] - design.glass[0]) * 0.6), 0.17, 0.085, _roof_at)

## Rack with a duffel box
func _roof3() -> void:
	if not design.has("roof"): return
	var z0: float = design.glass[0] + 0.12
	var z1: float = design.glass[1] - 0.05
	var w := roof_half((z0 + z1) * 0.5) * 0.86
	var y := maxf(_roof_at(0, z0), maxf(_roof_at(0, z1), _roof_at(0, (z0 + z1) * 0.5))) + 0.065
	for z in [z0, (z0 + z1) * 0.5, z1]:
		box(Vector3(0, y, z), Vector3(w * 2.0, 0.022, 0.045), ALLOY, METAL)
		for s in [-1.0, 1.0]:
			var ground := _roof_at(w * 0.96, z)
			box(Vector3(s * w * 0.96, (y + ground) * 0.5, z), Vector3(0.035, y - ground + 0.02, 0.05), INK)
	box(Vector3(w * 0.36, y + 0.09, (z0 + z1) * 0.5), Vector3(w * 0.74, 0.16, (z1 - z0) * 0.92), INK)
	box(Vector3(w * 0.36, y + 0.175, (z0 + z1) * 0.5), Vector3(w * 0.62, 0.02, (z1 - z0) * 0.80), CARBON)

func _roof4() -> void:
	if not design.has("roof"): return
	var z: float = design.glass[0] + 0.10
	var w := roof_half(z) * 0.80
	var y := _roof_at(0, z) + 0.075
	box(Vector3(0, y, z), Vector3(w * 2.0, 0.075, 0.075), INK)
	for s in [-1.0, 1.0]: box(Vector3(s * w * 0.9, y - 0.05, z), Vector3(0.03, 0.09, 0.05), INK)
	zone = LAMPS
	for i in 7: box(Vector3(lerpf(-w, w, (i + 0.5) / 7.0), y, z - 0.040), Vector3(w * 0.245, 0.050, 0.008), Color("fff3c4"), HEAD)
	zone = 0.0


func _tail_height(z: float) -> float:
	return surface(0.0, z)

## Ducktail
func _spoiler1() -> void:
	if on_roof():
		var z: float = design.glass[1] + 0.05
		aerofoil(Vector3(0, cabin_height(z) - 0.01, z), roof_half(z) * 0.96, 0.24, WHITE, COAT, 0.0, 0.0, -0.10)
		return
	var z0 := length - 0.36
	var w := half(length - 0.15) * 0.86
	for s in [-1.0, 1.0]:
		var last: Array[Vector3] = []
		for i in 5:
			var x := w * i / 4.0
			var fall := 1.0 - 0.45 * pow(i / 4.0, 3.0)
			var a := Vector3(s * x, surface(x, z0) + 0.004, z0)
			var edge := face(1.0, x, surface(x, length - 0.05), 0.0)
			var b := Vector3(s * x, edge.y + 0.115 * fall, edge.z - 0.02)
			var c := Vector3(s * x, edge.y - 0.03, edge.z + 0.004)
			var now: Array[Vector3] = [a, b, c]
			if not last.is_empty():
				quad(last[0], now[0], now[1], last[1], Vector3(0, 1, -0.3), WHITE, COAT)
				quad(last[1], now[1], now[2], last[2], Z, WHITE, COAT)
				strip(last[1] + Y * 0.004, now[1] + Y * 0.004, 0.012, Y, CARBON)
			last = now
		tri(last[0], last[1], last[2], X * s, WHITE, COAT)

func _perch() -> Array:
	# Where a wing stands: height, position and half width.
	if on_roof():
		var z: float = design.glass[1] - 0.02
		return [cabin_height(z), z, roof_half(z)]
	var z := length - 0.24
	return [_tail_height(z), z, half(z)]

## Street wing
func _spoiler2() -> void:
	var at := _perch()
	var up := 0.12 if on_roof() else 0.17
	aerofoil(Vector3(0, at[0] + up, at[1] + 0.06), at[2] * 0.90, 0.25, WHITE, COAT, up + 0.02, 0.09, 0.10)

## Tall race wing
func _spoiler3() -> void:
	var at := _perch()
	var up := 0.20 if on_roof() else 0.33
	aerofoil(Vector3(0, at[0] + up, at[1] + 0.08), minf(at[2] * 1.02, 0.98), 0.32, CARBON, MATTE, up + 0.02, 0.25, 0.15)
	zone = SECOND
	for s in [-1.0, 1.0]: box(Vector3(s * (minf(at[2] * 1.02, 0.98) + 0.012), at[0] + up + 0.02, at[1] + 0.10), Vector3(0.004, 0.06, 0.30), WHITE, COAT, Basis(X, 0.15))
	zone = 0.0

## Twin element on swan necks
func _spoiler4() -> void:
	var at := _perch()
	var up := 0.24 if on_roof() else 0.37
	var w := minf(at[2] * 1.02, 0.98)
	var p := Vector3(0, at[0] + up, at[1] + 0.06)
	aerofoil(p, w, 0.30, CARBON, MATTE, 0.0, 0.27, 0.12)
	aerofoil(p + Vector3(0, 0.075, 0.17), w, 0.13, CARBON, MATTE, 0.0, 0.0, 0.42)
	for s in [-1.0, 1.0]:
		var foot := Vector3(s * w * 0.45, at[0] - 0.01, at[1] - 0.12)
		var knee := foot + Vector3(0, up + 0.09, -0.02)
		strip(foot, knee, 0.075, X * s, CARBON)
		strip(knee, p + Vector3(s * w * 0.45, 0.04, 0.02), 0.075, X * s, CARBON)
		strip(knee, p + Vector3(s * w * 0.45, 0.04, 0.02), 0.020, Y, CARBON)


func _wide1() -> void:
	for s in [-1.0, 1.0]:
		for axle in [front, rear]: arch_lip(s, axle, 0.11, 0.048, WHITE, COAT)

## Riveted over-fenders
func _wide2() -> void:
	for s in [-1.0, 1.0]:
		for axle: float in [front, rear]:
			arch_lip(s, axle, 0.10, 0.060, CARBON, MATTE)
			for i in 9:
				var t := lerpf(0.10, 0.90, i / 8.0) * PI
				var y := radius + (opening + 0.078) * sin(t)
				var p := side(s, axle - (opening + 0.078) * cos(t), minf(y, shoulder(axle) - 0.02), 0.052)
				ring(p, Y, Z, 0.0, 0.011, X * s, STEEL, METAL, 6)


func _pipe_height() -> float:
	return floor_at(length) + 0.115

func _exhaust1() -> void:
	for s in [-1.0, 1.0]: pipe(s, half(length) * 0.52, _pipe_height(), 0.062, 1.0, 0.12)

func _exhaust2() -> void:
	for s in [-1.0, 1.0]:
		for x in [-0.062, 0.062]: pipe(s, half(length) * 0.54 + x, _pipe_height(), 0.050, 1.0, 0.12)

func _exhaust3() -> void:
	for s in [-1.0, 1.0]: pipe(s, 0.075, _pipe_height() + 0.01, 0.058, 1.0, 0.13)

## Side-exit cannons in heat-blued titanium
func _exhaust4() -> void:
	for s in [-1.0, 1.0]: pipe(s, half(length) * 0.60, _pipe_height() + 0.01, 0.080, 1.0, 0.18, TITANIUM)


func _plates(text: String) -> void:
	if old:
		_tag(text, old._f(1, 1, 0.0, 0.445, 0.084), 0.515, 0.176, 1.0)
		return
	var id: String = design.id
	if map: Fleet.plates[id] = Imported.DATA[model].plates
	if not Fleet.plates.has(id): Fleet.new(model - Designs.FIRST, true).construct(false)
	for p: Array in Fleet.plates.get(id, []):
		_tag(text, face(p[3], p[1], p[0], 0.036 + p[4]), p[2], 0.128, p[3])

func _tag(text: String, p: Vector3, wide: float, high: float, end: float) -> void:
	box(p, Vector3(wide, high, 0.012), INK)
	box(p + Z * end * 0.007, Vector3(wide - 0.018, high - 0.018, 0.006), Color("e9ecef"), METAL)
	letters(text, p + Z * end * 0.012, X * end, Y, minf(wide * 0.86, text.length() * high * 0.60), high * 0.56, INK, MATTE, 0.22)


## Race numbers on both doors and the bonnet, following the metal underneath.
func _numbers(text: String, on_bonnet: bool) -> void:
	var z := lerpf(cowl(), deck(), 0.42) if design.has("roof") else -0.62
	z = clampf(z, front + opening + 0.30, rear - opening - 0.30)
	var high := shoulder(z) - rounding
	var low := floor_at(z) + 0.07
	var r := minf(0.21, (high - low) * 0.46)
	var y := (high + low) * 0.5 + 0.02
	for s in [-1.0, 1.0]:
		_roundel(text, r, func(u, v, lift): return side(s, z - s * u, y + v, 0.020 + lift), X * s)
	if not on_bonnet: return
	var at := lerpf(-length, cowl(), 0.52)
	_roundel(text, minf(r, 0.19), func(u, v, lift): return top(-u, at + v, 0.014 + lift), Y)

func _roundel(text: String, r: float, place: Callable, outward: Vector3) -> void:
	var steps := 20
	for i in steps:
		var a := i * TAU / steps
		var b := (i + 1) * TAU / steps
		for k in 2:
			var inner := r * k * 0.5
			var outer := r * (k + 1) * 0.5
			quad(place.call(inner * cos(a), inner * sin(a), 0.0), place.call(outer * cos(a), outer * sin(a), 0.0),
				place.call(outer * cos(b), outer * sin(b), 0.0), place.call(inner * cos(b), inner * sin(b), 0.0), outward, Color("f4f4ee"))
	var high := r * 0.95
	var dx := minf(high * 0.62, r * 1.25 / (text.length() * 1.4 - 0.4))
	for i in text.length():
		var ox := (i - (text.length() - 1) * 0.5) * 1.4 * dx - dx * 0.5
		for path: String in STROKES.get(text[i], "").split(" "):
			for j in range(1, path.length()):
				var m := int(path[j - 1])
				var n := int(path[j])
				var a := Vector2(ox + (m % 3) * dx * 0.5, high * 0.5 - floorf(m / 3.0) * high * 0.5)
				var b := Vector2(ox + (n % 3) * dx * 0.5, high * 0.5 - floorf(n / 3.0) * high * 0.5)
				var t := (b - a).normalized().orthogonal() * high * 0.085
				quad(place.call(a.x + t.x, a.y + t.y, 0.005), place.call(a.x - t.x, a.y - t.y, 0.005),
					place.call(b.x - t.x, b.y - t.y, 0.005), place.call(b.x + t.x, b.y + t.y, 0.005), outward, INK)
