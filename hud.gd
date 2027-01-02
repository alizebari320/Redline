extends Control
## Drive overlay. Everything is drawn in a 1280 x 720 design space; wide and
## tall viewports get extra room between the instruments, never cropped edges.
## Three layers keep it cheap. This node draws words, meters and warnings, and only
## again when one of them changes. _live has what moves all the time: the minimap, the
## next turn and the clock. ui/speedometer.gd looks after itself.

const Badini = preload("res://core/badini.gd")
const Registry = preload("res://missions/registry.gd")
const Drivers = preload("res://missions/drivers.gd")
const MapArt = preload("res://ui/map_art.gd")
const Platform = preload("res://mobile/platform.gd")
const Speedometer = preload("res://ui/speedometer.gd")
const WHITE = Color("f4f9ff")
const MUTED = Color("c5d3e3")
## Accents for each color setting: standard, red-green safe, blue-yellow safe.
const ACCENTS = {
	"red": [Color("ff4839"), Color("ff9a3c"), Color("ff4b3e")],
	"ice": [Color("72f7fa"), Color("63b3ff"), Color("8ff0a4")],
	"gold": [Color("ffcd72"), Color("fff0a8"), Color("ffa3d1")],
	"silver": [Color("d3dde8"), Color("d3dde8"), Color("d3dde8")],
	"bronze": [Color("d08a57"), Color("c09a70"), Color("d08a57")],
}
const INK = Color("0a1224")
const MARGIN = 32.0
const RADIUS = 96.0
const RADAR_RIM = RADIUS + 4.0
# Seven-segment order: top, upper right, lower right, bottom, lower left,
# upper left, middle. The polygons have a built-in 10-degree forward lean.
const MASKS = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]

## Entries that change all the time and belong to the other layers.
const MOVING = {"pos": 1, "yaw": 1, "speed": 1, "rpm": 1, "gear": 1, "nitro": 1, "drift": 1, "boosting": 1, "limiter": 1, "clutch": 1,
	"clock": 1, "info": 1, "target": 1, "route": 1, "traffic": 1, "cops": 1, "rivals": 1, "places": 1, "hideouts": 1, "roadblocks": 1,
	"helicopter": 1, "search_center": 1, "search_radius": 1, "district": 1, "notice_time": 1, "gearbox": 1, "redline": 1,
	"police_notice": 1, "escape_progress": 1, "capture_progress": 1}
const GAPS_HOLD := 0.5 # seconds a list of gaps stays, or a race would redraw everything in every picture
const DIAL = 104.0 # radius of the speedometer on a desktop
const TOUCH_DIAL = 70.0
const OWN_CAR = 108.0 # half the width the player's own car may fill at the bottom
const INSIDE_DIAL = 46.0 # the car has dials of its own, which must stay in view

## While set, drawn texts are recorded as [text, rect] in the design space.
var audit = null
var red: Color = ACCENTS.red[0]
var ice: Color = ACCENTS.ice[0]
var gold: Color = ACCENTS.gold[0]
var shade = Color(0.012, 0.025, 0.06, 0.76)

var _state: Dictionary = {}
var _roads
var _detail = 1 # 0 essential, 1 standard, 2 full
var _time = 0.0
var _at = Vector2.ZERO
var _center_y = 0.0
var _bold: Font = preload("res://fonts/barlow/Barlow-Bold.ttf")
var _italic: Font = preload("res://fonts/barlow/Barlow-BlackItalic.ttf")
var _fade: GradientTexture2D
var _segments: Array[PackedVector2Array] = []
var _streets = PackedVector2Array()
var _scale = 1.0
var _view = Vector2(1280.0, 720.0)
# Actual circle drawn on the canvas, after safe-area and touch layout adjustments.
var minimap_center := Vector2.INF
var _minimap_radius := 0.0
var _map_center = Vector2.ZERO
var _map_zoom = 0.35
var _heading = 0.0
var _empty = PackedVector2Array()
var _nothing = {}
var _base = Vector2.ZERO # corner of the safe area in pixels
var _shift = Vector2.ZERO # how far the current block moved from its usual place
var _grow = 1.0
# Driving by touch: every block looks for room beside the buttons.
var _touch = false
var _taken: Array[Rect2] = []
var _spots = {} # block: [wanted, taken, found]
var _heights = {} # block: height when it was last drawn
var words := 0 # redraws of this layer, for tests and benchmarks
var dial := Speedometer.new()
var _live := Control.new()
var _pen: CanvasItem = self # the layer that is being drawn
var _shown := 0 # fingerprint of everything in this layer
var _again := true # something moves by itself or has not settled yet
var _blinks := false
var _dial_at := Vector2.ZERO
var _readings: Array = [] # condition of the car, for the touch speedometer
var _wheels_shown := false
var _gaps: Array = [] # the standings as they are shown
var _gaps_at := -1.0
var _nobody: Array = []
var _map_shift := Vector2.ZERO
var _turn_shift := Vector2.ZERO
var _clock_at := Vector2.INF
var _info_at := Vector2.INF
var _info_room := 0.0


func setup(roads) -> void:
	Badini.support(_bold)
	Badini.support(_italic)
	_roads = roads
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade = GradientTexture2D.new()
	_fade.width = 256
	_fade.height = 160
	_fade.fill = GradientTexture2D.FILL_RADIAL
	_fade.fill_from = Vector2(0, 0)
	_fade.fill_to = Vector2(1, 0)
	_fade.gradient = Gradient.new()
	_fade.gradient.offsets = PackedFloat32Array([0.0, 0.52, 0.76, 1.0])
	_fade.gradient.colors = PackedColorArray([Color(INK, 0.86), Color(INK, 0.65), Color(INK, 0.45), Color(INK, 0.0)])
	_make_segments()
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_live.draw.connect(_draw_live)
	add_child(_live)
	dial.setup(self)
	add_child(dial)
	# Cache endpoint pairs once. The grid and winding pass can share the
	# same graph, so only append a separate mountain polyline when needed.
	_streets.clear()
	var has_pass = false
	var nodes: Array = roads.nodes
	for edge: Vector2i in roads.edges:
		var a: Vector2 = nodes[edge.x]
		var b: Vector2 = nodes[edge.y]
		_streets.append(a)
		_streets.append(b)
		has_pass = has_pass or a.y < -481.0 or b.y < -481.0
	if not has_pass:
		var pass_points: PackedVector2Array = roads.mountain
		for i in range(1, pass_points.size()):
			_streets.append(pass_points[i - 1])
			_streets.append(pass_points[i])
	queue_redraw()


func update_hud(d: Dictionary) -> void:
	_state = d
	_detail = d.get("detail", 1)
	var palette = clampi(d.get("palette", 0), 0, 2)
	red = ACCENTS.red[palette]
	ice = ACCENTS.ice[palette]
	gold = ACCENTS.gold[palette]
	shade = Color(0.012, 0.025, 0.06, 0.95 if d.get("contrast", false) else 0.76)
	_time = Time.get_ticks_msec() * 0.001
	var all: bool = audit != null
	if not all: _hold_gaps(d)
	var now := _fingerprint(d)
	if all: audit.clear()
	if all or _again or now != _shown:
		_shown = now
		queue_redraw()
	_live.queue_redraw()
	if words > 0: dial.update(_dial_at, _touch_dial() if _touch else DIAL, d, all)


## The gaps to the rivals change all the time. Nobody reads them faster than twice a
## second, but a new order is shown at once.
func _hold_gaps(d: Dictionary) -> void:
	var rows: Array = d.get("standings", _nobody)
	var same := rows.size() == _gaps.size() and _time - _gaps_at < GAPS_HOLD and _time >= _gaps_at
	if same:
		for i in rows.size():
			if rows[i][0] != _gaps[i][0] or (absf(rows[i][3]) > 900.0) != (absf(_gaps[i][3]) > 900.0):
				same = false
				break
	if same:
		if not rows.is_empty(): d.standings = _gaps
	else:
		_gaps = rows
		_gaps_at = _time


## One number for everything this layer shows, without creating any objects.
func _fingerprint(d: Dictionary) -> int:
	var h := 18 if Badini.enabled else 17
	for key: Variant in d:
		if not MOVING.has(key): h = _mix(h, d[key])
	h = _mix(h, (d.get("target", Vector2.INF) as Vector2).is_finite())
	h = _mix(h, str(d.get("info", "")).is_empty())
	for bar: String in ["police_notice", "escape_progress", "capture_progress"]:
		h = _mix(h, ceili(float(d.get(bar, 0.0)) * 25.0))
	if _blinks: h = _mix(h, int(_time * 10.0))
	if d.get("countdown", 0.0) > 0.0 or (not d.get("notice", _nothing).is_empty() and float(d.get("notice_time", 1.0)) < 0.3): h = _mix(h, _time)
	return h


