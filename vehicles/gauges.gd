extends Control
## Instrument cluster (left 512 x 224) and centre screen (right 256 x 224) of the
## cockpit. Drawn into a small viewport; see vehicles/cockpit.gd.

const Badini = preload("res://core/badini.gd")
const CLUSTER := Vector2(512, 224)
const SCREEN := Rect2(512, 0, 256, 224)
const WARN := Color("ff4a3d")
const OK := Color("44e08a")
const AMBER := Color("ffb02e")
const BLUE := Color("4aa8ff")

var look := {} # style, accent, face, ink
var state := {}

var _bold: Font
var _wide: Font
var _roads


func setup(style: Dictionary, roads) -> void:
	look = style
	_roads = roads
	size = Vector2(768, 224)
	_bold = load("res://fonts/barlowcondensed/BarlowCondensed-ExtraBoldItalic.ttf")
	_wide = load("res://fonts/barlow/Barlow-Bold.ttf")
	Badini.support(_bold)
	Badini.support(_wide)
	mouse_filter = MOUSE_FILTER_IGNORE


func show_state(values: Dictionary) -> void:
	state = values
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("05070b"))
	if state.is_empty():
		return
	match look.gauges:
		"twin": _twin()
		"tach": _tach()
		"bar": _bar()
		_: _wide_panel()
	_tellblock()
	_center_screen()


func _text(at: Vector2, text: String, height: int, tint: Color, align: int = 0, font: Font = null) -> void:
	var face := font if font else _bold
	text = Badini.localize(text)
	var width := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	draw_string(face, at - Vector2(width * [0.0, 0.5, 1.0][align], 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)


## A round instrument. share runs 0..1 over 270 degrees, starting at the lower left.
func _dial(c: Vector2, r: float, share: float, marks: int, labels: Array, red: float, needle: Color) -> void:
	var a0 := PI * 0.75
	var sweep := PI * 1.5
	draw_circle(c, r, look.face)
	draw_arc(c, r, 0, TAU, 64, look.ink.lerp(look.face, 0.45), 3.0, true)
	if red < 1.0:
		draw_arc(c, r - 8, a0 + sweep * red, a0 + sweep, 24, WARN, 5.0, true)
	for i in marks * 2 + 1:
		var way := Vector2.from_angle(a0 + sweep * i / (marks * 2.0))
		var major := i % 2 == 0
		draw_line(c + way * (r - 5), c + way * (r - (17 if major else 11)), look.ink, 3.0 if major else 1.5, true)
		if major and i / 2 < labels.size() and labels[i / 2] != "":
			_text(c + way * (r - 30) + Vector2(0, 7), labels[i / 2], 20, look.ink, 1)
	var way := Vector2.from_angle(a0 + sweep * clampf(share, 0.0, 1.03))
	draw_line(c - way * 12, c + way * (r - 12), needle, 5.0, true)
	draw_circle(c, 11, Color("15181f"))
	draw_circle(c, 5, needle)


func _speed_labels(top: float, count: int) -> Array:
	var out := []
	for i in count + 1: out.append(str(roundi(top * i / count)) if i % 2 == 0 else "")
	return out


func _twin() -> void:
	var red: float = state.redline
	var top: float = state.dial
	_dial(Vector2(118, 116), 100, state.rpm / 9000.0, 9, ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"], red / 9000.0, look.accent)
	_dial(Vector2(394, 116), 100, state.speed / top, 8, _speed_labels(top, 8), 1.0, look.accent)
	_text(Vector2(118, 168), "x1000", 15, look.ink, 1)
	_text(Vector2(394, 168), state.unit, 15, look.ink, 1)
	_gear(Vector2(256, 104), 78)
	_text(Vector2(256, 140), str(roundi(state.speed)), 34, look.ink, 1)
	_small(Vector2(206, 158), 100)


func _tach() -> void:
	_dial(Vector2(256, 112), 108, state.rpm / 9000.0, 9, ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"], state.redline / 9000.0, look.accent)
	_gear(Vector2(256, 186), 50)
	_text(Vector2(112, 96), str(roundi(state.speed)), 78, look.ink, 1)
	_text(Vector2(112, 120), state.unit, 18, look.accent, 1)
	_small(Vector2(384, 50), 112)
	# Shift lamps.
	for i in 6:
		var on: bool = state.rpm > state.redline * (0.72 + 0.045 * i)
		draw_circle(Vector2(150 + i * 42.4, 9), 6, (OK if i < 2 else (AMBER if i < 4 else WARN)) if on else Color("1b2029"))


func _bar() -> void:
	var share: float = state.rpm / 9000.0
	for i in 45:
		var t := i / 45.0
		var lift := 20.0 + 48.0 * smoothstep(0.0, 0.7, t)
		var hot: bool = t >= state.redline / 9000.0
		var tint: Color = WARN if hot else (look.accent as Color).lerp(Color.WHITE, t * 0.5)
		draw_rect(Rect2(20 + i * 10.6, 92 - lift, 7.6, lift), tint if t <= share else Color(tint, 0.13))
	for i in range(1, 10):
		_text(Vector2(20 + i * 53, 112), str(i), 17, look.ink, 1)
	_text(Vector2(300, 200), str(roundi(state.speed)), 96, look.ink, 1)
	_text(Vector2(392, 198), state.unit, 20, look.accent, 0)
	_gear(Vector2(76, 198), 88)
	_small(Vector2(130, 140), 92)


func _wide_panel() -> void:
	var c := Vector2(256, 150)
	for i in 60:
		var t := i / 59.0
		var way := Vector2.from_angle(PI + PI * t)
		var on: bool = t <= state.rpm / 9000.0
		var tint: Color = WARN if t >= state.redline / 9000.0 else look.accent
		draw_line(c + way * 104, c + way * 128, tint if on else Color(tint, 0.14), 5.0, true)
	_text(Vector2(256, 146), str(roundi(state.speed)), 88, look.ink, 1)
	_text(Vector2(256, 168), state.unit, 18, look.accent, 1)
	_gear(Vector2(256, 212), 46)
	_level(Rect2(28, 60, 74, 10), "FUEL", state.fuel, WARN if state.low_fuel else BLUE)
	_level(Rect2(28, 100, 74, 10), "TEMP", state.temp, OK if state.temp < 0.75 else WARN)
	_nitro(Vector2(410, 60))
	_text(Vector2(447, 112), "%.1f g" % state.g, 26, look.ink, 1)


func _gear(at: Vector2, height: int) -> void:
	var text: String = "R" if state.gear < 0 else ("N" if state.gear == 0 else str(state.gear))
	var up: bool = state.rpm > state.redline * 0.93
	_text(at, text, height, WARN if up else look.ink, 1)


func _small(at: Vector2, width: float) -> void:
	_level(Rect2(at.x, at.y + 12, width, 8), "FUEL", state.fuel, WARN if state.low_fuel else BLUE)
	_nitro(at + Vector2(0, 36))
	if at.y < 150.0 and state.temp >= 0.0:
		_level(Rect2(at.x, at.y + 60, width, 8), "TEMP", state.temp, OK if state.temp < 0.75 else WARN)


func _nitro(at: Vector2) -> void:
	_text(at - Vector2(0, 3), "NITRO", 13, look.ink, 0, _wide)
	_text(at + Vector2(0, 9), "ACTIVE" if state.boosting else "UNLIMITED", 15, OK if state.boosting else look.accent)


func _level(box: Rect2, label: String, share: float, tint: Color) -> void:
	_text(box.position - Vector2(0, 3), label, 13, look.ink, 0, _wide)
	draw_rect(box, Color("1c222c"))
	if share >= 0.0: draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(share, 0, 1), box.size.y)), tint)
	else: draw_rect(Rect2(box.position, box.size), Color(tint, 0.35)) # not simulated: always full


