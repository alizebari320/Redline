extends "res://core/module.gd"
## On-screen driving controls. Fingers become the same named actions that the keyboard
## and gamepad use, so the rest of the game cannot tell the difference.
## The page "touch_layout" borrows the same buttons through edit().

const Badini = preload("res://core/badini.gd")
const Platform = preload("res://mobile/platform.gd")
const Layout = preload("res://mobile/layout.gd")
const Tilt = preload("res://mobile/tilt.gd")
const Icons = preload("res://mobile/icons.gd")
const Actions = preload("res://core/input_actions.gd")
const ButtonSheet = preload("res://mobile/button_sheet.gd")
const LIVE := ["drive", "countdown"]
const DEVICE := 77 # marks events made here, so they never mix with a real keyboard
const WHITE := Color("f4f9ff")
const INK := Color(0.012, 0.025, 0.06)
const OPACITY := [0.25, 0.4, 0.6, 0.8, 1.0]
## Held buttons and the actions they keep pressed. Nitro also applies throttle.
const HOLDS := {"gas": ["throttle"], "brake": ["brake"], "handbrake": ["handbrake"], "nitro": ["nitro", "throttle"],
	"look_back": ["look_back"], "clutch": ["clutch"]}
## These interrupt the drive, so they act when the finger lifts: a thumb that lands on
## them by accident can still slide away.
const ON_LIFT := ["reset", "repair"]
## Behind the "more" button.
const EXTRA := ["lights", "high_beam", "hazards", "wipers", "radio", "signal_left", "signal_right", "hud", "photo"]
const CAPTIONS := {"gas": "GAS", "brake": "BRAKE", "handbrake": "DRIFT", "nitro": "NITRO", "clutch": "CLUTCH", "interact": "USE",
	"lights": "LIGHTS", "high_beam": "HIGH", "hazards": "HAZARD", "wipers": "WIPERS", "radio": "RADIO", "signal_left": "LEFT",
	"signal_right": "RIGHT", "hud": "GAUGES", "photo": "PHOTO", "chat": "LOBBY", "repair": "REPAIR", "cockpit": "INSIDE"}
const NAMES := {"steer_left": "Steer left", "steer_right": "Steer right", "gas": "Accelerator", "brake": "Brake / reverse", "handbrake": "Drift",
	"nitro": "Nitro", "pause": "Pause", "camera": "Camera", "cockpit": "Cockpit view", "repair": "Repair", "reset": "Return to road", "more": "More", "look_back": "Look back",
	"horn": "Horn", "interact": "Use / enter", "shift_up": "Shift up", "shift_down": "Shift down", "clutch": "Clutch"}
const STEER_OUT := 5.5 # full lock takes about a fifth of a second
const STEER_BACK := 9.0
const SLIP := 34.0 # a thumb may stray this far before a button lets go
const LOOK_START := 18.0
const LOOK_FULL := 130.0
const POPUP_TIME := 6.0
const SHADOW := [Vector2(-1.5, -1.5), Vector2(1.5, -1.5), Vector2(-1.5, 1.5), Vector2(1.5, 1.5)]

var view := Control.new()
var rects := {} # button -> touch area on the canvas
var tilt := Tilt.new()
var steer := 0.0
var editing := false
var sensing := false # the calibration page is open
var selected := "gas"
var latched := {} # buttons that ui/assist.gd keeps pressed after a tap

var _layer := CanvasLayer.new()
var _state := "loading"
var _pad := false
var _on := false
var _tilting := false
var _open := false # the extra buttons
var _idle := 0.0
var _parked := false
var _extra := {}
var _fingers := {} # index -> {"key", "group", "at", "from", "gas"}
var _stale := {} # fingers left over from before a menu opened
var _sent := {} # action -> strength
var _down := {} # button -> true
var _grab := Vector2.ZERO
var _dragging := -1 # finger that moves a button in the editor
var _safe := Rect2()
var _auto_shown := false
var _check := 0.0
var _extent := Vector2.ZERO
var _plate := StyleBoxFlat.new()
var _sheet := ButtonSheet.new()
var _pictures := Control.new() # draws the sheet, whose colors already include their opacity
var _font: Font = preload("res://fonts/barlow/Barlow-Bold.ttf")