# Figures are shown in whole percent or tenths, so smaller changes do not count.
static func _mix(h: int, value: Variant) -> int:
	match typeof(value):
		TYPE_FLOAT:
			return (h * 31 + (int(value * 100.0) if absf(value) < 1e9 else 1)) & 0x7fffffffffff
		TYPE_ARRAY:
			for item: Variant in value: h = _mix(h, item)
			return (h * 31 + value.size()) & 0x7fffffffffff
		TYPE_DICTIONARY:
			for key: Variant in value: h = _mix(h, value[key])
			return (h * 31 + value.size()) & 0x7fffffffffff
	return (h * 31 + hash(value)) & 0x7fffffffffff


## Let another layer draw with _text and _bar around a point of the design space.
func pen_to(layer: CanvasItem, center: Vector2) -> void:
	_pen = layer
	_shift = Vector2.ZERO
	_origin(center)


func pen_back() -> void:
	_pen = self


## The pointer is in window pixels, as reported by the touch controls' spots().
func minimap_contains(window_position: Vector2) -> bool:
	if not is_visible_in_tree() or not minimap_center.is_finite():
		return false
	var at := get_viewport().get_final_transform().affine_inverse() * window_position
	return at.distance_to(minimap_center) <= _minimap_radius


## Something that blinks, or stays on when flashing effects are turned off.
func _blink(rate: float = 2.6) -> bool:
	if _pen == self: _blinks = true
	return _state.get("steady", false) or fmod(_time * rate, 1.0) < 0.62


func _tint(role: String) -> Color:
	return {"red": red, "ice": ice, "gold": gold}.get(role, WHITE)


func _medal_tint(medal: int) -> Color:
	return ACCENTS[["silver", "bronze", "silver", "gold"][medal]][clampi(_state.get("palette", 0), 0, 2)] if medal > 0 else MUTED


func _draw() -> void:
	if _state.is_empty() or _bold == null or size.x <= 0.0 or size.y <= 0.0:
		minimap_center = Vector2.INF
		return
	words += 1
	_blinks = false
	_again = false
	_pen = self
	_clock_at = Vector2.INF
	_info_at = Vector2.INF
	var safe = Platform.safe_rect(size) if Platform.mobile() else Rect2(Vector2.ZERO, size)
	_base = safe.position
	_shift = Vector2.ZERO
	_touch = _state.has("occupied")
	_scale = minf(safe.size.x / 1280.0, safe.size.y / 720.0) * _state.get("scale", 1.0)
	if _touch: # a phone is small, and has no room for the largest size
		_scale = minf(safe.size.x / 1280.0, safe.size.y / 720.0) * minf(1.3, 1.15 * _state.get("scale", 1.0))
	_view = safe.size / _scale
	var cut = safe.position / _scale
	var far = (size - safe.end) / _scale
	_corner(Vector2.ZERO, Vector2(490, 182) + cut, Vector2.ONE)
	_corner(Vector2(size.x, 0) / _scale, Vector2(330 + far.x, 185 + cut.y), Vector2(-1, 1))
	if _touch:
		var before: Dictionary = _heights.duplicate()
		_draw_touch()
		_again = before != _heights # the blocks below move on the next draw
		dial.update(_dial_at, _touch_dial(), _state)
		return
	_corner(Vector2(0, size.y) / _scale, Vector2(340 + cut.x, 324 + far.y), Vector2(1, -1))
	_corner(size / _scale, Vector2(435, 302) + far, Vector2(-1, -1))
	_origin(Vector2.ZERO)
	if _state.get("contrast", false):
		_bar(MARGIN - 14, 20, 356, 90, 0, shade)
	var target: Vector2 = _state.get("target", Vector2.INF)
	_map_shift = Vector2.ZERO
	_turn_shift = Vector2.ZERO
	_status()
	_police()
	if _detail > 0:
		_standings()
	_bottom()
	_center_y = 26.0
	if target.is_finite():
		_center_y += 48.0
		if _state.get("guide", ""):
			_pill_line(_state.guide)
	_center()
	if _state.has("limit") and _detail > 0:
		_limit_sign()
	_meters()
	_instruments()
	_announcement()
	dial.update(_dial_at, DIAL, _state)


## What moves with every frame: the map, the way to the next turn and the running clock.
func _draw_live() -> void:
	if _state.is_empty() or words == 0: return
	_pen = _live
	var target: Vector2 = _state.get("target", Vector2.INF)
	var route: PackedVector2Array = _state.get("route", _empty)
	var pos: Vector2 = _state.get("pos", Vector2.ZERO)
	_heading = _state.get("yaw", 0.0)
	_shift = _map_shift
	_radar(pos, target, route)
	_shift = _turn_shift
	_origin(Vector2.ZERO)
	if target.is_finite(): _navigation(pos, target, route)
	_shift = Vector2.ZERO
	_origin(Vector2.ZERO)
	if _clock_at.is_finite():
		var cs = maxi(0, int(float(_state.get("clock", 0.0)) * 100.0))
		_text("%02d:%02d.%02d" % [cs / 6000, cs / 100 % 60, cs % 100], _clock_at.x, _clock_at.y, 20, WHITE, true)
	var info: String = _state.get("info", "")
	if _info_at.is_finite() and not info.is_empty(): _text(info, _info_at.x, _info_at.y, 17, WHITE, false, _info_room)
	_pen = self


# --- Driving by touch -------------------------------------------------------

