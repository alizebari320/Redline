extends Control
## The round instrument: revs on a ring of segments with this engine's own red line,
## speed in the middle and the gear in the gap below. Two layers save work on phones.
## The face with its numbers is drawn once per car and size; the hand, the digits and
## the gear only when one of them reads differently.

const STEPS := 54 # segments over three quarters of a turn
const START := PI * 0.75
const SWEEP := PI * 1.5
const LONG := 1000.0 # revs per number

var faces := 0 # redraws since the start, for tests and benchmarks
var turns := 0

var _hud
var _face := Control.new()
var _center := Vector2.ZERO # in the design space of the HUD
var _radius := 100.0
var _place := [] # what the face was drawn for
var _read := [] # what the hand was drawn for
var _top := 9000.0
var _red_from := 7000.0
var _ring := PackedVector2Array() # from the inside to the outside of each segment
var _first_red := STEPS


func setup(hud) -> void:
	_hud = hud
	for layer: Control in [self, _face]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.show_behind_parent = true
	_face.draw.connect(_draw_face)
	add_child(_face)
	_read.resize(13)


## The last number on the dial: always just above the red line.
static func limit(redline: float) -> float:
	return ceilf(redline * 1.08 / LONG) * LONG


## Called by the HUD with the centre and the radius in its own units.
func update(center: Vector2, radius: float, state: Dictionary, force := false) -> void:
	var redline := maxf(1000.0, float(state.get("redline", 7600.0)))
	if force or _stale(center, radius, redline, state):
		_center = center
		_radius = radius
		_top = limit(redline)
		_red_from = redline * 0.93
		_place = [center, radius, redline, _hud._scale, _hud._base, _hud.red, _hud.shade, state.get("mph", false), state.get("electric", false), _hud.Badini.enabled]
		_ring.clear()
		_first_red = STEPS
		for i in STEPS:
			var hot := _top * (i + 0.5) / STEPS >= _red_from
			if hot: _first_red = mini(_first_red, i)
			var way := Vector2.from_angle(START + SWEEP * (i + 0.5) / STEPS)
			_ring.append(way * radius * (0.80 if hot else 0.85))
			_ring.append(way * radius * 0.965)
		_face.queue_redraw()
		force = true
	var rpm := clampf(float(state.get("rpm", 0.0)), 0.0, _top)
	var mph := bool(state.get("mph", false))
	var gear := int(state.get("gear", 0))
	var manual := int(state.get("gearbox", 0)) > 0
	var full: bool = gear > 0 and not state.get("electric", false) and (state.get("limiter", false) or manual and rpm > redline * 0.94)
	force = _reads(0, roundi(270.0 * rpm / _top)) or force
	force = _reads(1, clampi(roundi(float(state.get("speed", 0.0)) * (0.621371 if mph else 1.0)), 0, 999)) or force
	force = _reads(2, gear) or force
	force = _reads(3, bool(state.get("boosting", false))) or force
	force = _reads(4, full) or force
	force = _reads(5, full and _hud._blink(5.0)) or force
	force = _reads(6, manual) or force
	force = _reads(7, roundi(float(state.get("clutch", -0.1)) * 20.0)) or force
	force = _reads(8, roundi(clampf(float(state.get("drift", 0.0)), 0.0, 1.0) * 20.0)) or force
	force = _reads(9, _hud.ice) or force
	force = _reads(10, state.get("automatic", "")) or force
	if force: queue_redraw()


func _stale(center: Vector2, radius: float, redline: float, state: Dictionary) -> bool:
	return _place.is_empty() or _place[0] != center or _place[1] != radius or _place[2] != redline or _place[3] != _hud._scale \
		or _place[4] != _hud._base or _place[5] != _hud.red or _place[6] != _hud.shade or _place[7] != state.get("mph", false) or _place[8] != state.get("electric", false) or _place[9] != _hud.Badini.enabled


func _reads(index: int, value: Variant) -> bool:
	if typeof(_read[index]) == typeof(value) and _read[index] == value: return false
	_read[index] = value
	return true


