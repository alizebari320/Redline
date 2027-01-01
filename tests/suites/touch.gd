extends RefCounted
## On-screen driving controls and switching between touch, mouse, keys and gamepad.

const Platform = preload("res://mobile/platform.gd")
const Layout = preload("res://mobile/layout.gd")
const Tilt = preload("res://mobile/tilt.gd")
const Actions = preload("res://core/input_actions.gd")


class Listener extends "res://core/module.gd":
	var heard: Array
	func action(name: String) -> bool:
		heard.append(name)
		return true


var t
var game
var touch


func run(harness) -> void:
	t = harness
	_layouts()
	_tilt_maths()
	game = await t.launch()
	if not game:
		return
	touch = game.module("touch")
	await _desktop()
	Platform.forced = 1
	touch.refresh()
	await _buttons()
	await _sliding()
	await _letting_go()
	await _stuck()
	await _sheet()
	await _migration()
	await _cockpit()
	await _holding()
	await _minimap()
	await _one_shots()
	await _look()
	await _automatic()
	await _tilting()
	await _gears()
	await _mixed()
	await _editor()
	await _trial()
	Platform.forced = -1
	Platform.forced_insets = Vector4(-1, -1, -1, -1)
	touch.refresh()
	await t.close(game)
	t._check(not Actions.touch, "prompts name keys again")


func setting(key: String, value: int) -> void:
	game.change_setting(key, value - game.profile.settings[key])


func frames(count: int) -> void:
	for i in count: await t.physics_frame
	await t.process_frame


func centre(key: String) -> Vector2:
	return (touch._targets()[key] as Rect2).get_center()