func setup(owner) -> void:
	super(owner)
	# Before main.gd takes its step. As its child the buttons came after it, and every
	# touch reached the car one step late.
	process_physics_priority = -100
	Badini.support(_font)
	_layer.layer = 2
	add_child(_layer)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.draw.connect(_paint)
	view.resized.connect(_resized)
	_layer.add_child(view)
	_layer.add_child(_sheet)
	_pictures.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pictures.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pictures.show_behind_parent = true
	_pictures.material = CanvasItemMaterial.new()
	_pictures.material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_pictures.draw.connect(_paint_pictures)
	view.add_child(_pictures)
	view.hide()
	# A desktop started with "-- --touch" plays with the mouse as one finger.
	if "--touch" in OS.get_cmdline_user_args():
		Input.emulate_touch_from_mouse = true
	_state = game.game_state
	refresh()


func _exit_tree() -> void:
	release_all()


# --- For other systems --------------------------------------------------------------------

## The driver uses the buttons on the screen right now.
func active() -> bool:
	return _on and not editing


## Areas the buttons cover, in canvas coordinates. Empty while they are hidden.
func occupied() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if active():
		for key: String in rects: out.append(rects[key])
	return out


## Action (or "more") to its touch target, in pixels of the window.
func spots() -> Dictionary:
	var out := {}
	if not active():
		return out
	var pixels := view.get_viewport().get_final_transform()
	var shown := _targets()
	for key: String in shown:
		out["throttle" if key == "gas" else key] = pixels * (shown[key] as Rect2).get_center()
	var center: Vector2 = game.hud.minimap_center
	if game.hud.is_visible_in_tree() and center.is_finite() and _under(center).is_empty():
		out.map = pixels * center
	return out


# --- When to show -------------------------------------------------------------------------

func record() -> Dictionary:
	return game.profile.record("touch")


func buttons() -> Dictionary:
	var saved := record()
	if not saved.get("buttons") is Dictionary:
		saved.buttons = {}
	var layout: Dictionary = saved.buttons
	# Repair inherits the former Map button's position, size and opacity once.
	if layout.has("map"):
		if layout.map is Dictionary and not layout.get("repair") is Dictionary:
			layout.repair = layout.map
		layout.erase("map")
	return layout


func neutral() -> float:
	var value: Variant = record().get("neutral", 0.0)
	return clampf(value, -60.0, 60.0) if value is float or value is int else 0.0


func _wanted() -> bool:
	match int(game.profile.settings.touch_controls):
		1: return true
		2: return false
	return Platform.mobile() and not _pad


## Work out again what is on the screen and where.
func refresh() -> void:
	if game == null:
		return
	var was := active()
	_on = _state in LIVE and _wanted()
	view.visible = _on or editing
	if was and not active():
		release_all()
	Actions.touch = active()
	if not view.visible:
		return
	var settings: Dictionary = game.profile.settings
	var chosen: bool = settings.touch_steering == 1
	# A device without sensors keeps its steering buttons.
	_tilting = chosen and (tilt.working or Tilt.present())
	var gearbox: int = game.player.sim.gearbox if active() else settings.gearbox
	_safe = Platform.safe_rect(view.size)
	if not _safe.has_area():
		return
	var mm := Layout.per_mm(view.size)
	rects = Layout.arrange(Layout.keys(_tilting, gearbox), _safe, Layout.SIZES[settings.touch_size] * Layout.factor(mm), Layout.least(mm), buttons(), settings.touch_side == 1)
	var names := EXTRA.duplicate()
	if game.mode == "online": names.append("chat")
	_extra.clear()
	var cell := maxf(Layout.least(mm), 84.0 * Layout.factor(mm))
	var spots_free := Layout.popup(names.size(), rects.more, _safe, cell, rects.values())
	for i in spots_free.size(): _extra[names[i]] = spots_free[i]
	# Buttons may have moved away from under a finger.
	for index: int in _fingers: _place(_fingers[index])
	view.queue_redraw()


## Turning or folding the device puts other buttons under the thumbs, so they let go.
## A navigation bar that slides in only moves the buttons a little.
func _resized() -> void:
	var change := (view.size - _extent).abs()
	if change.x > _extent.x * 0.12 or change.y > _extent.y * 0.12: release_all()
	_extent = view.size
	refresh()


func state_changed(state: String) -> void:
	# Keep the thumbs on the pedals when the countdown ends; everything else lets go.
	if not (state in LIVE and _state in LIVE):
		release_all()
	_state = state
	refresh()