func _draw_face() -> void:
	if _place.is_empty(): return
	faces += 1
	_hud.pen_to(_face, _center)
	var small := _radius < 85.0
	var r := _radius
	# A dark glass with a darker heart keeps the digits readable on snow and at noon.
	_face.draw_circle(Vector2.ZERO, r, Color(_hud.shade, minf(1.0, _hud.shade.a * 0.84)), true, -1.0, true)
	_face.draw_circle(Vector2.ZERO, r * 0.62, Color(0.01, 0.02, 0.05, 0.42), true, -1.0, true)
	_face.draw_arc(Vector2.ZERO, r, START - 0.06, START + SWEEP + 0.06, 72, Color(0.0, 0.0, 0.0, 0.55), 4.0, true)
	_face.draw_arc(Vector2.ZERO, r, START - 0.06, START + SWEEP + 0.06, 72, Color(_hud.WHITE, 0.62), 1.4, true)
	var wide := r * SWEEP / STEPS * 0.62
	_face.draw_multiline(_ring.slice(0, _first_red * 2), Color(_hud.WHITE, 0.24), wide)
	if _first_red < STEPS:
		_face.draw_multiline(_ring.slice(_first_red * 2), Color(_hud.red, 0.62), wide)
		# The red line itself, so that it does not depend on telling colors apart.
		var way := Vector2.from_angle(START + SWEEP * _red_from / _top)
		_face.draw_line(way * r * 0.74, way * r * 1.0, _hud.WHITE, 2.4, true)
	var numbers := int(_top / LONG)
	var step := 1
	while numbers / step > (5 if small else 10): step += 1
	for n in range(0, numbers + 1, step) if r > 60.0 else []:
		var at := Vector2.from_angle(START + SWEEP * n / numbers) * r * (0.67 if small else 0.69)
		_hud._text(str(n), at.x - 12, at.y + 4.5, 12 if small else 14, _hud.red.lightened(0.25) if n * LONG >= _red_from else _hud.WHITE, true, 24, HORIZONTAL_ALIGNMENT_CENTER)
	if small: _hud._text("MPH" if _place[7] else "KM/H", -28, r * 0.38, 12, _hud.MUTED, false, 56, HORIZONTAL_ALIGNMENT_CENTER)
	else: _hud._text("MPH" if _place[7] else "KM/H", -36, r * 0.36, 14, _hud.MUTED, false, 72, HORIZONTAL_ALIGNMENT_CENTER)
	_hud.pen_back()


func _draw() -> void:
	if _place.is_empty(): return
	turns += 1
	_hud.pen_to(self, _center)
	var r := _radius
	var small := r < 85.0
	var share: float = _read[0] / 270.0
	var full: bool = _read[4]
	var lit := roundi(share * STEPS)
	var wide := r * SWEEP / STEPS * 0.62
	var accent: Color = _hud.gold if _read[3] else _hud.ice
	if full and _read[5]: # the whole ring calls for the next gear
		draw_arc(Vector2.ZERO, r * 1.0, START - 0.06, START + SWEEP + 0.06, 72, _hud.red, 5.0, true)
	if lit > 0: draw_multiline(_ring.slice(0, mini(lit, _first_red) * 2), accent, wide)
	if lit > _first_red: draw_multiline(_ring.slice(_first_red * 2, lit * 2), _hud.red, wide)
	var way := Vector2.from_angle(START + SWEEP * share)
	draw_line(way * r * 0.56, way * r * 1.01, Color(0.0, 0.0, 0.0, 0.6), 6.0, true)
	draw_line(way * r * 0.57, way * r * 1.0, _hud.WHITE, 3.0, true)
	_hud._text(str(_read[1]), -r * 0.52, r * 0.17, int(r * (0.52 if small else 0.50)), _hud.WHITE, true, r * 1.04, HORIZONTAL_ALIGNMENT_CENTER)
	# Gear in a slanted plate that closes the ring.
	var gear: int = _read[2]
	var half := r * (0.23 if small else 0.22)
	var y := r * 0.80
	_hud._bar(-half - 2, y - half * 0.86, half * 2.0, half * 1.72, 5, _hud.red if full else accent)
	_hud._text("R" if gear < 0 else ("N" if gear == 0 else str(gear)), -half, y + half * 0.56, int(half * 1.55), _hud.WHITE if full else _hud.INK, true, half * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
	if _read[7] >= 0:
		var press: float = half * 1.72 * _read[7] / 20.0
		_hud._bar(half + 9, y - half * 0.86, 5, half * 1.72, 0, Color(_hud.WHITE, 0.25))
		_hud._bar(half + 9, y + half * 0.86 - press, 5, press, 0, _hud.WHITE)
	if full:
		_hud._text("SHIFT UP" if _read[6] else "LIMIT", -r * 0.40, -r * 0.30, 13 if small else 16, _hud.WHITE, true, r * 0.80, HORIZONTAL_ALIGNMENT_CENTER)
	elif _read[8] > 1:
		_hud._text("DRIFT", -r * 0.40, -r * 0.34, 13 if small else 16, _hud.gold, true, r * 0.80, HORIZONTAL_ALIGNMENT_CENTER)
		_hud._bar(-r * 0.26, -r * 0.30, r * 0.52, 4, 1, Color(_hud.WHITE, 0.28))
		_hud._bar(-r * 0.26, -r * 0.30, r * 0.52 * _read[8] / 20.0, 4, 1, _hud.gold)
	_hud.pen_back()