func finger(index: int, at: Vector2, pressed: bool = true, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.canceled = canceled
	event.index = index
	event.position = touch.view.get_viewport().get_final_transform() * at
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func slide(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = touch.view.get_viewport().get_final_transform() * at
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(key: String) -> void:
	finger(5, centre(key))
	finger(5, Vector2.ZERO, false)


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func power(action: String) -> float:
	return Input.get_action_strength(action)


func apart(rects: Dictionary, safe: Rect2) -> bool:
	return Layout._fits(rects, safe)


func _layouts() -> void:
	var bad := []
	var small := []
	for extent: Vector2 in [Vector2(1280, 720), Vector2(1560, 720), Vector2(1680, 720), Vector2(1280, 960), Vector2(1280, 800)]:
		for inset: Vector4 in [Vector4.ZERO, Vector4(90, 0, 0, 30), Vector4(0, 0, 90, 30), Vector4(60, 20, 60, 40)]:
			var safe := Rect2(inset.x, inset.y, extent.x - inset.x - inset.z, extent.y - inset.y - inset.w)
			for size: float in Layout.SIZES:
				for least: float in [56.0, 84.0, 104.0]:
					for tilt in [false, true]:
						for gearbox in 3:
							var names := Layout.keys(tilt, gearbox)
							var rects := Layout.arrange(names, safe, size, least)
							if rects.size() != names.size() or not apart(rects, safe): bad.append([extent, inset, size, least, tilt, gearbox])
							for rect: Rect2 in rects.values():
								if size == 1.0 and minf(rect.size.x, rect.size.y) < least * 0.9: small.append([extent, inset, least, gearbox])
							var popup := Layout.popup(10, rects.more, safe, maxf(84.0, least), rects.values())
							if popup.size() != 10 or popup.any(func(area: Rect2) -> bool: return not safe.encloses(area) or area.intersects(rects.more)): bad.append(["popup", extent, inset, size])
	t._check(bad.is_empty(), "buttons never overlap or leave the safe area: %s" % [bad.slice(0, 3)])
	t._check(small.is_empty(), "targets keep a thumb's size: %s" % [small.slice(0, 3)])
	# Positions belong to an edge, so another screen or a turned one keeps them sensible.
	var narrow := Rect2(0, 0, 1280, 720)
	var wide := Rect2(80, 0, 1480, 700)
	var pinned := Layout.pin(Vector2(1200, 300), narrow)
	t._check(Layout.unpin(pinned, narrow).is_equal_approx(Vector2(1200, 300)) and Layout.unpin(pinned, wide).is_equal_approx(Vector2(1480, 290)), "positions follow their edge")
	var crowd := {}
	for name in Layout.keys(false, 2): crowd[name] = {"h": 1.0, "v": 1.0, "x": -60.0, "y": -60.0, "size": 1.3}
	t._check(apart(Layout.arrange(Layout.keys(false, 2), wide, 1.0, 84.0, crowd), wide), "even buttons stacked on one spot are separated")
	var broken := {"gas": {"x": "far", "y": NAN, "size": {}, "h": 9}, "brake": 4}
	t._check(apart(Layout.arrange(Layout.keys(false, 0), narrow, 1.0, 84.0, broken), narrow), "a damaged save still gives a layout")


func lean(degrees: float, back: float = 0.0) -> Vector3:
	return Vector3(sin(deg_to_rad(degrees)), -cos(deg_to_rad(degrees)) * cos(back), -cos(deg_to_rad(degrees)) * sin(back)) * 9.8


func _tilt_maths() -> void:
	t._check(absf(Tilt.roll(lean(20.0)) - 20.0) < 0.1 and absf(Tilt.roll(lean(-20.0, 0.9)) + 20.0) < 0.1, "tilt is measured however far the device leans back")
	t._check(Tilt.steer(1.5, 0.0, 2) == 0.0 and Tilt.steer(27.0, 0.0, 2) == 1.0 and Tilt.steer(-60.0, 0.0, 2) == -1.0, "dead zone and full lock")
	t._check(Tilt.steer(12.0, 0.0, 4) > Tilt.steer(12.0, 0.0, 0) and Tilt.steer(15.0, 15.0, 2) == 0.0 and Tilt.steer(5.0, 15.0, 2) < 0.0, "sensitivity and neutral position")
	Input.set_gravity(Vector3.ZERO)
	Input.set_accelerometer(Vector3.ZERO)
	var sensor := Tilt.new()
	sensor.step(0.016)
	t._check(not sensor.working, "no sensor is noticed")
	Input.set_accelerometer(lean(0.0))
	sensor.step(0.016)
	Input.set_accelerometer(lean(30.0))
	sensor.step(0.016)
	var slow := sensor.angle
	t._check(slow > 0.5 and slow < 12.0, "a jolt is smoothed: %.1f" % slow)
	for i in 60: sensor.step(0.016)
	t._check(absf(sensor.angle - 30.0) < 0.5, "and a held angle is reached without a gyroscope")
	# Turning clockwise, seen from the front, is a negative rate around the screen axis.
	var quick := Tilt.new()
	Input.set_accelerometer(lean(0.0))
	quick.step(0.016)
	Input.set_gyroscope(Vector3(0, 0, -2.0))
	Input.set_accelerometer(lean(2.0))
	quick.step(0.016)
	Input.set_gyroscope(Vector3.ZERO)
	t._check(quick.angle > 1.7, "the gyroscope answers at once: %.2f" % quick.angle)
	Input.set_accelerometer(Vector3.ZERO)


func _instruments() -> void:
	game.hud.audit = []
	await t.process_frame
	await t.process_frame
	var labels: Array = game.hud.audit.map(func(item): return item[0])
	game.hud.audit = null
	t._check("NITRO" in labels and "UNLIMITED" in labels and "CR" not in labels, "the HUD shows unlimited nitro and no credit balance")


func _desktop() -> void:
	game.start_mode("free")
	await _instruments()
	t._check(not touch.active() and not touch.view.visible and touch.occupied().is_empty() and touch.spots().is_empty(), "a desktop shows no buttons")
	var pixels: Transform2D = t.root.get_final_transform()
	var radar: Vector2 = Vector2(135, -148) * game.hud._scale + Vector2(0, game.hud.size.y)
	t._check(game.hud.minimap_contains(pixels * radar) and not game.hud.minimap_contains(pixels * Vector2.ZERO), "the desktop minimap accepts window coordinates")
	game.pause_drive()
	game.command("map")
	var ui = game.interface
	var close: Vector2 = ui.inset + ui.custom().CLOSE.get_center() * ui.unit
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = close
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		game._input(click)
	t._check(game.game_state == "pause", "clicking X returns to the pause menu that opened the map")
	game.command("resume")
	finger(0, Vector2(1200, 640))
	await frames(4)
	t._check(power("throttle") == 0.0, "and ignores touches")
	finger(0, Vector2(1200, 640), false)
	key(KEY_W, true)
	key(KEY_A, true)
	await frames(30)
	t._check(power("throttle") == 1.0 and power("steer_left") == 1.0 and game.player.speed > 2.0, "the keyboard drives")
	key(KEY_W, false)
	key(KEY_A, false)
	setting("touch_controls", 1)
	t._check(touch.active(), "Always shows them on a desktop as well")
	setting("touch_controls", 0)
	t._check(not touch.active(), "Automatic hides them there")


func _buttons() -> void:
	game.start_mode("free")
	await _instruments()
	t._check(touch.active() and touch.occupied().size() == touch.rects.size() and touch.rects.size() > 10, "a phone shows the buttons")
	t._check(touch.rects.has("repair") and not touch.rects.has("map"), "Repair takes the former Map button's place")
	t._check(touch.spots().throttle.is_equal_approx(touch.view.get_viewport().get_final_transform() * centre("gas")) and touch.spots().has("more"), "their places can be asked for")
	finger(0, centre("steer_left"))
	await frames(2)
	var early := power("steer_left")
	finger(1, centre("gas"))
	finger(2, centre("nitro"))
	await frames(40)
	t._check(early > 0.0 and early < 0.5, "steering builds up: %.2f" % early)
	t._check(power("steer_left") == 1.0 and power("throttle") == 1.0 and power("nitro") == 1.0, "steering, gas and nitro together")
	t._check(game.player.boosting and game.player.speed > 10.0 and game.player.steer_angle > 0.0, "and the car obeys all three")
	finger(2, Vector2.ZERO, false)
	await frames(2)
	t._check(power("nitro") == 0.0 and power("throttle") == 1.0 and power("steer_left") == 1.0, "lifting one finger releases one button")
	finger(0, Vector2.ZERO, false)
	finger(1, Vector2.ZERO, false)
	await frames(15)
	t._check(power("throttle") == 0.0 and power("steer_left") == 0.0 and touch._sent.is_empty(), "lifting all releases all")
	finger(0, centre("nitro"))
	await frames(3)
	t._check(power("throttle") == 1.0 and power("nitro") == 1.0 and game.player.boosting, "one finger on Nitro supplies its own throttle")
	finger(0, centre("nitro"), false)
	await frames(2)
	t._check(power("throttle") == 0.0 and power("nitro") == 0.0, "lifting the single finger releases both actions")
	finger(1, centre("brake"))
	await frames(2)
	t._check(power("brake") == 1.0 and power("throttle") == 0.0, "the brake works")
	for i in 400:
		if game.player.gear < 0: break
		await t.physics_frame
	await frames(30)
	t._check(game.player.gear < 0, "and holding it reverses")
	finger(1, Vector2.ZERO, false)


func _sliding() -> void:
	finger(0, centre("steer_left"))
	await frames(20)
	slide(0, centre("steer_right"))
	await frames(20)
	t._check(power("steer_left") == 0.0 and power("steer_right") == 1.0, "a thumb slides from left to right")
	slide(0, centre("steer_right") - Vector2(0, 400))
	await frames(15)
	t._check(power("steer_right") == 0.0, "sliding off lets go")
	slide(0, centre("steer_left"))
	await frames(15)
	t._check(power("steer_left") == 1.0, "and coming back steers again")
	finger(0, Vector2.ZERO, false)
	finger(1, centre("gas"))
	slide(1, centre("handbrake"))
	await frames(2)
	t._check(power("handbrake") == 1.0 and power("throttle") == 1.0, "from the gas onto drift keeps the power on")
	slide(1, centre("brake"))
	await frames(2)
	t._check(power("handbrake") == 0.0 and power("throttle") == 0.0 and power("brake") == 1.0, "from drift onto the brake")
	finger(1, Vector2.ZERO, false)
	finger(1, centre("look_back"))
	await frames(2)
	var held := power("look_back")
	slide(1, centre("look_back") + Vector2(300, 0))
	await frames(2)
	t._check(held == 1.0 and power("look_back") == 0.0, "look back is held")
	finger(1, Vector2.ZERO, false)
	await frames(15)


func _letting_go() -> void:
	finger(0, centre("steer_left"))
	finger(1, centre("gas"))
	await frames(10)
	tap("pause")
	await frames(2)
	t._check(game.game_state == "pause" and not touch.active() and touch.occupied().is_empty(), "the pause button pauses")
	t._check(power("throttle") == 0.0 and power("steer_left") == 0.0, "and nothing stays pressed")
	var page: int = game.interface.focus
	finger(0, Vector2.ZERO, false)
	finger(1, Vector2.ZERO, false)
	t._check(game.game_state == "pause" and game.interface.focus == page, "fingers lifted over the menu do not choose anything")
	game.command("resume")
	await frames(2)
	t._check(touch.active() and power("throttle") == 0.0, "driving resumes with everything released")
	finger(1, centre("gas"))
	await frames(2)
	touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t._check(power("throttle") == 0.0 and touch._fingers.is_empty(), "leaving the app releases the pedals")
	finger(1, Vector2.ZERO, false)
	game.start_mode("time")
	finger(1, centre("gas"))
	await frames(220)
	t._check(game.game_state == "drive" and power("throttle") == 1.0, "a pedal held through the countdown counts at the start")
	finger(1, Vector2.ZERO, false)
	game.start_mode("free")
	await frames(2)


func quiet() -> bool:
	return ["throttle", "brake", "steer_left", "steer_right", "handbrake", "nitro", "clutch", "look_back"].all(func(action: String) -> bool: return power(action) == 0.0 and not Input.is_action_pressed(action))


## Every way to lose a finger. Nothing may stay pressed afterwards.
func _stuck() -> void:
	var hold := func() -> void:
		finger(0, centre("steer_right"))
		finger(1, centre("gas"))
		finger(2, centre("brake"))
		finger(3, centre("handbrake"))
		await frames(20)
	await hold.call()
	t._check(power("steer_right") == 1.0 and power("brake") == 1.0 and power("throttle") == 1.0 and power("handbrake") == 1.0, "four fingers hold four buttons at once")
	for i in 4: finger(i, Vector2.ZERO, false, true)
	await frames(15)
	t._check(quiet() and touch._fingers.is_empty() and touch._stale.is_empty(), "a canceled gesture releases all four")
	for what: int in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_RESUMED]:
		await hold.call()
		touch.notification(what)
		var at_once := quiet()
		# The system may still report the old fingers moving and lifting.
		slide(1, centre("gas") + Vector2(4, 4))
		await frames(3)
		var later := quiet()
		for i in 4: finger(i, Vector2.ZERO, false)
		await frames(2)
		t._check(at_once and later and quiet(), "switching away lets go (%d)" % what)
		game.command("resume")
		await frames(2)
		finger(1, centre("gas"))
		await frames(2)
		t._check(power("throttle") == 1.0, "and the next touch works")
		finger(1, Vector2.ZERO, false)
		await frames(2)
	# A finger that goes down twice, because its first release got lost.
	finger(1, centre("gas"))
	finger(1, centre("steer_left"))
	await frames(20)
	t._check(power("throttle") == 0.0 and power("steer_left") == 1.0, "a lost release does not keep the old button")
	finger(1, Vector2.ZERO, false)
	await frames(15)
	# Turning the device: the picture changes its shape, or only the cutout its side.
	await hold.call()
	var size: Vector2 = touch.view.size
	touch.view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	touch.view.size = Vector2(size.x * 0.5, size.y)
	t._check(touch._fingers.is_empty(), "turning the device upright lets go")
	await frames(2)
	t._check(quiet(), "with nothing held")
	for i in 4: finger(i, Vector2.ZERO, false)
	touch.view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await frames(2)
	finger(1, centre("gas"))
	await frames(2)
	Platform.forced_insets = Vector4(0, 0, 60, 24)
	touch.refresh()
	t._check(touch._safe.end.x < touch.view.size.x - 20.0 and touch.rects.values().all(func(area: Rect2) -> bool: return touch._safe.encloses(area)), "all buttons stay clear of a cutout")
	await frames(2)
	t._check(power("throttle") == 1.0, "a cutout on the other side moves the pedal a little and keeps the thumb")
	finger(1, Vector2.ZERO, false)
	Platform.forced_insets = Vector4(-1, -1, -1, -1)
	touch.refresh()
	# Sliding across all four pedals, in the order that used to lose or keep the power.
	finger(1, centre("brake"))
	for step: Array in [["gas", 1.0, 0.0], ["handbrake", 1.0, 0.0], ["brake", 0.0, 1.0], ["handbrake", 0.0, 0.0], ["nitro", 1.0, 0.0]]:
		slide(1, centre(step[0]))
		await frames(2)
		t._check(power("throttle") == step[1] and power("brake") == step[2], "sliding on to %s" % step[0])
	finger(1, Vector2.ZERO, false)
	await frames(2)
	t._check(quiet(), "one release ends the slide")


## Pressing only swaps pictures. They are made again when a button looks different.
func _sheet() -> void:
	await frames(3)
	var before: int = touch._sheet.bakes
	for key in ["gas", "brake", "steer_left"]:
		finger(1, centre(key))
		await frames(3)
		finger(1, Vector2.ZERO, false)
		await frames(3)
	t._check(before > 0 and touch._sheet.bakes == before and touch._sheet._cells.size() == touch.rects.size(), "pressing a button draws none of them again")
	var inside := true
	var all: Array[Rect2] = []
	for cell: Array in touch._sheet._cells.values():
		for area: Rect2 in cell.slice(1):
			inside = inside and Rect2(Vector2.ZERO, touch._sheet.size).encloses(area) and not all.any(func(other: Rect2) -> bool: return other.intersects(area))
			all.append(area)
	t._check(inside, "every picture has its own place")
	for change: Array in [["touch_opacity", 4], ["touch_opacity", 2], ["contrast", 1], ["contrast", 0], ["language", 1], ["language", 0], ["touch_size", 4], ["touch_size", 2]]:
		before = touch._sheet.bakes
		var old: int = game.profile.settings[change[0]]
		setting(change[0], change[1])
		await frames(3)
		t._check(touch._sheet.bakes == before + int(old != change[1]), "%s %d draws them again once" % change)


## Layouts from earlier versions: everything stays where it was put.
func _migration() -> void:
	var safe: Rect2 = touch._safe
	# As version 2.1.0 wrote it: an own place right where the cockpit button would go.
	var spot: Rect2 = touch.rects.cockpit
	var old := {"gas": {"h": 1.0, "v": 1.0, "x": -560.0, "y": -300.0, "size": 1.2, "opacity": 0.5}, "horn": Layout.pin(spot.get_center(), safe),
		"nitro": {"size": 0.8}, "map": Layout.pin(Vector2(700, 360), safe), "gone": {"h": 0.0, "v": 0.0, "x": 50.0, "y": 50.0}, "reset": 7}
	var before: Dictionary = touch.rects.duplicate()
	game.profile.records.touch = {"buttons": JSON.parse_string(JSON.stringify(old)), "neutral": 3.0}
	touch.refresh()
	t._check(touch.rects.gas.get_center().is_equal_approx(safe.end + Vector2(-560, -300)) and absf(touch.rects.gas.size.x - before.gas.size.x * 1.2) < 0.1 and touch.trait_of("gas", "opacity") == 0.5, "an old pedal keeps its place, size and opacity")
	t._check(touch.rects.horn.get_center().is_equal_approx(spot.get_center()) and touch.rects.repair.get_center().distance_to(Vector2(700, 360)) < 1.0, "old buttons keep their place even where a new one wants to be")
	t._check(apart(touch.rects, safe) and touch.rects.has("cockpit") and touch.rects.size() == before.size(), "the new button finds room beside them")
	t._check(touch.rects.pause == before.pause and touch.rects.camera == before.camera and touch.rects.reset == before.reset and touch.neutral() == 3.0, "and nothing else has moved")
	game.profile.records.touch = {}
	# The other hand.
	setting("touch_side", 1)
	t._check(touch.rects.gas.get_center().x < safe.get_center().x and touch.rects.steer_left.get_center().x > safe.get_center().x and touch.rects.steer_left.position.x < touch.rects.steer_right.position.x and touch.rects.pause == before.pause, "steering can change sides")
	var bad := ""
	for extent: Vector2 in [Vector2(1280, 720), Vector2(1680, 720), Vector2(1280, 960)]:
		for gearbox in 3:
			for size: float in Layout.SIZES:
				var area := Rect2(60, 0, extent.x - 90, extent.y - 30)
				if not apart(Layout.arrange(Layout.keys(false, gearbox), area, size, 84.0, {}, true), area): bad += "%s %d %.1f  " % [extent, gearbox, size]
	t._check(bad.is_empty(), "and fits everywhere " + bad)
	setting("touch_side", 0)
	t._check(touch.rects.gas == before.gas, "and back")
	await frames(2)


## One button into the cockpit and out again, by touch, key and gamepad.
func _cockpit() -> void:
	setting("camera", 4)
	tap("cockpit")
	await frames(3)
	t._check(game.profile.settings.camera == 1 and game.camera.last_view == 1, "one tap sits down in the car")
	tap("cockpit")
	await frames(2)
	t._check(game.profile.settings.camera == 4, "and one more returns to the view from before")
	key(KEY_I, true)
	key(KEY_I, false)
	t._check(game.profile.settings.camera == 1, "the key does the same")
	setting("camera", 0)
	var bindings: Dictionary = game.profile.record("bindings")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_PADDLE1
	pad.pressed = true
	Actions.rebind("cockpit", pad, bindings)
	Actions.install(bindings)
	game._input(pad)
	t._check(game.profile.settings.camera == 1, "and so does a gamepad button")
	bindings.clear()
	Actions.install()
	setting("camera", 0)
	touch._pad = false
	game.using_pad = false
	touch.refresh()
	await frames(2)


## Nitro and accelerator without holding anything.
func _holding() -> void:
	setting("holding", 2)
	game.start_mode("free")
	await frames(2)
	tap("gas") # too short for a physics step: counts only once it was seen
	finger(1, centre("gas"))
	await frames(2)
	finger(1, Vector2.ZERO, false)
	await frames(20)
	t._check(power("throttle") == 1.0 and touch.latched.has("gas") and game.player.speed > 2.0, "a tap keeps the accelerator down")
	finger(2, centre("nitro"))
	await frames(2)
	finger(2, Vector2.ZERO, false)
	await frames(5)
	t._check(power("nitro") == 1.0 and game.player.boosting, "and nitro")
	finger(2, centre("brake"))
	await frames(4)
	t._check(power("throttle") == 0.0 and power("nitro") == 0.0 and power("brake") == 1.0, "the brake ends both")
	finger(2, Vector2.ZERO, false)
	await frames(10)
	t._check(quiet() and touch.latched.is_empty(), "for good")
	finger(1, centre("gas"))
	await frames(2)
	finger(1, Vector2.ZERO, false)
	await frames(2)
	tap("pause")
	await frames(3)
	t._check(quiet(), "a pause lets go")
	game.command("resume")
	await frames(3)
	t._check(quiet(), "and driving resumes released")
	setting("touch_controls", 2)
	setting("holding", 1)
	for i in 2:
		key(KEY_SHIFT, true)
		await frames(3)
		key(KEY_SHIFT, false)
		await frames(3)
		t._check(power("nitro") == float(i == 0), "the key turns nitro %s" % ["on", "off"][i])
	key(KEY_W, true)
	await frames(3)
	key(KEY_W, false)
	await frames(3)
	t._check(power("throttle") == 0.0, "only what was asked for stays down")
	setting("holding", 0)
	setting("touch_controls", 0)
	await frames(2)


func _minimap() -> void:
	var original: Rect2 = touch.rects.repair
	var before: Vector2 = game.hud.minimap_center
	# A saved Map button over the radar should move the radar out of its way.
	var legacy := Layout.pin(before, touch._safe)
	legacy["size"] = 1.2
	legacy["opacity"] = 0.7
	var saved: Dictionary = touch.buttons()
	saved["map"] = legacy
	touch.refresh()
	await t.process_frame
	await t.process_frame
	t._check(touch.buttons().get("repair") == legacy and not touch.buttons().has("map") and centre("repair").is_equal_approx(before), "Repair inherits a saved Map layout")
	game.player.damage = 0.5
	tap("repair")
	t._check(game.player.damage == 0.0 and game.game_state == "drive", "Repair fixes the car without opening the map")
	var pixels: Transform2D = t.root.get_final_transform()
	var center: Vector2 = game.hud.minimap_center
	t._check(touch.spots().get("map", Vector2.INF).is_equal_approx(pixels * center) and not game.hud.minimap_contains(pixels * before), "the target follows the relocated minimap")
	t._check(not game.hud.minimap_contains(pixels * (center + Vector2(70, 70) * game.hud._scale)), "the corners outside the round map stay clear")
	finger(0, center)
	finger(0, center, false)
	t._check(game.game_state == "map" and not game.hud.minimap_contains(pixels * center), "tapping the minimap opens the map and hides the HUD target")
	if game.game_state == "map":
		var ui = game.interface
		var close: Vector2 = ui.inset + ui.custom().CLOSE.get_center() * ui.unit
		finger(0, close)
		slide(0, close + Vector2.LEFT * 90)
		finger(0, close + Vector2.LEFT * 90, false)
		t._check(game.game_state == "map", "sliding off X cancels the touch")
		var camera: int = game.profile.settings.camera
		finger(0, close)
		t._check(game.game_state == "map" and not touch.active(), "pressing X keeps the driving buttons hidden until lift")
		finger(0, close, false)
		t._check(game.game_state == "drive" and touch.active(), "tapping X returns to driving")
		t._check(game.profile.settings.camera == camera, "X does not also press the camera button beneath it")
		if game.game_state == "map": game.command("back")
	touch.reset_button("repair")
	t._check(touch.rects.repair.is_equal_approx(original), "resetting Repair clears the inherited layout")
	await frames(2)


func _one_shots() -> void:
	var view: int = game.profile.settings.camera
	tap("camera")
	t._check(game.profile.settings.camera != view, "camera")
	setting("camera", 0)
	game.message = ""
	finger(5, centre("reset"))
	t._check(game.message.is_empty(), "return to road waits for the finger to lift")
	slide(5, centre("reset") + Vector2(0, 160))
	finger(5, Vector2.ZERO, false)
	t._check(game.message.is_empty(), "and a thumb that slides away does not use it")
	tap("reset")
	t._check(not game.message.is_empty(), "return to road")
	finger(1, centre("horn"))
	await frames(20)
	var honk: bool = game.module("lights").honking
	finger(1, Vector2.ZERO, false)
	await frames(20)
	t._check(honk and not game.module("lights").honking, "the horn sounds while held")
	t._check(touch.spots().has("more") and not touch.spots().has("photo"), "extra buttons are folded away")
	tap("more")
	t._check(touch.spots().has("photo"), "and unfold")
	var lamps: int = game.lights_override
	tap("lights")
	t._check(game.lights_override != lamps, "headlights")
	for extra: Array in [["hazards", 2], ["signal_left", -1], ["signal_right", 1]]:
		tap(extra[0])
		t._check(game.module("lights").signals == extra[1], extra[0])
	var wipers: int = game.module("lights").wiper_mode
	tap("wipers")
	t._check(game.module("lights").wiper_mode != wipers, "wipers")
	tap("high_beam")
	var station: int = game.profile.settings.radio
	tap("radio")
	t._check(game.profile.settings.radio != station, "radio")
	tap("hud")
	t._check(not game.hud_enabled and touch.active() and not touch.spots().has("map"), "instruments and minimap hide, buttons stay")
	tap("hud")
	tap("photo")
	t._check(game.game_state == "photo", "photo mode")
	game.command("back")
	# Every action has a touch target, apart from the four that come from dragging.
	setting("gearbox", 2)
	game.player.sim.gearbox = 2
	touch.refresh()
	var there: Dictionary = touch.spots()
	touch._popup(true)
	there.merge(touch.spots())
	touch._popup(false)
	var missing: Array = Actions.TABLE.keys().filter(func(action: String) -> bool: return not there.has(action) and not action in ["look_left", "look_right", "look_up", "look_down"])
	t._check(missing.is_empty(), "every action can be reached: %s" % [missing])
	setting("gearbox", 0)
	# "Use" reaches the modules like the key does.
	var probe: Array = []
	var listener := Listener.new()
	listener.heard = probe
	game.modules.listener = listener
	tap("interact")
	game.modules.erase("listener")
	listener.free()
	t._check(probe == ["interact"], "use: %s" % [probe])
	var coach = game.module("coach")
	t._check(coach.text("nitro").begins_with("NITRO") and coach.text("nitro").contains("unlimited") and coach.text("drive").contains("GAS"), "tips explain unlimited touch boost: " + coach.text("nitro"))
	t._check(coach.text("dent").contains("REPAIR") and coach.text("map").contains("minimap") and coach.text("map").contains("X"), "tips explain Repair and how to open and close the map")


func _look() -> void:
	finger(3, Vector2(640, 380))
	slide(3, Vector2(640 + 160, 380))
	await frames(3)
	t._check(power("look_right") > 0.9 and power("look_up") == 0.0, "dragging the open road looks around")
	finger(3, Vector2.ZERO, false)
	await frames(2)
	t._check(power("look_right") == 0.0, "and lets go")


func _automatic() -> void:
	setting("touch_gas", 1)
	game.start_mode("free")
	await frames(60)
	t._check(power("throttle") == 1.0 and game.player.speed > 5.0, "the car accelerates by itself")
	finger(1, centre("brake"))
	for i in 300:
		if touch._parked: break
		await t.physics_frame
	await frames(1)
	t._check(power("throttle") == 0.0 and power("brake") == 1.0, "braking takes over")
	finger(1, Vector2.ZERO, false)
	await frames(30)
	t._check(power("throttle") == 0.0, "a car that was stopped waits")
	tap("gas")
	await frames(1)
	finger(1, centre("gas"))
	await frames(2)
	finger(1, Vector2.ZERO, false)
	await frames(10)
	t._check(power("throttle") == 1.0, "until the pedal is touched")
	setting("touch_gas", 0)
	await frames(2)
	t._check(power("throttle") == 0.0, "Pedal gives it back")


func _tilting() -> void:
	setting("touch_steering", 1)
	await frames(3)
	t._check(touch.active() and touch.rects.has("steer_left"), "without a sensor the buttons stay")
	Input.set_gravity(lean(20.0, 0.6))
	await frames(80)
	t._check(not touch.rects.has("steer_left") and power("steer_right") > 0.4 and power("steer_left") == 0.0, "tilting right steers right: %.2f" % power("steer_right"))
	Input.set_gravity(lean(-20.0, 0.6))
	await frames(60)
	t._check(power("steer_left") > 0.4 and power("steer_right") == 0.0, "and left")
	t._check(touch.calibrate() and absf(touch.neutral() + 20.0) < 1.0, "calibration remembers how the device is held: %.1f" % touch.neutral())
	await frames(30)
	t._check(power("steer_left") == 0.0 and power("steer_right") == 0.0, "which is straight ahead now")
	game._save()
	game.profile._settle() # written on another thread
	var copy = game.Profile.new()
	copy.select_slot(game.profile.slot)
	copy.restore()
	t._check(absf(copy.record("touch").get("neutral", 0.0) + 20.0) < 1.0, "and saved for this driver")
	touch.calibrate(true)
	t._check(touch.neutral() == 0.0, "level resets it")
	Input.set_gravity(Vector3.ZERO)
	setting("touch_steering", 0)
	await frames(40)
	t._check(touch.rects.has("steer_left") and power("steer_left") == 0.0, "back to buttons")


func _gears() -> void:
	t._check(not touch.rects.has("shift_up"), "an automatic needs no gear buttons")
	setting("gearbox", 2)
	await frames(2)
	touch.refresh()
	t._check(touch.rects.has("shift_up") and touch.rects.has("clutch"), "a manual shows them")
	game.start_mode("free")
	await frames(2)
	var gear: int = game.player.gear
	finger(4, centre("clutch"))
	finger(1, centre("gas"))
	await frames(5)
	t._check(power("clutch") == 1.0, "clutch")
	tap("shift_up")
	await frames(20)
	t._check(game.player.gear == gear + 1, "shift up")
	tap("shift_down")
	await frames(20)
	t._check(game.player.gear == gear, "shift down")
	finger(4, Vector2.ZERO, false)
	finger(1, Vector2.ZERO, false)
	setting("gearbox", 0)
	await frames(2)


func _mixed() -> void:
	key(KEY_W, true)
	finger(1, centre("gas"))
	await frames(2)
	finger(1, Vector2.ZERO, false)
	await frames(2)
	t._check(power("throttle") == 1.0, "a key stays pressed when the same button is let go")
	key(KEY_W, false)
	await frames(2)
	t._check(power("throttle") == 0.0, "and releases normally")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X
	pad.pressed = true
	Input.parse_input_event(pad)
	Input.flush_buffered_events()
	t._check(not touch.active(), "a gamepad hides the buttons")
	pad = pad.duplicate()
	pad.pressed = false
	Input.parse_input_event(pad)
	await frames(3)
	var radar: Vector2 = game.hud.minimap_center
	finger(0, radar)
	finger(0, radar, false)
	t._check(game.game_state == "map", "the very first touch after controller use opens the visible minimap")
	if game.game_state == "map": game.command("back")
	t._check(touch.active() and not game.using_pad, "a touch brings them back")


func _editor() -> void:
	game.pause_drive()
	game.command("page:touch_layout")
	await frames(2)
	t._check(touch.editing and touch.view.visible and not touch.active(), "the layout page shows the buttons")
	var before: Rect2 = touch.rects.nitro
	finger(0, before.get_center() + Vector2(10, 0))
	slide(0, Vector2(300, 260))
	finger(0, Vector2(300, 260), false)
	var moved: Rect2 = touch.rects.nitro
	t._check(touch.selected == "nitro" and moved.get_center().distance_to(Vector2(290, 260)) < 2.0, "a button is dragged: %s" % moved.get_center())
	t._check(power("nitro") == 0.0 and game.game_state == "touch_layout", "without pressing it")
	var gas: Vector2 = touch.rects.gas.get_center()
	finger(0, moved.get_center())
	slide(0, gas)
	finger(0, gas, false)
	t._check(apart(touch.rects, touch._safe), "dropping it on another one finds a free place")
	finger(0, touch.rects.nitro.get_center())
	slide(0, Vector2(-500, 260))
	finger(0, Vector2(-500, 260), false)
	t._check(touch._safe.encloses(touch.rects.nitro), "it cannot leave the screen")
	var ui = game.interface
	var width: float = touch.rects.nitro.size.x
	for row: Dictionary in ui.panel.duplicate():
		if row.key in ["size", "opacity"]:
			var at: Vector2 = ui.inset + ui.row_rect(row).get_center() * ui.unit + Vector2(ui.row_rect(row).size.x * 0.45, 0) * ui.unit
			finger(0, at)
			finger(0, at, false)
	t._check(touch.rects.nitro.size.x > width and touch.trait_of("nitro", "opacity") > 1.0, "size and opacity by touch")
	var place: Rect2 = touch.rects.nitro
	var copy = game.Profile.new()
	copy.select_slot(game.profile.slot)
	copy.restore()
	t._check(copy.record("touch").get("buttons", {}).has("nitro"), "the layout is saved with the driver")
	game.profile.records.touch = copy.record("touch")
	touch.refresh()
	t._check(touch.rects.nitro.is_equal_approx(place), "and comes back the same")
	Platform.forced_insets = Vector4(80, 0, 0, 24)
	touch.refresh()
	var left: Rect2 = touch.rects.nitro
	t._check(apart(touch.rects, touch._safe) and left.position.x >= 80.0, "a cutout on the left moves it along")
	Platform.forced_insets = Vector4(-1, -1, -1, -1)
	touch.refresh()
	ui._activate("reset_all")
	t._check(touch.rects.nitro.is_equal_approx(before) and touch.buttons().is_empty(), "reset puts everything back")
	ui._activate("tilt")
	await frames(2)
	t._check(not touch.view.visible and ui.panel.any(func(row: Dictionary) -> bool: return row.key == "calibrate"), "tilt calibration")
	Input.set_gravity(lean(9.0))
	await frames(60)
	ui._activate("calibrate")
	t._check(absf(touch.neutral() - 9.0) < 0.6, "takes the angle the device is held at: %.1f" % touch.neutral())
	Input.set_gravity(Vector3.ZERO)
	ui._activate("level")
	ui._activate("done")
	t._check(game.game_state == "touch_layout" and touch.editing, "returns to the buttons")
	ui._activate("done")
	t._check(game.game_state == "pause" and not touch.editing and not touch.view.visible, "and then to the menu")
	game.command("resume")
	await frames(2)
	t._check(touch.active(), "driving again")


## One whole time trial with two thumbs.
func _trial() -> void:
	setting("traffic", 0)
	game.start_mode("time")
	finger(0, Vector2(400, 420))
	finger(0, Vector2(400, 420), false)
	finger(1, centre("gas"))
	var on := ""
	var braking := false
	var steps := 0
	while game.game_state in ["countdown", "drive"] and steps < 60 * 150:
		await t.physics_frame
		steps += 1
		if game.game_state != "drive": continue
		var player = game.player
		var want: Vector2 = game.activity.target - player.pos
		var off := wrapf(atan2(-want.x, -want.y) - player.yaw, -PI, PI)
		var next := "steer_left" if off > 0.05 else ("steer_right" if off < -0.05 else "")
		if next != on:
			if next.is_empty(): finger(0, Vector2.ZERO, false)
			elif on.is_empty(): finger(0, centre(next))
			else: slide(0, centre(next))
			on = next
		var brake: bool = absf(off) > 0.5 and player.speed > 45.0 or want.length() < 70.0 and player.speed > 80.0
		if brake != braking:
			braking = brake
			slide(1, centre("brake" if brake else "gas"))
	finger(0, Vector2.ZERO, false)
	finger(1, Vector2.ZERO, false)
	t._check(game.game_state == "result" and game.result.time > 0.0, "a time trial is finished by touch alone: %s after %d s, %s" % [game.game_state, steps / 60, game.result])
	await frames(2)
	t._check(power("throttle") == 0.0 and touch._sent.is_empty(), "and everything is released at the finish")