func settings_changed(_settings: Dictionary) -> void:
	refresh()


func reset_drive() -> void:
	_parked = false
	_open = false
	steer = 0.0


func _notification(what: int) -> void:
	# Also on the way back: whatever went down before the switch has long been lifted.
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_sheet.forget()
		view.queue_redraw()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_RESUMED]:
		release_all()
		_stale.clear() # nobody reports fingers that lift while the game is away


func frame(dt: float) -> void:
	if not view.visible:
		return
	_check -= dt
	if _check <= 0.0: # turning the device around moves the cutout without a new size
		_check = 0.5
		if Platform.safe_rect(view.size) != _safe or (game.profile.settings.touch_steering == 1) and (tilt.working or Tilt.present()) != _tilting \
				or active() and (rects.has("shift_up") != (game.player.sim.gearbox > 0) or rects.has("clutch") != (game.player.sim.gearbox == 2)):
			refresh()
	if _open:
		_idle += dt
		if _idle > POPUP_TIME: _popup(false)
	# Press, release and popup changes already invalidate the canvas.
	var automatic := _auto_gas()
	if automatic != _auto_shown:
		_auto_shown = automatic
		view.queue_redraw()


# --- Actions ------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if game == null:
		return
	if sensing or _on and game.profile.settings.touch_steering == 1:
		tilt.step(dt)
	if active():
		step(dt)


## Turn fingers into action strengths.
func step(dt: float) -> void:
	var goal := float(_down.has("steer_right")) - float(_down.has("steer_left"))
	if _tilting:
		goal = Tilt.steer(tilt.angle, neutral(), game.profile.settings.tilt_range)
		steer = lerpf(steer, goal, 1.0 - exp(-25.0 * dt))
	else:
		if goal * steer < 0.0: steer = 0.0 # changing sides starts from the middle
		# Short taps should trim the line at speed, with full lock still
		# reachable on a sustained hold. Never slow the release or the tilt path.
		var rate := STEER_OUT
		if game.profile.settings.countersteer == 1:
			rate *= lerpf(1.0, 0.58, smoothstep(45.0, 160.0, game.player.speed))
		steer = move_toward(steer, goal, dt * (STEER_BACK if absf(goal) < absf(steer) else rate))
	var wish := {}
	if steer > 0.002: wish.steer_right = steer
	elif steer < -0.002: wish.steer_left = -steer
	for key: String in _down:
		for action: String in HOLDS.get(key, []): wish[action] = 1.0
	for index: int in _fingers:
		var finger: Dictionary = _fingers[index]
		if finger.gas and not finger.key.is_empty(): wish.throttle = 1.0
		if finger.group == "look":
			var turn: Vector2 = finger.at - finger.from
			turn = turn.normalized() * clampf((turn.length() - LOOK_START) / LOOK_FULL, 0.0, 1.0)
			if turn.x > 0.02: wish.look_right = turn.x
			elif turn.x < -0.02: wish.look_left = -turn.x
			if turn.y < -0.02: wish.look_up = -turn.y
			elif turn.y > 0.02: wish.look_down = turn.y
	# Coming to a stop on purpose waits there, for fuel or a parking bay.
	if wish.has("throttle"): _parked = false
	elif _state == "drive" and game.player.speed < 3.0 and (wish.has("brake") or wish.has("handbrake")): _parked = true
	if _auto_gas() and not wish.has("brake"): wish.throttle = 1.0
	if wish.has("brake") and not _down.has("gas"): wish.erase("throttle")
	_send(wish)


func _auto_gas() -> bool:
	return game.profile.settings.touch_gas == 1 and not _parked and _state == "drive"


func _send(wish: Dictionary) -> void:
	for action: String in _sent.keys():
		if not wish.has(action):
			_sent.erase(action)
			_let_go(action)
	for action: String in wish:
		if _sent.get(action, -1.0) != wish[action]:
			_sent[action] = wish[action]
			Input.action_press(action, wish[action])


## Releasing an action also forgets its keys, so hand back the ones still down.
func _let_go(action: String) -> void:
	if not InputMap.has_action(action):
		return
	Input.action_release(action)
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and Input.is_physical_key_pressed(event.physical_keycode):
			var again: InputEventKey = event.duplicate()
			again.keycode = event.physical_keycode
			again.pressed = true
			again.echo = true
			Input.parse_input_event(again)