## Warning lamps along the bottom edge and signal arrows at the top.
func _tellblock() -> void:
	for side: float in [-1.0, 1.0]:
		var on: bool = state.lit and (state.signals == int(side) or state.signals == 2)
		var c := Vector2(256 + side * 236, 16)
		draw_colored_polygon(PackedVector2Array([c + Vector2(side * 12, 0), c + Vector2(-side * 2, -11), c + Vector2(-side * 2, -4),
			c + Vector2(-side * 12, -4), c + Vector2(-side * 12, 4), c + Vector2(-side * 2, 4), c + Vector2(-side * 2, 11)]), OK if on else Color("14201a"))
	var lamps := [["ENG", state.engine_warning, AMBER], ["HOT", state.temp > 0.78, WARN], ["TIRE", state.flat, AMBER], ["FUEL", state.low_fuel, AMBER],
		["ABS", state.abs_off, AMBER], ["TC", state.tc_off, AMBER], ["BRAKE", state.handbrake, WARN], ["BEAM", state.high, BLUE], ["LAMP", state.lamps, OK]]
	var x := 14.0
	for lamp: Array in lamps:
		if lamp[1]:
			_text(Vector2(x, 219), lamp[0], 15, lamp[2], 0, _wide)
		x += 53.0


func _center_screen() -> void:
	var o := SCREEN.position
	var back := Color("0b1220")
	draw_rect(SCREEN, back)
	# Heading-up map of the streets around the car.
	var c := o + Vector2(128, 132)
	var spin := Transform2D(state.yaw, Vector2.ZERO)
	var scale_to := 0.52
	for e: Vector2i in _roads.edges:
		var a: Vector2 = _roads.nodes[e.x] - state.pos
		var b: Vector2 = _roads.nodes[e.y] - state.pos
		if minf(a.length_squared(), b.length_squared()) > 330.0 * 330.0:
			continue
		_clip_line(c, spin * a * scale_to, spin * b * scale_to, Color("3b4a66"), 7.0)
	var route: PackedVector2Array = state.route
	for i in range(1, mini(route.size(), 14)):
		_clip_line(c, spin * (route[i - 1] - state.pos) * scale_to, spin * (route[i] - state.pos) * scale_to, look.accent, 4.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -11), c + Vector2(8, 9), c + Vector2(0, 5), c + Vector2(-8, 9)]), Color.WHITE)
	draw_rect(Rect2(o, Vector2(256, 34)), Color("060a12"))
	_text(o + Vector2(10, 24), state.clock, 22, Color.WHITE)
	_text(o + Vector2(246, 24), state.note, 18, look.accent, 2)
	draw_rect(Rect2(o + Vector2(0, 196), Vector2(256, 28)), Color("060a12"))
	_text(o + Vector2(128, 216), state.place, 19, Color("c8d4e6"), 1)


func _clip_line(c: Vector2, a: Vector2, b: Vector2, tint: Color, width: float) -> void:
	# Liang-Barsky against the map window.
	var low := Vector2(-128, -98)
	var high := Vector2(128, 64)
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		if absf(d[axis]) < 0.001:
			if a[axis] < low[axis] or a[axis] > high[axis]: return
			continue
		var p := (low[axis] - a[axis]) / d[axis]
		var q := (high[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(p, q))
		t1 = minf(t1, maxf(p, q))
	if t0 < t1:
		draw_line(c + a + d * t0, c + a + d * t1, tint, width)