## Map at the top left, speed at the bottom centre, and everything else as close to
## its usual place as the buttons allow.
func _draw_touch() -> void:
	_taken.clear()
	for area: Rect2 in _state.occupied:
		_taken.append(Rect2((area.position - _base) / _scale, area.size / _scale).grow(5.0))
	var target: Vector2 = _state.get("target", Vector2.INF)
	var mid = _view.x * 0.5
	var limited: bool = _state.has("limit") and _detail > 0
	var map = _place("radar", Rect2(8, 8, 232 if limited else 184, 206))
	var gauge = _place_gauge()
	var column = 146.0
	if _state.get("timer", {}).size(): column = 178.0
	if _state.get("wrong_way", false): column = 210.0
	if _state.get("big", {}).size(): column = 380.0
	if target.is_finite() and _state.get("guide", ""): column = clampf(_bold.get_string_size(Badini.localize(_state.guide), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 36.0, 190.0, 470.0)
	var top = _place("center", Rect2(mid - column * 0.5, 8, column, _heights.get("center", 60.0)))
	var room = clampf(top.position.x - map.end.x - 16.0, 250.0, 420.0) if top.position.y < 100.0 else 380.0
	var status = _place("status", Rect2(map.end.x + 8, 8, room, _heights.get("status", 60.0)))
	var police = _place("police", Rect2(_view.x - 218, 8, 210, _heights.get("police", 32.0)))
	_shift = map.position
	_map_shift = map.position
	if limited: _limit_sign()
	_shift = status.position - Vector2(MARGIN, 26)
	_origin(Vector2.ZERO)
	_heights.status = _status(room) - 26.0
	_shift = Vector2(police.end.x - (_view.x - MARGIN + 10), police.position.y - 22)
	_origin(Vector2.ZERO)
	_police()
	_heights.police = _center_y - 22.0
	var rows: Array = _state.get("standings", [])
	if _detail > 0 and rows.size() > 1:
		var count = mini(rows.size(), 5 if _detail == 2 else 3)
		var list = _place("standings", Rect2(_view.x - 228, police.end.y + 6, 220, count * 27))
		_shift = list.position - Vector2(_view.x - MARGIN - 214, _center_y + 18.0)
		_origin(Vector2.ZERO)
		_standings()
	_shift = Vector2(top.get_center().x - mid, top.position.y - 26.0)
	_turn_shift = _shift
	_origin(Vector2.ZERO)
	_center_y = 26.0
	if target.is_finite():
		_center_y += 48.0
		if _state.get("guide", ""): _pill_line(_state.guide)
	_center()
	_heights.center = maxf(44.0, _center_y - 26.0)
	var bars: Array = _state.get("meters", [])
	if not bars.is_empty():
		var area = _place("meters", Rect2(16, map.end.y + 6, 210, bars.size() * 26))
		_shift = area.position - Vector2(MARGIN, _view.y - 270 - bars.size() * 26)
		_meters()
	_touch_gauge(gauge)
	_shift = Vector2.ZERO
	if _state.get("countdown", 0.0) <= 0.0:
		var message: String = _state.get("message", "")
		if not message.is_empty(): _touch_pill("message", message, top.end.y + 10.0, true, 20, red)
		if not _state.get("notice", {}).is_empty():
			var area = _place("notice", Rect2(map.end.x + 8, maxf(status.end.y, 90.0) + 8.0, 324, 52))
			_shift = area.position - Vector2(MARGIN, 140)
			_origin(Vector2.ZERO)
			_notice(134)
		_touch_words(_view.y - 8.0)
	_shift = Vector2.ZERO
	_announcement()


# Offers, spoken lines and tips, from the bottom upwards.
func _touch_words(bottom: float) -> void:
	var prompt: String = _state.get("prompt", "")
	var hold = float(_state.get("hold", 0.0))
	if not prompt.is_empty():
		bottom = _touch_pill("prompt", prompt, bottom, false, 19, gold).position.y - 6.0
	elif hold > 0.0:
		var area = _place("hold", Rect2(_view.x * 0.5 - 110, bottom - 34, 220, 34))
		_shift = area.position
		_origin(Vector2.ZERO)
		_text("HOLD STILL", 0, 14, 16, WHITE, true, 220, HORIZONTAL_ALIGNMENT_CENTER)
		_bar(0, 22, 216, 10, 3, shade)
		_bar(0, 22, 216 * clampf(hold, 0.0, 1.0), 10, 3, ice)
		bottom = area.position.y - 6.0
	var line: Dictionary = _state.get("subtitle", {})
	if not line.is_empty():
		var who: String = Drivers.TABLE.get(line.who, {}).get("name", str(line.who)).get_slice(" ", 0).to_upper()
		bottom = _touch_pill("subtitle", line.text, bottom, false, 19, gold, who).position.y - 6.0
	var tip: String = _state.get("tip", "")
	if not tip.is_empty(): _touch_pill("tip", tip, bottom, false, 18, ice)


# Text on a dark ground, wrapped rather than shrunk. "edge" is its top or its bottom.
func _touch_pill(block: String, text: String, edge: float, below: bool, px: int, tint: Color, who: String = "") -> Rect2:
	px = _large(px)
	var lane = Vector2(_view.x * 0.5 - 250.0, _view.x * 0.5 + 250.0)
	if not below: # between the steering and the speedometer, below the car
		for area: Rect2 in _taken:
			if area.end.y < _view.y - 70.0: continue
			if area.get_center().x < _view.x * 0.5: lane.x = maxf(lane.x, area.end.x + 2.0)
			else: lane.y = minf(lane.y, area.position.x - 2.0)
		if lane.y - lane.x < 200.0: lane = Vector2(_view.x * 0.5 - 250.0, _view.x * 0.5 + 250.0)
	var rows = _wrap(text, px, minf(lane.y - lane.x - 36.0, _view.x * 0.44))
	var wide = 0.0
	for row: String in rows: wide = maxf(wide, _bold.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	if not who.is_empty(): rows.push_front(who)
	var step = px + 6.0
	var extent = Vector2(maxf(wide, 90.0) + 34.0, rows.size() * step + 12.0)
	var x = clampf(_view.x * 0.5 - extent.x * 0.5, lane.x, maxf(lane.x, lane.y - extent.x))
	var area = _place(block, Rect2(Vector2(x, edge if below else edge - extent.y), extent))
	_shift = area.position
	_origin(Vector2.ZERO)
	_bar(0, 0, extent.x, extent.y, 0, shade)
	_bar(0, 0, 4, extent.y, 0, tint)
	for i in rows.size():
		var named = i == 0 and not who.is_empty()
		_text(rows[i], 18, (i + 1) * step, 15 if named else px, tint if named else WHITE, false, extent.x - 32, HORIZONTAL_ALIGNMENT_LEFT if named else HORIZONTAL_ALIGNMENT_CENTER)
	return area


func _touch_dial() -> float: return INSIDE_DIAL if _state.get("inside", false) else TOUCH_DIAL


## The speedometer stands beside the pedals, never on the player's own car.
func _place_gauge() -> Rect2:
	_readings = _touch_readings()
	_wheels_shown = _shows_tires()
	var wide = maxf((_touch_dial() + 18.0) * 2.0, 172.0)
	var head = 24.0 + maxf(20.0 * ceilf(_readings.size() / 2.0), 46.0 if _wheels_shown else 0.0)
	var extent = Vector2(wide, head + _touch_dial() * 2.0 + 2.0)
	var mid = _view.x * 0.5
	var edge = _view.x - 7.0
	for area: Rect2 in _taken:
		if area.position.x > mid and area.end.y > _view.y - extent.y: edge = minf(edge, area.position.x)
	var car = Rect2(mid - OWN_CAR, _view.y * 0.56, OWN_CAR * 2.0, _view.y * 0.44)
	if not _state.get("inside", false): _taken.append(car)
	var gauge = _place("gauge", Rect2(Vector2(edge - wide - 1.0, _view.y - 8.0 - extent.y), extent))
	_taken.erase(car)
	return gauge


func _touch_readings() -> Array:
	var damage = clampf(float(_state.get("damage", 0.0)), 0.0, 1.0)
	var fuel = float(_state.get("fuel", -1.0))
	var heat = float(_state.get("engine_temp", -1.0))
	var out: Array = []
	if _detail > 0 or damage > 0.0: out.append(["DMG %d%%" % roundi(damage * 100.0), red if damage >= 0.5 else (gold if damage > 0.0 else WHITE)])
	if fuel >= 0.0: out.append(["FUEL %d%%" % roundi(fuel * 100.0), red if _state.get("low_fuel", fuel < 0.15) else WHITE])
	if heat >= 0.0 and (_detail == 2 or heat > 0.72): out.append(["TEMP " + ("HOT" if heat > 0.76 else "OK"), red if heat > 0.76 else WHITE])
	return out


# Nitrous and the condition of the car above the speedometer.
func _touch_gauge(area: Rect2) -> void:
	_shift = area.position
	_origin(Vector2.ZERO)
	var wide = area.size.x
	_dial_at = Vector2(area.get_center().x, area.end.y - _touch_dial() - 1.0)
	_text("NITRO", 0, 14, 14, ice, true, wide * 0.42)
	_text("UNLIMITED", wide * 0.42, 14, 14, WHITE, true, wide * 0.58, HORIZONTAL_ALIGNMENT_RIGHT)
	_bar(0, 19, wide, 3, 0, ice)
	var left = 44.0 if _wheels_shown else 0.0
	var half = (wide - left) * 0.5
	for i in _readings.size():
		_text(_readings[i][0], left + half * (i % 2), 40 + 20 * (i / 2), 14, _readings[i][1], true, half - 4.0, HORIZONTAL_ALIGNMENT_LEFT if i % 2 == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
	_signals(_dial_at - area.position, _touch_dial() + 5.0)
	_tires(Vector2(19, 48))


## The free place nearest to the wanted one, clear of the buttons and of the blocks
## placed before. Kept until something changes.
func _place(block: String, want: Rect2) -> Rect2:
	want.position = want.position.clamp(Vector2(8, 8), (_view - want.size - Vector2(8, 8)).max(Vector2(8, 8)))
	var known: Array = _spots.get(block, [])
	if known.is_empty() or known[0] != want or known[1] != _taken:
		known = [want, _taken.duplicate(), _nearest(want)]
		_spots[block] = known
	_taken.append(known[2])
	return known[2]


func _nearest(want: Rect2) -> Rect2:
	var xs: Array[float] = [want.position.x]
	var ys: Array[float] = [want.position.y]
	for area in _taken:
		xs.append(area.position.x - want.size.x - 1.0)
		xs.append(area.end.x + 1.0)
		ys.append(area.position.y - want.size.y - 1.0)
		ys.append(area.end.y + 1.0)
	var best = want
	var cost = INF
	for x in xs:
		if x < 7.0 or x + want.size.x > _view.x - 7.0: continue
		for y in ys:
			if y < 7.0 or y + want.size.y > _view.y - 7.0: continue
			var there = Rect2(Vector2(x, y), want.size)
			var far = there.position.distance_squared_to(want.position)
			if far < cost and not _taken.any(func(area): return area.intersects(there)):
				best = there
				cost = far
	return best


func _origin(p: Vector2, factor: float = 1.0) -> void:
	p += _shift
	_at = p
	_grow = factor
	_pen.draw_set_transform(_base + p * _scale, 0.0, Vector2.ONE * _scale * factor)


func _corner(p: Vector2, extent: Vector2, flip: Vector2) -> void:
	_pen.draw_set_transform(p * _scale, 0.0, flip * _scale)
	_pen.draw_texture_rect(_fade, Rect2(Vector2.ZERO, extent), false)


# Position is the baseline. Width reserves an alignment box; text too long for
# it shrinks, so event names and translations never run into the next item.
func _text(s: String, x: float, y: float, px: int, tint: Color = WHITE,
		italic: bool = false, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	s = Badini.localize(s)
	var font = _italic if italic else _bold
	var length = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if width > 0.0 and length > width:
		px = maxi(11, floori(px * width / length))
		length = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if audit != null:
		var left = x
		if width > 0.0 and align == HORIZONTAL_ALIGNMENT_RIGHT: left += width - length
		elif width > 0.0 and align == HORIZONTAL_ALIGNMENT_CENTER: left += (width - length) * 0.5
		audit.append([s, Rect2(_at + Vector2(left, y - px * 0.72) * _grow, Vector2(length, px * 0.74) * _grow)])
	var p = Vector2(x, y)
	# In English a Kurdish name of a place must not turn the figures after it around.
	var way = TextServer.DIRECTION_AUTO if Badini.enabled else TextServer.DIRECTION_LTR
	_pen.draw_string(font, p + Vector2(0, 1.6), s, align, width, px, shade, 3, way)
	_pen.draw_string(font, p, s, align, width, px, tint, 3, way)


func _bar(x: float, y: float, w: float, h: float, slant: float, tint: Color) -> void:
	if w < 0.05 or h < 0.05: # nothing to see, and the engine rejects empty shapes
		return
	_pen.draw_colored_polygon(PackedVector2Array([Vector2(x + slant, y), Vector2(x + w + slant, y),
		Vector2(x + w, y + h), Vector2(x, y + h)]), tint)


## Returns the height it reached. "room" limits its width.
func _status(room: float = 0.0) -> float:
	var mode: String = _state.get("mode", "free")
	var heat = clampi(int(_state.get("heat", 0)), 0, 5)
	var label: String = _state.get("event_title", "")
	if label.is_empty(): label = "Free roam" if mode == "free" else Registry.title(mode)
	if heat > 0 and mode == "free":
		label = "Pursuit"
	_bar(MARGIN, 29, 7, 25, 9, red)
	_bar(MARGIN + 11, 29, 4, 25, 9, red)
	_text(label.to_upper(), MARGIN + 31, 52, 27, WHITE, true, room - 32 if room > 0.0 else minf(370, _view.x * 0.5 - 145 - MARGIN))
	var baseline = 80.0
	if mode != "free":
		var total = int(_state.get("total", 0))
		var left = MARGIN
		if total > 1:
			_text("POS", left, baseline, 13, MUTED)
			_text("%d / %d" % [int(_state.get("rank", 1)), total], left + 35, baseline, 20, ice, true)
			left += 103
		if int(_state.get("laps", 1)) > 1:
			_text("LAP", left, baseline, 13, MUTED)
			_text("%d / %d" % [int(_state.lap), int(_state.laps)], left + 33, baseline, 20, WHITE, true)
			left += 101
		# Elapsed time steps aside where only the remaining time matters.
		if not _state.has("timer") or total > 1:
			if room > 0.0 and left + 128 > MARGIN + room:
				left = MARGIN
				baseline += 24
			_text("TIME", left, baseline, 13, MUTED)
			_clock_at = _at + Vector2(left + 42, baseline)
			left += 1
		if left > MARGIN: baseline += 24
	if room <= 0.0: room = minf(420.0, _view.x * 0.5 - 140 - MARGIN)
	var info: String = _state.get("info", "")
	if not info.is_empty():
		_info_at = _at + Vector2(MARGIN, baseline)
		_info_room = room
		baseline += 23
	var need: String = _state.get("need", "")
	if not need.is_empty():
		var failed: bool = _state.get("need_failed", false)
		_text(need + ("   MISSED" if failed else ""), MARGIN, baseline, 15, red if failed else gold, false, room)
		baseline += 23
	if _state.get("medals", []).size() == 3 and _detail > 0:
		_medal_line(baseline)
		baseline += 26
	if not _touch: _notice(baseline)
	return baseline - 14.0


# The medal in hand and what the next one takes.
func _medal_line(y: float) -> void:
	var marks: Array = _state.medals
	var unit: String = _state.get("medal_unit", "time")
	var value = float(_state.get("medal_value", 0.0))
	var falling = unit == "time"
	var held = 0
	for i in 3:
		if (value <= marks[i]) if falling else (value >= marks[i]):
			held = 3 - i
			break
	var text = ""
	if falling:
		text = "%s UNTIL %s" % [["", "BRONZE", "SILVER", "GOLD"][held], Registry.figure(marks[3 - held], unit)] if held > 0 else "NO MEDAL LEFT"
	elif held == 3:
		text = "GOLD"
	else:
		text = "%s AT %s" % [["BRONZE", "SILVER", "GOLD"][held], Registry.figure(marks[2 - held], unit)]
	var shown = held if falling or held > 0 else 0
	var at = Vector2(MARGIN + 9, y - 5)
	_pen.draw_circle(at, 9, shade, true, -1.0, true)
	_pen.draw_arc(at, 7.5, 0, TAU, 24, _medal_tint(shown), 2.0, true)
	if shown > 0:
		_pen.draw_circle(at, 7.5, _medal_tint(shown), true, -1.0, true)
		for i in shown:
			_bar(at.x - shown * 1.75 + i * 3.5, at.y - 4, 2, 8, 1, INK)
	_text(text.to_upper(), MARGIN + 27, y, 14, MUTED, false, 222.0 if _touch else minf(390.0, _view.x * 0.5 - 170 - MARGIN))


# Achievements and rewards slide in under the event details, one at a time.
func _notice(y: float) -> void:
	var notice: Dictionary = _state.get("notice", {})
	if notice.is_empty() or _state.get("countdown", 0.0) > 0.0:
		return
	var age = float(_state.get("notice_time", 0.0))
	var x = MARGIN
	if not _state.get("calm", false):
		x -= pow(1.0 - clampf(age / 0.25, 0.0, 1.0), 2.0) * 340.0
	y = maxf(y + 6, 140)
	_bar(x, y, 320, 50, 0, shade)
	_bar(x, y, 4, 50, 0, _tint(notice.get("tint", "ice")))
	_text(notice.title, x + 16, y + 20, 13, _tint(notice.get("tint", "ice")), false, 292)
	_text(notice.text, x + 16, y + 40, 16, WHITE, false, 292)


# What the police know, top right.
func _police() -> void:
	var mode: String = _state.get("mode", "free")
	var heat = clampi(int(_state.get("heat", 0)), 0, 5)
	var right = _view.x - MARGIN
	if heat > 0 or mode == "pursuit" or _state.get("contrast", false):
		_bar(right - 196, 22, 206, 48 if heat > 0 or mode == "pursuit" else 24, 0, shade)
	_center_y = 32.0
	var police: String = _state.get("police_state", "idle")
	var watched = float(_state.get("police_notice", 0.0))
	if _detail > 0 or heat > 0 or mode == "pursuit" or watched > 0.0:
		var word: String = {"chase": "WANTED", "search": "SEARCH", "cooldown": "COOLING"}.get(police, "HEAT")
		if _state.get("hidden", false): word = "HIDDEN"
		var alarm = heat > 0 and police == "chase" and _blink(1.6)
		_text(word, right - 200, 39, 14, red if alarm else (WHITE if heat > 0 else MUTED), false, 84, HORIZONTAL_ALIGNMENT_RIGHT)
		for i in 5:
			_bar(right - 108 + 21 * i, 27, 17, 12, 4, red if i < heat else Color(WHITE, 0.30))
		_center_y = 54.0
	var escape = clampf(float(_state.get("escape_progress", 0.0)), 0.0, 1.0)
	var capture = clampf(float(_state.get("capture_progress", 0.0)), 0.0, 1.0)
	if heat > 0 or mode == "pursuit" or escape > 0.0:
		var tint = red if capture > 0.0 else ice
		_text("CAPTURE" if capture > 0.0 else "ESCAPE", right - 200, 61, 13, tint, false, 84, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(right - 108, 53, 106, 6, 2, Color(WHITE, 0.25))
		_bar(right - 108, 53, 106 * (capture if capture > 0 else escape), 6, 2, tint)
		_center_y = 76.0
	elif watched > 0.0:
		_text("NOTICED", right - 200, 61, 13, gold, false, 84, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(right - 108, 53, 106, 6, 2, Color(WHITE, 0.25))
		_bar(right - 108, 53, 106 * watched, 6, 2, gold)
		_center_y = 76.0
	var fps = int(_state.get("fps", 0))
	if fps > 0:
		_text("%d FPS" % fps, right - 104, _center_y + 8, 13, MUTED, false, 104, HORIZONTAL_ALIGNMENT_RIGHT)
		_center_y += 22.0


# Standings: everybody in full detail, otherwise the cars around the player.
func _standings() -> void:
	var rows: Array = _state.get("standings", [])
	if rows.size() < 2:
		return
	var mine = 0
	for i in rows.size():
		if rows[i][2]: mine = i
	var x = _view.x - MARGIN - 214
	var y = _center_y + 18.0
	var count = mini(rows.size() if _detail == 2 else 3, maxi(3, int((_view.y - 310.0 - y) / 27.0)))
	if _touch: count = mini(rows.size(), 5 if _detail == 2 else 3)
	var first = clampi(mine - count / 2, 0, maxi(0, rows.size() - count))
	var last = mini(rows.size(), first + count)
	for i in range(first, last):
		var row: Array = rows[i]
		_bar(x, y, 212, 24, 5, Color(red, 0.85) if row[2] else shade)
		_text(str(i + 1), x + 10, y + 18, 15, WHITE, true, 18, HORIZONTAL_ALIGNMENT_CENTER)
		_text(str(row[0]).get_slice(" ", 0).to_upper(), x + 36, y + 17, 14, WHITE, false, 104)
		var gap = float(row[3])
		var text = "" if row[2] else ("OUT" if absf(gap) > 900.0 else "%+.1f" % gap)
		_text(text, x + 142, y + 17, 14, WHITE if row[2] else MUTED, false, 62, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 27.0


# Everything read along the bottom edge: key reminders, the action on offer,
# spoken lines and tips. Each takes a line only while it is needed.
func _bottom() -> void:
	var y = _view.y - 25
	if _state.get("keys", true) and _detail > 0:
		_hints(y)
	y -= 34
	var hold = float(_state.get("hold", 0.0))
	var prompt: String = _state.get("prompt", "")
	if not prompt.is_empty():
		_pill(prompt, y, 18, gold)
		y -= 42
	elif hold > 0.0:
		var x = _low().x - 110
		_text("HOLD STILL", x, y - 10, 15, WHITE, true, 220, HORIZONTAL_ALIGNMENT_CENTER)
		_bar(x, y - 2, 216, 9, 3, shade)
		_bar(x, y - 2, 216 * clampf(hold, 0.0, 1.0), 9, 3, ice)
		y -= 42
	var line: Dictionary = _state.get("subtitle", {})
	if not line.is_empty():
		var who: String = Drivers.TABLE.get(line.who, {}).get("name", str(line.who)).get_slice(" ", 0).to_upper()
		who = Badini.localize(who)
		var name_width = _bold.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var px = _large(19)
		var step = px + 5.0
		var rows = _wrap(line.text, px, minf(520.0, _low().y - name_width - 48.0))
		var w = 0.0
		for row: String in rows:
			w = maxf(w, _bold.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
		var x = _low().x - (w + name_width + 14) * 0.5
		var top = y - step * (rows.size() - 1)
		_bar(x - 16, top - 22, w + name_width + 46, 32 + step * (rows.size() - 1), 0, shade)
		var right := Badini.enabled # the name comes first, so it stands on the right
		_text(who, x + w + 14 if right else x, top, 15, gold)
		for i in rows.size():
			if right: _text(Badini.piece(rows[i]), x, top + i * step, px, WHITE, false, w + 1.0, HORIZONTAL_ALIGNMENT_RIGHT)
			else: _text(rows[i], x + name_width + 14, top + i * step, px, WHITE)
		y = top - 40
	var tip: String = _state.get("tip", "")
	if not tip.is_empty():
		_pill(tip, y, 17, ice)


func _wrap(text: String, px: int, width: float) -> Array[String]:
	text = Badini.localize(text)
	var rows: Array[String] = [""]
	for word in text.split(" ", false):
		var longer = word if rows[-1].is_empty() else rows[-1] + " " + word
		if _bold.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width and not rows[-1].is_empty():
			rows.append(word)
		else:
			rows[-1] = longer
	return rows


# Center and width of the space between the radar and the instruments.
func _low() -> Vector2:
	var left = 246.0
	var right = _view.x - 396.0 # the tire display stands left of the digits
	if _view.x < 1200.0:
		return Vector2((left + right) * 0.5, right - left)
	return Vector2(_view.x * 0.5, minf(_view.x * 0.5 - left, right - _view.x * 0.5) * 2.0)


## Captions follow the text size from the accessibility settings.
func _large(px: int) -> int:
	return roundi(px * [1.0, 1.15, 1.3][clampi(_state.get("text_size", 0), 0, 2)])


func _pill(text: String, y: float, px: int, tint: Color) -> void:
	text = Badini.localize(text)
	px = _large(px)
	var space = _low()
	var w = minf(space.y, _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 40)
	var x = space.x - w * 0.5
	_bar(x, y - 22, w, 32, 0, shade)
	_bar(x, y - 22, 4, 32, 0, tint)
	_text(text, x + 18, y, px, WHITE, false, w - 32, HORIZONTAL_ALIGNMENT_CENTER)


func _hints(y: float) -> void:
	var pad = _state.get("gamepad", false)
	var x = minf(_view.x * 0.5, _view.x - 512.0) - (202 if pad else 179)
	var keys = [["VIEW", "MAP", 98], ["Y", "CAMERA", 102], ["RB", "RESET", 95], ["START", "MENU", 109]] if pad else [["M", "MAP", 76], ["C", "CAMERA", 102], ["R", "RESET", 88], ["ESC", "MENU", 92]]
	for item in keys:
		var key_width = maxi(23, item[0].length() * 9 + 10)
		_bar(x, y - 15, key_width, 20, 3, Color(INK, 0.78))
		_text(Badini.raw(item[0]), x + 1, y, 13, WHITE, false, key_width, HORIZONTAL_ALIGNMENT_CENTER)
		_text(item[1], x + key_width + 8, y, 13, WHITE, false, item[2] - key_width - 17.0 if Badini.enabled else -1.0)
		x += item[2]


# The column under the turn arrow: remaining time, the figure that decides the
# event, split times and warnings. Items stack, so none can cover another.
func _center() -> void:
	if _state.get("countdown", 0.0) > 0.0:
		return
	var mid = _view.x * 0.5
	var timer: Dictionary = _state.get("timer", {})
	var big: Dictionary = _state.get("big", {})
	if not timer.is_empty():
		var warn: bool = timer.get("warn", false)
		var left = maxf(0.0, float(timer.value))
		var text = "%d:%02d" % [int(left) / 60, int(left) % 60] if left >= 60.0 else "%.1f" % left
		_bar(mid - 84, _center_y, 160, 38, 9, Color(red, 0.92) if warn and _blink() else shade)
		_text(timer.label, mid - 72, _center_y + 24, 12, WHITE if warn else MUTED, false, 68)
		_text(text, mid - 4, _center_y + 29, 25, WHITE, true, 74, HORIZONTAL_ALIGNMENT_RIGHT)
		_center_y += 46.0
	if not big.is_empty():
		var note: String = big.get("note", "")
		var figure = Badini.localize(big.text)
		var room = maxf(92.0, _italic.get_string_size(figure, HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x * 0.5 + 18.0)
		_bar(mid - room, _center_y, room * 2.0, 48, 0, Color(shade, shade.a * 0.75))
		_text(big.label, mid - 110, _center_y + 13, 12, MUTED, false, 220, HORIZONTAL_ALIGNMENT_CENTER)
		_text(big.text, mid - 130, _center_y + 41, 29, WHITE, true, 260, HORIZONTAL_ALIGNMENT_CENTER)
		if not note.is_empty():
			var w = _italic.get_string_size(figure, HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x
			_text(note, mid + maxf(92.0, w * 0.5 + 18.0) + 10, _center_y + 32, 20, gold, true)
		_center_y += 56.0
	var split: String = _state.get("split", "")
	if not split.is_empty():
		var good: bool = _state.get("split_good", true)
		var w = _italic.get_string_size(split, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 42
		_bar(mid - w * 0.5, _center_y, w, 30, 0, shade)
		# A triangle as well as a color says whether the split is ahead or behind.
		var c = Vector2(mid - w * 0.5 + 15, _center_y + 15)
		var up = -1.0 if good else 1.0
		_pen.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 6 * up), c + Vector2(6, -5 * up), c + Vector2(-6, -5 * up)]), ice if good else red)
		_text(split, mid - w * 0.5 + 28, _center_y + 22, 20, ice if good else red, true, w - 34)
		_center_y += 38.0
	if _state.get("wrong_way", false):
		if _blink(1.8):
			_bar(mid - 100, _center_y, 196, 38, 9, red)
			_text("WRONG WAY", mid - 96, _center_y + 28, 25, WHITE, true, 196, HORIZONTAL_ALIGNMENT_CENTER)
		_center_y += 46.0


# Named progress bars above the radar: cargo, comfort, position in a bay.
func _meters() -> void:
	var rows: Array = _state.get("meters", [])
	_origin(Vector2(MARGIN, _view.y - 270 - rows.size() * 26))
	for i in rows.size():
		var y = i * 26.0
		_text(rows[i].label, 0, y + 11, 13, WHITE, false, 82)
		_bar(88, y, 114, 11, 4, Color(WHITE, 0.23))
		_bar(88, y, 114 * clampf(rows[i].value, 0.0, 1.0), 11, 4, _tint(rows[i].get("tint", "ice")))


# Returns (signed turn, distance in metres). Event routes start with a short
# lateral snap to the road and can run through many gates beyond the active one.
func _guidance(pos: Vector2, target: Vector2, route: PackedVector2Array) -> Vector2:
	var forward = Vector2.UP.rotated(-_heading)
	var first = 1
	if route.size() > 2 and _state.get("mode", "free") != "free":
		if route[0].distance_squared_to(route[1]) <= 32.0 * 32.0:
			first = 2
	while first < route.size() and route[first].distance_squared_to(route[first - 1]) < 0.01:
		first += 1
	if first >= route.size():
		return Vector2(forward.angle_to(target - pos), pos.distance_to(target))
	var direction = route[first] - route[first - 1]
	var correction = forward.angle_to(direction)
	if absf(correction) > 0.8:
		return Vector2(correction, 0.0)
	var prev = Geometry2D.get_closest_point_to_segment(pos, route[first - 1], route[first])
	var distance = 0.0
	for i in range(first, route.size()):
		var leg = route[i] - prev
		if leg.length_squared() < 0.01:
			continue
		var turn = direction.angle_to(leg)
		if absf(turn) > 0.70:
			return Vector2(turn, distance)
		var on_leg = Geometry2D.get_closest_point_to_segment(target, prev, route[i])
		if on_leg.distance_squared_to(target) < 1.0:
			# Gates immediately before a corner should announce that corner.
			if i + 1 < route.size() and on_leg.distance_to(route[i]) < 42.0:
				var next = direction.angle_to(route[i + 1] - route[i])
				if absf(next) > 0.70:
					return Vector2(next, distance + leg.length())
			return Vector2(0.0, distance + prev.distance_to(on_leg))
		distance += leg.length()
		prev = route[i]
	return Vector2(0.0, distance)


func _navigation(pos: Vector2, target: Vector2, route: PackedVector2Array) -> void:
	var guidance = _guidance(pos, target, route)
	var turn = guidance.x
	var distance = guidance.y
	var x = _view.x * 0.5
	_bar(x - 72, 26, 133, 39, 11, shade)
	_bar(x - 72, 26, 4, 39, 11, ice)
	if route.size() < 2:
		var way = Vector2.UP.rotated(turn)
		var c = Vector2(x - 40, 46)
		var side = way.orthogonal() * 9.0
		_pen.draw_colored_polygon(PackedVector2Array([c + way * 14.0, c - way * 11.0 + side, c - way * 5.0, c - way * 11.0 - side]), ice)
		_text("%.1f KM" % (distance / 1000.0) if distance >= 1000 else "%d M" % roundi(distance), x - 19, 53, 19, WHITE, true, 78, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var base = Vector2(x - 40, 55)
	var stem = Vector2.UP
	var tip = base + stem * 19.0
	if absf(turn) > 0.65:
		var side = signf(turn)
		base.x -= side * 7.0
		var corner = base + Vector2.UP * 15.0
		_pen.draw_line(base, corner, ice, 4.0, true)
		stem = Vector2.RIGHT * side
		tip = corner + stem * 16.0
		_pen.draw_line(corner + Vector2.DOWN * 2, tip + Vector2.DOWN * 2, ice, 4.0, true)
		if absf(turn) > 2.40:
			stem = Vector2.DOWN
			tip += stem * 16.0
			_pen.draw_line(tip - stem * 16.0, tip, ice, 4.0, true)
		else:
			tip.y += 2.0
	else:
		_pen.draw_line(base, tip, ice, 4.0, true)
	var wing = stem.orthogonal() * 7.5
	_pen.draw_colored_polygon(PackedVector2Array([tip + stem * 3.0, tip - stem * 6.0 + wing, tip - stem * 6.0 - wing]), ice)
	var distance_text = "%.1f KM" % (distance / 1000.0) if distance >= 1000 else "%d M" % roundi(distance)
	if distance < 4.0 and absf(turn) > 0.65:
		distance_text = "NOW"
	_text(distance_text, x - 19, 53, 19, WHITE, true, 78, HORIZONTAL_ALIGNMENT_CENTER)


func _pill_line(line: String) -> void:
	line = Badini.localize(line)
	var width := clampf(_bold.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 32.0, 180.0, 460.0)
	_bar(_view.x * 0.5 - width * 0.5, _center_y - 4.0, width, 27, 8, shade)
	_text(line, _view.x * 0.5 - width * 0.5 + 8.0, _center_y + 15.0, 16, WHITE, false, width - 16.0, HORIZONTAL_ALIGNMENT_CENTER)
	_center_y += 32.0


# The limit of this road. Too fast adds a bar under the sign, not only a color.
func _limit_sign() -> void:
	var fast: bool = _state.get("speeding", false)
	_origin(Vector2(208, 160) if _touch else Vector2(MARGIN + RADIUS * 2.0 + 40.0, _view.y - 74.0))
	_pen.draw_circle(Vector2.ZERO, 21.0, Color("f4f9ff"), true, -1.0, true)
	_pen.draw_arc(Vector2.ZERO, 18.5, 0.0, TAU, 40, red, 5.0, true)
	_text(str(int(_state.limit)), -17, 7, 19, Color("101c35"), true, 34, HORIZONTAL_ALIGNMENT_CENTER)
	if fast:
		_bar(-21, 26, 42, 5, 2, red)


func _radar(pos: Vector2, target: Vector2, route: PackedVector2Array) -> void:
	var center = Vector2(MARGIN + RADIUS + 7.0, _view.y - RADIUS - 52.0)
	if _touch: _origin(Vector2(92, 90), 0.82)
	else: _origin(center)
	minimap_center = _base + _at * _scale
	_minimap_radius = RADAR_RIM * _scale * _grow
	# The player sits just below center to give the road ahead more space.
	_map_zoom = lerpf(0.37, 0.275, clampf(float(_state.get("speed", 0.0)) / 250.0, 0.0, 1.0))
	_map_center = pos + Vector2.UP.rotated(-_heading) * (16.0 / _map_zoom)
	_pen.draw_circle(Vector2.ZERO, RADAR_RIM, shade, true, -1.0, true)
	_pen.draw_circle(Vector2.ZERO, RADIUS, Color("192940de"), true, -1.0, true)
	var wide: bool = _roads != null and _roads.has_method("map_near")
	if not wide: # the original city ends at a straight coast and mountain foot
		_region(Vector2.LEFT.rotated(_heading), (_map_center.x + 502) * _map_zoom, false)
		_region(Vector2.UP.rotated(_heading), (_map_center.y + 498) * _map_zoom, true)
	_search_area()
	var streets = _project_lines(MapArt.near(_roads, _map_center, RADIUS / _map_zoom) if wide else _streets, 2)
	if not streets.is_empty():
		_pen.draw_multiline(streets, Color("0d1b2c"), 10.0, true)
		_pen.draw_multiline(streets, Color("718498"), 6.8, true)
	var path = _project_lines(route, 1)
	if not path.is_empty():
		_pen.draw_multiline(path, Color("093a4e"), 9.0, true)
		_pen.draw_multiline(path, ice, 4.5, true)
	for t in _state.get("traffic", _empty):
		var p = _project(t)
		if p.length_squared() < 91.0 * 91.0:
			_pen.draw_circle(p, 2.2, INK)
			_pen.draw_circle(p, 1.5, MUTED)
	for place: Variant in _state.get("places", []):
		var p = _project(MapArt.spot(place))
		if p.length() < RADIUS - 6.0:
			var kind: String = place.get("kind", "") if place is Dictionary else ""
			_bar(p.x - 6, p.y - 6, 12, 12, 0, INK)
			_bar(p.x - 4.5, p.y - 4.5, 9, 9, 0, gold if kind in ["fuel", "works"] else (ice if kind == "repair" else (WHITE if kind == "camera" else red)))
	for p in _state.get("hideouts", _empty):
		var at = _project(p)
		if at.length() < RADIUS - 6.0:
			_pen.draw_arc(at, 5.0, 0, TAU, 16, ice, 2.5, true)
	for p in _state.get("roadblocks", _empty):
		var at = _project(p)
		if at.length() < RADIUS - 6.0:
			_bar(at.x - 7, at.y - 3, 14, 6, 0, INK)
			_bar(at.x - 6, at.y - 2, 12, 4, 0, red)
	var player = _project(pos)
	var nearby: Array[Vector2] = []
	for t in _state.get("rivals", _empty):
		var p = _marker(_project(t), player, nearby)
		_diamond(p, 6.0, INK)
		_diamond(p, 4.5, gold)
	for t in _state.get("cops", _empty):
		var p = _marker(_project(t), player, nearby)
		_pen.draw_circle(p, 5.6, INK, true, -1.0, true)
		_pen.draw_circle(p, 4.4, Color("4a91ff"), true, -1.0, true)
		_pen.draw_arc(p, 2.5, -PI * 0.5, PI * 0.5, 10, red, 4.0, true)
	var air: Vector2 = _state.get("helicopter", Vector2.INF)
	if air.is_finite():
		var p = _project(air).limit_length(RADIUS - 8.0)
		var turn = Vector2.RIGHT.rotated(0.0 if _state.get("calm", false) else _time * 9.0) * 8.0
		_pen.draw_circle(p, 4.0, INK, true, -1.0, true)
		_pen.draw_line(p - turn, p + turn, WHITE, 2.0, true)
		_pen.draw_line(p - turn.orthogonal(), p + turn.orthogonal(), WHITE, 2.0, true)
		_pen.draw_circle(p, 2.6, Color("4a91ff"), true, -1.0, true)
	# Finish the rim after drawing the clipped road strokes.
	_pen.draw_arc(Vector2.ZERO, RADIUS + 1.0, 0, TAU, 100, INK, 4.0, true)
	_pen.draw_arc(Vector2.ZERO, RADIUS + 1.5, 0, TAU, 100, Color(WHITE, 0.63), 1.4, true)
	var north = Vector2.UP.rotated(_heading)
	for i in range(1, 12):
		var v = north.rotated(i * TAU / 12.0)
		_pen.draw_line(v * (RADIUS - (6 if i % 3 == 0 else 3)), v * RADIUS, Color(WHITE, 0.68), 1.6, true)
	var n = north * (RADIUS + 1.0)
	_pen.draw_circle(n, 9.5, INK, true, -1.0, true)
	_text("N", n.x - 8, n.y + 4.5, 12, WHITE, false, 16, HORIZONTAL_ALIGNMENT_CENTER)
	if target.is_finite():
		var pin = _project(target)
		if pin.length() > RADIUS - 9.0:
			# If the checkpoint is off-screen, mark where its road exits the map.
			for i in range(1, path.size(), 2):
				if path[i].length_squared() >= (RADIUS - 1.0) * (RADIUS - 1.0):
					pin = path[i]
					break
			pin = pin.limit_length(RADIUS - 9.0)
		_diamond(pin, 9.0, INK)
		_diamond(pin, 7.5, ice)
		_diamond(pin, 3.2, INK)
	_pointer(player, 1.29, INK)
	_pointer(player, 1.08, WHITE)
	_pointer(player, 0.76, red)
	var district = Badini.localize(str(_state.get("district", "Port Azure")).to_upper())
	var px = 17 if _italic.get_string_size(district, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= 240 else 14
	if _touch: _text(district, -104, RADIUS + 31, 19, WHITE, true, 208, HORIZONTAL_ALIGNMENT_CENTER)
	else: _text(district, -127, RADIUS + 31, px, WHITE, true, 254, HORIZONTAL_ALIGNMENT_CENTER)


# Where the patrols are looking, clipped to the round map.
func _search_area() -> void:
	var center: Vector2 = _state.get("search_center", Vector2.INF)
	var radius = float(_state.get("search_radius", 0.0)) * _map_zoom
	if _state.get("police_state", "idle") != "search" or not center.is_finite() or radius <= 1.0:
		return
	var at = _project(center)
	var area = PackedVector2Array()
	var rim = PackedVector2Array()
	for i in 40:
		var way = Vector2.RIGHT.rotated(TAU * i / 40.0)
		area.append(at + way * radius)
		rim.append(way * (RADIUS - 0.5))
	for part in Geometry2D.intersect_polygons(area, rim):
		if Geometry2D.triangulate_polygon(part).is_empty(): # a sliver at the rim
			continue
		_pen.draw_colored_polygon(part, Color(red, 0.22))
		part.append(part[0])
		_pen.draw_polyline(part, Color(red, 0.75), 1.6, true)


# Keep a nearby car's bearing while moving its icon clear of the player's
# arrow. Stagger cars on the same bearing, as on the starting grid.
func _marker(point: Vector2, player: Vector2, nearby: Array[Vector2]) -> Vector2:
	var offset = point - player
	if offset.length_squared() > 40 * 40:
		return point.limit_length(RADIUS - 6.0)
	var ray = offset.normalized() if not offset.is_zero_approx() else Vector2.DOWN
	var p = player + ray * maxf(20.0, offset.length())
	for other in nearby:
		if p.distance_squared_to(other) < 11 * 11:
			p = player + ray * (player.distance_to(other) + 11.0)
	nearby.append(p)
	return p.limit_length(RADIUS - 6.0)


func _project(p: Vector2) -> Vector2:
	return (p - _map_center).rotated(_heading) * _map_zoom


# Fill the circular segment on the far side of a coastline or mountain base.
func _region(normal: Vector2, boundary: float, mountain: bool) -> void:
	if boundary >= RADIUS - 0.25:
		return
	var fill = Color("1e414b") if mountain else Color("115574")
	var outline = Color("5e858b") if mountain else Color("479bbc")
	if boundary <= -RADIUS + 0.25:
		_pen.draw_circle(Vector2.ZERO, RADIUS, fill)
		return
	var half = acos(boundary / RADIUS)
	var points = PackedVector2Array()
	var count = maxi(4, ceili(half * 23.0))
	for i in count + 1:
		points.append(normal.rotated(half * (2.0 * i / count - 1.0)) * RADIUS)
	_pen.draw_colored_polygon(points, fill)
	_pen.draw_line(points[0], points[-1], outline, 1.5, true)
	if boundary > 58 or boundary < -78:
		return
	var p = normal * (RADIUS + maxf(boundary, 10)) * 0.5
	if mountain:
		_pen.draw_polyline(PackedVector2Array([p + Vector2(-12, 5), p + Vector2(-4, -7),
			p + Vector2(4, 5), p + Vector2(-12, 5)]), outline, 1.5, true)
		_pen.draw_polyline(PackedVector2Array([p + Vector2(1, 0), p + Vector2(6, -5),
			p + Vector2(12, 5), p + Vector2(4, 5)]), outline, 1.5, true)
	else:
		for y in [-3.0, 3.0]:
			_pen.draw_polyline(PackedVector2Array([p + Vector2(-11, y), p + Vector2(-6, y - 2),
				p + Vector2(0, y), p + Vector2(6, y - 2), p + Vector2(11, y)]), outline, 1.6, true)


# Clip each centerline analytically to the rotating circular radar. The road
# mesh and the active route each become a single batched set of line pairs.
func _project_lines(source: PackedVector2Array, stride: int) -> PackedVector2Array:
	var out = PackedVector2Array()
	const RR = RADIUS * RADIUS
	for i in range(1, source.size(), stride):
		var a = _project(source[i - 1])
		var b = _project(source[i])
		if minf(a.x, b.x) > RADIUS or maxf(a.x, b.x) < -RADIUS or minf(a.y, b.y) > RADIUS or maxf(a.y, b.y) < -RADIUS:
			continue
		var delta = b - a
		var length_sq = delta.length_squared()
		if length_sq < 0.0001:
			continue
		if a.length_squared() > RR or b.length_squared() > RR:
			var near = -a.dot(delta) / length_sq
			var chord_sq = RR - (a + near * delta).length_squared()
			if chord_sq <= 0.0:
				continue
			var half = sqrt(chord_sq / length_sq)
			var lo = maxf(0.0, near - half)
			var hi = minf(1.0, near + half)
			if hi <= lo:
				continue
			b = a + hi * delta
			a += lo * delta
		out.append(a)
		out.append(b)
	return out


func _diamond(p: Vector2, r: float, tint: Color) -> void:
	_pen.draw_colored_polygon(PackedVector2Array([p + Vector2.UP * r, p + Vector2.RIGHT * r,
		p + Vector2.DOWN * r, p + Vector2.LEFT * r]), tint)


func _pointer(p: Vector2, k: float, tint: Color) -> void:
	_pen.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -14) * k, p + Vector2(9.5, 10) * k,
		p + Vector2(0, 6) * k, p + Vector2(-9.5, 10) * k]), tint)


func _make_segments() -> void:
	_segments.clear()
	var h = PackedVector2Array([Vector2(4, 4.5), Vector2(8, 0), Vector2(38, 0),
		Vector2(42, 4.5), Vector2(37, 9), Vector2(9, 9)])
	var v = PackedVector2Array([Vector2(3.2, 5.5), Vector2(9, 11), Vector2(9, 33),
		Vector2(4, 39), Vector2(0, 35), Vector2(0, 9)])
	for index in 7:
		var points = PackedVector2Array()
		for p: Vector2 in (h if index in [0, 3, 6] else v):
			if index in [1, 2]:
				p.x = 46.0 - p.x
			if index in [2, 3, 4]:
				p.y = 80.0 - p.y
			if index == 6:
				p.y += 35.5
			p.x += (80.0 - p.y) * 0.18
			points.append(p)
		_segments.append(points)


func _digit(value: int, tint: Color, ghost: bool = true) -> void:
	var mask = int(MASKS[value]) if value >= 0 else 0
	for i in 7:
		if mask & (1 << i):
			_pen.draw_colored_polygon(_segments[i], tint)
		elif ghost:
			_pen.draw_colored_polygon(_segments[i], Color(WHITE, 0.105))


# The speedometer at the bottom right and the condition of the car beside it.
func _instruments() -> void:
	var fuel = float(_state.get("fuel", -1.0))
	var heat = float(_state.get("engine_temp", -1.0))
	var rows: Array = []
	var damage = clampf(float(_state.get("damage", 0.0)), 0.0, 1.0)
	if _detail > 0 or damage > 0.0:
		rows.append(["DMG", damage, red if damage >= 0.50 else gold])
	if fuel >= 0.0:
		rows.append(["FUEL", clampf(fuel, 0.0, 1.0), red if _state.get("low_fuel", fuel < 0.15) else WHITE])
	if heat >= 0.0 and (_detail == 2 or heat > 0.72):
		rows.append(["TEMP", clampf(heat, 0.0, 1.0), red if heat > 0.76 else WHITE])
	_dial_at = _view - Vector2(MARGIN + DIAL - 4.0, MARGIN + DIAL - 10.0)
	var height = 30.0 * (rows.size() + 1)
	var anchor = Vector2(_dial_at.x - DIAL - 146.0, _view.y - MARGIN - height + 8.0)
	_origin(anchor)
	if _state.get("contrast", false):
		_bar(-10, -18, 142, height + 12, 0, shade)
	_text("NITRO", 0, 0, 14, ice, true, 48)
	_text("UNLIMITED", 50, 0, 14, WHITE, true, 78, HORIZONTAL_ALIGNMENT_RIGHT)
	_bar(0, 5, 126, 5, 2, ice)
	for i in rows.size():
		var y = 30.0 * (i + 1)
		var tint: Color = rows[i][2]
		_text(rows[i][0], 0, y, 14, tint if rows[i][1] > 0.0 else MUTED, true, 60)
		_text(("HOT" if rows[i][1] > 0.76 else "OK") if rows[i][0] == "TEMP" else "%d%%" % roundi(rows[i][1] * 100.0), 62, y, 14, WHITE, true, 66, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(0, y + 5, 126, 5, 2, Color(WHITE, 0.25))
		_bar(0, y + 5, 126 * rows[i][1], 5, 2, tint)
	_tires(Vector2(64, -50))
	_origin(Vector2.ZERO)
	_signals(_dial_at, DIAL - 8.0)


# Turn signals above the shoulders of the dial: -1 left, 1 right, 2 both. The lamps themselves
# decide when they are lit, so the arrows blink with the car.
func _signals(c: Vector2, reach: float) -> void:
	var signals = int(_state.get("signals", 0))
	var lit: bool = _state.get("signal_lit", true) or _state.get("steady", false)
	for side in [-1, 1]:
		if signals != side and signals != 2:
			continue
		var x = c.x + side * reach
		var y = c.y - reach * 0.66
		var points = PackedVector2Array([Vector2(x + 11 * side, y), Vector2(x - 2 * side, y - 11), Vector2(x - 2 * side, y - 5),
			Vector2(x - 11 * side, y - 5), Vector2(x - 11 * side, y + 5), Vector2(x - 2 * side, y + 5), Vector2(x - 2 * side, y + 11)])
		_pen.draw_colored_polygon(points, Color("5fe39a") if lit else Color(WHITE, 0.25))
	if _state.get("high_beam", false):
		var at = c + Vector2(reach * 1.0, reach * 0.80)
		_pen.draw_arc(at, 7, -PI * 0.5, PI * 0.5, 12, Color("6fa8ff"), 3.0, true)
		for i in 3:
			_pen.draw_line(at + Vector2(-5, -5 + i * 5), at + Vector2(-15, -5 + i * 5), Color("6fa8ff"), 2.0, true)


# Four tires seen from above. A flat one is red, crossed out and never the only cue.
func _shows_tires() -> bool:
	var tires: Variant = _state.get("tires")
	if tires == null or tires.size() != 4: return false
	return _detail == 2 or minf(minf(tires[0], tires[1]), minf(tires[2], tires[3])) <= 0.75


func _tires(c: Vector2) -> void:
	if not _shows_tires(): return
	var tires = _state.tires
	_pen.draw_rect(Rect2(c - Vector2(10, 22), Vector2(20, 44)), Color(WHITE, 0.16))
	_pen.draw_rect(Rect2(c - Vector2(7, 6), Vector2(14, 16)), Color(WHITE, 0.22))
	for i in 4:
		var at = c + Vector2(-14 if i % 2 == 0 else 14, -15 if i < 2 else 15)
		var good = float(tires[i])
		var tint = WHITE.lerp(gold, clampf((1.0 - good) * 3.0, 0.0, 1.0)) if good > 0.5 else red
		_pen.draw_rect(Rect2(at - Vector2(4, 8), Vector2(8, 16)), tint)
		if good <= 0.5:
			_pen.draw_line(at + Vector2(-7, -7), at + Vector2(7, 7), WHITE, 2.0, true)
			_pen.draw_line(at + Vector2(7, -7), at + Vector2(-7, 7), WHITE, 2.0, true)


func _announcement() -> void:
	var countdown = float(_state.get("countdown", 0.0))
	var mid = _view.x * 0.5
	_origin(Vector2.ZERO)
	if countdown > 0.0:
		var pulse = 1.0 - (ceilf(countdown) - countdown)
		var k = 1.30 + pulse * pulse * 0.32
		var c = Vector2(mid, _view.y * 0.34)
		_bar(c.x - 129, c.y - 3, 54, 6, 3, red)
		_bar(c.x + 72, c.y - 3, 54, 6, 3, red)
		var number = clampi(ceili(countdown), 1, 3)
		var start = c - Vector2(48 if number == 1 else 30, 40) * k
		_origin(start + Vector2(1, 5), k)
		_digit(number, shade, false)
		_origin(start, k)
		_digit(number, WHITE, false)
		return
	var message: String = Badini.localize(_state.get("message", ""))
	if not message.is_empty() and not _touch:
		var px = 23 if _italic.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x < 445 else 17
		var w = minf(460, _italic.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 44)
		var y = maxf(_view.y * 0.19, _center_y + 34.0)
		_bar(mid - w * 0.5 - 5, y - 28, w, 39, 10, shade)
		_bar(mid - w * 0.5 - 5, y - 28, 5, 39, 10, red)
		_text(message, mid - w * 0.5 + 9, y, px, WHITE, true, w - 18, HORIZONTAL_ALIGNMENT_CENTER)