func _event(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.device = DEVICE
	event.action = action
	event.pressed = pressed
	event.strength = float(pressed)
	Input.parse_input_event(event)


## Let go of everything. Fingers still on the glass belong to nobody until they lift.
func release_all() -> void:
	for index: int in _fingers: _stale[index] = true
	_fingers.clear()
	_dragging = -1
	_press_changes({})
	_send({})
	steer = 0.0
	_open = false


# --- Fingers ------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if game == null or not game.world_ready:
		return
	if editing:
		if _edit_input(event): get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed or event is InputEventJoypadMotion and absf(event.axis_value) > 0.3:
		if not _pad:
			_pad = true
			refresh()
		return
	if event is InputEventMouse:
		# The engine repeats the first finger as a mouse; menus want that, driving does not.
		if event.device == InputEvent.DEVICE_ID_EMULATION and (active() or not _stale.is_empty()):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if _touch(event.index, event.position, event.pressed and not event.canceled, event.canceled):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _fingers.has(event.index):
			_drag(_fingers[event.index], event.position)
			get_viewport().set_input_as_handled()
		elif _stale.has(event.index):
			get_viewport().set_input_as_handled()


func _touch(index: int, at: Vector2, pressed: bool, canceled := false) -> bool:
	if not pressed:
		var known := _fingers.has(index) or _stale.has(index)
		var chosen: String = _fingers[index].key if _fingers.has(index) else ""
		_fingers.erase(index)
		_stale.erase(index)
		_collect()
		if chosen in ON_LIFT and not canceled: _act(chosen)
		return known
	_stale.erase(index)
	# Waking the touch layout can put a button over the visible minimap.
	# Only consider buttons that were already shown when the finger landed.
	var key := _under(at) if active() else ""
	if _pad and _state in LIVE:
		_pad = false
		game.using_pad = false
		refresh()
	if not active():
		return false
	game.using_pad = false
	if key.is_empty() and game.hud.minimap_contains(view.get_viewport().get_final_transform() * at):
		key = "map"
	var finger := {"key": key, "group": "", "at": at, "from": at, "gas": key == "gas"}
	if key in Layout.STEER: finger.group = "steer"
	elif key in Layout.PEDALS: finger.group = "pedal"
	elif key.is_empty():
		var free := _fingers.values().all(func(other: Dictionary) -> bool: return other.group != "look")
		finger.group = "look" if free else ""
	_fingers[index] = finger
	_idle = 0.0
	_collect()
	if not key.is_empty(): _tap(key)
	return true


func _drag(finger: Dictionary, at: Vector2) -> void:
	finger.at = at
	_place(finger)
	_collect()


## The button a finger is on now. Steering and pedals can be slid across.
func _place(finger: Dictionary) -> void:
	var group: Array = {"steer": Layout.STEER, "pedal": Layout.PEDALS}.get(finger.group, [])
	if finger.group == "look" or group.is_empty() and finger.key.is_empty():
		return
	if group.is_empty():
		# Buttons with one job let go for good when the finger leaves them.
		var area: Rect2 = _targets().get(finger.key, Rect2())
		if not area.grow(SLIP).has_point(finger.at): finger.key = ""
		return
	var best := ""
	var least := SLIP
	for key: String in group:
		if not rects.has(key): continue
		var area: Rect2 = rects[key]
		var gap: float = finger.at.distance_to(finger.at.clamp(area.position, area.end))
		if gap < least or gap == least and key == finger.key:
			least = gap
			best = key
	finger.key = best
	# Sliding on to drift or nitro keeps the throttle, unless the brake came in between.
	if best == "gas": finger.gas = true
	elif best == "brake": finger.gas = false


## Buttons that can be hit now. The extra buttons cover what is under them.
func _targets() -> Dictionary:
	if not _open:
		return rects
	var out := _extra.duplicate()
	for key: String in rects:
		if key == "more" or not _extra.values().any(func(area: Rect2) -> bool: return area.intersects(rects[key])):
			out[key] = rects[key]
	return out


func _under(at: Vector2) -> String:
	var targets := _targets()
	for key: String in targets:
		if targets[key].has_point(at): return key
	return ""


func _collect() -> void:
	var now := {}
	for index: int in _fingers:
		if not _fingers[index].key.is_empty(): now[_fingers[index].key] = true
	_press_changes(now)


func _press_changes(now: Dictionary) -> void:
	for key: String in now:
		if not _down.has(key):
			_buzz()
			if key == "horn": _event("horn", true)
	if _down.has("horn") and not now.has("horn"): _event("horn", false)
	if now == _down: return
	_down = now
	view.queue_redraw()


func _buzz() -> void:
	if game.profile.settings.haptics == 1 and OS.has_feature("mobile"):
		Input.vibrate_handheld(14)


## Buttons that act once, the moment they are touched, except ON_LIFT.
func _tap(key: String) -> void:
	if key == "more":
		_popup(not _open)
	elif key == "chat":
		game.command("page:lobby")
	elif not HOLDS.has(key) and key not in Layout.STEER and key != "horn" and key not in ON_LIFT:
		if key == "photo": _popup(false)
		_act(key)


func _act(key: String) -> void:
	_event(key, true)
	_event(key, false)


func _popup(open: bool) -> void:
	_open = open
	_idle = 0.0
	view.queue_redraw()


# --- Editing ------------------------------------------------------------------------------

func edit(on: bool) -> void:
	release_all()
	editing = on
	refresh()
	if on and not rects.has(selected): selected = "gas"


## Remember something about one button: position, "size" or "opacity".
func customize(key: String, values: Dictionary) -> void:
	var all := buttons()
	if not all.get(key) is Dictionary: all[key] = {}
	all[key].merge(values, true)
	refresh()


func reset_button(key: String) -> void:
	buttons().erase(key)
	refresh()


func reset_all() -> void:
	buttons().clear()
	refresh()


func trait_of(key: String, what: String) -> float:
	var entry: Variant = buttons().get(key)
	return Layout._number(entry, what, 1.0) if entry is Dictionary else 1.0


func calibrate(level: bool = false) -> bool:
	if not level and not tilt.working:
		return false
	record().neutral = 0.0 if level else snappedf(tilt.angle, 0.1)
	return true


func _edit_input(event: InputEvent) -> bool:
	var finger := -1
	if event is InputEventScreenTouch or event is InputEventScreenDrag: finger = event.index
	elif event is InputEventMouse:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return _dragging >= 0 or not _under(event.position).is_empty()
		finger = 1000
	else:
		return false
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		if finger != _dragging: return false
		var size: Vector2 = rects[selected].size
		var low := _safe.position + size * 0.5
		var at: Vector2 = (event.position - _grab).clamp(low, low.max(_safe.end - size * 0.5))
		rects[selected] = Rect2(at - size * 0.5, size)
		view.queue_redraw()
		return true
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if event.pressed:
		if _dragging >= 0: return true
		var key := _under(event.position)
		if key.is_empty(): return false
		selected = key
		_dragging = finger
		_grab = event.position - rects[key].get_center()
		_buzz()
		game.interface.queue_redraw()
		view.queue_redraw()
		return true
	if finger != _dragging: return false
	_dragging = -1
	if not event.is_canceled():
		_drop(selected, rects[selected].get_center())
	refresh()
	return true


## Keep a new position, or the nearest free one.
func _drop(key: String, at: Vector2) -> void:
	customize(key, Layout.pin(at, _safe))
	customize(key, Layout.pin(rects[key].get_center(), _safe))
	game._save()


# --- Drawing ------------------------------------------------------------------------------

func _paint() -> void:
	if editing:
		view.draw_rect(_safe.grow(-1.0), Color(WHITE, 0.25), false, 1.0)
	_pictures.queue_redraw()
	if editing: # the buttons move and change under the finger
		for key: String in rects: _button(view, key, rects[key], _held(key))
	for index: int in _fingers:
		var finger: Dictionary = _fingers[index]
		if finger.group == "look" and finger.at.distance_to(finger.from) > LOOK_START:
			view.draw_arc(finger.from, 44.0, 0, TAU, 32, Color(WHITE, 0.35), 2.0, true)
			view.draw_circle(finger.from + (finger.at - finger.from).limit_length(44.0), 14.0, Color(WHITE, 0.45), true, -1.0, true)


func _paint_pictures() -> void:
	if editing: return
	var targets := _targets()
	var settings: Dictionary = game.profile.settings
	var look := [settings.touch_opacity, settings.contrast, game.hud.ice, game.hud.red, game.hud.gold, Badini.enabled]
	for key: String in targets: look.append(trait_of(key, "opacity"))
	_sheet.prepare(targets, view.get_viewport().get_final_transform().get_scale().x, look, _button)
	for key: String in targets: _sheet.paint(_pictures, key, _held(key))


func _held(key: String) -> bool:
	return _down.has(key) or key == "more" and _open or key == "gas" and active() and _auto_gas() and not _down.has("brake") or latched.has(key)


func _button(on: CanvasItem, key: String, area: Rect2, held: bool) -> void:
	var settings: Dictionary = game.profile.settings
	var contrast: bool = settings.contrast == 1
	var chosen := editing and key == selected
	var alpha: float = clampf(OPACITY[settings.touch_opacity] * trait_of(key, "opacity"), 0.12, 1.0)
	if contrast or chosen: alpha = maxf(alpha, 0.9)
	var accent: Color = {"brake": game.hud.red, "handbrake": game.hud.gold}.get(key, game.hud.ice)
	var strong := 0.5 + 0.5 * alpha # the symbol stays readable when the plate fades
	var radius := minf(area.size.x, area.size.y) * 0.5
	var middle := area.get_center()
	# The road stays visible through the button. What makes it readable is a light line
	# inside a dark one: on snow the dark ring shows, at night the light one.
	var fill := Color(INK, 0.85 if contrast else 0.30 * alpha)
	var line := Color(accent if chosen or key in Layout.PEDALS + Layout.STEER else WHITE, 1.0 if chosen or contrast else strong)
	var width := 4.0 if chosen else 2.5
	if held: # filled, thicker and a little larger, so the color is not the only sign
		fill = Color(accent, 0.45 + 0.25 * alpha)
		line = Color(WHITE, 1.0)
		width = 5.0
		area = area.grow(3.0)
	var dark := Color(INK, 0.35 + 0.35 * alpha)
	var steering := key in Layout.STEER
	if steering or key in ["gas", "brake", "clutch"]:
		var bevel := roundi(radius * (0.65 if steering else 0.43))
		var skew := 0.0 if steering else 0.055
		area = area.grow_individual(-5, -4, -5, -4)
		_pad_shape(on, area.grow(2.5), Color.TRANSPARENT, dark, width + 5.0, bevel + 2, skew)
		_pad_shape(on, area, fill, line, width, bevel, skew)
	else:
		if held: radius += 3.0
		on.draw_circle(middle, radius - 3.0, fill, true, -1.0, true)
		on.draw_arc(middle, radius - 4.0, 0, TAU, 48, dark, width + 5.0, true)
		on.draw_arc(middle, radius - 4.0, 0, TAU, 48, line, width, true)
	var tint := Color(WHITE, 1.0 if held else strong)
	if key in ["handbrake", "nitro"] and not held: tint = Color(accent, strong)
	var caption := Badini.localize(CAPTIONS.get(key, ""))
	var px := clampi(roundi(radius * 0.27), 11, 18)
	var lift := 0.0 if caption.is_empty() else px * 0.55
	var mark := radius * (0.62 if caption.is_empty() else 0.5)
	for side: Vector2 in SHADOW: Icons.draw(on, key, middle - Vector2(0, lift) + side, mark, Color(INK, 0.30 * strong))
	Icons.draw(on, key, middle - Vector2(0, lift), mark, tint)
	if not caption.is_empty():
		var room := radius * 1.6
		var length := _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if length > room: px = maxi(9, floori(px * room / length))
		var at := Vector2(middle.x - room * 0.5, middle.y + (radius * 0.74 if radius < 60.0 else radius * 0.7))
		on.draw_string_outline(_font, at, caption, HORIZONTAL_ALIGNMENT_CENTER, room, px, 5, Color(INK, 0.75 * strong))
		on.draw_string(_font, at, caption, HORIZONTAL_ALIGNMENT_CENTER, room, px, tint)


func _pad_shape(on: CanvasItem, area: Rect2, fill: Color, line: Color, width: float, bevel: int, skew: float) -> void:
	_plate.bg_color = fill
	_plate.draw_center = fill.a > 0.0
	_plate.border_color = line
	_plate.set_border_width_all(roundi(width))
	_plate.set_corner_radius_all(bevel)
	_plate.skew = Vector2(skew, 0.0)
	_plate.anti_aliasing_size = 1.0
	on.draw_style_box(_plate, area)
